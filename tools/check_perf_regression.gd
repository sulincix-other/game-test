extends SceneTree
## CI-friendly perf regression gate over docs/performance/bench_latest.json.
##
## Usage:
##   godot --headless --path <project> --script res://tools/check_perf_regression.gd
## Env:
##   PERF_JSON=<path>   benchmark JSON path (default res://docs/performance/bench_latest.json)
##
## Exits 0 when all low-noise gates pass, 1 on a gate failure, 2 on a missing or
## malformed artifact. Known open world-bound budgets are printed as warnings.

const BenchLib: GDScript = preload("res://tools/bench_lib.gd")
const DEFAULT_JSON_PATH: String = "res://docs/performance/bench_latest.json"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var json_path: String = OS.get_environment("PERF_JSON").strip_edges()
	if json_path.is_empty():
		json_path = DEFAULT_JSON_PATH
	var global_path: String = ProjectSettings.globalize_path(json_path)
	var text: String = FileAccess.get_file_as_string(global_path)
	if text.is_empty():
		print("PERF_GATE_ERROR missing_or_empty=%s" % json_path)
		quit(2)
		return
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		print("PERF_GATE_ERROR malformed_json=%s" % json_path)
		quit(2)
		return
	var result: Dictionary = BenchLib.evaluate_regression(parsed as Dictionary)
	for gate: Dictionary in result["gates"] as Array:
		print("PERF_GATE %s %s (%s)" % [
			String(gate.get("name", "")),
			"PASS" if bool(gate.get("passed", false)) else "FAIL",
			String(gate.get("detail", "")),
		])
	for warning: String in result["warnings"] as Array:
		print("PERF_WARN %s" % warning)
	print("PERF_GATE_RESULT passed=%s" % str(bool(result["passed"])))
	quit(0 if bool(result["passed"]) else 1)
