extends TestCase


func _c16_install() -> Installation:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var c16: String = inst.add_din("breaker_c16")
	var j: String = inst.add_jumper(Catalog.COLOR_L)
	assert_eq(inst.connect_wire(j + "/a", "panel/b16_1/in"), "")
	assert_eq(inst.connect_wire(j + "/b", "panel/" + c16 + "/in"), "")
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	assert_eq(inst.connect_wire(c + ".L/a", "panel/" + c16 + "/out"), "")
	assert_eq(inst.connect_wire(c + ".N/a", "panel/bar.N"), "")
	assert_eq(inst.connect_wire(c + ".PE/a", "panel/bar.PE"), "")
	assert_eq(inst.connect_wire(c + ".L/b", s + "/L"), "")
	assert_eq(inst.connect_wire(c + ".N/b", s + "/L"), "")  # L and N on one terminal: a short
	assert_eq(inst.connect_wire(c + ".PE/b", s + "/PE"), "")
	return inst


func test_c16_breaker_in_circuit() -> void:
	var inst: Installation = _c16_install()
	assert_eq(CircuitBuilder.display_name(inst, "c16_1"), "Jistič C16")
	var sim: Simulator = Simulator.new(CircuitBuilder.build(inst))
	var b: Breaker = sim.circuit.get_element("c16_1") as Breaker
	assert_true(b != null)
	assert_eq(b.magnetic_mult, 10.0)
	assert_eq(b.rated_a, 16.0)
	var events: Array[SimEvent] = sim.step(0.1)
	events.append_array(sim.step(0.1))
	var trip: SimEvent = null
	for e: SimEvent in events:
		if e.type == SimEvent.Type.BREAKER_MAGNETIC_TRIP and e.element_id == "c16_1":
			trip = e
	assert_true(trip != null, "short on a 2.5 mm2 cable trips C16 magnetically")
	if trip != null:
		assert_true(trip.value >= 160.0, "only at I >= 10 x 16 A")
	assert_true(not b.closed)


func test_existing_save_types_still_build() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var ctl: EditorController = EditorController.new(inst)
	ctl.tick(0.1)
	for id: String in ["hv1", "fi1", "b10_1", "b16_1"]:
		assert_true(ctl.sim.circuit.get_element(id) != null or ctl.sim.circuit.get_element(id + ".l") != null, id)
	ctl.toggle_din("b16_1")
	assert_true(not (ctl.sim.circuit.get_element("b16_1") as Breaker).closed)
	ctl.toggle_din("b16_1")
	assert_true((ctl.sim.circuit.get_element("b16_1") as Breaker).closed)
	ctl.toggle_din("fi1")
	assert_true(not (ctl.sim.circuit.get_element("fi1") as Rcd).closed)
	ctl.toggle_din("hv1")
	assert_true(not (ctl.sim.circuit.get_element("hv1.l") as SwitchElement).state[0])

