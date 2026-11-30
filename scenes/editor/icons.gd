class_name Icons
extends RefCounted
## Line icons drawn from inline SVG (24×24 grid, Lucide style), used instead of emoji.
## The SVG is white; buttons and TextureRects tint it with their own colour.

## Rendered at this multiple of the shown size so icons stay sharp on HiDPI screens.
const OVERSAMPLE: float = 2.0

const _SHAPES: Dictionary = {
	"menu": '<path d="M4 6h16M4 12h16M4 18h16"/>',
	"cube": '<path d="M21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z"/><path d="M3.3 7 12 12l8.7-5M12 22V12"/>',
	"rotate_left": '<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/>',
	"rotate_right": '<path d="M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/>',
	"undo": '<path d="M3 7v6h6"/><path d="M21 17a9 9 0 0 0-9-9 9 9 0 0 0-6 2.3L3 13"/>',
	"redo": '<path d="M21 7v6h-6"/><path d="M3 17a9 9 0 0 1 9-9 9 9 0 0 1 6 2.3l3 2.7"/>',
	"pencil": '<path d="M12 20h9"/><path d="M16.5 3.5a2.12 2.12 0 0 1 3 3L7 19l-4 1 1-4Z"/>',
	"volume": '<path d="M11 5 6 9H2v6h4l5 4Z"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/><path d="M19.07 4.93a10 10 0 0 1 0 14.14"/>',
	"volume_off": '<path d="M11 5 6 9H2v6h4l5 4Z"/><path d="M22 9l-6 6M16 9l6 6"/>',
	"arrow_left": '<path d="M19 12H5"/><path d="M12 19l-7-7 7-7"/>',
	"return": '<path d="M9 14 4 9l5-5"/><path d="M4 9h10.5a5.5 5.5 0 0 1 0 11H11"/>',
	"lock": '<rect x="3" y="11" width="18" height="11" rx="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/>',
	"unlock": '<rect x="3" y="11" width="18" height="11" rx="2"/><path d="M7 11V7a5 5 0 0 1 9.9-1"/>',
	"toolbox": '<rect x="2" y="8" width="20" height="13" rx="2"/><path d="M8 8V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v3"/><path d="M2 14h20"/><path d="M10 13v3h4v-3"/>',
	"hourglass": '<path d="M5 22h14M5 2h14"/><path d="M17 22v-4.17a2 2 0 0 0-.59-1.42L12 12l-4.41 4.41A2 2 0 0 0 7 17.83V22"/><path d="M7 2v4.17a2 2 0 0 0 .59 1.42L12 12l4.41-4.41A2 2 0 0 0 17 6.17V2"/>',
	"folder": '<path d="M6 14l1.5-2.9A2 2 0 0 1 9.24 10H20a2 2 0 0 1 1.94 2.5l-1.54 6a2 2 0 0 1-1.95 1.5H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2a2 2 0 0 0 1.67.9H18a2 2 0 0 1 2 2v2"/>',
	"power": '<path d="M12 2v10"/><path d="M18.4 6.6a9 9 0 1 1-12.77.04"/>',
	"bolt": '<path fill="#fff" d="M13 2 3 14h9l-1 8 10-12h-9l1-8Z"/>',
	"alert": '<path d="M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0Z"/><path d="M12 9v4M12 17h.01"/>',
	"check": '<path stroke-width="3" d="M20 6 9 17l-5-5"/>',
	"cross": '<path stroke-width="3" d="M18 6 6 18M6 6l12 12"/>',
	"play": '<path fill="#fff" d="M6 3l14 9-14 9Z"/>',
	"plus": '<path d="M5 12h14M12 5v14"/>',
	"star": '<path fill="#fff" d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01Z"/>',
	"star_empty": '<path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01Z"/>',
}

static var _cache: Dictionary = {}


## White icon texture, rendered at px × OVERSAMPLE pixels.
static func tex(icon: String, px: int) -> Texture2D:
	var key: String = "%s@%d" % [icon, px]
	if _cache.has(key):
		return _cache[key]
	assert(_SHAPES.has(icon), "unknown icon " + icon)
	var svg: String = ('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">%s</svg>'
			% _SHAPES[icon])
	var img: Image = Image.new()
	img.load_svg_from_string(svg, px * OVERSAMPLE / 24.0)
	var t: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


## Puts an icon on a button, shown px wide (any colour comes from the button's icon colours).
static func set_button(b: Button, icon: String, px: int, right: bool = false) -> void:
	b.icon = tex(icon, px)
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", px)
	b.add_theme_constant_override("h_separation", maxi(8, px / 3))
	if right:
		b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## Standalone icon of size px, tinted with color.
static func rect(icon: String, px: int, color: Color) -> TextureRect:
	var r: TextureRect = TextureRect.new()
	r.texture = tex(icon, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(px, px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.modulate = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Icon followed by text in one row.
static func row(icon: String, px: int, color: Color, text_node: Control, gap: int = 10) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.add_child(rect(icon, px, color))
	text_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(text_node)
	return h


## filled of three stars, filled ones solid and the rest outlined.
static func stars(filled: int, px: int, color: Color) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	var n: int = clampi(filled, 0, 3)
	for i: int in 3:
		h.add_child(rect("star" if i < n else "star_empty", px, color))
	return h
