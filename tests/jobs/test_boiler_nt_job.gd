extends TestCase
## Chapter 2 job "Bojler na nízký tarif": the boiler heats only while the HDO signal is low.

const P: String = "panel"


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


func _jumper(inst: Installation, a: String, b: String) -> void:
	var j: String = inst.add_jumper(Catalog.COLOR_L)
	assert_eq(inst.connect_wire(j + "/a", a), "")
	assert_eq(inst.connect_wire(j + "/b", b), "")


func test_boiler_nt() -> void:
	var start: Dictionary = JobChecker.evaluate(JobCatalog.start("boiler_nt"), "boiler_nt")
	assert_true(not start["passed"])
	assert_true(not _item(start, "Zásuvky a světla mají ochranný vodič")["ok"], "fault: boiler without PE: %s" % [_failed(start)])
	# reference: B16 → contactor → boiler, HDO output → contactor coil
	var g: GarageBuilder = GarageBuilder.new()
	var inst: Installation = g.ctl.inst
	var k: String = inst.add_din("contactor")
	var h: String = inst.add_din("hdo")
	_jumper(inst, P + "/b16_1/out", P + "/" + k + "/L_in")
	_jumper(inst, P + "/b10_1/out", P + "/" + h + "/L_in")
	_jumper(inst, P + "/bar.N", P + "/" + h + "/N_in")
	_jumper(inst, P + "/" + h + "/out", P + "/" + k + "/A1_in")
	_jumper(inst, P + "/bar.N", P + "/" + k + "/A2")
	var bo: String = g.b.place("boiler", GarageBuilder.BOILER)
	var c: String = g.b.cable("cyky_3x2_5", P, bo, GarageBuilder.YARD)
	assert_true(g.b.wire_cores(P, c, "a", {"L": P + "/" + k + "/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	assert_true(g.b.wire_cores(bo, c, "b", {"L": bo + "/L", "N": bo + "/N", "PE": bo + "/PE"}))
	var res: Dictionary = JobChecker.evaluate(g.done(), "boiler_nt")
	assert_true(res["passed"], "reference passes: %s" % [_failed(res)])
	# a boiler straight on the breaker heats all day
	var g2: GarageBuilder = GarageBuilder.new()
	g2.ctl.inst.add_din("hdo")
	g2.boiler_on_b16(true)
	var always: Dictionary = JobChecker.evaluate(g2.done(), "boiler_nt")
	assert_true(not _item(always, "Bojler topí jen v nízkém tarifu")["ok"], "always heating fails")
