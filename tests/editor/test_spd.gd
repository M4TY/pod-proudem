extends TestCase
## Surge protection device on the DIN rail (L and N on top, PE below, no lever, no current) and the
## CYKY-J 3×10 cable.


func _ctl() -> EditorController:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	AcceptanceBuilder.new(ctl).insert_typical_panel()
	return ctl


func test_spd_on_the_rail() -> void:
	var ctl: EditorController = _ctl()
	var spd: String = ctl.inst.add_din("spd")
	assert_true(spd != "", "spd added")
	var spec: Dictionary = Catalog.din("spd")
	assert_eq(spec["kind"], "spd")
	assert_eq(Catalog.din_short("spd"), "SPD")
	ctl.tick(0.1)
	ctl.toggle_din(spd)  # has no lever: must not crash and must not change anything
	ctl.tick(0.1)
	assert_true(ctl.device_state(spd).is_empty() or not ctl.device_state(spd).has("closed"))


func test_spd_draws_no_current() -> void:
	var ctl: EditorController = _ctl()
	var spd: String = ctl.inst.add_din("spd")
	var p: String = Installation.PANEL_ID + "/"
	var hv: String = ""
	for dn: Dictionary in (ctl.inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
		if dn["type"] == "main_switch":
			hv = dn["id"]
	var j: String = ctl.inst.add_jumper(Catalog.COLOR_L)
	assert_eq(ctl.inst.connect_wire(j + "/a", p + hv + "/L_out"), "")
	assert_eq(ctl.inst.connect_wire(j + "/b", p + spd + "/L_in"), "")
	ctl.tick(0.5)
	var before: float = ctl.sim.solution.voltage_between(p + spd + "/L_in", p + "bar.PE")
	assert_true(absf(before) > 200.0, "spd L is live: %s" % before)
	assert_eq(ctl.events.size(), 0, "nothing trips")


func test_cable_3x10() -> void:
	var spec: Dictionary = Catalog.cable("cyky_3x10")
	assert_near(float(spec["section"]), 10.0, 1e-6)
	assert_near(float(SimConstants.IZ_TABLE[10.0]), 63.0, 1e-6)
