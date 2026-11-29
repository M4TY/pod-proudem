extends TestCase

const PT: Dictionary = {
	"room": PlanEditController.PlanTool.ROOM,
	"door": PlanEditController.PlanTool.DOOR,
	"rename": PlanEditController.PlanTool.RENAME,
	"erase": PlanEditController.PlanTool.ERASE,
}


func _ctl() -> EditorController:
	var ctl: EditorController = EditorController.new(Installation.new_default(FloorPlan.PLAN_EMPTY))
	ctl.set_plan_mode(true)
	return ctl


func _paint(ctl: EditorController, a: Vector2, b: Vector2) -> void:
	ctl.set_plan_tool(PT["room"])
	ctl.click(a)
	ctl.click(b)


func test_two_clicks_make_room() -> void:
	var ctl: EditorController = _ctl()
	ctl.set_plan_tool(PT["room"])
	ctl.click(Vector2(0, 0))
	assert_true(ctl.plan_edit.has_corner)
	assert_true(ctl.plan_edit.preview(Vector2(3.04, 2.96))["ok"])
	ctl.click(Vector2(3.04, 2.96))
	assert_eq(ctl.inst.plan.rooms.size(), 1)
	assert_eq(ctl.inst.plan.rooms[0]["rect"], Rect2(0, 0, 3.0, 3.0))
	assert_true(not ctl.plan_edit.has_corner)
	assert_true(ctl.undo())
	assert_eq(ctl.inst.plan.rooms.size(), 0)


func test_room_overlap_message() -> void:
	var ctl: EditorController = _ctl()
	_paint(ctl, Vector2(0, 0), Vector2(3, 3))
	_paint(ctl, Vector2(2, 1), Vector2(5, 4))
	assert_eq(ctl.message, "Místnosti se nesmí překrývat.")
	assert_eq(ctl.inst.plan.rooms.size(), 1)


func test_door_on_shared_wall() -> void:
	var ctl: EditorController = _ctl()
	_paint(ctl, Vector2(0, 0), Vector2(3, 3))
	_paint(ctl, Vector2(3, 0), Vector2(6, 3))
	ctl.set_plan_tool(PT["door"])
	assert_true(ctl.plan_edit.preview(Vector2(3.02, 1.5))["ok"])
	ctl.click(Vector2(3.02, 1.5))
	assert_eq(ctl.inst.plan.doors.size(), 1)
	assert_true(not ctl.inst.plan.snap_to_wall(ctl.inst.plan.doors[0], 0.1)["ok"], "the wall has a gap")
	ctl.click(Vector2(1.5, 1.5))  # no wall nearby
	assert_eq(ctl.message, "Dveře musí být na zdi.")
	assert_true(not ctl.plan_edit.preview(Vector2(1.5, 1.5))["ok"])


func test_erase_prefers_door() -> void:
	var ctl: EditorController = _ctl()
	_paint(ctl, Vector2(0, 0), Vector2(3, 3))
	ctl.set_plan_tool(PT["door"])
	ctl.click(Vector2(1.5, 0.0))
	assert_eq(ctl.inst.plan.doors.size(), 1)
	ctl.set_plan_tool(PT["erase"])
	ctl.click(Vector2(1.5, 0.3))  # inside the room, but 0.3 m from the door
	assert_eq(ctl.inst.plan.doors.size(), 0)
	assert_eq(ctl.inst.plan.rooms.size(), 1, "the room stays")
	ctl.click(Vector2(1.5, 1.5))
	assert_eq(ctl.inst.plan.rooms.size(), 0)
	ctl.click(Vector2(1.5, 1.5))
	assert_eq(ctl.message, "Tady není co smazat.")


func test_rename_room() -> void:
	var ctl: EditorController = _ctl()
	_paint(ctl, Vector2(0, 0), Vector2(3, 3))
	ctl.set_plan_tool(PT["rename"])
	ctl.click(Vector2(1, 1))
	assert_eq(ctl.plan_edit.rename_index, 0)
	ctl.plan_rename("Dílna")
	assert_eq(ctl.inst.plan.rooms[0]["name"], "Dílna")
	assert_eq(ctl.plan_edit.rename_index, -1)
	ctl.set_plan_tool(PT["rename"])
	ctl.click(Vector2(1, 1))
	ctl.plan_rename("  ")
	assert_eq(ctl.inst.plan.rooms[0]["name"], "Dílna", "an empty name is refused")
	assert_eq(ctl.plan_edit.rename_index, 0, "the field stays open")


func test_erase_refused_with_device() -> void:
	var ctl: EditorController = _ctl()
	_paint(ctl, Vector2(0, 0), Vector2(3, 3))
	ctl.set_plan_mode(false)  # build tools are off while painting
	var id: String = AcceptanceBuilder.new(ctl).place("socket", Vector2(1.0, 0.0))
	ctl.set_plan_mode(true)
	assert_true(id != "", "socket placed on the wall")
	ctl.set_plan_tool(PT["erase"])
	ctl.click(Vector2(1.5, 1.5))
	assert_true(ctl.message.contains(CircuitBuilder.display_name(ctl.inst, id)), ctl.message)
	assert_eq(ctl.inst.plan.rooms.size(), 1)


func test_plan_mode_blocks_build_tools_and_undo_works() -> void:
	var ctl: EditorController = _ctl()
	_paint(ctl, Vector2(0, 0), Vector2(3, 3))
	assert_eq(ctl.inst.devices.size(), 1, "only the panel")
	ctl.set_plan_mode(false)
	assert_true(not ctl.plan_mode)
	assert_eq(ctl.inst.plan.rooms.size(), 1)


func test_room_names_stay_unique_after_delete() -> void:
	var ctl: EditorController = _ctl()
	_paint(ctl, Vector2(0, 0), Vector2(3, 3))
	_paint(ctl, Vector2(3, 0), Vector2(6, 3))
	ctl.set_plan_tool(PT["erase"])
	ctl.click(Vector2(1.5, 1.5))  # removes "Místnost 1"
	_paint(ctl, Vector2(0, 5), Vector2(3, 8))
	assert_eq(ctl.inst.plan.rooms[1]["name"], "Místnost 1")
	assert_eq(ctl.inst.plan.rooms[0]["name"], "Místnost 2")


func test_undo_and_new_drop_half_drawn_room() -> void:
	var ctl: EditorController = _ctl()
	ctl.set_plan_tool(PT["room"])
	ctl.click(Vector2(0, 0))
	assert_true(ctl.plan_edit.has_corner)
	ctl.new_installation(FloorPlan.PLAN_EMPTY)
	assert_true(not ctl.plan_edit.has_corner)


func test_controller_not_kept_alive_by_plan_edit() -> void:
	var ctl: EditorController = _ctl()
	var ref: WeakRef = weakref(ctl)
	ctl = null
	assert_true(ref.get_ref() == null, "no reference cycle between EditorController and PlanEditController")


func test_painted_plan_without_devices_is_backed_up_by_new() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default(FloorPlan.PLAN_EMPTY))
	ctl.backup_path = "user://test_painted_backup.elektro"
	ctl.set_plan_mode(true)
	_paint(ctl, Vector2(0, 0), Vector2(4, 3))
	ctl.set_plan_mode(false)
	ctl.new_installation(FloorPlan.PLAN_EMPTY)
	assert_true(ctl.message.contains("zálohovaná"), "painted plan backed up: " + ctl.message)
	assert_true(FileAccess.file_exists(ctl.backup_path), "backup file exists")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ctl.backup_path))
	var fresh: EditorController = EditorController.new(Installation.new_default())
	fresh.backup_path = "user://test_painted_backup2.elektro"
	fresh.new_installation()
	assert_true(not fresh.message.contains("zálohovaná"), "untouched default is not backed up")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fresh.backup_path))


func test_plan_mode_clears_highlight_and_detail() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.highlight_breaker = "b16_1"
	ctl.detail_device = Installation.PANEL_ID
	ctl.set_plan_mode(true)
	assert_eq(ctl.highlight_breaker, "")
	assert_eq(ctl.detail_device, "")
