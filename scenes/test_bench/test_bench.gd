extends Control
## Testovací stůl: předem zapojená mini-instalace (rozvodnice, chodba, kuchyň).
## Slouží k ověření, že se simulace chová jako reálná elektrika. Texty jsou zatím natvrdo česky.

const LIGHT_SECTION := 1.5
const LIGHT_LENGTH := 15.0
const KITCHEN_SECTION := 2.5
const KITCHEN_LENGTH := 12.0
const LEAK_OHMS := 2000.0
const UI_FONT_SIZE := 22
const UI_TITLE_SIZE := 28
const UI_BUTTON_HEIGHT := 48

var circuit: Circuit
var sim: Simulator
var speed: float = 1.0
var paused: bool = false

var main_sw: SwitchElement
var rcd: Rcd
var b10: Breaker
var b16: Breaker
var s1: SwitchElement
var cross: SwitchElement
var s2: SwitchElement
var lamp: Load
var kitchen_l: Conductor
var appliances: Array[Load] = []
var fault_on: bool = false
var short_on: bool = false

var log_label: RichTextLabel
var lamp_rect: ColorRect
var labels: Dictionary = {}
var bars: Dictionary = {}
var buttons: Dictionary = {}


func _ready() -> void:
	_build_circuit()
	sim = Simulator.new(circuit)
	_build_ui()
	_log("Instalace připravena. Zapni spotřebiče, přepínej vypínače, zkoušej poruchy.")
	_handle_events(sim.step(0.0))
	_refresh()
	var args := OS.get_cmdline_user_args()
	if args.has("--demo"):
		_run_demo()
	elif args.has("--shot"):
		_take_screenshot_and_quit()


func _process(delta: float) -> void:
	if not paused:
		_handle_events(sim.step(delta * speed))
	_refresh()


# --- obvod -----------------------------------------------------------------

func _build_circuit() -> void:
	circuit = Circuit.new()
	var grid := GridSource.new("g")
	circuit.add(grid)

	# Rozvodnice, TN-C-S: PEN se dělí na PE a N.
	main_sw = SwitchElement.new("hv", SwitchElement.Kind.SINGLE_1)
	main_sw.state[0] = true
	circuit.add(main_sw)
	rcd = Rcd.new("fi", 40.0, 0.030)
	circuit.add(rcd)
	b10 = Breaker.new("B10", 10.0)
	circuit.add(b10)
	b16 = Breaker.new("B16", 16.0)
	circuit.add(b16)
	circuit.connect_terminals("g.L", main_sw.terminal("L"))
	circuit.connect_terminals(main_sw.terminal("1"), "fi.L_in")
	circuit.connect_terminals("g.PEN", "PE")
	circuit.connect_terminals("g.PEN", "fi.N_in")
	circuit.connect_terminals("fi.N_out", "N")
	circuit.connect_terminals("fi.L_out", "B10.in")
	circuit.connect_terminals("fi.L_out", "B16.in")

	# Chodba: světlo ze tří míst (řazení 6 + 7 + 6).
	circuit.add(Conductor.new("kabel_chodba_L", "B10.out", "ch.L", LIGHT_SECTION, LIGHT_LENGTH))
	circuit.add(Conductor.new("kabel_chodba_N", "ch.N", "N", LIGHT_SECTION, LIGHT_LENGTH))
	s1 = SwitchElement.new("s1", SwitchElement.Kind.STAIR_6)
	cross = SwitchElement.new("x", SwitchElement.Kind.CROSS_7)
	s2 = SwitchElement.new("s2", SwitchElement.Kind.STAIR_6)
	circuit.add(s1)
	circuit.add(cross)
	circuit.add(s2)
	circuit.connect_terminals("ch.L", s1.terminal("C"))
	circuit.connect_terminals(s1.terminal("1"), cross.terminal("A1"))
	circuit.connect_terminals(s1.terminal("2"), cross.terminal("A2"))
	circuit.connect_terminals(cross.terminal("B1"), s2.terminal("1"))
	circuit.connect_terminals(cross.terminal("B2"), s2.terminal("2"))
	circuit.connect_terminals(s2.terminal("C"), "lamp.L")
	lamp = Load.new("svetlo", "lamp.L", "ch.N", 60.0)
	circuit.add(lamp)

	# Kuchyň: zásuvkový okruh 3×2,5.
	kitchen_l = Conductor.new("kabel_kuchyn_L", "B16.out", "zas.L", KITCHEN_SECTION, KITCHEN_LENGTH)
	circuit.add(kitchen_l)
	circuit.add(Conductor.new("kabel_kuchyn_N", "zas.N", "N", KITCHEN_SECTION, KITCHEN_LENGTH))
	circuit.add(Conductor.new("kabel_kuchyn_PE", "zas.PE", "PE", KITCHEN_SECTION, KITCHEN_LENGTH))
	for spec: Array in [["konvice", 2200.0], ["primotop", 2000.0], ["pracka", 2200.0]]:
		var load := Load.new(spec[0], "zas.L", "zas.N", spec[1])
		load.on = false
		circuit.add(load)
		appliances.append(load)


func _set_fault(enabled: bool) -> void:
	fault_on = enabled
	if enabled:
		circuit.add(Resistor.new("porucha_pracky", "zas.L", "zas.PE", LEAK_OHMS))
		_log("Vadná pračka zapojena: izolace prorazila na kostru (%d Ω mezi fází a PE)." % int(LEAK_OHMS))
	else:
		circuit.remove("porucha_pracky")
		_log("Vadná pračka odpojena.")
	sim.mark_dirty()


func _set_short(enabled: bool) -> void:
	short_on = enabled
	if enabled:
		circuit.add(Resistor.new("zkrat", "zas.L", "zas.N", 0.0))
		_log("Zkrat v zásuvce: fáze spojená přímo s nulákem.")
	else:
		circuit.remove("zkrat")
		_log("Zkrat odstraněn.")
	sim.mark_dirty()


# --- UI --------------------------------------------------------------------

func _build_ui() -> void:
	var t := Theme.new()
	t.default_font_size = UI_FONT_SIZE
	t.set_constant("separation", "VBoxContainer", 10)
	theme = t
	_fit_to_viewport()
	get_viewport().size_changed.connect(_fit_to_viewport)

	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.12, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	root.offset_left = 12
	root.offset_top = 12
	root.offset_right = -12
	root.offset_bottom = -12
	add_child(root)

	var panel_board := _panel(root, "Rozvodnice")
	_toggle_button(panel_board, "hv", func() -> void: main_sw.toggle(); sim.mark_dirty())
	_toggle_button(panel_board, "fi", func() -> void: _toggle_protection_rcd())
	_action_button(panel_board, "Chránič: TEST", func() -> void: rcd.test_button(); sim.mark_dirty(); _log("Stisknuto TEST na chrániči."))
	_value_label(panel_board, "fi_res")
	_breaker_widgets(panel_board, "B10")
	_breaker_widgets(panel_board, "B16")

	var panel_hall := _panel(root, "Chodba (světlo ze 3 míst)")
	_action_button(panel_hall, "Vypínač u vchodu (řaz. 6)", func() -> void: s1.toggle(); sim.mark_dirty())
	_action_button(panel_hall, "Vypínač uprostřed (řaz. 7)", func() -> void: cross.toggle(); sim.mark_dirty())
	_action_button(panel_hall, "Vypínač u schodů (řaz. 6)", func() -> void: s2.toggle(); sim.mark_dirty())
	lamp_rect = ColorRect.new()
	lamp_rect.custom_minimum_size = Vector2(0, 90)
	panel_hall.add_child(lamp_rect)
	_value_label(panel_hall, "lamp")
	_action_button(panel_hall, "Sáhnout na svorku světla", func() -> void: _touch("lamp.L", "svorku světla"))

	var panel_kitchen := _panel(root, "Kuchyň (zásuvky, B16)")
	for load in appliances:
		var l := load
		_check_button(panel_kitchen, _nice(l.id), func(on: bool) -> void: l.on = on; sim.mark_dirty())
	_check_button(panel_kitchen, "Vadná pračka (průraz na kostru)", func(on: bool) -> void: _set_fault(on))
	_check_button(panel_kitchen, "Zkrat v zásuvce", func(on: bool) -> void: _set_short(on))
	_action_button(panel_kitchen, "Sáhnout na fázi v zásuvce", func() -> void: _touch("zas.L", "fázi v zásuvce"))
	_value_label(panel_kitchen, "zas_u")
	_value_label(panel_kitchen, "kab_i")
	_value_label(panel_kitchen, "kab_drop")
	_value_label(panel_kitchen, "kab_heat_lbl")
	bars["kab_heat"] = _bar(panel_kitchen)

	var panel_log := _panel(root, "Čas a události")
	var speed_row := HBoxContainer.new()
	panel_log.add_child(speed_row)
	_small_button(speed_row, "Pauza", func() -> void: paused = not paused)
	for s: float in [1.0, 10.0, 100.0]:
		var sv := s
		_small_button(speed_row, "%d×" % int(sv), func() -> void: speed = sv; paused = false)
	_value_label(panel_log, "time")
	log_label = RichTextLabel.new()
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_label.scroll_following = true
	log_label.bbcode_enabled = true
	panel_log.add_child(log_label)


func _fit_to_viewport() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func _panel(parent: Control, title: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(pc)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	pc.add_child(box)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", UI_TITLE_SIZE)
	box.add_child(t)
	return box


func _toggle_button(parent: Control, key: String, cb: Callable) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, UI_BUTTON_HEIGHT)
	b.pressed.connect(cb)
	parent.add_child(b)
	buttons[key] = b


func _action_button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, UI_BUTTON_HEIGHT)
	b.pressed.connect(cb)
	parent.add_child(b)


func _small_button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)


func _check_button(parent: Control, text: String, cb: Callable) -> void:
	var c := CheckButton.new()
	c.text = text
	c.custom_minimum_size = Vector2(0, UI_BUTTON_HEIGHT)
	c.toggled.connect(cb)
	parent.add_child(c)


func _value_label(parent: Control, key: String) -> void:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	labels[key] = l


func _bar(parent: Control) -> ProgressBar:
	var p := ProgressBar.new()
	p.min_value = 0.0
	p.max_value = 100.0
	p.custom_minimum_size = Vector2(0, 24)
	parent.add_child(p)
	return p


func _breaker_widgets(parent: Control, id: String) -> void:
	var br := circuit.get_element(id) as Breaker
	_toggle_button(parent, id, func() -> void: _toggle_breaker(br))
	_value_label(parent, id + "_i")
	bars[id] = _bar(parent)


func _toggle_breaker(br: Breaker) -> void:
	if br.closed:
		br.trip()
		_log("Jistič %s ručně vypnut." % br.id)
	else:
		br.reclose()
		_log("Jistič %s zapnut." % br.id)
	sim.mark_dirty()


func _toggle_protection_rcd() -> void:
	if rcd.closed:
		rcd.trip()
		_log("Chránič ručně vypnut.")
	else:
		rcd.reclose()
		_log("Chránič zapnut.")
	sim.mark_dirty()


func _touch(terminal: String, what: String) -> void:
	var ev := sim.touch(terminal)
	if ev == null:
		_log("Sáhl jsi na %s. Nic — bez napětí. Takhle to má být: vypnout, zajistit, ověřit zkoušečkou." % what)
	else:
		_handle_events([ev])


# --- obnova a události -----------------------------------------------------

func _refresh() -> void:
	(buttons["hv"] as Button).text = "Hlavní vypínač: %s" % _onoff(main_sw.state[0])
	(buttons["fi"] as Button).text = "Chránič 40 A / 30 mA: %s" % _onoff(rcd.closed)
	(labels["fi_res"] as Label).text = "Unikající proud: %.1f mA" % (rcd.residual * 1000.0)
	for br: Breaker in [b10, b16]:
		(buttons[br.id] as Button).text = "Jistič %s: %s" % [br.id, _onoff(br.closed)]
		(labels[br.id + "_i"] as Label).text = "Proud %.1f A, oteplení %d %%" % [br.current, int(br.heat_ratio() * 100.0)]
		(bars[br.id] as ProgressBar).value = clampf(br.heat_ratio() * 100.0, 0.0, 100.0)

	var lit := lamp.current > 0.05
	lamp_rect.color = Color(1.0, 0.85, 0.3) if lit else Color(0.25, 0.25, 0.28)
	(labels["lamp"] as Label).text = "Světlo: %s" % ("svítí" if lit else "nesvítí")

	var sol := sim.solution
	var u := sol.voltage_between("zas.L", "zas.N") if sol != null else 0.0
	(labels["zas_u"] as Label).text = "Napětí v zásuvce: %.1f V" % u
	(labels["kab_i"] as Label).text = "Proud kabelem 2,5 mm²: %.1f A (dovoleno %.0f A)" % [kitchen_l.current, kitchen_l.iz()]
	var drop := 230.0 - u if kitchen_l.current > 0.01 else 0.0
	(labels["kab_drop"] as Label).text = "Úbytek napětí: %.1f V (%.1f %%)" % [drop, drop / 230.0 * 100.0]
	var cable_ratio := kitchen_l.heat / SimConstants.CABLE_THERMAL_H
	(labels["kab_heat_lbl"] as Label).text = "Oteplení kabelu: %d %%" % int(cable_ratio * 100.0)
	(bars["kab_heat"] as ProgressBar).value = clampf(cable_ratio * 100.0, 0.0, 100.0)

	var state := "pauza" if paused else "%d×" % int(speed)
	(labels["time"] as Label).text = "Čas: %s (%s)" % [_fmt_time(sim.time), state]


func _handle_events(events: Array) -> void:
	for e: SimEvent in events:
		_log(_explain(e))


func _explain(e: SimEvent) -> String:
	match e.type:
		SimEvent.Type.BREAKER_MAGNETIC_TRIP:
			return "[color=orange]Jistič %s vypadl okamžitě[/color] při %.0f A. Magnetická spoušť jističe B reaguje na proud nad 5× jmenovitý — typicky zkrat." % [e.element_id, e.value]
		SimEvent.Type.BREAKER_THERMAL_TRIP:
			return "[color=orange]Jistič %s vypadl přetížením[/color] v čase %s při %.1f A. Tepelná spoušť hlídá dlouhodobý proud nad 1,13× jmenovitý; čím větší přetížení, tím dřív vypadne." % [e.element_id, _fmt_time(e.time), e.value]
		SimEvent.Type.RCD_TRIP:
			return "[color=orange]Chránič vybavil[/color]: unikající proud %.0f mA (limit 30 mA). Část proudu se nevrací nulákem, ale teče jinudy — přes PE nebo přes člověka." % (e.value * 1000.0)
		SimEvent.Type.SHOCK:
			if e.severe:
				return "[color=red]RÁNA![/color] Tělem prošlo %.0f mA. Nad 30 mA hrozí zástava srdce. Před prací vypni jistič a ověř beznapětí zkoušečkou." % (e.value * 1000.0)
			return "[color=yellow]Kopla tě elektřina[/color]: %.0f mA tělem. Nepříjemné, ale pod hranicí 30 mA." % (e.value * 1000.0)
		SimEvent.Type.CABLE_OVERLOAD:
			return "[color=yellow]Kabel %s je přetížený[/color]: %.1f A nad jeho dovolený proud. Hřeje se." % [e.element_id, e.value]
		SimEvent.Type.CABLE_DAMAGED:
			return "[color=red]Kabel %s se přehřál[/color] a poškodil izolaci. V reálu hrozí požár — jistič měl být menší nebo kabel silnější." % e.element_id
	return "Událost %s" % str(e.type)


func _log(text: String) -> void:
	if log_label != null:
		log_label.append_text("[%s] %s\n" % [_fmt_time(sim.time if sim != null else 0.0), text])


func _onoff(on: bool) -> String:
	return "ZAP" if on else "VYP"


func _nice(id: String) -> String:
	match id:
		"konvice": return "Rychlovarná konvice 2200 W"
		"primotop": return "Přímotop 2000 W"
		"pracka": return "Pračka 2200 W"
	return id


func _fmt_time(t: float) -> String:
	var s := int(t)
	return "%d:%02d" % [s / 60, s % 60]


func _take_screenshot_and_quit() -> void:
	await get_tree().create_timer(1.0).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png("user://test_bench.png")
	print("SCREENSHOT ", ProjectSettings.globalize_path("user://test_bench.png"))
	get_tree().quit()


## Automatická prohlídka scénářů (spuštění s argumentem -- --demo). Vypíše záznam událostí a skončí.
func _run_demo() -> void:
	paused = true
	_log("DEMO: světlo svítí? %s" % str(lamp.current > 0.05))
	s1.toggle(); sim.mark_dirty(); _handle_events(sim.step(0.0))
	_log("DEMO: po přepnutí u vchodu svítí? %s" % str(lamp.current > 0.05))
	cross.toggle(); sim.mark_dirty(); _handle_events(sim.step(0.0))
	_log("DEMO: po přepnutí křížového svítí? %s" % str(lamp.current > 0.05))
	appliances[0].on = true; appliances[1].on = true; sim.mark_dirty()
	_handle_events(sim.step(0.0))
	_log("DEMO: konvice + přímotop: %.1f A, U zásuvky %.1f V" % [b16.current, sim.solution.voltage_between("zas.L", "zas.N")])
	_handle_events(sim.step(600.0))
	_log("DEMO: po 10 min B16 zap? %s" % str(b16.closed))
	appliances[2].on = true; sim.mark_dirty()
	_handle_events(sim.step(0.0))
	_log("DEMO: + pračka: %.1f A" % b16.current)
	_handle_events(sim.step(600.0))
	for l in appliances: l.on = false
	b16.reclose(); sim.mark_dirty(); _handle_events(sim.step(0.0))
	_set_fault(true); _handle_events(sim.step(0.1))
	_set_fault(false); rcd.reclose(); b16.reclose(); sim.mark_dirty(); _handle_events(sim.step(0.0))
	_set_short(true); _handle_events(sim.step(0.1))
	_set_short(false); b16.reclose(); sim.mark_dirty(); _handle_events(sim.step(0.0))
	_touch("zas.L", "fázi v zásuvce")
	_handle_events(sim.step(0.0))
	rcd.reclose(); b16.trip(); sim.mark_dirty(); _handle_events(sim.step(0.0))
	_touch("zas.L", "fázi v zásuvce")
	print(log_label.get_parsed_text())
	get_tree().quit()
