extends TestCase
## Hardcore mode: nothing shows where the electricity is (only instruments tell) and any shock kills.
## In a job death restarts the job; in a free build it goes one step back.

const P: String = Installation.PANEL_ID + "/"


func _live_jumper(ctl: EditorController) -> DetailController:
	ctl.inst.insert_typical_panel()
	ctl.tick(0.1)
	ctl.inst.add_jumper(Catalog.COLOR_L)
	ctl.tick(0.1)
	var d: DetailController = DetailController.new(ctl, Installation.PANEL_ID)
	for e: String in ctl.inst.ends_at(Installation.PANEL_ID):
		if not ctl.inst.connections.has(e) and e.ends_with("/a"):
			d.click_end(e)
			break
	return d


func test_indicators_hidden() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	ctl.tick(0.1)
	var cid: String = ctl.inst.cables.keys()[0]
	assert_true(ctl.shown_cable_state(cid) != EditorController.CableState.DEAD, "normal: live cables show")
	ctl.hardcore = true
	assert_eq(ctl.shown_cable_state(cid), EditorController.CableState.DEAD, "hardcore: every cable looks the same")
	assert_true(ctl.show_live() == false)
	assert_true(bool(ids["ok"]))


func test_shock_kills_in_hardcore() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.hardcore = true
	var d: DetailController = _live_jumper(ctl)
	var before: int = ctl.inst.connections.size()
	d.click_point(P + "b16_1/out")
	assert_true(ctl.dead, "a touch on a live point kills")
	ctl.revive()
	assert_true(not ctl.dead)
	assert_eq(ctl.inst.connections.size(), before, "free build: one step back, before the touch")


func test_normal_mode_survives() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var d: DetailController = _live_jumper(ctl)
	d.click_point(P + "b16_1/out")
	assert_true(ctl.last_shock != null and not ctl.dead, "a shock hurts but does not kill")


func test_death_in_a_job_restarts_it() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.hardcore = true
	ctl.start_job("kitchen_sockets")
	var start_devices: int = ctl.inst.devices.size()
	ctl.inst.add_device("socket", Vector2(1.2, 0.0))
	ctl.dead = true
	ctl.revive()
	assert_eq(ctl.job_id, "kitchen_sockets", "still in the job")
	assert_eq(ctl.inst.devices.size(), start_devices, "the job starts again from its start installation")
