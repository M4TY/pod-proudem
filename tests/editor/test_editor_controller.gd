extends TestCase

var ctl: EditorController


func _new() -> EditorController:
	return EditorController.new(Installation.new_default())


func _wire(inst: Installation, cable_id: String, from_points: Dictionary, to_points: Dictionary) -> void:
	for core: String in from_points:
		assert_eq(inst.connect_wire(cable_id + "." + core + "/a", from_points[core]), "")
	for core: String in to_points:
		assert_eq(inst.connect_wire(cable_id + "." + core + "/b", to_points[core]), "")


## Hallway: typical panel, switch_1 on the top wall, light on the ceiling, wired.
func _lit_hallway() -> Array[String]:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var sw: String = inst.add_device("switch_1", Vector2(4.5, 0.0))
	var lt: String = inst.add_device("light", Vector2(4.7, 1.0))
	var c1: String = inst.add_cable("cyky_3x1_5", "panel", sw, PackedVector2Array())
	_wire(inst, c1, {"L": "panel/b10_1/out"}, {"L": sw + "/L"})
	var c2: String = inst.add_cable("cyky_3x1_5", sw, lt, PackedVector2Array())
	_wire(inst, c2, {"L": sw + "/1"}, {"L": lt + "/L"})
	var c3: String = inst.add_cable("cyky_3x1_5", "panel", lt, PackedVector2Array())
	_wire(inst, c3, {"N": "panel/bar.N", "PE": "panel/bar.PE"}, {"N": lt + "/N", "PE": lt + "/PE"})
	ctl = EditorController.new(inst)
	return [sw, lt]


func test_place_socket_on_wall() -> void:
	ctl = _new()
	ctl.set_tool(EditorController.Tool.PLACE, "socket")
	ctl.click(Vector2(1.03, 0.1))
	assert_eq(ctl.inst.devices.size(), 2)
	assert_eq(ctl.message, "")


func test_place_off_wall_rejected() -> void:
	ctl = _new()
	ctl.set_tool(EditorController.Tool.PLACE, "socket")
	ctl.click(Vector2(2.0, 1.7))
	assert_eq(ctl.inst.devices.size(), 1)
	assert_true(ctl.message != "")
	ctl.click(Vector2(1.0, 0.0))
	assert_eq(ctl.message, "", "cleared by success")


func test_place_light_on_ceiling() -> void:
	ctl = _new()
	ctl.set_tool(EditorController.Tool.PLACE, "light")
	assert_true(ctl.hover(Vector2(2.0, 1.7))["ok"])
	ctl.click(Vector2(2.0, 1.7))
	assert_eq(ctl.inst.devices.size(), 2)
	ctl.click(Vector2(9.0, 9.0))
	assert_eq(ctl.inst.devices.size(), 2)
	assert_true(ctl.message != "")


func _socket_ctl() -> String:
	ctl = _new()
	return ctl.inst.add_device("socket", Vector2(1.0, 0.0))


func test_draw_cable_between_devices() -> void:
	var s: String = _socket_ctl()
	ctl.set_tool(EditorController.Tool.CABLE, "cyky_3x2_5")
	ctl.click(Vector2(5.5, 4.0))
	assert_eq(ctl.cable_from, "panel")
	ctl.click(Vector2(5.0, 2.0))
	assert_eq(ctl.cable_draft.size(), 1)
	ctl.click(Vector2(1.0, 0.0))
	assert_eq(ctl.inst.cables.size(), 1)
	var c: Cable = ctl.inst.cables.values()[0]
	assert_eq(c.to_device, s)
	assert_eq(c.path, PackedVector2Array([Vector2(5.0, 2.0)]))
	assert_eq(ctl.cable_from, "")


func test_cable_must_start_at_device() -> void:
	_socket_ctl()
	ctl.set_tool(EditorController.Tool.CABLE, "cyky_3x2_5")
	ctl.click(Vector2(2.0, 2.0))
	assert_eq(ctl.cable_from, "")
	assert_true(ctl.message != "")


func test_cancel_cable() -> void:
	_socket_ctl()
	ctl.set_tool(EditorController.Tool.CABLE, "cyky_3x2_5")
	ctl.click(Vector2(5.5, 4.0))
	ctl.click(Vector2(5.0, 2.0))
	ctl.cancel()
	assert_eq(ctl.cable_from, "")
	assert_eq(ctl.cable_draft.size(), 0)
	assert_eq(ctl.inst.cables.size(), 0)


func test_hand_toggles_switch_and_rebuild_keeps_state() -> void:
	var ids: Array[String] = _lit_hallway()
	ctl.tick(0.1)
	assert_true(not ctl.device_state(ids[1])["lit"])
	ctl.set_tool(EditorController.Tool.HAND)
	ctl.click(Vector2(4.5, 0.0))
	ctl.tick(0.1)
	assert_true(ctl.device_state(ids[1])["lit"], "lit after switch")
	assert_near(ctl.device_state(ids[1])["voltage"], 230.0, 5.0)
	ctl.set_tool(EditorController.Tool.PLACE, "socket")
	ctl.click(Vector2(5.5, 2.0))
	ctl.tick(0.1)
	assert_true(ctl.device_state(ids[1])["lit"], "still lit after rebuild")


func test_toggle_switch_gang() -> void:
	ctl = _new()
	var sw: String = ctl.inst.add_device("switch_5", Vector2(1.0, 0.0))
	ctl.toggle_switch(sw, 1)
	var el: SwitchElement = ctl.sim.circuit.get_element(sw) as SwitchElement
	assert_true(el.state[1] and not el.state[0])


func test_hand_toggles_appliance_and_selects() -> void:
	var s: String = _socket_ctl()
	ctl.set_appliance(s, "kettle")
	ctl.set_tool(EditorController.Tool.HAND)
	ctl.click(Vector2(1.0, 0.0))
	var l: Load = ctl.sim.circuit.get_element(s + ".appliance") as Load
	assert_true(not l.on)
	ctl.tick(0.1)
	assert_true(not ctl.device_state(s)["appliance_on"])
	assert_eq(ctl.selected, s)
	ctl.click(Vector2(3.0, 3.0))
	assert_eq(ctl.selected, "")


func test_delete_cable_by_click_near_line() -> void:
	var s: String = _socket_ctl()
	ctl.inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array([Vector2(5.0, 2.0)]))
	ctl.set_tool(EditorController.Tool.DELETE)
	assert_eq(ctl.cable_at(Vector2(5.1, 2.0)), "c1")
	assert_eq(ctl.cable_at(Vector2(3.0, 3.0)), "")
	ctl.click(Vector2(5.1, 2.0))
	assert_eq(ctl.inst.cables.size(), 0)
	assert_eq(ctl.inst.devices.size(), 2)
	ctl.click(Vector2(1.0, 0.0))
	assert_eq(ctl.inst.devices.size(), 1)
	ctl.click(Vector2(5.5, 4.0))
	assert_eq(ctl.inst.devices.size(), 1)
	assert_true(ctl.message != "")


func test_cable_state_colors() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	inst.devices[s].appliance = "kettle"
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	ctl = EditorController.new(inst)
	ctl.tick(0.1)
	assert_eq(ctl.cable_state(c), EditorController.CableState.DEAD, "unconnected")
	_wire(inst, c, {"L": "panel/b16_1/out", "N": "panel/bar.N", "PE": "panel/bar.PE"},
		{"L": s + "/L", "N": s + "/N", "PE": s + "/PE"})
	ctl.tick(0.1)
	assert_eq(ctl.cable_state(c), EditorController.CableState.LIVE)
	assert_eq(ctl.device_state(s)["appliance_on"], true)
	assert_near(ctl.device_state(s)["current"], 9.4, 0.3)
	ctl.toggle_din("hv1")
	ctl.tick(0.1)
	assert_eq(ctl.cable_state(c), EditorController.CableState.DEAD, "main switch off")


func test_cable_state_warm_on_three_appliances() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var jb: String = inst.add_device("junction_box", Vector2(3.0, 0.0))
	var wl: String = jb + "/" + inst.add_wago(jb, "wago_5")
	var wn: String = jb + "/" + inst.add_wago(jb, "wago_5")
	var feed: String = inst.add_cable("cyky_3x2_5", "panel", jb, PackedVector2Array())
	_wire(inst, feed, {"L": "panel/b16_1/out", "N": "panel/bar.N"}, {"L": wl, "N": wn})
	for i: int in 3:
		var s: String = inst.add_device("socket", Vector2(1.0 + i * 0.5, 0.0))
		inst.devices[s].appliance = ["kettle", "heater", "washer"][i]
		var c: String = inst.add_cable("cyky_3x2_5", jb, s, PackedVector2Array())
		_wire(inst, c, {"L": wl, "N": wn}, {"L": s + "/L", "N": s + "/N"})
	ctl = EditorController.new(inst)
	ctl.tick(0.0)
	assert_eq(ctl.cable_state(feed), EditorController.CableState.WARM)


func test_toggle_din_main_switch_kills_everything() -> void:
	var ids: Array[String] = _lit_hallway()
	ctl.toggle_switch(ids[0])
	ctl.tick(0.1)
	assert_true(ctl.device_state(ids[1])["lit"])
	ctl.toggle_din("hv1")
	ctl.tick(0.1)
	assert_true(not ctl.device_state(ids[1])["lit"])
	assert_true(not ctl.device_state("hv1")["closed"])
	assert_near(ctl.device_state(ids[1])["voltage"], 0.0, 1.0)
	ctl.toggle_din("hv1")
	ctl.tick(0.1)
	assert_true(ctl.device_state("hv1")["closed"])
	assert_true(ctl.device_state(ids[1])["lit"])


func test_toggle_breaker_and_rcd() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	ctl = EditorController.new(inst)
	ctl.toggle_din("b10_1")
	assert_true(not ctl.device_state("b10_1")["closed"])
	assert_true(ctl.device_state("b10_1").has("heat"))
	ctl.toggle_din("b10_1")
	assert_true(ctl.device_state("b10_1")["closed"])
	ctl.toggle_din("fi1")
	assert_true(not ctl.device_state("fi1")["closed"])


func test_events_capped_and_pause() -> void:
	var s: String = _socket_ctl()
	ctl.paused = true
	ctl.tick(1.0)
	assert_near(ctl.sim.time, 0.0, 1e-9)
	ctl.paused = false
	ctl.speed = 2.0
	ctl.tick(1.0)
	assert_near(ctl.sim.time, 2.0, 1e-6)
	assert_true(ctl.events.size() <= 50 and s != "")
	ctl.open_detail("panel")
	assert_eq(ctl.detail_device, "panel")
