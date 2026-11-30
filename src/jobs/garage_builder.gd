class_name GarageBuilder
extends RefCounted
## Start installations of the Chapter 2 jobs on the garage map: what an earlier electrician left,
## faults included. Positions are on the garage plan (FloorPlan.garage()).

const LIGHT: Vector2 = Vector2(23.0, 2.5)  # garage ceiling
const SWITCH: Vector2 = Vector2(20.0, 3.6)  # garage west wall, beside the side door
const SOCKET: Vector2 = Vector2(20.0, 1.0)  # garage west wall
const OUTDOOR: Vector2 = Vector2(26.0, 2.0)  # garage east wall, outside face
const YARD: Array[Vector2] = [Vector2(11.0, 1.5)]  # cable route across the yard
const WORKSHOP_LIGHT: Vector2 = Vector2(23.0, 6.5)  # dílna ceiling
const WORKSHOP_SWITCH: Vector2 = Vector2(20.0, 6.5)  # dílna west wall

var ctl: EditorController
var b: AcceptanceBuilder


func _init(plan_id: String = FloorPlan.PLAN_GARAGE) -> void:
	ctl = EditorController.new(Installation.new_default(plan_id))
	b = AcceptanceBuilder.new(ctl)
	b.insert_typical_panel()
	b.main_switch(false)


func done() -> Installation:
	b.main_switch(true)
	return ctl.inst


## Garage light on B10 whose switch breaks N instead of L (the fault of the first job).
## Returns {"light", "switch", "feed", "drop"}.
func garage_light_switching_n() -> Dictionary:
	var light: String = b.place("light", LIGHT)
	var sw: String = b.place("switch_1", SWITCH)
	var feed: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, sw, YARD)
	var drop: String = b.cable("cyky_3x1_5", sw, light)
	var p: String = Installation.PANEL_ID
	b.wire_cores(p, feed, "a", {"L": p + "/b10_1/out", "N": p + "/bar.N", "PE": p + "/bar.PE"})
	var wl: String = b.add_wago(sw)
	var wpe: String = b.add_wago(sw)
	b.wire_cores(sw, feed, "b", {"L": wl, "N": sw + "/L", "PE": wpe})
	b.wire_cores(sw, drop, "a", {"L": wl, "N": sw + "/1", "PE": wpe})
	b.wire_cores(light, drop, "b", {"L": light + "/L", "N": light + "/N", "PE": light + "/PE"})
	return {"light": light, "switch": sw, "feed": feed, "drop": drop}


const SUBPANEL: Vector2 = Vector2(28.0, 1.0)  # cabin: Pokoj west wall
const GARDEN: Array[Vector2] = [Vector2(15.0, 1.5)]  # cabin map: cable route through the garden


## Cabin map: a sub-panel with a main switch, fed from a new B32 in the main panel by 3×6. pe false
## leaves the feed's PE core loose at the sub-panel (the fault of the cabin job). Returns
## {"subpanel", "main_switch"}.
func subpanel_fed(pe: bool) -> Dictionary:
	var sp: String = b.place("subpanel", SUBPANEL)
	var hv: String = ctl.inst.add_din("main_switch", sp)
	var b32: String = extra_breaker("breaker_b32")
	var feed: String = b.cable("cyky_3x6", Installation.PANEL_ID, sp, GARDEN)
	var p: String = Installation.PANEL_ID
	b.wire_cores(p, feed, "a", {"L": p + "/" + b32 + "/out", "N": p + "/bar.N", "PE": p + "/bar.PE"})
	var at: Dictionary = {"L": sp + "/" + hv + "/L_in", "N": sp + "/bar.N"}
	if pe:
		at["PE"] = sp + "/bar.PE"
	b.wire_cores(sp, feed, "b", at)
	return {"subpanel": sp, "main_switch": hv}


## A breaker of `type` fed from the B16 input (same RCD). Returns its DIN id.
func extra_breaker(type: String) -> String:
	var din: String = ctl.inst.add_din(type)
	var j: String = ctl.inst.add_jumper(Catalog.COLOR_L)
	ctl.inst.connect_wire(j + "/a", Installation.PANEL_ID + "/b16_1/in")
	ctl.inst.connect_wire(j + "/b", Installation.PANEL_ID + "/" + din + "/in")
	return din


## Light with a switch (ř. 1, breaking L) on breaker `din` over 3×1,5; pe_at_light false leaves the
## PE core loose at the light.
func switched_light(light_pos: Vector2, switch_pos: Vector2, din: String, pe_at_light: bool) -> Dictionary:
	var light: String = b.place("light", light_pos)
	var sw: String = b.place("switch_1", switch_pos)
	var feed: String = b.cable("cyky_3x1_5", Installation.PANEL_ID, sw, YARD)
	var drop: String = b.cable("cyky_3x1_5", sw, light)
	var p: String = Installation.PANEL_ID
	b.wire_cores(p, feed, "a", {"L": p + "/" + din + "/out", "N": p + "/bar.N", "PE": p + "/bar.PE"})
	var wn: String = b.add_wago(sw)
	var wpe: String = b.add_wago(sw)
	b.wire_cores(sw, feed, "b", {"L": sw + "/L", "N": wn, "PE": wpe})
	b.wire_cores(sw, drop, "a", {"L": sw + "/1", "N": wn, "PE": wpe})
	var at_light: Dictionary = {"L": light + "/L", "N": light + "/N"}
	if pe_at_light:
		at_light["PE"] = light + "/PE"
	b.wire_cores(light, drop, "b", at_light)
	return {"light": light, "switch": sw}


const BOILER: Vector2 = Vector2(26.0, 6.5)  # dílna east wall


## Boiler wired straight to B16 by 3×2,5 (always heating); pe false leaves its PE core loose.
func boiler_on_b16(pe: bool) -> String:
	var bo: String = b.place("boiler", BOILER)
	var c: String = b.cable("cyky_3x2_5", Installation.PANEL_ID, bo, YARD)
	var p: String = Installation.PANEL_ID
	b.wire_cores(p, c, "a", {"L": p + "/b16_1/out", "N": p + "/bar.N", "PE": p + "/bar.PE"})
	var at: Dictionary = {"L": bo + "/L", "N": bo + "/N"}
	if pe:
		at["PE"] = bo + "/PE"
	b.wire_cores(bo, c, "b", at)
	return bo


## Garage socket on B16 with the PE core left loose at the socket (the fault of the second job).
func garage_socket_without_pe() -> String:
	var s: String = b.place("socket", SOCKET)
	var c: String = b.cable("cyky_3x2_5", Installation.PANEL_ID, s, YARD)
	var p: String = Installation.PANEL_ID
	b.wire_cores(p, c, "a", {"L": p + "/b16_1/out", "N": p + "/bar.N", "PE": p + "/bar.PE"})
	b.wire_cores(s, c, "b", {"L": s + "/L", "N": s + "/N"})
	return s


## Outdoor socket on its own B16 taken straight from the main switch, outside the RCD (fault of the
## third job).
func outdoor_socket_outside_rcd() -> String:
	var s: String = b.place("socket_outdoor", OUTDOOR)
	var p: String = Installation.PANEL_ID
	var din: String = ctl.inst.add_din("breaker_b16")
	for link: Array in [[p + "/hv1/L_out", p + "/" + din + "/in", Catalog.COLOR_L]]:
		var j: String = ctl.inst.add_jumper(link[2])
		ctl.inst.connect_wire(j + "/a", link[0])
		ctl.inst.connect_wire(j + "/b", link[1])
	var c: String = b.cable("cyky_3x2_5", Installation.PANEL_ID, s, YARD)
	b.wire_cores(p, c, "a", {"L": p + "/" + din + "/out", "N": p + "/hv1/N_out", "PE": p + "/bar.PE"})
	b.wire_cores(s, c, "b", {"L": s + "/L", "N": s + "/N", "PE": s + "/PE"})
	return s
