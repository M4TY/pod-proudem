extends TestCase
## The 3D view and floor-plan painting exclude each other (the controller holds the flag).


func test_view3d_ends_painting() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.set_plan_mode(true)
	ctl.set_view_3d(true)
	assert_true(ctl.view_3d)
	assert_true(not ctl.plan_mode)


func test_painting_leaves_3d() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.set_view_3d(true)
	ctl.set_plan_mode(true)
	assert_true(ctl.plan_mode)
	assert_true(not ctl.view_3d, "the plan button takes you back to the plan")
