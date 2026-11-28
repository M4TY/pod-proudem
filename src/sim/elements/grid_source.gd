class_name GridSource
extends Element
## Mains supply: ideal source behind internal resistances on L and PEN.
## Terminals: "<id>.L" and "<id>.PEN".

var current_l: float = 0.0


func _init(id_: String) -> void:
	id = id_


func terminals() -> Array[String]:
	return [id + ".L", id + ".PEN"]


func branches() -> Array[Branch]:
	return [
		Branch.make(id + ".Lint", id + ".L", SimConstants.SOURCE_R_L, id + ":l"),
		Branch.make(SimConstants.EARTH, id + ".PEN", SimConstants.SOURCE_R_PEN, id + ":pen"),
	]


func sources() -> Array[VoltageSource]:
	return [VoltageSource.make(id + ".Lint", SimConstants.EARTH, SimConstants.NOMINAL_VOLTAGE, id + ":v")]


func on_solved(sol: Solution) -> void:
	current_l = sol.current(id + ":l")
