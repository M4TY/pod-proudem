extends TestCase
## Chapter 2 wall devices: the outdoor socket (IP44) behaves like a socket, the boiler is a fixed
## 2 kW load wired straight to L / N / PE.

const PlanView := preload("res://scenes/editor/plan_view.gd")


## Typical panel and one device fed from B16 by 3×2,5. Returns [ctl, device id].
func _fed(type_id: String, pos: Vector2) -> Array:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.insert_typical_panel()
	b.main_switch(false)
	var id: String = b.place(type_id, pos)
	assert_true(id != "", "%s placed: %s" % [type_id, ctl.message])
	var c: String = b.cable("cyky_3x2_5", Installation.PANEL_ID, id)
	var p: String = Installation.PANEL_ID
	assert_true(b.wire_cores(p, c, "a", {"L": p + "/b16_1/out", "N": p + "/bar.N", "PE": p + "/bar.PE"}), "panel side")
	assert_true(b.wire_cores(id, c, "b", {"L": id + "/L", "N": id + "/N", "PE": id + "/PE"}), "device side")
	b.main_switch(true)
	return [ctl, id]


func test_outdoor_socket_runs_kettle() -> void:
	var a: Array = _fed("socket_outdoor", Vector2(2.2, 0.0))
	var ctl: EditorController = a[0]
	var s: String = a[1]
	assert_true(Catalog.is_socket("socket_outdoor") and Catalog.is_socket("socket") and not Catalog.is_socket("boiler"))
	assert_true(ctl.inst.set_appliance(s, "kettle"), "outdoor socket takes an appliance")
	ctl.tick(0.1)
	assert_near(float(ctl.device_state(s)["current"]), 9.5, 0.6)
	ctl.use_device(s)
	ctl.tick(0.1)
	assert_near(float(ctl.device_state(s)["current"]), 0.0, 1e-3, "the hand switches the kettle off")
	assert_eq(CircuitBuilder.display_name(ctl.inst, s), "Venkovní zásuvka 1")
	assert_true(PlanView.label_for(ctl.inst, ctl.inst.devices[s]) != "", "plan label")


func test_boiler_is_fixed_load() -> void:
	var a: Array = _fed("boiler", Vector2(0.0, 1.5))
	var ctl: EditorController = a[0]
	var bo: String = a[1]
	assert_true(not ctl.inst.set_appliance(bo, "kettle"), "no appliance in a boiler")
	ctl.tick(0.1)
	var st: Dictionary = ctl.device_state(bo)
	assert_near(float(st["current"]), Catalog.BOILER_POWER / 230.0, 0.6)
	assert_true(float(st["voltage"]) > 200.0)
	assert_eq(CircuitBuilder.display_name(ctl.inst, bo), "Bojler 1")
	assert_true(PlanView.label_for(ctl.inst, ctl.inst.devices[bo]) != "", "plan label")


func test_meshes_are_not_switches() -> void:
	for t: String in ["socket_outdoor", "boiler"]:
		var n: Node3D = DeviceMeshes.make(t, "x")
		assert_true(n.get_node_or_null("rocker0") == null, "%s is not drawn as a switch" % t)
		n.free()


func test_job_checker_counts_outdoor_socket() -> void:
	var a: Array = _fed("socket_outdoor", Vector2(2.2, 0.0))
	var ctl: EditorController = a[0]
	assert_eq(JobChecker._devices(ctl.inst, "socket").size(), 1)
