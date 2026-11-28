extends TestCase


func _has(events: Array[SimEvent], type: SimEvent.Type) -> bool:
	for e in events:
		if e.type == type:
			return true
	return false


## g -> B16 -> loads in parallel -> g.PEN. Returns [sim, breaker].
func _breaker_with_loads(powers: Array[float]) -> Array:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var b := Breaker.new("b", 16.0)
	c.add(b)
	c.connect_terminals("g.L", "b.in")
	for i in powers.size():
		c.add(Load.new("load%d" % i, "b.out", "g.PEN", powers[i]))
	return [Simulator.new(c), b]


func _expected_trip(b: Breaker) -> float:
	var k := b.current / 16.0
	return SimConstants.BREAKER_THERMAL_H / (k * k - 1.13 * 1.13)


func test_overload_three_appliances_trips_b16() -> void:
	var setup := _breaker_with_loads([2200.0, 2000.0, 2200.0])
	var sim: Simulator = setup[0]
	var breaker: Breaker = setup[1]
	sim.step(0.0)
	assert_near(breaker.current, 26.5, 0.3)
	var expected := _expected_trip(breaker)
	var trip_time := -1.0
	while sim.time < 600.0 and trip_time < 0.0:
		for e in sim.step(1.0):
			if e.type == SimEvent.Type.BREAKER_THERMAL_TRIP:
				trip_time = e.time
	assert_near(trip_time, expected, 1.0)
	assert_true(not breaker.closed)


func test_two_appliances_hold() -> void:
	var setup := _breaker_with_loads([2200.0, 2000.0])
	var sim: Simulator = setup[0]
	var breaker: Breaker = setup[1]
	sim.step(0.0)
	assert_near(breaker.current, 17.7, 0.3)
	var events := sim.step(3600.0)
	assert_true(not _has(events, SimEvent.Type.BREAKER_THERMAL_TRIP))
	assert_true(not _has(events, SimEvent.Type.BREAKER_MAGNETIC_TRIP))
	assert_true(breaker.closed)
	assert_near(sim.time, 3600.0, 1e-6)


func _short_circuit() -> Array:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var b := Breaker.new("b", 16.0)
	c.add(b)
	c.connect_terminals("g.L", "b.in")
	c.add(Conductor.new("w", "b.out", "g.PEN", 2.5, 10.0))
	return [Simulator.new(c), b]


func test_short_circuit_magnetic_trip() -> void:
	var setup := _short_circuit()
	var sim: Simulator = setup[0]
	var breaker: Breaker = setup[1]
	var events := sim.step(0.1)
	assert_true(_has(events, SimEvent.Type.BREAKER_MAGNETIC_TRIP))
	assert_true(not breaker.closed)
	for e in events:
		if e.type == SimEvent.Type.BREAKER_MAGNETIC_TRIP:
			assert_eq(e.element_id, "b")
			assert_true(e.value >= 80.0)


func test_large_step_trips_at_correct_time() -> void:
	var setup := _breaker_with_loads([2200.0, 2000.0, 2200.0])
	var sim: Simulator = setup[0]
	var breaker: Breaker = setup[1]
	sim.step(0.0)
	var expected := _expected_trip(breaker)
	var trip_time := -1.0
	for e in sim.step(600.0):
		if e.type == SimEvent.Type.BREAKER_THERMAL_TRIP:
			trip_time = e.time
	assert_near(trip_time, expected, 1.0)
	assert_near(sim.time, 600.0, 1e-6)


func test_reclose_onto_fault_trips_again() -> void:
	var setup := _short_circuit()
	var sim: Simulator = setup[0]
	var breaker: Breaker = setup[1]
	assert_true(_has(sim.step(0.1), SimEvent.Type.BREAKER_MAGNETIC_TRIP))
	breaker.reclose()
	sim.mark_dirty()
	assert_true(_has(sim.step(0.1), SimEvent.Type.BREAKER_MAGNETIC_TRIP))
	assert_true(not breaker.closed)


func test_cable_overload_reported_once() -> void:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var w := Conductor.new("w", "g.L", "x", 1.5, 10.0)
	c.add(w)
	c.add(Load.new("load", "x", "g.PEN", 6400.0))
	var sim := Simulator.new(c)
	assert_true(_has(sim.step(1.0), SimEvent.Type.CABLE_OVERLOAD))
	assert_true(not _has(sim.step(1.0), SimEvent.Type.CABLE_OVERLOAD))
	assert_true(w.heat > 0.0)


func test_cable_damaged_reported_once() -> void:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var w := Conductor.new("w", "g.L", "x", 1.5, 10.0)
	c.add(w)
	c.add(Load.new("load", "x", "g.PEN", 6400.0))
	var sim := Simulator.new(c)
	var damaged_count := 0
	for i in 20:
		for e in sim.step(100.0):
			if e.type == SimEvent.Type.CABLE_DAMAGED:
				damaged_count += 1
				assert_eq(e.element_id, "w")
	assert_eq(damaged_count, 1)
	assert_true(w.damaged)


func test_solve_60_nodes_fast() -> void:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	c.connect_terminals("g.L", "t0")
	for i in 59:
		c.add(Resistor.new("r%d" % i, "t%d" % i, "t%d" % (i + 1), 1.0))
	c.add(Resistor.new("r_end", "t59", "g.PEN", 1.0))
	var start := Time.get_ticks_usec()
	var sol := MnaSolver.solve(c)
	var elapsed_ms := (Time.get_ticks_usec() - start) / 1000.0
	assert_true(sol.ok)
	assert_true(elapsed_ms < 20.0, "solve took %.2f ms" % elapsed_ms)


func test_step_returns_settled_after_trip_at_step_end() -> void:
	var setup := _breaker_with_loads([2200.0, 2000.0, 2200.0])
	var sim: Simulator = setup[0]
	var breaker: Breaker = setup[1]
	sim.step(0.0)
	sim.step(breaker.time_to_thermal_trip() - 0.5)
	assert_true(breaker.closed)
	var events := sim.step(breaker.time_to_thermal_trip())
	assert_true(_has(events, SimEvent.Type.BREAKER_THERMAL_TRIP))
	assert_true(not breaker.closed)
	assert_eq(breaker.current, 0.0)


func test_unknown_section_conductor_no_false_overload() -> void:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	c.add(Conductor.new("w", "g.L", "x", 3.3, 10.0))
	c.add(Load.new("load", "x", "g.PEN", 2000.0))
	var sim := Simulator.new(c)
	var events := sim.step(1.0)
	assert_true(not _has(events, SimEvent.Type.CABLE_OVERLOAD))
	assert_true((c.get_element("w") as Conductor).current > 1.0)
