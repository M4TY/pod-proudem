extends TestCase
## "Proč to nefunguje?" diagnostics on the acceptance installation, broken through the controllers.


func _installed() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	assert_true(ids["ok"], "acceptance installation built")
	ctl.tick(0.1)
	return [ctl, ids]


func _cable_between(ctl: EditorController, from_id: String, to_id: String) -> String:
	for cid: String in ctl.inst.cables:
		var c: Cable = ctl.inst.cables[cid]
		if c.from_device == from_id and c.to_device == to_id:
			return cid
	return ""


## Disconnects a conductor end through the detail screen of `device_id` (main switch off meanwhile).
func _disconnect(ctl: EditorController, device_id: String, end_id: String) -> void:
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	ctl.open_detail(device_id)
	DetailController.new(ctl, device_id).click_connected_end(end_id)
	ctl.close_detail()
	assert_true(not ctl.inst.connections.has(end_id), "disconnected " + end_id)
	b.main_switch(true)
	ctl.tick(0.1)


func _name(ctl: EditorController, id: String) -> String:
	return CircuitBuilder.display_name(ctl.inst, id)


func _joined(lines: Array[String]) -> String:
	return " | ".join(lines)


func test_diagnose_working_light() -> void:
	var setup: Array = _installed()
	var light: String = (setup[1] as Dictionary)["light"]
	assert_eq(Diagnostics.explain(setup[0], light), ["Funguje."] as Array[String])


func test_diagnose_breaker_off() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	ctl.toggle_din("b10_1")
	ctl.tick(0.1)
	var lines: Array[String] = Diagnostics.explain(ctl, (setup[1] as Dictionary)["light"])
	assert_eq(lines[0], "Jistič B10 je vypnutý.", _joined(lines))


func test_diagnose_switch_open() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	ctl.toggle_switch(ids["s1"])
	ctl.tick(0.1)
	var lines: Array[String] = Diagnostics.explain(ctl, ids["light"])
	assert_true(lines[0].begins_with("Vypínač ") and lines[0].ends_with(" je rozepnutý — přepni ho."), _joined(lines))


func test_diagnose_cross_switch_names_one_of_three() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	ctl.toggle_switch(ids["s7"])
	ctl.tick(0.1)
	assert_true(not bool(ctl.device_state(ids["light"])["lit"]), "crossed switch turned the light off")
	var lines: Array[String] = Diagnostics.explain(ctl, ids["light"])
	var allowed: Array[String] = []
	for s: String in ["s1", "s7", "s2"]:
		allowed.append("%s je rozepnutý — přepni ho." % _name(ctl, ids[s]))
	assert_true(allowed.has(lines[0]), _joined(lines))


func test_diagnose_rcd_tripped() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	ctl.toggle_din("fi1")
	ctl.tick(0.1)
	var lines: Array[String] = Diagnostics.explain(ctl, (setup[1] as Dictionary)["k1"])
	assert_eq(lines[0], "Chránič vybavil — zapni ho.", _joined(lines))


func test_diagnose_main_switch_off() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	AcceptanceBuilder.new(ctl).main_switch(false)
	var lines: Array[String] = Diagnostics.explain(ctl, (setup[1] as Dictionary)["light"])
	assert_eq(lines[0], "Hlavní vypínač je vypnutý.", _joined(lines))


func test_diagnose_unwired_core_in_box() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var c_lt: String = _cable_between(ctl, ids["box"], ids["light"])
	_disconnect(ctl, ids["box"], c_lt + ".L/a")
	var lines: Array[String] = Diagnostics.explain(ctl, ids["light"])
	assert_eq(lines[0], "Fáze nedojde: nezapojená žíla L kabelu k %s (v %s)." \
		% [_name(ctl, ids["light"]), _name(ctl, ids["box"])], _joined(lines))
	assert_eq(lines[0], "Fáze nedojde: nezapojená žíla L kabelu k Světlo 1 (v Krabice 1).")


func test_diagnose_unwired_feed_names_panel_cable() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var c_feed: String = _cable_between(ctl, Installation.PANEL_ID, ids["box"])
	_disconnect(ctl, ids["box"], c_feed + ".L/b")
	var lines: Array[String] = Diagnostics.explain(ctl, ids["light"])
	assert_eq(lines[0], "Fáze nedojde: nezapojená žíla L kabelu k Rozvodnice (v Krabice 1).", _joined(lines))


func test_diagnose_unwired_core_at_light() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var c_lt: String = _cable_between(ctl, ids["box"], ids["light"])
	_disconnect(ctl, ids["light"], c_lt + ".L/b")
	var lines: Array[String] = Diagnostics.explain(ctl, ids["light"])
	assert_eq(lines, ["Fáze nedojde: nezapojená žíla L kabelu k Krabice 1 (v Světlo 1)."] as Array[String])


func test_diagnose_missing_neutral() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var c_lt: String = _cable_between(ctl, ids["box"], ids["light"])
	_disconnect(ctl, ids["light"], c_lt + ".N/b")
	var lines: Array[String] = Diagnostics.explain(ctl, ids["light"])
	assert_true(lines[0].begins_with("Nulový vodič nedojde"), _joined(lines))
	assert_eq(lines[0], "Nulový vodič nedojde: nezapojená žíla N kabelu k Krabice 1 (v Světlo 1).")


func test_diagnose_neutral_on_pe() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var box: String = ids["box"]
	var c_lt: String = _cable_between(ctl, box, ids["light"])
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	var wpe: String = ctl.inst.connections[c_lt + ".PE/a"]
	_disconnect(ctl, box, c_lt + ".N/a")
	b.main_switch(false)
	assert_true(b.wire(box, c_lt + ".N/a", wpe), "N core moved to the PE wago")
	b.main_switch(true)
	ctl.tick(0.1)
	assert_true(not bool(ctl.device_state("fi1")["closed"]), "RCD tripped on N-PE")
	var lines: Array[String] = Diagnostics.explain(ctl, ids["light"])
	assert_eq(lines[0], "Nulák je spojený s PE — chránič vybaví.", _joined(lines))


func test_diagnose_neutral_on_phase() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var box: String = ids["box"]
	var c_lt: String = _cable_between(ctl, box, ids["light"])
	var wsw: String = ctl.inst.connections[c_lt + ".L/a"]
	_disconnect(ctl, box, c_lt + ".N/a")
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	assert_true(b.wire(box, c_lt + ".N/a", wsw), "N core moved to the switched-phase wago")
	b.main_switch(true)
	ctl.tick(0.1)
	var lines: Array[String] = Diagnostics.explain(ctl, ids["light"])
	assert_eq(lines, ["Na svorce N je fáze — N musí vést na lištu N."] as Array[String])


func test_diagnose_appliance_off() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	ctl.set_appliance(k1, "lamp")
	ctl.tick(0.1)
	assert_eq(Diagnostics.explain(ctl, k1), ["Funguje."] as Array[String])
	ctl.set_tool(EditorTool.Tool.HAND)
	ctl.click(ctl.inst.devices[k1].position)
	ctl.tick(0.1)
	assert_eq(Diagnostics.explain(ctl, k1), ["Spotřebič je vypnutý — klikni Rukou na zásuvku."] as Array[String])


func test_diagnose_empty_socket_has_voltage() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k2: String = (setup[1] as Dictionary)["k2"]
	var lines: Array[String] = Diagnostics.explain(ctl, k2)
	assert_eq(lines.size(), 1, _joined(lines))
	var u: int = roundi(float(ctl.device_state(k2)["voltage"]))
	assert_eq(lines[0], "Zásuvka má %d V — připoj spotřebič." % u)


func test_diagnose_breaker_overloaded() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	ctl.set_appliance(k1, "lamp")
	ctl.tick(0.1)
	(ctl.sim.circuit.get_element("b16_1") as Breaker).heat = 0.6 * SimConstants.BREAKER_THERMAL_H
	var lines: Array[String] = Diagnostics.explain(ctl, k1)
	assert_eq(lines, ["Funguje.", "Jistič B16 je přetížený (teplo 60 %) — uber spotřebiče."] as Array[String])


func test_circuit_of() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	assert_eq(Diagnostics.circuit_of(ctl, ids["light"]), "b10_1")
	assert_eq(Diagnostics.circuit_of(ctl, ids["k3"]), "b16_1")
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	assert_eq(Diagnostics.circuit_of(ctl, ids["k1"]), "b16_1", "tripped breaker still identifies the circuit")
	var c_lt: String = _cable_between(ctl, ids["box"], ids["light"])
	_disconnect(ctl, ids["box"], c_lt + ".L/a")
	assert_eq(Diagnostics.circuit_of(ctl, ids["light"]), "", "unreachable light has no circuit")
