class_name Circuit
extends RefCounted
## Circuit graph: elements plus zero-resistance terminal links (union-find).

var elements: Array[Element] = []
var _links: Array[PackedStringArray] = []
var _parent: Dictionary = {}
var _dirty: bool = true
var revision: int = 0  # bumped by add/remove/connect_terminals/disconnect_all


## Adds the element; a duplicate id is an error and returns null without adding.
func add(e: Element) -> Element:
	if get_element(e.id) != null:
		push_error("Circuit: duplicate element id '%s'; not added" % e.id)
		return null
	elements.append(e)
	revision += 1
	return e


## Removes the element with the given id; no-op if absent.
func remove(id: String) -> void:
	for i in elements.size():
		if elements[i].id == id:
			elements.remove_at(i)
			revision += 1
			return


func get_element(id: String) -> Element:
	for e in elements:
		if e.id == id:
			return e
	return null


func connect_terminals(a: String, b: String) -> void:
	_links.append(PackedStringArray([a, b]))
	revision += 1
	_dirty = true


func disconnect_all(terminal: String) -> void:
	var kept: Array[PackedStringArray] = []
	for l in _links:
		if l[0] != terminal and l[1] != terminal:
			kept.append(l)
	_links = kept
	revision += 1
	_dirty = true


## All terminals mentioned in connect_terminals links.
func linked_terminals() -> Array[String]:
	var out: Array[String] = []
	for l in _links:
		for t in l:
			if not out.has(t):
				out.append(t)
	return out


## Root terminal of the set containing `terminal`. The set containing EARTH always has root EARTH.
func node_of(terminal: String) -> String:
	_rebuild()
	return _find(terminal)


func _rebuild() -> void:
	if not _dirty:
		return
	_parent = {}
	for l in _links:
		var ra := _find(l[0])
		var rb := _find(l[1])
		if ra == rb:
			continue
		if rb == SimConstants.EARTH:
			_parent[ra] = rb
		else:
			_parent[rb] = ra
	_dirty = false


func _find(t: String) -> String:
	var r := t
	while _parent.has(r):
		r = _parent[r]
	var cur := t
	while _parent.has(cur):
		var nxt: String = _parent[cur]
		_parent[cur] = r
		cur = nxt
	return r
