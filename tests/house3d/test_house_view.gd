extends TestCase
## HouseView builds the 3D house from the model and follows the simulation every frame.

const NW: Vector2 = Vector2(-0.70710678, -0.70710678)


func _view(ctl: EditorController) -> HouseView:
	var v: HouseView = HouseView.new()
	v.setup(ctl)
	v.sync_state()
	return v


## Acceptance installation with the hallway light on. Returns [ctl, ids].
func _acceptance() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	assert_true(bool(ids["ok"]), "acceptance build")
	ctl.tick(0.1)
	if not ctl.device_state(ids["light"])["lit"]:
		ctl.toggle_switch(ids["s1"])
	ctl.tick(0.1)
	assert_true(ctl.device_state(ids["light"])["lit"], "light on")
	return [ctl, ids]


func test_build_default() -> void:
	var a: Array = _acceptance()
	var ctl: EditorController = a[0]
	var v: HouseView = _view(ctl)
	assert_eq(v.wall_nodes().size(), ctl.inst.plan.walls.size())
	assert_true(v.light_nodes().has(a[1]["light"]))
	v.free()


func test_build_empty() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default(FloorPlan.PLAN_EMPTY))
	var v: HouseView = _view(ctl)
	assert_eq(v.wall_nodes().size(), 0)
	assert_true(v.device_node(Installation.PANEL_ID) != null, "panel stands in the open")
	v.free()


func test_light_follows_state() -> void:
	var a: Array = _acceptance()
	var ctl: EditorController = a[0]
	var light: String = a[1]["light"]
	var v: HouseView = _view(ctl)
	assert_true((v.light_nodes()[light] as OmniLight3D).visible, "lit")
	ctl.toggle_din("b10_1")
	ctl.tick(0.1)
	v.sync_state()
	assert_true(not (v.light_nodes()[light] as OmniLight3D).visible, "dark after B10 off")
	v.free()


func test_rebuild_on_revision() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var v: HouseView = _view(ctl)
	var s: String = ctl.inst.add_device("socket", Vector2(1, 0))
	v.sync_state()
	assert_true(v.device_node(s) != null, "new socket shows")
	ctl.inst.remove_device(s)
	v.sync_state()
	assert_true(v.device_node(s) == null, "removed socket gone")
	v.free()


func test_front_walls_alpha() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var v: HouseView = _view(ctl)
	v.set_front_walls(NW)
	assert_near(v.wall_alpha(Vector2(0, 3.5), Vector2(4, 3.5)), HouseView.FRONT_WALL_ALPHA, 1e-6)
	assert_near(v.wall_alpha(Vector2(0, 0), Vector2(5.5, 0)), 1.0, 1e-6)
	v.free()
