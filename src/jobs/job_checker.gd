class_name JobChecker
extends RefCounted
## Checks an installation against a job: a checklist of requirement items followed by the safety
## items that run for every job. Everything is measured on copies; the player's installation,
## switch states, meter and event log are never touched.

const ROOM_TOLERANCE: float = 0.05  # m, devices on a wall belong to the rooms next to it
const STEP: float = 0.5  # s, simulation step of the runs
const STRESS_SECONDS: float = 10.0
const SETTLE: float = 0.05  # s, re-solve after toggling a switch
const MAX_TOGGLE_SWITCHES: int = 6  # lights are searched over at most 2^6 switch combinations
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
		items.append(_requirement(inst, probe, req))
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

static func _requirement(inst: Installation, ctl: EditorController, req: Dictionary) -> Dictionary:
	var room: String = str(req.get("room", ""))
	match str(req["kind"]):
		"light_switched":
			return _light_switched(inst, ctl, room, int(req["switches"]))
		"sockets":
			var n: int = _devices(inst, "socket", room).size()
			var text: String = _t("V místnosti %s jsou aspoň %d zásuvky") % [room, int(req["min"])]
			return _item(text, n >= int(req["min"]),
					_t("V místnosti %s je %d zásuvek, potřeba je aspoň %d.") % [room, n, int(req["min"])], false)
		"own_breaker":
			return _own_breaker(inst, ctl, room, float(req["rating"]))
		"rcd_sockets":
			var why: String = _rcd_problem(inst, ctl)
			if why.is_empty() and _devices(inst, "socket").is_empty():
				why = _t("V instalaci nejsou žádné zásuvky.")
			return _item(_t("Všechny zásuvky jsou za proudovým chráničem 30 mA"), why.is_empty(), why, false)
		"kettle_runs":
			return _kettle_runs(inst, float(req["seconds"]))
		"pe_ok":
			var problem: String = _sockets_loop_problem(inst, ctl)
			if problem.is_empty() and _devices(inst, "socket").is_empty():
				problem = _t("V instalaci nejsou žádné zásuvky.")
			return _item(_t("Všechny zásuvky mají funkční ochranný vodič PE"), problem.is_empty(), problem, false)
	return _item(str(req["kind"]), false, _t("Neznámý požadavek."), false)


static func _lit(ctl: EditorController, light: String) -> bool:
	return bool(ctl.device_state(light).get("lit", false))


static func _toggle(ctl: EditorController, sw: String, gang: int) -> void:
	ctl.toggle_switch(sw, gang)
	ctl.tick(SETTLE)


static func _gangs(ctl: EditorController, sw: String) -> int:
	var el: SwitchElement = ctl.sim.circuit.get_element(sw) as SwitchElement
	return 0 if el == null else el.state.size()


## Number of distinct switches whose every toggle (from both states) flips the light.
static func _following_switches(inst: Installation, ctl: EditorController, light: String) -> int:
	var count: int = 0
	for sw: String in _devices(inst, "switch"):
		for gang: int in _gangs(ctl, sw):
			var lit0: bool = _lit(ctl, light)
			_toggle(ctl, sw, gang)
			var lit1: bool = _lit(ctl, light)
			_toggle(ctl, sw, gang)
			var lit2: bool = _lit(ctl, light)
			if lit1 != lit0 and lit2 != lit1:
				count += 1
				break
	return count


static func _light_switched(inst: Installation, ctl: EditorController, room: String, switches: int) -> Dictionary:
	var text: String = _t("Světlo v místnosti %s se spíná z %d míst") % [room, switches]
	var lights: Array[String] = _devices(inst, "light", room)
	if lights.is_empty():
		return _item(text, false, _t("V místnosti %s není žádné světlo.") % room, false)
	var best: int = 0
	for light: String in lights:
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
			only_room = only_room and _in_room(inst, (inst.devices[dev] as PlacedDevice).position, room)
		if all_in and only_room:
			return _item(text, true, "", false)
	if not found_rating:
		return _item(text, false, _t("V rozvodnici chybí jistič %d A, který by napájel zásuvky v místnosti %s.") % [int(rating), room], false)
	return _item(text, false, _t("Zásuvky v místnosti %s nejsou všechny na jednom jističi %d A, nebo ten jistič napájí i něco jiného.") % [room, int(rating)], false)


static func _kettle_runs(inst: Installation, seconds: float) -> Dictionary:
	var text: String = _t("Konvice v každé kuchyňské zásuvce běží %d s bez vypnutí jističe") % int(seconds)
	var sockets: Array[String] = _devices(inst, "socket", _t(KITCHEN))
	if sockets.is_empty():
		return _item(text, false, _t("V kuchyni není žádná zásuvka, na které by se konvice dala vyzkoušet."), false)
	for s: String in sockets:
		var ctl: EditorController = _fresh(inst, {s: "kettle"}, true)
		if ctl == null:
			return _item(text, false, _t("Instalaci nelze vyzkoušet."), false)
		var trip: SimEvent = _run(ctl, seconds, true)
		if trip != null:
			var why: String = _t("Konvice v zásuvce %s po %d s vypnula %s.") % [
					_name(inst, s).trim_prefix(_t("Zásuvka") + " "), int(trip.time), _name(ctl.inst, trip.element_id)]
			return _item(text, false, why, false)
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
## A light that never lights (nothing to measure) is only checked for PE.
static func _device_loop_problem(inst: Installation, ctl: EditorController, id: String) -> String:
	var name: String = _name(inst, id)
	ctl.sync()
	if Diagnostics.conductor_of(ctl, id + "/PE") != "pe":
		return _t("%s nemá zapojený ochranný vodič PE.") % name
	var is_light: bool = (inst.devices[id] as PlacedDevice).type_id == "light"
	if is_light and not _light_on(inst, ctl, id):
		return ""
	var r: Dictionary = Revision.loop_impedance(ctl, id + "/L", id + "/PE")
	if not r["ok"]:
		return _t("%s: smyčku nelze změřit — %s") % [name, str(r["text"])]
	if not r["pass"]:
		return _t("%s: jistič by při poruše nevypnul včas — zkrať vedení nebo zesil kabel.") % name
	return ""


## Tries switch combinations until the light shines; true when it does.
static func _light_on(inst: Installation, ctl: EditorController, light: String) -> bool:
	if _lit(ctl, light):
		return true
	var switches: Array[String] = _devices(inst, "switch")
	if switches.size() > MAX_TOGGLE_SWITCHES:
		return false
	for step: int in range(1, 1 << switches.size()):
		var bit: int = 0
		while (step >> bit) & 1 == 0:
			bit += 1
		_toggle(ctl, switches[bit], 0)  # Gray code: one switch changes per step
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
		_light_on(inst, ctl, light)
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
