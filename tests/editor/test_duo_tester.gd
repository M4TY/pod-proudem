extends TestCase
## Two-pole voltage tester: two probes, a ladder of LEDs up to the voltage between them.

const DUO := DetailController.DetailMode.DUOTESTER


func _dc() -> DetailController:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var ctl: EditorController = EditorController.new(inst)
	ctl.tick(0.1)
	var dc: DetailController = DetailController.new(ctl, Installation.PANEL_ID)
	dc.set_mode(DUO)
	return dc


func test_lit_steps() -> void:
	assert_eq(Instruments.duo_lit(0.0), 0)
	assert_eq(Instruments.duo_lit(5.0), 0)
	assert_eq(Instruments.duo_lit(12.0), 1)
	assert_eq(Instruments.duo_lit(229.0), 4, "230 V lights 12, 50, 120, 230")
	assert_eq(Instruments.duo_lit(400.0), 5)


func test_needs_two_probes() -> void:
	var dc: DetailController = _dc()
	dc.probe("panel/supply.L")
	assert_true(dc.reading.is_empty(), "one probe gives no reading yet")
	dc.probe("panel/supply.PEN")
	assert_eq(int(dc.reading["leds"]), 4)
	assert_true(float(dc.reading["value"]) > 200.0)


func test_dead_after_main_breaker_off() -> void:
	var dc: DetailController = _dc()
	dc.ctl.toggle_supply()
	dc.ctl.tick(0.1)
	dc.probe("panel/supply.L")
	dc.probe("panel/supply.PEN")
	assert_eq(int(dc.reading["leds"]), 0, "no LED = no voltage")
