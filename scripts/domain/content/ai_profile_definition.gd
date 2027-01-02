class_name AiProfileDefinition
extends ContentResource
## Authored, immutable AI personality profile (expanded AI & Strategy charter).
##
## A profile drives [StrategicPlanner], [CounterProduction] and
## [ThreatAssessor] integration: strategic weights (0..1), build/train
## priorities, attack timings, retreat thresholds, preferred content and
## per-resource / counter weights. Profiles are data-only: runtime state lives
## in the planner, never in the shared definition.

const RESOURCE_KINDS: Array[StringName] = [&"food", &"wood", &"gold", &"stone", &"iron", &"mana"]
const DEFAULT_DIRECTORY: String = "res://data/ai_profiles"
const WEIGHT_MIN: float = 0.0
const WEIGHT_MAX: float = 1.0

@export var profile_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""

## Strategic personality weights, each clamped to 0..1.
@export_range(0.0, 1.0, 0.01) var aggression: float = 0.5
@export_range(0.0, 1.0, 0.01) var defense: float = 0.5
@export_range(0.0, 1.0, 0.01) var economy: float = 0.5
@export_range(0.0, 1.0, 0.01) var naval: float = 0.0
@export_range(0.0, 1.0, 0.01) var magic: float = 0.0
## 0 = rush/boom army first, 1 = advance ages as early as affordable.
@export_range(0.0, 1.0, 0.01) var age_advance_priority: float = 0.5

## Ordered building ids the AI prefers to construct first.
@export var build_priorities: Array[StringName] = []
## Ordered unit ids the AI prefers to train when no counter pick dominates.
@export var train_priorities: Array[StringName] = []
## Preferred unit ids (soft boost in counter ranking).
@export var preferred_units: Array[StringName] = []
## Preferred building ids (soft boost in build ranking).
@export var preferred_buildings: Array[StringName] = []

## Match-elapsed seconds at which attack waves are considered (sorted ascending).
@export var attack_timings: Array[float] = [120.0, 300.0, 480.0, 660.0]

## Own-army-value / enemy-army-value ratio required before attacking.
@export_range(0.5, 5.0, 0.05) var attack_advantage_threshold: float = 1.2
## Ratio required to commit siege units against fortifications.
@export_range(0.5, 5.0, 0.05) var siege_advantage_threshold: float = 1.5
## Fraction of starting army value lost before the AI orders a retreat.
@export_range(0.0, 1.0, 0.01) var retreat_loss_ratio: float = 0.4
## Average health ratio below which the AI retreats.
@export_range(0.0, 1.0, 0.01) var retreat_health_ratio: float = 0.35
## Average morale below which the AI retreats.
@export_range(0.0, 100.0, 1.0) var retreat_morale_threshold: float = 30.0
## Base threat level (0..1) above which the AI switches to defending.
@export_range(0.0, 1.0, 0.01) var defend_threat_threshold: float = 0.45

## Resource priority weights (keys: food, wood, gold, stone, iron, mana).
@export var resource_priorities: Dictionary = {}
## Multipliers applied to counter-production scores (unit id, role or tag key).
@export var counter_weights: Dictionary = {}

## Desired land-worker count and fleet cap for this personality.
@export_range(1, 20, 1) var target_workers: int = 4
@export_range(0, 12, 1) var max_ships: int = 2

## Honour-free difficulty axes (Easy/Normal vs Hard/Brutal): threat scan
## cadence, worker bottleneck-balance efficiency, hero skill trigger chance,
## and whether local retreat / building repair are enabled.
@export_range(0.5, 10.0, 0.1) var threat_scan_interval: float = 2.0
@export_range(0.0, 1.0, 0.05) var worker_balance_efficiency: float = 1.0
@export_range(0.0, 1.0, 0.05) var hero_skill_trigger_chance: float = 1.0
@export var retreat_enabled: bool = true
@export var repair_enabled: bool = true


func get_resource_id() -> StringName:
	return profile_id


func get_content_kind() -> StringName:
	return &"ai_profile"


## Safe resource weight lookup; unknown or missing kinds return [param fallback].
func get_resource_weight(kind: StringName, fallback: float = 1.0) -> float:
	var raw: Variant = resource_priorities.get(kind, resource_priorities.get(String(kind), null))
	if raw == null:
		return fallback
	return maxf(float(raw), 0.0)


## Returns all six resource kinds with profile weights (missing keys = 1.0).
func get_resource_weights() -> Dictionary:
	var result: Dictionary = {}
	for kind: StringName in RESOURCE_KINDS:
		result[kind] = get_resource_weight(kind, 1.0)
	return result


## Counter multiplier for a unit id, role or tag (missing keys = 1.0).
func get_counter_weight(key: StringName) -> float:
	var raw: Variant = counter_weights.get(key, counter_weights.get(String(key), null))
	if raw == null:
		return 1.0
	return maxf(float(raw), 0.0)


func get_retreat_thresholds() -> Dictionary:
	return {
		"loss_ratio": retreat_loss_ratio,
		"health_ratio": retreat_health_ratio,
		"morale": retreat_morale_threshold,
		"threat": defend_threat_threshold,
	}


## True when [param elapsed_seconds] has reached an authored attack timing.
func is_attack_timing_reached(elapsed_seconds: float) -> bool:
	if attack_timings.is_empty():
		return true
	return elapsed_seconds >= attack_timings[0]


## Latest attack timing reached at [param elapsed_seconds], or -1.0 before the first.
func get_reached_timing_index(elapsed_seconds: float) -> int:
	var reached: int = -1
	for index: int in range(attack_timings.size()):
		if elapsed_seconds >= attack_timings[index]:
			reached = index
	return reached


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(profile_id).strip_edges().is_empty():
		errors.append("profile_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	for weight_entry: Dictionary in [
		{"name": "aggression", "value": aggression},
		{"name": "defense", "value": defense},
		{"name": "economy", "value": economy},
		{"name": "naval", "value": naval},
		{"name": "magic", "value": magic},
		{"name": "age_advance_priority", "value": age_advance_priority},
	]:
		var weight: float = float(weight_entry["value"])
		if not is_finite(weight) or weight < WEIGHT_MIN or weight > WEIGHT_MAX:
			errors.append("%s must be within 0..1." % String(weight_entry["name"]))
	for timing: float in attack_timings:
		if not is_finite(timing) or timing < 0.0:
			errors.append("attack_timings must be finite and non-negative.")
			break
	for index: int in range(1, attack_timings.size()):
		if attack_timings[index] < attack_timings[index - 1]:
			errors.append("attack_timings must be sorted ascending.")
			break
	if attack_advantage_threshold <= 0.0:
		errors.append("attack_advantage_threshold must be greater than zero.")
	if siege_advantage_threshold <= 0.0:
		errors.append("siege_advantage_threshold must be greater than zero.")
	if retreat_loss_ratio < 0.0 or retreat_loss_ratio > 1.0:
		errors.append("retreat_loss_ratio must be within 0..1.")
	if retreat_health_ratio < 0.0 or retreat_health_ratio > 1.0:
		errors.append("retreat_health_ratio must be within 0..1.")
	if retreat_morale_threshold < 0.0 or retreat_morale_threshold > 100.0:
		errors.append("retreat_morale_threshold must be within 0..100.")
	if defend_threat_threshold < 0.0 or defend_threat_threshold > 1.0:
		errors.append("defend_threat_threshold must be within 0..1.")
	errors.append_array(_validate_weight_map(resource_priorities, "resource_priorities", RESOURCE_KINDS))
	errors.append_array(_validate_weight_map(counter_weights, "counter_weights", []))
	if target_workers <= 0:
		errors.append("target_workers must be greater than zero.")
	if max_ships < 0:
		errors.append("max_ships must not be negative.")
	if not is_finite(threat_scan_interval) or threat_scan_interval < 0.5 or threat_scan_interval > 10.0:
		errors.append("threat_scan_interval must be within 0.5..10.0.")
	if not is_finite(worker_balance_efficiency) or worker_balance_efficiency < 0.0 or worker_balance_efficiency > 1.0:
		errors.append("worker_balance_efficiency must be within 0..1.")
	if not is_finite(hero_skill_trigger_chance) or hero_skill_trigger_chance < 0.0 or hero_skill_trigger_chance > 1.0:
		errors.append("hero_skill_trigger_chance must be within 0..1.")
	return errors


func _validate_weight_map(
	map: Dictionary, field: String, allowed_keys: Array[StringName]
) -> PackedStringArray:
	var errors := PackedStringArray()
	for raw_key: Variant in map.keys():
		var key: StringName = StringName(String(raw_key))
		if not allowed_keys.is_empty() and not allowed_keys.has(key):
			errors.append("%s has unknown key '%s'." % [field, String(key)])
		var value: Variant = map[raw_key]
		if not (value is float or value is int):
			errors.append("%s['%s'] must be numeric." % [field, String(key)])
			continue
		var weight: float = float(value)
		if not is_finite(weight) or weight < 0.0:
			errors.append("%s['%s'] must be finite and non-negative." % [field, String(key)])
	return errors


## Loads every `.tres` profile in [param directory] into a profile_id keyed
## Dictionary (sorted by id, invalid/broken resources skipped).
static func load_profiles(directory: String = DEFAULT_DIRECTORY) -> Dictionary:
	var profiles: Dictionary = {}
	var dir: DirAccess = DirAccess.open(directory)
	if dir == null:
		return profiles
	var file_names: Array[String] = []
	for entry: String in dir.get_files():
		if entry.ends_with(".tres"):
			file_names.append(entry)
	file_names.sort()
	for file_name: String in file_names:
		var path: String = "%s/%s" % [directory, file_name]
		var resource: Resource = load(path) as Resource
		if not (resource is AiProfileDefinition):
			continue
		var profile: AiProfileDefinition = resource as AiProfileDefinition
		if profile.profile_id == &"" or not profile.is_valid():
			continue
		profiles[profile.profile_id] = profile
	return profiles


## Convenience: load a single profile by id from the default directory.
static func load_profile(profile_id: StringName, directory: String = DEFAULT_DIRECTORY) -> AiProfileDefinition:
	var profiles: Dictionary = load_profiles(directory)
	return profiles.get(profile_id, null) as AiProfileDefinition
