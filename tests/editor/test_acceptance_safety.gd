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

	# 2) secure: RCD on, B16 off; tester sees no phase, voltmeter L-N shows 0 V
	_set_din(ctl, RCD, true)
	_set_din(ctl, B16, false)
	ctl.clear_shock()
	dc.set_mode(DetailController.DetailMode.TESTER)
	dc.probe(k1 + "/L")
	assert_eq(dc.reading.get("text"), "Bez fáze", "tester: " + str(dc.reading))
	dc.set_mode(DetailController.DetailMode.VOLTMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/N")
	assert_near(float(dc.reading["value"]), 0.0, 0.5, "voltmeter L-N dead: " + str(dc.reading))

	# 3) reconnect the core with the circuit dead: no shock
	dc.set_mode(DetailController.DetailMode.WIRE)
	dc.click_end(l_end)
	dc.click_point(k1 + "/L")
	assert_eq(ctl.inst.connections.get(l_end, ""), k1 + "/L", "core reconnected")
	assert_true(ctl.last_shock == null, "no shock on a dead circuit")

	# 4) ohmmeter L-N with the kettle on, B16 still off: about the kettle resistance (230^2/2200)
	ctl.set_appliance(k1, "kettle")
	ctl.tick(0.1)
	dc.set_mode(DetailController.DetailMode.OHMMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/N")
	var expected: float = 230.0 * 230.0 / 2200.0
	assert_true(bool(dc.reading.get("ok", false)), "ohmmeter ok: " + str(dc.reading))
	assert_near(float(dc.reading["value"]), expected, expected * 0.05, "ohmmeter L-N = kettle: " + str(dc.reading))

	# 5) B16 on: voltmeter ~ 229 V, clamp on the whole cable ~ 0 A, on the L core ~ 9.4 A
	_set_din(ctl, B16, true)
	assert_true(_closed(ctl, RCD), "RCD stays on")
	dc.set_mode(DetailController.DetailMode.VOLTMETER)
	dc.probe(k1 + "/L")
	dc.probe(k1 + "/N")
	var u: float = float(dc.reading["value"])
	assert_true(u >= 215.0 and u <= 231.0, "voltmeter L-N 215..231 V: " + str(dc.reading))
	assert_true(float(Instruments.clamp_cable(ctl, feed)["value"]) < 0.05, "whole cable ~ 0 A")
	var core: float = absf(float(Instruments.clamp_core(ctl, l_core)["value"]))
	assert_true(core >= 9.2 and core <= 9.6, "L core ~ 9.4 A: %f" % core)

	# 6) neutral cut at the light with the circuit dead: Diagnostics names the missing neutral and the place
	_set_din(ctl, B10, false)
	var light: String = ids["light"]
	var n_end: String = ""
	for e: String in ctl.inst.ends_at(light):
		if e.contains(".N/") and ctl.inst.connections.has(e):
			n_end = e
	assert_true(n_end != "", "light N end found")
	ctl.open_detail(light)
	var ld: DetailController = DetailController.new(ctl, light)
	ld.click_connected_end(n_end)
	assert_true(ctl.last_shock == null, "no shock at the dead light")
	_set_din(ctl, B10, true)
	var text: String = " ".join(Diagnostics.explain(ctl, light))
	assert_true(text.contains("Nulový vodič") or text.contains("nulák"), "mentions neutral: " + text)
	assert_true(text.contains(CircuitBuilder.display_name(ctl.inst, light)), "names the light: " + text)
