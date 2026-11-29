extends PanelContainer
## Bottom bar: simulation speed and time, the last three events (coloured) and the editor message.

const BUTTON_HEIGHT: int = 48
const EVENTS_SHOWN: int = 3
const BAR_HEIGHT: int = 156
const NEWEST_EVENT_HEIGHT: int = 60
const COL_ACTIVE := Color(0.13, 0.42, 0.85)
const COL_TRIP := Color(1.0, 0.62, 0.2)
const COL_DANGER := Color(1.0, 0.36, 0.32)
const COL_INFO := Color(1.0, 0.9, 0.4)
const COL_MESSAGE := Color(0.55, 0.82, 1.0)
const COL_MUTED := Color(0.68, 0.7, 0.74)

var ctl: EditorController
var _time: Label
var _meter: Label
var _message: Label
var _events: Array[Label] = []
var _speed_buttons: Array[Button] = []  # pause, 1x, 10x, 100x
var _speeds: Array[float] = [0.0, 1.0, 10.0, 100.0]
var _shown_last: SimEvent = null
var _events_drawn: bool = false


func setup(ctl_: EditorController) -> void:
	ctl = ctl_
	custom_minimum_size = Vector2(0, BAR_HEIGHT)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	add_child(row)

	var left: VBoxContainer = VBoxContainer.new()
	row.add_child(left)
	var buttons: HBoxContainer = HBoxContainer.new()
	left.add_child(buttons)
	var active: StyleBoxFlat = StyleBoxFlat.new()
	active.bg_color = COL_ACTIVE
	active.set_corner_radius_all(4)
	active.content_margin_left = 12
	active.content_margin_right = 12
	for i: int in _speeds.size():
		var b: Button = Button.new()
		b.text = tr("Pauza") if i == 0 else "%d×" % int(_speeds[i])
		b.custom_minimum_size = Vector2(64, BUTTON_HEIGHT)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("disabled", active)
		b.add_theme_color_override("font_disabled_color", Color.WHITE)
		var idx: int = i
		b.pressed.connect(func() -> void: _set_speed(idx))
		buttons.add_child(b)
		_speed_buttons.append(b)
	_time = Label.new()
	_time.add_theme_font_size_override("font_size", 28)
	left.add_child(_time)
	_meter = Label.new()
	_meter.add_theme_font_size_override("font_size", 22)
	left.add_child(_meter)
	var keys: Label = Label.new()
	keys.text = tr("Mezerník = pauza")
	keys.add_theme_font_size_override("font_size", 16)
	keys.add_theme_color_override("font_color", COL_MUTED)
	left.add_child(keys)

	row.add_child(VSeparator.new())

	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 2)
	row.add_child(right)
	_message = Label.new()
	_message.add_theme_color_override("font_color", COL_MESSAGE)
	_message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_message.clip_text = true
	right.add_child(_message)
	for i: int in EVENTS_SHOWN:
		var l: Label = Label.new()
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		if i == 0:
			# newest event: allowed two lines so the explanation is readable
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.max_lines_visible = 2
			l.custom_minimum_size = Vector2(0, NEWEST_EVENT_HEIGHT)
		else:
			l.clip_text = true
		right.add_child(l)
		_events.append(l)


func _set_speed(idx: int) -> void:
	if idx == 0:
		ctl.paused = not ctl.paused
	else:
		ctl.speed = _speeds[idx]
		ctl.paused = false


func refresh() -> void:
	for i: int in _speed_buttons.size():
		var active: bool = ctl.paused if i == 0 else (not ctl.paused and is_equal_approx(ctl.speed, _speeds[i]))
		_speed_buttons[i].disabled = active and i != 0
		if i == 0:
			_set_color(_speed_buttons[i], "font_color", COL_INFO if ctl.paused else Color.WHITE)
			_speed_buttons[i].text = tr("Spustit") if ctl.paused else tr("Pauza")
	_time.text = tr("Čas %s") % EventText.format_time(ctl.sim.time) + ("  " + tr("(pauza)") if ctl.paused else "")
	_meter.text = ctl.meter_text()
	# while the detail is open it shows the message itself
	_message.text = ctl.message
	_message.visible = not ctl.message.is_empty() and ctl.detail_device.is_empty()
	var last: SimEvent = null if ctl.events.is_empty() else ctl.events.back()
	if _events_drawn and last == _shown_last:
		return
	_events_drawn = true
	_shown_last = last
	var n: int = ctl.events.size()
	for i: int in EVENTS_SHOWN:
		var l: Label = _events[i]
		var idx: int = n - 1 - i  # newest first
		if idx < 0:
			l.text = tr("Zatím žádné události.") if i == 0 else ""
			l.add_theme_color_override("font_color", COL_MUTED)
			l.tooltip_text = ""
			continue
		var e: SimEvent = ctl.events[idx]
		var siblings: Array[SimEvent] = []
		for s: SimEvent in ctl.events:
			if is_equal_approx(s.time, e.time):
				siblings.append(s)
		var text: String = "[%s] %s" % [EventText.format_time(e.time), EventText.describe(e, ctl.inst, siblings)]
		l.text = text
		l.tooltip_text = text
		l.add_theme_color_override("font_color", _color(e))


func _color(e: SimEvent) -> Color:
	match EventText.level(e):
		EventText.Level.TRIP:
			return COL_TRIP
		EventText.Level.DANGER:
			return COL_DANGER
	return COL_INFO


## Sets a theme colour override only when it differs (avoids a theme update every frame).
static func _set_color(c: Control, prop: StringName, col: Color) -> void:
	if not c.has_theme_color_override(prop) or c.get_theme_color(prop) != col:
		c.add_theme_color_override(prop, col)
