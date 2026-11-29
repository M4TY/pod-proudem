extends TestCase
## Revision technician's measurements: loop impedance, insulation resistance, RCD test.


## [ctl, id of the first kitchen socket "k1"].
func _installed() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	assert_true(ids["ok"], ctl.message)
	ctl.tick(0.1)
	return [ctl, ids["k1"]]


## A breaker of `breaker_type` fed straight from the main switch output (not behind the RCD) and one
## socket on it over a cable of `cable_type` laid along `path`; N from the main switch, PE from the bar.
## Returns the socket id.
func _side_circuit(ctl: EditorController, breaker_type: String, cable_type: String, path: PackedVector2Array) -> String:
	var inst: Installation = ctl.inst
	var p: String = Installation.PANEL_ID + "/"
	var br: String = inst.add_din(breaker_type)
	var j: String = inst.add_jumper(Catalog.COLOR_L)
	assert_eq(inst.connect_wire(j + "/a", p + "hv1/L_out"), "")
	assert_eq(inst.connect_wire(j + "/b", p + br + "/in"), "")
	var s: String = inst.add_device("socket", Vector2(4.2, 0.0))
	assert_true(not s.is_empty(), "socket placed")
	var c: String = inst.add_cable(cable_type, Installation.PANEL_ID, s, path)
	assert_eq(inst.connect_wire(c + ".L/a", p + br + "/out"), "")
	assert_eq(inst.connect_wire(c + ".N/a", p + "hv1/N_out"), "")
	assert_eq(inst.connect_wire(c + ".PE/a", p + "bar.PE"), "")
	assert_eq(inst.connect_wire(c + ".L/b", s + "/L"), "")
	assert_eq(inst.connect_wire(c + ".N/b", s + "/N"), "")
	assert_eq(inst.connect_wire(c + ".PE/b", s + "/PE"), "")
	ctl.tick(0.1)
	return s


func _rcd_closed(ctl: EditorController, id: String) -> bool:
	ctl.sync()
	return (ctl.sim.circuit.get_element(id) as Rcd).closed


func _has_rcd_trip(ctl: EditorController, id: String) -> bool:
	for ev: SimEvent in ctl.events:
		if ev.type == SimEvent.Type.RCD_TRIP and ev.element_id == id:
			return true
	return false


func test_loop_ok_on_kitchen_socket() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	var r: Dictionary = Revision.loop_impedance(ctl, k1 + "/L", k1 + "/PE")
	assert_true(r["ok"], str(r))
	assert_true(r["pass"], str(r))
	assert_true(float(r["value"]) > 0.4 and float(r["value"]) < 2.88, "Zs %s" % r["value"])
	assert_true(str(r["verdict"]).contains("B16"), r["verdict"])


func test_loop_fails_on_long_thin_circuit() -> void:
	var ctl: EditorController = _installed()[0]
	var path: PackedVector2Array = PackedVector2Array([Vector2(8.0, 4.0), Vector2(28.0, 4.0), Vector2(28.0, 14.0),
		Vector2(8.0, 14.0), Vector2(8.0, 24.0), Vector2(28.0, 24.0), Vector2(28.0, 0.0)])
	var s: String = _side_circuit(ctl, "breaker_c20", "cyky_3x1_5", path)
	var c: Cable = ctl.inst.cables[ctl.inst.connections.find_key(s + "/L").get_slice(".", 0)]
	assert_true(c.length(ctl.inst) >= 60.0, "cable %s m" % c.length(ctl.inst))
	var r: Dictionary = Revision.loop_impedance(ctl, s + "/L", s + "/PE")
	assert_true(r["ok"], str(r))
	assert_true(not r["pass"], str(r))
	assert_true(str(r["verdict"]).contains("nevypnul"), r["verdict"])


func test_loop_without_pe() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	for end: String in ctl.inst.connections.keys():
		if ctl.inst.connections[end] == k1 + "/PE":
			ctl.inst.disconnect_wire(end)
	ctl.tick(0.1)
	var r: Dictionary = Revision.loop_impedance(ctl, k1 + "/L", k1 + "/PE")
	assert_true(not r["ok"], str(r))
	assert_true(not r["pass"], str(r))
	assert_true(str(r["text"]).contains("PE není připojené"), r["text"])
	assert_true(not str(r["verdict"]).contains("chránič"), r["verdict"])


func test_loop_second_probe_on_n_refused() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	var r: Dictionary = Revision.loop_impedance(ctl, k1 + "/L", k1 + "/N")
	assert_true(not r["ok"], str(r))
	assert_true(str(r["text"]).contains("na PE"), r["text"])


func test_loop_assesses_nearest_breaker() -> void:
	var ctl: EditorController = _installed()[0]
	var inst: Installation = ctl.inst
	var p: String = Installation.PANEL_ID + "/"
	var b32: String = inst.add_din("breaker_b32")
	var b16: String = inst.add_din("breaker_b16")
	for link: Array in [[p + "hv1/L_out", p + b32 + "/in"], [p + b32 + "/out", p + b16 + "/in"]]:
		var j: String = inst.add_jumper(Catalog.COLOR_L)
		assert_eq(inst.connect_wire(j + "/a", link[0]), "")
		assert_eq(inst.connect_wire(j + "/b", link[1]), "")
	var s: String = inst.add_device("socket", Vector2(4.2, 0.0))
	assert_true(not s.is_empty(), "socket placed")
	var c: String = inst.add_cable("cyky_3x2_5", Installation.PANEL_ID, s, PackedVector2Array())
	for pair: Array in [[c + ".L/a", p + b16 + "/out"], [c + ".N/a", p + "hv1/N_out"], [c + ".PE/a", p + "bar.PE"],
			[c + ".L/b", s + "/L"], [c + ".N/b", s + "/N"], [c + ".PE/b", s + "/PE"]]:
		assert_eq(inst.connect_wire(pair[0], pair[1]), "")
	ctl.tick(0.1)
	var r: Dictionary = Revision.loop_impedance(ctl, s + "/L", s + "/PE")
	assert_true(r["ok"], str(r))
	assert_true(str(r["verdict"]).contains("B16"), r["verdict"])
	assert_true(not str(r["verdict"]).contains("B32"), r["verdict"])


func test_loop_refuses_dead() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	var r: Dictionary = Revision.loop_impedance(ctl, k1 + "/L", k1 + "/PE")
	assert_true(not r["ok"])
	assert_true(str(r["text"]).contains("Bez napětí"), r["text"])


func test_insulation_ok_and_faulty() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	var r: Dictionary = Revision.insulation(ctl, k1 + "/L", k1 + "/PE")
	assert_true(r["ok"], str(r))
	assert_true(r["pass"], str(r))
	assert_eq(r["text"], "> 999 MΩ")
	ctl.set_appliance(k1, "washer_faulty")
	ctl.tick(0.1)
	var bad: Dictionary = Revision.insulation(ctl, k1 + "/L", k1 + "/PE")
	assert_true(bad["ok"], str(bad))
	assert_true(not bad["pass"], str(bad))
	assert_true(float(bad["value"]) < Revision.INSULATION_MIN)


func test_insulation_healthy_appliance_passes() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	ctl.set_appliance(k1, "kettle")
	ctl.tick(0.1)
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	var r: Dictionary = Revision.insulation(ctl, k1 + "/L", k1 + "/PE")
	assert_true(r["ok"], str(r))
	assert_true(r["pass"], str(r))
	assert_eq(r["text"], "> 999 MΩ")


func test_insulation_faulty_reads_fault_resistance() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	ctl.set_appliance(k1, "washer_faulty")
	ctl.tick(0.1)
	var r: Dictionary = Revision.insulation(ctl, k1 + "/L", k1 + "/PE")
	assert_true(not r["pass"], str(r))
	assert_near(float(r["value"]), 2000.0, 50.0, str(r))


func test_insulation_neutral_on_pe_bar_fails() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	var n_end: String = ""
	for end: String in ctl.inst.connections:
		if ctl.inst.connections[end] == "panel/bar.N" and ctl.inst.connections.get(end.trim_suffix("/a") + "/b", "") == k1 + "/N":
			n_end = end
	assert_true(not n_end.is_empty(), "kitchen feed N core found")
	ctl.inst.disconnect_wire(n_end)
	assert_eq(ctl.inst.connect_wire(n_end, "panel/bar.PE"), "")
	ctl.tick(0.1)
	var r: Dictionary = Revision.insulation(ctl, k1 + "/N", k1 + "/PE")
	assert_true(r["ok"], str(r))
	assert_true(not r["pass"], str(r))
	assert_true(float(r["value"]) < 1.0, str(r))


func test_insulation_refuses_live() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	var r: Dictionary = Revision.insulation(ctl, k1 + "/L", k1 + "/PE")
	assert_true(not r["ok"])
	assert_true(not r["pass"])


func test_rcd_test_trips_real_rcd() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	var r: Dictionary = Revision.rcd_test(ctl, k1 + "/L", k1 + "/PE")
	assert_true(r["ok"], str(r))
	assert_true(r["pass"], str(r))
	assert_eq(r["text"], "Vybavil za 25 ms")
	assert_true(float(r["touch_voltage"]) < Revision.TOUCH_VOLTAGE_LIMIT)
	assert_true(not _rcd_closed(ctl, "fi1"), "RCD tripped in the live simulation")
	assert_true(_has_rcd_trip(ctl, "fi1"), "RCD_TRIP recorded")
	ctl.tick(0.1)
	assert_true(not ctl.device_state("fi1")["closed"], "stays tripped after a tick")


func test_rcd_test_without_pe() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	for end: String in ctl.inst.connections.keys():
		if ctl.inst.connections[end] == k1 + "/PE":
			ctl.inst.disconnect_wire(end)
	ctl.tick(0.1)
	var r: Dictionary = Revision.rcd_test(ctl, k1 + "/L", k1 + "/PE")
	assert_true(not r["pass"], str(r))
	assert_true(str(r["text"]).contains("PE"), r["text"])
	assert_true(_rcd_closed(ctl, "fi1"), "RCD stays on")
	assert_true(not _has_rcd_trip(ctl, "fi1"))


func test_rcd_test_not_behind_rcd() -> void:
	var ctl: EditorController = _installed()[0]
	var s: String = _side_circuit(ctl, "breaker_b16", "cyky_3x2_5", PackedVector2Array())
	var r: Dictionary = Revision.rcd_test(ctl, s + "/L", s + "/PE")
	assert_true(not r["pass"], str(r))
	assert_true(str(r["text"]).contains("není za chráničem"), r["text"])
	assert_true(_rcd_closed(ctl, "fi1"))


func test_rcd_test_rcbo() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var rb: String = inst.add_din("rcbo_b16")
	var p: String = "panel/"
	var nw: String = p + inst.add_wago("panel", "wago_3")
	for link: Array in [[p + "hv1/L_out", p + rb + "/L_in", Catalog.COLOR_L], [p + "hv1/N_out", p + rb + "/N_in", Catalog.COLOR_N],
			[p + rb + "/N_out", nw, Catalog.COLOR_N]]:
		var j: String = inst.add_jumper(link[2])
		assert_eq(inst.connect_wire(j + "/a", link[0]), "")
		assert_eq(inst.connect_wire(j + "/b", link[1]), "")
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	for pair: Array in [[c + ".L/a", p + rb + "/L_out"], [c + ".N/a", nw], [c + ".PE/a", p + "bar.PE"],
			[c + ".L/b", s + "/L"], [c + ".N/b", s + "/N"], [c + ".PE/b", s + "/PE"]]:
		assert_eq(inst.connect_wire(pair[0], pair[1]), "")
	var ctl: EditorController = EditorController.new(inst)
	ctl.tick(0.1)
	var r: Dictionary = Revision.rcd_test(ctl, s + "/L", s + "/PE")
	assert_true(r["pass"], str(r))
	assert_true(not _rcd_closed(ctl, rb), "RCBO tripped")
	assert_true(_rcd_closed(ctl, "fi1"), "main RCD holds")
	assert_true(_has_rcd_trip(ctl, rb))
	assert_true(not _has_rcd_trip(ctl, "fi1"))


func test_rcd_test_current_returns_through_rcd() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	var pe_end: String = ""
	for end: String in ctl.inst.connections:
		if ctl.inst.connections[end] == "panel/bar.PE" and ctl.inst.connections.get(end.trim_suffix("/a") + "/b", "") == k1 + "/PE":
			pe_end = end
	assert_true(not pe_end.is_empty(), "kitchen feed PE core found")
	ctl.inst.disconnect_wire(pe_end)
	assert_eq(ctl.inst.connect_wire(pe_end, "panel/bar.N"), "")
	ctl.tick(0.1)
	var r: Dictionary = Revision.rcd_test(ctl, k1 + "/L", k1 + "/PE")
	assert_true(r["ok"], str(r))
	assert_true(not r["pass"], str(r))
	assert_true(str(r["text"]).contains("vrací přes chránič"), r["text"])
	assert_true(_rcd_closed(ctl, "fi1"), "RCD stays on")
	assert_true(not _has_rcd_trip(ctl, "fi1"))


func test_rcd_test_second_probe_on_n_refused() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	var r: Dictionary = Revision.rcd_test(ctl, k1 + "/L", k1 + "/N")
	assert_true(not r["ok"], str(r))
	assert_true(not r["pass"], str(r))
	assert_true(str(r["text"]).contains("na PE"), r["text"])
	assert_true(not str(r["text"]).contains("vrací"), r["text"])
	assert_true(_rcd_closed(ctl, "fi1"), "RCD stays on")
	assert_true(not _has_rcd_trip(ctl, "fi1"))


func test_pe_as_first_probe_refused() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = setup[1]
	var loop: Dictionary = Revision.loop_impedance(ctl, k1 + "/PE", k1 + "/L")
	assert_true(str(loop["text"]).contains("První hrot"), loop["text"])
	var rcd: Dictionary = Revision.rcd_test(ctl, k1 + "/PE", k1 + "/L")
	assert_true(str(rcd["text"]).contains("První hrot"), rcd["text"])
	assert_true(_rcd_closed(ctl, "fi1"))
