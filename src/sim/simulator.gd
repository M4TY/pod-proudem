class_name Simulator
extends RefCounted
## Time-stepping simulation: solves the circuit, resolves protections, integrates heat.

const MAX_SETTLE_ITERATIONS: int = 10
const BODY_ID: String = "__body"

var circuit: Circuit
var time: float = 0.0
var solution: Solution

var _dirty: bool = true
var _pending: Array[SimEvent] = []
var _overloaded: Dictionary = {}  # conductor id -> bool


func _init(circuit_: Circuit) -> void:
	circuit = circuit_


func mark_dirty() -> void:
	_dirty = true


func step(dt: float) -> Array[SimEvent]:
	var events: Array[SimEvent] = _pending
	_pending = []
	_settle(events)
	var remaining: float = maxf(dt, 0.0)
	while remaining > 0.0:
		var sub: float = minf(remaining, SimConstants.MAX_SUBSTEP)
		remaining -= sub
		_advance(sub, events)
	if _dirty:
		_settle(events)
	return events


func touch(terminal: String) -> SimEvent:
	circuit.add(Resistor.new(BODY_ID, terminal, SimConstants.EARTH, SimConstants.BODY_R))
	_solve()
	var body: float = absf(solution.current(BODY_ID + ":r"))
	if is_nan(body):
		body = 0.0
	_settle(_pending)
	circuit.remove(BODY_ID)
	_solve()
	if body < SimConstants.SHOCK_MIN_CURRENT:
		return null
	return SimEvent.make(SimEvent.Type.SHOCK, terminal, body, time, body >= SimConstants.SHOCK_SEVERE_CURRENT)


## Integrates one substep, cutting it at exact thermal trip moments.
func _advance(sub: float, events: Array[SimEvent]) -> void:
	var left: float = sub
	while left > 0.0:
		_settle(events)
		var t_min: float = INF
		for e in circuit.elements:
			if e is Breaker and (e as Breaker).closed:
				t_min = minf(t_min, (e as Breaker).time_to_thermal_trip())
		var cut: bool = t_min <= left
		var dt: float = t_min if cut else left
		var tripping: Array[Breaker] = []
		if cut:
			for e in circuit.elements:
				if e is Breaker and (e as Breaker).closed and (e as Breaker).time_to_thermal_trip() <= dt:
					tripping.append(e as Breaker)
		_integrate(dt, events)
		left = 0.0 if not cut else left - dt
		for b in tripping:
			events.append(SimEvent.make(SimEvent.Type.BREAKER_THERMAL_TRIP, b.id, b.current, time))
			b.trip()
			_dirty = true


func _integrate(dt: float, events: Array[SimEvent]) -> void:
	time += dt
	for e in circuit.elements:
		if e is Breaker:
			(e as Breaker).advance_heat(dt)
		elif e is Conductor:
			var w := e as Conductor
			var iz: float = w.iz()
			if iz <= 0.0:
				continue
			w.heat = Thermal.advance(w.heat, w.current / iz, 1.0, dt)
			if not w.damaged and w.heat >= SimConstants.CABLE_THERMAL_H:
				w.damaged = true
				events.append(SimEvent.make(SimEvent.Type.CABLE_DAMAGED, w.id, w.current, time))


## Solves if dirty and resolves instant protections until stable, then checks cable overload.
func _settle(events: Array[SimEvent]) -> void:
	for i in MAX_SETTLE_ITERATIONS:
		if _dirty:
			_solve()
		var changed: bool = false
		for e in circuit.elements:
			if e is Breaker:
				var b := e as Breaker
				if b.closed and b.check_magnetic():
					events.append(SimEvent.make(SimEvent.Type.BREAKER_MAGNETIC_TRIP, b.id, b.current, time))
					b.trip()
					changed = true
			elif e is Rcd:
				var r := e as Rcd
				if r.should_trip():
					events.append(SimEvent.make(SimEvent.Type.RCD_TRIP, r.id, r.residual, time))
					r.trip()
					changed = true
		if not changed:
			break
		_dirty = true
	if _dirty:
		_solve()
	_check_overload(events)


func _solve() -> void:
	solution = MnaSolver.solve(circuit)
	_dirty = false
	if not solution.ok:
		push_error("Simulator: circuit solve failed (singular or non-finite system); results are not valid, do not treat as dead circuit")


func _check_overload(events: Array[SimEvent]) -> void:
	for e in circuit.elements:
		if not e is Conductor:
			continue
		var w := e as Conductor
		var limit: float = w.iz()
		if limit <= 0.0:
			continue
		var over: bool = w.current > limit
		if over and not _overloaded.get(w.id, false):
			events.append(SimEvent.make(SimEvent.Type.CABLE_OVERLOAD, w.id, w.current, time))
		_overloaded[w.id] = over
