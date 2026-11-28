class_name AcceptanceBuilder
extends RefCounted
## Builds the acceptance-test installation the way a player does: devices and cables through
## EditorController tools and clicks, conductors through DetailController. Shared by the
## acceptance test and the editor_acceptance screenshot.

const PANEL_POS: Vector2 = Vector2(5.5, 4.0)
const KITCHEN_FEED_PATH: Array[Vector2] = [Vector2(5.0, 3.3), Vector2(3.2, 3.3), Vector2(3.2, 0.5)]

var ctl: EditorController


func _init(ctl_: EditorController) -> void:
	ctl = ctl_


## Places a device with the Place tool; returns its id ("" when refused, see ctl.message).
func place(type_id: String, pos: Vector2) -> String:
	ctl.set_tool(EditorTool.Tool.PLACE, type_id)
	var before: int = ctl.inst.devices.size()
	ctl.click(pos)
	ctl.set_tool(EditorTool.Tool.HAND)
	return ctl.selected if ctl.inst.devices.size() > before else ""


## Draws a cable between two placed devices with the Cable tool; returns its id.
func cable(type_id: String, from_id: String, to_id: String, waypoints: Array[Vector2] = []) -> String:
	ctl.set_tool(EditorTool.Tool.CABLE, type_id)
	var before: int = ctl.inst.cables.size()
	ctl.click(ctl.inst.devices[from_id].position)
	for p: Vector2 in waypoints:
		ctl.click(p)
	ctl.click(ctl.inst.devices[to_id].position)
	ctl.set_tool(EditorTool.Tool.HAND)
	return ctl.selected if ctl.inst.cables.size() > before else ""


## Wires one conductor end inside `device_id` through its detail screen. True when connected.
func wire(device_id: String, end_id: String, point_id: String) -> bool:
	ctl.open_detail(device_id)
	ctl.message = ""
	var dc: DetailController = DetailController.new(ctl, device_id)
	var lay: Dictionary = dc.layout()
	if not _has(lay["ends"], end_id) or not _has(lay["points"], point_id):
		ctl.close_detail()
		return false
	dc.click_end(end_id)
	dc.click_point(point_id)
	var ok: bool = ctl.inst.connections.get(end_id, "") == point_id
	ctl.close_detail()
	return ok


## Wires cores of `cable_id` at its `side` ("a" or "b") inside `device_id`: core name -> point id.
func wire_cores(device_id: String, cable_id: String, side: String, cores: Dictionary) -> bool:
	var ok: bool = true
	for core: String in cores:
		ok = wire(device_id, "%s.%s/%s" % [cable_id, core, side], cores[core]) and ok
	return ok


func add_wago(device_id: String, type: String = "wago_3") -> String:
	ctl.open_detail(device_id)
	DetailController.new(ctl, device_id).add_wago(type)
	ctl.close_detail()
	var wagos: Array = (ctl.inst.devices[device_id] as PlacedDevice).wagos
	return device_id + "/" + str(wagos[wagos.size() - 1]["id"])


func insert_typical_panel() -> void:
	ctl.open_detail(Installation.PANEL_ID)
	DetailController.new(ctl, Installation.PANEL_ID).insert_typical()
	ctl.close_detail()


## Switches the panel main switch on or off the way an electrician would: off before wiring.
func main_switch(on: bool) -> void:
	for dn: Dictionary in (ctl.inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
		if dn["type"] == "main_switch":
			var sw: SwitchElement = _main_pole(dn["id"])
			if sw != null and sw.state[0] != on:
				ctl.toggle_din(dn["id"])
	ctl.tick(0.0)


func _main_pole(din_id: String) -> SwitchElement:
	ctl.tick(0.0)
	return ctl.sim.circuit.get_element(din_id + ".l") as SwitchElement


func _has(arr: Array, id: String) -> bool:
	for d: Dictionary in arr:
		if d["id"] == id:
			return true
	return false


## Typical panel + hallway three-way light (switch_6, switch_7, switch_6 behind a junction box on B10).
## Returns ids: box, light, s1, s7, s2; "ok" is false when any step was refused.
func build_hallway() -> Dictionary:
	var box: String = place("junction_box", Vector2(5.5, 1.0))
	var light: String = place("light", Vector2(4.8, 2.0))
	var s1: String = place("switch_6", Vector2(4.0, 4.4))
	var s7: String = place("switch_7", Vector2(4.0, 3.9))
	var s2: String = place("switch_6", Vector2(5.5, 2.5))
	var wl: String = add_wago(box)
	var wn: String = add_wago(box)
	var wpe: String = add_wago(box)
	var wsw: String = add_wago(box)
	var c_feed: String = cable("cyky_3x1_5", Installation.PANEL_ID, box)
	var c_s1: String = cable("cyky_3x1_5", box, s1)
	var c_t1: String = cable("cyky_3x1_5", s1, s7)
	var c_t2: String = cable("cyky_3x1_5", s7, s2)
	var c_ret: String = cable("cyky_3x1_5", s2, box)
	var c_lt: String = cable("cyky_3x1_5", box, light)
	var ok: bool = not [box, light, s1, s7, s2, c_feed, c_s1, c_t1, c_t2, c_ret, c_lt].has("")
	if ok:
		var p: String = Installation.PANEL_ID
		ok = wire_cores(p, c_feed, "a", {"L": p + "/b10_1/out", "N": p + "/bar.N", "PE": p + "/bar.PE"}) \
				and wire_cores(box, c_feed, "b", {"L": wl, "N": wn, "PE": wpe}) \
				and wire_cores(box, c_s1, "a", {"L": wl}) \
				and wire_cores(s1, c_s1, "b", {"L": s1 + "/C"}) \
				and wire_cores(s1, c_t1, "a", {"L": s1 + "/1", "N": s1 + "/2"}) \
				and wire_cores(s7, c_t1, "b", {"L": s7 + "/A1", "N": s7 + "/A2"}) \
				and wire_cores(s7, c_t2, "a", {"L": s7 + "/B1", "N": s7 + "/B2"}) \
				and wire_cores(s2, c_t2, "b", {"L": s2 + "/1", "N": s2 + "/2"}) \
				and wire_cores(s2, c_ret, "a", {"L": s2 + "/C"}) \
				and wire_cores(box, c_ret, "b", {"L": wsw}) \
				and wire_cores(box, c_lt, "a", {"L": wsw, "N": wn, "PE": wpe}) \
				and wire_cores(light, c_lt, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"})
	return {"ok": ok, "box": box, "light": light, "s1": s1, "s7": s7, "s2": s2}


## Three kitchen sockets on B16 daisy-chained with 3x2.5 (panel -> k1 -> k2 -> k3).
func build_kitchen() -> Dictionary:
	var k1: String = place("socket", Vector2(3.2, 0.0))
	var k2: String = place("socket", Vector2(2.2, 0.0))
	var k3: String = place("socket", Vector2(1.2, 0.0))
	var c1: String = cable("cyky_3x2_5", Installation.PANEL_ID, k1, KITCHEN_FEED_PATH)
	var c2: String = cable("cyky_3x2_5", k1, k2)
	var c3: String = cable("cyky_3x2_5", k2, k3)
	var ok: bool = not [k1, k2, k3, c1, c2, c3].has("")
	if ok:
		var p: String = Installation.PANEL_ID
		ok = wire_cores(p, c1, "a", {"L": p + "/b16_1/out", "N": p + "/bar.N", "PE": p + "/bar.PE"}) \
				and wire_cores(k1, c1, "b", _socket_points(k1)) \
				and wire_cores(k1, c2, "a", _socket_points(k1)) \
				and wire_cores(k2, c2, "b", _socket_points(k2)) \
				and wire_cores(k2, c3, "a", _socket_points(k2)) \
				and wire_cores(k3, c3, "b", _socket_points(k3))
	return {"ok": ok, "k1": k1, "k2": k2, "k3": k3}


func _socket_points(socket: String) -> Dictionary:
	return {"L": socket + "/L", "N": socket + "/N", "PE": socket + "/PE"}


## Whole acceptance installation: typical panel, hallway and kitchen.
func build_all() -> Dictionary:
	insert_typical_panel()
	main_switch(false)
	var hall: Dictionary = build_hallway()
	var kit: Dictionary = build_kitchen()
	var out: Dictionary = {}
	out.merge(hall)
	out.merge(kit)
	main_switch(true)
	out["ok"] = bool(hall["ok"]) and bool(kit["ok"])
	return out
