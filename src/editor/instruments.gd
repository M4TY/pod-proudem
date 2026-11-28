class_name Instruments
extends RefCounted
## Measuring instruments (voltage tester, voltmeter, ohmmeter, clamp meter). Pure logic: every
## measurement returns {ok: bool, value: float, text: String, note: String} (clamp_cable adds cores).
## A measured point is a device point ("socket1/L") or a conductor end ("c3.L/a").

const OHM_SOURCE_ID: String = "ohm.test"
const OHM_SOURCE_KEY: String = "ohm.test:v"
const PROTECTIVE_CORE: String = "PE"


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


## The ohmmeter's refusal when a probe sits on a live point ({} when both are dead). Cheap: only
## reads the current solution, no circuit copy.
static func ohm_refusal(ctl: EditorController, a: String, b: String) -> Dictionary:
	var sol: Solution = _solution(ctl)
	var earth: float = sol.voltage(SimConstants.LOCAL_EARTH)
	for p: String in [a, b]:
		if absf(sol.voltage(p) - earth) > SimConstants.DEAD_VOLTAGE:
			return _res(false, 0.0, _tr("Pod napětím!"), _tr("Ohmmetrem měř jen bez napětí — vypni jistič."))
	return {}


## Clamp around a single core.
static func clamp_core(ctl: EditorController, wire_id: String) -> Dictionary:
	_solution(ctl)
	var w: Conductor = ctl.sim.circuit.get_element(wire_id) as Conductor
	if w == null:
		return _res(false, 0.0, _tr("Žíla neexistuje"), "")
	return _res(true, w.current, format_current(w.current), _tr("Proud jednou žílou."))


## Clamp around the live cores (everything but PE) of a cable: L and N cancel, only leakage remains.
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
	for wid: String in c.wire_ids:
		var name: String = wid.trim_prefix(cable_id + ".")
		var cur: float = sol.current(wid + ":r")
		cores.append({"name": name, "current": cur})
		if name != PROTECTIVE_CORE:
			sum += cur
	var out: Dictionary = _res(true, absf(sum), format_current(sum), \
		_tr("L a N se vyruší — kleště na celý kabel ukazují jen únik."))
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
	if head == Installation.PANEL_ID:
		return "%s · %s" % [_tr("Rozvodnice"), _panel_part(inst, rest)]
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
