class_name VoltageSource
extends RefCounted
## An ideal voltage source: V(pos) - V(neg) = volts.

var pos: String
var neg: String
var volts: float
var key: String


static func make(pos_: String, neg_: String, volts_: float, key_: String) -> VoltageSource:
	var s := VoltageSource.new()
	s.pos = pos_
	s.neg = neg_
	s.volts = volts_
	s.key = key_
	return s
