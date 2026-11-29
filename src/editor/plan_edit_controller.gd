class_name PlanEditController
extends RefCounted
## Floor-plan painting logic (no nodes): rooms by two corner clicks, doors, rename, erase.
## All edits go through the Installation (undoable); model errors land in `message`.

enum PlanTool { ROOM, DOOR, RENAME, ERASE }

const ERASE_DOOR_RADIUS: float = 0.5  # m, a door this close to the click wins over the room

var _ctl_ref: WeakRef  # weak: EditorController owns this object (both RefCounted)
var tool: int = PlanTool.ROOM
var corner: Vector2 = Vector2.ZERO
var has_corner: bool = false
var rename_index: int = -1  # room being renamed, -1 = none
var message: String = ""


func _init(ctl_: EditorController) -> void:
	_ctl_ref = weakref(ctl_)


func _ctl() -> EditorController:
	return _ctl_ref.get_ref() as EditorController


func set_tool(t: int) -> void:
	cancel()
	tool = t
	message = ""


func cancel() -> void:
	has_corner = false
	rename_index = -1


static func snap_point(p: Vector2) -> Vector2:
	return FloorPlan.grid_snap(p)


func click(p: Vector2) -> void:
	match tool:
		PlanTool.ROOM:
			_click_room(p)
		PlanTool.DOOR:
			_report(_ctl().inst.add_door(p), tr("Dveře přidány."))
		PlanTool.RENAME:
			var i: int = room_index_at(p)
			rename_index = i
			message = tr("Napiš nový název a stiskni Enter.") if i >= 0 else tr("Klikni dovnitř místnosti.")
		PlanTool.ERASE:
			_click_erase(p)


func _click_room(p: Vector2) -> void:
	var sp: Vector2 = snap_point(p)
	if not has_corner:
		corner = sp
		has_corner = true
		message = ""
		return
	has_corner = false
	var rect: Rect2 = Rect2(corner, sp - corner).abs()
	var room_name: String = _free_room_name()
	_report(_ctl().inst.add_room(room_name, rect), tr("Místnost přidána."))


## "Místnost N" with the smallest N not used by any room yet.
func _free_room_name() -> String:
	var used: Array[String] = []
	for r: Dictionary in _ctl().inst.plan.rooms:
		used.append(str(r["name"]))
	var n: int = 1
	while used.has(String(tr("Místnost %d")) % n):
		n += 1
	return String(tr("Místnost %d")) % n


func _click_erase(p: Vector2) -> void:
	var t: Dictionary = erase_target(p)
	if t.is_empty():
		message = tr("Tady není co smazat.")
	elif t.has("door"):
		_report(_ctl().inst.remove_door(int(t["door"])), tr("Dveře smazány."))
	else:
		_report(_ctl().inst.remove_room(int(t["room"])), tr("Místnost smazána."))


## What ERASE would remove at p: {"door": index} (within ERASE_DOOR_RADIUS, nearest) else
## {"room": index} (room containing p), {} when nothing.
func erase_target(p: Vector2) -> Dictionary:
	var best: int = -1
	var best_d: float = ERASE_DOOR_RADIUS
	var doors: Array[Vector2] = _ctl().inst.plan.doors
	for i: int in doors.size():
		var d: float = doors[i].distance_to(p)
		if d <= best_d:
			best_d = d
			best = i
	if best >= 0:
		return {"door": best}
	var r: int = room_index_at(p)
	return {"room": r} if r >= 0 else {}


func room_index_at(p: Vector2) -> int:
	var rooms: Array[Dictionary] = _ctl().inst.plan.rooms
	for i: int in rooms.size():
		if (rooms[i]["rect"] as Rect2).has_point(p):
			return i
	return -1


## Gives the room picked with RENAME its new name.
func rename(room_name: String) -> void:
	if rename_index < 0:
		return
	var err: String = _ctl().inst.rename_room(rename_index, room_name)
	if err.is_empty():
		rename_index = -1
	_report(err, tr("Přejmenováno."))


## Preview for the plan view. ROOM with a corner: {"rect", "ok"}; DOOR: {"door", "ok"};
## ERASE over something: {"door": Vector2} or {"room": Rect2}; otherwise {}.
func preview(p: Vector2) -> Dictionary:
	var plan: FloorPlan = _ctl().inst.plan
	match tool:
		PlanTool.ROOM:
			if not has_corner:
				return {}
			var rect: Rect2 = Rect2(corner, snap_point(p) - corner).abs()
			var copy: FloorPlan = plan.duplicate_plan()
			return {"rect": rect, "ok": copy.add_room("", rect).is_empty()}
		PlanTool.DOOR:
			var copy: FloorPlan = plan.duplicate_plan()
			var ok: bool = copy.add_door(p).is_empty()
			var at: Vector2 = copy.doors[-1] if ok else snap_point(p)
			return {"door": at, "ok": ok}
		PlanTool.ERASE:
			var t: Dictionary = erase_target(p)
			if t.has("door"):
				return {"door": plan.doors[int(t["door"])]}
			if t.has("room"):
				return {"room": plan.rooms[int(t["room"])]["rect"]}
	return {}


func _report(err: String, ok_text: String) -> void:
	message = err if not err.is_empty() else ok_text
