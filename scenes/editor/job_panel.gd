extends PanelContainer
## Active job at the top of the right column: brief, requirements, budget vs price, buttons.

signal check_requested
signal submit_requested

const JobUi := preload("res://scenes/editor/job_ui.gd")
const MAX_SCROLL_FRACTION: float = 0.42  # of the window height
const COL_MUTED: Color = Color(0.68, 0.7, 0.74)
const COL_OK: Color = Color(0.45, 0.9, 0.5)
const COL_OVER: Color = Color(1.0, 0.6, 0.35)
const ACCENT: Color = Color(1.0, 0.78, 0.15)
const BUTTON_H: int = 52

var ctl: EditorController
var _shown_job: String = "?"
var _price: Label
var _price_key: String = ""
var _scroll: ScrollContainer
var _inner: VBoxContainer
var _check_button: Button
var _submit_button: Button
var _busy_label: Control


func setup(ctl_: EditorController) -> void:
	ctl = ctl_
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.17, 0.16, 0.1)
	st.border_color = ACCENT
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(12)
	add_theme_stylebox_override("panel", st)
	visible = false


func refresh() -> void:
	visible = not ctl.job_id.is_empty()
	if not visible:
		_shown_job = "?"
		return
	if ctl.job_id != _shown_job:
		_shown_job = ctl.job_id
		_price_key = ""
		_rebuild()
	var budget: float = float(JobCatalog.job(ctl.job_id)["budget"])
	var cost: float = ctl.inst.total_price()
	var key: String = "%d:%d" % [int(roundf(budget)), int(roundf(cost))]
	if key != _price_key:
		_price_key = key
		_price.text = tr("Rozpočet: %s Kč\nCena teď: %s Kč") % [JobUi.money(budget), JobUi.money(cost)]
		_price.add_theme_color_override("font_color", COL_OK if cost <= budget else COL_OVER)
	# the brief + bullets scroll when taller than a share of the window
	var want: float = minf(_inner.get_combined_minimum_size().y, get_viewport_rect().size.y * MAX_SCROLL_FRACTION)
	if not is_equal_approx(_scroll.custom_minimum_size.y, want):
		_scroll.custom_minimum_size = Vector2(0, want)


func _rebuild() -> void:
	for ch: Node in get_children():
		ch.queue_free()
	var job: Dictionary = JobCatalog.job(ctl.job_id)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	box.add_child(Icons.row("toolbox", 28, ACCENT, JobUi.label(str(job["title"]), 28, ACCENT, 260)))
	_price = JobUi.label("", 22, COL_OK, 300)
	box.add_child(_price)
	_check_button = _button(tr("Zkontrolovat"), func() -> void: check_requested.emit())
	box.add_child(_check_button)
	_submit_button = _button(tr("Předat zakázku"), func() -> void: submit_requested.emit())
	box.add_child(_submit_button)
	_busy_label = Icons.row("hourglass", 24, ACCENT, JobUi.label(tr("Kontroluji…"), 24, ACCENT, 260))
	_busy_label.visible = false
	box.add_child(_busy_label)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_inner = VBoxContainer.new()
	_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inner.add_theme_constant_override("separation", 6)
	_scroll.add_child(_inner)
	_inner.add_child(JobUi.label(str(job["customer"]), 20, COL_MUTED, 300))
	_inner.add_child(JobUi.label(str(job["brief"]), 20, Color.WHITE, 300))
	_inner.add_child(JobUi.label(tr("Co má být hotovo:"), 20, COL_MUTED, 300))
	for req: Dictionary in job["requirements"]:
		_inner.add_child(JobUi.label("•  " + JobCatalog.requirement_text(req), 20, Color.WHITE, 300))


## While a check runs: both buttons disabled and „Kontroluji…“ shown.
func set_busy(busy: bool) -> void:
	if _check_button == null:
		return
	_check_button.disabled = busy
	_submit_button.disabled = busy
	_busy_label.visible = busy


func _button(text: String, on_press: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, BUTTON_H)
	b.add_theme_font_size_override("font_size", 24)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b
