extends SceneTree
## Headless entry point for the Wars of Zurna cyclical balance loop (full AI matches).
##
## Usage:
##   godot --headless --path . --script res://tools/run_balance_loop.gd
##   godot --headless --path . --script res://tools/run_balance_loop.gd -- --quick
##   godot --headless --path . --script res://tools/run_balance_loop.gd -- \
##       --out=res://docs/balance_loop_latest.json --md=res://docs/balance_loop_latest.md
##
## Options (after `--`):
##   --quick                 run only the fast two-duel batch
##   --scenario=<n1,n2>      run only named scenarios (from the default batch)
##   --max-seconds=<sec>     override per-scenario simulation cap (default 1080)
##   --wall-cap=<sec>        override per-scenario wall-clock guard (0 disables;
##                           default: full batch unbounded, --quick 120 s)
##   --dt=<sec>              override fixed tick delta (default 0.1)
##   --out=<path>            write the raw JSON report
##   --md=<path>             write the Markdown report
##   --write-report          regenerate docs/BALANCE_REPORT.md from unit data
##   --json                  print the raw JSON instead of Markdown
##
## Prints a summary and exits 0 when every scenario ran without errors.

const MatchSimulatorScript: GDScript = preload("res://tools/balance_match_simulator.gd")
const UnitSimulatorScript: GDScript = preload("res://tools/balance_simulator.gd")
const DEFAULT_JSON_OUT: String = "res://docs/balance_loop_latest.json"
const DEFAULT_MD_OUT: String = "res://docs/balance_loop_latest.md"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var quick: bool = args.has("--quick")
	var want_json_stdout: bool = args.has("--json")
	var write_unit_report: bool = args.has("--write-report")
	var out_path: String = ""
	var md_path: String = ""
	var scenario_filter: String = ""
	var max_seconds: float = -1.0
	var wall_cap: float = -1.0
	var dt_override: float = -1.0
	for argument: String in args:
		if argument.begins_with("--out="):
			out_path = argument.trim_prefix("--out=")
		elif argument.begins_with("--md="):
			md_path = argument.trim_prefix("--md=")
		elif argument.begins_with("--scenario="):
			scenario_filter = argument.trim_prefix("--scenario=")
		elif argument.begins_with("--max-seconds="):
			max_seconds = float(argument.trim_prefix("--max-seconds="))
		elif argument.begins_with("--wall-cap="):
			wall_cap = float(argument.trim_prefix("--wall-cap="))
		elif argument.begins_with("--dt="):
			dt_override = float(argument.trim_prefix("--dt="))
	var simulator: RefCounted = MatchSimulatorScript.new()
	var all_scenarios: Array = simulator.call("quick_scenarios") if quick else simulator.call("default_scenarios")
	var scenarios: Array[Dictionary] = []
	var wanted: PackedStringArray = scenario_filter.split(",", false)
	for raw_scenario: Variant in all_scenarios:
		var scenario: Dictionary = (raw_scenario as Dictionary).duplicate(true)
		var scenario_name: String = String(scenario.get("name", ""))
		if not wanted.is_empty() and not wanted.has(scenario_name):
			continue
		if max_seconds > 0.0:
			scenario["max_seconds"] = max_seconds
		if wall_cap >= 0.0:
			scenario["wall_cap_seconds"] = wall_cap
		if dt_override > 0.0:
			scenario["dt"] = dt_override
		scenarios.append(scenario)
	if scenarios.is_empty():
		print("No scenarios selected (filter: %s)." % scenario_filter)
		quit(1)
		return
	# Required so world/map 3D nodes can join the tree in headless mode.
	var base_size: Vector2i = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1600)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 900))
	)
	if root.size != base_size:
		root.size = base_size
		await process_frame
	var report: Dictionary = await simulator.call("run_batch", self, scenarios)
	var markdown: String = String(simulator.call("build_markdown", report))
	if want_json_stdout:
		print(JSON.stringify(report, "  ", false))
	else:
		print(markdown)
	var targets: Dictionary = simulator.call("evaluate_targets", report) as Dictionary
	_print_target_summary(targets)
	_print_unit_efficiency_summary(write_unit_report)
	var errors: int = 0
	for raw_result: Variant in report.get("scenarios", []) as Array:
		if (raw_result as Dictionary).has("error"):
			errors += 1
	if not out_path.is_empty():
		_write_text(out_path, JSON.stringify(report, "  ", false) + "\n")
	if not md_path.is_empty():
		_write_text(md_path, markdown)
	if not out_path.is_empty():
		print("JSON written: %s" % out_path)
	if not md_path.is_empty():
		print("Markdown written: %s" % md_path)
	quit(0 if errors == 0 else 1)


func _print_target_summary(targets: Dictionary) -> void:
	var checks: Dictionary = targets.get("checks", {}) as Dictionary
	var parts: PackedStringArray = PackedStringArray()
	var passed: int = 0
	for entry: Array in [["Feudal", "feudal"], ["Castle", "castle"], ["Imperial", "imperial"]]:
		var check: Dictionary = checks.get(String(entry[1]), {}) as Dictionary
		var median: float = float(check.get("median_seconds", -1.0))
		var measured: String = "—" if median < 0.0 else MatchSimulatorScript.format_time(median)
		if bool(check.get("ok", false)):
			passed += 1
		parts.append("%s %s (%s–%s) %s" % [
			String(entry[0]), measured,
			MatchSimulatorScript.format_time(float(check.get("min_seconds", 0.0))),
			MatchSimulatorScript.format_time(float(check.get("max_seconds", 0.0))),
			"PASS" if bool(check.get("ok", false)) else "FAIL",
		])
	var match_check: Dictionary = checks.get("match_end", {}) as Dictionary
	if bool(match_check.get("ok", false)):
		passed += 1
	parts.append("Match end %s (%s–%s, %d/%d finished) %s" % [
		MatchSimulatorScript.format_time(float(match_check.get("median_seconds", 0.0))),
		MatchSimulatorScript.format_time(float(match_check.get("min_seconds", 0.0))),
		MatchSimulatorScript.format_time(float(match_check.get("max_seconds", 0.0))),
		int(match_check.get("finished", 0)), int(match_check.get("scenarios", 0)),
		"PASS" if bool(match_check.get("ok", false)) else "FAIL",
	])
	var snowball: Dictionary = targets.get("snowball", {}) as Dictionary
	if bool(snowball.get("ok", false)):
		passed += 1
	parts.append("Snowball first Feudal %s (min %s) %s" % [
		MatchSimulatorScript.format_time(float(snowball.get("first_feudal_seconds", -1.0))),
		MatchSimulatorScript.format_time(float(snowball.get("min_seconds", 0.0))),
		"PASS" if bool(snowball.get("ok", false)) else "FAIL",
	])
	print("Target check: %s" % " | ".join(parts))
	print("Targets passed: %d/5 | Overall: %s" % [passed, "PASS" if bool(targets.get("all_ok", false)) else "FAIL"])


func _print_unit_efficiency_summary(write_report: bool) -> void:
	var unit_simulator: RefCounted = UnitSimulatorScript.new()
	var unit_report: Dictionary = unit_simulator.call("simulate_from_data") as Dictionary
	if write_report:
		var run_report: Dictionary = unit_simulator.call("run") as Dictionary
		print("BALANCE_REPORT.md regenerated: %s" % str(bool(run_report.get("written", false))))
	var medians: Dictionary = unit_report.get("medians", {}) as Dictionary
	var outliers: Dictionary = unit_report.get("outliers", {}) as Dictionary
	var tiers: Dictionary = unit_report.get("tiers", {}) as Dictionary
	print("Unit efficiency: %d units, composite median %.4f, tiers S=%d A=%d B=%d C=%d D=%d" % [
		int(unit_report.get("count", 0)), float(medians.get("composite", 0.0)),
		int(tiers.get("S", 0)), int(tiers.get("A", 0)), int(tiers.get("B", 0)),
		int(tiers.get("C", 0)), int(tiers.get("D", 0)),
	])
	print("Outliers above +40%%: %s" % ", ".join(PackedStringArray(outliers.get("above", []) as Array)))
	print("Outliers below -40%%: %s" % ", ".join(PackedStringArray(outliers.get("below", []) as Array)))
	var ages_summary: PackedStringArray = PackedStringArray()
	for age_id: StringName in [&"age.feudal", &"age.castle", &"age.imperial"]:
		var age_definition: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
		if age_definition == null:
			continue
		var cost: Dictionary = age_definition.get_advance_cost()
		ages_summary.append("%s=%dw/%ds/%dg %.0fs (weighted %.0f)" % [
			String(age_id).replace("age.", ""), int(cost.get("wood", 0)), int(cost.get("stone", 0)),
			int(cost.get("gold", 0)), age_definition.advance_time_seconds,
			MatchSimulatorScript.weighted_cost(cost),
		])
	print("Age costs: %s" % " | ".join(ages_summary))


func _write_text(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		print("WARN: could not write %s" % path)
		return
	file.store_string(text)
	file.close()
