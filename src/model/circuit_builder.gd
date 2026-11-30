class_name CircuitBuilder
extends RefCounted
## Converts an Installation model into a simulation Circuit.

const FAULT_ELEMENT_SUFFIX: String = ".fault"
const APPLIANCE_ELEMENT_SUFFIX: String = ".appliance"
const SUPPLY_FUSE: String = "panel.fuse"  # main breaker before the meter, between the grid and supply.L


static func build(inst: Installation) -> Circuit:
	var c: Circuit = Circuit.new()
	for wid: String in inst.wires:
		var w: Wire = inst.wires[wid]
		c.add(Conductor.new(w.id, w.end_a(), w.end_b(), w.section, w.length))
	c.add(Resistor.new("house.ground", SimConstants.LOCAL_EARTH, SimConstants.EARTH, SimConstants.GROUND_R))
	for end: String in inst.connections:
		c.connect_terminals(end, inst.connections[end])
	for id: String in inst.devices:
		var d: PlacedDevice = inst.devices[id]
		match d.type_id:
			"socket", "socket_outdoor":
				_add_socket(c, d)
			"light":
				c.add(Load.new(d.id, d.id + "/L", d.id + "/N", 60.0))
			"boiler":
				c.add(Load.new(d.id, d.id + "/L", d.id + "/N", Catalog.BOILER_POWER))
			"switch_1", "button":
				_add_switch(c, d, SwitchElement.Kind.SINGLE_1)
			"switch_5":
				_add_switch(c, d, SwitchElement.Kind.SERIES_5)
			"switch_6":
				_add_switch(c, d, SwitchElement.Kind.STAIR_6)
			"switch_7":
				_add_switch(c, d, SwitchElement.Kind.CROSS_7)
			"panel":
				_add_panel(c, d)
			"subpanel":
				_add_din_devices(c, d)
	return c


static func _add_socket(c: Circuit, d: PlacedDevice) -> void:
	if d.appliance.is_empty():
		return
	var spec: Dictionary = Catalog.appliance(d.appliance)
	if spec.is_empty():
		return
	c.add(Load.new(d.id + APPLIANCE_ELEMENT_SUFFIX, d.id + "/L", d.id + "/N", spec["power"]))
	if float(spec["fault_r"]) > 0.0:
		c.add(Resistor.new(d.id + FAULT_ELEMENT_SUFFIX, d.id + "/L", d.id + "/PE", spec["fault_r"]))


static func _add_switch(c: Circuit, d: PlacedDevice, kind: SwitchElement.Kind) -> void:
	var sw: SwitchElement = SwitchElement.new(d.id, kind)
	c.add(sw)
	for t: String in Catalog.device(d.type_id)["terminals"]:
		c.connect_terminals(d.id + "/" + t, sw.terminal(t))


static func _add_panel(c: Circuit, d: PlacedDevice) -> void:
	var grid: GridSource = GridSource.new("panel.grid")
	c.add(grid)
	# main breaker before the meter (in the meter box outside): the only way to kill the supply terminals
	var fuse: SwitchElement = SwitchElement.new(SUPPLY_FUSE, SwitchElement.Kind.SINGLE_1)
	fuse.toggle()  # closed
	c.add(fuse)
	c.connect_terminals("panel.grid.L", fuse.terminal("L"))
	c.connect_terminals(fuse.terminal("1"), "panel/supply.L")
	c.connect_terminals("panel.grid.PEN", "panel/supply.PEN")
	c.add(Resistor.new("panel.electrode", d.id + "/bar.PE", SimConstants.LOCAL_EARTH, SimConstants.EARTH_ELECTRODE_R))
	_add_din_devices(c, d)


## The DIN devices of a panel or sub-panel; their points are "<device>/<din id>/<terminal>".
static func _add_din_devices(c: Circuit, d: PlacedDevice) -> void:
	for dn: Dictionary in d.din:
		var id: String = dn["id"]
		var p: String = d.id + "/" + id + "/"
		match _kind(dn):
			"main_switch":
				for pole: String in ["l", "n"]:
					var sw: SwitchElement = SwitchElement.new(id + "." + pole, SwitchElement.Kind.SINGLE_1)
					sw.toggle()  # closed
					c.add(sw)
					var up: String = pole.to_upper()
					c.connect_terminals(p + up + "_in", sw.terminal("L"))
					c.connect_terminals(p + up + "_out", sw.terminal("1"))
			"rcd":
				var rcd: Rcd = Rcd.new(id, 40.0, 0.03)
				c.add(rcd)
				for t: String in Catalog.din("rcd")["terminals"]:
					c.connect_terminals(p + t, id + "." + t)
			"relay":
				var rk: Relay.Kind = {"timer": Relay.Kind.TIMER, "impulse": Relay.Kind.IMPULSE,
						"contactor": Relay.Kind.CONTACTOR, "hdo": Relay.Kind.HDO}[str(Catalog.din(dn["type"])["relay"])]
				var rel: Relay = Relay.new(id, rk)
				c.add(rel)
				# panel terminal -> element terminal (the element names its coil and contact ends)
				var coil_t: String = {Relay.Kind.TIMER: "3", Relay.Kind.HDO: "L_in"}.get(rk, "A1_in")
				var ref_t: String = "N_in" if rk in [Relay.Kind.TIMER, Relay.Kind.HDO] else "A2"
				c.connect_terminals(p + coil_t, rel.coil_in())
				c.connect_terminals(p + ref_t, rel.coil_ref())
				c.connect_terminals(p + "L_in", rel.contact_in())
				c.connect_terminals(p + "out", rel.contact_out())
			"rcbo":
				var rspec: Dictionary = Catalog.din(dn["type"])
				var rb: Rcd = Rcd.new(id, 40.0, float(rspec["residual"]))
				c.add(rb)
				for t: String in ["L_in", "N_in", "N_out"]:
					c.connect_terminals(p + t, id + "." + t)
				var rmult: float = float(SimConstants.BREAKER_MAGNETIC_BY_CURVE.get(rspec["curve"], SimConstants.BREAKER_MAGNETIC_MULT))
				var rbr: Breaker = Breaker.new(id + ".b", float(rspec["rating"]), rmult)
				c.add(rbr)
				c.connect_terminals(id + ".L_out", rbr.id + ".in")
				c.connect_terminals(p + "L_out", rbr.id + ".out")
			"breaker":
				var spec: Dictionary = Catalog.din(dn["type"])
				var mult: float = float(SimConstants.BREAKER_MAGNETIC_BY_CURVE.get(spec["curve"], SimConstants.BREAKER_MAGNETIC_MULT))
				var b: Breaker = Breaker.new(id, float(spec["rating"]), mult)
				c.add(b)
				c.connect_terminals(p + "in", b.id + ".in")
				c.connect_terminals(p + "out", b.id + ".out")


static func _kind(dn: Dictionary) -> String:
	return str(Catalog.din(dn["type"]).get("kind", ""))


## Human-readable (Czech) name of a simulation element id, for events and messages.
static func display_name(inst: Installation, sim_id: String) -> String:
	for entry: Dictionary in inst.all_din():
		var name: String = _din_name(inst, entry, sim_id)
		if not name.is_empty():
			# a device in a sub-panel says where it is ("Jistič B16 – Podružná rozvodnice 1")
			return name if entry["owner"] == Installation.PANEL_ID else "%s – %s" % [name, _device_name(inst, entry["owner"])]
	if sim_id == SUPPLY_FUSE:
		return _tr("Hlavní jistič před elektroměrem")
	if inst.wires.has(sim_id):
		var w: Wire = inst.wires[sim_id]
		if w.cable_id.is_empty():
			return _tr("Propojka v rozvodnici")
		var cable: Cable = inst.cables[w.cable_id]
		return "%s %s – %s" % [_tr("Kabel"), w.cable_id.trim_prefix("c"), _device_name(inst, cable.to_device)]
	var dev_id: String = sim_id
	var suffix: String = ""
	for s: String in [APPLIANCE_ELEMENT_SUFFIX, FAULT_ELEMENT_SUFFIX]:
		if sim_id.ends_with(s):
			dev_id = sim_id.trim_suffix(s)
			suffix = s
	if inst.devices.has(dev_id) and dev_id != Installation.PANEL_ID:
		var d: PlacedDevice = inst.devices[dev_id]
		if suffix.is_empty():
			if d.type_id in ["light", "socket", "socket_outdoor", "boiler", "button", "junction_box", "subpanel"] or d.type_id.begins_with("switch"):
				return _device_name(inst, dev_id)
		elif Catalog.is_socket(d.type_id) and not d.appliance.is_empty():
			var spec: Dictionary = Catalog.appliance(d.appliance)
			return "%s %s %s" % [spec["name"], _tr("v zásuvce"), ordinal(inst, d)]
	return sim_id


static func _device_name(inst: Installation, dev_id: String) -> String:
	var d: PlacedDevice = inst.devices[dev_id]
	match d.type_id:
		"panel":
			return _tr("Rozvodnice")
		"light":
			return "%s %s" % [_tr("Světlo"), ordinal(inst, d)]
		"socket":
			return "%s %s" % [_tr("Zásuvka"), ordinal(inst, d)]
		"socket_outdoor":
			return "%s %s" % [_tr("Venkovní zásuvka"), ordinal(inst, d)]
		"boiler":
			return "%s %s" % [_tr("Bojler"), ordinal(inst, d)]
		"subpanel":
			return "%s %s" % [_tr("Podružná rozvodnice"), ordinal(inst, d)]
		"button":
			return "%s %s" % [_tr("Tlačítko"), ordinal(inst, d)]
		"junction_box":
			return "%s %s" % [_tr("Krabice"), ordinal(inst, d)]
	if d.type_id.begins_with("switch"):
		return "%s %s" % [_tr("Vypínač"), ordinal(inst, d)]
	return dev_id


## 1-based position among devices of the same family (all switches count together).
static func ordinal(inst: Installation, d: PlacedDevice) -> String:
	var n: int = 0
	var is_switch: bool = d.type_id.begins_with("switch")
	for id: String in inst.devices:
		var o: PlacedDevice = inst.devices[id]
		if o.type_id == d.type_id or (is_switch and o.type_id.begins_with("switch")):
			n += 1
		if o == d:
			return str(n)
	return str(n)


## Name of DIN entry {"owner", "dn"} when `sim_id` is one of its elements, else "".
static func _din_name(inst: Installation, entry: Dictionary, sim_id: String) -> String:
	var panel: PlacedDevice = inst.devices[entry["owner"]]
	var dn: Dictionary = entry["dn"]
	var did: String = dn["id"]
	match _kind(dn):
		"breaker", "rcbo":
			if sim_id == did or (_kind(dn) == "rcbo" and sim_id == did + ".b"):
				var base: String = str(Catalog.din(dn["type"])["name"])
				var rank: int = _din_rank(panel, dn)
				return base if rank == 1 else "%s (%d)" % [base, rank]
		"rcd":
			if sim_id == did:
				return _tr("Chránič")
		"relay":
			if sim_id == did:
				return str(Catalog.din(dn["type"])["name"])
		"main_switch":
			if sim_id == did + ".l" or sim_id == did + ".n":
				return _tr("Hlavní vypínač")
	return ""


static func _din_rank(panel: PlacedDevice, dn: Dictionary) -> int:
	var n: int = 0
	for o: Dictionary in panel.din:
		if o["type"] == dn["type"]:
			n += 1
		if o["id"] == dn["id"]:
			return n
	return n


static func _tr(s: String) -> String:
	return TranslationServer.translate(s)
