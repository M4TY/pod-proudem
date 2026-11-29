extends TestCase
## Panel cover and the label strip: model state, save/load, undo.


func _inst() -> Installation:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	return inst


func _first_din(inst: Installation) -> String:
	return str((inst.devices[Installation.PANEL_ID] as PlacedDevice).din[0]["id"])


func test_cover_toggle_is_a_model_change() -> void:
	var inst: Installation = _inst()
	assert_true(not inst.panel_cover(), "panel starts open")
	var rev: int = inst.revision
	assert_true(inst.set_panel_cover(true))
	assert_true(inst.panel_cover())
	assert_true(inst.revision > rev)
	assert_true(not inst.set_panel_cover(true), "same state is no change")


func test_din_label_set_trim_and_clear() -> void:
	var inst: Installation = _inst()
	var id: String = _first_din(inst)
	assert_eq(inst.din_label(id), "")
	assert_true(inst.set_din_label(id, "  Kuchyň  "))
	assert_eq(inst.din_label(id), "Kuchyň", "trimmed")
	assert_true(not inst.set_din_label(id, "Kuchyň"), "same text is no change")
	assert_true(inst.set_din_label(id, ""))
	assert_eq(inst.din_label(id), "")
	assert_true(not inst.set_din_label("nope", "x"), "unknown device")


func test_din_label_length_is_capped() -> void:
	var inst: Installation = _inst()
	var id: String = _first_din(inst)
	inst.set_din_label(id, "x".repeat(200))
	assert_eq(inst.din_label(id).length(), Installation.DIN_LABEL_MAX)


func test_cover_and_labels_survive_save_load() -> void:
	var inst: Installation = _inst()
	var id: String = _first_din(inst)
	inst.set_din_label(id, "Světla")
	inst.set_panel_cover(true)
	var d: Variant = JSON.parse_string(JSON.stringify(InstallationIO.to_dict(inst)))
	var res: Dictionary = InstallationIO.from_dict(d)
	assert_true(res["ok"], str(res.get("error", "")))
	var back: Installation = res["inst"]
	assert_true(back.panel_cover())
	assert_eq(back.din_label(id), "Světla")


func test_old_save_without_cover_or_labels_loads() -> void:
	var inst: Installation = _inst()
	var d: Dictionary = JSON.parse_string(JSON.stringify(InstallationIO.to_dict(inst)))
	for e: Dictionary in d["devices"]:
		e.erase("cover")
		for dn: Dictionary in e["din"]:
			dn.erase("label")
	var res: Dictionary = InstallationIO.from_dict(d)
	assert_true(res["ok"], str(res.get("error", "")))
	assert_true(not (res["inst"] as Installation).panel_cover())


func test_cover_and_label_are_undoable() -> void:
	var ctl: EditorController = EditorController.new(_inst())
	ctl.tick(0.1)
	var id: String = _first_din(ctl.inst)
	ctl.inst.set_din_label(id, "Koupelna")
	ctl.checkpoint()
	ctl.inst.set_panel_cover(true)
	ctl.checkpoint()
	ctl.undo()
	assert_true(not ctl.inst.panel_cover(), "undo takes the cover off")
	ctl.undo()
	assert_eq(ctl.inst.din_label(id), "", "second undo clears the label")
