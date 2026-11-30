extends TestCase
## Impulse relay and staircase timer: a button press is a pulse on the coil; the impulse relay
## toggles its contact on every pulse, the timer closes it for STAIR_TIME seconds.


## Grid → button → relay coil; relay contact → lamp. Returns [sim, button, relay].
func _rig(kind: Relay.Kind) -> Array:
	var c: Circuit = Circuit.new()
	var g: GridSource = GridSource.new("g")
	c.add(g)
	var btn: SwitchElement = SwitchElement.new("btn", SwitchElement.Kind.SINGLE_1)
	c.add(btn)
	var r: Relay = Relay.new("r", kind)
	c.add(r)
	c.add(Load.new("lamp", "lamp/L", "lamp/N", 60.0))
	c.connect_terminals("g.L", btn.terminal("L"))
	c.connect_terminals(btn.terminal("1"), r.coil_in())
	c.connect_terminals(r.coil_ref(), "g.PEN")
	c.connect_terminals("g.L", r.contact_in())
	c.connect_terminals(r.contact_out(), "lamp/L")
	c.connect_terminals("lamp/N", "g.PEN")
	var sim: Simulator = Simulator.new(c)
	sim.step(0.0)
	return [sim, btn, r]


func _press(sim: Simulator, btn: SwitchElement) -> void:
	btn.toggle()
	sim.step(0.0)
	btn.toggle()
	sim.step(0.0)


func _lamp(sim: Simulator) -> float:
	return absf(sim.solution.voltage_between("lamp/L", "lamp/N"))


func test_impulse_toggles_per_press() -> void:
	var a: Array = _rig(Relay.Kind.IMPULSE)
	var sim: Simulator = a[0]
	assert_true(_lamp(sim) < 1.0, "off at start")
	_press(sim, a[1])
	assert_true(_lamp(sim) > 200.0, "first press: on")
	sim.step(30.0)
	assert_true(_lamp(sim) > 200.0, "stays on")
	_press(sim, a[1])
	assert_true(_lamp(sim) < 1.0, "second press: off")


func test_timer_switches_off_by_itself() -> void:
	var a: Array = _rig(Relay.Kind.TIMER)
	var sim: Simulator = a[0]
	_press(sim, a[1])
	assert_true(_lamp(sim) > 200.0, "on after the press")
	sim.step(Relay.STAIR_TIME - 5.0)
	assert_true(_lamp(sim) > 200.0, "still on before the time is up")
	_press(sim, a[1])  # another press restarts the time
	sim.step(Relay.STAIR_TIME - 5.0)
	assert_true(_lamp(sim) > 200.0, "restarted")
	sim.step(10.0)
	assert_true(_lamp(sim) < 1.0, "off after the time")


func test_copy_state_keeps_timer() -> void:
	var a: Array = _rig(Relay.Kind.TIMER)
	_press(a[0], a[1])
	(a[0] as Simulator).step(50.0)
	var c2: Circuit = Circuit.new()
	var r2: Relay = Relay.new("r", Relay.Kind.TIMER)
	c2.add(r2)
	Simulator.copy_state((a[0] as Simulator).circuit, c2)
	assert_true(r2.on)
	assert_near(r2.remaining, Relay.STAIR_TIME - 50.0, 1.0)
