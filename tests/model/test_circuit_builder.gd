extends TestCase


## Connects the cable's cores: from_points/to_points map core name -> point.
func _wire_cable(inst: Installation, cable_id: String, from_points: Dictionary, to_points: Dictionary) -> void:
	for core: String in from_points:
		var err: String = inst.connect_wire(cable_id + "." + core + "/a", from_points[core])
		assert_eq(err, "", "connect %s/a" % core)
	for core: String in to_points:
		var err: String = inst.connect_wire(cable_id + "." + core + "/b", to_points[core])
		assert_eq(err, "", "connect %s/b" % core)


func _has(events: Array[SimEvent], type: SimEvent.Type) -> bool:
	for e: SimEvent in events:
		if e.type == type:
			return true
	return false


## Typical panel + socket1 in the kitchen fed from B16. Returns the installation.
func _socket_install(appliance: String) -> Installation:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	inst.devices[s].appliance = appliance
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	_wire_cable(inst, c,
		{"L": "panel/b16_1/out", "N": "panel/bar.N", "PE": "panel/bar.PE"},
		{"L": s + "/L", "N": s + "/N", "PE": s + "/PE"})
	return inst


func test_typical_panel_plus_socket_powers_kettle() -> void:
	var inst: Installation = _socket_install("kettle")
	var sim: Simulator = Simulator.new(CircuitBuilder.build(inst))
	var events: Array[SimEvent] = sim.step(0.0)
	assert_true(sim.solution.ok)
	assert_eq(events.size(), 0)
	var b16: Breaker = sim.circuit.get_element("b16_1") as Breaker
	assert_near(b16.current, 9.4, 0.3)
	var kettle: Load = sim.circuit.get_element("socket1.appliance") as Load
	assert_near(kettle.current, 9.4, 0.3)
	var b10: Breaker = sim.circuit.get_element("b10_1") as Breaker
	assert_near(b10.current, 0.0, 1e-6)


func test_light_from_three_places() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var jb: String = inst.add_device("junction_box", Vector2(3.0, 0.0))
	var s1: String = inst.add_device("switch_6", Vector2(1.0, 0.0))
	var x: String = inst.add_device("switch_7", Vector2(1.5, 0.0))
	var s2: String = inst.add_device("switch_6", Vector2(2.0, 0.0))
	var light: String = inst.add_device("light", Vector2(2.0, 1.7))
	var w_phase_in: String = inst.add_wago(jb, "wago_5")
	var w_phase_out: String = inst.add_wago(jb, "wago_5")
	var w_n: String = inst.add_wago(jb, "wago_5")
	var pi: String = jb + "/" + w_phase_in
	var po: String = jb + "/" + w_phase_out
	var pn: String = jb + "/" + w_n
	# panel -> junction box: phase from B10, neutral from the N bar
	var c1: String = inst.add_cable("cyky_3x1_5", "panel", jb, PackedVector2Array())
	_wire_cable(inst, c1, {"L": "panel/b10_1/out", "N": "panel/bar.N"}, {"L": pi, "N": pn})
	# junction box -> s1.C
	var c2: String = inst.add_cable("cyky_3x1_5", jb, s1, PackedVector2Array())
	_wire_cable(inst, c2, {"L": pi}, {"L": s1 + "/C"})
	# travellers s1 -> cross switch -> s2 (cores L and N carry the two traveller conductors)
	var c3: String = inst.add_cable("cyky_3x1_5", s1, x, PackedVector2Array())
	_wire_cable(inst, c3, {"L": s1 + "/1", "N": s1 + "/2"}, {"L": x + "/A1", "N": x + "/A2"})
	var c4: String = inst.add_cable("cyky_3x1_5", x, s2, PackedVector2Array())
	_wire_cable(inst, c4, {"L": x + "/B1", "N": x + "/B2"}, {"L": s2 + "/1", "N": s2 + "/2"})
	# s2.C -> junction box -> light
	var c5: String = inst.add_cable("cyky_3x1_5", s2, jb, PackedVector2Array())
	_wire_cable(inst, c5, {"L": s2 + "/C"}, {"L": po})
	var c6: String = inst.add_cable("cyky_3x1_5", jb, light, PackedVector2Array())
	_wire_cable(inst, c6, {"L": po, "N": pn}, {"L": light + "/L", "N": light + "/N"})

	var sim: Simulator = Simulator.new(CircuitBuilder.build(inst))
	var sw_ids: Array[String] = [s1, x, s2]
	var lamp: Load = sim.circuit.get_element(light) as Load
	for combo: int in 8:
		for i: int in 3:
			var want: bool = (combo >> i) & 1 == 1
			var sw: SwitchElement = sim.circuit.get_element(sw_ids[i]) as SwitchElement
			if sw.state[0] != want:
				sw.toggle()
		var events: Array[SimEvent] = sim.step(0.0)
		assert_true(sim.solution.ok)
		assert_eq(events.size(), 0, "combo %d" % combo)
		var parity_even: bool = (combo & 1) + ((combo >> 1) & 1) + ((combo >> 2) & 1) in [0, 2]
		if parity_even:
			assert_near(lamp.current, 60.0 / 230.0, 0.01, "lit, combo %d" % combo)
		else:
			assert_near(lamp.current, 0.0, 1e-4, "dark, combo %d" % combo)


func test_half_wired_installation_is_safe() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var jb: String = inst.add_device("junction_box", Vector2(3.0, 0.0))
	var light: String = inst.add_device("light", Vector2(2.0, 1.7))
	inst.add_wago(jb, "wago_3")
	var c1: String = inst.add_cable("cyky_3x1_5", "panel", jb, PackedVector2Array())
	_wire_cable(inst, c1, {"L": "panel/b10_1/out", "N": "panel/bar.N"}, {})
	inst.add_cable("cyky_3x1_5", jb, light, PackedVector2Array())
	var sim: Simulator = Simulator.new(CircuitBuilder.build(inst))
	var events: Array[SimEvent] = sim.step(0.0)
	assert_true(sim.solution.ok)
	assert_eq(events.size(), 0)
	assert_near((sim.circuit.get_element(light) as Load).current, 0.0, 1e-9)


func test_l_to_n_short_trips_breaker() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	_wire_cable(inst, c,
		{"L": "panel/b16_1/out", "N": "panel/bar.N"},
		{"L": s + "/L", "N": s + "/L"})
	var sim: Simulator = Simulator.new(CircuitBuilder.build(inst))
	var events: Array[SimEvent] = sim.step(0.0)
	assert_true(_has(events, SimEvent.Type.BREAKER_MAGNETIC_TRIP))


func test_faulty_washer_trips_rcd() -> void:
	var inst: Installation = _socket_install("washer_faulty")
	var sim: Simulator = Simulator.new(CircuitBuilder.build(inst))
	var events: Array[SimEvent] = sim.step(0.0)
	assert_true(_has(events, SimEvent.Type.RCD_TRIP))
	assert_true(not (sim.circuit.get_element("fi1") as Rcd).closed)


func test_no_panel_supply_means_dead() -> void:
	var inst: Installation = Installation.new_default()
	inst.add_din("main_switch")
	inst.add_din("rcd")
	inst.add_din("breaker_b16")
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	inst.devices[s].appliance = "kettle"
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	_wire_cable(inst, c,
		{"L": "panel/b16_1/out", "N": "panel/bar.N", "PE": "panel/bar.PE"},
		{"L": s + "/L", "N": s + "/N", "PE": s + "/PE"})
	var sim: Simulator = Simulator.new(CircuitBuilder.build(inst))
	var events: Array[SimEvent] = sim.step(0.0)
	assert_true(sim.solution.ok)
	assert_eq(events.size(), 0)
	assert_near((sim.circuit.get_element("socket1.appliance") as Load).current, 0.0, 1e-9)
	assert_near(sim.solution.voltage_between(s + "/L", s + "/N"), 0.0, 1e-6)


func test_display_names() -> void:
	var inst: Installation = _socket_install("kettle")
	inst.add_din("breaker_b16")
	var sw: String = inst.add_device("switch_1", Vector2(2.0, 0.0))
	var lt: String = inst.add_device("light", Vector2(2.0, 1.7))
	assert_eq(CircuitBuilder.display_name(inst, "b16_1"), "Jistič B16")
	assert_eq(CircuitBuilder.display_name(inst, "b16_2"), "Jistič B16 (2)")
	assert_eq(CircuitBuilder.display_name(inst, "b10_1"), "Jistič B10")
	assert_eq(CircuitBuilder.display_name(inst, "fi1"), "Chránič")
	assert_eq(CircuitBuilder.display_name(inst, "hv1.l"), "Hlavní vypínač")
	assert_eq(CircuitBuilder.display_name(inst, "hv1.n"), "Hlavní vypínač")
	assert_eq(CircuitBuilder.display_name(inst, "j1"), "Propojka v rozvodnici")
	assert_eq(CircuitBuilder.display_name(inst, "c1.L"), "Kabel 1 – Zásuvka 1")
	assert_eq(CircuitBuilder.display_name(inst, lt), "Světlo 1")
	assert_eq(CircuitBuilder.display_name(inst, "socket1"), "Zásuvka 1")
	assert_eq(CircuitBuilder.display_name(inst, sw), "Vypínač 1")
	assert_eq(CircuitBuilder.display_name(inst, "socket1.appliance"), "Rychlovarná konvice v zásuvce 1")
	assert_eq(CircuitBuilder.display_name(inst, "nonsense"), "nonsense")
	var jb1: String = inst.add_device("junction_box", Vector2(3.0, 0.0))
	var jb2: String = inst.add_device("junction_box", Vector2(3.5, 0.0))
	assert_eq(CircuitBuilder.display_name(inst, jb1), "Krabice 1")
	assert_eq(CircuitBuilder.display_name(inst, jb2), "Krabice 2")
	var c2: String = inst.add_cable("cyky_3x2_5", jb1, jb2, PackedVector2Array())
	assert_eq(CircuitBuilder.display_name(inst, c2 + ".L"), "Kabel 2 – Krabice 2")
