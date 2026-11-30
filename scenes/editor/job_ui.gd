extends RefCounted
## Shared helpers of the job screens (list, panel, result dialog).

const ACCENT: Color = Color(1.0, 0.78, 0.15)
const COL_MUTED: Color = Color(0.68, 0.7, 0.74)
const COL_OK: Color = Color(0.45, 0.9, 0.5)


## "Obtížnost:" followed by three star icons, filled of them solid.
static func stars_line(text: String, filled: int, size_: int, color: Color) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l: Label = label(text, size_, color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF  # in a row a wrapping label shrinks to one letter wide
	h.add_child(l)
	h.add_child(Icons.stars(filled, size_, color))
	return h


static func money(v: float) -> String:
	var s: String = str(int(roundf(v)))
	var out: String = ""
	for i: int in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += " "
		out += s[i]
	return out


static func label(text: String, size_: int, color: Color, min_w: float = 0.0) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(min_w, 0)
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", color)
	return l
