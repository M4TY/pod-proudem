extends TestCase


func _path(tag: String) -> String:
	var p: String = "user://test_progress_%s.cfg" % tag
	DirAccess.remove_absolute(p)
	return p


func test_first_job_open_rest_locked() -> void:
	var pr: JobProgress = JobProgress.new(_path("locked"))
	assert_true(pr.unlocked("hall_light"))
	assert_true(not pr.unlocked("kitchen_sockets"))


func test_star_unlocks_next() -> void:
	var p: String = _path("unlock")
	var pr: JobProgress = JobProgress.new(p)
	pr.record("hall_light", 1)
	assert_true(pr.unlocked("kitchen_sockets"))
	assert_true(not pr.unlocked("fix_tripping"))
	DirAccess.remove_absolute(p)


func test_best_stars_kept_and_saved() -> void:
	var p: String = _path("best")
	var pr: JobProgress = JobProgress.new(p)
	pr.record("hall_light", 3)
	pr.record("hall_light", 1)
	assert_eq(pr.stars("hall_light"), 3)
	assert_eq(JobProgress.new(p).stars("hall_light"), 3)
	DirAccess.remove_absolute(p)


func test_corrupt_file_is_empty_progress() -> void:
	var p: String = _path("corrupt")
	var f: FileAccess = FileAccess.open(p, FileAccess.WRITE)
	f.store_string("xx")
	f.close()
	var pr: JobProgress = JobProgress.new(p)
	for id: String in JobCatalog.ids():
		assert_eq(pr.stars(id), 0)
	assert_true(pr.unlocked("hall_light"))
	assert_true(not pr.unlocked("kitchen_sockets"))
	DirAccess.remove_absolute(p)


func test_total_earned() -> void:
	var p: String = _path("total")
	var pr: JobProgress = JobProgress.new(p)
	pr.record("hall_light", 3)
	assert_near(pr.total_earned(), roundf(float(JobCatalog.job("hall_light")["reward"])), 1e-9)
	pr.record("kitchen_sockets", 1)
	assert_near(pr.total_earned(), roundf(float(JobCatalog.job("hall_light")["reward"])) + roundf(float(JobCatalog.job("kitchen_sockets")["reward"]) / 3.0), 1e-9)
	DirAccess.remove_absolute(p)


func test_unknown_id_ignored_and_bad_value_is_zero() -> void:
	var p: String = _path("bad")
	var f: FileAccess = FileAccess.open(p, FileAccess.WRITE)
	f.store_string("[jobs]\nhall_light=\"abc\"\nkitchen_sockets=2\n")
	f.close()
	var pr: JobProgress = JobProgress.new(p)
	assert_eq(pr.stars("hall_light"), 0)
	assert_eq(pr.stars("kitchen_sockets"), 2)
	pr.record("nope", 3)
	assert_eq(pr.stars("nope"), 0)
	DirAccess.remove_absolute(p)


func test_record_save_failure_keeps_stars() -> void:
	var pr: JobProgress = JobProgress.new("user://no_such_dir_for_test/progress.cfg")
	assert_true(not pr.record("hall_light", 2), "save failed")
	assert_eq(pr.stars("hall_light"), 2, "kept in memory")
	var ok_path: String = _path("save_ok")
	assert_true(JobProgress.new(ok_path).record("hall_light", 1), "save ok")
	assert_true(JobProgress.new(ok_path).record("hall_light", 0), "nothing to save is no failure")
	DirAccess.remove_absolute(ok_path)
