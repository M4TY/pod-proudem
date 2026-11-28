extends TestCase


func _grid_circuit() -> Array:
	var c := Circuit.new()
	var g := GridSource.new("g")
	c.add(g)
	return [c, g]


func test_kettle_on_grid() -> void:
	var parts := _grid_circuit()
	var c: Circuit = parts[0]
	var load_ := Load.new("kettle", "g.L", "g.PEN", 2200.0)
	c.add(load_)
	var sol := MnaSolver.solve(c)
	assert_true(sol.ok)
	assert_near(load_.current, 230.0 / (24.045 + 0.4), 0.01)
	assert_near(sol.voltage_between("g.L", "g.PEN"), 230.0 * 24.045 / 24.445, 0.05)
	assert_near(load_.actual_power(), load_.current * load_.current * (230.0 * 230.0 / 2200.0), 1e-6)


func test_conductor_resistance() -> void:
	var w := Conductor.new("w", "a", "b", 1.5, 20.0)
	assert_near(w.resistance(), 0.0178 * 20.0 / 1.5, 1e-9)
	assert_eq(w.iz(), 19.5)


func test_conductor_unknown_section_iz_is_zero() -> void:
	var w := Conductor.new("w", "a", "b", 3.0, 10.0)
	assert_eq(w.iz(), 0.0)
	assert_true(true)


func test_voltage_drop_over_cable() -> void:
	var parts := _grid_circuit()
	var c: Circuit = parts[0]
	c.add(Conductor.new("wl", "g.L", "load.a", 1.5, 25.0))
	var load_ := Load.new("load", "load.a", "load.b", 2000.0)
	c.add(load_)
	c.add(Conductor.new("wn", "load.b", "g.PEN", 1.5, 25.0))
	var sol := MnaSolver.solve(c)
	assert_near(sol.voltage_between("g.L", "load.a") + sol.voltage_between("load.b", "g.PEN"), load_.current * 2.0 * 0.0178 * 25.0 / 1.5, 1e-3)
	var wl: Conductor = c.get_element("wl")
	assert_near(wl.current, load_.current, 1e-4)


func test_load_off_has_no_current() -> void:
	var parts := _grid_circuit()
	var c: Circuit = parts[0]
	var load_ := Load.new("kettle", "g.L", "g.PEN", 2200.0)
	load_.on = false
	c.add(load_)
	var sol := MnaSolver.solve(c)
	assert_true(sol.ok)
	assert_near(load_.current, 0.0, 1e-6)
	assert_near(load_.actual_power(), 0.0, 1e-6)


func test_load_nonpositive_power_is_off() -> void:
	var parts := _grid_circuit()
	var c: Circuit = parts[0]
	var load_ := Load.new("bad", "g.L", "g.PEN", 0.0)
	c.add(load_)
	var sol := MnaSolver.solve(c)
	assert_true(sol.ok)
	assert_near(load_.current, 0.0, 1e-6)


func test_dead_short_without_protection_is_finite() -> void:
	var parts := _grid_circuit()
	var c: Circuit = parts[0]
	var g: GridSource = parts[1]
	c.connect_terminals("g.L", "g.PEN")
	var sol := MnaSolver.solve(c)
	assert_true(sol.ok)
	assert_near(g.current_l, 230.0 / 0.4, 1.0)


func test_conductor_heat_ratio() -> void:
	var w := Conductor.new("w", "a", "b", 1.5, 10.0)
	assert_eq(w.heat_ratio(), 0.0)
	w.heat = SimConstants.CABLE_THERMAL_H * 0.5
	assert_near(w.heat_ratio(), 0.5, 1e-12)
