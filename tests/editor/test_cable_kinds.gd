extends TestCase
## CYKY-O 3x1,5 (no PE core) and single CY conductors; a staircase light wired from one box.


func test_new_cable_kinds() -> void:
	var o: Dictionary = Catalog.cable("cyky_o_3x1_5")
	assert_eq(o["core_names"], ["L1", "L2", "L3"] as Array[String])
	assert_eq((o["cores"] as Array).size(), 3)
	assert_true(not (o["cores"] as Array).has(Catalog.COLOR_PE), "CYKY-O has no green-yellow core")
	for t: String in ["cy_1_5_brown", "cy_1_5_black", "cy_1_5_grey", "cy_1_5_blue", "cy_1_5_pe"]:
		var c: Dictionary = Catalog.cable(t)
		assert_eq((c["cores"] as Array).size(), 1, t)
		assert_eq((c["core_names"] as Array).size(), 1, t)
		assert_near(float(c["section"]), 1.5, 1e-9, t)
	assert_eq(Catalog.cable("cyky_3x1_5")["core_names"], ["PE", "L", "N"] as Array[String], "old cables unchanged")


## Box K fed from B10; to each switch_6 one CYKY-O 3x1,5 (L1 = phase / switched phase,
## L2 / L3 = travellers joined in the box); the light from the box with 3x1,5.
func test_staircase_from_one_box_with_cyky_o() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.insert_typical_panel()
	b.main_switch(false)
	var box: String = b.place("junction_box", Vector2(5.5, 1.0))
	var light: String = b.place("light", Vector2(4.8, 2.0))
	var sa: String = b.place("switch_6", Vector2(4.0, 4.4))
	var sb: String = b.place("switch_6", Vector2(5.5, 2.5))
	var wl: String = b.add_wago(box)
	var wn: String = b.add_wago(box)
	var wpe: String = b.add_wago(box)
	var t1: String = b.add_wago(box)
	var t2: String = b.add_wago(box)
	var sw: String = b.add_wago(box)
	var feed: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, box)
	var ca: String = b.cable("cyky_o_3x1_5", box, sa)
	var cb: String = b.cable("cyky_o_3x1_5", box, sb)
	var cl: String = b.cable("cyky_3x1_5", box, light)
	var p: String = Installation.PANEL_ID
	assert_true(b.wire_cores(p, feed, "a", {"L": p + "/b10_1/out", "N": p + "/bar.N", "PE": p + "/bar.PE"}))
	assert_true(b.wire_cores(box, feed, "b", {"L": wl, "N": wn, "PE": wpe}))
	assert_true(b.wire_cores(box, ca, "a", {"L1": wl, "L2": t1, "L3": t2}))
	assert_true(b.wire_cores(sa, ca, "b", {"L1": sa + "/C", "L2": sa + "/1", "L3": sa + "/2"}))
	assert_true(b.wire_cores(box, cb, "a", {"L1": sw, "L2": t1, "L3": t2}))
	assert_true(b.wire_cores(sb, cb, "b", {"L1": sb + "/C", "L2": sb + "/1", "L3": sb + "/2"}))
	assert_true(b.wire_cores(box, cl, "a", {"L": sw, "N": wn, "PE": wpe}))
	assert_true(b.wire_cores(light, cl, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"}))
	b.main_switch(true)
	ctl.tick(0.1)
	var lit0: bool = bool(ctl.device_state(light)["lit"])
	ctl.toggle_switch(sa, 0)
	ctl.tick(0.1)
	assert_true(bool(ctl.device_state(light)["lit"]) != lit0, "switch A flips the light")
	ctl.toggle_switch(sb, 0)
	ctl.tick(0.1)
	assert_eq(bool(ctl.device_state(light)["lit"]), lit0, "switch B flips it back")
	var r: Dictionary = JobChecker.evaluate(ctl.inst, "staircase")
	assert_true(bool(r["passed"]), str(r["items"]))


func test_single_conductor_carries_current() -> void:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.insert_typical_panel()
	b.main_switch(false)
	var s: String = b.place("socket", Vector2(1.0, 0.0))
	var p: String = Installation.PANEL_ID
	var cl: String = b.cable("cy_1_5_brown", p, s)
	var cn: String = b.cable("cy_1_5_blue", p, s)
	var cpe: String = b.cable("cy_1_5_pe", p, s)
	assert_true(b.wire_cores(p, cl, "a", {"L": p + "/b10_1/out"}) and b.wire_cores(s, cl, "b", {"L": s + "/L"}))
	assert_true(b.wire_cores(p, cn, "a", {"N": p + "/bar.N"}) and b.wire_cores(s, cn, "b", {"N": s + "/N"}))
	assert_true(b.wire_cores(p, cpe, "a", {"PE": p + "/bar.PE"}) and b.wire_cores(s, cpe, "b", {"PE": s + "/PE"}))
	b.main_switch(true)
	ctl.set_appliance(s, "kettle")
	ctl.tick(0.1)
	assert_true(float(ctl.device_state(s)["current"]) > 5.0, "kettle runs on three single conductors")
