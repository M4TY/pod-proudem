class_name Instruments
extends RefCounted
## Measuring instruments (voltage tester, voltmeter, ohmmeter, clamp meter). Pure logic: every
## measurement returns {ok: bool, value: float, text: String, note: String} (clamp_cable adds cores).
## A measured point is a device point ("socket1/L") or a conductor end ("c3.L/a").

const OHM_SOURCE_ID: String = "ohm.test"
const OHM_SOURCE_KEY: String = "ohm.test:v"
const PROTECTIVE_CORE: String = "PE"
const DUO_STEPS: Array[float] = [12.0, 50.0, 120.0, 230.0, 400.0]  # LED ladder of the two-pole tester, V


## Auxiliary 1 V source of the ohmmeter: `pos` against EARTH.
class OhmSource:
	extends Element
	var pos: String

	func _init(pos_: String) -> void:
		id = Instruments.OHM_SOURCE_ID
		pos = pos_

	func terminals() -> Array[String]:
		return [pos]

	func sources() -> Array[VoltageSource]:
		return [VoltageSource.make(pos, SimConstants.EARTH, SimConstants.OHM_TEST_VOLTAGE, Instruments.OHM_SOURCE_KEY)]


# ---- number formatting (Czech decimal comma) ----

## Rounded to 1 V.
static func format_voltage(v: float) -> String:
	return "%d V" % roundi(absf(v))


## Rounded to 0.01 A; below 1 A in whole mA.
static func format_current(a: float) -> String:
	var x: float = absf(a)
	if x < 0.9995:
		return "%d mA" % roundi(x * 1000.0)
	return _dec(x) + " A"


## Rounded to 0.01 ohm; from 1 kohm in kohm; open circuit as infinity.
static func format_resistance(r: float) -> String:
	if is_inf(r) or r > SimConstants.OHM_OPEN:
		return _tr("∞ (rozpojeno)")
	r = snappedf(r, 0.01)
	if r >= 1000.0:
		return _dec(r / 1000.0) + " kΩ"
	return _dec(r) + " Ω"


## Up to two decimals, trailing zeros dropped, decimal comma.
static func _dec(v: float) -> String:
	var s: String = "%.2f" % v
	s = s.rstrip("0").rstrip(".")
	return s.replace(".", ",")


# ---- instruments ----

## Single-pole voltage tester: measures against the house floor (LOCAL_EARTH).
static func tester(ctl: EditorController, point: String) -> Dictionary:
	var sol: Solution = _solution(ctl)
	var u: float = absf(sol.voltage(point) - sol.voltage(SimConstants.LOCAL_EARTH))
	var live: bool = u >= SimConstants.TESTER_THRESHOLD
	var note: String = _tr("Zkoušečka svítí — na bodu je napětí proti zemi.") if live \
		else _tr("Zkoušečka nesvítí — na bodu není napětí proti zemi.")
	return _res(true, u, _tr("Fáze!") if live else _tr("Bez fáze"), note)


## Two-pole voltage tester (like a Duspol): the LED ladder lights up to the voltage between the tips.
static func duo_tester(ctl: EditorController, a: String, b: String) -> Dictionary:
	var u: float = absf(_solution(ctl).voltage_between(a, b))
	var lit: int = duo_lit(u)
	var note: String = _tr("Žádná LED nesvítí — mezi hroty není napětí.") if lit == 0 \
		else _tr("Mezi hroty je napětí. Svítí LED až do %d V.") % int(DUO_STEPS[lit - 1])
	var r: Dictionary = _res(true, u, "%d V" % int(DUO_STEPS[lit - 1]) if lit > 0 else _tr("bez napětí"), note)
	r["leds"] = lit
	return r


## How many LEDs of DUO_STEPS light at voltage u (an LED lights from 85 % of its step).
static func duo_lit(u: float) -> int:
	var n: int = 0
	for step: float in DUO_STEPS:
		if u >= step * 0.85:
			n += 1
	return n


static func voltmeter(ctl: EditorController, a: String, b: String) -> Dictionary:
	var u: float = absf(_solution(ctl).voltage_between(a, b))
	return _res(true, u, format_voltage(u), "")


static func ohmmeter(ctl: EditorController, a: String, b: String) -> Dictionary:
	var refusal: Dictionary = ohm_refusal(ctl, a, b)
	if not refusal.is_empty():
		return refusal
	var copy: Circuit = CircuitBuilder.build(ctl.inst)
	for e: Element in copy.elements.duplicate():
		# no supply and no earth return paths (house.ground, panel.electrode): only the probes reference EARTH
		if e is GridSource or e.terminals().has(SimConstants.EARTH) or e.terminals().has(SimConstants.LOCAL_EARTH):
			copy.remove(e.id)
	Simulator.copy_state(ctl.sim.circuit, copy)
	if copy.node_of(a) == copy.node_of(b):
		return _res(true, 0.0, format_resistance(0.0), _tr("Hroty jsou spojené nakrátko."))
	copy.add(OhmSource.new(a))
	copy.connect_terminals(b, SimConstants.EARTH)
	var res: Solution = MnaSolver.solve(copy)
	if not res.ok:
		return _res(false, 0.0, _tr("Chyba měření"), _tr("Obvod se nepodařilo vyřešit."))
	var i: float = absf(res.current(OHM_SOURCE_KEY))
	var r: float = INF if i <= 0.0 else SimConstants.OHM_TEST_VOLTAGE / i
	if r > SimConstants.OHM_OPEN:
		r = INF
	var note: String = _tr("Mezi hroty není vodivé spojení.") if is_inf(r) else ""
	return _res(true, r, format_resistance(r), note)


## The ohmmeter's refusal when a probe sits on a live point ({} when both are dead). Cheap: reads
## the current solution and walks the conducting elements, no circuit copy.
static func ohm_refusal(ctl: EditorController, a: String, b: String) -> Dictionary:
	var sol: Solution = _solution(ctl)
	var earth: float = sol.voltage(SimConstants.LOCAL_EARTH)
	var supplied: Dictionary = supplied_nodes(ctl)
	for p: String in [a, b]:
		if supplied.has(ctl.sim.circuit.node_of(p)) and absf(sol.voltage(p) - earth) > SimConstants.TESTER_THRESHOLD:
			return _res(false, 0.0, _tr("Pod napětím!"), _tr("Ohmmetrem měř jen bez napětí — vypni jistič."))
	return {}


## Circuit nodes reachable from a mains source L through conducting elements (closed contacts,
## conductors, switched-on loads), not over the earth paths: node -> true. A node outside this set
## is cut off from the supply; its solved voltage is only the solver's tiny pull towards EARTH.
static func supplied_nodes(ctl: EditorController) -> Dictionary:
	var c: Circuit = ctl.sim.circuit
	var adj: Dictionary = {}
	var start: Array[String] = []
	for e: Element in c.elements:
		if e is GridSource:
			start.append(c.node_of(e.id + ".L"))
			continue
		for br: Branch in e.branches():
			var na: String = c.node_of(br.a)
			var nb: String = c.node_of(br.b)
			if na == SimConstants.EARTH or nb == SimConstants.EARTH \
					or na == c.node_of(SimConstants.LOCAL_EARTH) or nb == c.node_of(SimConstants.LOCAL_EARTH):
				continue
			if not adj.has(na):
				adj[na] = []
			if not adj.has(nb):
				adj[nb] = []
			(adj[na] as Array).append(nb)
			(adj[nb] as Array).append(na)
	var seen: Dictionary = {}
	var queue: Array[String] = start.duplicate()
	for n: String in start:
		seen[n] = true
	while not queue.is_empty():
		var n: String = queue.pop_back()
		for m: String in adj.get(n, []):
			if not seen.has(m):
				seen[m] = true
				queue.append(m)
	return seen


## Clamp around a single core.
static func clamp_core(ctl: EditorController, wire_id: String) -> Dictionary:
	_solution(ctl)
	var w: Conductor = ctl.sim.circuit.get_element(wire_id) as Conductor
	if w == null:
		return _res(false, 0.0, _tr("Žíla neexistuje"), "")
	return _res(true, w.current, format_current(w.current), _tr("Proud jednou žílou."))


## Clamp around the live cores (everything but PE) of a cable. Where L and N carry the same current
## there and back they cancel and only leakage remains; otherwise the net current shows.
## `cores` lists every core as {name, current}, current signed in the a->b direction.
static func clamp_cable(ctl: EditorController, cable_id: String) -> Dictionary:
	var sol: Solution = _solution(ctl)
	var c: Cable = ctl.inst.cables.get(cable_id)
	if c == null:
		var none: Dictionary = _res(false, 0.0, _tr("Kabel neexistuje"), "")
		none["cores"] = [] as Array[Dictionary]
		return none
	var cores: Array[Dictionary] = []
	var sum: float = 0.0
	var l_n_carry: int = 0  # how many of the L and N cores carry current
	for wid: String in c.wire_ids:
		var name: String = wid.trim_prefix(cable_id + ".")
		var cur: float = sol.current(wid + ":r")
		cores.append({"name": name, "current": cur})
		if name != PROTECTIVE_CORE:
			sum += cur
		if (name == "L" or name == "N") and absf(cur) >= SimConstants.CLAMP_NET_CURRENT:
			l_n_carry += 1
	var note: String = ""
	if absf(sum) >= SimConstants.CLAMP_NET_CURRENT:
		note = _tr("Proud se nevrací stejným kabelem — kleště ukazují proud v kabelu.")
	elif l_n_carry == 2:
		note = _tr("Proud tam i zpět teče stejným kabelem — kleště ukazují jen únik.")
	var out: Dictionary = _res(true, absf(sum), format_current(sum), note)
	out["cores"] = cores
	return out


## Human description of a point or conductor end for the display.
static func point_label(ctl: EditorController, point_or_end: String) -> String:
	var inst: Installation = ctl.inst
	var head: String = point_or_end.get_slice("/", 0)
	if inst.wires.has(head):
		var w: Wire = inst.wires[head]
		var core: String = head.trim_prefix(w.cable_id + ".") if not w.cable_id.is_empty() else head
		return "%s · %s" % [CircuitBuilder.display_name(inst, head), core]
	if not inst.devices.has(head):
		return point_or_end
	var rest: String = point_or_end.substr(head.length() + 1)
	if Catalog.has_din_rail((inst.devices[head] as PlacedDevice).type_id):
		var where: String = _tr("Rozvodnice") if head == Installation.PANEL_ID else CircuitBuilder.display_name(inst, head)
		return "%s · %s" % [where, _panel_part(inst, rest)]
	var dev: String = CircuitBuilder.display_name(inst, head)
	if (inst.devices[head] as PlacedDevice).wagos.any(func(wg: Dictionary) -> bool: return wg["id"] == rest):
		return "%s · %s %s" % [dev, _tr("WAGO"), rest.trim_prefix("w")]
	return "%s · %s" % [dev, rest]


static func _panel_part(inst: Installation, rest: String) -> String:
	match rest:
		"bar.N":
			return _tr("Lišta N")
		"bar.PE":
			return _tr("Lišta PE")
		"supply.L":
			return _tr("Přívod L")
		"supply.PEN":
			return _tr("Přívod PEN")
	if rest.contains("/"):
		var din_id: String = rest.get_slice("/", 0)
		var term: String = rest.substr(din_id.length() + 1)
		var names: Dictionary = {"in": "vstup", "out": "výstup", "L_in": "L vstup", "L_out": "L výstup", "N_in": "N vstup", "N_out": "N výstup"}
		var label: String = _tr(names[term]) if names.has(term) else term
		var base: String = CircuitBuilder.display_name(inst, din_id)
		if base == din_id:  # main switch: display_name knows only its poles
			base = _tr("Hlavní vypínač")
		return "%s %s" % [base, label]
	return rest


# ---- helpers ----

## Current solution, after syncing the controller with the installation (zero-length tick).
static func _solution(ctl: EditorController) -> Solution:
	ctl.tick(0.0)
	return ctl.sim.solution


static func _res(ok: bool, value: float, text: String, note: String) -> Dictionary:
	return {"ok": ok, "value": value, "text": text, "note": note}


static func _tr(s: String) -> String:
	return TranslationServer.translate(s)
