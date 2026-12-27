extends "res://tests/framework/test_case.gd"
## Tests for the canonical technology graph v2: prerequisite_techs +
## required_techs gating, unlocked_units/unlocked_buildings aggregation,
## stat_modifiers, registry reference validation and the five expansion techs.

const EXPANSION_IDS: Array[StringName] = [
	&"tech.chain_mail", &"tech.hunting_tactics", &"tech.arms_mastery",
	&"tech.engineering_corps", &"tech.imperial_administration",
]


func _ids(names: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for name: Variant in names:
		result.append(StringName(String(name)))
	return result


func _has_error_containing(errors: PackedStringArray, fragment: String) -> bool:
	for message: String in errors:
		if message.to_lower().contains(fragment.to_lower()):
			return true
	return false


func _make_tech(tech_id: StringName, tier: int = 1) -> TechnologyDefinition:
	var definition := TechnologyDefinition.new()
	definition.tech_id = tech_id
	definition.display_name = "Test %s" % String(tech_id)
	definition.description = "Synthetic technology."
	definition.tier = tier
	definition.resource_cost = {"wood": 10}
	definition.research_time = 5.0
	return definition


func _authored_tree() -> TechnologyTree:
	return TechnologyTree.new(SkirmishContentRegistry.get_technology_definitions())


func test_authored_graph_loads_with_expansion_techs_and_valid_references() -> void:
	var definitions: Dictionary = SkirmishContentRegistry.get_technology_definitions()
	assert_eq(definitions.size(), 20)
	for tech_id: StringName in EXPANSION_IDS:
		assert_true(definitions.has(tech_id), "missing expansion tech %s" % String(tech_id))
		var definition: TechnologyDefinition = definitions[tech_id] as TechnologyDefinition
		assert_not_null(definition)
		if definition == null:
			continue
		assert_eq(definition.validate(), PackedStringArray(), "validation %s" % String(tech_id))
		assert_false(definition.description.strip_edges().is_empty())
	var tree: TechnologyTree = _authored_tree()
	assert_eq(tree.validate_tree(), PackedStringArray())
	assert_eq(tree.get_all_ids().size(), 20)

	# Registry-level reference validation accepts the authored graph.
	assert_eq(SkirmishContentRegistry.validate_technology_graph(), PackedStringArray())
	assert_eq(SkirmishContentRegistry.get_technology_validation_errors(), PackedStringArray())

	# Expansion unlock references exist in the unit/building registries.
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	for tech_id: StringName in tree.get_all_ids():
		var definition: TechnologyDefinition = tree.get_definition(tech_id)
		assert_not_null(definition)
		if definition == null:
			continue
		for unit_id: StringName in definition.unlocked_units:
			assert_true(units.has(unit_id), "%s unlocks unknown unit %s" % [String(tech_id), String(unit_id)])
		for building_id: StringName in definition.unlocked_buildings:
			assert_true(buildings.has(building_id), "%s unlocks unknown building %s" % [String(tech_id), String(building_id)])
		if not String(definition.required_building).is_empty():
			assert_true(buildings.has(definition.required_building), "%s requires unknown building %s" % [String(tech_id), String(definition.required_building)])

	# Expansion techs demonstrate required_techs chains alongside prerequisite_techs.
	var chain_mail: TechnologyDefinition = tree.get_definition(&"tech.chain_mail")
	assert_eq(chain_mail.tier, 2)
	assert_eq(chain_mail.prerequisite_techs, _ids(["tech.bronze_weapons"]))
	assert_eq(chain_mail.stat_modifiers, {"unit_health_multiplier": 1.12})
	assert_eq(chain_mail.unlocked_units, [] as Array[StringName])
	var hunting: TechnologyDefinition = tree.get_definition(&"tech.hunting_tactics")
	assert_eq(hunting.unlocked_units, _ids(["unit.scout"]))
	assert_eq(hunting.required_building, &"building.hunting_lodge")
	var arms: TechnologyDefinition = tree.get_definition(&"tech.arms_mastery")
	assert_eq(arms.prerequisite_techs, _ids(["tech.chain_mail"]))
	assert_eq(arms.required_techs, _ids(["tech.toolmaking"]))
	assert_eq(arms.unlocked_units, _ids(["unit.man_at_arms", "unit.halberdier"]))
	var engineering: TechnologyDefinition = tree.get_definition(&"tech.engineering_corps")
	assert_eq(engineering.prerequisite_techs, _ids(["tech.conscription"]))
	assert_eq(engineering.required_techs, _ids(["tech.masonry"]))
	assert_eq(engineering.unlocked_buildings, _ids(["building.ballista_tower", "building.command_post"]))
	var administration: TechnologyDefinition = tree.get_definition(&"tech.imperial_administration")
	assert_eq(administration.prerequisite_techs, _ids(["tech.conscription"]))
	assert_eq(administration.required_techs, _ids(["tech.arms_mastery", "tech.engineering_corps"]))
	assert_eq(administration.unlocked_units, _ids(["unit.champion"]))
	assert_eq(administration.unlocked_buildings, _ids(["building.grand_bastion"]))


func test_required_techs_gating_and_prerequisite_helpers() -> void:
	var tree: TechnologyTree = _authored_tree()
	var none: Array[StringName] = []
	var barracks_and_smith: Array[StringName] = _ids(["building.barracks", "building.blacksmith"])
	var chain_mail_only: Array[StringName] = _ids(["tech.chain_mail"])
	assert_eq(tree.get_prerequisites(&"tech.arms_mastery"), _ids(["tech.chain_mail", "tech.toolmaking"]))
	assert_eq(tree.get_prerequisites(&"tech.imperial_administration"), _ids([
		"tech.conscription", "tech.arms_mastery", "tech.engineering_corps",
	]))
	assert_eq(tree.get_missing_prerequisites(&"tech.arms_mastery", chain_mail_only), _ids(["tech.toolmaking"]))
	assert_eq(
		tree.get_missing_prerequisites(&"tech.arms_mastery", _ids(["tech.chain_mail", "tech.toolmaking"])),
		none
	)

	# prerequisite_techs + required_techs + required_building must all pass.
	assert_eq(tree.can_research(&"tech.arms_mastery", none, none), {"ok": false, "reason": &"missing_prerequisite"})
	assert_eq(tree.can_research(&"tech.arms_mastery", chain_mail_only, barracks_and_smith), {"ok": false, "reason": &"missing_prerequisite"})
	var arms_ready: Array[StringName] = _ids(["tech.chain_mail", "tech.toolmaking"])
	assert_eq(tree.can_research(&"tech.arms_mastery", arms_ready, none), {"ok": false, "reason": &"missing_building"})
	assert_eq(tree.can_research(&"tech.arms_mastery", arms_ready, barracks_and_smith), {"ok": true, "reason": &"ok"})

	# multi-required_techs gate on the imperial tech.
	var admin_partial: Array[StringName] = _ids(["tech.conscription", "tech.arms_mastery"])
	assert_eq(
		tree.can_research(&"tech.imperial_administration", admin_partial, _ids(["building.resource_camp"])),
		{"ok": false, "reason": &"missing_prerequisite"}
	)
	var admin_ready: Array[StringName] = _ids([
		"tech.conscription", "tech.arms_mastery", "tech.engineering_corps",
	])
	assert_eq(
		tree.can_research(&"tech.imperial_administration", admin_ready, _ids(["building.resource_camp"])),
		{"ok": true, "reason": &"ok"}
	)

	# required_building still gates a tech-less building check.
	var army_ready: Array[StringName] = _ids(["tech.chain_mail", "tech.toolmaking"])
	assert_eq(tree.can_research(&"tech.arms_mastery", army_ready, _ids(["building.barracks"])), {"ok": true, "reason": &"ok"})
	# Already researched and unknown ids take priority as before.
	var arms_done: Array[StringName] = army_ready.duplicate()
	arms_done.append(&"tech.arms_mastery")
	assert_eq(tree.can_research(&"tech.arms_mastery", arms_done, none), {"ok": false, "reason": &"already_researched"})
	assert_eq(tree.can_research(&"tech.missing", none, none), {"ok": false, "reason": &"unknown_tech"})


func test_unlocked_units_buildings_and_unlocks_payload() -> void:
	var tree: TechnologyTree = _authored_tree()
	var none: Array[StringName] = []
	assert_eq(tree.get_unlocked_unit_ids(none), none)
	assert_eq(tree.get_unlocked_building_ids(none), none)

	var researched: Array[StringName] = _ids([
		"tech.arms_mastery", "tech.hunting_tactics", "tech.arms_mastery", "tech.unknown",
	])
	assert_eq(tree.get_unlocked_unit_ids(researched), _ids([
		"unit.halberdier", "unit.man_at_arms", "unit.scout",
	]))
	assert_eq(tree.get_unlocked_building_ids(researched), none)
	var building_techs: Array[StringName] = _ids([
		"tech.imperial_administration", "tech.engineering_corps",
	])
	assert_eq(tree.get_unlocked_building_ids(building_techs), _ids([
		"building.ballista_tower", "building.command_post", "building.grand_bastion",
	]))
	assert_eq(tree.get_unlocked_unit_ids(building_techs), _ids(["unit.champion"]))

	var arms_unlocks: Dictionary = tree.get_unlocks(&"tech.arms_mastery")
	assert_eq(_to_strings(arms_unlocks["units"] as Array), ["unit.man_at_arms", "unit.halberdier"] as Array[String])
	assert_true((arms_unlocks["buildings"] as Array).is_empty())
	var arms_mods: Dictionary = arms_unlocks["stat_modifiers"] as Dictionary
	assert_eq(arms_mods.size(), 10)
	assert_almost_eq(float(arms_mods["melee_damage_multiplier"]), 1.08)
	assert_almost_eq(float(arms_mods["gather_rate_multiplier"]), 1.0)
	assert_almost_eq(float(arms_mods["ranged_range_bonus"]), 0.0)
	var unknown_unlocks: Dictionary = tree.get_unlocks(&"tech.missing")
	assert_true((unknown_unlocks["units"] as Array).is_empty())
	assert_eq((unknown_unlocks["stat_modifiers"] as Dictionary).size(), 10)
	assert_almost_eq(float((unknown_unlocks["stat_modifiers"] as Dictionary)["unit_health_multiplier"]), 1.0)

	# Direct dependents include both prerequisite_techs and required_techs edges.
	assert_eq(tree.get_direct_dependents(&"tech.chain_mail"), _ids(["tech.arms_mastery"]))
	assert_eq(tree.get_direct_dependents(&"tech.conscription"), _ids([
		"tech.engineering_corps", "tech.imperial_administration", "tech.imperial_logistics",
	]))
	assert_eq(tree.get_direct_dependents(&"tech.toolmaking"), _ids(["tech.arms_mastery"]))
	assert_eq(tree.get_direct_dependents(&"tech.missing"), none)


func test_reference_validation_and_required_techs_cycles() -> void:
	var bad: TechnologyDefinition = _make_tech(&"tech.bad_refs", 1)
	bad.unlocked_units = _ids(["unit.ghost"])
	bad.unlocked_buildings = _ids(["building.ghost"])
	bad.required_building = &"building.phantom"
	var tree: TechnologyTree = TechnologyTree.new([bad])
	var errors: PackedStringArray = tree.validate_tree({
		"units": {"unit.worker": true},
		"buildings": {"building.campfire": true},
	})
	assert_true(_has_error_containing(errors, "unknown unit"), "unknown unit ref reported: %s" % str(errors))
	assert_true(_has_error_containing(errors, "unknown building"), "unknown building refs reported: %s" % str(errors))
	assert_true(_has_error_containing(errors, "building.ghost"))
	assert_true(_has_error_containing(errors, "building.phantom"))
	# Array reference sets work too; partial reference sets only check provided sides.
	var array_errors: PackedStringArray = tree.validate_tree({
		"units": [&"unit.ghost"],
	})
	assert_false(_has_error_containing(array_errors, "unknown unit"), "known unit in array refs passes")
	assert_false(_has_error_containing(array_errors, "unknown building"), "buildings unchecked when omitted")
	assert_true(TechnologyTree.new([bad]).validate_tree().is_empty(), "no references provided skips reference checks")

	# Unknown required_techs is reported as an unknown prerequisite.
	var unknown_req: TechnologyDefinition = _make_tech(&"tech.unknown_req", 2)
	unknown_req.required_techs = _ids(["tech.missing"])
	var req_tree: TechnologyTree = TechnologyTree.new([unknown_req])
	assert_true(_has_error_containing(req_tree.validate_tree(), "unknown prerequisite"))

	# Cross-reference cycle via required_techs is detected.
	var lower: TechnologyDefinition = _make_tech(&"tech.lower", 1)
	lower.required_techs = _ids(["tech.upper"])
	var upper: TechnologyDefinition = _make_tech(&"tech.upper", 2)
	upper.prerequisite_techs = _ids(["tech.lower"])
	var cycle_tree: TechnologyTree = TechnologyTree.new([lower, upper])
	assert_true(_has_error_containing(cycle_tree.validate_tree(), "cycle"))
	assert_false(cycle_tree.is_valid())

	# Registry validation catches synthetic bad references too.
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	var synthetic: Dictionary = {&"tech.bad_refs": bad}
	var registry_errors: PackedStringArray = SkirmishContentRegistry.get_technology_validation_errors(
		synthetic, units, buildings
	)
	assert_true(_has_error_containing(registry_errors, "unknown unit"))
	assert_true(_has_error_containing(registry_errors, "unknown building"))


func test_aggregate_effects_include_expansion_techs_and_keep_legacy_product() -> void:
	var tree: TechnologyTree = _authored_tree()
	var expansion_effects: Dictionary = tree.aggregate_effects(EXPANSION_IDS)
	assert_almost_eq(float(expansion_effects["gather_rate_multiplier"]), 1.05 * 1.08, 0.00001)
	assert_almost_eq(float(expansion_effects["unit_health_multiplier"]), 1.12, 0.00001)
	assert_almost_eq(float(expansion_effects["move_speed_multiplier"]), 1.05, 0.00001)
	assert_almost_eq(float(expansion_effects["melee_damage_multiplier"]), 1.08, 0.00001)
	assert_almost_eq(float(expansion_effects["building_health_multiplier"]), 1.08, 0.00001)
	assert_almost_eq(float(expansion_effects["tower_damage_multiplier"]), 1.05, 0.00001)
	assert_almost_eq(float(expansion_effects["train_time_multiplier"]), 0.92, 0.00001)
	assert_almost_eq(float(expansion_effects["ranged_damage_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(expansion_effects["build_speed_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(expansion_effects["ranged_range_bonus"]), 0.0, 0.00001)
	assert_eq(expansion_effects.size(), 10)

	var legacy_ids: Array[StringName] = _ids([
		"tech.agriculture", "tech.toolmaking", "tech.bronze_weapons", "tech.iron_weapons",
		"tech.fletching", "tech.bodkin_arrow", "tech.scale_armor", "tech.husbandry",
		"tech.masonry", "tech.conscription", "tech.castle_engineering", "tech.veteran_arms",
		"tech.volley_tactics", "tech.imperial_guard", "tech.imperial_logistics",
	])
	var legacy: Dictionary = tree.aggregate_effects(legacy_ids)
	assert_almost_eq(float(legacy["gather_rate_multiplier"]), 1.15 * 1.10 * 1.10, 0.00001)
	assert_almost_eq(float(legacy["melee_damage_multiplier"]), 1.20 * 1.25 * 1.10 * 1.15, 0.00001)
	assert_almost_eq(float(legacy["ranged_damage_multiplier"]), 1.20 * 1.15 * 1.20, 0.00001)
	assert_almost_eq(float(legacy["unit_health_multiplier"]), 1.20 * 1.15 * 1.20, 0.00001)
	assert_almost_eq(float(legacy["building_health_multiplier"]), 1.25 * 1.15, 0.00001)
	assert_almost_eq(float(legacy["tower_damage_multiplier"]), 1.15 * 1.25, 0.00001)
	assert_almost_eq(float(legacy["train_time_multiplier"]), 0.80 * 0.80, 0.00001)
	assert_almost_eq(float(legacy["ranged_range_bonus"]), 3.0, 0.00001)
	assert_eq(legacy.size(), 10)

	# Authored graph plus expansions is still a valid acyclic graph.
	assert_eq(tree.validate_tree(), PackedStringArray())


func _to_strings(ids: Array) -> Array[String]:
	var result: Array[String] = []
	for id: Variant in ids:
		result.append(String(id))
	return result
