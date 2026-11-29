extends TestCase
## Electricity meter: live power, kWh and cost.


func _installed() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	ctl.tick(0.1)
	return [ctl, ids]


func test_meter_counts_kettle() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	ctl.set_appliance(ids["k1"], "kettle")
	ctl.tick(0.0)
	var before: float = ctl.meter_kwh
	ctl.speed = 100.0
	ctl.tick(1.0)
	var p: float = ctl.meter_power()
	assert_true(p > 1900.0 and p < 2300.0, "kettle power %f" % p)
	assert_near(ctl.meter_kwh - before, 2200.0 * 100.0 / 3.6e6, 0.061 * 0.1, "kWh of 100 s")


func test_meter_paused() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	ctl.set_appliance(setup[1]["k1"], "kettle")
	ctl.tick(0.0)
	ctl.paused = true
	var before: float = ctl.meter_kwh
	ctl.tick(10.0)
	assert_eq(ctl.meter_kwh, before)


func test_meter_no_load() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	ctl.tick(0.1)
	if ctl.device_state(ids["light"])["lit"]:
		ctl.toggle_switch(ids["s1"], 0)  # the light is on in the initial position: switch it off
		ctl.tick(0.1)
	assert_true(not ctl.device_state(ids["light"])["lit"], "light is off")
	assert_true(ctl.meter_power() < 1.0, "idle power %f" % ctl.meter_power())


func test_meter_no_panel_is_zero() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.tick(0.1)
	assert_true(ctl.meter_power() < 1.0, "empty panel draws nothing")


func test_meter_saved_and_loaded() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.meter_kwh = 1.5
	var path: String = "user://test_meter.elektro"
	assert_true(ctl.save_to(path))
	var other: EditorController = EditorController.new(Installation.new_default())
	assert_true(other.load_from(path))
	assert_near(other.meter_kwh, 1.5, 1e-9)
	other.new_installation()
	assert_eq(other.meter_kwh, 0.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_meter_missing_key_loads_zero() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var path: String = "user://test_meter_old.elektro"
	assert_eq(SaveFile.write(path, ctl.inst, ctl.sim.circuit), "")
	ctl.meter_kwh = 9.0
	assert_true(ctl.load_from(path))
	assert_eq(ctl.meter_kwh, 0.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_meter_cost() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.meter_kwh = 2.0
	assert_eq(ctl.meter_cost(), 12.0)


func test_meter_text_czech() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.meter_kwh = 1.234
	assert_true(ctl.meter_text().contains("1,234 kWh"), ctl.meter_text())
	assert_true(ctl.meter_text().contains("7,40 Kč"), ctl.meter_text())


func test_meter_only_change_is_autosaved() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var p: String = "user://test_meter_autosave.elektro"
	ctl.autosave_force(p)  # baseline
	ctl.set_appliance(setup[1]["k1"], "kettle")
	ctl.autosave_force(p)
	var before: float = ctl.meter_kwh
	ctl.speed = 100.0
	for i: int in 20:
		ctl.tick(1.0)
	assert_true(ctl.meter_kwh > before + 0.1)
	ctl.autosave_force(p)  # nothing but the meter changed
	var other: EditorController = EditorController.new(Installation.new_default())
	assert_true(other.load_from(p))
	assert_near(other.meter_kwh, ctl.meter_kwh, 1e-6)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func test_new_installation_resets_meter_after_build() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	ctl.backup_path = "user://test_meter_backup.elektro"
	ctl.meter_kwh = 3.0
	ctl.new_installation()
	assert_eq(ctl.meter_kwh, 0.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ctl.backup_path))


func test_meter_drawing_counter_text() -> void:
	assert_eq(MeterDrawing.counter_text(0.0), "00000,000")
	assert_eq(MeterDrawing.counter_text(12.3456), "00012,346")
	assert_eq(MeterDrawing.counter_text(123456.0), "99999,999", "clamped to five digits")


func test_meter_drawing_impulses() -> void:
	assert_eq(MeterDrawing.impulses(0.0), 0)
	assert_eq(MeterDrawing.impulses(0.0015), 1, "1000 imp/kWh: one impulse per Wh")
	assert_eq(MeterDrawing.impulses(2.0), 2000)
