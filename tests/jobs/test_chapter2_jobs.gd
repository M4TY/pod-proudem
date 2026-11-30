extends TestCase
## Chapter 2 jobs on the garage map: each start installation fails on its fault, a correct build
## passes, and the workshop needs a thicker cable than 3×2,5 over the yard.

const P: String = "panel"


func _item(res: Dictionary, starts: String) -> Dictionary:
	for it: Dictionary in res["items"]:
		if str(it["text"]).begins_with(starts):
			return it
	return {}


func _failed_texts(res: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for it: Dictionary in res["items"]:
		if not it["ok"]:
			out.append("%s — %s" % [it["text"], it["why"]])
	return out


func _jumper(inst: Installation, a: String, b: String, col: Color) -> void:
	var j: String = inst.add_jumper(col)
	assert_eq(inst.connect_wire(j + "/a", a), "", "jumper %s" % a)
	assert_eq(inst.connect_wire(j + "/b", b), "", "jumper %s" % b)


## Correct garage light: the switch breaks L, N and PE pass through WAGOs.
func _good_light(g: GarageBuilder) -> void:
	var b: AcceptanceBuilder = g.b
	var light: String = b.place("light", GarageBuilder.LIGHT)
	var sw: String = b.place("switch_1", GarageBuilder.SWITCH)
	var feed: String = b.cable("cyky_3x1_5", P, sw, GarageBuilder.YARD)
	var drop: String = b.cable("cyky_3x1_5", sw, light)
	assert_true(b.wire_cores(P, feed, "a", {"L": P + "/b10_1/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	var wn: String = b.add_wago(sw)
	var wpe: String = b.add_wago(sw)
	assert_true(b.wire_cores(sw, feed, "b", {"L": sw + "/L", "N": wn, "PE": wpe}))
	assert_true(b.wire_cores(sw, drop, "a", {"L": sw + "/1", "N": wn, "PE": wpe}))
	assert_true(b.wire_cores(light, drop, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"}))


func _socket_cores(s: String) -> Dictionary:
	return {"L": s + "/L", "N": s + "/N", "PE": s + "/PE"}


func test_ch2_jobs_exist() -> void:
	for id: String in ["garage_outdoor", "workshop", "boiler_spd"]:
		assert_eq(JobCatalog.chapter_of(id), 1)
		assert_true(JobCatalog.start(id) != null, "start of %s" % id)
		for req: Dictionary in JobCatalog.job(id)["requirements"]:
			assert_true(JobCatalog.requirement_text(req) != "", "text of %s" % req["kind"])


func test_garage_outdoor() -> void:
	var start: Dictionary = JobChecker.evaluate(JobCatalog.start("garage_outdoor"), "garage_outdoor")
	assert_true(not start["passed"])
	assert_true(not _item(start, "Vypínače přerušují fázi")["ok"], "fault: switch in N")
	var g: GarageBuilder = GarageBuilder.new()
	_good_light(g)
	var s: String = g.b.place("socket_outdoor", GarageBuilder.OUTDOOR)
	var c: String = g.b.cable("cyky_3x2_5", P, s, GarageBuilder.YARD)
	assert_true(g.b.wire_cores(P, c, "a", {"L": P + "/b16_1/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	assert_true(g.b.wire_cores(s, c, "b", _socket_cores(s)))
	var res: Dictionary = JobChecker.evaluate(g.done(), "garage_outdoor")
	assert_true(res["passed"], "reference build passes: %s" % [_failed_texts(res)])


## Workshop build with the feed cable of the given type; returns the check result.
func _workshop(cable_type: String) -> Dictionary:
	var g: GarageBuilder = GarageBuilder.new()
	var b: AcceptanceBuilder = g.b
	var d1: String = b.place("socket", Vector2(21.5, 8.0))
	var d2: String = b.place("socket", Vector2(24.5, 8.0))
	var b25: String = g.ctl.inst.add_din("breaker_b25")
	_jumper(g.ctl.inst, P + "/b16_1/in", P + "/" + b25 + "/in", Catalog.COLOR_L)
	var c1: String = b.cable(cable_type, P, d1, GarageBuilder.YARD)
	var c2: String = b.cable(cable_type, d1, d2)
	assert_true(b.wire_cores(P, c1, "a", {"L": P + "/" + b25 + "/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	assert_true(b.wire_cores(d1, c1, "b", _socket_cores(d1)))
	assert_true(b.wire_cores(d1, c2, "a", _socket_cores(d1)))
	assert_true(b.wire_cores(d2, c2, "b", _socket_cores(d2)))
	return JobChecker.evaluate(g.done(), "workshop")


func test_workshop() -> void:
	var start: Dictionary = JobChecker.evaluate(JobCatalog.start("workshop"), "workshop")
	assert_true(not start["passed"])
	assert_true(not _item(start, "Zásuvky a světla mají ochranný vodič")["ok"], "fault: socket without PE")
	var good: Dictionary = _workshop("cyky_3x4")
	assert_true(good["passed"], "3×4 passes: %s" % [_failed_texts(good)])
	var thin: Dictionary = _workshop("cyky_3x2_5")
	assert_true(not thin["passed"], "3×2,5 over the yard is too thin")
	assert_true(str(_item(thin, "V místnosti Dílna běží")["why"]).contains("úbytek"), "fails on the drop: %s" % [_failed_texts(thin)])


func test_boiler_spd() -> void:
	var start: Dictionary = JobChecker.evaluate(JobCatalog.start("boiler_spd"), "boiler_spd")
	assert_true(not start["passed"])
	assert_true(not _item(start, "Všechny zásuvky jsou za proudovým chráničem")["ok"], "fault: outdoor socket outside the RCD")
	var g: GarageBuilder = GarageBuilder.new()
	var inst: Installation = g.ctl.inst
	var s: String = g.b.place("socket_outdoor", GarageBuilder.OUTDOOR)
	var c: String = g.b.cable("cyky_3x2_5", P, s, GarageBuilder.YARD)
	assert_true(g.b.wire_cores(P, c, "a", {"L": P + "/b16_1/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	assert_true(g.b.wire_cores(s, c, "b", _socket_cores(s)))
	var bo: String = g.b.place("boiler", Vector2(26.0, 6.5))
	var b16: String = inst.add_din("breaker_b16")
	_jumper(inst, P + "/b10_1/in", P + "/" + b16 + "/in", Catalog.COLOR_L)
	var cb: String = g.b.cable("cyky_3x2_5", P, bo, GarageBuilder.YARD)
	assert_true(g.b.wire_cores(P, cb, "a", {"L": P + "/" + b16 + "/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	assert_true(g.b.wire_cores(bo, cb, "b", _socket_cores(bo)))
	var spd: String = inst.add_din("spd")
	_jumper(inst, P + "/hv1/L_out", P + "/" + spd + "/L_in", Catalog.COLOR_L)
	_jumper(inst, P + "/hv1/N_out", P + "/" + spd + "/N_in", Catalog.COLOR_N)
	_jumper(inst, P + "/bar.PE", P + "/" + spd + "/PE", Catalog.COLOR_PE)
	var res: Dictionary = JobChecker.evaluate(g.done(), "boiler_spd")
	assert_true(res["passed"], "reference build passes: %s" % [_failed_texts(res)])
	# an SPD behind the RCD does not count
	var g2: GarageBuilder = GarageBuilder.new()
	var spd2: String = g2.ctl.inst.add_din("spd")
	_jumper(g2.ctl.inst, P + "/b16_1/in", P + "/" + spd2 + "/L_in", Catalog.COLOR_L)
	_jumper(g2.ctl.inst, P + "/bar.N", P + "/" + spd2 + "/N_in", Catalog.COLOR_N)
	_jumper(g2.ctl.inst, P + "/bar.PE", P + "/" + spd2 + "/PE", Catalog.COLOR_PE)
	var bad: Dictionary = JobChecker.evaluate(g2.done(), "boiler_spd")
	assert_true(not _item(bad, "Svodič přepětí je zapojený").get("ok", true), "SPD behind the RCD fails: %s" % [_failed_texts(bad)])


## SPD with L right after the main switch and PE on the bar; n_point: where its N goes ("" = loose).
func _spd_check(n_point: String) -> Dictionary:
	var g: GarageBuilder = GarageBuilder.new()
	var inst: Installation = g.ctl.inst
	var spd: String = inst.add_din("spd")
	_jumper(inst, P + "/hv1/L_out", P + "/" + spd + "/L_in", Catalog.COLOR_L)
	_jumper(inst, P + "/bar.PE", P + "/" + spd + "/PE", Catalog.COLOR_PE)
	if not n_point.is_empty():
		_jumper(inst, n_point, P + "/" + spd + "/N_in", Catalog.COLOR_N)
	return _item(JobChecker.evaluate(g.done(), "boiler_spd"), "Svodič přepětí je zapojený")


func test_spd_needs_n_before_the_rcd() -> void:
	assert_true(_spd_check(P + "/hv1/N_out")["ok"], "N on the main switch output is right")
	assert_true(_spd_check(P + "/fi1/N_in")["ok"], "N on the RCD input is the same point")
	assert_true(not _spd_check("")["ok"], "loose N fails")
	assert_true(not _spd_check(P + "/bar.N")["ok"], "N behind the RCD fails")
	assert_true(not _spd_check(P + "/bar.PE")["ok"], "N on PE fails")


func test_boiler_without_pe_fails() -> void:
	var g: GarageBuilder = GarageBuilder.new()
	var bo: String = g.b.place("boiler", Vector2(26.0, 6.5))
	var cb: String = g.b.cable("cyky_3x2_5", P, bo, GarageBuilder.YARD)
	assert_true(g.b.wire_cores(P, cb, "a", {"L": P + "/b16_1/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	assert_true(g.b.wire_cores(bo, cb, "b", {"L": bo + "/L", "N": bo + "/N"}))
	var res: Dictionary = JobChecker.evaluate(g.done(), "boiler_spd")
	assert_true(not _item(res, "Zásuvky a světla mají ochranný vodič")["ok"], "boiler without PE fails the PE check")
