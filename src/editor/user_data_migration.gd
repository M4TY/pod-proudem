class_name UserDataMigration
extends RefCounted
## The game was renamed from ElektroGame to Pod proudem. Godot keeps user:// under the project name,
## so the rename moved it. On the first start after the rename, saves (*.elektro), progress and
## settings (*.cfg) are copied from the old folder. Files already in the new folder are never
## overwritten, and a marker file makes sure it happens only once.

const OLD_NAME: String = "ElektroGame"
const MARKER: String = ".migrated_from_elektrogame"


## Copies from the old project's folder next to the current user:// folder. Returns files copied.
static func run() -> int:
	var new_dir: String = OS.get_user_data_dir()
	return migrate(new_dir.get_base_dir().path_join(OLD_NAME), new_dir)


## Copies *.elektro and *.cfg (not screenshot data, shot_*) from old_dir into new_dir.
static func migrate(old_dir: String, new_dir: String) -> int:
	if old_dir == new_dir or not DirAccess.dir_exists_absolute(old_dir):
		return 0
	if FileAccess.file_exists(new_dir.path_join(MARKER)):
		return 0
	DirAccess.make_dir_recursive_absolute(new_dir)
	var copied: int = 0
	for f: String in DirAccess.get_files_at(old_dir):
		if f.begins_with("shot_") or not f.get_extension() in ["elektro", "cfg"]:
			continue
		if FileAccess.file_exists(new_dir.path_join(f)):
			continue
		if DirAccess.copy_absolute(old_dir.path_join(f), new_dir.path_join(f)) == OK:
			copied += 1
	var marker: FileAccess = FileAccess.open(new_dir.path_join(MARKER), FileAccess.WRITE)
	if marker != null:
		marker.store_string("copied %d files from %s\n" % [copied, old_dir])
		marker.close()
	return copied
