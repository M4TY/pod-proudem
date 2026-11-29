class_name JobProgress
extends RefCounted
## Best stars per job, stored in a ConfigFile. A missing or corrupt file means no progress.

const PATH: String = "user://progress.cfg"
const SECTION: String = "jobs"

var path: String
var _stars: Dictionary = {}


func _init(path_: String = PATH) -> void:
	path = path_
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for id: String in JobCatalog.ids():
		_stars[id] = _to_stars(cfg.get_value(SECTION, id, 0))


func stars(id: String) -> int:
	return int(_stars.get(id, 0))


## Keeps the best stars of the job and saves. False only when saving failed (the stars stay
## recorded in memory for this session).
func record(id: String, stars_: int) -> bool:
	if not JobCatalog.ids().has(id) or stars_ <= stars(id):
		return true
	_stars[id] = clampi(stars_, 0, 3)
	var cfg: ConfigFile = ConfigFile.new()
	for jid: String in _stars:
		cfg.set_value(SECTION, jid, _stars[jid])
	return cfg.save(path) == OK


## The first job is always open; every next one needs a star on the previous one.
func unlocked(id: String) -> bool:
	var i: int = JobCatalog.ids().find(id)
	return i == 0 or (i > 0 and stars(JobCatalog.ids()[i - 1]) >= 1)


func total_earned() -> float:
	var sum: float = 0.0
	for id: String in _stars:
		sum += roundf(float(JobCatalog.job(id)["reward"]) * stars(id) / 3.0)
	return sum


static func _to_stars(value: Variant) -> int:
	return clampi(int(value), 0, 3) if typeof(value) == TYPE_INT else 0
