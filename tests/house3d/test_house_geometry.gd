extends TestCase
## Pure geometry of the 3D house: walls, front-wall rule, device anchors, cable routes, ray pick.

const NW: Vector2 = Vector2(-0.70710678, -0.70710678)  # camera in the south-east looking north-west


func _near3(a: Vector3, b: Vector3, msg: String = "") -> void:
	assert_true(a.distance_to(b) < 1e-3, "%s: %s != %s" % [msg, a, b])


func _wall(plan: FloorPlan, a: Vector2, b: Vector2) -> Dictionary:
	for w: Dictionary in HouseGeometry.wall_boxes(plan):
		if (w["a"] as Vector2).distance_to(a) < 1e-3 and (w["b"] as Vector2).distance_to(b) < 1e-3:
			return w
	return {}


func test_wall_boxes_kitchen() -> void:
	var plan: FloorPlan = FloorPlan.kitchen_hallway()
	var boxes: Array[Dictionary] = HouseGeometry.wall_boxes(plan)
	assert_eq(boxes.size(), plan.walls.size())
	for w: Dictionary in boxes:
		assert_near((w["size"] as Vector3).y, 2.7, 1e-6)
	# the kitchen and hallway north edges are one merged wall 0..5.5; boxes overlap at corners by one thickness
	var north: Dictionary = _wall(plan, Vector2(0, 0), Vector2(5.5, 0))
	assert_true(not north.is_empty(), "north wall exists")
	_near3(north["center"], Vector3(2.75, 1.35, 0), "north centre")
	assert_near((north["size"] as Vector3).x, 5.5 + FloorPlan.WALL_THICKNESS, 1e-6)
	assert_near((north["size"] as Vector3).z, FloorPlan.WALL_THICKNESS, 1e-6)


func test_empty_plan() -> void:
	assert_eq(HouseGeometry.wall_boxes(FloorPlan.create(FloorPlan.PLAN_EMPTY)).size(), 0)


func test_front_wall_rule() -> void:
	var plan: FloorPlan = FloorPlan.kitchen_hallway()
	# kitchen Rect2(0, 0, 4, 3.5): south (y 3.5) and east (x 4) face the camera
	assert_true(HouseGeometry.is_front_wall(plan, Vector2(0, 3.5), Vector2(4, 3.5), NW), "south")
	assert_true(not HouseGeometry.is_front_wall(plan, Vector2(0, 0), Vector2(4, 0), NW), "north")
	assert_true(not HouseGeometry.is_front_wall(plan, Vector2(0, 0), Vector2(0, 3.5), NW), "west")
	assert_true(HouseGeometry.is_front_wall(plan, Vector2(4, 2.0), Vector2(4, 3.5), NW), "east (shared)")
	# looking the other way flips it
	assert_true(HouseGeometry.is_front_wall(plan, Vector2(0, 0), Vector2(4, 0), -NW), "north from the north-west")


func test_device_anchor_heights() -> void:
	var inst: Installation = Installation.new_default()
	var s: String = inst.add_device("socket", Vector2(1, 0))
	var l: String = inst.add_device("light", Vector2(2, 1.5))
	_near3(HouseGeometry.device_anchor(inst, s), Vector3(1, 0.3, 0), "socket")
	assert_near(HouseGeometry.device_anchor(inst, l).y, 2.6, 1e-6)
	assert_eq(HouseGeometry.device_axis(inst, s), Vector2.RIGHT)
	assert_eq(HouseGeometry.device_axis(inst, l), Vector2.ZERO)


func _no_zero_segments(pts: PackedVector3Array) -> void:
	for i: int in range(1, pts.size()):
		assert_true(pts[i].distance_to(pts[i - 1]) > 1e-6, "segment %d has zero length" % i)


func test_cable_polyline_drops() -> void:
	var inst: Installation = Installation.new_default()
	var s: String = inst.add_device("socket", Vector2(5.5, 1.0))
	var c: String = inst.add_cable("cyky_3x2_5", Installation.PANEL_ID, s, PackedVector2Array([Vector2(5.5, 2.5)]))
	var pts: PackedVector3Array = HouseGeometry.cable_polyline(inst, c)
	assert_near(pts[0].y, 1.5, 1e-6)
	assert_near(pts[1].y, 2.4, 1e-6)
	_near3(pts[2], Vector3(5.5, 2.4, 2.5), "route point")
	assert_near(pts[pts.size() - 1].y, 0.3, 1e-6)
	_no_zero_segments(pts)


func test_cable_polyline_empty_path() -> void:
	var inst: Installation = Installation.new_default()
	var s: String = inst.add_device("socket", Vector2(5.5, 1.0))
	var c: String = inst.add_cable("cyky_3x2_5", Installation.PANEL_ID, s, PackedVector2Array())
	var pts: PackedVector3Array = HouseGeometry.cable_polyline(inst, c)
	assert_eq(pts.size(), 4)
	_no_zero_segments(pts)


func test_pick_hits_device() -> void:
	var inst: Installation = Installation.new_default()
	var s: String = inst.add_device("socket", Vector2(1, 0))
	var a: Vector3 = HouseGeometry.device_anchor(inst, s)
	assert_eq(HouseGeometry.pick(inst, a + Vector3(0, 5, 0), Vector3.DOWN, Vector3.RIGHT), {"device": s, "index": 0})


func test_pick_miss() -> void:
	var inst: Installation = Installation.new_default()
	inst.add_device("socket", Vector2(1, 0))
	assert_eq(HouseGeometry.pick(inst, Vector3(2, 5, 2), Vector3.DOWN, Vector3.RIGHT), {})


func test_pick_switch5_halves() -> void:
	var inst: Installation = Installation.new_default()
	var sw: String = inst.add_device("switch_5", Vector2(2, 0))
	var a: Vector3 = HouseGeometry.device_anchor(inst, sw)
	assert_eq(HouseGeometry.pick(inst, a + Vector3(0.02, 5, 0), Vector3.DOWN, Vector3.RIGHT)["index"], 1)
	assert_eq(HouseGeometry.pick(inst, a + Vector3(-0.02, 5, 0), Vector3.DOWN, Vector3.RIGHT)["index"], 0)
