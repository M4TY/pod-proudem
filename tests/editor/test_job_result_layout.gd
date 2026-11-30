extends TestCase
## "Vyděláno: … Kč" sits in a row with the stars. A word-wrapping label there gets no width and
## broke into one letter per line, so the earnings label must take the free width of its row.

const JobResult := preload("res://scenes/editor/job_result.gd")


func test_earned_label_gets_width() -> void:
	var dlg: Control = JobResult.new()
	dlg.show_result({"passed": true, "stars": 3, "earned": 2500.0, "items": []}, true)
	var found: Label = null
	for l: Node in dlg.find_children("*", "Label", true, false):
		if (l as Label).text.begins_with("Vyděláno"):
			found = l
	assert_true(found != null, "earnings label shown")
	if found != null:
		assert_true(found.autowrap_mode == TextServer.AUTOWRAP_OFF
				or found.size_flags_horizontal & Control.SIZE_EXPAND != 0,
				"label either does not wrap or expands to the free width")
	dlg.free()
