class_name FloorPlan
extends RefCounted
## Walls (centreline segments, door openings are gaps) and rooms, in metres.

const WALL_THICKNESS: float = 0.15  # m, for drawing only
const DOOR_WIDTH: float = 0.9  # m
const PLAN_KITCHEN: String = "kitchen_hallway"
const PLAN_FLAT: String = "flat_2kk"
const PLAN_EMPTY: String = "empty"
const PLAN_GARAGE: String = "garage"
const PLAN_CABIN: String = "cabin"
const MIN_ROOM_SIZE: float = 1.0  # m
const _EPS: float = 1e-4
const _TIE_EPS: float = 1e-3  # in grid steps: clicks that differ by float noise round the same way

var walls: Array[PackedVector2Array] = []
var rooms: Array[Dictionary] = []
var doors: Array[Vector2] = []  # door centres, each on a room edge


static func create(plan_id: String) -> FloorPlan:
	match plan_id:
		PLAN_KITCHEN:
			return kitchen_hallway()
		PLAN_FLAT:
			return flat_2kk()
		PLAN_GARAGE:
			return garage()
		PLAN_CABIN:
			return cabin()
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


## Chapter 2: the house hallway with the panel; across a 17 m yard a garage with a workshop behind it.
static func garage() -> FloorPlan:
	var p: FloorPlan = FloorPlan.new()
	p.rooms.append({"name": String(TranslationServer.translate("Chodba")), "rect": Rect2(0, 0, 3, 4)})
	p.rooms.append({"name": String(TranslationServer.translate("Garáž")), "rect": Rect2(20, 0, 6, 5)})
	p.rooms.append({"name": String(TranslationServer.translate("Dílna")), "rect": Rect2(20, 5, 6, 3)})
	for d: Vector2 in [Vector2(1.5, 4), Vector2(20, 2.5), Vector2(23, 0), Vector2(23, 5)]:
		p.doors.append(d)
	p.rebuild_walls()
	return p


## Chapter 2: the house hallway with the main panel; at the end of a 25 m garden a cabin (chata).
static func cabin() -> FloorPlan:
	var p: FloorPlan = FloorPlan.new()
	p.rooms.append({"name": String(TranslationServer.translate("Chodba")), "rect": Rect2(0, 0, 3, 4)})
	p.rooms.append({"name": String(TranslationServer.translate("Pokoj")), "rect": Rect2(28, 0, 5, 4)})
	p.rooms.append({"name": String(TranslationServer.translate("Kuchyňka")), "rect": Rect2(28, 4, 5, 3)})
	for d: Vector2 in [Vector2(1.5, 4), Vector2(28, 2.5), Vector2(30.5, 4)]:
		p.doors.append(d)
	p.rebuild_walls()
	return p


static func flat_2kk() -> FloorPlan:
	var p: FloorPlan = FloorPlan.new()
	p.rooms.append({"name": String(TranslationServer.translate("Předsíň")), "rect": Rect2(0, 0, 2.5, 3.5)})
	p.rooms.append({"name": String(TranslationServer.translate("Obývák s kuchyní")), "rect": Rect2(2.5, 0, 5.5, 3.5)})
	p.rooms.append({"name": String(TranslationServer.translate("Koupelna")), "rect": Rect2(0, 3.5, 2.5, 2.5)})
	p.rooms.append({"name": String(TranslationServer.translate("Ložnice")), "rect": Rect2(2.5, 3.5, 4.0, 3.0)})
	for d: Vector2 in [Vector2(0, 1.45), Vector2(2.5, 1.75), Vector2(1.25, 3.5), Vector2(4.55, 3.5)]:
		p.doors.append(d)
	p.rebuild_walls()
	return p


## Derives walls from the room rectangles: collinear overlapping or touching edges are merged,
## then a DOOR_WIDTH gap is cut around every door lying on a merged wall.
func rebuild_walls() -> void:
	walls.clear()
	for m: Dictionary in _merged_spans():
		var horizontal: bool = m["horizontal"]
		var c: float = m["c"]
		var lo: float = m["lo"]
		var hi: float = m["hi"]
		var gaps: Array = []
		for d: Vector2 in doors:
			var along: float = d.x if horizontal else d.y
			var across: float = d.y if horizontal else d.x
			if absf(across - c) <= _EPS and along >= lo - _EPS and along <= hi + _EPS:
				gaps.append([along - DOOR_WIDTH / 2.0, along + DOOR_WIDTH / 2.0])
		gaps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var pos: float = lo
		for g: Array in gaps:
			_add_piece(horizontal, c, pos, minf(g[0], hi))
			pos = maxf(pos, g[1])
		_add_piece(horizontal, c, pos, hi)


## Room edges with collinear overlapping or touching ones merged (before door gaps):
## [{"horizontal", "c", "lo", "hi"}, ...] in a stable order.
func _merged_spans() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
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
		var line: Dictionary = lines[k]
		var spans: Array = line["spans"]
		spans.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var merged: Array = []
		for sp: Array in spans:
			if not merged.is_empty() and sp[0] <= (merged[-1] as Array)[1] + _EPS:
				(merged[-1] as Array)[1] = maxf((merged[-1] as Array)[1], sp[1])
			else:
				merged.append([sp[0], sp[1]])
		for m: Array in merged:
			out.append({"horizontal": (k as String).begins_with("h"), "c": line["c"], "lo": m[0], "hi": m[1]})
	return out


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
		var new_rect: Rect2 = Rect2(float(rc[0]), float(rc[1]), float(rc[2]), float(rc[3]))
		for other: Dictionary in p.rooms:
			if _overlaps(other["rect"], new_rect):
				return null
		p.rooms.append({"name": e["name"], "rect": new_rect})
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


## Direction of the wall the point lies on (Vector2.RIGHT = horizontal, Vector2.DOWN = vertical);
## Vector2.ZERO when it lies on no wall line. Based on the merged wall spans, not on single rooms.
func wall_axis_at(pt: Vector2, tol: float = 0.01) -> Vector2:
	for m: Dictionary in _merged_spans():
		var horizontal: bool = m["horizontal"]
		var along: float = pt.x if horizontal else pt.y
		var across: float = pt.y if horizontal else pt.x
		if absf(across - float(m["c"])) <= tol and along >= float(m["lo"]) - tol and along <= float(m["hi"]) + tol:
			return Vector2.RIGHT if horizontal else Vector2.DOWN
	return Vector2.ZERO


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


## Nearest grid line (ties round up, float noise below _TIE_EPS grid steps does not flip them).
static func grid_round(v: float) -> float:
	return floorf(v / Catalog.GRID + 0.5 + _TIE_EPS) * Catalog.GRID


## Grid line at or below v (same tolerance).
static func grid_floor(v: float) -> float:
	return floorf(v / Catalog.GRID + _TIE_EPS) * Catalog.GRID


static func grid_snap(p: Vector2) -> Vector2:
	return Vector2(grid_round(p.x), grid_round(p.y))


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
			# grid is global: a wall piece starting off-grid (next to a door) must not shift the grid
			var a_along: float = a.x if absf(dir.x) > 0.5 else a.y
			var sign_d: float = dir.x + dir.y
			var world: float = a_along + sign_d * s
			var sn: float = clampf(sign_d * (grid_round(world) - a_along), 0.0, seg_len)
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


# ---- edits (return "" = OK, otherwise a Czech message; the plan is unchanged on error) ----

func duplicate_plan() -> FloorPlan:
	var p: FloorPlan = FloorPlan.new()
	for r: Dictionary in rooms:
		p.rooms.append(r.duplicate())
	p.doors = doors.duplicate()
	p.rebuild_walls()
	return p


## Takes over rooms, doors and walls of `other` in place (references to this plan stay valid).
func assign_from(other: FloorPlan) -> void:
	rooms = other.rooms
	doors = other.doors
	walls = other.walls


## Rooms that only share an edge do not overlap; Rect2 is 32-bit, so shared edges can differ by
## float noise and the test shrinks one rect by _EPS.
static func _overlaps(a: Rect2, b: Rect2) -> bool:
	return a.grow(-_EPS).intersects(b, false)


func add_room(room_name: String, rect: Rect2) -> String:
	var g: float = Catalog.GRID
	var pos: Vector2 = (rect.position / g).round() * g
	var end: Vector2 = (rect.end / g).round() * g
	var rc: Rect2 = Rect2(pos, end - pos)
	if rc.size.x < MIN_ROOM_SIZE - _EPS or rc.size.y < MIN_ROOM_SIZE - _EPS:
		return tr("Místnost je moc malá (nejméně 1 × 1 m).")
	for r: Dictionary in rooms:
		if _overlaps(r["rect"], rc):
			return tr("Místnosti se nesmí překrývat.")
	var nm: String = room_name.strip_edges()
	if nm.is_empty():
		nm = String(tr("Místnost %d")) % (rooms.size() + 1)
	rooms.append({"name": nm, "rect": rc})
	rebuild_walls()
	return ""


func remove_room(index: int) -> String:
	if index < 0 or index >= rooms.size():
		return tr("Taková místnost není.")
	rooms.remove_at(index)
	for i: int in range(doors.size() - 1, -1, -1):
		if not _on_room_edge(doors[i]):
			doors.remove_at(i)
	rebuild_walls()
	return ""


func rename_room(index: int, room_name: String) -> String:
	if index < 0 or index >= rooms.size():
		return tr("Taková místnost není.")
	var nm: String = room_name.strip_edges()
	if nm.is_empty():
		return tr("Název nesmí být prázdný.")
	rooms[index]["name"] = nm
	return ""


## Snaps to the nearest wall (max 0.4 m); the opening's edges lie on the grid.
func add_door(point: Vector2) -> String:
	var best_d: float = INF
	var best: Vector2 = point
	var best_span: Dictionary = {}
	var best_along: float = 0.0
	for m: Dictionary in _merged_spans():
		var horizontal: bool = m["horizontal"]
		var along: float = clampf(point.x if horizontal else point.y, m["lo"], m["hi"])
		var q: Vector2 = Vector2(along, m["c"]) if horizontal else Vector2(m["c"], along)
		var d: float = q.distance_to(point)
		if d < best_d:
			best_d = d
			best_span = m
			best_along = along
	if best_span.is_empty() or best_d > 0.4:
		return tr("Dveře musí být na zdi.")
	# centre on an odd multiple of half a grid step, so both edges of the opening lie on the grid
	var along_s: float = grid_floor(best_along) + Catalog.GRID / 2.0
	var lo: float = best_span["lo"]
	var hi: float = best_span["hi"]
	if along_s - lo < DOOR_WIDTH / 2.0 - _EPS or hi - along_s < DOOR_WIDTH / 2.0 - _EPS:
		return tr("Dveře se sem nevejdou — zeď je krátká nebo jsou u rohu.")
	var stub_lo: float = along_s - DOOR_WIDTH / 2.0 - lo
	var stub_hi: float = hi - (along_s + DOOR_WIDTH / 2.0)
	for stub: float in [stub_lo, stub_hi]:
		if stub > _EPS and stub < Catalog.GRID - _EPS:
			return tr("Mezi dveřmi a koncem zdi by zbyl úzký kousek zdi (méně než 10 cm).")
	var horizontal_s: bool = best_span["horizontal"]
	var c: float = best_span["c"]
	var centre: Vector2 = Vector2(along_s, c) if horizontal_s else Vector2(c, along_s)
	for d: Vector2 in doors:
		var same_line: bool = absf((d.y if horizontal_s else d.x) - c) <= _EPS
		var d_along: float = d.x if horizontal_s else d.y
		if same_line and absf(d_along - along_s) < DOOR_WIDTH - _EPS:
			return tr("Dveře by se překrývaly s jinými dveřmi.")
		var between: float = absf(d_along - along_s) - DOOR_WIDTH
		if same_line and between > _EPS and between < Catalog.GRID - _EPS:
			return tr("Mezi dveřmi by zbyl úzký kousek zdi (méně než 10 cm).")
	doors.append(centre)
	rebuild_walls()
	return ""


func remove_door(index: int) -> String:
	if index < 0 or index >= doors.size():
		return tr("Takové dveře nejsou.")
	doors.remove_at(index)
	rebuild_walls()
	return ""
