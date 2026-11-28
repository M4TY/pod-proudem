class_name TestCase
extends RefCounted
## Base class for tests. Subclasses define test_*() methods.

var failures: Array[String] = []
var assertions: int = 0


func assert_true(cond: bool, msg: String = "") -> void:
	assertions += 1
	if not cond:
		failures.append("assert_true failed" + _suffix(msg))


func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	assertions += 1
	if actual != expected:
		failures.append("assert_eq failed: actual=%s expected=%s%s" % [str(actual), str(expected), _suffix(msg)])


func assert_near(actual: float, expected: float, tol: float, msg: String = "") -> void:
	assertions += 1
	var ok: bool = actual == expected or (is_finite(actual) and is_finite(expected) and absf(actual - expected) <= tol)
	if not ok:
		failures.append("assert_near failed: actual=%s expected=%s tol=%s%s" % [str(actual), str(expected), str(tol), _suffix(msg)])


func _suffix(msg: String) -> String:
	return "" if msg.is_empty() else " (" + msg + ")"
