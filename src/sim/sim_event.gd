class_name SimEvent
extends RefCounted
## Something notable that happened during simulation (trip, shock, cable fault).

enum Type { BREAKER_MAGNETIC_TRIP, BREAKER_THERMAL_TRIP, RCD_TRIP, SHOCK, CABLE_OVERLOAD, CABLE_DAMAGED }

var type: Type
var element_id: String
var value: float  # current, A
var time: float  # simulated time, s
var severe: bool = false  # SHOCK only


static func make(type_: Type, element_id_: String, value_: float, time_: float, severe_: bool = false) -> SimEvent:
	var e := SimEvent.new()
	e.type = type_
	e.element_id = element_id_
	e.value = 0.0 if is_nan(value_) else value_
	e.time = time_
	e.severe = severe_
	return e
