class_name Cable
extends RefCounted
## A cable between two devices; one Wire per core.

var id: String = ""
var type_id: String = ""
var from_device: String = ""
var to_device: String = ""
var path: PackedVector2Array = PackedVector2Array()
var wire_ids: Array[String] = []


## Polyline length from->path->to plus the vertical drops to the cable route height.
func length(inst: Installation) -> float:
	var a: PlacedDevice = inst.devices[from_device]
	var b: PlacedDevice = inst.devices[to_device]
	var pts: PackedVector2Array = PackedVector2Array([a.position])
	pts.append_array(path)
	pts.append(b.position)
	var total: float = 0.0
	for i: int in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	total += absf(float(Catalog.device(a.type_id)["height"]) - Catalog.CABLE_ROUTE_HEIGHT)
	total += absf(float(Catalog.device(b.type_id)["height"]) - Catalog.CABLE_ROUTE_HEIGHT)
	return total
