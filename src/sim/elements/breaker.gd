class_name Breaker
extends Element
## Miniature circuit breaker with magnetic and thermal trip.

var rated_a: float
var closed: bool = true
var heat: float = 0.0
var current: float = 0.0  # absolute branch current, A
var magnetic_mult: float = SimConstants.BREAKER_MAGNETIC_MULT  # construction parameter (curve), not state


func _init(id_: String, rated_a_: float, magnetic_mult_: float = SimConstants.BREAKER_MAGNETIC_MULT) -> void:
	id = id_
	rated_a = rated_a_
	magnetic_mult = magnetic_mult_


func terminals() -> Array[String]:
	return [id + ".in", id + ".out"]


func branches() -> Array[Branch]:
	if not closed:
		return []
	return [Branch.make(id + ".in", id + ".out", SimConstants.CONTACT_R, id + ":c")]


func on_solved(sol: Solution) -> void:
	current = absf(sol.current(id + ":c")) if closed else 0.0


func heat_ratio() -> float:
	return heat / SimConstants.BREAKER_THERMAL_H


func check_magnetic() -> bool:
	return current >= magnetic_mult * rated_a


func advance_heat(dt: float) -> void:
	heat = Thermal.advance(heat, current / rated_a, SimConstants.BREAKER_THERMAL_K0, dt)


func time_to_thermal_trip() -> float:
	return Thermal.time_to_limit(heat, current / rated_a, SimConstants.BREAKER_THERMAL_K0, SimConstants.BREAKER_THERMAL_H)


func is_thermally_tripped() -> bool:
	return heat >= SimConstants.BREAKER_THERMAL_H


func trip() -> void:
	closed = false
	version += 1


func reclose() -> void:
	closed = true
	version += 1
