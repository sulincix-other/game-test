class_name BalanceSimulator
extends RefCounted
## Deterministic unit cost-efficiency simulator (DPS / EHP / cost) and report writer.
##
## Per unit it computes:
## - weighted resource cost: wood 1, stone 1.25, food 1.25, gold 2, iron 2.5, mana 3
## - effective cost = weighted resource cost + train_time_seconds * TIME_WEIGHT_PER_SECOND
## - raw DPS = attack_damage / attack_interval
## - DPS per reference armor type via DamageMatrix.get_multiplier when the script
##   is loadable (scripts/domain/combat/damage_matrix.gd), else neutral 1.0
## - EHP per reference damage type = max_health / multiplier(damage_type, armor_type)
## - DPS/Cost (armor-averaged), EHP/Cost (damage-type averaged), composite value
##   = sqrt(DPS/Cost * EHP/Cost), median deviations, outlier flags beyond +/-40%
##   and S/A/B/C/D efficiency tier marks.
##
## The simulator is pure: [method simulate] accepts Resource instances or flat
## Dictionaries with unit fields; only [method run] touches res://data and docs/.

const RESOURCE_WEIGHTS: Dictionary = {
	"wood": 1.0,
	"stone": 1.25,
	"food": 1.25,
	"gold": 2.0,
	"iron": 2.5,
	"mana": 3.0,
}
const WEIGHTED_RESOURCE_KEYS: Array[String] = ["wood", "stone", "gold", "food", "iron", "mana"]
const FIELD_ALIASES: Dictionary = {"iron": "iron_cost", "mana": "mana_cost"}
const TIME_WEIGHT_PER_SECOND: float = 1.0
const OUTLIER_THRESHOLD: float = 0.4
const DAMAGE_MATRIX_PATH: String = "res://scripts/domain/combat/damage_matrix.gd"
const DEFAULT_UNITS_DIR: String = "res://data/units"
const DEFAULT_REPORT_PATH: String = "res://docs/BALANCE_REPORT.md"
const REFERENCE_DAMAGE_TYPES: Array[String] = ["pierce", "slash", "blunt", "siege", "magic", "fire"]
const REFERENCE_ARMOR_TYPES: Array[String] = ["light", "medium", "heavy", "fortified", "ethereal"]
const EXCLUDED_ROLES: Array[String] = ["worker"]
## Non-combat tagged entries (e.g. the unarmed Troop Transport) stay in the
## table for reference but are excluded from the combat median pool.
const EXCLUDED_TAGS: Array[String] = ["transport"]
## Composite index thresholds (relative to combat median) for S / A / B / C; below last is D.
const TIER_S: float = 1.35
const TIER_A: float = 1.12
const TIER_B: float = 0.88
const TIER_C: float = 0.65
const MIN_INTERVAL: float = 0.001
const MIN_MULTIPLIER: float = 0.05

var _matrix_script: Script = null
var _matrix_available: bool = false
var _matrix_checked: bool = false
var _matrix_error: String = ""


## Returns {"available": bool, "path": String, "mode": String, "error": String}.
func get_matrix_status() -> Dictionary:
	_ensure_matrix()
	return {
		"available": _matrix_available,
		"path": DAMAGE_MATRIX_PATH,
		"mode": "DamageMatrix.get_multiplier" if _matrix_available else "neutral (1.0) multipliers",
		"error": _matrix_error,
	}


## Damage multiplier from [param damage_type] against [param armor_type].
## Falls back to neutral 1.0 when DamageMatrix is unavailable or rejects the pair.
func get_multiplier(damage_type: String, armor_type: String) -> float:
	_ensure_matrix()
	if not _matrix_available or _matrix_script == null:
		return 1.0
	var result: Variant = _matrix_script.call("get_multiplier", StringName(damage_type), StringName(armor_type))
	if (result is float or result is int) and is_finite(float(result)) and float(result) > 0.0:
		return float(result)
	return 1.0


func _ensure_matrix() -> void:
	if _matrix_checked:
		return
	_matrix_checked = true
	if not FileAccess.file_exists(DAMAGE_MATRIX_PATH):
		_matrix_error = "script not found"
		return
	var script: Script = load(DAMAGE_MATRIX_PATH) as Script
	if script == null:
		_matrix_error = "script failed to load"
		return
	var has_multiplier: bool = false
	for method_info: Dictionary in script.get_script_method_list():
		if String(method_info.get("name", "")) == "get_multiplier":
			has_multiplier = true
			break
	if not has_multiplier:
		_matrix_error = "get_multiplier method missing"
		return
	var probe: Variant = script.call("get_multiplier", &"slash", &"light")
	if (probe is float or probe is int) and is_finite(float(probe)) and float(probe) > 0.0:
		_matrix_script = script
		_matrix_available = true
		_matrix_error = ""
	else:
		_matrix_error = "get_multiplier(slash, light) probe returned %s" % str(probe)


## Pure simulation over Resource instances or flat Dictionaries with unit fields.
func simulate(unit_definitions: Array) -> Dictionary:
	_ensure_matrix()
	var rows: Array[Dictionary] = []
	for index: int in range(unit_definitions.size()):
		var row: Dictionary = _evaluate_unit(unit_definitions[index], index)
		if not row.is_empty():
			rows.append(row)
	var combat_rows: Array[Dictionary] = []
	for row: Dictionary in rows:
		if not bool(row.get("non_combat", false)):
			combat_rows.append(row)
	if combat_rows.is_empty():
		combat_rows = rows
	var medians: Dictionary = _compute_medians(combat_rows)
	var role_medians: Dictionary = _compute_role_medians(rows)
	_apply_relative_metrics(rows, medians, role_medians)
	var sorted_rows: Array[Dictionary] = rows.duplicate()
	sorted_rows.sort_custom(_sort_rows_desc)
	var report: Dictionary = {
		"ok": true,
		"count": sorted_rows.size(),
		"combat_count": combat_rows.size(),
		"units": sorted_rows,
		"medians": medians,
		"role_medians": role_medians,
		"outliers": _collect_outliers(sorted_rows),
		"tiers": _count_tiers(sorted_rows),
		"weights": {"resource_weights": RESOURCE_WEIGHTS.duplicate(), "time_weight_per_second": TIME_WEIGHT_PER_SECOND},
		"outlier_threshold": OUTLIER_THRESHOLD,
		"matrix": get_matrix_status(),
		"skipped": [],
	}
	return report


## Loads every loadable, valid unit definition under [param units_dir].
## Returns {"units": Array[Resource], "skipped": Array[Dictionary]}.
func load_unit_definitions(units_dir: String = DEFAULT_UNITS_DIR) -> Dictionary:
	var units: Array = []
	var skipped: Array[Dictionary] = []
	var paths: Array[String] = _collect_tres_files(units_dir)
	for path: String in paths:
		if not ResourceLoader.exists(path):
			skipped.append({"path": path, "reason": "not importable"})
			continue
		var resource: Resource = load(path) as Resource
		if resource == null:
			skipped.append({"path": path, "reason": "load() returned null"})
			continue
		if resource.get("unit_id") == null or String(resource.get("unit_id")).strip_edges().is_empty():
			skipped.append({"path": path, "reason": "missing unit_id"})
			continue
		if resource.has_method("validate"):
			var errors: Variant = resource.call("validate")
			if (errors is PackedStringArray or errors is Array) and not (errors as Array).is_empty():
				skipped.append({"path": path, "reason": "validate(): %s" % "; ".join(PackedStringArray(errors))})
				continue
		units.append(resource)
	return {"units": units, "skipped": skipped}


## Loads res://data/units/*.tres, simulates and returns the report.
func simulate_from_data(units_dir: String = DEFAULT_UNITS_DIR) -> Dictionary:
	var loaded: Dictionary = load_unit_definitions(units_dir)
	var report: Dictionary = simulate(loaded["units"] as Array)
	report["skipped"] = loaded["skipped"]
	return report


## Simulates from data, writes the Markdown report and returns the report.
func run(units_dir: String = DEFAULT_UNITS_DIR, output_path: String = DEFAULT_REPORT_PATH) -> Dictionary:
	var report: Dictionary = simulate_from_data(units_dir)
	report["report_path"] = output_path
	report["written"] = write_report(report, output_path)
	return report


func _evaluate_unit(definition: Variant, index: int) -> Dictionary:
	if definition == null:
		return {}
	var id_text: String = String(_field(definition, "unit_id", _field(definition, "id", ""))).strip_edges()
	if id_text.is_empty():
		id_text = "unit#%d" % index
	var role: String = String(_field(definition, "role", "infantry"))
	var domain: String = String(_field(definition, "movement_domain", "land"))
	var max_health: float = maxf(float(_field(definition, "max_health", 1.0)), 0.0)
	var attack_damage: float = maxf(float(_field(definition, "attack_damage", 0.0)), 0.0)
	var attack_interval: float = maxf(float(_field(definition, "attack_interval", 1.0)), MIN_INTERVAL)
	var attack_range: float = float(_field(definition, "attack_range", 0.0))
	var move_speed: float = float(_field(definition, "move_speed", 0.0))
	var train_time: float = maxf(float(_field(definition, "train_time_seconds", 0.0)), 0.0)
	var population: int = int(_field(definition, "population_cost", 0))
	var damage_type: String = String(_field(definition, "damage_type", "slash"))
	var armor_type: String = String(_field(definition, "armor_type", "light"))
	var tags: Array[String] = _unit_tags(definition)
	var has_excluded_tag: bool = false
	for tag: String in tags:
		if EXCLUDED_TAGS.has(tag):
			has_excluded_tag = true
			break
	var non_combat: bool = EXCLUDED_ROLES.has(role) or has_excluded_tag or attack_damage <= 0.0
	var costs: Dictionary = {}
	var resource_cost: float = 0.0
	for resource_key: String in WEIGHTED_RESOURCE_KEYS:
		var field_name: String = String(FIELD_ALIASES.get(resource_key, "%s_cost" % resource_key))
		var amount: float = maxf(float(_field(definition, field_name, 0.0)), 0.0)
		costs[resource_key] = amount
		resource_cost += amount * float(RESOURCE_WEIGHTS[resource_key])
	var time_cost: float = train_time * TIME_WEIGHT_PER_SECOND
	var effective_cost: float = maxf(resource_cost + time_cost, 0.001)
	var dps_raw: float = attack_damage / attack_interval
	var dps_vs_armor: Dictionary = {}
	var dps_armor_total: float = 0.0
	for armor: String in REFERENCE_ARMOR_TYPES:
		var armor_dps: float = dps_raw * get_multiplier(damage_type, armor)
		dps_vs_armor[armor] = armor_dps
		dps_armor_total += armor_dps
	var dps_reference: float = dps_armor_total / float(REFERENCE_ARMOR_TYPES.size())
	var ehp_vs_damage: Dictionary = {}
	var ehp_total: float = 0.0
	for incoming: String in REFERENCE_DAMAGE_TYPES:
		var incoming_multiplier: float = maxf(get_multiplier(incoming, armor_type), MIN_MULTIPLIER)
		var ehp_value: float = max_health / incoming_multiplier
		ehp_vs_damage[incoming] = ehp_value
		ehp_total += ehp_value
	var ehp_reference: float = ehp_total / float(REFERENCE_DAMAGE_TYPES.size())
	var dps_per_cost: float = dps_reference / effective_cost
	var ehp_per_cost: float = ehp_reference / effective_cost
	var composite: float = sqrt(maxf(dps_per_cost * ehp_per_cost, 0.0))
	return {
		"id": id_text,
		"role": role,
		"domain": domain,
		"tags": tags,
		"non_combat": non_combat,
		"damage_type": damage_type,
		"armor_type": armor_type,
		"max_health": max_health,
		"attack_damage": attack_damage,
		"attack_interval": attack_interval,
		"attack_range": attack_range,
		"move_speed": move_speed,
		"train_time_seconds": train_time,
		"population_cost": population,
		"costs": costs,
		"resource_cost": resource_cost,
		"time_cost": time_cost,
		"effective_cost": effective_cost,
		"dps_raw": dps_raw,
		"dps_reference": dps_reference,
		"dps_vs_armor": dps_vs_armor,
		"ehp_raw": max_health,
		"ehp_reference": ehp_reference,
		"ehp_vs_damage": ehp_vs_damage,
		"dps_per_cost": dps_per_cost,
		"dps_raw_per_cost": dps_raw / effective_cost,
		"ehp_per_cost": ehp_per_cost,
		"composite": composite,
		"composite_index": 1.0,
		"dps_index": 1.0,
		"ehp_index": 1.0,
		"dps_deviation": 0.0,
		"ehp_deviation": 0.0,
		"composite_deviation": 0.0,
		"role_composite_index": 1.0,
		"role_dps_index": 1.0,
		"role_ehp_index": 1.0,
		"flags": [] as Array[String],
		"tier": "B",
	}


func _compute_medians(rows: Array[Dictionary]) -> Dictionary:
	var dps_values: Array[float] = []
	var ehp_values: Array[float] = []
	var composite_values: Array[float] = []
	var raw_dps_values: Array[float] = []
	var raw_ehp_values: Array[float] = []
	var cost_values: Array[float] = []
	for row: Dictionary in rows:
		dps_values.append(float(row["dps_per_cost"]))
		ehp_values.append(float(row["ehp_per_cost"]))
		composite_values.append(float(row["composite"]))
		raw_dps_values.append(float(row["dps_raw"]))
		raw_ehp_values.append(float(row["ehp_reference"]))
		cost_values.append(float(row["effective_cost"]))
	return {
		"dps_per_cost": _median(dps_values),
		"ehp_per_cost": _median(ehp_values),
		"composite": _median(composite_values),
		"dps_raw": _median(raw_dps_values),
		"ehp_reference": _median(raw_ehp_values),
		"effective_cost": _median(cost_values),
		"count": rows.size(),
	}


func _compute_role_medians(rows: Array[Dictionary]) -> Dictionary:
	var groups: Dictionary = {}
	for row: Dictionary in rows:
		var role: String = String(row["role"])
		if not groups.has(role):
			groups[role] = []
		(groups[role] as Array).append(row)
	var result: Dictionary = {}
	var roles: Array = groups.keys()
	roles.sort()
	for raw_role: Variant in roles:
		var role: String = String(raw_role)
		var group: Array[Dictionary] = []
		for raw_row: Variant in groups[role]:
			group.append(raw_row as Dictionary)
		var medians: Dictionary = _compute_medians(group)
		result[role] = {
			"count": group.size(),
			"dps_per_cost": float(medians["dps_per_cost"]),
			"ehp_per_cost": float(medians["ehp_per_cost"]),
			"composite": float(medians["composite"]),
		}
	return result


func _apply_relative_metrics(rows: Array[Dictionary], medians: Dictionary, role_medians: Dictionary) -> void:
	var median_dps: float = float(medians.get("dps_per_cost", 0.0))
	var median_ehp: float = float(medians.get("ehp_per_cost", 0.0))
	var median_composite: float = float(medians.get("composite", 0.0))
	for row: Dictionary in rows:
		var dps_index: float = _safe_ratio(float(row["dps_per_cost"]), median_dps)
		var ehp_index: float = _safe_ratio(float(row["ehp_per_cost"]), median_ehp)
		var composite_index: float = _safe_ratio(float(row["composite"]), median_composite)
		row["dps_index"] = dps_index
		row["ehp_index"] = ehp_index
		row["composite_index"] = composite_index
		row["dps_deviation"] = dps_index - 1.0
		row["ehp_deviation"] = ehp_index - 1.0
		row["composite_deviation"] = composite_index - 1.0
		var role_median: Dictionary = role_medians.get(String(row["role"]), {})
		row["role_dps_index"] = _safe_ratio(float(row["dps_per_cost"]), float(role_median.get("dps_per_cost", 0.0)))
		row["role_ehp_index"] = _safe_ratio(float(row["ehp_per_cost"]), float(role_median.get("ehp_per_cost", 0.0)))
		row["role_composite_index"] = _safe_ratio(float(row["composite"]), float(role_median.get("composite", 0.0)))
		var flags: Array[String] = []
		if bool(row.get("non_combat", false)):
			# Non-combat entries (workers, fishing boats, unarmed transports and
			# other zero-damage units) stay in the table but are excluded from
			# medians, tier marks and outlier flags.
			row["flags"] = flags
			row["tier"] = "-"
			continue
		if dps_index - 1.0 > OUTLIER_THRESHOLD:
			flags.append("dps_high")
		elif dps_index - 1.0 < -OUTLIER_THRESHOLD:
			flags.append("dps_low")
		if ehp_index - 1.0 > OUTLIER_THRESHOLD:
			flags.append("ehp_high")
		elif ehp_index - 1.0 < -OUTLIER_THRESHOLD:
			flags.append("ehp_low")
		if composite_index - 1.0 > OUTLIER_THRESHOLD:
			flags.append("overall_high")
		elif composite_index - 1.0 < -OUTLIER_THRESHOLD:
			flags.append("overall_low")
		row["flags"] = flags
		row["tier"] = _tier_for_index(composite_index)


func _collect_outliers(rows: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = {
		"above": [], "below": [],
		"dps_above": [], "dps_below": [],
		"ehp_above": [], "ehp_below": [],
	}
	for row: Dictionary in rows:
		var id_text: String = String(row["id"])
		var flags: Array = row["flags"]
		if flags.has("overall_high"):
			(result["above"] as Array).append(id_text)
		if flags.has("overall_low"):
			(result["below"] as Array).append(id_text)
		if flags.has("dps_high"):
			(result["dps_above"] as Array).append(id_text)
		if flags.has("dps_low"):
			(result["dps_below"] as Array).append(id_text)
		if flags.has("ehp_high"):
			(result["ehp_above"] as Array).append(id_text)
		if flags.has("ehp_low"):
			(result["ehp_below"] as Array).append(id_text)
	return result


func _count_tiers(rows: Array[Dictionary]) -> Dictionary:
	var counts: Dictionary = {"S": 0, "A": 0, "B": 0, "C": 0, "D": 0}
	for row: Dictionary in rows:
		var tier: String = String(row["tier"])
		counts[tier] = int(counts.get(tier, 0)) + 1
	return counts


func _tier_for_index(index: float) -> String:
	if index >= TIER_S:
		return "S"
	if index >= TIER_A:
		return "A"
	if index >= TIER_B:
		return "B"
	if index >= TIER_C:
		return "C"
	return "D"


func _safe_ratio(value: float, base: float) -> float:
	if base <= 0.0:
		return 1.0
	return value / base


func _median(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	var middle: int = sorted.size() / 2
	if sorted.size() % 2 == 1:
		return sorted[middle]
	return (sorted[middle - 1] + sorted[middle]) / 2.0


func _sort_rows_desc(a: Dictionary, b: Dictionary) -> bool:
	var index_a: float = float(a.get("composite_index", 0.0))
	var index_b: float = float(b.get("composite_index", 0.0))
	if not is_equal_approx(index_a, index_b):
		return index_a > index_b
	return String(a.get("id", "")) < String(b.get("id", ""))


func _unit_tags(definition: Variant) -> Array[String]:
	var tags: Array[String] = []
	var raw: Variant = _field(definition, "tags", [])
	if raw is PackedStringArray:
		for value: String in raw as PackedStringArray:
			if not value.is_empty():
				tags.append(value)
	elif raw is Array:
		for raw_value: Variant in raw as Array:
			var value: String = String(raw_value)
			if not value.is_empty():
				tags.append(value)
	return tags


func _field(definition: Variant, field_name: String, default_value: Variant) -> Variant:
	if definition is Dictionary:
		return (definition as Dictionary).get(field_name, default_value)
	if definition is Object:
		var value: Variant = (definition as Object).get(field_name)
		return default_value if value == null else value
	return default_value


func _collect_tres_files(directory_path: String) -> Array[String]:
	var found: Array[String] = []
	_collect_tres_recursive(directory_path, found)
	found.sort()
	return found


func _collect_tres_recursive(directory_path: String, found: Array[String]) -> void:
	var directory: DirAccess = DirAccess.open(directory_path)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry: String = directory.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = directory.get_next()
			continue
		var full_path: String = "%s/%s" % [directory_path, entry]
		if directory.current_is_dir():
			_collect_tres_recursive(full_path, found)
		elif entry.ends_with(".tres"):
			found.append(full_path)
		entry = directory.get_next()
	directory.list_dir_end()


## Writes the Markdown report to [param output_path]. Returns true on success.
func write_report(report: Dictionary, output_path: String = DEFAULT_REPORT_PATH) -> bool:
	var markdown: String = build_markdown(report)
	var file: FileAccess = FileAccess.open(output_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(markdown)
	file.close()
	return true


## Renders the report Dictionary as Markdown.
func build_markdown(report: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray()
	var matrix: Dictionary = report.get("matrix", {})
	var medians: Dictionary = report.get("medians", {})
	var outliers: Dictionary = report.get("outliers", {})
	var tiers: Dictionary = report.get("tiers", {})
	var skipped: Array = report.get("skipped", [])
	lines.append("# Wars of Zurna — Balance Report (Unit Cost-Efficiency)")
	lines.append("")
	lines.append("> Deterministically generated by `tools/balance_simulator.gd` (`BalanceSimulator.run()`). Re-run after any unit data, armor/damage type or `DamageMatrix` change.")
	lines.append("")
	lines.append("## Method")
	lines.append("")
	lines.append("- Weighted resource cost: wood ×1.0, stone ×1.25, food ×1.25, gold ×2.0, iron ×2.5, mana ×3.0.")
	lines.append("- Effective cost = weighted resource cost + `train_time_seconds` × %.2f (production-queue opportunity cost)." % float(report.get("weights", {}).get("time_weight_per_second", TIME_WEIGHT_PER_SECOND)))
	lines.append("- Raw DPS = `attack_damage / attack_interval`; reference DPS = raw DPS averaged over reference armor types (%s) using the unit's `damage_type`." % ", ".join(PackedStringArray(REFERENCE_ARMOR_TYPES)))
	lines.append("- Reference EHP = `max_health / multiplier(incoming_damage_type, armor_type)` averaged over reference damage types (%s)." % ", ".join(PackedStringArray(REFERENCE_DAMAGE_TYPES)))
	lines.append("- DPS/Cost = reference DPS / effective cost; EHP/Cost = reference EHP / effective cost; composite = sqrt(DPS/Cost × EHP/Cost).")
	lines.append("- Outliers: any metric more than ±%d%% from the combat-unit median. Non-combat entries (workers, fishing boats, unarmed transports and other zero-damage units) are listed for reference only and excluded from medians, tiers and outlier flags." % int(round(float(report.get("outlier_threshold", OUTLIER_THRESHOLD)) * 100.0)))
	lines.append("- Efficiency tiers by composite index vs combat median: S ≥ %.2f (review for cost/nerf), A ≥ %.2f, B %.2f–%.2f (median band), C ≥ %.2f, D < %.2f (review for buff)." % [TIER_S, TIER_A, TIER_B, TIER_A, TIER_C, TIER_C])
	lines.append("- Damage matrix: %s (`%s`)%s." % [
		String(matrix.get("mode", "neutral")), String(matrix.get("path", DAMAGE_MATRIX_PATH)),
		"" if bool(matrix.get("available", false)) else " — matrix not available at run time, so all multipliers are 1.0 and DPS/EHP equal raw values",
	])
	lines.append("")
	lines.append("## Summary")
	lines.append("")
	var non_combat_count: int = 0
	for raw_row: Variant in report.get("units", []):
		if bool((raw_row as Dictionary).get("non_combat", false)):
			non_combat_count += 1
	lines.append("- Units simulated: %d (combat pool for medians: %d; non-combat excluded entries: %d; skipped invalid/unloadable: %d)." % [int(report.get("count", 0)), int(report.get("combat_count", 0)), non_combat_count, skipped.size()])
	lines.append("- Tier marks: S=%d, A=%d, B=%d, C=%d, D=%d." % [int(tiers.get("S", 0)), int(tiers.get("A", 0)), int(tiers.get("B", 0)), int(tiers.get("C", 0)), int(tiers.get("D", 0))])
	lines.append("- Combat medians: DPS/Cost %.4f, EHP/Cost %.4f, composite %.4f, raw DPS %.2f, reference EHP %.1f, effective cost %.1f." % [
		float(medians.get("dps_per_cost", 0.0)), float(medians.get("ehp_per_cost", 0.0)), float(medians.get("composite", 0.0)),
		float(medians.get("dps_raw", 0.0)), float(medians.get("ehp_reference", 0.0)), float(medians.get("effective_cost", 0.0)),
	])
	lines.append("- Composite outliers: %d above +%d%%, %d below −%d%%." % [
		(outliers.get("above", []) as Array).size(), int(round(OUTLIER_THRESHOLD * 100.0)),
		(outliers.get("below", []) as Array).size(), int(round(OUTLIER_THRESHOLD * 100.0)),
	])
	lines.append("")
	lines.append("## Outliers beyond ±%d%% of combat median" % int(round(OUTLIER_THRESHOLD * 100.0)))
	lines.append("")
	_append_outlier_list(lines, report, "Overall efficiency above median (over-tuned candidates)", outliers.get("above", []), "composite_deviation")
	_append_outlier_list(lines, report, "Overall efficiency below median (under-tuned candidates)", outliers.get("below", []), "composite_deviation")
	_append_outlier_list(lines, report, "DPS/Cost above median", outliers.get("dps_above", []), "dps_deviation")
	_append_outlier_list(lines, report, "DPS/Cost below median", outliers.get("dps_below", []), "dps_deviation")
	_append_outlier_list(lines, report, "EHP/Cost above median", outliers.get("ehp_above", []), "ehp_deviation")
	_append_outlier_list(lines, report, "EHP/Cost below median", outliers.get("ehp_below", []), "ehp_deviation")
	if not skipped.is_empty():
		lines.append("")
		lines.append("## Skipped unit files")
		lines.append("")
		for raw_skip: Variant in skipped:
			var skip: Dictionary = raw_skip
			lines.append("- `%s`: %s" % [String(skip.get("path", "")), String(skip.get("reason", ""))])
	lines.append("")
	lines.append("## Unit table (sorted by composite index, highest first)")
	lines.append("")
	lines.append("| Unit | Role | Dmg/Armor | Res cost | Eff. cost | HP | DPS raw | DPS ref | EHP ref | DPS/Cost | EHP/Cost | Index | Tier | Flags |")
	lines.append("|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|:--:|---|")
	for raw_row: Variant in report.get("units", []):
		var row: Dictionary = raw_row
		var flag_text: String = ", ".join(PackedStringArray(row.get("flags", [])))
		if flag_text.is_empty():
			flag_text = "—"
		lines.append("| `%s` | %s | %s/%s | %.0f | %.1f | %.0f | %.2f | %.2f | %.0f | %.4f | %.4f | %.2f | %s | %s |" % [
			String(row["id"]), String(row["role"]), String(row["damage_type"]), String(row["armor_type"]),
			float(row["resource_cost"]), float(row["effective_cost"]), float(row["max_health"]),
			float(row["dps_raw"]), float(row["dps_reference"]), float(row["ehp_reference"]),
			float(row["dps_per_cost"]), float(row["ehp_per_cost"]), float(row["composite_index"]),
			String(row["tier"]), flag_text,
		])
	lines.append("")
	lines.append("## Per-role medians")
	lines.append("")
	lines.append("| Role | Units | Median DPS/Cost | Median EHP/Cost | Median composite |")
	lines.append("|---|---:|---:|---:|---:|")
	var role_medians: Dictionary = report.get("role_medians", {})
	var roles: Array = role_medians.keys()
	roles.sort()
	for raw_role: Variant in roles:
		var role: String = String(raw_role)
		var role_data: Dictionary = role_medians[role]
		lines.append("| %s | %d | %.4f | %.4f | %.4f |" % [
			role, int(role_data.get("count", 0)), float(role_data.get("dps_per_cost", 0.0)),
			float(role_data.get("ehp_per_cost", 0.0)), float(role_data.get("composite", 0.0)),
		])
	lines.append("")
	lines.append("## Interpretation & limitations")
	lines.append("")
	lines.append("- Index > 1.0 means the unit converts effective cost into more raw combat value than the median combat unit; low-cost swarm units naturally rank higher when range, speed and micro are ignored.")
	lines.append("- Not modelled: attack range, move speed, projectile/melee uptime, abilities (`ability_ids`), tag bonuses (`bonus_damage_by_tag`), navies-vs-land interaction, `damage_multiplier_vs_naval`, building/siege bonuses and population limits.")
	lines.append("- Use outliers as a review queue, not an automatic nerf list; tune and re-run this report plus the full test suite.")
	return "\n".join(lines) + "\n"


func _append_outlier_list(lines: PackedStringArray, report: Dictionary, heading: String, ids: Array, deviation_key: String) -> void:
	lines.append("### %s" % heading)
	lines.append("")
	if ids.is_empty():
		lines.append("- none")
		lines.append("")
		return
	var by_id: Dictionary = {}
	for raw_row: Variant in report.get("units", []):
		var row: Dictionary = raw_row
		by_id[String(row["id"])] = row
	for raw_id: Variant in ids:
		var id_text: String = String(raw_id)
		var row: Dictionary = by_id.get(id_text, {})
		if row.is_empty():
			lines.append("- `%s`" % id_text)
			continue
		var deviation: float = float(row.get(deviation_key, 0.0)) * 100.0
		lines.append("- `%s` (%s, tier %s): %+.1f%% vs median (index %.2f), effective cost %.1f" % [
			id_text, String(row.get("role", "")), String(row.get("tier", "")), deviation,
			float(row.get("composite_index", 1.0)) if deviation_key == "composite_deviation" else float(row.get("dps_index" if deviation_key == "dps_deviation" else "ehp_index", 1.0)),
			float(row.get("effective_cost", 0.0)),
		])
	lines.append("")
