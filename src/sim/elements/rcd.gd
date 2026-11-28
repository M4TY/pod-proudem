class_name Rcd
extends Element
## Two-pole residual current device (RCD / proudovy chranic).

var rated_a: float
var residual_a: float
var closed: bool = true
var residual: float = 0.0  # |I_L + I_N|, A
var current: float = 0.0  # absolute L branch current, A


func _init(id_: String, rated_a_: float, residual_a_: float) -> void:
	id = id_
	rated_a = rated_a_
	residual_a = residual_a_


func terminals() -> Array[String]:
	return [id + ".L_in", id + ".L_out", id + ".N_in", id + ".N_out"]


func branches() -> Array[Branch]:
	if not closed:
		return []
	return [
		Branch.make(id + ".L_in", id + ".L_out", SimConstants.CONTACT_R, id + ":l"),
		Branch.make(id + ".N_in", id + ".N_out", SimConstants.CONTACT_R, id + ":n"),
	]


func on_solved(sol: Solution) -> void:
	if not closed:
		residual = 0.0
		current = 0.0
		return
	var il: float = sol.current(id + ":l")
	var in_: float = sol.current(id + ":n")
	residual = absf(il + in_)
	current = absf(il)


func should_trip() -> bool:
	return closed and residual >= residual_a


func trip() -> void:
	closed = false
	version += 1


func reclose() -> void:
	closed = true
	version += 1


func test_button() -> void:
	trip()
