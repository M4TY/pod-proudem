class_name Installation
extends RefCounted
## Pure-data installation model: devices, cables, wires and the connections between them.

const PANEL_ID: String = "panel"
const DIN_LABEL_MAX: int = 24  # characters on one label under a DIN device

var plan: FloorPlan
var devices: Dictionary = {}  # id -> PlacedDevice
var cables: Dictionary = {}  # id -> Cable
var wires: Dictionary = {}  # id -> Wire (cable cores and jumpers)
var connections: Dictionary = {}  # wire end "<wire>/<a|b>" -> point
var revision: int = 0

var _counters: Dictionary = {}  # scope -> last issued number


## Panel position per plan; the empty plot has no wall, so the panel stands in the open.
const PANEL_POSITIONS: Dictionary = {
	FloorPlan.PLAN_KITCHEN: Vector2(5.5, 4.0),
	FloorPlan.PLAN_FLAT: Vector2(0.0, 2.8),
	FloorPlan.PLAN_EMPTY: Vector2(-1.0, -1.0),
	FloorPlan.PLAN_GARAGE: Vector2(3.0, 1.5),
	FloorPlan.PLAN_CABIN: Vector2(3.0, 1.5),
}


static func new_default(plan_id: String = FloorPlan.PLAN_KITCHEN) -> Installation:
	var inst: Installation = Installation.new()
	inst.plan = FloorPlan.create(plan_id)
	if inst.plan == null:
		plan_id = FloorPlan.PLAN_KITCHEN
		inst.plan = FloorPlan.create(plan_id)
	var panel: PlacedDevice = PlacedDevice.new()
	panel.id = PANEL_ID
	panel.type_id = "panel"
	panel.position = PANEL_POSITIONS[plan_id]
	inst.devices[PANEL_ID] = panel
	return inst


func _next_id(scope: String, prefix: String) -> String:
	var n: int = int(_counters.get(scope, 0)) + 1
	_counters[scope] = n
	if not prefix.is_empty() and prefix[prefix.length() - 1] >= "0" and prefix[prefix.length() - 1] <= "9":
		prefix += "_"
	return prefix + str(n)


func _touch() -> void:
	revision += 1


## Takes over the content of `other` (which must not be used afterwards); keeps id counters monotonic.
func assign_from(other: Installation) -> void:
	plan = other.plan
	devices = other.devices
	cables = other.cables
	wires = other.wires
	connections = other.connections
	for k: String in other._counters:
		_counters[k] = maxi(int(_counters.get(k, 0)), int(other._counters[k]))
	revision = maxi(revision, other.revision) + 1


# ---- devices ----

func add_device(type_id: String, pos: Vector2) -> String:
	if type_id == "panel" or not Catalog.device(type_id).has("wall"):
		return ""
	var snap: Dictionary = plan.snap_to_wall(pos) if Catalog.device(type_id)["wall"] else plan.snap_to_ceiling(pos)
	if not snap["ok"] or is_occupied(snap["point"]):
		return ""
	var d: PlacedDevice = PlacedDevice.new()
	d.id = _next_id("dev:" + type_id, type_id.replace("_", ""))
	d.type_id = type_id
	d.position = snap["point"]
	devices[d.id] = d
	_touch()
	return d.id


## True when an existing device lies closer than DEVICE_MIN_SPACING to `pos`.
func is_occupied(pos: Vector2) -> bool:
	for id: String in devices:
		if (devices[id] as PlacedDevice).position.distance_to(pos) < SimConstants.DEVICE_MIN_SPACING:
			return true
	return false


func remove_device(id: String) -> void:
	if id == PANEL_ID or not devices.has(id):
		return
	for cid: String in cables.keys():
		var c: Cable = cables[cid]
		if c.from_device == id or c.to_device == id:
			_erase_cable(cid)
	for end: String in connections.keys():
		if _point_device(connections[end]) == id:
			connections.erase(end)
	for wid: String in wires.keys():  # jumpers lying in a removed sub-panel go with it
		var w: Wire = wires[wid]
		if w.cable_id.is_empty() and w.owner == id:
			for end: String in [w.end_a(), w.end_b()]:
				connections.erase(end)
			wires.erase(wid)
	devices.erase(id)
	_touch()


## Plugs an appliance ("" = unplug) into a socket. Returns false when rejected.
func set_appliance(id: String, appliance: String) -> bool:
	var d: PlacedDevice = devices.get(id)
	if d == null or not Catalog.is_socket(d.type_id):
		return false
	if appliance != "" and Catalog.appliance(appliance).is_empty():
		return false
	d.appliance = appliance
	_touch()
	return true


## Moves a device to `pos` (snapped like add_device). Returns "" or a Czech message.
func move_device(id: String, pos: Vector2) -> String:
	var d: PlacedDevice = devices.get(id)
	if d == null:
		return tr("Takový prvek není.")
	var wall: bool = bool(Catalog.device(d.type_id).get("wall", true))
	var snap: Dictionary = plan.snap_to_wall(pos) if wall else plan.snap_to_ceiling(pos)
	if not snap["ok"]:
		return tr("Sem nelze přesunout — prvek musí být na zdi.") if wall \
			else tr("Sem nelze přesunout — světlo musí být uvnitř místnosti.")
	var target: Vector2 = snap["point"]
	for other: String in devices:
		if other != id and (devices[other] as PlacedDevice).position.distance_to(target) < SimConstants.DEVICE_MIN_SPACING:
			return tr("Tady už je jiný prvek.")
	d.position = target
	for cid: String in cables:
		var c: Cable = cables[cid]
		if c.from_device == id or c.to_device == id:
			var cable_len: float = c.length(self)
			for wid: String in c.wire_ids:
				(wires[wid] as Wire).length = cable_len
	_touch()
	return ""


# ---- floor plan edits ----

func add_room(room_name: String, rect: Rect2) -> String:
	return _edit_plan(func(p: FloorPlan) -> String: return p.add_room(room_name, rect))


func remove_room(index: int) -> String:
	return _edit_plan(func(p: FloorPlan) -> String: return p.remove_room(index))


func rename_room(index: int, room_name: String) -> String:
	var err: String = plan.rename_room(index, room_name)
	if err.is_empty():
		_touch()
	return err


func add_door(point: Vector2) -> String:
	return _edit_plan(func(p: FloorPlan) -> String: return p.add_door(point))


func remove_door(index: int) -> String:
	return _edit_plan(func(p: FloorPlan) -> String: return p.remove_door(index))


## Applies `edit` to a copy of the plan; the copy replaces the plan only when the edit succeeds
## and no device that stands on a wall (or in a room) is left without one.
func _edit_plan(edit: Callable) -> String:
	var copy: FloorPlan = plan.duplicate_plan()
	var err: String = edit.call(copy)
	if not err.is_empty():
		return err
	for id: String in devices:
		var d: PlacedDevice = devices[id]
		var wall: bool = bool(Catalog.device(d.type_id).get("wall", true))
		var was_ok: bool = _on_wall(plan, d.position) if wall else plan.room_at(d.position) != ""
		var still_ok: bool = _on_wall(copy, d.position) if wall else copy.room_at(d.position) != ""
		if was_ok and not still_ok:
			var nm: String = tr("Rozvodnice") if id == PANEL_ID else CircuitBuilder.display_name(self, id)
			return tr("Nejde to — prvek „%s“ by zůstal mimo zeď. Přesuň ho nebo smaž.") % nm
	plan.assign_from(copy)
	_touch()
	return ""


static func _on_wall(p: FloorPlan, pos: Vector2) -> bool:
	var r: Dictionary = p.snap_to_wall(pos)
	return bool(r["ok"]) and (r["point"] as Vector2).distance_to(pos) < 1e-3


# ---- cables ----

func add_cable(type_id: String, from_id: String, to_id: String, path: PackedVector2Array) -> String:
	var spec: Dictionary = Catalog.cable(type_id)
	if spec.is_empty() or not devices.has(from_id) or not devices.has(to_id):
		return ""
	var c: Cable = Cable.new()
	c.id = _next_id("cable", "c")
	c.type_id = type_id
	c.from_device = from_id
	c.to_device = to_id
	c.path = path
	cables[c.id] = c
	var names: Array[String] = spec["core_names"]
	var cores: Array[Color] = spec["cores"]
	var cable_len: float = c.length(self)
	for i: int in names.size():
		var w: Wire = Wire.new()
		w.id = c.id + "." + names[i]
		w.section = spec["section"]
		w.color = cores[i]
		w.length = cable_len
		w.cable_id = c.id
		wires[w.id] = w
		c.wire_ids.append(w.id)
	_touch()
	return c.id


func remove_cable(id: String) -> void:
	if not cables.has(id):
		return
	_erase_cable(id)
	_touch()


func _erase_cable(id: String) -> void:
	var c: Cable = cables[id]
	for wid: String in c.wire_ids:
		connections.erase(wid + "/a")
		connections.erase(wid + "/b")
		wires.erase(wid)
	cables.erase(id)


# ---- wagos, DIN, jumpers ----

func add_wago(device_id: String, wago_type: String) -> String:
	if not devices.has(device_id) or Catalog.wago(wago_type).is_empty():
		return ""
	var d: PlacedDevice = devices[device_id]
	# boxes where conductors are joined: junction box, panel, and the wall boxes of switches,
	# sockets and lights (PE and N pass through a switch box on a WAGO)
	if not (d.type_id in ["junction_box", "panel", "socket", "socket_outdoor", "boiler", "button", "light"] or d.type_id.begins_with("switch")):
		return ""
	var wid: String = _next_id("wago:" + device_id, "w")
	d.wagos.append({"id": wid, "type": wago_type})
	_touch()
	return wid


## Takes WAGO `wago_id` out of `device_id`; the wire ends in it come loose. False when not found.
func remove_wago(device_id: String, wago_id: String) -> bool:
	var d: PlacedDevice = devices.get(device_id)
	if d == null:
		return false
	for i: int in d.wagos.size():
		if d.wagos[i]["id"] != wago_id:
			continue
		d.wagos.remove_at(i)
		var point: String = device_id + "/" + wago_id
		for end: String in connections.keys():
			if str(connections[end]) == point:
				connections.erase(end)
		_touch()
		return true
	return false


## Puts WAGO `wago_id` of `device_id` at `pos` (fraction of the box drawing, 0..1). False when not found.
func move_wago(device_id: String, wago_id: String, pos: Vector2) -> bool:
	var d: PlacedDevice = devices.get(device_id)
	if d == null:
		return false
	for wg: Dictionary in d.wagos:
		if wg["id"] == wago_id:
			wg["pos"] = [clampf(pos.x, 0.0, 1.0), clampf(pos.y, 0.0, 1.0)]  # an array: survives JSON
			_touch()
			return true
	return false


## Every DIN device of every panel: [{"owner": device id, "dn": {"id", "type", ...}}], main panel first.
func all_din() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var owners: Array[String] = [PANEL_ID]
	for id: String in devices:
		if id != PANEL_ID and Catalog.has_din_rail((devices[id] as PlacedDevice).type_id):
			owners.append(id)
	for o: String in owners:
		if devices.has(o):
			for dn: Dictionary in (devices[o] as PlacedDevice).din:
				out.append({"owner": o, "dn": dn})
	return out


## DIN entries {"id", "type", ...} of every panel, main panel first.
func din_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in all_din():
		out.append(e["dn"])
	return out


## Point prefix of a DIN device: "<panel or sub-panel>/<din id>/".
func din_point(din_id: String) -> String:
	var owner: String = din_owner(din_id)
	return (owner if not owner.is_empty() else PANEL_ID) + "/" + din_id + "/"


## The panel or sub-panel holding DIN device `din_id` ("" when there is none).
func din_owner(din_id: String) -> String:
	for e: Dictionary in all_din():
		if e["dn"]["id"] == din_id:
			return e["owner"]
	return ""


## The DIN entry {"id", "type", ...} of `din_id`, or {}.
func din_entry(din_id: String) -> Dictionary:
	for e: Dictionary in all_din():
		if e["dn"]["id"] == din_id:
			return e["dn"]
	return {}


func add_din(type_id: String, owner: String = PANEL_ID) -> String:
	var spec: Dictionary = Catalog.din(type_id)
	if spec.is_empty() or not devices.has(owner) or not Catalog.has_din_rail((devices[owner] as PlacedDevice).type_id):
		return ""
	var panel: PlacedDevice = devices[owner]
	var id: String = _next_id("din:" + type_id, str(spec["prefix"]))
	panel.din.append({"id": id, "type": type_id})
	_touch()
	return id


func remove_din(id: String) -> void:
	var owner: String = din_owner(id)
	if owner.is_empty():
		return
	var panel: PlacedDevice = devices[owner]
	for i: int in panel.din.size():
		if panel.din[i]["id"] == id:
			panel.din.remove_at(i)
			for end: String in connections.keys():
				if str(connections[end]).begins_with(owner + "/" + id + "/"):
					connections.erase(end)
			_touch()
			return


## Moves a DIN device to `index` on the rail (clamped; past the end = last). Wiring stays on the
## device's terminals, only the rail order changes. Returns false when nothing moved.
func move_din(id: String, index: int) -> bool:
	var owner: String = din_owner(id)
	if owner.is_empty():
		return false
	var panel: PlacedDevice = devices[owner]
	for i: int in panel.din.size():
		if panel.din[i]["id"] != id:
			continue
		var target: int = clampi(index, 0, panel.din.size() - 1)
		if target == i:
			return false
		var dn: Dictionary = panel.din[i]
		panel.din.remove_at(i)
		panel.din.insert(target, dn)
		_touch()
		return true
	return false


## The panel's front cover: on = only the levers and the label strip show.
func panel_cover() -> bool:
	return (devices[PANEL_ID] as PlacedDevice).cover


func set_panel_cover(on: bool) -> bool:
	var panel: PlacedDevice = devices[PANEL_ID]
	if panel.cover == on:
		return false
	panel.cover = on
	_touch()
	return true


## Text on the label strip under DIN device `id` ("" = none).
func din_label(id: String) -> String:
	return str(din_entry(id).get("label", ""))


## Trims the text and cuts it to DIN_LABEL_MAX characters. Returns false when nothing changed.
func set_din_label(id: String, text: String) -> bool:
	var t: String = text.strip_edges().left(DIN_LABEL_MAX)
	for e: Dictionary in all_din():
		var dn: Dictionary = e["dn"]
		if dn["id"] != id:
			continue
		if str(dn.get("label", "")) == t:
			return false
		if t.is_empty():
			dn.erase("label")
		else:
			dn["label"] = t
		_touch()
		return true
	return false


func add_jumper(color: Color, owner: String = PANEL_ID) -> String:
	var w: Wire = Wire.new()
	w.id = _next_id("jumper", "j")
	w.owner = owner
	w.section = Catalog.JUMPER_SECTION
	w.color = color
	w.length = Catalog.JUMPER_LENGTH
	wires[w.id] = w
	_touch()
	return w.id


# ---- connections ----

func connect_wire(wire_end: String, point: String) -> String:
	var wire_id: String = wire_end.get_slice("/", 0)
	if not wires.has(wire_id) or not (wire_end.ends_with("/a") or wire_end.ends_with("/b")):
		return tr("Neznámý konec vodiče.")
	if connections.has(wire_end):
		return tr("Tento konec vodiče je už zapojený.")
	var dev: String = _point_device(point)
	var end_dev: String = _end_device(wire_end)
	if dev != end_dev:
		return tr("Vodič sem nedosáhne — vede do jiného prvku.")
	if not points_of(dev).has(point):
		return tr("Takový bod neexistuje.")
	var cap: int = _capacity(point)
	if cap >= 0 and _count_at(point) >= cap:
		return tr("WAGO je plné.") if _is_wago_point(point) else tr("Svorka je plná (max. 2 vodiče).")
	connections[wire_end] = point
	_touch()
	return ""


func disconnect_wire(wire_end: String) -> void:
	if connections.erase(wire_end):
		_touch()


func _point_device(point: String) -> String:
	return point.get_slice("/", 0)


func _end_device(wire_end: String) -> String:
	var w: Wire = wires[wire_end.get_slice("/", 0)]
	if w.cable_id.is_empty():
		return w.owner
	var c: Cable = cables[w.cable_id]
	return c.from_device if wire_end.ends_with("/a") else c.to_device


func _count_at(point: String) -> int:
	var n: int = 0
	for end: String in connections:
		if connections[end] == point:
			n += 1
	return n


func _wago_type_at(point: String) -> String:
	var parts: PackedStringArray = point.split("/")
	if parts.size() != 2 or not devices.has(parts[0]):
		return ""
	for wg: Dictionary in (devices[parts[0]] as PlacedDevice).wagos:
		if wg["id"] == parts[1]:
			return wg["type"]
	return ""


func _is_wago_point(point: String) -> bool:
	return _wago_type_at(point) != ""


## Capacity of a point in wire ends; -1 = unlimited.
func _capacity(point: String) -> int:
	if point.ends_with("/bar.N") or point.ends_with("/bar.PE"):  # bars of the panel and sub-panels
		return -1
	var wt: String = _wago_type_at(point)
	if wt != "":
		return int(Catalog.wago(wt)["slots"])
	return Catalog.TERMINAL_CAPACITY


## Wire ends lying in the device (all jumper ends for the panel).
func ends_at(device_id: String) -> Array[String]:
	var out: Array[String] = []
	for cid: String in cables:
		var c: Cable = cables[cid]
		for wid: String in c.wire_ids:
			if c.from_device == device_id:
				out.append(wid + "/a")
			if c.to_device == device_id:
				out.append(wid + "/b")
	if devices.has(device_id) and Catalog.has_din_rail((devices[device_id] as PlacedDevice).type_id):
		for wid: String in wires:
			if (wires[wid] as Wire).cable_id.is_empty() and (wires[wid] as Wire).owner == device_id:
				out.append(wid + "/a")
				out.append(wid + "/b")
	return out


func points_of(device_id: String) -> Array[String]:
	var out: Array[String] = []
	if not devices.has(device_id):
		return out
	var d: PlacedDevice = devices[device_id]
	for t: String in Catalog.device(d.type_id)["terminals"]:
		out.append(device_id + "/" + t)
	for wg: Dictionary in d.wagos:
		out.append(device_id + "/" + str(wg["id"]))
	for dn: Dictionary in d.din:
		for t: String in Catalog.din(dn["type"])["terminals"]:
			out.append(device_id + "/" + str(dn["id"]) + "/" + t)
	return out


func total_price() -> float:
	## The pre-installed panel enclosure is not counted; its contents are.
	var sum: float = 0.0
	for id: String in devices:
		var d: PlacedDevice = devices[id]
		if id != PANEL_ID:
			sum += float(Catalog.device(d.type_id)["price"])
		for wg: Dictionary in d.wagos:
			sum += float(Catalog.wago(wg["type"])["price"])
		for dn: Dictionary in d.din:
			sum += float(Catalog.din(dn["type"])["price"])
	for cid: String in cables:
		var c: Cable = cables[cid]
		sum += c.length(self) * float(Catalog.cable(c.type_id)["price_per_m"])
	for wid: String in wires:
		if (wires[wid] as Wire).cable_id.is_empty():
			sum += Catalog.JUMPER_PRICE
	return sum


func insert_typical_panel() -> void:
	var hv: String = add_din("main_switch")
	var fi: String = add_din("rcd")
	var b10: String = add_din("breaker_b10")
	var b16: String = add_din("breaker_b16")
	var p: String = PANEL_ID + "/"
	var links: Array = [
		["panel/supply.L", p + hv + "/L_in", Catalog.COLOR_L],
		["panel/supply.PEN", "panel/bar.PE", Catalog.COLOR_PE],
		["panel/bar.PE", p + hv + "/N_in", Catalog.COLOR_N],
		[p + hv + "/L_out", p + fi + "/L_in", Catalog.COLOR_L],
		[p + hv + "/N_out", p + fi + "/N_in", Catalog.COLOR_N],
		[p + fi + "/L_out", p + b10 + "/in", Catalog.COLOR_L],
		[p + fi + "/L_out", p + b16 + "/in", Catalog.COLOR_L],
		[p + fi + "/N_out", "panel/bar.N", Catalog.COLOR_N],
	]
	for link: Array in links:
		var j: String = add_jumper(link[2])
		connect_wire(j + "/a", link[0])
		connect_wire(j + "/b", link[1])
