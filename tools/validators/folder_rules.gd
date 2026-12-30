extends RefCounted
## Per-folder semantic validation for content families that have no runtime
## registry: abilities, ai_profiles, events, heroes, maps, relics, weather and
## future territory site definitions.
##
## Called by tools/content_validator.gd from validate_loaded(). Findings are
## emitted through the validator's _add() so severities/codes stay uniform.
## Works on loaded Resource instances and flat Dictionary fixtures alike.

const SEMANTIC_FOLDERS: Array[String] = [
	"abilities", "ai_profiles", "ai_runtime", "events", "heroes", "maps", "relics", "weather", "territory",
]
const TERRITORY_FOLDER: String = "res://data/territory"


## True when [param folder_path]'s leaf folder is covered by this validator
## instead of a runtime registry map (so it must not warn as uncovered).
static func is_semantic_folder(folder_path: String) -> bool:
	var folder_name: String = folder_path.get_file()
	for raw_name: Variant in SEMANTIC_FOLDERS:
		if String(raw_name) == folder_name:
			return true
	return false


func validate(validator: Object, report: Dictionary, records: Array, ids_by_kind: Dictionary) -> void:
	var weather_records: Array = []
	var territory_capture_script: Script = _find_script("CaptureSiteDefinition")
	for raw_record: Variant in records:
		var record: Dictionary = raw_record
		if String(record["path"]).begins_with(TERRITORY_FOLDER + "/"):
			_validate_territory_site(validator, report, record, territory_capture_script)
			continue
		match String(record["kind"]):
			"ability":
				_validate_ability(validator, report, record)
			"relic":
				_validate_relic(validator, report, record)
			"weather":
				weather_records.append(record)
				_validate_weather(validator, report, record)
			"event":
				_validate_event(validator, report, record)
			"ai_profile":
				_validate_ai_profile(validator, report, record, ids_by_kind)
			"hero":
				_validate_hero(validator, report, record)
			"map":
				_validate_map(validator, report, record)
			"territory", "capture_site", "site":
				_validate_territory_site(validator, report, record, territory_capture_script)
	_validate_weather_cross(validator, report, weather_records)


func _add(validator: Object, report: Dictionary, severity: String, code: String, message: String, path: String) -> void:
	validator.call("_add", report, severity, code, message, path)


func _field(record: Dictionary, field_name: String) -> Variant:
	var target: Variant = record["target"]
	if target is Dictionary:
		return (target as Dictionary).get(field_name)
	if target is Object:
		return (target as Object).get(field_name)
	return null


func _has_value(record: Dictionary, field_name: String) -> bool:
	return _field(record, field_name) != null


func _text(record: Dictionary, field_name: String) -> String:
	var value: Variant = _field(record, field_name)
	if value == null:
		return ""
	return String(value).strip_edges()


func _number(record: Dictionary, field_name: String, default_value: float) -> float:
	var value: Variant = _field(record, field_name)
	if value is int or value is float:
		return float(value)
	return default_value


func _string_list(record: Dictionary, field_name: String) -> Array[String]:
	var result: Array[String] = []
	var value: Variant = _field(record, field_name)
	if value is Array or value is PackedStringArray:
		for raw_item: Variant in value:
			if raw_item == null:
				continue
			var text: String = String(raw_item).strip_edges()
			if not text.is_empty():
				result.append(text)
	return result


func _in_list(values: Array, text: String) -> bool:
	for raw_value: Variant in values:
		if String(raw_value) == text:
			return true
	return false


func _check_non_negative(validator: Object, report: Dictionary, record: Dictionary, prefix: String, fields: Array, defaults: Dictionary = {}) -> void:
	for raw_field: Variant in fields:
		var field_name: String = String(raw_field)
		var value: float = _number(record, field_name, float(defaults.get(field_name, 0.0)))
		if not is_finite(value) or value < 0.0:
			_add(validator, report, "error", "negative_value", "%s %s must be finite and non-negative (got %s)" % [prefix, field_name, str(value)], String(record["path"]))


func _check_positive(validator: Object, report: Dictionary, record: Dictionary, prefix: String, fields: Array, defaults: Dictionary = {}) -> void:
	for raw_field: Variant in fields:
		var field_name: String = String(raw_field)
		var value: float = _number(record, field_name, float(defaults.get(field_name, 1.0)))
		if not is_finite(value) or value <= 0.0:
			_add(validator, report, "error", "non_positive_value", "%s %s must be finite and greater than zero (got %s)" % [prefix, field_name, str(value)], String(record["path"]))


func _check_range(validator: Object, report: Dictionary, record: Dictionary, prefix: String, field_name: String, value: float, minimum: float, maximum: float) -> void:
	if not is_finite(value) or value < minimum or value > maximum:
		_add(validator, report, "error", "value_out_of_range", "%s %s must be within %s..%s (got %s)" % [prefix, field_name, str(minimum), str(maximum), str(value)], String(record["path"]))


func _check_required_text(validator: Object, report: Dictionary, record: Dictionary, prefix: String, fields: Array) -> void:
	for raw_field: Variant in fields:
		var field_name: String = String(raw_field)
		if _text(record, field_name).is_empty():
			_add(validator, report, "error", "missing_required_field", "%s missing required field '%s'" % [prefix, field_name], String(record["path"]))


## Looks up a global script class by name without hard-referencing it so the
## validator still parses when an optional content class does not exist yet.
func _find_script(class_name_text: String) -> Script:
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if String(entry.get("class", "")) == class_name_text:
			return load(String(entry.get("path", ""))) as Script
	return null


# --- Abilities --------------------------------------------------------------

func _validate_ability(validator: Object, report: Dictionary, record: Dictionary) -> void:
	var prefix: String = "ability '%s'" % String(record["id"])
	var path: String = String(record["path"])
	_check_required_text(validator, report, record, prefix, ["display_name"])
	var kind: String = _text(record, "kind")
	if not _in_list(AbilityDefinition.VALID_KINDS, kind):
		_add(validator, report, "error", "invalid_ability_kind", "%s kind '%s' is not one of %s" % [prefix, kind, str(AbilityDefinition.VALID_KINDS)], path)
	var target_type: String = _text(record, "target_type")
	if not _in_list(AbilityDefinition.VALID_TARGET_TYPES, target_type):
		_add(validator, report, "error", "invalid_ability_target", "%s target_type '%s' is not one of %s" % [prefix, target_type, str(AbilityDefinition.VALID_TARGET_TYPES)], path)
	var target_filter: String = _text(record, "target_filter")
	if not _in_list(AbilityDefinition.VALID_TARGET_FILTERS, target_filter):
		_add(validator, report, "error", "invalid_ability_filter", "%s target_filter '%s' is not one of %s" % [prefix, target_filter, str(AbilityDefinition.VALID_TARGET_FILTERS)], path)
	var effect_id: String = _text(record, "effect_id")
	if not _in_list(AbilityDefinition.VALID_EFFECTS, effect_id):
		_add(validator, report, "error", "invalid_ability_effect", "%s effect_id '%s' is not one of %s" % [prefix, effect_id, str(AbilityDefinition.VALID_EFFECTS)], path)
	var damage_type: String = _text(record, "damage_type")
	if damage_type.is_empty():
		damage_type = String(AbilityDefinition.DEFAULT_DAMAGE_TYPE)
	if not _in_list(DamageMatrix.DAMAGE_TYPES, damage_type):
		_add(validator, report, "error", "invalid_ability_damage_type", "%s damage_type '%s' is not one of %s" % [prefix, damage_type, str(DamageMatrix.DAMAGE_TYPES)], path)
	_check_non_negative(validator, report, record, prefix, [
		"radius", "cast_range", "cooldown", "duration", "tick_interval",
		"damage_per_tick", "siege_damage", "heal_per_tick", "range_bonus",
	], {"radius": 0.0, "cast_range": 0.0, "cooldown": 0.0, "duration": 0.0, "tick_interval": 0.0})
	for field_name: String in ["damage_multiplier", "damage_taken_multiplier", "move_speed_multiplier"]:
		_check_positive(validator, report, record, prefix, [field_name], {field_name: 1.0})
	var radius: float = _number(record, "radius", 0.0)
	var tick_interval: float = _number(record, "tick_interval", 0.0)
	if kind == "active" and target_type != "self" and radius <= 0.0:
		_add(validator, report, "error", "ability_radius_missing", "%s active non-self ability needs a positive radius" % prefix, path)
	if kind == "aura" and radius <= 0.0:
		_add(validator, report, "error", "ability_radius_missing", "%s aura needs a positive radius" % prefix, path)
	if kind == "aura" and tick_interval <= 0.0:
		_add(validator, report, "error", "ability_tick_missing", "%s aura needs a positive tick_interval" % prefix, path)
	if not _ability_has_effect(record):
		_add(validator, report, "error", "ability_effect_missing", "%s must define at least one effect (heal, damage, siege, morale or stat modifiers)" % prefix, path)


func _ability_has_effect(record: Dictionary) -> bool:
	if AbilityDefinition.STATE_EFFECTS.has(StringName(_text(record, "effect_id"))):
		return true
	if _number(record, "heal_per_tick", 0.0) > 0.0:
		return true
	if _number(record, "damage_per_tick", 0.0) > 0.0:
		return true
	if _number(record, "siege_damage", 0.0) > 0.0:
		return true
	if not is_zero_approx(_number(record, "morale_delta", 0.0)) or not is_zero_approx(_number(record, "morale_per_tick", 0.0)):
		return true
	if _number(record, "range_bonus", 0.0) > 0.0:
		return true
	for field_name: String in ["damage_multiplier", "damage_taken_multiplier", "move_speed_multiplier"]:
		if not is_equal_approx(_number(record, field_name, 1.0), 1.0):
			return true
	return false


# --- Relics -----------------------------------------------------------------

func _validate_relic(validator: Object, report: Dictionary, record: Dictionary) -> void:
	var prefix: String = "relic '%s'" % String(record["id"])
	var path: String = String(record["path"])
	_check_required_text(validator, report, record, prefix, ["display_name"])
	var acquisition: String = _text(record, "acquisition")
	if acquisition.is_empty():
		acquisition = String(RelicDefinition.ACQUISITION_MAP_COLLECTIBLE)
	if not _in_list(RelicDefinition.VALID_ACQUISITIONS, acquisition):
		_add(validator, report, "error", "invalid_relic_acquisition", "%s acquisition '%s' is not one of %s" % [prefix, acquisition, str(RelicDefinition.VALID_ACQUISITIONS)], path)
	var bonuses_value: Variant = _field(record, "bonuses")
	if not (bonuses_value is Dictionary):
		_add(validator, report, "error", "relic_bonuses_missing", "%s bonuses must be a non-empty Dictionary" % prefix, path)
		return
	var bonuses: Dictionary = bonuses_value
	if bonuses.is_empty():
		_add(validator, report, "error", "relic_bonuses_missing", "%s bonuses must not be empty" % prefix, path)
		return
	for raw_key: Variant in bonuses.keys():
		var key: String = String(raw_key)
		if not RelicDefinition.ALL_BONUS_KEYS.has(key):
			_add(validator, report, "error", "unknown_relic_bonus", "%s bonuses has unknown key '%s'" % [prefix, key], path)
			continue
		var value: Variant = bonuses[raw_key]
		if not (value is int or value is float):
			_add(validator, report, "error", "invalid_relic_bonus", "%s bonuses['%s'] must be numeric" % [prefix, key], path)
			continue
		var amount: float = float(value)
		if not is_finite(amount) or amount <= RelicDefinition.MIN_BONUS_VALUE:
			_add(validator, report, "error", "negative_relic_bonus", "%s bonuses['%s'] must be finite and greater than zero (got %s)" % [prefix, key, str(amount)], path)
		elif amount > RelicDefinition.MAX_BONUS_VALUE:
			_add(validator, report, "error", "relic_bonus_too_large", "%s bonuses['%s'] exceeds %.2f (got %s)" % [prefix, key, RelicDefinition.MAX_BONUS_VALUE, str(amount)], path)


# --- Weather and seasons ----------------------------------------------------

const WEATHER_MODIFIER_FIELDS: Dictionary = {
	"move_speed": "move_speed_multiplier",
	"vision_range": "vision_range_multiplier",
	"ranged_range": "ranged_range_multiplier",
	"fire_damage": "fire_damage_multiplier",
	"food_consumption": "food_consumption_multiplier",
	"gather_rate": "gather_rate_multiplier",
}


func _validate_weather(validator: Object, report: Dictionary, record: Dictionary) -> void:
	var prefix: String = "weather '%s'" % String(record["id"])
	var path: String = String(record["path"])
	var id_text: String = String(record["id"])
	_check_required_text(validator, report, record, prefix, ["display_name"])
	var category: String = _text(record, "category")
	if category.is_empty():
		category = String(WeatherDefinition.CATEGORY_WEATHER)
	if not _in_list(WeatherDefinition.VALID_CATEGORIES, category):
		_add(validator, report, "error", "invalid_weather_category", "%s category '%s' must be 'season' or 'weather'" % [prefix, category], path)
	else:
		var expected_prefix: String = WeatherDefinition.SEASON_PREFIX if category == String(WeatherDefinition.CATEGORY_SEASON) else WeatherDefinition.WEATHER_PREFIX
		if not id_text.is_empty() and not id_text.begins_with(expected_prefix):
			_add(validator, report, "error", "invalid_weather_id", "%s weather_id must start with '%s' for category '%s'" % [prefix, expected_prefix, category], path)
	var season_order: float = _number(record, "season_order", 0.0)
	if not is_finite(season_order) or season_order < 0.0 or not is_equal_approx(season_order, floorf(season_order)):
		_add(validator, report, "error", "invalid_season_order", "%s season_order must be a non-negative integer (got %s)" % [prefix, str(season_order)], path)
	var duration_seconds: float = _number(record, "duration_seconds", 45.0)
	if not is_finite(duration_seconds) or duration_seconds < 0.0:
		_add(validator, report, "error", "negative_value", "%s duration_seconds must be finite and non-negative" % prefix, path)
	elif category == String(WeatherDefinition.CATEGORY_WEATHER) and duration_seconds <= 0.0:
		_add(validator, report, "error", "weather_duration_missing", "%s weather duration_seconds must be positive" % prefix, path)
	_check_non_negative(validator, report, record, prefix, ["weight"], {"weight": 1.0})
	for raw_key: String in WeatherDefinition.MODIFIER_KEYS:
		var field_name: String = String(WEATHER_MODIFIER_FIELDS.get(raw_key, "%s_multiplier" % raw_key))
		var value: float = _number(record, field_name, 1.0)
		_check_range(validator, report, record, prefix, field_name, value, WeatherDefinition.MULTIPLIER_MIN, WeatherDefinition.MULTIPLIER_MAX)


func _validate_weather_cross(validator: Object, report: Dictionary, weather_records: Array) -> void:
	var seasons: Dictionary = {}
	var orders_seen: Dictionary = {}
	var season_count: int = 0
	for raw_record: Variant in weather_records:
		var record: Dictionary = raw_record
		if _text(record, "category") != String(WeatherDefinition.CATEGORY_SEASON):
			continue
		season_count += 1
		var order: int = int(_number(record, "season_order", 0.0))
		if orders_seen.has(order):
			_add(validator, report, "error", "duplicate_season_order", "season '%s' reuses season_order %d (also used by '%s')" % [
				String(record["id"]), order, String(orders_seen[order]),
			], String(record["path"]))
		else:
			orders_seen[order] = String(record["id"])
	if season_count > 0 and not orders_seen.has(0):
		_add(validator, report, "error", "season_order_missing_zero", "season definitions exist but none uses season_order 0", "")


# --- Map events -------------------------------------------------------------

func _validate_event(validator: Object, report: Dictionary, record: Dictionary) -> void:
	var prefix: String = "event '%s'" % String(record["id"])
	var path: String = String(record["path"])
	var id_text: String = String(record["id"])
	_check_required_text(validator, report, record, prefix, ["display_name"])
	if not id_text.is_empty() and not id_text.begins_with(MapEventDefinition.EVENT_PREFIX):
		_add(validator, report, "error", "invalid_event_id", "%s event_id must start with '%s'" % [prefix, MapEventDefinition.EVENT_PREFIX], path)
	var event_kind: String = _text(record, "event_kind")
	if not _in_list(MapEventDefinition.VALID_KINDS, event_kind):
		_add(validator, report, "error", "invalid_event_kind", "%s event_kind '%s' is not one of %s" % [prefix, event_kind, str(MapEventDefinition.VALID_KINDS)], path)
	_check_non_negative(validator, report, record, prefix, ["weight", "cooldown_seconds", "min_start_seconds", "spawn_radius"])
	_check_positive(validator, report, record, prefix, ["duration_seconds"])
	var effects_value: Variant = _field(record, "effects")
	if not (effects_value is Dictionary):
		_add(validator, report, "error", "event_effects_missing", "%s effects must be a non-empty Dictionary" % prefix, path)
		return
	var effects: Dictionary = effects_value
	if effects.is_empty():
		_add(validator, report, "error", "event_effects_missing", "%s effects must not be empty" % prefix, path)
		return
	for raw_key: Variant in effects.keys():
		var value: Variant = effects[raw_key]
		if value is int or value is float:
			var amount: float = float(value)
			if not is_finite(amount) or amount < 0.0:
				_add(validator, report, "error", "negative_event_effect", "%s effects['%s'] must be finite and non-negative (got %s)" % [prefix, String(raw_key), str(amount)], path)


# --- AI profiles ------------------------------------------------------------

const AI_WEIGHT_FIELDS: Dictionary = {
	"aggression": 0.5, "defense": 0.5, "economy": 0.5, "naval": 0.0,
	"magic": 0.0, "age_advance_priority": 0.5,
}


func _validate_ai_profile(validator: Object, report: Dictionary, record: Dictionary, ids_by_kind: Dictionary) -> void:
	var prefix: String = "ai_profile '%s'" % String(record["id"])
	var path: String = String(record["path"])
	_check_required_text(validator, report, record, prefix, ["display_name"])
	for field_name: String in AI_WEIGHT_FIELDS.keys():
		var weight: float = _number(record, field_name, float(AI_WEIGHT_FIELDS[field_name]))
		_check_range(validator, report, record, prefix, field_name, weight, AiProfileDefinition.WEIGHT_MIN, AiProfileDefinition.WEIGHT_MAX)
	var timings_value: Variant = _field(record, "attack_timings")
	if timings_value is Array or timings_value is PackedFloat32Array or timings_value is PackedFloat64Array:
		var previous: float = -1.0
		for raw_timing: Variant in timings_value:
			if not (raw_timing is int or raw_timing is float):
				_add(validator, report, "error", "invalid_attack_timing", "%s attack_timings entries must be numeric" % prefix, path)
				break
			var timing: float = float(raw_timing)
			if not is_finite(timing) or timing < 0.0:
				_add(validator, report, "error", "invalid_attack_timing", "%s attack_timings must be finite and non-negative" % prefix, path)
				break
			if timing < previous:
				_add(validator, report, "error", "attack_timings_unsorted", "%s attack_timings must be sorted ascending" % prefix, path)
				break
			previous = timing
	elif timings_value != null:
		_add(validator, report, "error", "invalid_attack_timing", "%s attack_timings must be an Array" % prefix, path)
	_check_positive(validator, report, record, prefix, ["attack_advantage_threshold", "siege_advantage_threshold", "target_workers"], {
		"attack_advantage_threshold": 1.2, "siege_advantage_threshold": 1.5, "target_workers": 4.0,
	})
	_check_non_negative(validator, report, record, prefix, ["max_ships"], {"max_ships": 2.0})
	for field_name: String in ["retreat_loss_ratio", "retreat_health_ratio", "defend_threat_threshold"]:
		_check_range(validator, report, record, prefix, field_name, _number(record, field_name, 0.4), 0.0, 1.0)
	_check_range(validator, report, record, prefix, "retreat_morale_threshold", _number(record, "retreat_morale_threshold", 30.0), 0.0, 100.0)
	var unit_ids: Dictionary = ids_by_kind.get("unit", {})
	var building_ids: Dictionary = ids_by_kind.get("building", {})
	_validate_ai_weight_map(validator, report, record, prefix, "resource_priorities", true, {}, "unit")
	_validate_ai_weight_map(validator, report, record, prefix, "counter_weights", false, unit_ids, "unit")
	_validate_ai_id_list(validator, report, record, prefix, "build_priorities", building_ids, "building")
	_validate_ai_id_list(validator, report, record, prefix, "preferred_buildings", building_ids, "building")
	_validate_ai_id_list(validator, report, record, prefix, "train_priorities", unit_ids, "unit")
	_validate_ai_id_list(validator, report, record, prefix, "preferred_units", unit_ids, "unit")


func _validate_ai_weight_map(
	validator: Object, report: Dictionary, record: Dictionary, prefix: String,
	field_name: String, resource_keys_only: bool, known: Dictionary, label: String
) -> void:
	var value: Variant = _field(record, field_name)
	if value == null:
		return
	if not (value is Dictionary):
		_add(validator, report, "error", "invalid_ai_map", "%s %s must be a Dictionary" % [prefix, field_name], String(record["path"]))
		return
	var table: Dictionary = value
	for raw_key: Variant in table.keys():
		var key: String = String(raw_key).strip_edges()
		if resource_keys_only and not _in_list(AiProfileDefinition.RESOURCE_KINDS, key):
			_add(validator, report, "error", "unknown_ai_resource_key", "%s %s has unknown resource key '%s'" % [prefix, field_name, key], String(record["path"]))
		elif not resource_keys_only and not known.is_empty() and key.begins_with("%s." % label) and not known.has(key):
			_add(validator, report, "error", "unknown_ai_reference", "%s %s references unknown %s '%s'" % [prefix, field_name, label, key], String(record["path"]))
		var weight_value: Variant = table[raw_key]
		if not (weight_value is int or weight_value is float) or not is_finite(float(weight_value)) or float(weight_value) < 0.0:
			_add(validator, report, "error", "invalid_ai_weight", "%s %s['%s'] must be finite and non-negative" % [prefix, field_name, key], String(record["path"]))


func _validate_ai_id_list(validator: Object, report: Dictionary, record: Dictionary, prefix: String, field_name: String, known: Dictionary, label: String) -> void:
	if known.is_empty():
		return
	for item_id: String in _string_list(record, field_name):
		if not known.has(item_id):
			_add(validator, report, "error", "unknown_ai_reference", "%s %s references unknown %s '%s'" % [prefix, field_name, label, item_id], String(record["path"]))


# --- Heroes -----------------------------------------------------------------

func _validate_hero(validator: Object, report: Dictionary, record: Dictionary) -> void:
	var prefix: String = "hero '%s'" % String(record["id"])
	var path: String = String(record["path"])
	_check_required_text(validator, report, record, prefix, ["display_name"])
	var hero_class: String = _text(record, "hero_class")
	if not _in_list(HeroDefinition.VALID_HERO_CLASSES, hero_class):
		_add(validator, report, "error", "invalid_hero_class", "%s hero_class '%s' is not one of %s" % [prefix, hero_class, str(HeroDefinition.VALID_HERO_CLASSES)], path)
	_check_positive(validator, report, record, prefix, ["max_health", "move_speed", "arrival_distance", "attack_damage", "attack_range", "attack_interval", "vision_range", "max_level", "base_xp_to_level", "xp_growth_multiplier"], {
		"max_health": 100.0, "move_speed": 5.0, "arrival_distance": 0.35, "attack_damage": 10.0,
		"attack_range": 1.8, "attack_interval": 1.0, "vision_range": 12.0, "max_level": 10.0,
		"base_xp_to_level": 100.0, "xp_growth_multiplier": 1.35,
	})
	_check_non_negative(validator, report, record, prefix, ["command_aura_radius", "command_aura_morale_bonus", "relic_slots", "ranged_damage", "recall_cost_gold", "recall_cost_food"], {
		"command_aura_radius": 6.0, "command_aura_morale_bonus": 8.0, "relic_slots": 3.0,
		"recall_cost_gold": 150.0, "recall_cost_food": 100.0,
	})
	var aura_multiplier: float = _number(record, "command_aura_damage_multiplier", 1.05)
	if not is_finite(aura_multiplier) or aura_multiplier < 1.0:
		_add(validator, report, "error", "invalid_hero_aura", "%s command_aura_damage_multiplier must be finite and at least 1.0" % prefix, path)
	var damage_type: String = _text(record, "damage_type")
	if damage_type.is_empty():
		damage_type = "slash"
	if not _in_list(UnitDefinition.VALID_DAMAGE_TYPES, damage_type):
		_add(validator, report, "error", "invalid_hero_damage_type", "%s damage_type '%s' is not one of %s" % [prefix, damage_type, str(UnitDefinition.VALID_DAMAGE_TYPES)], path)
	var armor_type: String = _text(record, "armor_type")
	if armor_type.is_empty():
		armor_type = "heavy"
	if not _in_list(UnitDefinition.VALID_ARMOR_TYPES, armor_type):
		_add(validator, report, "error", "invalid_hero_armor_type", "%s armor_type '%s' is not one of %s" % [prefix, armor_type, str(UnitDefinition.VALID_ARMOR_TYPES)], path)
	var model_text: String = _text(record, "model_key")
	if not model_text.is_empty() and not model_text.begins_with("hero."):
		_add(validator, report, "error", "invalid_hero_model_key", "%s model_key must be empty or start with 'hero.' (got '%s')" % [prefix, model_text], path)
	_validate_hero_ranged(validator, report, record, prefix)
	_validate_unique_id_field(validator, report, record, prefix, "ability_ids")
	_validate_unique_id_field(validator, report, record, prefix, "starting_relic_ids")


func _validate_hero_ranged(validator: Object, report: Dictionary, record: Dictionary, prefix: String) -> void:
	var path: String = String(record["path"])
	var ranged_damage: float = _number(record, "ranged_damage", 0.0)
	if not is_finite(ranged_damage) or ranged_damage < 0.0:
		_add(validator, report, "error", "invalid_hero_ranged", "%s ranged_damage must be finite and non-negative" % prefix, path)
		return
	if ranged_damage <= 0.0:
		return
	if _number(record, "ranged_range", 0.0) <= 0.0:
		_add(validator, report, "error", "invalid_hero_ranged", "%s ranged_range must be greater than zero when ranged_damage is enabled" % prefix, path)
	if _number(record, "ranged_interval", 1.0) <= 0.0:
		_add(validator, report, "error", "invalid_hero_ranged", "%s ranged_interval must be greater than zero when ranged_damage is enabled" % prefix, path)
	if _number(record, "ranged_projectile_speed", 30.0) <= 0.0:
		_add(validator, report, "error", "invalid_hero_ranged", "%s ranged_projectile_speed must be greater than zero when ranged_damage is enabled" % prefix, path)
	_check_range(validator, report, record, prefix, "ranged_aim_cone_degrees", _number(record, "ranged_aim_cone_degrees", 14.0), 0.01, 180.0)
	var ranged_type: String = _text(record, "ranged_damage_type")
	if ranged_type.is_empty():
		ranged_type = "pierce"
	if not _in_list(UnitDefinition.VALID_DAMAGE_TYPES, ranged_type):
		_add(validator, report, "error", "invalid_hero_ranged", "%s ranged_damage_type '%s' is not one of %s" % [prefix, ranged_type, str(UnitDefinition.VALID_DAMAGE_TYPES)], path)
	var projectile_kind: String = _text(record, "ranged_projectile_kind")
	if projectile_kind.is_empty():
		projectile_kind = "arrow"
	if not _in_list(SkirmishHeroRangedRules.VALID_PROJECTILE_KINDS, projectile_kind):
		_add(validator, report, "error", "invalid_hero_ranged", "%s ranged_projectile_kind '%s' is not one of %s" % [prefix, projectile_kind, str(SkirmishHeroRangedRules.VALID_PROJECTILE_KINDS)], path)


func _validate_unique_id_field(validator: Object, report: Dictionary, record: Dictionary, prefix: String, field_name: String) -> void:
	var seen: Dictionary = {}
	var raw_value: Variant = _field(record, field_name)
	if not (raw_value is Array or raw_value is PackedStringArray):
		return
	for raw_item: Variant in raw_value:
		var item_text: String = String(raw_item).strip_edges() if raw_item != null else ""
		if item_text.is_empty():
			_add(validator, report, "error", "empty_id_entry", "%s %s must not contain empty ids" % [prefix, field_name], String(record["path"]))
			continue
		if seen.has(item_text):
			_add(validator, report, "error", "duplicate_id_entry", "%s %s contains duplicate id '%s'" % [prefix, field_name, item_text], String(record["path"]))
		seen[item_text] = true


# --- Maps -------------------------------------------------------------------

func _validate_map(validator: Object, report: Dictionary, record: Dictionary) -> void:
	var prefix: String = "map '%s'" % String(record["id"])
	var path: String = String(record["path"])
	_check_required_text(validator, report, record, prefix, ["display_name"])
	var ground_size: Vector2 = _vec2(_field(record, "ground_size"), Vector2(48.0, 44.0))
	if ground_size.x <= 0.0 or ground_size.y <= 0.0:
		_add(validator, report, "error", "invalid_map_ground", "%s ground_size must be positive on both axes (got %s)" % [prefix, str(ground_size)], path)
		ground_size = Vector2(48.0, 44.0)
	var ground_rect: Rect2 = Rect2(-ground_size * 0.5, ground_size)
	var subdivisions: float = _number(record, "terrain_subdivisions", 16.0)
	if subdivisions < 2.0:
		_add(validator, report, "error", "invalid_map_subdivisions", "%s terrain_subdivisions must be at least 2 (got %s)" % [prefix, str(subdivisions)], path)
	_check_non_negative(validator, report, record, prefix, ["terrain_hill_height"], {"terrain_hill_height": 1.5})
	var bounds_value: Variant = _field(record, "playable_bounds")
	var bounds: Rect2 = bounds_value as Rect2 if bounds_value is Rect2 else Rect2(-22.0, -19.0, 44.0, 38.0)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		_add(validator, report, "error", "invalid_map_bounds", "%s playable_bounds must have a positive size" % prefix, path)
	elif not ground_rect.encloses(bounds):
		_add(validator, report, "error", "map_bounds_outside_ground", "%s playable_bounds must stay inside ground_size" % prefix, path)
	var spawn_value: Variant = _field(record, "spawn_position")
	var spawn_position: Vector3 = spawn_value as Vector3 if spawn_value is Vector3 else Vector3(-8.0, 0.0, -6.0)
	if not bounds.has_point(Vector2(spawn_position.x, spawn_position.z)):
		_add(validator, report, "error", "map_spawn_outside_bounds", "%s spawn_position must be inside playable_bounds" % prefix, path)
	var size_id: String = _text(record, "map_size_id")
	if size_id.is_empty():
		size_id = "duel"
	if not MapSizePreset.is_valid_size_id(StringName(size_id)):
		_add(validator, report, "error", "unknown_map_size_id", "%s map_size_id '%s' is not a known map size preset" % [prefix, size_id], path)
	var type_id: String = _text(record, "map_type_id")
	if type_id.is_empty():
		type_id = "mainland"
	if not _in_list(MapArchetypeRegistry.get_ids(), type_id):
		_add(validator, report, "error", "unknown_map_type_id", "%s map_type_id '%s' is not a known map archetype" % [prefix, type_id], path)
	var capacity: float = _number(record, "player_capacity", 2.0)
	if capacity < 2.0 or capacity > 8.0:
		_add(validator, report, "error", "invalid_map_capacity", "%s player_capacity must be within 2..8 (got %s)" % [prefix, str(capacity)], path)
	var biome: String = _text(record, "biome")
	if biome.is_empty():
		biome = "meadow"
	if not _in_list(MapDefinition.BIOME_IDS, biome):
		_add(validator, report, "error", "invalid_map_biome", "%s biome '%s' is not one of %s" % [prefix, biome, str(MapDefinition.BIOME_IDS)], path)
	_check_positive(validator, report, record, prefix, ["nav_agent_radius", "nav_agent_height", "nav_cell_size", "nav_cell_height", "river_width", "ford_radius", "ridge_radius", "land_elevation"], {
		"nav_agent_radius": 0.75, "nav_agent_height": 2.0, "nav_cell_size": 0.25, "nav_cell_height": 0.25,
		"river_width": 3.0, "ford_radius": 1.8, "ridge_radius": 3.2, "land_elevation": 0.35,
	})
	_check_non_negative(validator, report, record, prefix, ["water_radius", "water_depth", "river_depth", "ridge_height"], {"water_depth": 0.65, "river_depth": 0.5, "ridge_height": 1.9})
	_validate_map_points(validator, report, record, prefix, ground_rect, bounds)
	_validate_map_lists(validator, report, record, prefix, ground_rect, bounds)


func _validate_map_points(validator: Object, report: Dictionary, record: Dictionary, prefix: String, ground_rect: Rect2, bounds: Rect2) -> void:
	var path: String = String(record["path"])
	var water_radius: float = _number(record, "water_radius", 0.0)
	if water_radius > 0.0:
		var water_center: Vector2 = _vec2(_field(record, "water_center"), Vector2.ZERO)
		if not ground_rect.has_point(water_center):
			_add(validator, report, "error", "map_point_outside_ground", "%s water_center must be inside ground_size when water_radius is positive" % prefix, path)
	var river_points: Array = _vec2_list(_field(record, "river_points"))
	if river_points.size() == 1:
		_add(validator, report, "error", "invalid_map_river", "%s river_points needs at least 2 points when present" % prefix, path)
	for point: Vector2 in _points_in(river_points, _vec2_list(_field(record, "ford_points")) + _vec2_list(_field(record, "ridge_centers")) + _vec2_list(_field(record, "pass_points"))):
		if not ground_rect.has_point(point):
			_add(validator, report, "error", "map_point_outside_ground", "%s layout points must stay inside ground_size" % prefix, path)
			break
	var opposing_raw: Variant = _field(record, "opposing_spawn")
	if opposing_raw is Vector3:
		var opposing_spawn: Vector3 = opposing_raw as Vector3
		if opposing_spawn != Vector3.ZERO and not bounds.has_point(Vector2(opposing_spawn.x, opposing_spawn.z)):
			_add(validator, report, "error", "map_spawn_outside_bounds", "%s opposing_spawn must be inside playable_bounds when set" % prefix, path)
	for raw_center: Vector2 in _vec2_list(_field(record, "extra_water_centers")):
		if not ground_rect.has_point(raw_center):
			_add(validator, report, "error", "map_point_outside_ground", "%s extra_water_centers must stay inside ground_size" % prefix, path)
			break
	for raw_center: Vector2 in _vec2_list(_field(record, "land_centers")):
		if not bounds.has_point(raw_center):
			_add(validator, report, "error", "map_point_outside_bounds", "%s land_centers must stay inside playable_bounds" % prefix, path)
			break


func _validate_map_lists(validator: Object, report: Dictionary, record: Dictionary, prefix: String, _ground_rect: Rect2, bounds: Rect2) -> void:
	var path: String = String(record["path"])
	var spawn_points: Array = _vec2_list(_field(record, "spawn_points"))
	if spawn_points.size() == 1:
		_add(validator, report, "error", "invalid_map_spawns", "%s spawn_points needs at least 2 entries when present" % prefix, path)
	for index: int in range(spawn_points.size()):
		var point: Vector2 = spawn_points[index]
		if not is_finite(point.x) or not is_finite(point.y):
			_add(validator, report, "error", "invalid_map_spawns", "%s spawn_points must be finite" % prefix, path)
			break
		if not bounds.has_point(point):
			_add(validator, report, "error", "map_spawn_outside_bounds", "%s spawn_points must stay inside playable_bounds" % prefix, path)
			break
		for other_index: int in range(index + 1, spawn_points.size()):
			if point.distance_to(spawn_points[other_index]) < 8.0 - 0.0001:
				_add(validator, report, "error", "map_spawns_too_close", "%s spawn_points must be at least 8 m apart" % prefix, path)
				break
	_check_parallel_lengths(validator, report, record, prefix, "extra_water_centers", "extra_water_radii", "extra_water_radii must match extra_water_centers length")
	_check_parallel_lengths(validator, report, record, prefix, "land_centers", "land_radii", "land_radii must match land_centers length")
	_check_parallel_lengths(validator, report, record, prefix, "forest_centers", "forest_radii", "forest_radii must be empty or match forest_centers length")
	var forest_centers: Array = _vec2_list(_field(record, "forest_centers"))
	for center: Vector2 in forest_centers:
		if not bounds.has_point(center):
			_add(validator, report, "error", "map_point_outside_bounds", "%s forest_centers must stay inside playable_bounds" % prefix, path)
			break
	for radius: float in _float_list(_field(record, "forest_radii")):
		if radius < MapDefinition.MIN_FOREST_RADIUS or radius > MapDefinition.MAX_FOREST_RADIUS:
			_add(validator, report, "error", "invalid_map_forest_radius", "%s forest radius must be within %.1f..%.1f" % [prefix, MapDefinition.MIN_FOREST_RADIUS, MapDefinition.MAX_FOREST_RADIUS], path)
			break
	for radius: float in _float_list(_field(record, "extra_water_radii")):
		if radius <= 0.0 or radius > 30.0:
			_add(validator, report, "error", "invalid_map_pond_radius", "%s extra_water_radii must be within 0..30" % prefix, path)
			break
	for radius: float in _float_list(_field(record, "land_radii")):
		if radius < 1.0 or radius > 120.0:
			_add(validator, report, "error", "invalid_map_land_radius", "%s land_radii must be within 1..120" % prefix, path)
			break


func _check_parallel_lengths(validator: Object, report: Dictionary, record: Dictionary, prefix: String, first_field: String, second_field: String, message: String) -> void:
	var first_value: Variant = _field(record, first_field)
	var second_value: Variant = _field(record, second_field)
	if first_value == null or second_value == null:
		return
	var first_size: int = (first_value as Array).size() if (first_value is Array or first_value is PackedVector2Array) else 0
	var second_size: int = (second_value as Array).size() if (second_value is Array or second_value is PackedFloat32Array) else 0
	var second_missing: bool = second_size == 0 and first_size > 0 and second_field.begins_with("forest_")
	if first_size != second_size and not second_missing:
		_add(validator, report, "error", "map_list_length_mismatch", "%s %s" % [prefix, message], String(record["path"]))


func _validate_territory_site(validator: Object, report: Dictionary, record: Dictionary, capture_script: Script) -> void:
	var prefix: String = "territory site '%s'" % String(record["id"])
	var path: String = String(record["path"])
	if String(record["id"]).is_empty():
		_add(validator, report, "error", "missing_id", "%s has an empty capture site id" % prefix, path)
	_check_required_text(validator, report, record, prefix, ["display_name"])
	if String(record["id"]).is_empty() and capture_script == null:
		_add(validator, report, "warning", "territory_definition_pending", "territory folder has no CaptureSiteDefinition script yet; only generic checks applied", path)
	for raw_field: Variant in _numeric_fields(record):
		var field_name: String = String(raw_field)
		if field_name.ends_with("_cost") or field_name.ends_with("_costs"):
			continue
		var value: float = _number(record, field_name, 0.0)
		if not is_finite(value) or value < 0.0:
			_add(validator, report, "error", "negative_value", "%s %s must be finite and non-negative (got %s)" % [prefix, field_name, str(value)], path)


func _numeric_fields(record: Dictionary) -> Array[String]:
	var fields: Array[String] = []
	var target: Variant = record["target"]
	if target is Dictionary:
		for raw_key: Variant in (target as Dictionary).keys():
			var key: String = String(raw_key)
			var value: Variant = (target as Dictionary)[raw_key]
			if value is int or value is float:
				fields.append(key)
	elif target is Object:
		for info: Dictionary in (target as Object).get_property_list():
			if int(info.get("type", 0)) == TYPE_INT or int(info.get("type", 0)) == TYPE_FLOAT:
				fields.append(String(info.get("name", "")))
	fields.sort()
	return fields


func _points_in(first: Array, second: Array) -> Array:
	var result: Array = []
	for point: Variant in first:
		result.append(point)
	for point: Variant in second:
		result.append(point)
	return result


func _vec2(value: Variant, default_value: Vector2) -> Vector2:
	if value is Vector2:
		return value as Vector2
	return default_value


func _vec2_list(value: Variant) -> Array:
	if value is PackedVector2Array:
		return Array(value as PackedVector2Array)
	if value is Array:
		return value as Array
	return []


func _float_list(value: Variant) -> Array:
	if value is PackedFloat32Array:
		return Array(value as PackedFloat32Array)
	if value is Array:
		return value as Array
	return []
