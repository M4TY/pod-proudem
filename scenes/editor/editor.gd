extends Control
## Editor screen: tool palette | floor plan | inspector, with the time/event bar below.
## All logic lives in EditorController; this scene only lays out, draws and forwards input.

const PlanView := preload("res://scenes/editor/plan_view.gd")
const Toolbar := preload("res://scenes/editor/toolbar.gd")
const Inspector := preload("res://scenes/editor/inspector.gd")
const TopBar := preload("res://scenes/editor/top_bar.gd")
const BottomBar := preload("res://scenes/editor/bottom_bar.gd")
const DetailView := preload("res://scenes/editor/detail_view.gd")
const MainMenu := preload("res://scenes/editor/main_menu.gd")
const JobList := preload("res://scenes/editor/job_list.gd")
const JobPanel := preload("res://scenes/editor/job_panel.gd")
const JobResult := preload("res://scenes/editor/job_result.gd")
const SHOT_PROGRESS_PATH: String = "user://shot_progress.cfg"
const SHOT_FREE_BUILD_PATH: String = "user://shot_free_build.elektro"
const UI_FONT_SIZE: int = 22
const GAP: int = 8
const DEMO_TICKS: int = 5
const DEMO_TICK_DT: float = 0.1
const SHOCK_ALPHA: float = 0.5
const SHOCK_FADE_S: float = 0.3
const DETAIL_MODE_KEYS: Dictionary = {
	KEY_W: DetailController.DetailMode.WIRE,
	KEY_T: DetailController.DetailMode.TESTER,
	KEY_D: DetailController.DetailMode.DUOTESTER,
	KEY_V: DetailController.DetailMode.VOLTMETER,
	KEY_O: DetailController.DetailMode.OHMMETER,
	KEY_R: DetailController.DetailMode.REVISION,
}

var ctl: EditorController
var plan: PlanView
var house: HouseView  # 3D view of the house, shown instead of the plan
var top_bar: TopBar
var toolbar: Toolbar
var inspector: Inspector
var bottom: BottomBar
var detail: DetailView
var middle: HBoxContainer
var shock_flash: ColorRect
var _shock_tween: Tween = null
var _shot_mode: bool = false  # screenshot run: never reads or writes the autosave
var _dialog: FileDialog
var _picker: Control  # modal map picker for "Nová"
var menu: MainMenu  # title screen; the simulation stands still while it is open
var sfx: Sfx
var progress: JobProgress
var job_list: JobList
var job_panel: JobPanel
var job_result: JobResult
var _checking: bool = false  # a job check is waiting for its frame
const PICKER_BUTTON_H: int = 72
const PICKER_FONT_SIZE: int = 26
const MAP_CHOICES: Array = [
	["Kuchyň + chodba", FloorPlan.PLAN_KITCHEN],
	["Byt 2+kk", FloorPlan.PLAN_FLAT],
	["Garáž s dílnou", FloorPlan.PLAN_GARAGE],
	["Chata na konci zahrady", FloorPlan.PLAN_CABIN],
	["Prázdný pozemek — namaluj si byt", FloorPlan.PLAN_EMPTY],
]


func _ready() -> void:
	if not OS.get_cmdline_user_args().has("--shot"):
		UserDataMigration.run()  # before anything reads saves, progress or settings
	ctl = EditorController.new(Installation.new_default())
	sfx = Sfx.new()
	add_child(sfx)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var shot: int = args.find("--shot")
	_shot_mode = shot >= 0
	var restored: bool = false
	if _shot_mode:  # screenshots never touch the real progress
		DirAccess.remove_absolute(SHOT_PROGRESS_PATH)
		DirAccess.remove_absolute(SHOT_FREE_BUILD_PATH)
		progress = JobProgress.new(SHOT_PROGRESS_PATH)
		ctl.free_build_path = SHOT_FREE_BUILD_PATH
	else:
		progress = JobProgress.new()
	if not _shot_mode:
		get_tree().set_auto_accept_quit(false)
		restored = ctl.restore_autosave(EditorController.AUTOSAVE_PATH)
	_build_ui()
	if not _shot_mode:
		_show_menu(restored)
	if shot >= 0 and shot + 1 < args.size():
		var shot_name: String = args[shot + 1]
		detail.hover_enabled = false
		if shot_name == "editor_demo":
			_build_demo()
		elif shot_name == "detail_box":
			_build_detail_box()
		elif shot_name == "wago_moved":  # box detail with the WAGO 5 dragged to the lower left
			_build_detail_box()
			var jb: String = ctl.detail_device
			detail.dc.move_wago(jb + "/" + str((ctl.inst.devices[jb] as PlacedDevice).wagos[1]["id"]), Vector2(0.2, 0.55))
			detail.refresh()
		elif shot_name == "panel_n_unfed":  # panel detail warning: the N bar lost its feed from the RCD
			_build_detail_panel()
			for end: String in ctl.inst.connections.keys():
				if str(ctl.inst.connections[end]).ends_with("/N_out") and end.begins_with("j"):
					ctl.inst.disconnect_wire(end)
			_refresh()
		elif shot_name == "supply_off":  # panel detail with the main breaker before the meter off
			_build_detail_panel()
			ctl.toggle_supply()
			_demo_ticks()
		elif shot_name == "duo_tester":  # panel detail, two-pole tester on supply L and PEN
			_build_detail_panel()
			detail.set_mode(DetailController.DetailMode.DUOTESTER)
			detail.dc.probe("panel/supply.L")
			detail.dc.probe("panel/supply.PEN")
			_refresh()
		elif shot_name == "house3d" or shot_name == "house3d_dark":  # 3D view of the acceptance house
			_acceptance_ids()
			if shot_name == "house3d_dark":
				ctl.toggle_din("b10_1")
				_demo_ticks()
			set_view_3d(true)
		elif shot_name == "house3d_xray":  # turned 30°, all cables shown through the walls
			_acceptance_ids()
			set_view_3d(true)
			house.set_yaw(30.0)
			house.set_show_cables(true)
		elif shot_name == "new_devices" or shot_name == "new_devices3d":  # outdoor socket and boiler
			_acceptance_ids()
			_demo_place("socket_outdoor", Vector2(0.0, 2.5))
			_demo_place("boiler", Vector2(0.0, 1.2))
			_demo_place("button", Vector2(1.0, 3.5))
			if shot_name == "new_devices3d":
				set_view_3d(true)
		elif shot_name == "panel_spd":  # panel detail with a surge protection device wired L, N, PE
			_build_detail_panel()
			var spd: String = ctl.inst.add_din("spd")
			var pp: String = Installation.PANEL_ID + "/"
			for w: Array in [[Catalog.COLOR_L, "hv1/L_out", "/L_in"], [Catalog.COLOR_N, "hv1/N_out", "/N_in"], [Catalog.COLOR_PE, "bar.PE", "/PE"]]:
				var j: String = ctl.inst.add_jumper(w[0])
				ctl.inst.connect_wire(j + "/a", pp + w[1])
				ctl.inst.connect_wire(j + "/b", pp + spd + w[2])
			_refresh()
		elif shot_name == "panel_relays":  # panel detail with a staircase timer and an impulse relay
			_build_detail_panel()
			ctl.inst.add_din("stair_timer")
			ctl.inst.add_din("impulse_relay")
			ctl.inst.add_din("contactor")
			ctl.inst.add_din("hdo")
			_refresh()
		elif shot_name == "detail_panel":
			_build_detail_panel()
		elif shot_name == "editor_acceptance":
			_build_acceptance()
		elif shot_name == "editor_cable_hint":
			_build_cable_hint()
		elif shot_name == "detail_multimeter":
			_build_detail_multimeter()
		elif shot_name == "hardcore" or shot_name == "hardcore_dead":  # the acceptance house without live hints
			ctl.hardcore = true
			_acceptance_ids()
			if shot_name == "hardcore_dead":
				ctl.dead = true
				_show_death(tr("Rána proudem: 228 mA přes tělo — chránič nevypnul, protože proud tekl mimo něj."))
			_refresh()
		elif shot_name == "revision_hint":  # RCD test with the probes the wrong way round: a long hint
			_build_detail_panel()
			detail.set_mode(DetailController.DetailMode.REVISION)
			detail.dc.set_revision_test(DetailController.RevisionTest.RCD)
			detail.dc.probe("panel/bar.PE")
			detail.dc.probe("panel/fi1/L_out")
			_refresh()
		elif shot_name == "detail_revision":
			_build_detail_revision()
		elif shot_name == "plan_clamp":
			_build_plan_clamp()
		elif shot_name == "diagnose":
			_build_diagnose()
		elif shot_name == "circuit_highlight":
			_build_circuit_highlight()
		elif shot_name == "new_dialog":
			_new()
		elif shot_name == "empty_plot":
			_choose_map(FloorPlan.PLAN_EMPTY)
		elif shot_name == "plan_paint":
			_build_plan_paint()
		elif shot_name == "detail_drag":
			_build_detail_panel()
			await get_tree().process_frame
			await get_tree().process_frame
			detail.demo_drag("b10_1", detail.get_canvas_size().x * 0.62)
		elif shot_name == "panel_cover":
			_build_detail_panel()
			ctl.inst.set_din_label("b16_1", "Kuchyň zásuvky")
			ctl.inst.set_din_label("fi1", "Chránič 30 mA")
			detail.dc.set_cover(true)
			_refresh()
		elif shot_name == "main_menu":
			_show_menu(true)
		elif shot_name == "garage_plan":
			_choose_map(FloorPlan.PLAN_GARAGE)
		elif shot_name == "flat_2kk":
			_choose_map(FloorPlan.PLAN_FLAT)
		elif shot_name == "job_list":
			progress.record("hall_light", 3)
			ctl.inst.insert_typical_panel()  # a free build, kept when the job starts
			_start_job("hall_light")
			_show_job_list()
		elif shot_name == "job_list_ch2":  # chapter 1 done, chapter 2 open
			for jid: String in JobCatalog.chapters()[0]["jobs"]:
				progress.record(jid, 2)
			_show_job_list()
		elif shot_name == "job_cabin" or shot_name == "subpanel_detail":  # the cabin job; its sub-panel detail
			_start_job("cabin")
			if shot_name == "subpanel_detail":
				for did: String in ctl.inst.devices:
					if (ctl.inst.devices[did] as PlacedDevice).type_id == "subpanel":
						ctl.open_detail(did)
				_refresh()
		elif shot_name == "job_workshop":  # a chapter 2 job on the garage map
			_start_job("workshop")
		elif shot_name == "job_panel":
			_start_job("kitchen_sockets")
		elif shot_name == "job_panel_flat":
			_start_job("flat")
		elif shot_name == "job_result":
			_start_job("fix_tripping")
			await _check_job(true)
		elif shot_name == "job_checking":
			_start_job("kitchen_sockets")
			job_panel.refresh()
			job_panel.set_busy(true)
		_take_screenshot_and_quit(shot_name)


func _build_ui() -> void:
	var t: Theme = Theme.new()
	t.default_font_size = UI_FONT_SIZE
	theme = t

	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.11, 0.12, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var root: VBoxContainer = VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, GAP)
	root.add_theme_constant_override("separation", GAP)
	add_child(root)

	top_bar = TopBar.new()
	top_bar.setup(ctl)
	top_bar.new_requested.connect(_new)
	top_bar.open_requested.connect(_open)
	top_bar.save_requested.connect(_save)
	top_bar.menu_requested.connect(func() -> void: _show_menu(true))
	top_bar.mute_requested.connect(func() -> void: sfx.set_muted(not sfx.muted))
	top_bar.view3d_requested.connect(func() -> void: set_view_3d(not ctl.view_3d))
	middle = HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", GAP)
	root.add_child(middle)

	toolbar = Toolbar.new()
	toolbar.setup(ctl)
	middle.add_child(toolbar)

	# the bar sits above the plan only, so the tool palette keeps the full window height
	var centre: VBoxContainer = VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.add_theme_constant_override("separation", GAP)
	middle.add_child(centre)
	centre.add_child(top_bar)

	plan = PlanView.new()
	plan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plan.setup(ctl)
	centre.add_child(plan)
	house = HouseView.new()
	house.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	house.size_flags_vertical = Control.SIZE_EXPAND_FILL
	house.setup(ctl)
	house.visible = false
	centre.add_child(house)

	# right column: the job panel (only during a job) above the inspector
	var right: VBoxContainer = VBoxContainer.new()
	right.add_theme_constant_override("separation", GAP)
	middle.add_child(right)
	job_panel = JobPanel.new()
	job_panel.setup(ctl)
	job_panel.check_requested.connect(func() -> void: _check_job(false))
	job_panel.submit_requested.connect(func() -> void: _check_job(true))
	right.add_child(job_panel)
	inspector = Inspector.new()
	inspector.setup(ctl)
	inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(inspector)

	# detail screen replaces tools, plan and inspector; the time/event bar stays visible
	detail = DetailView.new()
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.setup(ctl)
	root.add_child(detail)

	bottom = BottomBar.new()
	bottom.setup(ctl)
	root.add_child(bottom)

	# electric shock: the whole window flashes red and fades out; never blocks the mouse
	shock_flash = ColorRect.new()
	shock_flash.color = Color(1.0, 0.0, 0.0, 0.0)
	shock_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	shock_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shock_flash)

	_dialog = FileDialog.new()
	_dialog.use_native_dialog = true
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.add_filter("*.%s ; %s" % [SaveFile.EXTENSION, tr("Stavba Pod proudem")])
	_dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	_dialog.file_selected.connect(_on_file_selected)
	add_child(_dialog)
	menu = MainMenu.new()
	menu.visible = false
	menu.continue_requested.connect(func() -> void: menu.visible = false)
	menu.new_requested.connect(_new)
	menu.open_requested.connect(_open)
	menu.jobs_requested.connect(_show_job_list)
	menu.quit_requested.connect(_quit)
	menu.hardcore_toggled.connect(_set_hardcore)
	add_child(menu)
	_build_death()
	if not _shot_mode:  # screenshots never read the player's settings
		var cfg: ConfigFile = ConfigFile.new()
		if cfg.load(Sfx.SETTINGS_PATH) == OK:
			ctl.hardcore = bool(cfg.get_value("game", "hardcore", false))
	menu.set_hardcore(ctl.hardcore)
	job_list = JobList.new()
	job_list.visible = false
	job_list.job_chosen.connect(_start_job)
	job_list.back_requested.connect(func() -> void: job_list.visible = false)
	job_list.free_build_requested.connect(_restore_free_build)
	add_child(job_list)
	_build_picker()  # after the menu: "Nová stavba" opens the picker on top of it
	job_result = JobResult.new()
	job_result.back_requested.connect(func() -> void: job_result.visible = false)
	job_result.next_requested.connect(_next_job)
	add_child(job_result)
	_refresh()


func _process(delta: float) -> void:
	if not menu.visible and not job_list.visible and not job_result.visible:
		ctl.tick(delta)
	if not _shot_mode:
		ctl.autosave_tick(delta, EditorController.AUTOSAVE_PATH)
		for n: String in ctl.sounds:
			sfx.play(n)
	ctl.sounds.clear()
	if ctl.view_3d and not detail.visible:
		house.sync_state()
	_refresh()


## Switches between the floor plan and the 3D view (EditorController.view_3d holds the choice).
func set_view_3d(on: bool) -> void:
	ctl.set_view_3d(on)
	_refresh()


## Shows the plan or the 3D view as ctl.view_3d says. Building stays in the plan: the tool palette
## and the inspector hide in 3D; the job panel stays. A detail opened from 3D returns to 3D.
func _apply_view() -> void:
	var on: bool = ctl.view_3d
	if house.visible == on:
		return
	house.visible = on
	plan.visible = not on
	toolbar.visible = not on
	inspector.visible = not on
	top_bar.view_3d = on
	if on:
		house.sync_state()
		house.fit.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _shot_mode:
		_quit()


## Saves the build to the autosave and closes the game (window close and menu "Konec").
func _quit() -> void:
	if not _shot_mode:
		ctl.checkpoint()
		ctl.autosave_force(EditorController.AUTOSAVE_PATH)
	get_tree().quit()


func _show_menu(can_continue: bool) -> void:
	var note: String = tr("Stavba se ukládá sama.")
	var count: int = ctl.inst.devices.size() - 1  # without the panel
	if can_continue and not ctl.job_id.is_empty():
		note = tr("Rozdělaná zakázka: %s.") % str(JobCatalog.job(ctl.job_id).get("title", ctl.job_id))
	elif can_continue and count > 0:
		var word: String = tr("prvek") if count == 1 else (tr("prvky") if count <= 4 else tr("prvků"))
		note = tr("Rozdělaná stavba: %d %s. Ukládá se sama.") % [count, word]
	menu.open(can_continue, note)


func _show_job_list() -> void:
	job_result.visible = false
	# free build only offered from inside a job; open on the chapter of the job in progress
	job_list.open(progress, ctl.has_free_build() and not ctl.job_id.is_empty(), JobCatalog.chapter_of(ctl.job_id))


## „Moje volná stavba“ in the job list: back to the free build, list and menu closed.
func _restore_free_build() -> void:
	if not ctl.restore_free_build():
		return
	job_list.visible = false
	job_result.visible = false
	menu.visible = false
	plan.fit()
	_refresh()


func _start_job(id: String) -> void:
	job_list.visible = false
	job_result.visible = false
	menu.visible = false
	ctl.start_job(id)
	plan.fit()
	_refresh()


## Zkontrolovat (submit = false) or Předat zakázku (submit = true). Coroutine: „Kontroluji…“ is
## drawn first, the evaluation runs a frame later.
func _check_job(submit: bool) -> void:
	if _checking:
		return
	_checking = true
	job_panel.set_busy(true)
	await get_tree().process_frame
	await get_tree().process_frame
	var res: Dictionary = ctl.submit_job(progress) if submit else ctl.check_job()
	job_panel.set_busy(false)
	_checking = false
	if res.is_empty():
		return
	job_result.show_result(res, submit, true)


## The next unlocked job after the current one, else the job list.
func _next_job() -> void:
	var ids: Array[String] = JobCatalog.ids()
	var i: int = ids.find(ctl.job_id)
	if i >= 0 and i + 1 < ids.size() and progress.unlocked(ids[i + 1]):
		_start_job(ids[i + 1])
	else:
		_show_job_list()


func _new() -> void:
	_picker.visible = true


func _build_picker() -> void:
	_picker = Control.new()
	_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picker.visible = false
	add_child(_picker)
	var dim: ColorRect = ColorRect.new()  # also swallows clicks behind the picker
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picker.add_child(dim)
	var centre: CenterContainer = CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picker.add_child(centre)
	var panel: PanelContainer = PanelContainer.new()
	centre.add_child(panel)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.17, 0.2)
	style.border_color = Color(0.45, 0.6, 0.9)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.custom_minimum_size = Vector2(640, 0)
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)
	var title: Label = Label.new()
	title.text = tr("Nová stavba — vyber mapu")
	title.add_theme_font_size_override("font_size", 30)
	box.add_child(title)
	for choice: Array in MAP_CHOICES:
		var plan_id: String = choice[1]
		_picker_button(box, tr(choice[0]), func() -> void: _choose_map(plan_id))
	_picker_button(box, tr("Zrušit"), func() -> void: _picker.visible = false)


func _picker_button(box: VBoxContainer, text: String, on_press: Callable) -> void:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, PICKER_BUTTON_H)
	b.add_theme_font_size_override("font_size", PICKER_FONT_SIZE)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	box.add_child(b)


func _choose_map(plan_id: String) -> void:
	_picker.visible = false
	menu.visible = false
	ctl.new_installation(plan_id)
	plan.fit()
	_refresh()


func _open() -> void:
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.title = tr("Otevřít stavbu")
	_dialog.popup_centered_ratio(0.7)


func _save() -> void:
	_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_dialog.title = tr("Uložit stavbu")
	_dialog.popup_centered_ratio(0.7)


func _on_file_selected(path: String) -> void:
	if _dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE:
		if ctl.load_from(path):
			menu.visible = false
			plan.fit()
		elif menu.visible:
			menu.set_note(ctl.message)  # the bottom bar is hidden behind the menu
	else:
		ctl.save_to(path if path.get_extension() == SaveFile.EXTENSION else path + "." + SaveFile.EXTENSION)


## ⌘Z / ⌘⇧Z / ⌘S / ⌘O / ⌘N. Returns true when the key was a command shortcut.
func _command_key(k: InputEventKey) -> bool:
	if not k.is_command_or_control_pressed():
		return false
	match k.keycode:
		KEY_Z:
			if k.shift_pressed:
				ctl.redo()
			else:
				ctl.undo()
		KEY_S:
			_save()
		KEY_O:
			_open()
		KEY_N:
			_new()
		_:
			return false
	return true


func _refresh() -> void:
	if ctl.last_shock != null:
		_flash_shock()
		if ctl.dead:
			_show_death(EventText.describe(ctl.last_shock, ctl.inst, [] as Array[SimEvent]))
		ctl.clear_shock()
	_apply_view()
	detail.refresh()
	middle.visible = not detail.visible
	job_panel.refresh()
	top_bar.refresh(sfx.muted)
	toolbar.refresh()
	inspector.refresh()
	bottom.refresh()
	plan.queue_redraw()


## Hardcore on/off from the main menu; remembered in the settings file next to the sound switch.
func _set_hardcore(on: bool) -> void:
	ctl.hardcore = on
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(Sfx.SETTINGS_PATH)  # keep the other settings
	cfg.set_value("game", "hardcore", on)
	cfg.save(Sfx.SETTINGS_PATH)
	_refresh()


var _death: Control
var _death_text: Label
var _death_button: Button


## Full-screen "the current killed you" screen of the hardcore mode (hidden until a fatal shock).
func _build_death() -> void:
	_death = ColorRect.new()
	(_death as ColorRect).color = Color(0.18, 0.02, 0.02, 0.94)
	_death.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death.visible = false
	add_child(_death)
	var centre: CenterContainer = CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death.add_child(centre)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	box.custom_minimum_size = Vector2(760, 0)
	centre.add_child(box)
	var title: Label = Label.new()
	title.text = tr("Zabil tě proud.")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
	box.add_child(title)
	_death_text = Label.new()
	_death_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_death_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_text.add_theme_font_size_override("font_size", 26)
	box.add_child(_death_text)
	var lesson: Label = Label.new()
	lesson.text = tr("Hardcore: před prací vypni jistič a zkoušečkou ověř, že je obvod bez napětí.")
	lesson.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lesson.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lesson.add_theme_font_size_override("font_size", 22)
	lesson.add_theme_color_override("font_color", Color(0.85, 0.75, 0.72))
	box.add_child(lesson)
	_death_button = Button.new()
	_death_button.custom_minimum_size = Vector2(460, 72)
	_death_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_death_button.add_theme_font_size_override("font_size", 28)
	_death_button.focus_mode = Control.FOCUS_NONE
	_death_button.pressed.connect(func() -> void:
		_death.visible = false
		ctl.revive()
		_refresh())
	box.add_child(_death_button)


func _show_death(what: String) -> void:
	_death_text.text = what
	_death_button.text = tr("Začít zakázku znovu") if not ctl.job_id.is_empty() else tr("Vrátit se před dotek")
	_death.visible = true


func _flash_shock() -> void:
	if _shock_tween != null:
		_shock_tween.kill()
	shock_flash.color.a = SHOCK_ALPHA
	_shock_tween = create_tween()
	_shock_tween.tween_property(shock_flash, "color:a", 0.0, SHOCK_FADE_S)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var k: InputEventKey = event
	if k.echo:
		return
	# typing in a text field (label on the cover, room name): no shortcut may act, not even
	# the Space release that the field lets through
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if job_result.visible or job_list.visible:
		if k.pressed and k.keycode == KEY_ESCAPE:
			if job_result.visible:
				job_result.visible = false
			else:
				job_list.visible = false
		get_viewport().set_input_as_handled()
		return
	if _picker.visible:
		if k.pressed and k.keycode == KEY_ESCAPE:
			_picker.visible = false
		get_viewport().set_input_as_handled()
		return
	if menu.visible:
		# only Esc (back to the build) and ⌘N / ⌘O work here; nothing may act behind the menu
		if k.pressed and k.keycode == KEY_ESCAPE and menu.can_continue():
			menu.visible = false
		elif k.pressed and k.is_command_or_control_pressed() and k.keycode in [KEY_N, KEY_O]:
			_command_key(k)
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_SPACE:
		if k.pressed:
			plan.space_held = true
			plan.space_panned = false
		else:
			var was_held: bool = plan.space_held
			plan.space_held = false
			if was_held and not plan.space_panned:  # only a press this screen saw toggles pause
				ctl.paused = not ctl.paused
		get_viewport().set_input_as_handled()
		return
	if not k.pressed:
		return
	if _command_key(k):
		get_viewport().set_input_as_handled()
		_refresh()
		return
	if detail.visible:
		# in the detail only Esc and the mode keys apply; plan shortcuts must not act behind it
		if k.keycode == KEY_ESCAPE:
			detail.escape()
		elif DETAIL_MODE_KEYS.has(k.keycode):
			detail.set_mode(DETAIL_MODE_KEYS[k.keycode])
		else:
			return
		get_viewport().set_input_as_handled()
		_refresh()
		return
	if k.keycode == KEY_TAB:
		set_view_3d(not ctl.view_3d)
		get_viewport().set_input_as_handled()
		return
	if ctl.view_3d:
		# in 3D only Esc (back to the plan) and Q / E (turn the house) apply
		match k.keycode:
			KEY_ESCAPE:
				set_view_3d(false)
			KEY_Q:
				house.rotate_view(-1)
			KEY_E:
				house.rotate_view(1)
			KEY_K:
				house.set_show_cables(not house.show_cables)
			_:
				return
		get_viewport().set_input_as_handled()
		_refresh()
		return
	match k.keycode:
		KEY_ESCAPE:
			ctl.highlight_breaker = ""
			if ctl.cable_from.is_empty():
				ctl.selected = ""
			ctl.cancel()
		KEY_DELETE, KEY_BACKSPACE:
			ctl.delete_selected()
		_:
			if k.keycode >= KEY_1 and k.keycode <= KEY_9:
				toolbar.select(k.keycode - KEY_1)
			else:
				return
	get_viewport().set_input_as_handled()
	_refresh()


# ---- screenshots ----

## Demo through the controller API: typical panel, two kitchen sockets (kettle running),
## hallway light fed through a junction box and switched by a switch_1, all wired and on.
func _build_demo() -> void:
	var inst: Installation = ctl.inst
	inst.insert_typical_panel()
	var z1: String = _demo_place("socket", Vector2(1.2, 0.0))
	var z2: String = _demo_place("socket", Vector2(3.2, 0.0))
	var jb: String = _demo_place("junction_box", Vector2(5.5, 1.0))
	var lt: String = _demo_place("light", Vector2(4.8, 2.0))
	var sw: String = _demo_place("switch_1", Vector2(4.0, 3.7))
	var wl: String = jb + "/" + inst.add_wago(jb, "wago_3")
	var wsw: String = jb + "/" + inst.add_wago(jb, "wago_3")
	var wn: String = jb + "/" + inst.add_wago(jb, "wago_3")
	var wpe: String = jb + "/" + inst.add_wago(jb, "wago_3")

	var feed: String = _demo_cable("cyky_3x2_5", Vector2(5.5, 4.0), [Vector2(5.0, 3.3), Vector2(3.2, 3.3), Vector2(3.2, 0.5)], Vector2(3.2, 0.0))
	var chain: String = _demo_cable("cyky_3x2_5", Vector2(3.2, 0.0), [], Vector2(1.2, 0.0))
	var to_box: String = _demo_cable("cyky_3x1_5", Vector2(5.5, 4.0), [], Vector2(5.5, 1.0))
	var to_sw: String = _demo_cable("cyky_3x1_5", Vector2(5.5, 1.0), [Vector2(5.2, 0.7), Vector2(4.4, 0.7), Vector2(4.4, 3.7)], Vector2(4.0, 3.7))
	var to_lt: String = _demo_cable("cyky_3x1_5", Vector2(5.5, 1.0), [Vector2(4.8, 1.0)], Vector2(4.8, 2.0))

	var pln: Dictionary = {"L": "", "N": "", "PE": ""}
	_demo_wire(feed, {"L": "panel/b16_1/out", "N": "panel/bar.N", "PE": "panel/bar.PE"}, _pts(z2, pln))
	_demo_wire(chain, _pts(z2, pln), _pts(z1, pln))
	_demo_wire(to_box, {"L": "panel/b10_1/out", "N": "panel/bar.N", "PE": "panel/bar.PE"}, {"L": wl, "N": wn, "PE": wpe})
	_demo_wire(to_sw, {"L": wl, "N": wsw}, {"L": sw + "/L", "N": sw + "/1"})
	_demo_wire(to_lt, {"L": wsw, "N": wn, "PE": wpe}, _pts(lt, pln))

	ctl.set_appliance(z1, "kettle")
	ctl.toggle_switch(sw)
	ctl.set_tool(EditorTool.Tool.HAND)
	ctl.selected = z1
	for i: int in DEMO_TICKS:
		ctl.tick(DEMO_TICK_DT)
	_refresh()


## Acceptance installation built through the controllers (AcceptanceBuilder): three-way hallway
## light switched on, kettle and heater running in the kitchen.
func _build_acceptance() -> void:
	ctl.selected = _acceptance_ids()["k1"]
	_refresh()


## Acceptance installation with the B16 (kitchen) circuit highlighted and the panel selected.
func _build_circuit_highlight() -> void:
	_build_acceptance()
	ctl.selected = Installation.PANEL_ID
	ctl.highlight_breaker = "b16_1"
	_refresh()


## A cable just drawn panel -> socket with the Cable tool: unwired and selected, so the plan shows
## the "!" badge, the inspector the wiring status and the bottom bar the wiring hint.
func _build_cable_hint() -> void:
	ctl.inst.insert_typical_panel()
	_demo_place("socket", Vector2(4.8, 0.0))
	_demo_cable("cyky_3x2_5", Vector2(5.5, 4.0), [Vector2(5.0, 3.0), Vector2(5.0, 0.5)], Vector2(4.8, 0.0))
	for i: int in DEMO_TICKS:
		ctl.tick(DEMO_TICK_DT)
	_refresh()


func _demo_place(type_id: String, p: Vector2) -> String:
	ctl.set_tool(EditorTool.Tool.PLACE, type_id)
	ctl.click(p)
	if ctl.message != "":
		push_error("demo place: " + ctl.message)
	return ctl.selected


func _demo_cable(type_id: String, from: Vector2, path: Array, to: Vector2) -> String:
	ctl.set_tool(EditorTool.Tool.CABLE, type_id)
	ctl.click(from)
	for p: Vector2 in path:
		ctl.click(p)
	ctl.click(to)
	if not ctl.inst.cables.has(ctl.selected):
		push_error("demo cable: " + ctl.message)
	return ctl.selected


func _pts(device_id: String, cores: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for core: String in cores:
		out[core] = device_id + "/" + core
	return out


func _demo_wire(cable_id: String, from_points: Dictionary, to_points: Dictionary) -> void:
	for core: String in from_points:
		var err: String = ctl.inst.connect_wire(cable_id + "." + core + "/a", from_points[core])
		if err != "":
			push_error("demo wire %s.%s/a: %s" % [cable_id, core, err])
	for core: String in to_points:
		var err: String = ctl.inst.connect_wire(cable_id + "." + core + "/b", to_points[core])
		if err != "":
			push_error("demo wire %s.%s/b: %s" % [cable_id, core, err])


## Empty plot in painting mode: two rooms side by side with a door, a third one half drawn.
func _build_plan_paint() -> void:  # coroutine: waits for the layout
	ctl.new_installation(FloorPlan.PLAN_EMPTY)
	ctl.set_plan_mode(true)
	_refresh()
	await get_tree().process_frame  # let the layout give the plan its real size
	await get_tree().process_frame
	plan.fit()  # fitted to the empty plot (10 x 8 m) so the room being drawn stays in view
	plan._user_moved = true
	var pe: PlanEditController = ctl.plan_edit
	for pair: Array in [[Vector2(0, 0), Vector2(4, 3)], [Vector2(4, 0), Vector2(7, 3)]]:
		ctl.set_plan_tool(PlanEditController.PlanTool.ROOM)
		ctl.click(pair[0])
		ctl.click(pair[1])
	ctl.set_plan_tool(PlanEditController.PlanTool.DOOR)
	ctl.click(Vector2(4.0, 1.5))
	ctl.set_plan_tool(PlanEditController.PlanTool.ROOM)
	ctl.click(Vector2(0, 3))
	if pe.message != "" and not pe.has_corner:
		push_error("plan_paint: " + pe.message)
	ctl.tick(DEMO_TICK_DT)
	_refresh()
	plan._mouse = plan.to_screen(Vector2(3.2, 7.0))
	plan._mouse_inside = true


## Junction box with two cables (feed live from B10), WAGO 3 joining both L cores, a spare
## WAGO 5 and the feed's N end selected.
func _build_detail_box() -> void:
	var inst: Installation = ctl.inst
	inst.insert_typical_panel()
	var jb: String = _demo_place("junction_box", Vector2(5.5, 1.0))
	var z: String = _demo_place("socket", Vector2(4.8, 0.0))
	var feed: String = _demo_cable("cyky_3x1_5", Vector2(5.5, 4.0), [], Vector2(5.5, 1.0))
	var out: String = _demo_cable("cyky_3x1_5", Vector2(5.5, 1.0), [], Vector2(4.8, 0.0))
	_demo_wire(feed, {"L": "panel/b10_1/out", "N": "panel/bar.N", "PE": "panel/bar.PE"}, {})
	_demo_wire(out, {}, _pts(z, {"L": "", "N": "", "PE": ""}))
	ctl.set_tool(EditorTool.Tool.HAND)
	ctl.open_detail(jb)
	detail.refresh()
	var dc: DetailController = detail.dc
	dc.add_wago("wago_3")
	dc.add_wago("wago_5")
	var w3: String = jb + "/" + str((inst.devices[jb] as PlacedDevice).wagos[0]["id"])
	_demo_click(dc, feed + ".L/b", w3)
	_demo_click(dc, out + ".L/a", w3)
	dc.click_end(feed + ".N/b")
	_demo_ticks()


## Panel with the typical set, an outgoing socket cable wired to B16 / bars (kettle on),
## B10 switched off, and a loose brown jumper refused by a full terminal (message shown).
func _build_detail_panel() -> void:
	var inst: Installation = ctl.inst
	var z: String = _demo_place("socket", Vector2(4.8, 0.0))
	var c: String = _demo_cable("cyky_3x2_5", Vector2(5.5, 4.0), [], Vector2(4.8, 0.0))
	_demo_wire(c, {}, _pts(z, {"L": "", "N": "", "PE": ""}))
	ctl.set_tool(EditorTool.Tool.HAND)
	ctl.open_detail(Installation.PANEL_ID)
	detail.refresh()
	var dc: DetailController = detail.dc
	dc.insert_typical()
	dc.add_din("rcbo_b16")
	var builder: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	builder.main_switch(false)  # wiring a live panel would mean a shock
	_demo_click(dc, c + ".L/a", "panel/b16_1/out")
	_demo_click(dc, c + ".N/a", "panel/bar.N")
	_demo_click(dc, c + ".PE/a", "panel/bar.PE")
	builder.main_switch(true)
	ctl.set_appliance(z, "kettle")
	dc.add_jumper(Catalog.COLOR_L)
	var loose: String = ""
	for wid: String in inst.wires:
		if (inst.wires[wid] as Wire).cable_id.is_empty() and not inst.connections.has(wid + "/a"):
			loose = wid
	dc.click_end(loose + "/a")
	dc.click_point("panel/fi1/L_out")  # already holds two jumpers -> refused with a message
	_demo_ticks()
	ctl.toggle_din("b10_1")
	ctl.tick(DEMO_TICK_DT)
	_refresh()


func _demo_click(dc: DetailController, end: String, point: String) -> void:
	dc.click_end(end)
	dc.click_point(point)
	if ctl.message != "":
		push_error("demo detail %s -> %s: %s" % [end, point, ctl.message])


func _demo_ticks() -> void:
	for i: int in DEMO_TICKS:
		ctl.tick(DEMO_TICK_DT)
	_refresh()


## Acceptance installation, kitchen socket k1 opened in the detail with the multimeter on L and N.
func _build_detail_multimeter() -> void:
	var ids: Dictionary = _acceptance_ids(false)
	ctl.open_detail(ids["k1"])
	detail.refresh()
	detail.set_mode(DetailController.DetailMode.VOLTMETER)
	detail.dc.probe(ids["k1"] + "/L")
	detail.dc.probe(ids["k1"] + "/N")
	_refresh()


## Acceptance installation, kitchen socket k1 in the detail with the loop impedance L-PE measured.
func _build_detail_revision() -> void:
	var ids: Dictionary = _acceptance_ids(false)
	ctl.open_detail(ids["k1"])
	detail.refresh()
	detail.set_mode(DetailController.DetailMode.REVISION)
	detail.dc.set_revision_test(DetailController.RevisionTest.LOOP)
	detail.dc.probe(ids["k1"] + "/L")
	detail.dc.probe(ids["k1"] + "/PE")
	_refresh()


## Acceptance installation, kettle and heater on, clamp meter around the kitchen feed cable.
func _build_plan_clamp() -> void:
	_acceptance_ids()
	ctl.set_tool(EditorTool.Tool.CLAMP)
	ctl.click(Vector2(3.2, 2.0))  # on the kitchen feed (AcceptanceBuilder.KITCHEN_FEED_PATH)
	if ctl.reading.is_empty():
		push_error("plan_clamp: no cable under the clamp")
	_refresh()


## Acceptance installation with B10 switched off: light inspector with the diagnosis shown.
func _build_diagnose() -> void:
	var ids: Dictionary = _acceptance_ids()
	ctl.toggle_din("b10_1")
	for i: int in DEMO_TICKS:
		ctl.tick(DEMO_TICK_DT)
	ctl.selected = ids["light"]
	_refresh()
	inspector.diagnose()
	_refresh()


## Acceptance build with the hallway light on and (with `appliances`) kettle and heater running.
func _acceptance_ids(appliances: bool = true) -> Dictionary:
	var ids: Dictionary = AcceptanceBuilder.new(ctl).build_all()
	if not ids["ok"]:
		push_error("acceptance build: " + ctl.message)
	if appliances:
		ctl.set_appliance(ids["k1"], "kettle")
		ctl.set_appliance(ids["k2"], "heater")
	ctl.tick(DEMO_TICK_DT)
	if not ctl.device_state(ids["light"])["lit"]:
		ctl.toggle_switch(ids["s1"])
	ctl.set_tool(EditorTool.Tool.HAND)
	for i: int in DEMO_TICKS:
		ctl.tick(DEMO_TICK_DT)
	return ids


func _take_screenshot_and_quit(shot_name: String) -> void:
	await get_tree().create_timer(1.0).timeout
	var path: String = "user://%s.png" % shot_name
	get_viewport().get_texture().get_image().save_png(path)
	DirAccess.remove_absolute(SHOT_PROGRESS_PATH)
	DirAccess.remove_absolute(SHOT_FREE_BUILD_PATH)
	print("SCREENSHOT ", ProjectSettings.globalize_path(path))
	get_tree().quit()
