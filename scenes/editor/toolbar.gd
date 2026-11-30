extends PanelContainer
## Left tool palette. Each button shows the same symbol as the plan; the active tool is highlighted.

const PlanView := preload("res://scenes/editor/plan_view.gd")
const BUTTON_HEIGHT: int = 44  # 44, not 48: the whole palette fits 900 px without scrolling
const ICON_W: float = 44.0
const COL_ACTIVE := Color(0.13, 0.42, 0.85)
const COL_KEY := Color(1, 1, 1, 0.45)
# rows of [label, cable type, icon]
const CABLE_ROWS: Array = [
	[["3×1,5", "cyky_3x1_5", "cable3"], ["3×2,5", "cyky_3x2_5", "cable3"]],
	[["3×4", "cyky_3x4", "cable3"], ["3×6", "cyky_3x6", "cable3"]],
	[["3×10", "cyky_3x10", "cable3"], ["4×1,5", "cyky_4x1_5", "cable4"]],
	[["3×1,5 O", "cyky_o_3x1_5", "cable3o"]],
]
# single CY 1,5 conductors: one small colour swatch each, all in one row
const WIRE_SWATCHES: Array = [
	["cy_1_5_brown", Catalog.COLOR_L, "CY 1,5 hnědý"],
	["cy_1_5_black", Catalog.COLOR_BLACK, "CY 1,5 černý"],
	["cy_1_5_grey", Catalog.COLOR_GREY, "CY 1,5 šedý"],
	["cy_1_5_blue", Catalog.COLOR_N, "CY 1,5 modrý"],
	["cy_1_5_pe", Catalog.COLOR_PE, "CY 1,5 zelenožlutý"],
]
const COL_SECTION := Color(0.7, 0.72, 0.76)

var ctl: EditorController
var _entries: Array[Dictionary] = []  # {tool, type, button}
var _scroll: ScrollContainer
var _plan_box: VBoxContainer  # palette shown instead while painting the floor plan
var _plan_buttons: Array[Button] = []


func setup(ctl_: EditorController) -> void:
	ctl = ctl_
	custom_minimum_size = Vector2(250, 0)
	var scroll: ScrollContainer = ScrollContainer.new()
	_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)
	var first_row: HBoxContainer = HBoxContainer.new()
	first_row.add_theme_constant_override("separation", 4)
	box.add_child(first_row)
	_add(first_row, tr("Ruka"), EditorTool.Tool.HAND, "", "hand", true)
	_add(first_row, tr("Přesunout"), EditorTool.Tool.MOVE, "", "move", true)
	_section(box, tr("Prvky"))
	_add(box, tr("Zásuvka"), EditorTool.Tool.PLACE, "socket", "socket")
	# switches two per row so the palette (with cables and CY wires) still fits without scrolling
	for pair: Array in [[["ř. 1", "switch_1"], ["ř. 5", "switch_5"]], [["ř. 6", "switch_6"], ["ř. 7", "switch_7"]]]:
		var srow: HBoxContainer = HBoxContainer.new()
		srow.add_theme_constant_override("separation", 4)
		box.add_child(srow)
		for sw: Array in pair:
			_add(srow, tr(sw[0]), EditorTool.Tool.PLACE, sw[1], sw[1], true)
			(_entries[-1]["button"] as Button).tooltip_text = tr("Vypínač %s") % tr(sw[0])
	var lrow: HBoxContainer = HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 4)
	box.add_child(lrow)
	_add(lrow, tr("Světlo"), EditorTool.Tool.PLACE, "light", "light", true)
	_add(lrow, tr("Krabice"), EditorTool.Tool.PLACE, "junction_box", "junction_box", true)
	# after the first nine entries, so the 1–9 hotkeys of the older tools stay the same
	var xrow: HBoxContainer = HBoxContainer.new()
	xrow.add_theme_constant_override("separation", 4)
	box.add_child(xrow)
	_add(xrow, tr("Venkovní"), EditorTool.Tool.PLACE, "socket_outdoor", "socket_outdoor", true)
	(_entries[-1]["button"] as Button).tooltip_text = tr("Venkovní zásuvka IP44")
	_add(xrow, tr("Bojler"), EditorTool.Tool.PLACE, "boiler", "boiler", true)
	(_entries[-1]["button"] as Button).tooltip_text = tr("Bojler 80 l, 2 kW, připojený napevno")
	var trow: HBoxContainer = HBoxContainer.new()
	trow.add_theme_constant_override("separation", 4)
	box.add_child(trow)
	_add(trow, tr("Tlačítko"), EditorTool.Tool.PLACE, "button", "button", true)
	(_entries[-1]["button"] as Button).tooltip_text = tr("Tlačítko pro schodišťový automat nebo impulzní relé")
	_add(trow, tr("Rozvaděč"), EditorTool.Tool.PLACE, "subpanel", "subpanel", true)
	(_entries[-1]["button"] as Button).tooltip_text = tr("Podružná rozvodnice — napájí se kabelem z hlavní")
	_section(box, tr("Kabely a vodiče"))
	# cables share rows (two per row) so the whole palette fits without scrolling
	for pair: Array in CABLE_ROWS:
		var crow: HBoxContainer = HBoxContainer.new()
		crow.add_theme_constant_override("separation", 4)
		box.add_child(crow)
		for c: Array in pair:
			_add(crow, tr(c[0]), EditorTool.Tool.CABLE, c[1], c[2], true)
	var wrow: HBoxContainer = HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 4)
	box.add_child(wrow)
	var cy: Label = Label.new()
	cy.text = "CY"
	cy.add_theme_font_size_override("font_size", 18)
	cy.custom_minimum_size = Vector2(34, 0)
	cy.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wrow.add_child(cy)
	for w: Array in WIRE_SWATCHES:
		_add_swatch(wrow, w[0], w[1], tr(w[2]))
	box.add_child(HSeparator.new())
	# clamp meter and delete share the last row so both stay visible without scrolling
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	_add(row, tr("Kleště"), EditorTool.Tool.CLAMP, "", "clamp", true)
	_add(row, tr("Smazat"), EditorTool.Tool.DELETE, "", "delete", true)
	_build_plan_box()


func _build_plan_box() -> void:
	_plan_box = VBoxContainer.new()
	_plan_box.add_theme_constant_override("separation", 4)
	_plan_box.visible = false
	add_child(_plan_box)
	_section(_plan_box, tr("Půdorys"))
	var P: Dictionary = PlanEditController.PlanTool
	for e: Array in [[tr("Místnost"), P.ROOM, "room"], [tr("Dveře"), P.DOOR, "door"],
			[tr("Přejmenovat"), P.RENAME, "rename"], [tr("Smazat"), P.ERASE, "delete"]]:
		var t: int = e[1]
		var b: Button = _make_button(e[0], e[2], false)
		b.pressed.connect(func() -> void: select_plan_tool(t))
		_plan_box.add_child(b)
		_plan_buttons.append(b)
	_plan_box.add_child(HSeparator.new())
	var done: Button = _make_button(tr("Hotovo"), "done", false)
	done.pressed.connect(func() -> void: ctl.set_plan_mode(false))
	_plan_box.add_child(done)


func select_plan_tool(t: int) -> void:
	if t >= 0 and t < _plan_buttons.size():
		ctl.set_plan_tool(t)
		refresh()


func _section(box: VBoxContainer, text: String) -> void:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_color_override("font_color", COL_SECTION)
	box.add_child(l)


## compact: half-width button sharing a row (smaller icon gap and font).
func _add(box: BoxContainer, text: String, t: int, type_id: String, icon: String, compact: bool = false) -> void:
	var b: Button = _make_button(text, icon, compact)
	var index: int = _entries.size()
	b.pressed.connect(func() -> void: select(index))
	if index < 9 and compact:
		b.tooltip_text = tr("Klávesa %d") % (index + 1)
	if index < 9 and not compact:
		var k: Label = Label.new()
		k.text = str(index + 1)
		k.add_theme_font_size_override("font_size", 16)
		k.add_theme_color_override("font_color", COL_KEY)
		k.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
		k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(k)
		b.tooltip_text = tr("Klávesa %d") % (index + 1)
	box.add_child(b)
	_entries.append({"tool": t, "type": type_id, "button": b})


## A small square button with one coloured wire: picks a single CY conductor as the cable tool.
func _add_swatch(row: HBoxContainer, type_id: String, col: Color, tip: String) -> void:
	var b: Button = Button.new()
	b.custom_minimum_size = Vector2(38, BUTTON_HEIGHT)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	var active: StyleBoxFlat = StyleBoxFlat.new()
	active.bg_color = COL_ACTIVE
	active.set_corner_radius_all(4)
	b.add_theme_stylebox_override("disabled", active)
	var ic: Control = Control.new()
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ic.draw.connect(func() -> void:
		var y: float = ic.size.y / 2.0
		ic.draw_line(Vector2(5, y), Vector2(ic.size.x - 5, y), Color(0.75, 0.76, 0.8), 10.0)  # light rim: black stays visible
		ic.draw_line(Vector2(6, y), Vector2(ic.size.x - 6, y), col, 7.0)
		if col == Catalog.COLOR_PE:  # green stripes on the green-yellow wire
			var x: float = 8.0
			while x < ic.size.x - 8.0:
				ic.draw_line(Vector2(x, y), Vector2(x + 4.0, y), Color(0.1, 0.55, 0.2), 7.0)
				x += 10.0)
	b.add_child(ic)
	var index: int = _entries.size()
	b.pressed.connect(func() -> void: select(index))
	row.add_child(b)
	_entries.append({"tool": EditorTool.Tool.CABLE, "type": type_id, "button": b})


func _make_button(text: String, icon: String, compact: bool) -> Button:
	var b: Button = Button.new()
	b.text = text
	if compact:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_constant_override("h_separation", 0)
	var active: StyleBoxFlat = StyleBoxFlat.new()
	active.bg_color = COL_ACTIVE
	active.set_corner_radius_all(4)
	b.add_theme_stylebox_override("disabled", active)
	for st: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb: StyleBox = b.get_theme_stylebox(st).duplicate() if st != "disabled" else active
		if sb is StyleBoxFlat:
			(sb as StyleBoxFlat).content_margin_left = ICON_W + (12.0 if compact else 10.0)
			if compact:
				(sb as StyleBoxFlat).content_margin_right = 4.0
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_disabled_color", Color.WHITE)
	var ic: Control = Control.new()
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.position = Vector2(6, 0)
	ic.size = Vector2(ICON_W, BUTTON_HEIGHT)
	ic.draw.connect(func() -> void: _draw_icon(ic, icon))
	b.add_child(ic)
	return b


func _draw_icon(ic: Control, icon: String) -> void:
	var c: Vector2 = ic.size / 2.0
	match icon:
		"hand":
			# arrow pointer
			var pts: PackedVector2Array = PackedVector2Array([c + Vector2(-7, -13), c + Vector2(-7, 9), c + Vector2(-1, 4), c + Vector2(4, 13), c + Vector2(8, 11), c + Vector2(3, 2), c + Vector2(10, 1)])
			ic.draw_colored_polygon(pts, Color.WHITE)
		"move":
			# four-way arrow
			for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				var side: Vector2 = Vector2(-dir.y, dir.x)
				ic.draw_line(c, c + dir * 11.0, Color.WHITE, 3.0, true)
				ic.draw_colored_polygon(PackedVector2Array([c + dir * 13.0, c + dir * 7.0 + side * 4.0, c + dir * 7.0 - side * 4.0]), Color.WHITE)
		"room":
			ic.draw_rect(Rect2(c - Vector2(12, 9), Vector2(24, 18)), Color.WHITE, false, 3.0)
		"door":
			ic.draw_line(c + Vector2(-12, 10), c + Vector2(12, 10), Color.WHITE, 3.0)
			ic.draw_line(c + Vector2(-12, 10), c + Vector2(-12, -10), Color.WHITE, 3.0)
			ic.draw_arc(c + Vector2(-12, 10), 20.0, deg_to_rad(-90), 0.0, 12, Color.WHITE, 2.0, true)
		"rename":
			ic.draw_line(c + Vector2(-10, 10), c + Vector2(8, -8), Color.WHITE, 4.0, true)
			ic.draw_line(c + Vector2(-12, 12), c + Vector2(-9, 9), Color(1.0, 0.82, 0.1), 4.0, true)
		"done":
			ic.draw_polyline(PackedVector2Array([c + Vector2(-10, 0), c + Vector2(-3, 8), c + Vector2(11, -9)]), Color(0.4, 0.9, 0.4), 4.0, true)
		"delete":
			ic.draw_line(c + Vector2(-10, -10), c + Vector2(10, 10), Color(1.0, 0.35, 0.3), 4.0, true)
			ic.draw_line(c + Vector2(-10, 10), c + Vector2(10, -10), Color(1.0, 0.35, 0.3), 4.0, true)
		"clamp":
			draw_clamp_icon(ic, c, 1.0)
		"cable3", "cable4", "cable3o":
			var cores: Array[Color] = [Catalog.COLOR_PE, Catalog.COLOR_L, Catalog.COLOR_N]
			if icon == "cable4":
				cores = [Catalog.COLOR_PE, Catalog.COLOR_L, Catalog.COLOR_BLACK, Catalog.COLOR_GREY]
			elif icon == "cable3o":
				cores = [Catalog.COLOR_L, Catalog.COLOR_BLACK, Catalog.COLOR_GREY]
			var y0: float = c.y - (cores.size() - 1) * 2.5
			for i: int in cores.size():
				ic.draw_line(Vector2(4, y0 + i * 5.0), Vector2(ic.size.x - 4, y0 + i * 5.0), cores[i], 4.0)
		_:
			PlanView.draw_marker(ic, icon, c, 13.0, false, 1.0)


## Clamp meter: an open jaw ring on top of a yellow body.
static func draw_clamp_icon(ci: CanvasItem, c: Vector2, k: float) -> void:
	ci.draw_arc(c + Vector2(0, -5) * k, 9.0 * k, deg_to_rad(-60), deg_to_rad(240), 20, Color(0.2, 0.2, 0.22), 6.0 * k, true)
	ci.draw_arc(c + Vector2(0, -5) * k, 9.0 * k, deg_to_rad(-60), deg_to_rad(240), 20, Color(1.0, 0.82, 0.1), 3.0 * k, true)
	ci.draw_rect(Rect2(c + Vector2(-6, 4) * k, Vector2(12, 12) * k), Color(1.0, 0.82, 0.1))
	ci.draw_rect(Rect2(c + Vector2(-6, 4) * k, Vector2(12, 12) * k), Color(0.2, 0.2, 0.22), false, 2.0 * k)
	ci.draw_rect(Rect2(c + Vector2(-3, 7) * k, Vector2(6, 4) * k), Color(0.13, 0.2, 0.15))


func select(index: int) -> void:
	if ctl.plan_mode:
		select_plan_tool(index)  # number keys pick the painting tools
		return
	if index < 0 or index >= _entries.size():
		return
	var e: Dictionary = _entries[index]
	ctl.set_tool(e["tool"], e["type"])
	refresh()


func refresh() -> void:
	_scroll.visible = not ctl.plan_mode
	_plan_box.visible = ctl.plan_mode
	for i: int in _plan_buttons.size():
		_plan_buttons[i].disabled = ctl.plan_edit.tool == i
	for e: Dictionary in _entries:
		var active: bool = ctl.tool == e["tool"]
		if active and e["tool"] == EditorTool.Tool.PLACE:
			active = ctl.place_type == e["type"]
		elif active and e["tool"] == EditorTool.Tool.CABLE:
			active = ctl.cable_type == e["type"]
		(e["button"] as Button).disabled = active
