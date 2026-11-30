class_name InstallationIO
extends RefCounted
## Converts an Installation to and from a JSON-friendly Dictionary (save files, undo snapshots).

const FORMAT_VERSION: int = 1
const _KEYS: Array[String] = ["version", "plan", "devices", "cables", "wires", "connections", "counters"]


static func to_dict(inst: Installation) -> Dictionary:
	var devices: Array = []
	for id: String in inst.devices:
		var d: PlacedDevice = inst.devices[id]
		devices.append({
			"id": d.id,
			"type_id": d.type_id,
			"position": _vec(d.position),
			"wagos": d.wagos.duplicate(true),
			"din": d.din.duplicate(true),
			"appliance": d.appliance,
			"cover": d.cover,
		})
	var cables: Array = []
	for id: String in inst.cables:
		var c: Cable = inst.cables[id]
		var path: Array = []
		for p: Vector2 in c.path:
			path.append(_vec(p))
		cables.append({
			"id": c.id,
			"type_id": c.type_id,
			"from_device": c.from_device,
			"to_device": c.to_device,
			"path": path,
			"wire_ids": Array(c.wire_ids),
		})
	var wires: Array = []
	for id: String in inst.wires:
		var w: Wire = inst.wires[id]
		wires.append({
			"id": w.id,
			"section": w.section,
			"color": w.color.to_html(),
			"length": w.length,
			"cable_id": w.cable_id,
			"owner": w.owner,
		})
	return {
		"version": FORMAT_VERSION,
		"plan": inst.plan.to_dict(),
		"devices": devices,
		"cables": cables,
		"wires": wires,
		"connections": inst.connections.duplicate(),
		"counters": inst._counters.duplicate(),
	}


## Returns {"ok": bool, "inst": Installation or null, "error": String}.
static func from_dict(d: Dictionary) -> Dictionary:
	var err: String = _build_error(d)
	if not err.is_empty():
		return {"ok": false, "inst": null, "error": err}
	var parsed: Variant = _parse(d)
	if parsed is String:
		return {"ok": false, "inst": null, "error": parsed}
	return {"ok": true, "inst": parsed, "error": ""}


static func _vec(v: Vector2) -> Array:
	return [v.x, v.y]


static func _is_vec(v: Variant) -> bool:
	if not (v is Array and (v as Array).size() == 2):
		return false
	return _is_num((v as Array)[0]) and _is_num((v as Array)[1])


static func _is_num(v: Variant) -> bool:
	return v is float or v is int


static func _to_vec(v: Array) -> Vector2:
	return Vector2(float(v[0]), float(v[1]))


static func _bad(what: String) -> String:
	return TranslationServer.translate("Soubor je poškozený: %s.") % what


## Structural checks that do not need the objects built.
static func _build_error(d: Dictionary) -> String:
	for k: String in _KEYS:
		if not d.has(k):
			return _bad(TranslationServer.translate("chybí položka „%s“") % k)
	if not _is_num(d["version"]) or int(d["version"]) != FORMAT_VERSION:
		return TranslationServer.translate("Soubor je z jiné verze hry.")
	if FloorPlan.from_dict(d["plan"]) == null:
		return _bad(TranslationServer.translate("neplatný půdorys"))
	if not (d["devices"] is Array and d["cables"] is Array and d["wires"] is Array \
			and d["connections"] is Dictionary and d["counters"] is Dictionary):
		return _bad(TranslationServer.translate("špatný typ položky"))
	return ""


## Builds the installation; returns an Installation or an error String.
static func _parse(d: Dictionary) -> Variant:
	var inst: Installation = Installation.new()
	inst.plan = FloorPlan.from_dict(d["plan"])
	var malformed: String = _bad(TranslationServer.translate("špatná struktura dat"))
	for e: Variant in d["devices"]:
		if not (e is Dictionary and e.has_all(["id", "type_id", "position", "wagos", "din", "appliance"])):
			return malformed
		if not (e["id"] is String and e["type_id"] is String and _is_vec(e["position"]) \
				and e["wagos"] is Array and e["din"] is Array and e["appliance"] is String):
			return malformed
		if Catalog.device(e["type_id"]).is_empty():
			return _bad(TranslationServer.translate("neznámý typ prvku „%s“") % e["type_id"])
		if inst.devices.has(e["id"]):
			return malformed
		var pd: PlacedDevice = PlacedDevice.new()
		pd.id = e["id"]
		pd.type_id = e["type_id"]
		pd.position = _to_vec(e["position"])
		pd.appliance = e["appliance"]
		pd.cover = e.get("cover") is bool and bool(e["cover"])  # missing in older saves
		if not pd.appliance.is_empty() and Catalog.appliance(pd.appliance).is_empty():
			return _bad(TranslationServer.translate("neznámý spotřebič „%s“") % pd.appliance)
		for wg: Variant in e["wagos"]:
			if not (wg is Dictionary and wg.get("id") is String and wg.get("type") is String):
				return malformed
			if Catalog.wago(wg["type"]).is_empty():
				return _bad(TranslationServer.translate("neznámé WAGO „%s“") % wg["type"])
			var w: Dictionary = {"id": wg["id"], "type": wg["type"]}
			var pos: Variant = wg.get("pos")  # missing in older saves and for WAGOs never moved
			if pos is Array and (pos as Array).size() == 2 and (pos[0] is float or pos[0] is int) and (pos[1] is float or pos[1] is int):
				w["pos"] = [float(pos[0]), float(pos[1])]
			pd.wagos.append(w)
		for dn: Variant in e["din"]:
			if not (dn is Dictionary and dn.get("id") is String and dn.get("type") is String):
				return malformed
			if Catalog.din(dn["type"]).is_empty():
				return _bad(TranslationServer.translate("neznámý přístroj na DIN liště „%s“") % dn["type"])
			var entry: Dictionary = {"id": dn["id"], "type": dn["type"]}
			if dn.get("label") is String and not String(dn["label"]).strip_edges().is_empty():
				entry["label"] = String(dn["label"]).strip_edges().left(Installation.DIN_LABEL_MAX)
			pd.din.append(entry)
		inst.devices[pd.id] = pd
	if not inst.devices.has(Installation.PANEL_ID):
		return _bad(TranslationServer.translate("chybí rozvodnice"))

	for e: Variant in d["wires"]:
		if not (e is Dictionary and e.has_all(["id", "section", "color", "length", "cable_id"])):
			return malformed
		if not (e["id"] is String and _is_num(e["section"]) \
				and e["color"] is String and _is_num(e["length"]) and e["cable_id"] is String):
			return malformed
		if inst.wires.has(e["id"]) or not (e["color"] as String).is_valid_html_color():
			return malformed
		var w: Wire = Wire.new()
		w.id = e["id"]
		w.section = float(e["section"])
		w.color = Color.html(e["color"])
		w.length = float(e["length"])
		w.cable_id = e["cable_id"]
		if e.get("owner") is String and not String(e["owner"]).is_empty():  # older saves: the main panel
			w.owner = e["owner"]
		inst.wires[w.id] = w

	for e: Variant in d["cables"]:
		if not (e is Dictionary and e.has_all(["id", "type_id", "from_device", "to_device", "path", "wire_ids"])):
			return malformed
		if not (e["id"] is String and e["type_id"] is String and e["from_device"] is String \
				and e["to_device"] is String and e["path"] is Array and e["wire_ids"] is Array):
			return malformed
		if Catalog.cable(e["type_id"]).is_empty():
			return _bad(TranslationServer.translate("neznámý typ kabelu „%s“") % e["type_id"])
		if not inst.devices.has(e["from_device"]) or not inst.devices.has(e["to_device"]) or inst.cables.has(e["id"]):
			return _bad(TranslationServer.translate("kabel vede k neexistujícímu prvku"))
		var c: Cable = Cable.new()
		c.id = e["id"]
		c.type_id = e["type_id"]
		c.from_device = e["from_device"]
		c.to_device = e["to_device"]
		for p: Variant in e["path"]:
			if not _is_vec(p):
				return malformed
			c.path.append(_to_vec(p))
		for wid: Variant in e["wire_ids"]:
			if not (wid is String and inst.wires.has(wid)):
				return _bad(TranslationServer.translate("kabel odkazuje na neexistující vodič"))
			c.wire_ids.append(wid)
		inst.cables[c.id] = c
	for wid: String in inst.wires:
		var cid: String = (inst.wires[wid] as Wire).cable_id
		if not cid.is_empty() and not inst.cables.has(cid):
			return _bad(TranslationServer.translate("vodič patří neexistujícímu kabelu"))

	var conns: Dictionary = d["connections"]
	for end: Variant in conns:
		var point: Variant = conns[end]
		if not (end is String and point is String):
			return malformed
		var parts: PackedStringArray = (end as String).split("/")
		if parts.size() != 2 or not (parts[1] == "a" or parts[1] == "b") or not inst.wires.has(parts[0]):
			return _bad(TranslationServer.translate("spojení vychází z neexistujícího konce vodiče"))
		if not inst.points_of((point as String).get_slice("/", 0)).has(point):
			return _bad(TranslationServer.translate("spojení vede do neexistujícího bodu"))
		inst.connections[end] = point

	var counters: Dictionary = d["counters"]
	for k: Variant in counters:
		if not (k is String and _is_num(counters[k])):
			return malformed
		inst._counters[k] = int(counters[k])
	_raise_counters(inst)
	return inst


## A hand-edited low counter must not reissue an existing id: raise each scope counter to at
## least the highest numeric suffix among the ids of that scope.
static func _raise_counters(inst: Installation) -> void:
	for id: String in inst.devices:
		var d: PlacedDevice = inst.devices[id]
		_raise(inst, "dev:" + d.type_id, id)
		for wg: Dictionary in d.wagos:
			_raise(inst, "wago:" + id, wg["id"])
		for dn: Dictionary in d.din:
			_raise(inst, "din:" + String(dn["type"]), dn["id"])
	for id: String in inst.cables:
		_raise(inst, "cable", id)
	for id: String in inst.wires:
		if (inst.wires[id] as Wire).cable_id.is_empty():  # cable cores are named after their cable
			_raise(inst, "jumper", id)


static func _raise(inst: Installation, scope: String, id: String) -> void:
	var i: int = id.length()
	while i > 0 and id[i - 1] >= "0" and id[i - 1] <= "9":
		i -= 1
	if i == id.length():
		return
	inst._counters[scope] = maxi(int(inst._counters.get(scope, 0)), int(id.substr(i)))
