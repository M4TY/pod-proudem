extends TestCase
## Revision instrument mode of the detail screen (DetailController).

const REV := DetailController.DetailMode.REVISION


func _installed() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	ctl.tick(0.1)
	return [ctl, ids]


func _rcd_trips(ctl: EditorController) -> int:
	var n: int = 0
	for ev: SimEvent in ctl.events:
		if ev.type == SimEvent.Type.RCD_TRIP:
			n += 1
	return n


func _dc(ctl: EditorController, device_id: String, test: int) -> DetailController:
	ctl.open_detail(device_id)
	var dc: DetailController = DetailController.new(ctl, device_id)
	dc.set_mode(REV)
	dc.set_revision_test(test)
	return dc


func test_revision_loop_two_probes() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _dc(ctl, k1, DetailController.RevisionTest.LOOP)
	dc.probe(k1 + "/L")
	assert_true(dc.reading.is_empty(), "one probe measures nothing")
	dc.probe(k1 + "/PE")
	assert_true(bool(dc.reading["pass"]), str(dc.reading))


func test_revision_rcd_runs_once() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _dc(ctl, k1, DetailController.RevisionTest.RCD)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/PE")
	assert_true(bool(dc.reading["pass"]), str(dc.reading))
	assert_eq(_rcd_trips(ctl), 1)
	dc.refresh_reading()
	ctl.tick(0.1)
	dc.refresh_reading()
	assert_eq(_rcd_trips(ctl), 1, "test is not repeated by refresh")
	assert_true(not dc.reading.is_empty(), "result stays on the display")


func test_revision_switching_test_clears_probes() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _dc(ctl, k1, DetailController.RevisionTest.LOOP)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/PE")
	dc.set_revision_test(DetailController.RevisionTest.INSULATION)
	assert_eq(dc.probe_a, "")
	assert_eq(dc.probe_b, "")
	assert_true(dc.reading.is_empty())


func test_revision_loop_refreshes_on_state_change() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _dc(ctl, k1, DetailController.RevisionTest.LOOP)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/PE")
	assert_true(bool(dc.reading["ok"]))
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	dc.refresh_reading()
	assert_true(not bool(dc.reading["ok"]), "no voltage after the breaker is off: " + str(dc.reading))


func test_tripped_rcbo_shows_off() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var rb: String = inst.add_din("rcbo_b16")
	var p: String = "panel/"
	var nw: String = p + inst.add_wago("panel", "wago_3")
	for link: Array in [[p + "hv1/L_out", p + rb + "/L_in", Catalog.COLOR_L], [p + "hv1/N_out", p + rb + "/N_in", Catalog.COLOR_N],
			[p + rb + "/N_out", nw, Catalog.COLOR_N]]:
		var j: String = inst.add_jumper(link[2])
		inst.connect_wire(j + "/a", link[0])
		inst.connect_wire(j + "/b", link[1])
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	for pair: Array in [[c + ".L/a", p + rb + "/L_out"], [c + ".N/a", nw], [c + ".PE/a", p + "bar.PE"],
			[c + ".L/b", s + "/L"], [c + ".N/b", s + "/N"], [c + ".PE/b", s + "/PE"]]:
		inst.connect_wire(pair[0], pair[1])
	var ctl: EditorController = EditorController.new(inst)
	ctl.tick(0.1)
	assert_true(bool(ctl.device_state(rb)["closed"]), "RCBO on before the test")
	var dc: DetailController = _dc(ctl, s, DetailController.RevisionTest.RCD)
	dc.probe(s + "/L")
	dc.probe(s + "/PE")
	assert_true(bool(dc.reading["pass"]), str(dc.reading))
	assert_true(not bool(ctl.device_state(rb)["closed"]), "RCBO reads as tripped (VYP)")


func test_loop_after_rcd_after_reclose_is_loop_result() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _dc(ctl, k1, DetailController.RevisionTest.LOOP)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/PE")
	var loop_text: String = str(dc.reading["text"])
	dc.set_revision_test(DetailController.RevisionTest.RCD)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/PE")
	assert_eq(_rcd_trips(ctl), 1)
	ctl.toggle_din("fi1")
	ctl.tick(0.1)
	dc.set_revision_test(DetailController.RevisionTest.LOOP)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/PE")
	assert_true(str(dc.reading["text"]).contains("Ω"), str(dc.reading))
	assert_eq(str(dc.reading["text"]), loop_text)
	assert_true(str(dc.reading["verdict"]).contains("Zs"), str(dc.reading))


func test_rcd_reruns_on_new_click_pair_not_on_mode_switch() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var k1: String = (setup[1] as Dictionary)["k1"]
	var dc: DetailController = _dc(ctl, k1, DetailController.RevisionTest.RCD)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/PE")
	assert_eq(_rcd_trips(ctl), 1)
	ctl.toggle_din("fi1")
	ctl.tick(0.1)
	dc.probe(k1 + "/L")
	assert_true(dc.reading.is_empty(), "third click clears the old reading")
	dc.probe(k1 + "/PE")
	assert_eq(_rcd_trips(ctl), 2, "new click pair runs the test again")
	ctl.toggle_din("fi1")
	ctl.tick(0.1)
	dc.set_mode(DetailController.DetailMode.TESTER)
	dc.set_mode(REV)
	dc.refresh_reading()
	assert_eq(_rcd_trips(ctl), 2, "mode switch does not re-run")
