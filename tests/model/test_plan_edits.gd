extends TestCase


func _flat() -> Installation:
	return Installation.new_default(FloorPlan.PLAN_FLAT)


func _room_index(inst: Installation, room_name: String) -> int:
	for i: int in inst.plan.rooms.size():
		if inst.plan.rooms[i]["name"] == room_name:
			return i
	return -1


func test_add_room_rejects_overlap_and_tiny() -> void:
	var inst: Installation = Installation.new_default(FloorPlan.PLAN_EMPTY)
	var rev: int = inst.revision
	assert_eq(inst.add_room("", Rect2(0, 0, 3, 3)), "")
	assert_eq(inst.plan.rooms[0]["name"], "Místnost 1")
	assert_true(inst.revision > rev)
	rev = inst.revision
	assert_eq(inst.add_room("X", Rect2(1, 1, 3, 3)), "Místnosti se nesmí překrývat.")
	assert_true(inst.add_room("T", Rect2(5, 0, 0.5, 3)) != "", "too small")
	assert_eq(inst.plan.rooms.size(), 1)
	assert_eq(inst.revision, rev)
	assert_eq(inst.add_room("B", Rect2(3.02, 0.03, 2, 3)), "", "touching is fine, snapped to grid")
	assert_eq((inst.plan.rooms[1]["rect"] as Rect2), Rect2(3.0, 0.0, 2.0, 3.0))
	assert_true(inst.plan.rooms[1]["name"] is String)


func test_rename_room() -> void:
	var inst: Installation = _flat()
	var rev: int = inst.revision
	assert_eq(inst.rename_room(0, "Hala"), "")
	assert_eq(inst.plan.rooms[0]["name"], "Hala")
	assert_true(inst.revision > rev)
	assert_true(inst.rename_room(0, "  ") != "")
	assert_true(inst.rename_room(99, "x") != "")


func test_add_and_remove_door() -> void:
	var inst: Installation = Installation.new_default(FloorPlan.PLAN_EMPTY)
	inst.add_room("A", Rect2(0, 0, 4, 3))
	var rev: int = inst.revision
	assert_eq(inst.add_door(Vector2(2.0, 0.2)), "")
	assert_eq(inst.plan.doors.size(), 1)
	assert_near(inst.plan.doors[0].y, 0.0, 1e-6)
	assert_true(inst.revision > rev)
	assert_true(inst.add_door(Vector2(2.5, 0.0)) != "", "overlaps the existing door")
	assert_true(inst.add_door(Vector2(2.0, 1.5)) != "", "too far from any wall")
	assert_eq(inst.remove_door(0), "")
	assert_eq(inst.plan.doors.size(), 0)
	assert_true(inst.remove_door(0) != "")


func test_remove_room_refuses_orphan() -> void:
	var inst: Installation = _flat()
	var sock: String = inst.add_device("socket", Vector2(0.0, 5.0))
	assert_true(sock != "")
	var rooms_before: Array[Dictionary] = inst.plan.rooms.duplicate(true)
	var rev: int = inst.revision
	var err: String = inst.remove_room(_room_index(inst, "Koupelna"))
	assert_true(err.contains("Zásuvka 1"), err)
	assert_true(err.begins_with("Nejde to"))
	assert_eq(inst.plan.rooms, rooms_before)
	assert_eq(inst.revision, rev)
	inst.remove_device(sock)
	assert_eq(inst.remove_room(_room_index(inst, "Koupelna")), "")
	assert_eq(inst.plan.rooms.size(), 3)


func test_remove_room_refuses_orphan_light() -> void:
	var inst: Installation = _flat()
	var l: String = inst.add_device("light", Vector2(1.2, 4.6))
	assert_true(l != "")
	assert_true(inst.remove_room(_room_index(inst, "Koupelna")).contains("Světlo"))


func test_door_refuses_orphan() -> void:
	var inst: Installation = _flat()
	var sock: String = inst.add_device("socket", Vector2(0.0, 5.0))
	var doors_before: int = inst.plan.doors.size()
	var err: String = inst.add_door(Vector2(0.0, 5.0))
	assert_true(err.contains("Zásuvka 1"), err)
	assert_eq(inst.plan.doors.size(), doors_before)
	inst.remove_device(sock)
	assert_eq(inst.add_door(Vector2(0.0, 5.0)), "")


func test_panel_off_wall_is_not_checked() -> void:
	var inst: Installation = Installation.new_default(FloorPlan.PLAN_EMPTY)
	assert_eq(inst.add_room("A", Rect2(2, 2, 3, 3)), "", "panel at the origin is not an orphan")


func test_move_device_updates_wire_length() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	var inst: Installation = ctl.inst
	var k3: String = ids["k3"]
	var c3: Cable = null
	for cid: String in inst.cables:
		if (inst.cables[cid] as Cable).to_device == k3:
			c3 = inst.cables[cid]
	assert_true(c3 != null)
	var before: float = (inst.wires[c3.wire_ids[0]] as Wire).length
	var price: float = inst.total_price()
	var path_before: PackedVector2Array = c3.path.duplicate()
	assert_eq(inst.move_device(k3, Vector2(0.2, 0.0)), "")
	assert_near((inst.wires[c3.wire_ids[0]] as Wire).length, before + 1.0, 1e-6)
	assert_true(not is_equal_approx(inst.total_price(), price))
	assert_eq(c3.path, path_before)


func test_move_refuses_off_wall_and_occupied() -> void:
	var inst: Installation = Installation.new_default()
	var a: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var b: String = inst.add_device("socket", Vector2(2.0, 0.0))
	var light: String = inst.add_device("light", Vector2(2.0, 1.5))
	var rev: int = inst.revision
	assert_true(inst.move_device(a, Vector2(2.0, 1.7)) != "", "off wall")
	assert_true(inst.move_device(a, Vector2(2.0, 0.0)) != "", "occupied")
	assert_true(inst.move_device(light, Vector2(9.0, 9.0)) != "", "light outside rooms")
	assert_eq((inst.devices[a] as PlacedDevice).position, Vector2(1.0, 0.0))
	assert_eq(inst.revision, rev)
	assert_eq(inst.move_device(light, Vector2(1.0, 1.0)), "")
	assert_eq(inst.move_device(b, Vector2(3.0, 0.0)), "")
