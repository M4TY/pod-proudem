class_name SaveFile
extends RefCounted
## Save file of an installation: the model plus the position of switches, breakers and loads.

const FORMAT: String = "elektro-game-save"
const EXTENSION: String = "elektro"


## Element id -> switching state. Heat and damage are deliberately not saved.
static func switching_state(circuit: Circuit) -> Dictionary:
	var out: Dictionary = {}
	for e: Element in circuit.elements:
		if e is SwitchElement:
			out[e.id] = {"state": (e as SwitchElement).state.duplicate()}
		elif e is Breaker:
			out[e.id] = {"closed": (e as Breaker).closed}
		elif e is Rcd:
			out[e.id] = {"closed": (e as Rcd).closed}
		elif e is Load:
			out[e.id] = {"on": (e as Load).on}
	return out


## Applies a saved switching state; unknown ids and malformed entries are skipped silently.
static func apply_switching(circuit: Circuit, state: Dictionary) -> void:
	for id: Variant in state:
		var entry: Variant = state[id]
		var e: Element = circuit.get_element(str(id))
		if e == null or not entry is Dictionary:
			continue
		var d: Dictionary = entry
		if e is SwitchElement:
			var sw: SwitchElement = e as SwitchElement
			var arr: Variant = d.get("state")
			if arr is Array and (arr as Array).size() == sw.state.size():
				for i: int in sw.state.size():
					if (arr as Array)[i] is bool:
						sw.state[i] = (arr as Array)[i]
				sw.version += 1
		elif e is Breaker or e is Rcd:
			if d.get("closed") is bool:
				if e is Breaker:
					(e as Breaker).closed = d["closed"]
				else:
					(e as Rcd).closed = d["closed"]
				e.version += 1
		elif e is Load:
			if d.get("on") is bool:
				(e as Load).on = d["on"]


## Returns "" on success, otherwise a Czech error message.
static func write(path: String, inst: Installation, circuit: Circuit, meter_kwh: float = 0.0, job_id: String = "") -> String:
	var data: Dictionary = {
		"format": FORMAT,
		"installation": InstallationIO.to_dict(inst),
		"switching": switching_state(circuit),
		"meter_kwh": meter_kwh,
		"job": job_id,
	}
	# write next to the target and rename over it, so a failed write never truncates an existing file
	var fail: String = TranslationServer.translate("Soubor se nepodařilo uložit.")
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return fail
	f.store_string(JSON.stringify(data, "\t"))
	var write_err: Error = f.get_error()
	f.close()
	if write_err != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return fail
	var from: String = ProjectSettings.globalize_path(tmp)
	var to: String = ProjectSettings.globalize_path(path)
	if DirAccess.rename_absolute(from, to) != OK:
		# some platforms refuse to rename over an existing file: remove the target and retry
		DirAccess.remove_absolute(to)
		if DirAccess.rename_absolute(from, to) != OK:
			DirAccess.remove_absolute(from)
			return fail
	return ""


## Returns {"ok", "inst", "switching", "meter_kwh", "error"}.
static func read(path: String) -> Dictionary:
	var fail: Dictionary = {"ok": false, "inst": null, "switching": {}, "meter_kwh": 0.0, "job": "", "error": ""}
	if not FileAccess.file_exists(path):
		fail["error"] = TranslationServer.translate("Soubor neexistuje.")
		return fail
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		fail["error"] = TranslationServer.translate("Soubor se nepodařilo otevřít.")
		return fail
	var text: String = f.get_as_text()
	f.close()
	var json: JSON = JSON.new()
	var parsed: Variant = json.data if json.parse(text) == OK else null
	if not parsed is Dictionary or (parsed as Dictionary).get("format") != FORMAT:
		fail["error"] = TranslationServer.translate("Toto není soubor stavby hry Pod proudem.")
		return fail
	var data: Dictionary = parsed
	if not data.get("installation") is Dictionary:
		fail["error"] = TranslationServer.translate("Toto není soubor stavby hry Pod proudem.")
		return fail
	var res: Dictionary = InstallationIO.from_dict(data["installation"])
	if not bool(res["ok"]):
		fail["error"] = String(res["error"])
		return fail
	var sw: Variant = data.get("switching", {})
	var kwh: Variant = data.get("meter_kwh", 0.0)
	var kwh_ok: bool = (kwh is float or kwh is int) and is_finite(float(kwh)) and float(kwh) >= 0.0
	var job: Variant = data.get("job", "")
	return {
		"ok": true, "job": job if job is String else "", "inst": res["inst"], "switching": sw if sw is Dictionary else {},
		"meter_kwh": float(kwh) if kwh_ok else 0.0, "error": "",
	}
