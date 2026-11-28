class_name SwitchElement
extends Element
## Light switches: 1 (single-pole), 5 (series), 6 (changeover), 7 (cross).

enum Kind { SINGLE_1, SERIES_5, STAIR_6, CROSS_7 }

var kind: Kind
var state: Array[bool] = []


func _init(id_: String, kind_: Kind) -> void:
	id = id_
	kind = kind_
	state.resize(2 if kind_ == Kind.SERIES_5 else 1)
	state.fill(false)


func terminal(name: String) -> String:
	return id + "." + name


func toggle(index: int = 0) -> void:
	if index < 0 or index >= state.size():
		push_error("SwitchElement '%s': toggle index %d out of range" % [id, index])
		return
	state[index] = not state[index]
	version += 1


func terminals() -> Array[String]:
	var names: Array[String] = []
	match kind:
		Kind.SINGLE_1:
			names = ["L", "1"]
		Kind.SERIES_5:
			names = ["L", "1", "2"]
		Kind.STAIR_6:
			names = ["C", "1", "2"]
		Kind.CROSS_7:
			names = ["A1", "A2", "B1", "B2"]
	var out: Array[String] = []
	for n in names:
		out.append(terminal(n))
	return out


func branches() -> Array[Branch]:
	var out: Array[Branch] = []
	match kind:
		Kind.SINGLE_1:
			if state[0]:
				out.append(_contact("L", "1"))
		Kind.SERIES_5:
			if state[0]:
				out.append(_contact("L", "1"))
			if state[1]:
				out.append(_contact("L", "2"))
		Kind.STAIR_6:
			out.append(_contact("C", "2" if state[0] else "1"))
		Kind.CROSS_7:
			if state[0]:
				out.append(_contact("A1", "B2"))
				out.append(_contact("A2", "B1"))
			else:
				out.append(_contact("A1", "B1"))
				out.append(_contact("A2", "B2"))
	return out


func _contact(a: String, b: String) -> Branch:
	return Branch.make(terminal(a), terminal(b), SimConstants.CONTACT_R, "%s:%s-%s" % [id, a, b])
