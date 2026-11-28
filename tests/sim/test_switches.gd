extends TestCase


func _lamp_on(c: Circuit, lamp: Load) -> bool:
	var sol := MnaSolver.solve(c)
	assert_true(sol.ok)
	return lamp.current > 0.1


func test_single_switch() -> void:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var s := SwitchElement.new("s", SwitchElement.Kind.SINGLE_1)
	c.add(s)
	var lamp := Load.new("lamp", "s.1", "g.PEN", 60.0)
	c.add(lamp)
	c.connect_terminals("g.L", s.terminal("L"))
	assert_true(not _lamp_on(c, lamp))
	s.toggle()
	assert_true(_lamp_on(c, lamp))
	s.toggle()
	assert_true(not _lamp_on(c, lamp))


func test_series_switch_two_lamps() -> void:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var s := SwitchElement.new("s", SwitchElement.Kind.SERIES_5)
	c.add(s)
	var l1 := Load.new("l1", "s.1", "g.PEN", 60.0)
	var l2 := Load.new("l2", "s.2", "g.PEN", 60.0)
	c.add(l1)
	c.add(l2)
	c.connect_terminals("g.L", s.terminal("L"))
	assert_eq(s.state.size(), 2)
	for a in [false, true]:
		for b in [false, true]:
			s.state[0] = a
			s.state[1] = b
			var on1 := _lamp_on(c, l1)
			assert_eq(on1, a)
			assert_eq(l2.current > 0.1, b)


func test_toggle_out_of_range_no_change() -> void:
	var s := SwitchElement.new("s", SwitchElement.Kind.SINGLE_1)
	s.toggle(3)
	assert_true(not s.state[0])
	assert_eq(s.state.size(), 1)


func test_stair_two_places() -> void:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var s1 := SwitchElement.new("s1", SwitchElement.Kind.STAIR_6)
	var s2 := SwitchElement.new("s2", SwitchElement.Kind.STAIR_6)
	c.add(s1)
	c.add(s2)
	var lamp := Load.new("lamp", "s2.C", "g.PEN", 60.0)
	c.add(lamp)
	c.connect_terminals("g.L", "s1.C")
	c.connect_terminals("s1.1", "s2.1")
	c.connect_terminals("s1.2", "s2.2")
	var table := [[false, false, true], [true, false, false], [false, true, false], [true, true, true]]
	for row in table:
		s1.state[0] = row[0]
		s2.state[0] = row[1]
		assert_eq(_lamp_on(c, lamp), row[2], "row %s" % [row])


func test_stair_cross_three_places() -> void:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var s1 := SwitchElement.new("s1", SwitchElement.Kind.STAIR_6)
	var x := SwitchElement.new("x", SwitchElement.Kind.CROSS_7)
	var s2 := SwitchElement.new("s2", SwitchElement.Kind.STAIR_6)
	c.add(s1)
	c.add(x)
	c.add(s2)
	var lamp := Load.new("lamp", "s2.C", "g.PEN", 60.0)
	c.add(lamp)
	c.connect_terminals("g.L", "s1.C")
	c.connect_terminals("s1.1", "x.A1")
	c.connect_terminals("s1.2", "x.A2")
	c.connect_terminals("x.B1", "s2.1")
	c.connect_terminals("x.B2", "s2.2")
	var sws: Array[SwitchElement] = [s1, x, s2]
	for combo in range(8):
		for i in 3:
			sws[i].state[0] = (combo >> i) & 1 == 1
		var before := _lamp_on(c, lamp)
		for i in 3:
			sws[i].toggle()
			assert_true(_lamp_on(c, lamp) != before, "combo %d toggle %d" % [combo, i])
			sws[i].toggle()
