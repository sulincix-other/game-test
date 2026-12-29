extends "res://tests/framework/test_case.gd"
## Pure logic tests for source-aware upgrade economics:
## BuildingUpgradeRules defaults/overrides/validation and the authored wall
## gate/tower override tables (pair neighbor credit, foundation reuse, chain
## sums and strict savings versus standalone construction).


func _load_building(path: String) -> BuildingDefinition:
	return load(path) as BuildingDefinition


func _fixture(building_id: StringName) -> BuildingDefinition:
	var definition := BuildingDefinition.new()
	definition.building_id = building_id
	definition.display_name = String(building_id)
	definition.model_key = building_id
	definition.role_summary = "Test fixture building."
	return definition


func _source_with_targets(
	source_id: StringName, target_ids: Array[StringName]
) -> BuildingDefinition:
	var source: BuildingDefinition = _fixture(source_id)
	for index: int in range(target_ids.size()):
		if index == 0:
			source.upgrades_to = target_ids[index]
		else:
			source.upgrade_options.append(target_ids[index])
	return source


func _add_cost(first: Dictionary, second: Dictionary) -> Dictionary:
	var merged: Dictionary = {}
	for raw_kind: Variant in first.keys():
		var key: String = String(raw_kind)
		merged[key] = int(merged.get(key, 0)) + int(first[raw_kind])
	for raw_kind: Variant in second.keys():
		var key: String = String(raw_kind)
		merged[key] = int(merged.get(key, 0)) + int(second[raw_kind])
	return BuildingUpgradeRules.canonical_cost(merged)


func _sub_cost(minuend: Dictionary, subtrahend: Dictionary) -> Dictionary:
	var merged: Dictionary = {}
	for raw_kind: Variant in minuend.keys():
		var key: String = String(raw_kind)
		merged[key] = int(minuend[raw_kind]) - int(subtrahend.get(key, 0))
	return BuildingUpgradeRules.canonical_cost(merged)


func _expect_cost(wood: int, stone: int, gold: int) -> Dictionary:
	return {"wood": wood, "stone": stone, "gold": gold}


func _has_error(errors: PackedStringArray, fragment: String) -> bool:
	for message: String in errors:
		if message.contains(fragment):
			return true
	return false


func test_helper_defaults_and_canonical_cost() -> void:
	var barracks: BuildingDefinition = _load_building("res://data/buildings/barracks.tres")
	var veteran: BuildingDefinition = _load_building("res://data/buildings/barracks_veteran.tres")
	assert_not_null(barracks)
	assert_not_null(veteran)
	if barracks == null or veteran == null:
		return
	assert_eq(
		BuildingUpgradeRules.get_upgrade_cost(barracks, veteran, veteran.building_id),
		veteran.get_cost(),
		"default upgrade cost equals target standalone cost"
	)
	assert_almost_eq(
		BuildingUpgradeRules.get_upgrade_time(barracks, veteran, veteran.building_id),
		veteran.build_time_seconds,
		0.0001,
		"default upgrade time equals target build time"
	)
	var target: BuildingDefinition = _fixture(&"building.fixture_target")
	target.wood_cost = 10
	target.stone_cost = 4
	target.gold_cost = 2
	target.food_cost = 6
	target.iron_cost = 3
	target.mana_cost = 1
	target.build_time_seconds = 7.5
	var expected_target: Dictionary = {
		"wood": 10, "stone": 4, "gold": 2, "food": 6, "iron": 3, "mana": 1,
	}
	assert_eq(
		BuildingUpgradeRules.get_upgrade_cost(null, target, &""),
		expected_target,
		"null source defaults to target cost with extra positive kinds"
	)
	assert_eq(
		BuildingUpgradeRules.get_upgrade_cost(null, null, &""),
		_expect_cost(0, 0, 0),
		"null definitions return canonical zero legacy cost"
	)
	assert_almost_eq(
		BuildingUpgradeRules.get_upgrade_time(null, null, &""), 0.0, 0.0001,
		"null definitions return zero upgrade time"
	)
	var canonical: Dictionary = BuildingUpgradeRules.canonical_cost({
		&"wood": 5, "stone": 0, "gold": 0, "food": 2, "iron": 0, "mana": 7,
	})
	assert_eq(canonical, {
		"wood": 5, "stone": 0, "gold": 0, "food": 2, "mana": 7,
	}, "canonical cost normalizes keys and omits zero extra kinds")
	var source: BuildingDefinition = _source_with_targets(
		&"building.fixture_source", [&"building.fixture_target"] as Array[StringName]
	)
	source.upgrade_cost_overrides = {"building.fixture_target": {"wood": 3, "stone": 1}}
	source.upgrade_time_overrides = {"building.fixture_target": 2.5}
	assert_eq(
		BuildingUpgradeRules.get_upgrade_cost(source, target, &"building.fixture_target"),
		_expect_cost(3, 1, 0),
		"String-key override applies and canonicalizes legacy keys"
	)
	assert_eq(
		BuildingUpgradeRules.get_upgrade_cost(source, target, &""),
		_expect_cost(3, 1, 0),
		"empty target id resolves from target definition for overrides"
	)
	assert_almost_eq(
		BuildingUpgradeRules.get_upgrade_time(source, target, &""), 2.5, 0.0001,
		"String-key time override applies with resolved target id"
	)
	source.upgrade_cost_overrides = {&"building.fixture_target": {"wood": -1}}
	source.upgrade_time_overrides = {&"building.fixture_target": -4.0}
	assert_eq(
		BuildingUpgradeRules.get_upgrade_cost(source, target, &"building.fixture_target"),
		target.get_cost(),
		"invalid cost override falls back to target cost"
	)
	assert_almost_eq(
		BuildingUpgradeRules.get_upgrade_time(source, target, &"building.fixture_target"),
		target.build_time_seconds, 0.0001, "invalid time override falls back to target time"
	)


func test_override_validation_rejects_invalid_maps() -> void:
	var target: BuildingDefinition = _fixture(&"building.fixture_target")
	var alt: BuildingDefinition = _fixture(&"building.fixture_alt")
	var source: BuildingDefinition = _source_with_targets(
		&"building.fixture_source",
		[&"building.fixture_target", &"building.fixture_alt"] as Array[StringName]
	)
	source.upgrade_cost_overrides = {&"building.fixture_target": {"wood": 0, "stone": 2, "food": 4}}
	source.upgrade_time_overrides = {&"building.fixture_target": 1.5}
	assert_true(
		BuildingUpgradeRules.validate_overrides(source).is_empty(),
		"valid overrides pass validation"
	)
	assert_true(source.validate().is_empty(), "valid fixture source definition passes validate()")
	var definitions: Dictionary = {
		&"building.fixture_source": source,
		&"building.fixture_target": target,
		&"building.fixture_alt": alt,
	}
	assert_true(
		SkirmishContentRegistry.get_building_upgrade_errors(definitions).is_empty(),
		"registry graph validation accepts valid overrides"
	)
	source.upgrade_cost_overrides = {&"building.not_offered": {"wood": 1}}
	var bad_key_errors: PackedStringArray = BuildingUpgradeRules.validate_overrides(source)
	assert_true(_has_error(bad_key_errors, "not an offered upgrade target"), "unknown override target rejected")
	assert_true(
		SkirmishContentRegistry.get_building_upgrade_errors(definitions).size() > 0,
		"registry validates override maps and reports unknown target"
	)
	for bad_kind: Variant in [-1, 2.0, true]:
		source.upgrade_cost_overrides = {&"building.fixture_target": {"wood": bad_kind}}
		assert_true(
			_has_error(BuildingUpgradeRules.validate_overrides(source), "non-negative integer"),
			"invalid cost amount %s rejected" % str(bad_kind)
		)
	source.upgrade_cost_overrides = {&"building.fixture_target": {"lumber": 2}}
	assert_true(
		_has_error(BuildingUpgradeRules.validate_overrides(source), "unsupported resource kind"),
		"unknown resource kind rejected"
	)
	source.upgrade_cost_overrides = {&"building.fixture_target": {}}
	assert_true(
		_has_error(BuildingUpgradeRules.validate_overrides(source), "must not be empty"),
		"empty cost override rejected"
	)
	source.upgrade_cost_overrides = {&"building.fixture_target": 5}
	assert_true(
		_has_error(BuildingUpgradeRules.validate_overrides(source), "must be a cost Dictionary"),
		"non-dictionary cost override rejected"
	)
	source.upgrade_cost_overrides = {
		&"building.fixture_target": {"wood": 1}, " building.fixture_target ": {"wood": 2},
	}
	assert_true(
		_has_error(BuildingUpgradeRules.validate_overrides(source), "duplicate override"),
		"duplicate normalized override target rejected"
	)
	source.upgrade_cost_overrides = {1: {"wood": 1}}
	assert_true(
		_has_error(BuildingUpgradeRules.validate_overrides(source), "non-string target id"),
		"non-string override key rejected"
	)
	source.upgrade_cost_overrides = {&"": {"wood": 1}}
	assert_true(
		_has_error(BuildingUpgradeRules.validate_overrides(source), "empty target id"),
		"empty override key rejected"
	)
	source.upgrade_cost_overrides = {}
	for bad_time: Variant in [0.0, -1.0, -2, NAN, INF, "3.0"]:
		source.upgrade_time_overrides = {&"building.fixture_target": bad_time}
		assert_true(
			_has_error(
				BuildingUpgradeRules.validate_overrides(source), "finite number greater than zero"
			),
			"invalid time override %s rejected" % str(bad_time)
		)
	source.upgrade_time_overrides = {&"building.not_offered": 2.0}
	assert_true(
		_has_error(BuildingUpgradeRules.validate_overrides(source), "not an offered upgrade target"),
		"time override for unoffered target rejected"
	)
	source.upgrade_time_overrides = {&"building.fixture_target": 2.0, " building.fixture_target ": 3.0}
	assert_true(
		_has_error(BuildingUpgradeRules.validate_overrides(source), "duplicate override"),
		"duplicate normalized time override target rejected"
	)
	source.upgrade_cost_overrides = {&"building.fixture_target": {"wood": 1}}
	source.upgrade_time_overrides = {&"building.fixture_target": 2.0}
	source.upgrade_cost_overrides = {&"building.fixture_target": {"wood": -1}}
	assert_true(
		_has_error(source.validate(), "non-negative integer"),
		"BuildingDefinition.validate() includes override validation errors"
	)


func _cost_strictly_less(first: Dictionary, second: Dictionary) -> bool:
	var left: Dictionary = BuildingUpgradeRules.canonical_cost(first)
	var right: Dictionary = BuildingUpgradeRules.canonical_cost(second)
	var any_less: bool = false
	for kind: String in BuildingUpgradeRules.VALID_COST_KINDS:
		var left_amount: int = int(left.get(kind, 0))
		var right_amount: int = int(right.get(kind, 0))
		if left_amount > right_amount:
			return false
		if left_amount < right_amount:
			any_less = true
	return any_less


func _assert_gate_override(
	wall_path: String,
	gate_path: String,
	expected_cost: Dictionary,
	expected_time: float,
	label: String
) -> void:
	var wall: BuildingDefinition = _load_building(wall_path)
	var gate: BuildingDefinition = _load_building(gate_path)
	assert_not_null(wall, "%s wall loads" % label)
	assert_not_null(gate, "%s gate loads" % label)
	if wall == null or gate == null:
		return
	var cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(wall, gate, gate.building_id)
	var duration: float = BuildingUpgradeRules.get_upgrade_time(wall, gate, gate.building_id)
	assert_eq(cost, expected_cost, "%s override cost" % label)
	assert_almost_eq(duration, expected_time, 0.0001, "%s override time" % label)
	assert_true(cost != gate.get_cost(), "%s override differs from standalone target cost" % label)
	assert_eq(
		_sub_cost(gate.get_cost(), cost), wall.get_cost(),
		"%s override credits the absorbed neighbor wall cost" % label
	)
	var pair_total: Dictionary = _add_cost(_add_cost(wall.get_cost(), wall.get_cost()), cost)
	var old_single_wall_total: Dictionary = _add_cost(wall.get_cost(), gate.get_cost())
	assert_eq(
		pair_total, old_single_wall_total,
		"%s two-wall total preserves old single-wall gate economics" % label
	)


func test_wall_gate_overrides_credit_absorbed_neighbor() -> void:
	_assert_gate_override(
		"res://data/buildings/stone_wall.tres",
		"res://data/buildings/stone_gate.tres",
		_expect_cost(8, 2, 0), 3.0, "stone wall->gate"
	)
	_assert_gate_override(
		"res://data/buildings/reinforced_wall.tres",
		"res://data/buildings/reinforced_gate.tres",
		_expect_cost(9, 5, 3), 4.0, "reinforced wall->gate"
	)
	_assert_gate_override(
		"res://data/buildings/great_wall.tres",
		"res://data/buildings/great_gate.tres",
		_expect_cost(10, 6, 1), 4.5, "great wall->gate"
	)
	var stone_wall: BuildingDefinition = _load_building("res://data/buildings/stone_wall.tres")
	var stone_gate: BuildingDefinition = _load_building("res://data/buildings/stone_gate.tres")
	var reinforced_wall: BuildingDefinition = _load_building("res://data/buildings/reinforced_wall.tres")
	var reinforced_gate: BuildingDefinition = _load_building("res://data/buildings/reinforced_gate.tres")
	var great_wall: BuildingDefinition = _load_building("res://data/buildings/great_wall.tres")
	var great_gate: BuildingDefinition = _load_building("res://data/buildings/great_gate.tres")
	if (
		stone_wall == null or stone_gate == null or reinforced_wall == null
		or reinforced_gate == null or great_wall == null or great_gate == null
	):
		return
	assert_eq(
		_add_cost(_add_cost(stone_wall.get_cost(), stone_wall.get_cost()), _expect_cost(8, 2, 0)),
		_expect_cost(8, 8, 0), "stone gate pair total is 8w 8s"
	)
	assert_eq(
		_add_cost(
			_add_cost(reinforced_wall.get_cost(), reinforced_wall.get_cost()),
			_expect_cost(9, 5, 3)
		),
		_expect_cost(9, 13, 3), "reinforced gate pair total is 9w 13s 3g"
	)
	assert_eq(
		_add_cost(
			_add_cost(great_wall.get_cost(), great_wall.get_cost()), _expect_cost(10, 6, 1)
		),
		_expect_cost(10, 16, 7), "great gate pair total is 10w 16s 7g"
	)


func test_wall_tower_overrides_reuse_foundation_and_chain() -> void:
	var stone_wall: BuildingDefinition = _load_building("res://data/buildings/stone_wall.tres")
	var reinforced_wall: BuildingDefinition = _load_building("res://data/buildings/reinforced_wall.tres")
	var great_wall: BuildingDefinition = _load_building("res://data/buildings/great_wall.tres")
	var watchtower: BuildingDefinition = _load_building("res://data/buildings/watchtower.tres")
	var guard_tower: BuildingDefinition = _load_building("res://data/buildings/guard_tower.tres")
	var ballista_tower: BuildingDefinition = _load_building("res://data/buildings/ballista_tower.tres")
	var grand_bastion: BuildingDefinition = _load_building("res://data/buildings/grand_bastion.tres")
	assert_not_null(stone_wall)
	assert_not_null(reinforced_wall)
	assert_not_null(great_wall)
	assert_not_null(watchtower)
	assert_not_null(guard_tower)
	assert_not_null(ballista_tower)
	assert_not_null(grand_bastion)
	if (
		stone_wall == null or reinforced_wall == null or great_wall == null
		or watchtower == null or guard_tower == null or ballista_tower == null
		or grand_bastion == null
	):
		return
	var stone_watch_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
		stone_wall, watchtower, watchtower.building_id
	)
	var stone_watch_time: float = BuildingUpgradeRules.get_upgrade_time(
		stone_wall, watchtower, watchtower.building_id
	)
	assert_eq(stone_watch_cost, _expect_cost(20, 80, 0), "stone wall->watchtower override cost")
	assert_almost_eq(stone_watch_time, 14.0, 0.0001, "stone wall->watchtower override time")
	assert_true(
		stone_watch_cost != watchtower.get_cost(),
		"stone wall->watchtower differs from standalone watchtower cost"
	)
	assert_true(
		stone_watch_time < watchtower.build_time_seconds,
		"stone wall->watchtower is shorter than fresh watchtower build"
	)
	assert_true(
		_cost_strictly_less(stone_watch_cost, watchtower.get_cost()),
		"stone wall->watchtower is strictly cheaper than fresh watchtower"
	)
	var stone_wall_total_cost: Dictionary = _add_cost(stone_wall.get_cost(), stone_watch_cost)
	var stone_wall_total_time: float = stone_wall.build_time_seconds + stone_watch_time
	assert_eq(stone_wall_total_cost, _expect_cost(20, 83, 0), "wall+watchtower total cost")
	assert_almost_eq(stone_wall_total_time, 16.5, 0.0001, "wall+watchtower total time")
	assert_almost_eq(watchtower.build_time_seconds, 18.0, 0.0001, "fresh watchtower time reference")
	assert_almost_eq(watchtower.wood_cost, 25.0, 0.0001, "fresh watchtower wood reference")
	assert_eq(watchtower.stone_cost, 100, "fresh watchtower stone reference")
	var guard_default_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
		watchtower, guard_tower, guard_tower.building_id
	)
	var guard_default_time: float = BuildingUpgradeRules.get_upgrade_time(
		watchtower, guard_tower, guard_tower.building_id
	)
	assert_eq(guard_default_cost, guard_tower.get_cost(), "watchtower->guard default cost unchanged")
	assert_almost_eq(guard_default_time, 16.0, 0.0001, "watchtower->guard default time unchanged")
	var reinforced_guard_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
		reinforced_wall, guard_tower, guard_tower.building_id
	)
	var reinforced_guard_time: float = BuildingUpgradeRules.get_upgrade_time(
		reinforced_wall, guard_tower, guard_tower.building_id
	)
	assert_eq(reinforced_guard_cost, _expect_cost(45, 180, 0), "reinforced wall->guard override cost")
	assert_almost_eq(reinforced_guard_time, 30.0, 0.0001, "reinforced wall->guard override time")
	assert_true(
		reinforced_guard_cost != guard_tower.get_cost(),
		"reinforced wall->guard differs from standalone guard tower cost"
	)
	var tower_path_cost: Dictionary = _add_cost(stone_watch_cost, guard_default_cost)
	var tower_path_time: float = stone_watch_time + guard_default_time
	assert_eq(reinforced_guard_cost, tower_path_cost, "reinforced wall->guard matches wall->watch->guard path")
	assert_almost_eq(reinforced_guard_time, tower_path_time, 0.0001, "guard path time matches chain")
	var reinforced_total_cost: Dictionary = _add_cost(reinforced_wall.get_cost(), reinforced_guard_cost)
	var reinforced_total_time: float = reinforced_wall.build_time_seconds + reinforced_guard_time
	assert_eq(reinforced_total_cost, _expect_cost(45, 184, 0), "wall+guard total cost")
	assert_almost_eq(reinforced_total_time, 33.5, 0.0001, "wall+guard total time")
	var fresh_guard_chain_cost: Dictionary = _add_cost(watchtower.get_cost(), guard_tower.get_cost())
	var fresh_guard_chain_time: float = watchtower.build_time_seconds + guard_tower.build_time_seconds
	assert_eq(fresh_guard_chain_cost, _expect_cost(50, 200, 0), "fresh watch->guard chain cost")
	assert_almost_eq(fresh_guard_chain_time, 34.0, 0.0001, "fresh watch->guard chain time")
	assert_true(
		_cost_strictly_less(reinforced_total_cost, fresh_guard_chain_cost),
		"wall->guard total is strictly cheaper than fresh watch->guard"
	)
	assert_true(reinforced_total_time < fresh_guard_chain_time, "wall->guard total is faster than fresh chain")
	var ballista_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
		guard_tower, ballista_tower, ballista_tower.building_id
	)
	var ballista_time: float = BuildingUpgradeRules.get_upgrade_time(
		guard_tower, ballista_tower, ballista_tower.building_id
	)
	var bastion_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
		ballista_tower, grand_bastion, grand_bastion.building_id
	)
	var bastion_time: float = BuildingUpgradeRules.get_upgrade_time(
		ballista_tower, grand_bastion, grand_bastion.building_id
	)
	assert_eq(ballista_cost, ballista_tower.get_cost(), "guard->ballista default cost unchanged")
	assert_almost_eq(ballista_time, 18.0, 0.0001, "guard->ballista default time unchanged")
	assert_eq(bastion_cost, grand_bastion.get_cost(), "ballista->bastion default cost unchanged")
	assert_almost_eq(bastion_time, 20.0, 0.0001, "ballista->bastion default time unchanged")
	var great_override_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
		great_wall, grand_bastion, grand_bastion.building_id
	)
	var great_override_time: float = BuildingUpgradeRules.get_upgrade_time(
		great_wall, grand_bastion, grand_bastion.building_id
	)
	assert_eq(great_override_cost, _expect_cost(130, 450, 17), "great wall->bastion override cost")
	assert_almost_eq(great_override_time, 68.0, 0.0001, "great wall->bastion override time")
	assert_true(
		great_override_cost != grand_bastion.get_cost(),
		"great wall->bastion differs from standalone bastion cost"
	)
	var full_tower_chain_cost: Dictionary = _add_cost(
		_add_cost(_add_cost(stone_watch_cost, guard_default_cost), ballista_cost), bastion_cost
	)
	var full_tower_chain_time: float = (
		stone_watch_time + guard_default_time + ballista_time + bastion_time
	)
	assert_eq(full_tower_chain_cost, _expect_cost(130, 450, 20), "tower chain sum cost")
	assert_almost_eq(full_tower_chain_time, 68.0, 0.0001, "tower chain sum time")
	assert_eq(
		_sub_cost(full_tower_chain_cost, _expect_cost(0, 0, great_wall.gold_cost)),
		great_override_cost, "great wall->bastion credits great wall's 3 gold"
	)
	assert_almost_eq(great_override_time, full_tower_chain_time, 0.0001, "bastion path time matches chain")
	var great_total_cost: Dictionary = _add_cost(great_wall.get_cost(), great_override_cost)
	var great_total_time: float = great_wall.build_time_seconds + great_override_time
	assert_eq(great_total_cost, _expect_cost(130, 455, 20), "great wall+bastion total cost")
	assert_almost_eq(great_total_time, 72.0, 0.0001, "great wall+bastion total time")
	var fresh_bastion_chain_cost: Dictionary = _add_cost(
		_add_cost(_add_cost(watchtower.get_cost(), guard_tower.get_cost()), ballista_tower.get_cost()),
		grand_bastion.get_cost()
	)
	var fresh_bastion_chain_time: float = (
		watchtower.build_time_seconds + guard_tower.build_time_seconds
		+ ballista_tower.build_time_seconds + grand_bastion.build_time_seconds
	)
	assert_eq(fresh_bastion_chain_cost, _expect_cost(135, 470, 20), "fresh bastion chain cost")
	assert_almost_eq(fresh_bastion_chain_time, 72.0, 0.0001, "fresh bastion chain time")
	assert_true(
		_cost_strictly_less(great_total_cost, fresh_bastion_chain_cost),
		"great wall->bastion total is strictly cheaper than fresh tower chain"
	)
	assert_true(great_total_time <= fresh_bastion_chain_time, "great wall->bastion total time no worse than fresh chain")
	var unchanged_pairs: Array = [
		["res://data/buildings/barracks.tres", "res://data/buildings/barracks_veteran.tres"],
		["res://data/buildings/archery_range.tres", "res://data/buildings/archery_range_veteran.tres"],
		["res://data/buildings/watchtower.tres", "res://data/buildings/guard_tower.tres"],
		["res://data/buildings/guard_tower.tres", "res://data/buildings/ballista_tower.tres"],
		["res://data/buildings/ballista_tower.tres", "res://data/buildings/grand_bastion.tres"],
	]
	for pair: Array in unchanged_pairs:
		var source_def: BuildingDefinition = _load_building(String(pair[0]))
		var target_def: BuildingDefinition = _load_building(String(pair[1]))
		assert_not_null(source_def)
		assert_not_null(target_def)
		if source_def == null or target_def == null:
			continue
		assert_false(source_def.upgrade_cost_overrides.has(target_def.building_id), "%s has no tier cost override" % String(pair[0]))
		assert_false(source_def.upgrade_time_overrides.has(target_def.building_id), "%s has no tier time override" % String(pair[0]))
		assert_eq(
			BuildingUpgradeRules.get_upgrade_cost(source_def, target_def, target_def.building_id),
			target_def.get_cost(), "%s upgrade cost unchanged" % String(pair[0])
		)
		assert_almost_eq(
			BuildingUpgradeRules.get_upgrade_time(source_def, target_def, target_def.building_id),
			target_def.build_time_seconds, 0.0001, "%s upgrade time unchanged" % String(pair[0])
		)


func test_loaded_definitions_and_registry_overrides_validate_clean() -> void:
	var paths: Array[String] = [
		"res://data/buildings/stone_wall.tres",
		"res://data/buildings/reinforced_wall.tres",
		"res://data/buildings/great_wall.tres",
		"res://data/buildings/stone_gate.tres",
		"res://data/buildings/reinforced_gate.tres",
		"res://data/buildings/great_gate.tres",
	]
	for path: String in paths:
		var definition: BuildingDefinition = _load_building(path)
		assert_not_null(definition, "%s loads" % path)
		if definition == null:
			continue
		assert_true(BuildingUpgradeRules.validate_overrides(definition).is_empty(), "%s overrides valid" % path)
		assert_true(definition.validate().is_empty(), "%s validate() clean" % path)
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if definition != null:
			assert_true(
				BuildingUpgradeRules.validate_overrides(definition).is_empty(),
				"registry overrides valid for %s" % String(building_id)
			)
	assert_true(
		SkirmishContentRegistry.get_building_upgrade_errors(
			SkirmishContentRegistry.get_building_definitions()
		).is_empty(),
		"registry upgrade graph and overrides validate clean"
	)
