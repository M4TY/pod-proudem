extends TestCase


func test_solves_2x2() -> void:
	# 2x + y = 5, x + 3y = 10  ->  x = 1, y = 3
	var a: Array[PackedFloat64Array] = [PackedFloat64Array([2, 1]), PackedFloat64Array([1, 3])]
	var x := LinearSolver.solve(a, PackedFloat64Array([5, 10]))
	assert_near(x[0], 1.0, 1e-9)
	assert_near(x[1], 3.0, 1e-9)


func test_needs_pivoting() -> void:
	# zero on the diagonal: 0x + y = 2, x + y = 3 -> x = 1, y = 2
	var a: Array[PackedFloat64Array] = [PackedFloat64Array([0, 1]), PackedFloat64Array([1, 1])]
	var x := LinearSolver.solve(a, PackedFloat64Array([2, 3]))
	assert_near(x[0], 1.0, 1e-9)
	assert_near(x[1], 2.0, 1e-9)


func test_singular_returns_empty() -> void:
	var a: Array[PackedFloat64Array] = [PackedFloat64Array([1, 2]), PackedFloat64Array([2, 4])]
	var x := LinearSolver.solve(a, PackedFloat64Array([1, 2]))
	assert_eq(x.size(), 0)


func test_does_not_mutate_input() -> void:
	var a: Array[PackedFloat64Array] = [PackedFloat64Array([0, 1]), PackedFloat64Array([1, 1])]
	var b := PackedFloat64Array([2, 3])
	LinearSolver.solve(a, b)
	assert_eq(a[0][0], 0.0)
	assert_eq(a[1][0], 1.0)
	assert_eq(b[0], 2.0)
	assert_eq(b[1], 3.0)


func test_nan_in_matrix_returns_empty() -> void:
	var a: Array[PackedFloat64Array] = [PackedFloat64Array([NAN, 1]), PackedFloat64Array([1, 1])]
	assert_eq(LinearSolver.solve(a, PackedFloat64Array([2, 3])).size(), 0)
	var a2: Array[PackedFloat64Array] = [PackedFloat64Array([1, 1]), PackedFloat64Array([1, NAN])]
	assert_eq(LinearSolver.solve(a2, PackedFloat64Array([2, 3])).size(), 0)
