extends PanelContainer
## Detail screen of a junction box, device or the panel: wire ends at the bottom, points
## (terminals, WAGOs, bars, supply) above, the DIN rail in the panel. Draws DetailController.layout()
## and forwards clicks to it; live state and DIN levers come from the EditorController every frame.

const MeterDisplay := preload("res://scenes/editor/meter_display.gd")
const TITLE_SIZE: int = 28
const BUTTON_HEIGHT: int = 48
const MENU_WIDTH: int = 300
const MODULE_LABEL_SIZE: int = 17
const DRAG_THRESHOLD: float = 6.0  # px the mouse must travel before a press on a module becomes a drag
const MENU_ROW_LABEL_W: float = 150.0  # label column of the breaker rows, shared so B, C and RCBO buttons align
const READING_REFRESH_S: float = 0.25  # the meter re-measures this often (circuit may change)
const PROBE_R: float = 11.0
const END_BAND: float = 64.0  # px under the wire stubs for their labels
const END_STEP: float = 64.0  # px between wire ends of one cable
const END_GROUP_GAP: float = 56.0  # px between cables
const END_WIDTH: float = 10.0
const LINK_WIDTH: float = 7.0
const RAISE: float = 16.0  # px a selected end is lifted
const PE_STRIPE: float = 12.0  # px
const POINT_H: float = 64.0
const POINT_MIN_W: float = 120.0
const TERM_H: float = 52.0
const TERM_MIN_W: float = 44.0
const BAR_H: float = 28.0
const BAR_LABEL_W: float = 110.0
const BAR_SCREWS: int = 12
const MODULE_GAP: float = 2.0  # px between neighbouring devices on the rail: they touch, like real ones
const TERM_GAP: float = 8.0  # px between neighbouring terminal boxes
const WAGO_STEP: float = 58.0
const CAP_R: float = 9.0
const LABEL_SIZE: int = 20
const SMALL_SIZE: int = 15
const END_LABEL_SIZE: int = 18
const GROUP_LABEL_SIZE: int = 16

const COL_FRAME := Color(0.09, 0.1, 0.12)
const COL_CANVAS := Color(0.84, 0.85, 0.86)
const COL_INK := Color(0.12, 0.12, 0.14)
const COL_MUTED_INK := Color(0.35, 0.36, 0.4)
const COL_MUTED := Color(0.68, 0.7, 0.74)
const COL_OUTLINE := Color(0.0, 0.0, 0.0, 0.6)
const COL_TERMINAL := Color(1.0, 1.0, 1.0)
const COL_WAGO := Color(1.0, 0.92, 0.8)
const COL_WARNING := Color(1.0, 0.45, 0.4)
const COL_SUPPLY := Color(0.93, 0.93, 0.95)
const COL_FULL := Color(0.66, 0.67, 0.69)
const COL_BORDER := Color(0.3, 0.31, 0.34)
const COL_LIVE := Color(0.88, 0.1, 0.08)
const COL_SELECT := Color(0.15, 0.75, 1.0)
const COL_HOVER := Color(0.1, 0.45, 1.0)
const COL_FREE := Color(0.1, 0.45, 1.0, 0.35)
const COL_PE_STRIPE := Color(0.1, 0.55, 0.2)
const COL_COPPER := Color(0.85, 0.55, 0.3)
const COL_ON := Color(0.12, 0.62, 0.25)
const COL_OFF := Color(0.85, 0.15, 0.12)
const COL_SCREW := Color(0.78, 0.78, 0.8)
const COL_JACKET := Color(0.4, 0.41, 0.44)
const COL_MESSAGE := Color(1.0, 0.66, 0.25)
const COL_MESSAGE_BG := Color(0.24, 0.14, 0.04)
const COL_ACTIVE := Color(0.13, 0.42, 0.85)
const COL_PROBE_RED := Color(0.9, 0.1, 0.08)
const COL_PROBE_BLACK := Color(0.05, 0.05, 0.06)

var ctl: EditorController
var dc: DetailController
var hover_enabled: bool = true  # off for --shot so the real mouse position does not leak in

var _device: String = ""
var _epoch: int = 0  # ctl.model_epoch the controller state belongs to
var _title: Label
var _drag_din: String = ""  # DIN device held by the mouse (wiring mode), "" = none
var _drag_start: Vector2 = Vector2.ZERO
var _drag_moved: bool = false  # past DRAG_THRESHOLD: a real drag, not a click
var _menu_revision: int = -1  # model revision the menu (and its warnings) was built for
var _drag_wago: String = ""  # WAGO point held by the mouse (wiring mode), "" = none
var _drag_grab: Vector2 = Vector2.ZERO  # WAGO centre minus the press position
var _meter_impulses: int = -1  # impulse count seen last frame; growth flashes the LED
var _meter_flash_ms: int = -100000  # Time.get_ticks_msec() of the last impulse
var _hint: Label
var _menu: VBoxContainer
var _canvas: Control
var _message: Label
var _message_box: PanelContainer
var _mouse: Vector2 = Vector2(-1000, -1000)
var _typical_button: Button = null  # disabled while the panel already has DIN devices
var _mode_buttons: Array[Button] = []  # indexed by DetailController.DetailMode
var _instrument_box: VBoxContainer  # shown instead of the wiring menu in instrument modes
var _instrument_help: Label
var _meter: MeterDisplay
var _revision_box: VBoxContainer  # the three revision test buttons (revision mode only)
var _test_buttons: Array[Button] = []  # indexed by DetailController.RevisionTest
var _reading_age: float = 0.0

var _layout: Dictionary = {}
var _layout_key: String = ""
var _din_terms: Dictionary = {}  # din id -> {"ins": Array[String], "outs": Array[String]} (terminal names)

# geometry of the last draw, used for hit testing
var _points: Dictionary = {}  # point id -> {"rect": Rect2, "edge": String, "p": Dictionary}
var _ends: Array[Dictionary] = []  # shown bottom ends: {"id", "x", "tip", "hit": Rect2, "e": Dictionary}
var _caps: Array[Dictionary] = []  # ends of jumpers wired on both sides: {"id", "pos"}
var _levers: Dictionary = {}  # din id -> Rect2
var _removers: Dictionary = {}  # din id -> Vector2 (centre of the × button)
var _modules: Dictionary = {}  # din id -> Rect2
var _tests: Dictionary = {}  # din id -> Rect2 of the T button (RCD / RCBO only)
var _slots: Dictionary = {}  # din id -> Rect2 of its field on the cover's label strip
var _placeholders: Dictionary = {}  # din id -> grey hint for an empty label (what the breaker feeds)
var _menu_cover: bool = false  # cover state the side menu was built for
var _label_edit: LineEdit  # typing a label on the cover strip
var _label_edit_id: String = ""  # din id being labelled, "" = not editing
var _bar_used: Dictionary = {}  # "<bar point>:<screw>" -> true, screws taken in this draw


func setup(ctl_: EditorController) -> void:
	ctl = ctl_
	visible = false
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.bg_color = COL_FRAME
	frame.set_content_margin_all(10)
	frame.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", frame)

	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	col.add_child(header)
	var back: Button = Button.new()
	back.text = tr("Zpět (Esc)")
	Icons.set_button(back, "arrow_left", 22)
	back.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: ctl.close_detail())
	header.add_child(back)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", TITLE_SIZE)
	header.add_child(_title)
	_hint = Label.new()
	_hint.text = tr("Klikni na konec vodiče dole, pak na svorku = zapojit. Klik na zapojený konec = odpojit.")
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.add_theme_color_override("font_color", COL_MUTED)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_hint)

	var modes: HBoxContainer = HBoxContainer.new()
	modes.add_theme_constant_override("separation", 6)
	col.add_child(modes)
	var names: Array[String] = [tr("Zapojovat"), tr("Zkoušečka"), tr("Dvoupólová"), tr("Multimetr"), tr("Ohmmetr"), tr("Revize")]
	var keys: Array[String] = ["W", "T", "D", "V", "O", "R"]
	for i: int in names.size():
		var b: Button = Button.new()
		b.text = "%s (%s)" % [names[i], keys[i]]
		b.custom_minimum_size = Vector2(150, BUTTON_HEIGHT)
		b.focus_mode = Control.FOCUS_NONE
		var active: StyleBoxFlat = StyleBoxFlat.new()
		active.bg_color = COL_ACTIVE
		active.set_corner_radius_all(4)
		b.add_theme_stylebox_override("disabled", active)
		b.add_theme_color_override("font_disabled_color", Color.WHITE)
		var m: int = i
		b.pressed.connect(func() -> void: set_mode(m))
		modes.add_child(b)
		_mode_buttons.append(b)

	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	col.add_child(body)
	_canvas = Control.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_canvas)
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.mouse_exited.connect(func() -> void: _mouse = Vector2(-1000, -1000))
	body.add_child(_canvas)
	_label_edit = LineEdit.new()
	_label_edit.visible = false
	_label_edit.max_length = Installation.DIN_LABEL_MAX
	_label_edit.placeholder_text = tr("např. Kuchyň zásuvky")
	_label_edit.add_theme_font_size_override("font_size", 18)
	_label_edit.text_submitted.connect(func(_t: String) -> void: _finish_label(true))
	_label_edit.focus_exited.connect(func() -> void: _finish_label(true))
	_label_edit.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventKey and (ev as InputEventKey).pressed and (ev as InputEventKey).keycode == KEY_ESCAPE:
			_finish_label(false)
			_label_edit.accept_event())
	_canvas.add_child(_label_edit)
	# the side column scrolls when it is taller than the window, so it never pushes the
	# bottom bar (time, meter) off the screen; normally it fits and no scrollbar shows
	var side_scroll: ScrollContainer = ScrollContainer.new()
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_scroll.custom_minimum_size = Vector2(MENU_WIDTH, 0)
	body.add_child(side_scroll)
	var side: VBoxContainer = VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(side)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 6)
	side.add_child(_menu)
	_instrument_box = VBoxContainer.new()
	_instrument_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_instrument_box.add_theme_constant_override("separation", 10)
	side.add_child(_instrument_box)
	_instrument_help = Label.new()
	_instrument_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_instrument_help.add_theme_font_size_override("font_size", 18)
	_instrument_help.add_theme_color_override("font_color", COL_MUTED)
	_instrument_box.add_child(_instrument_help)
	_revision_box = VBoxContainer.new()
	_revision_box.add_theme_constant_override("separation", 4)
	_instrument_box.add_child(_revision_box)
	var test_names: Array[String] = [tr("Smyčka L–PE"), tr("Izolace %d V") % int(SimConstants.INSULATION_TEST_VOLTAGE), tr("Test chrániče")]
	for i: int in test_names.size():
		var tb: Button = Button.new()
		tb.text = test_names[i]
		tb.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 20)
		var t: int = i
		tb.pressed.connect(func() -> void:
			dc.set_revision_test(t)
			_reading_age = 0.0
			_refresh_mode())
		_revision_box.add_child(tb)
		_test_buttons.append(tb)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_instrument_box.add_child(spacer)
	_meter = MeterDisplay.new()
	_instrument_box.add_child(_meter)

	_message_box = PanelContainer.new()
	var mb: StyleBoxFlat = StyleBoxFlat.new()
	mb.bg_color = COL_MESSAGE_BG
	mb.border_color = COL_MESSAGE
	mb.set_border_width_all(2)
	mb.set_corner_radius_all(4)
	mb.content_margin_left = 14
	mb.content_margin_right = 14
	mb.content_margin_top = 4
	mb.content_margin_bottom = 4
	_message_box.add_theme_stylebox_override("panel", mb)
	col.add_child(_message_box)
	_message = Label.new()
	_message.add_theme_font_size_override("font_size", 24)
	_message.add_theme_color_override("font_color", COL_MESSAGE)
	_message.clip_text = true
	_message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_message_box.add_child(_message)


## Called every frame by the editor.
func refresh() -> void:
	visible = ctl.detail_device != ""
	if not visible or ctl.detail_device != _device:
		_finish_label(false)
	if not visible:
		_device = ""
		dc = null
		_epoch = ctl.model_epoch
		return
	ensure_controller()
	if _epoch != ctl.model_epoch:  # undo/redo/load: probes and a half-chosen wire end may point nowhere
		_epoch = ctl.model_epoch
		dc.clear_probes()
		dc.selected_end = ""
	_message.text = ctl.message if not ctl.message.is_empty() else " "
	_message_box.modulate.a = 0.0 if ctl.message.is_empty() else 1.0
	if _is_panel() and (ctl.inst.panel_cover() != _menu_cover or ctl.inst.revision != _menu_revision):
		_build_menu(ctl.inst.devices[_device])  # cover toggled, or rewired: the warnings may change
	if _typical_button != null:
		_typical_button.disabled = not dc.can_insert_typical()
	_reading_age += get_process_delta_time()
	if _reading_age >= READING_REFRESH_S:
		_reading_age = 0.0
		dc.refresh_reading()
	_refresh_mode()
	_canvas.queue_redraw()


## Fresh DetailController whenever the opened device changes.
func ensure_controller() -> void:
	if dc != null and _device == ctl.detail_device:
		return
	_device = ctl.detail_device
	_epoch = ctl.model_epoch
	dc = DetailController.new(ctl, _device)
	_layout_key = ""
	var d: PlacedDevice = ctl.inst.devices[_device]
	_title.text = tr("Rozvodnice") if _device == Installation.PANEL_ID else CircuitBuilder.display_name(ctl.inst, _device)
	if _title.text == _device:
		_title.text = str(Catalog.device(d.type_id).get("name", _device))
	_build_menu(d)
	_refresh_mode()


## Esc: first drops the selected wire end or the probes, then leaves the detail.
func escape() -> void:
	if dc != null and not dc.selected_end.is_empty():
		dc.selected_end = ""
	elif dc != null and not dc.probe_a.is_empty():
		dc.clear_probes()
	else:
		ctl.close_detail()


## Switches between wiring and the instruments (mode bar, keys W/T/V/O/R).
func set_mode(m: int) -> void:
	if dc == null:
		return
	dc.set_mode(m)
	_reading_age = 0.0
	_refresh_mode()
	_canvas.queue_redraw()


func _refresh_mode() -> void:
	var m: int = dc.mode
	for i: int in _mode_buttons.size():
		_mode_buttons[i].disabled = i == m
	var wiring: bool = m == DetailController.DetailMode.WIRE
	_menu.visible = wiring
	_instrument_box.visible = not wiring
	_revision_box.visible = m == DetailController.DetailMode.REVISION
	for i: int in _test_buttons.size():
		_style_test_button(_test_buttons[i], i == dc.revision_test)
	match m:
		DetailController.DetailMode.WIRE:
			_hint.text = tr("Klikni na konec vodiče dole, pak na svorku = zapojit. Klik na zapojený konec = odpojit.")
		DetailController.DetailMode.TESTER:
			_hint.text = tr("Zkoušečka: klikni na svorku nebo konec vodiče = je tam fáze?")
		DetailController.DetailMode.DUOTESTER:
			_hint.text = tr("Dvoupólová zkoušečka: první hrot, pak druhý. Ověř L–N, L–PE i N–PE.")
		DetailController.DetailMode.VOLTMETER:
			_hint.text = tr("Multimetr: klikni na první bod (červený hrot), pak na druhý (černý hrot).")
		DetailController.DetailMode.OHMMETER:
			_hint.text = tr("Ohmmetr: červený hrot, pak černý. Měř jen bez napětí.")
		DetailController.DetailMode.REVISION:
			_hint.text = tr("Revize: vyber test vpravo, pak první hrot na L (nebo měřený bod) a druhý na PE.")
	if not wiring:
		_instrument_help.text = tr("Měření nic nezapojuje ani neodpojuje. Pravé tlačítko nebo Esc = zvednout hroty.")
		_update_meter()


func _update_meter() -> void:
	var r: Dictionary = dc.reading
	var probes: Array[Array] = []
	if not dc.probe_a.is_empty():
		probes.append([COL_PROBE_RED, Instruments.point_label(ctl, dc.probe_a)])
	if not dc.probe_b.is_empty():
		probes.append([COL_PROBE_BLACK, Instruments.point_label(ctl, dc.probe_b)])
	var value: String = str(r.get("text", ""))
	var ok: bool = bool(r.get("ok", true))
	var note: String = str(r.get("note", ""))
	var neon: int = MeterDisplay.Neon.NONE
	var mode_name: String = ""
	var leds: int = -1  # two-pole tester LED ladder: lit count, -1 = no ladder
	match dc.mode:
		DetailController.DetailMode.TESTER:
			mode_name = tr("Zkoušečka")
			var lit: bool = not r.is_empty() and float(r["value"]) >= SimConstants.TESTER_THRESHOLD
			neon = MeterDisplay.Neon.ON if lit else MeterDisplay.Neon.OFF
			if r.is_empty():
				note = tr("Klikni na bod.")
		DetailController.DetailMode.DUOTESTER:
			mode_name = tr("Dvoupólová zkoušečka")
			leds = int(r.get("leds", 0))
			if dc.probe_a.is_empty():
				note = tr("Klikni na první bod (červený hrot).")
			elif dc.probe_b.is_empty():
				note = tr("Teď klikni na druhý bod (černý hrot).")
		DetailController.DetailMode.VOLTMETER:
			mode_name = tr("Multimetr — napětí")
			if dc.probe_a.is_empty():
				note = tr("Klikni na první bod (červený hrot).")
			elif dc.probe_b.is_empty():
				note = tr("Teď klikni na druhý bod (černý hrot).")
		DetailController.DetailMode.OHMMETER:
			mode_name = tr("Ohmmetr")
			if dc.probe_a.is_empty():
				note = tr("Klikni na první bod (červený hrot).")
			elif dc.probe_b.is_empty():
				note = tr("Teď klikni na druhý bod (černý hrot).")
	var verdict: String = ""
	if dc.mode == DetailController.DetailMode.REVISION:
		mode_name = [tr("Revize — smyčka"), tr("Revize — izolace"), tr("Revize — test chrániče")][dc.revision_test]
		if dc.probe_a.is_empty():
			note = tr("Klikni na první bod (L nebo měřený bod).")
		elif dc.probe_b.is_empty():
			note = tr("Teď klikni na druhý bod (PE).")
		if ok and not r.is_empty() and str(r.get("verdict", "")) != value:
			verdict = str(r["verdict"])
	_meter.show_reading(mode_name, probes, value, ok, "", [] as Array[String], note, neon, verdict, bool(r.get("pass", false)), leds)


## Fixed-width, always visible test button; the chosen test is filled blue.
func _style_test_button(b: Button, chosen: bool) -> void:
	var fills: Dictionary = {
		"normal": COL_ACTIVE if chosen else Color(0.2, 0.22, 0.27),
		"hover": COL_ACTIVE if chosen else Color(0.28, 0.32, 0.4),
		"pressed": COL_ACTIVE if chosen else Color(0.13, 0.42, 0.85),
	}
	for st: String in fills:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = fills[st]
		sb.set_border_width_all(2)
		sb.border_color = Color(0.55, 0.6, 0.7)
		sb.set_corner_radius_all(4)
		b.add_theme_stylebox_override(st, sb)


func _build_menu(d: PlacedDevice) -> void:
	for ch: Node in _menu.get_children():
		ch.queue_free()
	_typical_button = null
	_menu_cover = d.id == Installation.PANEL_ID and d.cover
	_menu_revision = ctl.inst.revision
	if d.id == Installation.PANEL_ID and not d.cover:
		for fault: String in Diagnostics.panel_faults(ctl):
			_menu_warning(fault)
	if Catalog.has_din_rail(d.type_id):
		if d.id == Installation.PANEL_ID:  # only the main panel has a cover
			var cover_b: Button = _menu_button(tr("Sundat kryt") if d.cover else tr("Nasadit kryt"),
				func() -> void: dc.set_cover(not ctl.inst.panel_cover()))
			Icons.set_button(cover_b, "unlock" if d.cover else "lock", 22)
			cover_b.alignment = HORIZONTAL_ALIGNMENT_CENTER
			if d.cover:
				_menu_help(tr("Pod krytem jsou vidět jen páčky a lišta se štítky. Klikni na štítek a napiš, co jistič jistí. Žluté T na chrániči ho otestuje. Zapojovat a měřit jde až po sundání krytu."))
				return
		else:
			_menu_help(tr("Podružná rozvodnice: přívodní kabel zapoj L na vstup hlavního vypínače (nebo jističe), N na lištu N a PE na lištu PE."))
		_menu.add_child(HSeparator.new())
		_menu_label(tr("Přidat přístroj:"))
		var pair: HBoxContainer = _menu_row()
		_menu_button(tr("Hlavní vypínač"), func() -> void: dc.add_din("main_switch"), pair)
		_menu_button(tr("Chránič"), func() -> void: dc.add_din("rcd"), pair)
		_menu_breaker_row(tr("Jistič B:"), "B")
		_menu_breaker_row(tr("Jistič C:"), "C")
		_menu_rcbo_row(tr("Chráničojistič:"))
		var extra: HBoxContainer = _menu_row()
		_menu_button(tr("Svodič přepětí"), func() -> void: dc.add_din("spd"), extra)
		_menu_button(tr("Automat"), func() -> void: dc.add_din("stair_timer"), extra)
		_menu_button(tr("Impulzní relé"), func() -> void: dc.add_din("impulse_relay"), extra)
		var extra2: HBoxContainer = _menu_row()
		_menu_button(tr("Stykač"), func() -> void: dc.add_din("contactor"), extra2)
		_menu_button(tr("Přijímač HDO"), func() -> void: dc.add_din("hdo"), extra2)
		# one row of three jumper buttons: the colour is the wire colour (L brown, N blue, PE green-yellow)
		var jumpers: HBoxContainer = _menu_row()
		var jl: Label = Label.new()
		jl.text = tr("Propojka:")
		jl.add_theme_font_size_override("font_size", 20)
		jl.custom_minimum_size = Vector2(MENU_ROW_LABEL_W, 0)
		jumpers.add_child(jl)
		for j: Array in [[tr("hnědá"), Catalog.COLOR_L], [tr("modrá"), Catalog.COLOR_N], [tr("ZŽ"), Catalog.COLOR_PE]]:
			var colour: Color = j[1]
			var jb: Button = _menu_button(j[0], func() -> void: dc.add_jumper(colour), jumpers)
			jb.alignment = HORIZONTAL_ALIGNMENT_CENTER
			var dark_text: bool = colour.get_luminance() > 0.5
			for st: String in ["normal", "hover", "pressed"]:
				var sb: StyleBoxFlat = StyleBoxFlat.new()
				sb.bg_color = colour.lightened(0.15) if st == "hover" else colour
				sb.set_border_width_all(2)
				sb.border_color = Color(0.55, 0.6, 0.7)
				sb.set_corner_radius_all(4)
				jb.add_theme_stylebox_override(st, sb)
			for fc: String in ["font_color", "font_hover_color", "font_pressed_color"]:
				jb.add_theme_color_override(fc, Color.BLACK if dark_text else Color.WHITE)
			jb.tooltip_text = tr("Propojka ") + String(j[0])
		if d.id == Installation.PANEL_ID:
			_menu.add_child(HSeparator.new())
			_typical_button = _menu_button(tr("Vložit typickou sestavu"), func() -> void: dc.insert_typical())
		_menu_help(tr("Páčka na přístroji = zapnout / vypnout. × = odebrat přístroj. Táhni přístroj = přesunout ho na liště."))
	elif d.type_id in ["junction_box", "socket", "socket_outdoor", "boiler", "button", "light"] or d.type_id.begins_with("switch"):
		_menu_label(tr("Přidat svorku:"))
		_menu_button(tr("Přidat WAGO 3"), func() -> void: dc.add_wago("wago_3"))
		_menu_button(tr("Přidat WAGO 5"), func() -> void: dc.add_wago("wago_5"))
		_menu_help(tr("Táhni WAGO myší = přesunout ho. Najeď na něj a klikni na × = odebrat ho."))
	_menu_help(tr("Pravé tlačítko = zrušit výběr konce."))


func _menu_label(text: String) -> void:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_color_override("font_color", COL_MUTED)
	_menu.add_child(l)


## Label plus one row of small side-by-side buttons, one per breaker of the given curve.
func _menu_breaker_row(label: String, curve: String) -> void:
	_menu_din_row(label, "breaker", curve, MENU_ROW_LABEL_W)


## Same row for the RCBO ratings (B10, B16, B20).
func _menu_rcbo_row(label: String) -> void:
	_menu_din_row(label, "rcbo", "B", MENU_ROW_LABEL_W)


func _menu_din_row(label: String, kind: String, curve: String, label_w: float) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var l: Label = Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 20)
	l.custom_minimum_size = Vector2(label_w, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	for t: String in Catalog.din_types(kind):
		if Catalog.din(t)["curve"] != curve:
			continue
		var b: Button = Button.new()
		b.text = "%s%d" % [curve, int(Catalog.din(t)["rating"])]
		b.custom_minimum_size = Vector2(44, BUTTON_HEIGHT)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 20)
		for st: String in ["normal", "hover", "pressed"]:
			var sb: StyleBoxFlat = StyleBoxFlat.new()
			sb.bg_color = [Color(0.2, 0.22, 0.27), Color(0.28, 0.32, 0.4), Color(0.13, 0.42, 0.85)][["normal", "hover", "pressed"].find(st)]
			sb.set_border_width_all(2)
			sb.border_color = Color(0.55, 0.6, 0.7)
			sb.set_corner_radius_all(4)
			b.add_theme_stylebox_override(st, sb)
		b.tooltip_text = str(Catalog.din(t)["name"])
		b.pressed.connect(func() -> void: dc.add_din(t))
		row.add_child(b)
	_menu.add_child(row)


## A row inside the side menu; buttons added to it share the width.
func _menu_row() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_menu.add_child(row)
	return row


func _menu_button(text: String, fn: Callable, parent: Container = null) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(fn)
	if parent != null:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parent.add_child(b)
	else:
		_menu.add_child(b)
	return b


## Red warning with an icon at the top of the menu (a panel wiring fault).
func _menu_warning(text: String) -> void:
	var l: Label = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(220, 0)
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", COL_WARNING)
	var row: HBoxContainer = Icons.row("alert", 22, COL_WARNING, l, 8)
	(row.get_child(0) as Control).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_menu.add_child(row)


func _menu_help(text: String) -> void:
	var l: Label = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", COL_MUTED)
	_menu.add_child(l)


# ---- layout cache ----

func _ensure_layout() -> void:
	var key: String = "%s:%d" % [_device, ctl.inst.revision]
	if key == _layout_key:
		return
	_layout_key = key
	_layout = dc.layout()
	_placeholders.clear()
	if _is_panel():
		for dn: Dictionary in _layout["din"]:
			var names: Array[String] = []
			for dev: String in Diagnostics.breaker_reach(ctl, dn["id"])["devices"]:
				var pd: PlacedDevice = ctl.inst.devices.get(dev)
				if pd != null and pd.type_id in ["socket", "socket_outdoor", "boiler", "light"]:
					names.append(CircuitBuilder.display_name(ctl.inst, dev))
			_placeholders[dn["id"]] = ", ".join(names)
	_din_terms.clear()
	for dn: Dictionary in _layout["din"]:
		var ins: Array[String] = []
		var outs: Array[String] = []
		for t: String in Catalog.din(dn["type"])["terminals"]:
			if t.ends_with("in"):
				ins.append(t)
			else:
				outs.append(t)
		_din_terms[dn["id"]] = {"ins": ins, "outs": outs, "pos": dn["pos"], "unit": dn["unit"]}


# ---- geometry ----

func _plan_area() -> Vector2:
	return Vector2(_canvas.size.x, _canvas.size.y - END_BAND)


## The main panel or a sub-panel (DIN rail, bars, jumpers).
func _is_panel() -> bool:
	return ctl.inst.devices.has(_device) and Catalog.has_din_rail((ctl.inst.devices[_device] as PlacedDevice).type_id)


## Only the main panel: meter, supply terminals, main fuse and cover.
func _is_main() -> bool:
	return _device == Installation.PANEL_ID


func _covered() -> bool:
	return _is_main() and ctl.inst.panel_cover()


func _rail_rect() -> Rect2:
	var area: Vector2 = _plan_area()
	var band: Vector2 = _module_band()
	var y: float = (band.x + band.y) / 2.0
	return Rect2(area.x * 0.14, y - 20.0, area.x * 0.7, 40.0)


## The panel box: around the rail, the device terminals and the N / PE bars.
func _box_rect() -> Rect2:
	var area: Vector2 = _plan_area()
	var band: Vector2 = _module_band()
	var top: float = maxf(6.0, band.x - 8.0 - TERM_H - 80.0)  # room for the wire loops above the terminals
	return Rect2(area.x * 0.125, top, area.x * 0.78, area.y * 0.78 + BAR_H / 2.0 + 26.0 - top)


## Opening in the cover for the device fronts.
func _window_rect() -> Rect2:
	var band: Vector2 = _module_band()
	var rail: Rect2 = _rail_rect()
	return Rect2(rail.position.x, band.x - 4.0, rail.size.x, band.y - band.x + 8.0)


## Label strip on the cover, under the window.
func _strip_rect() -> Rect2:
	var w: Rect2 = _window_rect()
	return Rect2(w.position.x, w.end.y + 12.0, w.size.x, 36.0)


## Vertical band of the DIN modules in the panel (px).
func _module_band() -> Vector2:
	var h: float = _plan_area().y
	return Vector2(h * 0.25, h * 0.5)


func _build_geometry() -> void:
	var area: Vector2 = _plan_area()
	_points.clear()
	_modules.clear()
	_levers.clear()
	_removers.clear()
	_tests.clear()
	_slots.clear()
	var strip: Rect2 = _strip_rect()
	var font: Font = _canvas.get_theme_default_font()
	var band: Vector2 = _module_band()
	for dn: Dictionary in _layout["din"]:
		var cx: float = (dn["pos"] as Vector2).x * area.x
		var w: float = float(dn["w"]) * area.x - MODULE_GAP
		var r: Rect2 = Rect2(cx - w / 2.0, band.x, w, band.y - band.x)
		_modules[dn["id"]] = r
		var lever: Rect2 = Rect2(r.get_center() - Vector2(15.0, 26.0), Vector2(30.0, 60.0))
		_levers[dn["id"]] = lever
		_removers[dn["id"]] = r.position + Vector2(w - 14.0, 14.0)
		var kind: String = str(Catalog.din(dn["type"]).get("kind", ""))
		if kind in ["rcd", "rcbo"]:
			_tests[dn["id"]] = Rect2(lever.end.x + 22.0, lever.get_center().y, PanelDrawing.TEST_SIZE, PanelDrawing.TEST_SIZE)
		_slots[dn["id"]] = Rect2(r.position.x, strip.position.y, r.size.x + MODULE_GAP, strip.size.y)
	var wago_i: int = 0
	var wago_rows: int = maxi(1, int(area.y * 0.6 / WAGO_STEP))
	for p: Dictionary in _layout["points"]:
		var id: String = p["id"]
		var c: Vector2 = (p["pos"] as Vector2) * area
		var kind: String = p["kind"]
		var rect: Rect2
		var edge: String = "bottom"
		if kind == "bar":
			rect = Rect2(area.x * 0.2, c.y - BAR_H / 2.0, area.x * 0.66, BAR_H)
			edge = "bar"
		elif _is_panel() and kind == "supply":
			rect = _centered(c, Vector2(maxf(POINT_MIN_W, _text_w(font, p["label"], LABEL_SIZE) + 24.0), POINT_H - 8.0))
			edge = "right"
		elif _is_panel() and kind == "wago":
			if not bool(p.get("moved", false)):  # never dragged: stacked in columns at the right
				c = Vector2(area.x * 0.94 - 120.0 * floorf(float(wago_i) / wago_rows), area.y * 0.08 + WAGO_STEP * (wago_i % wago_rows))
				wago_i += 1
			rect = _centered(c, Vector2(104.0, TERM_H - 4.0))
			edge = "left"
		elif _is_panel() and id.split("/").size() == 3:
			var parts: PackedStringArray = id.split("/")
			var info: Dictionary = _din_terms[parts[1]]
			var is_in: bool = (info["ins"] as Array).has(parts[2])
			var names: Array = info["ins"] if is_in else info["outs"]
			var j: int = names.find(parts[2])
			var step: float = float(info["unit"]) * area.x  # one terminal per module
			var tx: float = (info["pos"] as Vector2).x * area.x + (j - (names.size() - 1) / 2.0) * step
			var ty: float = band.x - 8.0 - TERM_H / 2.0 if is_in else band.y + 8.0 + TERM_H / 2.0
			rect = _centered(Vector2(tx, ty), Vector2(maxf(TERM_MIN_W, step - TERM_GAP), TERM_H))
			edge = "top" if is_in else "bottom"
		elif kind == "wago":  # one slot ~36 px wide, wires enter from below
			rect = _centered(c, Vector2(maxf(POINT_MIN_W, 44.0 * int(p["capacity"]) + 16.0), POINT_H + 24.0))
		else:
			rect = _centered(c, Vector2(maxf(POINT_MIN_W, _text_w(font, _short(p), LABEL_SIZE) + 28.0), POINT_H))
		_points[id] = {"rect": rect, "edge": edge, "p": p}
	_build_ends(area)


func _build_ends(area: Vector2) -> void:
	_ends.clear()
	_caps.clear()
	var all: Array = _layout["ends"]
	var by_id: Dictionary = {}
	for e: Dictionary in all:
		by_id[e["id"]] = e
	var shown: Array[Dictionary] = []
	for e: Dictionary in all:
		if _is_wired_jumper(e, by_id):
			_caps.append({"id": e["id"], "e": e})
		else:
			shown.append(e)
	var groups: int = 0
	var last: String = "?"
	for e: Dictionary in shown:
		var g: String = _group(e)
		if g != last:
			groups += 1
			last = g
	var step: float = END_STEP
	var total: float = shown.size() * step + maxi(groups - 1, 0) * END_GROUP_GAP
	if total > area.x - 40.0:
		step = maxf(24.0, (area.x - 40.0 - maxi(groups - 1, 0) * END_GROUP_GAP) / maxi(shown.size(), 1))
		total = shown.size() * step + maxi(groups - 1, 0) * END_GROUP_GAP
	var x: float = (area.x - total) / 2.0 + step / 2.0
	last = "?"
	for e: Dictionary in shown:
		var g: String = _group(e)
		if last != "?" and g != last:
			x += END_GROUP_GAP
		last = g
		var tip: float = (e["pos"] as Vector2).y * area.y
		if e["id"] == dc.selected_end:
			tip -= RAISE
		var hit: Rect2 = Rect2(x - step / 2.0 + 3.0, tip - 14.0, step - 6.0, _canvas.size.y - tip + 14.0)
		_ends.append({"id": e["id"], "x": x, "tip": tip, "hit": hit, "e": e, "group": g})
		x += step


## A jumper with both ends wired is drawn as one link between its two points.
func _is_wired_jumper(e: Dictionary, by_id: Dictionary) -> bool:
	var wid: String = str(e["id"]).get_slice("/", 0)
	var w: Wire = ctl.inst.wires.get(wid)
	if w == null or not w.cable_id.is_empty():
		return false
	var a: Dictionary = by_id.get(wid + "/a", {})
	var b: Dictionary = by_id.get(wid + "/b", {})
	return not a.is_empty() and not b.is_empty() and str(a["connected_to"]) != "" and str(b["connected_to"]) != ""


func _group(e: Dictionary) -> String:
	var wid: String = str(e["id"]).get_slice("/", 0)
	var w: Wire = ctl.inst.wires.get(wid)
	return wid if w == null or w.cable_id.is_empty() else w.cable_id


func _centered(c: Vector2, s: Vector2) -> Rect2:
	return Rect2(c - s / 2.0, s)


func _text_w(font: Font, text: String, fs: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## Label shown inside a point box (full label goes to the hover tooltip).
func _short(p: Dictionary) -> String:
	var id: String = p["id"]
	var parts: PackedStringArray = id.split("/")
	if parts.size() == 3:
		var t0: String = parts[2]
		if t0.contains("_"):
			return t0.get_slice("_", 0)
		return "L" if t0 in ["in", "out"] else t0  # breaker in/out carry L; PE, A2, 3 are named
	return p["label"]


func _full_label(p: Dictionary) -> String:
	var id: String = p["id"]
	var parts: PackedStringArray = id.split("/")
	if parts.size() == 3:
		var t: String = parts[2]
		if not t.contains("_") and not t in ["in", "out"]:  # PE, coil A2, trigger 3
			return "%s – %s" % [str(p["label"]).trim_suffix(" " + t), t]
		var side: String = tr("vstup") if t.ends_with("in") else tr("výstup")
		var conductor: String = t.get_slice("_", 0) if t.contains("_") else "L"
		return "%s – %s %s" % [str(p["label"]).trim_suffix(" " + t), conductor, side]
	return p["label"]


## Where the n-th of `count` wires enters a point, and the direction it leaves in.
func _anchor(point_id: String, k: int, count: int, toward: Vector2) -> Array:
	var info: Dictionary = _points[point_id]
	var r: Rect2 = info["rect"]
	var f: float = (k + 1.0) / (count + 1.0)
	if info["p"]["kind"] == "wago":  # each wire goes into its own slot of the WAGO
		f = WagoDrawing.slot_fraction(k, int(info["p"]["capacity"]))
	match info["edge"]:
		"top":
			return [Vector2(r.position.x + r.size.x * f, r.position.y), Vector2.UP]
		"right":
			return [Vector2(r.end.x, r.position.y + r.size.y * f), Vector2.RIGHT]
		"left":
			return [Vector2(r.position.x, r.position.y + r.size.y * f), Vector2.LEFT]
		"bar":
			var sx: float = _bar_screw(point_id, r, toward.x)
			if toward.y < r.get_center().y:
				return [Vector2(sx, r.position.y), Vector2.UP]
			return [Vector2(sx, r.end.y), Vector2.DOWN]
	return [Vector2(r.position.x + r.size.x * f, r.end.y), Vector2.DOWN]


## The free screw of a bar nearest to x (each wire gets its own screw while screws last).
func _bar_screw(point_id: String, r: Rect2, x: float) -> float:
	var usable: float = r.size.x - BAR_LABEL_W
	var best: int = -1
	for i: int in BAR_SCREWS:
		if _bar_used.has("%s:%d" % [point_id, i]):
			continue
		if best < 0 or absf(_screw_x(r, i) - x) < absf(_screw_x(r, best) - x):
			best = i
	if best < 0:
		best = clampi(int((x - r.position.x - BAR_LABEL_W) / usable * BAR_SCREWS), 0, BAR_SCREWS - 1)
	_bar_used["%s:%d" % [point_id, best]] = true
	return _screw_x(r, best)


func _screw_x(r: Rect2, i: int) -> float:
	return r.position.x + BAR_LABEL_W + (r.size.x - BAR_LABEL_W) * (i + 0.5) / BAR_SCREWS


# ---- input ----

func _on_canvas_input(event: InputEvent) -> void:
	if dc == null:
		return
	if event is InputEventMouseMotion:
		_mouse = (event as InputEventMouseMotion).position
		if not (_drag_din.is_empty() and _drag_wago.is_empty()) and _mouse.distance_to(_drag_start) > DRAG_THRESHOLD:
			_drag_moved = true
		var over_module: bool = str(_hit(_mouse).get("kind", "")) == "module"
		_canvas.mouse_default_cursor_shape = Control.CURSOR_MOVE if over_module or _drag_moved \
			else Control.CURSOR_ARROW
		_canvas.queue_redraw()
		return
	if not event is InputEventMouseButton:
		return
	var mb: InputEventMouseButton = event
	if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and not _drag_din.is_empty():
		if _drag_moved:
			dc.move_din(_drag_din, _drag_index(mb.position.x))
		_drag_din = ""
		_drag_moved = false
		_canvas.accept_event()
		_canvas.queue_redraw()
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and not _drag_wago.is_empty():
		var id: String = _drag_wago
		_drag_wago = ""
		if _drag_moved:
			dc.move_wago(id, (mb.position + _drag_grab) / _plan_area())
		else:
			_click(_drag_start)  # a press without a drag is an ordinary click on the WAGO
		_drag_moved = false
		_canvas.accept_event()
		_canvas.queue_redraw()
		return
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and dc.mode == DetailController.DetailMode.WIRE:
		var hit: Dictionary = _hit(mb.position)
		if str(hit.get("kind", "")) == "module":
			_drag_din = hit["id"]
			_drag_start = mb.position
			_drag_moved = false
			_canvas.accept_event()
			return
		if str(hit.get("kind", "")) == "point" and not _covered() and _points[hit["id"]]["p"]["kind"] == "wago":
			_drag_wago = hit["id"]  # click or drag: decided on release
			_drag_start = mb.position
			_drag_grab = (_points[hit["id"]]["rect"] as Rect2).get_center() - mb.position
			_drag_moved = false
			_canvas.accept_event()
			return
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		_drag_din = ""  # right click also cancels a drag
		_drag_wago = ""
		_drag_moved = false
		dc.selected_end = ""
		dc.clear_probes()
	elif mb.button_index == MOUSE_BUTTON_LEFT:
		_click(mb.position)
	else:
		return
	_canvas.accept_event()
	_canvas.queue_redraw()


func _click(pos: Vector2) -> void:
	var hit: Dictionary = _hit(pos)
	match str(hit.get("kind", "")):
		"supply_lever":
			ctl.toggle_supply()
			return
		"test":
			dc.press_test(hit["id"])
			return
		"label":
			_start_label(hit["id"])
			return
	if _covered():
		match str(hit.get("kind", "")):
			"lever":
				ctl.toggle_din(hit["id"])
			_:
				if _box_rect().has_point(pos) or not hit.is_empty():
					ctl.message = tr("Pod krytem nejde zapojovat ani měřit. Nejdřív sundej kryt (vpravo).")
		return
	if dc.mode != DetailController.DetailMode.WIRE:
		# instruments only measure: points and ends are probed, levers still switch
		match str(hit.get("kind", "")):
			"lever":
				ctl.toggle_din(hit["id"])
			"end", "point":
				dc.probe(hit["id"])
		_reading_age = 0.0
		_refresh_mode()
		return
	match str(hit.get("kind", "")):
		"remove":
			dc.remove_din(hit["id"])
		"remove_wago":
			dc.remove_wago(hit["id"])
		"lever":
			ctl.toggle_din(hit["id"])
		"end":
			dc.click_end(hit["id"])
		"point":
			if dc.selected_end.is_empty():
				ctl.message = tr("Nejdřív klikni na konec vodiče dole.")
			else:
				dc.click_point(hit["id"])
		_:
			dc.selected_end = ""


func _hit(pos: Vector2) -> Dictionary:
	if _is_main() and _supply_fuse_rects()[1].grow(10.0).has_point(pos):
		return {"kind": "supply_lever"}
	for id: String in _tests:
		if (_tests[id] as Rect2).grow(4.0).has_point(pos):
			return {"kind": "test", "id": id}
	if _covered():
		for id: String in _levers:
			if (_levers[id] as Rect2).grow(10.0).has_point(pos):
				return {"kind": "lever", "id": id}
		for id: String in _slots:
			if (_slots[id] as Rect2).has_point(pos):
				return {"kind": "label", "id": id}
		for e: Dictionary in _ends:  # cable stubs under the box stay visible but do nothing
			if (e["hit"] as Rect2).has_point(pos):
				return {"kind": "end_covered", "id": e["id"]}
		return {}
	for id: String in _removers:
		if dc.mode == DetailController.DetailMode.WIRE and (_removers[id] as Vector2).distance_to(pos) <= 14.0:
			return {"kind": "remove", "id": id}
	for id: String in _levers:
		if (_levers[id] as Rect2).grow(10.0).has_point(pos):
			return {"kind": "lever", "id": id}
	if dc.mode == DetailController.DetailMode.WIRE:
		for id: String in _points:
			if _points[id]["p"]["kind"] == "wago" and _wago_x(id).distance_to(pos) <= 13.0:
				return {"kind": "remove_wago", "id": id}
	for e: Dictionary in _ends:
		if (e["hit"] as Rect2).has_point(pos):
			return {"kind": "end", "id": e["id"]}
	for id: String in _points:
		if (_points[id]["rect"] as Rect2).has_point(pos):
			return {"kind": "point", "id": id}
	# jumper caps last: a click inside a point box always means the point
	for cap: Dictionary in _caps:
		if cap.has("pos") and (cap["pos"] as Vector2).distance_to(pos) <= CAP_R + 4.0:
			return {"kind": "end", "id": cap["id"]}
	# the module body (not its lever, × or terminals) is the drag handle, wiring mode only
	if dc.mode == DetailController.DetailMode.WIRE:
		for id: String in _modules:
			if (_modules[id] as Rect2).has_point(pos):
				return {"kind": "module", "id": id}
	return {}


## Rail position the held module would take if dropped at x: the number of other modules left of x.
## Centre of the × that removes a WAGO: just outside its top-left corner (the live bolt sits top-right).
func _wago_x(point_id: String) -> Vector2:
	return (_points[point_id]["rect"] as Rect2).position + Vector2(-2.0, -2.0)


func get_canvas_size() -> Vector2:
	return _canvas.size


## Screenshot helper: shows module `id` held at canvas x as if mid-drag.
func demo_drag(id: String, x: float) -> void:
	_drag_din = id
	_drag_moved = true
	_mouse = Vector2(x, (_modules[id] as Rect2).get_center().y if _modules.has(id) else 0.0)
	_canvas.queue_redraw()


func _drag_index(x: float) -> int:
	var n: int = 0
	for id: String in _modules:
		if id != _drag_din and (_modules[id] as Rect2).get_center().x < x:
			n += 1
	return n


## While dragging a WAGO: a blue outline where it will land.
func _draw_wago_drag() -> void:
	if _drag_wago.is_empty() or not _drag_moved or not _points.has(_drag_wago):
		return
	var r: Rect2 = _points[_drag_wago]["rect"]
	var ghost: Rect2 = Rect2(_mouse + _drag_grab - r.size / 2.0, r.size)
	var st: StyleBoxFlat = _box_style(Color(0.13, 0.42, 0.85, 0.25), Color(0.3, 0.6, 1.0), 3, 6)
	_canvas.draw_style_box(st, ghost)


## While dragging: a blue ghost of the module under the mouse and a bar where it will land.
func _draw_drag() -> void:
	if _drag_din.is_empty() or not _drag_moved or not _modules.has(_drag_din):
		return
	var c: Control = _canvas
	var r: Rect2 = _modules[_drag_din]
	c.draw_rect(r, Color(1, 1, 1, 0.55))  # fade the original
	var ghost: Rect2 = Rect2(Vector2(_mouse.x - r.size.x / 2.0, r.position.y), r.size)
	c.draw_style_box(_box_style(Color(0.1, 0.45, 1.0, 0.25), COL_HOVER, 3, 6), ghost)
	for dn: Dictionary in _layout["din"]:
		if dn["id"] == _drag_din:
			var font: Font = c.get_theme_default_font()
			var label: String = str(dn["label"])
			c.draw_string(font, Vector2(ghost.get_center().x - _text_w(font, label, MODULE_LABEL_SIZE) / 2.0,
				ghost.get_center().y + 6.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, MODULE_LABEL_SIZE, COL_INK)
	var others: Array[Rect2] = []
	for id: String in _modules:
		if id != _drag_din:
			others.append(_modules[id])
	others.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
	var idx: int = _drag_index(_mouse.x)
	var bar_x: float = r.position.x
	if not others.is_empty():
		bar_x = others[0].position.x - 8.0 if idx == 0 else others[idx - 1].end.x + 8.0
	c.draw_line(Vector2(bar_x, r.position.y - 10.0), Vector2(bar_x, r.end.y + 10.0), COL_HOVER, 5.0)


# ---- drawing ----

func _draw_canvas() -> void:
	if dc == null or not ctl.inst.devices.has(_device):
		return
	_ensure_layout()
	_build_geometry()
	var c: Control = _canvas
	c.draw_style_box(_box_style(COL_CANVAS, COL_BORDER, 0, 6), Rect2(Vector2.ZERO, c.size))
	if _is_panel():
		PanelDrawing.draw_enclosure(c, _box_rect())
		_draw_rail()
		if _is_main():
			_draw_meter()
	_draw_links()  # also places the jumper caps, so hover is resolved after it
	var hov: Dictionary = _hit(_mouse) if hover_enabled else {}
	if _is_panel():
		_draw_modules(hov)
		_draw_drag()
	_draw_points(hov)
	_draw_wago_drag()
	if _covered():
		_draw_cover(hov)
	_draw_ends(hov)
	if not _covered():
		_draw_caps(hov)
	_draw_probes()
	_draw_tooltip(hov)


func _box_style(fill: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


## The house electricity meter, left under the supply terminals (clear of the rail and the bars).
func _draw_meter() -> void:
	var imp: int = MeterDrawing.impulses(ctl.meter_kwh)
	var now: int = Time.get_ticks_msec()
	if _meter_impulses >= 0 and imp > _meter_impulses:
		_meter_flash_ms = now
	_meter_impulses = imp
	var font: Font = _canvas.get_theme_default_font()
	MeterDrawing.draw(_canvas, _meter_rect(), font, ctl.meter_kwh, ctl.meter_power(),
		ctl.meter_cost(), now - _meter_flash_ms < MeterDrawing.LED_ON_MS)
	# main breaker before the meter: it sits in the meter box outside, so cover and mode never block it
	var fr: Array[Rect2] = _supply_fuse_rects()
	var hot: bool = hover_enabled and str(_hit(_mouse).get("kind", "")) == "supply_lever"
	PanelDrawing.centered_text(_canvas, font, tr("před elektroměrem"), Vector2(fr[0].get_center().x, fr[0].position.y - 10.0),
		13, COL_MUTED_INK)
	PanelDrawing.draw_module(_canvas, font, fr[0], fr[1], Rect2(), "main_switch", tr("Hl. jistič"), "",
		ctl.supply_on(), hot, false, 10.0)


func _meter_rect() -> Rect2:
	var area: Vector2 = _plan_area()
	var w: float = clampf(area.x * 0.12 - 24.0, 120.0, MeterDrawing.WIDTH)
	return Rect2(14.0, area.y * 0.22 + 46.0, w, MeterDrawing.height())


## [module, lever] of the main breaker before the meter, under the meter.
func _supply_fuse_rects() -> Array[Rect2]:
	var m: Rect2 = _meter_rect()
	var w: float = minf(m.size.x, 110.0)
	var r: Rect2 = Rect2(m.get_center().x - w / 2.0, m.end.y + 30.0, w, 140.0)
	var lever: Rect2 = Rect2(r.get_center() - Vector2(15.0, 22.0), Vector2(30.0, 60.0))
	return [r, lever]


func _draw_rail() -> void:
	var c: Control = _canvas
	var rail: Rect2 = _rail_rect()
	PanelDrawing.draw_rail(c, rail)
	if (_layout["din"] as Array).is_empty():
		var font: Font = c.get_theme_default_font()
		var t: String = tr("Prázdná DIN lišta — přístroje přidáš vpravo.")
		c.draw_string(font, Vector2(rail.get_center().x - _text_w(font, t, LABEL_SIZE) / 2.0, rail.position.y - 16.0), t,
			HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, COL_MUTED_INK)


func _draw_modules(hov: Dictionary) -> void:
	var c: Control = _canvas
	var font: Font = c.get_theme_default_font()
	var kind_hot: String = str(hov.get("kind", ""))
	for dn: Dictionary in _layout["din"]:
		var id: String = dn["id"]
		var r: Rect2 = _modules[id]
		var spec: Dictionary = Catalog.din(dn["type"])
		var kind: String = str(spec.get("kind", ""))
		var rating: String = ""
		if kind == "main_switch":
			rating = "%d A" % int(spec["rating"])
		elif kind in ["rcd", "rcbo"]:
			rating = "30 mA"
		elif kind == "relay" and str(spec["relay"]) == "hdo":
			rating = tr("signál NT") if bool(ctl.device_state(id).get("low_tariff", false)) else tr("signál VT")
		elif kind == "relay" and str(spec["relay"]) == "timer":
			var left: float = float(ctl.device_state(id).get("remaining", 0.0))
			rating = "%d s" % ceili(left) if left > 0.0 else "%d s" % int(Relay.STAIR_TIME)
		# the × shows only while the mouse is over this device, so a narrow breaker keeps its whole
		# width for the label ("B10" on a laptop screen)
		var show_x: bool = dc.mode == DetailController.DetailMode.WIRE and not _covered() \
			and hov.get("id", "") == id and _drag_din.is_empty()
		PanelDrawing.draw_module(c, font, r, _levers[id], _tests.get(id, Rect2()), kind, str(dn["label"]), rating,
			bool(ctl.device_state(id).get("closed", false)),
			kind_hot == "lever" and hov["id"] == id, kind_hot == "test" and hov["id"] == id,
			58.0 if show_x else 10.0)
		if not show_x:
			continue
		var rc: Vector2 = _removers[id]
		var hot: bool = kind_hot == "remove" and hov["id"] == id
		c.draw_circle(rc, 11.0, COL_OFF if hot else Color(0.82, 0.82, 0.84))
		var k: float = 4.5
		var xc: Color = Color.WHITE if hot else COL_MUTED_INK
		c.draw_line(rc + Vector2(-k, -k), rc + Vector2(k, k), xc, 2.0, true)
		c.draw_line(rc + Vector2(-k, k), rc + Vector2(k, -k), xc, 2.0, true)


func _draw_cover(hov: Dictionary) -> void:
	var mods: Array[Rect2] = []
	var slots: Array = []
	for dn: Dictionary in _layout["din"]:
		var id: String = dn["id"]
		mods.append(_modules[id])
		slots.append({"rect": _slots[id], "text": ctl.inst.din_label(id),
			"placeholder": _placeholders.get(id, ""),
			"hot": str(hov.get("kind", "")) == "label" and hov["id"] == id})
	PanelDrawing.draw_cover(_canvas, _canvas.get_theme_default_font(), _box_rect(), _window_rect(), mods,
		_strip_rect(), slots)
	# the window shows the device fronts: draw them again on top of the plate
	_draw_modules(hov)


## Opens the text field over the label of `id`.
func _start_label(id: String) -> void:
	_label_edit_id = id
	var r: Rect2 = _slots[id]
	_label_edit.position = Vector2(r.position.x - 20.0, r.position.y - 4.0)
	_label_edit.size = Vector2(maxf(r.size.x + 40.0, 220.0), r.size.y + 8.0)
	_label_edit.text = ctl.inst.din_label(id)
	_label_edit.visible = true
	_label_edit.grab_focus()
	_label_edit.select_all()


## Closes the text field; save = keep what was typed.
func _finish_label(save: bool) -> void:
	if _label_edit == null or _label_edit_id.is_empty():
		return
	var id: String = _label_edit_id
	_label_edit_id = ""  # first: hiding the field fires focus_exited again
	if save and dc != null:
		dc.set_din_label(id, _label_edit.text)
	_label_edit.visible = false
	_canvas.queue_redraw()


func _point_ends() -> Dictionary:
	## point id -> ordered wire ends wired into it (bottom ends first, then jumper links)
	var out: Dictionary = {}
	for e: Dictionary in _ends:
		var to: String = e["e"]["connected_to"]
		if to != "" and _points.has(to):
			if not out.has(to):
				out[to] = []
			(out[to] as Array).append(e["id"])
	for cap: Dictionary in _caps:
		var to: String = cap["e"]["connected_to"]
		if _points.has(to):
			if not out.has(to):
				out[to] = []
			(out[to] as Array).append(cap["id"])
	return out


func _draw_links() -> void:
	var per_point: Dictionary = _point_ends()
	_bar_used.clear()
	# bottom ends wired to a point
	for e: Dictionary in _ends:
		var to: String = e["e"]["connected_to"]
		if to == "" or not _points.has(to):
			continue
		var tip: Vector2 = Vector2(e["x"], e["tip"])
		var lst: Array = per_point[to]
		var anc: Array = _anchor(to, lst.find(e["id"]), lst.size(), tip)
		var pts: PackedVector2Array = _bezier(tip, Vector2.UP, anc[0], anc[1])
		_conductor(pts, e["e"]["color"], LINK_WIDTH, e["id"] == dc.selected_end)
	# jumpers wired on both ends: one link from point to point
	var done: Dictionary = {}
	for cap: Dictionary in _caps:
		var wid: String = str(cap["id"]).get_slice("/", 0)
		var to: String = cap["e"]["connected_to"]
		var other_to: String = ""
		for c2: Dictionary in _caps:
			if c2["id"] != cap["id"] and str(c2["id"]).get_slice("/", 0) == wid:
				other_to = c2["e"]["connected_to"]
		var toward: Vector2 = (_points[other_to]["rect"] as Rect2).get_center() if _points.has(other_to) else Vector2.ZERO
		var lst: Array = per_point[to]
		var anc: Array = _anchor(to, lst.find(cap["id"]), lst.size(), toward)
		cap["edge"] = anc[0]
		cap["dir"] = anc[1]
		cap["pos"] = anc[0] + (anc[1] as Vector2) * (CAP_R + 2.0)  # just outside the box, clear of its text
		if done.has(wid):
			var a: Dictionary = done[wid]
			_conductor(_bezier(a["edge"], a["dir"], anc[0], anc[1]), cap["e"]["color"], LINK_WIDTH, false)
		else:
			done[wid] = cap


func _bezier(a: Vector2, da: Vector2, b: Vector2, db: Vector2) -> PackedVector2Array:
	var k: float = clampf(a.distance_to(b) * 0.45, 30.0, 170.0)
	var c1: Vector2 = a + da * k
	var c2: Vector2 = b + db * k
	var pts: PackedVector2Array = PackedVector2Array()
	var n: int = 24
	for i: int in n + 1:
		var t: float = float(i) / n
		var u: float = 1.0 - t
		pts.append(a * u * u * u + c1 * 3.0 * u * u * t + c2 * 3.0 * u * t * t + b * t * t * t)
	return pts


## Thick conductor in its colour with a dark outline; PE gets green stripes.
func _conductor(pts: PackedVector2Array, col: Color, width: float, glow: bool) -> void:
	var c: Control = _canvas
	if glow:
		c.draw_polyline(pts, COL_SELECT, width + 12.0, true)
	c.draw_polyline(pts, COL_OUTLINE, width + 4.0, true)
	c.draw_polyline(pts, col, width, true)
	if col != Catalog.COLOR_PE:
		return
	var acc: float = 0.0
	for i: int in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var seg: float = a.distance_to(b)
		var t: float = 0.0
		while t < seg:
			var stripe: int = int(acc / PE_STRIPE)
			var step: float = maxf(minf((stripe + 1) * PE_STRIPE - acc, seg - t), 0.01)
			if stripe % 2 == 1:
				c.draw_line(a.lerp(b, t / seg), a.lerp(b, minf((t + step) / seg, 1.0)), COL_PE_STRIPE, width)
			t += step
			acc += step


func _draw_points(hov: Dictionary) -> void:
	var c: Control = _canvas
	var font: Font = c.get_theme_default_font()
	var selecting: bool = not dc.selected_end.is_empty()
	for id: String in _points:
		var info: Dictionary = _points[id]
		var p: Dictionary = info["p"]
		var r: Rect2 = info["rect"]
		var cap: int = p["capacity"]
		var used: int = p["used"]
		var full: bool = cap >= 0 and used >= cap
		var live: bool = ctl.show_live() and dc.live(id)
		var hovered: bool = str(hov.get("kind", "")) == "point" and hov["id"] == id
		if selecting and not full:
			c.draw_style_box(_box_style(COL_FREE, Color(0, 0, 0, 0), 0, 10), r.grow(6.0))
		if hovered:
			c.draw_style_box(_box_style(Color(0, 0, 0, 0), COL_HOVER, 3, 10), r.grow(5.0))
		if p["kind"] == "bar":
			_draw_bar(font, p, r, live)
		elif p["kind"] == "wago":
			WagoDrawing.draw(c, font, r, str(info["edge"]), cap, used, live, selecting and full)
		else:
			var fill: Color = COL_TERMINAL
			if p["kind"] == "wago":
				fill = COL_WAGO
			elif p["kind"] == "supply":
				fill = COL_SUPPLY
			if selecting and full:
				fill = COL_FULL
			c.draw_style_box(_box_style(fill, COL_LIVE if live else COL_BORDER, 4 if live else 2, 8), r)
			var ink: Color = COL_MUTED_INK if selecting and full else COL_INK
			var label: String = _short(p)
			var fs: int = LABEL_SIZE
			while fs > 14 and _text_w(font, label, fs) > r.size.x - 8.0:
				fs -= 1
			c.draw_string(font, Vector2(r.get_center().x - _text_w(font, label, fs) / 2.0, r.position.y + r.size.y * 0.5 - 1.0),
				label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
			var count: String = "%d/%d" % [used, cap]
			if r.size.x >= 110.0:
				count = tr("obsazeno %d/%d") % [used, cap]
			c.draw_string(font, Vector2(r.get_center().x - _text_w(font, count, SMALL_SIZE) / 2.0, r.end.y - 8.0),
				count, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL_SIZE, COL_LIVE if full else COL_MUTED_INK)
		if live:
			_bolt(r.position + Vector2(r.size.x, 0.0) + Vector2(-2.0, 2.0))
		# × to remove a WAGO, only while the mouse is on it (wiring mode)
		var hk: String = str(hov.get("kind", ""))
		if p["kind"] == "wago" and dc.mode == DetailController.DetailMode.WIRE \
				and (hk == "point" or hk == "remove_wago") and hov["id"] == id:
			var xc: Vector2 = _wago_x(id)
			var hot: bool = hk == "remove_wago"
			c.draw_circle(xc, 11.0, COL_OFF if hot else Color(0.82, 0.82, 0.84))
			var k: float = 4.5
			var xcol: Color = Color.WHITE if hot else COL_MUTED_INK
			c.draw_line(xc + Vector2(-k, -k), xc + Vector2(k, k), xcol, 2.0, true)
			c.draw_line(xc + Vector2(-k, k), xc + Vector2(k, -k), xcol, 2.0, true)


func _draw_bar(font: Font, p: Dictionary, r: Rect2, live: bool) -> void:
	var c: Control = _canvas
	var is_pe: bool = str(p["id"]).ends_with("PE")
	var col: Color = Catalog.COLOR_PE if is_pe else Catalog.COLOR_N
	c.draw_style_box(_box_style(col, COL_LIVE if live else COL_OUTLINE, 4 if live else 2, 4), r)
	if is_pe:
		var x: float = r.position.x + 10.0
		while x < r.end.x - 14.0:
			c.draw_rect(Rect2(x, r.position.y + 3.0, 10.0, r.size.y - 6.0), COL_PE_STRIPE)
			x += 26.0
	var label_bg: Rect2 = Rect2(r.position + Vector2(4.0, 3.0), Vector2(BAR_LABEL_W - 12.0, r.size.y - 6.0))
	c.draw_style_box(_box_style(Color(1, 1, 1, 0.9), Color(0, 0, 0, 0), 0, 3), label_bg)
	c.draw_string(font, Vector2(label_bg.position.x + 6.0, r.get_center().y + 6.0), str(p["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, COL_INK)
	var usable: float = r.size.x - BAR_LABEL_W
	for i: int in BAR_SCREWS:
		var s: Vector2 = Vector2(r.position.x + BAR_LABEL_W + usable * (i + 0.5) / BAR_SCREWS, r.get_center().y)
		c.draw_circle(s, 7.0, COL_SCREW)
		c.draw_circle(s, 7.0, COL_OUTLINE, false, 1.5, true)
		c.draw_line(s + Vector2(-4.0, 0.0), s + Vector2(4.0, 0.0), COL_OUTLINE, 2.0)
	var count: String = _wires_text(int(p["used"]))
	c.draw_string(font, Vector2(r.end.x + 8.0, r.get_center().y + 6.0), count, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL_SIZE, COL_MUTED_INK)


## "3 vodiče" with Czech plural forms.
func _wires_text(n: int) -> String:
	if n == 1:
		return tr("1 vodič")
	if n >= 2 and n <= 4:
		return tr("%d vodiče") % n
	return tr("%d vodičů") % n


## Small red badge with a lightning bolt marking a live point or a loose live end.
func _bolt(center: Vector2) -> void:
	var c: Control = _canvas
	c.draw_circle(center, 12.0, COL_LIVE)
	c.draw_circle(center, 12.0, Color.WHITE, false, 2.0, true)
	var s: float = 8.0
	var poly: PackedVector2Array = PackedVector2Array([
		Vector2(0.15, -1.0), Vector2(-0.55, 0.15), Vector2(-0.05, 0.15),
		Vector2(-0.2, 1.0), Vector2(0.55, -0.2), Vector2(0.05, -0.2),
	])
	for i: int in poly.size():
		poly[i] = center + poly[i] * s
	c.draw_colored_polygon(poly, Color(1.0, 0.92, 0.3))


func _draw_ends(hov: Dictionary) -> void:
	var c: Control = _canvas
	var font: Font = c.get_theme_default_font()
	var bottom: float = _plan_area().y
	# cable jackets and group labels
	var i: int = 0
	while i < _ends.size():
		var g: String = _ends[i]["group"]
		var j: int = i
		while j + 1 < _ends.size() and _ends[j + 1]["group"] == g:
			j += 1
		var x0: float = _ends[i]["x"] - 14.0
		var x1: float = _ends[j]["x"] + 14.0
		c.draw_style_box(_box_style(COL_JACKET, Color(0, 0, 0, 0), 0, 6), Rect2(x0, bottom - 6.0, x1 - x0, 14.0))
		var gl: String = str(_ends[i]["e"]["label"]).get_slice(" · ", 0)
		var gw: float = _text_w(font, gl, GROUP_LABEL_SIZE)
		c.draw_string(font, Vector2((x0 + x1) / 2.0 - gw / 2.0, bottom + END_BAND - 10.0), gl, HORIZONTAL_ALIGNMENT_LEFT, -1, GROUP_LABEL_SIZE, COL_MUTED_INK)
		i = j + 1
	for e: Dictionary in _ends:
		var x: float = e["x"]
		var tip: float = e["tip"]
		var sel: bool = e["id"] == dc.selected_end
		var hovered: bool = str(hov.get("kind", "")) == "end" and hov["id"] == e["id"]
		var wired: bool = str(e["e"]["connected_to"]) != ""
		var pts: PackedVector2Array = PackedVector2Array([Vector2(x, bottom), Vector2(x, tip)])
		if hovered and not sel:
			c.draw_polyline(pts, COL_HOVER, END_WIDTH + 10.0, true)
		_conductor(pts, e["e"]["color"], END_WIDTH, sel)
		if not wired:
			# bare copper tip of a loose conductor
			c.draw_line(Vector2(x, tip), Vector2(x, tip - 9.0), COL_COPPER, 4.0, true)
			if ctl.show_live() and dc.live(e["id"]):
				_bolt(Vector2(x, tip - 24.0))
		var core: String = str(e["e"]["label"]).get_slice(" · ", 1)
		var cw: float = _text_w(font, core, END_LABEL_SIZE)
		c.draw_string(font, Vector2(x - cw / 2.0, bottom + 28.0), core, HORIZONTAL_ALIGNMENT_LEFT, -1, END_LABEL_SIZE,
			COL_SELECT.darkened(0.3) if sel else COL_INK)


func _draw_caps(hov: Dictionary) -> void:
	for cap: Dictionary in _caps:
		if not cap.has("pos"):
			continue
		var hovered: bool = str(hov.get("kind", "")) == "end" and hov["id"] == cap["id"]
		if hovered:
			_canvas.draw_circle(cap["pos"], CAP_R + 5.0, COL_HOVER)
		_canvas.draw_circle(cap["pos"], CAP_R, cap["e"]["color"])
		_canvas.draw_circle(cap["pos"], CAP_R, COL_OUTLINE, false, 2.0, true)


func _draw_tooltip(hov: Dictionary) -> void:
	var text: String = ""
	match str(hov.get("kind", "")):
		"point":
			var p: Dictionary = _points[hov["id"]]["p"]
			text = _full_label(p)
			if p["kind"] == "wago" and dc.mode == DetailController.DetailMode.WIRE:
				text = "%s  ·  %s" % [text, tr("táhni = přesunout")]
			if dc.mode == DetailController.DetailMode.TESTER:
				text = "%s  ·  %s" % [text, _earth_text(hov["id"])]
		"end":
			text = _end_tooltip(hov["id"])
			if dc.mode != DetailController.DetailMode.WIRE:
				text = text.get_slice("  ·  ", 0).get_slice(" → ", 0)
			if dc.mode == DetailController.DetailMode.TESTER:
				text = "%s  ·  %s" % [text, _earth_text(hov["id"])]
		"lever":
			text = tr("Klik = zapnout / vypnout")
		"supply_lever":
			text = tr("Hlavní jistič před elektroměrem: vypne i svorky přívodu. Klik = zapnout / vypnout")
		"remove":
			text = tr("Odebrat přístroj")
		"remove_wago":
			text = tr("Odebrat WAGO (vodiče v něm se uvolní)")
		"module":
			text = tr("Táhni = přesunout na liště")
		"test":
			text = tr("Testovací tlačítko T")
		"label":
			text = tr("Klik = napsat štítek")
	if not _drag_din.is_empty() or (not _drag_wago.is_empty() and _drag_moved):
		text = ""
	if text.is_empty():
		return
	var c: Control = _canvas
	var font: Font = c.get_theme_default_font()
	var w: float = _text_w(font, text, 18) + 20.0
	var pos: Vector2 = _mouse + Vector2(18.0, -40.0)
	pos.x = clampf(pos.x, 4.0, c.size.x - w - 4.0)
	pos.y = clampf(pos.y, 4.0, c.size.y - 36.0)
	c.draw_style_box(_box_style(Color(0.1, 0.1, 0.12, 0.95), Color(0, 0, 0, 0), 0, 4), Rect2(pos, Vector2(w, 32.0)))
	c.draw_string(font, pos + Vector2(10.0, 23.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)


## "U proti zemi: X V" — voltage of a point against the house floor, as the tester sees it. A point
## cut off from the supply shows 0 V (its solved voltage is only the solver's pull towards EARTH).
func _earth_text(point_or_end: String) -> String:
	var sol: Solution = ctl.sim.solution
	var u: float = 0.0
	if sol != null and Instruments.supplied_nodes(ctl).has(ctl.sim.circuit.node_of(point_or_end)):
		u = absf(sol.voltage(point_or_end) - sol.voltage(SimConstants.LOCAL_EARTH))
	return tr("U proti zemi: %s") % Instruments.format_voltage(u)


## Screen position of a probe tip on a probed point (left edge of its box) or end (conductor tip).
func _probe_pos(id: String) -> Vector2:
	if _points.has(id):
		var r: Rect2 = _points[id]["rect"]
		return Vector2(r.position.x - 7.0, r.get_center().y)
	for e: Dictionary in _ends:
		if e["id"] == id:
			return Vector2(e["x"], e["tip"] - 14.0)
	for cap: Dictionary in _caps:
		if cap["id"] == id and cap.has("pos"):
			return cap["pos"]
	return Vector2(-1000, -1000)


## Red and black probe tips on the probed points: ring around the box plus a tip badge.
func _draw_probes() -> void:
	if dc.mode == DetailController.DetailMode.WIRE:
		return
	var c: Control = _canvas
	var font: Font = c.get_theme_default_font()
	for pr: Array in [[dc.probe_a, COL_PROBE_RED, "+"], [dc.probe_b, COL_PROBE_BLACK, "−"]]:
		var id: String = pr[0]
		if id.is_empty():
			continue
		var col: Color = pr[1]
		if _points.has(id):
			c.draw_style_box(_box_style(Color(0, 0, 0, 0), col, 5, 10), (_points[id]["rect"] as Rect2).grow(7.0))
		var pos: Vector2 = _probe_pos(id)
		c.draw_circle(pos, PROBE_R + 2.0, Color.WHITE)
		c.draw_circle(pos, PROBE_R, col)
		var mark: String = pr[2]
		var mw: float = _text_w(font, mark, 20)
		c.draw_string(font, pos + Vector2(-mw / 2.0, 7.0), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)


func _end_tooltip(end_id: String) -> String:
	for e: Dictionary in _layout["ends"]:
		if e["id"] == end_id:
			var to: String = e["connected_to"]
			if to.is_empty():
				return str(e["label"]) + "  ·  " + tr("nezapojeno")
			var where: String = _full_label(_points[to]["p"]) if _points.has(to) else to
			return "%s → %s  ·  %s" % [e["label"], where, tr("klik = odpojit")]
	return ""
