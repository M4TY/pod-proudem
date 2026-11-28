class_name Resistor
extends Element

var ohms: float
var _a: String
var _b: String


func _init(id_: String, a: String, b: String, ohms_: float) -> void:
	id = id_
	_a = a
	_b = b
	ohms = ohms_


func branches() -> Array[Branch]:
	return [Branch.make(_a, _b, ohms, id + ":r")]
