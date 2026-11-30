extends TestCase
## Chapter 2, stage 2 jobs: a garage light on a staircase timer (two buttons) and a workshop light on
## an impulse relay (three buttons).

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


## Relay light with buttons; the first button is fed from feed1, the second from the relay's L_in, the
## third (if any) is chained from the second. Returns the check result.
func _relay_build(job: String, relay_type: String, light_pos: Vector2, buttons: Array[Vector2]) -> Dictionary:
	var g: GarageBuilder = GarageBuilder.new()
	var b: AcceptanceBuilder = g.b
	var inst: Installation = g.ctl.inst
	var r: String = inst.add_din(relay_type)
	var timer: bool = relay_type == "stair_timer"
	var coil: String = P + "/" + r + ("/3" if timer else "/A1_in")
	_jumper(inst, P + "/b10_1/out", P + "/" + r + "/L_in")
	_jumper(inst, P + "/bar.N", P + "/" + r + ("/N_in" if timer else "/A2"))
	var light: String = b.place("light", light_pos)
	var cl: String = b.cable("cyky_3x1_5", P, light, GarageBuilder.YARD)
	assert_true(b.wire_cores(P, cl, "a", {"L": P + "/" + r + "/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	assert_true(b.wire_cores(light, cl, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"}))
	var placed: Array[String] = []
	for pos: Vector2 in buttons:
		var bt: String = b.place("button", pos)
		assert_true(bt != "", "button at %s: %s" % [pos, g.ctl.message])
		if placed.size() < 2:
			var c: String = b.cable("cyky_3x1_5", P, bt, GarageBuilder.YARD)
			var feed: String = P + "/b10_1/out" if placed.is_empty() else P + "/" + r + "/L_in"
			assert_true(b.wire_cores(P, c, "a", {"L": feed, "N": coil}))
			assert_true(b.wire_cores(bt, c, "b", {"L": bt + "/L", "N": bt + "/1"}))
		else:
			var prev: String = placed[placed.size() - 1]
			var c2: String = b.cable("cyky_3x1_5", prev, bt)
			assert_true(b.wire_cores(prev, c2, "a", {"L": prev + "/L", "N": prev + "/1"}))
			assert_true(b.wire_cores(bt, c2, "b", {"L": bt + "/L", "N": bt + "/1"}))
		placed.append(bt)
	return JobChecker.evaluate(g.done(), job)


func test_garage_timer() -> void:
	var start: Dictionary = JobChecker.evaluate(JobCatalog.start("garage_timer"), "garage_timer")
	assert_true(not start["passed"])
	assert_true(not _item(start, "Jističe nejsou silnější")["ok"], "fault: B20 on 3×1,5: %s" % [_failed(start)])
	var res: Dictionary = _relay_build("garage_timer", "stair_timer", GarageBuilder.LIGHT,
			[Vector2(20.0, 1.5), Vector2(24.5, 0.0)] as Array[Vector2])
	assert_true(res["passed"], "reference passes: %s" % [_failed(res)])
	var wrong: Dictionary = _relay_build("garage_timer", "impulse_relay", GarageBuilder.LIGHT,
			[Vector2(20.0, 1.5), Vector2(24.5, 0.0)] as Array[Vector2])
	assert_true(not wrong["passed"], "an impulse relay does not switch off by itself")


func test_workshop_impulse() -> void:
	var start: Dictionary = JobChecker.evaluate(JobCatalog.start("workshop_impulse"), "workshop_impulse")
	assert_true(not start["passed"])
	assert_true(not _item(start, "Zásuvky a světla mají ochranný vodič")["ok"], "fault: light without PE: %s" % [_failed(start)])
	var res: Dictionary = _relay_build("workshop_impulse", "impulse_relay", GarageBuilder.WORKSHOP_LIGHT,
			[Vector2(20.0, 7.0), Vector2(26.0, 6.5), Vector2(22.0, 8.0)] as Array[Vector2])
	assert_true(res["passed"], "reference passes: %s" % [_failed(res)])


## Review finding: the planted fault (B20 on the 3×1,5 light) must not hide behind the relay.
func test_breaker_reach_follows_relay_contact() -> void:
	var g: GarageBuilder = GarageBuilder.new()
	var b: AcceptanceBuilder = g.b
	var inst: Installation = g.ctl.inst
	var b20: String = g.extra_breaker("breaker_b20")
	var r: String = inst.add_din("stair_timer")
	_jumper(inst, P + "/" + b20 + "/out", P + "/" + r + "/L_in")
	_jumper(inst, P + "/bar.N", P + "/" + r + "/N_in")
	var light: String = b.place("light", GarageBuilder.LIGHT)
	var cl: String = b.cable("cyky_3x1_5", P, light, GarageBuilder.YARD)
	assert_true(b.wire_cores(P, cl, "a", {"L": P + "/" + r + "/out", "N": P + "/bar.N", "PE": P + "/bar.PE"}))
	assert_true(b.wire_cores(light, cl, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"}))
	var res: Dictionary = JobChecker.evaluate(g.done(), "garage_timer")
	assert_true(Diagnostics.breakers_of(g.ctl, light).has(b20), "the light hangs on the B20 through the timer")
	assert_true(not _item(res, "Jističe nejsou silnější")["ok"], "B20 on 3×1,5 behind a relay fails")
