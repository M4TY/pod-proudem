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


## Feed cable (panel -> junction box, given cable type) loaded by three appliances (26 A).
func _three_appliances(feed_type: String) -> String:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var jb: String = inst.add_device("junction_box", Vector2(3.0, 0.0))
	var wl: String = jb + "/" + inst.add_wago(jb, "wago_5")
	var wn: String = jb + "/" + inst.add_wago(jb, "wago_5")
	var feed: String = inst.add_cable(feed_type, "panel", jb, PackedVector2Array())
	_wire(inst, feed, {"L": "panel/b16_1/out", "N": "panel/bar.N"}, {"L": wl, "N": wn})
	for i: int in 3:
		var s: String = inst.add_device("socket", Vector2(1.0 + i * 0.5, 0.0))
		inst.devices[s].appliance = ["kettle", "heater", "washer"][i]
		var c: String = inst.add_cable("cyky_3x2_5", jb, s, PackedVector2Array())
		_wire(inst, c, {"L": wl, "N": wn}, {"L": s + "/L", "N": s + "/N"})
	ctl = EditorController.new(inst)
	return feed


func test_cable_state_warm_on_three_appliances() -> void:
	var feed: String = _three_appliances("cyky_3x2_5")
	ctl.tick(0.0)
	assert_eq(ctl.cable_state(feed), EditorController.CableState.WARM)


func test_cable_state_over_when_current_exceeds_iz() -> void:
	var feed: String = _three_appliances("cyky_3x1_5")  # 26 A > Iz 19.5 A
	ctl.tick(0.0)
	assert_eq(ctl.cable_state(feed), EditorController.CableState.OVER)


func test_cable_state_over_when_damaged() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	_wire(inst, c, {"L": "panel/b16_1/out", "N": "panel/bar.N"}, {"L": s + "/L", "N": s + "/N"})
	ctl = EditorController.new(inst)
	ctl.tick(0.0)
	assert_eq(ctl.cable_state(c), EditorController.CableState.LIVE)
	(ctl.sim.circuit.get_element(c + ".L") as Conductor).damaged = true
	assert_eq(ctl.cable_state(c), EditorController.CableState.OVER)


func test_din_current_and_heat_under_load() -> void:
	_three_appliances("cyky_3x2_5")
	ctl.tick(0.0)
	assert_near(ctl.device_state("hv1")["current"], 26.0, 1.5)
	assert_near(ctl.device_state("b16_1")["current"], 26.0, 1.5)
	assert_near(ctl.device_state("fi1")["current"], 26.0, 1.5)
	assert_near(ctl.device_state("b10_1")["current"], 0.0, 1e-6)
	assert_near(ctl.device_state("b16_1")["heat"], 0.0, 1e-9)
	ctl.tick(1.0)
	assert_true(ctl.device_state("b16_1")["heat"] > 0.0, "overloaded breaker heats")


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


func test_events_capped_keeps_newest() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	_wire(inst, c, {"L": "panel/b16_1/out", "N": "panel/bar.N"}, {"L": s + "/L", "N": s + "/L"})
	ctl = EditorController.new(inst)
	for i: int in 60:  # each round: short trips the breaker, then reclose
		ctl.tick(0.1)
		ctl.toggle_din("b16_1")
	assert_eq(ctl.events.size(), 50)
	assert_near(ctl.events[0].time, 1.0, 0.05)  # events 0..9 dropped
	assert_near(ctl.events[49].time, 5.9, 0.05)


func test_pause_and_speed() -> void:
	ctl = _new()
	ctl.paused = true
	ctl.tick(1.0)
	assert_near(ctl.sim.time, 0.0, 1e-9)
	ctl.paused = false
	ctl.speed = 2.0
	ctl.tick(1.0)
	assert_near(ctl.sim.time, 2.0, 1e-6)
	ctl.open_detail("panel")
	assert_eq(ctl.detail_device, "panel")


func test_cable_tool_without_type_rejected() -> void:
	ctl = _new()
	ctl.set_tool(EditorController.Tool.CABLE)
	ctl.click(Vector2(5.5, 4.0))
	assert_eq(ctl.cable_from, "")
	assert_true(ctl.message != "")


func test_delete_selected_device_cancels_draft() -> void:
	var s: String = _socket_ctl()
	ctl.set_tool(EditorController.Tool.CABLE, "cyky_3x2_5")
	ctl.click(Vector2(1.0, 0.0))
	assert_eq(ctl.cable_from, s)
	ctl.selected = s
	ctl.delete_selected()
	assert_true(not ctl.inst.devices.has(s))
	assert_eq(ctl.cable_from, "")
	assert_eq(ctl.cable_draft.size(), 0)
	assert_eq(ctl.selected, "")
	ctl.click(Vector2(5.5, 4.0))
	assert_eq(ctl.cable_from, "panel", "new cable can start")


func test_delete_selected_cable_and_panel_refused() -> void:
	var s: String = _socket_ctl()
	var c: String = ctl.inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	ctl.selected = c
	ctl.delete_selected()
	assert_eq(ctl.inst.cables.size(), 0)
	assert_eq(ctl.selected, "")
	ctl.selected = "panel"
	ctl.delete_selected()
	assert_true(ctl.inst.devices.has("panel"))
	assert_true(ctl.message != "")
	ctl.selected = ""
	ctl.delete_selected()
	assert_eq(ctl.inst.devices.size(), 2)


func test_close_detail_clears_device_and_message() -> void:
	ctl = _new()
	ctl.open_detail("panel")
	ctl.message = "Svorka je plná"
	ctl.close_detail()
	assert_eq(ctl.detail_device, "")
	assert_eq(ctl.message, "", "detail message does not leak into the plan")


# ---- final fix wave ----

func test_switch_5_second_gang_lights_second_light() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var sw: String = inst.add_device("switch_5", Vector2(4.5, 0.0))
	var l1: String = inst.add_device("light", Vector2(4.7, 1.0))
	var l2: String = inst.add_device("light", Vector2(4.7, 3.0))
	var feed: String = inst.add_cable("cyky_3x1_5", "panel", sw, PackedVector2Array())
	_wire(inst, feed, {"L": "panel/b10_1/out"}, {"L": sw + "/L"})
	var c1: String = inst.add_cable("cyky_3x1_5", sw, l1, PackedVector2Array())
	_wire(inst, c1, {"L": sw + "/1"}, {"L": l1 + "/L"})
	var c2: String = inst.add_cable("cyky_3x1_5", sw, l2, PackedVector2Array())
	_wire(inst, c2, {"L": sw + "/2"}, {"L": l2 + "/L"})
	var n1: String = inst.add_cable("cyky_3x1_5", "panel", l1, PackedVector2Array())
	_wire(inst, n1, {"N": "panel/bar.N", "PE": "panel/bar.PE"}, {"N": l1 + "/N", "PE": l1 + "/PE"})
	var n2: String = inst.add_cable("cyky_3x1_5", "panel", l2, PackedVector2Array())
	_wire(inst, n2, {"N": "panel/bar.N", "PE": "panel/bar.PE"}, {"N": l2 + "/N", "PE": l2 + "/PE"})
	ctl = EditorController.new(inst)
	ctl.tick(0.1)
	assert_true(not ctl.device_state(l1)["lit"])
	assert_true(not ctl.device_state(l2)["lit"])
	ctl.toggle_switch(sw, 1)
	ctl.tick(0.1)
	assert_true(not ctl.device_state(l1)["lit"], "gang 2 leaves light 1 off")
	assert_true(ctl.device_state(l2)["lit"], "gang 2 lights light 2")


func test_place_on_existing_device_selects_it() -> void:
	ctl = _new()
	ctl.set_tool(EditorController.Tool.PLACE, "socket")
	ctl.click(Vector2(1.0, 0.0))
	var first: String = ctl.selected
	assert_eq(ctl.inst.devices.size(), 2)
	ctl.selected = ""
	assert_true(not ctl.hover(Vector2(1.05, 0.05))["ok"], "preview shows not placeable")
	ctl.click(Vector2(1.05, 0.05))
	assert_eq(ctl.inst.devices.size(), 2, "no duplicate stacked")
	assert_eq(ctl.selected, first)
	assert_eq(ctl.message, "Tady už prvek je — vybrán.")
	ctl.click(Vector2(2.0, 0.0))
	assert_eq(ctl.inst.devices.size(), 3, "free spot still placeable")


func test_cable_wiring_counts_and_hint_after_draw() -> void:
	var s: String = _socket_ctl()
	ctl.set_tool(EditorController.Tool.CABLE, "cyky_3x2_5")
	ctl.click(Vector2(5.5, 4.0))
	ctl.click(Vector2(1.0, 0.0))
	var cid: String = ctl.inst.cables.keys()[0]
	assert_eq(ctl.selected, cid, "new cable selected")
	assert_eq(ctl.message, "Kabel položen. Teď zapoj žíly v detailu obou konců (dvojklik na prvek).")
	assert_eq(ctl.cable_wiring(cid), {"from_connected": 0, "from_total": 3, "to_connected": 0, "to_total": 3})
	assert_true(ctl.cable_needs_wiring(cid))
	ctl.inst.insert_typical_panel()
	assert_eq(ctl.inst.connect_wire(cid + ".L/a", "panel/b16_1/out"), "")
	assert_eq(ctl.inst.connect_wire(cid + ".L/b", s + "/L"), "")
	assert_eq(ctl.inst.connect_wire(cid + ".N/b", s + "/N"), "")
	assert_eq(ctl.cable_wiring(cid), {"from_connected": 1, "from_total": 3, "to_connected": 2, "to_total": 3})
	assert_true(not ctl.cable_needs_wiring(cid), "both ends started")
	assert_eq(ctl.cable_wiring("nope"), {"from_connected": 0, "from_total": 0, "to_connected": 0, "to_total": 0})


func test_new_appliance_starts_on() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	_wire(inst, c, {"L": "panel/b16_1/out", "N": "panel/bar.N", "PE": "panel/bar.PE"}, {"L": s + "/L", "N": s + "/N", "PE": s + "/PE"})
	ctl = EditorController.new(inst)
	ctl.set_appliance(s, "kettle")
	ctl.tick(0.1)
	assert_true(ctl.device_state(s)["appliance_on"])
	ctl.set_tool(EditorController.Tool.HAND)
	ctl.click(Vector2(1.0, 0.0))
	ctl.tick(0.1)
	assert_true(not ctl.device_state(s)["appliance_on"], "switched off by hand")
	ctl.set_appliance(s, "lamp")
	ctl.tick(0.1)
	assert_true(ctl.device_state(s)["appliance_on"], "newly chosen appliance starts on")
