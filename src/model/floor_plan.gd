class_name FloorPlan
extends RefCounted
## Walls (centreline segments, door openings are gaps) and rooms, in metres.

const WALL_THICKNESS: float = 0.15  # m, for drawing only
const DOOR_WIDTH: float = 0.9  # m
const PLAN_KITCHEN: String = "kitchen_hallway"
const PLAN_FLAT: String = "flat_2kk"
const PLAN_EMPTY: String = "empty"
const _EPS: float = 1e-4

var walls: Array[PackedVector2Array] = []
var rooms: Array[Dictionary] = []
var doors: Array[Vector2] = []  # door centres, each on a room edge


static func create(plan_id: String) -> FloorPlan:
	match plan_id:
		PLAN_KITCHEN:
			return kitchen_hallway()
		PLAN_FLAT:
			return flat_2kk()
		PLAN_EMPTY:
			return FloorPlan.new()
	return null


static func kitchen_hallway() -> FloorPlan:
	var p: FloorPlan = FloorPlan.new()
	p.rooms.append({"name": String(TranslationServer.translate("Kuchyň")), "rect": Rect2(0, 0, 4, 3.5)})
	p.rooms.append({"name": String(TranslationServer.translate("Chodba")), "rect": Rect2(4, 0, 1.5, 5)})
	p.doors.append(Vector2(4, 1.45))
	p.doors.append(Vector2(4.75, 5))
	p.rebuild_walls()
	return p


static func flat_2kk() -> FloorPlan:
	var p: FloorPlan = FloorPlan.new()
	p.rooms.append({"name": String(TranslationServer.translate("Předsíň")), "rect": Rect2(0, 0, 2.5, 3.5)})
	p.rooms.append({"name": String(TranslationServer.translate("Obývák s kuchyní")), "rect": Rect2(2.5, 0, 5.5, 3.5)})
	p.rooms.append({"name": String(TranslationServer.translate("Koupelna")), "rect": Rect2(0, 3.5, 2.5, 2.5)})
	p.rooms.append({"name": String(TranslationServer.translate("Ložnice")), "rect": Rect2(2.5, 3.5, 4.0, 3.0)})
	for d: Vector2 in [Vector2(0, 1.5), Vector2(2.5, 1.75), Vector2(1.25, 3.5), Vector2(4.5, 3.5)]:
		p.doors.append(d)
	p.rebuild_walls()
	return p


## Derives walls from the room rectangles: collinear overlapping or touching edges are merged,
## then a DOOR_WIDTH gap is cut around every door lying on a merged wall.
func rebuild_walls() -> void:
	walls.clear()
	# Key: orientation + rounded line coordinate -> {"c": coordinate, "spans": [[lo, hi], ...]}.
	var lines: Dictionary = {}
	for r: Dictionary in rooms:
		var rc: Rect2 = r["rect"]
		_add_edge(lines, true, rc.position.y, rc.position.x, rc.end.x)
		_add_edge(lines, true, rc.end.y, rc.position.x, rc.end.x)
		_add_edge(lines, false, rc.position.x, rc.position.y, rc.end.y)
		_add_edge(lines, false, rc.end.x, rc.position.y, rc.end.y)
	var keys: Array = lines.keys()
	keys.sort()
	for k: Variant in keys:
		var horizontal: bool = (k as String).begins_with("h")
		var line: Dictionary = lines[k]
		var c: float = line["c"]
		var spans: Array = line["spans"]
		spans.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var merged: Array = []
		for sp: Array in spans:
			if not merged.is_empty() and sp[0] <= (merged[-1] as Array)[1] + _EPS:
				(merged[-1] as Array)[1] = maxf((merged[-1] as Array)[1], sp[1])
			else:
				merged.append([sp[0], sp[1]])
		for m: Array in merged:
			var gaps: Array = []
			for d: Vector2 in doors:
				var along: float = d.x if horizontal else d.y
				var across: float = d.y if horizontal else d.x
				if absf(across - c) <= _EPS and along >= m[0] - _EPS and along <= m[1] + _EPS:
					gaps.append([along - DOOR_WIDTH / 2.0, along + DOOR_WIDTH / 2.0])
			gaps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			var pos: float = m[0]
			for g: Array in gaps:
				_add_piece(horizontal, c, pos, minf(g[0], m[1]))
				pos = maxf(pos, g[1])
			_add_piece(horizontal, c, pos, m[1])


static func _add_edge(lines: Dictionary, horizontal: bool, c: float, lo: float, hi: float) -> void:
	var key: String = ("h" if horizontal else "v") + str(roundi(c / _EPS))
	if not lines.has(key):
		lines[key] = {"c": c, "spans": []}
	(lines[key]["spans"] as Array).append([lo, hi])


func _add_piece(horizontal: bool, c: float, lo: float, hi: float) -> void:
	if hi - lo <= _EPS:
		return
	if horizontal:
		walls.append(PackedVector2Array([Vector2(lo, c), Vector2(hi, c)]))
	else:
		walls.append(PackedVector2Array([Vector2(c, lo), Vector2(c, hi)]))


func to_dict() -> Dictionary:
	var rs: Array = []
	for r: Dictionary in rooms:
		var rc: Rect2 = r["rect"]
		rs.append({"name": String(r["name"]), "rect": [rc.position.x, rc.position.y, rc.size.x, rc.size.y]})
	var ds: Array = []
	for d: Vector2 in doors:
		ds.append([d.x, d.y])
	return {"rooms": rs, "doors": ds}


## Accepts a plan dictionary or a plan id string (old save format); anything else gives null.
static func from_dict(d: Variant) -> FloorPlan:
	if d is String:
		return create(d)
	if not (d is Dictionary and d.has("rooms") and d.has("doors") \
			and d["rooms"] is Array and d["doors"] is Array):
		return null
	var p: FloorPlan = FloorPlan.new()
	for e: Variant in d["rooms"]:
		if not (e is Dictionary and e.get("name") is String and e.get("rect") is Array \
				and (e["rect"] as Array).size() == 4):
			return null
		var rc: Array = e["rect"]
		for v: Variant in rc:
			if not (v is float or v is int) or is_nan(float(v)) or is_inf(float(v)):
				return null
		if float(rc[2]) <= 0.0 or float(rc[3]) <= 0.0:
			return null
		p.rooms.append({"name": e["name"], "rect": Rect2(float(rc[0]), float(rc[1]), float(rc[2]), float(rc[3]))})
	for e: Variant in d["doors"]:
		if not (e is Array and (e as Array).size() == 2):
			return null
		for v: Variant in e:
			if not (v is float or v is int) or is_nan(float(v)) or is_inf(float(v)):
				return null
		var dp: Vector2 = Vector2(float(e[0]), float(e[1]))
		if not p._on_room_edge(dp):
			return null
		p.doors.append(dp)
	p.rebuild_walls()
	return p


func _on_room_edge(pt: Vector2) -> bool:
	for r: Dictionary in rooms:
		var rc: Rect2 = r["rect"]
		var in_x: bool = pt.x >= rc.position.x - _EPS and pt.x <= rc.end.x + _EPS
		var in_y: bool = pt.y >= rc.position.y - _EPS and pt.y <= rc.end.y + _EPS
		if in_x and (absf(pt.y - rc.position.y) <= _EPS or absf(pt.y - rc.end.y) <= _EPS):
			return true
		if in_y and (absf(pt.x - rc.position.x) <= _EPS or absf(pt.x - rc.end.x) <= _EPS):
			return true
	return false


## Snaps p to the nearest wall segment (position along it on the grid, clamped).
func snap_to_wall(p: Vector2, max_dist: float = 0.4) -> Dictionary:
	var best_d: float = INF
	var best: Dictionary = {"ok": false, "point": p, "wall_index": -1, "normal": Vector2.ZERO}
	for i: int in walls.size():
		var a: Vector2 = walls[i][0]
		var b: Vector2 = walls[i][1]
		var seg: Vector2 = b - a
		var seg_len: float = seg.length()
		var dir: Vector2 = seg / seg_len
		var s: float = clampf((p - a).dot(dir), 0.0, seg_len)
		var d: float = (a + dir * s).distance_to(p)
		if d < best_d:
			best_d = d
			var sn: float = clampf(roundf(s / Catalog.GRID) * Catalog.GRID, 0.0, seg_len)
			var normal: Vector2 = Vector2(-dir.y, dir.x)
			if (p - (a + dir * s)).dot(normal) < 0.0:
				normal = -normal
			best = {"ok": true, "point": a + dir * sn, "wall_index": i, "normal": normal}
	if best_d > max_dist:
		best["ok"] = false
	return best


## Ceiling position: only inside a room, snapped to the grid.
func snap_to_ceiling(p: Vector2) -> Dictionary:
	var sp: Vector2 = (p / Catalog.GRID).round() * Catalog.GRID
	return {"ok": room_at(p) != "", "point": sp}


func room_at(p: Vector2) -> String:
	for r: Dictionary in rooms:
		if (r["rect"] as Rect2).has_point(p):
			return r["name"]
	return ""
