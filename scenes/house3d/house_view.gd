class_name HouseView
extends SubViewportContainer
## 3D view of the house: walls, floors, devices, cables and real lights built from the model
## (HouseGeometry), refreshed from the EditorController every frame. Holds no model state of its own.

const PlanViewScript := preload("res://scenes/editor/plan_view.gd")
const FRONT_WALL_ALPHA: float = 0.15
const COL_WALL := Color(0.8, 0.78, 0.73)
const COL_FLOOR := Color(0.78, 0.72, 0.62)
const COL_GROUND := Color(0.3, 0.33, 0.3)
const COL_SKY := Color(0.12, 0.13, 0.15)
const COL_LAMP := Color(1.0, 0.86, 0.66)
const CABLE_T: float = 0.025  # m, cable trace thickness
const LIGHT_Y: float = 2.5
const LIGHT_RANGE: float = 4.5
const LIGHT_ENERGY: float = 2.0
const PITCH_DEG: float = 35.0  # camera looks down this much
const CAM_DISTANCE: float = 40.0  # m; orthographic, so it only has to stay outside the house
const ZOOM_MIN: float = 3.0  # m of view height
const ZOOM_MAX: float = 40.0
const ZOOM_STEP: float = 1.15
const PAN_GESTURE_SPEED: float = 0.02  # m per trackpad pan unit at view height 10 m
const DRAG_DEG_PER_PX: float = 0.35  # free rotation speed when dragging
const TURN_TIME: float = 0.35  # s, a Q / E quarter turn
const BUTTON_PX: int = 64
const LABEL_SIZE: int = 26
const HELP_SIZE: int = 20

var ctl: EditorController
var viewport: SubViewport
var camera: Camera3D
var _house: Node3D
var _signature: String = ""
var _walls: Array[Dictionary] = []  # {"node": MeshInstance3D, "mat": StandardMaterial3D, "a", "b"}
var _devices: Dictionary = {}  # id -> Node3D
var _lights: Dictionary = {}  # id -> OmniLight3D
var _shades: Dictionary = {}  # id -> StandardMaterial3D of the shade
var _cables: Dictionary = {}  # cable id -> StandardMaterial3D shared by its segments
var _cable_nodes: Dictionary = {}  # cable id -> Array[MeshInstance3D], its drawn segments
var show_cables: bool = false  # cable x-ray: all cables shown through walls and ceiling
var _cables_button: Button
var _view_dir: Vector2 = Vector2(-0.70710678, -0.70710678)
var yaw_deg: float = 0.0  # camera turn around the house, 0 = standing in the south-east; [0, 360)
var _rotating: bool = false  # right button held: dragging turns the house
var _yaw_tween: Tween = null
var _target: Vector3 = Vector3.ZERO  # point the camera looks at
var _panning: bool = false
var _hover: String = ""  # device under the mouse
var _name_label: Label


func setup(ctl_: EditorController) -> void:
	ctl = ctl_
	stretch = true
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.handle_input_locally = false
	add_child(viewport)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = COL_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	viewport.add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_energy = 0.25
	sun.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	viewport.add_child(sun)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10.0
	viewport.add_child(camera)
	_house = Node3D.new()
	viewport.add_child(_house)
	_build_overlay()
	_place_camera()


## Rotation buttons and the help line in the bottom-left corner, the hovered device name on top.
func _build_overlay() -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(box)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for spec: Array in [["rotate_left", -1, tr("Otočit doleva (Q)")], ["rotate_right", 1, tr("Otočit doprava (E)")]]:
		var b: Button = Button.new()
		Icons.set_button(b, spec[0], 40)
		b.custom_minimum_size = Vector2(BUTTON_PX, BUTTON_PX)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = spec[2]
		var dir: int = spec[1]
		b.pressed.connect(func() -> void: rotate_view(dir))
		row.add_child(b)
	_cables_button = Button.new()
	_cables_button.text = " " + tr("Kabely") + " "
	_cables_button.toggle_mode = true
	_cables_button.custom_minimum_size = Vector2(0, BUTTON_PX)
	_cables_button.focus_mode = Control.FOCUS_NONE
	_cables_button.tooltip_text = tr("Ukázat všechny kabely skrz zdi a strop (K)")
	var on_style: StyleBoxFlat = StyleBoxFlat.new()
	on_style.bg_color = Color(0.13, 0.42, 0.85)
	on_style.set_corner_radius_all(4)
	for st: String in ["pressed", "hover_pressed"]:
		_cables_button.add_theme_stylebox_override(st, on_style)
	_cables_button.toggled.connect(set_show_cables)
	row.add_child(_cables_button)
	var help: Label = Label.new()
	help.text = tr("Klik = vypínač / spotřebič / detail krabice · pravé tlačítko = otáčet · Q / E = o 90° · táhni = posun · kolečko = zoom · K = kabely")
	help.add_theme_font_size_override("font_size", HELP_SIZE)
	help.add_theme_color_override("font_color", Color(0.85, 0.87, 0.9))
	help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	help.add_theme_constant_override("outline_size", 4)
	box.add_child(help)
	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", LABEL_SIZE)
	_name_label.add_theme_color_override("font_color", Color.WHITE)
	_name_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_name_label.add_theme_constant_override("outline_size", 6)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.visible = false
	add_child(_name_label)


## Horizontal direction the camera looks in.
func view_dir() -> Vector2:
	return Vector2(-1, -1).normalized().rotated(deg_to_rad(yaw_deg))


## Turns the camera to any angle; the see-through front walls follow.
func set_yaw(deg: float) -> void:
	yaw_deg = fposmod(deg, 360.0)
	_place_camera()
	set_front_walls(view_dir())


## Quarter turn (dir ±1, or more quarters) to the next multiple of 90°, animated when on screen.
func rotate_view(dir: int) -> void:
	var from: float = yaw_deg
	if _yaw_tween != null and _yaw_tween.is_running():
		_yaw_tween.kill()
	var to: float = roundf(from / 90.0) * 90.0 + dir * 90.0
	if not is_inside_tree():
		set_yaw(to)
		return
	_yaw_tween = create_tween()
	_yaw_tween.tween_method(set_yaw, from, to, TURN_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Centres the camera on the house and zooms so all of it fits with a metre to spare.
func fit() -> void:
	var r: Rect2 = Rect2()
	var first: bool = true
	for room: Dictionary in ctl.inst.plan.rooms:
		r = room["rect"] if first else r.merge(room["rect"])
		first = false
	for id: String in ctl.inst.devices:
		var p: Vector2 = (ctl.inst.devices[id] as PlacedDevice).position
		r = Rect2(p, Vector2.ZERO) if first else r.expand(p)
		first = false
	_target = Vector3(r.get_center().x, 1.0, r.get_center().y)
	var aspect: float = size.x / size.y if size.y > 0.0 else 1.6
	camera.size = clampf(maxf(r.size.length() * 0.68, r.size.length() / aspect) + 1.5, ZOOM_MIN, ZOOM_MAX)
	_place_camera()


func _place_camera() -> void:
	var vd: Vector2 = view_dir()
	var pitch: float = deg_to_rad(PITCH_DEG)
	var back: Vector3 = Vector3(-vd.x * cos(pitch), sin(pitch), -vd.y * cos(pitch))
	var pos: Vector3 = _target + back * CAM_DISTANCE
	camera.transform = Transform3D(Basis.looking_at(_target - pos, Vector3.UP), pos)
	camera.near = 0.1
	camera.far = CAM_DISTANCE * 3.0


# ---- input ----

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _panning:
			_pan(mm.relative)
		if _rotating:
			if _yaw_tween != null and _yaw_tween.is_running():
				_yaw_tween.kill()
			set_yaw(yaw_deg - mm.relative.x * DRAG_DEG_PER_PX)
		_update_hover(mm.position)
		accept_event()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom(1.0 / ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom(ZOOM_STEP)
			MOUSE_BUTTON_RIGHT:
				_rotating = mb.pressed
			MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
			MOUSE_BUTTON_LEFT:
				# on a device: use it; on empty space: hold and drag to move the view
				_panning = mb.pressed and _pick(mb.position).is_empty()
				if mb.pressed and not _panning:
					click(mb.position)
		accept_event()
	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / (event as InputEventMagnifyGesture).factor)
		accept_event()
	elif event is InputEventPanGesture:
		_pan(-(event as InputEventPanGesture).delta * PAN_GESTURE_SPEED * camera.size * 10.0 / maxf(size.y, 1.0) * 60.0)
		accept_event()


## Click at a screen position: a switch or socket is used, a panel or junction box opens its detail.
func click(screen_pos: Vector2) -> void:
	var hit: Dictionary = _pick(screen_pos)
	if hit.is_empty():
		return
	var id: String = hit["device"]
	var type_id: String = (ctl.inst.devices[id] as PlacedDevice).type_id
	if type_id == "panel" or type_id == "subpanel" or type_id == "junction_box":
		ctl.open_detail(id)
	else:
		ctl.use_device(id, int(hit["index"]))


func _pick(screen_pos: Vector2) -> Dictionary:
	if not camera.is_inside_tree():
		return {}
	return HouseGeometry.pick(ctl.inst, camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))


func _update_hover(screen_pos: Vector2) -> void:
	var hit: Dictionary = _pick(screen_pos)
	_hover = str(hit.get("device", ""))
	_name_label.visible = not _hover.is_empty()
	if _hover.is_empty():
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	_name_label.text = tr("Rozvodnice") if _hover == Installation.PANEL_ID else CircuitBuilder.display_name(ctl.inst, _hover)
	_name_label.reset_size()
	_name_label.position = screen_pos + Vector2(18.0, -_name_label.size.y - 8.0)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _zoom(factor: float) -> void:
	camera.size = clampf(camera.size * factor, ZOOM_MIN, ZOOM_MAX)


## Moves the looked-at point so the scene follows the mouse (relative: screen pixels).
func _pan(relative: Vector2) -> void:
	var per_px: float = camera.size / maxf(size.y, 1.0)
	var right: Vector3 = camera.transform.basis.x
	var fwd: Vector3 = Vector3(view_dir().x, 0.0, view_dir().y)
	var pitch: float = deg_to_rad(PITCH_DEG)
	_target += (-right * relative.x + fwd * relative.y / sin(pitch)) * per_px
	_place_camera()


## Rebuilds the scene when the model or the floor plan changed, then copies the live state.
func sync_state() -> void:
	var sig: String = "%d|%d" % [ctl.inst.revision, var_to_str(ctl.inst.plan.to_dict()).hash()]
	if sig != _signature:
		_signature = sig
		rebuild()
	for id: String in _lights:
		var lit: bool = bool(ctl.device_state(id).get("lit", false))
		(_lights[id] as OmniLight3D).visible = lit
		var m: StandardMaterial3D = _shades[id]
		m.emission_enabled = lit
		m.emission = COL_LAMP
		m.emission_energy_multiplier = 2.5 if lit else 0.0
	for cid: String in _cables:
		(_cables[cid] as StandardMaterial3D).albedo_color = PlanViewScript.STATE_COLORS[ctl.shown_cable_state(cid)]
	for id: String in _devices:
		var sw: SwitchElement = ctl.sim.circuit.get_element(id) as SwitchElement
		if sw == null:
			continue
		var node: Node3D = _devices[id]
		for i: int in sw.state.size():
			var r: Node3D = node.get_node_or_null("rocker%d" % i)
			if r != null:
				r.position.y = DeviceMeshes.ROCKER_SHIFT if sw.state[i] else -DeviceMeshes.ROCKER_SHIFT


func rebuild() -> void:
	for ch: Node in _house.get_children():
		_house.remove_child(ch)
		ch.free()
	_walls.clear()
	_devices.clear()
	_lights.clear()
	_shades.clear()
	_cables.clear()
	_cable_nodes.clear()
	var plan: FloorPlan = ctl.inst.plan
	_add_box(_house, Vector3(0, -0.06, 0), Vector3(200, 0.1, 200), COL_GROUND)
	for r: Dictionary in plan.rooms:
		var rc: Rect2 = r["rect"]
		var c: Vector2 = rc.get_center()
		_add_box(_house, Vector3(c.x, -0.005, c.y), Vector3(rc.size.x, 0.01, rc.size.y), COL_FLOOR)
	for w: Dictionary in HouseGeometry.wall_boxes(plan):
		var mi: MeshInstance3D = _add_box(_house, w["center"], w["size"], COL_WALL)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# the shadow comes from an invisible twin, so a see-through front wall still keeps a lamp's
		# light inside its own room
		var shadow: MeshInstance3D = _add_box(_house, w["center"], w["size"], COL_WALL)
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_walls.append({"node": mi, "mat": mi.material_override, "a": w["a"], "b": w["b"]})
	for id: String in ctl.inst.devices:
		var d: PlacedDevice = ctl.inst.devices[id]
		var node: Node3D = DeviceMeshes.make(d.type_id, id)
		node.position = HouseGeometry.device_anchor(ctl.inst, id)
		if HouseGeometry.device_axis(ctl.inst, id) == Vector2.DOWN:
			node.rotation.y = -PI / 2.0  # local x (along the wall) onto world +z
		_house.add_child(node)
		_devices[id] = node
		if d.type_id == "light":
			var shade: MeshInstance3D = node.get_node("shade")
			_shades[id] = shade.material_override
			var lamp: OmniLight3D = OmniLight3D.new()
			lamp.light_color = COL_LAMP
			lamp.light_energy = LIGHT_ENERGY
			lamp.omni_range = LIGHT_RANGE
			lamp.shadow_enabled = true
			lamp.position = Vector3(d.position.x, LIGHT_Y, d.position.y)
			_house.add_child(lamp)
			_lights[id] = lamp
	for cid: String in ctl.inst.cables:
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.roughness = 0.5
		mat.no_depth_test = show_cables
		mat.render_priority = 1 if show_cables else 0
		_cables[cid] = mat
		_cable_nodes[cid] = [] as Array[MeshInstance3D]
		var pts: PackedVector3Array = HouseGeometry.cable_polyline(ctl.inst, cid)
		for i: int in range(1, pts.size()):
			_add_cable_segment(cid, pts[i - 1], pts[i], mat)
	set_front_walls(view_dir())


## One cable segment as a thin bar along p-q (any direction, diagonals too), on the wall centre
## line: a solid wall hides it, a see-through front wall shows it. A segment that runs off the walls
## (across the ceiling) is hidden unless the cable x-ray is on.
func _add_cable_segment(cid: String, p: Vector3, q: Vector3, mat: StandardMaterial3D) -> void:
	var d: Vector3 = q - p
	var up: Vector3 = Vector3.FORWARD if absf(d.normalized().y) > 0.99 else Vector3.UP
	var mid: Vector3 = (p + q) / 2.0
	var seg: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(CABLE_T, CABLE_T, d.length() + CABLE_T)
	seg.mesh = bm
	seg.material_override = mat
	seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seg.transform = Transform3D(Basis.looking_at(d, up), mid)
	var in_wall: bool = ctl.inst.plan.wall_axis_at(Vector2(p.x, p.z)) != Vector2.ZERO \
		and ctl.inst.plan.wall_axis_at(Vector2(q.x, q.z)) != Vector2.ZERO \
		and ctl.inst.plan.wall_axis_at(Vector2(mid.x, mid.z)) != Vector2.ZERO
	seg.set_meta("in_wall", in_wall)
	seg.visible = in_wall or show_cables
	_house.add_child(seg)
	(_cable_nodes[cid] as Array).append(seg)


## Cable x-ray: every cable drawn through walls and ceiling, so a circuit can be followed.
func set_show_cables(on: bool) -> void:
	show_cables = on
	for cid: String in _cable_nodes:
		(_cables[cid] as StandardMaterial3D).no_depth_test = on
		(_cables[cid] as StandardMaterial3D).render_priority = 1 if on else 0
		for seg: MeshInstance3D in _cable_nodes[cid]:
			seg.visible = on or bool(seg.get_meta("in_wall"))
	if _cables_button != null:
		_cables_button.set_pressed_no_signal(on)


## Walls facing the camera become see-through; the others are solid. Shadows never change.
func set_front_walls(dir: Vector2) -> void:
	_view_dir = dir
	for w: Dictionary in _walls:
		var front: bool = HouseGeometry.is_front_wall(ctl.inst.plan, w["a"], w["b"], dir)
		var mat: StandardMaterial3D = w["mat"]
		mat.albedo_color.a = FRONT_WALL_ALPHA if front else 1.0
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if front else BaseMaterial3D.TRANSPARENCY_DISABLED


func _add_box(parent: Node3D, center: Vector3, size: Vector3, col: Color) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.9
	mi.material_override = mat
	mi.position = center
	parent.add_child(mi)
	return mi


# ---- for tests ----

func wall_nodes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for w: Dictionary in _walls:
		out.append(w["node"])
	return out


func cable_segments(cid: String) -> Array[MeshInstance3D]:
	return _cable_nodes.get(cid, [] as Array[MeshInstance3D])


func light_nodes() -> Dictionary:
	return _lights


func device_node(id: String) -> Node3D:
	return _devices.get(id)


## Alpha of the wall piece a-b, -1 when there is no such piece.
func wall_alpha(a: Vector2, b: Vector2) -> float:
	for w: Dictionary in _walls:
		if (w["a"] as Vector2).distance_to(a) < 1e-3 and (w["b"] as Vector2).distance_to(b) < 1e-3:
			return (w["mat"] as StandardMaterial3D).albedo_color.a
	return -1.0
