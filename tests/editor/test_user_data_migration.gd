extends TestCase
## The game was renamed (ElektroGame -> Pod proudem), which moves user://. Saves, progress and
## settings are copied once from the old folder, never over newer files and never twice.

const ROOT: String = "user://test_migration"


func _write(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _reset() -> Array[String]:
	for sub: String in ["old", "new"]:
		var dir: String = ROOT + "/" + sub
		DirAccess.make_dir_recursive_absolute(dir)
		for f: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir + "/" + f)
		DirAccess.remove_absolute(dir + "/" + UserDataMigration.MARKER)  # hidden: not listed above
	var old_dir: String = ProjectSettings.globalize_path(ROOT + "/old")
	var new_dir: String = ProjectSettings.globalize_path(ROOT + "/new")
	return [old_dir, new_dir]


func test_copies_saves_progress_and_settings() -> void:
	var d: Array[String] = _reset()
	_write(d[0] + "/autosave.elektro", "save")
	_write(d[0] + "/progress.cfg", "stars")
	_write(d[0] + "/settings.cfg", "mute")
	_write(d[0] + "/house3d.png", "screenshot")
	_write(d[0] + "/shot_progress.cfg", "shot")
	assert_eq(UserDataMigration.migrate(d[0], d[1]), 3)
	assert_eq(_read(d[1] + "/autosave.elektro"), "save")
	assert_eq(_read(d[1] + "/progress.cfg"), "stars")
	assert_true(not FileAccess.file_exists(d[1] + "/house3d.png"), "screenshots stay behind")
	assert_true(not FileAccess.file_exists(d[1] + "/shot_progress.cfg"), "screenshot data stays behind")


func test_never_overwrites_and_runs_once() -> void:
	var d: Array[String] = _reset()
	_write(d[0] + "/autosave.elektro", "old")
	_write(d[1] + "/autosave.elektro", "new")
	_write(d[0] + "/progress.cfg", "stars")
	assert_eq(UserDataMigration.migrate(d[0], d[1]), 1)
	assert_eq(_read(d[1] + "/autosave.elektro"), "new", "newer file kept")
	DirAccess.remove_absolute(d[1] + "/progress.cfg")  # e.g. the player reset progress
	assert_eq(UserDataMigration.migrate(d[0], d[1]), 0, "second run does nothing")
	assert_true(not FileAccess.file_exists(d[1] + "/progress.cfg"))


func test_missing_old_folder() -> void:
	var d: Array[String] = _reset()
	assert_eq(UserDataMigration.migrate(d[0] + "_none", d[1]), 0)
