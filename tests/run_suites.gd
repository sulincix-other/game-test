extends SceneTree
## Runs only the test suites named in the SUITES environment variable
## (comma-separated res:// paths). TEST_SUITES is accepted as an alias.
## TEST_FILTER optionally selects test methods by exact name or suffix
## (comma-separated); only the matching methods are executed and counted.
## Exits non-zero when any test fails, a suite cannot load, or TEST_FILTER
## matches no tests.
##
## Usage:
##   SUITES="res://tests/unit/test_game_settings.gd" \
##     godot --headless --path . --script res://tests/run_suites.gd
##   SUITES="res://tests/integration/test_skirmish_match.gd" \
##     TEST_FILTER="test_scene_wires_camera_world_hud_and_initial_state" \
##     godot --headless --path . --script res://tests/run_suites.gd

const TestSelection: GDScript = preload("res://tests/framework/test_selection.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1600)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 900))
	)
	await process_frame
	var suites_raw: String = String(TestSelection.call(
		"resolve_suites_env", OS.get_environment("SUITES"), OS.get_environment("TEST_SUITES")
	))
	var paths: PackedStringArray = TestSelection.call("parse_suite_paths", suites_raw) as PackedStringArray
	var filter_patterns: Array[String] = TestSelection.call(
		"parse_csv", OS.get_environment("TEST_FILTER")
	) as Array[String]
	var suite_count: int = 0
	var discovered_total: int = 0
	var selected_total: int = 0
	var total: int = 0
	var failed: int = 0
	for script_path: String in paths:
		print("-- " + script_path)
		var script: GDScript = load(script_path) as GDScript
		if script == null or not script.can_instantiate():
			print("  LOAD FAILED")
			total += 1
			failed += 1
			continue
		var instance: Object = script.new()
		suite_count += 1
		var names: Array[String] = []
		for info: Dictionary in instance.get_method_list():
			var method_name: String = String(info.get("name", ""))
			if method_name.begins_with("test_") and not names.has(method_name):
				names.append(method_name)
		names.sort()
		discovered_total += names.size()
		var selected_names: Array[String] = TestSelection.call(
			"filter_methods", names, filter_patterns
		) as Array[String]
		if selected_names.is_empty():
			if not filter_patterns.is_empty():
				print("  SKIP  no test_* methods match TEST_FILTER")
			continue
		for method_name: String in selected_names:
			total += 1
			selected_total += 1
			instance.call("reset_test_state")
			await instance.call("before_each")
			await instance.call(method_name)
			await instance.call("after_each")
			await instance.call("cleanup_root_nodes")
			var failures: Array = instance.call("get_failures")
			if failures.is_empty():
				print("  PASS  " + method_name)
			else:
				failed += 1
				print("  FAIL  " + method_name)
				for failure: String in failures:
					print("        - " + failure)
	print(String(TestSelection.call(
		"format_summary", filter_patterns, suite_count, selected_total, discovered_total, failed
	)))
	if not filter_patterns.is_empty() and selected_total == 0:
		print("RESULT: NO TESTS MATCHED TEST_FILTER")
		quit(1)
		return
	quit(1 if failed > 0 else 0)
