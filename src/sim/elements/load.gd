class_name Load
extends Element
## Resistive consumer with a rated power at nominal voltage.

var on: bool = true:
	set(value):
		if value != on:
			on = value
			version += 1
var current: float = 0.0
var a: String
var b: String
var power_w: float
var _r: float = 0.0
var _valid: bool = true


func _init(id_: String, a_: String, b_: String, power_w_: float) -> void:
	id = id_
	a = a_
	b = b_
	power_w = power_w_
	if power_w_ <= 0.0:
		push_error("Load '%s': power_w must be > 0, got %s; treating as off" % [id_, power_w_])
		_valid = false
		return
	_r = SimConstants.NOMINAL_VOLTAGE * SimConstants.NOMINAL_VOLTAGE / power_w_


func terminals() -> Array[String]:
	return [a, b]


func branches() -> Array[Branch]:
	if not on or not _valid:
		return []
	return [Branch.make(a, b, _r, id + ":r")]


func on_solved(sol: Solution) -> void:
	current = absf(sol.current(id + ":r")) if (on and _valid) else 0.0


func actual_power() -> float:
	return current * current * _r
