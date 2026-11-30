extends TestCase
## Main breaker before the meter: the only way to make the supply terminals dead.


func _ctl() -> EditorController:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var ctl: EditorController = EditorController.new(inst)
	ctl.tick(0.1)
	return ctl


func test_supply_is_on_by_default() -> void:
	var ctl: EditorController = _ctl()
	assert_true(ctl.supply_on())
	var dc: DetailController = DetailController.new(ctl, Installation.PANEL_ID)
	assert_true(dc.live("panel/supply.L"))


func test_off_makes_supply_dead() -> void:
	var ctl: EditorController = _ctl()
	ctl.toggle_supply()
	ctl.tick(0.1)
	assert_true(not ctl.supply_on())
	var dc: DetailController = DetailController.new(ctl, Installation.PANEL_ID)
	assert_true(not dc.live("panel/supply.L"), "supply L is dead with the breaker off")
	ctl.toggle_supply()
	ctl.tick(0.1)
	assert_true(ctl.supply_on())
	assert_true(dc.live("panel/supply.L"))


func test_wiring_dead_supply_does_not_shock() -> void:
	var ctl: EditorController = _ctl()
	var dc: DetailController = DetailController.new(ctl, Installation.PANEL_ID)
	# free the supply L terminal: the typical panel jumper from supply.L to the main switch
	for key: String in ctl.inst.connections.keys():
		if ctl.inst.connections[key] == "panel/supply.L":
			ctl.inst.disconnect_wire(key)
	ctl.tick(0.1)
	ctl.toggle_supply()
	ctl.tick(0.1)
	var j: String = ctl.inst.add_jumper(Catalog.COLOR_L)
	dc.click_end(j + "/a")
	dc.click_point("panel/supply.L")
	assert_eq(ctl.inst.connections.get(j + "/a", ""), "panel/supply.L")
	assert_true(ctl.last_shock == null, "no shock from a dead supply")


func test_state_survives_rebuild_and_save() -> void:
	var ctl: EditorController = _ctl()
	ctl.toggle_supply()
	ctl.inst.add_jumper(Catalog.COLOR_L)  # model change -> circuit rebuild
	ctl.tick(0.1)
	assert_true(not ctl.supply_on(), "kept across a rebuild")
	var state: Dictionary = SaveFile.switching_state(ctl.sim.circuit)
	var fresh: Circuit = CircuitBuilder.build(ctl.inst)
	SaveFile.apply_switching(fresh, state)
	var sw: SwitchElement = fresh.get_element(CircuitBuilder.SUPPLY_FUSE) as SwitchElement
	assert_true(not sw.state[0], "kept in the save")
