extends TestCase


func test_move_tool_two_clicks() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var id: String = AcceptanceBuilder.new(ctl).place("socket", Vector2(1.0, 0.0))
	ctl.tick(0.1)
	ctl.set_tool(EditorTool.Tool.MOVE)
	ctl.click(Vector2(1.0, 0.0))
	assert_eq(ctl.move_from, id)
	assert_true(ctl.hover(Vector2(2.0, 0.02))["ok"], "preview of the target")
	ctl.click(Vector2(2.0, 0.02))
	assert_eq((ctl.inst.devices[id] as PlacedDevice).position, Vector2(2.0, 0.0))
	assert_eq(ctl.move_from, "")
	assert_true(ctl.undo())
	assert_eq((ctl.inst.devices[id] as PlacedDevice).position, Vector2(1.0, 0.0))


func test_move_tool_error_keeps_selection_and_cancel() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var id: String = AcceptanceBuilder.new(ctl).place("socket", Vector2(1.0, 0.0))
	ctl.set_tool(EditorTool.Tool.MOVE)
	ctl.click(Vector2(1.0, 0.0))
	ctl.click(Vector2(2.0, 1.7))
	assert_true(ctl.message != "" and ctl.message != "Přesunuto.")
	assert_eq(ctl.move_from, id)
	ctl.cancel()
	assert_eq(ctl.move_from, "")


func test_undo_room_edit_and_save_custom_plan() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default(FloorPlan.PLAN_EMPTY))
	ctl.tick(0.1)
	assert_eq(ctl.inst.add_room("Dílna", Rect2(0, 0, 4, 3)), "")
	assert_eq(ctl.inst.add_door(Vector2(2.0, 0.0)), "")
	ctl.tick(0.1)
	var path: String = "user://test_custom_plan.elektro"
	assert_true(ctl.save_to(path))
	assert_true(ctl.undo())
	assert_eq(ctl.inst.plan.rooms.size(), 0, "the edit step is undone")
	assert_true(ctl.redo())
	assert_eq(ctl.inst.plan.rooms.size(), 1)
	var other: EditorController = EditorController.new(Installation.new_default())
	other.backup_path = "user://test_custom_plan_backup.elektro"
	assert_true(other.load_from(path))
	assert_eq(other.inst.plan.rooms, ctl.inst.plan.rooms)
	assert_eq(other.inst.plan.doors, ctl.inst.plan.doors)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(other.backup_path))


func test_new_installation_flat_and_empty() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.backup_path = "user://test_maps_backup.elektro"
	ctl.new_installation(FloorPlan.PLAN_FLAT)
	assert_eq(ctl.inst.plan.rooms.size(), 4)
	assert_true(not ctl.panel_off_wall(), "flat panel on wall")
	ctl.new_installation(FloorPlan.PLAN_EMPTY)
	assert_true(ctl.panel_off_wall(), "empty panel off wall")
	ctl.tick(1.0)
	var path: String = "user://test_empty_plan.elektro"
	assert_true(ctl.save_to(path), "save empty")
	assert_true(ctl.load_from(path), "load empty")
	assert_eq(ctl.inst.plan.rooms.size(), 0)
	assert_true(ctl.panel_off_wall(), "still off wall")
	ctl.new_installation()
	assert_eq(ctl.inst.plan.rooms.size(), 2, "default is the kitchen")
	assert_true(not ctl.panel_off_wall(), "kitchen panel on wall")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ctl.backup_path))
