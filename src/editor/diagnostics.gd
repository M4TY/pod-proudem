class_name Diagnostics
extends RefCounted
## "Proč to nefunguje?" — explains in plain Czech why a light or a socket does not work.
## The simulation decides only the verdict (it works / it does not); the cause is found in a graph
## built from the model: nodes are connection points and conductor ends, edges are conductors,
## connections and switch/DIN contacts (open contacts are kept as edges marked "open").

const SUPPLY_L: String = Installation.PANEL_ID + "/supply.L"
const BAR_N: String = Installation.PANEL_ID + "/bar.N"
const BAR_PE: String = Installation.PANEL_ID + "/bar.PE"
const MAX_LOOSE_ENDS: int = 3
const PROTECTIVE_CORE: String = "PE"

enum Kind { WIRE, LINK, SWITCH, BREAKER, RCD, MAIN }


## Sentences explaining the state of a light or socket; the first one is the verdict.
static func explain(ctl: EditorController, device_id: String) -> Array[String]:
	ctl.tick(0.0)
	var d: PlacedDevice = ctl.inst.devices.get(device_id)
	if d == null or (d.type_id != "light" and d.type_id != "socket"):
		return [_tr("Diagnostika umí jen světla a zásuvky.")] as Array[String]
	var out: Array[String] = []
	var st: Dictionary = ctl.device_state(device_id)
	if d.type_id == "light":
		if bool(st.get("lit", false)) and _fully_supplied(ctl, device_id, st):
			out.append(_tr("Funguje."))
		else:
			out.append_array(_wiring_or_unknown(ctl, device_id))
	else:
		var app: Load = ctl.sim.circuit.get_element(device_id + CircuitBuilder.APPLIANCE_ELEMENT_SUFFIX) as Load
		var voltage: float = float(st.get("voltage", 0.0))
		if app == null:
			var faults: Array[String] = _wiring(ctl, device_id)
			if not faults.is_empty():
				out.append_array(faults)
			elif voltage >= SimConstants.LIVE_VOLTAGE:
				out.append(_tr("Zásuvka má %d V — připoj spotřebič.") % roundi(voltage))
			else:
				out.append(_unknown())
		elif not app.on:
			out.append(_tr("Spotřebič je vypnutý — klikni Rukou na zásuvku."))
			out.append_array(_wiring(ctl, device_id))
		elif app.current > SimConstants.LIGHT_LIT_CURRENT and _fully_supplied(ctl, device_id, st):
			out.append(_tr("Funguje."))
		else:
			out.append_array(_wiring_or_unknown(ctl, device_id))
	var overload: String = _overload(ctl, device_id)
	if not overload.is_empty():
		out.append(overload)
	return out


## Id of the DIN breaker the phase runs through to the device, "" when none.
static func circuit_of(ctl: EditorController, device_id: String) -> String:
	ctl.tick(0.0)
	return _circuit_of(ctl, device_id)


## circuit_of() without syncing the simulation first.
static func _circuit_of(ctl: EditorController, device_id: String) -> String:
	var r: Dictionary = _search(_graph(ctl, true), SUPPLY_L, device_id + "/L", true, [])
	if r["found"]:
		for e: Dictionary in r["path"]:
			if e["kind"] == Kind.BREAKER:
				return e["el"]
	return ""


# ---- diagnosis ----

## Full mains voltage across the device and a closed neutral path from the N bar (not a series hookup).
static func _fully_supplied(ctl: EditorController, device_id: String, st: Dictionary) -> bool:
	if float(st.get("voltage", 0.0)) < SimConstants.DIAG_FULL_VOLTAGE:
		return false
	return _search(_graph(ctl, false), BAR_N, device_id + "/N", false, [BAR_PE])["found"]


static func _wiring_or_unknown(ctl: EditorController, device_id: String) -> Array[String]:
	var faults: Array[String] = _wiring(ctl, device_id)
	if faults.is_empty():
		faults.append(_unknown())
	return faults


static func _unknown() -> String:
	return _tr("Příčinu se nepodařilo najít — změř napětí mezi L a N.")


## Wiring faults on the way of the phase and the neutral to the device; [] when none found.
static func _wiring(ctl: EditorController, device_id: String) -> Array[String]:
	var l_term: String = device_id + "/L"
	var n_term: String = device_id + "/N"
	var full: Dictionary = _graph(ctl, true)
	var local: Dictionary = _graph(ctl, false)
	var phase: Dictionary = _search(full, SUPPLY_L, l_term, true, [])
	# N joined to PE downstream of the RCD (PE and the N bar meet only upstream, at the PEN split)
	var n_on_pe: bool = _search(local, BAR_PE, n_term, false, [BAR_N])["found"]
	if n_on_pe and phase["found"] and (phase["path"] as Array).any(func(e: Dictionary) -> bool: return e["kind"] == Kind.RCD):
		return [_tr("Nulák je spojený s PE — chránič vybaví.")] as Array[String]
	var series: String = _series(ctl, local, device_id)
	if not series.is_empty():
		return [series] as Array[String]
	if not phase["found"]:
		return [_unreached(ctl, full, l_term, device_id, true)] as Array[String]
	if int(phase["cost"]) > 0:
		return [_open_sentence(ctl, local, device_id, phase["path"])] as Array[String]
	if _search(full, SUPPLY_L, n_term, false, [])["found"]:
		var fed_from: String = _other_load_terminal(ctl, local, device_id, "N", "L")
		if not fed_from.is_empty():
			return [_tr("Nulák prvku %s vede na fázi (svorku L prvku %s).") \
				% [CircuitBuilder.display_name(ctl.inst, device_id), CircuitBuilder.display_name(ctl.inst, fed_from)]] as Array[String]
		return [_tr("Na svorce N je fáze — N musí vést na lištu N.")] as Array[String]
	# neutral: strictly from the N bar, never back through the DIN poles or over the PE bar
	var neutral: Dictionary = _search(local, BAR_N, n_term, true, [BAR_PE])
	if not neutral["found"]:
		if n_on_pe:
			return [_tr("Nulák je spojený s PE — patří na lištu N, ne na PE.")] as Array[String]
		return [_unreached(ctl, local, n_term, device_id, false)] as Array[String]
	if int(neutral["cost"]) > 0:
		return [_open_sentence(ctl, local, device_id, neutral["path"])] as Array[String]
	return [] as Array[String]


## A terminal of the device wired straight to the opposite terminal of another load, and the device
## really sees a reduced voltage: the two are in series. Not a series hookup when the device's own L and
## N are wired together (a short) or when the voltage is full or near zero.
static func _series(ctl: EditorController, local: Dictionary, device_id: String) -> String:
	var u: float = float(ctl.device_state(device_id).get("voltage", 0.0))
	if u <= SimConstants.DIAG_SERIES_MIN_VOLTAGE or u >= SimConstants.DIAG_FULL_VOLTAGE:
		return ""
	if _component(local, device_id + "/L", [BAR_N, BAR_PE], true).has(device_id + "/N"):
		return ""
	for pair: Array in [["L", "N"], ["N", "L"]]:
		var other: String = _other_load_terminal(ctl, local, device_id, str(pair[0]), str(pair[1]))
		if not other.is_empty():
			return _tr("%s má jen %d V — je v sérii s prvkem %s: nulák jednoho vede na svorku L druhého.") \
				% [CircuitBuilder.display_name(ctl.inst, device_id), roundi(u), CircuitBuilder.display_name(ctl.inst, other)]
	return ""


## Another load whose terminal `theirs` is closed-wired (bars excluded) to this device's terminal `mine`; "" if none.
static func _other_load_terminal(ctl: EditorController, local: Dictionary, device_id: String, mine: String, theirs: String) -> String:
	for node: String in _component(local, device_id + "/" + mine, [BAR_N, BAR_PE], true):
		var dev: String = node.get_slice("/", 0)
		if dev != device_id and node == dev + "/" + theirs and _is_load(ctl, dev):
			return dev
	return ""


## A light, or a socket with an appliance plugged in.
static func _is_load(ctl: EditorController, dev: String) -> bool:
	var d: PlacedDevice = ctl.inst.devices.get(dev)
	if d == null:
		return false
	return d.type_id == "light" or (d.type_id == "socket" and not d.appliance.is_empty())


## Names the first open element on the path.
static func _open_sentence(ctl: EditorController, local: Dictionary, device_id: String, path: Array) -> String:
	var inst: Installation = ctl.inst
	for e: Dictionary in path:
		if not e["open"]:
			continue
		match int(e["kind"]):
			Kind.MAIN:
				return _tr("Hlavní vypínač je vypnutý.")
			Kind.RCD:
				if _faulty_appliance(inst, device_id):
					return _tr("Chránič vybavil kvůli poruše spotřebiče v této zásuvce (průraz na kostru) — odpoj ho.")
				return _tr("Chránič vybavil — zapni ho.")
			Kind.BREAKER:
				var out_node: String = Installation.PANEL_ID + "/" + str(e["el"]) + "/out"
				var behind: Array[String] = _component(local, out_node, [], true)
				if behind.has(BAR_N) or behind.has(BAR_PE):
					return _tr("%s je vypnutý a za ním je zkrat. Najdi ho, než ho zapneš.") % CircuitBuilder.display_name(inst, e["el"])
				return _tr("%s je vypnutý.") % CircuitBuilder.display_name(inst, e["el"])
			Kind.SWITCH:
				if int(e["gang"]) >= 0:
					return _tr("%s — klapka %d je rozepnutá — přepni ji.") % [CircuitBuilder.display_name(inst, e["el"]), int(e["gang"]) + 1]
				return _tr("%s je rozepnutý — přepni ho.") % CircuitBuilder.display_name(inst, e["el"])
	return _unknown()


## The terminal cannot be reached from the panel even through open contacts: point at loose ends.
static func _unreached(ctl: EditorController, g: Dictionary, terminal: String, device_id: String, phase: bool) -> String:
	var inst: Installation = ctl.inst
	var blocked: Array[String] = []
	if not phase:
		blocked.append(BAR_PE)
	var comp: Array[String] = _component(g, terminal, blocked)
	if phase and (comp.has(BAR_N) or comp.has(BAR_PE)):
		return _tr("Fáze nedojde: svorka L je spojená s nulovým nebo ochranným vodičem.")
	var loose: Array[String] = []
	var touched: Dictionary = {}  # devices the device-side wiring passes through
	for node: String in comp:
		touched[_node_device(inst, node)] = true
		if _is_loose_end(inst, node):
			loose.append(node)
	# the gap seen from the panel side: loose ends hanging off the supply in those same devices
	var source: String = SUPPLY_L if phase else BAR_N
	for node: String in _component(g, source, blocked):
		if _is_loose_end(inst, node) and touched.has(_node_device(inst, node)) and not loose.has(node):
			loose.append(node)
	if loose.is_empty() and not inst.connections.values().has(terminal):
		loose = _loose_in_device(inst, device_id, terminal.get_slice("/", 1))
	var head: String = _tr("Fáze nedojde: %s.") if phase else _tr("Nulový vodič nedojde: %s.")
	if loose.is_empty():
		return _tr("Svorka L není propojená s rozvodnicí.") if phase else _tr("Svorka N není propojená s rozvodnicí.")
	var items: Array[String] = []
	for end: String in loose.slice(0, MAX_LOOSE_ENDS):
		items.append(_loose_label(inst, end))
	return head % ", ".join(items)


## Device a graph node lies in: the device of a point, or the device a conductor end lies in.
static func _node_device(inst: Installation, node: String) -> String:
	var head: String = node.get_slice("/", 0)
	var w: Wire = inst.wires.get(head)
	if w == null:
		return head
	if w.cable_id.is_empty():
		return Installation.PANEL_ID
	var c: Cable = inst.cables[w.cable_id]
	return c.from_device if node.ends_with("/a") else c.to_device


## The device is a socket whose plugged-in appliance has an insulation fault (L to its PE).
static func _faulty_appliance(inst: Installation, device_id: String) -> bool:
	var d: PlacedDevice = inst.devices.get(device_id)
	if d == null or d.type_id != "socket" or d.appliance.is_empty():
		return false
	return float(Catalog.appliance(d.appliance).get("fault_r", 0.0)) > 0.0


static func _is_loose_end(inst: Installation, node: String) -> bool:
	if not (node.ends_with("/a") or node.ends_with("/b")):
		return false
	return inst.wires.has(node.get_slice("/", 0)) and not inst.connections.has(node)


## Unconnected non-PE cores lying in the device, those named like the terminal first.
static func _loose_in_device(inst: Installation, device_id: String, terminal_name: String) -> Array[String]:
	var same: Array[String] = []
	var other: Array[String] = []
	for end: String in inst.ends_at(device_id):
		if not _is_loose_end(inst, end):
			continue
		var core: String = _core(inst.wires[end.get_slice("/", 0)])
		if core == PROTECTIVE_CORE:
			continue
		if core == terminal_name:
			same.append(end)
		else:
			other.append(end)
	same.append_array(other)
	return same


## "nezapojená žíla L kabelu k Krabice 1 (v Zásuvka 2)"
static func _loose_label(inst: Installation, end: String) -> String:
	var w: Wire = inst.wires[end.get_slice("/", 0)]
	if w.cable_id.is_empty():
		return _tr("nezapojená propojka v rozvodnici")
	var c: Cable = inst.cables[w.cable_id]
	var here: String = c.from_device if end.ends_with("/a") else c.to_device
	var there: String = c.to_device if end.ends_with("/a") else c.from_device
	return _tr("nezapojená žíla %s kabelu k %s (v %s)") % [_core(w), _device_name(inst, there), _device_name(inst, here)]


static func _core(w: Wire) -> String:
	return w.id.trim_prefix(w.cable_id + ".") if not w.cable_id.is_empty() else w.id


static func _device_name(inst: Installation, device_id: String) -> String:
	if device_id == Installation.PANEL_ID:
		return _tr("Rozvodnice")
	return CircuitBuilder.display_name(inst, device_id)


static func _overload(ctl: EditorController, device_id: String) -> String:
	var bid: String = _circuit_of(ctl, device_id)
	var b: Breaker = ctl.sim.circuit.get_element(bid) as Breaker if not bid.is_empty() else null
	if b == null or b.heat_ratio() <= SimConstants.BREAKER_OVERLOAD_HEAT_RATIO:
		return ""
	return _tr("%s je přetížený (teplo %d %%) — uber spotřebiče.") \
		% [CircuitBuilder.display_name(ctl.inst, bid), roundi(b.heat_ratio() * 100.0)]


# ---- graph ----

## node -> Array of edges {to, open, el, kind, gang}. Without DIN contacts when `with_din` is false.
static func _graph(ctl: EditorController, with_din: bool) -> Dictionary:
	var inst: Installation = ctl.inst
	var circuit: Circuit = ctl.sim.circuit
	var g: Dictionary = {}
	for wid: String in inst.wires:
		_edge(g, wid + "/a", wid + "/b", false, wid, Kind.WIRE)
	for end: String in inst.connections:
		_edge(g, end, inst.connections[end], false, "", Kind.LINK)
	for id: String in inst.devices:
		var sw: SwitchElement = circuit.get_element(id) as SwitchElement
		if sw == null or not (inst.devices[id] as PlacedDevice).type_id.begins_with("switch"):
			continue
		for ct: Array in _contacts(sw):
			_edge(g, id + "/" + str(ct[0]), id + "/" + str(ct[1]), not bool(ct[2]), id, Kind.SWITCH, int(ct[3]))
	if not with_din:
		return g
	for dn: Dictionary in (inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
		var did: String = dn["id"]
		var p: String = Installation.PANEL_ID + "/" + did + "/"
		match dn["type"]:
			"main_switch":
				for pole: String in ["l", "n"]:
					var pole_sw: SwitchElement = circuit.get_element(did + "." + pole) as SwitchElement
					if pole_sw != null:
						var up: String = pole.to_upper()
						_edge(g, p + up + "_in", p + up + "_out", not pole_sw.state[0], did + "." + pole, Kind.MAIN)
			"rcd":
				var rcd: Rcd = circuit.get_element(did) as Rcd
				if rcd != null:
					_edge(g, p + "L_in", p + "L_out", not rcd.closed, did, Kind.RCD)
					_edge(g, p + "N_in", p + "N_out", not rcd.closed, did, Kind.RCD)
			"breaker_b10", "breaker_b16":
				var b: Breaker = circuit.get_element(did) as Breaker
				if b != null:
					_edge(g, p + "in", p + "out", not b.closed, did, Kind.BREAKER)
	return g


## Every contact a switch can make: [terminal, terminal, closed, gang] (mirrors SwitchElement.branches()).
## The gang is the rocker index for SERIES_5 and -1 for single-rocker switches.
static func _contacts(sw: SwitchElement) -> Array:
	var s0: bool = sw.state[0]
	match sw.kind:
		SwitchElement.Kind.SINGLE_1:
			return [["L", "1", s0, -1]]
		SwitchElement.Kind.SERIES_5:
			return [["L", "1", s0, 0], ["L", "2", sw.state[1], 1]]
		SwitchElement.Kind.STAIR_6:
			return [["C", "1", not s0, -1], ["C", "2", s0, -1]]
		SwitchElement.Kind.CROSS_7:
			return [["A1", "B1", not s0, -1], ["A2", "B2", not s0, -1], ["A1", "B2", s0, -1], ["A2", "B1", s0, -1]]
	return []


static func _edge(g: Dictionary, a: String, b: String, open: bool, el: String, kind: Kind, gang: int = -1) -> void:
	if not g.has(a):
		g[a] = []
	if not g.has(b):
		g[b] = []
	(g[a] as Array).append({"to": b, "open": open, "el": el, "kind": kind, "gang": gang})
	(g[b] as Array).append({"to": a, "open": open, "el": el, "kind": kind, "gang": gang})


## 0-1 BFS (closed edge costs 0, open edge 1; open edges only when `use_open`).
## Returns {found, cost, path: Array of edges from start to goal}. `blocked` nodes are never entered.
static func _search(g: Dictionary, start: String, goal: String, use_open: bool, blocked: Array[String]) -> Dictionary:
	var dist: Dictionary = {start: 0}
	var prev: Dictionary = {}  # node -> [previous node, edge]
	var deque: Array[String] = [start]
	while not deque.is_empty():
		var u: String = deque.pop_front()
		for e: Dictionary in g.get(u, []):
			var v: String = e["to"]
			if blocked.has(v) or (bool(e["open"]) and not use_open):
				continue
			var w: int = 1 if bool(e["open"]) else 0
			var nd: int = int(dist[u]) + w
			if dist.has(v) and int(dist[v]) <= nd:
				continue
			dist[v] = nd
			prev[v] = [u, e]
			if w == 0:
				deque.push_front(v)
			else:
				deque.push_back(v)
	if not dist.has(goal):
		return {"found": false, "cost": -1, "path": []}
	var path: Array = []
	var node: String = goal
	while node != start:
		var step: Array = prev[node]
		path.push_front(step[1])
		node = step[0]
	return {"found": true, "cost": dist[goal], "path": path}


## Nodes reachable from `start` over all edges (only closed ones when `closed_only`), nearest first.
static func _component(g: Dictionary, start: String, blocked: Array[String], closed_only: bool = false) -> Array[String]:
	var seen: Dictionary = {start: true}
	var out: Array[String] = [start]
	var i: int = 0
	while i < out.size():
		for e: Dictionary in g.get(out[i], []):
			var v: String = e["to"]
			if not seen.has(v) and not blocked.has(v) and not (closed_only and bool(e["open"])):
				seen[v] = true
				out.append(v)
		i += 1
	return out


static func _tr(s: String) -> String:
	return TranslationServer.translate(s)
