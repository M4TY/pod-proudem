class_name HouseView
extends SubViewportContainer
## 3D view of the house: walls, floors, devices, cables and real lights built from the model
## (HouseGeometry), refreshed from the EditorController every frame. Holds no model state of its own.

const PlanViewScript := preload("res://scenes/editor/plan_view.gd")
const FRONT_WALL_ALPHA: float = 0.15
const COL_WALL := Color(0.93, 0.92, 0.89)
const COL_FLOOR := Color(0.78, 0.72, 0.62)
const COL_GROUND := Color(0.3, 0.33, 0.3)
const COL_SKY := Color(0.12, 0.13, 0.15)
const COL_LAMP := Color(1.0, 0.86, 0.66)
const CABLE_T: float = 0.03  # m, cable trace height / width off the wall
const LIGHT_Y: float = 2.5
const LIGHT_RANGE: float = 4.5
const LIGHT_ENERGY: float = 2.0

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
var _view_dir: Vector2 = Vector2(-0.70710678, -0.70710678)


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
		(_cables[cid] as StandardMaterial3D).albedo_color = PlanViewScript.STATE_COLORS[ctl.cable_state(cid)]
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
	var plan: FloorPlan = ctl.inst.plan
	_add_box(_house, Vector3(0, -0.06, 0), Vector3(200, 0.1, 200), COL_GROUND)
	for r: Dictionary in plan.rooms:
		var rc: Rect2 = r["rect"]
		var c: Vector2 = rc.get_center()
		_add_box(_house, Vector3(c.x, -0.005, c.y), Vector3(rc.size.x, 0.01, rc.size.y), COL_FLOOR)
	for w: Dictionary in HouseGeometry.wall_boxes(plan):
		var mi: MeshInstance3D = _add_box(_house, w["center"], w["size"], COL_WALL)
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
		_cables[cid] = mat
		var pts: PackedVector3Array = HouseGeometry.cable_polyline(ctl.inst, cid)
		for i: int in range(1, pts.size()):
			var seg: MeshInstance3D = MeshInstance3D.new()
			var bm: BoxMesh = BoxMesh.new()
			bm.size = _segment_size(pts[i - 1], pts[i])
			seg.mesh = bm
			seg.material_override = mat
			seg.position = (pts[i - 1] + pts[i]) / 2.0
			_house.add_child(seg)
	set_front_walls(_view_dir)


## Size of the box drawing one cable segment: thin, but through the wall when it runs on one.
func _segment_size(p: Vector3, q: Vector3) -> Vector3:
	var d: Vector3 = q - p
	var len: float = d.length() + CABLE_T
	var through: float = FloorPlan.WALL_THICKNESS + 0.02
	var mid: Vector2 = Vector2((p.x + q.x) / 2.0, (p.z + q.z) / 2.0)
	var axis: Vector2 = ctl.inst.plan.wall_axis_at(mid)
	if absf(d.y) > 1e-4:  # vertical drop
		if axis == Vector2.RIGHT:
			return Vector3(CABLE_T, len, through)
		if axis == Vector2.DOWN:
			return Vector3(through, len, CABLE_T)
		return Vector3(CABLE_T, len, CABLE_T)
	if absf(d.x) >= absf(d.z):
		return Vector3(len, CABLE_T, through if axis == Vector2.RIGHT else CABLE_T)
	return Vector3(through if axis == Vector2.DOWN else CABLE_T, CABLE_T, len)


## Walls facing the camera become see-through (and cast no shadow); the others are solid.
func set_front_walls(view_dir: Vector2) -> void:
	_view_dir = view_dir
	for w: Dictionary in _walls:
		var front: bool = HouseGeometry.is_front_wall(ctl.inst.plan, w["a"], w["b"], view_dir)
		var mat: StandardMaterial3D = w["mat"]
		mat.albedo_color.a = FRONT_WALL_ALPHA if front else 1.0
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if front else BaseMaterial3D.TRANSPARENCY_DISABLED
		(w["node"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if front \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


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
