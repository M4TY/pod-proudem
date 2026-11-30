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


func test_diagonal_cable_segment_joins_its_ends() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var s: String = ctl.inst.add_device("socket", Vector2(5.5, 1.0))
	# panel (5.5, 4.0) -> (5.0, 3.3): a diagonal run at the route height
	var c: String = ctl.inst.add_cable("cyky_3x2_5", Installation.PANEL_ID, s, PackedVector2Array([Vector2(5.0, 3.3)]))
	var v: HouseView = _view(ctl)
	var pts: PackedVector3Array = HouseGeometry.cable_polyline(ctl.inst, c)
	var segs: Array[MeshInstance3D] = v.cable_segments(c)
	assert_true(segs.size() >= pts.size() - 1)
	for seg: MeshInstance3D in segs:
		var half: float = ((seg.mesh as BoxMesh).size.z - HouseView.CABLE_T) / 2.0
		var e1: Vector3 = seg.transform * Vector3(0, 0, half)
		var e2: Vector3 = seg.transform * Vector3(0, 0, -half)
		var near1: bool = false
		var near2: bool = false
		for p: Vector3 in pts:
			# a trace on a wall face sits off the route by half a wall plus half a trace
			near1 = near1 or Vector2(e1.x - p.x, e1.z - p.z).length() < 0.11 and absf(e1.y - p.y) < 1e-3
			near2 = near2 or Vector2(e2.x - p.x, e2.z - p.z).length() < 0.11 and absf(e2.y - p.y) < 1e-3
		assert_true(near1 and near2, "segment ends sit on route points: %s %s" % [e1, e2])
	v.free()


## Cables are hidden in the walls: no trace sticks out of a wall face, ceiling runs are hidden,
## and the "Kabely" x-ray shows every segment through the walls.
func test_cables_hidden_in_walls() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var s: String = ctl.inst.add_device("socket", Vector2(5.5, 1.0))
	var l: String = ctl.inst.add_device("light", Vector2(4.75, 2.5))
	var c1: String = ctl.inst.add_cable("cyky_3x2_5", Installation.PANEL_ID, s, PackedVector2Array())
	var c2: String = ctl.inst.add_cable("cyky_3x1_5", Installation.PANEL_ID, l, PackedVector2Array())
	var v: HouseView = _view(ctl)
	var half_wall: float = FloorPlan.WALL_THICKNESS / 2.0
	for seg: MeshInstance3D in v.cable_segments(c1):
		var aabb: AABB = seg.transform * seg.mesh.get_aabb()
		assert_true(aabb.position.x >= 5.5 - half_wall - 1e-4 and aabb.end.x <= 5.5 + half_wall + 1e-4,
			"wall cable stays inside the wall: %s" % aabb)
		assert_true(seg.visible)
	var hidden: int = 0
	for seg: MeshInstance3D in v.cable_segments(c2):
		hidden += 0 if seg.visible else 1
	assert_true(hidden > 0, "the run across the ceiling to the light is hidden")
	v.set_show_cables(true)
	for seg: MeshInstance3D in v.cable_segments(c2):
		assert_true(seg.visible, "x-ray shows every segment")
		assert_true((seg.material_override as StandardMaterial3D).no_depth_test, "drawn through walls")
	v.free()
