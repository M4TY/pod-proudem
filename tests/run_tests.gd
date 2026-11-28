extends SceneTree
## Headless test runner: godot --headless -s res://tests/run_tests.gd

const TEST_ROOT := "res://tests/"


func _init() -> void:
	var total: int = 0
	var failed: int = 0
	var files: Array[String] = []
	_collect(TEST_ROOT, files)
	files.sort()

	for path: String in files:
		var label: String = path.trim_prefix("res://")
		var script: Script = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Script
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


## Recursively gathers test_*.gd files under dir (full res:// paths).
func _collect(dir: String, out: Array[String]) -> void:
	for f: String in DirAccess.get_files_at(dir):
		if f.begins_with("test_") and f.ends_with(".gd"):
			out.append(dir + f)
	for d: String in DirAccess.get_directories_at(dir):
		_collect(dir + d + "/", out)
