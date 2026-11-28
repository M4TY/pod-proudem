class_name Solution
extends RefCounted
## Result of one MNA solve.

var ok: bool = false
var _voltages: Dictionary = {}  # terminal -> volts relative to EARTH
var _currents: Dictionary = {}  # key -> amps


func voltage(terminal: String) -> float:
	return _voltages.get(terminal, 0.0)


func voltage_between(a: String, b: String) -> float:
	return voltage(a) - voltage(b)


func current(key: String) -> float:
	return _currents.get(key, 0.0)
