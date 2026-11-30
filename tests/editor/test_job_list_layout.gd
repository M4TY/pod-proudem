extends TestCase
## The job list must fit the smallest logical window (1600 × 900). In a 1600 × 900 tree six cards
## need 979 px, so the cards scroll and the Back / free-build buttons stay on screen.
## (Text wrapping is measured only inside a scene tree, which this runner lacks, so the test
## checks the structure: the cards sit in a ScrollContainer, the buttons outside it.)

const JobList := preload("res://scenes/editor/job_list.gd")
const PROGRESS_PATH: String = "user://test_job_list_progress.cfg"


func test_cards_scroll_buttons_stay() -> void:
	DirAccess.remove_absolute(PROGRESS_PATH)
	var list: Control = JobList.new()
	list.open(JobProgress.new(PROGRESS_PATH), true)
	var grid: Node = list.get("_grid")
	var scroll: ScrollContainer = null
	var n: Node = grid.get_parent()
	while n != null and n != list:
		if n is ScrollContainer:
			scroll = n
		n = n.get_parent()
	assert_true(scroll != null, "job cards sit in a ScrollContainer")
	if scroll != null:
		assert_true(scroll.size_flags_vertical & Control.SIZE_EXPAND != 0, "the scroll area takes the free height")
		assert_true(not scroll.is_ancestor_of(list.get("_free")), "bottom buttons stay outside the scroll area")
	list.free()
