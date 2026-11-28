extends TestCase
## Instrument modes of the detail screen and the clamp tool of the plan.


func _installed() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	ctl.tick(0.1)
	return [ctl, ids]


func _cable_between(ctl: EditorController, from_id: String, to_id: String) -> String:
	for cid: String in ctl.inst.cables:
		var c: Cable = ctl.inst.cables[cid]
		if c.from_device == from_id and c.to_device == to_id:
			return cid
	return ""


func _detail(ctl: EditorController, device_id: String, mode: int) -> DetailController:
	ctl.open_detail(device_id)
	var dc: DetailController = DetailController.new(ctl, device_id)
	dc.set_mode(mode)
	return dc


func test_starts_in_wire_mode() -> void:
	var ctl: EditorController = _installed()[0]
	var dc: DetailController = DetailController.new(ctl, Installation.PANEL_ID)
	assert_eq(dc.mode, DetailController.DetailMode.WIRE)
	assert_true(dc.reading.is_empty())


func test_tester_measures_at_once() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _detail(ctl, k1, DetailController.DetailMode.TESTER)
	dc.probe(k1 + "/L")
	assert_eq(dc.probe_a, k1 + "/L")
	assert_eq(dc.reading["text"], "Fáze!")
	dc.probe(k1 + "/N")
	assert_eq(dc.probe_a, k1 + "/N", "each click is a new single-pole measurement")
	assert_eq(dc.probe_b, "")
	assert_eq(dc.reading["text"], "Bez fáze")


func test_voltmeter_two_probes_then_restart() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _detail(ctl, k1, DetailController.DetailMode.VOLTMETER)
	dc.probe(k1 + "/L")
	assert_eq(dc.probe_a, k1 + "/L", "first click = red probe")
	assert_true(dc.reading.is_empty(), "no reading with one probe")
	dc.probe(k1 + "/N")
	assert_eq(dc.probe_b, k1 + "/N", "second click = black probe")
	assert_true(float(dc.reading["value"]) > 200.0, "L-N is mains")
	assert_eq(dc.reading["text"], Instruments.format_voltage(float(dc.reading["value"])))
	dc.probe(k1 + "/PE")
	assert_eq(dc.probe_a, k1 + "/PE", "third click starts again")
	assert_eq(dc.probe_b, "")
	assert_true(dc.reading.is_empty())


func test_voltmeter_same_point_reads_zero() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _detail(ctl, k1, DetailController.DetailMode.VOLTMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/L")
	assert_eq(dc.reading["text"], "0 V")


func test_ohmmeter_on_dead_circuit() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var k1: String = ids["k1"]
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	var dc: DetailController = _detail(ctl, k1, DetailController.DetailMode.OHMMETER)
	dc.probe(k1 + "/PE")
	dc.probe(Installation.PANEL_ID + "/bar.PE")
	assert_true(dc.reading["ok"])
	assert_true(float(dc.reading["value"]) < 1.0, "PE continuity is a fraction of an ohm")
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/L")
	assert_eq(dc.reading["text"], Instruments.format_resistance(0.0), "same point twice = 0 ohm")


func test_probing_never_changes_wiring() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var feed: String = _cable_between(ctl, Installation.PANEL_ID, k1)
	var rev: int = ctl.inst.revision
	var connections: Dictionary = ctl.inst.connections.duplicate()
	for mode: int in [DetailController.DetailMode.TESTER, DetailController.DetailMode.VOLTMETER, DetailController.DetailMode.OHMMETER]:
		var dc: DetailController = _detail(ctl, k1, mode)
		dc.probe(feed + ".L/b")  # a connected end: in WIRE mode a click would disconnect it
		dc.probe(k1 + "/N")
		dc.probe(feed + ".N/b")
	assert_eq(ctl.inst.revision, rev, "revision unchanged")
	assert_eq(ctl.inst.connections, connections)
	assert_true(ctl.last_shock == null, "measuring is not touching")


func test_probe_ignored_in_wire_mode() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _detail(ctl, k1, DetailController.DetailMode.WIRE)
	dc.probe(k1 + "/L")
	assert_eq(dc.probe_a, "")
	assert_true(dc.reading.is_empty())


func test_set_mode_resets_probes_and_selection() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _detail(ctl, k1, DetailController.DetailMode.VOLTMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/N")
	dc.set_mode(DetailController.DetailMode.TESTER)
	assert_eq(dc.probe_a, "")
	assert_eq(dc.probe_b, "")
	assert_true(dc.reading.is_empty())
	dc.selected_end = "x"
	dc.set_mode(DetailController.DetailMode.WIRE)
	assert_eq(dc.selected_end, "", "switching mode drops a selected end")


func test_refresh_reading_follows_the_circuit() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _detail(ctl, k1, DetailController.DetailMode.VOLTMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/N")
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	dc.refresh_reading()
	assert_eq(dc.reading["text"], "0 V", "breaker off -> the meter drops to 0 V")


func test_clamp_tool_reads_cable() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	ctl.set_appliance(ids["k1"], "kettle")
	ctl.set_appliance(ids["k2"], "heater")
	ctl.tick(0.1)
	var feed: String = _cable_between(ctl, Installation.PANEL_ID, ids["k1"])
	ctl.set_tool(EditorTool.Tool.CLAMP)
	var rev: int = ctl.inst.revision
	ctl.click(Vector2(3.2, 2.0))  # on the kitchen feed (KITCHEN_FEED_PATH)
	assert_eq(ctl.clamp_target, feed)
	assert_true(ctl.reading["ok"])
	var cores: Array = ctl.reading["cores"]
	assert_eq(cores.size(), 3)
	var l: float = 0.0
	for core: Dictionary in cores:
		if core["name"] == "L":
			l = absf(float(core["current"]))
	assert_true(l > 10.0, "kettle + heater draw well over 10 A through L")
	assert_true(float(ctl.reading["value"]) < 0.01, "L and N cancel")
	assert_eq(ctl.inst.revision, rev, "clamping changes nothing")


func test_clamp_miss_and_tool_change_clear_reading() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	ctl.set_tool(EditorTool.Tool.CLAMP)
	ctl.click(Vector2(3.2, 2.0))
	assert_true(not ctl.reading.is_empty())
	ctl.click(Vector2(0.4, 3.0))  # empty floor
	assert_true(ctl.reading.is_empty())
	assert_eq(ctl.clamp_target, "")
	assert_true(ctl.message != "", "tells the player to click a cable")
	ctl.click(Vector2(3.2, 2.0))
	ctl.set_tool(EditorTool.Tool.HAND)
	assert_true(ctl.reading.is_empty(), "leaving the tool drops the reading")


func test_cable_hover_text() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	ctl.set_appliance(ids["k1"], "kettle")
	ctl.tick(0.1)
	var feed: String = _cable_between(ctl, Installation.PANEL_ID, ids["k1"])
	var text: String = ctl.cable_hover_text(feed)
	assert_true(text.begins_with("max. proud "), text)
	assert_true(text.contains(" · napětí 2"), text)
	assert_eq(ctl.cable_hover_text("nope"), "")


func test_state_signature_follows_toggles_and_trips() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var sig: int = ctl.state_signature()
	assert_eq(ctl.state_signature(), sig, "stable without changes")
	ctl.toggle_din("b10_1")
	assert_true(ctl.state_signature() != sig, "breaker toggle")
	sig = ctl.state_signature()
	ctl.toggle_switch(ids["s1"])
	assert_true(ctl.state_signature() != sig, "switch toggle")
	sig = ctl.state_signature()
	ctl.set_appliance(ids["k1"], "kettle")
	ctl.tick(0.1)
	assert_true(ctl.state_signature() != sig, "appliance plugged in")
	sig = ctl.state_signature()
	(ctl.sim.circuit.get_element("b16_1") as Breaker).trip()
	assert_true(ctl.state_signature() != sig, "protection trip")



## The overload sentence quotes the breaker heat: the signature follows it in 10 % steps.
func test_state_signature_follows_breaker_heat() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	for k: String in ["k1", "k2", "k3"]:
		ctl.set_appliance(ids[k], "kettle")
	ctl.tick(0.1)
	var b: Breaker = ctl.sim.circuit.get_element("b16_1") as Breaker
	var sig: int = ctl.state_signature()
	var bucket: int = floori(b.heat_ratio() * 10.0)
	var steps: int = 0
	while floori(b.heat_ratio() * 10.0) == bucket and steps < 600:
		ctl.tick(0.1)
		steps += 1
	assert_true(b.closed, "still holding when the heat crosses a 10 % step")
	assert_true(ctl.state_signature() != sig, "heat step changes the signature")


func test_diagnosis_changes_with_breaker() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var light: String = (setup[1] as Dictionary)["light"]
	var before: Array[String] = Diagnostics.explain(ctl, light)
	var sig: int = ctl.state_signature()
	ctl.toggle_din("b10_1")
	ctl.tick(0.1)
	assert_true(ctl.state_signature() != sig, "the inspector sees the change")
	var after: Array[String] = Diagnostics.explain(ctl, light)
	assert_true(after != before, "the diagnosis differs")
	ctl.toggle_din("b10_1")
	ctl.tick(0.1)
	assert_eq(Diagnostics.explain(ctl, light), before, "back on -> the old verdict returns")


func test_ohmmeter_refuses_live_after_cached_dead_reading() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	var dc: DetailController = _detail(ctl, k1, DetailController.DetailMode.OHMMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/N")
	assert_true(dc.reading["ok"], "dead circuit measures")
	dc.refresh_reading()
	assert_true(dc.reading["ok"], "cached reading reused")
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	dc.refresh_reading()
	assert_eq(dc.reading["text"], "Pod napětím!", "live check runs on every refresh")
