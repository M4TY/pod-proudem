extends TestCase


func test_assert_near_fails_on_nan() -> void:
	var t := TestCase.new()
	t.assert_near(NAN, 1.0, 1e-3)
	assert_eq(t.failures.size(), 1)


func test_assert_near_fails_on_nan_expected() -> void:
	var t := TestCase.new()
	t.assert_near(1.0, NAN, 1e-3)
	assert_eq(t.failures.size(), 1)


func test_assert_near_fails_on_inf_unless_expected() -> void:
	var t := TestCase.new()
	t.assert_near(INF, 1.0, 1e-3)
	assert_eq(t.failures.size(), 1)
	t.assert_near(INF, INF, 1e-3)
	assert_eq(t.failures.size(), 1)


func test_assert_near_passes_when_close() -> void:
	var t := TestCase.new()
	t.assert_near(1.0, 1.0005, 1e-3)
	assert_eq(t.failures.size(), 0)
