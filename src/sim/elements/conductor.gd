class_name Conductor
extends Element
## One copper wire (core) of given cross-section and length.

var current: float = 0.0
var heat: float = 0.0  # thermal accumulator, see Thermal
var damaged: bool = false
var section_mm2: float
var length_m: float
var _a: String
var _b: String


func _init(id_: String, a: String, b: String, section_mm2_: float, length_m_: float) -> void:
	id = id_
	_a = a
	_b = b
	section_mm2 = section_mm2_
	length_m = length_m_


func resistance() -> float:
	return SimConstants.COPPER_RHO * length_m / section_mm2


func iz() -> float:
	if not SimConstants.IZ_TABLE.has(section_mm2):
		push_error("Conductor '%s': no Iz for section %s mm2" % [id, section_mm2])
		return 0.0
	return SimConstants.IZ_TABLE[section_mm2]


func heat_ratio() -> float:
	return heat / SimConstants.CABLE_THERMAL_H


func branches() -> Array[Branch]:
	return [Branch.make(_a, _b, resistance(), id + ":r")]


func on_solved(sol: Solution) -> void:
	current = absf(sol.current(id + ":r"))
