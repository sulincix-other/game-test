extends "res://tests/framework/test_case.gd"
## Barracks / Archery Range / Stable tier definitions: tier metadata, upgrade
## chain validation, deterministic training rosters, age unlock placement and
## the registry family helper used to keep base requirements satisfied.

const BASE_IDS: Array[StringName] = [
	&"building.barracks", &"building.archery_range", &"building.stable",
]

const TIER_TABLE: Dictionary = {
	&"building.barracks": {
		"name": "Barracks", "tier": 1, "hp": 520.0, "wood": 80, "stone": 0, "gold": 0,
		"time": 20.0, "vision": 10.0, "footprint": Vector2(2.2, 2.2), "model": &"building.barracks",
		"trains": [&"unit.militia", &"unit.spearman", &"unit.axeman"],
		"next": &"building.barracks_veteran",
	},
	&"building.barracks_veteran": {
		"name": "Veteran Barracks", "tier": 2, "hp": 700.0, "wood": 70, "stone": 25, "gold": 0,
		"time": 14.0, "vision": 12.0, "footprint": Vector2(2.2, 2.2), "model": &"building.barracks",
		"trains": [&"unit.militia", &"unit.spearman", &"unit.axeman", &"unit.swordsman", &"unit.pikeman", &"unit.berserker"],
		"next": &"building.barracks_elite",
	},
	&"building.barracks_elite": {
		"name": "Elite Barracks", "tier": 3, "hp": 880.0, "wood": 100, "stone": 55, "gold": 25,
		"time": 20.0, "vision": 14.0, "footprint": Vector2(2.2, 2.2), "model": &"building.barracks",
		"trains": [&"unit.militia", &"unit.spearman", &"unit.axeman", &"unit.swordsman", &"unit.pikeman", &"unit.berserker", &"unit.man_at_arms", &"unit.halberdier"],
		"next": &"",
	},
	&"building.archery_range": {
		"name": "Archery Range", "tier": 1, "hp": 480.0, "wood": 100, "stone": 0, "gold": 0,
		"time": 22.0, "vision": 10.0, "footprint": Vector2(2.2, 2.2), "model": &"building.archery_range",
		"trains": [&"unit.archer", &"unit.slinger", &"unit.skirmisher"],
		"next": &"building.archery_range_veteran",
	},
	&"building.archery_range_veteran": {
		"name": "Veteran Archery Range", "tier": 2, "hp": 650.0, "wood": 75, "stone": 25, "gold": 0,
		"time": 15.0, "vision": 12.0, "footprint": Vector2(2.2, 2.2), "model": &"building.archery_range",
		"trains": [&"unit.archer", &"unit.slinger", &"unit.skirmisher", &"unit.crossbowman"],
		"next": &"building.archery_range_elite",
	},
	&"building.archery_range_elite": {
		"name": "Elite Archery Range", "tier": 3, "hp": 820.0, "wood": 105, "stone": 55, "gold": 25,
		"time": 21.0, "vision": 14.0, "footprint": Vector2(2.2, 2.2), "model": &"building.archery_range",
		"trains": [&"unit.archer", &"unit.slinger", &"unit.skirmisher", &"unit.crossbowman", &"unit.longbowman", &"unit.marksman"],
		"next": &"",
	},
	&"building.stable": {
		"name": "Stable", "tier": 1, "hp": 500.0, "wood": 110, "stone": 0, "gold": 0,
		"time": 24.0, "vision": 10.0, "footprint": Vector2(3.3, 3.3), "model": &"building.stable",
		"trains": [&"unit.scout", &"unit.war_hound", &"unit.cavalry"],
		"next": &"building.stable_veteran",
	},
	&"building.stable_veteran": {
		"name": "Veteran Stable", "tier": 2, "hp": 675.0, "wood": 80, "stone": 30, "gold": 0,
		"time": 16.0, "vision": 12.0, "footprint": Vector2(3.3, 3.3), "model": &"building.stable",
		"trains": [&"unit.scout", &"unit.war_hound", &"unit.cavalry", &"unit.horse_archer", &"unit.outrider", &"unit.lancer"],
		"next": &"building.stable_elite",
	},
	&"building.stable_elite": {
		"name": "Elite Stable", "tier": 3, "hp": 850.0, "wood": 110, "stone": 60, "gold": 30,
		"time": 22.0, "vision": 14.0, "footprint": Vector2(3.3, 3.3), "model": &"building.stable",
		"trains": [&"unit.scout", &"unit.war_hound", &"unit.cavalry", &"unit.horse_archer", &"unit.outrider", &"unit.lancer", &"unit.dragoon"],
		"next": &"",
	},
}

const TIER_UNLOCK_AGE: Dictionary = {
	&"building.barracks": &"age.outpost", &"building.barracks_veteran": &"age.feudal",
	&"building.barracks_elite": &"age.castle",
	&"building.archery_range": &"age.outpost", &"building.archery_range_veteran": &"age.feudal",
	&"building.archery_range_elite": &"age.castle",
	&"building.stable": &"age.outpost", &"building.stable_veteran": &"age.feudal",
	&"building.stable_elite": &"age.castle",
}


func _ids(values: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for value: Variant in values:
		result.append(value as StringName)
	return result


func _synth(id: StringName, tier: int, buildable: bool, trains: Array[StringName] = []) -> BuildingDefinition:
	var definition := BuildingDefinition.new()
	definition.building_id = id
	definition.display_name = "Synth %s" % String(id)
	definition.model_key = &"building.campfire"
	definition.role_summary = "Synthetic tier role for %s." % String(id)
	definition.tier_level = tier
	definition.buildable = buildable
	definition.trains = trains
	return definition


func _graph(definitions: Array[BuildingDefinition]) -> Dictionary:
	var result: Dictionary = {}
	for definition: BuildingDefinition in definitions:
		result[definition.building_id] = definition
	return result


func test_tier_table_chains_and_age_unlocks() -> void:
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	assert_eq(SkirmishContentRegistry.BUILDING_FILES.size(), 47, "47 authored building definitions")
	assert_eq(buildings.size(), 47, "all authored buildings load")
	for raw_id: Variant in TIER_TABLE.keys():
		var building_id: StringName = raw_id as StringName
		var row: Dictionary = TIER_TABLE[building_id] as Dictionary
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		assert_not_null(definition, "%s loads" % String(building_id))
		if definition == null:
			continue
		assert_eq(definition.validate(), PackedStringArray(), "%s validates" % String(building_id))
		assert_eq(definition.display_name, str(row["name"]), "%s name" % String(building_id))
		assert_eq(definition.tier_level, int(row["tier"]), "%s tier_level" % String(building_id))
		assert_eq(definition.is_upgrade_tier(), int(row["tier"]) > 1, "%s upgrade-tier helper" % String(building_id))
		assert_almost_eq(definition.max_health, float(row["hp"]), 0.001, "%s hp" % String(building_id))
		assert_eq(definition.get_cost(), {
			"wood": int(row["wood"]), "stone": int(row["stone"]), "gold": int(row["gold"]),
		} as Dictionary, "%s cost" % String(building_id))
		assert_almost_eq(definition.build_time_seconds, float(row["time"]), 0.001, "%s build time" % String(building_id))
		assert_almost_eq(definition.vision_range, float(row["vision"]), 0.001, "%s vision" % String(building_id))
		assert_eq(definition.footprint, row["footprint"] as Vector2, "%s footprint" % String(building_id))
		assert_eq(definition.model_key, row["model"] as StringName, "%s model_key" % String(building_id))
		assert_eq(definition.trains, _ids(row["trains"] as Array), "%s trains" % String(building_id))
		assert_eq(definition.upgrades_to, row["next"] as StringName, "%s primary upgrade target" % String(building_id))
		assert_true(definition.upgrade_options.is_empty(), "%s has a single tier path" % String(building_id))
		var expected_targets: Array[StringName] = []
		if definition.upgrades_to != &"":
			expected_targets.append(definition.upgrades_to)
		assert_eq(definition.get_upgrade_target_ids(), expected_targets, "%s upgrade target ids" % String(building_id))
		if int(row["tier"]) == 1:
			assert_true(definition.buildable, "%s tier 1 is buildable" % String(building_id))
		else:
			assert_false(definition.buildable, "%s tier %d is upgrade-only" % [String(building_id), int(row["tier"])])
			assert_true(definition.prerequisite_buildings.is_empty(), "%s tier keeps empty prerequisites" % String(building_id))
		var age_id: StringName = TIER_UNLOCK_AGE[building_id] as StringName
		var age_def: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(building_id)
		assert_not_null(age_def, "%s has an unlocking age" % String(building_id))
		if age_def != null:
			assert_eq(age_def.age_id, age_id, "%s unlocks in %s" % [String(building_id), String(age_id)])
	var buildable: Array[StringName] = SkirmishContentRegistry.get_buildable_building_ids()
	assert_eq(buildable.size(), 31, "buildable roster includes wooden bridge")
	for raw_id: Variant in TIER_TABLE.keys():
		var building_id: StringName = raw_id as StringName
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if definition != null and definition.tier_level > 1:
			assert_false(buildable.has(building_id), "%s never appears in the build menu" % String(building_id))
	var cumulative: Array[int] = []
	for order: int in range(1, 5):
		var unlocked: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(order)
		cumulative.append((unlocked["buildings"] as Array).size())
	assert_eq(cumulative, [13, 26, 39, 43] as Array[int], "bridge adds 1; tier defs add 3 buildings each to Feudal/Castle")
	assert_eq(SkirmishContentRegistry.get_building_upgrade_errors(buildings), PackedStringArray(), "upgrade graph clean")
	assert_eq(SkirmishContentRegistry.get_building_tier_errors(buildings), PackedStringArray(), "tier graph clean")
	assert_eq(SkirmishContentRegistry.validate_building_tree(), PackedStringArray(), "building tree clean")
	assert_eq(SkirmishContentRegistry.validate_ages(), PackedStringArray(), "age validation clean")
	for family: Array[StringName] in [
		[&"building.barracks", &"building.barracks_veteran", &"building.barracks_elite"] as Array[StringName],
		[&"building.archery_range", &"building.archery_range_veteran", &"building.archery_range_elite"] as Array[StringName],
		[&"building.stable", &"building.stable_veteran", &"building.stable_elite"] as Array[StringName],
	]:
		for member: StringName in family:
			var ids: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(member)
			assert_eq(ids.size(), family.size(), "%s family size" % String(member))
			for expected: StringName in family:
				assert_true(ids.has(expected), "%s family includes %s" % [String(member), String(expected)])
	assert_eq(
		SkirmishContentRegistry.get_building_family_ids(&"building.stone_gate"),
		[&"building.stone_gate", &"building.stone_wall"] as Array[StringName],
		"primary upgrade line keeps wall -> gate family only"
	)
	assert_eq(SkirmishContentRegistry.get_building_family_ids(&"building.unknown"), [] as Array[StringName])


func test_tier_trains_matrix_gates_strong_units() -> void:
	var low_tier_units: Dictionary = {
		&"building.barracks": [&"unit.militia", &"unit.spearman", &"unit.axeman"],
		&"building.archery_range": [&"unit.archer", &"unit.slinger", &"unit.skirmisher"],
		&"building.stable": [&"unit.scout", &"unit.war_hound", &"unit.cavalry"],
	}
	var tier2_additions: Dictionary = {
		&"building.barracks": [&"unit.swordsman", &"unit.pikeman", &"unit.berserker"],
		&"building.archery_range": [&"unit.crossbowman"],
		&"building.stable": [&"unit.horse_archer", &"unit.outrider", &"unit.lancer"],
	}
	var tier3_additions: Dictionary = {
		&"building.barracks": [&"unit.man_at_arms", &"unit.halberdier"],
		&"building.archery_range": [&"unit.longbowman", &"unit.marksman"],
		&"building.stable": [&"unit.dragoon"],
	}
	for base_id: StringName in BASE_IDS:
		var base_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(base_id)
		var vet_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(base_def.upgrades_to)
		var elite_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(vet_def.upgrades_to)
		assert_not_null(base_def, "base %s loads" % String(base_id))
		assert_not_null(vet_def, "veteran %s loads" % String(base_id))
		assert_not_null(elite_def, "elite %s loads" % String(base_id))
		if base_def == null or vet_def == null or elite_def == null:
			continue
		var tier1_units: Array[StringName] = _ids(low_tier_units[base_id] as Array)
		var tier2_units: Array[StringName] = _ids(tier2_additions[base_id] as Array)
		var tier3_units: Array[StringName] = _ids(tier3_additions[base_id] as Array)
		for strong_id: StringName in tier2_units + tier3_units:
			assert_false(base_def.trains.has(strong_id), "%s tier I cannot train %s" % [String(base_id), String(strong_id)])
			assert_false(vet_def.trains.has(strong_id) and tier3_units.has(strong_id), "%s tier II cannot train %s" % [String(base_id), String(strong_id)])
		for unit_id: StringName in tier1_units:
			assert_true(base_def.trains.has(unit_id) and vet_def.trains.has(unit_id) and elite_def.trains.has(unit_id), "%s retains %s at all tiers" % [String(base_id), String(unit_id)])
		for unit_id: StringName in tier2_units:
			assert_true(vet_def.trains.has(unit_id) and elite_def.trains.has(unit_id), "%s tier II+ trains %s" % [String(base_id), String(unit_id)])
		for unit_id: StringName in tier3_units:
			assert_true(elite_def.trains.has(unit_id), "%s tier III trains %s" % [String(base_id), String(unit_id)])
		assert_eq(elite_def.trains.size(), tier1_units.size() + tier2_units.size() + tier3_units.size(), "%s elite roster covers every tier" % String(base_id))
		for unit_id: StringName in elite_def.trains:
			assert_not_null(SkirmishContentRegistry.get_unit_definition(unit_id), "%s trains known unit %s" % [String(base_id), String(unit_id)])
			assert_not_null(SkirmishContentRegistry.get_unlocking_age_definition(unit_id), "%s unit %s has an unlocking age" % [String(base_id), String(unit_id)])


func test_tier_validation_rejects_bad_metadata_and_chains() -> void:
	var base := _synth(&"building.test_base", 1, true, _ids([&"unit.militia"]))
	var vet := _synth(&"building.test_vet", 2, false, _ids([&"unit.militia", &"unit.swordsman"]))
	var elite := _synth(&"building.test_elite", 3, false, _ids([&"unit.militia", &"unit.swordsman", &"unit.knight"]))
	base.upgrades_to = &"building.test_vet"
	vet.upgrades_to = &"building.test_elite"
	assert_true(base.is_valid(), "synthetic base validates: %s" % str(base.validate()))
	assert_true(vet.is_valid(), "synthetic veteran validates: %s" % str(vet.validate()))
	assert_true(elite.is_valid(), "synthetic elite validates: %s" % str(elite.validate()))
	var clean: Array[BuildingDefinition] = [base, vet, elite]
	assert_eq(SkirmishContentRegistry.get_building_tier_errors(_graph(clean)), PackedStringArray(), "clean synthetic tier chain passes")
	assert_eq(SkirmishContentRegistry.get_building_upgrade_errors(_graph(clean)), PackedStringArray(), "clean synthetic upgrade graph passes")
	# Definition-level metadata errors.
	var bad_tier: BuildingDefinition = _synth(&"building.bad_tier", 4, false)
	assert_true("tier_level must be between 1 and 3." in " ".join(bad_tier.validate()), str(bad_tier.validate()))
	var buildable_tier: BuildingDefinition = _synth(&"building.buildable_tier", 2, true)
	var buildable_errors: String = " ".join(buildable_tier.validate())
	assert_true(buildable_errors.contains("tier_level > 1 buildings must be upgrade-only"), buildable_errors)
	# The tier validator surfaces the same metadata error on a graph.
	assert_true(" ".join(SkirmishContentRegistry.get_building_tier_errors(_graph([
		_synth(&"building.town_center", 1, true), buildable_tier,
	]))).contains("must be upgrade-only"), "tier graph flags buildable tier 2")
	# Tiers must not declare prerequisites.
	var vet_with_prereq := _synth(&"building.test_vet", 2, false, _ids([&"unit.militia", &"unit.swordsman"]))
	vet_with_prereq.prerequisite_buildings = [&"building.town_center"] as Array[StringName]
	var prereq_errors: Array[BuildingDefinition] = [_synth(&"building.town_center", 1, true), _synth(&"building.test_base", 1, true, _ids([&"unit.militia"])), vet_with_prereq]
	prereq_errors[1].upgrades_to = &"building.test_vet"
	assert_true(" ".join(SkirmishContentRegistry.get_building_tier_errors(_graph(prereq_errors))).contains("must not declare prerequisites"), "tier 2 prerequisites rejected")
	# Edges must step exactly one tier, keep family model/footprint, and only extend trains.
	var skip_base := _synth(&"building.skip_base", 1, true, _ids([&"unit.militia"]))
	skip_base.upgrades_to = &"building.skip_elite"
	var skip_elite := _synth(&"building.skip_elite", 3, false, _ids([&"unit.militia", &"unit.swordsman"]))
	var skip_errors: String = " ".join(SkirmishContentRegistry.get_building_tier_errors(_graph([skip_base, skip_elite])))
	assert_true(skip_errors.contains("must upgrade to tier 2, not building.skip_elite (tier 3)"), skip_errors)
	var down_base := _synth(&"building.down_base", 1, true, _ids([&"unit.militia"]))
	down_base.upgrades_to = &"building.down_vet"
	var down_vet := _synth(&"building.down_vet", 2, false, _ids([&"unit.militia", &"unit.swordsman"]))
	down_vet.upgrades_to = &"building.down_base"
	assert_true(" ".join(SkirmishContentRegistry.get_building_tier_errors(_graph([down_base, down_vet]))).contains("must upgrade to tier 3"), "tier downgrade rejected")
	var wrong_model := _synth(&"building.test_vet", 2, false, _ids([&"unit.militia", &"unit.swordsman"]))
	wrong_model.model_key = &"building.barracks"
	var model_errors: Array[BuildingDefinition] = [_synth(&"building.test_base", 1, true, _ids([&"unit.militia"])), wrong_model]
	model_errors[0].upgrades_to = &"building.test_vet"
	assert_true(" ".join(SkirmishContentRegistry.get_building_tier_errors(_graph(model_errors))).contains("must keep model_key"), "model key change rejected")
	var wrong_footprint := _synth(&"building.test_vet", 2, false, _ids([&"unit.militia", &"unit.swordsman"]))
	wrong_footprint.footprint = Vector2(3.3, 3.3)
	var footprint_errors: Array[BuildingDefinition] = [_synth(&"building.test_base", 1, true, _ids([&"unit.militia"])), wrong_footprint]
	footprint_errors[0].upgrades_to = &"building.test_vet"
	assert_true(" ".join(SkirmishContentRegistry.get_building_tier_errors(_graph(footprint_errors))).contains("must keep footprint"), "footprint change rejected")
	var drops_trains_base := _synth(&"building.drop_base", 1, true, _ids([&"unit.militia", &"unit.spearman"]))
	drops_trains_base.upgrades_to = &"building.drop_vet"
	var drops_trains_vet := _synth(&"building.drop_vet", 2, false, _ids([&"unit.militia", &"unit.swordsman"]))
	var trains_errors: Array[BuildingDefinition] = [drops_trains_base, drops_trains_vet, _synth(&"building.drop_elite", 3, false, _ids([&"unit.militia"]))]
	assert_true(" ".join(SkirmishContentRegistry.get_building_tier_errors(_graph(trains_errors))).contains("must retain all lower-tier trains"), "dropped lower-tier unit rejected")
	# Upgrade-only tier 1 roots cannot start a tier chain.
	var upgrade_only_base := _synth(&"building.locked_base", 1, false, _ids([&"unit.militia"]))
	upgrade_only_base.upgrades_to = &"building.test_vet"
	var root_errors: Array[BuildingDefinition] = [upgrade_only_base, vet]
	assert_true(" ".join(SkirmishContentRegistry.get_building_tier_errors(_graph(root_errors))).contains("cannot start a tier chain"), "upgrade-only base cannot lead a tier chain")
	# Missing tier target stays an upgrade-graph error.
	var missing_base := _synth(&"building.missing_base", 1, true, _ids([&"unit.militia"]))
	missing_base.upgrades_to = &"building.ghost_tier"
	var upgrade_errors: String = " ".join(SkirmishContentRegistry.get_building_upgrade_errors(_graph([missing_base])))
	assert_true(upgrade_errors.contains("unknown building 'building.ghost_tier'"), upgrade_errors)
