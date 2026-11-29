extends TestCase
## Removing a WAGO: its wire ends come loose, the change is undoable.


func test_remove_wago_frees_its_wire_ends() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	var box: String = b.place("junction_box", Vector2(5.5, 1.0))
	var w: String = b.add_wago(box)
	var c: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, box)
	assert_true(b.wire_cores(box, c, "b", {"PE": w}))
	var wago_id: String = w.get_slice("/", 1)
	var rev: int = ctl.inst.revision
	assert_true(ctl.inst.remove_wago(box, wago_id))
	assert_eq((ctl.inst.devices[box] as PlacedDevice).wagos.size(), 0)
	for end: String in ctl.inst.connections:
		assert_true(str(ctl.inst.connections[end]) != w, "no end left on the removed WAGO")
	assert_true(ctl.inst.revision > rev)
	assert_true(not ctl.inst.remove_wago(box, wago_id), "already gone")
	assert_true(not ctl.inst.remove_wago("nope", "w1"))


func test_detail_remove_wago_reports_and_is_undoable() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	var box: String = b.place("junction_box", Vector2(5.5, 1.0))
	var w: String = b.add_wago(box)
	ctl.checkpoint()
	var dc: DetailController = DetailController.new(ctl, box)
	dc.remove_wago(w)
	assert_eq((ctl.inst.devices[box] as PlacedDevice).wagos.size(), 0)
	assert_true(ctl.message.contains("WAGO"), ctl.message)
	ctl.undo()
	assert_eq((ctl.inst.devices[box] as PlacedDevice).wagos.size(), 1, "undo brings the WAGO back")
