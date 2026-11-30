class_name JobChecker
extends RefCounted
## Checks an installation against a job: a checklist of requirement items followed by the safety
## items that run for every job. Everything is measured on copies; the player's installation,
## switch states, meter and event log are never touched.

const ROOM_TOLERANCE: float = 0.05  # m, devices on a wall belong to the rooms next to it
const STEP: float = 0.5  # s, simulation step of the runs
const STRESS_SECONDS: float = 10.0
const SETTLE: float = 0.05  # s, re-solve after toggling a switch
const MAX_RELEVANT: int = 8  # switch gangs that influence one light; all 2^n combinations are tried
const LIVE_VOLTAGE: float = 200.0  # V, a socket below this is dead
const KETTLE_MIN_CURRENT: float = 5.0  # A, a running 2200 W kettle draws about 9.6 A
const KITCHEN: String = "Kuchyň"
const LIVE_OFF_VOLTAGE: float = 50.0  # V, a switched-off light whose L reads more than this against PE


static func stars_for(cost: float, budget: float) -> int:
	if cost <= budget:
		return 3
	if cost <= 1.25 * budget:
		return 2
	return 1


## {"passed", "safe", "items": [{text, ok, why, safety}], "cost", "budget", "stars", "earned"}.
static func evaluate(inst: Installation, job_id: String) -> Dictionary:
	var job: Dictionary = JobCatalog.job(job_id)
	var items: Array[Dictionary] = []
	var cost: float = inst.total_price() if inst != null else 0.0
	if job.is_empty() or inst == null:
		items.append(_item(_t("Zakázka není známá."), false, _t("Tuto zakázku nelze zkontrolovat."), false))
		return _result(items, cost, 0.0, 0.0)
	var probe: EditorController = _fresh(inst)
	if probe == null:
		items.append(_item(_t("Instalaci nelze zkontrolovat."), false, _t("Instalace je poškozená."), false))
		return _result(items, cost, float(job["budget"]), float(job["reward"]))
	var lights: Dictionary = {}  # light id -> _light_info, filled on first use
	for req: Dictionary in job["requirements"]:
		var it: Dictionary = _requirement(inst, probe, lights, req)
		if not it.is_empty():
			items.append(it)
	items.append_array(_safety(inst, probe, lights))
	return _result(items, cost, float(job["budget"]), float(job["reward"]))


static func _result(items: Array[Dictionary], cost: float, budget: float, reward: float) -> Dictionary:
	var passed: bool = true
	var safe: bool = true
	for it: Dictionary in items:
		if not it["ok"]:
			passed = false
			if it["safety"]:
				safe = false
	var stars: int = stars_for(cost, budget) if passed else 0
	return {"passed": passed, "safe": safe, "items": items, "cost": cost, "budget": budget,
			"stars": stars, "earned": roundf(reward * stars / 3.0)}


static func _item(text: String, ok: bool, why: String, safety: bool) -> Dictionary:
	return {"text": text, "ok": ok, "why": "" if ok else why, "safety": safety}


# ---- copies ----

## A controller on a copy of `inst` with every DIN device closed (relays on); extra = {socket id: appliance}
## replaces the appliances of the listed sockets (others keep theirs). Null when the copy fails.
static func _fresh(inst: Installation, extra: Dictionary = {}, clear_others: bool = false) -> EditorController:
	var res: Dictionary = InstallationIO.from_dict(InstallationIO.to_dict(inst))
	if not res["ok"]:
		return null
	var copy: Installation = res["inst"]
	if clear_others:
		for id: String in copy.devices:
			if Catalog.is_socket((copy.devices[id] as PlacedDevice).type_id):
				copy.set_appliance(id, "")
	for id: String in extra:
		copy.set_appliance(id, str(extra[id]))
	var ctl: EditorController = EditorController.new(copy)
	var mains: Array[String] = []
	for dn: Dictionary in copy.din_list():
		if str(Catalog.din(dn["type"]).get("kind", "")) == "main_switch":
			mains.append(str(dn["id"]))
	for e: Element in ctl.sim.circuit.elements:
		if e is Breaker:
			(e as Breaker).closed = true
		elif e is Rcd:
			(e as Rcd).closed = true
		elif e is Relay:  # relay lights light up for the PE / loop checks (before the first solve)
			(e as Relay).on = true
			(e as Relay).remaining = Relay.STAIR_TIME
			(e as Relay).low_tariff = true  # HDO: low tariff, so tariff-switched loads are live too
		elif e is SwitchElement and mains.has(e.id.get_slice(".", 0)):
			(e as SwitchElement).state[0] = true
	ctl.tick(SETTLE)
	return ctl


# ---- rooms and devices ----

static func _in_room(inst: Installation, pos: Vector2, room: String) -> bool:
	for r: Dictionary in inst.plan.rooms:
		if r["name"] == room and (r["rect"] as Rect2).grow(ROOM_TOLERANCE).has_point(pos):
			return true
	return false


static func _devices(inst: Installation, type_id: String, room: String = "") -> Array[String]:
	var out: Array[String] = []
	for id: String in inst.devices:
		var d: PlacedDevice = inst.devices[id]
		var match_type: bool = d.type_id == type_id
		if type_id == "switch":
			match_type = d.type_id.begins_with("switch")
		elif type_id == "socket":  # outdoor sockets count as sockets
			match_type = Catalog.is_socket(d.type_id)
		if match_type and (room.is_empty() or _in_room(inst, d.position, room)):
			out.append(id)
	return out


static func _name(inst: Installation, id: String) -> String:
	return CircuitBuilder.display_name(inst, id)


# ---- requirements ----

static func _plural(n: int, one: String, few: String, many: String) -> String:
	var word: String = _t(one) if n == 1 else (_t(few) if n >= 2 and n <= 4 else _t(many))
	return "%d %s" % [n, word]


static func _sockets_cs(n: int) -> String:
	return _plural(n, "zásuvka", "zásuvky", "zásuvek")


## Sockets of the room that have mains voltage on the probe (all DIN devices closed).
static func _live_sockets(inst: Installation, ctl: EditorController, room: String) -> int:
	var n: int = 0
	ctl.sync()
	for s: String in _devices(inst, "socket", room):
		# an open-ended N still reads full voltage, so the neutral must also reach the N bar
		if float(ctl.device_state(s).get("voltage", 0.0)) > LIVE_VOLTAGE and Diagnostics.conductor_of(ctl, s + "/N") == "n":
			n += 1
	return n


## rcd_sockets and pe_ok are the same checks as the safety items, so they add no line of their own
## (except that an installation without any socket cannot satisfy them).
static func _requirement(inst: Installation, ctl: EditorController, lights: Dictionary, req: Dictionary) -> Dictionary:
	var room: String = str(req.get("room", ""))
	match str(req["kind"]):
		"light_switched":
			return _light_switched(inst, lights, room, int(req["switches"]))
		"sockets":
			var need: int = int(req["min"])
			var have: int = _devices(inst, "socket", room).size()
			var live: int = _live_sockets(inst, ctl, room)
			var text: String = _t("V místnosti %s je aspoň %s pod napětím") % [room, _sockets_cs(need)]
			var why: String = _t("V místnosti %s je %s, potřeba aspoň %s.") % [room, _sockets_cs(have), _sockets_cs(need)]
			if have >= need:
				why = _t("V místnosti %s je %s, ale pod napětím jen %d (ostatní nemají napětí — zkontroluj zapojení N a L).") % [room, _sockets_cs(have), live]
			return _item(text, live >= need, why, false)
		"own_breaker":
			return _own_breaker(inst, ctl, room, float(req["rating"]))
		"kettle_runs":
			return _kettle_runs(inst, float(req["seconds"]))
		"outdoor_sockets":
			return _outdoor_sockets(inst, ctl, int(req["min"]))
		"loads_run":
			return _loads_run(inst, room, req["appliances"], float(req["seconds"]), float(req["max_drop"]))
		"boiler_own_breaker":
			return _boiler_own_breaker(inst, ctl, float(req["rating"]))
		"spd_ok":
			return _spd_ok(inst)
		"boiler_low_tariff":
			return _boiler_low_tariff(inst)
		"fed_from_subpanel":
			return _fed_from_subpanel(inst, ctl, req["rooms"])
		"light_buttons":
			return _light_buttons(inst, room, int(req["buttons"]), str(req["relay"]))
		"rcd_sockets", "pe_ok":
			if _devices(inst, "socket").is_empty():
				return _item(_t("Instalace má zásuvky"), false, _t("V instalaci nejsou žádné zásuvky."), false)
	return {}


static func _lit(ctl: EditorController, light: String) -> bool:
	return bool(ctl.device_state(light).get("lit", false))


static func _toggle(ctl: EditorController, sw: String, gang: int) -> void:
	ctl.toggle_switch(sw, gang)
	ctl.tick(SETTLE)


## Every (switch device, gang) of the switches among `devices`.
static func _gang_list(inst: Installation, ctl: EditorController, devices: Array[String]) -> Array[Array]:
	var out: Array[Array] = []
	for sw: String in devices:
		if not (inst.devices[sw] as PlacedDevice).type_id.begins_with("switch"):
			continue
		var el: SwitchElement = ctl.sim.circuit.get_element(sw) as SwitchElement
		for g: int in (0 if el == null else el.state.size()):
			out.append([sw, g])
	return out


## Switch gangs that flip the light in the current state or after one other toggle.
static func _relevant(ctl: EditorController, light: String, gangs: Array[Array]) -> Array[Array]:
	var flips: Dictionary = {}
	_collect_flips(ctl, light, gangs, flips)
	for i: int in gangs.size():
		_toggle(ctl, gangs[i][0], gangs[i][1])
		_collect_flips(ctl, light, gangs, flips)
		_toggle(ctl, gangs[i][0], gangs[i][1])
	var out: Array[Array] = []
	for i: int in gangs.size():
		if flips.has(i):
			out.append(gangs[i])
	return out


static func _collect_flips(ctl: EditorController, light: String, gangs: Array[Array], flips: Dictionary) -> void:
	for j: int in gangs.size():
		var lit0: bool = _lit(ctl, light)
		_toggle(ctl, gangs[j][0], gangs[j][1])
		var lit1: bool = _lit(ctl, light)
		_toggle(ctl, gangs[j][0], gangs[j][1])
		if lit1 != lit0:
			flips[j] = true


## True when the light's L terminal carries mains voltage against the PE bar.
static func _l_live(ctl: EditorController, light: String) -> bool:
	var sol: Solution = ctl.sim.solution
	return sol != null and absf(sol.voltage_between(light + "/L", Diagnostics.BAR_PE)) > LIVE_OFF_VOLTAGE


## Everything the checks need to know about one light, worked out once per evaluation on its own
## probe. Only switches wired to the light (Diagnostics.wired_devices) are considered; every
## combination of the gangs that influence it is tried (Gray code, one toggle per step).
## {"ctl": probe or null, "follows": switch devices whose every toggle flips the light in every
## combination, "setting": [[switch, gang, state]] that lights it ([] = none found),
## "can_light": bool, "live_off": the light's L is live in a combination where it is off}.
static func _light_info(inst: Installation, lights: Dictionary, light: String) -> Dictionary:
	if lights.has(light):
		return lights[light]
	var info: Dictionary = {"ctl": null, "follows": 0, "setting": [], "can_light": false, "live_off": false}
	lights[light] = info
	var ctl: EditorController = _fresh(inst)
	if ctl == null:
		return info
	info["ctl"] = ctl
	var rel: Array[Array] = _relevant(ctl, light, _gang_list(inst, ctl, Diagnostics.wired_devices(ctl, light)))
	var full: bool = rel.size() <= MAX_RELEVANT
	var follows: Array[bool] = []
	follows.resize(rel.size())
	follows.fill(full)
	for step: int in ((1 << rel.size()) if full else 1):
		if step > 0:
			var bit: int = 0
			while (step >> bit) & 1 == 0:
				bit += 1
			_toggle(ctl, rel[bit][0], rel[bit][1])
		var lit0: bool = _lit(ctl, light)
		if lit0 and not info["can_light"]:
			info["can_light"] = true
			var setting: Array = []
			for g: Array in rel:
				setting.append([g[0], g[1], (ctl.sim.circuit.get_element(g[0]) as SwitchElement).state[g[1]]])
			info["setting"] = setting
		if not lit0 and _l_live(ctl, light):
			info["live_off"] = true
		if full:
			for i: int in rel.size():
				_toggle(ctl, rel[i][0], rel[i][1])
				var lit1: bool = _lit(ctl, light)
				_toggle(ctl, rel[i][0], rel[i][1])
				if lit1 == lit0:
					follows[i] = false
	var devices: Dictionary = {}
	for i: int in rel.size():
		if follows[i]:
			devices[rel[i][0]] = true
	info["follows"] = devices.size()
	return info


## Sets the switch gangs of a _light_info setting on `ctl` and lets the circuit settle.
static func _apply(ctl: EditorController, setting: Array) -> void:
	for s: Array in setting:
		var el: SwitchElement = ctl.sim.circuit.get_element(s[0]) as SwitchElement
		if el != null and int(s[1]) < el.state.size() and el.state[s[1]] != bool(s[2]):
			ctl.toggle_switch(s[0], s[1])
	ctl.tick(SETTLE)


static func _light_switched(inst: Installation, lights: Dictionary, room: String, switches: int) -> Dictionary:
	var text: String = _t("Světlo v místnosti %s se spíná z %d míst") % [room, switches]
	var room_lights: Array[String] = _devices(inst, "light", room)
	if room_lights.is_empty():
		return _item(text, false, _t("V místnosti %s není žádné světlo.") % room, false)
	var best: int = 0
	for light: String in room_lights:
		best = maxi(best, int(_light_info(inst, lights, light)["follows"]))
	if best >= switches:
		return _item(text, true, "", false)
	var why: String = _t("Světlo v místnosti %s ovládají jen %d z %d vypínačů — zkontroluj zapojení vypínačů a napájení světla.") % [room, best, switches]
	return _item(text, false, why, false)


static func _own_breaker(inst: Installation, ctl: EditorController, room: String, rating: float) -> Dictionary:
	var text: String = _t("Zásuvky v místnosti %s jsou na vlastním jističi %d A") % [room, int(rating)]
	var sockets: Array[String] = _devices(inst, "socket", room)
	if sockets.is_empty():
		return _item(text, false, _t("V místnosti %s nejsou žádné zásuvky.") % room, false)
	var found_rating: bool = false
	for dn: Dictionary in inst.din_list():
		if not _is_breaker(dn) or not is_equal_approx(float(Catalog.din(dn["type"])["rating"]), rating):
			continue
		found_rating = true
		var reach: Array = Diagnostics.breaker_reach(ctl, str(dn["id"]))["devices"]
		var all_in: bool = true
		for s: String in sockets:
			all_in = all_in and reach.has(s)
		var only_room: bool = true
		for dev: String in reach:
			var d: PlacedDevice = inst.devices[dev]
			if d.type_id != "junction_box":  # a junction box may sit outside the room
				only_room = only_room and _in_room(inst, d.position, room)
		if all_in and only_room:
			return _item(text, true, "", false)
	if not found_rating:
		return _item(text, false, _t("V rozvodnici chybí jistič %d A, který by napájel zásuvky v místnosti %s.") % [int(rating), room], false)
	return _item(text, false, _t("Zásuvky v místnosti %s nejsou všechny na jednom jističi %d A, nebo ten jistič napájí i něco jiného.") % [room, int(rating)], false)


static func _kettle_runs(inst: Installation, seconds: float) -> Dictionary:
	var text: String = _t("Konvice v každé kuchyňské zásuvce běží %d s bez vypnutí jističe") % int(seconds)
	var sockets: Array[String] = _devices(inst, "socket", KITCHEN)
	if sockets.is_empty():
		return _item(text, false, _t("V kuchyni není žádná zásuvka, na které by se konvice dala vyzkoušet."), false)
	for s: String in sockets:
		var ctl: EditorController = _fresh(inst, {s: "kettle"}, true)
		if ctl == null:
			return _item(text, false, _t("Instalaci nelze vyzkoušet."), false)
		var number: String = _name(inst, s).trim_prefix(_t("Zásuvka") + " ")
		var trip: SimEvent = _run(ctl, seconds, true)
		if trip != null:
			var why: String = _t("Konvice v zásuvce %s po %d s vypnula %s.") % [number, int(trip.time), _name(ctl.inst, trip.element_id)]
			return _item(text, false, why, false)
		if float(ctl.device_state(s).get("current", 0.0)) < KETTLE_MIN_CURRENT:
			return _item(text, false, _t("Konvice v zásuvce %s nejde – zásuvka nemá napětí.") % number, false)
	return _item(text, true, "", false)


# ---- chapter 2 requirements ----

static func _outdoor_sockets(inst: Installation, ctl: EditorController, need: int) -> Dictionary:
	var text: String = _t("Aspoň %d venkovní %s pod napětím") % [need, _t("zásuvka") if need == 1 else _t("zásuvky")]
	var have: int = 0
	var live: int = 0
	ctl.sync()
	for s: String in _devices(inst, "socket_outdoor"):
		have += 1
		if float(ctl.device_state(s).get("voltage", 0.0)) > LIVE_VOLTAGE and Diagnostics.conductor_of(ctl, s + "/N") == "n":
			live += 1
	var why: String = _t("Venkovní zásuvka IP44 chybí.") if have == 0 \
			else _t("Venkovní zásuvka nemá napětí — zkontroluj zapojení L a N.")
	return _item(text, live >= need, why, false)


## Each appliance runs in its own socket of the room (other sockets empty) for `seconds`: nothing
## trips and the voltage drop from the supply terminals to every used socket stays within max_drop %.
static func _loads_run(inst: Installation, room: String, appliances: Array, seconds: float, max_drop: float) -> Dictionary:
	var names: PackedStringArray = PackedStringArray()
	for a: String in appliances:
		names.append(str(Catalog.appliance(a)["name"]).to_lower())
	var text: String = _t("V místnosti %s běží zároveň %s %d minut, úbytek napětí nejvýš %d %%") % [
			room, _t(" a ").join(names), int(seconds / 60.0), int(max_drop)]
	var sockets: Array[String] = _devices(inst, "socket", room)
	if sockets.size() < appliances.size():
		return _item(text, false, _t("V místnosti %s je málo zásuvek: každý spotřebič potřebuje svou.") % room, false)
	var extra: Dictionary = {}
	for i: int in appliances.size():
		extra[sockets[i]] = appliances[i]
	var ctl: EditorController = _fresh(inst, extra, true)
	if ctl == null:
		return _item(text, false, _t("Instalaci nelze vyzkoušet."), false)
	var trip: SimEvent = _run(ctl, seconds, true)
	if trip != null:
		return _item(text, false, _t("Po %d s vypnul %s.") % [int(trip.time), _name(ctl.inst, trip.element_id)], false)
	var supply: float = absf(ctl.sim.solution.voltage_between("panel/supply.L", "panel/supply.PEN"))
	for i: int in appliances.size():
		var s: String = sockets[i]
		var st: Dictionary = ctl.device_state(s)
		if float(st.get("current", 0.0)) < KETTLE_MIN_CURRENT * 0.5:
			return _item(text, false, _t("%s nejde — zásuvka nemá napětí.") % _name(inst, s), false)
		var drop: float = (supply - float(st.get("voltage", 0.0))) / SimConstants.NOMINAL_VOLTAGE * 100.0
		if drop > max_drop:
			return _item(text, false, _t("Na zásuvce %s je úbytek %s %% (napětí %d V). Kabel je na tu délku a zátěž moc tenký.") % [
					_name(inst, s), String.num(drop, 1).replace(".", ","), int(float(st.get("voltage", 0.0)))], false)
	return _item(text, true, "", false)


static func _boiler_own_breaker(inst: Installation, ctl: EditorController, rating: float) -> Dictionary:
	var text: String = _t("Bojler topí a má vlastní jistič %d A") % int(rating)
	var boilers: Array[String] = _devices(inst, "boiler")
	if boilers.is_empty():
		return _item(text, false, _t("Bojler chybí."), false)
	var b: String = boilers[0]
	ctl.sync()
	if float(ctl.device_state(b).get("current", 0.0)) < KETTLE_MIN_CURRENT:
		return _item(text, false, _t("Bojler netopí — nemá napětí."), false)
	for din: String in Diagnostics.breakers_of(ctl, b):
		var dn: Dictionary = {}
		for d: Dictionary in inst.din_list():
			if d["id"] == din:
				dn = d
		if dn.is_empty() or not _is_breaker(dn) or not is_equal_approx(float(Catalog.din(dn["type"])["rating"]), rating):
			continue
		var others: bool = false
		for dev: String in Diagnostics.breaker_reach(ctl, din)["devices"]:
			var t: String = (inst.devices[dev] as PlacedDevice).type_id
			others = others or (dev != b and t != "junction_box")
		if not others:
			return _item(text, true, "", false)
	return _item(text, false, _t("Bojler musí mít vlastní jistič %d A, na kterém nic jiného není.") % int(rating), false)


## Every light and socket in the rooms hangs only on breakers inside a sub-panel.
static func _fed_from_subpanel(inst: Installation, ctl: EditorController, rooms: Array) -> Dictionary:
	var text: String = _t("Světla a zásuvky v místnostech %s jsou na jističích v podružné rozvodnici") % _t(", ").join(PackedStringArray(rooms))
	var devices: Array[String] = []
	for room: String in rooms:
		devices.append_array(_devices(inst, "light", room))
		devices.append_array(_devices(inst, "socket", room))
	if devices.is_empty():
		return _item(text, false, _t("V místnostech zatím nejsou žádná světla ani zásuvky."), false)
	for dev: String in devices:
		var feeders: Array[String] = Diagnostics.breakers_of(ctl, dev)
		if feeders.is_empty():
			return _item(text, false, _t("%s není připojen(a) na žádný jistič.") % _name(inst, dev), false)
		for din: String in feeders:
			if inst.din_owner(din) == Installation.PANEL_ID:
				return _item(text, false, _t("%s vede přímo z hlavní rozvodnice — má jít přes podružnou rozvodnici v chatě.") % _name(inst, dev), false)
	return _item(text, true, "", false)


## The boiler heats with the HDO signal on low tariff and stays cold on high tariff.
static func _boiler_low_tariff(inst: Installation) -> Dictionary:
	var text: String = _t("Bojler topí jen v nízkém tarifu (spíná ho stykač z přijímače HDO)")
	var boilers: Array[String] = _devices(inst, "boiler")
	if boilers.is_empty():
		return _item(text, false, _t("Bojler chybí."), false)
	var hdo: String = ""
	for dn: Dictionary in inst.din_list():
		if dn["type"] == "hdo":
			hdo = dn["id"]
	if hdo.is_empty():
		return _item(text, false, _t("V rozvodnici chybí přijímač HDO."), false)
	var ctl: EditorController = _fresh(inst)
	if ctl == null:
		return _item(text, false, _t("Instalaci nelze vyzkoušet."), false)
	var results: Dictionary = {}
	for low: bool in [true, false]:
		if bool(ctl.device_state(hdo).get("low_tariff", false)) != low:
			ctl.toggle_din(hdo)
		ctl.tick(SETTLE)
		results[low] = float(ctl.device_state(boilers[0]).get("current", 0.0)) > KETTLE_MIN_CURRENT
	if not results[true]:
		return _item(text, false, _t("V nízkém tarifu bojler netopí — stykač nesepne nebo bojler nemá napětí."), false)
	if results[false]:
		return _item(text, false, _t("Bojler topí i ve vysokém tarifu — musí ho spínat stykač řízený přijímačem HDO."), false)
	return _item(text, true, "", false)


## The room's light is run by a relay of the given type through at least `need` buttons in the room:
## a timer lights it on every button and darkens it after STAIR_TIME; an impulse relay toggles it on
## every press.
static func _light_buttons(inst: Installation, room: String, need: int, relay_type: String) -> Dictionary:
	var timer: bool = relay_type == "stair_timer"
	var text: String = (_t("Světlo v místnosti %s se rozsvítí z %d tlačítek a samo zhasne") if timer
			else _t("Světlo v místnosti %s se zapíná a vypíná z %d tlačítek přes impulzní relé")) % [room, need]
	var lights: Array[String] = _devices(inst, "light", room)
	var buttons: Array[String] = _devices(inst, "button", room)
	if lights.is_empty():
		return _item(text, false, _t("V místnosti %s není světlo.") % room, false)
	if buttons.size() < need:
		return _item(text, false, _t("V místnosti %s je %d tlačítek, potřeba aspoň %d.") % [room, buttons.size(), need], false)
	var has_relay: bool = false
	for dn: Dictionary in inst.din_list():
		has_relay = has_relay or dn["type"] == relay_type
	if not has_relay:
		return _item(text, false, _t("V rozvodnici chybí %s.") % str(Catalog.din(relay_type)["name"]).to_lower(), false)
	var ctl: EditorController = _fresh(inst)
	if ctl == null:
		return _item(text, false, _t("Instalaci nelze vyzkoušet."), false)
	var light: String = lights[0]
	for bt: String in buttons:
		var label: String = _name(inst, bt)
		if timer:
			ctl.tick(Relay.STAIR_TIME + 5.0)
			if _lit(ctl, light):
				return _item(text, false, _t("Světlo nezhasne samo — svítí i %d s po stisku.") % int(Relay.STAIR_TIME + 5.0), false)
			ctl.press_button(bt)
			ctl.tick(SETTLE)
			if not _lit(ctl, light):
				return _item(text, false, _t("%s světlo nerozsvítí.") % label, false)
		else:
			var before: bool = _lit(ctl, light)
			ctl.press_button(bt)
			ctl.tick(SETTLE)
			if _lit(ctl, light) == before:
				return _item(text, false, _t("%s světlo nepřepne.") % label, false)
	return _item(text, true, "", false)


## The SPD sits right after the main switch: L and N stay live with every RCD and breaker off, and
## its PE goes to the PE bar.
static func _spd_ok(inst: Installation) -> Dictionary:
	var text: String = _t("Svodič přepětí je zapojený za hlavním vypínačem a má PE")
	var spd: String = ""
	for dn: Dictionary in inst.din_list():
		if str(Catalog.din(dn["type"]).get("kind", "")) == "spd":
			spd = dn["id"]
	if spd.is_empty():
		return _item(text, false, _t("V rozvodnici chybí svodič přepětí."), false)
	var p: String = inst.din_point(spd)
	var ctl: EditorController = _fresh(inst)
	if ctl == null:
		return _item(text, false, _t("Instalaci nelze vyzkoušet."), false)
	ctl.sync()
	if Diagnostics.conductor_of(ctl, p + "PE") != "pe":
		return _item(text, false, _t("Svorka PE svodiče musí být propojená s lištou PE."), false)
	# N must be wired (not through any DIN device) to the N output of a main switch: a voltage reading
	# cannot tell a loose N from a right one
	var near: Array[String] = Diagnostics._component(Diagnostics._graph(ctl, false), p + "N_in", [] as Array[String])
	var n_ok: bool = not near.has(Diagnostics.BAR_N) and not near.has(Diagnostics.BAR_PE)
	var on_main: bool = false
	for dn: Dictionary in inst.din_list():
		if str(Catalog.din(dn["type"]).get("kind", "")) == "main_switch":
			on_main = on_main or near.has(inst.din_point(str(dn["id"])) + "N_out")
	if not (n_ok and on_main):
		return _item(text, false, _t("Svorka N svodiče musí být na N hned za hlavním vypínačem (před chráničem), ne na liště N ani PE."), false)
	# switch every RCD and breaker off the way a player would (a direct write would be undone by the sim)
	for dn: Dictionary in ctl.inst.din_list():
		if str(Catalog.din(dn["type"]).get("kind", "")) in ["rcd", "rcbo", "breaker"] \
				and bool(ctl.device_state(dn["id"]).get("closed", false)):
			ctl.toggle_din(dn["id"])
	ctl.tick(SETTLE)
	var sol: Solution = ctl.sim.solution
	var l: float = absf(sol.voltage_between(p + "L_in", "panel/bar.PE"))
	var n: float = absf(sol.voltage_between(p + "N_in", "panel/bar.PE"))
	var ln: float = absf(sol.voltage_between(p + "L_in", p + "N_in"))
	if l < LIVE_VOLTAGE or ln < LIVE_VOLTAGE or n > LIVE_OFF_VOLTAGE:
		return _item(text, false, _t("Svorky L a N svodiče mají být hned za hlavním vypínačem (před chráničem), aby chránily celou instalaci."), false)
	return _item(text, true, "", false)


## Steps the simulation; returns the first trip (or, with trips_only = false, any fault) event, else null.
static func _run(ctl: EditorController, seconds: float, trips_only: bool) -> SimEvent:
	var t: float = 0.0
	while t < seconds - 1e-6:
		for ev: SimEvent in ctl.sim.step(STEP):
			if ev.type in [SimEvent.Type.BREAKER_MAGNETIC_TRIP, SimEvent.Type.BREAKER_THERMAL_TRIP, SimEvent.Type.RCD_TRIP]:
				return ev
			if not trips_only:
				return ev
		t += STEP
	return null


# ---- safety ----

static func _safety(inst: Installation, ctl: EditorController, lights: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var loop: String = _loop_problem(inst, ctl, lights)
	out.append(_item(_t("Zásuvky a světla mají ochranný vodič a jistič při poruše vypne včas"), loop.is_empty(), loop, true))
	var rcd: String = _rcd_problem(inst, ctl)
	out.append(_item(_t("Všechny zásuvky jsou za proudovým chráničem 30 mA"), rcd.is_empty(), rcd, true))
	var cables: String = _cable_problem(inst, ctl)
	out.append(_item(_t("Jističe nejsou silnější, než snese nejtenčí kabel za nimi"), cables.is_empty(), cables, true))
	var phase: String = _phase_problem(inst, lights)
	out.append(_item(_t("Vypínače přerušují fázi (L), ne nulák"), phase.is_empty(), phase, true))
	var stress: String = _stress_problem(inst, lights)
	out.append(_item(_t("Při 10 s provozu se vším zapnutým nic nevypadne ani neshoří"), stress.is_empty(), stress, true))
	return out


static func _is_breaker(dn: Dictionary) -> bool:
	return str(Catalog.din(dn["type"]).get("kind", "")) in ["breaker", "rcbo"]


## "" when the device's PE is connected and its breaker trips in time, else one Czech sentence.
## A light is measured on its own probe with the switches set so that it shines.
static func _device_loop_problem(inst: Installation, ctl: EditorController, lights: Dictionary, id: String) -> String:
	var name: String = _name(inst, id)
	var probe: EditorController = ctl
	var is_light: bool = (inst.devices[id] as PlacedDevice).type_id == "light"
	var info: Dictionary = {}
	if is_light:
		info = _light_info(inst, lights, id)
		probe = info["ctl"]
		if probe == null:
			return _t("%s nelze zkontrolovat.") % name
	probe.sync()
	if Diagnostics.conductor_of(probe, id + "/PE") != "pe":
		# wired to a sub-panel PE bar that has no link to the main one: the fault is in the feed
		var near: Array[String] = Diagnostics._component(Diagnostics._graph(probe, false), id + "/PE", [] as Array[String])
		for node: String in near:
			if node.ends_with("/bar.PE") and node != Diagnostics.BAR_PE:
				return _t("%s má PE na liště podružné rozvodnice, ale ta lišta není spojená s PE hlavní rozvodnice — zkontroluj žílu PE přívodního kabelu.") % name
		return _t("%s nemá zapojený ochranný vodič PE.") % name
	if is_light:
		if not info["can_light"]:
			return _t("%s nejde rozsvítit.") % name
		_apply(probe, info["setting"])
		if not _lit(probe, id):
			return _t("%s nejde rozsvítit.") % name
	var r: Dictionary = Revision.loop_impedance(probe, id + "/L", id + "/PE")
	if not r["ok"]:
		return _t("%s: smyčku nelze změřit — %s") % [name, str(r["text"])]
	if not r["pass"]:
		return _t("%s: jistič by při poruše nevypnul včas — zkrať vedení nebo zesil kabel.") % name
	return ""


static func _sockets_loop_problem(inst: Installation, ctl: EditorController) -> String:
	var ids: Array[String] = _devices(inst, "socket")
	ids.append_array(_devices(inst, "boiler"))  # a metal water heater needs its PE just like a socket
	for id: String in ids:
		var p: String = _device_loop_problem(inst, ctl, {}, id)
		if not p.is_empty():
			return p
	return ""


static func _loop_problem(inst: Installation, ctl: EditorController, lights: Dictionary) -> String:
	var p: String = _sockets_loop_problem(inst, ctl)
	if not p.is_empty():
		return p
	for id: String in _devices(inst, "light"):
		p = _device_loop_problem(inst, ctl, lights, id)
		if not p.is_empty():
			return p
	return ""


static func _rcd_problem(inst: Installation, ctl: EditorController) -> String:
	ctl.sync()
	for id: String in _devices(inst, "socket"):
		var prot: Dictionary = Diagnostics.phase_protections(ctl, id + "/L")
		if not prot["found"]:
			return _t("%s není napájená z rozvodnice.") % _name(inst, id)
		if str(prot["rcd"]).is_empty():
			return _t("%s není za proudovým chráničem 30 mA.") % _name(inst, id)
	return ""


static func _cable_problem(inst: Installation, ctl: EditorController) -> String:
	for dn: Dictionary in inst.din_list():
		if not _is_breaker(dn):
			continue
		var rating: float = float(Catalog.din(dn["type"])["rating"])
		for cid: String in Diagnostics.breaker_reach(ctl, str(dn["id"]))["cables"]:
			var spec: Dictionary = Catalog.cable((inst.cables[cid] as Cable).type_id)
			var iz: float = float(SimConstants.IZ_TABLE.get(float(spec["section"]), 0.0))
			if rating > iz:
				return _t("%s je silnější, než snese kabel %s (%s A).") % [
						_name(inst, str(dn["id"])), str(spec["name"]), str(iz).replace(".", ",")]
	return ""


## "" when no light stays live on its L terminal while switched off, else one Czech sentence.
static func _phase_problem(inst: Installation, lights: Dictionary) -> String:
	for light: String in _devices(inst, "light"):
		if _light_info(inst, lights, light)["live_off"]:
			return _t("%s má i vypnuté na svorce L napětí – vypínač je zapojený v nuláku.") % _name(inst, light)
	return ""


## Everything switched on, start appliances running, 10 s: no trip, shock or cable damage.
static func _stress_problem(inst: Installation, lights: Dictionary) -> String:
	var ctl: EditorController = _fresh(inst)
	if ctl == null:
		return _t("Instalaci nelze vyzkoušet.")
	for light: String in _devices(inst, "light"):
		# where possible; the loop item reports lights that cannot shine
		_apply(ctl, _light_info(inst, lights, light)["setting"])
	var ev: SimEvent = _run(ctl, STRESS_SECONDS, false)
	if ev == null:
		return ""
	var what: String = _name(ctl.inst, ev.element_id)
	match ev.type:
		SimEvent.Type.SHOCK:
			return _t("Při provozu hrozí úraz elektrickým proudem (%s).") % what
		SimEvent.Type.CABLE_OVERLOAD, SimEvent.Type.CABLE_DAMAGED:
			return _t("Při provozu se přetížil kabel (%s).") % what
	return _t("Při provozu všeho zapnutého vypnul %s.") % what


static func _t(text: String) -> String:
	return String(TranslationServer.translate(text))
