extends TestCase
## Chapter 2 map: a small house hallway with the panel and, across the yard, a garage and a workshop.


func test_garage_plan() -> void:
	var inst: Installation = Installation.new_default(FloorPlan.PLAN_GARAGE)
	var names: Array[String] = []
	for r: Dictionary in inst.plan.rooms:
		names.append(str(r["name"]))
	assert_eq(names, ["Chodba", "Garáž", "Dílna"] as Array[String])
	assert_true(inst.plan.walls.size() > 6, "walls")
	var panel: PlacedDevice = inst.devices[Installation.PANEL_ID]
	assert_eq(inst.plan.snap_to_wall(panel.position)["wall_index"] >= 0, true, "panel on a house wall")
	assert_true(inst.plan.room_at(Vector2(23.0, 2.0)) == "Garáž")
	assert_true(inst.plan.room_at(Vector2(10.0, 2.0)) == "", "the yard is outside")


func test_welder() -> void:
	var w: Dictionary = Catalog.appliance("welder")
	assert_near(float(w["power"]), 3500.0, 1e-6)
