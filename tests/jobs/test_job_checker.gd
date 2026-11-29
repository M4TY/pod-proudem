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
