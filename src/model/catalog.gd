class_name Catalog
extends RefCounted
## Static catalog data: devices, DIN apparatus, cables, appliances, WAGOs.

const COLOR_PE: Color = Color(0.75, 0.8, 0.1)  # green-yellow (UI may stripe it)
const COLOR_L: Color = Color(0.55, 0.33, 0.15)  # brown
const COLOR_N: Color = Color(0.15, 0.4, 0.85)  # blue
const COLOR_BLACK: Color = Color(0.08, 0.08, 0.08)
const COLOR_GREY: Color = Color(0.55, 0.55, 0.55)

const CABLE_ROUTE_HEIGHT: float = 2.4  # m, height at which cables run
const GRID: float = 0.1  # m
const TERMINAL_CAPACITY: int = 2  # wire ends per device terminal

const JUMPER_SECTION: float = 6.0  # mm^2
const JUMPER_LENGTH: float = 0.2  # m
const JUMPER_PRICE: float = 5.0  # Kc

const BOILER_POWER: float = 2000.0  # W, fixed load of the boiler (always heating in stage 1)

const _DEVICES: Dictionary = {
	"socket": {"name": "Zásuvka 230 V", "terminals": ["L", "N", "PE"], "height": 0.3, "price": 120.0, "wall": true},
	"switch_1": {"name": "Vypínač řaz. 1", "terminals": ["L", "1"], "height": 1.2, "price": 120.0, "wall": true},
	"switch_5": {"name": "Vypínač řaz. 5", "terminals": ["L", "1", "2"], "height": 1.2, "price": 150.0, "wall": true},
	"switch_6": {"name": "Vypínač řaz. 6", "terminals": ["C", "1", "2"], "height": 1.2, "price": 130.0, "wall": true},
	"switch_7": {"name": "Vypínač řaz. 7", "terminals": ["A1", "A2", "B1", "B2"], "height": 1.2, "price": 200.0, "wall": true},
	"button": {"name": "Tlačítko (zapíná jen při stisku)", "terminals": ["L", "1"], "height": 1.2, "price": 110.0, "wall": true},
	"socket_outdoor": {"name": "Venkovní zásuvka IP44", "terminals": ["L", "N", "PE"], "height": 0.4, "price": 160.0, "wall": true},
	"boiler": {"name": "Bojler 80 l (2 kW)", "terminals": ["L", "N", "PE"], "height": 1.6, "price": 4500.0, "wall": true},
	"light": {"name": "Stropní světlo 60 W", "terminals": ["L", "N", "PE"], "height": 2.6, "price": 400.0, "wall": false},
	"junction_box": {"name": "Odbočná krabice", "terminals": [], "height": 2.3, "price": 25.0, "wall": true},
	"panel": {"name": "Rozvodnice", "terminals": ["supply.L", "supply.PEN", "bar.N", "bar.PE"], "height": 1.5, "price": 600.0, "wall": true, "din_rail": true},
	# fed by a cable from the main panel: L onto a DIN input, N and PE onto its own bars
	"subpanel": {"name": "Podružná rozvodnice", "terminals": ["bar.N", "bar.PE"], "height": 1.5, "price": 900.0, "wall": true, "din_rail": true},
}

const _DIN: Dictionary = {
	"main_switch": {"name": "Hlavní vypínač 2P 40 A", "terminals": ["L_in", "L_out", "N_in", "N_out"], "price": 250.0, "prefix": "hv", "rating": 40.0, "kind": "main_switch", "modules": 2},
	"rcd": {"name": "Chránič 2P 40 A/30 mA", "terminals": ["L_in", "L_out", "N_in", "N_out"], "price": 900.0, "prefix": "fi", "rating": 40.0, "kind": "rcd", "modules": 2},
	"rcbo_b10": {"name": "Chráničojistič B10/30 mA", "terminals": ["L_in", "L_out", "N_in", "N_out"], "price": 1100.0, "prefix": "rb10_", "rating": 10.0, "kind": "rcbo", "modules": 2, "curve": "B", "residual": 0.03},
	"rcbo_b16": {"name": "Chráničojistič B16/30 mA", "terminals": ["L_in", "L_out", "N_in", "N_out"], "price": 1100.0, "prefix": "rb16_", "rating": 16.0, "kind": "rcbo", "modules": 2, "curve": "B", "residual": 0.03},
	"rcbo_b20": {"name": "Chráničojistič B20/30 mA", "terminals": ["L_in", "L_out", "N_in", "N_out"], "price": 1100.0, "prefix": "rb20_", "rating": 20.0, "kind": "rcbo", "modules": 2, "curve": "B", "residual": 0.03},
	# surge protection T1+T2 (L-N and N-PE): L and N on top, PE below; passes no current
	"spd": {"name": "Svodič přepětí T1+T2", "terminals": ["L_in", "N_in", "PE"], "price": 1900.0, "prefix": "spd", "kind": "spd", "modules": 2},
	# relays driven by push-buttons; the lever switches the contact by hand
	"stair_timer": {"name": "Schodišťový automat", "terminals": ["L_in", "N_in", "3", "out"], "price": 650.0, "prefix": "aut", "kind": "relay", "relay": "timer", "modules": 2},
	"impulse_relay": {"name": "Impulzní relé", "terminals": ["A1_in", "L_in", "A2", "out"], "price": 550.0, "prefix": "ir", "kind": "relay", "relay": "impulse", "modules": 2},
	"contactor": {"name": "Stykač 25 A", "terminals": ["A1_in", "L_in", "A2", "out"], "price": 900.0, "prefix": "km", "kind": "relay", "relay": "contactor", "modules": 2},
	"hdo": {"name": "Přijímač HDO", "terminals": ["L_in", "N_in", "out"], "price": 1500.0, "prefix": "hdo", "kind": "relay", "relay": "hdo", "modules": 2},
	"breaker_b6": {"name": "Jistič B6", "terminals": ["in", "out"], "price": 120.0, "prefix": "b6_", "rating": 6.0, "kind": "breaker", "modules": 1, "curve": "B"},
	"breaker_b10": {"name": "Jistič B10", "terminals": ["in", "out"], "price": 120.0, "prefix": "b10_", "rating": 10.0, "kind": "breaker", "modules": 1, "curve": "B"},
	"breaker_b13": {"name": "Jistič B13", "terminals": ["in", "out"], "price": 120.0, "prefix": "b13_", "rating": 13.0, "kind": "breaker", "modules": 1, "curve": "B"},
	"breaker_b16": {"name": "Jistič B16", "terminals": ["in", "out"], "price": 120.0, "prefix": "b16_", "rating": 16.0, "kind": "breaker", "modules": 1, "curve": "B"},
	"breaker_b20": {"name": "Jistič B20", "terminals": ["in", "out"], "price": 120.0, "prefix": "b20_", "rating": 20.0, "kind": "breaker", "modules": 1, "curve": "B"},
	"breaker_b25": {"name": "Jistič B25", "terminals": ["in", "out"], "price": 120.0, "prefix": "b25_", "rating": 25.0, "kind": "breaker", "modules": 1, "curve": "B"},
	"breaker_b32": {"name": "Jistič B32", "terminals": ["in", "out"], "price": 120.0, "prefix": "b32_", "rating": 32.0, "kind": "breaker", "modules": 1, "curve": "B"},
	"breaker_c10": {"name": "Jistič C10", "terminals": ["in", "out"], "price": 150.0, "prefix": "c10_", "rating": 10.0, "kind": "breaker", "modules": 1, "curve": "C"},
	"breaker_c16": {"name": "Jistič C16", "terminals": ["in", "out"], "price": 150.0, "prefix": "c16_", "rating": 16.0, "kind": "breaker", "modules": 1, "curve": "C"},
	"breaker_c20": {"name": "Jistič C20", "terminals": ["in", "out"], "price": 150.0, "prefix": "c20_", "rating": 20.0, "kind": "breaker", "modules": 1, "curve": "C"},
}

const _CABLES: Dictionary = {
	"cyky_3x1_5": {"name": "CYKY-J 3x1,5", "section": 1.5, "colors": [0, 1, 2], "price_per_m": 25.0},
	"cyky_3x2_5": {"name": "CYKY-J 3x2,5", "section": 2.5, "colors": [0, 1, 2], "price_per_m": 40.0},
	"cyky_3x4": {"name": "CYKY-J 3x4", "section": 4.0, "colors": [0, 1, 2], "price_per_m": 65.0},
	"cyky_3x6": {"name": "CYKY-J 3x6", "section": 6.0, "colors": [0, 1, 2], "price_per_m": 95.0},
	"cyky_3x10": {"name": "CYKY-J 3x10", "section": 10.0, "colors": [0, 1, 2], "price_per_m": 160.0},
	"cyky_4x1_5": {"name": "CYKY-J 4x1,5", "section": 1.5, "colors": [0, 1, 3, 4], "price_per_m": 35.0},
	# no green-yellow core: the usual cable from a box to a switch (the switch needs no PE)
	"cyky_o_3x1_5": {"name": "CYKY-O 3x1,5", "section": 1.5, "colors": [1, 3, 4], "names": ["L1", "L2", "L3"], "price_per_m": 30.0},
	# single conductors (CY / H07V-U) for pulling into a conduit, one colour each
	"cy_1_5_brown": {"name": "CY 1,5 hnědý", "section": 1.5, "colors": [1], "names": ["L"], "price_per_m": 8.0},
	"cy_1_5_black": {"name": "CY 1,5 černý", "section": 1.5, "colors": [3], "names": ["L2"], "price_per_m": 8.0},
	"cy_1_5_grey": {"name": "CY 1,5 šedý", "section": 1.5, "colors": [4], "names": ["L3"], "price_per_m": 8.0},
	"cy_1_5_blue": {"name": "CY 1,5 modrý", "section": 1.5, "colors": [2], "names": ["N"], "price_per_m": 8.0},
	"cy_1_5_pe": {"name": "CY 1,5 zelenožlutý", "section": 1.5, "colors": [0], "names": ["PE"], "price_per_m": 8.0},
}

const _APPLIANCES: Dictionary = {
	"kettle": {"name": "Rychlovarná konvice", "power": 2200.0, "fault_r": 0.0},
	"heater": {"name": "Přímotop", "power": 2000.0, "fault_r": 0.0},
	"washer": {"name": "Pračka", "power": 2200.0, "fault_r": 0.0},
	"welder": {"name": "Svářečka", "power": 3500.0, "fault_r": 0.0},
	"lamp": {"name": "Lampička", "power": 40.0, "fault_r": 0.0},
	"washer_faulty": {"name": "Vadná pračka", "power": 2200.0, "fault_r": 2000.0},
}

const _WAGOS: Dictionary = {
	"wago_3": {"name": "WAGO 3 otvory", "slots": 3, "price": 12.0},
	"wago_5": {"name": "WAGO 5 otvorů", "slots": 5, "price": 18.0},
}


static func _strings(src: Array) -> Array[String]:
	var out: Array[String] = []
	for s: Variant in src:
		out.append(str(s))
	return out


static func _translated(d: Dictionary) -> Dictionary:
	var out: Dictionary = d.duplicate(true)
	out["name"] = TranslationServer.translate(str(d["name"]))
	return out


## Devices with a DIN rail, N and PE bars and jumpers: the main panel and sub-panels.
static func has_din_rail(type_id: String) -> bool:
	return bool(_DEVICES.get(type_id, {}).get("din_rail", false))


## Sockets of every kind (indoor and outdoor): they take appliances and count as sockets in jobs.
static func is_socket(type_id: String) -> bool:
	return type_id == "socket" or type_id == "socket_outdoor"


static func device(type_id: String) -> Dictionary:
	if not _DEVICES.has(type_id):
		return {}
	var out: Dictionary = _translated(_DEVICES[type_id])
	out["terminals"] = _strings(_DEVICES[type_id]["terminals"])
	return out


static func din(type_id: String) -> Dictionary:
	if not _DIN.has(type_id):
		return {}
	var out: Dictionary = _translated(_DIN[type_id])
	out["terminals"] = _strings(_DIN[type_id]["terminals"])
	return out


## DIN types of one kind in catalog order (breakers: B6..B32, then C10..C20).
static func din_types(kind: String) -> Array[String]:
	var out: Array[String] = []
	for t: String in _DIN:
		if _DIN[t].get("kind", "") == kind:
			out.append(t)
	return out


## Short per-module label: "B16", "C10", "FI", "HV".
static func din_short(type_id: String) -> String:
	if not _DIN.has(type_id):
		return type_id
	var d: Dictionary = _DIN[type_id]
	match str(d["kind"]):
		"main_switch":
			return TranslationServer.translate("HV")
		"rcd":
			return TranslationServer.translate("FI")
		"breaker":
			return "%s%d" % [d["curve"], int(d["rating"])]
		"rcbo":
			return "%s/%s%d" % [TranslationServer.translate("FI"), d["curve"], int(d["rating"])]
		"spd":
			return "SPD"
		"relay":
			match str(d["relay"]):
				"timer":
					return TranslationServer.translate("AUT")
				"contactor":
					return TranslationServer.translate("KM")
				"hdo":
					return "HDO"
			return TranslationServer.translate("IR")
	return type_id


static func cable(type_id: String) -> Dictionary:
	if not _CABLES.has(type_id):
		return {}
	var palette: Array[Color] = [COLOR_PE, COLOR_L, COLOR_N, COLOR_BLACK, COLOR_GREY]
	var src: Dictionary = _CABLES[type_id]
	var out: Dictionary = _translated(src)
	var cores: Array[Color] = []
	for i: int in src["colors"]:
		cores.append(palette[i])
	out["cores"] = cores
	# PE, L, N / PE, L1, L2, L3, unless the cable names its cores (CYKY-O, single CY conductors)
	if src.has("names"):
		out["core_names"] = _strings(src["names"])
	else:
		out["core_names"] = _strings(["PE", "L", "N"] if cores.size() == 3 else ["PE", "L1", "L2", "L3"])
	out.erase("colors")
	out.erase("names")
	return out


static func appliance(id: String) -> Dictionary:
	return _translated(_APPLIANCES[id]) if _APPLIANCES.has(id) else {}


static func wago(id: String) -> Dictionary:
	return _translated(_WAGOS[id]) if _WAGOS.has(id) else {}
