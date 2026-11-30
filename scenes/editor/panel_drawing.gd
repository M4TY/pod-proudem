class_name PanelDrawing
## Realistic look of the panel in the detail: the enclosure, the DIN rail, the devices
## (front face, lever, I/O marks, RCD test button) and the front cover with the label strip.
## Pure drawing on a given Control; geometry and clicks stay in the detail view.

const COL_BOX := Color(0.95, 0.95, 0.93)
const COL_BOX_EDGE := Color(0.55, 0.56, 0.58)
const COL_BACKPLATE := Color(0.78, 0.79, 0.8)
const COL_SHADOW := Color(0, 0, 0, 0.18)
const COL_RAIL := Color(0.72, 0.74, 0.77)
const COL_RAIL_LIGHT := Color(0.88, 0.89, 0.91)
const COL_RAIL_DARK := Color(0.45, 0.47, 0.5)
const COL_BODY := Color(0.97, 0.97, 0.96)
const COL_BODY_EDGE := Color(0.62, 0.63, 0.65)
const COL_FACE := Color(0.92, 0.92, 0.91)
const COL_INK := Color(0.12, 0.12, 0.14)
const COL_PRINT := Color(0.4, 0.41, 0.45)
const COL_SLOT := Color(0.16, 0.16, 0.18)
const COL_HANDLE := Color(0.2, 0.2, 0.22)
const COL_HANDLE_MAIN := Color(0.8, 0.12, 0.1)  # main switches usually have a red handle
const COL_HANDLE_RCD := Color(0.25, 0.4, 0.62)
const COL_TEST := Color(0.98, 0.8, 0.15)
const COL_ON := Color(0.12, 0.62, 0.25)
const COL_OFF := Color(0.85, 0.15, 0.12)
const COL_HOVER := Color(0.1, 0.45, 1.0)
const COL_COVER := Color(0.97, 0.97, 0.95)
const COL_COVER_EDGE := Color(0.6, 0.61, 0.63)
const COL_BLANK := Color(0.9, 0.9, 0.88)
const COL_STRIP := Color(1.0, 1.0, 1.0)
const COL_PLACEHOLDER := Color(0.62, 0.63, 0.66)
const LABEL_SIZE: int = 17
const LABEL_MIN_SIZE: int = 11
const STRIP_TEXT_SIZE: int = 16
const STRIP_TEXT_MIN: int = 10
const TEST_SIZE: float = 20.0


static func box(fill: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


static func text_w(font: Font, text: String, fs: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## Largest font size <= max_size (down to min_size) that fits `text` into `width`.
static func fit_size(font: Font, text: String, width: float, max_size: int, min_size: int) -> int:
	var fs: int = max_size
	while fs > min_size and text_w(font, text, fs) > width:
		fs -= 1
	return fs


static func centered_text(c: Control, font: Font, text: String, center: Vector2, fs: int, col: Color) -> void:
	c.draw_string(font, Vector2(center.x - text_w(font, text, fs) / 2.0, center.y + fs * 0.35), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## The plastic panel box with a grey back plate and four screws.
static func draw_enclosure(c: Control, r: Rect2) -> void:
	c.draw_style_box(box(COL_SHADOW, Color(0, 0, 0, 0), 0, 14), Rect2(r.position + Vector2(6, 8), r.size))
	c.draw_style_box(box(COL_BOX, COL_BOX_EDGE, 3, 14), r)
	var plate: Rect2 = r.grow(-14.0)
	c.draw_style_box(box(COL_BACKPLATE, Color(0.66, 0.67, 0.69), 2, 8), plate)
	for k: Vector2 in [plate.position, Vector2(plate.end.x, plate.position.y), Vector2(plate.position.x, plate.end.y), plate.end]:
		var s: Vector2 = k + (plate.get_center() - k).normalized() * 16.0
		_screw(c, s, 6.0)


## Metal top-hat rail: light top edge, dark lip lines, mounting slots.
static func draw_rail(c: Control, rail: Rect2) -> void:
	c.draw_rect(rail, COL_RAIL)
	c.draw_rect(Rect2(rail.position, Vector2(rail.size.x, 4.0)), COL_RAIL_LIGHT)
	c.draw_rect(Rect2(rail.position.x, rail.position.y + 5.0, rail.size.x, 3.0), COL_RAIL_DARK)
	c.draw_rect(Rect2(rail.position.x, rail.end.y - 8.0, rail.size.x, 3.0), COL_RAIL_DARK)
	c.draw_rect(Rect2(rail.position.x, rail.end.y - 3.0, rail.size.x, 3.0), COL_RAIL_LIGHT)
	var sx: float = rail.position.x + 18.0
	var cy: float = rail.get_center().y
	while sx < rail.end.x - 30.0:
		c.draw_style_box(box(COL_RAIL_DARK, Color(0, 0, 0, 0), 0, 4), Rect2(sx, cy - 5.0, 24.0, 10.0))
		sx += 60.0


## One DIN device. kind: main_switch / rcd / rcbo / breaker. `rating_print` is the small rating text
## ("40 A", "30 mA", ...). Returns nothing; the lever and test button rects come from the caller.
static func draw_module(c: Control, font: Font, r: Rect2, lever: Rect2, test: Rect2, kind: String,
		label: String, rating_print: String, closed: bool, lever_hot: bool, test_hot: bool, label_room: float = 16.0) -> void:
	c.draw_style_box(box(COL_BODY, COL_BODY_EDGE, 2, 5), r)
	# raised front face between the two terminal shoulders
	var face: Rect2 = Rect2(r.position.x + 5.0, r.position.y + 30.0, r.size.x - 10.0, r.size.y - 36.0)
	c.draw_style_box(box(COL_FACE, Color(0.8, 0.8, 0.79), 1, 4), face)
	var fs: int = fit_size(font, label, r.size.x - label_room, LABEL_SIZE, LABEL_MIN_SIZE)
	c.draw_string(font, Vector2(r.get_center().x - text_w(font, label, fs) / 2.0, r.position.y + 22.0), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COL_INK)
	# rating print left of the lever when the device is wide enough
	if not rating_print.is_empty() and r.size.x > 120.0:
		c.draw_string(font, Vector2(face.position.x + 6.0, lever.get_center().y + 4.0), rating_print,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_PRINT)
	if kind == "spd":  # no lever: a status window, green while the varistors are healthy
		var win: Rect2 = Rect2(lever.position.x - 6.0, lever.get_center().y - 14.0, lever.size.x + 12.0, 28.0)
		c.draw_style_box(box(Color(0.25, 0.75, 0.35), Color(0, 0, 0, 0.5), 2, 3), win)
		centered_text(c, font, "SPD", Vector2(r.get_center().x, lever.end.y + 14.0), 16, COL_PRINT)
		return
	# lever slot with I (on, top) and O (off, bottom) marks
	var slot: Rect2 = Rect2(lever.position + Vector2(6.0, 0.0), Vector2(lever.size.x - 12.0, lever.size.y))
	c.draw_style_box(box(COL_SLOT, Color(0, 0, 0, 0), 0, 4), slot)
	c.draw_string(font, Vector2(lever.end.x + 4.0, lever.position.y + 10.0), "I", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_PRINT)
	c.draw_string(font, Vector2(lever.end.x + 4.0, lever.end.y), "O", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_PRINT)
	var hh: float = 24.0
	var handle: Rect2 = Rect2(lever.position.x - 4.0, lever.position.y if closed else lever.end.y - hh, lever.size.x + 8.0, hh)
	if lever_hot:
		c.draw_style_box(box(Color(0, 0, 0, 0), COL_HOVER, 3, 6), handle.grow(4.0))
	var hcol: Color = COL_HANDLE_MAIN if kind == "main_switch" else (COL_HANDLE_RCD if kind == "rcd" or kind == "rcbo" else COL_HANDLE)
	c.draw_style_box(box(hcol, Color(0, 0, 0, 0.5), 2, 4), handle)
	c.draw_line(handle.position + Vector2(5.0, 6.0), Vector2(handle.end.x - 5.0, handle.position.y + 6.0), Color(1, 1, 1, 0.35), 2.0)
	# state flag under the lever: ZAP green / VYP red
	var st: String = TranslationServer.translate("ZAP") if closed else TranslationServer.translate("VYP")
	centered_text(c, font, st, Vector2(r.get_center().x, lever.end.y + 14.0), 16, COL_ON if closed else COL_OFF)
	if test.has_area():
		if test_hot:
			c.draw_style_box(box(Color(0, 0, 0, 0), COL_HOVER, 3, 5), test.grow(3.0))
		c.draw_style_box(box(COL_TEST, Color(0.45, 0.35, 0.0), 2, 3), test)
		centered_text(c, font, "T", test.get_center(), 14, COL_INK)


## The front cover: a plate over the whole box with a window for the device fronts,
## blanking plates over empty rail, and the label strip under the window.
## slots: [{rect: Rect2, text: String, placeholder: String, hot: bool}]
static func draw_cover(c: Control, font: Font, box_r: Rect2, window: Rect2, modules: Array[Rect2],
		strip: Rect2, slots: Array) -> void:
	var col: Color = COL_COVER
	c.draw_rect(window, Color(0.25, 0.26, 0.28))  # dark gap; the device fronts are drawn on top
	c.draw_rect(Rect2(box_r.position, Vector2(box_r.size.x, window.position.y - box_r.position.y)), col)
	c.draw_rect(Rect2(box_r.position.x, window.end.y, box_r.size.x, box_r.end.y - window.end.y), col)
	c.draw_rect(Rect2(box_r.position.x, window.position.y, window.position.x - box_r.position.x, window.size.y), col)
	c.draw_rect(Rect2(window.end.x, window.position.y, box_r.end.x - window.end.x, window.size.y), col)
	c.draw_style_box(box(Color(0, 0, 0, 0), COL_COVER_EDGE, 3, 14), box_r)
	c.draw_rect(window, Color(0, 0, 0, 0), false, 2.0)
	c.draw_rect(window.grow(1.0), COL_COVER_EDGE, false, 2.0)
	# blanking plates where the rail is empty
	var left: float = window.position.x
	var right: float = window.end.x
	if not modules.is_empty():
		left = modules[0].position.x
		right = modules[-1].end.x
	else:
		left = window.end.x
	if left > window.position.x + 1.0:
		_blank(c, Rect2(window.position.x, window.position.y, left - window.position.x, window.size.y))
	if right < window.end.x - 1.0 and not modules.is_empty():
		_blank(c, Rect2(right, window.position.y, window.end.x - right, window.size.y))
	# label strip
	c.draw_style_box(box(COL_STRIP, COL_COVER_EDGE, 1, 3), strip)
	for s: Dictionary in slots:
		var sr: Rect2 = s["rect"]
		c.draw_line(Vector2(sr.end.x, sr.position.y + 3.0), Vector2(sr.end.x, sr.end.y - 3.0), COL_COVER_EDGE, 1.0)
		if bool(s["hot"]):
			c.draw_style_box(box(Color(0.1, 0.45, 1.0, 0.12), COL_HOVER, 2, 3), sr.grow(-1.0))
		var t: String = str(s["text"])
		var tcol: Color = COL_INK
		if t.is_empty():
			t = str(s["placeholder"])
			tcol = COL_PLACEHOLDER
		if t.is_empty():
			continue
		var fs: int = fit_size(font, t, sr.size.x - 8.0, STRIP_TEXT_SIZE, STRIP_TEXT_MIN)
		var shown: String = t
		while shown.length() > 1 and text_w(font, shown, fs) > sr.size.x - 8.0:
			shown = shown.left(shown.length() - 2) + "…"
		centered_text(c, font, shown, sr.get_center(), fs, tcol)
	for k: Vector2 in [box_r.position + Vector2(18, 18), Vector2(box_r.end.x - 18, box_r.position.y + 18),
			Vector2(box_r.position.x + 18, box_r.end.y - 18), box_r.end - Vector2(18, 18)]:
		_screw(c, k, 7.0)


static func _blank(c: Control, r: Rect2) -> void:
	c.draw_rect(r, COL_BLANK)
	var x: float = r.position.x + 30.0
	while x < r.end.x - 4.0:  # module-wide grooves like snapped-off blanking strips
		c.draw_line(Vector2(x, r.position.y + 6.0), Vector2(x, r.end.y - 6.0), Color(0.8, 0.8, 0.78), 1.0)
		x += 30.0


static func _screw(c: Control, p: Vector2, rad: float) -> void:
	c.draw_circle(p, rad, Color(0.8, 0.8, 0.82))
	c.draw_circle(p, rad, Color(0.35, 0.36, 0.4), false, 1.5, true)
	c.draw_line(p + Vector2(-rad * 0.6, -rad * 0.6), p + Vector2(rad * 0.6, rad * 0.6), Color(0.35, 0.36, 0.4), 2.0)
