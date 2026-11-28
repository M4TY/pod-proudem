class_name Resistor
extends Element

var ohms: float
var a: String
var b: String


func _init(id_: String, a_: String, b_: String, ohms_: float) -> void:
	id = id_
	a = a_
	b = b_
	ohms = ohms_


func terminals() -> Array[String]:
	return [a, b]


func branches() -> Array[Branch]:
	return [Branch.make(a, b, ohms, id + ":r")]
