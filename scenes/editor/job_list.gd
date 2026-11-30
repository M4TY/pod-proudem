extends Control
## Full-window job picker: one card per job. Pure UI: emits what the player picked.

signal job_chosen(id: String)
signal back_requested
signal free_build_requested

const JobUi := preload("res://scenes/editor/job_ui.gd")
const BG_COLOR: Color = Color(0.08, 0.09, 0.11)
const ACCENT: Color = Color(1.0, 0.78, 0.15)
const COL_MUTED: Color = Color(0.68, 0.7, 0.74)
const COL_DONE: Color = Color(0.45, 0.9, 0.5)
const CARD_SIZE: Vector2 = Vector2(460, 290)  # three per row also on a laptop (1600 px logical width)
const BUTTON_H: int = 64

var chapter: int = 0  # index into JobCatalog.chapters() shown now

var _grid: GridContainer
var _earned: Label
var _free: Button
var _tabs: HBoxContainer
var _hint: Label
var _progress: JobProgress


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	margin.add_child(box)

	var header: HBoxContainer = HBoxContainer.new()
	box.add_child(header)
	var title: Label = Label.new()
	title.text = tr("Zakázky")
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", ACCENT)
	var title_row: HBoxContainer = Icons.row("toolbox", 56, ACCENT, title, 18)
	title_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_row)
	_earned = Label.new()
	_earned.add_theme_font_size_override("font_size", 34)
	_earned.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_earned)

	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 12)
	box.add_child(_tabs)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 26)
	_hint.add_theme_color_override("font_color", COL_MUTED)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_hint)

	# the cards scroll when the window is short, so the buttons at the bottom always stay visible
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var centre: CenterContainer = CenterContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(centre)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 24)
	centre.add_child(_grid)

	var bottom: HBoxContainer = HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 24)
	box.add_child(bottom)
	var back: Button = Button.new()
	back.text = tr("Zpět")
	Icons.set_button(back, "arrow_left", 30)
	back.custom_minimum_size = Vector2(280, BUTTON_H)
	back.add_theme_font_size_override("font_size", 30)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: back_requested.emit())
	bottom.add_child(back)
	_free = Button.new()
	_free.text = tr("Moje volná stavba")
	Icons.set_button(_free, "return", 30)
	_free.tooltip_text = tr("Vrátí stavbu, kterou jsi měl rozdělanou před první zakázkou.")
	_free.custom_minimum_size = Vector2(420, BUTTON_H)
	_free.add_theme_font_size_override("font_size", 30)
	_free.focus_mode = Control.FOCUS_NONE
	_free.pressed.connect(func() -> void: free_build_requested.emit())
	bottom.add_child(_free)


## has_free_build: offer going back to the free build kept when the first job was started.
## chapter_: chapter to show; -1 = the last open chapter.
func open(progress: JobProgress, has_free_build: bool = false, chapter_: int = -1) -> void:
	_progress = progress
	_free.visible = has_free_build
	_earned.text = tr("Vyděláno celkem: %s Kč") % JobUi.money(progress.total_earned())
	if chapter_ < 0:
		chapter_ = 0
		while chapter_ + 1 < JobCatalog.CHAPTERS.size() and progress.chapter_unlocked(chapter_ + 1) \
				and not (JobCatalog.CHAPTERS[chapter_ + 1]["jobs"] as Array).is_empty():
			chapter_ += 1
	show_chapter(chapter_)
	visible = true


## Shows the cards of one chapter and highlights its tab.
func show_chapter(index: int) -> void:
	var chs: Array[Dictionary] = JobCatalog.chapters()
	chapter = clampi(index, 0, chs.size() - 1)
	for ch: Node in _tabs.get_children():
		_tabs.remove_child(ch)
		ch.queue_free()
	for i: int in chs.size():
		var tab: Button = Button.new()
		tab.text = chs[i]["title"]
		tab.toggle_mode = true
		tab.button_pressed = i == chapter
		tab.focus_mode = Control.FOCUS_NONE
		tab.custom_minimum_size = Vector2(0, 52)
		tab.add_theme_font_size_override("font_size", 26)
		if not _progress.chapter_unlocked(i):
			Icons.set_button(tab, "lock", 22)
		var idx: int = i
		tab.pressed.connect(func() -> void: show_chapter(idx))
		_tabs.add_child(tab)
	for ch: Node in _grid.get_children():
		_grid.remove_child(ch)
		ch.queue_free()
	var jobs: Array[String] = chs[chapter]["jobs"]
	for id: String in jobs:
		if not JobCatalog.job(id).is_empty():
			_grid.add_child(_card(id, _progress))
	if jobs.is_empty():
		_hint.text = tr("Zakázky této kapitoly se připravují.")
	elif not _progress.chapter_unlocked(chapter):
		_hint.text = tr("Kapitola se odemkne, až budou mít všechny zakázky předchozí kapitoly aspoň jednu hvězdu.")
	else:
		_hint.text = ""
	_hint.visible = not _hint.text.is_empty()


func _card(id: String, progress: JobProgress) -> Control:
	var job: Dictionary = JobCatalog.job(id)
	var open_job: bool = progress.unlocked(id)
	var stars: int = progress.stars(id)
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.16, 0.17, 0.2) if open_job else Color(0.12, 0.13, 0.15)
	st.border_color = (COL_DONE if stars > 0 else Color(0.45, 0.6, 0.9)) if open_job else Color(0.25, 0.26, 0.3)
	st.set_border_width_all(3)
	st.set_corner_radius_all(8)
	card.add_theme_stylebox_override("panel", st)
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	card.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	box.add_child(JobUi.label(str(job["title"]), 30, Color.WHITE))
	box.add_child(JobUi.label(str(job["customer"]), 22, COL_MUTED))
	box.add_child(JobUi.stars_line(tr("Obtížnost:"), int(job["difficulty"]), 22, COL_MUTED))
	if stars > 0:
		box.add_child(JobUi.stars_line(tr("Nejlepší:"), stars, 26, ACCENT))
	else:
		box.add_child(JobUi.label(tr("Zatím nesplněno"), 26, COL_MUTED))
	box.add_child(JobUi.label(tr("Rozpočet %s Kč  ·  Odměna %s Kč") % [JobUi.money(float(job["budget"])), JobUi.money(float(job["reward"]))], 22, COL_MUTED))
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	if open_job:
		var go: Button = Button.new()
		go.text = tr("Přijmout zakázku") if stars == 0 else tr("Zkusit znovu")
		Icons.set_button(go, "play", 24, true)
		go.custom_minimum_size = Vector2(0, BUTTON_H)
		go.add_theme_font_size_override("font_size", 28)
		go.focus_mode = Control.FOCUS_NONE
		go.pressed.connect(func() -> void: job_chosen.emit(id))
		box.add_child(go)
	else:
		var locked_col: Color = Color(0.55, 0.57, 0.62)
		box.add_child(Icons.row("lock", 22, locked_col, JobUi.label(tr("Nejdřív splň předchozí zakázku"), 22, locked_col)))
		card.modulate = Color(1, 1, 1, 0.6)
	return card


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
