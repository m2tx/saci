## Headless test runner.
## Usage: godot --headless --path . --script res://tests/run_tests.gd
## 1. Loads every .gd under res://src, res://tests and res://tools to catch parse errors.
## 2. Runs every `test_*` method of every res://tests/test_*.gd file.
## Tests may be coroutines (use `await`); the runner awaits each one.
## Exits with code 1 if anything fails.
extends SceneTree

const SCRIPT_ROOTS: Array[String] = ["res://src", "res://tests", "res://tools"]
const TESTS_DIR: String = "res://tests"


func _initialize() -> void:
	var failed: int = 0
	var passed: int = 0
	# Random showers would change NPC sight and noise masking mid-test: tests that need
	# rain force it (WeatherManager.start_rain).
	var weather: Node = root.get_node_or_null(^"WeatherManager")
	if weather != null:
		weather.set(&"random_weather", false)
		weather.call(&"reset")

	for root: String in SCRIPT_ROOTS:
		for path: String in _find_files(root, ".gd"):
			if not _compiles(path):
				printerr("PARSE FAIL: %s" % path)
				failed += 1

	for path: String in _find_files(TESTS_DIR, ".gd"):
		if not path.get_file().begins_with("test_") or path.get_file() == "test_case.gd":
			continue
		if not _compiles(path):
			continue
		var script: GDScript = load(path) as GDScript
		for method: Dictionary in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			var test_case: Object = script.new()
			await test_case.call(method_name)
			var failures: PackedStringArray = test_case.get("failures")
			if failures.is_empty():
				passed += 1
				print("PASS %s::%s" % [path.get_file(), method_name])
			else:
				failed += 1
				for failure: String in failures:
					printerr("FAIL %s::%s: %s" % [path.get_file(), method_name, failure])

	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


## `load()` still returns a GDScript when compilation fails, so also check it can be instanced.
func _compiles(path: String) -> bool:
	var script: GDScript = load(path) as GDScript
	return script != null and script.can_instantiate()


func _find_files(dir_path: String, extension: String) -> PackedStringArray:
	var result: PackedStringArray = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return result
	for file_name: String in dir.get_files():
		if file_name.ends_with(extension):
			result.append(dir_path.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		result.append_array(_find_files(dir_path.path_join(sub_dir), extension))
	return result
