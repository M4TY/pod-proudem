extends PanelContainer
## Active job at the top of the right column: brief, requirements, budget vs price, buttons.

signal check_requested
signal submit_requested

const COL_MUTED: Color = Color(0.68, 0.7, 0.74)
const COL_OK: Color = Color(0.45, 0.9, 0.5)
const COL_OVER: Color = Color(1.0, 0.6, 0.35)
const ACCENT: Color = Color(1.0, 0.78, 0.15)
const BUTTON_H: int = 52

var ctl: EditorController
var _shown_job: String = "?"
var _price: Label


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
		_rebuild()
	var budget: float = float(JobCatalog.job(ctl.job_id)["budget"])
	var cost: float = ctl.inst.total_price()
	_price.text = tr("Rozpočet: %s Kč\nCena teď: %s Kč") % [_money(budget), _money(cost)]
	_price.add_theme_color_override("font_color", COL_OK if cost <= budget else COL_OVER)


func _rebuild() -> void:
	for ch: Node in get_children():
		ch.queue_free()
	var job: Dictionary = JobCatalog.job(ctl.job_id)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	box.add_child(_label("🧰 " + str(job["title"]), 28, ACCENT))
	box.add_child(_label(str(job["customer"]), 20, COL_MUTED))
	box.add_child(_label(str(job["brief"]), 20, Color.WHITE))
	box.add_child(_label(tr("Co má být hotovo:"), 20, COL_MUTED))
	for req: Dictionary in job["requirements"]:
		box.add_child(_label("•  " + JobCatalog.requirement_text(req), 20, Color.WHITE))
	_price = _label("", 22, COL_OK)
	box.add_child(_price)
	box.add_child(_button(tr("Zkontrolovat"), func() -> void: check_requested.emit()))
	box.add_child(_button(tr("Předat zakázku"), func() -> void: submit_requested.emit()))


func _button(text: String, on_press: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, BUTTON_H)
	b.add_theme_font_size_override("font_size", 24)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func _label(text: String, size_: int, color: Color) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(300, 0)
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", color)
	return l


func _money(v: float) -> String:
	var s: String = str(int(roundf(v)))
	var out: String = ""
	for i: int in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += " "
		out += s[i]
	return out
