extends SceneTree
## Headless test runner: godot --headless -s res://tests/run_tests.gd

const TEST_DIR := "res://tests/sim/"


func _init() -> void:
	var total: int = 0
	var failed: int = 0
	var files: Array[String] = []
	for f: String in DirAccess.get_files_at(TEST_DIR):
		if f.begins_with("test_") and f.ends_with(".gd"):
			files.append(f)
	files.sort()

	for f: String in files:
		var label: String = "tests/sim/" + f
		var script: Script = ResourceLoader.load(TEST_DIR + f, "", ResourceLoader.CACHE_MODE_IGNORE) as Script
		if script == null or not script.can_instantiate():
			total += 1
			failed += 1
			print("FAIL %s (failed to load/parse)" % label)
			continue
		var inst: TestCase = script.new() as TestCase
		if inst == null:
			total += 1
			failed += 1
			print("FAIL %s (does not extend TestCase)" % label)
			continue
		var methods: Array[String] = []
		for m: Dictionary in inst.get_method_list():
			var mname: String = m["name"]
			if mname.begins_with("test_"):
				methods.append(mname)
		methods.sort()
		for mname: String in methods:
			total += 1
			inst.assertions = 0
			inst.call(mname)
			if inst.assertions == 0 and inst.failures.is_empty():
				inst.failures.append("no assertions ran - likely a runtime error")
			if inst.failures.is_empty():
				print("PASS %s::%s" % [label, mname])
			else:
				failed += 1
				print("FAIL %s::%s" % [label, mname])
				for msg: String in inst.failures:
					print("     " + msg)
				inst.failures.clear()

	print("%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 else 0)
