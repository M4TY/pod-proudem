extends TestCase


func _built() -> Installation:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var r: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	assert_true(r["ok"], "acceptance build must succeed")
	return ctl.inst


func _through_json(inst: Installation) -> Dictionary:
	return JSON.parse_string(JSON.stringify(InstallationIO.to_dict(inst)))


func _ids(inst: Installation) -> Array:
	var out: Array = []
	for e: Element in CircuitBuilder.build(inst).elements:
		out.append(e.id)
	out.sort()
	return out


func test_round_trip_acceptance_build() -> void:
	var inst: Installation = _built()
	var res: Dictionary = InstallationIO.from_dict(_through_json(inst))
	assert_true(res["ok"], str(res["error"]))
	var back: Installation = res["inst"]
	assert_eq(JSON.stringify(InstallationIO.to_dict(back)), JSON.stringify(InstallationIO.to_dict(inst)))
	assert_near(back.total_price(), inst.total_price(), 1e-9)
	assert_eq(_ids(back), _ids(inst))


func test_round_trip_keeps_counters() -> void:
	var inst: Installation = _built()
	var back: Installation = InstallationIO.from_dict(_through_json(inst))["inst"]
	var id: String = back.add_device("socket", Vector2(4.0, 0.0))
	assert_true(id != "" and not inst.devices.has(id), "new id must not collide: " + id)


func _expect_rejected(d: Dictionary) -> void:
	var res: Dictionary = InstallationIO.from_dict(d)
	assert_true(not res["ok"])
	assert_true(res["inst"] == null)
	assert_true(not String(res["error"]).is_empty())


func test_rejects_wrong_version() -> void:
	var d: Dictionary = _through_json(_built())
	d["version"] = 2
	_expect_rejected(d)


func test_rejects_missing_key() -> void:
	var d: Dictionary = _through_json(_built())
	d.erase("wires")
	_expect_rejected(d)


func test_rejects_unknown_device_type() -> void:
	var d: Dictionary = _through_json(_built())
	d["devices"][1]["type_id"] = "nonsense"
	_expect_rejected(d)


func test_rejects_connection_to_unknown_point() -> void:
	var d: Dictionary = _through_json(_built())
	var end: String = d["connections"].keys()[0]
	d["connections"][end] = "panel/nonsense"
	_expect_rejected(d)


func test_rejects_connection_from_unknown_end() -> void:
	var d: Dictionary = _through_json(_built())
	d["connections"]["ghost/a"] = "panel/bar.N"
	_expect_rejected(d)


func test_rejects_missing_panel() -> void:
	var d: Dictionary = _through_json(Installation.new_default())
	d["devices"] = []
	_expect_rejected(d)


func test_rejects_cable_to_missing_device() -> void:
	var d: Dictionary = _through_json(_built())
	d["cables"][0]["to_device"] = "ghost"
	_expect_rejected(d)


func test_rejects_cable_to_missing_wire() -> void:
	var d: Dictionary = _through_json(_built())
	d["cables"][0]["wire_ids"][0] = "ghost.L"
	_expect_rejected(d)


func test_assign_from_keeps_reference_and_bumps_revision() -> void:
	var a: Installation = Installation.new_default()
	a.add_device("socket", Vector2(1.0, 0.0))
	var b: Installation = _built()
	var ra: int = a.revision
	var rb: int = b.revision
	a.assign_from(b)
	assert_true(a.devices == b.devices, "devices taken over")
	assert_true(a.revision > ra and a.revision > rb)
	assert_eq(a._counters.get("dev:socket"), maxi(1, int(b._counters.get("dev:socket", 0))))
	assert_eq(a._counters.get("cable"), b._counters.get("cable"))


func test_low_counters_cannot_reissue_ids() -> void:
	var inst: Installation = Installation.new_default()
	var a: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var b: String = inst.add_device("socket", Vector2(2.0, 0.0))
	var c: String = inst.add_cable("cyky_3x1_5", Installation.PANEL_ID, a, PackedVector2Array())
	var d: Dictionary = JSON.parse_string(JSON.stringify(InstallationIO.to_dict(inst)))
	d["counters"] = {}
	var res: Dictionary = InstallationIO.from_dict(d)
	assert_true(bool(res["ok"]), String(res["error"]))
	var loaded: Installation = res["inst"]
	var fresh: String = loaded.add_device("socket", Vector2(3.0, 0.0))
	assert_true(not [a, b].has(fresh), "device id %s is new" % fresh)
	var fc: String = loaded.add_cable("cyky_3x1_5", Installation.PANEL_ID, a, PackedVector2Array())
	assert_true(fc != c, "cable id is new")


func test_plan_saved_as_dict_and_old_string_accepted() -> void:
	var inst: Installation = Installation.new_default()
	var d: Dictionary = JSON.parse_string(JSON.stringify(InstallationIO.to_dict(inst)))
	assert_true(d["plan"] is Dictionary, "plan serialised as dictionary")
	var res: Dictionary = InstallationIO.from_dict(d)
	assert_true(bool(res["ok"]), String(res["error"]))
	assert_eq((res["inst"] as Installation).plan.walls, inst.plan.walls)
	d["plan"] = "kitchen_hallway"
	assert_true(bool(InstallationIO.from_dict(d)["ok"]), "old string id loads")


func test_bad_plan_rejected_in_czech() -> void:
	var d: Dictionary = JSON.parse_string(JSON.stringify(InstallationIO.to_dict(Installation.new_default())))
	d["plan"] = {"rooms": "x", "doors": []}
	var res: Dictionary = InstallationIO.from_dict(d)
	assert_true(not bool(res["ok"]))
	assert_true(String(res["error"]).contains("neplatný půdorys"), String(res["error"]))
	d["plan"] = "bogus"
	assert_true(not bool(InstallationIO.from_dict(d)["ok"]))
