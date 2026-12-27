extends "res://tests/framework/test_case.gd"
## Fixture tests for tools/content_validator.gd (ContentValidator).

const ValidatorScript: GDScript = preload("res://tools/content_validator.gd")


class FixtureTech extends Resource:
	var tech_id: StringName = &""
	var display_name: String = "Fixture Tech"
	var prerequisite_techs: Array[StringName] = []
	var required_techs: Array[StringName] = []
	var required_building: StringName = &""
	var model_key: StringName = &""
	var icon_path: String = ""
	func validate() -> PackedStringArray:
		return PackedStringArray()


class FixtureLegacyTech extends Resource:
	var tech_id: StringName = &""
	var display_name: String = "Legacy Fixture Tech"
	var prerequisites: Array[StringName] = []
	func validate() -> PackedStringArray:
		return PackedStringArray()


class FixtureUnit extends Resource:
	var unit_id: StringName = &""
	var display_name: String = "Fixture Unit"
	var model_key: StringName = &"unit.swordsman"
	var icon_path: String = ""
	func validate() -> PackedStringArray:
		return PackedStringArray()


func _validator() -> RefCounted:
	return ValidatorScript.new()


func _tech(id: String, prereqs: Array = [], extra: Dictionary = {}) -> Dictionary:
	var record: Dictionary = {
		"kind": "technology", "tech_id": id, "display_name": id,
		"prerequisite_techs": prereqs,
	}
	for key: Variant in extra.keys():
		record[key] = extra[key]
	return record


func _has_error(report: Dictionary, needle: String) -> bool:
	for message: Variant in report.get("errors", []):
		if String(message).contains(needle):
			return true
	return false


func _has_warning(report: Dictionary, needle: String) -> bool:
	for message: Variant in report.get("warnings", []):
		if String(message).contains(needle):
			return true
	return false


func test_clean_fixture_set_passes() -> void:
	var validator: RefCounted = _validator()
	var resources: Array = [
		{"kind": "unit", "unit_id": "unit.a", "model_key": "unit.swordsman", "path": "res://data/units/a.tres"},
		{"kind": "building", "building_id": "building.b", "model_key": "building.barracks", "trains": ["unit.a"], "path": "res://data/buildings/b.tres"},
		_tech("tech.t", [], {"required_building": "building.b", "path": "res://data/technologies/t.tres"}),
		{"kind": "age", "age_id": "age.one", "unlocked_units": ["unit.a"], "unlocked_buildings": ["building.b"], "unlocked_technologies": ["tech.t"], "path": "res://data/ages/one.tres"},
	]
	var registry: Array = [
		{"name": "UNIT_FILES", "source": "fixture", "kind": "unit", "entries": {"unit.a": "res://data/units/a.tres"}},
		{"name": "BUILDING_FILES", "source": "fixture", "kind": "building", "entries": {"building.b": "res://data/buildings/b.tres"}},
		{"name": "TECHNOLOGY_FILES", "source": "fixture", "kind": "technology", "entries": {"tech.t": "res://data/technologies/t.tres"}},
	]
	registry.append({"name": "AGE_FILES", "source": "fixture", "kind": "age", "entries": {"age.one": "res://data/ages/one.tres"}})
	var report: Dictionary = validator.call("validate_loaded", resources, registry)
	assert_true(bool(report["ok"]), "clean set must pass: %s" % str(report["errors"]))
	assert_eq(int(report["counts"]["errors"]), 0)
	assert_eq(report["by_kind"].get("unit", 0), 1)
	assert_eq(report["by_kind"].get("technology", 0), 1)


func test_duplicate_ids_are_errors() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "unit", "unit_id": "unit.dup", "path": "res://data/units/a.tres"},
		{"kind": "unit", "unit_id": "unit.dup", "path": "res://data/units/b.tres"},
	])
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "duplicate id 'unit.dup'"), str(report["errors"]))


func test_validate_errors_missing_icon_and_unknown_model_key() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "unit", "unit_id": "unit.a", "model_key": "unit.not_a_real_model", "validate_errors": ["display_name must not be empty."]},
		{"kind": "unit", "unit_id": "unit.b", "model_key": "unit.swordsman", "icon_path": "res://assets/icons/does_not_exist.png"},
		{"kind": "unit", "unit_id": "unit.c", "model_key": "unit.swordsman", "icon_path": "res://project.godot"},
	])
	assert_true(_has_error(report, "validate(): display_name"), "validate() errors surface")
	assert_true(_has_error(report, "display_name must not be empty"), str(report["errors"]))
	assert_true(_has_error(report, "unknown to PlaceholderModelFactory"), str(report["errors"]))
	assert_true(_has_error(report, "unit.not_a_real_model"), str(report["errors"]))
	assert_true(_has_error(report, "icon_path points to missing file"), str(report["errors"]))
	assert_false(_has_error(report, "res://project.godot"), "existing icon file must not be flagged")


func test_canonical_and_legacy_prerequisite_cycle_detected() -> void:
	var validator: RefCounted = _validator()
	var canonical: Dictionary = validator.call("validate_loaded", [
		_tech("tech.a", ["tech.b"]), _tech("tech.b", ["tech.c"]), _tech("tech.c", ["tech.a"]),
	])
	assert_false(bool(canonical["ok"]))
	assert_true(_has_error(canonical, "cyclic tech prerequisites"), str(canonical["errors"]))
	assert_true(_has_error(canonical, "tech.a -> tech.b -> tech.c -> tech.a"), str(canonical["errors"]))
	var legacy: Dictionary = validator.call("validate_loaded", [
		{"kind": "technology", "tech_id": "tech.x", "prerequisites": ["tech.y"]},
		{"kind": "technology", "tech_id": "tech.y", "prerequisites": ["tech.x"]},
	])
	assert_true(_has_error(legacy, "cyclic tech prerequisites"), str(legacy["errors"]))
	var self_cycle: Dictionary = validator.call("validate_loaded", [_tech("tech.self", ["tech.self"])])
	assert_true(_has_error(self_cycle, "cyclic tech prerequisites"), str(self_cycle["errors"]))


func test_accessors_work_on_real_resource_instances() -> void:
	var validator: RefCounted = _validator()
	var legacy: FixtureLegacyTech = FixtureLegacyTech.new()
	legacy.tech_id = &"tech.legacy_a"
	legacy.prerequisites = [&"tech.legacy_b"] as Array[StringName]
	var legacy_b: FixtureLegacyTech = FixtureLegacyTech.new()
	legacy_b.tech_id = &"tech.legacy_b"
	legacy_b.prerequisites = [&"tech.legacy_a"] as Array[StringName]
	var unit: FixtureUnit = FixtureUnit.new()
	unit.unit_id = &"unit.real_fixture"
	var report: Dictionary = validator.call("validate_loaded", [legacy, legacy_b, unit])
	assert_true(_has_error(report, "cyclic tech prerequisites"), "legacy accessor cycle found: %s" % str(report["errors"]))
	assert_eq(int(report["by_kind"].get("unit", 0)), 1)
	assert_false(_has_error(report, "unknown to PlaceholderModelFactory"), "known model_key on Resource must pass")


func test_unknown_references_and_building_trains() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "technology", "tech_id": "tech.a", "prerequisite_techs": ["tech.missing"], "required_techs": ["tech.missing2"], "required_building": "building.missing"},
		{"kind": "building", "building_id": "building.b", "trains": ["unit.missing"], "upgrades_to": "building.missing"},
		{"kind": "age", "age_id": "age.one", "required_buildings": ["building.missing"], "unlocked_units": [], "unlocked_buildings": [], "unlocked_technologies": []},
	])
	assert_true(_has_error(report, "requires unknown tech 'tech.missing'"), str(report["errors"]))
	assert_true(_has_error(report, "tech.missing2"), str(report["errors"]))
	assert_true(_has_error(report, "requires unknown building 'building.missing'"), str(report["errors"]))
	assert_true(_has_error(report, "trains unknown unit 'unit.missing'"), str(report["errors"]))
	assert_true(_has_error(report, "upgrades_to unknown building"), str(report["errors"]))
	assert_true(_has_error(report, "requires unknown building 'building.missing'"), str(report["errors"]))


func test_age_host_building_reference_and_unlock_order() -> void:
	var unknown_report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "building", "building_id": "building.b", "path": "res://data/buildings/b.tres"},
		{
			"kind": "age", "age_id": "age.one", "order": 1,
			"host_building_id": "building.ghost",
			"unlocked_units": [], "unlocked_buildings": ["building.b"], "unlocked_technologies": [],
			"path": "res://data/ages/one.tres",
		},
	])
	assert_false(bool(unknown_report["ok"]))
	assert_true(_has_error(unknown_report, "age 'age.one' host_building_id requires unknown building 'building.ghost'"), str(unknown_report["errors"]))
	var late_report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "building", "building_id": "building.late", "path": "res://data/buildings/late.tres"},
		_tech("tech.t", [], {"required_building": "building.late", "path": "res://data/technologies/t.tres"}),
		{
			"kind": "age", "age_id": "age.one", "order": 1,
			"unlocked_units": [], "unlocked_buildings": [], "unlocked_technologies": ["tech.t"],
			"path": "res://data/ages/one.tres",
		},
		{
			"kind": "age", "age_id": "age.two", "order": 2,
			"unlocked_units": [], "unlocked_buildings": ["building.late"], "unlocked_technologies": [],
			"path": "res://data/ages/two.tres",
		},
	])
	assert_false(bool(late_report["ok"]))
	assert_true(_has_error(late_report, "host building 'building.late' unlocks in age 'age.two' later than the technology's age 'age.one'"), str(late_report["errors"]))
	var same_age_report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "building", "building_id": "building.same", "path": "res://data/buildings/same.tres"},
		_tech("tech.same", [], {"required_building": "building.same", "path": "res://data/technologies/same.tres"}),
		{
			"kind": "age", "age_id": "age.one", "order": 1,
			"host_building_id": "building.same",
			"unlocked_units": [], "unlocked_buildings": ["building.same"], "unlocked_technologies": ["tech.same"],
			"path": "res://data/ages/one.tres",
		},
	])
	assert_true(bool(same_age_report["ok"]), "same-age host is valid: %s" % str(same_age_report["errors"]))


func test_ai_profile_priorities_reference_existing_ids() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "ai_profile", "profile_id": "ai_profile.test", "preferred_units": ["unit.ghost"], "train_priorities": ["unit.a"], "preferred_buildings": ["building.ghost"], "build_priorities": ["building.b"]},
		{"kind": "unit", "unit_id": "unit.a"},
		{"kind": "building", "building_id": "building.b"},
	])
	assert_true(_has_error(report, "preferred_units references unknown unit 'unit.ghost'"), str(report["errors"]))
	assert_true(_has_error(report, "preferred_buildings references unknown building 'building.ghost'"), str(report["errors"]))
	assert_false(_has_error(report, "unknown unit 'unit.a'"), "known priority ids pass")
	assert_false(_has_error(report, "unknown building 'building.b'"), "known priority ids pass")


func test_age_unlock_coverage_and_duplicates() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "unit", "unit_id": "unit.a"},
		{"kind": "unit", "unit_id": "unit.orphan"},
		{"kind": "building", "building_id": "building.b"},
		{"kind": "technology", "tech_id": "tech.t"},
		{"kind": "age", "age_id": "age.one", "unlocked_units": ["unit.a", "unit.ghost"], "unlocked_buildings": ["building.b"], "unlocked_technologies": ["tech.t"]},
		{"kind": "age", "age_id": "age.two", "unlocked_units": ["unit.a"], "unlocked_buildings": [], "unlocked_technologies": []},
	])
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "unit 'unit.orphan' is not unlocked by any age"), str(report["errors"]))
	assert_true(_has_error(report, "unlocks unknown unit 'unit.ghost'"), str(report["errors"]))
	assert_true(_has_error(report, "unlocked by both 'age.one' and 'age.two'"), str(report["errors"]))
	# Without any age definitions, coverage is not enforced (partial fixtures).
	var no_ages: Dictionary = _validator().call("validate_loaded", [{"kind": "unit", "unit_id": "unit.a"}])
	assert_true(bool(no_ages["ok"]), str(no_ages["errors"]))


func test_registry_mismatches_and_unknown_folder() -> void:
	var resources: Array = [
		{"kind": "unit", "unit_id": "unit.a", "path": "res://data/units/a.tres"},
		{"kind": "unit", "unit_id": "unit.unregistered", "path": "res://data/units/extra.tres"},
		{"kind": "weather", "weather_id": "weather.rain", "display_name": "Rain", "path": "res://data/unknown_expansion/rain.tres"},
	]
	var registry: Array = [
		{"name": "UNIT_FILES", "source": "fixture://registry.gd", "kind": "unit", "entries": {
			"unit.a": "res://data/units/a.tres",
			"unit.ghost": "res://data/units/ghost.tres",
			"unit.wrong_key": "res://data/units/a.tres",
		}},
	]
	var report: Dictionary = _validator().call("validate_loaded", resources, registry)
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "points to missing or unloadable file"), str(report["errors"]))
	assert_true(_has_error(report, "unit.ghost"), str(report["errors"]))
	assert_true(_has_error(report, "whose declared id is 'unit.a'"), str(report["errors"]))
	assert_true(_has_error(report, "is not registered in any registry"), str(report["errors"]))
	assert_true(_has_error(report, "res://data/units/extra.tres"), str(report["errors"]))
	assert_true(_has_warning(report, "is not covered by any registry"), "unknown folders warn, not error: %s" % str(report["warnings"]))
	assert_true(_has_warning(report, "res://data/unknown_expansion"), str(report["warnings"]))
	assert_false(_has_error(report, "res://data/unknown_expansion/rain.tres"), "new expansion folder is not an error")


func test_kind_folder_mismatch_and_missing_id() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "building", "building_id": "building.b", "path": "res://data/units/b.tres"},
		{"kind": "unit", "unit_id": "", "path": "res://data/units/empty.tres"},
	])
	assert_true(_has_error(report, "stored in folder 'units'"), str(report["errors"]))
	assert_true(_has_error(report, "empty id"), str(report["errors"]))


func test_scan_all_detects_broken_ext_resource_file() -> void:
	var fixture_dir: String = "user://agent7_validator_fixture"
	DirAccess.make_dir_recursive_absolute(fixture_dir)
	var broken_path: String = "%s/broken.tres" % fixture_dir
	var file: FileAccess = FileAccess.open(broken_path, FileAccess.WRITE)
	assert_not_null(file, "fixture file writable")
	if file != null:
		file.store_string("[gd_resource type=\"Resource\" load_steps=2 format=3]\n\n[ext_resource type=\"Script\" path=\"res://scripts/domain/content/missing_script_xyz.gd\" id=\"1_x\"]\n\n[resource]\nscript = ExtResource(\"1_x\")\n")
		file.close()
	var report: Dictionary = _validator().call("validate_all", fixture_dir)
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "ext_resource path does not exist"), str(report["errors"]))
	assert_true(_has_error(report, "missing_script_xyz.gd"), str(report["errors"]))
	assert_true(_has_error(report, "load() returned null"), str(report["errors"]))
	DirAccess.remove_absolute(broken_path)
	DirAccess.remove_absolute(fixture_dir)


func _wrapped(kind: String, fields: Dictionary, path: String = "") -> Dictionary:
	return {"kind": kind, "resource": fields, "path": path if path != "" else "fixture://%s" % kind}


func _ability_fixture(overrides: Dictionary = {}) -> Dictionary:
	var fields: Dictionary = {
		"ability_id": "ability.clean", "display_name": "Clean Ability", "kind": "active",
		"target_type": "area", "target_filter": "allies", "effect_id": "morale",
		"radius": 5.0, "cooldown": 12.0, "duration": 4.0, "tick_interval": 0.0,
		"morale_delta": 15.0, "damage_multiplier": 1.0, "damage_taken_multiplier": 1.0,
		"move_speed_multiplier": 1.0,
	}
	for key: Variant in overrides.keys():
		fields[key] = overrides[key]
	return _wrapped("ability", fields, "res://data/abilities/clean.tres")


func _relic_fixture(overrides: Dictionary = {}) -> Dictionary:
	var fields: Dictionary = {
		"relic_id": "relic.clean", "display_name": "Clean Relic",
		"acquisition": "temple", "bonuses": {"armor_multiplier": 0.1},
	}
	for key: Variant in overrides.keys():
		fields[key] = overrides[key]
	return _wrapped("relic", fields, "res://data/relics/clean.tres")


func _weather_fixture(overrides: Dictionary = {}) -> Dictionary:
	var fields: Dictionary = {
		"weather_id": "weather.clean", "display_name": "Clean Weather",
		"category": "weather", "duration_seconds": 30.0, "weight": 1.0, "season_order": 0,
	}
	for key: Variant in overrides.keys():
		fields[key] = overrides[key]
	return _wrapped("weather", fields, "res://data/weather/clean.tres")


func test_clean_semantic_fixtures_pass() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		_ability_fixture(),
		_relic_fixture(),
		_weather_fixture(),
		_weather_fixture({"weather_id": "season.clean", "category": "season", "season_order": 0, "duration_seconds": 0.0, "weight": 0.0}),
		{"kind": "event", "event_id": "event.clean", "display_name": "Clean Event", "event_kind": "storm",
			"duration_seconds": 30.0, "cooldown_seconds": 10.0, "min_start_seconds": 5.0, "weight": 1.0,
			"spawn_radius": 0.0, "effects": {"move_speed_multiplier": 0.9}},
		{"kind": "hero", "hero_id": "hero.clean", "display_name": "Clean Hero", "hero_class": "knight",
			"ranged_damage": 20.0, "ranged_range": 14.0, "ranged_interval": 1.2,
			"ranged_projectile_speed": 30.0, "ranged_aim_cone_degrees": 10.0,
			"ranged_damage_type": "pierce", "ranged_projectile_kind": "arrow"},
		{"kind": "map", "map_id": "map.clean", "display_name": "Clean Map",
			"ground_size": Vector2(72.0, 66.0), "playable_bounds": Rect2(-32.0, -29.0, 64.0, 58.0),
			"spawn_position": Vector3(-10.0, 0.0, -10.0), "map_size_id": "duel", "map_type_id": "mainland",
			"player_capacity": 2, "biome": "meadow",
			"spawn_points": [Vector2(-10.0, -10.0), Vector2(10.0, 10.0)]},
		{"kind": "ai_profile", "profile_id": "ai_profile.clean", "display_name": "Clean AI",
			"aggression": 0.5, "attack_timings": [60.0, 180.0], "target_workers": 4, "max_ships": 1},
	])
	assert_true(bool(report["ok"]), "clean semantic fixtures pass: %s" % str(report["errors"]))


func test_broken_ability_fixtures_fail() -> void:
	var negative: Dictionary = _validator().call("validate_loaded", [_ability_fixture({"cooldown": -3.0, "radius": -1.0})])
	assert_false(bool(negative["ok"]))
	assert_true(_has_error(negative, "cooldown must be finite and non-negative"), str(negative["errors"]))
	assert_true(_has_error(negative, "radius must be finite and non-negative"), str(negative["errors"]))
	var bad_enum: Dictionary = _validator().call("validate_loaded", [_ability_fixture({"kind": "ultimate", "effect_id": "teleport", "target_type": "planet"})])
	assert_true(_has_error(bad_enum, "kind 'ultimate' is not one of"), str(bad_enum["errors"]))
	assert_true(_has_error(bad_enum, "effect_id 'teleport' is not one of"), str(bad_enum["errors"]))
	assert_true(_has_error(bad_enum, "target_type 'planet' is not one of"), str(bad_enum["errors"]))
	var empty_effect: Dictionary = _validator().call("validate_loaded", [_ability_fixture({"morale_delta": 0.0, "radius": 0.0, "target_type": "self"})])
	assert_true(_has_error(empty_effect, "must define at least one effect"), str(empty_effect["errors"]))
	var aura: Dictionary = _validator().call("validate_loaded", [_ability_fixture({"kind": "aura", "tick_interval": 0.0, "radius": 0.0})])
	assert_true(_has_error(aura, "aura needs a positive radius"), str(aura["errors"]))
	assert_true(_has_error(aura, "aura needs a positive tick_interval"), str(aura["errors"]))


func test_broken_relic_fixtures_fail() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		_relic_fixture({"relic_id": "relic.neg", "bonuses": {"armor_multiplier": -0.2}}),
		_relic_fixture({"relic_id": "relic.unknown_key", "bonuses": {"flight_speed": 0.5}}),
		_relic_fixture({"relic_id": "relic.empty", "bonuses": {}}),
		_relic_fixture({"relic_id": "relic.bad_acq", "acquisition": "shop"}),
		_relic_fixture({"relic_id": "relic.huge", "bonuses": {"move_speed_multiplier": 9.0}}),
	])
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "bonuses['armor_multiplier'] must be finite and greater than zero"), str(report["errors"]))
	assert_true(_has_error(report, "unknown key 'flight_speed'"), str(report["errors"]))
	assert_true(_has_error(report, "bonuses must not be empty"), str(report["errors"]))
	assert_true(_has_error(report, "acquisition 'shop' is not one of"), str(report["errors"]))
	assert_true(_has_error(report, "exceeds"), str(report["errors"]))


func test_broken_weather_and_season_fixtures_fail() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		_weather_fixture({"weather_id": "weather.neg", "duration_seconds": -5.0, "weight": -1.0, "move_speed_multiplier": 9.0}),
		_weather_fixture({"weather_id": "weather.notseason", "category": "season", "duration_seconds": 0.0}),
		_weather_fixture({"weather_id": "weather.badcat", "category": "monsoon"}),
		_weather_fixture({"weather_id": "season.one", "category": "season", "duration_seconds": 0.0, "season_order": 1}),
		_weather_fixture({"weather_id": "season.two", "category": "season", "duration_seconds": 0.0, "season_order": 1}),
	])
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "duration_seconds must be finite and non-negative"), str(report["errors"]))
	assert_true(_has_error(report, "weight must be finite and non-negative"), str(report["errors"]))
	assert_true(_has_error(report, "move_speed_multiplier must be within"), str(report["errors"]))
	assert_true(_has_error(report, "weather_id must start with 'season.'"), str(report["errors"]))
	assert_true(_has_error(report, "category 'monsoon' must be 'season' or 'weather'"), str(report["errors"]))
	assert_true(_has_error(report, "reuses season_order 1"), str(report["errors"]))
	assert_false(_has_error(report, "none uses season_order 0"), "a season with order 0 exists, so no missing-zero error")
	var missing_zero: Dictionary = _validator().call("validate_loaded", [
		_weather_fixture({"weather_id": "season.only", "category": "season", "duration_seconds": 0.0, "season_order": 1}),
	])
	assert_true(_has_error(missing_zero, "none uses season_order 0"), str(missing_zero["errors"]))
	var zero_duration: Dictionary = _validator().call("validate_loaded", [_weather_fixture({"weather_id": "weather.short", "duration_seconds": 0.0})])
	assert_true(_has_error(zero_duration, "weather duration_seconds must be positive"), str(zero_duration["errors"]))


func test_broken_event_fixtures_fail() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "event", "event_id": "raid.bad_prefix", "display_name": "Bad Prefix", "event_kind": "bandit_raid",
			"duration_seconds": 30.0, "effects": {"unit_count": 2}},
		{"kind": "event", "event_id": "event.bad_kind", "display_name": "Bad Kind", "event_kind": "meteor",
			"duration_seconds": 30.0, "effects": {"unit_count": 2}},
		{"kind": "event", "event_id": "event.negative", "display_name": "Negative", "event_kind": "storm",
			"weight": -1.0, "duration_seconds": 0.0, "cooldown_seconds": -5.0, "spawn_radius": -2.0,
			"effects": {"reward_gold": -10}},
		{"kind": "event", "event_id": "event.no_effects", "display_name": "No Effects", "event_kind": "flood",
			"duration_seconds": 30.0, "effects": {}},
	])
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "event_id must start with 'event.'"), str(report["errors"]))
	assert_true(_has_error(report, "event_kind 'meteor' is not one of"), str(report["errors"]))
	assert_true(_has_error(report, "weight must be finite and non-negative"), str(report["errors"]))
	assert_true(_has_error(report, "duration_seconds must be finite and greater than zero"), str(report["errors"]))
	assert_true(_has_error(report, "cooldown_seconds must be finite and non-negative"), str(report["errors"]))
	assert_true(_has_error(report, "spawn_radius must be finite and non-negative"), str(report["errors"]))
	assert_true(_has_error(report, "effects['reward_gold'] must be finite and non-negative"), str(report["errors"]))
	assert_true(_has_error(report, "effects must not be empty"), str(report["errors"]))


func test_broken_hero_fixtures_fail() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "hero", "hero_id": "hero.bad_class", "display_name": "Bad Class", "hero_class": "wizard"},
		{"kind": "hero", "hero_id": "hero.bad_ranged", "display_name": "Bad Ranged", "hero_class": "ranger",
			"ranged_damage": 20.0, "ranged_range": 0.0, "ranged_interval": 0.0,
			"ranged_projectile_speed": -1.0, "ranged_aim_cone_degrees": 270.0,
			"ranged_damage_type": "laser", "ranged_projectile_kind": "cannonball"},
		{"kind": "hero", "hero_id": "hero.negative_ranged", "display_name": "Neg Ranged", "hero_class": "knight",
			"ranged_damage": -5.0, "ability_ids": ["ability.x", "ability.x"], "model_key": "unit.knight"},
	])
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "hero_class 'wizard' is not one of"), str(report["errors"]))
	assert_true(_has_error(report, "ranged_range must be greater than zero when ranged_damage is enabled"), str(report["errors"]))
	assert_true(_has_error(report, "ranged_interval must be greater than zero when ranged_damage is enabled"), str(report["errors"]))
	assert_true(_has_error(report, "ranged_projectile_speed must be greater than zero when ranged_damage is enabled"), str(report["errors"]))
	assert_true(_has_error(report, "ranged_aim_cone_degrees must be within"), str(report["errors"]))
	assert_true(_has_error(report, "ranged_damage_type 'laser' is not one of"), str(report["errors"]))
	assert_true(_has_error(report, "ranged_projectile_kind 'cannonball' is not one of"), str(report["errors"]))
	assert_true(_has_error(report, "ranged_damage must be finite and non-negative"), str(report["errors"]))
	assert_true(_has_error(report, "ability_ids contains duplicate id 'ability.x'"), str(report["errors"]))
	assert_true(_has_error(report, "model_key must be empty or start with 'hero.'"), str(report["errors"]))
	var melee_only: Dictionary = _validator().call("validate_loaded", [
		{"kind": "hero", "hero_id": "hero.melee", "display_name": "Melee", "hero_class": "knight", "ranged_damage": 0.0, "ranged_range": 0.0},
	])
	assert_false(_has_error(melee_only, "ranged_range"), "melee-only hero does not need a ranged profile: %s" % str(melee_only["errors"]))


func test_broken_map_fixtures_fail() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "map", "map_id": "map.bad", "display_name": "Bad Map",
			"ground_size": Vector2(40.0, 40.0), "playable_bounds": Rect2(-30.0, -30.0, 60.0, 60.0),
			"spawn_position": Vector3(35.0, 0.0, 0.0), "map_size_id": "gigantic", "map_type_id": "volcano",
			"player_capacity": 12, "biome": "lava", "water_radius": 5.0, "water_center": Vector2(50.0, 50.0),
			"spawn_points": [Vector2(-5.0, 0.0), Vector2(-4.0, 0.0)], "forest_radii": [1.0], "forest_centers": [Vector2(0.0, 0.0)],
			"extra_water_centers": [Vector2(0.0, 0.0)], "extra_water_radii": []},
		{"kind": "map", "map_id": "map.small_ground", "display_name": "Small Ground", "ground_size": Vector2(0.0, 10.0)},
	])
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "playable_bounds must stay inside ground_size"), str(report["errors"]))
	assert_true(_has_error(report, "spawn_position must be inside playable_bounds"), str(report["errors"]))
	assert_true(_has_error(report, "map_size_id 'gigantic' is not a known map size preset"), str(report["errors"]))
	assert_true(_has_error(report, "map_type_id 'volcano' is not a known map archetype"), str(report["errors"]))
	assert_true(_has_error(report, "player_capacity must be within 2..8"), str(report["errors"]))
	assert_true(_has_error(report, "biome 'lava' is not one of"), str(report["errors"]))
	assert_true(_has_error(report, "water_center must be inside ground_size"), str(report["errors"]))
	assert_true(_has_error(report, "spawn_points must be at least 8 m apart"), str(report["errors"]))
	assert_true(_has_error(report, "forest radius must be within"), str(report["errors"]))
	assert_true(_has_error(report, "extra_water_radii must match extra_water_centers length"), str(report["errors"]))
	assert_true(_has_error(report, "ground_size must be positive on both axes"), str(report["errors"]))


func test_broken_ai_profile_fixtures_fail() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		{"kind": "ai_profile", "profile_id": "ai_profile.bad", "display_name": "Bad AI",
			"aggression": 1.5, "defense": -0.1, "attack_timings": [120.0, 60.0],
			"attack_advantage_threshold": 0.0, "target_workers": 0, "max_ships": -1,
			"retreat_loss_ratio": 1.5, "defend_threat_threshold": 2.0,
			"resource_priorities": {"wood": -1.0, "unobtainium": 1.0},
			"counter_weights": {"unit.ghost": 1.2, "cavalry": 1.1},
			"build_priorities": ["building.ghost"], "train_priorities": ["unit.missing"]},
		{"kind": "building", "building_id": "building.real"},
		{"kind": "unit", "unit_id": "unit.real"},
	])
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "aggression must be within 0.0..1.0"), str(report["errors"]))
	assert_true(_has_error(report, "defense must be within 0.0..1.0"), str(report["errors"]))
	assert_true(_has_error(report, "attack_timings must be sorted ascending"), str(report["errors"]))
	assert_true(_has_error(report, "attack_advantage_threshold must be finite and greater than zero"), str(report["errors"]))
	assert_true(_has_error(report, "target_workers must be finite and greater than zero"), str(report["errors"]))
	assert_true(_has_error(report, "max_ships must be finite and non-negative"), str(report["errors"]))
	assert_true(_has_error(report, "retreat_loss_ratio must be within 0.0..1.0"), str(report["errors"]))
	assert_true(_has_error(report, "defend_threat_threshold must be within 0.0..1.0"), str(report["errors"]))
	assert_true(_has_error(report, "resource_priorities['wood'] must be finite and non-negative"), str(report["errors"]))
	assert_true(_has_error(report, "unknown resource key 'unobtainium'"), str(report["errors"]))
	assert_true(_has_error(report, "counter_weights references unknown unit 'unit.ghost'"), str(report["errors"]))
	assert_false(_has_error(report, "unknown unit 'cavalry'"), "role keys in counter_weights are allowed")
	assert_true(_has_error(report, "build_priorities references unknown building 'building.ghost'"), str(report["errors"]))
	assert_true(_has_error(report, "train_priorities references unknown unit 'unit.missing'"), str(report["errors"]))


func test_duplicate_ids_across_semantic_folders_fail() -> void:
	var report: Dictionary = _validator().call("validate_loaded", [
		_ability_fixture({"ability_id": "ability.dup"}),
		_ability_fixture({"ability_id": "ability.dup"}),
		_relic_fixture({"relic_id": "relic.dup"}),
		_relic_fixture({"relic_id": "relic.dup"}),
	])
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "duplicate id 'ability.dup'"), str(report["errors"]))
	assert_true(_has_error(report, "duplicate id 'relic.dup'"), str(report["errors"]))


func _reachability_base() -> Array:
	return [
		{"kind": "unit", "unit_id": "unit.a", "path": "res://data/units/a.tres"},
		{"kind": "unit", "unit_id": "unit.b", "path": "res://data/units/b.tres"},
		{"kind": "building", "building_id": "building.base", "trains": ["unit.a"], "path": "res://data/buildings/base.tres"},
		{"kind": "building", "building_id": "building.up", "trains": ["unit.b"], "upgrades_to": "building.top", "path": "res://data/buildings/up.tres"},
		{"kind": "building", "building_id": "building.top", "path": "res://data/buildings/top.tres"},
		{"kind": "age", "age_id": "age.one", "path": "res://data/ages/one.tres",
			"unlocked_units": ["unit.a", "unit.b"], "unlocked_buildings": ["building.base", "building.up"], "unlocked_technologies": []},
	]


func test_reachability_accepts_upgrade_chain_and_reports_unreachable() -> void:
	var clean: Dictionary = _validator().call("validate_loaded", _reachability_base())
	assert_true(bool(clean["ok"]), "upgrade-reachable building is obtainable: %s" % str(clean["errors"]))
	var broken: Array = _reachability_base()
	broken.append({"kind": "building", "building_id": "building.orphan", "path": "res://data/buildings/orphan.tres"})
	broken.append({"kind": "unit", "unit_id": "unit.untrained", "path": "res://data/units/untrained.tres"})
	broken[5]["unlocked_units"] = ["unit.a", "unit.b", "unit.untrained"]
	var report: Dictionary = _validator().call("validate_loaded", broken)
	assert_false(bool(report["ok"]))
	assert_true(_has_error(report, "building 'building.orphan' is neither unlocked by any age nor reachable through an upgrades_to chain"), str(report["errors"]))
	assert_true(_has_error(report, "unit 'unit.untrained' is not trained by any building"), str(report["errors"]))
	assert_true(_has_error(report, "building 'building.orphan' is not unlocked by any age"), "age coverage still reports orphan buildings: %s" % str(report["errors"]))
	var hidden_trainer: Array = _reachability_base()
	hidden_trainer[3]["trains"] = []
	hidden_trainer.append({"kind": "building", "building_id": "building.secret", "trains": ["unit.b"], "path": "res://data/buildings/secret.tres"})
	var trainer_report: Dictionary = _validator().call("validate_loaded", hidden_trainer)
	assert_true(_has_error(trainer_report, "unit 'unit.b' is only trained by unobtainable building(s): building.secret"), str(trainer_report["errors"]))


func test_reachability_ai_build_plan_ids() -> void:
	var clean: Dictionary = _validator().call("validate_loaded", _reachability_base(), [], {
		"ai_build_plan_ids": ["building.base", "building.top"], "ai_source": "fixture://ai.gd",
	})
	assert_true(bool(clean["ok"]), "known AI plan ids pass: %s" % str(clean["errors"]))
	assert_true(_has_warning(clean, "AI build-plan ids could not be discovered") == false)
	var broken: Dictionary = _validator().call("validate_loaded", _reachability_base(), [], {
		"ai_build_plan_ids": ["building.base", "building.ghost"], "ai_source": "fixture://ai.gd",
	})
	assert_false(bool(broken["ok"]))
	assert_true(_has_error(broken, "AI build plan references unknown building 'building.ghost'"), str(broken["errors"]))
	assert_true(_has_error(broken, "fixture://ai.gd"), str(broken["errors"]))
	var unavailable: Dictionary = _validator().call("validate_loaded", _reachability_base(), [], {"ai_build_plan_ids": null})
	assert_true(bool(unavailable["ok"]), "missing AI plan is a warning, not an error")
	assert_true(_has_warning(unavailable, "AI build-plan ids could not be discovered"), str(unavailable["warnings"]))


func test_semantic_folders_replace_uncovered_warning_and_territory_skips_gracefully() -> void:
	var registry: Array = [
		{"name": "UNIT_FILES", "source": "fixture", "kind": "unit", "entries": {"unit.a": "res://data/units/a.tres"}},
	]
	var resources: Array = [
		{"kind": "unit", "unit_id": "unit.a", "path": "res://data/units/a.tres"},
		_ability_fixture(),
		{"kind": "map", "map_id": "map.clean", "display_name": "Clean Map", "path": "res://data/maps/clean.tres"},
	]
	var report: Dictionary = _validator().call("validate_loaded", resources, registry)
	for folder: String in ["res://data/abilities", "res://data/maps"]:
		assert_true(_has_warning(report, folder) == false, "semantic folder %s must not warn as uncovered: %s" % [folder, str(report["warnings"])])
		assert_true(_has_info(report, "semantic_coverage", folder), "semantic folder %s is reported as covered" % folder)
	var territory_resources: Array = resources.duplicate()
	territory_resources.append({"kind": "capture_site", "capture_site_id": "site.keep", "display_name": "Keep", "capture_radius": 6.0, "capture_time": 20.0, "path": "res://data/territory/keep.tres"})
	var territory_clean: Dictionary = _validator().call("validate_loaded", territory_resources, registry)
	assert_true(bool(territory_clean["ok"]), "generic capture site fixture passes: %s" % str(territory_clean["errors"]))
	assert_true(_has_warning(territory_clean, "res://data/territory") == false, "territory folder is semantically covered")
	assert_true(_has_info(territory_clean, "semantic_coverage", "res://data/territory"), "territory folder coverage info emitted")
	var territory_bad: Dictionary = _validator().call("validate_loaded", [
		{"kind": "capture_site", "capture_site_id": "site.neg", "display_name": "Neg", "capture_radius": -2.0, "path": "res://data/territory/neg.tres"},
	], registry)
	assert_false(bool(territory_bad["ok"]))
	assert_true(_has_error(territory_bad, "capture_radius must be finite and non-negative"), str(territory_bad["errors"]))


func _has_info(report: Dictionary, code: String, needle: String) -> bool:
	for raw_finding: Variant in report.get("findings", []):
		var finding: Dictionary = raw_finding
		if String(finding.get("severity", "")) == "info" and String(finding.get("code", "")) == code and String(finding.get("text", "")).contains(needle):
			return true
	return false
