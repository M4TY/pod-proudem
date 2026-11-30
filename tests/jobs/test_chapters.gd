extends TestCase
## Jobs come in chapters. Chapter 1 is the original six jobs; the next chapter opens once every job
## of the previous one has at least one star.

const JobList := preload("res://scenes/editor/job_list.gd")
const PATH: String = "user://test_chapters_progress.cfg"
const CH1: Array[String] = ["hall_light", "kitchen_sockets", "fix_tripping", "staircase", "fix_pe", "flat"]


func _progress() -> JobProgress:
	DirAccess.remove_absolute(PATH)
	return JobProgress.new(PATH)


func test_chapter1_unchanged() -> void:
	assert_eq(JobCatalog.ids().slice(0, 6), CH1)
	var chs: Array[Dictionary] = JobCatalog.chapters()
	assert_true(chs.size() >= 2, "two chapters")
	assert_eq(chs[0]["jobs"], CH1)
	assert_eq(JobCatalog.chapter_of("flat"), 0)
	assert_eq(JobCatalog.chapter_of("nope"), -1)


func test_chapter2_locked_until_all_ch1_starred() -> void:
	var p: JobProgress = _progress()
	assert_true(p.chapter_unlocked(0))
	for id: String in CH1.slice(0, 5):
		p.record(id, 1)
	assert_true(not p.chapter_unlocked(1), "one job of chapter 1 without a star")
	p.record("flat", 1)
	assert_true(p.chapter_unlocked(1))
	var ch2: Array = JobCatalog.chapters()[1]["jobs"]
	if not ch2.is_empty():
		assert_true(p.unlocked(ch2[0]), "first job of chapter 2 opens")


func test_within_chapter_previous_star() -> void:
	var p: JobProgress = _progress()
	assert_true(p.unlocked("hall_light"))
	assert_true(not p.unlocked("kitchen_sockets"))
	p.record("hall_light", 2)
	assert_true(p.unlocked("kitchen_sockets"))


func test_job_list_shows_chapter_cards() -> void:
	var list: Control = JobList.new()
	list.open(_progress(), false, 0)
	assert_eq(list.get("_grid").get_child_count(), 6)
	list.show_chapter(1)
	assert_eq(list.get("chapter"), 1)
	list.free()
