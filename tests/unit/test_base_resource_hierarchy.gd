extends "res://tests/framework/test_case.gd"
## Tests for the BaseResource -> ContentResource -> ProgressionResource
## hierarchy and the Agent 1 field manifest across all authored definitions.


func _valid_unit(unit_id: StringName = &"unit.test") -> UnitDefinition:
	var definition := UnitDefinition.new()
	definition.unit_id = unit_id
	definition.display_name = "Test Unit"
	definition.model_key = &"militia"
	return definition


func _valid_building(building_id: StringName = &"building.test") -> BuildingDefinition:
	var definition := BuildingDefinition.new()
	definition.building_id = building_id
	definition.display_name = "Test Building"
	definition.model_key = &"campfire"
	definition.role_summary = "Test building role."
	return definition


func _valid_hero(hero_id: StringName = &"hero.test") -> HeroDefinition:
	var definition := HeroDefinition.new()
	definition.hero_id = hero_id
	definition.display_name = "Test Hero"
	return definition


func _valid_spec(spec_id: StringName = &"worker.test") -> WorkerSpecializationDefinition:
	var definition := WorkerSpecializationDefinition.new()
	definition.specialization_id = spec_id
	definition.display_name = "Test Spec"
	return definition


func _valid_tech(tech_id: StringName = &"tech.test") -> TechnologyDefinition:
	var definition := TechnologyDefinition.new()
	definition.tech_id = tech_id
	definition.display_name = "Test Tech"
	definition.resource_cost = {"wood": 10}
	definition.research_time = 5.0
	return definition


func _valid_age(age_id: StringName = &"age.test", order: int = 2) -> AgeDefinition:
	var definition := AgeDefinition.new()
	definition.age_id = age_id
	definition.display_name = "Test Age"
	definition.order = order
	definition.resource_cost = {"wood": 10}
	definition.research_time = 4.0
	return definition


func test_base_and_content_resource_contract() -> void:
	var base := BaseResource.new()
	assert_eq(base.icon_path, "")
	assert_eq(base.tags, [] as Array[StringName])
	assert_eq(base.get_resource_id(), &"")
	assert_eq(base.get_display_name(), "")
	assert_eq(base.get_description(), "")
	assert_true(base.validate().is_empty())
	assert_true(base.is_valid())
	assert_false(base.has_tag(&"medieval"))
	base.tags = [&"medieval"] as Array[StringName]
	assert_true(base.has_tag(&"medieval"))
	assert_true(base.has_valid_icon(), "empty icon_path is valid")
	base.icon_path = "res://data/units/worker.tres"
	assert_true(base.has_valid_icon(), "existing icon path is valid")
	base.icon_path = "res://missing/icon.png"
	assert_false(base.has_valid_icon())

	var content := ContentResource.new()
	assert_true(content is BaseResource)
	assert_true(content.enabled)
	assert_eq(content.get_content_kind(), &"content")
	assert_eq(content.get_model_key(), &"")
	content.enabled = false
	assert_false(content.enabled)

	var tech: TechnologyDefinition = _valid_tech()
	assert_true(tech is ProgressionResource)
	assert_true(tech is ContentResource)
	assert_true(tech is BaseResource)
	assert_eq(tech.get_content_kind(), &"technology")
	assert_eq(tech.get_resource_id(), &"tech.test")
	assert_eq(tech.get_display_name(), "Test Tech")
	var progression: ProgressionResource = tech
	assert_eq(progression.get_research_time(), 5.0)
	assert_eq(progression.resource_cost, {"wood": 10})
	assert_eq(progression.get_cost(), {"wood": 10})
	assert_eq(progression.required_techs, [] as Array[StringName])

	var age: AgeDefinition = _valid_age()
	assert_true(age is ProgressionResource)
	assert_eq(age.get_content_kind(), &"age")
	assert_eq(age.get_resource_id(), &"age.test")
	assert_eq(age.get_research_time(), 4.0)

	var unit: UnitDefinition = _valid_unit()
	assert_true(unit is ContentResource)
	assert_eq(unit.get_content_kind(), &"unit")
	assert_eq(unit.get_resource_id(), &"unit.test")
	assert_eq(unit.get_model_key(), &"militia")

	var building: BuildingDefinition = _valid_building()
	assert_true(building is ContentResource)
	assert_eq(building.get_content_kind(), &"building")
	assert_eq(building.get_resource_id(), &"building.test")
	assert_eq(building.get_model_key(), &"campfire")

	var hero: HeroDefinition = _valid_hero()
	assert_true(hero is ContentResource)
	assert_eq(hero.get_content_kind(), &"hero")
	assert_eq(hero.get_resource_id(), &"hero.test")
	assert_eq(hero.get_model_key(), &"")

	var spec: WorkerSpecializationDefinition = _valid_spec()
	assert_true(spec is ContentResource)
	assert_eq(spec.get_content_kind(), &"specialization")
	assert_eq(spec.get_resource_id(), &"worker.test")
	assert_eq(spec.get_model_key(), &"")


func test_authored_resources_use_canonical_hierarchy() -> void:
	var technologies: Dictionary = SkirmishContentRegistry.get_technology_definitions()
	assert_eq(technologies.size(), 20)
	for tech_id: StringName in technologies.keys():
		var tech: TechnologyDefinition = technologies[tech_id] as TechnologyDefinition
		assert_not_null(tech, "missing tech %s" % String(tech_id))
		if tech == null:
			continue
		assert_true(tech is ProgressionResource)
		assert_eq(tech.get_resource_id(), tech_id)
		assert_eq(tech.validate(), PackedStringArray(), "tech %s" % String(tech_id))
	var ages: Dictionary = SkirmishContentRegistry.get_age_definitions()
	assert_eq(ages.size(), 4)
	for age_id: StringName in ages.keys():
		var age: AgeDefinition = ages[age_id] as AgeDefinition
		assert_not_null(age)
		if age == null:
			continue
		assert_true(age is ProgressionResource)
		assert_eq(age.get_resource_id(), age_id)
		assert_eq(age.validate(), PackedStringArray(), "age %s" % String(age_id))
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	assert_greater(float(units.size()), 0.0)
	for unit_id: StringName in units.keys():
		var unit: UnitDefinition = units[unit_id] as UnitDefinition
		assert_true(unit is ContentResource)
		assert_eq(unit.get_resource_id(), unit_id)
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	assert_greater(float(buildings.size()), 0.0)
	for building_id: StringName in buildings.keys():
		var building: BuildingDefinition = buildings[building_id] as BuildingDefinition
		assert_true(building is ContentResource)
		assert_eq(building.get_resource_id(), building_id)
	var specs: Dictionary = SkirmishContentRegistry.get_worker_specialization_definitions()
	assert_eq(specs.size(), 7)
	for spec_id: StringName in specs.keys():
		var spec: WorkerSpecializationDefinition = specs[spec_id] as WorkerSpecializationDefinition
		assert_true(spec is ContentResource)
		assert_eq(spec.get_resource_id(), spec_id)


func test_unit_definition_field_manifest() -> void:
	var unit: UnitDefinition = _valid_unit()
	assert_eq(unit.damage_type, &"slash")
	assert_eq(unit.armor_type, &"light")
	assert_eq(unit.bonus_damage_by_tag, {})
	assert_eq(unit.ability_ids, [] as Array[StringName])
	assert_eq(unit.preferred_formation, &"line")
	assert_eq(unit.iron_cost, 0)
	assert_eq(unit.mana_cost, 0)
	assert_eq(unit.validate(), PackedStringArray())
	assert_eq(unit.get_tag_damage_multiplier([&"cavalry"] as Array[StringName]), 1.0)
	assert_false(unit.is_naval())
	assert_false(unit.is_worker())

	# Cost only extends beyond the legacy 3 keys when iron/mana are positive.
	assert_eq(unit.get_cost(), {"wood": 0, "stone": 0, "gold": 0})
	unit.iron_cost = 15
	unit.mana_cost = 5
	assert_eq(unit.get_cost(), {"wood": 0, "stone": 0, "gold": 0, "iron": 15, "mana": 5})
	unit.iron_cost = -1
	assert_false(unit.is_valid(), "negative iron cost rejected")
	unit.iron_cost = 0
	unit.mana_cost = 0

	for damage_type: StringName in [&"pierce", &"slash", &"blunt", &"siege", &"magic", &"fire"]:
		var typed: UnitDefinition = _valid_unit()
		typed.damage_type = damage_type
		assert_true(typed.is_valid(), "damage type %s accepted" % String(damage_type))
	for armor_type: StringName in [&"light", &"medium", &"heavy", &"fortified", &"ethereal"]:
		var armored: UnitDefinition = _valid_unit()
		armored.armor_type = armor_type
		assert_true(armored.is_valid(), "armor type %s accepted" % String(armor_type))
	for formation: StringName in [&"line", &"wedge", &"shield_wall", &"loose"]:
		var formed: UnitDefinition = _valid_unit()
		formed.preferred_formation = formation
		assert_true(formed.is_valid(), "formation %s accepted" % String(formation))

	var bad: UnitDefinition = _valid_unit()
	bad.damage_type = &"arcane"
	assert_false(bad.is_valid(), "unknown damage type rejected")
	bad = _valid_unit()
	bad.armor_type = &"paper"
	assert_false(bad.is_valid(), "unknown armor type rejected")
	bad = _valid_unit()
	bad.preferred_formation = &"blob"
	assert_false(bad.is_valid(), "unknown formation rejected")

	unit.bonus_damage_by_tag = {&"cavalry": 1.5, "siege": 1.25}
	assert_true(unit.is_valid(), "valid tag bonuses accepted")
	assert_almost_eq(unit.get_tag_damage_multiplier([&"cavalry"] as Array[StringName]), 1.5)
	assert_almost_eq(
		unit.get_tag_damage_multiplier([&"cavalry", &"siege"] as Array[StringName]),
		1.875
	)
	assert_almost_eq(unit.get_tag_damage_multiplier([&"infantry"] as Array[StringName]), 1.0)
	assert_eq(unit.get_tag_damage_multiplier([] as Array[StringName]), 1.0)
	unit.bonus_damage_by_tag = {&"cavalry": 0.01}
	assert_false(unit.is_valid(), "out-of-range tag bonus rejected")
	unit.bonus_damage_by_tag = {&"cavalry": "high"}
	assert_false(unit.is_valid(), "non-numeric tag bonus rejected")
	unit.bonus_damage_by_tag = {"": 1.5}
	assert_false(unit.is_valid(), "empty tag key rejected")
	unit.bonus_damage_by_tag = {}
	var abilities: Array[StringName] = [&"ability.rally_cry", &"ability.rally_cry"]
	unit.ability_ids = abilities
	assert_false(unit.is_valid(), "duplicate ability ids rejected")


func test_building_definition_field_manifest() -> void:
	var building: BuildingDefinition = _valid_building()
	assert_eq(building.armor_type, &"fortified")
	assert_eq(building.iron_cost, 0)
	assert_eq(building.mana_cost, 0)
	assert_eq(building.aura_ability_id, &"")
	assert_eq(building.validate(), PackedStringArray())
	assert_false(building.has_aura())
	assert_eq(building.get_cost(), {"wood": 0, "stone": 0, "gold": 0})
	building.iron_cost = 20
	building.mana_cost = 10
	assert_eq(building.get_cost(), {"wood": 0, "stone": 0, "gold": 0, "iron": 20, "mana": 10})
	building.aura_ability_id = &"ability.command_aura"
	assert_true(building.has_aura())
	building.iron_cost = -1
	assert_false(building.is_valid(), "negative iron cost rejected")
	building.iron_cost = 0
	building.mana_cost = 0
	building.armor_type = &"plate"
	assert_false(building.is_valid(), "unknown armor type rejected")
	building.armor_type = &"fortified"

	var dropoffs: Array[StringName] = [&"wood", &"fish", &"iron", &"mana"]
	building.dropoff_kinds = dropoffs
	assert_true(building.is_valid(), "fish/iron/mana dropoff kinds accepted")
	assert_true(building.accepts_dropoff(&"fish"))
	assert_false(building.accepts_dropoff(&"food"))
	building.dropoff_kinds = [&"gems"] as Array[StringName]
	assert_false(building.is_valid(), "unknown dropoff kind rejected")


func test_hero_definition_field_manifest() -> void:
	var hero: HeroDefinition = _valid_hero()
	assert_eq(hero.hero_class, &"knight")
	assert_eq(hero.ability_ids, [] as Array[StringName])
	assert_eq(hero.max_level, 10)
	assert_eq(hero.base_xp_to_level, 100)
	assert_almost_eq(hero.xp_growth_multiplier, 1.35)
	assert_almost_eq(hero.command_aura_radius, 6.0)
	assert_almost_eq(hero.command_aura_morale_bonus, 8.0)
	assert_almost_eq(hero.command_aura_damage_multiplier, 1.05)
	assert_eq(hero.relic_slots, 3)
	assert_eq(hero.starting_relic_ids, [] as Array[StringName])
	assert_eq(hero.damage_type, &"slash")
	assert_eq(hero.armor_type, &"heavy")
	assert_true(hero.has_command_aura())
	assert_eq(hero.validate(), PackedStringArray())

	for hero_class: StringName in [&"knight", &"ranger", &"rogue", &"commander"]:
		var typed: HeroDefinition = _valid_hero()
		typed.hero_class = hero_class
		assert_true(typed.is_valid(), "hero class %s accepted" % String(hero_class))
	var bad: HeroDefinition = _valid_hero()
	bad.hero_class = &"wizard"
	assert_false(bad.is_valid(), "unknown hero class rejected")
	bad = _valid_hero()
	bad.damage_type = &"cosmic"
	assert_false(bad.is_valid(), "unknown damage type rejected")
	bad = _valid_hero()
	bad.armor_type = &"cloth"
	assert_false(bad.is_valid(), "unknown armor type rejected")
	bad = _valid_hero()
	bad.max_level = 0
	assert_false(bad.is_valid(), "max_level must be >= 1")
	bad = _valid_hero()
	bad.base_xp_to_level = 0
	assert_false(bad.is_valid(), "base_xp_to_level must be >= 1")
	bad = _valid_hero()
	bad.xp_growth_multiplier = 1.0
	bad.xp_growth_multiplier = NAN
	assert_false(bad.is_valid(), "non-finite xp growth rejected")
	bad = _valid_hero()
	bad.command_aura_damage_multiplier = 0.5
	assert_false(bad.is_valid(), "aura damage multiplier below 1 rejected")
	bad = _valid_hero()
	bad.command_aura_radius = 0.0
	assert_false(bad.has_command_aura())
	bad = _valid_hero()
	bad.relic_slots = -1
	assert_false(bad.is_valid(), "negative relic slots rejected")
	bad = _valid_hero()
	var relics: Array[StringName] = [&"relic.sunstone", &"relic.sunstone"]
	bad.starting_relic_ids = relics
	assert_false(bad.is_valid(), "duplicate starting relics rejected")


func test_worker_specialization_definition_field_manifest() -> void:
	var spec: WorkerSpecializationDefinition = _valid_spec()
	assert_almost_eq(spec.gold_income_multiplier, 1.0)
	assert_almost_eq(spec.research_speed_multiplier, 1.0)
	assert_almost_eq(spec.trade_bonus_multiplier, 1.0)
	assert_true(spec.is_valid())
	assert_eq(spec.get_bonus_summary(), "No bonus")
	for kind: StringName in [&"fish", &"iron", &"mana"]:
		assert_true(WorkerSpecializationDefinition.VALID_RESOURCE_KINDS.has(kind))
		var gathered: WorkerSpecializationDefinition = _valid_spec()
		gathered.bonus_resources = [kind] as Array[StringName]
		gathered.gather_rate_multiplier = 1.5
		assert_true(gathered.is_valid(), "kind %s accepted" % String(kind))
	assert_false(WorkerSpecializationDefinition.VALID_RESOURCE_KINDS.has(&"food"))
	for field: String in ["gold_income_multiplier", "research_speed_multiplier", "trade_bonus_multiplier"]:
		var bad: WorkerSpecializationDefinition = _valid_spec()
		bad.set(field, 0.4)
		assert_false(bad.is_valid(), "%s below range rejected" % field)
		bad.set(field, 5.1)
		assert_false(bad.is_valid(), "%s above range rejected" % field)
		bad.set(field, NAN)
		assert_false(bad.is_valid(), "%s non-finite rejected" % field)
		bad.set(field, 1.25)
		assert_true(bad.is_valid(), "%s in range accepted" % field)
	spec.gold_income_multiplier = 0.0
	spec.research_speed_multiplier = NAN
	spec.trade_bonus_multiplier = 99.0
	assert_almost_eq(spec.get_gold_income_multiplier(), 1.0)
	assert_almost_eq(spec.get_research_speed_multiplier(), 1.0)
	assert_almost_eq(spec.get_trade_bonus_multiplier(), 1.0)
