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


## Moves a connected conductor end to another point of the same device (main switch off meanwhile).
func _move(ctl: EditorController, device_id: String, end_id: String, point: String) -> void:
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	ctl.open_detail(device_id)
	DetailController.new(ctl, device_id).click_connected_end(end_id)
	ctl.close_detail()
	assert_true(b.wire(device_id, end_id, point), "moved %s to %s" % [end_id, point])
	b.main_switch(true)
	ctl.tick(0.1)


## Adds a switch_5 and a second light on its gang 2 (behind the hallway box). Returns {sw5, l2, w2}.
func _add_switch5_light(ctl: EditorController, ids: Dictionary) -> Dictionary:
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	var box: String = ids["box"]
	var sw5: String = b.place("switch_5", Vector2(4.0, 3.4))
	var l2: String = b.place("light", Vector2(4.0, 1.5))
	var w2: String = b.add_wago(box)
	var c5: String = b.cable("cyky_4x1_5", box, sw5)
	var cl2: String = b.cable("cyky_3x1_5", box, l2)
	var c_feed: String = _cable_between(ctl, Installation.PANEL_ID, box)
	var wl: String = ctl.inst.connections[c_feed + ".L/b"]
	var wn: String = ctl.inst.connections[c_feed + ".N/b"]
	var ok: bool = b.wire_cores(box, c5, "a", {"L1": wl, "L3": w2}) \
		and b.wire_cores(sw5, c5, "b", {"L1": sw5 + "/L", "L2": sw5 + "/1", "L3": sw5 + "/2"}) \
		and b.wire_cores(box, cl2, "a", {"L": w2, "N": wn}) \
		and b.wire_cores(l2, cl2, "b", {"L": l2 + "/L", "N": l2 + "/N"})
	assert_true(ok and sw5 != "" and l2 != "", "switch_5 + light 2 wired")
	b.main_switch(true)
	ctl.tick(0.1)
	return {"sw5": sw5, "l2": l2, "w2": w2}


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
	assert_eq(lines[0], "Chránič vybavil — najdi poruchu na okruzích za chráničem, pak ho zapni (nebo jsi ho vypnul či otestoval sám).", _joined(lines))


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


func test_diagnose_switch5_names_rocker() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var extra: Dictionary = _add_switch5_light(ctl, setup[1])
	var sentence: String = "%s — klapka 2 je rozepnutá — přepni ji." % _name(ctl, extra["sw5"])
	assert_eq(Diagnostics.explain(ctl, extra["l2"]), [sentence] as Array[String])
	ctl.toggle_switch(extra["sw5"], 0)  # the wrong rocker
	ctl.tick(0.1)
	assert_eq(Diagnostics.explain(ctl, extra["l2"]), [sentence] as Array[String], "still rocker 2")
	ctl.toggle_switch(extra["sw5"], 1)
	ctl.tick(0.1)
	assert_eq(Diagnostics.explain(ctl, extra["l2"]), ["Funguje."] as Array[String])


func test_diagnose_lights_in_series_not_working() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var extra: Dictionary = _add_switch5_light(ctl, ids)
	var c_lt: String = _cable_between(ctl, ids["box"], ids["light"])
	_move(ctl, ids["box"], c_lt + ".N/a", extra["w2"])
	var u1: int = roundi(float(ctl.device_state(ids["light"])["voltage"]))
	assert_true(u1 > 50 and u1 < 200, "half voltage %d" % u1)
	var l1_name: String = _name(ctl, ids["light"])
	var l2_name: String = _name(ctl, extra["l2"])
	assert_eq(Diagnostics.explain(ctl, ids["light"]), ["%s má jen %d V — je v sérii s prvkem %s: nulák jednoho vede na svorku L druhého." \
		% [l1_name, u1, l2_name]] as Array[String])
	var u2: int = roundi(float(ctl.device_state(extra["l2"])["voltage"]))
	assert_eq(Diagnostics.explain(ctl, extra["l2"]), ["%s má jen %d V — je v sérii s prvkem %s: nulák jednoho vede na svorku L druhého." \
		% [l2_name, u2, l1_name]] as Array[String])


func test_diagnose_faulty_appliance_trips_rcd() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	ctl.set_appliance(k1, "washer_faulty")
	ctl.tick(0.1)
	ctl.tick(0.1)
	assert_true(not bool(ctl.device_state("fi1")["closed"]), "RCD tripped by the faulty washer")
	var lines: Array[String] = Diagnostics.explain(ctl, k1)
	assert_eq(lines[0], "Chránič vybavil kvůli poruše spotřebiče v této zásuvce (průraz na kostru) — odpoj ho.", _joined(lines))
	assert_eq(Diagnostics.explain(ctl, (setup[1] as Dictionary)["k2"])[0], "Chránič vybavil — najdi poruchu na okruzích za chráničem, pak ho zapni (nebo jsi ho vypnul či otestoval sám).", "other sockets")


func test_diagnose_neutral_on_pe_without_rcd_on_circuit() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k3: String = (setup[1] as Dictionary)["k3"]
	var p: String = Installation.PANEL_ID + "/"
	# the hallway stays behind the RCD but will return its N past it: keep it off so the RCD stays in
	ctl.toggle_switch((setup[1] as Dictionary)["s1"])
	ctl.tick(0.1)
	# B16 and the N bar fed straight from the main switch, bypassing the RCD
	for link: Array in [["fi1/L_out", "b16_1/in", "hv1/L_out"], ["fi1/N_out", "bar.N", "hv1/N_out"]]:
		var jumper_end: String = ""
		for end: String in ctl.inst.connections:
			var other: String = end.get_slice("/", 0) + ("/b" if end.ends_with("/a") else "/a")
			if ctl.inst.connections[end] == p + str(link[0]) and ctl.inst.connections.get(other, "") == p + str(link[1]):
				jumper_end = end
		assert_true(jumper_end != "", "jumper %s found" % str(link))
		_move(ctl, Installation.PANEL_ID, jumper_end, p + str(link[2]))
	var c3: String = _cable_between(ctl, (setup[1] as Dictionary)["k2"], k3)
	_move(ctl, k3, c3 + ".PE/b", k3 + "/N")  # N joined to PE at k3, N bar still connected
	ctl.set_appliance(k3, "lamp")
	ctl.tick(0.1)
	assert_true(bool(ctl.device_state("fi1")["closed"]), "RCD not involved")
	assert_eq(Diagnostics.explain(ctl, k3), ["Funguje."] as Array[String], "no RCD on this circuit: the lamp works")
	_disconnect(ctl, k3, c3 + ".N/b")  # now the N terminal only reaches PE
	var lines: Array[String] = Diagnostics.explain(ctl, k3)
	assert_eq(lines[0], "Nulák je spojený s PE — patří na lištu N, ne na PE.", _joined(lines))


func test_diagnose_breaker_tripped_by_short() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var c3: String = _cable_between(ctl, ids["k2"], ids["k3"])
	_move(ctl, ids["k3"], c3 + ".N/b", ids["k3"] + "/L")
	assert_true(not bool(ctl.device_state("b16_1")["closed"]), "B16 tripped on the short")
	var lines: Array[String] = Diagnostics.explain(ctl, ids["k1"])
	assert_eq(lines[0], "Jistič B16 je vypnutý a za ním je zkrat. Najdi ho, než ho zapneš.", _joined(lines))


func test_diagnose_short_next_to_plugged_appliances() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	ctl.set_appliance(ids["k1"], "lamp")
	ctl.set_appliance(ids["k2"], "lamp")
	ctl.tick(0.1)
	var c3: String = _cable_between(ctl, ids["k2"], ids["k3"])
	_move(ctl, ids["k3"], c3 + ".N/b", ids["k3"] + "/L")
	assert_true(not bool(ctl.device_state("b16_1")["closed"]), "B16 tripped on the short")
	for k: String in ["k1", "k2", "k3"]:
		var lines: Array[String] = Diagnostics.explain(ctl, ids[k])
		assert_eq(lines[0], "Jistič B16 je vypnutý a za ním je zkrat. Najdi ho, než ho zapneš.", k + ": " + _joined(lines))


func test_diagnose_neutral_on_closed_switched_leg() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var extra: Dictionary = _add_switch5_light(ctl, ids)
	ctl.toggle_switch(extra["sw5"], 1)  # light 2 on
	ctl.tick(0.1)
	var c_lt: String = _cable_between(ctl, ids["box"], ids["light"])
	_move(ctl, ids["box"], c_lt + ".N/a", extra["w2"])
	assert_eq(Diagnostics.explain(ctl, ids["light"]), ["Nulák prvku %s vede na fázi (svorku L prvku %s)." \
		% [_name(ctl, ids["light"]), _name(ctl, extra["l2"])]] as Array[String])
	assert_eq(Diagnostics.explain(ctl, extra["l2"]), ["Funguje."] as Array[String])


## A light behind one switch on B10 wired like a single switch: box L to `in_point`, the switch output
## from `out_point` back to the light. Returns {light, sw}.
func _single_style_switch(ctl: EditorController, type_id: String, in_point: String, out_point: String) -> Dictionary:
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.insert_typical_panel()
	b.main_switch(false)
	var box: String = b.place("junction_box", Vector2(5.5, 1.0))
	var light: String = b.place("light", Vector2(4.8, 2.0))
	var sw: String = b.place(type_id, Vector2(4.0, 4.4))
	var wl: String = b.add_wago(box)
	var wn: String = b.add_wago(box)
	var wpe: String = b.add_wago(box)
	var wsw: String = b.add_wago(box)
	var p: String = Installation.PANEL_ID
	var cf: String = b.cable("cyky_3x1_5", p, box)
	var cs: String = b.cable("cyky_3x1_5", box, sw)
	var cl: String = b.cable("cyky_3x1_5", box, light)
	var ok: bool = b.wire_cores(p, cf, "a", {"L": p + "/b10_1/out", "N": p + "/bar.N", "PE": p + "/bar.PE"}) \
		and b.wire_cores(box, cf, "b", {"L": wl, "N": wn, "PE": wpe}) \
		and b.wire_cores(box, cs, "a", {"L": wl, "N": wsw}) \
		and b.wire_cores(sw, cs, "b", {"L": sw + "/" + in_point, "N": sw + "/" + out_point}) \
		and b.wire_cores(box, cl, "a", {"L": wsw, "N": wn, "PE": wpe}) \
		and b.wire_cores(light, cl, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"})
	assert_true(ok, "single-style hookup wired")
	b.main_switch(true)
	ctl.tick(0.1)
	return {"light": light, "sw": sw}


## Each switch position must give the same miswiring sentence; never "přepni ho".
func _assert_miswired(ctl: EditorController, rig: Dictionary, expected: String) -> void:
	for i: int in 2:
		assert_true(not bool(ctl.device_state(rig["light"])["lit"]), "the light never shines")
		var lines: Array[String] = Diagnostics.explain(ctl, rig["light"])
		assert_eq(lines[0], expected, _joined(lines))
		assert_true(not _joined(lines).contains("přepni"), _joined(lines))
		ctl.toggle_switch(rig["sw"])
		ctl.tick(0.1)


func test_diagnose_stair_switch_wired_as_single() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var rig: Dictionary = _single_style_switch(ctl, "switch_6", "1", "2")
	_assert_miswired(ctl, rig, "%s je zapojený špatně — přívod patří na svorku C (společnou)." % _name(ctl, rig["sw"]))


func test_diagnose_cross_switch_wired_as_single() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var rig: Dictionary = _single_style_switch(ctl, "switch_7", "A1", "A2")
	_assert_miswired(ctl, rig, "%s je zapojený špatně — křížový vypínač propojuje A1/A2 s B1/B2 — zkontroluj zapojení." \
		% _name(ctl, rig["sw"]))


func test_diagnose_light_shines_with_l_n_swapped() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var light: String = ids["light"]
	var c_lt: String = _cable_between(ctl, ids["box"], light)
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	ctl.open_detail(light)
	var dc: DetailController = DetailController.new(ctl, light)
	dc.click_connected_end(c_lt + ".L/b")
	dc.click_connected_end(c_lt + ".N/b")
	ctl.close_detail()
	assert_true(b.wire(light, c_lt + ".L/b", light + "/N") and b.wire(light, c_lt + ".N/b", light + "/L"), "L and N swapped")
	b.main_switch(true)
	ctl.tick(0.1)
	assert_true(bool(ctl.device_state(light)["lit"]), "the light shines")
	var lines: Array[String] = Diagnostics.explain(ctl, light)
	assert_eq(lines[0], "Svítí, ale L a N jsou na svorkách prohozené — fáze má být na L.", _joined(lines))


func test_diagnose_socket_works_with_l_n_swapped() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var k3: String = ids["k3"]
	var c3: String = _cable_between(ctl, ids["k2"], k3)
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	ctl.open_detail(k3)
	var dc: DetailController = DetailController.new(ctl, k3)
	dc.click_connected_end(c3 + ".L/b")
	dc.click_connected_end(c3 + ".N/b")
	ctl.close_detail()
	assert_true(b.wire(k3, c3 + ".L/b", k3 + "/N") and b.wire(k3, c3 + ".N/b", k3 + "/L"), "L and N swapped")
	b.main_switch(true)
	ctl.set_appliance(k3, "kettle")
	ctl.tick(0.1)
	var lines: Array[String] = Diagnostics.explain(ctl, k3)
	assert_eq(lines[0], "Zásuvka funguje, ale L a N jsou prohozené — fáze má být na L.", _joined(lines))
