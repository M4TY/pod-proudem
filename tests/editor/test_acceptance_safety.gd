extends TestCase
## Acceptance "switch off, secure, verify": the safety workflow and the instruments, played only
## through EditorController / DetailController / Instruments / Diagnostics.

const B16: String = "b16_1"
const B10: String = "b10_1"
const RCD: String = "fi1"


func _closed(ctl: EditorController, din: String) -> bool:
	ctl.tick(0.0)
	return bool(ctl.device_state(din).get("closed", true))


func _set_din(ctl: EditorController, din: String, on: bool) -> void:
	if _closed(ctl, din) != on:
		ctl.toggle_din(din)
	ctl.tick(0.1)


## Cable that feeds `device_id` (the one ending at it, coming from the panel for the first socket).
func _feed_cable(ctl: EditorController, device_id: String) -> String:
	for id: String in ctl.inst.cables:
		if (ctl.inst.cables[id] as Cable).to_device == device_id and (ctl.inst.cables[id] as Cable).from_device == Installation.PANEL_ID:
			return id
	return ""


func test_switch_off_secure_verify() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	ctl.tick(0.1)
	assert_true(ids["ok"], "installation built: " + ctl.message)
	var k1: String = ids["k1"]
	var feed: String = _feed_cable(ctl, k1)
	assert_true(feed != "", "feed cable of the first socket found")
	var l_end: String = feed + ".L/b"
	var l_core: String = feed + ".L"

	# 1) live work: unplugging the L core of the socket shocks, the RCD saves the electrician
	ctl.open_detail(k1)
	var dc: DetailController = DetailController.new(ctl, k1)
	dc.click_connected_end(l_end)
	assert_true(ctl.last_shock != null and ctl.last_shock.severe, "live disconnect: severe shock")
	assert_true(ctl.message.contains("zachránil"), "message: " + ctl.message)
	assert_true(not _closed(ctl, RCD), "RCD tripped")
	assert_true(not ctl.inst.connections.has(l_end), "the core is disconnected anyway")

	# 2) reconnect the core with the circuit dead (RCD on, B16 off), no shock
	_set_din(ctl, RCD, true)
	assert_true(_closed(ctl, RCD), "RCD closed again")
	_set_din(ctl, B16, false)
	assert_true(not _closed(ctl, B16), "B16 off")
	ctl.clear_shock()
	dc.set_mode(DetailController.DetailMode.TESTER)
	dc.probe(l_end.replace(".L/b", ".L/a"))
	assert_eq(dc.reading.get("text"), "Bez fáze", "dead precondition at the cable's panel end: " + str(dc.reading))
	dc.set_mode(DetailController.DetailMode.WIRE)
	dc.click_end(l_end)
	dc.click_point(k1 + "/L")
	assert_eq(ctl.inst.connections.get(l_end, ""), k1 + "/L", "core reconnected")
	assert_true(ctl.last_shock == null, "no shock on a dead circuit")

	# 3) baseline with B16 on: the socket is live; then switch off and verify it is dead
	_set_din(ctl, B16, true)
	assert_true(_closed(ctl, B16) and _closed(ctl, RCD), "B16 and RCD on")
	dc.set_mode(DetailController.DetailMode.TESTER)
	dc.probe(k1 + "/L")
	assert_eq(dc.reading.get("text"), "Fáze!", "live baseline: " + str(dc.reading))
	dc.set_mode(DetailController.DetailMode.VOLTMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/N")
	assert_true(bool(dc.reading.get("ok", false)) and float(dc.reading["value"]) >= 215.0, "live baseline L-N: " + str(dc.reading))
	_set_din(ctl, B16, false)
	assert_true(not _closed(ctl, B16), "B16 off")
	dc.set_mode(DetailController.DetailMode.TESTER)
	dc.probe(k1 + "/L")
	assert_eq(dc.reading.get("text"), "Bez fáze", "tester after switch-off: " + str(dc.reading))
	dc.set_mode(DetailController.DetailMode.VOLTMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/N")
	assert_true(bool(dc.reading.get("ok", false)), "voltmeter ok")
	assert_near(float(dc.reading["value"]), 0.0, 0.5, "voltmeter L-N dead: " + str(dc.reading))

	# 4) ohmmeter L-N with the kettle on, B16 still off: about the kettle resistance (230^2/2200)
	ctl.set_appliance(k1, "kettle")
	ctl.tick(0.1)
	assert_true(not _closed(ctl, B16), "B16 still off")
	dc.set_mode(DetailController.DetailMode.OHMMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/N")
	var expected: float = 230.0 * 230.0 / 2200.0
	assert_true(bool(dc.reading.get("ok", false)), "ohmmeter ok: " + str(dc.reading))
	assert_near(float(dc.reading["value"]), expected, expected * 0.05, "ohmmeter L-N = kettle: " + str(dc.reading))

	# 5) B16 on: voltmeter ~ 229 V, clamp on the whole cable ~ 0 A, on the L core ~ 9.4 A
	_set_din(ctl, B16, true)
	assert_true(_closed(ctl, RCD) and _closed(ctl, B16), "RCD and B16 on")
	dc.set_mode(DetailController.DetailMode.VOLTMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/N")
	var u: float = float(dc.reading["value"])
	assert_true(bool(dc.reading.get("ok", false)) and u >= 215.0 and u <= 231.0, "voltmeter L-N 215..231 V: " + str(dc.reading))
	var cab: Dictionary = Instruments.clamp_cable(ctl, feed)
	assert_true(bool(cab["ok"]) and absf(float(cab["value"])) < 0.05, "whole cable ~ 0 A: " + str(cab))
	var cc: Dictionary = Instruments.clamp_core(ctl, l_core)
	var core: float = absf(float(cc["value"]))
	assert_true(bool(cc["ok"]) and core >= 9.2 and core <= 9.6, "L core ~ 9.4 A: %f" % core)

	# 6) neutral cut at the light with the circuit dead: Diagnostics names the missing neutral and the place
	var light: String = ids["light"]
	var lname: String = CircuitBuilder.display_name(ctl.inst, light)
	var base: String = " ".join(Diagnostics.explain(ctl, light))
	assert_true(base.contains("Funguje."), "baseline with B10 on: " + base)
	assert_true(not base.contains("Nulový vodič"), "no neutral complaint before the cut: " + base)
	_set_din(ctl, B10, false)
	assert_true(not _closed(ctl, B10), "B10 off")
	var n_end: String = ""
	for e: String in ctl.inst.ends_at(light):
		if e.contains(".N/") and ctl.inst.connections.has(e):
			n_end = e
	assert_true(n_end != "", "light N end found")
	ctl.open_detail(light)
	var ld: DetailController = DetailController.new(ctl, light)
	ld.click_connected_end(n_end)
	assert_true(not ctl.inst.connections.has(n_end), "N disconnected")
	assert_true(ctl.last_shock == null, "no shock at the dead light")
	_set_din(ctl, B10, true)
	assert_true(_closed(ctl, B10), "B10 on")
	var text: String = " ".join(Diagnostics.explain(ctl, light))
	assert_true(text.contains("Nulový vodič nedojde:"), "names the missing neutral: " + text)
	assert_true(text.contains(lname), "names the light: " + text)
