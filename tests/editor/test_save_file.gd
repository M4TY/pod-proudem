extends TestCase
## Save files: round trip of switching state, error handling, new installation.

const B16: String = "b16_1"


func _path(name: String) -> String:
	return "user://test_save_%s.elektro" % name


func _rm(p: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _write_text(p: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(p, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _built() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	ctl.tick(0.1)
	return [ctl, ids]


func _lights(ctl: EditorController) -> Dictionary:
	var out: Dictionary = {}
	for id: String in ctl.inst.devices:
		if (ctl.inst.devices[id] as PlacedDevice).type_id == "light":
			out[id] = bool(ctl.device_state(id).get("lit", false))
	return out


func _dins(ctl: EditorController) -> Dictionary:
	var out: Dictionary = {}
	for dn: Dictionary in (ctl.inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
		out[dn["id"]] = ctl.device_state(dn["id"]).get("closed")
	return out


func test_save_and_load_restores_lights_and_breakers() -> void:
	var setup: Array = _built()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	ctl.toggle_switch(ids["s1"])
	ctl.toggle_din(B16)
	ctl.tick(0.1)
	var lights: Dictionary = _lights(ctl)
	var dins: Dictionary = _dins(ctl)
	assert_true(lights.size() > 0, "has lights")
	var p: String = _path("roundtrip")
	assert_true(ctl.save_to(p), "saved")
	var other: EditorController = EditorController.new(Installation.new_default())
	assert_true(other.load_from(p), "loaded")
	other.tick(0.0)
	assert_eq(_lights(other), lights, "lights equal")
	assert_eq(_dins(other), dins, "din equal")
	_rm(p)


func test_load_resets_heat() -> void:
	var setup: Array = _built()
	var ctl: EditorController = setup[0]
	var b: Breaker = ctl.sim.circuit.get_element(B16) as Breaker
	b.heat = 5.0
	var p: String = _path("heat")
	assert_true(ctl.save_to(p), "saved")
	ctl.backup_path = _path("heat_backup")
	assert_true(ctl.load_from(p), "loaded")
	_rm(ctl.backup_path)
	assert_eq((ctl.sim.circuit.get_element(B16) as Breaker).heat, 0.0, "heat reset")
	_rm(p)


func test_load_broken_file_keeps_model() -> void:
	var setup: Array = _built()
	var ctl: EditorController = setup[0]
	var rev: int = ctl.inst.revision
	var n: int = ctl.inst.devices.size()
	var p: String = _path("broken")
	_write_text(p, "{nesmysl")
	assert_true(not ctl.load_from(p), "fails")
	assert_true(not ctl.message.is_empty(), "message")
	assert_eq(ctl.inst.revision, rev, "revision")
	assert_eq(ctl.inst.devices.size(), n, "devices")
	_rm(p)


func _assert_rejected(ctl: EditorController, p: String, label: String) -> void:
	var rev: int = ctl.inst.revision
	var n: int = ctl.inst.devices.size()
	var epoch: int = ctl.model_epoch
	ctl.message = ""
	assert_true(not ctl.load_from(p), label + ": fails")
	assert_true(not ctl.message.is_empty(), label + ": message")
	assert_eq(ctl.inst.revision, rev, label + ": revision")
	assert_eq(ctl.inst.devices.size(), n, label + ": devices")
	assert_eq(ctl.model_epoch, epoch, label + ": epoch")


func test_load_foreign_format() -> void:
	var ctl: EditorController = _built()[0]
	var p: String = _path("foreign")
	_write_text(p, '{"format": "jiny"}')
	_assert_rejected(ctl, p, "foreign")
	_rm(p)


func test_load_missing_file() -> void:
	var ctl: EditorController = _built()[0]
	_assert_rejected(ctl, "user://test_save_neexistuje.elektro", "missing")


func test_load_installation_not_object() -> void:
	var ctl: EditorController = _built()[0]
	var p: String = _path("notobj")
	for body: String in ['null', '"x"', '[1]']:
		_write_text(p, '{"format": "%s", "installation": %s}' % [SaveFile.FORMAT, body])
		_assert_rejected(ctl, p, "installation " + body)
	_write_text(p, "[1, 2]")
	_assert_rejected(ctl, p, "top-level array")
	_rm(p)


func test_load_connection_to_missing_point() -> void:
	var ctl: EditorController = _built()[0]
	var d: Dictionary = InstallationIO.to_dict(ctl.inst)
	var conns: Dictionary = d["connections"]
	assert_true(conns.size() > 0, "has connections")
	conns[conns.keys()[0]] = "neexistuje/x"
	var p: String = _path("badpoint")
	_write_text(p, JSON.stringify({"format": SaveFile.FORMAT, "installation": d, "switching": {}}))
	_assert_rejected(ctl, p, "bad point")
	_rm(p)


func test_new_installation_clears_and_bumps_epoch() -> void:
	var setup: Array = _built()
	var ctl: EditorController = setup[0]
	ctl.open_detail(Installation.PANEL_ID)
	var epoch: int = ctl.model_epoch
	ctl.backup_path = _path("new_backup")
	ctl.new_installation()
	_rm(ctl.backup_path)
	assert_eq(ctl.inst.devices.size(), 1, "only panel")
	assert_true(ctl.inst.devices.has(Installation.PANEL_ID), "panel")
	assert_eq(ctl.detail_device, "", "detail closed")
	assert_true(ctl.model_epoch > epoch, "epoch")


func test_apply_switching_ignores_unknown_ids() -> void:
	var setup: Array = _built()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var sw: SwitchElement = ctl.sim.circuit.get_element(ids["s1"]) as SwitchElement
	var before: Array[bool] = sw.state.duplicate()
	var state: Dictionary = {
		"neexistuje": {"closed": false},
		ids["s1"]: {"state": [true, false, true, true, true]},
		B16: {"closed": false},
	}
	SaveFile.apply_switching(ctl.sim.circuit, state)
	assert_eq(sw.state, before, "wrong-size state skipped")
	assert_true(not (ctl.sim.circuit.get_element(B16) as Breaker).closed, "breaker applied")


func test_write_unwritable_path_returns_error() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var p: String = "user://no_such_dir_xyz/x.elektro"
	assert_true(SaveFile.write(p, ctl.inst, ctl.sim.circuit) != "", "error message")
	assert_true(not FileAccess.file_exists(p))


func test_write_overwrites_without_leftover_tmp() -> void:
	var p: String = _path("overwrite")
	_write_text(p, "old")
	var ctl: EditorController = EditorController.new(Installation.new_default())
	assert_eq(SaveFile.write(p, ctl.inst, ctl.sim.circuit), "")
	assert_true(SaveFile.read(p)["ok"], "new content readable")
	assert_true(not FileAccess.file_exists(p + ".tmp"), "tmp renamed away")
	_rm(p)


func test_new_installation_backs_up_previous_build() -> void:
	var setup: Array = _built()
	var ctl: EditorController = setup[0]
	var n: int = ctl.inst.devices.size()
	ctl.backup_path = _path("backup_new")
	_rm(ctl.backup_path)
	ctl.new_installation()
	assert_eq(ctl.message, "Nová stavba. Předchozí je zálohovaná.")
	var res: Dictionary = SaveFile.read(ctl.backup_path)
	assert_true(bool(res["ok"]), "backup readable")
	assert_eq((res["inst"] as Installation).devices.size(), n, "backup holds the old build")
	_rm(ctl.backup_path)


func test_new_installation_of_empty_build_writes_no_backup() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.backup_path = _path("backup_empty")
	_rm(ctl.backup_path)
	ctl.new_installation()
	assert_true(not FileAccess.file_exists(ctl.backup_path), "nothing to back up")
	assert_eq(ctl.message, "Nová stavba.")


func test_load_backs_up_previous_build() -> void:
	var setup: Array = _built()
	var ctl: EditorController = setup[0]
	var n: int = ctl.inst.devices.size()
	var p: String = _path("backup_load_src")
	var other: EditorController = EditorController.new(Installation.new_default())
	assert_true(other.save_to(p))
	ctl.backup_path = _path("backup_load")
	_rm(ctl.backup_path)
	assert_true(ctl.load_from(p), "loaded")
	var res: Dictionary = SaveFile.read(ctl.backup_path)
	assert_true(bool(res["ok"]), "backup readable")
	assert_eq((res["inst"] as Installation).devices.size(), n)
	_rm(ctl.backup_path)
	_rm(p)
