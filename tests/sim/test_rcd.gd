extends TestCase


func _build(leak_ohms: float) -> Array:
	var c := Circuit.new()
	var g := GridSource.new("g")
	c.add(g)
	var rcd := Rcd.new("rcd", 25.0, 0.03)
	c.add(rcd)
	c.connect_terminals("g.L", "rcd.L_in")
	c.connect_terminals("g.PEN", "rcd.N_in")
	c.connect_terminals("g.PEN", "PE")
	c.add(Load.new("load", "rcd.L_out", "rcd.N_out", 1000.0))
	if leak_ohms > 0.0:
		c.add(Resistor.new("leak", "rcd.L_out", "PE", leak_ohms))
	var sol := MnaSolver.solve(c)
	assert_true(sol.ok)
	return [c, rcd]


func test_healthy_load_has_no_residual() -> void:
	var rcd: Rcd = _build(0.0)[1]
	assert_near(rcd.residual, 0.0, 1e-6)
	assert_true(not rcd.should_trip())


func test_leak_to_pe_trips() -> void:
	var rcd: Rcd = _build(2000.0)[1]
	assert_near(rcd.residual, 0.115, 0.002)
	assert_true(rcd.should_trip())


func test_small_leak_does_not_trip() -> void:
	var rcd: Rcd = _build(15000.0)[1]
	assert_true(rcd.residual > 0.01 and rcd.residual < 0.03)
	assert_true(not rcd.should_trip())


func test_test_button_trips() -> void:
	var rcd: Rcd = _build(0.0)[1]
	rcd.test_button()
	assert_true(not rcd.closed)


func test_open_has_no_branches_and_reclose() -> void:
	var rcd: Rcd = _build(2000.0)[1]
	rcd.trip()
	assert_eq(rcd.branches().size(), 0)
	assert_true(not rcd.should_trip())
	rcd.reclose()
	assert_eq(rcd.branches().size(), 2)
