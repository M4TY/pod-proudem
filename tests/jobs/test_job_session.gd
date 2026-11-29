extends TestCase

const SAVE: String = "user://test_job_session.elektro"
const PROG: String = "user://test_job_session_progress.cfg"


func _ctl() -> EditorController:
	var c: EditorController = EditorController.new(Installation.new_default())
	c.backup_path = "user://test_job_session_backup.elektro"
	return c


func _cleanup() -> void:
	for p: String in [SAVE, PROG, "user://test_job_session_backup.elektro"]:
		DirAccess.remove_absolute(p)


func test_start_job_sets_state() -> void:
	var c: EditorController = _ctl()
	c.start_job("fix_pe")
	assert_eq(c.job_id, "fix_pe")
	assert_eq(c.message, JobCatalog.job("fix_pe")["title"])
	assert_true(not c.can_undo())
	assert_true(c.inst.devices.size() > 1, "start installation loaded")
	_cleanup()


func test_start_job_blocks_undo_into_previous_build() -> void:
	var c: EditorController = _ctl()
	c.new_installation(FloorPlan.PLAN_FLAT)
	c.start_job("hall_light")
	assert_true(not c.can_undo())
	assert_eq(c.inst.plan.to_dict(), FloorPlan.create(FloorPlan.PLAN_KITCHEN).to_dict())
	_cleanup()


func test_unknown_job_does_nothing() -> void:
	var c: EditorController = _ctl()
	c.start_job("nope")
	assert_eq(c.job_id, "")
	assert_true(not c.message.is_empty())
	assert_eq(c.check_job(), {})
	assert_eq(c.submit_job(JobProgress.new(PROG)), {})
	_cleanup()


func test_new_installation_clears_job() -> void:
	var c: EditorController = _ctl()
	c.start_job("hall_light")
	c.new_installation()
	assert_eq(c.job_id, "")
	_cleanup()


func test_save_load_round_trip_keeps_job() -> void:
	var c: EditorController = _ctl()
	c.start_job("kitchen_sockets")
	assert_true(c.save_to(SAVE))
	assert_eq(SaveFile.read(SAVE)["job"], "kitchen_sockets")
	var d: EditorController = _ctl()
	assert_true(d.load_from(SAVE))
	assert_eq(d.job_id, "kitchen_sockets")
	var e: EditorController = _ctl()
	assert_true(e.restore_autosave(SAVE))
	assert_eq(e.job_id, "kitchen_sockets")
	_cleanup()


func test_old_save_without_job_is_free_build() -> void:
	var c: EditorController = _ctl()
	assert_true(c.save_to(SAVE))
	var f: FileAccess = FileAccess.open(SAVE, FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	data.erase("job")
	f = FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	var d: EditorController = _ctl()
	d.job_id = "hall_light"
	assert_true(d.load_from(SAVE))
	assert_eq(d.job_id, "")
	_cleanup()


func test_submit_records_only_when_passed() -> void:
	var c: EditorController = _ctl()
	c.start_job("hall_light")
	var pr: JobProgress = JobProgress.new(PROG)
	var res: Dictionary = c.submit_job(pr)
	assert_true(not bool(res["passed"]), "start state does not pass")
	assert_eq(pr.stars("hall_light"), 0)
	assert_true(not c.check_job().is_empty())
	_cleanup()
