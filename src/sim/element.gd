class_name Element
extends RefCounted
## Base class of circuit elements.

var id: String
var version: int = 0  # bumped by every state-changing method


## All terminals of the element, even when its contacts are open.
func terminals() -> Array[String]:
	return []


func branches() -> Array[Branch]:
	return []


func sources() -> Array[VoltageSource]:
	return []


func on_solved(_sol: Solution) -> void:
	pass


## Time passes (timers). An element that changes state here bumps `version`.
func advance(_dt: float) -> void:
	pass
