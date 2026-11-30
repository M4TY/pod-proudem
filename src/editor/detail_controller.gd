class_name DetailController
extends RefCounted
## Pure-logic wiring of individual conductors inside a junction box, device or the panel.
## The detail screen only draws layout() and forwards clicks here.

const MARGIN: float = 0.02
const POINT_ROW_SIZE: int = 6
const END_Y: float = 0.9
const END_STEP: float = 0.06
const END_GROUP_GAP: float = 0.03

## WIRE connects conductors; the instrument modes only measure and never change the wiring.
enum DetailMode { WIRE, TESTER, DUOTESTER, VOLTMETER, OHMMETER, REVISION }

## The three revision measurements; the first probe is on L (or the measured point), the second on PE.
enum RevisionTest { LOOP, INSULATION, RCD }

const DIN_START: float = 0.15  # left end of the first device on the rail (fraction of width)
const DIN_SPAN: float = 0.65  # rail length available to devices
const DIN_UNIT_MAX: float = 0.05  # one module at most this wide (~85 px on a wide window)
var ctl: EditorController
var device_id: String = ""
var selected_end: String = ""
var mode: int = DetailMode.WIRE
var probe_a: String = ""  # red probe (the only one for the tester)
var probe_b: String = ""  # black probe
var reading: Dictionary = {}  # last Instruments result, {} = nothing measured yet
var _ohm_cache: Dictionary = {}  # last full ohmmeter result
var _ohm_key: String = ""  # probes + ctl.state_signature() the cache belongs to
var revision_test: int = RevisionTest.LOOP
var _rev_cache: Dictionary = {}  # last loop / insulation result
var _rev_key: String = ""  # test + probes + ctl.state_signature() the cache belongs to
var _rcd_result: Dictionary = {}  # result of the RCD test run for _rcd_done_key
var _rcd_done_key: String = ""  # probes of the RCD test already run ("" = none); it never repeats by itself


func _init(ctl_: EditorController, device_id_: String) -> void:
	ctl = ctl_
	device_id = device_id_


# ---- layout ----

func layout() -> Dictionary:
	var din: Array[Dictionary] = []
	var points: Array[Dictionary] = []
	if Catalog.has_din_rail((ctl.inst.devices[device_id] as PlacedDevice).type_id):
		_layout_panel(points, din)
	else:
		_layout_rows(points)
	return {"points": points, "ends": _layout_ends(), "din": din}


func _clamp(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, MARGIN, 1.0 - MARGIN), clampf(p.y, MARGIN, 1.0 - MARGIN))


func _point(id: String, label: String, pos: Vector2, kind: String, capacity: int) -> Dictionary:
	return {"id": id, "label": label, "pos": _clamp(pos), "kind": kind, "used": _used(id), "capacity": capacity}


func _used(point: String) -> int:
	var n: int = 0
	for end: String in ctl.inst.connections:
		if ctl.inst.connections[end] == point:
			n += 1
	return n


func _layout_rows(points: Array[Dictionary]) -> void:
	var ids: Array[String] = ctl.inst.points_of(device_id)
	var rows: int = ceili(float(ids.size()) / POINT_ROW_SIZE)
	for r: int in rows:
		var in_row: int = mini(POINT_ROW_SIZE, ids.size() - r * POINT_ROW_SIZE)
		for i: int in in_row:
			var id: String = ids[r * POINT_ROW_SIZE + i]
			var pos: Vector2 = Vector2((i + 1.0) / (in_row + 1.0), 0.16 + 0.17 * r)  # room above for WAGO tags
			points.append(_device_point(id, pos))


## Point for a device terminal or wago (not panel specials).
func _device_point(id: String, pos: Vector2) -> Dictionary:
	var rest: String = id.trim_prefix(device_id + "/")
	var wago: String = _wago_type(rest)
	if wago != "":
		return _wago_point(id, rest, pos)
	return _point(id, rest, pos, "terminal", Catalog.TERMINAL_CAPACITY)


## WAGO point at its own moved position when it has one, else at `pos`.
func _wago_point(id: String, wago_id: String, pos: Vector2) -> Dictionary:
	var wg: Dictionary = {}
	for w: Dictionary in (ctl.inst.devices[device_id] as PlacedDevice).wagos:
		if w["id"] == wago_id:
			wg = w
	var slots: int = int(Catalog.wago(wg["type"])["slots"])
	var moved: bool = wg.has("pos")
	var p: Dictionary = _point(id, "WAGO %d" % slots, Vector2(wg["pos"][0], wg["pos"][1]) if moved else pos, "wago", slots)
	p["moved"] = moved
	return p


func _wago_type(wago_id: String) -> String:
	for wg: Dictionary in (ctl.inst.devices[device_id] as PlacedDevice).wagos:
		if wg["id"] == wago_id:
			return wg["type"]
	return ""


func _layout_panel(points: Array[Dictionary], din: Array[Dictionary]) -> void:
	var panel: PlacedDevice = ctl.inst.devices[device_id]
	var p: String = device_id + "/"
	if device_id == Installation.PANEL_ID:  # a sub-panel is fed by a cable onto its DIN devices and bars
		points.append(_point(p + "supply.L", tr("Přívod L"), Vector2(0.06, 0.1), "supply", Catalog.TERMINAL_CAPACITY))
		points.append(_point(p + "supply.PEN", tr("Přívod PEN"), Vector2(0.06, 0.22), "supply", Catalog.TERMINAL_CAPACITY))
	points.append(_point(p + "bar.N", tr("Lišta N"), Vector2(0.7, 0.68), "bar", -1))
	points.append(_point(p + "bar.PE", tr("Lišta PE"), Vector2(0.7, 0.78), "bar", -1))
	for i: int in panel.wagos.size():
		var wg: Dictionary = panel.wagos[i]
		var pos: Vector2 = Vector2(0.94 - 0.04 * (i / 8), 0.08 + 0.07 * (i % 8))
		points.append(_wago_point(p + str(wg["id"]), str(wg["id"]), pos))
	# devices sit side by side on the rail like real ones: a breaker is one module wide,
	# main switch / RCD / RCBO two; the module width shrinks only when the rail fills up
	var total: int = 0
	for dn: Dictionary in panel.din:
		total += int(Catalog.din(dn["type"]).get("modules", 1))
	var unit: float = din_unit(total)
	var x: float = DIN_START
	for i: int in panel.din.size():
		var dn: Dictionary = panel.din[i]
		var m: int = int(Catalog.din(dn["type"]).get("modules", 1))
		var cx: float = x + m * unit / 2.0
		x += m * unit
		var did: String = dn["id"]
		var label: String = _din_label(dn["type"])
		var state: Dictionary = ctl.device_state(did)
		din.append({"id": did, "type": dn["type"], "label": label, "pos": _clamp(Vector2(cx, 0.45)),
			"w": m * unit, "unit": unit, "closed": bool(state.get("closed", true))})
		var ins: Array[String] = []
		var outs: Array[String] = []
		for t: String in Catalog.din(dn["type"])["terminals"]:
			if t.ends_with("in"):
				ins.append(t)
			else:
				outs.append(t)
		for group: Array in [[ins, 0.35], [outs, 0.55]]:
			var names: Array[String] = group[0]
			for j: int in names.size():  # one terminal per module, centred on it
				var pos: Vector2 = Vector2(cx + (j - (names.size() - 1) / 2.0) * unit, group[1])
				points.append(_point(p + did + "/" + names[j], "%s %s" % [label, names[j]], pos, "terminal", Catalog.TERMINAL_CAPACITY))


## Width of one DIN module as a fraction of the canvas width, for `total_modules` on the rail.
static func din_unit(total_modules: int) -> float:
	return minf(DIN_UNIT_MAX, DIN_SPAN / maxi(total_modules, 1))


func _din_label(type_id: String) -> String:
	match str(Catalog.din(type_id).get("kind", "")):
		"main_switch":
			return tr("Hlavní vypínač")
		"rcd":
			return tr("Chránič")
		"rcbo":
			return Catalog.din_short(type_id)
	return Catalog.din_short(type_id)


func _layout_ends() -> Array[Dictionary]:
	var inst: Installation = ctl.inst
	var ids: Array[String] = inst.ends_at(device_id)
	var group_of: Dictionary = {}  # group key -> Array[String]
	for end: String in ids:
		var w: Wire = inst.wires[end.get_slice("/", 0)]
		var key: String = w.cable_id if not w.cable_id.is_empty() else "jumper"
		if not group_of.has(key):
			group_of[key] = []
		(group_of[key] as Array).append(end)
	var gaps: float = END_GROUP_GAP * maxi(group_of.size() - 1, 0)
	var step: float = minf(END_STEP, (1.0 - 2.0 * MARGIN - 0.04 - gaps) / maxi(ids.size(), 1))
	var x: float = MARGIN + 0.02
	var out: Array[Dictionary] = []
	for key: String in group_of:
		for end: String in group_of[key]:
			var w: Wire = inst.wires[end.get_slice("/", 0)]
			out.append({
				"id": end,
				"label": _end_label(end, w),
				"color": w.color,
				"pos": _clamp(Vector2(x, END_Y)),
				"connected_to": str(inst.connections.get(end, "")),
			})
			x += step
		x += END_GROUP_GAP
	return out


func _end_label(end: String, w: Wire) -> String:
	var side: String = end.get_slice("/", 1)
	if w.cable_id.is_empty():
		return tr("propojka") + " · " + side
	var c: Cable = ctl.inst.cables[w.cable_id]
	var other: String = c.to_device if side == "a" else c.from_device
	var core: String = w.id.substr(w.id.find(".") + 1)
	return "%s %s · %s" % [tr("kabel k"), _device_name(other), core]


func _device_name(id: String) -> String:
	var name: String = CircuitBuilder.display_name(ctl.inst, id)
	if name == id:
		var d: PlacedDevice = ctl.inst.devices[id]
		name = str(Catalog.device(d.type_id).get("name", id))
	return name


# ---- clicks ----

func click_end(end_id: String) -> void:
	if not ctl.inst.wires.has(end_id.get_slice("/", 0)):
		return
	if ctl.inst.connections.has(end_id):
		click_connected_end(end_id)
		return
	selected_end = "" if selected_end == end_id else end_id


func click_point(point_id: String) -> void:
	if selected_end.is_empty():
		return
	var live_targets: Array[String] = _live_of([point_id, selected_end])
	var refusal: String = ctl.inst.connect_wire(selected_end, point_id)
	ctl.message = refusal
	selected_end = ""
	ctl.sound("snap" if refusal.is_empty() else "refuse")
	if refusal.is_empty():
		_append_message(_shock_note(live_targets))


func click_connected_end(end_id: String) -> void:
	var w: Wire = ctl.inst.wires.get(end_id.get_slice("/", 0))
	var was_connected: bool = ctl.inst.connections.has(end_id)
	var live_targets: Array[String] = _live_of([end_id]) if was_connected else ([] as Array[String])
	var shock_note: String = _shock_note(live_targets)
	ctl.inst.disconnect_wire(end_id)
	selected_end = ""
	if was_connected:
		ctl.sound("unsnap")
	ctl.message = tr("Odpojeno: %s") % _end_label(end_id, w) if was_connected and w != null else ""
	_append_message(shock_note)


func _append_message(extra: String) -> void:
	if extra.is_empty():
		return
	ctl.message = extra if ctl.message.is_empty() else ctl.message + " " + extra


## Candidates carrying voltage against LOCAL_EARTH of at least TESTER_THRESHOLD (as the tester sees it).
func _live_of(candidates: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for target: String in candidates:
		if float(Instruments.tester(ctl, target)["value"]) >= SimConstants.TESTER_THRESHOLD:
			out.append(target)
	return out


## Touches the first live candidate that actually passes current; returns the shock description or "".
## The wiring change is done regardless: injury does not block the work.
func _shock_note(live_targets: Array[String]) -> String:
	for target: String in live_targets:
		ctl.tick(0.0)
		var shock: SimEvent = ctl.sim.touch(target)
		if shock == null:
			continue
		var batch: Array[SimEvent] = [shock]
		batch.append_array(ctl.sim.step(0.0))
		ctl.record_events(batch)
		ctl.last_shock = shock
		if ctl.hardcore:  # hardcore: any shock is fatal
			ctl.dead = true
		return EventText.describe(shock, ctl.inst, batch)
	return ""


# ---- instruments ----

## Switches the detail mode; probes, reading and a selected wire end are dropped.
func set_mode(m: int) -> void:
	mode = m
	selected_end = ""
	clear_probes()


## Picks the revision measurement; the probes and the reading are dropped.
func set_revision_test(t: int) -> void:
	revision_test = t
	clear_probes()


func clear_probes() -> void:
	probe_a = ""
	probe_b = ""
	reading = {}
	_rcd_done_key = ""


## Touches a point or conductor end with the instrument of the current mode. The tester measures
## at once; the voltmeter and ohmmeter take the red probe first, the black one second, and a
## third click starts a new measurement. Never changes the wiring.
func probe(point_or_end: String) -> void:
	match mode:
		DetailMode.TESTER:
			probe_a = point_or_end
			probe_b = ""
		DetailMode.DUOTESTER, DetailMode.VOLTMETER, DetailMode.OHMMETER, DetailMode.REVISION:
			if probe_a.is_empty() or not probe_b.is_empty():
				probe_a = point_or_end
				probe_b = ""
				_rcd_done_key = ""  # a deliberate new measurement may run the RCD test again
			else:
				probe_b = point_or_end
		_:
			return
	refresh_reading()


## Measures again on the current probes (the circuit may have changed since).
func refresh_reading() -> void:
	reading = {}
	if probe_a.is_empty():
		return
	match mode:
		DetailMode.TESTER:
			reading = Instruments.tester(ctl, probe_a)
		DetailMode.DUOTESTER:
			if not probe_b.is_empty():
				reading = Instruments.duo_tester(ctl, probe_a, probe_b)
		DetailMode.VOLTMETER:
			if not probe_b.is_empty():
				reading = Instruments.voltmeter(ctl, probe_a, probe_b)
		DetailMode.OHMMETER:
			if not probe_b.is_empty():
				reading = _ohm_reading()
		DetailMode.REVISION:
			if not probe_b.is_empty():
				reading = _revision_reading()


## Ohmmeter on the current probes: the live-voltage refusal is checked every time, the circuit
## copy is solved again only when the probes or the circuit state changed.
func _ohm_reading() -> Dictionary:
	var refusal: Dictionary = Instruments.ohm_refusal(ctl, probe_a, probe_b)
	if not refusal.is_empty():
		return refusal
	var key: String = "%s|%s|%d" % [probe_a, probe_b, ctl.state_signature()]
	if key != _ohm_key:
		_ohm_key = key
		_ohm_cache = Instruments.ohmmeter(ctl, probe_a, probe_b)
	return _ohm_cache


## Revision measurement on the current probes. Loop and insulation are solved again only when the
## probes or the circuit state changed; the RCD test runs once per probe pair (it trips the RCD)
## and its result stays until the probes change.
func _revision_reading() -> Dictionary:
	var pair: String = "%s|%s" % [probe_a, probe_b]
	if revision_test == RevisionTest.RCD:
		if _rcd_done_key != pair:
			_rcd_done_key = pair
			_rcd_result = Revision.rcd_test(ctl, probe_a, probe_b)
		return _rcd_result
	var key: String = "%d|%s|%d" % [revision_test, pair, ctl.state_signature()]
	if key != _rev_key:
		_rev_key = key
		if revision_test == RevisionTest.LOOP:
			_rev_cache = Revision.loop_impedance(ctl, probe_a, probe_b)
		else:
			_rev_cache = Revision.insulation(ctl, probe_a, probe_b)
	return _rev_cache


# ---- equipment ----

func add_wago(type: String) -> void:
	_report(ctl.inst.add_wago(device_id, type) != "", tr("Sem WAGO přidat nejde."))


## Drag of a WAGO: puts it at `pos` (fraction of the box drawing), kept inside the box.
func move_wago(point_id: String, pos: Vector2) -> void:
	if ctl.inst.move_wago(device_id, point_id.trim_prefix(device_id + "/"), _clamp(pos)):
		ctl.message = ""


## The × on a WAGO: removes it; the wires that were in it come loose. Silent on purpose.
func remove_wago(point_id: String) -> void:
	var loose: int = _used(point_id)
	if ctl.inst.remove_wago(device_id, point_id.trim_prefix(device_id + "/")):
		selected_end = ""
		ctl.message = tr("WAGO odebráno.") if loose == 0 else tr("WAGO odebráno, uvolněné vodiče: %d.") % loose


func add_din(type: String) -> void:
	if _panel_only():
		_report(ctl.inst.add_din(type, device_id) != "", tr("Takový přístroj neexistuje."))


func remove_din(id: String) -> void:
	if _panel_only():
		ctl.inst.remove_din(id)
		ctl.message = ""


## Front cover on/off. Probes and a half-chosen wire end are dropped: they sit under the cover.
func set_cover(on: bool) -> void:
	if _panel_only() and device_id == Installation.PANEL_ID and ctl.inst.set_panel_cover(on):
		clear_probes()
		selected_end = ""
		ctl.message = ""


func set_din_label(id: String, text: String) -> void:
	if _panel_only():
		ctl.inst.set_din_label(id, text)


## The T button on an RCD / RCBO: makes a test residual current, so a working device trips.
func press_test(id: String) -> void:
	if not _panel_only():
		return
	if bool(ctl.device_state(id).get("closed", false)):
		ctl.toggle_din(id)
		ctl.sounds.erase("switch")  # a test trip clacks like a real trip, not like the lever
		ctl.sound("trip")
		ctl.message = tr("Testovací tlačítko T: chránič vypnul, takže funguje. Zapni ho zase páčkou.")
	else:
		ctl.message = tr("Chránič je vypnutý, test nic neudělá. Nejdřív ho zapni.")


## Drag on the rail: puts the device at `index` (0 = leftmost).
func move_din(id: String, index: int) -> void:
	if _panel_only() and ctl.inst.move_din(id, index):
		ctl.message = ""


func add_jumper(color: Color) -> void:
	if _panel_only():
		ctl.inst.add_jumper(color, device_id)
		ctl.message = ""


func insert_typical() -> void:
	if not _panel_only() or device_id != Installation.PANEL_ID:
		return
	if not can_insert_typical():
		ctl.message = tr("Rozvodnice už přístroje má — typickou sestavu lze vložit jen do prázdné.")
		return
	ctl.inst.insert_typical_panel()
	ctl.message = ""


## The typical set goes only into a panel without DIN devices.
func can_insert_typical() -> bool:
	return (ctl.inst.devices[Installation.PANEL_ID] as PlacedDevice).din.is_empty()


func _panel_only() -> bool:
	if ctl.inst.devices.has(device_id) and Catalog.has_din_rail((ctl.inst.devices[device_id] as PlacedDevice).type_id):
		return true
	ctl.message = tr("Tohle jde jen v rozvodnici.")
	return false


func _report(ok: bool, failure: String) -> void:
	ctl.message = "" if ok else failure


# ---- state ----

## True when the point or wire end carries more than LIVE_VOLTAGE against earth.
func live(point_or_end: String) -> bool:
	var sol: Solution = ctl.sim.solution
	return sol != null and absf(sol.voltage(point_or_end)) >= SimConstants.LIVE_VOLTAGE
