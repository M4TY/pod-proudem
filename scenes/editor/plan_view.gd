extends Control
## Floor plan view: draws walls, devices, cables (in state colours) and tool previews,
## forwards clicks to the EditorController. Holds its own zoom/pan transform.

const MeterDisplay := preload("res://scenes/editor/meter_display.gd")
const PX_PER_M: float = 120.0
const ZOOM_MIN: float = 0.25  # the garage and cabin maps (26–33 m) must fit a 1600 px window
const ZOOM_MAX: float = 4.0
const ZOOM_STEP: float = 1.15
const PAN_GESTURE_SPEED: float = 20.0  # px per trackpad pan-gesture unit
const FIT_MARGIN: float = 0.7  # m around the walls when fitting
const GRID_STEP: float = 0.5  # m
const MARKER_R: float = 0.15  # m, device marker radius at zoom 1
const MARKER_R_MIN: float = 16.0  # px
const LABEL_SIZE: int = 20
const SUBLABEL_SIZE: int = 16
const ROOM_LABEL_SIZE: int = 26
const HAND_CLICK_DELAY_MS: int = 250  # Ruka on a switch/socket waits this long for a double-click
const DOUBLE_CLICK_SLOP: float = 8.0  # px, second press this close counts as the same spot

const COL_PAINT_OK := Color(0.1, 0.65, 0.25)
const COL_PAINT_BAD := Color(0.9, 0.15, 0.1)
const COL_PAINT_HINT := Color(0.85, 0.93, 0.88)
const DIM_LABEL_SIZE: int = 26
const ERASE_DOOR_PX: float = 24.0
const RENAME_W: float = 260.0
const RENAME_H: float = 48.0
const COL_BG := Color(0.74, 0.76, 0.79)
const COL_ROOM := Color(0.96, 0.95, 0.92)
const COL_GRID := Color(0.0, 0.0, 0.0, 0.07)
const COL_WALL := Color(0.27, 0.28, 0.30)
const COL_DOOR := Color(0.45, 0.46, 0.5)
const COL_ROOM_LABEL := Color(0.3, 0.3, 0.33, 0.55)
const COL_INK := Color(0.12, 0.12, 0.14)
const COL_MARKER := Color(1.0, 1.0, 1.0)
const COL_SELECT := Color(0.1, 0.45, 1.0)
const COL_HOVER := Color(0.1, 0.45, 1.0, 0.45)
const COL_DELETE := Color(0.9, 0.1, 0.1)
const COL_LIT := Color(1.0, 0.84, 0.15)
const COL_GLOW := Color(1.0, 0.85, 0.2, 0.35)
const COL_RUNNING := Color(0.1, 0.65, 0.2)
const COL_IDLE := Color(0.5, 0.5, 0.5)
const COL_DRAFT := Color(0.1, 0.4, 0.9, 0.75)
const COL_BAD := Color(0.9, 0.15, 0.1, 0.8)
const COL_BADGE := Color(1.0, 0.55, 0.0)
const BADGE_R: float = 13.0  # px, "!" badge on a cable with an unwired end
const BADGE_FONT_SIZE: int = 22
const BANNER_FONT_SIZE: int = 24
const DIM_ALPHA: float = 0.25  # cables and devices outside the highlighted circuit
const CIRCUIT_LABEL_SIZE: int = 26
const COL_CIRCUIT_BG := Color(0.1, 0.35, 0.6, 0.92)
const BANNER_MARGIN: float = 12.0  # px
const BANNER_PAD: float = 12.0  # px
const COL_BANNER := Color(1.0, 0.93, 0.6, 0.97)
const COL_BANNER_BORDER := Color(0.85, 0.5, 0.0)
const COL_CLAMP := Color(1.0, 0.82, 0.1)
const COL_TIP_BG := Color(0.1, 0.1, 0.12, 0.92)
const TIP_SIZE: int = 18
const METER_MARGIN: float = 12.0  # px
const READING_REFRESH_S: float = 0.25  # the clamp meter re-measures this often
const STATE_COLORS: Array[Color] = [
	Color(0.55, 0.56, 0.58),  # DEAD
	Color(0.08, 0.68, 0.2),  # LIVE
	Color(1.0, 0.55, 0.0),  # WARM
	Color(0.9, 0.08, 0.08),  # OVER
]

var _alpha: float = 1.0  # opacity of the device labels being drawn
var ctl: EditorController
var zoom: float = 1.0
var origin: Vector2 = Vector2.ZERO  # screen position of world (0, 0)
var space_held: bool = false
var space_panned: bool = false

var _user_moved: bool = false
var _mouse: Vector2 = Vector2(-1000, -1000)
var _mouse_inside: bool = false
var _panning: bool = false
var _info: Dictionary = {}  # device id -> {inward, wall_dir, label, sub}; static per revision
var _info_revision: int = -1
var _pending_click: Vector2 = Vector2.ZERO  # world point of a deferred Ruka click
var _pending_at: int = -1  # msec of the deferred click, -1 = none
var _last_press: Vector2 = Vector2(-1000, -1000)  # screen position of the last left press
var _legend_rect: Rect2 = Rect2()
var _meter: MeterDisplay
var _reading_age: float = 0.0
var _rename_edit: LineEdit
var _rename_shown: int = -1
var _fitted_bounds: Rect2 = Rect2()
var _fit_epoch: int = 0


func setup(ctl_: EditorController) -> void:
	ctl = ctl_
	clip_contents = true
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func() -> void: _mouse_inside = false)
	mouse_entered.connect(func() -> void: _mouse_inside = true)
	resized.connect(_on_resized)
	_meter = MeterDisplay.new()
	_meter.visible = false
	add_child(_meter)
	_rename_edit = LineEdit.new()
	_rename_edit.visible = false
	_rename_edit.size = Vector2(RENAME_W, RENAME_H)
	_rename_edit.max_length = 40
	_rename_edit.text_submitted.connect(_on_rename_submitted)
	_rename_edit.gui_input.connect(_on_rename_gui_input)
	_rename_edit.focus_exited.connect(_on_rename_focus_exited)
	add_child(_rename_edit)


## Keeps the plan fitted to the view until the player zooms or pans.
func _on_resized() -> void:
	if not _user_moved and size.x > 0.0 and size.y > 0.0:
		fit()


## Fits the whole floor plan into the view.
func fit() -> void:
	_user_moved = false
	_fitted_bounds = _plan_bounds()
	var b: Rect2 = _plan_bounds().grow(FIT_MARGIN)
	# the top strip stays free for the banner and hint labels
	var reserve: float = _top_labels_height()
	var area: Vector2 = Vector2(size.x, maxf(size.y - reserve, 1.0))
	zoom = clampf(minf(area.x / (b.size.x * PX_PER_M), area.y / (b.size.y * PX_PER_M)), ZOOM_MIN, ZOOM_MAX)
	origin = Vector2(size.x / 2.0, reserve + area.y / 2.0) - b.get_center() * PX_PER_M * zoom
	queue_redraw()


func to_screen(p: Vector2) -> Vector2:
	return origin + p * PX_PER_M * zoom


func to_world(s: Vector2) -> Vector2:
	return (s - origin) / (PX_PER_M * zoom)


func _scale() -> float:
	return PX_PER_M * zoom


func marker_radius() -> float:
	return maxf(MARKER_R_MIN, MARKER_R * _scale())


const EMPTY_PLAN_AREA: Rect2 = Rect2(-1.5, -1.5, 11.5, 9.5)  # m, includes the panel at (-1, -1)


func _plan_bounds() -> Rect2:
	var b: Rect2 = Rect2()
	var first: bool = true
	for w: PackedVector2Array in ctl.inst.plan.walls:
		for p: Vector2 in w:
			if first:
				b = Rect2(p, Vector2.ZERO)
				first = false
			else:
				b = b.expand(p)
	if first:
		return EMPTY_PLAN_AREA  # empty plot: a 10 x 8 m area plus the panel
	if ctl.panel_off_wall():
		b = b.expand((ctl.inst.devices[Installation.PANEL_ID] as PlacedDevice).position)
	return b


# ---- input ----

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		_mouse = mm.position
		_mouse_inside = true
		var left_drag: bool = space_held and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if _panning or left_drag:
			origin += mm.relative
			_user_moved = true
			if space_held:
				space_panned = true
		accept_event()
	elif event is InputEventMagnifyGesture:
		var mg: InputEventMagnifyGesture = event
		_mouse = mg.position
		_zoom_at(mg.position, mg.factor)
		accept_event()
	elif event is InputEventPanGesture:
		var pg: InputEventPanGesture = event
		origin -= pg.delta * PAN_GESTURE_SPEED
		_user_moved = true
		accept_event()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		_mouse = mb.position
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_at(mb.position, ZOOM_STEP if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP)
			MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					ctl.cancel()
			MOUSE_BUTTON_LEFT:
				if mb.pressed and not space_held:
					_left_press(mb)
		accept_event()
	queue_redraw()


## Double-click opens the detail without first running the single-click action:
## Ruka on a switch/socket (which would toggle) waits HAND_CLICK_DELAY_MS for a second press,
## everything else acts at once and the second press of a double-click is ignored.
func _left_press(mb: InputEventMouseButton) -> void:
	var w: Vector2 = to_world(mb.position)
	var same_spot: bool = mb.position.distance_to(_last_press) <= DOUBLE_CLICK_SLOP
	_last_press = mb.position
	var hand: bool = ctl.tool == EditorTool.Tool.HAND and not ctl.plan_mode
	if _pending_at >= 0 and not same_spot:
		# a press elsewhere: the deferred click was a single click after all
		_pending_at = -1
		ctl.click(_pending_click)
	if hand and same_spot and (_pending_at >= 0 or mb.double_click):
		_pending_at = -1
		var dev: String = ctl.device_at(w)
		if dev != "":
			ctl.open_detail(dev)
		return
	if mb.double_click and same_spot:
		return
	if hand and _toggles_on_click(w):
		_pending_click = w
		_pending_at = Time.get_ticks_msec()
	else:
		ctl.click(w)


## True when a Ruka click at `w` would switch something (switch or socket with an appliance).
func _toggles_on_click(w: Vector2) -> bool:
	var dev: String = ctl.device_at(w)
	if dev == "":
		return false
	var d: PlacedDevice = ctl.inst.devices[dev]
	return d.type_id.begins_with("switch") or d.type_id == "button" \
			or (Catalog.is_socket(d.type_id) and not d.appliance.is_empty())


func _process(delta: float) -> void:
	if _pending_at >= 0 and Time.get_ticks_msec() - _pending_at >= HAND_CLICK_DELAY_MS:
		_pending_at = -1
		ctl.click(_pending_click)
		queue_redraw()
	_reading_age += delta
	if _reading_age >= READING_REFRESH_S:
		_reading_age = 0.0
		ctl.refresh_clamp()
	refresh_meter()
	if _fit_epoch != ctl.model_epoch:  # load / new / undo: refit when the plan came out different
		_fit_epoch = ctl.model_epoch
		if _plan_bounds() != _fitted_bounds:
			fit()
	_sync_rename_edit()


## Clamp meter display, bottom-left of the plan next to the cable legend (only with the Kleště tool).
func refresh_meter() -> void:
	_meter.visible = ctl.tool == EditorTool.Tool.CLAMP
	if not _meter.visible:
		return
	var r: Dictionary = ctl.reading
	var probes: Array[Array] = []
	var lines: Array[String] = []
	var note: String = tr("Klikni kleštěmi na kabel.")
	var caption: String = ""
	if not r.is_empty():
		var c: Cable = ctl.inst.cables.get(ctl.clamp_target)
		if c != null and not c.wire_ids.is_empty():
			probes.append([COL_CLAMP, CircuitBuilder.display_name(ctl.inst, c.wire_ids[0])])
		caption = tr("Kleště na celý kabel (bez PE)")
		var cores: Array = (r.get("cores", []) as Array).duplicate()
		cores.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return _core_rank(x["name"]) < _core_rank(y["name"]))
		for core: Dictionary in cores:
			lines.append("%s: %s" % [core["name"], Instruments.format_current(float(core["current"]))])
		note = str(r["note"])
	_meter.show_reading(tr("Kleště"), probes, str(r.get("text", "")), bool(r.get("ok", true)), caption, lines, note,
		MeterDisplay.Neon.NONE)
	var x: float = (_legend_rect.end.x if _legend_rect.size.x > 0.0 else 0.0) + METER_MARGIN
	_meter.position = Vector2(x, size.y - _meter.size.y - METER_MARGIN)


## Forget held keys/buttons when the window loses focus (the release would never arrive).
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		space_held = false
		space_panned = false
		_panning = false


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var world: Vector2 = to_world(screen_pos)
	zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	_user_moved = true
	origin = screen_pos - world * _scale()


# ---- drawing ----

func _draw() -> void:
	if ctl == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), COL_BG)
	if ctl.plan_mode:
		_draw_paint_grid()
	_draw_rooms()
	_draw_walls()
	_draw_doors()
	var hov: Dictionary = ctl.hover(to_world(_mouse)) if _mouse_inside else {}
	_draw_cables(hov)
	_draw_draft(hov)
	_draw_devices(hov)
	_draw_place_preview(hov)
	if ctl.plan_mode:
		_draw_paint_preview()
	_draw_legend()
	var top: float = maxf(_draw_empty_panel_banner(), _draw_circuit_label())
	top = _draw_panel_hint(top)
	if ctl.plan_mode:
		_draw_hint_box(_plan_hint_text(), top, COL_PAINT_HINT, COL_PAINT_OK)
	_draw_cable_tip(hov)


## Breakdown order on the clamp display: L, N, other cores, PE last.
static func _core_rank(name: String) -> int:
	match name:
		"L":
			return 0
		"N":
			return 1
		"PE":
			return 3
	return 2


## Small label near the cursor over a cable: largest current and voltage against earth.
func _draw_cable_tip(hov: Dictionary) -> void:
	if str(hov.get("kind", "")) != "cable":
		return
	var text: String = ctl.cable_hover_text(str(hov["cable"]))
	if text.is_empty():
		return
	var font: Font = get_theme_default_font()
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TIP_SIZE).x + 20.0
	var pos: Vector2 = _mouse + Vector2(18.0, -40.0)
	pos.x = clampf(pos.x, 4.0, size.x - w - 4.0)
	pos.y = clampf(pos.y, 4.0, size.y - 36.0)
	draw_rect(Rect2(pos, Vector2(w, 32.0)), COL_TIP_BG)
	draw_string(font, pos + Vector2(10.0, 23.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, TIP_SIZE, Color.WHITE)


func _draw_rooms() -> void:
	var font: Font = get_theme_default_font()
	for r: Dictionary in ctl.inst.plan.rooms:
		var rect: Rect2 = r["rect"]
		var sr: Rect2 = Rect2(to_screen(rect.position), rect.size * _scale())
		draw_rect(sr, COL_ROOM)
		var x: float = ceilf(rect.position.x / GRID_STEP) * GRID_STEP
		while x <= rect.end.x:
			draw_line(to_screen(Vector2(x, rect.position.y)), to_screen(Vector2(x, rect.end.y)), COL_GRID, 1.0)
			x += GRID_STEP
		var y: float = ceilf(rect.position.y / GRID_STEP) * GRID_STEP
		while y <= rect.end.y:
			draw_line(to_screen(Vector2(rect.position.x, y)), to_screen(Vector2(rect.end.x, y)), COL_GRID, 1.0)
			y += GRID_STEP
		draw_string(font, to_screen(rect.position + Vector2(0.2, 0.2)) + Vector2(0, ROOM_LABEL_SIZE),
			str(r["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, ROOM_LABEL_SIZE, COL_ROOM_LABEL)


func _draw_walls() -> void:
	var w: float = FloorPlan.WALL_THICKNESS * _scale()
	for seg: PackedVector2Array in ctl.inst.plan.walls:
		var a: Vector2 = to_screen(seg[0])
		var b: Vector2 = to_screen(seg[1])
		draw_line(a, b, COL_WALL, w)
		for p: Vector2 in [a, b]:
			draw_rect(Rect2(p - Vector2(w, w) / 2.0, Vector2(w, w)), COL_WALL)


## Doors of the current plan: {"hinge", "end", "normal"} in metres, derived at draw time.
func _door_shapes() -> Array[Dictionary]:
	var plan: FloorPlan = ctl.inst.plan
	var out: Array[Dictionary] = []
	for c: Vector2 in plan.doors:
		var axis: Vector2 = plan.wall_axis_at(c)
		if axis == Vector2.ZERO:
			axis = Vector2.RIGHT
		var n: Vector2 = Vector2(-axis.y, axis.x)
		if plan.room_at(c + n * 0.3) == "":
			n = -n
		out.append({"hinge": c - axis * FloorPlan.DOOR_WIDTH / 2.0, "end": c + axis * FloorPlan.DOOR_WIDTH / 2.0, "normal": n})
	return out


func _draw_doors() -> void:
	for d: Dictionary in _door_shapes():
		var hinge: Vector2 = to_screen(d["hinge"])
		var end: Vector2 = to_screen(d["end"])
		var n: Vector2 = d["normal"]
		var r: float = hinge.distance_to(end)
		var a0: float = (end - hinge).angle()
		var a1: float = n.angle()
		var diff: float = wrapf(a1 - a0, -PI, PI)
		draw_arc(hinge, r, a0, a0 + diff, 24, COL_DOOR, 1.5, true)
		draw_line(hinge, hinge + n * r, COL_DOOR, 3.0, true)


func _polyline(c: Cable) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array([to_screen((ctl.inst.devices[c.from_device] as PlacedDevice).position)])
	for p: Vector2 in c.path:
		pts.append(to_screen(p))
	pts.append(to_screen((ctl.inst.devices[c.to_device] as PlacedDevice).position))
	return pts


func _draw_cables(hov: Dictionary) -> void:
	var hovered: String = str(hov.get("cable", ""))
	var hl: Dictionary = ctl.highlight()
	for cid: String in ctl.inst.cables:
		var pts: PackedVector2Array = _polyline(ctl.inst.cables[cid])
		var col: Color = STATE_COLORS[ctl.shown_cable_state(cid)]
		var dimmed: bool = false
		var emph: bool = cid == ctl.selected or cid == hovered
		var width: float = 6.0 if emph else 4.0
		if not hl.is_empty():
			if (hl["cables"] as Array).has(cid):
				width += 3.0
			else:
				dimmed = true
				col = col.lerp(COL_ROOM, 0.75)  # opaque and pale: overlapping cables must not add up
		if cid == ctl.selected:
			draw_polyline(pts, COL_SELECT, width + 6.0, true)
		elif cid == hovered:
			draw_polyline(pts, COL_DELETE if ctl.tool == EditorTool.Tool.DELETE else COL_HOVER, width + 6.0, true)
		if not dimmed:
			draw_polyline(pts, col.darkened(0.45), width + 2.0, true)
		draw_polyline(pts, col, width, true)
		for i: int in range(1, pts.size() - 1):
			draw_circle(pts[i], width / 2.0 + 1.0, col)
	for cid: String in ctl.inst.cables:
		if ctl.cable_needs_wiring(cid):
			_draw_badge(_midpoint(_polyline(ctl.inst.cables[cid])))


## Point halfway along a polyline.
static func _midpoint(pts: PackedVector2Array) -> Vector2:
	var total: float = 0.0
	for i: int in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	var left: float = total / 2.0
	for i: int in range(1, pts.size()):
		var seg: float = pts[i - 1].distance_to(pts[i])
		if seg >= left and seg > 0.0:
			return pts[i - 1].lerp(pts[i], left / seg)
		left -= seg
	return pts[0]


## Orange "!" marking a cable whose cores are not wired at one of its ends yet.
func _draw_badge(c: Vector2) -> void:
	var font: Font = get_theme_default_font()
	draw_circle(c, BADGE_R + 2.0, COL_MARKER)
	draw_circle(c, BADGE_R, COL_BADGE)
	var tw: Vector2 = font.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT_SIZE)
	draw_string(font, c + Vector2(-tw.x / 2.0, BADGE_FONT_SIZE * 0.36), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT_SIZE, COL_MARKER)


## Height of the label boxes stacked at the top of the plan: the banner and the circuit tag
## share the first row, then the panel hint and the painting hint follow.
func _top_labels_height() -> float:
	var font: Font = get_theme_default_font()
	var width: float = size.x - 2.0 * (BANNER_MARGIN + BANNER_PAD)
	var h: float = BANNER_MARGIN
	if _show_empty_banner():
		h += font.get_multiline_string_size(tr("Rozvodnice je prázdná. Dvojklik na R → Vložit typickou sestavu (nebo přidej přístroje sám)."), HORIZONTAL_ALIGNMENT_CENTER, width, BANNER_FONT_SIZE).y + 2.0 * BANNER_PAD + BANNER_MARGIN
	if not ctl.highlight().is_empty():
		var ts: Vector2 = font.get_string_size(_circuit_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, CIRCUIT_LABEL_SIZE)
		h = maxf(h, BANNER_MARGIN + ts.y + BANNER_PAD + BANNER_MARGIN)
	if ctl.panel_off_wall():
		h += font.get_multiline_string_size(tr("Rozvodnice není na zdi — namaluj místnost a přesuň ji nástrojem Přesunout."), HORIZONTAL_ALIGNMENT_CENTER, width, BANNER_FONT_SIZE).y + 2.0 * BANNER_PAD + BANNER_MARGIN
	if ctl.plan_mode:
		h += font.get_multiline_string_size(_plan_hint_text(), HORIZONTAL_ALIGNMENT_CENTER, width, BANNER_FONT_SIZE).y + 2.0 * BANNER_PAD + BANNER_MARGIN
	return h


func _circuit_text() -> String:
	return tr("Okruh: %s") % CircuitBuilder.display_name(ctl.inst, ctl.highlight_breaker)


func _show_empty_banner() -> bool:
	return not ctl.plan_mode and (ctl.inst.devices[Installation.PANEL_ID] as PlacedDevice).din.is_empty()


## Banner at the top while the panel has no DIN devices (nothing can be live yet).
func _draw_empty_panel_banner() -> float:
	if not _show_empty_banner():
		return BANNER_MARGIN
	var font: Font = get_theme_default_font()
	var text: String = tr("Rozvodnice je prázdná. Dvojklik na R → Vložit typickou sestavu (nebo přidej přístroje sám).")
	var width: float = size.x - 2.0 * (BANNER_MARGIN + BANNER_PAD)
	var ts: Vector2 = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width, BANNER_FONT_SIZE)
	var box: Rect2 = Rect2(Vector2(BANNER_MARGIN, BANNER_MARGIN), Vector2(size.x - 2.0 * BANNER_MARGIN, ts.y + 2.0 * BANNER_PAD))
	draw_rect(box, COL_BANNER)
	draw_rect(box, COL_BANNER_BORDER, false, 3.0)
	draw_multiline_string(font, box.position + Vector2(BANNER_PAD, BANNER_PAD + font.get_ascent(BANNER_FONT_SIZE)), text,
		HORIZONTAL_ALIGNMENT_CENTER, width, BANNER_FONT_SIZE, -1, COL_INK)
	return box.end.y + BANNER_MARGIN


## "Okruh: <jistič>" tag at the top of the plan while a circuit is highlighted.
func _draw_circuit_label() -> float:
	if ctl.highlight().is_empty():
		return BANNER_MARGIN
	var font: Font = get_theme_default_font()
	var text: String = _circuit_text()
	var ts: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, CIRCUIT_LABEL_SIZE)
	var box: Rect2 = Rect2(Vector2(size.x / 2.0 - ts.x / 2.0 - BANNER_PAD, BANNER_MARGIN), ts + Vector2(2.0, 1.0) * BANNER_PAD)
	draw_rect(box, COL_CIRCUIT_BG)
	draw_string(font, box.position + Vector2(BANNER_PAD, BANNER_PAD * 0.5 + font.get_ascent(CIRCUIT_LABEL_SIZE)), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, CIRCUIT_LABEL_SIZE, Color.WHITE)
	return box.end.y + BANNER_MARGIN


## Hint under the other top labels: the panel stands off any wall (empty plot).
## Returns the y where the next label starts.
func _draw_panel_hint(top: float) -> float:
	if not ctl.panel_off_wall():
		return top
	if ctl.plan_mode:
		return _draw_hint_box(tr("Rozvodnice není na zdi — po malování klikni Hotovo a přesuň ji nástrojem Přesunout."), top, COL_BANNER, COL_BANNER_BORDER)
	return _draw_hint_box(tr("Rozvodnice není na zdi — namaluj místnost a přesuň ji nástrojem Přesunout."), top, COL_BANNER, COL_BANNER_BORDER)


func _draw_hint_box(text: String, top: float, fill: Color, border: Color) -> float:
	var font: Font = get_theme_default_font()
	var width: float = size.x - 2.0 * (BANNER_MARGIN + BANNER_PAD)
	var ts: Vector2 = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width, BANNER_FONT_SIZE)
	var box: Rect2 = Rect2(Vector2(BANNER_MARGIN, top), Vector2(size.x - 2.0 * BANNER_MARGIN, ts.y + 2.0 * BANNER_PAD))
	draw_rect(box, fill)
	draw_rect(box, border, false, 3.0)
	draw_multiline_string(font, box.position + Vector2(BANNER_PAD, BANNER_PAD + font.get_ascent(BANNER_FONT_SIZE)), text,
		HORIZONTAL_ALIGNMENT_CENTER, width, BANNER_FONT_SIZE, -1, COL_INK)
	return box.end.y + BANNER_MARGIN


func _plan_hint_text() -> String:
	var pe: PlanEditController = ctl.plan_edit
	match pe.tool:
		PlanEditController.PlanTool.ROOM:
			return tr("Teď klikni na protější roh. Pravé tlačítko nebo Esc zruší.") if pe.has_corner \
				else tr("Klikni na jeden roh místnosti, pak na protější.")
		PlanEditController.PlanTool.DOOR:
			return tr("Klikni na zeď, kam mají přijít dveře (zeleně = lze vložit).")
		PlanEditController.PlanTool.RENAME:
			return tr("Klikni do místnosti a napiš nový název. Enter potvrdí, Esc zruší.")
	return tr("Klikni na dveře nebo do místnosti, kterou chceš smazat.")


# ---- floor-plan painting ----

func _draw_paint_grid() -> void:
	var tl: Vector2 = to_world(Vector2.ZERO)
	var br: Vector2 = to_world(size)
	var x: float = ceilf(tl.x / GRID_STEP) * GRID_STEP
	while x <= br.x:
		draw_line(to_screen(Vector2(x, tl.y)), to_screen(Vector2(x, br.y)), COL_GRID, 1.0)
		x += GRID_STEP
	var y: float = ceilf(tl.y / GRID_STEP) * GRID_STEP
	while y <= br.y:
		draw_line(to_screen(Vector2(tl.x, y)), to_screen(Vector2(br.x, y)), COL_GRID, 1.0)
		y += GRID_STEP


## Preview of the painting tool under the mouse: unfinished room with its size, door, erase target.
func _draw_paint_preview() -> void:
	if not _mouse_inside:
		return
	var w: Vector2 = to_world(_mouse)
	var pe: PlanEditController = ctl.plan_edit
	var pv: Dictionary = pe.preview(w)
	var font: Font = get_theme_default_font()
	if pe.tool == PlanEditController.PlanTool.ROOM:
		var snap: Vector2 = to_screen(PlanEditController.snap_point(w))
		if pv.has("rect"):
			var rect: Rect2 = pv["rect"]
			var col: Color = COL_PAINT_OK if pv["ok"] else COL_PAINT_BAD
			var sr: Rect2 = Rect2(to_screen(rect.position), rect.size * _scale())
			draw_rect(sr, Color(col, 0.25))
			draw_rect(sr, col, false, 4.0)
			var text: String = ("%.1f × %.1f m" % [rect.size.x, rect.size.y]).replace(".", ",")
			var ts: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, DIM_LABEL_SIZE)
			var c: Vector2 = sr.get_center()
			draw_rect(Rect2(c - Vector2(ts.x / 2.0 + 8.0, ts.y / 2.0 + 4.0), ts + Vector2(16.0, 8.0)), COL_INK)
			draw_string(font, c + Vector2(-ts.x / 2.0, font.get_ascent(DIM_LABEL_SIZE) - ts.y / 2.0), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, DIM_LABEL_SIZE, Color.WHITE)
		draw_circle(snap, 7.0, COL_PAINT_OK)
	elif pe.tool == PlanEditController.PlanTool.DOOR and not pv.is_empty():
		var col: Color = COL_PAINT_OK if pv["ok"] else COL_PAINT_BAD
		var at: Vector2 = pv["door"]
		var axis: Vector2 = ctl.inst.plan.wall_axis_at(at)
		if axis == Vector2.ZERO:
			axis = Vector2.RIGHT
		var half: Vector2 = axis * FloorPlan.DOOR_WIDTH / 2.0
		draw_line(to_screen(at - half), to_screen(at + half), col, maxf(8.0, FloorPlan.WALL_THICKNESS * _scale() + 4.0), true)
		draw_circle(to_screen(at), 7.0, Color.WHITE)
	elif pe.tool == PlanEditController.PlanTool.ERASE and not pv.is_empty():
		if pv.has("door"):
			draw_circle(to_screen(pv["door"]), ERASE_DOOR_PX, Color(COL_PAINT_BAD, 0.35))
			draw_arc(to_screen(pv["door"]), ERASE_DOOR_PX, 0.0, TAU, 24, COL_PAINT_BAD, 4.0, true)
		else:
			var rect: Rect2 = pv["room"]
			var sr: Rect2 = Rect2(to_screen(rect.position), rect.size * _scale())
			draw_rect(sr, Color(COL_PAINT_BAD, 0.25))
			draw_rect(sr, COL_PAINT_BAD, false, 4.0)
	if pe.tool == PlanEditController.PlanTool.RENAME:
		var idx: int = pe.rename_index if pe.rename_index >= 0 else pe.room_index_at(w)
		if idx >= 0:
			var rect: Rect2 = ctl.inst.plan.rooms[idx]["rect"]
			draw_rect(Rect2(to_screen(rect.position), rect.size * _scale()), COL_PAINT_OK, false, 4.0)


## Shows the text field over the room picked with Přejmenovat.
func _sync_rename_edit() -> void:
	var idx: int = ctl.plan_edit.rename_index if ctl.plan_mode else -1
	if idx < 0 or idx >= ctl.inst.plan.rooms.size():
		if _rename_edit.visible:
			_rename_edit.visible = false
			_rename_edit.release_focus()
		_rename_shown = -1
		return
	var rect: Rect2 = ctl.inst.plan.rooms[idx]["rect"]
	var sr: Rect2 = Rect2(to_screen(rect.position), rect.size * _scale())
	_rename_edit.position = sr.get_center() - Vector2(RENAME_W / 2.0, RENAME_H / 2.0)
	if _rename_shown != idx:
		_rename_shown = idx
		_rename_edit.text = str(ctl.inst.plan.rooms[idx]["name"])
		_rename_edit.visible = true
		_rename_edit.grab_focus()
		_rename_edit.select_all()


func _on_rename_submitted(text: String) -> void:
	ctl.plan_rename(text)
	_rename_shown = -1  # reopens (with the old name) if the name was refused


## Clicking elsewhere confirms the typed name.
func _on_rename_focus_exited() -> void:
	if _rename_edit.visible and ctl.plan_edit.rename_index >= 0:
		_on_rename_submitted(_rename_edit.text)


func _on_rename_gui_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		ctl.plan_edit.cancel()
		_rename_edit.accept_event()


func _draw_draft(hov: Dictionary) -> void:
	if ctl.tool != EditorTool.Tool.CABLE or ctl.cable_from.is_empty() or not ctl.inst.devices.has(ctl.cable_from):
		return
	var pts: PackedVector2Array = PackedVector2Array([to_screen((ctl.inst.devices[ctl.cable_from] as PlacedDevice).position)])
	for p: Vector2 in ctl.cable_draft:
		pts.append(to_screen(p))
	if not hov.is_empty():
		pts.append(to_screen(hov["point"]))
	for i: int in range(1, pts.size()):
		draw_dashed_line(pts[i - 1], pts[i], COL_DRAFT, 4.0, 12.0, true, true)
	for i: int in range(1, pts.size()):
		draw_circle(pts[i], 4.0, COL_DRAFT)


func _draw_devices(hov: Dictionary) -> void:
	var r: float = marker_radius()
	var hovered: String = str(hov.get("device", ""))
	var font: Font = get_theme_default_font()
	var hl: Dictionary = ctl.highlight()
	for id: String in ctl.inst.devices:
		var d: PlacedDevice = ctl.inst.devices[id]
		var c: Vector2 = to_screen(d.position)
		var dimmed: bool = not hl.is_empty() and id != Installation.PANEL_ID and not (hl["devices"] as Array).has(id)
		var a: float = DIM_ALPHA if dimmed else 1.0
		_alpha = a
		var st: Dictionary = ctl.device_state(id)
		var lit: bool = bool(st.get("lit", false))
		var ring_r: float = r * (1.9 if d.type_id == "panel" else 1.35)
		if id == ctl.selected or (ctl.tool == EditorTool.Tool.MOVE and id == ctl.move_from):
			draw_arc(c, ring_r, 0.0, TAU, 40, COL_SELECT, 4.0, true)
		elif id == hovered or id == ctl.cable_from:
			draw_arc(c, ring_r, 0.0, TAU, 40, COL_DELETE if ctl.tool == EditorTool.Tool.DELETE else COL_HOVER, 4.0, true)
		draw_marker(self, d.type_id, c, r, lit, a, _device_info(d)["wall_dir"])
		if Catalog.is_socket(d.type_id) and not d.appliance.is_empty():
			var on: bool = bool(st.get("appliance_on", false)) and float(st.get("current", 0.0)) > SimConstants.LIGHT_LIT_CURRENT
			var badge: Vector2 = c + Vector2(r * 0.75, -r * 0.75)
			draw_circle(badge, r * 0.38, Color(COL_RUNNING if on else COL_IDLE, a))
			draw_arc(badge, r * 0.38, 0.0, TAU, 16, Color(COL_MARKER, a), 2.0, true)
		_draw_label(font, d, c, r)
	_alpha = 1.0


## Draws a device symbol (shared with the toolbar icons).
static func draw_marker(ci: CanvasItem, type_id: String, c: Vector2, r: float, lit: bool, alpha: float, wall_dir: Vector2 = Vector2.RIGHT) -> void:
	var fill: Color = Color(COL_MARKER, alpha)
	var ink: Color = Color(COL_INK, alpha)
	var lw: float = maxf(2.0, r * 0.13)
	match type_id:
		"socket":
			ci.draw_circle(c, r, fill)
			ci.draw_arc(c, r, 0.0, TAU, 32, ink, lw, true)
			var off: Vector2 = wall_dir.normalized() * r * 0.42
			ci.draw_circle(c - off, r * 0.17, ink)
			ci.draw_circle(c + off, r * 0.17, ink)
		"socket_outdoor":  # socket with a hinged lid (IP44): a bar over the socket face
			ci.draw_circle(c, r, Color(0.78, 0.86, 0.95, alpha))
			ci.draw_arc(c, r, 0.0, TAU, 32, ink, lw, true)
			var off2: Vector2 = wall_dir.normalized() * r * 0.42
			ci.draw_circle(c - off2, r * 0.17, ink)
			ci.draw_circle(c + off2, r * 0.17, ink)
			var lid: Vector2 = wall_dir.normalized() * r * 1.1
			var up: Vector2 = Vector2(-wall_dir.y, wall_dir.x).normalized() * r * 0.75
			ci.draw_line(c - lid - up, c + lid - up, ink, lw * 1.4, true)
		"button":  # square plate with a round push-button
			var bh: float = r * 0.9
			ci.draw_rect(Rect2(c - Vector2(bh, bh), Vector2(bh, bh) * 2.0), fill)
			ci.draw_rect(Rect2(c - Vector2(bh, bh), Vector2(bh, bh) * 2.0), ink, false, lw)
			ci.draw_circle(c, r * 0.45, ink)
		"boiler":  # tall tank with a heating coil
			var bw: float = r * 0.8
			var bh: float = r * 1.25
			var brect: Rect2 = Rect2(c - Vector2(bw, bh), Vector2(bw, bh) * 2.0)
			ci.draw_rect(brect, fill)
			ci.draw_rect(brect, ink, false, lw)
			var pts: PackedVector2Array = PackedVector2Array()
			for i: int in 7:
				pts.append(c + Vector2((-1.0 if i % 2 == 0 else 1.0) * bw * 0.5, -bh * 0.6 + i * bh * 0.2))
			ci.draw_polyline(pts, ink, lw, true)
		"light":
			if lit:
				ci.draw_circle(c, r * 2.2, Color(COL_GLOW, COL_GLOW.a * alpha))
				ci.draw_circle(c, r, Color(COL_LIT, alpha))
			else:
				ci.draw_circle(c, r, fill)
			ci.draw_arc(c, r, 0.0, TAU, 32, ink, lw, true)
			var k: float = r * 0.7071
			ci.draw_line(c + Vector2(-k, -k), c + Vector2(k, k), ink, lw, true)
			ci.draw_line(c + Vector2(-k, k), c + Vector2(k, -k), ink, lw, true)
		"junction_box":
			var h: float = r * 0.7
			ci.draw_rect(Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), fill)
			ci.draw_rect(Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), ink, false, lw)
			ci.draw_circle(c, r * 0.18, ink)
		"panel", "subpanel":
			var along: Vector2 = wall_dir.normalized()
			var k_sz: float = 1.0 if type_id == "panel" else 0.75  # a sub-panel is a smaller box
			var size_v: Vector2 = (Vector2(absf(along.x), absf(along.y)) * r * 2.6 + Vector2(absf(along.y), absf(along.x)) * r * 1.3) * k_sz
			var rect: Rect2 = Rect2(c - size_v / 2.0, size_v)
			ci.draw_rect(rect, Color(0.32, 0.35, 0.4, alpha))
			ci.draw_rect(rect, ink, false, lw)
			var steps: int = 4
			for i: int in steps:
				var t: float = (i + 0.5) / steps - 0.5
				var p: Vector2 = c + along * t * r * 2.2
				var across: Vector2 = Vector2(-along.y, along.x) * r * 0.35
				ci.draw_line(p - across, p + across, Color(1, 1, 1, alpha), lw, true)
		_:
			if type_id.begins_with("switch"):
				var h: float = r * 0.9
				ci.draw_rect(Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), fill)
				ci.draw_rect(Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), ink, false, lw)
				var font: Font = ThemeDB.fallback_font
				var fs: int = int(r * 1.15)
				var txt: String = type_id.trim_prefix("switch_")
				var tw: Vector2 = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
				ci.draw_string(font, c + Vector2(-tw.x / 2.0, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


## Static per-device drawing data, recomputed only when the installation changes.
func _device_info(d: PlacedDevice) -> Dictionary:
	if _info_revision != ctl.inst.revision:
		_info.clear()
		_info_revision = ctl.inst.revision
	if not _info.has(d.id):
		var n: Vector2 = _inward(d)
		var sub: String = ""
		if Catalog.is_socket(d.type_id) and not d.appliance.is_empty():
			sub = str(Catalog.appliance(d.appliance)["name"])
		_info[d.id] = {
			"inward": n,
			# direction along the wall (screen-right or screen-down)
			"wall_dir": Vector2.RIGHT if n == Vector2.ZERO or absf(n.y) > absf(n.x) else Vector2.DOWN,
			"label": short_label(d),
			"sub": sub,
		}
	return _info[d.id]


## Inward normal (towards a room) of the wall a device sits on; ZERO for ceiling devices.
func _inward(d: PlacedDevice) -> Vector2:
	if not bool(Catalog.device(d.type_id).get("wall", true)):
		return Vector2.ZERO
	var snap: Dictionary = ctl.inst.plan.snap_to_wall(d.position)
	var idx: int = snap["wall_index"]
	if idx < 0:
		return Vector2.ZERO
	var w: PackedVector2Array = ctl.inst.plan.walls[idx]
	var dir: Vector2 = (w[1] - w[0]).normalized()
	var n: Vector2 = Vector2(-dir.y, dir.x)
	if ctl.inst.plan.room_at(d.position + n * 0.3) == "":
		n = -n
	return n


func short_label(d: PlacedDevice) -> String:
	return label_for(ctl.inst, d)


## Short plan label of a device: letter + ordinal ("Z1", "VZ1", "B1", ...).
static func label_for(inst: Installation, d: PlacedDevice) -> String:
	var letter: String = ""
	match d.type_id:
		"panel":
			return TranslationServer.translate("R")
		"socket":
			letter = "Z"
		"socket_outdoor":
			letter = "VZ"
		"boiler":
			letter = "B"
		"button":
			letter = "T"
		"subpanel":
			letter = "RP"
		"light":
			letter = "S"
		"junction_box":
			letter = "K"
	if d.type_id.begins_with("switch"):
		letter = "V"
	if letter.is_empty():
		return d.id
	return TranslationServer.translate(letter) + CircuitBuilder.ordinal(inst, d)


## Label beside the marker, on the room side, so cables entering the device do not cover it.
func _draw_label(font: Font, d: PlacedDevice, c: Vector2, r: float) -> void:
	var info: Dictionary = _device_info(d)
	var text: String = info["label"]
	var sub: String = info["sub"]
	var n: Vector2 = info["inward"]
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
	var pos: Vector2
	var align_right: bool = false
	var extent: float = r * (1.3 if d.type_id == "panel" else 1.0)
	if n == Vector2.ZERO:
		pos = c + Vector2(-tw / 2.0, r + LABEL_SIZE + 2.0)
	elif absf(n.y) > absf(n.x):
		# horizontal wall: label to the right, shifted into the room
		pos = c + Vector2(r + 6.0, n.y * (r * 0.9 + LABEL_SIZE * 0.5) + LABEL_SIZE * 0.36)
	else:
		# vertical wall: label below, extending into the room
		align_right = n.x < 0.0
		pos = c + Vector2(n.x * r * 0.6, extent + LABEL_SIZE + 4.0)
		if align_right:
			pos.x -= tw
	_text(font, pos, text, LABEL_SIZE, COL_INK)
	if not sub.is_empty():
		var sw: float = font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, SUBLABEL_SIZE).x
		var sp: Vector2 = pos + Vector2(0.0, SUBLABEL_SIZE + 4.0)
		if align_right:
			sp.x = pos.x + tw - sw
		elif n == Vector2.ZERO:
			sp.x = c.x - sw / 2.0
		_text(font, sp, sub, SUBLABEL_SIZE, Color(0.25, 0.25, 0.28))


func _text(font: Font, pos: Vector2, text: String, fs: int, col: Color) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(COL_ROOM, 0.92 * _alpha))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, col.a * _alpha))


func _draw_place_preview(hov: Dictionary) -> void:
	var type_id: String = ctl.place_type
	if ctl.tool == EditorTool.Tool.MOVE:
		if not ctl.inst.devices.has(ctl.move_from):
			return
		type_id = (ctl.inst.devices[ctl.move_from] as PlacedDevice).type_id
	elif ctl.tool != EditorTool.Tool.PLACE:
		return
	if hov.is_empty() or type_id.is_empty():
		return
	var c: Vector2 = to_screen(hov["point"])
	var r: float = marker_radius()
	if hov["ok"]:
		draw_marker(self, type_id, c, r, false, 0.55)
	else:
		draw_marker(self, type_id, c, r, false, 0.3)
		var k: float = r * 0.8
		draw_line(c + Vector2(-k, -k), c + Vector2(k, k), COL_BAD, 4.0, true)
		draw_line(c + Vector2(-k, k), c + Vector2(k, -k), COL_BAD, 4.0, true)


func _draw_legend() -> void:
	if ctl.hardcore:  # nothing on screen tells where the electricity is
		_legend_rect = Rect2()
		return
	var font: Font = get_theme_default_font()
	var items: Array = [
		[STATE_COLORS[EditorController.CableState.DEAD], tr("bez napětí")],
		[STATE_COLORS[EditorController.CableState.LIVE], tr("pod napětím")],
		[STATE_COLORS[EditorController.CableState.WARM], tr("hřeje se")],
		[STATE_COLORS[EditorController.CableState.OVER], tr("přetížený / poškozený")],
	]
	var fs: int = 18
	var line_h: float = 26.0
	var w: float = 0.0
	for it: Array in items:
		w = maxf(w, font.get_string_size(str(it[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var title: String = tr("Kabely:")
	var box: Rect2 = Rect2(Vector2(12.0, size.y - 12.0 - line_h * (items.size() + 1) - 12.0), Vector2(w + 64.0, line_h * (items.size() + 1) + 12.0))
	_legend_rect = box
	draw_rect(box, Color(1, 1, 1, 0.85))
	draw_rect(box, Color(0, 0, 0, 0.25), false, 1.0)
	var y: float = box.position.y + 6.0 + line_h * 0.75
	draw_string(font, Vector2(box.position.x + 10.0, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COL_INK)
	for it: Array in items:
		y += line_h
		var col: Color = it[0]
		var a: Vector2 = Vector2(box.position.x + 10.0, y - fs * 0.33)
		draw_line(a, a + Vector2(32.0, 0.0), col.darkened(0.45), 6.0)
		draw_line(a, a + Vector2(32.0, 0.0), col, 4.0)
		draw_string(font, Vector2(box.position.x + 52.0, y), str(it[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COL_INK)
