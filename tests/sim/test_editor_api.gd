extends TestCase


func _lamp_setup() -> Array:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var sw := SwitchElement.new("s", SwitchElement.Kind.SINGLE_1)
	c.add(sw)
	var lamp := Load.new("lamp", "s.1", "g.PEN", 100.0)
	c.add(lamp)
	c.connect_terminals("g.L", "s.L")
	return [Simulator.new(c), sw, lamp]


func test_terminals_listed() -> void:
	assert_eq(Breaker.new("b", 16.0).terminals(), ["b.in", "b.out"])
	assert_eq(SwitchElement.new("s", SwitchElement.Kind.CROSS_7).terminals().size(), 4)
	assert_eq(GridSource.new("g").terminals(), ["g.L", "g.PEN"])
	assert_eq(Rcd.new("r", 25.0, 0.03).terminals().size(), 4)
	assert_eq(Load.new("l", "x", "y", 100.0).terminals(), ["x", "y"])
	assert_eq(Conductor.new("w", "x", "y", 1.5, 1.0).terminals(), ["x", "y"])
	assert_eq(Resistor.new("r", "x", "y", 1.0).terminals(), ["x", "y"])


func test_public_terminal_fields() -> void:
	var l := Load.new("l", "x", "y", 100.0)
	assert_eq(l.a, "x")
	assert_eq(l.b, "y")
	assert_near(l.power_w, 100.0, 1e-9)


func test_duplicate_id_rejected() -> void:
	var c := Circuit.new()
	c.add(Resistor.new("r", "a", "b", 1.0))
	assert_eq(c.add(Resistor.new("r", "x", "y", 1.0)), null)
	assert_eq(c.elements.size(), 1)


func test_circuit_revision_bumps() -> void:
	var c := Circuit.new()
	var r0 := c.revision
	c.add(Resistor.new("r", "a", "b", 1.0))
	var r1 := c.revision
	c.connect_terminals("a", "b")
	var r2 := c.revision
	c.disconnect_all("a")
	var r3 := c.revision
	c.remove("r")
	assert_true(r1 > r0 and r2 > r1 and r3 > r2 and c.revision > r3)


func test_version_bumps() -> void:
	var sw := SwitchElement.new("s", SwitchElement.Kind.SINGLE_1)
	sw.toggle()
	assert_eq(sw.version, 1)
	assert_eq(sw.version, 1)
	var b := Breaker.new("b", 16.0)
	b.trip()
	b.reclose()
	assert_eq(b.version, 2)
	var r := Rcd.new("r", 25.0, 0.03)
	r.test_button()
	assert_true(r.version >= 1)
	var l := Load.new("l", "x", "y", 100.0)
	l.on = true
	assert_eq(l.version, 0)
	l.on = false
	assert_eq(l.version, 1)


func test_toggle_without_mark_dirty_is_seen() -> void:
	var s := _lamp_setup()
	var sim: Simulator = s[0]
	var sw: SwitchElement = s[1]
	var lamp: Load = s[2]
	sim.step(0.0)
	assert_near(lamp.current, 0.0, 1e-9)
	sw.toggle()
	sim.step(0.0)
	assert_true(lamp.current > 0.3)


func test_touch_sees_unmarked_change() -> void:
	var s := _lamp_setup()
	var sim: Simulator = s[0]
	var sw: SwitchElement = s[1]
	var lamp: Load = s[2]
	sim.step(0.0)
	sw.toggle()
	sim.touch("s.1")
	sim.step(0.0)
	assert_true(lamp.current > 0.3)


func _overloaded_circuit(extra: bool) -> Array:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var b := Breaker.new("b", 16.0)
	c.add(b)
	var b2 := Breaker.new("b2", 10.0)
	c.add(b2)
	c.connect_terminals("g.L", "b.in")
	c.connect_terminals("g.L", "b2.in")
	c.add(Load.new("l1", "b.out", "g.PEN", 2200.0))
	c.add(Load.new("l2", "b.out", "g.PEN", 2000.0))
	c.add(Load.new("l3", "b.out", "g.PEN", 2200.0))
	if extra:
		c.add(Resistor.new("extra", "b2.out", "g.PEN", 100.0))
	return [c, b, b2]


func test_replace_circuit_keeps_heat_and_trips() -> void:
	var old := _overloaded_circuit(false)
	var sim := Simulator.new(old[0])
	sim.step(100.0)
	var old_b: Breaker = old[1]
	assert_true(old_b.heat > 0.0)
	var old_b2: Breaker = old[2]
	old_b2.trip()
	var t := sim.time
	var fresh := _overloaded_circuit(true)
	sim.replace_circuit(fresh[0])
	var nb: Breaker = fresh[1]
	var nb2: Breaker = fresh[2]
	assert_near(nb.heat, old_b.heat, 1e-9)
	assert_true(not nb2.closed)
	assert_near(sim.time, t, 1e-9)
	sim.step(0.0)
	assert_true(sim.solution.ok)


func test_replace_circuit_switch_state_and_load() -> void:
	var s := _lamp_setup()
	var sim: Simulator = s[0]
	(s[1] as SwitchElement).toggle()
	(s[2] as Load).on = false
	var s2 := _lamp_setup()
	sim.replace_circuit((s2[0] as Simulator).circuit)
	assert_true((s2[1] as SwitchElement).state[0])
	assert_true(not (s2[2] as Load).on)


func test_replace_circuit_ignores_type_mismatch() -> void:
	var c := Circuit.new()
	var b := Breaker.new("x", 16.0)
	b.trip()
	c.add(b)
	var sim := Simulator.new(c)
	var c2 := Circuit.new()
	var r := Rcd.new("x", 25.0, 0.03)
	c2.add(r)
	sim.replace_circuit(c2)
	assert_true(r.closed)


func test_runner_finds_nested_dirs() -> void:
	assert_true(DirAccess.dir_exists_absolute("res://tests/model"))
