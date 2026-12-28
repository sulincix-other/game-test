extends "res://tests/framework/test_case.gd"
## Building roles & construction prerequisites: data graph, validator rules,
## specific prerequisite chains, definition validation and distinctness data.

const ValidatorScript: GDScript = preload("res://tools/content_validator.gd")

const ROOT: StringName = &"building.town_center"

const EXPECTED_CHAINS: Dictionary = {
	&"building.workshop": [&"building.resource_camp", &"building.barracks"],
	&"building.siege_foundry": [&"building.workshop", &"building.blacksmith"],
	&"building.stone_wall": [&"building.wooden_wall"],
	&"building.reinforced_wall": [&"building.stone_wall"],
	&"building.great_wall": [&"building.reinforced_wall"],
	&"building.university": [&"building.market", &"building.blacksmith"],
	&"building.monastery": [&"building.healing_shrine"],
	&"building.command_post": [&"building.barracks", &"building.blacksmith"],
	&"building.grand_armory": [&"building.barracks", &"building.blacksmith"],
	&"building.blacksmith": [&"building.resource_camp"],
	&"building.market": [&"building.resource_camp"],
	&"building.dock": [&"building.resource_camp"],
	&"building.wooden_bridge": [&"building.town_center"],
	&"building.tavern": [&"building.market"],
	&"building.archery_range": [&"building.barracks"],
	&"building.stable": [&"building.barracks"],
	&"building.forgehold": [&"building.barracks"],
	&"building.dawnspire_sanctum": [&"building.healing_shrine"],
	&"building.wardengrove_lodge": [&"building.hunting_lodge"],
	&"building.caravanserai": [&"building.market"],
}

const UPGRADE_ONLY_IDS: Array[StringName] = [
	&"building.bazaar", &"building.mill", &"building.guard_tower",
	&"building.ballista_tower", &"building.grand_bastion",
	&"building.wooden_gate", &"building.stone_gate",
	&"building.reinforced_gate", &"building.great_gate", &"building.shipyard",
]


func _synth(
	id: StringName,
	buildable: bool,
	role: String,
	prereqs: Array[StringName] = []
) -> BuildingDefinition:
	var definition := BuildingDefinition.new()
	definition.building_id = id
	definition.display_name = "Synth %s" % String(id)
	definition.model_key = &"building.campfire"
	definition.buildable = buildable
	definition.role_summary = role
	definition.prerequisite_buildings = prereqs
	return definition


func _graph(definitions: Array[BuildingDefinition]) -> Dictionary:
	var result: Dictionary = {}
	for definition: BuildingDefinition in definitions:
		result[definition.building_id] = definition
	return result


func _ids(values: Array[StringName]) -> Array[StringName]:
	var result: Array[StringName] = []
	for value: StringName in values:
		result.append(value)
	return result


func _clone_shipped_definitions() -> Dictionary:
	var clones: Dictionary = {}
	var shipped: Dictionary = SkirmishContentRegistry.get_building_definitions()
	for raw_id: Variant in shipped.keys():
		var source: BuildingDefinition = shipped[raw_id] as BuildingDefinition
		var copy: BuildingDefinition = _synth(
			source.building_id,
			source.buildable,
			source.role_summary,
			_ids(source.prerequisite_buildings)
		)
		clones[source.building_id] = copy
	return clones


func _root_and_hall() -> Array[BuildingDefinition]:
	return [
		_synth(ROOT, true, "Root camp.", [] as Array[StringName]),
		_synth(&"building.hall", true, "Hall.", [ROOT] as Array[StringName]),
	]


func test_shipped_building_graph_is_valid_and_complete() -> void:
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	assert_eq(buildings.size(), 47, "all authored buildings load")
	var errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(buildings)
	assert_eq(errors, PackedStringArray(), "shipped prerequisite graph errors: %s" % str(errors))
	assert_eq(SkirmishContentRegistry.validate_building_tree(), PackedStringArray(), "building tree errors")
	assert_eq(SkirmishContentRegistry.ROOT_BUILDING_ID, ROOT)
	var roots: Array[StringName] = []
	var role_summaries: Dictionary = {}
	for raw_id: Variant in buildings.keys():
		var building_id: StringName = raw_id as StringName
		var definition: BuildingDefinition = buildings[building_id] as BuildingDefinition
		assert_eq(definition.validate(), PackedStringArray(), "%s validates: %s" % [String(building_id), str(definition.validate())])
		var summary: String = definition.role_summary.strip_edges()
		assert_false(summary.is_empty(), "%s role_summary non-empty" % String(building_id))
		assert_false(role_summaries.has(summary.to_lower()), "%s role_summary unique" % String(building_id))
		role_summaries[summary.to_lower()] = true
		if definition.buildable and definition.prerequisite_buildings.is_empty():
			roots.append(building_id)
		if definition.buildable and building_id != ROOT:
			assert_true(definition.has_prerequisites(), "%s needs a prerequisite" % String(building_id))
		for raw_prereq: StringName in definition.prerequisite_buildings:
			var prerequisite_id: StringName = raw_prereq
			var prerequisite_def: BuildingDefinition = buildings.get(prerequisite_id) as BuildingDefinition
			assert_not_null(prerequisite_def, "%s prerequisite %s exists" % [String(building_id), String(prerequisite_id)])
			if prerequisite_def != null:
				assert_true(prerequisite_def.buildable, "%s prerequisite %s is buildable" % [String(building_id), String(prerequisite_id)])
			var dependent_age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(building_id)
			var prerequisite_age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(prerequisite_id)
			assert_not_null(dependent_age, "%s has unlocking age" % String(building_id))
			assert_not_null(prerequisite_age, "%s has unlocking age" % String(prerequisite_id))
			if dependent_age != null and prerequisite_age != null:
				assert_less_equal(float(prerequisite_age.order), float(dependent_age.order), "%s prerequisite %s age order" % [String(building_id), String(prerequisite_id)])
	assert_eq(roots, [ROOT] as Array[StringName], "town center is the only root")
	assert_eq(role_summaries.size(), 47, "all role summaries unique")


func test_specific_prerequisite_chains_match_contract() -> void:
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	for raw_id: Variant in EXPECTED_CHAINS.keys():
		var building_id: StringName = raw_id as StringName
		var definition: BuildingDefinition = buildings[building_id] as BuildingDefinition
		assert_not_null(definition, "missing %s" % String(building_id))
		if definition == null:
			continue
		var expected: Array[StringName] = []
		for raw_expected: Variant in EXPECTED_CHAINS[building_id] as Array:
			expected.append(raw_expected as StringName)
		assert_eq(definition.prerequisite_buildings, expected, "%s prerequisites" % String(building_id))
	var town_center: BuildingDefinition = buildings[ROOT] as BuildingDefinition
	assert_true(town_center.buildable)
	assert_true(town_center.prerequisite_buildings.is_empty(), "town center is the starter root")
	assert_false(town_center.has_prerequisites())
	assert_eq(town_center.get_prerequisites(), [] as Array[StringName])
	for building_id: StringName in [&"building.campfire", &"building.house", &"building.resource_camp", &"building.field", &"building.barracks", &"building.watchtower", &"building.healing_shrine", &"building.hunting_lodge", &"building.wooden_wall", &"building.farm", &"building.wooden_bridge"]:
		assert_eq((buildings[building_id] as BuildingDefinition).prerequisite_buildings, [ROOT] as Array[StringName], "%s requires town center" % String(building_id))
	for upgrade_only: StringName in UPGRADE_ONLY_IDS:
		var definition: BuildingDefinition = buildings[upgrade_only] as BuildingDefinition
		assert_false(definition.buildable, "%s upgrade-only" % String(upgrade_only))
		assert_true(definition.prerequisite_buildings.is_empty(), "%s keeps empty prerequisites" % String(upgrade_only))
	var workshop: BuildingDefinition = buildings[&"building.workshop"] as BuildingDefinition
	var copy: Array[StringName] = workshop.get_prerequisites()
	copy.append(&"building.ghost")
	assert_eq(workshop.prerequisite_buildings, [&"building.resource_camp", &"building.barracks"] as Array[StringName], "get_prerequisites returns a copy")


func test_building_definition_validation_rejects_bad_role_and_prerequisites() -> void:
	var definition: BuildingDefinition = _synth(&"building.test", true, "Test role.", [] as Array[StringName])
	assert_true(definition.is_valid(), "valid synthetic definition: %s" % str(definition.validate()))
	definition.role_summary = "   "
	assert_false(definition.is_valid(), "blank role_summary rejected")
	assert_true(" ".join(definition.validate()).contains("role_summary must not be empty."), str(definition.validate()))
	definition.role_summary = "Test role."
	definition.prerequisite_buildings = [&"building.test"] as Array[StringName]
	assert_false(definition.is_valid(), "self prerequisite rejected")
	assert_true(" ".join(definition.validate()).contains("must not reference the building itself"), str(definition.validate()))
	definition.prerequisite_buildings = [&"building.base", &"building.base"] as Array[StringName]
	assert_false(definition.is_valid(), "duplicate prerequisite rejected")
	assert_true(" ".join(definition.validate()).contains("duplicate id 'building.base'"), str(definition.validate()))
	definition.prerequisite_buildings = [&""] as Array[StringName]
	assert_false(definition.is_valid(), "empty prerequisite rejected")
	assert_true(" ".join(definition.validate()).contains("must not contain empty ids"), str(definition.validate()))
	definition.prerequisite_buildings = [&"building.base", &"building.alt"] as Array[StringName]
	assert_true(definition.is_valid(), "distinct prerequisites accepted: %s" % str(definition.validate()))


func test_prerequisite_validator_rejects_missing_or_invalid_entries() -> void:
	var root: BuildingDefinition = _synth(ROOT, true, "Root camp.", [] as Array[StringName])
	var base_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph(_root_and_hall())
	)
	assert_eq(base_errors, PackedStringArray(), "minimal valid synthetic graph: %s" % str(base_errors))
	var no_root_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([_synth(&"building.hall", true, "Hall.", [] as Array[StringName])])
	)
	assert_true(" ".join(no_root_errors).contains("root building 'building.town_center' is missing."), str(no_root_errors))
	var no_prereq: BuildingDefinition = _synth(&"building.orphan", true, "Orphan hall.", [] as Array[StringName])
	var orphan_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([root, no_prereq])
	)
	assert_true(" ".join(orphan_errors).contains("must declare at least one prerequisite"), str(orphan_errors))
	var rooted: BuildingDefinition = _synth(ROOT, true, "Root camp.", [&"building.hall"] as Array[StringName])
	var rooted_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([rooted, _synth(&"building.hall", true, "Hall.", [] as Array[StringName])])
	)
	assert_true(" ".join(rooted_errors).contains("root building 'building.town_center' must not declare prerequisites."), str(rooted_errors))
	var unknown: BuildingDefinition = _synth(&"building.hall", true, "Hall.", [ROOT, &"building.ghost"] as Array[StringName])
	var unknown_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([root, unknown])
	)
	assert_true(" ".join(unknown_errors).contains("requires unknown building 'building.ghost'."), str(unknown_errors))
	var tier: BuildingDefinition = _synth(&"building.tier", false, "Upgrade tier.", [] as Array[StringName])
	var upgrade_dep: BuildingDefinition = _synth(&"building.hall", true, "Hall.", [&"building.tier"] as Array[StringName])
	var upgrade_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([root, tier, upgrade_dep])
	)
	assert_true(" ".join(upgrade_errors).contains("requires upgrade-only building 'building.tier'."), str(upgrade_errors))
	var self_dep: BuildingDefinition = _synth(&"building.hall", true, "Hall.", [ROOT, &"building.hall"] as Array[StringName])
	var self_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([root, self_dep])
	)
	assert_true(" ".join(self_errors).contains("building.hall lists itself as a prerequisite."), str(self_errors))
	var dup_dep: BuildingDefinition = _synth(&"building.hall", true, "Hall.", [ROOT, ROOT] as Array[StringName])
	var dup_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([root, dup_dep])
	)
	assert_true(" ".join(dup_errors).contains("building.hall lists duplicate prerequisite 'building.town_center'."), str(dup_errors))


func test_prerequisite_validator_detects_cycles() -> void:
	var root: BuildingDefinition = _synth(ROOT, true, "Root camp.", [] as Array[StringName])
	var first: BuildingDefinition = _synth(&"building.a", true, "First.", [ROOT, &"building.b"] as Array[StringName])
	var second: BuildingDefinition = _synth(&"building.b", true, "Second.", [ROOT, &"building.a"] as Array[StringName])
	var errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([root, first, second])
	)
	var text: String = " ".join(errors)
	assert_true(text.contains("building prerequisite cycle:"), "cycle reported: %s" % str(errors))
	assert_true(text.contains("building.a -> building.b -> building.a"), "cycle path reported: %s" % str(errors))
	var three: Array[BuildingDefinition] = [
		root,
		_synth(&"building.a", true, "First.", [&"building.b"] as Array[StringName]),
		_synth(&"building.b", true, "Second.", [&"building.c"] as Array[StringName]),
		_synth(&"building.c", true, "Third.", [&"building.a"] as Array[StringName]),
	]
	var three_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(_graph(three))
	assert_true(" ".join(three_errors).contains("building prerequisite cycle:"), "three-node cycle reported: %s" % str(three_errors))


func test_prerequisite_validator_enforces_age_order_and_nation_isolation() -> void:
	var baseline: Dictionary = _clone_shipped_definitions()
	var baseline_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(baseline)
	assert_eq(baseline_errors, PackedStringArray(), "cloned shipped graph valid: %s" % str(baseline_errors))
	var early: Dictionary = _clone_shipped_definitions()
	(early[&"building.workshop"] as BuildingDefinition).prerequisite_buildings = [&"building.university"] as Array[StringName]
	var early_text: String = " ".join(SkirmishContentRegistry.get_building_prerequisite_errors(early))
	assert_true(early_text.contains("building.workshop unlocks at age order 1, before its prerequisite 'building.university' (age order 3)."), early_text)
	var shared_needs_unique: Dictionary = _clone_shipped_definitions()
	(shared_needs_unique[&"building.barracks"] as BuildingDefinition).prerequisite_buildings = [ROOT, &"building.forgehold"] as Array[StringName]
	var shared_text: String = " ".join(SkirmishContentRegistry.get_building_prerequisite_errors(shared_needs_unique))
	assert_true(shared_text.contains("shared building building.barracks must not require nation-unique building 'building.forgehold'."), shared_text)
	var unique_needs_unique: Dictionary = _clone_shipped_definitions()
	(unique_needs_unique[&"building.forgehold"] as BuildingDefinition).prerequisite_buildings = [&"building.dawnspire_sanctum"] as Array[StringName]
	var unique_text: String = " ".join(SkirmishContentRegistry.get_building_prerequisite_errors(unique_needs_unique))
	assert_true(unique_text.contains("nation-unique building building.forgehold may only require shared buildings, not 'building.dawnspire_sanctum'."), unique_text)
	# Nation-unique buildings compare against their nation unlock age (Feudal, order 2).
	var unique_late: Dictionary = _clone_shipped_definitions()
	(unique_late[&"building.forgehold"] as BuildingDefinition).prerequisite_buildings = [&"building.university"] as Array[StringName]
	var late_text: String = " ".join(SkirmishContentRegistry.get_building_prerequisite_errors(unique_late))
	assert_true(late_text.contains("building.forgehold unlocks at age order 2, before its prerequisite 'building.university' (age order 3)."), late_text)


func test_role_summaries_must_be_non_empty_and_unique() -> void:
	var root: BuildingDefinition = _synth(ROOT, true, "Root camp.", [] as Array[StringName])
	var unique_hall: BuildingDefinition = _synth(&"building.hall", true, "Trade hall.", [ROOT] as Array[StringName])
	var clean_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([root, unique_hall])
	)
	assert_eq(clean_errors, PackedStringArray(), "unique role summaries pass: %s" % str(clean_errors))
	var duplicate: BuildingDefinition = _synth(&"building.zdup", true, "  root CAMP.  ", [ROOT] as Array[StringName])
	var duplicate_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([root, unique_hall, duplicate])
	)
	assert_true(" ".join(duplicate_errors).contains("building.zdup reuses the role_summary of 'building.town_center'."), str(duplicate_errors))
	var blank: BuildingDefinition = _synth(&"building.blank", true, "   ", [ROOT] as Array[StringName])
	var blank_errors: PackedStringArray = SkirmishContentRegistry.get_building_prerequisite_errors(
		_graph([root, unique_hall, blank])
	)
	assert_true(" ".join(blank_errors).contains("building.blank has an empty role_summary."), str(blank_errors))


func test_distinctness_data_resource_camp_and_monastery() -> void:
	var resource_camp: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.resource_camp")
	var town_center: BuildingDefinition = SkirmishContentRegistry.get_building_definition(ROOT)
	var campfire: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.campfire")
	var monastery: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.monastery")
	var shrine: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.healing_shrine")
	assert_not_null(resource_camp)
	assert_not_null(town_center)
	assert_not_null(campfire)
	assert_not_null(monastery)
	assert_not_null(shrine)
	if resource_camp == null or town_center == null or campfire == null or monastery == null or shrine == null:
		return
	assert_eq(resource_camp.dropoff_kinds, [&"wood", &"stone", &"gold"] as Array[StringName], "resource camp is the raw-material depot")
	assert_true(resource_camp.accepts_dropoff(&"wood"))
	assert_true(resource_camp.accepts_dropoff(&"stone"))
	assert_true(resource_camp.accepts_dropoff(&"gold"))
	assert_false(resource_camp.accepts_dropoff(&"food"), "resource camp no longer accepts food")
	assert_true(town_center.accepts_dropoff(&"food"), "town center is the universal starter dropoff")
	assert_true(town_center.accepts_dropoff(&"wood"), "town center accepts wood")
	assert_false(campfire.accepts_dropoff(&"food"), "campfire outpost is not a dropoff")
	assert_false(campfire.trains.has(&"unit.worker"), "campfire outpost does not train workers")
	assert_almost_eq(monastery.heal_per_second, 0.0, 0.0001, "monastery is not a heal aura building")
	assert_almost_eq(shrine.heal_per_second, 4.0, 0.0001, "healing shrine keeps the heal aura")
	assert_true(monastery.trains.has(&"unit.priest"), "monastery trains priests")
	assert_false(shrine.trains.has(&"unit.priest"), "healing shrine does not train priests")
	assert_true(resource_camp.role_summary.to_lower().contains("wood") and resource_camp.role_summary.to_lower().contains("gold"), "resource camp role names raw materials")
	assert_true(monastery.role_summary.to_lower().contains("priest"), "monastery role names its trainers")


func test_content_validator_wires_prerequisite_errors() -> void:
	var validator: RefCounted = ValidatorScript.new()
	var root: BuildingDefinition = _synth(ROOT, true, "Root camp.", [] as Array[StringName])
	var hall: BuildingDefinition = _synth(&"building.hall", true, "Hall.", [ROOT] as Array[StringName])
	var clean_report: Dictionary = validator.call("validate_loaded", [root, hall], [])
	assert_true(bool(clean_report["ok"]), "valid synthetic prerequisite pair passes: %s" % str(clean_report["errors"]))
	var orphan: BuildingDefinition = _synth(&"building.orphan", true, "Orphan hall.", [] as Array[StringName])
	var broken_report: Dictionary = validator.call("validate_loaded", [root, orphan], [])
	assert_false(bool(broken_report["ok"]), "rootless buildable building must fail validation")
	var joined: String = " ".join(PackedStringArray(broken_report["errors"]))
	assert_true(joined.contains("must declare at least one prerequisite"), "content validator surfaces prerequisite error: %s" % joined)
	assert_true(joined.contains("fixture://1"), "prerequisite error is attributed to the offending building path: %s" % joined)
