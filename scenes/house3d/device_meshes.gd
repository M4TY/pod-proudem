class_name DeviceMeshes
extends RefCounted
## Simple, readable 3D shapes for the devices. Every shape is built centred on the device anchor in
## local axes: x along the wall, y up, z across the wall (it pokes out of both wall faces).
## HouseView rotates the node onto its wall and animates the parts named here.

const COL_PLATE := Color(1.0, 1.0, 1.0)
const COL_ROCKER := Color(0.88, 0.88, 0.86)
const COL_HOLE := Color(0.18, 0.18, 0.2)
const COL_BOX := Color(0.55, 0.57, 0.6)
const COL_PANEL := Color(0.82, 0.83, 0.85)
const COL_PANEL_DOOR := Color(0.7, 0.72, 0.75)
const COL_SHADE := Color(0.95, 0.94, 0.9)
const COL_OUTDOOR := Color(0.55, 0.62, 0.7)
const COL_BOILER := Color(0.93, 0.93, 0.92)
const ROCKER_SHIFT: float = 0.012  # m, a rocker sits this much up (on) or down (off)


## Node3D named `id` with the shape of `type_id`. Parts HouseView updates:
## "rocker0" / "rocker1" (switches), "shade" (light, its material glows when lit).
static func make(type_id: String, id: String) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = id
	var s: Vector3 = HouseGeometry.device_size(type_id)
	match type_id:
		"light":
			var shade: MeshInstance3D = _mesh(_sphere(s.x / 2.0), COL_SHADE)
			shade.name = "shade"
			shade.scale = Vector3(1.0, 0.45, 1.0)
			root.add_child(shade)
		"junction_box":
			var cyl: CylinderMesh = CylinderMesh.new()
			cyl.top_radius = s.x / 2.0
			cyl.bottom_radius = s.x / 2.0
			cyl.height = s.z
			var box: MeshInstance3D = _mesh(cyl, COL_BOX)
			box.rotation.x = PI / 2.0  # cylinder axis across the wall
			root.add_child(box)
		"panel", "subpanel":
			root.add_child(_mesh(_box(s), COL_PANEL))
			var door: MeshInstance3D = _mesh(_box(Vector3(s.x - 0.06, s.y - 0.06, s.z + 0.01)), COL_PANEL_DOOR)
			root.add_child(door)
		"button":  # white plate with a round push-button
			root.add_child(_mesh(_box(s), COL_PLATE))
			var knob: CylinderMesh = CylinderMesh.new()
			knob.top_radius = 0.025
			knob.bottom_radius = 0.025
			knob.height = s.z + 0.014
			var k: MeshInstance3D = _mesh(knob, COL_ROCKER.darkened(0.15))
			k.rotation.x = PI / 2.0
			root.add_child(k)
		"socket_outdoor":  # grey-blue box with a lid on top
			root.add_child(_mesh(_box(s), COL_OUTDOOR))
			var lid: MeshInstance3D = _mesh(_box(Vector3(s.x + 0.01, 0.02, s.z + 0.03)), COL_OUTDOOR.darkened(0.25))
			lid.position.y = s.y / 2.0
			root.add_child(lid)
		"boiler":  # white tank standing across the wall
			var tank: CylinderMesh = CylinderMesh.new()
			tank.top_radius = s.x / 2.0
			tank.bottom_radius = s.x / 2.0
			tank.height = s.y
			root.add_child(_mesh(tank, COL_BOILER))
		"socket":
			root.add_child(_mesh(_box(s), COL_PLATE))
			var hole: CylinderMesh = CylinderMesh.new()
			hole.top_radius = 0.028
			hole.bottom_radius = 0.028
			hole.height = s.z + 0.006
			var h: MeshInstance3D = _mesh(hole, COL_HOLE)
			h.rotation.x = PI / 2.0
			root.add_child(h)
		_:  # switches
			root.add_child(_mesh(_box(s), COL_PLATE))
			var count: int = 2 if type_id == "switch_5" else 1
			var w: float = (s.x - 0.03) / count
			for i: int in count:
				var r: MeshInstance3D = _mesh(_box(Vector3(w - 0.006, 0.05, s.z + 0.012)), COL_ROCKER)
				r.name = "rocker%d" % i
				r.position.x = -s.x / 2.0 + 0.015 + w * (i + 0.5)
				root.add_child(r)
	return root


static func _box(size: Vector3) -> BoxMesh:
	var b: BoxMesh = BoxMesh.new()
	b.size = size
	return b


static func _sphere(r: float) -> SphereMesh:
	var m: SphereMesh = SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return m


static func _mesh(mesh: Mesh, col: Color) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.6
	mi.material_override = mat
	return mi
