extends TestCase
## Working on live terminals and conductor ends gives an electric shock.

const P: String = Installation.PANEL_ID + "/"


func _panel() -> EditorController:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.inst.insert_typical_panel()
	ctl.tick(0.1)
	return ctl


## A free jumper in the panel, selected by its end "a".
func _jumper(ctl: EditorController) -> DetailController:
	ctl.inst.add_jumper(Catalog.COLOR_L)
	ctl.tick(0.1)
	var d: DetailController = DetailController.new(ctl, Installation.PANEL_ID)
	var end: String = ""
	for e: String in ctl.inst.ends_at(Installation.PANEL_ID):
		if not ctl.inst.connections.has(e) and e.ends_with("/a"):
			end = e
	d.click_end(end)
	return d


func test_wiring_live_point_shocks() -> void:
	var ctl: EditorController = _panel()
	var d: DetailController = _jumper(ctl)
	d.click_point(P + "b16_1/out")
	assert_true(ctl.last_shock != null, "shock")
	assert_true(ctl.last_shock.severe, "severe")
	assert_true(ctl.events.any(func(e: SimEvent) -> bool: return e.type == SimEvent.Type.SHOCK), "logged")
	assert_true(ctl.inst.connections.values().has(P + "b16_1/out"), "wiring still done")
	ctl.clear_shock()
	assert_true(ctl.last_shock == null, "cleared")


func test_wiring_live_with_rcd_saved_message() -> void:
	var ctl: EditorController = _panel()
	var d: DetailController = _jumper(ctl)
	d.click_point(P + "b16_1/out")
	assert_true(ctl.message.contains("zachránil"), ctl.message)


func test_wiring_dead_circuit_no_shock() -> void:
	var ctl: EditorController = _panel()
	ctl.toggle_din("b16_1")
	ctl.tick(0.1)
	var d: DetailController = _jumper(ctl)
	d.click_point(P + "b16_1/out")
	assert_true(ctl.last_shock == null, "no shock on dead circuit")
	assert_true(ctl.inst.connections.values().has(P + "b16_1/out"), "wired")
	# the neighbouring B10 is still live
	var d2: DetailController = _jumper(ctl)
	d2.click_point(P + "b10_1/out")
	assert_true(ctl.last_shock != null, "B10 still live")


func test_disconnect_live_end_shocks() -> void:
	var ctl: EditorController = _panel()
	var d: DetailController = _jumper(ctl)
	d.click_point(P + "b16_1/out")
	ctl.clear_shock()
	if not ctl.device_state("fi1").get("closed", true):
		ctl.toggle_din("fi1")  # the shock tripped the RCD; switch it back on
	ctl.tick(0.1)
	var end: String = ""
	for e: String in ctl.inst.connections:
		if ctl.inst.connections[e] == P + "b16_1/out":
			end = e
	d.click_end(end)
	assert_true(ctl.last_shock != null, "disconnect shock")
	assert_true(not ctl.inst.connections.has(end), "disconnected")


func test_measuring_never_shocks() -> void:
	var ctl: EditorController = _panel()
	var live_pt: String = P + "b16_1/out"
	Instruments.tester(ctl, live_pt)
	Instruments.voltmeter(ctl, live_pt, P + "bar.N")
	assert_true(ctl.last_shock == null, "measuring is safe")
	assert_true(not ctl.events.any(func(e: SimEvent) -> bool: return e.type == SimEvent.Type.SHOCK), "no shock event")


func test_live_connect_logs_rcd_trip() -> void:
	var ctl: EditorController = _panel()
	var d: DetailController = _jumper(ctl)
	d.click_point(P + "b16_1/out")
	assert_true(ctl.events.any(func(e: SimEvent) -> bool: return e.type == SimEvent.Type.RCD_TRIP), "RCD trip logged")


func test_refused_connection_does_not_shock() -> void:
	var ctl: EditorController = _panel()
	var d: DetailController = _jumper(ctl)
	d.click_point("nonexistent/point")
	assert_true(ctl.last_shock == null, "refused: no shock")
	assert_true(not ctl.message.is_empty(), "refusal reason shown")
