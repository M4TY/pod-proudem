extends TestCase
## EditorController.use_device: the hand action shared by the plan and the 3D view.


func _ctl() -> EditorController:
	var ctl: EditorController = EditorController.new(Installation.new_default())
	ctl.tick(0.1)
	return ctl


func test_use_device_switch_index() -> void:
	var ctl: EditorController = _ctl()
	var sw: String = ctl.inst.add_device("switch_5", Vector2(2, 0))
	ctl.tick(0.1)
	var el: SwitchElement = ctl.sim.circuit.get_element(sw) as SwitchElement
	var s0: bool = el.state[0]
	var s1: bool = el.state[1]
	ctl.use_device(sw, 1)
	el = ctl.sim.circuit.get_element(sw) as SwitchElement
	assert_eq(el.state[0], s0, "rocker 0 untouched")
	assert_eq(el.state[1], not s1, "rocker 1 flipped")
	assert_eq(ctl.selected, sw)


func test_use_device_socket_appliance() -> void:
	var ctl: EditorController = _ctl()
	var s: String = ctl.inst.add_device("socket", Vector2(1, 0))
	ctl.set_appliance(s, "kettle")
	ctl.tick(0.1)
	var load_el: Load = ctl.sim.circuit.get_element(s + CircuitBuilder.APPLIANCE_ELEMENT_SUFFIX) as Load
	var was: bool = load_el.on
	ctl.use_device(s)
	assert_eq(load_el.on, not was)


func test_use_device_light_noop() -> void:
	var ctl: EditorController = _ctl()
	var l: String = ctl.inst.add_device("light", Vector2(2, 1.5))
	var rev: int = ctl.inst.revision
	ctl.use_device(l)
	assert_eq(ctl.inst.revision, rev)
