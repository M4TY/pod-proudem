extends TestCase

const SAVE: String = "user://test_job_session.elektro"
const PROG: String = "user://test_job_session_progress.cfg"
const FREE: String = "user://test_job_session_free.elektro"


func _ctl() -> EditorController:
	var c: EditorController = EditorController.new(Installation.new_default())
	c.backup_path = "user://test_job_session_backup.elektro"
	c.free_build_path = FREE
	return c


func _cleanup() -> void:
	for p: String in [SAVE, PROG, FREE, "user://test_job_session_backup.elektro"]:
		DirAccess.remove_absolute(p)


func _kitchen_job() -> EditorController:
	var c: EditorController = _ctl()
	c.start_job("kitchen_sockets")
	var b: AcceptanceBuilder = AcceptanceBuilder.new(c)
	b.main_switch(false)
	assert_true(bool(b.build_kitchen()["ok"]), "reference kitchen built")
	b.main_switch(true)
	return c


func test_undo_redo_carry_job() -> void:
	_cleanup()
	var c: EditorController = _ctl()
	c.start_job("hall_light")
	c.new_installation()
	assert_eq(c.job_id, "")
	assert_true(c.undo())
	assert_eq(c.job_id, "hall_light")
	assert_true(c.redo())
	assert_eq(c.job_id, "")
	_cleanup()


func test_undo_after_loading_job_save_restores_free_build() -> void:
	_cleanup()
	var j: EditorController = _ctl()
	j.start_job("kitchen_sockets")
	assert_true(j.save_to(SAVE))
	var c: EditorController = _ctl()
	assert_true(c.load_from(SAVE))
	assert_eq(c.job_id, "kitchen_sockets")
	assert_true(c.undo())
	assert_eq(c.job_id, "")
	assert_true(c.redo())
	assert_eq(c.job_id, "kitchen_sockets")
	_cleanup()


func test_submit_passing_records_and_failing_keeps_best() -> void:
	var c: EditorController = _kitchen_job()
	var pr: JobProgress = JobProgress.new(PROG)
	var res: Dictionary = c.submit_job(pr)
	assert_true(bool(res["passed"]), "reference kitchen passes")
	assert_true(pr.stars("kitchen_sockets") > 0)
	var best: int = pr.stars("kitchen_sockets")
	c.start_job("kitchen_sockets")
	assert_true(not bool(c.submit_job(pr)["passed"]))
	assert_eq(pr.stars("kitchen_sockets"), best)
	_cleanup()


func test_start_job_sets_state() -> void:
	_cleanup()
	var c: EditorController = _ctl()
	c.start_job("fix_pe")
	assert_eq(c.job_id, "fix_pe")
	assert_eq(c.message, JobCatalog.job("fix_pe")["title"])
	assert_true(not c.can_undo())
	assert_true(c.inst.devices.size() > 1, "start installation loaded")
	_cleanup()


func test_start_job_blocks_undo_into_previous_build() -> void:
	_cleanup()
	var c: EditorController = _ctl()
	c.new_installation(FloorPlan.PLAN_FLAT)
	c.start_job("hall_light")
	assert_true(not c.can_undo())
	assert_eq(c.inst.plan.to_dict(), FloorPlan.create(FloorPlan.PLAN_KITCHEN).to_dict())
	_cleanup()


func test_unknown_job_does_nothing() -> void:
	_cleanup()
	var c: EditorController = _ctl()
	var before: Dictionary = InstallationIO.to_dict(c.inst)
	c.start_job("nope")
	assert_eq(c.job_id, "")
	assert_eq(InstallationIO.to_dict(c.inst), before)
	assert_eq(c.message, "Neznámá zakázka.")
	assert_eq(c.check_job(), {})
	assert_eq(c.submit_job(JobProgress.new(PROG)), {})
	_cleanup()


func test_new_installation_clears_job() -> void:
	_cleanup()
	var c: EditorController = _ctl()
	c.start_job("hall_light")
	c.new_installation()
	assert_eq(c.job_id, "")
	_cleanup()


func test_save_load_round_trip_keeps_job() -> void:
	_cleanup()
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
	_cleanup()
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
	_cleanup()
	var c: EditorController = _ctl()
	c.start_job("hall_light")
	var pr: JobProgress = JobProgress.new(PROG)
	var res: Dictionary = c.submit_job(pr)
	assert_true(not bool(res["passed"]), "start state does not pass")
	assert_eq(pr.stars("hall_light"), 0)
	assert_true(not c.check_job().is_empty())
	_cleanup()


func test_free_build_survives_jobs() -> void:
	_cleanup()
	var c: EditorController = _ctl()
	assert_true(not c.has_free_build(), "nothing saved yet")
	var b: AcceptanceBuilder = AcceptanceBuilder.new(c)
	b.insert_typical_panel()
	b.place("socket", Vector2(3.2, 0.0))
	var mine: Dictionary = InstallationIO.to_dict(c.inst)
	mine.erase("counters")  # id counters only ever grow across model swaps
	c.start_job("hall_light")
	assert_true(c.has_free_build(), "leaving a free build for a job keeps it")
	c.start_job("kitchen_sockets")  # Další zakázka: must not overwrite the free build
	c.start_job("fix_pe")
	assert_true(c.restore_free_build(), "restored")
	assert_eq(c.job_id, "")
	var back: Dictionary = InstallationIO.to_dict(c.inst)
	back.erase("counters")
	assert_eq(back, mine, "the free build is back")
	_cleanup()


func test_empty_free_build_is_not_kept() -> void:
	_cleanup()
	var c: EditorController = _ctl()
	c.start_job("hall_light")
	assert_true(not c.has_free_build(), "an empty build is not worth a slot")
	assert_true(not c.restore_free_build(), "nothing to restore")
	assert_eq(c.job_id, "hall_light")
	_cleanup()


func test_plan_mode_refused_during_job() -> void:
	_cleanup()
	var c: EditorController = _ctl()
	c.set_plan_mode(true)
	c.start_job("hall_light")
	assert_true(not c.plan_mode, "starting a job leaves plan painting")
	c.set_plan_mode(true)
	assert_true(not c.plan_mode, "no plan painting in a job")
	assert_eq(c.message, "V zakázce se půdorys nemění.")
	c.new_installation()
	c.set_plan_mode(true)
	assert_true(c.plan_mode, "free build may paint")
	_cleanup()


func test_submit_reports_progress_save_failure() -> void:
	_cleanup()
	var c: EditorController = _kitchen_job()
	var pr: JobProgress = JobProgress.new("user://no_such_dir_for_test/progress.cfg")
	var res: Dictionary = c.submit_job(pr)
	assert_true(bool(res["passed"]), "reference kitchen passes")
	assert_true(pr.stars("kitchen_sockets") > 0, "stars kept in memory")
	assert_eq(c.message, "Postup se nepodařilo uložit.")
	_cleanup()


func test_restore_free_build_is_not_undoable_into_the_job() -> void:
	var p: String = "user://test_free_build_undo.elektro"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var c: EditorController = EditorController.new(Installation.new_default())
	c.free_build_path = p
	c.backup_path = "user://test_free_build_undo_prev.elektro"
	AcceptanceBuilder.new(c).place("socket", Vector2(1.0, 0.0))
	c.start_job("hall_light")
	assert_true(c.restore_free_build())
	assert_eq(c.job_id, "")
	assert_true(not c.can_undo(), "no undo back into the job")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(c.backup_path))
