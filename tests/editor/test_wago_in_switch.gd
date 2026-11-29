extends TestCase
## WAGO in a switch box: PE and N pass through the switch to the light, like in a real installation.


func test_wago_allowed_in_switch_socket_light_not_elsewhere() -> void:
	var inst: Installation = Installation.new_default()
	for t: String in ["switch_1", "switch_6", "socket", "light", "junction_box"]:
		var pos: Vector2 = Vector2(2.0, 1.75) if t == "light" else Vector2(1.0, 0.0)
		var d: String = inst.add_device(t, pos)
		assert_true(d != "", t)
		assert_true(inst.add_wago(d, "wago_3") != "", "WAGO allowed in %s" % t)
		inst.remove_device(d)
	assert_true(inst.add_wago("nope", "wago_3") == "")


func test_light_through_switch_box_with_wago_lights_and_has_pe() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.insert_typical_panel()
	b.main_switch(false)
	var light: String = b.place("light", Vector2(4.8, 2.0))
	var sw: String = b.place("switch_1", Vector2(4.0, 4.4))
	var wpe: String = b.add_wago(sw)
	var wn: String = b.add_wago(sw)
	assert_true(wpe != "" and wn != "")
	var feed: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, sw)
	var to_light: String = b.cable("cyky_3x1_5", sw, light)
	var p: String = Installation.PANEL_ID
	assert_true(b.wire_cores(p, feed, "a", {"L": p + "/b10_1/out", "N": p + "/bar.N", "PE": p + "/bar.PE"}))
	assert_true(b.wire_cores(sw, feed, "b", {"L": sw + "/L", "N": wn, "PE": wpe}))
	assert_true(b.wire_cores(sw, to_light, "a", {"L": sw + "/1", "N": wn, "PE": wpe}))
	assert_true(b.wire_cores(light, to_light, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"}))
	b.main_switch(true)
	ctl.tick(0.1)
	assert_true(not bool(ctl.device_state(light)["lit"]), "switch starts off")
	ctl.toggle_switch(sw, 0)
	ctl.tick(0.1)
	assert_true(bool(ctl.device_state(light)["lit"]), "light on through the switch")
	ctl.sync()
	assert_eq(Diagnostics.conductor_of(ctl, light + "/PE"), "pe", "PE reaches the light through the WAGO")
