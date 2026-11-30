class_name Wire
extends RefCounted
## A single conductor: a cable core or a panel jumper. Ends are "<id>/a" and "<id>/b".

var id: String = ""
var section: float = 1.5  # mm^2
var color: Color = Color.WHITE
var length: float = 0.0  # m
var cable_id: String = ""  # owning cable, "" for a jumper
var owner: String = "panel"  # jumper only: the panel or sub-panel it lies in


func end_a() -> String:
	return id + "/a"


func end_b() -> String:
	return id + "/b"
