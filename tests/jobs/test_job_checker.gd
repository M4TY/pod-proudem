extends TestCase
## JobChecker: checklist, safety gate and stars, on reference builds made through AcceptanceBuilder.

const P: String = Installation.PANEL_ID + "/"


func _item(r: Dictionary, needle: String) -> Dictionary:
	for it: Dictionary in r["items"]:
		if String(it["text"]).contains(needle):
			return it
	return {}


func _failed(r: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for it: Dictionary in r["items"]:
		if not it["ok"]:
			out.append("%s (%s)" % [it["text"], it["why"]])
	return out


## Replaces DIN breaker `old_id` by a new breaker of `type_id`; its in/out wires move over. Returns the new id.
func _swap_breaker(inst: Installation, old_id: String, type_id: String) -> String:
	var new_id: String = inst.add_din(type_id)
	for end: String in inst.connections.keys():
		var point: String = str(inst.connections[end])
		if point == P + old_id + "/in" or point == P + old_id + "/out":
			inst.disconnect_wire(end)
			inst.connect_wire(end, P + new_id + "/" + point.get_slice("/", 2))
	inst.remove_din(old_id)
	return new_id


func _hall_light() -> Installation:
	var ctl: EditorController = EditorController.new(JobCatalog.start("hall_light"))
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	var box: String = b.place("junction_box", Vector2(5.5, 1.0))
	var light: String = b.place("light", Vector2(4.8, 2.0))
	var sw: String = b.place("switch_1", Vector2(4.0, 4.4))
	var wl: String = b.add_wago(box)
	var wn: String = b.add_wago(box)
	var wpe: String = b.add_wago(box)
	var wsw: String = b.add_wago(box)
	var c_feed: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, box)
	var c_sw: String = b.cable("cyky_3x1_5", box, sw)
	var c_lt: String = b.cable("cyky_3x1_5", box, light)
	var ok: bool = b.wire_cores(Installation.PANEL_ID, c_feed, "a", {"L": P + "b10_1/out", "N": P + "bar.N", "PE": P + "bar.PE"}) \
			and b.wire_cores(box, c_feed, "b", {"L": wl, "N": wn, "PE": wpe}) \
			and b.wire_cores(box, c_sw, "a", {"L": wl, "N": wsw}) \
			and b.wire_cores(sw, c_sw, "b", {"L": sw + "/L", "N": sw + "/1"}) \
			and b.wire_cores(box, c_lt, "a", {"L": wsw, "N": wn, "PE": wpe}) \
			and b.wire_cores(light, c_lt, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"})
	b.main_switch(true)
	assert_true(ok, "reference hall light built")
	return ctl.inst


func _kitchen() -> Installation:
	var ctl: EditorController = EditorController.new(JobCatalog.start("kitchen_sockets"))
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	assert_true(bool(b.build_kitchen()["ok"]), "reference kitchen built")
	b.main_switch(true)
	return ctl.inst


func _hallway() -> Installation:
	var ctl: EditorController = EditorController.new(JobCatalog.start("staircase"))
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	assert_true(bool(b.build_hallway()["ok"]), "reference hallway built")
	b.main_switch(true)
	return ctl.inst


func test_stars_for() -> void:
	assert_eq(JobChecker.stars_for(900.0, 1000.0), 3)
	assert_eq(JobChecker.stars_for(1000.0, 1000.0), 3)
	assert_eq(JobChecker.stars_for(1200.0, 1000.0), 2)
	assert_eq(JobChecker.stars_for(1250.0, 1000.0), 2)
	assert_eq(JobChecker.stars_for(2000.0, 1000.0), 1)


func test_empty_build_fails_every_job_without_crash() -> void:
	for id: String in JobCatalog.ids():
		var r: Dictionary = JobChecker.evaluate(Installation.new_default(), id)
		assert_true(not r["passed"], id)
		assert_eq(r["stars"], 0, id)
		assert_true(not (r["items"] as Array).is_empty(), id + ": has items")
		for it: Dictionary in r["items"]:
			if not it["ok"]:
				assert_true(not String(it["why"]).is_empty(), "%s: failed item explains why" % id)
	var unknown: Dictionary = JobChecker.evaluate(Installation.new_default(), "nope")
	assert_true(not unknown["passed"] and unknown["stars"] == 0, "unknown job id")


func test_reference_hall_light_passes() -> void:
	var r: Dictionary = JobChecker.evaluate(_hall_light(), "hall_light")
	assert_true(r["passed"], str(_failed(r)))
	assert_true(r["safe"], "safe")
	assert_eq(r["stars"], 3, "within budget: cost %s of %s" % [r["cost"], r["budget"]])
	assert_near(float(r["earned"]), float(JobCatalog.job("hall_light")["reward"]), 0.5, "3 stars earn the full reward")


func test_light_without_switch_fails_switched_item() -> void:
	var ctl: EditorController = EditorController.new(JobCatalog.start("hall_light"))
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	var light: String = b.place("light", Vector2(4.8, 2.0))
	var c: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, light)
	b.wire_cores(Installation.PANEL_ID, c, "a", {"L": P + "b10_1/out", "N": P + "bar.N", "PE": P + "bar.PE"})
	b.wire_cores(light, c, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"})
	b.main_switch(true)
	var r: Dictionary = JobChecker.evaluate(ctl.inst, "hall_light")
	assert_true(not r["passed"], "a light that cannot be switched is not a finished job")
	assert_true(r["safe"], "but it is safe")
	assert_true(not _failed(r).is_empty() and not String(_item(r, "Chodb")["why"]).is_empty(), "explains")


func test_reference_kitchen_passes() -> void:
	var r: Dictionary = JobChecker.evaluate(_kitchen(), "kitchen_sockets")
	assert_true(r["passed"], str(_failed(r)))
	assert_eq(r["stars"], 3, "within budget: cost %s of %s" % [r["cost"], r["budget"]])


func test_reference_staircase_passes() -> void:
	var r: Dictionary = JobChecker.evaluate(_hallway(), "staircase")
	assert_true(r["passed"], str(_failed(r)))
	assert_eq(r["stars"], 3, "within budget: cost %s of %s" % [r["cost"], r["budget"]])


func test_single_switch_is_not_a_staircase() -> void:
	var r: Dictionary = JobChecker.evaluate(_hall_light(), "staircase")
	assert_true(not r["passed"], "one switch does not do two places")
	assert_true(r["safe"], "safe")


func test_fix_tripping_fault_then_fixed() -> void:
	var inst: Installation = JobCatalog.start("fix_tripping")
	var r: Dictionary = JobChecker.evaluate(inst, "fix_tripping")
	assert_true(not r["passed"], "start state is broken")
	assert_true(not _item(r, "onvic").is_empty() and not _item(r, "onvic")["ok"], "kettle item fails: " + str(_failed(r)))
	# Fix: the kitchen is fed by a B16 instead of the B6.
	_swap_breaker(inst, "b6_1", "breaker_b16")
	var fixed: Dictionary = JobChecker.evaluate(inst, "fix_tripping")
	assert_true(fixed["passed"], str(_failed(fixed)))
	assert_true(fixed["stars"] >= 1, "stars")


func test_fix_pe_fault_then_fixed() -> void:
	var inst: Installation = JobCatalog.start("fix_pe")
	var r: Dictionary = JobChecker.evaluate(inst, "fix_pe")
	assert_true(not r["passed"], "start state is broken")
	assert_true(not r["safe"], "the missing PE is a safety failure")
	assert_true(not _item(r, "ochranný vodič")["ok"], "pe item fails: " + str(_failed(r)))
	# Fix: reconnect the PE core of the socket where it is loose.
	var fixed_one: bool = false
	for cid: String in inst.cables:
		var end: String = cid + ".PE/b"
		var to: String = (inst.cables[cid] as Cable).to_device
		if inst.wires.has(cid + ".PE") and not inst.connections.has(end) and to != Installation.PANEL_ID:
			inst.connect_wire(end, to + "/PE")
			fixed_one = true
	assert_true(fixed_one, "found the loose PE core")
	var fixed: Dictionary = JobChecker.evaluate(inst, "fix_pe")
	assert_true(fixed["passed"], str(_failed(fixed)))
	assert_true(fixed["safe"], "safe again")


func test_missing_pe_is_unsafe() -> void:
	var r: Dictionary = JobChecker.evaluate(JobCatalog.start("fix_pe"), "kitchen_sockets")
	assert_true(not r["safe"], "unsafe")
	assert_true(not r["passed"], "not passed")
	assert_eq(r["stars"], 0, "no stars")
	var named: bool = false
	for it: Dictionary in r["items"]:
		if not it["ok"] and it["safety"] and String(it["why"]).contains("Zásuvka 2"):
			named = true
	assert_true(named, "the why names the socket: " + str(_failed(r)))


func test_thin_cable_on_big_breaker_is_unsafe() -> void:
	var ctl: EditorController = EditorController.new(JobCatalog.start("kitchen_sockets"))
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	var s: String = b.place("socket", Vector2(3.2, 0.0))
	var c: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, s, AcceptanceBuilder.KITCHEN_FEED_PATH)
	b.wire_cores(Installation.PANEL_ID, c, "a", {"L": P + "b16_1/out", "N": P + "bar.N", "PE": P + "bar.PE"})
	b.wire_cores(s, c, "b", {"L": s + "/L", "N": s + "/N", "PE": s + "/PE"})
	_swap_breaker(ctl.inst, "b16_1", "breaker_b25")
	b.main_switch(true)
	var r: Dictionary = JobChecker.evaluate(ctl.inst, "kitchen_sockets")
	assert_true(not r["safe"], "1.5 mm2 on B25 is unsafe")
	assert_true(not r["passed"], "not passed")
	assert_eq(r["stars"], 0)


func test_evaluate_has_no_side_effects() -> void:
	var ctl: EditorController = EditorController.new(_hall_light())
	ctl.tick(0.5)
	var before_model: String = JSON.stringify(InstallationIO.to_dict(ctl.inst))
	var before_sw: String = JSON.stringify(SaveFile.switching_state(ctl.sim.circuit))
	var before_kwh: float = ctl.meter_kwh
	var before_events: int = ctl.events.size()
	var before_rev: int = ctl.inst.revision
	JobChecker.evaluate(ctl.inst, "hall_light")
	JobChecker.evaluate(ctl.inst, "fix_tripping")
	assert_eq(JSON.stringify(InstallationIO.to_dict(ctl.inst)), before_model, "model")
	assert_eq(JSON.stringify(SaveFile.switching_state(ctl.sim.circuit)), before_sw, "switching state")
	assert_eq(ctl.meter_kwh, before_kwh, "meter")
	assert_eq(ctl.events.size(), before_events, "events")
	assert_eq(ctl.inst.revision, before_rev, "revision")


## Disconnects the N core arriving at the second kitchen socket (it and the one behind it go dead).
func _kill_neutral(inst: Installation) -> void:
	for cid: String in inst.cables:
		var c: Cable = inst.cables[cid]
		var end: String = cid + ".N/b"
		if inst.devices[c.from_device].type_id == "socket" and inst.connections.has(end):
			inst.disconnect_wire(end)
			return
	assert_true(false, "found a socket-to-socket cable")


func test_dead_sockets_do_not_count() -> void:
	var inst: Installation = _kitchen()
	_kill_neutral(inst)
	var r: Dictionary = JobChecker.evaluate(inst, "kitchen_sockets")
	assert_true(not r["passed"], "sockets without N are not working sockets")
	assert_true(not _item(r, "pod napětím")["ok"], str(_failed(r)))


func test_kettle_in_dead_socket_fails() -> void:
	var inst: Installation = JobCatalog.start("fix_tripping")
	_swap_breaker(inst, "b6_1", "breaker_b16")
	_kill_neutral(inst)
	var r: Dictionary = JobChecker.evaluate(inst, "fix_tripping")
	assert_true(not r["passed"], "dead socket: kettle cannot run")
	assert_true(String(_item(r, "onvic")["why"]).contains("nemá napětí"), str(_failed(r)))


func test_parallel_switches_are_not_a_staircase() -> void:
	var ctl: EditorController = EditorController.new(JobCatalog.start("staircase"))
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	var box: String = b.place("junction_box", Vector2(5.5, 1.0))
	var light: String = b.place("light", Vector2(4.8, 2.0))
	var s1: String = b.place("switch_1", Vector2(4.0, 4.4))
	var s2: String = b.place("switch_1", Vector2(5.5, 2.5))
	var wl: String = b.add_wago(box)
	var wn: String = b.add_wago(box)
	var wpe: String = b.add_wago(box)
	var wsw: String = b.add_wago(box)
	var c_feed: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, box)
	var c1: String = b.cable("cyky_3x1_5", box, s1)
	var c2: String = b.cable("cyky_3x1_5", box, s2)
	var c_lt: String = b.cable("cyky_3x1_5", box, light)
	var ok: bool = b.wire_cores(Installation.PANEL_ID, c_feed, "a", {"L": P + "b10_1/out", "N": P + "bar.N", "PE": P + "bar.PE"}) \
			and b.wire_cores(box, c_feed, "b", {"L": wl, "N": wn, "PE": wpe}) \
			and b.wire_cores(box, c1, "a", {"L": wl, "N": wsw}) \
			and b.wire_cores(s1, c1, "b", {"L": s1 + "/L", "N": s1 + "/1"}) \
			and b.wire_cores(box, c2, "a", {"L": wl, "N": wsw}) \
			and b.wire_cores(s2, c2, "b", {"L": s2 + "/L", "N": s2 + "/1"}) \
			and b.wire_cores(box, c_lt, "a", {"L": wsw, "N": wn, "PE": wpe}) \
			and b.wire_cores(light, c_lt, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"})
	b.main_switch(true)
	assert_true(ok, "parallel build")
	assert_true(not JobChecker.evaluate(ctl.inst, "staircase")["passed"], "parallel switches fail staircase")
	assert_true(JobChecker.evaluate(_hallway(), "staircase")["passed"], "the real three-way passes")


func test_plurals() -> void:
	assert_eq(JobChecker._sockets_cs(1), "1 zásuvka")
	assert_eq(JobChecker._sockets_cs(3), "3 zásuvky")
	assert_eq(JobChecker._sockets_cs(5), "5 zásuvek")
	assert_eq(JobChecker._sockets_cs(0), "0 zásuvek")


## The kitchen socket of the start installation at the given x (k1 3.2, k2 2.2, k3 1.2).
func _socket_at(inst: Installation, x: float) -> String:
	for id: String in inst.devices:
		var d: PlacedDevice = inst.devices[id]
		if d.type_id == "socket" and is_equal_approx(d.position.x, x):
			return id
	assert_true(false, "socket at x=%s" % x)
	return ""


func test_fix_pe_deleting_broken_socket_fails() -> void:
	var inst: Installation = JobCatalog.start("fix_pe")
	inst.remove_device(_socket_at(inst, 2.2))
	var r: Dictionary = JobChecker.evaluate(inst, "fix_pe")
	assert_true(not r["passed"], "deleting socket 2 is not a repair: " + str(_failed(r)))
	assert_true(not _item(r, "pod napětím")["ok"], "the sockets item fails")
	var both: Installation = JobCatalog.start("fix_pe")
	both.remove_device(_socket_at(both, 2.2))
	both.remove_device(_socket_at(both, 1.2))
	var r2: Dictionary = JobChecker.evaluate(both, "fix_pe")
	assert_true(not r2["passed"], "deleting sockets 2 and 3 is not a repair: " + str(_failed(r2)))
	assert_eq(r2["stars"], 0)


func test_fix_tripping_deleting_sockets_fails() -> void:
	var inst: Installation = JobCatalog.start("fix_tripping")
	inst.remove_device(_socket_at(inst, 2.2))
	inst.remove_device(_socket_at(inst, 1.2))
	_swap_breaker(inst, "b6_1", "breaker_b16")
	var r: Dictionary = JobChecker.evaluate(inst, "fix_tripping")
	assert_true(not r["passed"], "one socket left is not the customer's kitchen: " + str(_failed(r)))
	assert_true(not _item(r, "pod napětím")["ok"], "the sockets item fails")


## Hall light whose switch sits in the neutral: the light works, but stays live when off.
func _hall_light_switch_in_n() -> Installation:
	var ctl: EditorController = EditorController.new(JobCatalog.start("hall_light"))
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.main_switch(false)
	var box: String = b.place("junction_box", Vector2(5.5, 1.0))
	var light: String = b.place("light", Vector2(4.8, 2.0))
	var sw: String = b.place("switch_1", Vector2(4.0, 4.4))
	var wl: String = b.add_wago(box)
	var wn: String = b.add_wago(box)
	var wpe: String = b.add_wago(box)
	var wsw: String = b.add_wago(box)
	var c_feed: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, box)
	var c_sw: String = b.cable("cyky_3x1_5", box, sw)
	var c_lt: String = b.cable("cyky_3x1_5", box, light)
	var ok: bool = b.wire_cores(Installation.PANEL_ID, c_feed, "a", {"L": P + "b10_1/out", "N": P + "bar.N", "PE": P + "bar.PE"}) \
			and b.wire_cores(box, c_feed, "b", {"L": wl, "N": wn, "PE": wpe}) \
			and b.wire_cores(box, c_sw, "a", {"L": wn, "N": wsw}) \
			and b.wire_cores(sw, c_sw, "b", {"L": sw + "/L", "N": sw + "/1"}) \
			and b.wire_cores(box, c_lt, "a", {"L": wl, "N": wsw, "PE": wpe}) \
			and b.wire_cores(light, c_lt, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"})
	b.main_switch(true)
	assert_true(ok, "switch-in-N hall light built")
	return ctl.inst


func test_switch_in_neutral_is_unsafe() -> void:
	var r: Dictionary = JobChecker.evaluate(_hall_light_switch_in_n(), "hall_light")
	assert_true(not r["safe"], "a switch in N leaves the light live: " + str(_failed(r)))
	assert_true(not r["passed"], "not passed")
	var it: Dictionary = _item(r, "fázi")
	assert_true(not it.is_empty() and not it["ok"] and it["safety"], "the phase item fails: " + str(_failed(r)))
	assert_true(String(it["why"]).contains("nuláku"), str(it))
	var good: Dictionary = JobChecker.evaluate(_hall_light(), "hall_light")
	assert_true(_item(good, "fázi")["ok"], "the reference hall light breaks the phase")


## Flat 2+kk: typical panel; per room a junction box, a light and a switch_1 on B10 (boxes chained);
## five sockets chained on B16 with 3x2,5. With `extras`, four switches that have nothing to do with
## any light (three loose, one fed from the bathroom socket).
func _flat(extras: bool) -> Installation:
	var ctl: EditorController = EditorController.new(JobCatalog.start("flat"))
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.insert_typical_panel()
	b.main_switch(false)
	var ok: bool = true
	# [box, light, switch] per room: Předsíň, Obývák, Ložnice, Koupelna
	var spots: Array = [
		[Vector2(1.0, 0.0), Vector2(1.25, 1.75), Vector2(0.5, 0.0)],
		[Vector2(5.0, 0.0), Vector2(5.25, 1.75), Vector2(3.5, 0.0)],
		[Vector2(6.5, 5.0), Vector2(4.5, 5.0), Vector2(3.5, 6.5)],
		[Vector2(0.0, 5.0), Vector2(1.25, 4.75), Vector2(0.5, 6.0)],
	]
	var prev: String = Installation.PANEL_ID
	var prev_points: Dictionary = {"L": P + "b10_1/out", "N": P + "bar.N", "PE": P + "bar.PE"}
	for spot: Array in spots:
		var box: String = b.place("junction_box", spot[0])
		var light: String = b.place("light", spot[1])
		var sw: String = b.place("switch_1", spot[2])
		ok = ok and not [box, light, sw].has("")
		var wl: String = b.add_wago(box, "wago_5")
		var wn: String = b.add_wago(box, "wago_5")
		var wpe: String = b.add_wago(box, "wago_5")
		var wsw: String = b.add_wago(box)
		var c_feed: String = b.cable("cyky_3x1_5", prev, box)
		var c_sw: String = b.cable("cyky_3x1_5", box, sw)
		var c_lt: String = b.cable("cyky_3x1_5", box, light)
		ok = ok and b.wire_cores(prev, c_feed, "a", prev_points) \
				and b.wire_cores(box, c_feed, "b", {"L": wl, "N": wn, "PE": wpe}) \
				and b.wire_cores(box, c_sw, "a", {"L": wl, "N": wsw}) \
				and b.wire_cores(sw, c_sw, "b", {"L": sw + "/L", "N": sw + "/1"}) \
				and b.wire_cores(box, c_lt, "a", {"L": wsw, "N": wn, "PE": wpe}) \
				and b.wire_cores(light, c_lt, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"})
		prev = box
		prev_points = {"L": wl, "N": wn, "PE": wpe}
	prev = Installation.PANEL_ID
	prev_points = {"L": P + "b16_1/out", "N": P + "bar.N", "PE": P + "bar.PE"}
	for pos: Vector2 in [Vector2(6.0, 0.0), Vector2(7.0, 0.0), Vector2(5.0, 6.5), Vector2(6.0, 6.5), Vector2(2.0, 6.0)]:
		var s: String = b.place("socket", pos)
		var c: String = b.cable("cyky_3x2_5", prev, s)
		var pts: Dictionary = {"L": s + "/L", "N": s + "/N", "PE": s + "/PE"}
		ok = ok and s != "" and b.wire_cores(prev, c, "a", prev_points) and b.wire_cores(s, c, "b", pts)
		prev = s
		prev_points = pts
	if extras:
		for pos: Vector2 in [Vector2(2.0, 0.0), Vector2(7.5, 0.0), Vector2(0.0, 0.5)]:
			ok = ok and b.place("switch_1", pos) != ""
		var fed: String = b.place("switch_1", Vector2(1.5, 6.0))
		var c_x: String = b.cable("cyky_3x1_5", prev, fed)
		ok = ok and fed != "" and b.wire_cores(prev, c_x, "a", {"L": prev + "/L"}) \
				and b.wire_cores(fed, c_x, "b", {"L": fed + "/L"})
	b.main_switch(true)
	assert_true(ok, "flat built (extras: %s): %s" % [extras, ctl.message])
	return ctl.inst


func _verdicts(r: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for it: Dictionary in r["items"]:
		out.append("%s=%s %s" % [it["text"], it["ok"], it["why"]])
	return out


func test_reference_flat_passes_and_extra_switches_change_nothing() -> void:
	var r: Dictionary = JobChecker.evaluate(_flat(false), "flat")
	assert_true(r["passed"], str(_failed(r)))
	assert_eq(r["stars"], 3, "within budget: cost %s of %s" % [r["cost"], r["budget"]])
	var t0: int = Time.get_ticks_msec()
	var rx: Dictionary = JobChecker.evaluate(_flat(true), "flat")
	print("     flat with extra switches checked in %d ms" % (Time.get_ticks_msec() - t0))
	assert_eq(_verdicts(rx), _verdicts(r), "unrelated switches do not change any item")
