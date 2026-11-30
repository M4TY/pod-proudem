extends TestCase
## In a job the player works with the panels the house has: no extra (sub-)panel can be placed.


func test_no_subpanel_in_a_job() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	assert_true(b.place("subpanel", Vector2(0.0, 2.5)) != "", "free build: allowed")
	ctl.start_job("kitchen_sockets")
	var before: int = ctl.inst.devices.size()
	ctl.set_tool(EditorTool.Tool.PLACE, "subpanel")
	ctl.click(Vector2(0.0, 2.5))
	assert_eq(ctl.inst.devices.size(), before, "job: refused")
	assert_true(ctl.message.contains("rozvaděč"), "says why: %s" % ctl.message)
