extends SceneTree
## Headless test entry point.
##
## Usage:
##   godot --headless --path . --script res://tests/run_tests.gd
##
## Discovers tests/unit/test_*.gd (and missing integration dir harmlessly),
## runs every `test_*` method (awaiting coroutines), prints per-test results,
## and exits non-zero when any test fails or cannot be loaded.

const UNIT_DIR: String = "res://tests/unit"
const INTEGRATION_DIR: String = "res://tests/integration"

var _suite_count: int = 0
var _test_count: int = 0
var _passed_count: int = 0
var _failed_count: int = 0
var _assertion_count: int = 0
var _load_failure_count: int = 0


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("== Wars of Zurna headless tests ==")
	# Headless windows default to a 64x64 pixel surface; give tests the configured
	# base viewport so HUD geometry, camera projection and simulated clicks share
	# the same 1600x900 coordinate space as a normal desktop window.
	var base_size := Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1600)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 900))
	)
	if root.size != base_size:
		root.size = base_size
		await process_frame
	var scripts: PackedStringArray = PackedStringArray()
	scripts.append_array(_collect_test_scripts(UNIT_DIR))
	scripts.append_array(_collect_test_scripts(INTEGRATION_DIR))
	if scripts.is_empty():
		push_error("No test scripts found.")
		quit(1)
		return

	for script_path: String in scripts:
		await _run_suite(script_path)

	print("")
	print("Suites: %d | Tests: %d | Passed: %d | Failed: %d | Assertions: %d" % [
		_suite_count, _test_count, _passed_count, _failed_count, _assertion_count
	])
	if _failed_count > 0 or _load_failure_count > 0:
		print("RESULT: FAILED")
		quit(1)
	else:
		print("RESULT: PASSED")
		quit(0)


func _collect_test_scripts(directory_path: String) -> PackedStringArray:
	var paths: PackedStringArray = PackedStringArray()
	var directory: DirAccess = DirAccess.open(directory_path)
	if directory == null:
		return paths
	var names: Array[String] = []
	for file_name: String in directory.get_files():
		if file_name.begins_with("test_") and file_name.ends_with(".gd"):
			names.append(file_name)
	names.sort()
	for file_name: String in names:
		paths.append(directory_path.path_join(file_name))
	return paths


func _run_suite(script_path: String) -> void:
	print("")
	print("-- %s" % script_path)
	var script: GDScript = load(script_path) as GDScript
	if script == null:
		_load_failure_count += 1
		print("  LOAD FAILED")
		return
	var instance: Object = script.new()
	if instance == null or not instance.has_method("reset_test_state"):
		_load_failure_count += 1
		print("  INVALID TEST CASE (must extend tests/framework/test_case.gd)")
		return
	_suite_count += 1

	var method_names: Array[String] = _discover_test_methods(instance)
	if method_names.is_empty():
		_load_failure_count += 1
		print("  NO test_* METHODS")
		return

	for method_name: String in method_names:
		_test_count += 1
		instance.call("reset_test_state")
		await instance.call("before_each")
		await instance.call(method_name)
		await instance.call("after_each")
		await instance.call("cleanup_root_nodes")
		var failures: Array[String] = instance.call("get_failures")
		_assertion_count += int(instance.call("get_assertion_count"))
		if failures.is_empty():
			_passed_count += 1
			print("  PASS  %s" % method_name)
		else:
			_failed_count += 1
			print("  FAIL  %s" % method_name)
			for failure: String in failures:
				print("        - %s" % failure)


func _discover_test_methods(instance: Object) -> Array[String]:
	var method_names: Array[String] = []
	for method_info: Dictionary in instance.get_method_list():
		var method_name: String = String(method_info.get("name", ""))
		if method_name.begins_with("test_") and not method_names.has(method_name):
			method_names.append(method_name)
	method_names.sort()
	return method_names
