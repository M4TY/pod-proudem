class_name HouseGeometry
extends RefCounted
## Pure geometry of the 3D house view, built from the model. A floor-plan point (x, y) in metres
## maps to Vector3(x, height, y). No nodes here: HouseView turns these numbers into meshes.

const WALL_HEIGHT: float = 2.7  # m
const _EPS: float = 1e-3


## One box per wall piece of `plan.walls` (door gaps already cut):
## [{"center": Vector3, "size": Vector3, "a": Vector2, "b": Vector2}, ...].
static func wall_boxes(plan: FloorPlan) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t: float = FloorPlan.WALL_THICKNESS
	for seg: PackedVector2Array in plan.walls:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var mid: Vector2 = (a + b) / 2.0
		var horizontal: bool = absf(a.y - b.y) < _EPS
		var length: float = a.distance_to(b)
		var size: Vector3 = Vector3(length + t, WALL_HEIGHT, t) if horizontal else Vector3(t, WALL_HEIGHT, length + t)
		out.append({"center": Vector3(mid.x, WALL_HEIGHT / 2.0, mid.y), "size": size, "a": a, "b": b})
	return out


## True when the wall piece a-b lies on an edge of some room whose outward normal points towards
## the camera. `view_dir`: horizontal direction the camera looks in (normalised).
static func is_front_wall(plan: FloorPlan, a: Vector2, b: Vector2, view_dir: Vector2) -> bool:
	var mid: Vector2 = (a + b) / 2.0
	var horizontal: bool = absf(a.y - b.y) < _EPS
	for r: Dictionary in plan.rooms:
		var rc: Rect2 = r["rect"]
		var normals: Array[Vector2] = []
		if horizontal and mid.x > rc.position.x - _EPS and mid.x < rc.end.x + _EPS:
			if absf(mid.y - rc.position.y) < _EPS:
				normals.append(Vector2.UP)
			elif absf(mid.y - rc.end.y) < _EPS:
				normals.append(Vector2.DOWN)
		elif not horizontal and mid.y > rc.position.y - _EPS and mid.y < rc.end.y + _EPS:
			if absf(mid.x - rc.position.x) < _EPS:
				normals.append(Vector2.LEFT)
			elif absf(mid.x - rc.end.x) < _EPS:
				normals.append(Vector2.RIGHT)
		for n: Vector2 in normals:
			if n.dot(-view_dir) > _EPS:
				return true
	return false


static func device_anchor(inst: Installation, id: String) -> Vector3:
	var d: PlacedDevice = inst.devices[id]
	return Vector3(d.position.x, float(Catalog.device(d.type_id)["height"]), d.position.y)


## Direction of the wall the device sits on (Vector2.RIGHT / DOWN); ZERO for a ceiling light or a
## device standing in the open.
static func device_axis(inst: Installation, id: String) -> Vector2:
	var d: PlacedDevice = inst.devices[id]
	if not bool(Catalog.device(d.type_id).get("wall", false)):
		return Vector2.ZERO
	return inst.plan.wall_axis_at(d.position)


## (width along the wall, height, depth across the wall). The depth is more than the wall thickness,
## so a device on a wall shows on both sides of it.
static func device_size(type_id: String) -> Vector3:
	var through: float = FloorPlan.WALL_THICKNESS + 0.04
	match type_id:
		"junction_box":
			return Vector3(0.12, 0.12, through)
		"panel":
			return Vector3(0.4, 0.5, FloorPlan.WALL_THICKNESS + 0.1)
		"subpanel":
			return Vector3(0.3, 0.36, FloorPlan.WALL_THICKNESS + 0.08)
		"light":
			return Vector3(0.3, 0.06, 0.3)
		"boiler":
			return Vector3(0.45, 0.8, FloorPlan.WALL_THICKNESS + 0.5)
	return Vector3(0.12, 0.12, through)  # switches and sockets (a bit oversized, to read well)


## Device size in world axes: along the wall becomes x for a horizontal wall, z for a vertical one.
static func device_world_size(inst: Installation, id: String) -> Vector3:
	var s: Vector3 = device_size((inst.devices[id] as PlacedDevice).type_id)
	return Vector3(s.z, s.y, s.x) if device_axis(inst, id) == Vector2.DOWN else s


## Cable route: drop from the start device to the route height, the path points, drop to the end
## device. Points that repeat the previous one are left out.
static func cable_polyline(inst: Installation, cable_id: String) -> PackedVector3Array:
	var c: Cable = inst.cables[cable_id]
	var h: float = Catalog.CABLE_ROUTE_HEIGHT
	var a: Vector3 = device_anchor(inst, c.from_device)
	var b: Vector3 = device_anchor(inst, c.to_device)
	var raw: Array[Vector3] = [a, Vector3(a.x, h, a.z)]
	for p: Vector2 in c.path:
		raw.append(Vector3(p.x, h, p.y))
	raw.append(Vector3(b.x, h, b.z))
	raw.append(b)
	var out: PackedVector3Array = PackedVector3Array()
	for p: Vector3 in raw:
		if out.is_empty() or out[out.size() - 1].distance_to(p) > 1e-6:
			out.append(p)
	return out


## Nearest device hit by the ray: {"device": id, "index": rocker} or {} on a miss. Walls never block
## (front walls are see-through). index is 1 only for the half of a double switch (switch_5) on the
## positive side of its wall axis (world +x on a horizontal wall, +z on a vertical one) — the same
## side HouseView draws rocker 1 on, so the rocker you click is the rocker that moves.
static func pick(inst: Installation, origin: Vector3, dir: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = INF
	for id: String in inst.devices:
		var centre: Vector3 = device_anchor(inst, id)
		var size: Vector3 = device_world_size(inst, id)
		var box: AABB = AABB(centre - size / 2.0, size)
		var hit: Variant = box.intersects_ray(origin, dir)
		if hit == null:
			continue
		var d: float = origin.distance_to(hit)
		if d < best_d:
			best_d = d
			var index: int = 0
			var along: Vector3 = Vector3(0, 0, 1) if device_axis(inst, id) == Vector2.DOWN else Vector3(1, 0, 0)
			if (inst.devices[id] as PlacedDevice).type_id == "switch_5" and ((hit as Vector3) - centre).dot(along) > 0.0:
				index = 1
			best = {"device": id, "index": index}
	return best
