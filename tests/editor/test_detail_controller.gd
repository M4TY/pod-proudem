extends TestCase


func _socket_setup() -> Array:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	return [inst, s, c]


func _ctl_for(inst: Installation) -> EditorController:
	var ctl: EditorController = EditorController.new(inst)
	ctl.tick(0.1)
	return ctl


func _find(arr: Array, id: String) -> Dictionary:
	for d: Dictionary in arr:
		if d["id"] == id:
			return d
	return {}


func test_layout_lists_terminals_and_cable_ends() -> void:
	var setup: Array = _socket_setup()
	var inst: Installation = setup[0]
	var s: String = setup[1]
	var c: String = setup[2]
	var dc: DetailController = DetailController.new(_ctl_for(inst), s)
	var lay: Dictionary = dc.layout()
	var pts: Array = lay["points"]
	assert_eq(pts.size(), 3)
	assert_eq(_find(pts, s + "/L")["label"], "L")
	assert_eq(_find(pts, s + "/PE")["kind"], "terminal")
	assert_eq(_find(pts, s + "/N")["capacity"], 2)
	var ends: Array = lay["ends"]
	assert_eq(ends.size(), 3)
	assert_eq(_find(ends, c + ".PE/b")["color"], Catalog.COLOR_PE)
	assert_eq(_find(ends, c + ".L/b")["color"], Catalog.COLOR_L)
	assert_eq(_find(ends, c + ".N/b")["color"], Catalog.COLOR_N)
	assert_eq(_find(ends, c + ".L/b")["label"], "kabel k Rozvodnice · L")
	assert_eq(_find(ends, c + ".L/b")["connected_to"], "")
	for e: Dictionary in ends:
		assert_true((e["pos"] as Vector2).y > 0.8)


func test_click_end_then_point_connects() -> void:
	var setup: Array = _socket_setup()
	var inst: Installation = setup[0]
	var s: String = setup[1]
	var c: String = setup[2]
	var ctl: EditorController = _ctl_for(inst)
	var dc: DetailController = DetailController.new(ctl, s)
	dc.click_end(c + ".L/b")
	assert_eq(dc.selected_end, c + ".L/b")
	dc.click_point(s + "/L")
	assert_eq(inst.connections[c + ".L/b"], s + "/L")
	assert_eq(ctl.message, "")
	assert_eq(dc.selected_end, "")
	assert_eq(_find(dc.layout()["points"], s + "/L")["used"], 1)
	assert_eq(_find(dc.layout()["ends"], c + ".L/b")["connected_to"], s + "/L")


func test_click_point_without_end_does_nothing() -> void:
	var setup: Array = _socket_setup()
	var inst: Installation = setup[0]
	var dc: DetailController = DetailController.new(_ctl_for(inst), setup[1])
	var rev: int = inst.revision
	dc.click_point(setup[1] + "/L")
	assert_eq(inst.revision, rev)
	assert_eq(dc.ctl.message, "")


func test_rejected_connection_sets_message() -> void:
	var setup: Array = _socket_setup()
	var inst: Installation = setup[0]
	var s: String = setup[1]
	var c: String = setup[2]
	var ctl: EditorController = _ctl_for(inst)
	var dc: DetailController = DetailController.new(ctl, s)
	dc.click_end(c + ".L/b")
	dc.click_point("panel/bar.N")
	assert_true(ctl.message != "")
	assert_true(not inst.connections.has(c + ".L/b"))
	assert_eq(dc.selected_end, "", "cleared after a failed attempt")


func test_disconnect_by_clicking_connected_end() -> void:
	var setup: Array = _socket_setup()
	var inst: Installation = setup[0]
	var s: String = setup[1]
	var c: String = setup[2]
	inst.connect_wire(c + ".L/b", s + "/L")
	var dc: DetailController = DetailController.new(_ctl_for(inst), s)
	dc.click_end(c + ".L/b")
	assert_true(not inst.connections.has(c + ".L/b"))
	assert_eq(dc.selected_end, "")
	inst.connect_wire(c + ".N/b", s + "/N")
	dc.click_connected_end(c + ".N/b")
	assert_true(not inst.connections.has(c + ".N/b"))


func test_panel_layout_has_din_bars_supply() -> void:
	var setup: Array = _socket_setup()
	var inst: Installation = setup[0]
	inst.add_wago("panel", "wago_5")
	var dc: DetailController = DetailController.new(_ctl_for(inst), "panel")
	var lay: Dictionary = dc.layout()
	var pts: Array = lay["points"]
	assert_eq(_find(pts, "panel/supply.L")["kind"], "supply")
	assert_eq(_find(pts, "panel/supply.PEN")["label"], "Přívod PEN")
	assert_eq(_find(pts, "panel/bar.N")["kind"], "bar")
	assert_eq(_find(pts, "panel/bar.PE")["label"], "Lišta PE")
	assert_eq(_find(pts, "panel/bar.N")["capacity"], -1)
	assert_eq(_find(pts, "panel/w1")["kind"], "wago")
	assert_eq(_find(pts, "panel/w1")["label"], "WAGO 5")
	assert_eq(_find(pts, "panel/w1")["capacity"], 5)
	assert_eq(_find(pts, "panel/hv1/L_in")["label"], "Hlavní vypínač L_in")
	assert_eq(_find(pts, "panel/b10_1/in")["label"], "B10 in")
	var din: Array = lay["din"]
	assert_eq(din.size(), 4)
	assert_eq(_find(din, "fi1")["label"], "Chránič")
	assert_eq(_find(din, "hv1")["closed"], true)
	# 8 jumpers = 16 ends in their own group
	assert_eq(lay["ends"].size(), 16 + 3)
	assert_eq(_find(lay["ends"], "j1/a")["label"], "propojka · a")


func test_layout_bounds_and_no_overlap() -> void:
	var setup: Array = _socket_setup()
	var inst: Installation = setup[0]
	inst.add_wago("panel", "wago_3")
	inst.add_wago("panel", "wago_5")
	inst.add_din("breaker_b16")
	var jb: String = inst.add_device("junction_box", Vector2(3.0, 0.0))
	inst.add_wago(jb, "wago_3")
	inst.add_cable("cyky_3x1_5", "panel", jb, PackedVector2Array())
	for dev: String in ["panel", setup[1], jb]:
		var lay: Dictionary = DetailController.new(_ctl_for(inst), dev).layout()
		var seen: Dictionary = {}
		var items: Array = []
		items.append_array(lay["points"])
		items.append_array(lay["ends"])
		items.append_array(lay["din"])
		for it: Dictionary in items:
			var p: Vector2 = it["pos"]
			assert_true(p.x >= 0.02 and p.x <= 0.98 and p.y >= 0.02 and p.y <= 0.98, "%s out of bounds %s" % [it["id"], p])
			assert_true(not seen.has(p), "%s overlaps %s at %s" % [it["id"], seen.get(p, ""), p])
			seen[p] = it["id"]


func test_live_point_after_wiring() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var s: String = inst.add_device("socket", Vector2(1.0, 0.0))
	var c: String = inst.add_cable("cyky_3x2_5", "panel", s, PackedVector2Array())
	inst.connect_wire(c + ".L/a", "panel/b16_1/out")
	inst.connect_wire(c + ".L/b", s + "/L")
	var ctl: EditorController = _ctl_for(inst)
	ctl.tick(0.1)
	var dc: DetailController = DetailController.new(ctl, s)
	assert_true(dc.live(s + "/L"))
	assert_true(dc.live(c + ".L/b"))
	assert_true(not dc.live(s + "/N"))
	assert_true(not dc.live(c + ".N/b"))


func test_panel_only_operations() -> void:
	var setup: Array = _socket_setup()
	var inst: Installation = setup[0]
	var ctl: EditorController = _ctl_for(inst)
	var dc: DetailController = DetailController.new(ctl, setup[1])
	dc.add_din("rcd")
	assert_true(ctl.message != "")
	assert_eq((inst.devices["panel"] as PlacedDevice).din.size(), 4)
	ctl.message = ""
	dc.add_jumper(Catalog.COLOR_L)
	assert_true(ctl.message != "")
	ctl.message = ""
	dc.add_wago("wago_3")
	assert_eq(ctl.message, "", "a socket box takes a WAGO (PE / N pass-through)")
	assert_eq((inst.devices[setup[1]] as PlacedDevice).wagos.size(), 1)
	var pd: DetailController = DetailController.new(ctl, "panel")
	ctl.message = ""
	pd.add_din("rcd")
	pd.add_wago("wago_3")
	pd.add_jumper(Catalog.COLOR_N)
	assert_eq(ctl.message, "")
	assert_eq((inst.devices["panel"] as PlacedDevice).din.size(), 5)
	pd.remove_din("fi2")
	assert_eq((inst.devices["panel"] as PlacedDevice).din.size(), 4)
	pd.add_din("bogus")
	assert_true(ctl.message != "")


func test_disconnect_sets_message_with_end_label() -> void:
	var setup: Array = _socket_setup()
	var inst: Installation = setup[0]
	var s: String = setup[1]
	var c: String = setup[2]
	inst.connect_wire(c + ".L/b", s + "/L")
	var ctl: EditorController = _ctl_for(inst)
	var dc: DetailController = DetailController.new(ctl, s)
	var label: String = _find(dc.layout()["ends"], c + ".L/b")["label"]
	assert_true(label != "")
	dc.click_end(c + ".L/b")
	assert_eq(ctl.message, "Odpojeno: %s" % label)


func test_insert_typical_refused_when_panel_has_din() -> void:
	var setup: Array = _socket_setup()
	var inst: Installation = setup[0]
	var ctl: EditorController = _ctl_for(inst)
	var pd: DetailController = DetailController.new(ctl, "panel")
	var wires_before: int = inst.wires.size()
	pd.insert_typical()
	assert_eq(ctl.message, "Rozvodnice už přístroje má — typickou sestavu lze vložit jen do prázdné.")
	assert_eq((inst.devices["panel"] as PlacedDevice).din.size(), 4)
	assert_eq(inst.wires.size(), wires_before, "no extra jumpers")
	var empty: EditorController = EditorController.new(Installation.new_default())
	DetailController.new(empty, "panel").insert_typical()
	assert_eq(empty.message, "")
	assert_eq((empty.inst.devices["panel"] as PlacedDevice).din.size(), 4)


func _din_ids(inst: Installation) -> Array[String]:
	var out: Array[String] = []
	for dn: Dictionary in (inst.devices[Installation.PANEL_ID] as PlacedDevice).din:
		out.append(str(dn["id"]))
	return out


func test_move_din_reorders_and_keeps_wiring() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var before: Array[String] = _din_ids(inst)
	assert_true(before.size() >= 3, "typical panel has several devices")
	var conns: Dictionary = inst.connections.duplicate()
	var rev: int = inst.revision
	var first: String = before[0]
	assert_true(inst.move_din(first, 2))
	var after: Array[String] = _din_ids(inst)
	assert_eq(after[2], first, "moved to index 2")
	assert_eq(after.size(), before.size())
	assert_eq(inst.connections, conns, "wires stay on the same device terminals")
	assert_true(inst.revision > rev, "the move is a model change (undo, autosave)")


func test_move_din_same_place_or_unknown_is_no_change() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var ids: Array[String] = _din_ids(inst)
	var rev: int = inst.revision
	assert_true(not inst.move_din(ids[1], 1), "same index")
	assert_true(not inst.move_din("nope", 0), "unknown id")
	assert_eq(inst.revision, rev)
	assert_true(inst.move_din(ids[0], 99), "index past the end goes last")
	assert_eq(_din_ids(inst)[-1], ids[0])


func test_move_din_is_undoable() -> void:
	var inst: Installation = Installation.new_default()
	inst.insert_typical_panel()
	var ctl: EditorController = _ctl_for(inst)
	var ids: Array[String] = _din_ids(ctl.inst)
	var dc: DetailController = DetailController.new(ctl, Installation.PANEL_ID)
	dc.move_din(ids[0], ids.size() - 1)
	assert_eq(_din_ids(ctl.inst)[-1], ids[0])
	ctl.undo()
	assert_eq(_din_ids(ctl.inst), ids, "undo restores the order")
