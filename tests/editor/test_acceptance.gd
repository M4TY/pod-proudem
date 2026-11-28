extends TestCase
## Acceptance walk-through: the game played only through EditorController / DetailController.

const B16: String = "b16_1"
const RCD: String = "fi1"


func _new_ctl() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	return [ctl, b]


func _installed() -> Array:
	var setup: Array = _new_ctl()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = (setup[1] as AcceptanceBuilder).build_all()
	ctl.tick(0.1)
	return [ctl, ids]


func _has_event(ctl: EditorController, type: SimEvent.Type, element: String) -> SimEvent:
	for e: SimEvent in ctl.events:
		if e.type == type and e.element_id == element:
			return e
	return null


func _sw_state(ctl: EditorController, id: String) -> bool:
	return (ctl.sim.circuit.get_element(id) as SwitchElement).state[0]


func _lit(ctl: EditorController, light: String) -> bool:
	ctl.tick(0.1)
	return ctl.device_state(light)["lit"]


func test_acceptance_installation_is_built() -> void:
	var setup: Array = _installed()
	var ids: Dictionary = setup[1]
	assert_true(ids["ok"], "every placing / cable / wiring step succeeded: " + (setup[0] as EditorController).message)
	assert_eq((setup[0] as EditorController).inst.devices.size(), 9)  # panel, box, light, 3 switches, 3 sockets


func test_acceptance_three_way_light() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var light: String = ids["light"]
	var sw: Array[String] = [ids["s1"], ids["s7"], ids["s2"]]
	var base: bool = _lit(ctl, light)  # all switches in their initial position
	var lit_count: int = 0
	for combo: int in 8:
		for i: int in 3:
			var want: bool = (combo >> i) & 1 == 1
			if _sw_state(ctl, sw[i]) != want:
				if i == 0:
					ctl.set_tool(EditorTool.Tool.HAND)  # first switch is flipped by clicking it on the plan
					ctl.click(ctl.inst.devices[sw[0]].position)
				else:
					ctl.toggle_switch(sw[i], 0)
		var parity: bool = (combo & 1) != 0 != (((combo >> 1) & 1) != 0) != (((combo >> 2) & 1) != 0)
		var lit: bool = _lit(ctl, light)
		assert_eq(lit, base != parity, "combo %d" % combo)
		if lit:
			lit_count += 1
			assert_true(ctl.device_state(light)["voltage"] > 200.0, "lit light has mains voltage")
	assert_eq(lit_count, 4, "light is on in exactly half of the 8 combinations")


func test_acceptance_kitchen_holds_then_thermal_trip() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	ctl.set_appliance(ids["k1"], "kettle")
	ctl.set_appliance(ids["k2"], "heater")
	ctl.speed = 100.0
	for i: int in 360:  # 360 x 0.1 s x 100 = 3600 s
		ctl.tick(0.1)
	assert_true(ctl.sim.time >= 3600.0, "simulated an hour")
	assert_true(ctl.device_state(B16)["closed"], "B16 holds kettle + heater for an hour")
	assert_true(ctl.device_state(RCD)["closed"])
	assert_eq(_has_event(ctl, SimEvent.Type.BREAKER_THERMAL_TRIP, B16), null)
	assert_near(ctl.device_state(ids["k1"])["current"], 2200.0 / 230.0, 0.5, "kettle runs")

	# plug in the washer: the thermal element trips at the time the current predicts
	ctl.set_appliance(ids["k3"], "washer")
	ctl.speed = 1.0
	ctl.tick(0.0)
	var t_on: float = ctl.sim.time
	var state: Dictionary = ctl.device_state(B16)
	var k: float = float(state["current"]) / 16.0
	var left: float = SimConstants.BREAKER_THERMAL_H * (1.0 - float(state["heat"]))
	var expected: float = left / (k * k - SimConstants.BREAKER_THERMAL_K0 * SimConstants.BREAKER_THERMAL_K0)
	assert_true(k > 1.5, "three appliances draw far over 16 A")
	ctl.speed = 100.0
	var trip: SimEvent = null
	for i: int in 2000:
		ctl.tick(0.1)
		trip = _has_event(ctl, SimEvent.Type.BREAKER_THERMAL_TRIP, B16)
		if trip != null:
			break
	assert_true(trip != null, "B16 tripped thermally")
	if trip != null:
		assert_near(trip.time - t_on, expected, 1.0, "trip time from the measured current")
	assert_true(not ctl.device_state(B16)["closed"])
	ctl.toggle_din(B16)  # player recloses once the load is gone
	ctl.set_appliance(ids["k3"], "")
	ctl.tick(0.1)
	assert_true(ctl.device_state(B16)["closed"])


func test_acceptance_faulty_washer_trips_rcd() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	ctl.set_appliance(ids["k3"], "washer_faulty")
	ctl.tick(0.1)
	ctl.tick(0.1)
	assert_true(_has_event(ctl, SimEvent.Type.RCD_TRIP, RCD) != null, "RCD tripped on the leakage")
	assert_true(not ctl.device_state(RCD)["closed"])
	assert_eq(_has_event(ctl, SimEvent.Type.BREAKER_MAGNETIC_TRIP, B16), null)


func test_acceptance_short_circuit_trips_magnetically() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)  # switch off before wiring
	var z: String = b.place("socket", Vector2(0.5, 0.0))
	var c: String = b.cable("cyky_3x2_5", Installation.PANEL_ID, z)
	assert_true(z != "" and c != "")
	var p: String = Installation.PANEL_ID
	assert_true(b.wire_cores(p, c, "a", {"L": p + "/b16_1/out", "N": p + "/bar.N", "PE": p + "/bar.PE"}))
	assert_true(b.wire(z, c + ".L/b", z + "/L"))
	assert_true(b.wire(z, c + ".N/b", z + "/L"), "L and N cores both on terminal L: a short")
	b.main_switch(true)
	ctl.tick(0.1)
	ctl.tick(0.1)
	var ev: SimEvent = _has_event(ctl, SimEvent.Type.BREAKER_MAGNETIC_TRIP, B16)
	assert_true(ev != null, "B16 tripped magnetically")
	if ev != null:
		assert_true(ev.value >= 5.0 * 16.0, "short-circuit current")
	assert_true(not ctl.device_state(B16)["closed"])


func test_acceptance_touching_live_socket_shocks_and_trips_rcd() -> void:
	var setup: Array = _installed()
	var ctl: EditorController = setup[0]
	var ids: Dictionary = setup[1]
	var shock: SimEvent = ctl.sim.touch(ids["k3"] + "/L")
	assert_true(shock != null, "touching the live socket terminal shocks")
	if shock != null:
		assert_eq(shock.type, SimEvent.Type.SHOCK)
		assert_true(shock.severe, "230 mA through the body is severe")
	ctl.tick(0.1)
	assert_true(_has_event(ctl, SimEvent.Type.RCD_TRIP, RCD) != null, "the RCD cut the shock")
	ctl.toggle_din(RCD)  # reclose
	ctl.tick(0.1)
	assert_true(ctl.device_state(RCD)["closed"], "RCD reclosed")
	assert_near(ctl.device_state(ids["k3"])["voltage"], 230.0, 15.0, "socket is live again before B16 is opened")
	ctl.toggle_din(B16)  # B16 off
	ctl.tick(0.1)
	assert_true(not ctl.device_state(B16)["closed"])
	assert_eq(ctl.sim.touch(ids["k3"] + "/L"), null, "dead circuit: no shock")
