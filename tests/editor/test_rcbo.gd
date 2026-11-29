extends TestCase
## RCBO: one DIN device protecting one circuit against overcurrent and residual current.

const RB: String = "rb16_1"
const RCD: String = "fi1"
const STEP: float = 10.0


## Typical panel + RCBO B16 fed from the main switch output (beside the RCD, own neutral wago) + kitchen socket on it.
## Returns [ctl, socket id].
func _setup() -> Array:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var rb: String = inst.add_din("rcbo_b16")
	assert_eq(rb, RB)
	var p: String = "panel/"
	# own neutral point for the RCBO circuit (a neutral bar shared with the RCD would split the return current)
	var nw: String = p + inst.add_wago("panel", "wago_3")
	var links: Array = [
		[p + "hv1/L_out", p + rb + "/L_in", Catalog.COLOR_L],
		[p + "hv1/N_out", p + rb + "/N_in", Catalog.COLOR_N],
		[p + rb + "/N_out", nw, Catalog.COLOR_N],
	]
	for link: Array in links:
		var j: String = inst.add_jumper(link[2])
		assert_eq(inst.connect_wire(j + "/a", link[0]), "")
		assert_eq(inst.connect_wire(j + "/b", link[1]), "")
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	assert_eq(inst.connect_wire(c + ".L/a", p + rb + "/L_out"), "")
	assert_eq(inst.connect_wire(c + ".N/a", nw), "")
	assert_eq(inst.connect_wire(c + ".PE/a", p + "bar.PE"), "")
	assert_eq(inst.connect_wire(c + ".L/b", s + "/L"), "")
	assert_eq(inst.connect_wire(c + ".N/b", s + "/N"), "")
	assert_eq(inst.connect_wire(c + ".PE/b", s + "/PE"), "")
	var ctl: EditorController = EditorController.new(inst)
	ctl.tick(0.1)
	return [ctl, s]


func _tick_for(ctl: EditorController, seconds: float, until_open: bool) -> float:
	var t: float = 0.0
	while t < seconds:
		ctl.tick(STEP)
		t += STEP
		if until_open and not ctl.device_state(RB)["closed"]:
			break
	return t


func test_catalog_entries() -> void:
	for r: int in [10, 16, 20]:
		var t: String = "rcbo_b%d" % r
		var d: Dictionary = Catalog.din(t)
		assert_eq(d["kind"], "rcbo")
		assert_eq(d["curve"], "B")
		assert_eq(d["modules"], 2)
		assert_eq(d["residual"], 0.03)
		assert_eq(d["price"], 1100.0)
		assert_eq(d["prefix"], "rb%d_" % r)
		assert_eq(Catalog.din_short(t), "FI/B%d" % r)
	assert_eq(Catalog.din("rcbo_b16")["name"], "Chráničojistič B16/30 mA")
	assert_eq(Catalog.din_types("rcbo").size(), 3)


func test_faulty_washer_trips_only_rcbo() -> void:
	var setup: Array = _setup()
	var ctl: EditorController = setup[0]
	var ab: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	ab.main_switch(false)  # never wire a live panel
	var hall: Dictionary = ab.build_hallway()
	ab.main_switch(true)
	assert_true(hall["ok"], ctl.message)
	ctl.set_appliance(setup[1], "washer_faulty")
	ctl.tick(0.1)
	ctl.tick(0.1)
	assert_true(not ctl.device_state(RB)["closed"], "RCBO tripped")
	assert_true(ctl.device_state(RCD)["closed"], "main RCD holds")
	var lit: bool = false
	for combo: int in 2:
		ctl.toggle_switch(hall["s1"], 0)
		ctl.tick(0.1)
		lit = lit or bool(ctl.device_state(hall["light"])["lit"])
	assert_true(lit, "hallway light still shines")


func test_rcbo_overload_trips_thermally() -> void:
	var setup: Array = _setup()
	var ctl: EditorController = setup[0]
	ctl.set_appliance(setup[1], "kettle")
	var ab: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	ab.main_switch(false)
	var s2: String = ab.place("socket", Vector2(2.0, 0.0))
	var s3: String = ab.place("socket", Vector2(3.0, 0.0))
	var c2: String = ab.cable("cyky_3x2_5", setup[1], s2)
	var c3: String = ab.cable("cyky_3x2_5", s2, s3)
	var pts: Callable = func(s: String) -> Dictionary: return {"L": s + "/L", "N": s + "/N", "PE": s + "/PE"}
	assert_true(ab.wire_cores(setup[1], c2, "a", pts.call(setup[1])))
	assert_true(ab.wire_cores(s2, c2, "b", pts.call(s2)))
	assert_true(ab.wire_cores(s2, c3, "a", pts.call(s2)))
	assert_true(ab.wire_cores(s3, c3, "b", pts.call(s3)))
	ab.main_switch(true)
	ctl.set_appliance(s2, "heater")
	ctl.tick(0.1)
	_tick_for(ctl, 1800.0, true)
	assert_true(ctl.device_state(RB)["closed"], "kettle + heater (~19 A cold) is held")
	ctl.set_appliance(s3, "washer")
	var t: float = _tick_for(ctl, 1800.0, true)
	assert_true(not ctl.device_state(RB)["closed"], "tripped within 30 min")
	assert_true(t < 1800.0)
	assert_true(ctl.device_state(RCD)["closed"])
	var thermal: bool = false
	for e: SimEvent in ctl.events:
		thermal = thermal or (e.type == SimEvent.Type.BREAKER_THERMAL_TRIP)
	assert_true(thermal, "thermal trip event")


func test_rcbo_toggle_and_reclose() -> void:
	var setup: Array = _setup()
	var ctl: EditorController = setup[0]
	assert_true(ctl.device_state(RB)["closed"])
	assert_true(ctl.device_state(setup[1])["voltage"] > 200.0)
	ctl.toggle_din(RB)
	ctl.tick(0.1)
	assert_true(not ctl.device_state(RB)["closed"])
	assert_true(ctl.device_state(setup[1])["voltage"] < 1.0, "off: no voltage")
	ctl.toggle_din(RB)
	ctl.tick(0.1)
	assert_true(ctl.device_state(RB)["closed"])
	assert_true(ctl.device_state(setup[1])["voltage"] > 200.0, "back on: voltage")
	# a half-tripped device (only one part open) is off and a toggle closes both
	(ctl.sim.circuit.get_element(RB + ".b") as Breaker).trip()
	assert_true(not ctl.device_state(RB)["closed"])
	ctl.toggle_din(RB)
	assert_true(ctl.device_state(RB)["closed"])
	assert_true((ctl.sim.circuit.get_element(RB) as Rcd).closed)


func test_diagnostics_names_rcbo() -> void:
	var setup: Array = _setup()
	var ctl: EditorController = setup[0]
	var ab: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	ab.main_switch(false)
	var hall: Dictionary = ab.build_hallway()
	ab.main_switch(true)
	assert_true(hall["ok"], ctl.message)
	ctl.set_appliance(setup[1], "washer_faulty")
	ctl.tick(0.1)
	ctl.tick(0.1)
	assert_true(not ctl.device_state(RB)["closed"])
	var text: String = " ".join(Diagnostics.explain(ctl, setup[1]))
	assert_true(text.contains("Chráničojistič"), text)
	assert_eq(Diagnostics.circuit_of(ctl, setup[1]), RB)
	var reach: Dictionary = Diagnostics.breaker_reach(ctl, RB)
	assert_true((reach["devices"] as Array).has(setup[1]))
	assert_true(not (reach["devices"] as Array).has(hall["light"]))
	assert_eq(Diagnostics.breakers_of(ctl, setup[1]), [RB] as Array[String])
	assert_eq(CircuitBuilder.display_name(ctl.inst, RB), "Chráničojistič B16/30 mA")
	assert_eq(CircuitBuilder.display_name(ctl.inst, RB + ".b"), "Chráničojistič B16/30 mA")
	ctl.highlight_breaker = RB
	assert_true((ctl.highlight()["devices"] as Array).has(setup[1]))


func test_rcbo_save_load_roundtrip() -> void:
	var setup: Array = _setup()
	var ctl: EditorController = setup[0]
	ctl.toggle_din(RB)
	var path: String = "user://test_rcbo_roundtrip.elektro"
	assert_eq(SaveFile.write(path, ctl.inst, ctl.sim.circuit), "")
	var r: Dictionary = SaveFile.read(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_true(r["ok"], str(r["error"]))
	var ctl2: EditorController = EditorController.new(r["inst"])
	ctl2.tick(0.0)
	SaveFile.apply_switching(ctl2.sim.circuit, r["switching"])
	var types: Array[String] = []
	for dn: Dictionary in (ctl2.inst.devices["panel"] as PlacedDevice).din:
		types.append(str(dn["type"]))
	assert_true(types.has("rcbo_b16"))
	assert_true(not ctl2.device_state(RB)["closed"], "off state survives")
