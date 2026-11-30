extends TestCase
## Moving a WAGO inside a box or the panel: its own position, kept in saves and undo; wires stay in it.


func test_move_wago_keeps_wires_and_survives_save() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	var box: String = b.place("junction_box", Vector2(5.5, 1.0))
	var w: String = b.add_wago(box)
	var c: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, box)
	assert_true(b.wire_cores(box, c, "b", {"PE": w}))
	var wago_id: String = w.get_slice("/", 1)
	var rev: int = ctl.inst.revision
	assert_true(ctl.inst.move_wago(box, wago_id, Vector2(0.3, 0.6)))
	assert_true(ctl.inst.revision > rev)
	assert_true(not ctl.inst.move_wago(box, "w99", Vector2(0.3, 0.6)), "unknown WAGO")
	var dc: DetailController = DetailController.new(ctl, box)
	var pt: Dictionary = _point(dc, w)
	assert_near((pt["pos"] as Vector2).x, 0.3, 1e-6)
	assert_near((pt["pos"] as Vector2).y, 0.6, 1e-6)
	assert_true(bool(pt.get("moved", false)))
	assert_eq(int(pt["used"]), 1, "the wire stays in the moved WAGO")
	var copy: Installation = InstallationIO.from_dict(JSON.parse_string(JSON.stringify(InstallationIO.to_dict(ctl.inst))))["inst"]
	var pos: Vector2 = DetailController.new(EditorController.new(copy), box).layout()["points"].filter(
			func(p: Dictionary) -> bool: return p["id"] == w)[0]["pos"]
	assert_near(pos.x, 0.3, 1e-6, "position kept in the save")


func test_detail_move_wago_clamps_and_is_undoable() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	var w: String = b.add_wago(Installation.PANEL_ID)
	ctl.checkpoint()
	var dc: DetailController = DetailController.new(ctl, Installation.PANEL_ID)
	var before: Vector2 = _point(dc, w)["pos"]
	dc.move_wago(w, Vector2(1.5, -0.2))
	var after: Vector2 = _point(dc, w)["pos"]
	assert_true(after.x < 1.0 and after.y > 0.0, "kept inside the box")
	ctl.checkpoint()
	ctl.undo()
	assert_near((_point(dc, w)["pos"] as Vector2).x, before.x, 1e-6, "undo puts it back")


func _point(dc: DetailController, id: String) -> Dictionary:
	for p: Dictionary in dc.layout()["points"]:
		if p["id"] == id:
			return p
	return {}
