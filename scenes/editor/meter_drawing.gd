class_name MeterDrawing
## Draws the house electricity meter in the panel detail: a grey case with an LCD counter in kWh,
## the present power and a red impulse LED that flashes IMPULSES_PER_KWH times per kWh,
## like a real electronic meter (the faster it blinks, the more the house draws).

const IMPULSES_PER_KWH: float = 1000.0
const LED_ON_MS: int = 120
const WIDTH: float = 200.0  # widest the drawing gets
const COL_CASE := Color(0.93, 0.93, 0.9)
const COL_CASE_EDGE := Color(0.3, 0.31, 0.34)
const COL_LCD := Color(0.62, 0.72, 0.58)
const COL_LCD_INK := Color(0.08, 0.12, 0.08)
const COL_INK := Color(0.12, 0.12, 0.14)
const COL_MUTED := Color(0.35, 0.36, 0.4)
const COL_LED_ON := Color(1.0, 0.1, 0.05)
const COL_LED_OFF := Color(0.35, 0.12, 0.1)


## Total impulses for a kWh reading; the detail flashes the LED when this number grows.
static func impulses(kwh: float) -> int:
	return floori(kwh * IMPULSES_PER_KWH)


## "00012,345" — whole kWh padded to five digits, three decimals, Czech comma.
static func counter_text(kwh: float) -> String:
	return ("%09.3f" % clampf(kwh, 0.0, 99999.999)).replace(".", ",")


static func draw(c: Control, r: Rect2, font: Font, kwh: float, power_w: float, cost_kc: float, led_on: bool) -> void:
	var case_style: StyleBoxFlat = StyleBoxFlat.new()
	case_style.bg_color = COL_CASE
	case_style.border_color = COL_CASE_EDGE
	case_style.set_border_width_all(2)
	case_style.set_corner_radius_all(8)
	case_style.anti_aliasing = true
	c.draw_style_box(case_style, r)
	var x: float = r.position.x + 10.0
	var w: float = r.size.x - 20.0
	var y: float = r.position.y + 24.0
	var title: String = TranslationServer.translate("ELEKTROMĚR")
	c.draw_string(font, Vector2(x, y), title, HORIZONTAL_ALIGNMENT_CENTER, w,
		PanelDrawing.fit_size(font, title, w, 16, 10), COL_INK)
	# LCD counter
	var lcd: Rect2 = Rect2(x, y + 10.0, w, 44.0)
	var lcd_style: StyleBoxFlat = StyleBoxFlat.new()
	lcd_style.bg_color = COL_LCD
	lcd_style.border_color = Color(0.2, 0.22, 0.2)
	lcd_style.set_border_width_all(2)
	lcd_style.set_corner_radius_all(3)
	c.draw_style_box(lcd_style, lcd)
	var digits: String = counter_text(kwh)
	var size: int = 26
	while size > 12 and font.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > w - 12.0:
		size -= 1
	c.draw_string(font, Vector2(lcd.position.x, lcd.get_center().y + size * 0.35), digits,
		HORIZONTAL_ALIGNMENT_CENTER, lcd.size.x, size, COL_LCD_INK)
	y = lcd.end.y + 20.0
	var kwh_w: float = font.get_string_size("kWh", HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	c.draw_string(font, Vector2(x, y), "kWh", HORIZONTAL_ALIGNMENT_RIGHT, w, 15, COL_MUTED)
	# impulse LED with its label
	var led: Vector2 = Vector2(x + 8.0, y - 5.0)
	if led_on:
		c.draw_circle(led, 11.0, Color(1.0, 0.2, 0.1, 0.35))
	c.draw_circle(led, 6.0, COL_LED_ON if led_on else COL_LED_OFF)
	var imp: String = "%d imp/kWh" % int(IMPULSES_PER_KWH)
	var imp_room: float = w - 20.0 - kwh_w - 6.0  # between the LED and "kWh"
	c.draw_string(font, Vector2(x + 20.0, y), imp, HORIZONTAL_ALIGNMENT_LEFT, -1,
		PanelDrawing.fit_size(font, imp, imp_room, 13, 8), COL_MUTED)
	y += 26.0
	c.draw_string(font, Vector2(x, y), "%s W" % _cz(roundf(power_w), 0), HORIZONTAL_ALIGNMENT_CENTER, w, 20, COL_INK)
	y += 22.0
	c.draw_string(font, Vector2(x, y), "%s Kč" % _cz(cost_kc, 2), HORIZONTAL_ALIGNMENT_CENTER, w, 16, COL_MUTED)


## Height the drawing needs for the content above.
static func height() -> float:
	return 190.0


static func _cz(v: float, decimals: int) -> String:
	return EditorController._cz(v, decimals)
