class_name Revision
extends RefCounted
## Revision technician's measurements (logic only): loop impedance L-PE, insulation resistance and
## the RCD test. Every measurement returns the Instruments result {ok, value, text, note} plus
## "pass": bool and "verdict": String. Points are device points or conductor ends, as for Instruments.

const LOOP_TEST_R: float = SimConstants.LOOP_TEST_R
const INSULATION_TEST_VOLTAGE: float = SimConstants.INSULATION_TEST_VOLTAGE
const INSULATION_MIN: float = SimConstants.INSULATION_MIN
const INSULATION_OPEN: float = SimConstants.INSULATION_OPEN
const RCD_TEST_CURRENT: float = SimConstants.RCD_TEST_CURRENT
const RCD_TRIP_TIME: float = SimConstants.RCD_TRIP_TIME
const TOUCH_VOLTAGE_LIMIT: float = SimConstants.TOUCH_VOLTAGE_LIMIT

const PROBE_ID: String = "revision.probe"
const PROBE_KEY: String = "revision.probe:r"
const INSULATION_OPEN_TEXT: String = "> 999 MΩ"


## Loop impedance between `l_point` and `pe_point`: the voltage drop under a LOOP_TEST_R load on a
## copy of the live circuit gives Zs, compared with what the breaker nearest the point on the phase path needs to
## trip magnetically (Zs * Ia <= U0).
static func loop_impedance(ctl: EditorController, l_point: String, pe_point: String) -> Dictionary:
	ctl.sync()
	var copy: Circuit = _live_copy(ctl)
	var base: Solution = MnaSolver.solve(copy)
	if not base.ok:
		return _unsolved()
	if Diagnostics.conductor_of(ctl, l_point) == "pe":
		return _refusal(_tr("První hrot patří na L (fázi), druhý na PE."))
	if not _is_live(ctl, base, l_point):
		return _refusal(_tr("Bez napětí — smyčku změříš jen na zapnutém okruhu."))
	var pe_refusal: String = _pe_probe_refusal(ctl, pe_point, _tr("smyčku"))
	if not pe_refusal.is_empty():
		return _refusal(pe_refusal)
	var u0: float = absf(base.voltage_between(l_point, pe_point))
	if u0 < SimConstants.TESTER_THRESHOLD:
		return _refusal(_tr("Mezi hroty není napětí — smyčku měř mezi fází a ochranným vodičem PE."))
	var prot: Dictionary = Diagnostics.phase_protections(ctl, l_point)
	var din: String = prot["breaker"]
	if din.is_empty():
		return _refusal(_tr("Na cestě fáze není jistič — smyčku není s čím porovnat."))
	copy.add(Resistor.new(PROBE_ID, l_point, pe_point, LOOP_TEST_R))
	var loaded: Solution = MnaSolver.solve(copy)
	if not loaded.ok:
		return _unsolved()
	var u1: float = absf(loaded.voltage_between(l_point, pe_point))
	var zs: float = INF if u1 <= 0.0 else LOOP_TEST_R * (u0 - u1) / u1
	var is_rcbo: bool = ctl.sim.circuit.get_element(din) is Rcd  # an RCBO is Rcd <din> + Breaker <din>.b
	var b: Breaker = ctl.sim.circuit.get_element(din + ".b" if is_rcbo else din) as Breaker
	var ia: float = b.magnetic_mult * b.rated_a
	var limit: float = SimConstants.NOMINAL_VOLTAGE / ia
	var ok_trip: bool = zs * ia <= SimConstants.NOMINAL_VOLTAGE
	var verdict: String
	if ok_trip:
		verdict = _tr("Zs %s ≤ %s — %s při zkratu vypne včas.") % [Instruments.format_resistance(zs),
			Instruments.format_resistance(limit), CircuitBuilder.display_name(ctl.inst, din)]
	else:
		verdict = _tr("Zs %s > %s — jistič by při poruše nevypnul včas.") % [Instruments.format_resistance(zs),
			Instruments.format_resistance(limit)]
	if not str(prot["rcd"]).is_empty():
		verdict += " " + _tr("Okruh je za chráničem, ten chrání i při vyšší impedanci smyčky.")
	return _result(true, zs, Instruments.format_resistance(zs), "", ok_trip, verdict)


## Insulation resistance between `point` and `pe_point` with the circuit dead (refused under voltage,
## like the ohmmeter); shown in MΩ. The installation is isolated the way a revision technician does it:
## no supply and no earth paths, appliances and lights out of the circuit (their insulation faults stay),
## main switch poles and every RCD (also the RCD part of an RCBO) open.
static func insulation(ctl: EditorController, point: String, pe_point: String) -> Dictionary:
	if not Instruments.ohm_refusal(ctl, point, pe_point).is_empty():
		var live: String = _tr("Izolaci měř jen bez napětí — vypni jistič.")
		return _result(false, 0.0, _tr("Pod napětím!"), live, false, live)
	var r: float = _insulation_r(ctl, point, pe_point)
	if is_nan(r):
		return _unsolved()
	var good: bool = r >= INSULATION_MIN
	var verdict: String = _tr("Izolace v pořádku (min. 1 MΩ).") if good \
		else _tr("Izolace je špatná — mezi fází a PE něco vede (vadný spotřebič?).")
	return _result(true, r, format_megaohm(r), "", good, verdict)


## Resistance between the two points on the isolated copy; INF when nothing conducts, NAN on solver failure.
static func _insulation_r(ctl: EditorController, a: String, b: String) -> float:
	var copy: Circuit = CircuitBuilder.build(ctl.inst)
	Simulator.copy_state(ctl.sim.circuit, copy)
	var main_poles: Array[String] = []
	for dn: Dictionary in (ctl.inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
		if str(Catalog.din(dn["type"]).get("kind", "")) == "main_switch":
			main_poles.append(str(dn["id"]) + ".l")
			main_poles.append(str(dn["id"]) + ".n")
	for e: Element in copy.elements.duplicate():
		if e is GridSource or e is Load or e.terminals().has(SimConstants.EARTH) or e.terminals().has(SimConstants.LOCAL_EARTH):
			copy.remove(e.id)
		elif e is Rcd:
			(e as Rcd).closed = false
		elif main_poles.has(e.id):
			(e as SwitchElement).state[0] = false
	# topology first: the solver's tiny GMIN leakage must not read as a finite resistance
	if not _conducts(copy, a, b):
		return INF
	if copy.node_of(a) == copy.node_of(b):
		return 0.0
	copy.add(Instruments.OhmSource.new(a))
	copy.connect_terminals(b, SimConstants.EARTH)
	var res: Solution = MnaSolver.solve(copy)
	if not res.ok:
		return NAN
	var i: float = absf(res.current(Instruments.OHM_SOURCE_KEY))
	var r: float = INF if i <= 0.0 else SimConstants.OHM_TEST_VOLTAGE / i
	return INF if r > INSULATION_OPEN else r


## A path of circuit branches joins the two points.
static func _conducts(c: Circuit, a: String, b: String) -> bool:
	var adj: Dictionary = {}
	for e: Element in c.elements:
		for br: Branch in e.branches():
			var na: String = c.node_of(br.a)
			var nb: String = c.node_of(br.b)
			if not adj.has(na):
				adj[na] = []
			if not adj.has(nb):
				adj[nb] = []
			(adj[na] as Array).append(nb)
			(adj[nb] as Array).append(na)
	var goal: String = c.node_of(b)
	var seen: Dictionary = {c.node_of(a): true}
	var queue: Array[String] = [c.node_of(a)]
	while not queue.is_empty():
		var n: String = queue.pop_back()
		if n == goal:
			return true
		for m: String in adj.get(n, []):
			if not seen.has(m):
				seen[m] = true
				queue.append(m)
	return false


## RCD test: injects RCD_TEST_CURRENT from `l_point` into `pe_point` on a copy of the live circuit;
## when the nearest RCD on the phase path sees it as residual current, the real RCD trips.
static func rcd_test(ctl: EditorController, l_point: String, pe_point: String) -> Dictionary:
	ctl.sync()
	var copy: Circuit = _live_copy(ctl)
	var base: Solution = MnaSolver.solve(copy)
	if not base.ok:
		return _unsolved()
	if Diagnostics.conductor_of(ctl, l_point) == "pe":
		return _refusal(_tr("První hrot patří na L (fázi), druhý na PE."))
	if not _is_live(ctl, base, l_point):
		return _refusal(_tr("Bez napětí — chránič otestuješ jen na zapnutém okruhu."))
	var pe_refusal: String = _pe_probe_refusal(ctl, pe_point, _tr("chránič"), true)
	if not pe_refusal.is_empty():
		return _refusal(pe_refusal)
	var rcd_id: String = Diagnostics.phase_protections(ctl, l_point)["rcd"]
	if rcd_id.is_empty():
		var none: String = _tr("Okruh není za chráničem.")
		return _result(true, 0.0, none, "", false, _tr("Okruh není za chráničem — při poruše na kostru ho nic rychle neodpojí."))
	var earth: String = SimConstants.LOCAL_EARTH
	var u0: float = absf(base.voltage_between(l_point, earth))
	copy.add(Resistor.new(PROBE_ID, l_point, pe_point, u0 / RCD_TEST_CURRENT))
	var test: Solution = MnaSolver.solve(copy)
	if not test.ok:
		return _unsolved()
	var injected: float = absf(test.current(PROBE_KEY))
	if injected < RCD_TEST_CURRENT * SimConstants.RCD_TEST_MIN_FLOW_RATIO:
		var no_path: String = _tr("Nevybavil — testovací proud nemá kudy téct, chybí PE?")
		return _with_touch(_result(true, 0.0, no_path, "", false, no_path), 0.0)
	# the circuit is linear: scale the response to exactly RCD_TEST_CURRENT (an ideal current source)
	var k: float = RCD_TEST_CURRENT / injected
	var res0: float = base.current(rcd_id + ":l") + base.current(rcd_id + ":n")
	var res1: float = test.current(rcd_id + ":l") + test.current(rcd_id + ":n")
	var residual: float = absf(res0 + (res1 - res0) * k)
	var uc0: float = base.voltage_between(pe_point, earth)
	var uc1: float = test.voltage_between(pe_point, earth)
	var uc: float = absf(uc0 + (uc1 - uc0) * k)
	var rcd: Rcd = ctl.sim.circuit.get_element(rcd_id) as Rcd
	if residual < rcd.residual_a * (1.0 - SimConstants.RCD_RESIDUAL_TOLERANCE):
		var back: String = _tr("Nevybavil — testovací proud se vrací přes chránič (PE spojené s N za chráničem?).")
		return _with_touch(_result(true, 0.0, back, "", false, back), uc)
	if uc > TOUCH_VOLTAGE_LIMIT:
		var high: String = _tr("Dotykové napětí %s je nad %s — ochranný vodič má příliš velký odpor.") \
			% [Instruments.format_voltage(uc), Instruments.format_voltage(TOUCH_VOLTAGE_LIMIT)]
		return _with_touch(_result(true, 0.0, high, "", false, high), uc)
	rcd.trip()
	ctl.record_events([SimEvent.make(SimEvent.Type.RCD_TRIP, rcd_id, residual, ctl.sim.time)] as Array[SimEvent])
	var text: String = _tr("Vybavil za %d ms") % roundi(RCD_TRIP_TIME * 1000.0)
	var verdict: String = _tr("%s vybavil za %d ms, dotykové napětí %s — v pořádku.") \
		% [CircuitBuilder.display_name(ctl.inst, rcd_id), roundi(RCD_TRIP_TIME * 1000.0), Instruments.format_voltage(uc)]
	return _with_touch(_result(true, RCD_TRIP_TIME, text, "", true, verdict), uc)


## Insulation resistance in MΩ; "> 999 MΩ" when open, small values in kΩ/Ω.
static func format_megaohm(r: float) -> String:
	if is_inf(r) or r > INSULATION_OPEN:
		return INSULATION_OPEN_TEXT
	if r < 10.0e3:
		return Instruments.format_resistance(r)
	return Instruments._dec(r / 1.0e6) + " MΩ"


# ---- helpers ----

## "" when the second probe is on the PE conductor; otherwise the Czech refusal. `what` names the
## measurement ("smyčku", "chránič"). A probe that is not a PE point but reaches no conductor is
## still told to go to PE; only a PE point that reaches nothing means PE is not connected.
## With `allow_miswired_pe` a PE terminal whose conductor turns out to be N (PE joined to N) is let through:
## the RCD test then explains that the test current returns through the RCD.
static func _pe_probe_refusal(ctl: EditorController, pe_point: String, what: String, allow_miswired_pe: bool = false) -> String:
	var is_pe_point: bool = pe_point.ends_with("/PE") or pe_point.contains(".PE/") or pe_point == Diagnostics.BAR_PE
	match Diagnostics.conductor_of(ctl, pe_point):
		"pe":
			return ""
		"n" when allow_miswired_pe and is_pe_point:
			return ""
		"l", "n":
			return _tr("Druhý hrot je na fázi nebo nuláku — %s měř mezi L a ochranným vodičem, dej ho na PE.") % what
	if is_pe_point:
		return _tr("PE není připojené — %s nelze změřit a ochrana před dotykem nefunguje.") % what
	return _tr("Druhý hrot není na ochranném vodiči — dej ho na PE.")


## A copy of the live circuit with the same runtime state, supply and earth paths included.
static func _live_copy(ctl: EditorController) -> Circuit:
	var copy: Circuit = CircuitBuilder.build(ctl.inst)
	Simulator.copy_state(ctl.sim.circuit, copy)
	return copy


## The point is fed from the supply and has mains voltage against the house floor.
static func _is_live(ctl: EditorController, sol: Solution, point: String) -> bool:
	if not Instruments.supplied_nodes(ctl).has(ctl.sim.circuit.node_of(point)):
		return false
	return absf(sol.voltage_between(point, SimConstants.LOCAL_EARTH)) >= SimConstants.TESTER_THRESHOLD


static func _result(ok: bool, value: float, text: String, note: String, pass_: bool, verdict: String) -> Dictionary:
	var r: Dictionary = Instruments._res(ok, value, text, note)
	r["pass"] = pass_
	r["verdict"] = verdict
	return r


static func _with_touch(r: Dictionary, uc: float) -> Dictionary:
	r["touch_voltage"] = uc
	return r


static func _refusal(text: String) -> Dictionary:
	return _result(false, 0.0, text, "", false, text)


static func _unsolved() -> Dictionary:
	return _result(false, 0.0, _tr("Chyba měření"), _tr("Obvod se nepodařilo vyřešit."), false, _tr("Obvod se nepodařilo vyřešit."))


static func _tr(s: String) -> String:
	return TranslationServer.translate(s)
