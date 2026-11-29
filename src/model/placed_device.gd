class_name PlacedDevice
extends RefCounted
## A device placed on the floor plan.

var id: String = ""
var type_id: String = ""
var position: Vector2 = Vector2.ZERO
var wagos: Array[Dictionary] = []  # {id, type}; junction boxes and the panel
var din: Array[Dictionary] = []  # {id, type, label?}; panel only
var cover: bool = false  # panel only: front cover on
var appliance: String = ""  # sockets only, "" = nothing plugged in
