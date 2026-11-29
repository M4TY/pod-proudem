class_name WagoDrawing
## A lever WAGO (221 style): clear grey body, one orange lever and one wire hole per slot,
## the stripped copper of a connected wire visible inside its slot.
## `edge` is where the wires enter ("bottom", "top", "left", "right"); slots run along that edge.

const COL_BODY := Color(0.86, 0.88, 0.9, 0.95)
const COL_BODY_EDGE := Color(0.45, 0.47, 0.5)
const COL_LEVER := Color(1.0, 0.55, 0.08)
const COL_LEVER_DARK := Color(0.75, 0.36, 0.02)
const COL_HOLE := Color(0.25, 0.26, 0.28)
const COL_COPPER := Color(0.85, 0.55, 0.3)
const COL_LIVE := Color(0.88, 0.1, 0.08)
const COL_FULL := Color(0.66, 0.67, 0.69)


## Where wire number k (0-based) enters a WAGO with `slots` slots: the centre of slot k on the edge.
static func slot_fraction(k: int, slots: int) -> float:
	return (clampi(k, 0, maxi(slots - 1, 0)) + 0.5) / maxi(slots, 1)


static func draw(c: Control, font: Font, r: Rect2, edge: String, slots: int, used: int, live: bool,
		dimmed: bool) -> void:
	var body: StyleBoxFlat = StyleBoxFlat.new()
	body.bg_color = COL_FULL if dimmed else COL_BODY
	body.border_color = COL_LIVE if live else COL_BODY_EDGE
	body.set_border_width_all(4 if live else 2)
	body.set_corner_radius_all(6)
	body.anti_aliasing = true
	c.draw_style_box(body, r)
	var along_x: bool = edge == "bottom" or edge == "top"
	var n: int = maxi(slots, 1)
	var length: float = r.size.x if along_x else r.size.y
	var depth: float = r.size.y if along_x else r.size.x
	var step: float = length / n
	for i: int in n:
		var mid: float = (i + 0.5) * step
		# lever on the far side from the wire entry, hole + copper near the entry
		var lever_len: float = depth * 0.42
		var lever_w: float = maxf(6.0, step - 8.0)
		var hole: float = minf(step * 0.5, depth * 0.28)
		var lever: Rect2
		var hole_c: Vector2
		var copper: Rect2
		match edge:
			"bottom":
				lever = Rect2(r.position.x + mid - lever_w / 2.0, r.position.y + 4.0, lever_w, lever_len)
				hole_c = Vector2(r.position.x + mid, r.end.y - hole * 0.9)
				copper = Rect2(hole_c.x - 2.5, hole_c.y - depth * 0.3, 5.0, depth * 0.3)
			"top":
				lever = Rect2(r.position.x + mid - lever_w / 2.0, r.end.y - 4.0 - lever_len, lever_w, lever_len)
				hole_c = Vector2(r.position.x + mid, r.position.y + hole * 0.9)
				copper = Rect2(hole_c.x - 2.5, hole_c.y, 5.0, depth * 0.3)
			"left":
				lever = Rect2(r.end.x - 4.0 - lever_len, r.position.y + mid - lever_w / 2.0, lever_len, lever_w)
				hole_c = Vector2(r.position.x + hole * 0.9, r.position.y + mid)
				copper = Rect2(hole_c.x, hole_c.y - 2.5, depth * 0.3, 5.0)
			_:  # right
				lever = Rect2(r.position.x + 4.0, r.position.y + mid - lever_w / 2.0, lever_len, lever_w)
				hole_c = Vector2(r.end.x - hole * 0.9, r.position.y + mid)
				copper = Rect2(hole_c.x - depth * 0.3, hole_c.y - 2.5, depth * 0.3, 5.0)
		var lv: StyleBoxFlat = StyleBoxFlat.new()
		lv.bg_color = COL_LEVER
		lv.border_color = COL_LEVER_DARK
		lv.set_border_width_all(1)
		lv.set_corner_radius_all(3)
		lv.anti_aliasing = true
		c.draw_style_box(lv, lever)
		# grip line across the lever
		if along_x:
			c.draw_line(Vector2(lever.position.x + 2.0, lever.get_center().y), Vector2(lever.end.x - 2.0, lever.get_center().y), COL_LEVER_DARK, 1.5)
		else:
			c.draw_line(Vector2(lever.get_center().x, lever.position.y + 2.0), Vector2(lever.get_center().x, lever.end.y - 2.0), COL_LEVER_DARK, 1.5)
		if i < used:
			c.draw_rect(copper, COL_COPPER)
		c.draw_circle(hole_c, maxf(3.0, hole * 0.5), COL_HOLE)
		if i < used:
			c.draw_circle(hole_c, maxf(2.0, hole * 0.3), COL_COPPER)
	# "WAGO 2/3" just outside the body, on the side away from the wires
	var tag: String = "WAGO %d/%d" % [used, slots]
	var fs: int = 14
	var tw: float = font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at: Vector2 = Vector2(r.get_center().x - tw / 2.0, r.position.y - 6.0)
	if edge == "top":
		at.y = r.end.y + fs + 2.0
	elif edge == "left" or edge == "right":
		at = Vector2(r.get_center().x - tw / 2.0, r.end.y + fs + 2.0)
	c.draw_string(font, at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COL_LIVE if used >= slots else Color(0.25, 0.26, 0.3))
