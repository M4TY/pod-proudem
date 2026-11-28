class_name FloorPlan
extends RefCounted
## Walls (centreline segments, door openings are gaps) and rooms, in metres.

const WALL_THICKNESS: float = 0.15  # m, for drawing only

var walls: Array[PackedVector2Array] = []
var rooms: Array[Dictionary] = []


func _add_wall(a: Vector2, b: Vector2) -> void:
	walls.append(PackedVector2Array([a, b]))


static func kitchen_hallway() -> FloorPlan:
	var p: FloorPlan = FloorPlan.new()
	p._add_wall(Vector2(0, 0), Vector2(5.5, 0))
	p._add_wall(Vector2(0, 0), Vector2(0, 3.5))
	p._add_wall(Vector2(0, 3.5), Vector2(4, 3.5))
	p._add_wall(Vector2(4, 0), Vector2(4, 1.0))  # shared wall, door y 1.0-1.9
	p._add_wall(Vector2(4, 1.9), Vector2(4, 3.5))
	p._add_wall(Vector2(4, 3.5), Vector2(4, 5))
	p._add_wall(Vector2(5.5, 0), Vector2(5.5, 5))
	p._add_wall(Vector2(4, 5), Vector2(4.3, 5))  # entrance door x 4.3-5.2
	p._add_wall(Vector2(5.2, 5), Vector2(5.5, 5))
	p.rooms.append({"name": TranslationServer.translate("Kuchyň"), "rect": Rect2(0, 0, 4, 3.5)})
	p.rooms.append({"name": TranslationServer.translate("Chodba"), "rect": Rect2(4, 0, 1.5, 5)})
	return p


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
