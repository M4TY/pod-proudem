extends TestCase
## Boiler on the low tariff: B16 → contactor contact → boiler; HDO receiver output → contactor coil.

const P: String = "panel"


func _jumper(inst: Installation, a: String, b: String) -> void:
	var j: String = inst.add_jumper(Catalog.COLOR_L)
	assert_eq(inst.connect_wire(j + "/a", a), "")
	assert_eq(inst.connect_wire(j + "/b", b), "")


## Returns [ctl, boiler, contactor id, hdo id].
func _rig() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.insert_typical_panel()
	b.main_switch(false)
	var inst: Installation = ctl.inst
	var k: String = inst.add_din("contactor")
	var h: String = inst.add_din("hdo")
	assert_true(k != "" and h != "", "added")
	_jumper(inst, P + "/b16_1/out", P + "/" + k + "/L_in")
	_jumper(inst, P + "/b10_1/out", P + "/" + h + "/L_in")
	_jumper(inst, P + "/bar.N", P + "/" + h + "/N_in")
	_jumper(inst, P + "/" + h + "/out", P + "/" + k + "/A1_in")
	_jumper(inst, P + "/bar.N", P + "/" + k + "/A2")
	var bo: String = b.place("boiler", Vector2(0.0, 1.5))
	var c: String = b.cable("cyky_3x2_5", P, bo)
	assert_true(b.wire_cores(P, c, "a", {"L": P + "/" + k + "/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	assert_true(b.wire_cores(bo, c, "b", {"L": bo + "/L", "N": bo + "/N", "PE": bo + "/PE"}))
	b.main_switch(true)
	ctl.tick(0.1)
	return [ctl, bo, k, h]


func _heats(ctl: EditorController, bo: String) -> bool:
	ctl.tick(0.0)
	return float(ctl.device_state(bo).get("current", 0.0)) > 5.0


func test_boiler_follows_tariff() -> void:
	var a: Array = _rig()
	var ctl: EditorController = a[0]
	assert_true(not bool(ctl.device_state(a[3]).get("low_tariff", true)), "high tariff at start")
	assert_true(not _heats(ctl, a[1]), "no heating in the high tariff")
	ctl.toggle_din(a[3])
	assert_true(bool(ctl.device_state(a[3]).get("low_tariff", false)), "lever switches the signal")
	assert_true(_heats(ctl, a[1]), "heats in the low tariff")
	assert_true(bool(ctl.device_state(a[2]).get("closed", false)), "contactor closed")
	ctl.toggle_din(a[2])  # a contactor follows its coil, the lever does nothing
	assert_true(_heats(ctl, a[1]))
	ctl.toggle_din(a[3])
	assert_true(not _heats(ctl, a[1]), "back to the high tariff")
