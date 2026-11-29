extends TestCase


func _inst() -> Installation:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	inst.devices[s].appliance = "kettle"
	inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	return inst


func _ev(type: SimEvent.Type, id: String, value: float, severe: bool = false) -> SimEvent:
	return SimEvent.make(type, id, value, 12.0, severe)


func test_breaker_trips_name_the_breaker() -> void:
	var inst: Installation = _inst()
	var mag: String = EventText.describe(_ev(SimEvent.Type.BREAKER_MAGNETIC_TRIP, "b16_1", 400.0), inst)
	assert_true(mag.contains("Jistič B16"), mag)
	assert_true(mag.contains("400"), mag)
	var th: String = EventText.describe(_ev(SimEvent.Type.BREAKER_THERMAL_TRIP, "b10_1", 14.0), inst)
	assert_true(th.contains("Jistič B10"), th)
	assert_true(th.contains("přetížením"), th)


func test_rcd_trip_names_rcd() -> void:
	var t: String = EventText.describe(_ev(SimEvent.Type.RCD_TRIP, "fi1", 0.11), _inst())
	assert_true(t.contains("Chránič"), t)
	assert_true(t.contains("110 mA"), t)


func test_cable_events_name_the_cable() -> void:
	var inst: Installation = _inst()
	var ov: String = EventText.describe(_ev(SimEvent.Type.CABLE_OVERLOAD, "c1.L", 30.0), inst)
	assert_true(ov.contains("Kabel 1 – Zásuvka 1"), ov)
	var dm: String = EventText.describe(_ev(SimEvent.Type.CABLE_DAMAGED, "c1.L", 30.0), inst)
	assert_true(dm.contains("Kabel 1 – Zásuvka 1"), dm)
	assert_true(dm.contains("poškodil"), dm)


func test_shock_texts() -> void:
	var inst: Installation = _inst()
	var mild: String = EventText.describe(_ev(SimEvent.Type.SHOCK, "socket1/L", 0.01), inst)
	assert_true(mild.contains("10 mA"), mild)
	assert_true(mild.contains("Zásuvka 1"), mild)
	var severe: String = EventText.describe(_ev(SimEvent.Type.SHOCK, "socket1/L", 0.2, true), inst)
	assert_true(severe.contains("RÁNA"), severe)
	assert_true(not severe.contains("zachránil"), severe)


func test_shock_with_rcd_sibling_mentions_rescue() -> void:
	var shock: SimEvent = _ev(SimEvent.Type.SHOCK, "socket1/L", 0.2, true)
	var siblings: Array[SimEvent] = [_ev(SimEvent.Type.RCD_TRIP, "fi1", 0.2), shock]
	var t: String = EventText.describe(shock, _inst(), siblings)
	assert_true(t.contains("zachránil"), t)


func test_null_installation_uses_raw_ids() -> void:
	var t: String = EventText.describe(_ev(SimEvent.Type.BREAKER_MAGNETIC_TRIP, "B16", 400.0), null)
	assert_true(t.contains("B16"), t)
	var c: String = EventText.describe(_ev(SimEvent.Type.CABLE_DAMAGED, "kabel_kuchyn_L", 30.0), null)
	assert_true(c.contains("kabel_kuchyn_L"), c)


func test_plain_text_no_bbcode() -> void:
	var inst: Installation = _inst()
	for type: SimEvent.Type in SimEvent.Type.values():
		var t: String = EventText.describe(_ev(type, "b16_1", 1.0), inst)
		assert_true(t.length() > 10, "type %d non-empty" % type)
		assert_true(not t.contains("[color"), "type %d plain" % type)


func test_format_time() -> void:
	assert_eq(EventText.format_time(0.0), "0:00")
	assert_eq(EventText.format_time(125.7), "2:05")


func test_levels() -> void:
	assert_eq(EventText.level(_ev(SimEvent.Type.RCD_TRIP, "fi1", 0.1)), EventText.Level.TRIP)
	assert_eq(EventText.level(_ev(SimEvent.Type.BREAKER_THERMAL_TRIP, "b16_1", 20.0)), EventText.Level.TRIP)
	assert_eq(EventText.level(_ev(SimEvent.Type.CABLE_DAMAGED, "c1.L", 30.0)), EventText.Level.DANGER)
	assert_eq(EventText.level(_ev(SimEvent.Type.SHOCK, "x", 0.2, true)), EventText.Level.DANGER)
	assert_eq(EventText.level(_ev(SimEvent.Type.SHOCK, "x", 0.01)), EventText.Level.INFO)
	assert_eq(EventText.level(_ev(SimEvent.Type.CABLE_OVERLOAD, "c1.L", 30.0)), EventText.Level.INFO)


func test_magnetic_trip_uses_real_curve() -> void:
	var inst: Installation = _inst()
	var c: String = inst.add_din("breaker_c16")
	var rb: String = inst.add_din("rcbo_b16")
	var tc: String = EventText.describe(_ev(SimEvent.Type.BREAKER_MAGNETIC_TRIP, c, 400.0), inst)
	assert_true(tc.contains("jističe C") and tc.contains("10×"), tc)
	var tb: String = EventText.describe(_ev(SimEvent.Type.BREAKER_MAGNETIC_TRIP, "b16_1", 400.0), inst)
	assert_true(tb.contains("jističe B") and tb.contains("5×"), tb)
	var tr_: String = EventText.describe(_ev(SimEvent.Type.BREAKER_MAGNETIC_TRIP, rb + ".b", 400.0), inst)
	assert_true(tr_.contains("jističe B") and tr_.contains("5×"), tr_)
