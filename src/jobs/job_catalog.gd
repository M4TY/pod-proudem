class_name JobCatalog
extends RefCounted
## Customer jobs in chapters: briefs, budgets, requirements and start installations.

## Chapter 1 is the original six jobs (their ids are the keys of the saved progress: never change).
const CHAPTERS: Array[Dictionary] = [
	{"id": "ch1", "title": "Kapitola 1 · Začátky",
			"jobs": ["hall_light", "kitchen_sockets", "fix_tripping", "staircase", "fix_pe", "flat"]},
	{"id": "ch2", "title": "Kapitola 2 · Garáž a chata", "jobs": ["garage_outdoor", "workshop", "boiler_spd", "garage_timer", "workshop_impulse", "boiler_nt", "cabin"]},
]


## Every job id in chapter order.
static func ids() -> Array[String]:
	var out: Array[String] = []
	for ch: Dictionary in CHAPTERS:
		for id: String in ch["jobs"]:
			out.append(id)
	return out


## Chapters with translated titles: [{"id", "title", "jobs": Array[String]}].
static func chapters() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ch: Dictionary in CHAPTERS:
		var jobs: Array[String] = []
		for id: String in ch["jobs"]:
			jobs.append(id)
		out.append({"id": ch["id"], "title": _t(ch["title"]), "jobs": jobs})
	return out


## Index of the chapter holding the job, -1 for an unknown id.
static func chapter_of(id: String) -> int:
	for i: int in CHAPTERS.size():
		if (CHAPTERS[i]["jobs"] as Array).has(id):
			return i
	return -1


## Job data, or {} for an unknown id. Text fields are translated.
static func job(id: String) -> Dictionary:
	var kitchen: String = _t("Kuchyň")
	var hall: String = _t("Chodba")
	var living: String = _t("Obývák s kuchyní")
	var bedroom: String = _t("Ložnice")
	var bath: String = _t("Koupelna")
	var rooms: Array[String] = [_t("Předsíň"), living, bath, bedroom]
	var garage: String = _t("Garáž")
	var workshop: String = _t("Dílna")
	match id:
		"garage_outdoor":
			return _make(id, _t("Venkovní zásuvka u garáže"), _t("Pan Veselý"),
					_t("V garáži mám světlo, ale něco s ním není v pořádku – soused elektrikář se jen podíval na vypínač a zakroutil hlavou. A chci venkovní zásuvku na garáži na sekačku. Ať je bezpečná, pracuje se u ní na mokré trávě."),
					FloorPlan.PLAN_GARAGE, 5200.0, 3200.0, 2,
					[_light(garage, 1), {"kind": "outdoor_sockets", "min": 1}])
		"workshop":
			return _make(id, _t("Dílna"), _t("Pan Veselý"),
					_t("Za garáží si zařizuji dílnu. Potřebuji tam dvě zásuvky a musí utáhnout svářečku i přímotop najednou, bez vypadávání a bez toho, aby svářečka na konci dlouhého kabelu chcípala. A ještě: zásuvka v garáži prý nemá ochranný vodič."),
					FloorPlan.PLAN_GARAGE, 7500.0, 4500.0, 3,
					[_sockets(workshop, 2), {"kind": "loads_run", "room": workshop, "appliances": ["welder", "heater"],
							"seconds": 300.0, "max_drop": 3.0}])
		"garage_timer":
			return _make(id, _t("Světlo v garáži na automat"), _t("Pan Veselý"),
					_t("Pořád zapomínám zhasnout v garáži. Chci tlačítko u bočních dveří i u vrat, světlo ať se rozsvítí a za dvě minuty samo zhasne. A prý mám na tom světle nějaký přehnaný jistič."),
					FloorPlan.PLAN_GARAGE, 6000.0, 3500.0, 2,
					[{"kind": "light_buttons", "room": garage, "buttons": 2, "relay": "stair_timer"}])
		"workshop_impulse":
			return _make(id, _t("Světlo v dílně ze tří míst"), _t("Pan Veselý"),
					_t("V dílně chci rozsvěcet a zhasínat ze tří míst — u dveří z garáže, u ponku a u zadní stěny. Kamarád radil impulzní relé místo křížových vypínačů. A to světlo, co tam teď visí, prý nemá zapojený ochranný vodič."),
					FloorPlan.PLAN_GARAGE, 7000.0, 4200.0, 3,
					[{"kind": "light_buttons", "room": workshop, "buttons": 3, "relay": "impulse_relay"}])
		"cabin":
			var pokoj: String = _t("Pokoj")
			var kuchynka: String = _t("Kuchyňka")
			return _make(id, _t("Chata s vlastním rozvaděčem"), _t("Rodina Králova"),
					_t("Na konci zahrady máme chatu. Švagr už tam pověsil podružný rozvaděč a natáhl k němu kabel, dál nic. Chceme v pokoji světlo s vypínačem a dvě zásuvky, v kuchyňce dvě zásuvky na konvici a přímotop. Všechno ať jde z toho rozvaděče v chatě, ať se dá vypnout na místě. Švagrovi ale moc nevěřím."),
					FloorPlan.PLAN_CABIN, 14000.0, 8000.0, 3,
					[_light(pokoj, 1), _sockets(pokoj, 2), _sockets(kuchynka, 2),
							{"kind": "loads_run", "room": kuchynka, "appliances": ["kettle", "heater"], "seconds": 300.0, "max_drop": 4.0},
							{"kind": "fed_from_subpanel", "rooms": [pokoj, kuchynka]}])
		"boiler_nt":
			return _make(id, _t("Bojler na nízký tarif"), _t("Paní Veselá"),
					_t("Elektrárna nám dala levnější noční proud, ale bojler topí pořád, i ve dne za drahý. Ať topí jen v nízkém tarifu — přes stykač a přijímač HDO. A revizák ho prý nepustí, protože nemá ochranný vodič."),
					FloorPlan.PLAN_GARAGE, 11000.0, 5500.0, 3,
					[{"kind": "boiler_low_tariff"}])
		"boiler_spd":
			return _make(id, _t("Bojler a svodič přepětí"), _t("Paní Veselá"),
					_t("Do dílny chceme bojler na teplou vodu, na vlastní jistič 16 A. Loni nám bouřka spálila router, tak chceme i svodič přepětí v rozvaděči. A manžel tvrdí, že venkovní zásuvku zapojoval kamarád nějak bokem."),
					FloorPlan.PLAN_GARAGE, 9000.0, 5000.0, 3,
					[{"kind": "boiler_own_breaker", "rating": 16.0}, {"kind": "spd_ok"}])
		"hall_light":
			return _make(id, _t("Světlo do chodby"), _t("Paní Nováková"),
					_t("V chodbě mi nesvítí vůbec nic. Chtěla bych jedno stropní světlo a u dveří vypínač, kterým ho rozsvítím."),
					FloorPlan.PLAN_KITCHEN, 2500.0, 1200.0, 1,
					[_light(hall, 1)])
		"kitchen_sockets":
			return _make(id, _t("Zásuvky v kuchyni"), _t("Pan Dvořák"),
					_t("Do kuchyně potřebuji alespoň dvě zásuvky na konvici a toustovač. Chci je na vlastním jističi 16 A a za proudovým chráničem, ať se nikomu nic nestane."),
					FloorPlan.PLAN_KITCHEN, 2600.0, 1800.0, 1,
					[_sockets(kitchen, 2), _own_breaker(kitchen, 16.0), {"kind": "rcd_sockets"}])
		"fix_tripping":
			return _make(id, _t("Vypadává jistič"), _t("Paní Svobodová"),
					_t("Jakmile v kuchyni zapnu rychlovarnou konvici, jistič vypadne. Zásuvky zapojil bratranec a nevím, co udělal špatně. Opravte to, ať konvice vydrží běžet."),
					FloorPlan.PLAN_KITCHEN, 2700.0, 1500.0, 2,
					[_sockets(kitchen, 3), {"kind": "kettle_runs", "seconds": 300.0}])
		"staircase":
			return _make(id, _t("Schodišťové světlo"), _t("Pan Černý"),
					_t("Chodba je dlouhá a tmavá. Světlo chci rozsvítit i zhasnout z obou jejích konců, aby člověk nemusel chodit potmě."),
					FloorPlan.PLAN_KITCHEN, 3200.0, 2500.0, 2,
					[_light(hall, 2)])
		"fix_pe":
			return _make(id, _t("Zásuvka bez ochranného vodiče"), _t("Pan Procházka"),
					_t("Revizní technik řekl, že jedna zásuvka v kuchyni nemá ochranný vodič. Najděte závadu a zásuvku opravte."),
					FloorPlan.PLAN_KITCHEN, 2700.0, 1800.0, 2,
					[_sockets(kitchen, 3), {"kind": "pe_ok"}])
		"flat":
			var reqs: Array[Dictionary] = []
			for room: String in rooms:
				reqs.append(_light(room, 1))
			reqs.append(_sockets(living, 2))
			reqs.append(_sockets(bedroom, 2))
			reqs.append(_sockets(bath, 1))
			reqs.append({"kind": "rcd_sockets"})
			return _make(id, _t("Celý byt 2+kk"), _t("Rodina Králova"),
					_t("Kupujeme nový byt 2+kk bez elektřiny. V každé místnosti chceme světlo s vypínačem, v obýváku a v ložnici aspoň dvě zásuvky, v koupelně jednu. Všechny zásuvky musí být za chráničem."),
					FloorPlan.PLAN_FLAT, 8500.0, 6000.0, 3, reqs)
	return {}


## One requirement as a short Czech bullet for the job panel ("" for an unknown kind).
static func requirement_text(req: Dictionary) -> String:
	var room: String = str(req.get("room", ""))
	match str(req.get("kind", "")):
		"light_switched":
			var n: int = int(req["switches"])
			return _t("Světlo v místnosti %s ovládané z %d %s") % [room, n, _t("místa") if n < 5 else _t("míst")]
		"sockets":
			var m: int = int(req["min"])
			return _t("Aspoň %d %s v místnosti %s") % [m, _t("zásuvka") if m == 1 else (_t("zásuvky") if m < 5 else _t("zásuvek")), room]
		"own_breaker":
			return _t("Zásuvky v místnosti %s na vlastním jističi B%d") % [room, int(req["rating"])]
		"rcd_sockets":
			return _t("Zásuvky za chráničem 30 mA")
		"kettle_runs":
			var secs: int = int(req["seconds"])
			var dur: String = _t("%d minut") % (secs / 60) if secs % 60 == 0 and secs >= 300 else _t("%d s") % secs
			return _t("Konvice v každé zásuvce v kuchyni vydrží %s") % dur
		"pe_ok":
			return _t("Všechny zásuvky mají funkční ochranný vodič PE")
		"outdoor_sockets":
			return _t("Aspoň %d venkovní zásuvka IP44 za chráničem") % int(req["min"])
		"loads_run":
			var names: PackedStringArray = PackedStringArray()
			for a: String in req["appliances"]:
				names.append(str(Catalog.appliance(a)["name"]).to_lower())
			return _t("V místnosti %s běží %s zároveň, úbytek napětí nejvýš %d %%") % [room, _t(" a ").join(names), int(req["max_drop"])]
		"boiler_own_breaker":
			return _t("Bojler na vlastním jističi B%d") % int(req["rating"])
		"spd_ok":
			return _t("Svodič přepětí za hlavním vypínačem, PE na liště PE")
		"boiler_low_tariff":
			return _t("Bojler spínaný stykačem jen v nízkém tarifu (HDO)")
		"fed_from_subpanel":
			return _t("Vše v chatě napájené z podružné rozvodnice")
		"light_buttons":
			if str(req["relay"]) == "stair_timer":
				return _t("Světlo v místnosti %s z %d tlačítek přes schodišťový automat") % [room, int(req["buttons"])]
			return _t("Světlo v místnosti %s z %d tlačítek přes impulzní relé") % [room, int(req["buttons"])]
	return ""


## Fresh start installation of a job (repair jobs: the broken prebuilt one). Null when the id is unknown.
static func start(id: String) -> Installation:
	match id:
		"hall_light", "kitchen_sockets", "staircase":
			return _typical(FloorPlan.PLAN_KITCHEN)
		"flat":
			return Installation.new_default(FloorPlan.PLAN_FLAT)
		"fix_tripping":
			return _start_tripping()
		"fix_pe":
			return _start_pe()
		"garage_outdoor":
			var g1: GarageBuilder = GarageBuilder.new()
			g1.garage_light_switching_n()
			return g1.done()
		"workshop":
			var g2: GarageBuilder = GarageBuilder.new()
			g2.garage_socket_without_pe()
			return g2.done()
		"boiler_spd":
			var g3: GarageBuilder = GarageBuilder.new()
			g3.outdoor_socket_outside_rcd()
			return g3.done()
		"garage_timer":
			var g4: GarageBuilder = GarageBuilder.new()
			g4.switched_light(GarageBuilder.LIGHT, GarageBuilder.SWITCH, g4.extra_breaker("breaker_b20"), true)
			return g4.done()
		"cabin":
			var g7: GarageBuilder = GarageBuilder.new(FloorPlan.PLAN_CABIN)
			g7.subpanel_fed(false)
			return g7.done()
		"boiler_nt":
			var g6: GarageBuilder = GarageBuilder.new()
			g6.boiler_on_b16(false)
			return g6.done()
		"workshop_impulse":
			var g5: GarageBuilder = GarageBuilder.new()
			g5.switched_light(GarageBuilder.WORKSHOP_LIGHT, GarageBuilder.WORKSHOP_SWITCH, "b10_1", false)
			return g5.done()
	return null


static func _typical(plan_id: String) -> Installation:
	var ctl: EditorController = EditorController.new(Installation.new_default(plan_id))
	AcceptanceBuilder.new(ctl).insert_typical_panel()
	return ctl.inst


static func _kitchen() -> Dictionary:
	var ctl: EditorController = EditorController.new(Installation.new_default(FloorPlan.PLAN_KITCHEN))
	var b: AcceptanceBuilder = AcceptanceBuilder.new(ctl)
	b.insert_typical_panel()
	b.main_switch(false)
	var k: Dictionary = b.build_kitchen()
	b.main_switch(true)
	k["inst"] = ctl.inst
	return k


static func _start_tripping() -> Installation:
	var k: Dictionary = _kitchen()
	var inst: Installation = k["inst"]
	var p: String = Installation.PANEL_ID + "/"
	var b6: String = inst.add_din("breaker_b6")
	# The B6 takes the place of the B16: its in/out terminals inherit the B16's wires.
	for end: String in inst.connections.keys():
		var point: String = str(inst.connections[end])
		if point == p + "b16_1/in" or point == p + "b16_1/out":
			inst.disconnect_wire(end)
			inst.connect_wire(end, p + b6 + "/" + point.get_slice("/", 2))
	inst.remove_din("b16_1")
	inst.set_appliance(str(k["k1"]), "kettle")
	return inst


## Relies on the builder's wire naming: a conductor end is "<cable>.<core>/<a|b>", so the PE core
## arriving at socket 2 is the ".PE/b" end of the k1-k2 cable.
static func _start_pe() -> Installation:
	var k: Dictionary = _kitchen()
	var inst: Installation = k["inst"]
	var socket: String = str(k["k2"])
	for end: String in inst.connections.keys():
		if end.contains(".PE/b") and inst.connections[end] == socket + "/PE":
			inst.disconnect_wire(end)
			return inst
	push_error("JobCatalog: no PE wire found at socket 2 of fix_pe")
	return inst


static func _make(id: String, title: String, customer: String, brief: String, plan_id: String,
		budget: float, reward: float, difficulty: int, requirements: Array[Dictionary]) -> Dictionary:
	return {"id": id, "title": title, "customer": customer, "brief": brief, "plan_id": plan_id,
			"budget": budget, "reward": reward, "difficulty": difficulty, "requirements": requirements}


static func _light(room: String, switches: int) -> Dictionary:
	return {"kind": "light_switched", "room": room, "switches": switches}


static func _sockets(room: String, min_count: int) -> Dictionary:
	return {"kind": "sockets", "room": room, "min": min_count}


static func _own_breaker(room: String, rating: float) -> Dictionary:
	return {"kind": "own_breaker", "room": room, "rating": rating}


static func _t(text: String) -> String:
	return String(TranslationServer.translate(text))
