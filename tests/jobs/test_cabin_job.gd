extends TestCase
## Chapter 2 job "Chata s vlastním rozvaděčem": everything in the cabin is fed from a sub-panel.


func _item(res: Dictionary, starts: String) -> Dictionary:
	for it: Dictionary in res["items"]:
		if str(it["text"]).begins_with(starts):
			return it
	return {}


func _failed(res: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for it: Dictionary in res["items"]:
		if not it["ok"]:
			out.append("%s — %s" % [it["text"], it["why"]])
	return out


func _cores(d: String) -> Dictionary:
	return {"L": d + "/L", "N": d + "/N", "PE": d + "/PE"}


## The cabin wired the right way, from the sub-panel (from_main: sockets straight from the main panel).
func _build(feed_pe: bool, from_main: bool) -> Dictionary:
	var g: GarageBuilder = GarageBuilder.new(FloorPlan.PLAN_CABIN)
	var sp: Dictionary = g.subpanel_fed(feed_pe)
	var s: String = sp["subpanel"]
	var inst: Installation = g.ctl.inst
	var b: AcceptanceBuilder = g.b
	var fi: String = inst.add_din("rcd", s)
	var b10: String = inst.add_din("breaker_b10", s)
	var b16: String = inst.add_din("breaker_b16", s)
	for link: Array in [[s + "/" + sp["main_switch"] + "/L_out", s + "/" + fi + "/L_in"], [s + "/bar.N", s + "/" + fi + "/N_out"],
			[s + "/" + fi + "/L_out", s + "/" + b10 + "/in"], [s + "/" + fi + "/L_out", s + "/" + b16 + "/in"]]:
		var j: String = inst.add_jumper(Catalog.COLOR_L, s)
		assert_eq(inst.connect_wire(j + "/a", link[0]), "")
		assert_eq(inst.connect_wire(j + "/b", link[1]), "")
	# N: feed onto the RCD input, the sub N bar behind the RCD
	for end: String in inst.connections.keys():
		if inst.connections[end] == s + "/bar.N" and end.ends_with("/b") and not end.begins_with("j"):
			inst.disconnect_wire(end)
			assert_eq(inst.connect_wire(end, s + "/" + fi + "/N_in"), "")
	# Pokoj: light with a switch on B10
	var light: String = b.place("light", Vector2(30.5, 2.0))
	var sw: String = b.place("switch_1", Vector2(28.0, 3.4))
	var c1: String = b.cable("cyky_3x1_5", s, sw)
	var c2: String = b.cable("cyky_3x1_5", sw, light)
	assert_true(b.wire_cores(s, c1, "a", {"L": s + "/" + b10 + "/out", "N": s + "/bar.N", "PE": s + "/bar.PE"}))
	var wn: String = b.add_wago(sw)
	var wpe: String = b.add_wago(sw)
	assert_true(b.wire_cores(sw, c1, "b", {"L": sw + "/L", "N": wn, "PE": wpe}))
	assert_true(b.wire_cores(sw, c2, "a", {"L": sw + "/1", "N": wn, "PE": wpe}))
	assert_true(b.wire_cores(light, c2, "b", _cores(light)))
	# sockets: two in Pokoj, two in Kuchyňka, one chain on B16 (or on the main panel's B16)
	var src: String = "panel" if from_main else s
	var out_point: String = "panel/b16_1/out" if from_main else s + "/" + b16 + "/out"
	var prev: String = src
	for pos: Vector2 in [Vector2(33.0, 1.0), Vector2(33.0, 3.0), Vector2(33.0, 5.0), Vector2(31.0, 7.0)]:
		var so: String = b.place("socket", pos)
		assert_true(so != "", "socket at %s: %s" % [pos, g.ctl.message])
		var route: Array[Vector2] = []
		if prev == "panel":
			route = GarageBuilder.GARDEN
		var c: String = b.cable("cyky_3x2_5", prev, so, route)
		if prev == src:
			assert_true(b.wire_cores(src, c, "a", {"L": out_point, "N": src + "/bar.N", "PE": src + "/bar.PE"}))
		else:
			assert_true(b.wire_cores(prev, c, "a", _cores(prev)))
		assert_true(b.wire_cores(so, c, "b", _cores(so)))
		prev = so
	return JobChecker.evaluate(g.done(), "cabin")


func test_cabin() -> void:
	var start: Dictionary = JobChecker.evaluate(JobCatalog.start("cabin"), "cabin")
	assert_true(not start["passed"])
	var res: Dictionary = _build(true, false)
	assert_true(res["passed"], "reference passes: %s" % [_failed(res)])
	var loose: Dictionary = _build(false, false)
	assert_true(not _item(loose, "Zásuvky a světla mají ochranný vodič")["ok"], "fault: the feed PE is loose: %s" % [_failed(loose)])
	var direct: Dictionary = _build(true, true)
	assert_true(not _item(direct, "Světla a zásuvky v místnostech")["ok"], "sockets from the main panel fail")
