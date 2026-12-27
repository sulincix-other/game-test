extends "res://tests/framework/test_case.gd"
## QA gate over the real res://data tree: every .tres must load, validate,
## resolve references and be registered where a registry covers its folder.
## Errors are asserted to zero so broken content fails the suite; findings from
## the validator are printed in full on failure. Warnings (e.g. new expansion
## folders without a dedicated registry yet) are tolerated by design.

const ValidatorScript: GDScript = preload("res://tools/content_validator.gd")
const SimulatorScript: GDScript = preload("res://tools/balance_simulator.gd")


func test_real_data_scan_has_zero_errors() -> void:
	var validator: RefCounted = ValidatorScript.new()
	var report: Dictionary = validator.call("validate_all", "res://data")
	var errors: Array = report["errors"]
	assert_true(bool(report["ok"]), "content validator errors (%d):\n%s" % [errors.size(), "\n".join(PackedStringArray(errors))])
	assert_eq(errors.size(), 0, "content validator errors:\n%s" % "\n".join(PackedStringArray(errors)))


func test_real_data_covers_all_core_content_kinds() -> void:
	var validator: RefCounted = ValidatorScript.new()
	var report: Dictionary = validator.call("validate_all", "res://data")
	var counts: Dictionary = report["counts"]
	assert_greater(float(counts.get("files", 0)), 85.0, "authored .tres files discovered")
	assert_eq(int(counts.get("loaded", -1)), int(counts.get("files", -2)), "every data file loaded: %s" % "\n".join(PackedStringArray(report["errors"])))
	assert_greater(float(counts.get("registries", 0)), 4.0, "registry maps discovered")
	assert_greater(float(counts.get("registry_entries", 0)), 80.0, "registry entries checked")
	var by_kind: Dictionary = report["by_kind"]
	assert_greater(float(by_kind.get("unit", 0)), 34.0, "unit definitions")
	assert_greater(float(by_kind.get("building", 0)), 20.0, "building definitions")
	assert_greater(float(by_kind.get("technology", 0)), 14.0, "technology definitions")
	assert_eq(int(by_kind.get("age", 0)), 4, "age definitions")
	assert_greater(float(by_kind.get("worker_specialization", 0)), 2.0, "worker specializations")
	assert_greater(float(by_kind.get("hero", 0)), 2.0, "hero definitions")
	assert_true(by_kind.has("map"), "map definition")
	var covered_folders: Array[String] = []
	for raw_finding: Variant in report["findings"]:
		var finding: Dictionary = raw_finding
		if String(finding.get("code", "")) == "registry_coverage":
			covered_folders.append(String(finding.get("message", "")))
	for expected_folder: String in ["res://data/units", "res://data/buildings", "res://data/ages", "res://data/technologies", "res://data/worker_specializations"]:
		var found: bool = false
		for message: String in covered_folders:
			if message.contains(expected_folder):
				found = true
				break
		assert_true(found, "%s is covered by a registry" % expected_folder)


func test_real_data_age_unlock_coverage_clean() -> void:
	var validator: RefCounted = ValidatorScript.new()
	var report: Dictionary = validator.call("validate_all", "res://data")
	var unlock_findings: Array[String] = []
	for raw_finding: Variant in report["findings"]:
		var finding: Dictionary = raw_finding
		var code: String = String(finding.get("code", ""))
		if code in ["age_unlock_missing", "age_unlock_unknown", "age_unlock_duplicate", "tech_cycle", "duplicate_id", "unknown_prerequisite"]:
			unlock_findings.append(String(finding.get("text", "")))
	assert_eq(unlock_findings.size(), 0, "graph/unlock defects:\n%s" % "\n".join(PackedStringArray(unlock_findings)))


func test_real_data_balance_simulation_is_sane() -> void:
	var simulator: RefCounted = SimulatorScript.new()
	var report: Dictionary = simulator.call("simulate_from_data", "res://data/units")
	assert_eq((report["skipped"] as Array).size(), 0, "invalid unit files: %s" % str(report["skipped"]))
	assert_greater(float(report["count"]), 34.0, "units simulated")
	assert_greater(float(report["combat_count"]), 30.0, "combat units in median pool")
	assert_greater(float(report["medians"]["dps_per_cost"]), 0.0)
	assert_greater(float(report["medians"]["ehp_per_cost"]), 0.0)
	assert_greater(float(report["medians"]["composite"]), 0.0)
	var units: Array = report["units"]
	for raw_row: Variant in units:
		var row: Dictionary = raw_row
		var unit_id: String = String(row["id"])
		assert_greater(float(row["effective_cost"]), 0.0, "%s effective cost must be positive" % unit_id)
		assert_true(is_finite(float(row["dps_per_cost"])) and is_finite(float(row["ehp_per_cost"])), "%s ratios finite" % unit_id)
		assert_true(["S", "A", "B", "C", "D", "-"].has(String(row["tier"])), "%s tier mark" % unit_id)
	var tiers: Dictionary = report["tiers"]
	var tier_total: int = int(tiers["S"]) + int(tiers["A"]) + int(tiers["B"]) + int(tiers["C"]) + int(tiers["D"])
	var non_combat: int = int(report["count"]) - int(report["combat_count"])
	assert_eq(tier_total + non_combat, int(report["count"]), "every unit is either tiered or non-combat")
	var markdown: String = simulator.call("build_markdown", report)
	assert_greater(float(markdown.length()), 1000.0, "markdown report body generated")
