extends TestCase
## Push-buttons on a staircase timer and on an impulse relay, wired in the panel like an electrician
## would: the relay contact feeds the hallway light, the buttons switch L to the coil.

const P: String = "panel"


func _jumper(inst: Installation, a: String, b: String) -> void:
	var j: String = inst.add_jumper(Catalog.COLOR_L)
	assert_eq(inst.connect_wire(j + "/a", a), "")
	assert_eq(inst.connect_wire(j + "/b", b), "")


## Light on the relay output, two buttons switching L to the coil. Returns [ctl, light, b1, b2].
func _rig(relay_type: String) -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.insert_typical_panel()
	b.main_switch(false)
	var inst: Installation = ctl.inst
	var r: String = inst.add_din(relay_type)
	assert_true(r != "", "relay added")
	var timer: bool = relay_type == "stair_timer"
	var coil: String = P + "/" + r + ("/3" if timer else "/A1_in")
	var ref: String = P + "/" + r + ("/N_in" if timer else "/A2")
	_jumper(inst, P + "/b10_1/out", P + "/" + r + "/L_in")
	_jumper(inst, P + "/bar.N", ref)
	var light: String = b.place("light", Vector2(4.8, 2.0))
	var cl: String = b.cable("cyky_3x1_5", P, light)
	assert_true(b.wire_cores(P, cl, "a", {"L": P + "/" + r + "/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	assert_true(b.wire_cores(light, cl, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"}))
	var buttons: Array[String] = []
	for pos: Vector2 in [Vector2(5.5, 1.0), Vector2(4.0, 4.5)]:
		var bt: String = b.place("button", pos)
		assert_true(bt != "", "button placed: %s" % ctl.message)
		var c: String = b.cable("cyky_3x1_5", P, bt)
		var feed: String = P + "/b10_1/out" if buttons.is_empty() else P + "/" + r + "/L_in"
		assert_true(b.wire_cores(P, c, "a", {"L": feed, "N": coil}))
		assert_true(b.wire_cores(bt, c, "b", {"L": bt + "/L", "N": bt + "/1"}))
		buttons.append(bt)
	b.main_switch(true)
	ctl.tick(0.1)
	return [ctl, light, buttons[0], buttons[1]]


func _lit(ctl: EditorController, light: String) -> bool:
	ctl.tick(0.0)
	return bool(ctl.device_state(light).get("lit", false))


func test_staircase_timer() -> void:
	var a: Array = _rig("stair_timer")
	var ctl: EditorController = a[0]
	assert_true(not _lit(ctl, a[1]), "dark at start")
	ctl.use_device(a[2])
	assert_true(_lit(ctl, a[1]), "first button lights it")
	ctl.tick(Relay.STAIR_TIME + 5.0)
	assert_true(not _lit(ctl, a[1]), "goes dark by itself")
	ctl.use_device(a[3])
	assert_true(_lit(ctl, a[1]), "second button lights it too")
	assert_eq(CircuitBuilder.display_name(ctl.inst, a[2]), "Tlačítko 1")


func test_impulse_relay() -> void:
	var a: Array = _rig("impulse_relay")
	var ctl: EditorController = a[0]
	ctl.use_device(a[2])
	assert_true(_lit(ctl, a[1]), "on")
	ctl.tick(Relay.STAIR_TIME + 5.0)
	assert_true(_lit(ctl, a[1]), "stays on")
	ctl.use_device(a[3])
	assert_true(not _lit(ctl, a[1]), "the other button switches it off")


func test_relay_lever_and_state() -> void:
	var a: Array = _rig("impulse_relay")
	var ctl: EditorController = a[0]
	var r: String = ""
	for dn: Dictionary in (ctl.inst.devices[P] as PlacedDevice).din:
		if dn["type"] == "impulse_relay":
			r = dn["id"]
	assert_true(not bool(ctl.device_state(r).get("closed", true)))
	ctl.toggle_din(r)
	assert_true(bool(ctl.device_state(r).get("closed", false)), "the lever switches the relay by hand")
	assert_true(_lit(ctl, a[1]))
