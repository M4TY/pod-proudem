extends TestCase


func _b16() -> Breaker:
	return Breaker.new("b", 16.0)


func test_trip_times_b16() -> void:
	var h := SimConstants.BREAKER_THERMAL_H
	assert_eq(Thermal.time_to_limit(0.0, 1.13, 1.13, h), INF)
	assert_near(Thermal.time_to_limit(0.0, 1.45, 1.13, h), 363.4, 0.5)
	assert_near(Thermal.time_to_limit(0.0, 2.0, 1.13, h), 110.2, 0.5)
	assert_near(Thermal.time_to_limit(0.0, 2.55, 1.13, h), 57.4, 0.5)


func test_heat_cools_down_and_never_negative() -> void:
	assert_eq(Thermal.advance(10.0, 0.0, 1.13, 100.0), 0.0)


func test_magnetic_threshold() -> void:
	var b := _b16()
	b.current = 79.9
	assert_true(not b.check_magnetic())
	b.current = 80.0
	assert_true(b.check_magnetic())


func test_open_breaker_has_no_branch() -> void:
	var b := _b16()
	assert_eq(b.branches().size(), 1)
	b.trip()
	assert_eq(b.branches().size(), 0)


func test_conducts_and_records_current() -> void:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var b := _b16()
	c.add(b)
	c.add(Load.new("lamp", "b.out", "g.PEN", 2300.0))
	c.connect_terminals("g.L", "b.in")
	assert_true(MnaSolver.solve(c).ok)
	assert_near(b.current, 10.0, 0.5)
	b.trip()
	assert_true(MnaSolver.solve(c).ok)
	assert_eq(b.current, 0.0)


func test_advance_heat_trips_and_reclose_keeps_heat() -> void:
	var b := _b16()
	b.current = 32.0  # k = 2
	var t := b.time_to_thermal_trip()
	assert_near(t, 110.2, 0.5)
	b.advance_heat(t - 1.0)
	assert_true(not b.is_thermally_tripped())
	b.advance_heat(2.0)
	assert_true(b.is_thermally_tripped())
	assert_near(b.heat_ratio(), 1.0, 0.05)
	b.trip()
	b.reclose()
	assert_true(b.closed)
	assert_true(b.heat > 0.0)


func test_c_curve_holds_at_six_times() -> void:
	var b := Breaker.new("b", 16.0, SimConstants.BREAKER_MAGNETIC_MULT_C)
	b.current = 100.0
	assert_true(not b.check_magnetic())
	b.current = 160.0
	assert_true(b.check_magnetic())


func test_b_curve_trips_at_six_times() -> void:
	var b := _b16()
	b.current = 100.0
	assert_true(b.check_magnetic())
