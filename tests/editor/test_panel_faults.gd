extends TestCase
## Panel wiring faults the player cannot see from a light: the N bar not fed from PEN,
## and a DIN device bypassed (its in and out joined around it).


func _typical() -> EditorController:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.inst.insert_typical_panel()
	return ctl


func _din(ctl: EditorController, kind: String) -> String:
	for dn: Dictionary in (ctl.inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
		if str(Catalog.din(dn["type"]).get("kind", "")) == kind:
			return dn["id"]
	return ""


## The jumper end sitting on `point`, "" when none.
func _end_at(ctl: EditorController, point: String) -> String:
	for end: String in ctl.inst.connections:
		if ctl.inst.connections[end] == point and end.begins_with("j"):
			return end
	return ""


## Light fed straight from B10, N and PE from the bars.
func _light(ctl: EditorController) -> String:
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	var light: String = b.place("light", Vector2(4.8, 2.0))
	var c: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, light)
	var p: String = Installation.PANEL_ID
	var b10: String = ""
	for dn: Dictionary in (ctl.inst.devices[p] as PlacedDevice).din:
		if dn["type"] == "breaker_b10":
			b10 = dn["id"]
	assert_true(b.wire_cores(p, c, "a", {"L": p + "/" + b10 + "/out", "N": p + "/bar.N", "PE": p + "/bar.PE"}))
	assert_true(b.wire_cores(light, c, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"}))
	return light


func test_typical_panel_has_no_faults() -> void:
	var ctl: EditorController = _typical()
	_light(ctl)
	assert_eq(Diagnostics.panel_faults(ctl), [] as Array[String])


func test_empty_panel_has_no_faults() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	assert_eq(Diagnostics.panel_faults(ctl), [] as Array[String], "nothing wired yet: no nagging")


func test_unfed_n_bar_is_reported_and_explains_a_dark_light() -> void:
	var ctl: EditorController = _typical()
	var light: String = _light(ctl)
	var fi: String = _din(ctl, "rcd")
	var end: String = _end_at(ctl, "panel/" + fi + "/N_out")
	assert_true(not end.is_empty())
	ctl.inst.disconnect_wire(end)
	ctl.tick(0.1)
	var faults: Array[String] = Diagnostics.panel_faults(ctl)
	assert_eq(faults.size(), 1, str(faults))
	assert_true(faults[0].contains("Lišta N"), faults[0])
	var why: Array[String] = Diagnostics.explain(ctl, light)
	assert_true(why[0].contains("Lišta N"), str(why))
	assert_eq(why.count(faults[0]), 1, "said once")


func test_rcd_bypassed_on_n() -> void:
	var ctl: EditorController = _typical()
	_light(ctl)
	var fi: String = _din(ctl, "rcd")
	var j: String = ctl.inst.add_jumper(Catalog.COLOR_N)
	ctl.inst.connect_wire(j + "/a", "panel/" + fi + "/N_in")
	ctl.inst.connect_wire(j + "/b", "panel/bar.N")
	var faults: Array[String] = Diagnostics.panel_faults(ctl)
	assert_eq(faults.size(), 1, str(faults))
	assert_true(faults[0].contains("Chránič") and faults[0].contains("N_in"), faults[0])
