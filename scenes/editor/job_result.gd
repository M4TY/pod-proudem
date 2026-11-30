extends Control
## Modal checklist of a job check or submission, styled like the map picker.

const JobUi := preload("res://scenes/editor/job_ui.gd")

signal back_requested
signal next_requested

const COL_OK: Color = Color(0.45, 0.9, 0.5)
const COL_BAD: Color = Color(1.0, 0.45, 0.4)
const COL_MUTED: Color = Color(0.68, 0.7, 0.74)
const ACCENT: Color = Color(1.0, 0.78, 0.15)
const BUTTON_H: int = 72

var _box: VBoxContainer


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim: ColorRect = ColorRect.new()  # also swallows clicks behind the dialog
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre: CenterContainer = CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	var panel: PanelContainer = PanelContainer.new()
	centre.add_child(panel)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.17, 0.2)
	style.border_color = Color(0.45, 0.6, 0.9)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(900, 0)
	_box.add_theme_constant_override("separation", 12)
	margin.add_child(_box)


## res: JobChecker result. submitted: scored hand-over (else a plain check). has_next: offer "Další zakázka".
func show_result(res: Dictionary, submitted: bool, has_next: bool = true) -> void:
	for ch: Node in _box.get_children():
		ch.queue_free()
	var passed: bool = bool(res["passed"])
	var heading: String = tr("Kontrola")
	if submitted:
		heading = tr("Zakázka splněna") if passed else tr("Ještě to není ono")
	_box.add_child(JobUi.label(heading, 34, (COL_OK if passed else COL_BAD) if submitted else Color.WHITE))
	if submitted and passed:
		var won: HBoxContainer = Icons.stars(int(res["stars"]), 34, ACCENT)
		won.add_theme_constant_override("separation", 4)
		var gap: Control = Control.new()
		gap.custom_minimum_size = Vector2(24, 0)
		won.add_child(gap)
		var earned: Label = JobUi.label(tr("Vyděláno: %s Kč") % JobUi.money(float(res["earned"])), 32, ACCENT)
		earned.autowrap_mode = TextServer.AUTOWRAP_OFF  # in a row a wrapping label gets no width
		won.add_child(earned)
		_box.add_child(won)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var items: VBoxContainer = VBoxContainer.new()
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.add_theme_constant_override("separation", 10)
	scroll.add_child(items)
	_box.add_child(scroll)
	for item: Dictionary in res["items"]:
		items.add_child(_item_row(item))
	# the list scrolls only when it would not fit the window; its height is known after layout
	scroll.custom_minimum_size = Vector2(0, 40)
	_fit_scroll.call_deferred(scroll, items)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_box.add_child(row)
	row.add_child(_button(tr("Zpět k práci"), func() -> void: back_requested.emit()))
	if submitted and passed and has_next:
		var next_b: Button = _button(tr("Další zakázka"), func() -> void: next_requested.emit())
		Icons.set_button(next_b, "play", 24, true)
		row.add_child(next_b)
	visible = true


func _fit_scroll(scroll: ScrollContainer, items: Control) -> void:
	await get_tree().process_frame
	if not is_instance_valid(scroll):
		return
	var max_h: float = maxf(200.0, size.y - 420.0)
	scroll.custom_minimum_size = Vector2(0, minf(items.get_combined_minimum_size().y, max_h))


func _item_row(item: Dictionary) -> Control:
	var ok: bool = bool(item["ok"])
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var mark: TextureRect = Icons.rect("check" if ok else "cross", 30, COL_OK if ok else COL_BAD)
	mark.custom_minimum_size = Vector2(36, 30)
	mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(mark)
	var col: VBoxContainer = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var text: String = str(item["text"])
	if bool(item.get("safety", false)):
		text = tr("Bezpečnost") + ": " + text
	col.add_child(JobUi.label(text, 22, Color.WHITE))
	var why: String = str(item.get("why", ""))
	if not ok and not why.is_empty():
		col.add_child(JobUi.label(why, 20, COL_MUTED))
	return row


func _button(text: String, on_press: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, BUTTON_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 26)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


