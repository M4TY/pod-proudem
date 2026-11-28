extends TestCase
## Measuring instruments on the acceptance installation.


func _installed() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	ctl.tick(0.1)
	return [ctl, ids]


func _cable_between(ctl: EditorController, from_id: String, to_id: String) -> String:
	for cid: String in ctl.inst.cables:
		var c: Cable = ctl.inst.cables[cid]
		if c.from_device == from_id and c.to_device == to_id:
			return cid
	return ""


func _off(ctl: EditorController, din: String) -> void:
	ctl.toggle_din(din)
	ctl.tick(0.1)


## Takes the RCD out of the panel and feeds the breakers and the N bar straight from the main switch.
func _remove_rcd(ctl: EditorController) -> void:
	var inst: Installation = ctl.inst
	var p: String = Installation.PANEL_ID + "/"
	var feed_l: String = p + "hv1/L_out"
	for end: String in inst.connections.keys():
		if inst.connections[end] == feed_l and inst.connections.has(end.get_slice("/", 0) + "/b") \
				and inst.connections[end.get_slice("/", 0) + "/b"] == p + "fi1/L_in":
			inst.disconnect_wire(end)  # the main switch -> RCD jumper frees the terminal
	var dangling: Dictionary = {p + "fi1/L_out": feed_l, p + "fi1/N_out": p + "hv1/N_out"}
	var ends: Dictionary = {}
	for end: String in inst.connections:
		if dangling.has(inst.connections[end]):
			ends[end] = dangling[inst.connections[end]]
	inst.remove_din("fi1")
	for end: String in ends:
		assert_eq(inst.connect_wire(end, ends[end]), "", "rewire " + end)
	ctl.tick(0.1)


func test_tester_phase_and_neutral() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var l: Dictionary = Instruments.tester(ctl, k1 + "/L")
	assert_true(l["ok"])
	assert_eq(l["text"], "Fáze!")
	assert_true(l["value"] > 200.0, "L vs floor is mains")
	assert_eq(Instruments.tester(ctl, k1 + "/N")["text"], "Bez fáze")
	assert_eq(Instruments.tester(ctl, k1 + "/PE")["text"], "Bez fáze")


func test_voltmeter_l_n() -> void:
	var setup: Array = _installed()
	var k1: String = (setup[1] as Dictionary)["k1"]
	var m: Dictionary = Instruments.voltmeter(setup[0], k1 + "/L", k1 + "/N")
	assert_true(m["value"] >= 215.0 and m["value"] <= 231.0, str(m["value"]))
	assert_eq(m["text"], "%d V" % roundi(m["value"]))


func test_voltmeter_n_pe_small() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	ctl.set_appliance(k1, "kettle")
	ctl.tick(0.1)
	var m: Dictionary = Instruments.voltmeter(ctl, k1 + "/N", k1 + "/PE")
	assert_true(m["value"] < 10.0, str(m["value"]))


func test_ohmmeter_refuses_live() -> void:
	var setup: Array = _installed()
	var k1: String = (setup[1] as Dictionary)["k1"]
	var m: Dictionary = Instruments.ohmmeter(setup[0], k1 + "/L", k1 + "/N")
	assert_true(not m["ok"])
	assert_eq(m["text"], "Pod napětím!")
	assert_eq(m["note"], "Ohmmetrem měř jen bez napětí — vypni jistič.")


func test_ohmmeter_loop_through_lamp() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var light: String = (setup[1] as Dictionary)["light"]
	_off(ctl, "b10_1")
	var m: Dictionary = Instruments.ohmmeter(ctl, light + "/L", light + "/N")
	assert_true(m["ok"], m["text"])
	assert_near(m["value"], 230.0 * 230.0 / 60.0, 881.67 * 0.05, "lamp resistance")


func test_ohmmeter_open_switch_infinite() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var s1: String = ids["s1"]
	_off(ctl, "b10_1")
	var closed_t: String = "2" if (ctl.sim.circuit.get_element(s1) as SwitchElement).state[0] else "1"
	var open_t: String = "1" if closed_t == "2" else "2"
	var closed: Dictionary = Instruments.ohmmeter(ctl, s1 + "/C", s1 + "/" + closed_t)
	assert_true(closed["ok"] and closed["value"] < 1.0, "closed contact: " + str(closed["value"]))
	# The open contact reads infinity unless the rest of the three-way loop leads to the lamp:
	# one of the two positions of the last switch breaks that path.
	var infinite: bool = false
	for i: int in 2:
		var open: Dictionary = Instruments.ohmmeter(ctl, s1 + "/C", s1 + "/" + open_t)
		assert_true(open["ok"], open["text"])
		if is_inf(open["value"]):
			infinite = true
			assert_eq(open["text"], "∞ (rozpojeno)")
		ctl.toggle_switch(ids["s2"], 0)
		ctl.tick(0.1)
	assert_true(infinite, "open contact with an open loop reads infinity")


func test_ohmmeter_unplugged_socket_infinite() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	_off(ctl, "b16_1")
	var m: Dictionary = Instruments.ohmmeter(ctl, k1 + "/L", k1 + "/N")
	assert_true(m["ok"])
	assert_eq(m["text"], "∞ (rozpojeno)")


func test_ohmmeter_continuity_of_core() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	_off(ctl, "b16_1")
	var wid: String = _cable_between(ctl, ids["k2"], ids["k3"]) + ".L"
	var w: Wire = ctl.inst.wires[wid]
	var expected: float = SimConstants.COPPER_RHO * w.length / w.section
	var m: Dictionary = Instruments.ohmmeter(ctl, w.end_a(), w.end_b())
	assert_true(m["ok"], m["text"])
	assert_near(m["value"], expected, expected * 0.05)


func test_ohmmeter_same_node_is_zero() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	_off(ctl, "b16_1")
	var m: Dictionary = Instruments.ohmmeter(ctl, k1 + "/L", k1 + "/L")
	assert_true(m["ok"])
	assert_eq(m["value"], 0.0)


func test_clamp_core_current() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	ctl.set_appliance(k1, "kettle")
	ctl.tick(0.1)
	var cid: String = _cable_between(ctl, Installation.PANEL_ID, k1)
	var m: Dictionary = Instruments.clamp_core(ctl, cid + ".L")
	assert_true(m["ok"])
	assert_near(m["value"], 2200.0 / 230.0, 0.3)
	assert_true(not Instruments.clamp_core(ctl, "nope")["ok"])


func test_clamp_whole_cable_cancels() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	ctl.set_appliance(k1, "kettle")
	ctl.tick(0.1)
	var m: Dictionary = Instruments.clamp_cable(ctl, _cable_between(ctl, Installation.PANEL_ID, k1))
	assert_true(m["ok"])
	assert_true(m["value"] < 0.01, str(m["value"]))
	assert_eq((m["cores"] as Array).size(), 3)


func test_clamp_whole_cable_shows_leak() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	_remove_rcd(ctl)
	ctl.set_appliance(k1, "washer_faulty")
	ctl.tick(0.1)
	ctl.tick(0.1)
	assert_true(ctl.sim.circuit.get_element("fi1") == null, "no RCD in the circuit")
	assert_true((ctl.sim.circuit.get_element("b16_1") as Breaker).closed, "B16 holds")
	var m: Dictionary = Instruments.clamp_cable(ctl, _cable_between(ctl, Installation.PANEL_ID, k1))
	assert_near(m["value"], 0.115, 0.01, str(m["value"]))
	assert_eq(m["text"], "%d mA" % roundi(m["value"] * 1000.0))


func test_formatting() -> void:
	assert_eq(Instruments.format_voltage(229.4), "229 V")
	assert_eq(Instruments.format_current(9.4), "9,4 A")
	assert_eq(Instruments.format_current(9.437), "9,44 A")
	assert_eq(Instruments.format_current(2.0), "2 A")
	assert_eq(Instruments.format_current(0.115), "115 mA")
	assert_eq(Instruments.format_resistance(881.0), "881 Ω")
	assert_eq(Instruments.format_resistance(0.456), "0,46 Ω")
	assert_eq(Instruments.format_resistance(1200.0), "1,2 kΩ")
	assert_eq(Instruments.format_resistance(999.996), "1 kΩ")
	assert_eq(Instruments.format_resistance(INF), "∞ (rozpojeno)")
	assert_eq(Instruments.format_resistance(2.0e6), "∞ (rozpojeno)")


func test_point_label() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	assert_eq(Instruments.point_label(ctl, k1 + "/L"), "Zásuvka 1 · L")
	assert_eq(Instruments.point_label(ctl, "panel/bar.PE"), "Rozvodnice · Lišta PE")
	assert_eq(Instruments.point_label(ctl, "panel/b16_1/out"), "Rozvodnice · Jistič B16 výstup")
	var cid: String = _cable_between(ctl, Installation.PANEL_ID, k1)
	var end: String = Instruments.point_label(ctl, cid + ".N/b")
	assert_true(end.contains("Zásuvka 1") and end.ends_with("· N"), end)


func test_ohmmeter_pe_core_continuity_and_open() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	_off(ctl, "b16_1")
	var wid: String = _cable_between(ctl, ids["k2"], ids["k3"]) + ".PE"
	var w: Wire = ctl.inst.wires[wid]
	var expected: float = SimConstants.COPPER_RHO * w.length / w.section
	var rev: int = ctl.inst.revision
	var m: Dictionary = Instruments.ohmmeter(ctl, w.end_a(), w.end_b())
	assert_true(m["ok"], m["text"])
	assert_near(m["value"], expected, expected * 0.05, "PE core, no earth shunt")
	Instruments.clamp_cable(ctl, _cable_between(ctl, ids["k2"], ids["k3"]))
	assert_eq(ctl.inst.revision, rev, "measuring does not touch the installation")
	ctl.inst.disconnect_wire(w.end_b())
	var open: Dictionary = Instruments.ohmmeter(ctl, w.end_a(), ids["k3"] + "/PE")
	assert_eq(open["text"], "∞ (rozpojeno)", "open PE core")


func test_ohmmeter_insulation_l_pe_dead_socket() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	_off(ctl, "b16_1")
	var m: Dictionary = Instruments.ohmmeter(ctl, k1 + "/L", k1 + "/PE")
	assert_true(m["ok"])
	assert_eq(m["text"], "∞ (rozpojeno)", "insulation intact")


## B10 off while ~18 A flows on B16: the house floor rises, but the dead hallway still measures.
func test_ohmmeter_dead_circuit_measures_while_other_circuit_loaded() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var light: String = ids["light"]
	ctl.set_appliance(ids["k1"], "kettle")
	ctl.set_appliance(ids["k2"], "heater")
	ctl.tick(0.1)
	_off(ctl, "b10_1")
	assert_true((ctl.sim.circuit.get_element("b16_1") as Breaker).closed, "B16 holds the load")
	var ln: Dictionary = Instruments.ohmmeter(ctl, light + "/L", light + "/N")
	assert_true(ln["ok"], "L-N of the dead light: " + str(ln))
	assert_near(ln["value"], 230.0 * 230.0 / 60.0, 881.67 * 0.05, "lamp resistance")
	var pe: Dictionary = Instruments.ohmmeter(ctl, light + "/PE", Installation.PANEL_ID + "/bar.PE")
	assert_true(pe["ok"], "PE continuity: " + str(pe))
	assert_true(float(pe["value"]) < 1.0, "PE light -> bar is a few tenths of an ohm: " + str(pe["value"]))
	ctl.toggle_din("b10_1")
	ctl.tick(0.1)
	var live: Dictionary = Instruments.ohmmeter(ctl, light + "/L", light + "/N")
	assert_true(not live["ok"], "B10 on -> refused")
	assert_eq(live["text"], "Pod napětím!")


func test_clamp_note_cancels_on_l_n_cable() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	ctl.set_appliance(k1, "kettle")
	ctl.tick(0.1)
	var m: Dictionary = Instruments.clamp_cable(ctl, _cable_between(ctl, Installation.PANEL_ID, k1))
	assert_eq(m["note"], "Proud tam i zpět teče stejným kabelem — kleště ukazují jen únik.")


## The traveller cable between the stair switch and the cross switch carries current on one core only.
func test_clamp_note_on_traveller_cable() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	assert_true(bool(ctl.device_state(ids["light"])["lit"]), "hallway light on")
	var m: Dictionary = Instruments.clamp_cable(ctl, _cable_between(ctl, ids["s1"], ids["s7"]))
	assert_true(float(m["value"]) > 0.2, "net current of the lamp: " + str(m["value"]))
	assert_eq(m["note"], "Proud se nevrací stejným kabelem — kleště ukazují proud v kabelu.")
