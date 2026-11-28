class_name Load
extends Element
## Resistive consumer with a rated power at nominal voltage.

var on: bool = true
var current: float = 0.0
var _a: String
var _b: String
var _r: float = 0.0
var _valid: bool = true


func _init(id_: String, a: String, b: String, power_w: float) -> void:
	id = id_
	_a = a
	_b = b
	if power_w <= 0.0:
		push_error("Load '%s': power_w must be > 0, got %s; treating as off" % [id_, power_w])
		_valid = false
		return
	_r = SimConstants.NOMINAL_VOLTAGE * SimConstants.NOMINAL_VOLTAGE / power_w


func branches() -> Array[Branch]:
	if not on or not _valid:
		return []
	return [Branch.make(_a, _b, _r, id + ":r")]


func on_solved(sol: Solution) -> void:
	current = absf(sol.current(id + ":r")) if (on and _valid) else 0.0


func actual_power() -> float:
	return current * current * _r
