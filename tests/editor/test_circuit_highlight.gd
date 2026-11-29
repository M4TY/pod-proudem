extends TestCase
## Which devices and cables a breaker feeds (topological reach) and the highlight state in the controller.


func _installed() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	assert_true(ids["ok"], "acceptance installation built")
	ctl.tick(0.1)
	return [ctl, ids]


func _cables_at(ctl: EditorController, device_id: String) -> Array[String]:
	var out: Array[String] = []
	for cid: String in ctl.inst.cables:
		var c: Cable = ctl.inst.cables[cid]
		if c.from_device == device_id or c.to_device == device_id:
			out.append(cid)
	return out


func test_b16_reaches_kitchen_sockets_not_hallway() -> void:
	var r: Array = _installed()
	var ctl: EditorController = r[0]
	var ids: Dictionary = r[1]
	var reach: Dictionary = Diagnostics.breaker_reach(ctl, "b16_1")
	for k: String in ["k1", "k2", "k3"]:
		assert_true((reach["devices"] as Array).has(ids[k]), k + " in B16 reach")
		for cid: String in _cables_at(ctl, ids[k]):
			assert_true((reach["cables"] as Array).has(cid), "cable of " + k + " in reach")
	assert_true(not (reach["devices"] as Array).has(ids["light"]), "hallway light not on B16")
	assert_true(not (reach["devices"] as Array).has(Installation.PANEL_ID), "panel is not listed")


func test_b10_reaches_hallway_through_open_switches() -> void:
	var r: Array = _installed()
	var ctl: EditorController = r[0]
	var ids: Dictionary = r[1]
	ctl.toggle_switch(ids["s1"])
	ctl.tick(0.1)
	var reach: Dictionary = Diagnostics.breaker_reach(ctl, "b10_1")
	for k: String in ["light", "s1", "s7", "s2"]:
		assert_true((reach["devices"] as Array).has(ids[k]), k + " in B10 reach")


func test_reach_does_not_cross_neutral_bar() -> void:
	var r: Array = _installed()
	var ctl: EditorController = r[0]
	var ids: Dictionary = r[1]
	var reach: Dictionary = Diagnostics.breaker_reach(ctl, "b10_1")
	for k: String in ["k1", "k2", "k3"]:
		assert_true(not (reach["devices"] as Array).has(ids[k]), k + " not in B10 reach")


func test_breakers_of_device() -> void:
	var r: Array = _installed()
	var ctl: EditorController = r[0]
	var ids: Dictionary = r[1]
	assert_eq(Diagnostics.breakers_of(ctl, ids["k1"]), ["b16_1"] as Array[String], "kitchen socket on B16")
	ctl.inst.add_device("socket", Vector2(1.0, 0.0))
	var loose: String = ""
	for id: String in ctl.inst.devices:
		if not (ids.values() as Array).has(id) and id != Installation.PANEL_ID:
			loose = id
	assert_true(loose != "", "found the unwired socket")
	assert_eq(Diagnostics.breakers_of(ctl, loose), [] as Array[String], "unwired socket has no breaker")


func test_unknown_breaker_empty() -> void:
	var r: Array = _installed()
	var ctl: EditorController = r[0]
	var reach: Dictionary = Diagnostics.breaker_reach(ctl, "nic")
	assert_true((reach["devices"] as Array).is_empty() and (reach["cables"] as Array).is_empty(), "empty for unknown id")
	var main_reach: Dictionary = Diagnostics.breaker_reach(ctl, "main_1")
	assert_true((main_reach["devices"] as Array).is_empty(), "empty for a non-breaker")


func test_highlight_cleared_when_breaker_removed() -> void:
	var r: Array = _installed()
	var ctl: EditorController = r[0]
	ctl.highlight_breaker = "b16_1"
	assert_true(not ctl.highlight().is_empty(), "highlight present")
	ctl.inst.remove_din("b16_1")
	assert_true(ctl.highlight().is_empty(), "highlight gone")
	assert_eq(ctl.highlight_breaker, "", "highlight_breaker cleared")


func test_highlight_cleared_on_empty_click_and_model_replace() -> void:
	var r: Array = _installed()
	var ctl: EditorController = r[0]
	ctl.highlight_breaker = "b16_1"
	ctl.click(Vector2(-50.0, -50.0))
	assert_eq(ctl.highlight_breaker, "", "cleared by hand click into empty space")
	ctl.highlight_breaker = "b16_1"
	ctl.backup_path = "user://test_highlight_backup.elektro"
	ctl.new_installation()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ctl.backup_path))
	assert_eq(ctl.highlight_breaker, "", "cleared when the model is replaced")
