extends "res://tests/framework/test_case.gd"
## Fixture + real-data tests for tools/balance_simulator.gd (BalanceSimulator).

const SimulatorScript: GDScript = preload("res://tools/balance_simulator.gd")
const ARMOR_TYPES: Array[String] = ["light", "medium", "heavy", "fortified", "ethereal"]
const DAMAGE_TYPES: Array[String] = ["pierce", "slash", "blunt", "siege", "magic", "fire"]


func _simulator() -> RefCounted:
	return SimulatorScript.new()


func _unit(id: String, overrides: Dictionary = {}) -> Dictionary:
	var unit: Dictionary = {
		"unit_id": id, "role": "infantry", "damage_type": "slash", "armor_type": "light",
		"max_health": 100.0, "attack_damage": 10.0, "attack_interval": 1.0,
		"attack_range": 1.5, "move_speed": 4.0, "train_time_seconds": 10.0,
		"population_cost": 1, "wood_cost": 50, "stone_cost": 0, "gold_cost": 0,
		"food_cost": 0, "iron_cost": 0, "mana_cost": 0,
	}
	for key: Variant in overrides.keys():
		unit[key] = overrides[key]
	return unit


func _row(report: Dictionary, id: String) -> Dictionary:
	for raw_row: Variant in report["units"]:
		var row: Dictionary = raw_row
		if String(row["id"]) == id:
			return row
	return {}


func test_weighted_cost_and_train_time() -> void:
	var simulator: RefCounted = _simulator()
	var report: Dictionary = simulator.call("simulate", [
		_unit("unit.weighted", {"wood_cost": 1, "stone_cost": 4, "food_cost": 8, "gold_cost": 10, "iron_cost": 4, "mana_cost": 2, "train_time_seconds": 0.0}),
		_unit("unit.timed"),
	])
	var weighted: Dictionary = _row(report, "unit.weighted")
	assert_almost_eq(float(weighted["resource_cost"]), 52.0, 0.001, "1 + 5 + 10 + 20 + 10 + 6")
	assert_almost_eq(float(weighted["effective_cost"]), 52.0, 0.001, "zero train time adds nothing")
	var timed: Dictionary = _row(report, "unit.timed")
	assert_almost_eq(float(timed["resource_cost"]), 50.0, 0.001)
	assert_almost_eq(float(timed["time_cost"]), 10.0, 0.001, "10 s x 1.0 weight")
	assert_almost_eq(float(timed["effective_cost"]), 60.0, 0.001)
	assert_eq(_row(report, "unit.weighted").is_empty(), false)


func test_dps_ehp_and_ratios_follow_matrix_or_neutral() -> void:
	var simulator: RefCounted = _simulator()
	var report: Dictionary = simulator.call("simulate", [
		_unit("unit.plain"),
		_unit("unit.fire_heavy", {"damage_type": "fire", "armor_type": "heavy", "attack_damage": 30.0, "attack_interval": 1.5, "max_health": 220.0, "train_time_seconds": 0.0, "gold_cost": 25}),
	])
	for raw_row: Variant in report["units"]:
		var row: Dictionary = raw_row
		var expected_dps_raw: float = float(row["attack_damage"]) / float(row["attack_interval"])
		assert_almost_eq(float(row["dps_raw"]), expected_dps_raw, 0.0001)
		var expected_dps_ref: float = 0.0
		for armor: String in ARMOR_TYPES:
			expected_dps_ref += expected_dps_raw * float(simulator.call("get_multiplier", String(row["damage_type"]), armor))
		expected_dps_ref /= float(ARMOR_TYPES.size())
		assert_almost_eq(float(row["dps_reference"]), expected_dps_ref, 0.0001, "DPS averaged over reference armors")
		var expected_ehp_ref: float = 0.0
		for incoming: String in DAMAGE_TYPES:
			expected_ehp_ref += float(row["max_health"]) / float(simulator.call("get_multiplier", incoming, String(row["armor_type"])))
		expected_ehp_ref /= float(DAMAGE_TYPES.size())
		assert_almost_eq(float(row["ehp_reference"]), expected_ehp_ref, 0.0001, "EHP averaged over reference damage types")
		var cost: float = float(row["effective_cost"])
		assert_almost_eq(float(row["dps_per_cost"]), expected_dps_ref / cost, 0.00001)
		assert_almost_eq(float(row["ehp_per_cost"]), expected_ehp_ref / cost, 0.00001)
		assert_almost_eq(float(row["composite"]), sqrt((expected_dps_ref / cost) * (expected_ehp_ref / cost)), 0.00001)
		assert_almost_eq(float(row["ehp_raw"]), float(row["max_health"]), 0.0001)
		assert_greater(float(row["dps_per_cost"]), 0.0)
		assert_greater(float(row["ehp_per_cost"]), 0.0)


func test_medians_outliers_and_tiers() -> void:
	var simulator: RefCounted = _simulator()
	var definitions: Array = [
		_unit("unit.base_a"), _unit("unit.base_b"), _unit("unit.base_c"),
		_unit("unit.strong", {"attack_damage": 25.0, "max_health": 250.0}),
		_unit("unit.weak", {"attack_damage": 2.0, "max_health": 25.0}),
		_unit("unit.worker_fixture", {"role": "worker", "attack_damage": 0.0, "max_health": 40.0, "wood_cost": 40.0, "train_time_seconds": 8.0}),
	]
	var report: Dictionary = simulator.call("simulate", definitions)
	assert_eq(int(report["count"]), 6)
	assert_eq(int(report["combat_count"]), 5, "worker excluded from combat median pool")
	var base: Dictionary = _row(report, "unit.base_a")
	var strong: Dictionary = _row(report, "unit.strong")
	var weak: Dictionary = _row(report, "unit.weak")
	var worker: Dictionary = _row(report, "unit.worker_fixture")
	assert_almost_eq(float(base["composite_index"]), 1.0, 0.0001, "median unit sits at index 1.0")
	assert_eq(String(base["tier"]), "B", "median band is B")
	assert_almost_eq(float(strong["composite_index"]), 2.5, 0.001, "2.5x DPS and 2.5x EHP -> 2.5x composite")
	assert_almost_eq(float(weak["composite_index"]), sqrt(0.2 * 0.25), 0.001, "0.2x DPS and 0.25x EHP -> geometric mean")
	assert_eq(String(strong["tier"]), "S")
	assert_eq(String(weak["tier"]), "D")
	assert_eq(strong["flags"], ["dps_high", "ehp_high", "overall_high"] as Array[String])
	assert_eq(weak["flags"], ["dps_low", "ehp_low", "overall_low"] as Array[String])
	assert_eq((worker["flags"] as Array).size(), 0, "non-combat roles carry no outlier flags")
	assert_eq(String(worker["tier"]), "-")
	var outliers: Dictionary = report["outliers"]
	assert_eq(outliers["above"], ["unit.strong"] as Array)
	assert_eq(outliers["below"], ["unit.weak"] as Array)
	assert_eq(outliers["dps_above"], ["unit.strong"] as Array)
	assert_eq(outliers["ehp_below"], ["unit.weak"] as Array)
	var tiers: Dictionary = report["tiers"]
	assert_eq(int(tiers["S"]), 1)
	assert_eq(int(tiers["B"]), 3)
	assert_eq(int(tiers["D"]), 1)
	assert_eq(int(tiers["A"]) + int(tiers["C"]), 0)
	assert_almost_eq(float(report["medians"]["composite"]), float(base["composite"]), 0.00001, "median equals baseline with 3 identical baselines")
	assert_true(report["role_medians"].has("infantry"))
	assert_true(report["role_medians"].has("worker"))
	assert_eq(int(report["role_medians"]["infantry"]["count"]), 5)


func test_non_combat_transport_and_zero_damage_entries_excluded() -> void:
	var simulator: RefCounted = _simulator()
	var report: Dictionary = simulator.call("simulate", [
		_unit("unit.base_a"), _unit("unit.base_b"), _unit("unit.base_c"),
		_unit("unit.transport_fixture", {
			"role": "naval", "tags": ["naval", "ship", "transport"],
			"attack_damage": 0.0, "max_health": 240.0, "wood_cost": 55.0, "gold_cost": 20.0,
		}),
	])
	assert_eq(int(report["count"]), 4)
	assert_eq(int(report["combat_count"]), 3, "unarmed transport stays out of combat pool")
	var transport: Dictionary = _row(report, "unit.transport_fixture")
	assert_eq(String(transport["tier"]), "-")
	assert_eq((transport["flags"] as Array).size(), 0)
	assert_false((report["outliers"]["below"] as Array).has("unit.transport_fixture"))
	var markdown: String = simulator.call("build_markdown", report)
	assert_true(markdown.contains("non-combat excluded entries: 1"), "summary counts excluded non-combat entry")


func test_matrix_status_is_reported() -> void:
	var report: Dictionary = _simulator().call("simulate", [_unit("unit.only")])
	var matrix: Dictionary = report["matrix"]
	assert_true(matrix.has("available"))
	assert_true(matrix.has("path"))
	assert_true(matrix.has("mode"))
	if bool(matrix["available"]):
		assert_eq(String(matrix["mode"]), "DamageMatrix.get_multiplier")
	else:
		assert_eq(String(matrix["mode"]), "neutral (1.0) multipliers")


func test_real_data_simulation_report_and_markdown() -> void:
	var simulator: RefCounted = _simulator()
	var output_path: String = "user://agent7_balance_report_test.md"
	var report: Dictionary = simulator.call("run", "res://data/units", output_path)
	assert_true(bool(report["written"]), "report file written")
	assert_eq(int(report["count"]), 69, "current authored roster (69 units incl. transport)")
	assert_eq(int(report["combat_count"]), 66, "66-unit combat pool (workers, fishing boat + unarmed transport excluded)")
	assert_eq((report["skipped"] as Array).size(), 0, "skipped units: %s" % str(report["skipped"]))
	assert_greater(float(report["medians"]["dps_per_cost"]), 0.0)
	assert_greater(float(report["medians"]["ehp_per_cost"]), 0.0)
	assert_greater(float(report["medians"]["composite"]), 0.0)
	var seen_ids: Dictionary = {}
	for raw_row: Variant in report["units"]:
		var row: Dictionary = raw_row
		seen_ids[String(row["id"])] = true
		assert_greater(float(row["effective_cost"]), 0.0, "%s effective cost" % String(row["id"]))
		assert_true(["S", "A", "B", "C", "D", "-"].has(String(row["tier"])), "valid tier mark for %s" % String(row["id"]))
		assert_true(row.has("dps_per_cost") and row.has("ehp_per_cost") and row.has("composite_index"))
	assert_true(seen_ids.has("unit.swordsman"), "known unit present in report")
	var markdown: String = simulator.call("build_markdown", report)
	assert_true(markdown.contains("# Wars of Zurna — Balance Report"), "markdown title")
	assert_true(markdown.contains("unit.swordsman"), "unit table lists units")
	assert_true(markdown.contains("## Method") and markdown.contains("## Outliers") and markdown.contains("## Per-role medians"))
	var file: FileAccess = FileAccess.open(output_path, FileAccess.READ)
	assert_not_null(file, "written report readable")
	if file != null:
		var written: String = file.get_as_text()
		file.close()
		assert_eq(written, markdown, "file content matches build_markdown output")
	DirAccess.remove_absolute(output_path)
