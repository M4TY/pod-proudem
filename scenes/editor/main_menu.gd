extends Control
## Main menu: full-window title screen over the editor. Shown at start and from "Menu".
## Pure UI: it only emits what the player picked; the editor screen acts on it.

signal continue_requested
signal new_requested
signal jobs_requested
signal open_requested
signal quit_requested
signal hardcore_toggled(on: bool)

var _hardcore_button: Button
var _hardcore: bool = false

const BUTTON_SIZE: Vector2 = Vector2(560, 84)
const BUTTON_FONT_SIZE: int = 32
const ICON_SIZE: int = 32
const TITLE_FONT_SIZE: int = 96
const SUBTITLE_FONT_SIZE: int = 30
const NOTE_FONT_SIZE: int = 22
const BG_COLOR: Color = Color(0.08, 0.09, 0.11)
const ACCENT: Color = Color(1.0, 0.78, 0.15)  # warning-sign yellow
const GRID_COLOR: Color = Color(1, 1, 1, 0.035)
const GRID_STEP: float = 48.0

var _continue_button: Button
var _note: Label


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # nothing behind the menu reacts
	var centre: CenterContainer = CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)  # six buttons + note must clear the hazard stripe
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	centre.add_child(box)

	var title: Label = Label.new()
	title.text = "Pod proudem"
	title.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	title.add_theme_color_override("font_color", ACCENT)
	var title_row: HBoxContainer = Icons.row("bolt", TITLE_FONT_SIZE, ACCENT, title, 12)
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(title_row)
	var subtitle: Label = Label.new()
	subtitle.text = tr("Simulátor domácí elektroinstalace")
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", SUBTITLE_FONT_SIZE)
	subtitle.add_theme_color_override("font_color", Color(0.8, 0.82, 0.86))
	box.add_child(subtitle)
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(0, 28)
	box.add_child(gap)

	_continue_button = _button(box, tr("Pokračovat"), continue_requested, true, "play")
	_button(box, tr("Nová stavba"), new_requested, false, "plus")
	_button(box, tr("Zakázky"), jobs_requested, false, "toolbox")
	_button(box, tr("Otevřít…"), open_requested, false, "folder")
	_hardcore_button = Button.new()
	_hardcore_button.custom_minimum_size = BUTTON_SIZE
	_hardcore_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hardcore_button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	_hardcore_button.focus_mode = Control.FOCUS_NONE
	_hardcore_button.tooltip_text = tr("Hardcore: nikde neuvidíš, co je pod napětím — jen přístroji. Každá rána proudem zabije.")
	_hardcore_button.pressed.connect(func() -> void:
		set_hardcore(not _hardcore)
		hardcore_toggled.emit(_hardcore))
	box.add_child(_hardcore_button)
	set_hardcore(false)
	_button(box, tr("Konec"), quit_requested, false, "power")

	_note = Label.new()
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_font_size_override("font_size", NOTE_FONT_SIZE)
	_note.add_theme_color_override("font_color", Color(0.6, 0.63, 0.68))
	box.add_child(_note)


## can_continue: there is a build to go back to. note: one grey line under the buttons.
func open(can_continue: bool, note: String) -> void:
	_continue_button.visible = can_continue
	_note.text = note
	visible = true


## Shows the hardcore switch state (red while on).
func set_hardcore(on: bool) -> void:
	_hardcore = on
	_hardcore_button.text = tr("Hardcore: ZAPNUTO") if on else tr("Hardcore: vypnuto")
	Icons.set_button(_hardcore_button, "bolt", ICON_SIZE)
	var col: Color = Color(1.0, 0.4, 0.35) if on else Color(0.75, 0.77, 0.8)
	for fc: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_hardcore_button.add_theme_color_override(fc, col)


func set_note(note: String) -> void:
	_note.text = note


func can_continue() -> bool:
	return _continue_button.visible


func _button(box: VBoxContainer, text: String, sig: Signal, primary: bool = false, icon: String = "") -> Button:
	var b: Button = Button.new()
	b.text = text
	if not icon.is_empty():
		Icons.set_button(b, icon, ICON_SIZE)
	b.custom_minimum_size = BUTTON_SIZE
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	b.focus_mode = Control.FOCUS_NONE
	if primary:
		var st: StyleBoxFlat = StyleBoxFlat.new()
		st.bg_color = Color(0.13, 0.42, 0.85)
		st.set_corner_radius_all(6)
		var hover: StyleBoxFlat = st.duplicate()
		hover.bg_color = Color(0.2, 0.5, 0.95)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", st)
	b.pressed.connect(func() -> void: sig.emit())
	box.add_child(b)
	return b


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR)
	var x: float = 0.0
	while x < size.x:
		draw_line(Vector2(x, 0), Vector2(x, size.y), GRID_COLOR)
		x += GRID_STEP
	var y: float = 0.0
	while y < size.y:
		draw_line(Vector2(0, y), Vector2(size.x, y), GRID_COLOR)
		y += GRID_STEP
	# a yellow-black hazard stripe along the bottom edge
	var stripe_h: float = 18.0
	var top: float = size.y - stripe_h
	draw_rect(Rect2(0, top, size.x, stripe_h), Color(0.1, 0.1, 0.1))
	var sx: float = -stripe_h
	while sx < size.x:
		draw_colored_polygon(PackedVector2Array([
			Vector2(sx, size.y), Vector2(sx + stripe_h, top),
			Vector2(sx + stripe_h * 2.0, top), Vector2(sx + stripe_h, size.y)]), ACCENT)
		sx += stripe_h * 2.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
