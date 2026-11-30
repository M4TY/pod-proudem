extends PanelContainer
## Right panel: what is selected, its price and live values; installation price at the bottom.

const TITLE_SIZE: int = 28
const BUTTON_HEIGHT: int = 48
const COL_MUTED := Color(0.68, 0.7, 0.74)
const COL_ON := Color(0.45, 0.9, 0.5)
const COL_OFF := Color(1.0, 0.6, 0.35)
const COL_WORKS := Color(0.45, 0.9, 0.5)
const COL_FAULT := Color(1.0, 0.62, 0.25)
const VERDICT_SIZE: int = 24
const REASON_SIZE: int = 20
const DIAG_REFRESH_MS: int = 250  # a shown diagnosis is re-checked this often

var ctl: EditorController
var _content: VBoxContainer
var _price: Label
var _built_key: String = "?"
var _live: Array[Dictionary] = []  # {node: Control, fn: Callable} refreshed every frame
var _diag_box: VBoxContainer = null  # "Proč to nefunguje?" results of the selected light/socket
var _diag_for: String = ""  # device whose diagnosis is shown ("" = none)
var _diag_sig: int = 0  # ctl.state_signature() the shown diagnosis was made for
var _diag_checked_ms: int = 0


func setup(ctl_: EditorController) -> void:
	ctl = ctl_
	custom_minimum_size = Vector2(330, 0)  # fits next to the plan on a laptop (1600 px logical)
	var outer: VBoxContainer = VBoxContainer.new()
	add_child(outer)
	_content = VBoxContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	outer.add_child(_content)
	outer.add_child(HSeparator.new())
	_price = Label.new()
	_price.add_theme_font_size_override("font_size", TITLE_SIZE)
	_price.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # never wider than the column (laptop screens)
	outer.add_child(_price)


func refresh() -> void:
	var key: String = "%s:%d:%s" % [ctl.selected, ctl.inst.revision, ctl.plan_mode]
	if key != _built_key:
		_built_key = key
		_rebuild()
	for item: Dictionary in _live:
		(item["fn"] as Callable).call(item["node"])
	_recheck_diagnosis()
	_price.text = tr("Cena instalace: %s Kč") % _money(ctl.inst.total_price())


func _build_plan_help() -> void:
	var title: Label = _label(tr("Malování půdorysu"))
	title.add_theme_font_size_override("font_size", 26)
	for line: String in [
		tr("Místnost: klikni na roh a pak na protější roh."),
		tr("Dveře: klikni na zeď, zeleně lze vložit."),
		tr("Přejmenovat: klikni do místnosti."),
		tr("Smazat: klikni na dveře nebo do místnosti."),
		tr("Hotovo: zpět ke stavbě."),
	]:
		var l: Label = _label(line)
		l.add_theme_color_override("font_color", COL_MUTED)


func _rebuild() -> void:
	for ch: Node in _content.get_children():
		ch.queue_free()
	_live.clear()
	_diag_box = null
	if ctl.plan_mode:
		_build_plan_help()
		return
	var sel: String = ctl.selected
	if sel != _diag_for:
		_diag_for = ""  # results stay only while the same device is selected
	if ctl.inst.devices.has(sel):
		_build_device(ctl.inst.devices[sel])
	elif ctl.inst.cables.has(sel):
		_build_cable(ctl.inst.cables[sel])
	else:
		var hint: Label = _label(tr("Vyber prvek nástrojem Ruka"))
		hint.add_theme_color_override("font_color", COL_MUTED)


# ---- devices ----

func _build_device(d: PlacedDevice) -> void:
	var spec: Dictionary = Catalog.device(d.type_id)
	var title: String = tr("Rozvodnice") if d.id == Installation.PANEL_ID else CircuitBuilder.display_name(ctl.inst, d.id)
	_title(title)
	_muted(str(spec["name"]))
	if d.id != Installation.PANEL_ID:
		_muted(tr("Cena: %s Kč") % _money(float(spec["price"])))
	var id: String = d.id
	match d.type_id:
		"light":
			_live_label(func(l: Label) -> void:
				var st: Dictionary = ctl.device_state(id)
				var lit: bool = bool(st.get("lit", false))
				l.text = tr("Svítí") if lit else tr("Nesvítí")
				_set_color(l, "font_color", COL_ON if lit else COL_MUTED))
			_live_label(func(l: Label) -> void:
				var st: Dictionary = ctl.device_state(id)
				l.text = "" if ctl.hardcore else tr("Napětí: %s V   Proud: %s A") % [_num(float(st.get("voltage", 0.0)), 0), _num(float(st.get("current", 0.0)), 2)])
		"boiler":
			_live_label(func(l: Label) -> void:
				var st: Dictionary = ctl.device_state(id)
				var heats: bool = float(st.get("current", 0.0)) > SimConstants.LIGHT_LIT_CURRENT
				l.text = tr("Topí") if heats else tr("Netopí")
				_set_color(l, "font_color", COL_ON if heats else COL_MUTED))
			_live_label(func(l: Label) -> void:
				var st: Dictionary = ctl.device_state(id)
				l.text = "" if ctl.hardcore else tr("Napětí: %s V   Proud: %s A") % [_num(float(st.get("voltage", 0.0)), 0), _num(float(st.get("current", 0.0)), 2)])
			_hint(tr("Bojler je připojený napevno a topí pořád, dokud má napětí."))
		"socket", "socket_outdoor":
			_live_label(func(l: Label) -> void:
				l.text = "" if ctl.hardcore else tr("Napětí: %s V") % _num(float(ctl.device_state(id).get("voltage", 0.0)), 0))
			_label(tr("Spotřebič:"))
			_appliance_picker(d)
			if not d.appliance.is_empty():
				_live_label(func(l: Label) -> void:
					var st: Dictionary = ctl.device_state(id)
					var on: bool = bool(st.get("appliance_on", false))
					l.text = (tr("Zapnutý") if ctl.hardcore else tr("Zapnutý, odebírá %s A") % _num(float(st.get("current", 0.0)), 1)) if on else tr("Vypnutý")
					_set_color(l, "font_color", COL_ON if on else COL_MUTED))
				_hint(tr("Klikni Rukou na zásuvku = zapnout / vypnout spotřebič."))
		"junction_box":
			_label(tr("Svorek WAGO: %d") % d.wagos.size())
		"panel", "subpanel":
			_build_panel(d)
	if d.type_id == "switch_5":
		for gang: int in 2:
			var g: int = gang
			var b: Button = _button("")
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.pressed.connect(func() -> void: ctl.toggle_switch(id, g))
			_live.append({"node": b, "fn": func(btn: Button) -> void:
				var sw: SwitchElement = ctl.sim.circuit.get_element(id) as SwitchElement
				var on: bool = sw != null and g < sw.state.size() and sw.state[g]
				btn.text = tr("Klapka %d: %s") % [g + 1, tr("ZAP") if on else tr("VYP")]
				_set_color(btn, "font_color", COL_ON if on else COL_OFF)
				_set_color(btn, "font_hover_color", COL_ON if on else COL_OFF)})
	if d.type_id.begins_with("switch"):
		_hint(tr("Klikni Rukou na vypínač = přepnout."))
	if d.type_id == "button":
		var press: Button = _button(tr("Stisknout"))
		press.pressed.connect(func() -> void: ctl.press_button(id))
		_hint(tr("Tlačítko sepne jen na okamžik. Samo nic nerozsvítí — ovládá schodišťový automat nebo impulzní relé v rozvaděči."))
	if (d.type_id == "light" or Catalog.is_socket(d.type_id)) and not ctl.hardcore:  # no hints in hardcore
		var why: Button = _button(tr("Proč to nefunguje?"))
		why.pressed.connect(diagnose)
		_diag_box = VBoxContainer.new()
		_diag_box.add_theme_constant_override("separation", 4)
		_content.add_child(_diag_box)
		if _diag_for == id:
			_fill_diagnosis()
	if d.type_id in ["light", "socket", "socket_outdoor", "boiler", "button", "junction_box"] or d.type_id.begins_with("switch"):
		var feeders: Array[String] = Diagnostics.breakers_of(ctl, id)
		if feeders.is_empty():
			_label(tr("Okruh: nenapojeno na jistič"))
		else:
			_label(tr("Okruh: %s") % CircuitBuilder.display_name(ctl.inst, feeders[0]))
			_circuit_button(feeders[0])
	if d.type_id in ["junction_box", "socket", "socket_outdoor", "boiler", "button", "light", "panel", "subpanel"] or d.type_id.begins_with("switch"):
		var b: Button = _button(tr("Otevřít detail"))
		b.pressed.connect(func() -> void: ctl.open_detail(id))
		_hint(tr("(nebo dvojklik na prvek)"))


## Runs Diagnostics.explain on the selected light/socket and shows the sentences (pressing the
## button again measures afresh).
func diagnose() -> void:
	refresh()
	if _diag_box == null:
		return
	_diag_for = ctl.selected
	_fill_diagnosis()


## A shown diagnosis follows the circuit: toggles, trips and appliances do not bump the model
## revision, so the state signature is compared on a short timer and the sentences redone on change.
func _recheck_diagnosis() -> void:
	if _diag_for.is_empty() or _diag_box == null:
		return
	var now: int = Time.get_ticks_msec()
	if now - _diag_checked_ms < DIAG_REFRESH_MS:
		return
	_diag_checked_ms = now
	if ctl.state_signature() != _diag_sig:
		_fill_diagnosis()


func _fill_diagnosis() -> void:
	_diag_sig = ctl.state_signature()
	for ch: Node in _diag_box.get_children():
		ch.queue_free()
	var lines: Array[String] = Diagnostics.explain(ctl, _diag_for)
	if lines.is_empty():
		return
	var works: bool = lines[0] == tr("Funguje.")
	var col: Color = COL_WORKS if works else COL_FAULT
	var verdict: Label = _wrapped(lines[0], VERDICT_SIZE, col)
	var bold: FontVariation = FontVariation.new()
	bold.base_font = get_theme_default_font()
	bold.variation_embolden = 0.9
	verdict.add_theme_font_override("font", bold)
	for i: int in range(1, lines.size()):
		_wrapped("•  " + lines[i], REASON_SIZE, col)


func _wrapped(text: String, fs: int, col: Color) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	_diag_box.add_child(l)
	return l


func _appliance_picker(d: PlacedDevice) -> void:
	var ob: OptionButton = OptionButton.new()
	ob.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	ob.clip_text = true  # long appliance names must not widen the column
	ob.focus_mode = Control.FOCUS_NONE
	var ids: Array[String] = [""]
	ob.add_item(tr("— nic —"))
	for app: String in ["kettle", "heater", "washer", "lamp", "washer_faulty"]:
		var spec: Dictionary = Catalog.appliance(app)
		ob.add_item("%s (%s W)" % [spec["name"], _num(float(spec["power"]), 0)])
		ids.append(app)
	ob.selected = ids.find(d.appliance)
	var id: String = d.id
	ob.item_selected.connect(func(i: int) -> void: ctl.set_appliance(id, ids[i]))
	_content.add_child(ob)


func _build_panel(d: PlacedDevice) -> void:
	if d.id == Installation.PANEL_ID:  # the meter sits at the main panel
		_live_label(func(l: Label) -> void: l.text = ctl.meter_text())
	if d.din.is_empty():
		_hint(tr("Rozvodnice je zatím prázdná. Přístroje se vkládají v detailu."))
		return
	_label(tr("Přístroje (klikni = zapnout / vypnout):"))
	for dn: Dictionary in d.din:
		var din_id: String = dn["id"]
		var din_name: String = str(Catalog.din(dn["type"])["name"])
		if str(Catalog.din(dn["type"]).get("kind", "")) == "spd":  # nothing to switch
			_muted(din_name)
			continue
		var b: Button = _button("")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void: ctl.toggle_din(din_id))
		if str(Catalog.din(dn["type"]).get("kind", "")) in ["breaker", "rcbo"]:
			_circuit_button(din_id)
		_live.append({"node": b, "fn": func(btn: Button) -> void:
			var st: Dictionary = ctl.device_state(din_id)
			var closed: bool = bool(st.get("closed", false))
			var txt: String = "%s: %s" % [din_name, tr("ZAP") if closed else tr("VYP")]
			if closed and st.has("current") and not ctl.hardcore:
				txt += "  %s A" % _num(float(st["current"]), 1)
			btn.text = txt
			_set_color(btn, "font_color", COL_ON if closed else COL_OFF)
			_set_color(btn, "font_hover_color", COL_ON if closed else COL_OFF)})


## "Ukázat okruh" toggle for a breaker; looks pressed while that breaker is highlighted.
func _circuit_button(din_id: String) -> void:
	var b: Button = _button(tr("Ukázat okruh"))
	b.toggle_mode = true
	b.pressed.connect(func() -> void:
		ctl.highlight_breaker = "" if ctl.highlight_breaker == din_id else din_id)
	_live.append({"node": b, "fn": func(btn: Button) -> void:
		btn.set_pressed_no_signal(ctl.highlight_breaker == din_id)})


# ---- cables ----

func _build_cable(c: Cable) -> void:
	var spec: Dictionary = Catalog.cable(c.type_id)
	_title(CircuitBuilder.display_name(ctl.inst, c.wire_ids[0]) if not c.wire_ids.is_empty() else c.id)
	_muted(str(spec["name"]))
	var length: float = c.length(ctl.inst)
	_muted(tr("Délka: %s m   Cena: %s Kč") % [_num(length, 1), _money(length * float(spec["price_per_m"]))])
	var cid: String = c.id
	_live_label(func(l: Label) -> void:
		var texts: Array[String] = [tr("Bez napětí"), tr("Pod napětím"), tr("Hřeje se"), tr("Přetížený / poškozený")]
		var st: int = ctl.cable_state(cid)
		if ctl.hardcore:  # hardcore: a cable never says whether it is live
			l.text = ""
			return
		l.text = texts[st]
		_set_color(l, "font_color", [COL_MUTED, COL_ON, COL_OFF, Color(1.0, 0.35, 0.3)][st]))
	_live_label(func(l: Label) -> void:
		var cur: float = 0.0
		var iz: float = 0.0
		for wid: String in (ctl.inst.cables[cid] as Cable).wire_ids:
			var w: Conductor = ctl.sim.circuit.get_element(wid) as Conductor
			if w != null:
				cur = maxf(cur, w.current)
				iz = w.iz()
		l.text = tr("Smí max. %s A") % _num(iz, 0) if ctl.hardcore else tr("Proud: %s A (smí max. %s A)") % [_num(cur, 1), _num(iz, 0)])
	var wiring: Dictionary = ctl.cable_wiring(cid)
	var from_name: String = _device_name(c.from_device)
	var to_name: String = _device_name(c.to_device)
	var status: Label = _label(tr("Žíly zapojené: u %s %d/%d, u %s %d/%d") % [
		from_name, int(wiring["from_connected"]), int(wiring["from_total"]),
		to_name, int(wiring["to_connected"]), int(wiring["to_total"])])
	if ctl.cable_needs_wiring(cid):
		status.add_theme_color_override("font_color", COL_OFF)
	for end: Array in [[c.from_device, from_name], [c.to_device, to_name]]:
		var dev: String = end[0]
		var b: Button = _button(tr("Zapojit u %s") % end[1])
		b.pressed.connect(func() -> void: ctl.open_detail(dev))


func _device_name(id: String) -> String:
	if id == Installation.PANEL_ID:
		return tr("Rozvodnice")
	var name: String = CircuitBuilder.display_name(ctl.inst, id)
	if name == id:
		name = str(Catalog.device((ctl.inst.devices[id] as PlacedDevice).type_id).get("name", id))
	return name


# ---- widgets ----

func _label(text: String) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(l)
	return l


func _title(text: String) -> void:
	var l: Label = _label(text)
	l.add_theme_font_size_override("font_size", TITLE_SIZE)


func _muted(text: String) -> void:
	_label(text).add_theme_color_override("font_color", COL_MUTED)


func _hint(text: String) -> void:
	var l: Label = _label(text)
	l.add_theme_color_override("font_color", COL_MUTED)
	l.add_theme_font_size_override("font_size", 18)


func _live_label(fn: Callable) -> void:
	_live.append({"node": _label(""), "fn": fn})


func _button(text: String) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	b.focus_mode = Control.FOCUS_NONE
	_content.add_child(b)
	return b


static func _num(v: float, decimals: int) -> String:
	return (("%." + str(decimals) + "f") % v).replace(".", ",")


static func _money(v: float) -> String:
	var s: String = str(int(roundf(v)))
	var out: String = ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


## Sets a theme colour override only when it differs (avoids a theme update every frame).
static func _set_color(c: Control, prop: StringName, col: Color) -> void:
	if not c.has_theme_color_override(prop) or c.get_theme_color(prop) != col:
		c.add_theme_color_override(prop, col)
