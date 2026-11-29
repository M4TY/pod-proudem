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


func _walls_on(plan: FloorPlan, horizontal: bool, c: float) -> Array:
	var out: Array = []
	for w: PackedVector2Array in plan.walls:
		var on_line: bool = (absf(w[0].y - c) < 1e-6 and absf(w[1].y - c) < 1e-6) if horizontal \
				else (absf(w[0].x - c) < 1e-6 and absf(w[1].x - c) < 1e-6)
		if on_line:
			out.append(w)
	return out


func test_t_junction_wall_merging() -> void:
	var plan: FloorPlan = FloorPlan.new()
	plan.rooms.append({"name": "A", "rect": Rect2(0, 0, 2, 4)})
	plan.rooms.append({"name": "B", "rect": Rect2(2, 0, 2, 2)})
	plan.rooms.append({"name": "C", "rect": Rect2(2, 2, 2, 2)})
	plan.rebuild_walls()
	var shared: Array = _walls_on(plan, false, 2.0)
	assert_eq(shared.size(), 1, "one merged wall along A's edge")
	var w: PackedVector2Array = shared[0]
	assert_near(minf(w[0].y, w[1].y), 0.0, 1e-6)
	assert_near(maxf(w[0].y, w[1].y), 4.0, 1e-6)
	assert_eq(_walls_on(plan, true, 2.0).size(), 1, "B/C divider is one wall")


func test_partial_overlap_merges_to_one_wall() -> void:
	var plan: FloorPlan = FloorPlan.new()
	plan.rooms.append({"name": "A", "rect": Rect2(0, 0, 2, 2)})
	plan.rooms.append({"name": "B", "rect": Rect2(2, 1, 2, 2)})
	plan.rebuild_walls()
	var line: Array = _walls_on(plan, false, 2.0)
	assert_eq(line.size(), 1)
	var w: PackedVector2Array = line[0]
	assert_near(minf(w[0].y, w[1].y), 0.0, 1e-6)
	assert_near(maxf(w[0].y, w[1].y), 3.0, 1e-6, "merged 0..3")


func test_door_on_merged_wall_cuts_one_gap() -> void:
	var plan: FloorPlan = FloorPlan.new()
	plan.rooms.append({"name": "A", "rect": Rect2(0, 0, 2, 2)})
	plan.rooms.append({"name": "B", "rect": Rect2(2, 1, 2, 2)})
	plan.doors.append(Vector2(2, 1.5))
	plan.rebuild_walls()
	var line: Array = _walls_on(plan, false, 2.0)
	assert_eq(line.size(), 2, "two pieces around one gap, no stub")
	var spans: Array = []
	for w: PackedVector2Array in line:
		spans.append([minf(w[0].y, w[1].y), maxf(w[0].y, w[1].y)])
	spans.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	assert_near(spans[0][0], 0.0, 1e-6)
	assert_near(spans[0][1], 1.05, 1e-6)
	assert_near(spans[1][0], 1.95, 1e-6)
	assert_near(spans[1][1], 3.0, 1e-6)


func test_from_dict_rejects_overlapping_rooms() -> void:
	var d: Dictionary = {"rooms": [
		{"name": "A", "rect": [0, 0, 2, 2]}, {"name": "B", "rect": [1, 1, 2, 2]}], "doors": []}
	assert_true(FloorPlan.from_dict(d) == null)
	d["rooms"][1]["rect"] = [2, 0, 2, 2]
	assert_true(FloorPlan.from_dict(d) != null, "touching rooms are fine")


func test_add_door_must_fit_in_wall_span() -> void:
	var plan: FloorPlan = FloorPlan.new()
	plan.rooms.append({"name": "A", "rect": Rect2(0, 0, 3, 3)})
	plan.rebuild_walls()
	assert_true(plan.add_door(Vector2(0.2, 0)) != "", "too close to the corner")
	assert_true(plan.add_door(Vector2(2.9, 0)) != "", "too close to the other corner")
	assert_eq(plan.doors.size(), 0)
	assert_eq(plan.add_door(Vector2(0.45, 0)), "", "centre exactly DOOR_WIDTH/2 from the end")
	assert_eq(plan.doors.size(), 1)


func test_door_axis_from_wall_not_other_room_edge() -> void:
	# vertical wall x=3 between two rooms; a third room's top edge lies at y=1.5 elsewhere
	var plan: FloorPlan = FloorPlan.new()
	plan.add_room("A", Rect2(0, 0, 3, 3))
	plan.add_room("B", Rect2(3, 0, 3, 3))
	plan.add_room("C", Rect2(6, 1.5, 3, 3))
	assert_eq(plan.add_door(Vector2(3.0, 1.5)), "")
	assert_eq(plan.wall_axis_at(plan.doors[0]), Vector2.DOWN)
	assert_eq(plan.wall_axis_at(Vector2(1.5, 0.0)), Vector2.RIGHT)
	assert_eq(plan.wall_axis_at(Vector2(1.5, 1.5)), Vector2.ZERO)


func test_add_door_tie_is_stable() -> void:
	var a: FloorPlan = FloorPlan.new()
	a.add_room("A", Rect2(0, 0, 4, 3))
	var b: FloorPlan = a.duplicate_plan()
	a.add_door(Vector2(2.05, 0.0))
	b.add_door(Vector2(2.05 + 1e-7, 0.0))
	assert_eq(a.doors[0], b.doors[0])
	# the real tie: a click on a grid line (2.0) vs 2.0 minus float noise
	var c: FloorPlan = FloorPlan.new()
	c.add_room("A", Rect2(0, 0, 4, 3))
	var d: FloorPlan = c.duplicate_plan()
	c.add_door(Vector2(2.0, 0.0))
	d.add_door(Vector2(2.0 - 1e-7, 0.0))
	assert_eq(c.doors[0], d.doors[0])


func test_snap_to_wall_tie_is_stable() -> void:
	var plan: FloorPlan = FloorPlan.new()
	plan.add_room("A", Rect2(0, 0, 4, 3))
	var s1: Dictionary = plan.snap_to_wall(Vector2(1.25, 0.0))
	var s2: Dictionary = plan.snap_to_wall(Vector2(1.25 - 1e-7, 0.0))
	assert_eq(s1["point"], s2["point"])


func test_door_refused_when_stub_too_short() -> void:
	var plan: FloorPlan = FloorPlan.new()
	plan.rooms.append({"name": "A", "rect": Rect2(0.03, 0, 4, 3)})  # off-grid corner
	plan.rebuild_walls()
	assert_true(plan.add_door(Vector2(1.0, 0.0)) == "", "plain door fits")
	var p2: FloorPlan = FloorPlan.new()
	p2.rooms.append({"name": "A", "rect": Rect2(0.03, 0, 4, 3)})
	p2.rebuild_walls()
	assert_true(p2.add_door(Vector2(0.5, 0.0)) != "", "door centre 0.55 leaves a 0.07 m stub (0.55 - 0.45 - 0.03) at the corner")


func test_flush_rooms_never_refused() -> void:
	var refused: int = 0
	for i: int in range(0, 30):
		for j: int in range(0, 28):
			var plan: FloorPlan = FloorPlan.new()
			var x: float = 1.0 + i * 0.1
			var y: float = 0.3 + j * 0.1
			plan.add_room("A", Rect2(x, y, 2.5, 2.0))
			var edge: float = plan.rooms[0]["rect"].end.x
			if plan.add_room("B", Rect2(edge, y, 2.0, 2.0)) != "":
				refused += 1
			var bottom: float = plan.rooms[0]["rect"].end.y
			if plan.add_room("C", Rect2(x, bottom, 2.0, 1.5)) != "":
				refused += 1
	assert_eq(refused, 0, "flush neighbours are accepted")
	var q: FloorPlan = FloorPlan.new()
	q.add_room("A", Rect2(0, 0, 3, 3))
	assert_true(q.add_room("B", Rect2(2.9, 0, 3, 3)) != "", "real overlap still refused")
