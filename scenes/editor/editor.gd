extends Control
## Editor screen: tool palette | floor plan | inspector, with the time/event bar below.
## All logic lives in EditorController; this scene only lays out, draws and forwards input.

const PlanView := preload("res://scenes/editor/plan_view.gd")
const Toolbar := preload("res://scenes/editor/toolbar.gd")
const Inspector := preload("res://scenes/editor/inspector.gd")
const BottomBar := preload("res://scenes/editor/bottom_bar.gd")
const UI_FONT_SIZE: int = 22
const GAP: int = 8
const DEMO_TICKS: int = 5
const DEMO_TICK_DT: float = 0.1

var ctl: EditorController
var plan: PlanView
var toolbar: Toolbar
var inspector: Inspector
var bottom: BottomBar


func _ready() -> void:
	ctl = EditorController.new(Installation.new_default())
	_build_ui()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var shot: int = args.find("--shot")
	if shot >= 0 and shot + 1 < args.size():
		var shot_name: String = args[shot + 1]
		if shot_name == "editor_demo":
			_build_demo()
		_take_screenshot_and_quit(shot_name)


func _build_ui() -> void:
	var t: Theme = Theme.new()
	t.default_font_size = UI_FONT_SIZE
	theme = t

	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.11, 0.12, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var root: VBoxContainer = VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, GAP)
	root.add_theme_constant_override("separation", GAP)
	add_child(root)

	var middle: HBoxContainer = HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", GAP)
	root.add_child(middle)

	toolbar = Toolbar.new()
	toolbar.setup(ctl)
	middle.add_child(toolbar)

	plan = PlanView.new()
	plan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plan.setup(ctl)
	middle.add_child(plan)

	inspector = Inspector.new()
	inspector.setup(ctl)
	middle.add_child(inspector)

	bottom = BottomBar.new()
	bottom.setup(ctl)
	root.add_child(bottom)
	_refresh()


func _process(delta: float) -> void:
	ctl.tick(delta)
	_refresh()


func _refresh() -> void:
	toolbar.refresh()
	inspector.refresh()
	bottom.refresh()
	plan.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var k: InputEventKey = event
	if k.echo:
		return
	if k.keycode == KEY_SPACE:
		if k.pressed:
			plan.space_held = true
			plan.space_panned = false
		else:
			plan.space_held = false
			if not plan.space_panned:
				ctl.paused = not ctl.paused
		get_viewport().set_input_as_handled()
		return
	if not k.pressed:
		return
	match k.keycode:
		KEY_ESCAPE:
			if ctl.cable_from.is_empty():
				ctl.selected = ""
			ctl.cancel()
		KEY_DELETE, KEY_BACKSPACE:
			_delete_selected()
		_:
			if k.keycode >= KEY_1 and k.keycode <= KEY_9:
				toolbar.select(k.keycode - KEY_1)
			else:
				return
	get_viewport().set_input_as_handled()
	_refresh()


func _delete_selected() -> void:
	var sel: String = ctl.selected
	if sel == Installation.PANEL_ID:
		ctl.message = tr("Rozvodnici nelze smazat.")
		return
	if ctl.inst.devices.has(sel):
		ctl.inst.remove_device(sel)
		if ctl.detail_device == sel:
			ctl.detail_device = ""
	elif ctl.inst.cables.has(sel):
		ctl.inst.remove_cable(sel)
	else:
		return
	ctl.selected = ""
	ctl.message = ""


# ---- screenshots ----

## Demo through the controller API: typical panel, two kitchen sockets (kettle running),
## hallway light fed through a junction box and switched by a switch_1, all wired and on.
func _build_demo() -> void:
	var inst: Installation = ctl.inst
	inst.insert_typical_panel()
	var z1: String = _demo_place("socket", Vector2(1.2, 0.0))
	var z2: String = _demo_place("socket", Vector2(3.2, 0.0))
	var jb: String = _demo_place("junction_box", Vector2(5.5, 1.0))
	var lt: String = _demo_place("light", Vector2(4.8, 2.0))
	var sw: String = _demo_place("switch_1", Vector2(4.0, 3.7))
	var wl: String = jb + "/" + inst.add_wago(jb, "wago_3")
	var wsw: String = jb + "/" + inst.add_wago(jb, "wago_3")
	var wn: String = jb + "/" + inst.add_wago(jb, "wago_3")
	var wpe: String = jb + "/" + inst.add_wago(jb, "wago_3")

	var feed: String = _demo_cable("cyky_3x2_5", Vector2(5.5, 4.0), [Vector2(5.0, 3.3), Vector2(3.2, 3.3), Vector2(3.2, 0.5)], Vector2(3.2, 0.0))
	var chain: String = _demo_cable("cyky_3x2_5", Vector2(3.2, 0.0), [], Vector2(1.2, 0.0))
	var to_box: String = _demo_cable("cyky_3x1_5", Vector2(5.5, 4.0), [], Vector2(5.5, 1.0))
	var to_sw: String = _demo_cable("cyky_3x1_5", Vector2(5.5, 1.0), [Vector2(5.2, 0.7), Vector2(4.4, 0.7), Vector2(4.4, 3.7)], Vector2(4.0, 3.7))
	var to_lt: String = _demo_cable("cyky_3x1_5", Vector2(5.5, 1.0), [Vector2(4.8, 1.0)], Vector2(4.8, 2.0))

	var pln: Dictionary = {"L": "", "N": "", "PE": ""}
	_demo_wire(feed, {"L": "panel/b16_1/out", "N": "panel/bar.N", "PE": "panel/bar.PE"}, _pts(z2, pln))
	_demo_wire(chain, _pts(z2, pln), _pts(z1, pln))
	_demo_wire(to_box, {"L": "panel/b10_1/out", "N": "panel/bar.N", "PE": "panel/bar.PE"}, {"L": wl, "N": wn, "PE": wpe})
	_demo_wire(to_sw, {"L": wl, "N": wsw}, {"L": sw + "/L", "N": sw + "/1"})
	_demo_wire(to_lt, {"L": wsw, "N": wn, "PE": wpe}, _pts(lt, pln))

	ctl.set_appliance(z1, "kettle")
	ctl.toggle_switch(sw)
	ctl.set_tool(EditorTool.Tool.HAND)
	ctl.selected = z1
	for i: int in DEMO_TICKS:
		ctl.tick(DEMO_TICK_DT)
	_refresh()


func _demo_place(type_id: String, p: Vector2) -> String:
	ctl.set_tool(EditorTool.Tool.PLACE, type_id)
	ctl.click(p)
	if ctl.message != "":
		push_error("demo place: " + ctl.message)
	return ctl.selected


func _demo_cable(type_id: String, from: Vector2, path: Array, to: Vector2) -> String:
	ctl.set_tool(EditorTool.Tool.CABLE, type_id)
	ctl.click(from)
	for p: Vector2 in path:
		ctl.click(p)
	ctl.click(to)
	if ctl.message != "":
		push_error("demo cable: " + ctl.message)
	return ctl.selected


func _pts(device_id: String, cores: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for core: String in cores:
		out[core] = device_id + "/" + core
	return out


func _demo_wire(cable_id: String, from_points: Dictionary, to_points: Dictionary) -> void:
	for core: String in from_points:
		var err: String = ctl.inst.connect_wire(cable_id + "." + core + "/a", from_points[core])
		if err != "":
			push_error("demo wire %s.%s/a: %s" % [cable_id, core, err])
	for core: String in to_points:
		var err: String = ctl.inst.connect_wire(cable_id + "." + core + "/b", to_points[core])
		if err != "":
			push_error("demo wire %s.%s/b: %s" % [cable_id, core, err])


func _take_screenshot_and_quit(shot_name: String) -> void:
	await get_tree().create_timer(1.0).timeout
	var path: String = "user://%s.png" % shot_name
	get_viewport().get_texture().get_image().save_png(path)
	print("SCREENSHOT ", ProjectSettings.globalize_path(path))
	get_tree().quit()
