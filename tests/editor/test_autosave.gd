extends TestCase
## Autosave: delayed write after a change, restore at startup, corrupt and missing files.


func _path(name: String) -> String:
	return "user://test_autosave_%s.elektro" % name


func _rm(p: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _ctl() -> EditorController:
	return EditorController.new(Installation.new_default())


func test_autosave_waits_for_delay() -> void:
	var p: String = _path("delay")
	_rm(p)
	var ctl: EditorController = _ctl()
	assert_true(not ctl.autosave_tick(5.0, p), "unchanged model is not saved")
	AcceptanceBuilder.new(ctl).place("socket", Vector2(1.0, 0.0))
	assert_true(not ctl.autosave_tick(1.0, p), "too early")
	assert_true(not FileAccess.file_exists(p))
	assert_true(ctl.autosave_tick(1.5, p), "delay elapsed")
	assert_true(FileAccess.file_exists(p))
	assert_true(not ctl.autosave_tick(5.0, p), "nothing new to save")
	_rm(p)


func test_autosave_waits_for_quiet_after_switching() -> void:
	var p: String = _path("switch")
	_rm(p)
	var ctl: EditorController = _ctl()
	ctl.inst.insert_typical_panel()
	ctl.tick(0.1)
	ctl.autosave_tick(5.0, p)
	ctl.autosave_tick(5.0, p)
	_rm(p)
	ctl.toggle_din("b10_1")
	assert_true(not ctl.autosave_tick(1.0, p))
	assert_true(ctl.autosave_tick(2.0, p), "switch position change is autosaved too")
	_rm(p)


func test_restore_autosave_roundtrip() -> void:
	var p: String = _path("round")
	var ctl: EditorController = _ctl()
	var id: String = AcceptanceBuilder.new(ctl).place("socket", Vector2(1.0, 0.0))
	assert_true(ctl.save_to(p))
	var fresh: EditorController = _ctl()
	assert_true(fresh.restore_autosave(p), "restore reports success")
	assert_true(fresh.inst.devices.has(id), "device restored")
	assert_true(not fresh.can_undo(), "restore is not undoable")
	assert_true(not fresh.can_redo())
	assert_true(not fresh.autosave_tick(5.0, p), "restored state is not re-saved")
	_rm(p)


func test_restore_corrupt_autosave() -> void:
	var p: String = _path("corrupt")
	var f: FileAccess = FileAccess.open(p, FileAccess.WRITE)
	f.store_string("xx")
	f.close()
	var ctl: EditorController = _ctl()
	AcceptanceBuilder.new(ctl).place("socket", Vector2(1.0, 0.0))
	assert_true(not ctl.restore_autosave(p), "corrupt file reports failure")
	assert_eq(ctl.inst.devices.size(), 1, "only the panel")
	assert_true(ctl.message.contains("poškozené"), ctl.message)
	assert_true(not ctl.can_undo())
	_rm(p)
	_rm(p.get_basename() + ".bad.elektro")


func test_restore_missing_autosave() -> void:
	var ctl: EditorController = _ctl()
	assert_true(not ctl.restore_autosave(_path("missing")), "missing file reports failure")
	assert_eq(ctl.inst.devices.size(), 1)
	assert_eq(ctl.message, "")


func test_restore_corrupt_autosave_keeps_bad_file() -> void:
	var p: String = _path("badkeep")
	var bad: String = p.get_basename() + ".bad.elektro"
	_rm(bad)
	var f: FileAccess = FileAccess.open(p, FileAccess.WRITE)
	f.store_string("xx")
	f.close()
	_ctl().restore_autosave(p)
	assert_true(not FileAccess.file_exists(p), "bad file moved away")
	assert_true(FileAccess.file_exists(bad), "bad file kept")
	_rm(bad)
	_rm(p)


func test_failed_autosave_retries_and_keeps_signature() -> void:
	var p: String = "user://test_no_such_dir/autosave.elektro"
	var ctl: EditorController = _ctl()
	AcceptanceBuilder.new(ctl).place("socket", Vector2(1.0, 0.0))
	assert_true(not ctl.autosave_tick(2.5, p), "write fails")
	assert_true(ctl.message.begins_with("Automatické uložení selhalo: "), ctl.message)
	assert_true(not ctl.autosave_tick(1.0, p), "waits before retrying")
	ctl.message = ""
	assert_true(not ctl.autosave_tick(1.5, p), "retries after the delay and fails again")
	assert_true(not ctl.message.is_empty(), "second attempt was made")
	# force-save also reports and does not mark the state as saved
	ctl.message = ""
	ctl.autosave_force(p)
	assert_true(ctl.message.begins_with("Automatické uložení selhalo: "), ctl.message)
	var good: String = _path("retry_ok")
	_rm(good)
	assert_true(ctl.autosave_tick(2.5, good), "still unsaved, saves to a good path")
	_rm(good)


func test_autosave_fires_while_meter_runs() -> void:
	var p: String = _path("meter")
	_rm(p)
	var ctl: EditorController = _ctl()
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	ctl.tick(0.1)
	ctl.autosave_tick(5.0, p)
	ctl.autosave_tick(5.0, p)
	_rm(p)
	ctl.set_appliance(ids["k1"], "kettle")
	ctl.speed = 100.0
	var saved: bool = false
	for i: int in range(40):
		ctl.tick(0.1)  # the meter keeps changing every step
		if ctl.autosave_tick(0.1, p):
			saved = true
			break
	assert_true(saved, "autosave fires although the meter keeps running")
	_rm(p)
