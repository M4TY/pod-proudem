class_name Element
extends RefCounted
## Base class of circuit elements.

var id: String


func branches() -> Array[Branch]:
	return []


func sources() -> Array[VoltageSource]:
	return []


func on_solved(_sol: Solution) -> void:
	pass
