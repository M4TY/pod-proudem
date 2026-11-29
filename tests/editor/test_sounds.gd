extends TestCase
## The controller queues sound names; the editor screen plays and drains them.


func _ctl() -> EditorController:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var ctl: EditorController = EditorController.new(inst)
	ctl.tick(0.1)
	ctl.sounds.clear()
	return ctl


func _first_breaker(ctl: EditorController) -> String:
	for dn: Dictionary in (ctl.inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
		if str(Catalog.din(dn["type"]).get("kind", "")) == "breaker":
			return str(dn["id"])
	return ""


func test_lever_queues_switch_sound() -> void:
	var ctl: EditorController = _ctl()
	ctl.toggle_din(_first_breaker(ctl))
	assert_eq(ctl.sounds, ["switch"] as Array[String])


func test_trip_and_shock_events_queue_sounds() -> void:
	var ctl: EditorController = _ctl()
	var trip: SimEvent = SimEvent.new()
	trip.type = SimEvent.Type.BREAKER_MAGNETIC_TRIP
	var shock: SimEvent = SimEvent.new()
	shock.type = SimEvent.Type.SHOCK
	ctl.record_events([trip, shock] as Array[SimEvent])
	assert_true(ctl.sounds.has("trip"))
	assert_true(ctl.sounds.has("shock"))


func test_rcd_test_button_queues_trip() -> void:
	var ctl: EditorController = _ctl()
	var dc: DetailController = DetailController.new(ctl, Installation.PANEL_ID)
	var rcd: String = ""
	for dn: Dictionary in (ctl.inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
		if str(Catalog.din(dn["type"]).get("kind", "")) == "rcd":
			rcd = str(dn["id"])
	dc.press_test(rcd)
	assert_eq(ctl.sounds, ["trip"] as Array[String], "the test trips with a clack, not a lever click")


func test_queue_is_capped() -> void:
	var ctl: EditorController = _ctl()
	for i: int in 100:
		ctl.sound("switch")
	assert_eq(ctl.sounds.size(), EditorController.SOUND_QUEUE_MAX)
