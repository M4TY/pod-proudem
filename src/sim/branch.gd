class_name Branch
extends RefCounted
## A resistive connection between two terminals.

var a: String
var b: String
var resistance: float
var key: String


static func make(a_: String, b_: String, r: float, key_: String) -> Branch:
	var br := Branch.new()
	br.a = a_
	br.b = b_
	br.resistance = r
	br.key = key_
	return br
