extends TestCase


class Source extends Element:
	var _pos: String
	var _neg: String
	var _volts: float

	func _init(id_: String, pos: String, neg: String, volts: float) -> void:
		id = id_
		_pos = pos
		_neg = neg
		_volts = volts

	func sources() -> Array[VoltageSource]:
		return [VoltageSource.make(_pos, _neg, _volts, id + ":v")]


class Spy extends Element:
	var got: Solution

	func on_solved(sol: Solution) -> void:
		got = sol


func test_voltage_divider() -> void:
	var c := Circuit.new()
	c.add(Source.new("src", "A", SimConstants.EARTH, 10.0))
	c.add(Resistor.new("r1", "A", "B", 1000.0))
	c.add(Resistor.new("r2", "B", SimConstants.EARTH, 1000.0))
	var sol := MnaSolver.solve(c)
	assert_true(sol.ok)
	assert_near(sol.voltage("B"), 5.0, 1e-5)
	assert_near(sol.voltage_between("A", "B"), 5.0, 1e-5)
	assert_near(sol.current("r1:r"), 0.005, 1e-7)
	assert_near(sol.current("src:v"), 0.005, 1e-7)
	assert_eq(sol.current("nope"), 0.0)
	assert_eq(sol.voltage("nope"), 0.0)


func test_connected_terminals_share_voltage() -> void:
	var c := Circuit.new()
	c.add(Source.new("src", "A", SimConstants.EARTH, 10.0))
	c.add(Resistor.new("r1", "A", "X", 1000.0))
	c.add(Resistor.new("r2", "Y", SimConstants.EARTH, 1000.0))
	c.connect_terminals("X", "Y")
	var sol := MnaSolver.solve(c)
	assert_near(sol.voltage("X"), sol.voltage("Y"), 1e-12)
	assert_near(sol.voltage("X"), 5.0, 1e-5)


func test_disconnect_all_removes_links() -> void:
	var c := Circuit.new()
	c.connect_terminals("X", "Y")
	c.connect_terminals("Y", "Z")
	assert_eq(c.node_of("X"), c.node_of("Z"))
	c.disconnect_all("Y")
	assert_true(c.node_of("X") != c.node_of("Z"))
	assert_true(c.node_of("X") != c.node_of("Y"))


func test_earth_is_root_of_its_set() -> void:
	var c := Circuit.new()
	c.connect_terminals("X", "Y")
	c.connect_terminals("Y", SimConstants.EARTH)
	assert_eq(c.node_of("X"), SimConstants.EARTH)
	var c2 := Circuit.new()
	c2.connect_terminals(SimConstants.EARTH, "Y")
	c2.connect_terminals("Y", "X")
	assert_eq(c2.node_of("X"), SimConstants.EARTH)


func test_terminal_linked_to_earth_is_ground() -> void:
	var c := Circuit.new()
	c.add(Source.new("src", "A", "N", 10.0))
	c.add(Resistor.new("r", "A", "N", 100.0))
	c.connect_terminals("N", SimConstants.EARTH)
	var sol := MnaSolver.solve(c)
	assert_near(sol.voltage("N"), 0.0, 1e-12)
	assert_near(sol.voltage("A"), 10.0, 1e-6)


func test_floating_island_is_finite() -> void:
	var c := Circuit.new()
	c.add(Resistor.new("r", "P", "Q", 100.0))
	var sol := MnaSolver.solve(c)
	assert_true(is_finite(sol.voltage("P")))
	assert_near(sol.voltage("P"), 0.0, 1e-6)


func test_dead_end_takes_source_voltage() -> void:
	var c := Circuit.new()
	c.add(Source.new("src", "L", SimConstants.EARTH, 230.0))
	c.add(Resistor.new("r", "L", "lamp", 100.0))
	var sol := MnaSolver.solve(c)
	assert_near(sol.voltage("lamp"), 230.0, 1e-3)


func test_zero_resistance_branch_is_clamped() -> void:
	var c := Circuit.new()
	c.add(Source.new("src", "A", SimConstants.EARTH, 10.0))
	c.add(Resistor.new("short", "A", SimConstants.EARTH, 0.0))
	var sol := MnaSolver.solve(c)
	assert_true(is_finite(sol.current("short:r")))
	assert_near(sol.current("short:r"), 10.0 / SimConstants.MIN_R, 1.0)


func test_on_solved_called_and_get_element() -> void:
	var c := Circuit.new()
	var spy := Spy.new()
	spy.id = "spy"
	c.add(spy)
	assert_true(c.get_element("spy") == spy)
	assert_true(c.get_element("zzz") == null)
	var sol := MnaSolver.solve(c)
	assert_true(spy.got == sol)


func test_singular_gives_not_ok_and_zeros() -> void:
	# two ideal sources in parallel with different voltages -> singular
	var c := Circuit.new()
	c.add(Source.new("s1", "A", SimConstants.EARTH, 10.0))
	c.add(Source.new("s2", "A", SimConstants.EARTH, 20.0))
	var spy := Spy.new()
	spy.id = "spy"
	c.add(spy)
	var sol := MnaSolver.solve(c)
	assert_true(not sol.ok)
	assert_eq(sol.voltage("A"), 0.0)
	assert_eq(sol.current("s1:v"), 0.0)
	assert_true(spy.got == sol)


func test_link_only_terminal_has_node_voltage() -> void:
	var c := Circuit.new()
	c.add(Source.new("src", "A", SimConstants.EARTH, 10.0))
	c.add(Resistor.new("r", "A", SimConstants.EARTH, 100.0))
	c.connect_terminals("A", "J")
	var sol := MnaSolver.solve(c)
	assert_near(sol.voltage("J"), sol.voltage("A"), 1e-12)
	assert_near(sol.voltage("J"), 10.0, 1e-5)
