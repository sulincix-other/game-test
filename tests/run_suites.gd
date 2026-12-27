extends SceneTree
## Runs only the test suites named in the SUITES environment variable
## (comma-separated res:// paths). Exits non-zero when any test fails.
##
## Usage:
##   SUITES="res://tests/unit/test_game_settings.gd" \
##     godot --headless --path . --script res://tests/run_suites.gd

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1600)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 900))
	)
	await process_frame
	var paths: PackedStringArray = OS.get_environment("SUITES").split(",")
	var total: int = 0
	var failed: int = 0
	for raw: String in paths:
		var script_path: String = raw.strip_edges()
		if script_path.is_empty():
			continue
		print("-- " + script_path)
		var script: GDScript = load(script_path) as GDScript
		if script == null:
			print("  LOAD FAILED")
			total += 1
			failed += 1
			continue
		var instance: Object = script.new()
		var names: Array[String] = []
		for info: Dictionary in instance.get_method_list():
			var method_name: String = String(info.get("name", ""))
			if method_name.begins_with("test_") and not names.has(method_name):
				names.append(method_name)
		names.sort()
		for method_name: String in names:
			total += 1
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
	print("SUITES: %d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 else 0)
