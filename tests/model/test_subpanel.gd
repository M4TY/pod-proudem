extends TestCase
## A sub-panel (podružná rozvodnice): its own DIN rail, N and PE bars and jumpers, fed by a cable
## from a breaker in the main panel.

const P: String = "panel"


func _wire(inst: Installation, end: String, point: String) -> void:
	assert_eq(inst.connect_wire(end, point), "", "%s -> %s" % [end, point])


## Main panel B32 → 3×6 → sub-panel (main switch, B16) → 3×2,5 → socket with a kettle.
## Returns [ctl, sub-panel id, socket id, sub B16 id].
func _rig() -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var inst: Installation = ctl.inst
	inst.insert_typical_panel()
	var b32: String = inst.add_din("breaker_b32")
	var j0: String = inst.add_jumper(Catalog.COLOR_L)
	_wire(inst, j0 + "/a", P + "/b16_1/in")
	_wire(inst, j0 + "/b", P + "/" + b32 + "/in")
	var sp: String = inst.add_device("subpanel", Vector2(0.0, 2.5))
	assert_true(sp != "", "sub-panel placed")
	var hv: String = inst.add_din("main_switch", sp)
	var b16: String = inst.add_din("breaker_b16", sp)
	assert_eq(inst.din_owner(b16), sp)
	assert_eq(inst.din_owner("b10_1"), P)
	var j: String = inst.add_jumper(Catalog.COLOR_L, sp)
	assert_true(inst.ends_at(sp).has(j + "/a"), "the jumper lies in the sub-panel")
	assert_true(not inst.ends_at(P).has(j + "/a"), "not in the main panel")
	_wire(inst, j + "/a", sp + "/" + hv + "/L_out")
	_wire(inst, j + "/b", sp + "/" + b16 + "/in")
	var feed: String = inst.add_cable("cyky_3x6", P, sp, PackedVector2Array())
	_wire(inst, feed + ".L/a", P + "/" + b32 + "/out")
	_wire(inst, feed + ".N/a", P + "/bar.N")
	_wire(inst, feed + ".PE/a", P + "/bar.PE")
	_wire(inst, feed + ".L/b", sp + "/" + hv + "/L_in")
	_wire(inst, feed + ".N/b", sp + "/bar.N")
	_wire(inst, feed + ".PE/b", sp + "/bar.PE")
	var s: String = inst.add_device("socket", Vector2(2.2, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", sp, s, PackedVector2Array())
	_wire(inst, c + ".L/a", sp + "/" + b16 + "/out")
	_wire(inst, c + ".N/a", sp + "/bar.N")
	_wire(inst, c + ".PE/a", sp + "/bar.PE")
	for core: String in ["L", "N", "PE"]:
		_wire(inst, c + "." + core + "/b", s + "/" + core)
	inst.set_appliance(s, "kettle")
	ctl.tick(0.1)
	return [ctl, sp, s, b16]


func test_socket_behind_subpanel_runs() -> void:
	var a: Array = _rig()
	var ctl: EditorController = a[0]
	assert_near(float(ctl.device_state(a[2])["current"]), 9.5, 0.7)
	ctl.toggle_din(a[3])
	ctl.tick(0.1)
	assert_near(float(ctl.device_state(a[2])["current"]), 0.0, 1e-3, "the sub-panel breaker switches it off")
	assert_eq(ctl.inst.all_din().size(), 7, "4 typical + B32 in the main panel, 2 in the sub-panel")


func test_save_round_trip() -> void:
	var a: Array = _rig()
	var inst: Installation = (a[0] as EditorController).inst
	var res: Dictionary = InstallationIO.from_dict(InstallationIO.to_dict(inst))
	assert_true(res["ok"])
	var back: Installation = res["inst"]
	assert_eq(back.din_owner(a[3]), a[1])
	assert_eq(InstallationIO.to_dict(back), InstallationIO.to_dict(inst))
	var ctl2: EditorController = EditorController.new(back)
	ctl2.tick(0.1)
	assert_near(float(ctl2.device_state(a[2])["current"]), 9.5, 0.7, "still runs after load")


func test_diagnostics_and_loop_through_subpanel() -> void:
	var a: Array = _rig()
	var ctl: EditorController = a[0]
	var feeders: Array[String] = Diagnostics.breakers_of(ctl, a[2])
	assert_true(feeders.has(a[3]), "the sub-panel B16 feeds the socket: %s" % [feeders])
	assert_true(CircuitBuilder.display_name(ctl.inst, a[3]).contains("Podružná rozvodnice"), CircuitBuilder.display_name(ctl.inst, a[3]))
	ctl.sync()
	assert_eq(Diagnostics.conductor_of(ctl, a[2] + "/PE"), "pe")
	assert_eq(Diagnostics.conductor_of(ctl, a[2] + "/N"), "n")
	var loop: Dictionary = Revision.loop_impedance(ctl, a[2] + "/L", a[2] + "/PE")
	assert_true(bool(loop.get("pass", false)), "loop through both panels passes: %s" % [loop])
