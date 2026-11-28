extends TestCase
## replace_circuit carries runtime state onto a rebuilt circuit with the same element ids.


func _rcd_circuit() -> Array:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var r := Rcd.new("r", 40.0, 0.03)
	c.add(r)
	c.connect_terminals("g.L", "r.L_in")
	c.connect_terminals("g.PEN", "r.N_in")
	c.add(Load.new("l", "r.L_out", "r.N_out", 100.0))
	return [c, r]


func _breaker_circuit() -> Array:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var b := Breaker.new("b", 16.0)
	c.add(b)
	c.connect_terminals("g.L", "b.in")
	c.add(Load.new("l", "b.out", "g.PEN", 100.0))
	return [c, b]


func _conductor_circuit() -> Array:
	var c := Circuit.new()
	c.add(GridSource.new("g"))
	var w := Conductor.new("w", "g.L", "x", 1.5, 5.0)
	c.add(w)
	c.add(Load.new("l", "x", "g.PEN", 100.0))
	return [c, w]


func test_rcd_open_survives_replace() -> void:
	var old: Array = _rcd_circuit()
	var sim := Simulator.new(old[0])
	sim.step(0.0)
	(old[1] as Rcd).trip()
	var fresh: Array = _rcd_circuit()
	assert_true((fresh[1] as Rcd).closed, "fresh rcd starts closed")
	sim.replace_circuit(fresh[0])
	assert_true(not (fresh[1] as Rcd).closed)


func test_breaker_open_survives_replace() -> void:
	var old: Array = _breaker_circuit()
	var sim := Simulator.new(old[0])
	sim.step(0.0)
	(old[1] as Breaker).trip()
	var fresh: Array = _breaker_circuit()
	assert_true((fresh[1] as Breaker).closed, "fresh breaker starts closed")
	sim.replace_circuit(fresh[0])
	assert_true(not (fresh[1] as Breaker).closed)


func test_conductor_damage_survives_replace() -> void:
	var old: Array = _conductor_circuit()
	var sim := Simulator.new(old[0])
	sim.step(0.0)
	(old[1] as Conductor).damaged = true
	var fresh: Array = _conductor_circuit()
	assert_true(not (fresh[1] as Conductor).damaged, "fresh conductor starts intact")
	sim.replace_circuit(fresh[0])
	assert_true((fresh[1] as Conductor).damaged)
