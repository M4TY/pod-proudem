extends HBoxContainer
## Top bar: new / open / save and undo / redo. Always visible (undo also works in the detail).

signal new_requested
signal open_requested
signal save_requested
signal menu_requested
signal mute_requested
signal view3d_requested

const BUTTON_HEIGHT: int = 48
const ICON_SIZE: int = 22

var ctl: EditorController
var _hardcore_label: Label
var _undo_button: Button
var _redo_button: Button
var _plan_button: Button
var _mute_button: Button
var _view3d_button: Button
var view_3d: bool = false  # set by the editor; the 3D button looks pressed while the 3D view is shown


func setup(ctl_: EditorController) -> void:
	ctl = ctl_
	add_theme_constant_override("separation", 4)
	_action(tr("Menu"), func() -> void: menu_requested.emit(), "menu")
	var gap0: Control = Control.new()
	gap0.custom_minimum_size = Vector2(16, 0)
	add_child(gap0)
	_action(tr("Nová"), func() -> void: new_requested.emit())
	_action(tr("Otevřít…"), func() -> void: open_requested.emit())
	_action(tr("Uložit…"), func() -> void: save_requested.emit())
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(16, 0)
	add_child(gap)
	_undo_button = _action(tr("Zpět"), func() -> void: ctl.undo(), "undo")
	_redo_button = _action(tr("Znovu"), func() -> void: ctl.redo(), "redo")
	var gap2: Control = Control.new()
	gap2.custom_minimum_size = Vector2(16, 0)
	add_child(gap2)
	_plan_button = _action(tr("Půdorys"), func() -> void: ctl.set_plan_mode(not ctl.plan_mode), "pencil")
	_plan_button.toggle_mode = true
	var on_style: StyleBoxFlat = StyleBoxFlat.new()
	on_style.bg_color = Color(0.13, 0.42, 0.85)
	on_style.set_corner_radius_all(4)
	for st: String in ["pressed", "hover_pressed"]:
		_plan_button.add_theme_stylebox_override(st, on_style)
	_view3d_button = _action(tr("3D"), func() -> void: view3d_requested.emit(), "cube")
	_view3d_button.toggle_mode = true
	_view3d_button.tooltip_text = tr("Pohled na dům ve 3D (Tab)")
	for st: String in ["pressed", "hover_pressed"]:
		_view3d_button.add_theme_stylebox_override(st, on_style)
	var gap3: Control = Control.new()
	gap3.custom_minimum_size = Vector2(16, 0)
	add_child(gap3)
	_mute_button = _action("", func() -> void: mute_requested.emit(), "volume")
	_mute_button.custom_minimum_size = Vector2(64, BUTTON_HEIGHT)
	_hardcore_label = Label.new()
	_hardcore_label.text = "  " + tr("HARDCORE") + "  "
	_hardcore_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.35))
	_hardcore_label.add_theme_font_size_override("font_size", 20)
	_hardcore_label.tooltip_text = tr("Hardcore: nic neukazuje napětí, rána proudem zabije. Vypíná se v hlavním menu.")
	_hardcore_label.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_hardcore_label)
	_undo_button.tooltip_text = tr("⌘Z")
	_redo_button.tooltip_text = tr("⌘⇧Z")


func _action(text: String, on_press: Callable, icon: String = "") -> Button:
	var b: Button = Button.new()
	b.text = " " + text + " " if not text.is_empty() else ""  # a little room around the text
	if not icon.is_empty():
		Icons.set_button(b, icon, ICON_SIZE)
	b.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)  # as wide as the text: the bar must fit a laptop screen
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	add_child(b)
	return b


func refresh(muted: bool = false) -> void:
	Icons.set_button(_mute_button, "volume_off" if muted else "volume", ICON_SIZE)
	_mute_button.tooltip_text = tr("Zapnout zvuk") if muted else tr("Vypnout zvuk")
	_undo_button.disabled = not ctl.can_undo()
	_redo_button.disabled = not ctl.can_redo()
	_plan_button.set_pressed_no_signal(ctl.plan_mode)
	_view3d_button.set_pressed_no_signal(view_3d)
	_hardcore_label.visible = ctl.hardcore
	_plan_button.disabled = not ctl.job_id.is_empty()
	_plan_button.tooltip_text = tr("V zakázce se půdorys nemění.") if _plan_button.disabled else ""
