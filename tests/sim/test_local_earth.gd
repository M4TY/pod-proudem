extends TestCase
## Local house earth: the touching person stands on the house floor (LOCAL_EARTH), not on transformer earth.


## Fully wired acceptance installation with three appliances on the B16 kitchen circuit (about 26 A).
func _loaded() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	ctl.set_appliance(ids["k1"], "kettle")
	ctl.set_appliance(ids["k2"], "heater")
	ctl.set_appliance(ids["k3"], "washer")
	ctl.tick(0.1)
	return [ctl, ids]


func test_touch_pe_under_load_is_safe() -> void:
	var setup: Array = _loaded()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	assert_true(ids["ok"], "installation built")
	var b16: Breaker = ctl.sim.circuit.get_element("b16_1") as Breaker
	assert_true(b16.current > 20.0, "kitchen circuit is heavily loaded")
	assert_eq(ctl.sim.touch(ids["k3"] + "/PE"), null, "socket PE")
	assert_eq(ctl.sim.touch("panel/bar.PE"), null, "panel PE bar")


func test_touch_live_still_severe() -> void:
	var setup: Array = _loaded()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var e: SimEvent = ctl.sim.touch(ids["k3"] + "/L")
	assert_true(e != null, "shock")
	if e == null:
		return
	assert_eq(e.type, SimEvent.Type.SHOCK)
	assert_true(e.severe)
	assert_true(e.value >= 0.15 and e.value <= 0.25, "body current 0.15-0.25 A, got %f" % e.value)
	ctl.tick(0.1)
	var rcd: Rcd = ctl.sim.circuit.get_element("fi1") as Rcd
	assert_true(not rcd.closed, "RCD tripped")


func test_core_touch_without_builder_still_works() -> void:
	var c: Circuit = Circuit.new()
	c.add(GridSource.new("g"))
	c.add(Resistor.new("r", "g.L", "g.PEN", 100.0))
	var sim: Simulator = Simulator.new(c)
	sim.step(0.0)
	var e: SimEvent = sim.touch("g.L")
	assert_true(e != null)
	if e != null:
		assert_near(e.value, 0.23, 0.005)
	assert_true(c.get_element("__body") == null, "body removed")
	assert_true(c.get_element("__ground") == null, "temporary ground removed")


func test_builder_adds_ground_and_electrode() -> void:
	var inst: Installation = Installation.new_default()
	var c: Circuit = CircuitBuilder.build(inst)
	var g: Resistor = c.get_element("house.ground") as Resistor
	assert_true(g != null, "house.ground present")
	inst.insert_typical_panel()
	c = CircuitBuilder.build(inst)
	g = c.get_element("house.ground") as Resistor
	var el: Resistor = c.get_element("panel.electrode") as Resistor
	assert_true(g != null and el != null, "both present with panel")
	if g != null and el != null:
		assert_near(g.ohms, SimConstants.GROUND_R, 1e-9)
		assert_near(el.ohms, SimConstants.EARTH_ELECTRODE_R, 1e-9)
