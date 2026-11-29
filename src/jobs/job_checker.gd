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
	for req: Dictionary in job["requirements"]:
		var it: Dictionary = _requirement(inst, probe, req)
		if not it.is_empty():
			items.append(it)
	items.append_array(_safety(inst, probe))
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

## A controller on a copy of `inst` with every DIN device closed; extra = {socket id: appliance}
## replaces the appliances of the listed sockets (others keep theirs). Null when the copy fails.
static func _fresh(inst: Installation, extra: Dictionary = {}, clear_others: bool = false) -> EditorController:
	var res: Dictionary = InstallationIO.from_dict(InstallationIO.to_dict(inst))
	if not res["ok"]:
		return null
	var copy: Installation = res["inst"]
	if clear_others:
		for id: String in copy.devices:
			if (copy.devices[id] as PlacedDevice).type_id == "socket":
				copy.set_appliance(id, "")
	for id: String in extra:
		copy.set_appliance(id, str(extra[id]))
	var ctl: EditorController = EditorController.new(copy)
	var mains: Array[String] = []
	for dn: Dictionary in (copy.devices[Installation.PANEL_ID] as PlacedDevice).din:
		if str(Catalog.din(dn["type"]).get("kind", "")) == "main_switch":
			mains.append(str(dn["id"]))
	for e: Element in ctl.sim.circuit.elements:
		if e is Breaker:
			(e as Breaker).closed = true
		elif e is Rcd:
			(e as Rcd).closed = true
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
		var match_type: bool = d.type_id.begins_with("switch") if type_id == "switch" else d.type_id == type_id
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
static func _requirement(inst: Installation, ctl: EditorController, req: Dictionary) -> Dictionary:
	var room: String = str(req.get("room", ""))
	match str(req["kind"]):
		"light_switched":
			return _light_switched(inst, room, int(req["switches"]))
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
		"rcd_sockets", "pe_ok":
			if _devices(inst, "socket").is_empty():
				return _item(_t("Instalace má zásuvky"), false, _t("V instalaci nejsou žádné zásuvky."), false)
	return {}


static func _lit(ctl: EditorController, light: String) -> bool:
	return bool(ctl.device_state(light).get("lit", false))


static func _toggle(ctl: EditorController, sw: String, gang: int) -> void:
	ctl.toggle_switch(sw, gang)
	ctl.tick(SETTLE)


## Every (switch device, gang) of the installation.
static func _gang_list(inst: Installation, ctl: EditorController) -> Array[Array]:
	var out: Array[Array] = []
	for sw: String in _devices(inst, "switch"):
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


## Number of distinct switch devices whose every toggle flips the light in every combination of the
## other relevant switches. Mutates the probe `ctl`; callers pass a private copy.
static func _following_switches(inst: Installation, ctl: EditorController, light: String) -> int:
	var rel: Array[Array] = _relevant(ctl, light, _gang_list(inst, ctl))
	if rel.is_empty() or rel.size() > MAX_RELEVANT:
		return 0
	var follows: Array[bool] = []
	follows.resize(rel.size())
	follows.fill(true)
	for step: int in (1 << rel.size()):
		if step > 0:
			var bit: int = 0
			while (step >> bit) & 1 == 0:
				bit += 1
			_toggle(ctl, rel[bit][0], rel[bit][1])  # Gray code: one gang changes per step
		for i: int in rel.size():
			var lit0: bool = _lit(ctl, light)
			_toggle(ctl, rel[i][0], rel[i][1])
			var lit1: bool = _lit(ctl, light)
			_toggle(ctl, rel[i][0], rel[i][1])
			if lit1 == lit0:
				follows[i] = false
	var devices: Dictionary = {}
	for i: int in rel.size():
		if follows[i]:
			devices[rel[i][0]] = true
	return devices.size()


static func _light_switched(inst: Installation, room: String, switches: int) -> Dictionary:
	var text: String = _t("Světlo v místnosti %s se spíná z %d míst") % [room, switches]
	var lights: Array[String] = _devices(inst, "light", room)
	if lights.is_empty():
		return _item(text, false, _t("V místnosti %s není žádné světlo.") % room, false)
	var best: int = 0
	for light: String in lights:
		var ctl: EditorController = _fresh(inst)
		if ctl != null:
			best = maxi(best, _following_switches(inst, ctl, light))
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
	for dn: Dictionary in (inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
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

static func _safety(inst: Installation, ctl: EditorController) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var loop: String = _loop_problem(inst, ctl)
	out.append(_item(_t("Zásuvky a světla mají ochranný vodič a jistič při poruše vypne včas"), loop.is_empty(), loop, true))
	var rcd: String = _rcd_problem(inst, ctl)
	out.append(_item(_t("Všechny zásuvky jsou za proudovým chráničem 30 mA"), rcd.is_empty(), rcd, true))
	var cables: String = _cable_problem(inst, ctl)
	out.append(_item(_t("Jističe nejsou silnější, než snese nejtenčí kabel za nimi"), cables.is_empty(), cables, true))
	var stress: String = _stress_problem(inst)
	out.append(_item(_t("Při 10 s provozu se vším zapnutým nic nevypadne ani neshoří"), stress.is_empty(), stress, true))
	return out


static func _is_breaker(dn: Dictionary) -> bool:
	return str(Catalog.din(dn["type"]).get("kind", "")) in ["breaker", "rcbo"]


## "" when the device's PE is connected and its breaker trips in time, else one Czech sentence.
## A light is measured on its own copy with the switches set so that it shines.
static func _device_loop_problem(inst: Installation, ctl: EditorController, id: String) -> String:
	var name: String = _name(inst, id)
	var probe: EditorController = ctl
	var is_light: bool = (inst.devices[id] as PlacedDevice).type_id == "light"
	if is_light:
		probe = _fresh(inst)
		if probe == null:
			return _t("%s nelze zkontrolovat.") % name
	probe.sync()
	if Diagnostics.conductor_of(probe, id + "/PE") != "pe":
		return _t("%s nemá zapojený ochranný vodič PE.") % name
	if is_light and not _light_on(inst, probe, id):
		return _t("%s nejde rozsvítit.") % name
	var r: Dictionary = Revision.loop_impedance(probe, id + "/L", id + "/PE")
	if not r["ok"]:
		return _t("%s: smyčku nelze změřit — %s") % [name, str(r["text"])]
	if not r["pass"]:
		return _t("%s: jistič by při poruše nevypnul včas — zkrať vedení nebo zesil kabel.") % name
	return ""


## Tries switch combinations until the light shines; true when it does (mutates the probe).
static func _light_on(inst: Installation, ctl: EditorController, light: String) -> bool:
	if _lit(ctl, light):
		return true
	var rel: Array[Array] = _relevant(ctl, light, _gang_list(inst, ctl))
	if rel.size() > MAX_RELEVANT:
		return false
	for step: int in range(1, 1 << rel.size()):
		var bit: int = 0
		while (step >> bit) & 1 == 0:
			bit += 1
		_toggle(ctl, rel[bit][0], rel[bit][1])  # Gray code: one gang changes per step
		if _lit(ctl, light):
			return true
	return false


static func _sockets_loop_problem(inst: Installation, ctl: EditorController) -> String:
	for id: String in _devices(inst, "socket"):
		var p: String = _device_loop_problem(inst, ctl, id)
		if not p.is_empty():
			return p
	return ""


static func _loop_problem(inst: Installation, ctl: EditorController) -> String:
	var p: String = _sockets_loop_problem(inst, ctl)
	if not p.is_empty():
		return p
	for id: String in _devices(inst, "light"):
		p = _device_loop_problem(inst, ctl, id)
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
	for dn: Dictionary in (inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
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


## Everything switched on, start appliances running, 10 s: no trip, shock or cable damage.
static func _stress_problem(inst: Installation) -> String:
	var ctl: EditorController = _fresh(inst)
	if ctl == null:
		return _t("Instalaci nelze vyzkoušet.")
	for light: String in _devices(inst, "light"):
		_light_on(inst, ctl, light)  # where possible; the loop item reports lights that cannot shine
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
