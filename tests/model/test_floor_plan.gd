extends TestCase


func test_snap_socket_to_kitchen_wall() -> void:
	var r: Dictionary = FloorPlan.kitchen_hallway().snap_to_wall(Vector2(1.23, 0.15))
	assert_true(r.ok)
	assert_near(r.point.x, 1.2, 1e-6)
	assert_near(r.point.y, 0.0, 1e-6)
	assert_near(absf(r.normal.y), 1.0, 1e-6)
	assert_true(r.normal.y > 0.0, "normal points to the side of the query point")


func test_snap_too_far_fails() -> void:
	var r: Dictionary = FloorPlan.kitchen_hallway().snap_to_wall(Vector2(2.0, 1.7))
	assert_true(not r.ok)


func test_door_opening_is_gap() -> void:
	var plan: FloorPlan = FloorPlan.kitchen_hallway()
	var r: Dictionary = plan.snap_to_wall(Vector2(4.0, 1.45), 0.1)
	assert_true(not r.ok, "middle of the door has no wall")
	var r2: Dictionary = plan.snap_to_wall(Vector2(4.0, 0.95))
	assert_true(r2.ok)
	assert_near(r2.point.y, 0.95, 0.051)


func test_snap_clamps_within_segment() -> void:
	var r: Dictionary = FloorPlan.kitchen_hallway().snap_to_wall(Vector2(4.0, 1.02))
	assert_true(r.ok)
	assert_true(r.point.y <= 1.0 + 1e-6, "stays on wall segment, not inside door")


func test_panel_position_on_wall() -> void:
	var r: Dictionary = FloorPlan.kitchen_hallway().snap_to_wall(Vector2(5.5, 4.0), 0.01)
	assert_true(r.ok)


func test_ceiling() -> void:
	var plan: FloorPlan = FloorPlan.kitchen_hallway()
	var r: Dictionary = plan.snap_to_ceiling(Vector2(2.04, 1.7))
	assert_true(r.ok)
	assert_near(r.point.x, 2.0, 1e-6)
	assert_near(r.point.y, 1.7, 1e-6)
	assert_true(not plan.snap_to_ceiling(Vector2(9.0, 9.0)).ok)


func test_room_at() -> void:
	var plan: FloorPlan = FloorPlan.kitchen_hallway()
	assert_eq(plan.room_at(Vector2(2.0, 1.0)), "Kuchyň")
	assert_eq(plan.room_at(Vector2(4.7, 4.0)), "Chodba")
	assert_eq(plan.room_at(Vector2(8.0, 8.0)), "")
	assert_eq(plan.rooms.size(), 2)


func _covered(plan: FloorPlan, a: Vector2, b: Vector2) -> bool:
	for w: PackedVector2Array in plan.walls:
		var s: Vector2 = w[1] - w[0]
		var l: float = s.length()
		var dir: Vector2 = s / l
		if absf((a - w[0]).cross(dir)) > 1e-4 or absf((b - w[0]).cross(dir)) > 1e-4:
			continue
		var ta: float = (a - w[0]).dot(dir)
		var tb: float = (b - w[0]).dot(dir)
		if minf(ta, tb) >= -1e-4 and maxf(ta, tb) <= l + 1e-4:
			return true
	return false


func test_kitchen_walls_match_old_layout() -> void:
	var plan: FloorPlan = FloorPlan.kitchen_hallway()
	var old: Array = [
		[Vector2(0, 0), Vector2(5.5, 0)], [Vector2(0, 0), Vector2(0, 3.5)],
		[Vector2(0, 3.5), Vector2(4, 3.5)], [Vector2(4, 0), Vector2(4, 1.0)],
		[Vector2(4, 1.9), Vector2(4, 3.5)], [Vector2(4, 3.5), Vector2(4, 5)],
		[Vector2(5.5, 0), Vector2(5.5, 5)], [Vector2(4, 5), Vector2(4.3, 5)],
		[Vector2(5.2, 5), Vector2(5.5, 5)],
	]
	for s: Array in old:
		assert_true(_covered(plan, s[0], s[1]), "covered %s-%s" % [s[0], s[1]])
	for gap_mid: Vector2 in [Vector2(4, 1.45), Vector2(4.75, 5)]:
		for t: float in [-0.4, -0.2, 0.0, 0.2, 0.4]:
			var p: Vector2 = gap_mid + (Vector2(0, t) if gap_mid.x == 4.0 else Vector2(t, 0))
			for w: PackedVector2Array in plan.walls:
				var dir: Vector2 = (w[1] - w[0]).normalized()
				var along: float = (p - w[0]).dot(dir)
				var on_line: bool = absf((p - w[0]).cross(dir)) < 1e-4
				assert_true(not (on_line and along > 1e-4 and along < w[0].distance_to(w[1]) - 1e-4),
						"door gap point %s is not wall" % p)


func test_old_save_devices_stay_on_wall() -> void:
	var inst: Installation = Installation.new_default()
	var ctl: EditorController = EditorController.new(inst)
	AcceptanceBuilder.new(ctl).build_all()
	var d: Dictionary = JSON.parse_string(JSON.stringify(InstallationIO.to_dict(inst)))
	d["plan"] = "kitchen_hallway"
	var res: Dictionary = InstallationIO.from_dict(d)
	assert_true(bool(res["ok"]), String(res["error"]))
	var loaded: Installation = res["inst"]
	var checked: int = 0
	for id: String in loaded.devices:
		var dev: PlacedDevice = loaded.devices[id]
		if not Catalog.device(dev.type_id).get("wall", true):
			continue
		var r: Dictionary = loaded.plan.snap_to_wall(dev.position)
		assert_true(bool(r["ok"]) and (r["point"] as Vector2) == dev.position, "%s stays on wall" % id)
		checked += 1
	assert_true(checked > 0, "some wall devices checked")


func test_flat_2kk_rooms_and_doors() -> void:
	var plan: FloorPlan = FloorPlan.create(FloorPlan.PLAN_FLAT)
	assert_eq(plan.rooms.size(), 4)
	assert_eq(plan.room_at(Vector2(5, 1)), "Obývák s kuchyní")
	assert_eq(plan.doors.size(), 4)
	assert_true(not plan.snap_to_wall(Vector2(0, 1.5), 0.1)["ok"], "entrance is a gap in x=0")
	assert_true(plan.snap_to_wall(Vector2(0, 0.5), 0.1)["ok"], "wall x=0 elsewhere")


func test_shared_edge_is_one_wall() -> void:
	var plan: FloorPlan = FloorPlan.new()
	plan.rooms.append({"name": "A", "rect": Rect2(0, 0, 2, 2)})
	plan.rooms.append({"name": "B", "rect": Rect2(2, 0, 2, 2)})
	plan.rebuild_walls()
	var on_shared: int = 0
	for w: PackedVector2Array in plan.walls:
		if absf(w[0].x - 2.0) < 1e-6 and absf(w[1].x - 2.0) < 1e-6:
			on_shared += 1
	assert_eq(on_shared, 1)
	assert_eq(plan.walls.size(), 5, "top and bottom merged, left, right, one shared wall")


func test_plan_round_trip() -> void:
	var plan: FloorPlan = FloorPlan.create(FloorPlan.PLAN_FLAT)
	var back: FloorPlan = FloorPlan.from_dict(JSON.parse_string(JSON.stringify(plan.to_dict())))
	assert_true(back != null)
	assert_eq(back.rooms, plan.rooms)
	assert_eq(back.doors, plan.doors)
	assert_eq(back.walls, plan.walls)
	assert_true(FloorPlan.from_dict({"rooms": "x"}) == null)
	assert_true(FloorPlan.from_dict("nonsense") == null)
	assert_true(FloorPlan.from_dict("kitchen_hallway") != null)


func test_empty_plan() -> void:
	var plan: FloorPlan = FloorPlan.create(FloorPlan.PLAN_EMPTY)
	assert_eq(plan.rooms.size(), 0)
	assert_eq(plan.walls.size(), 0)
	assert_true(not plan.snap_to_wall(Vector2(1, 1))["ok"])
	assert_true(FloorPlan.create("nope") == null)
