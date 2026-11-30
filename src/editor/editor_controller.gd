class_name EditorController
extends RefCounted
## Pure-logic editor: tools, hit testing, rebuild + simulation tick, cable/device state.
## UI scenes only draw and forward input to this controller.

const Tool: Dictionary = EditorTool.Tool
const UNDO_LIMIT: int = 100
const AUTOSAVE_PATH: String = "user://autosave.elektro"
const AUTOSAVE_BACKUP_PATH: String = "user://autosave.prev.elektro"
const FREE_BUILD_PATH: String = "user://free_build.elektro"  # written only when a free build is left for a job
const SOUND_QUEUE_MAX: int = 8  # nothing drains the queue in tests; keep it small
const AUTOSAVE_DELAY: float = 2.0  # real seconds since the last change before autosaving
enum CableState { DEAD, LIVE, WARM, OVER }

var inst: Installation
var sim: Simulator
var tool: int = EditorTool.Tool.HAND
var place_type: String = ""
var cable_type: String = ""
var selected: String = ""
var plan_mode: bool = false  # floor-plan painting instead of the build tools
var view_3d: bool = false  # the 3D view is shown instead of the plan (excludes plan_mode)
var plan_edit: PlanEditController
var move_from: String = ""  # device picked up by the MOVE tool, "" = none
var events: Array[SimEvent] = []
var sounds: Array[String] = []  # sound names to play; the editor screen drains this every frame
var message: String = ""
var job_id: String = ""  # active job (JobCatalog id); "" = free build
var last_shock: SimEvent = null  # latest electric shock (null = none); the UI flashes when it is set
var cable_draft: PackedVector2Array = PackedVector2Array()
var cable_from: String = ""
var detail_device: String = ""
var clamp_target: String = ""  # cable last clamped with the Kleště tool
var reading: Dictionary = {}  # Instruments.clamp_cable result of clamp_target, {} = none
var speed: float = 1.0
var highlight_breaker: String = ""  # DIN breaker whose circuit the plan emphasises, "" = none
var paused: bool = false
var meter_kwh: float = 0.0  # electricity meter: total consumption since the build started
var model_epoch: int = 0  # bumped whenever the whole model is replaced (load, new, undo/redo)

var _built_revision: int = -1
var _highlight_cache: Dictionary = {}
var _highlight_key: String = ""
var _wall_cache: Dictionary = {}  # device type -> bool (wall-mounted)
var _fresh_appliances: Array[String] = []  # sockets whose newly chosen appliance starts on after the rebuild
var _undo_stack: Array[Dictionary] = []  # snapshots (InstallationIO.to_dict) before each edit step
var _redo_stack: Array[Dictionary] = []
var _snapshot: Dictionary = {}  # snapshot of the model at _snapshot_revision
var _snapshot_revision: int = -1
var _autosave_sig: int = 0  # state_signature() of the last autosaved (or restored) state
var _autosave_seen_sig: int = 0
var _autosave_kwh: float = 0.0  # meter_kwh at the last autosave (or restore)
var _autosave_idle: float = 0.0
var _autosave_seen_state: int = 0  # state_signature() the idle timer last saw (meter-free)
var backup_path: String = AUTOSAVE_BACKUP_PATH  # where New/Open back up a non-empty build
var free_build_path: String = FREE_BUILD_PATH  # the free build kept while jobs are played


func _init(inst_: Installation) -> void:
	inst = inst_
	plan_edit = PlanEditController.new(self)
	sim = Simulator.new(CircuitBuilder.build(inst))
	_built_revision = inst.revision
	_snapshot = _snap()
	_snapshot_revision = inst.revision
	_autosave_sig = _autosave_fingerprint()
	_autosave_seen_sig = _autosave_sig
	_autosave_seen_state = state_signature()
	_autosave_kwh = meter_kwh


func set_tool(t: int, type_id: String = "") -> void:
	cancel()
	tool = t
	if t == EditorTool.Tool.PLACE:
		place_type = type_id
	elif t == EditorTool.Tool.CABLE:
		cable_type = type_id
	message = ""


func cancel() -> void:
	move_from = ""
	cable_draft = PackedVector2Array()
	cable_from = ""
	clamp_target = ""
	reading = {}
	plan_edit.cancel()


## Shows the 3D view instead of the plan; floor-plan painting ends and a started cable is dropped.
func set_view_3d(on: bool) -> void:
	if on and plan_mode:
		set_plan_mode(false)
	if on:
		cancel()
	view_3d = on


## Switches between building and floor-plan painting; the build tools are reset. A job keeps its plan.
func set_plan_mode(on: bool) -> void:
	if on and not job_id.is_empty():
		message = tr("V zakázce se půdorys nemění.")
		return
	set_tool(EditorTool.Tool.HAND)
	plan_mode = on
	if on:
		view_3d = false
	plan_edit.set_tool(PlanEditController.PlanTool.ROOM)
	selected = ""
	if on:
		highlight_breaker = ""
		detail_device = ""


func set_plan_tool(t: int) -> void:
	plan_edit.set_tool(t)
	message = ""


## Name typed for the room picked with Přejmenovat.
func plan_rename(room_name: String) -> void:
	plan_edit.rename(room_name)
	message = plan_edit.message


func open_detail(device_id: String) -> void:
	detail_device = device_id if inst.devices.has(device_id) else ""


## Leaves the detail screen; its wiring message does not carry over to the plan.
func close_detail() -> void:
	detail_device = ""
	message = ""


# ---- hit testing ----

func device_at(p: Vector2) -> String:
	var best: String = ""
	var best_d: float = SimConstants.DEVICE_HIT_RADIUS
	for id: String in inst.devices:
		var d: float = (inst.devices[id] as PlacedDevice).position.distance_to(p)
		if d <= best_d:
			best_d = d
			best = id
	return best


func cable_at(p: Vector2) -> String:
	var best: String = ""
	var best_d: float = SimConstants.CABLE_HIT_RADIUS
	for cid: String in inst.cables:
		var c: Cable = inst.cables[cid]
		var pts: PackedVector2Array = _polyline(c)
		for i: int in range(1, pts.size()):
			var d: float = Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i]).distance_to(p)
			if d <= best_d:
				best_d = d
				best = cid
	return best


func _polyline(c: Cable) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array([(inst.devices[c.from_device] as PlacedDevice).position])
	pts.append_array(c.path)
	pts.append((inst.devices[c.to_device] as PlacedDevice).position)
	return pts


func _is_wall_mounted(type_id: String) -> bool:
	if not _wall_cache.has(type_id):
		var spec: Dictionary = Catalog.device(type_id)
		_wall_cache[type_id] = bool(spec.get("wall", true)) if not spec.is_empty() else true
	return _wall_cache[type_id]


func _grid(p: Vector2) -> Vector2:
	return (p / Catalog.GRID).round() * Catalog.GRID


# ---- preview and input ----

func hover(p: Vector2) -> Dictionary:
	if plan_mode:
		return {"ok": false, "point": p, "kind": ""}
	match tool:
		EditorTool.Tool.PLACE:
			if place_type.is_empty() or place_type == Installation.PANEL_ID:
				return {"ok": false, "point": p, "kind": ""}
			var hit: String = device_at(p)
			var wall: bool = _is_wall_mounted(place_type)
			var snap: Dictionary = inst.plan.snap_to_wall(p) if wall else inst.plan.snap_to_ceiling(p)
			if hit == "" and snap["ok"] and inst.is_occupied(snap["point"]):
				hit = device_at(snap["point"])
			if hit != "":
				return {"ok": false, "point": (inst.devices[hit] as PlacedDevice).position, "kind": "occupied", "device": hit}
			return {"ok": snap["ok"], "point": snap["point"], "kind": "wall" if wall else "ceiling"}
		EditorTool.Tool.CABLE:
			var dev: String = device_at(p)
			if dev != "":
				return {"ok": true, "point": (inst.devices[dev] as PlacedDevice).position, "kind": "device", "device": dev}
			return {"ok": not cable_from.is_empty(), "point": _grid(p), "kind": "grid"}
		EditorTool.Tool.MOVE:
			if move_from.is_empty():
				var src: String = device_at(p)
				if src != "":
					return {"ok": true, "point": (inst.devices[src] as PlacedDevice).position, "kind": "device", "device": src}
				return {"ok": false, "point": p, "kind": ""}
			var mtype: String = (inst.devices[move_from] as PlacedDevice).type_id
			var mwall: bool = _is_wall_mounted(mtype)
			var msnap: Dictionary = inst.plan.snap_to_wall(p) if mwall else inst.plan.snap_to_ceiling(p)
			for other: String in inst.devices:
				if other != move_from and (inst.devices[other] as PlacedDevice).position.distance_to(msnap["point"]) < SimConstants.DEVICE_MIN_SPACING:
					return {"ok": false, "point": (inst.devices[other] as PlacedDevice).position, "kind": "occupied", "device": other}
			return {"ok": msnap["ok"], "point": msnap["point"], "kind": "wall" if mwall else "ceiling"}
		_:
			var dev: String = device_at(p)
			if dev != "":
				return {"ok": true, "point": (inst.devices[dev] as PlacedDevice).position, "kind": "device", "device": dev}
			var cab: String = cable_at(p)
			if cab != "":
				return {"ok": true, "point": p, "kind": "cable", "cable": cab}
			return {"ok": false, "point": p, "kind": ""}


func click(p: Vector2) -> void:
	if plan_mode:
		plan_edit.click(p)
		message = plan_edit.message
		return
	match tool:
		EditorTool.Tool.HAND:
			_click_hand(p)
		EditorTool.Tool.PLACE:
			_click_place(p)
		EditorTool.Tool.CABLE:
			_click_cable(p)
		EditorTool.Tool.DELETE:
			_click_delete(p)
		EditorTool.Tool.CLAMP:
			_click_clamp(p)
		EditorTool.Tool.MOVE:
			_click_move(p)


## Circuit of `highlight_breaker` ({"devices", "cables"}), {} when none; cached per revision.
func highlight() -> Dictionary:
	if highlight_breaker.is_empty():
		return {}
	var found: bool = false
	for dn: Dictionary in inst.din_list():
		found = found or dn["id"] == highlight_breaker
	if not found:
		highlight_breaker = ""
		return {}
	var key: String = "%d/%s" % [inst.revision, highlight_breaker]
	if key != _highlight_key:
		_highlight_cache = Diagnostics.breaker_reach(self, highlight_breaker)
		_highlight_key = key
	return _highlight_cache


func _click_hand(p: Vector2) -> void:
	message = ""
	var dev: String = device_at(p)
	if dev == "":
		selected = cable_at(p)
		if selected == "":
			highlight_breaker = ""
		return
	use_device(dev, 0)


## The hand on a device (plan and 3D view): a switch flips rocker `index`, a socket switches its
## appliance on or off. Other devices are only selected.
func use_device(id: String, index: int = 0) -> void:
	var d: PlacedDevice = inst.devices.get(id)
	if d == null:
		return
	selected = id
	if d.type_id.begins_with("switch"):
		toggle_switch(id, index)
	elif d.type_id == "button":
		press_button(id)
	elif Catalog.is_socket(d.type_id) and not d.appliance.is_empty():
		_sync()
		var load_el: Load = sim.circuit.get_element(id + CircuitBuilder.APPLIANCE_ELEMENT_SUFFIX) as Load
		if load_el != null:
			load_el.on = not load_el.on
			sound("switch")


func _click_place(p: Vector2) -> void:
	if place_type.is_empty():
		message = tr("Nejdřív vyberte, co chcete položit.")
		return
	if not job_id.is_empty() and Catalog.has_din_rail(place_type):
		message = tr("V zakázce se další rozvaděč nepřidává — pracuje se s tím, co v domě je.")
		return
	var h: Dictionary = hover(p)
	if h["kind"] == "occupied":
		selected = h["device"]
		message = tr("Tady už prvek je — vybrán.")
		return
	if not h["ok"]:
		message = tr("Sem nelze položit — prvek musí být na zdi.") if h["kind"] == "wall" \
			else tr("Sem nelze položit — světlo musí být uvnitř místnosti.")
		return
	var id: String = inst.add_device(place_type, h["point"])
	if id == "":
		message = tr("Tento prvek nelze položit.")
		return
	message = ""
	selected = id
	sound("place")


func _click_move(p: Vector2) -> void:
	if not inst.devices.has(move_from):
		move_from = ""
	if move_from.is_empty():
		var dev: String = device_at(p)
		if dev == "":
			message = tr("Klikni na prvek, který chceš přesunout.")
			return
		move_from = dev
		selected = dev
		message = tr("Klikni na nové místo.")
		return
	var err: String = inst.move_device(move_from, p)
	if err.is_empty():
		message = tr("Přesunuto.")
		move_from = ""
		sound("place")
	else:
		message = err


## True when the panel does not stand on a wall (empty plot): the player has to move it.
func panel_off_wall() -> bool:
	var panel: PlacedDevice = inst.devices[Installation.PANEL_ID]
	var r: Dictionary = inst.plan.snap_to_wall(panel.position)
	return not (bool(r["ok"]) and (r["point"] as Vector2).distance_to(panel.position) < 1e-3)


func _click_cable(p: Vector2) -> void:
	if Catalog.cable(cable_type).is_empty():
		message = tr("Nejdřív vyberte typ kabelu.")
		return
	var dev: String = device_at(p)
	if cable_from.is_empty():
		if dev == "":
			message = tr("Kabel musí začít u prvku.")
			return
		cable_from = dev
		cable_draft = PackedVector2Array()
		message = ""
		return
	if dev == "":
		cable_draft.append(_grid(p))
		message = ""
		return
	if dev == cable_from and cable_draft.is_empty():
		message = tr("Kabel musí vést do jiného prvku.")
		return
	var cid: String = inst.add_cable(cable_type, cable_from, dev, cable_draft)
	if cid == "":
		message = tr("Kabel se nepodařilo vytvořit.")
		return
	message = tr("Kabel položen. Teď zapoj žíly v detailu obou konců (dvojklik na prvek).")
	selected = cid
	sound("cable")
	cancel()


## Clamp meter around the clicked cable (L + N together, cores listed one by one).
func _click_clamp(p: Vector2) -> void:
	clamp_target = cable_at(p)
	if clamp_target.is_empty():
		reading = {}
		message = tr("Klikni kleštěmi na kabel.")
		return
	message = ""
	selected = clamp_target
	reading = Instruments.clamp_cable(self, clamp_target)


## Measures the clamped cable again (the circuit may have changed since).
func refresh_clamp() -> void:
	if not clamp_target.is_empty():
		reading = Instruments.clamp_cable(self, clamp_target) if inst.cables.has(clamp_target) else {}
		if reading.is_empty():
			clamp_target = ""


func _click_delete(p: Vector2) -> void:
	var target: String = device_at(p)
	if target == "":
		target = cable_at(p)
	if target == "":
		message = tr("Tady není co smazat.")
		return
	_delete(target)


## Deletes the selected device or cable (Del key).
func delete_selected() -> void:
	if selected != "":
		_delete(selected)


## One place for the delete rules: panel refused, draft/selection/detail cleaned up.
func _delete(id: String) -> void:
	if id == Installation.PANEL_ID:
		message = tr("Rozvodnici nelze smazat.")
		return
	if inst.devices.has(id):
		if cable_from == id:
			cancel()
		inst.remove_device(id)
		if detail_device == id:
			detail_device = ""
	elif inst.cables.has(id):
		inst.remove_cable(id)
	else:
		return
	if selected == id:
		selected = ""
	message = ""
	sound("remove")


## Plugs an appliance ("" = unplug) into a socket.
func set_appliance(device_id: String, appliance: String) -> void:
	var d: PlacedDevice = inst.devices.get(device_id)
	var previous: String = d.appliance if d != null else ""
	if inst.set_appliance(device_id, appliance):
		message = ""
		if appliance != previous and appliance != "" and not _fresh_appliances.has(device_id):
			_fresh_appliances.append(device_id)
	else:
		message = tr("Sem spotřebič zapojit nejde.")


# ---- simulation ----

func _sync() -> void:
	if inst.revision != _built_revision:
		sim.replace_circuit(CircuitBuilder.build(inst))
		_built_revision = inst.revision
		# a newly chosen appliance must not inherit the off state of the one it replaced
		for dev: String in _fresh_appliances:
			var load_el: Load = sim.circuit.get_element(dev + CircuitBuilder.APPLIANCE_ELEMENT_SUFFIX) as Load
			if load_el != null:
				load_el.on = true
		_fresh_appliances.clear()


## Public wrapper: rebuilds the circuit when the model changed, without closing an undo step.
func sync() -> void:
	_sync()


func save_to(path: String) -> bool:
	checkpoint()
	_sync()
	var err: String = SaveFile.write(path, inst, sim.circuit, meter_kwh, job_id)
	message = err if not err.is_empty() else tr("Uloženo.")
	return err.is_empty()


func load_from(path: String) -> bool:
	checkpoint()
	var res: Dictionary = SaveFile.read(path)
	if not bool(res["ok"]):
		message = String(res["error"])
		return false
	_backup_current()
	_replace_model(res["inst"], res["switching"])
	meter_kwh = float(res["meter_kwh"])
	job_id = String(res.get("job", ""))
	if plan_mode and not job_id.is_empty():
		set_plan_mode(false)
	message = tr("Načteno.")
	return true


## Saves to `path` once the model (wiring or switch positions) changed and stayed unchanged for
## AUTOSAVE_DELAY real seconds. Returns true when it saved. Errors only go to `message`.
## state_signature() plus a coarse meter bucket, so a running meter alone also gets autosaved
## (state_signature() itself stays meter-free: it drives diagnosis and measurement refresh).
func _autosave_fingerprint() -> int:
	return hash([state_signature(), floori(meter_kwh * 100.0), job_id])


func autosave_tick(real_dt: float, path: String) -> bool:
	_sync()
	var sig: int = _autosave_fingerprint()
	var state: int = state_signature()
	if sig == _autosave_sig:
		_autosave_seen_sig = sig
		_autosave_seen_state = state
		_autosave_idle = 0.0
		return false
	# only a real model change restarts the timer; a running meter alone just marks the state dirty,
	# so autosave still fires AUTOSAVE_DELAY after the last edit while a load runs at 10x/100x
	if state != _autosave_seen_state:
		_autosave_seen_state = state
		_autosave_idle = 0.0
	_autosave_seen_sig = sig
	_autosave_idle += real_dt
	if _autosave_idle < AUTOSAVE_DELAY:
		return false
	_autosave_idle = 0.0  # on failure this also makes the next attempt wait AUTOSAVE_DELAY
	var err: String = SaveFile.write(path, inst, sim.circuit, meter_kwh, job_id)
	if not err.is_empty():
		message = tr("Automatické uložení selhalo: ") + err
		return false
	_autosave_sig = sig
	_autosave_kwh = meter_kwh
	return true


## Saves right away (window close), regardless of the delay, when something changed.
func autosave_force(path: String) -> void:
	_sync()
	var sig: int = _autosave_fingerprint()
	if sig == _autosave_sig and is_equal_approx(meter_kwh, _autosave_kwh):
		return
	var err: String = SaveFile.write(path, inst, sim.circuit, meter_kwh, job_id)
	if err.is_empty():
		_autosave_sig = sig
		_autosave_kwh = meter_kwh
	else:
		message = tr("Automatické uložení selhalo: ") + err


## Startup: continues the autosaved installation when there is one. The restore is not undoable.
## Returns true when a saved installation was loaded (the main menu then offers "Pokračovat").
func restore_autosave(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var loaded: bool = load_from(path)
	if loaded:
		message = tr("Pokračuješ v uložené stavbě.")
	else:
		# keep the bad file for inspection: the first edit would autosave over it
		var bad: String = path.get_basename() + ".bad.elektro"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(bad))
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(bad))
		_replace_model(Installation.new_default(), {})
		meter_kwh = 0.0
		job_id = ""
		message = tr("Automatické uložení je poškozené, začínáš znovu.")
	_undo_stack.clear()
	_redo_stack.clear()
	_snapshot = _snap()
	_snapshot_revision = inst.revision
	_autosave_sig = _autosave_fingerprint()
	_autosave_seen_sig = _autosave_sig
	_autosave_seen_state = state_signature()
	_autosave_kwh = meter_kwh
	return loaded


func new_installation(plan_id: String = FloorPlan.PLAN_KITCHEN) -> void:
	checkpoint()
	var backed_up: bool = _backup_current()
	_replace_model(Installation.new_default(plan_id), {})
	meter_kwh = 0.0
	job_id = ""
	message = tr("Nová stavba. Předchozí je zálohovaná.") if backed_up else tr("Nová stavba.")


## Starts a job: like new_installation, but with the job's start state. Undo cannot step back
## into the previous build. An unknown id changes nothing.
func start_job(id: String) -> void:
	var start: Installation = JobCatalog.start(id)
	if start == null:
		message = tr("Neznámá zakázka.")
		return
	checkpoint()
	var backed_up: bool = _backup_current()
	if job_id.is_empty() and not _is_blank():
		_sync()
		SaveFile.write(free_build_path, inst, sim.circuit, meter_kwh, "")
	_replace_model(start, {})
	meter_kwh = 0.0
	job_id = id
	if plan_mode:
		set_plan_mode(false)
	_undo_stack.clear()
	_redo_stack.clear()
	_snapshot = _snap()
	_snapshot_revision = inst.revision
	message = String(JobCatalog.job(id)["title"])
	if backed_up:
		message += " " + tr("Předchozí stavba je zálohovaná.")


## A free build was kept when a job was started from it.
func has_free_build() -> bool:
	return FileAccess.file_exists(free_build_path)


## Goes back to the free build kept by start_job; the job is left. False when there is none.
func restore_free_build() -> bool:
	if not has_free_build() or not load_from(free_build_path):
		return false
	job_id = ""
	# like a job start: undo must not step back into the job (it would keep job_id "")
	_undo_stack.clear()
	_redo_stack.clear()
	_snapshot = _snap()
	_snapshot_revision = inst.revision
	message = tr("Pokračuješ ve své volné stavbě.")
	return true


## Checklist of the active job without scoring; {} when there is no job.
func check_job() -> Dictionary:
	if job_id.is_empty():
		return {}
	_sync()
	return JobChecker.evaluate(inst, job_id)


## Scores the active job: records the stars when it passed. {} when there is no job.
func submit_job(progress: JobProgress) -> Dictionary:
	var res: Dictionary = check_job()
	if res.is_empty():
		return {}
	if bool(res["passed"]) and not progress.record(job_id, int(res["stars"])):
		message = tr("Postup se nepodařilo uložit.")
	return res


## True when the plan has rooms or doors that no catalogue map has (a hand-painted plan).
func _plan_painted() -> bool:
	var cur: Dictionary = inst.plan.to_dict()
	for id: String in [FloorPlan.PLAN_KITCHEN, FloorPlan.PLAN_FLAT, FloorPlan.PLAN_GARAGE, FloorPlan.PLAN_CABIN, FloorPlan.PLAN_EMPTY]:
		if FloorPlan.create(id).to_dict() == cur:
			return false
	return true


## True when the model is only the empty panel on a catalogue plan.
func _is_blank() -> bool:
	var panel: PlacedDevice = inst.devices[Installation.PANEL_ID]
	return inst.devices.size() <= 1 and panel.din.is_empty() and inst.wires.is_empty() \
			and not _plan_painted()


## Writes the current model to backup_path when it holds more than the empty panel.
## Returns true when a backup was written.
func _backup_current() -> bool:
	if _is_blank():
		return false
	_sync()
	return SaveFile.write(backup_path, inst, sim.circuit, meter_kwh, job_id).is_empty()


## Replaces the model in place and starts a fresh simulation (no heat or damage carried over).
func _replace_model(loaded: Installation, switching: Dictionary) -> void:
	inst.assign_from(loaded)
	sim = Simulator.new(CircuitBuilder.build(inst))
	_built_revision = inst.revision
	_fresh_appliances.clear()
	SaveFile.apply_switching(sim.circuit, switching)
	sim.mark_dirty()
	events.clear()
	last_shock = null
	_after_model_replaced(true)


## Shared cleanup after the model was swapped: UI references that no longer point at an existing
## device or cable are cleared (all of them when `clear_all`), and model_epoch is bumped.
func _after_model_replaced(clear_all: bool) -> void:
	if clear_all:
		highlight_breaker = ""
	if clear_all or not (inst.devices.has(selected) or inst.cables.has(selected)):
		selected = ""
	if clear_all or not inst.devices.has(detail_device):
		detail_device = ""
	if clear_all or not inst.devices.has(cable_from):
		cancel()
	elif not inst.cables.has(clamp_target):
		clamp_target = ""
		reading = {}
	plan_edit.cancel()  # half-drawn room / open rename field belong to the old plan
	model_epoch += 1


# ---- undo / redo ----

## Closes the current edit step: when the model changed since the last snapshot, the previous
## snapshot goes on the undo stack (and redo is dropped). Edits between two checkpoints are one step.
func checkpoint() -> void:
	if inst.revision == _snapshot_revision:
		return
	_undo_stack.append(_snapshot)
	if _undo_stack.size() > UNDO_LIMIT:
		_undo_stack.remove_at(0)
	_redo_stack.clear()
	_snapshot = _snap()
	_snapshot_revision = inst.revision


## Model snapshot that also carries the active job, so undo/redo restore the job with the build.
func _snap() -> Dictionary:
	var d: Dictionary = InstallationIO.to_dict(inst)
	d["job_id"] = job_id
	return d


func can_undo() -> bool:
	return not _undo_stack.is_empty() or inst.revision != _snapshot_revision


func can_redo() -> bool:
	return not _redo_stack.is_empty() and inst.revision == _snapshot_revision  # a pending edit drops redo


func undo() -> bool:
	checkpoint()
	if _undo_stack.is_empty():
		return false
	_redo_stack.append(_snapshot)
	if not _restore(_undo_stack.pop_back()):
		return false
	message = tr("Vráceno.")
	return true


func redo() -> bool:
	checkpoint()
	if _redo_stack.is_empty():
		return false
	_undo_stack.append(_snapshot)
	if not _restore(_redo_stack.pop_back()):
		return false
	message = tr("Znovu provedeno.")
	return true


## Restores a snapshot into the live model. The simulator is kept: _sync() swaps in the rebuilt
## circuit and carries switch state and heat over. Undo is rewinding time, so it never shocks.
func _restore(snapshot: Dictionary) -> bool:
	var model: Dictionary = snapshot.duplicate()
	model.erase("job_id")
	var res: Dictionary = InstallationIO.from_dict(model)
	if not bool(res["ok"]):
		return false
	inst.assign_from(res["inst"])
	job_id = String(snapshot.get("job_id", ""))
	_snapshot = snapshot
	_snapshot_revision = inst.revision
	_sync()
	last_shock = null
	_after_model_replaced(false)
	return true


func tick(real_dt: float) -> void:
	checkpoint()
	_sync()
	var sim_dt: float = 0.0 if paused else real_dt * speed
	record_events(sim.step(sim_dt))
	meter_kwh += meter_power() * sim_dt / 3_600_000.0


## Instantaneous power delivered into the house in W (source voltage x source current), >= 0.
func meter_power() -> float:
	var grid: GridSource = sim.circuit.get_element("panel.grid") as GridSource
	if grid == null or sim.solution == null:
		return 0.0
	var v: float = sim.solution.voltage_between("panel/supply.L", "panel/supply.PEN")
	return maxf(0.0, v * grid.current_l)


func meter_cost() -> float:
	return meter_kwh * SimConstants.ENERGY_PRICE


## "Elektroměr: 2 345 W · 1,234 kWh · 7,40 Kč" with Czech separators.
func meter_text() -> String:
	return TranslationServer.translate("Elektroměr: %s W · %s kWh · %s Kč") % [
		_cz(roundf(meter_power()), 0), _cz(meter_kwh, 3), _cz(meter_cost(), 2)]


static func _cz(v: float, decimals: int) -> String:
	var s: String = ("%." + str(decimals) + "f") % v
	var parts: PackedStringArray = s.split(".")
	var whole: String = parts[0]
	var out: String = ""
	while whole.length() > 3:
		out = "\u00a0" + whole.substr(whole.length() - 3) + out
		whole = whole.substr(0, whole.length() - 3)
	out = whole + out
	return out + ("," + parts[1] if parts.size() > 1 else "")


func clear_shock() -> void:
	last_shock = null


# ---- hardcore mode ----

## Hardcore: the screen never shows where the electricity is (cable colours, live bolts, voltages);
## only the instruments tell. Any electric shock kills (`dead`), see revive().
var hardcore: bool = false
var dead: bool = false


## Whether the UI may show live / dead state (false in hardcore mode).
func show_live() -> bool:
	return not hardcore


## Cable state for drawing: in hardcore mode every cable looks dead.
func shown_cable_state(cable_id: String) -> int:
	return CableState.DEAD if hardcore else cable_state(cable_id)


## After a fatal shock: a job starts again from its start installation, a free build goes one step
## back (before the touch).
func revive() -> void:
	if not dead:
		return
	dead = false
	last_shock = null
	if not job_id.is_empty():
		start_job(job_id)
	else:
		undo()


## Appends to the event log, keeping only the newest EVENT_LOG_SIZE.
func record_events(evs: Array[SimEvent]) -> void:
	events.append_array(evs)
	for ev: SimEvent in evs:
		match ev.type:
			SimEvent.Type.BREAKER_MAGNETIC_TRIP, SimEvent.Type.BREAKER_THERMAL_TRIP, SimEvent.Type.RCD_TRIP:
				sound("trip")
			SimEvent.Type.SHOCK:
				sound("shock")
			SimEvent.Type.CABLE_DAMAGED:
				sound("sizzle")
	var extra: int = events.size() - SimConstants.EVENT_LOG_SIZE
	if extra > 0:
		events = events.slice(extra)


## Queues a sound for the editor screen (names: see Sfx).
func sound(sound_name: String) -> void:
	if sounds.size() < SOUND_QUEUE_MAX:
		sounds.append(sound_name)


## Toggles gang `index` of a switch device (switch_5 has gangs 0 and 1).
func toggle_switch(device_id: String, index: int = 0) -> void:
	_sync()
	var sw: SwitchElement = sim.circuit.get_element(device_id) as SwitchElement
	if sw == null or index < 0 or index >= sw.state.size():
		return
	sw.toggle(index)
	sound("switch")


## A push-button press: its contact closes for one settled solution (the relays see the pulse) and
## opens again, whatever the game speed or pause.
func press_button(device_id: String) -> void:
	_sync()
	var sw: SwitchElement = sim.circuit.get_element(device_id) as SwitchElement
	if sw == null:
		return
	sw.toggle()
	record_events(sim.step(0.0))
	sw.toggle()
	record_events(sim.step(0.0))
	sound("switch")


func toggle_din(din_id: String) -> void:
	_sync()
	var type: String = ""
	for dn: Dictionary in inst.din_list():
		if dn["id"] == din_id:
			type = str(Catalog.din(dn["type"]).get("kind", ""))
	if type == "spd" or type == "":  # a surge protection device has no lever
		return
	if type == "relay":  # the lever switches the contact by hand
		var rel: Relay = sim.circuit.get_element(din_id) as Relay
		if rel != null:
			rel.toggle()
			sound("switch")
		return
	if type == "main_switch":
		var l: SwitchElement = sim.circuit.get_element(din_id + ".l") as SwitchElement
		var n: SwitchElement = sim.circuit.get_element(din_id + ".n") as SwitchElement
		var target: bool = not l.state[0]
		for sw: SwitchElement in [l, n]:
			if sw.state[0] != target:
				sw.toggle()
	elif type == "rcd":
		var r: Rcd = sim.circuit.get_element(din_id) as Rcd
		if r.closed:
			r.trip()
		else:
			r.reclose()
	elif type == "rcbo":
		var rr: Rcd = sim.circuit.get_element(din_id) as Rcd
		var rb: Breaker = sim.circuit.get_element(din_id + ".b") as Breaker
		if rr.closed and rb.closed:
			rr.trip()
			rb.trip()
		else:
			rr.reclose()
			rb.reclose()
	elif type != "":
		var b: Breaker = sim.circuit.get_element(din_id) as Breaker
		if b.closed:
			b.trip()
		else:
			b.reclose()
	if type != "":
		sound("switch")


## Main breaker before the meter (outside the panel): switching it off kills the supply terminals.
func toggle_supply() -> void:
	_sync()
	var fuse: SwitchElement = sim.circuit.get_element(CircuitBuilder.SUPPLY_FUSE) as SwitchElement
	if fuse == null:
		return
	fuse.toggle()
	sim.mark_dirty()
	sound("switch")


func supply_on() -> bool:
	var fuse: SwitchElement = sim.circuit.get_element(CircuitBuilder.SUPPLY_FUSE) as SwitchElement
	return fuse == null or fuse.state[0]


# ---- state for drawing ----

func cable_state(cable_id: String) -> int:
	var c: Cable = inst.cables.get(cable_id)
	if c == null:
		return CableState.DEAD
	var sol: Solution = sim.solution
	var over: bool = false
	var warm: bool = false
	var live: bool = false
	for wid: String in c.wire_ids:
		var w: Conductor = sim.circuit.get_element(wid) as Conductor
		if w == null:
			continue
		var iz: float = w.iz()
		if w.damaged or w.current > iz:
			over = true
		if w.heat_ratio() >= SimConstants.WARM_HEAT_RATIO or w.current > SimConstants.WARM_CURRENT_RATIO * iz:
			warm = true
		if sol != null and (absf(sol.voltage(wid + "/a")) >= SimConstants.LIVE_VOLTAGE or absf(sol.voltage(wid + "/b")) >= SimConstants.LIVE_VOLTAGE):
			live = true
	if over:
		return CableState.OVER
	if warm:
		return CableState.WARM
	return CableState.LIVE if live else CableState.DEAD


## Cheap fingerprint of everything a measurement or diagnosis depends on: the model revision plus
## the discrete simulation states (switch positions, breaker/RCD contacts, breaker heat in 10 % steps,
## appliances on/off, damaged conductors). Changes on wiring edits, toggles and protection trips alike.
func state_signature() -> int:
	var parts: PackedStringArray = PackedStringArray([str(inst.revision)])
	for e: Element in sim.circuit.elements:
		if e is SwitchElement:
			parts.append("%s=%s" % [e.id, str((e as SwitchElement).state)])
		elif e is Breaker:
			# heat in 10 % steps: the diagnosis quotes it in the overload sentence
			parts.append("%s=%s/%d" % [e.id, (e as Breaker).closed, floori((e as Breaker).heat_ratio() * 10.0)])
		elif e is Rcd:
			parts.append("%s=%s" % [e.id, (e as Rcd).closed])
		elif e is Load:
			parts.append("%s=%s" % [e.id, (e as Load).on])
		elif e is Conductor and (e as Conductor).damaged:
			parts.append(e.id + "=damaged")
	return "|".join(parts).hash()


## Hover text over a cable in the plan: the largest core current and the highest voltage of a core
## against the house floor (LOCAL_EARTH). "" for an unknown cable.
func cable_hover_text(cable_id: String) -> String:
	var c: Cable = inst.cables.get(cable_id)
	var sol: Solution = sim.solution
	if c == null or sol == null:
		return ""
	var cur: float = 0.0
	var u: float = 0.0
	var earth: float = sol.voltage(SimConstants.LOCAL_EARTH)
	for wid: String in c.wire_ids:
		var w: Conductor = sim.circuit.get_element(wid) as Conductor
		if w != null:
			cur = maxf(cur, absf(w.current))
		for side: String in ["/a", "/b"]:
			u = maxf(u, absf(sol.voltage(wid + side) - earth))
	return tr("max. proud %s · napětí %s") % [Instruments.format_current(cur), Instruments.format_voltage(u)]


## How many cores of a cable are connected at each end: {from_connected, from_total, to_connected, to_total}.
func cable_wiring(cable_id: String) -> Dictionary:
	var out: Dictionary = {"from_connected": 0, "from_total": 0, "to_connected": 0, "to_total": 0}
	var c: Cable = inst.cables.get(cable_id)
	if c == null:
		return out
	for wid: String in c.wire_ids:
		out["from_total"] += 1
		out["to_total"] += 1
		if inst.connections.has(wid + "/a"):
			out["from_connected"] += 1
		if inst.connections.has(wid + "/b"):
			out["to_connected"] += 1
	return out


## True when a cable has an end with no core connected yet (plan shows a "!" badge).
## An end with some cores wired is not flagged: spare cores (e.g. PE at a switch, which has no
## PE terminal) are normal; exact counts are in cable_wiring().
func cable_needs_wiring(cable_id: String) -> bool:
	var w: Dictionary = cable_wiring(cable_id)
	return int(w["from_total"]) > 0 and (int(w["from_connected"]) == 0 or int(w["to_connected"]) == 0)


func device_state(id: String) -> Dictionary:
	var sol: Solution = sim.solution
	var d: PlacedDevice = inst.devices.get(id)
	if d != null:
		if sol == null:
			return {}
		if d.type_id == "light" or d.type_id == "boiler":
			var cur: float = (sim.circuit.get_element(id) as Load).current if sim.circuit.get_element(id) is Load else 0.0
			return {"lit": cur > SimConstants.LIGHT_LIT_CURRENT, "current": cur, "voltage": absf(sol.voltage_between(id + "/L", id + "/N"))}
		if Catalog.is_socket(d.type_id):
			var app: Load = sim.circuit.get_element(id + CircuitBuilder.APPLIANCE_ELEMENT_SUFFIX) as Load
			return {
				"voltage": absf(sol.voltage_between(id + "/L", id + "/N")),
				"current": app.current if app != null else 0.0,
				"appliance_on": app != null and app.on,
			}
		return {}
	var main_l: SwitchElement = sim.circuit.get_element(id + ".l") as SwitchElement
	if main_l != null:
		var main_n: SwitchElement = sim.circuit.get_element(id + ".n") as SwitchElement
		return {"closed": main_l.state[0] and (main_n == null or main_n.state[0]), "current": absf(sol.current(id + ".l:L-1")) if sol != null else 0.0}
	var el: Element = sim.circuit.get_element(id)
	var cb: Breaker = sim.circuit.get_element(id + ".b") as Breaker
	if el is Rcd and cb != null:
		var rr: Rcd = el as Rcd
		return {"closed": rr.closed and cb.closed, "current": cb.current, "heat": cb.heat_ratio(), "residual": rr.residual}
	if el is Breaker:
		var b: Breaker = el as Breaker
		return {"closed": b.closed, "current": b.current, "heat": b.heat_ratio()}
	if el is Rcd:
		var r: Rcd = el as Rcd
		return {"closed": r.closed, "current": r.current}
	if el is Relay:
		var rl: Relay = el as Relay
		return {"closed": rl.on, "remaining": rl.remaining, "low_tariff": rl.low_tariff}
	return {}
