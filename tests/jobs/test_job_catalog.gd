extends TestCase


func test_six_jobs_in_order() -> void:  # chapter 1, unchanged
	assert_eq(JobCatalog.ids().slice(0, 6), ["hall_light", "kitchen_sockets", "fix_tripping", "staircase", "fix_pe", "flat"] as Array[String])


func test_job_fields() -> void:
	for id: String in JobCatalog.ids():
		var j: Dictionary = JobCatalog.job(id)
		assert_true(j.has_all(["id", "title", "customer", "brief", "plan_id", "budget", "reward", "difficulty", "requirements"]), id)
		assert_true(float(j["budget"]) > 0.0 and float(j["reward"]) > 0.0, id)
		assert_true(not (j["requirements"] as Array).is_empty(), id)
	assert_eq(JobCatalog.job("nope"), {})


func test_start_states() -> void:
	assert_eq(JobCatalog.start("hall_light").plan.to_dict(), FloorPlan.create(FloorPlan.PLAN_KITCHEN).to_dict())
	assert_eq(JobCatalog.start("flat").plan.to_dict(), FloorPlan.create(FloorPlan.PLAN_FLAT).to_dict())
	assert_true((JobCatalog.start("flat").devices[Installation.PANEL_ID] as PlacedDevice).din.is_empty(), "flat starts with an empty panel")
	var broken: Installation = JobCatalog.start("fix_tripping")
	assert_true(broken.devices.size() > 3, "repair job starts prebuilt")


func test_start_is_fresh_each_time() -> void:
	var a: Installation = JobCatalog.start("fix_pe")
	var b: Installation = JobCatalog.start("fix_pe")
	assert_true(a != b)
	assert_eq(JSON.stringify(InstallationIO.to_dict(a)), JSON.stringify(InstallationIO.to_dict(b)))


func test_requirement_rooms_exist_in_plan() -> void:
	for id: String in JobCatalog.ids():
		var j: Dictionary = JobCatalog.job(id)
		var names: Array[String] = []
		for r: Dictionary in FloorPlan.create(String(j["plan_id"])).rooms:
			names.append(String(r["name"]))
		for req: Dictionary in j["requirements"]:
			if req.has("room"):
				assert_true(names.has(String(req["room"])), "%s: %s" % [id, req["room"]])


func _requirement(id: String, kind: String) -> Dictionary:
	for r: Dictionary in JobCatalog.job(id)["requirements"]:
		if r["kind"] == kind:
			return r
	return {}


func test_fix_tripping_kettle_trips_b6() -> void:
	var inst: Installation = JobCatalog.start("fix_tripping")
	assert_eq(_appliances(inst), "kettle")
	var sim: Simulator = Simulator.new(CircuitBuilder.build(inst))
	var b6: Breaker = sim.circuit.get_element("b6_1") as Breaker
	var seconds: float = float(_requirement("fix_tripping", "kettle_runs")["seconds"])
	for i: int in int(seconds / 0.5):
		sim.step(0.5)
	assert_true(not b6.closed, "B6 trips within the kettle_runs window")


func _pe_cores_at(inst: Installation, socket: String) -> int:
	var n: int = 0
	for end: String in inst.connections.keys():
		if end.contains(".PE/") and inst.connections[end] == socket + "/PE":
			n += 1
	return n


func test_fix_pe_loses_one_pe() -> void:
	var inst: Installation = JobCatalog.start("fix_pe")
	assert_eq(_pe_cores_at(inst, "socket1"), 2)
	assert_eq(_pe_cores_at(inst, "socket2"), 1, "socket 2 keeps only the PE of the outgoing cable")
	assert_eq(_pe_cores_at(inst, "socket3"), 1)
	assert_true(not inst.connections.has("c2.PE/b"), "PE core arriving at socket 2 is loose")


func test_start_unknown_id_is_null() -> void:
	assert_true(JobCatalog.start("nope") == null)


func test_budget_covers_start_installation() -> void:
	for id: String in JobCatalog.ids():
		assert_true(float(JobCatalog.job(id)["budget"]) > JobCatalog.start(id).total_price(), id)


func _appliances(inst: Installation) -> String:
	for id: String in inst.devices:
		if (inst.devices[id] as PlacedDevice).appliance != "":
			return (inst.devices[id] as PlacedDevice).appliance
	return ""


func test_requirement_text() -> void:
	assert_eq(JobCatalog.requirement_text({"kind": "light_switched", "room": "Chodba", "switches": 1}), "Světlo v místnosti Chodba ovládané z 1 místa")
	assert_eq(JobCatalog.requirement_text({"kind": "sockets", "room": "Kuchyň", "min": 2}), "Aspoň 2 zásuvky v místnosti Kuchyň")
	assert_eq(JobCatalog.requirement_text({"kind": "own_breaker", "room": "Kuchyň", "rating": 16.0}), "Zásuvky v místnosti Kuchyň na vlastním jističi B16")
	assert_eq(JobCatalog.requirement_text({"kind": "rcd_sockets"}), "Zásuvky za chráničem 30 mA")
	assert_eq(JobCatalog.requirement_text({"kind": "kettle_runs", "seconds": 300.0}), "Konvice v každé zásuvce v kuchyni vydrží 5 minut")
	assert_eq(JobCatalog.requirement_text({"kind": "pe_ok"}), "Všechny zásuvky mají funkční ochranný vodič PE")
	assert_eq(JobCatalog.requirement_text({"kind": "x"}), "")
	for id: String in JobCatalog.ids():
		for req: Dictionary in JobCatalog.job(id)["requirements"]:
			assert_true(JobCatalog.requirement_text(req) != "", id)
