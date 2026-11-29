extends PanelContainer
## Left tool palette. Each button shows the same symbol as the plan; the active tool is highlighted.

const PlanView := preload("res://scenes/editor/plan_view.gd")
const BUTTON_HEIGHT: int = 48
const ICON_W: float = 44.0
const COL_ACTIVE := Color(0.13, 0.42, 0.85)
const COL_KEY := Color(1, 1, 1, 0.45)
const COL_SECTION := Color(0.7, 0.72, 0.76)

signal new_requested
signal open_requested
signal save_requested

var ctl: EditorController
var _undo_button: Button
var _redo_button: Button
var _entries: Array[Dictionary] = []  # {tool, type, button}


func setup(ctl_: EditorController) -> void:
	ctl = ctl_
	custom_minimum_size = Vector2(250, 0)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)
	_section(box, tr("Stavba"))
	var file_row: HBoxContainer = _row(box)
	_action(file_row, tr("Nová"), func() -> void: new_requested.emit())
	_action(file_row, tr("Otevřít…"), func() -> void: open_requested.emit())
	_action(box, tr("Uložit…"), func() -> void: save_requested.emit())
	var undo_row: HBoxContainer = _row(box)
	_undo_button = _action(undo_row, tr("↶ Zpět"), func() -> void: ctl.undo())
	_redo_button = _action(undo_row, tr("↷ Znovu"), func() -> void: ctl.redo())
	_undo_button.tooltip_text = tr("⌘Z")
	_redo_button.tooltip_text = tr("⌘⇧Z")
	box.add_child(HSeparator.new())
	_add(box, tr("Ruka"), EditorTool.Tool.HAND, "", "hand")
	_section(box, tr("Prvky"))
	_add(box, tr("Zásuvka"), EditorTool.Tool.PLACE, "socket", "socket")
	_add(box, tr("Vypínač ř. 1"), EditorTool.Tool.PLACE, "switch_1", "switch_1")
	_add(box, tr("Vypínač ř. 5"), EditorTool.Tool.PLACE, "switch_5", "switch_5")
	_add(box, tr("Vypínač ř. 6"), EditorTool.Tool.PLACE, "switch_6", "switch_6")
	_add(box, tr("Vypínač ř. 7"), EditorTool.Tool.PLACE, "switch_7", "switch_7")
	_add(box, tr("Světlo"), EditorTool.Tool.PLACE, "light", "light")
	_add(box, tr("Krabice"), EditorTool.Tool.PLACE, "junction_box", "junction_box")
	_section(box, tr("Kabely"))
	_add(box, tr("CYKY 3×1,5"), EditorTool.Tool.CABLE, "cyky_3x1_5", "cable3")
	_add(box, tr("CYKY 3×2,5"), EditorTool.Tool.CABLE, "cyky_3x2_5", "cable3")
	_add(box, tr("CYKY 4×1,5"), EditorTool.Tool.CABLE, "cyky_4x1_5", "cable4")
	box.add_child(HSeparator.new())
	# clamp meter and delete share the last row so both stay visible without scrolling
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	_add(row, tr("Kleště"), EditorTool.Tool.CLAMP, "", "clamp", true)
	_add(row, tr("Smazat"), EditorTool.Tool.DELETE, "", "delete", true)


func _row(box: VBoxContainer) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	return row


## Plain action button (no tool, no icon); shares a row when the parent is an HBoxContainer.
func _action(parent: BoxContainer, text: String, on_press: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _section(box: VBoxContainer, text: String) -> void:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_color_override("font_color", COL_SECTION)
	box.add_child(l)


## compact: half-width button sharing a row (smaller icon gap and font).
func _add(box: BoxContainer, text: String, t: int, type_id: String, icon: String, compact: bool = false) -> void:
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
			(sb as StyleBoxFlat).content_margin_left = ICON_W + (0.0 if compact else 10.0)
			if compact:
				(sb as StyleBoxFlat).content_margin_right = 4.0
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_disabled_color", Color.WHITE)
	var index: int = _entries.size()
	b.pressed.connect(func() -> void: select(index))
	var ic: Control = Control.new()
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.position = Vector2(6, 0)
	ic.size = Vector2(ICON_W, BUTTON_HEIGHT)
	ic.draw.connect(func() -> void: _draw_icon(ic, icon))
	b.add_child(ic)
	if index < 9:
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


func _draw_icon(ic: Control, icon: String) -> void:
	var c: Vector2 = ic.size / 2.0
	match icon:
		"hand":
			# arrow pointer
			var pts: PackedVector2Array = PackedVector2Array([c + Vector2(-7, -13), c + Vector2(-7, 9), c + Vector2(-1, 4), c + Vector2(4, 13), c + Vector2(8, 11), c + Vector2(3, 2), c + Vector2(10, 1)])
			ic.draw_colored_polygon(pts, Color.WHITE)
		"delete":
			ic.draw_line(c + Vector2(-10, -10), c + Vector2(10, 10), Color(1.0, 0.35, 0.3), 4.0, true)
			ic.draw_line(c + Vector2(-10, 10), c + Vector2(10, -10), Color(1.0, 0.35, 0.3), 4.0, true)
		"clamp":
			draw_clamp_icon(ic, c, 1.0)
		"cable3", "cable4":
			var cores: Array[Color] = [Catalog.COLOR_PE, Catalog.COLOR_L, Catalog.COLOR_N]
			if icon == "cable4":
				cores = [Catalog.COLOR_PE, Catalog.COLOR_L, Catalog.COLOR_BLACK, Catalog.COLOR_GREY]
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
	if index < 0 or index >= _entries.size():
		return
	var e: Dictionary = _entries[index]
	ctl.set_tool(e["tool"], e["type"])
	refresh()


func refresh() -> void:
	_undo_button.disabled = not ctl.can_undo()
	_redo_button.disabled = not ctl.can_redo()
	for e: Dictionary in _entries:
		var active: bool = ctl.tool == e["tool"]
		if active and e["tool"] == EditorTool.Tool.PLACE:
			active = ctl.place_type == e["type"]
		elif active and e["tool"] == EditorTool.Tool.CABLE:
			active = ctl.cable_type == e["type"]
		(e["button"] as Button).disabled = active
