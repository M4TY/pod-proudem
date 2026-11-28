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
