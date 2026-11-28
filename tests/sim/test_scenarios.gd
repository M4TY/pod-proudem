extends TestCase
## Complete mini-installation: GridSource -> main switch -> RCD 40 A/30 mA -> B16
## -> cable 3x2.5 -> socket (zas.L, zas.N, zas.PE); PE from g.PEN through the PE bar.


func _has(events: Array[SimEvent], type: SimEvent.Type) -> bool:
	for e in events:
		if e.type == type:
			return true
	return false


## Returns {sim, rcd, breaker, circuit}. rcd is null when with_rcd is false.
func _install(with_rcd: bool) -> Dictionary:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var hs := SwitchElement.new("hs", SwitchElement.Kind.SINGLE_1)
	c.add(hs)
	hs.toggle()
	c.connect_terminals("g.L", hs.terminal("L"))
	c.connect_terminals("g.PEN", "PE")
	var b := Breaker.new("b", 16.0)
	c.add(b)
	var rcd: Rcd = null
	if with_rcd:
		rcd = Rcd.new("rcd", 40.0, 0.03)
		c.add(rcd)
		c.connect_terminals(hs.terminal("1"), "rcd.L_in")
		c.connect_terminals("g.PEN", "rcd.N_in")
		c.connect_terminals("rcd.L_out", "b.in")
		c.add(Conductor.new("cab.N", "rcd.N_out", "zas.N", 2.5, 15.0))
	else:
		c.connect_terminals(hs.terminal("1"), "b.in")
		c.add(Conductor.new("cab.N", "g.PEN", "zas.N", 2.5, 15.0))
	c.add(Conductor.new("cab.L", "b.out", "zas.L", 2.5, 15.0))
	c.add(Conductor.new("cab.PE", "PE", "zas.PE", 2.5, 15.0))
	return {"sim": Simulator.new(c), "rcd": rcd, "breaker": b, "circuit": c}


func test_faulty_washing_machine_trips_rcd() -> void:
	var inst := _install(true)
	var c: Circuit = inst["circuit"]
	var sim: Simulator = inst["sim"]
	var rcd: Rcd = inst["rcd"]
	c.add(Load.new("pracka", "zas.L", "zas.N", 2200.0))
	c.add(Resistor.new("pruraz", "zas.L", "zas.PE", 0.0))
	sim.mark_dirty()
	var events := sim.step(0.1)
	assert_true(_has(events, SimEvent.Type.RCD_TRIP) or _has(events, SimEvent.Type.BREAKER_MAGNETIC_TRIP))
	assert_true(not rcd.closed)


func test_healthy_washing_machine_runs() -> void:
	var inst := _install(true)
	var c: Circuit = inst["circuit"]
	var sim: Simulator = inst["sim"]
	var pracka: Load = c.add(Load.new("pracka", "zas.L", "zas.N", 2200.0))
	sim.mark_dirty()
	assert_eq(sim.step(10.0).size(), 0)
	assert_true(pracka.current > 9.0)


func test_touch_live_without_rcd_is_severe() -> void:
	var inst := _install(false)
	var sim: Simulator = inst["sim"]
	sim.step(0.0)
	var e := sim.touch("zas.L")
	assert_true(e != null)
	if e == null:
		return
	assert_eq(e.type, SimEvent.Type.SHOCK)
	assert_eq(e.element_id, "zas.L")
	assert_true(e.severe)
	assert_near(e.value, 0.23, 0.005)
	var c: Circuit = inst["circuit"]
	assert_eq(c.get_element("__body"), null)


func test_touch_live_with_rcd_trips_it() -> void:
	var inst := _install(true)
	var sim: Simulator = inst["sim"]
	var rcd: Rcd = inst["rcd"]
	sim.step(0.0)
	var e := sim.touch("zas.L")
	assert_true(e != null)
	if e == null:
		return
	assert_eq(e.type, SimEvent.Type.SHOCK)
	assert_true(not rcd.closed)
	var later := sim.step(0.0)
	assert_true(_has(later, SimEvent.Type.RCD_TRIP))
	assert_eq(sim.touch("zas.L"), null)


func test_touch_after_breaker_off_is_safe() -> void:
	var inst := _install(true)
	var sim: Simulator = inst["sim"]
	var b: Breaker = inst["breaker"]
	b.trip()
	sim.mark_dirty()
	assert_eq(sim.touch("zas.L"), null)


func test_switch_in_neutral_still_live() -> void:
	# Lamp fed from L; the single switch wrongly breaks N instead of L.
	var inst := _install(false)
	var c: Circuit = inst["circuit"]
	var sim: Simulator = inst["sim"]
	var s := SwitchElement.new("s", SwitchElement.Kind.SINGLE_1)
	c.add(s)
	var lamp := Load.new("lamp", "lamp.L", "lamp.N", 60.0)
	c.add(lamp)
	c.connect_terminals("zas.L", "lamp.L")
	c.connect_terminals("lamp.N", s.terminal("L"))
	c.connect_terminals(s.terminal("1"), "zas.N")
	sim.mark_dirty()
	sim.step(0.0)
	assert_true(lamp.current < 0.001)
	var e := sim.touch("lamp.N")
	assert_true(e != null)
	if e == null:
		return
	assert_eq(e.type, SimEvent.Type.SHOCK)
	assert_true(e.value > SimConstants.SHOCK_MIN_CURRENT)


func test_touch_leaves_solution_without_body() -> void:
	var inst := _install(true)
	var sim: Simulator = inst["sim"]
	var rcd: Rcd = inst["rcd"]
	sim.step(0.0)
	assert_true(sim.touch("zas.L") != null)
	assert_near(sim.solution.current("__body:r"), 0.0, 1e-12)
	# The touch tripped the RCD; the re-solved circuit shows it open with no residual.
	assert_true(not rcd.closed)
	assert_near(rcd.residual, 0.0, 1e-12)


func test_touch_restores_rcd_residual_when_rcd_stays_closed() -> void:
	var inst := _install(true)
	var sim: Simulator = inst["sim"]
	var rcd: Rcd = inst["rcd"]
	# Make the RCD unable to trip during the touch: huge threshold.
	rcd.residual_a = 1000.0
	sim.step(0.0)
	var before := rcd.residual
	assert_true(sim.touch("zas.L") != null)
	assert_near(sim.solution.current("__body:r"), 0.0, 1e-12)
	assert_near(rcd.residual, before, 1e-9)
