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
		{"kind": "weather", "weather_id": "weather.rain", "path": "res://data/weather/rain.tres"},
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
	assert_true(_has_warning(report, "res://data/weather"), str(report["warnings"]))
	assert_false(_has_error(report, "res://data/weather/rain.tres"), "new expansion folder is not an error")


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
