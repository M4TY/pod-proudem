extends TestCase


func _two_boxes() -> Array:
	# returns [inst, cable_id] socket1 (1,0) -> junctionbox1 (2,0)
	var inst: Installation = Installation.new_default()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var j: String = inst.add_device("junction_box", Vector2(2.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", s, j, PackedVector2Array())
	return [inst, c]


func test_catalog() -> void:
	assert_eq(Catalog.device("socket").terminals, ["L", "N", "PE"])
	assert_near(Catalog.device("light").height, 2.6, 1e-9)
	assert_true(not Catalog.device("light").wall)
	assert_true(Catalog.device("socket").wall)
	assert_eq(Catalog.device("nonsense"), {})
	assert_eq(Catalog.din("breaker_b10").terminals, ["in", "out"])
	assert_eq(Catalog.cable("cyky_4x1_5").core_names, ["PE", "L1", "L2", "L3"])
	assert_eq(Catalog.cable("cyky_3x1_5").cores[1], Catalog.COLOR_L)
	assert_eq(Catalog.wago("wago_5").slots, 5)
	assert_near(Catalog.appliance("kettle").power, 2200.0, 1e-9)
	assert_true(Catalog.appliance("washer_faulty").fault_r > 0.0)
	assert_eq(Catalog.TERMINAL_CAPACITY, 2)


func test_default_has_panel() -> void:
	var inst: Installation = Installation.new_default()
	assert_true(inst.devices.has("panel"))
	assert_eq(inst.devices["panel"].position, Vector2(5.5, 4.0))


func test_add_device_ids_and_snap() -> void:
	var inst: Installation = Installation.new_default()
	assert_eq(inst.add_device("socket", Vector2(1.23, 0.15)), "socket1")
	assert_eq(inst.add_device("socket", Vector2(2.0, 0.1)), "socket2")
	assert_eq(inst.add_device("switch_6", Vector2(1.0, 0.0)), "switch6_1")
	assert_eq(inst.add_device("junction_box", Vector2(3.0, 0.0)), "junctionbox1")
	assert_near(inst.devices["socket1"].position.x, 1.2, 1e-6)
	assert_eq(inst.add_device("panel", Vector2(0, 0)), "")


func test_place_off_wall_returns_empty() -> void:
	var inst: Installation = Installation.new_default()
	var rev: int = inst.revision
	assert_eq(inst.add_device("socket", Vector2(2.0, 1.7)), "")
	assert_eq(inst.revision, rev)


func test_light_goes_to_ceiling() -> void:
	var inst: Installation = Installation.new_default()
	assert_eq(inst.add_device("light", Vector2(2.0, 1.7)), "light1")
	assert_eq(inst.add_device("light", Vector2(20.0, 1.7)), "")


func test_cable_length_includes_drops() -> void:
	var x: Array = _two_boxes()
	var inst: Installation = x[0]
	assert_near(inst.cables[x[1]].length(inst), 3.2, 1e-6)
	assert_near(inst.wires[x[1] + ".L"].length, 3.2, 1e-6)


func test_cable_length_with_path() -> void:
	var inst: Installation = Installation.new_default()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var j: String = inst.add_device("junction_box", Vector2(2.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", s, j, PackedVector2Array([Vector2(1.0, 1.0)]))
	assert_near(inst.cables[c].length(inst), 1.0 + sqrt(2.0) + 2.2, 1e-6)


func test_cable_creates_colored_wires() -> void:
	var x: Array = _two_boxes()
	var inst: Installation = x[0]
	var c: String = x[1]
	assert_eq(inst.cables[c].wire_ids, [c + ".PE", c + ".L", c + ".N"])
	assert_eq(inst.wires[c + ".PE"].color, Catalog.COLOR_PE)
	assert_eq(inst.wires[c + ".L"].color, Catalog.COLOR_L)
	assert_eq(inst.wires[c + ".N"].color, Catalog.COLOR_N)
	assert_near(inst.wires[c + ".L"].section, 2.5, 1e-9)
	assert_eq(c, "c1")


func test_connect_rules() -> void:
	var x: Array = _two_boxes()
	var inst: Installation = x[0]
	var c: String = x[1]
	var w: String = inst.add_wago("junctionbox1", "wago_3")
	assert_eq(w, "w1")
	assert_eq(inst.connect_wire(c + ".L/a", "socket1/L"), "")
	assert_true(inst.connect_wire(c + ".N/a", "junctionbox1/w1") != "", "a end lies in socket")
	assert_true(inst.connect_wire(c + ".L/a", "socket1/N") != "", "already connected")
	assert_eq(inst.connect_wire(c + ".L/b", "junctionbox1/w1"), "")
	assert_eq(inst.connections[c + ".L/a"], "socket1/L")
	inst.disconnect_wire(c + ".L/a")
	assert_true(not inst.connections.has(c + ".L/a"))
	assert_true(inst.connect_wire(c + ".N/b", "socket1/N") != "", "b end lies in junction box")
	assert_true(inst.connect_wire(c + ".N/a", "nonexistent/L") != "")


func test_terminal_capacity() -> void:
	var x: Array = _two_boxes()
	var inst: Installation = x[0]
	var c: String = x[1]
	var c2: String = inst.add_cable("cyky_3x1_5", "socket1", "junctionbox1", PackedVector2Array())
	assert_eq(inst.connect_wire(c + ".L/a", "socket1/L"), "")
	assert_eq(inst.connect_wire(c2 + ".L/a", "socket1/L"), "")
	var before: int = inst.connections.size()
	assert_true(inst.connect_wire(c + ".N/a", "socket1/L") != "")
	assert_eq(inst.connections.size(), before)
	var w: String = inst.add_wago("junctionbox1", "wago_3")
	var p: String = "junctionbox1/" + w
	assert_eq(inst.connect_wire(c + ".L/b", p), "")
	assert_eq(inst.connect_wire(c + ".N/b", p), "")
	assert_eq(inst.connect_wire(c + ".PE/b", p), "")
	assert_true(inst.connect_wire(c2 + ".L/b", p) != "")


func test_ends_and_points() -> void:
	var x: Array = _two_boxes()
	var inst: Installation = x[0]
	var c: String = x[1]
	assert_eq(inst.ends_at("socket1").size(), 3)
	assert_true(inst.ends_at("socket1").has(c + ".L/a"))
	assert_true(inst.ends_at("junctionbox1").has(c + ".L/b"))
	assert_eq(inst.points_of("socket1"), ["socket1/L", "socket1/N", "socket1/PE"])
	inst.add_wago("junctionbox1", "wago_5")
	assert_eq(inst.points_of("junctionbox1"), ["junctionbox1/w1"])


func test_delete_device_removes_cables_and_connections() -> void:
	var x: Array = _two_boxes()
	var inst: Installation = x[0]
	var c: String = x[1]
	var w: String = inst.add_wago("junctionbox1", "wago_3")
	inst.connect_wire(c + ".L/a", "socket1/L")
	inst.connect_wire(c + ".L/b", "junctionbox1/" + w)
	inst.remove_device("socket1")
	assert_true(inst.cables.is_empty())
	assert_true(inst.wires.is_empty())
	assert_true(inst.connections.is_empty())
	assert_true(not inst.devices.has("socket1"))
	assert_true(inst.devices.has("junctionbox1"))


func test_remove_cable() -> void:
	var x: Array = _two_boxes()
	var inst: Installation = x[0]
	inst.connect_wire(x[1] + ".L/a", "socket1/L")
	inst.remove_cable(x[1])
	assert_true(inst.cables.is_empty() and inst.wires.is_empty() and inst.connections.is_empty())


func test_din_and_jumpers() -> void:
	var inst: Installation = Installation.new_default()
	assert_eq(inst.add_din("main_switch"), "hv1")
	assert_eq(inst.add_din("rcd"), "fi1")
	assert_eq(inst.add_din("breaker_b10"), "b10_1")
	assert_eq(inst.add_din("breaker_b16"), "b16_1")
	var pts: Array[String] = inst.points_of("panel")
	assert_true(pts.has("panel/supply.L"))
	assert_true(pts.has("panel/bar.PE"))
	assert_true(pts.has("panel/hv1/L_in"))
	assert_true(pts.has("panel/b10_1/out"))
	var j: String = inst.add_jumper(Catalog.COLOR_L)
	assert_eq(j, "j1")
	assert_true(inst.wires.has("j1"))
	assert_near(inst.wires["j1"].section, 6.0, 1e-9)
	assert_near(inst.wires["j1"].length, 0.2, 1e-9)
	assert_true(inst.ends_at("panel").has("j1/a"))
	assert_eq(inst.connect_wire("j1/a", "panel/supply.L"), "")
	assert_true(inst.connect_wire("j1/b", "socket1/L") != "")
	inst.remove_din("hv1")
	assert_true(not inst.points_of("panel").has("panel/hv1/L_in"))


func test_bar_unlimited_supply_limited() -> void:
	var inst: Installation = Installation.new_default()
	for i: int in 5:
		var j: String = inst.add_jumper(Catalog.COLOR_N)
		assert_eq(inst.connect_wire(j + "/a", "panel/bar.N"), "")
	var a: String = inst.add_jumper(Catalog.COLOR_N)
	var b: String = inst.add_jumper(Catalog.COLOR_N)
	var c: String = inst.add_jumper(Catalog.COLOR_N)
	assert_eq(inst.connect_wire(a + "/a", "panel/supply.L"), "")
	assert_eq(inst.connect_wire(b + "/a", "panel/supply.L"), "")
	assert_true(inst.connect_wire(c + "/a", "panel/supply.L") != "")


func test_typical_panel() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	assert_eq(inst.devices["panel"].din.size(), 4)
	assert_eq(inst.wires.size(), 8)
	for wid: String in inst.wires:
		assert_true(inst.connections.has(wid + "/a") and inst.connections.has(wid + "/b"), wid)
	assert_eq(inst.wires["j1"].color, Catalog.COLOR_L)
	assert_eq(inst.wires["j2"].color, Catalog.COLOR_PE)
	assert_eq(inst.wires["j3"].color, Catalog.COLOR_N)


func test_revision_increments() -> void:
	var inst: Installation = Installation.new_default()
	var r: int = inst.revision
	var s: String = inst.add_device("socket", Vector2(1, 0))
	assert_eq(inst.revision, r + 1)
	var j: String = inst.add_device("junction_box", Vector2(2, 0))
	var c: String = inst.add_cable("cyky_3x1_5", s, j, PackedVector2Array())
	r = inst.revision
	inst.connect_wire(c + ".L/a", "socket1/L")
	assert_eq(inst.revision, r + 1)
	inst.disconnect_wire(c + ".L/a")
	assert_eq(inst.revision, r + 2)
	inst.add_wago(j, "wago_3")
	assert_eq(inst.revision, r + 3)
	inst.add_din("rcd")
	assert_eq(inst.revision, r + 4)
	inst.add_jumper(Catalog.COLOR_L)
	assert_eq(inst.revision, r + 5)
	inst.remove_cable(c)
	assert_eq(inst.revision, r + 6)
	inst.remove_device(s)
	assert_eq(inst.revision, r + 7)


func test_total_price() -> void:
	var x: Array = _two_boxes()
	var inst: Installation = x[0]
	# socket 120 + junction box 25 + 3.2 m * 40
	assert_near(inst.total_price(), 120.0 + 25.0 + 3.2 * 40.0, 1e-6)
	inst.add_wago("junctionbox1", "wago_3")
	inst.add_din("rcd")
	inst.add_jumper(Catalog.COLOR_L)
	assert_near(inst.total_price(), 120.0 + 25.0 + 3.2 * 40.0 + 12.0 + 900.0 + 5.0, 1e-6)


func test_set_appliance() -> void:
	var inst: Installation = Installation.new_default()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var l: String = inst.add_device("junction_box", Vector2(2.0, 0.0))
	var rev: int = inst.revision
	assert_true(inst.set_appliance(s, "kettle"))
	assert_eq(inst.devices[s].appliance, "kettle")
	assert_true(inst.revision > rev)
	rev = inst.revision
	assert_true(not inst.set_appliance(s, "nonsense"))
	assert_true(not inst.set_appliance(l, "kettle"))
	assert_true(not inst.set_appliance("nope", "kettle"))
	assert_eq(inst.revision, rev)
	assert_true(inst.set_appliance(s, ""))
	assert_eq(inst.devices[s].appliance, "")


func test_add_device_refuses_position_near_existing() -> void:
	var inst: Installation = Installation.new_default()
	assert_true(inst.add_device("socket", Vector2(1.0, 0.0)) != "")
	assert_eq(inst.add_device("socket", Vector2(1.0, 0.0)), "", "same spot")
	assert_eq(inst.add_device("switch_1", Vector2(1.1, 0.0)), "", "0.1 m away")
	assert_true(inst.add_device("socket", Vector2(1.2, 0.0)) != "", "0.2 m away is fine")
	assert_eq(inst.add_device("junction_box", Vector2(5.5, 4.0)), "", "on the panel")
	assert_eq(inst.devices.size(), 3)
