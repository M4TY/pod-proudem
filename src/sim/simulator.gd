class_name Simulator
extends RefCounted
## Time-stepping simulation: solves the circuit, resolves protections, integrates heat.

const MAX_SETTLE_ITERATIONS: int = 10
const BODY_ID: String = "__body"
const GROUND_ID: String = "__ground"

var circuit: Circuit
var time: float = 0.0
var solution: Solution

var _dirty: bool = true
var _pending: Array[SimEvent] = []
var _overloaded: Dictionary = {}  # conductor id -> bool
var _last_revision: int = -1
var _last_version_sum: int = -1


func _init(circuit_: Circuit) -> void:
	circuit = circuit_


func mark_dirty() -> void:
	_dirty = true


## Copies runtime state (switch/breaker/RCD positions, heat, damage, load on/off) from `src` onto the
## elements of `dst` that have the same id and type.
static func copy_state(src: Circuit, dst: Circuit) -> void:
	for e in dst.elements:
		var old: Element = src.get_element(e.id)
		if old == null or old.get_script() != e.get_script():
			continue
		if e is Breaker:
			(e as Breaker).closed = (old as Breaker).closed
			(e as Breaker).heat = (old as Breaker).heat
		elif e is Rcd:
			(e as Rcd).closed = (old as Rcd).closed
		elif e is Conductor:
			(e as Conductor).heat = (old as Conductor).heat
			(e as Conductor).damaged = (old as Conductor).damaged
		elif e is SwitchElement:
			if (e as SwitchElement).state.size() == (old as SwitchElement).state.size():
				(e as SwitchElement).state = (old as SwitchElement).state.duplicate()
		elif e is Load:
			(e as Load).on = (old as Load).on
		elif e is Relay:
			(e as Relay).on = (old as Relay).on
			(e as Relay).remaining = (old as Relay).remaining
			(e as Relay).coil_was = (old as Relay).coil_was
			(e as Relay).low_tariff = (old as Relay).low_tariff


## Replaces the circuit, carrying over runtime state of elements with the same id and type. Time is kept.
func replace_circuit(c: Circuit) -> void:
	Simulator.copy_state(circuit, c)
	var kept: Dictionary = {}
	for id: String in _overloaded:
		var el: Element = c.get_element(id)
		if el is Conductor:
			kept[id] = _overloaded[id]
	circuit = c
	_overloaded = kept
	_dirty = true


func step(dt: float) -> Array[SimEvent]:
	_detect_changes()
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
	_detect_changes()
	var added_ground: bool = not _has_terminal(SimConstants.LOCAL_EARTH)
	if added_ground:
		circuit.add(Resistor.new(GROUND_ID, SimConstants.LOCAL_EARTH, SimConstants.EARTH, SimConstants.GROUND_R))
	circuit.add(Resistor.new(BODY_ID, terminal, SimConstants.LOCAL_EARTH, SimConstants.BODY_R))
	_solve()
	var body: float = absf(solution.current(BODY_ID + ":r"))
	if is_nan(body):
		body = 0.0
	_settle(_pending)
	circuit.remove(BODY_ID)
	if added_ground:
		circuit.remove(GROUND_ID)
	_solve()
	if body < SimConstants.SHOCK_MIN_CURRENT:
		return null
	return SimEvent.make(SimEvent.Type.SHOCK, terminal, body, time, body >= SimConstants.SHOCK_SEVERE_CURRENT)


func _has_terminal(terminal: String) -> bool:
	for e in circuit.elements:
		if e.terminals().has(terminal):
			return true
	return false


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
	var before: int = _version_sum()
	for e in circuit.elements:
		e.advance(dt)
	if _version_sum() != before:
		_dirty = true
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
		if not changed and not _dirty:  # _dirty here: a relay changed its contact in on_solved
			break
		_dirty = true
	if _dirty:
		_solve()
	_check_overload(events)


## Marks dirty when the circuit structure or any element state changed behind the simulator's back.
func _detect_changes() -> void:
	if circuit.revision != _last_revision or _version_sum() != _last_version_sum:
		_dirty = true


func _version_sum() -> int:
	var s: int = 0
	for e in circuit.elements:
		s += e.version
	return s


func _solve() -> void:
	var before: int = _version_sum()
	solution = MnaSolver.solve(circuit)
	_last_revision = circuit.revision
	_last_version_sum = _version_sum()
	_dirty = _last_version_sum != before  # an element (relay) changed state on this solution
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
