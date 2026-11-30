extends Control
## "Meter display": a dark green LCD panel like a real multimeter. Mode name on top, the probed
## points, the big value (48 px), extra lines (clamp per-core breakdown) and the note below.
## The tester shows a neon lamp that glows orange on a phase. Draws only what show() is given.

const WIDTH: float = 340.0
const PAD: float = 14.0
const VALUE_SIZE: int = 42
const VALUE_MIN_SIZE: int = 26
const VALUE_WRAP_SIZE: int = 22  # a long hint in the value line wraps in this size
const MODE_SIZE: int = 20
const PROBE_SIZE: int = 17
const LINE_SIZE: int = 20
const NOTE_SIZE: int = 18
const LCD_INSET: float = 8.0
const VERDICT_SIZE: int = 18

const COL_CASE := Color(0.2, 0.21, 0.2)
const COL_CASE_EDGE := Color(0.05, 0.05, 0.05)
const COL_LCD := Color(0.13, 0.2, 0.15)
const COL_DIGITS := Color(0.62, 1.0, 0.66)
const COL_DIGITS_DIM := Color(0.62, 1.0, 0.66, 0.35)
const COL_PASS := Color(0.45, 1.0, 0.5)
const COL_FAIL := Color(1.0, 0.38, 0.32)
const COL_WARN := Color(1.0, 0.55, 0.3)
const COL_TEXT := Color(0.86, 0.9, 0.86)
const COL_MUTED := Color(0.62, 0.68, 0.63)
const COL_RED := Color(0.92, 0.15, 0.12)
const COL_BLACK := Color(0.05, 0.05, 0.05)
const COL_NEON_OFF := Color(0.45, 0.42, 0.38)
const COL_NEON_ON := Color(1.0, 0.55, 0.1)
const COL_LED_OFF := Color(0.3, 0.32, 0.3)
const COL_LED_ON := Color(1.0, 0.82, 0.15)
const COL_LED_HIGH := Color(1.0, 0.3, 0.2)  # 230 V and 400 V: dangerous
const LED_ROW_H: float = 58.0

enum Neon { NONE, OFF, ON }

var _mode: String = ""
var _probes: Array[Array] = []  # [colour, text]
var _value: String = ""
var _value_ok: bool = true
var _caption: String = ""
var _lines: Array[String] = []
var _note: String = ""
var _neon: int = Neon.NONE
var _verdict: String = ""  # revision verdict under the value, green when _verdict_pass
var _verdict_pass: bool = false
var _layout_h: float = 0.0
var _leds: int = -1  # two-pole tester: lit LEDs of Instruments.DUO_STEPS, -1 = no LED ladder


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## mode: instrument name; probes: [[Color, label], ...]; value: big text ("" = dashes);
## caption: small line just above the value; lines: extra lines under the value; neon: Neon.*.
func show_reading(mode: String, probes: Array[Array], value: String, ok: bool, caption: String,
		lines: Array[String], note: String, neon: int, verdict: String = "", verdict_pass: bool = false,
		leds: int = -1) -> void:
	if leds == _leds and verdict == _verdict and verdict_pass == _verdict_pass and mode == _mode and probes == _probes and value == _value and ok == _value_ok and caption == _caption \
			and lines == _lines and note == _note and neon == _neon:
		return
	_mode = mode
	_probes = probes
	_value = value
	_value_ok = ok
	_caption = caption
	_lines = lines
	_note = note
	_neon = neon
	_verdict = verdict
	_verdict_pass = verdict_pass
	_leds = leds
	_relayout()
	queue_redraw()


func _font() -> Font:
	return get_theme_default_font()


func _inner_w() -> float:
	return WIDTH - 2.0 * (PAD + LCD_INSET)


func _wrap(text: String, fs: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var line: String = ""
	for word: String in text.split(" "):
		var cand: String = word if line.is_empty() else line + " " + word
		if not line.is_empty() and _font().get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > _inner_w():
			out.append(line)
			line = word
		else:
			line = cand
	if not line.is_empty():
		out.append(line)
	return out


func _value_size() -> int:
	var fs: int = VALUE_SIZE
	var avail: float = _inner_w() - (44.0 if _neon != Neon.NONE else 0.0)
	while fs > VALUE_MIN_SIZE and _font().get_string_size(_shown_value(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > avail:
		fs -= 2
	return fs


## The value: one big line, or (a hint too long even at VALUE_MIN_SIZE) wrapped lines in a smaller
## size. {"fs": int, "lines": PackedStringArray}
func _value_layout() -> Dictionary:
	var fs: int = _value_size()
	var avail: float = _inner_w() - (44.0 if _neon != Neon.NONE else 0.0)
	if _font().get_string_size(_shown_value(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= avail:
		return {"fs": fs, "lines": PackedStringArray([_shown_value()])}
	return {"fs": VALUE_WRAP_SIZE, "lines": _wrap(_shown_value(), VALUE_WRAP_SIZE)}


func _value_height() -> float:
	var vl: Dictionary = _value_layout()
	return (vl["lines"] as PackedStringArray).size() * (int(vl["fs"]) + 6.0) + 10.0


func _shown_value() -> String:
	return _value if not _value.is_empty() else "- - -"


func _relayout() -> void:
	var h: float = PAD + MODE_SIZE + 10.0  # case top + mode name
	h += LCD_INSET  # LCD top
	for p: Array in _probes:
		h += _wrap(str(p[1]), PROBE_SIZE).size() * (PROBE_SIZE + 4.0)
	if not _caption.is_empty():
		h += LINE_SIZE + 6.0
	h += _value_height()
	h += _lines.size() * (LINE_SIZE + 6.0)
	h += _verdict_height()
	h += _led_height()
	h += LCD_INSET
	if not _note.is_empty():
		h += 8.0 + _wrap(_note, NOTE_SIZE).size() * (NOTE_SIZE + 4.0)
	h += PAD
	_layout_h = h
	custom_minimum_size = Vector2(WIDTH, h)
	size = custom_minimum_size


func _draw() -> void:
	if _mode.is_empty():
		return
	var font: Font = _font()
	var rect: Rect2 = Rect2(Vector2.ZERO, Vector2(WIDTH, _layout_h))
	draw_style_box(_box(COL_CASE, COL_CASE_EDGE, 3, 12), rect)
	var y: float = PAD + MODE_SIZE
	draw_string(font, Vector2(PAD, y), _mode, HORIZONTAL_ALIGNMENT_LEFT, -1, MODE_SIZE, COL_TEXT)
	y += 10.0
	var lcd_top: float = y
	var lcd_h: float = _lcd_height()
	draw_style_box(_box(COL_LCD, Color(0, 0, 0, 0.6), 2, 6), Rect2(PAD, lcd_top, WIDTH - 2.0 * PAD, lcd_h))
	var x: float = PAD + LCD_INSET
	y += LCD_INSET
	for p: Array in _probes:
		var col: Color = p[0]
		var first: bool = true
		for line: String in _wrap(str(p[1]), PROBE_SIZE):
			y += PROBE_SIZE + 4.0
			if first:
				draw_circle(Vector2(x + 7.0, y - PROBE_SIZE * 0.32), 7.0, col)
				draw_circle(Vector2(x + 7.0, y - PROBE_SIZE * 0.32), 7.0, Color(1, 1, 1, 0.8), false, 1.5, true)
				first = false
			draw_string(font, Vector2(x + 20.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, _inner_w() - 20.0, PROBE_SIZE, COL_DIGITS)
	if not _caption.is_empty():
		y += LINE_SIZE + 6.0
		draw_string(font, Vector2(x, y), _caption, HORIZONTAL_ALIGNMENT_LEFT, -1, LINE_SIZE, COL_DIGITS)
	var vl: Dictionary = _value_layout()
	var vfs: int = vl["fs"]
	var vcol: Color = COL_WARN if not _value_ok else (COL_DIGITS if not _value.is_empty() else COL_DIGITS_DIM)
	for vline: String in vl["lines"]:  # right-aligned like digits on a real display
		y += vfs + 6.0
		var vw: float = font.get_string_size(vline, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs).x
		draw_string(font, Vector2(WIDTH - PAD - LCD_INSET - vw, y), vline, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs, vcol)
	y += 2.0
	if _neon != Neon.NONE:
		_draw_neon(Vector2(x + 16.0, y - vfs * 0.35), _neon == Neon.ON)
	y += 8.0
	for line: String in _lines:
		y += LINE_SIZE + 6.0
		draw_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, LINE_SIZE, COL_DIGITS)
	if not _verdict.is_empty():
		y += 6.0
		for line: String in _wrap(_verdict, VERDICT_SIZE):
			y += VERDICT_SIZE + 4.0
			draw_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, VERDICT_SIZE, COL_PASS if _verdict_pass else COL_FAIL)
	if _leds >= 0:
		_draw_leds(y + 10.0)
	y = lcd_top + lcd_h
	if not _note.is_empty():
		y += 8.0
		for line: String in _wrap(_note, NOTE_SIZE):
			y += NOTE_SIZE + 4.0
			draw_string(font, Vector2(PAD, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_SIZE, COL_MUTED)


func _lcd_height() -> float:
	var h: float = 2.0 * LCD_INSET
	for p: Array in _probes:
		h += _wrap(str(p[1]), PROBE_SIZE).size() * (PROBE_SIZE + 4.0)
	if not _caption.is_empty():
		h += LINE_SIZE + 6.0
	h += _value_height()
	h += _lines.size() * (LINE_SIZE + 6.0)
	h += _verdict_height()
	h += _led_height()
	return h


func _verdict_height() -> float:
	return 0.0 if _verdict.is_empty() else _wrap(_verdict, VERDICT_SIZE).size() * (VERDICT_SIZE + 4.0) + 6.0


func _led_height() -> float:
	return LED_ROW_H if _leds >= 0 else 0.0


## The LED ladder of a two-pole tester: one round LED per voltage step, its value under it.
func _draw_leds(top: float) -> void:
	var steps: Array[float] = Instruments.DUO_STEPS
	var x0: float = PAD + LCD_INSET
	var gap: float = _inner_w() / steps.size()
	for i: int in steps.size():
		var c: Vector2 = Vector2(x0 + gap * (i + 0.5), top + 12.0)
		var on: bool = i < _leds
		var col: Color = (COL_LED_HIGH if steps[i] >= 230.0 else COL_LED_ON) if on else COL_LED_OFF
		if on:
			draw_circle(c, 17.0, Color(col, 0.25))
		draw_circle(c, 11.0, col)
		draw_circle(c, 11.0, Color(0, 0, 0, 0.6), false, 1.5, true)
		var t: String = "%d" % int(steps[i])
		var tw: float = _font().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(_font(), Vector2(c.x - tw / 2.0, top + 44.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			COL_DIGITS if on else COL_DIGITS_DIM)


## Glass neon lamp of a voltage tester: two electrodes, glowing orange when lit.
func _draw_neon(c: Vector2, lit: bool) -> void:
	var body: Rect2 = Rect2(c - Vector2(11.0, 18.0), Vector2(22.0, 36.0))
	if lit:
		draw_circle(c, 26.0, Color(COL_NEON_ON, 0.18))
		draw_circle(c, 18.0, Color(COL_NEON_ON, 0.3))
	draw_style_box(_box(Color(1, 1, 1, 0.12) if not lit else Color(COL_NEON_ON, 0.55), Color(0.85, 0.9, 0.85, 0.8), 2, 10), body)
	var ec: Color = COL_NEON_ON.lightened(0.4) if lit else COL_NEON_OFF
	draw_line(c + Vector2(-4.0, -12.0), c + Vector2(-4.0, 10.0), ec, 3.0)
	draw_line(c + Vector2(4.0, -10.0), c + Vector2(4.0, 12.0), ec, 3.0)


func _box(fill: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb
