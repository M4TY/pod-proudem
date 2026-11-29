extends TestCase


func _ctl() -> EditorController:
	return EditorController.new(Installation.new_default())


func _place(ctl: EditorController, type_id: String, pos: Vector2) -> String:
	return AcceptanceBuilder.new(ctl).place(type_id, pos)


func test_undo_redo_place_device() -> void:
	var ctl: EditorController = _ctl()
	var id: String = _place(ctl, "socket", Vector2(1.0, 0.0))
	assert_true(id != "")
	assert_true(ctl.undo())
	assert_true(not ctl.inst.devices.has(id))
	assert_true(ctl.can_redo())
	assert_true(ctl.redo())
	assert_true(ctl.inst.devices.has(id))


func test_undo_wire_connection_from_detail() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	var ctl: EditorController = EditorController.new(inst)
	ctl.tick(0.1)
	var dc: DetailController = DetailController.new(ctl, s)
	dc.click_end(c + ".L/b")
	dc.click_point(s + "/L")
	assert_eq(inst.connections[c + ".L/b"], s + "/L")
	assert_true(ctl.undo())
	assert_true(not ctl.inst.connections.has(c + ".L/b"))


func test_new_edit_clears_redo() -> void:
	var ctl: EditorController = _ctl()
	_place(ctl, "socket", Vector2(1.0, 0.0))
	ctl.undo()
	assert_true(ctl.can_redo())
	_place(ctl, "socket", Vector2(2.2, 0.0))
	assert_true(not ctl.can_redo())


func test_undo_closes_detail_of_removed_device() -> void:
	var ctl: EditorController = _ctl()
	var id: String = _place(ctl, "junction_box", Vector2(1.0, 0.0))
	assert_true(id != "")
	ctl.open_detail(id)
	assert_eq(ctl.detail_device, id)
	ctl.selected = id
	var epoch: int = ctl.model_epoch
	assert_true(ctl.undo())
	assert_eq(ctl.detail_device, "")
	assert_eq(ctl.selected, "")
	assert_true(ctl.model_epoch > epoch)


func test_undo_new_installation_and_load() -> void:
	var ctl: EditorController = _ctl()
	AcceptanceBuilder.new(ctl).build_all()
	var count: int = ctl.inst.devices.size()
	assert_true(count > 1)
	ctl.backup_path = "user://test_undo_backup.elektro"
	ctl.new_installation()
	assert_eq(ctl.inst.devices.size(), 1)
	assert_true(ctl.undo())
	assert_eq(ctl.inst.devices.size(), count)
	# load another build, then undo back
	var other: EditorController = _ctl()
	_place(other, "socket", Vector2(1.0, 0.0))
	var path: String = "user://test_undo_other.elektro"
	assert_true(other.save_to(path))
	assert_true(ctl.load_from(path))
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ctl.backup_path))
	assert_true(ctl.inst.devices.size() != count)
	assert_true(ctl.undo())
	assert_eq(ctl.inst.devices.size(), count)


func test_ids_not_reused_after_undo() -> void:
	var ctl: EditorController = _ctl()
	var x: String = _place(ctl, "switch_1", Vector2(1.0, 0.0))
	assert_true(x != "")
	ctl.toggle_switch(x)
	assert_true(ctl.undo())
	assert_true(not ctl.inst.devices.has(x))
	var y: String = _place(ctl, "switch_1", Vector2(1.0, 0.0))
	assert_true(y != "")
	assert_true(y != x)


func test_undo_limit() -> void:
	var ctl: EditorController = _ctl()
	for i: int in range(105):
		ctl.inst.add_device("socket", Vector2(0.5 + 0.1 * i, 0.0))
		ctl.checkpoint()
	var n: int = 0
	while ctl.undo():
		n += 1
		assert_true(n <= 200)
	assert_true(n <= EditorController.UNDO_LIMIT)
	assert_true(n > 0)


func test_undo_on_empty_history() -> void:
	var ctl: EditorController = _ctl()
	var count: int = ctl.inst.devices.size()
	var rev: int = ctl.inst.revision
	assert_true(not ctl.undo())
	assert_true(not ctl.redo())
	assert_eq(ctl.inst.devices.size(), count)
	assert_eq(ctl.inst.revision, rev)


func test_restore_rejects_broken_snapshot() -> void:
	var ctl: EditorController = _ctl()
	_place(ctl, "socket", Vector2(1.0, 0.0))
	ctl.checkpoint()
	var n: int = ctl.inst.devices.size()
	assert_true(not ctl._restore({"version": 99}), "invalid snapshot refused")
	assert_eq(ctl.inst.devices.size(), n, "model untouched")
