class_name TestRunnerLib
extends RefCounted

## Minimal assertion and reporting helper for Abyssal Vale headless GDScript tests.

var passed: int = 0
var failed: int = 0
var skipped: int = 0
var section: String = "default"
var _failures: Array[String] = []


func set_section(name: String) -> void:
	section = name
	print("[SUITE] %s" % name)


func pass_check(label: String) -> void:
	passed += 1
	print("[PASS] %s :: %s" % [section, label])


func fail_check(label: String, detail: String = "") -> void:
	failed += 1
	var msg: String = "%s :: %s" % [section, label]
	if not detail.is_empty():
		msg += " -- %s" % detail
	_failures.append(msg)
	print("[FAIL] %s" % msg)


func skip(label: String, reason: String = "") -> void:
	skipped += 1
	if reason.is_empty():
		print("[SKIP] %s :: %s" % [section, label])
	else:
		print("[SKIP] %s :: %s (%s)" % [section, label, reason])


func assert_true(cond: bool, label: String, detail: String = "") -> bool:
	if cond:
		pass_check(label)
		return true
	fail_check(label, detail if not detail.is_empty() else "expected true, got false")
	return false


func assert_false(cond: bool, label: String, detail: String = "") -> bool:
	if not cond:
		pass_check(label)
		return true
	fail_check(label, detail if not detail.is_empty() else "expected false, got true")
	return false


func assert_eq(actual: Variant, expected: Variant, label: String) -> bool:
	if typeof(actual) == typeof(expected) and actual == expected:
		pass_check(label)
		return true
	if (actual is int or actual is float) and (expected is int or expected is float):
		if is_equal_approx(float(actual), float(expected)):
			pass_check(label)
			return true
	fail_check(label, "expected=%s (%s), actual=%s (%s)" % [
		str(expected), type_string(typeof(expected)),
		str(actual), type_string(typeof(actual)),
	])
	return false


func assert_ne(actual: Variant, unexpected: Variant, label: String) -> bool:
	if typeof(actual) != typeof(unexpected) or actual != unexpected:
		pass_check(label)
		return true
	fail_check(label, "did not expect value=%s" % str(actual))
	return false


func assert_near(actual: float, expected: float, eps: float, label: String) -> bool:
	if is_finite(actual) and is_finite(expected) and absf(actual - expected) <= eps:
		pass_check(label)
		return true
	fail_check(label, "expected=%.6f +/- %.6f, actual=%.6f" % [expected, eps, actual])
	return false


func assert_gt(actual: float, threshold: float, label: String) -> bool:
	if is_finite(actual) and actual > threshold:
		pass_check(label)
		return true
	fail_check(label, "expected > %.6f, actual=%.6f" % [threshold, actual])
	return false


func assert_ge(actual: float, threshold: float, label: String) -> bool:
	if is_finite(actual) and actual >= threshold:
		pass_check(label)
		return true
	fail_check(label, "expected >= %.6f, actual=%.6f" % [threshold, actual])
	return false


func assert_lt(actual: float, threshold: float, label: String) -> bool:
	if is_finite(actual) and actual < threshold:
		pass_check(label)
		return true
	fail_check(label, "expected < %.6f, actual=%.6f" % [threshold, actual])
	return false


func assert_le(actual: float, threshold: float, label: String) -> bool:
	if is_finite(actual) and actual <= threshold:
		pass_check(label)
		return true
	fail_check(label, "expected <= %.6f, actual=%.6f" % [threshold, actual])
	return false


func assert_not_null(val: Variant, label: String) -> bool:
	if val != null:
		pass_check(label)
		return true
	fail_check(label, "expected non-null value")
	return false


func assert_finite_vec3(v: Vector3, label: String) -> bool:
	if is_finite(v.x) and is_finite(v.y) and is_finite(v.z):
		pass_check(label)
		return true
	fail_check(label, "non-finite Vector3: %s" % str(v))
	return false


func assert_has_key(dict: Dictionary, key: Variant, label: String) -> bool:
	if dict.has(key):
		pass_check(label)
		return true
	fail_check(label, "dictionary missing key '%s'" % str(key))
	return false


func summary(tag: String = "TOTAL") -> int:
	print("[SUMMARY] %s passed=%d failed=%d skipped=%d" % [tag, passed, failed, skipped])
	if not _failures.is_empty():
		print("[SUMMARY] Failure list (%d):" % _failures.size())
		for line: String in _failures:
			print("  - %s" % line)
	return failed
