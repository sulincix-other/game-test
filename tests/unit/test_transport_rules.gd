extends "res://tests/framework/test_case.gd"
## Pure rules + authored-data contract tests for the troop transport ship:
## TransportRules cargo/capacity rules, siege exclusion, technology upgrades
## (5 -> 8 -> 12), definitions validation, Dock/Shipyard/age wiring and model.

const TRANSPORT_ID: StringName = &"unit.transport_ship"
const REINFORCED_TECH: StringName = &"tech.reinforced_transports"
const ARMORED_TECH: StringName = &"tech.armored_transports"
const SIEGE_IDS: Array[StringName] = [
	&"unit.catapult", &"unit.trebuchet", &"unit.battering_ram",
	&"unit.ballista", &"unit.scorpion", &"unit.bombard", &"unit.fire_thrower",
]
const LEGACY_SHIP_IDS: Array[StringName] = [
	&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship", &"unit.fire_ship",
	&"unit.flagship", &"unit.scout_skiff", &"unit.merchant_cog",
	&"unit.ballista_galley", &"unit.turtle_ship", &"unit.bombard_galleon",
]
const ALLOWED_LAND_IDS: Array[StringName] = [
	&"unit.worker", &"unit.militia", &"unit.swordsman", &"unit.spearman",
	&"unit.archer", &"unit.crossbowman", &"unit.cavalry", &"unit.healer",
	&"unit.monk", &"unit.priest", &"unit.paladin", &"unit.war_hound",
]


func _make_land(role: StringName = &"infantry", capacity: int = 0) -> UnitDefinition:
	var definition := UnitDefinition.new()
	definition.unit_id = &"unit.test_land"
	definition.display_name = "Test Land"
	definition.role = role
	definition.model_key = &"unit.test_land"
	definition.transport_capacity = capacity
	return definition


func _make_ship(capacity: int = 5) -> UnitDefinition:
	var definition := UnitDefinition.new()
	definition.unit_id = &"unit.test_ship"
	definition.display_name = "Test Ship"
	definition.role = &"naval"
	definition.model_key = &"unit.test_ship"
	definition.movement_domain = &"naval"
	definition.transport_capacity = capacity
	return definition


func _make_tech(tech_id: StringName, bonus: int) -> TechnologyDefinition:
	var definition := TechnologyDefinition.new()
	definition.tech_id = tech_id
	definition.display_name = String(tech_id)
	definition.description = "Synthetic transport tech."
	definition.required_building = &"building.dock"
	definition.resource_cost = {"wood": 10, "gold": 5}
	definition.research_time = 5.0
	definition.transport_capacity_bonus = bonus
	return definition


func test_unit_definition_transport_capacity_validation_and_defaults() -> void:
	var land: UnitDefinition = _make_land()
	assert_eq(land.transport_capacity, 0, "legacy default capacity is 0")
	assert_true(land.validate().is_empty(), "legacy land unit valid: %s" % str(land.validate()))
	assert_false(land.is_transport())
	var ship: UnitDefinition = _make_ship(5)
	assert_eq(ship.transport_capacity, 5)
	assert_true(ship.validate().is_empty(), "transport ship valid: %s" % str(ship.validate()))
	assert_true(ship.is_transport(), "naval + capacity > 0 is a transport")
	assert_false(_make_ship(0).is_transport(), "legacy ship with 0 authored capacity is not a transport")
	for good_capacity: int in [0, 1, 5, 12, 20]:
		ship.transport_capacity = good_capacity
		assert_true(ship.validate().is_empty(), "capacity %d valid" % good_capacity)
	ship.transport_capacity = 20
	assert_true(_make_ship(20).is_transport())
	for bad_capacity: int in [-1, -5, 21, 99]:
		var bad_ship: UnitDefinition = _make_ship(bad_capacity)
		var errors: PackedStringArray = bad_ship.validate()
		assert_false(errors.is_empty(), "capacity %d rejected" % bad_capacity)
		assert_true(str(errors).contains("transport_capacity"), "error names transport_capacity: %s" % str(errors))
	var bad_land: UnitDefinition = _make_land(&"infantry", 5)
	var land_errors: PackedStringArray = bad_land.validate()
	assert_false(land_errors.is_empty(), "land unit with capacity rejected")
	assert_true(str(land_errors).contains("non-naval"), "land capacity error explains naval-only: %s" % str(land_errors))
	bad_land.transport_capacity = 0
	assert_true(bad_land.validate().is_empty(), "clearing capacity restores validity")


func test_technology_definition_transport_bonus_validation() -> void:
	var tech := TechnologyDefinition.new()
	assert_eq(tech.transport_capacity_bonus, 0, "default bonus is zero")
	tech.tech_id = &"tech.test_transport"
	tech.display_name = "Test Transport"
	tech.resource_cost = {"wood": 10}
	tech.research_time = 5.0
	assert_true(tech.validate().is_empty(), "zero bonus valid: %s" % str(tech.validate()))
	for good_bonus: int in [0, 1, 3, 4, 12, 20]:
		tech.transport_capacity_bonus = good_bonus
		assert_true(tech.validate().is_empty(), "bonus %d valid" % good_bonus)
		assert_eq(tech.get_effect_keys(), [] as Array[String], "transport bonus is not a stat_modifier key")
	for bad_bonus: int in [-1, -10, 21, 50]:
		tech.transport_capacity_bonus = bad_bonus
		var errors: PackedStringArray = tech.validate()
		assert_false(errors.is_empty(), "bonus %d rejected" % bad_bonus)
		assert_true(str(errors).contains("transport_capacity_bonus"), "error names transport_capacity_bonus: %s" % str(errors))
	tech.transport_capacity_bonus = 3
	tech.stat_modifiers = {"gather_rate_multiplier": 1.1}
	assert_true(tech.validate().is_empty(), "bonus and stat_modifiers coexist")
	assert_eq(tech.get_effect_keys(), ["gather_rate_multiplier"] as Array[String])


func test_transport_capacity_base_bonus_stacking_and_clamp() -> void:
	var transport: UnitDefinition = _make_ship(5)
	var tagged: UnitDefinition = _make_ship(0)
	tagged.tags = [&"naval", &"ship", &"transport"] as Array[StringName]
	var legacy: UnitDefinition = _make_ship(0)
	assert_eq(TransportRules.get_authored_capacity(transport), 5)
	assert_eq(TransportRules.get_base_capacity(transport), 5, "transport ship base is 5")
	assert_eq(TransportRules.get_base_capacity(tagged), 5, "transport tag without capacity falls back to 5")
	assert_eq(TransportRules.get_base_capacity(legacy), 4, "legacy ship keeps 4 slots")
	assert_eq(TransportRules.get_base_capacity(_make_land()), 0, "land unit is not a ship")
	assert_eq(TransportRules.get_base_capacity(null), 0)
	assert_eq(TransportRules.get_capacity(5, 0), 5)
	assert_eq(TransportRules.get_capacity(5, 3), 8, "first upgrade 5 -> 8")
	assert_eq(TransportRules.get_capacity(5, 3 + 4), 12, "both upgrades 5 -> 8 -> 12")
	assert_eq(TransportRules.get_capacity(4, 0), 4)
	assert_eq(TransportRules.get_capacity(4, 7), 11, "legacy 4 + bonuses = 11")
	assert_eq(TransportRules.get_capacity(5, 30), 20, "clamped to hard cap 20")
	assert_eq(TransportRules.get_capacity(20, 5), 20, "cap never exceeded")
	assert_eq(TransportRules.get_capacity(5, -3), 5, "negative bonus ignored")
	assert_eq(TransportRules.get_capacity(0, 7), 0, "non-ship stays at 0")
	assert_eq(TransportRules.get_ship_capacity(transport, 0), 5)
	assert_eq(TransportRules.get_ship_capacity(transport, 7), 12)
	assert_eq(TransportRules.get_free_slots(5, 0), 5)
	assert_eq(TransportRules.get_free_slots(5, 5), 0)
	assert_eq(TransportRules.get_free_slots(5, 9), 0)
	assert_true(TransportRules.can_board(4, 5), "fifth passenger fits")
	assert_false(TransportRules.can_board(5, 5), "sixth passenger rejected at capacity 5")
	assert_true(TransportRules.can_board(11, 12), "twelfth passenger fits after upgrades")
	assert_false(TransportRules.can_board(12, 12), "thirteenth passenger rejected at capacity 12")

	var bonus_a := _make_tech(&"tech.bonus_a", 3)
	var bonus_b := _make_tech(&"tech.bonus_b", 4)
	var bonus_zero := _make_tech(&"tech.bonus_zero", 0)
	var bonus_bad := _make_tech(&"tech.bonus_bad", -5)
	var defs: Dictionary = {
		&"tech.bonus_a": bonus_a, &"tech.bonus_b": bonus_b,
		&"tech.bonus_zero": bonus_zero, &"tech.bonus_bad": bonus_bad,
	}
	assert_eq(TransportRules.capacity_bonus_from_technologies([], defs), 0)
	assert_eq(TransportRules.capacity_bonus_from_technologies([&"tech.bonus_a"], defs), 3)
	assert_eq(TransportRules.capacity_bonus_from_technologies([&"tech.bonus_a", &"tech.bonus_b"], defs), 7)
	assert_eq(TransportRules.capacity_bonus_from_technologies([&"tech.bonus_b", &"tech.bonus_a"], defs), 7, "order independent")
	assert_eq(TransportRules.capacity_bonus_from_technologies([&"tech.bonus_b", &"tech.bonus_b", &"tech.bonus_a"], defs), 7, "duplicates counted once")
	assert_eq(TransportRules.capacity_bonus_from_technologies([
		&"tech.bonus_a", &"tech.unknown", &"", &"tech.bonus_zero", &"tech.bonus_bad",
	], defs), 3, "unknown/zero/invalid ignored")
	assert_eq(TransportRules.capacity_bonus_from_technologies([bonus_a, bonus_b, bonus_a], {}), 7, "direct definitions accepted")
	var many: Array[TechnologyDefinition] = []
	var many_ids: Array[StringName] = []
	for index: int in range(4):
		many.append(_make_tech(StringName("tech.many_%d" % index), 10))
		many_ids.append(StringName("tech.many_%d" % index))
	var many_defs: Dictionary = {}
	for definition: TechnologyDefinition in many:
		many_defs[definition.tech_id] = definition
	assert_eq(TransportRules.capacity_bonus_from_technologies(many_ids, many_defs), 20, "total bonus clamps to hard cap")
	var typed_ids: Array[StringName] = [REINFORCED_TECH, ARMORED_TECH]
	assert_eq(TransportRules.capacity_bonus_from_technologies(typed_ids), 7, "typed tech id array accepted")
	assert_eq(TransportRules.capacity_bonus_from_technologies([REINFORCED_TECH]), 3, "registry resolves reinforced transport")
	assert_eq(TransportRules.capacity_bonus_from_technologies([ARMORED_TECH]), 4, "registry resolves armored transport")
	assert_eq(TransportRules.capacity_bonus_from_technologies([REINFORCED_TECH, ARMORED_TECH]), 7, "authored techs stack 3 + 4")
	assert_eq(TransportRules.capacity_bonus_from_technologies([REINFORCED_TECH, ARMORED_TECH, &"tech.missing"]), 7)
	assert_eq(TransportRules.capacity_bonus_from_technologies([REINFORCED_TECH, ARMORED_TECH]), 7, "deterministic repeat")


func test_transport_embark_eligibility_rejects_siege_naval_and_heroes() -> void:
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	assert_eq(units.size(), 69, "69 units including the new transport ship")
	var allowed_checked: int = 0
	var rejected_checked: int = 0
	for raw_id: Variant in units.keys():
		var unit_id: StringName = StringName(str(raw_id))
		var definition: UnitDefinition = units[raw_id] as UnitDefinition
		assert_not_null(definition)
		if definition == null:
			continue
		var expected: bool = definition.role != &"siege" and definition.movement_domain == &"land"
		assert_eq(
			TransportRules.can_embark_unit(definition), expected,
			"%s embark eligibility matches land + non-siege" % String(unit_id)
		)
		if expected:
			allowed_checked += 1
		else:
			rejected_checked += 1
	assert_greater(float(allowed_checked), 40.0, "most land units may board")
	assert_greater(float(rejected_checked), 10.0, "siege + naval ships rejected")
	for unit_id: StringName in ALLOWED_LAND_IDS:
		var allowed: UnitDefinition = units.get(unit_id) as UnitDefinition
		assert_not_null(allowed, "land fixture %s exists" % String(unit_id))
		if allowed != null:
			assert_true(TransportRules.can_embark_unit(allowed), "%s may board a transport" % String(unit_id))
	for unit_id: StringName in SIEGE_IDS:
		var siege: UnitDefinition = units.get(unit_id) as UnitDefinition
		assert_not_null(siege, "siege fixture %s exists" % String(unit_id))
		if siege != null:
			assert_eq(siege.role, &"siege", "%s is authored as siege role" % String(unit_id))
			assert_true(TransportRules.is_siege_weapon(siege), "%s is a siege weapon" % String(unit_id))
			assert_false(TransportRules.can_embark_unit(siege), "%s cannot board" % String(unit_id))
	for unit_id: StringName in LEGACY_SHIP_IDS + [TRANSPORT_ID]:
		var ship: UnitDefinition = units.get(unit_id) as UnitDefinition
		assert_not_null(ship, "ship fixture %s exists" % String(unit_id))
		if ship != null:
			assert_true(TransportRules.is_naval(ship), "%s is naval" % String(unit_id))
			assert_false(TransportRules.can_embark_unit(ship), "%s (naval) cannot be cargo" % String(unit_id))
			if unit_id == TRANSPORT_ID:
				assert_true(TransportRules.is_transport_ship(ship), "transport ship detected")

	# Duck-typed fixtures: role, tags, explicit siege ids and hero markers.
	assert_false(TransportRules.can_embark_unit(null))
	assert_false(TransportRules.can_embark_unit({}))
	assert_true(TransportRules.can_embark_unit({"movement_domain": &"land", "role": &"infantry"}))
	assert_true(TransportRules.can_embark_unit({"role": &"infantry"}))
	assert_true(TransportRules.can_embark_unit({"role": &"worker"}))
	assert_true(TransportRules.can_embark_unit({"role": &"cavalry", "tags": [&"cavalry"]}))
	assert_true(TransportRules.can_embark_unit({"role": &"support", "tags": ["support"]}))
	assert_false(TransportRules.can_embark_unit({"role": &"siege"}))
	assert_false(TransportRules.can_embark_unit({"role": &"infantry", "tags": [&"siege"]}))
	assert_false(TransportRules.can_embark_unit({"role": &"infantry", "tags": [&"ram"]}))
	assert_false(TransportRules.can_embark_unit({"role": &"infantry", "unit_id": &"unit.catapult"}))
	for siege_id: StringName in SIEGE_IDS:
		assert_true(TransportRules.is_siege_weapon({"role": &"infantry", "unit_id": siege_id}), "explicit siege id %s" % String(siege_id))
	assert_false(TransportRules.can_embark_unit({"role": &"infantry", "tags": [&"hero"]}))
	assert_false(TransportRules.can_embark_unit({"role": &"hero"}))
	assert_false(TransportRules.can_embark_unit({"role": &"infantry", "hero_id": &"hero.knight"}))
	assert_false(TransportRules.can_embark_unit({"role": &"naval", "movement_domain": &"naval"}))
	assert_false(TransportRules.can_embark_unit({"role": &"worker", "movement_domain": &"naval"}))
	assert_true(TransportRules.is_naval({"role": &"naval"}))
	assert_true(TransportRules.is_naval({"movement_domain": &"naval"}))
	assert_false(TransportRules.is_naval({"movement_domain": &"land"}))
	assert_false(TransportRules.is_naval(null))
	assert_false(TransportRules.is_siege_weapon(null))
	assert_false(TransportRules.is_siege_weapon({"role": &"archer", "tags": [&"ranged"]}))
	assert_false(TransportRules.is_transport_ship({"role": &"infantry", "transport_capacity": 5}))
	assert_true(TransportRules.is_transport_ship({"role": &"naval", "movement_domain": &"naval", "transport_capacity": 5}))
	assert_true(TransportRules.is_transport_ship({"role": &"naval", "tags": [&"transport"]}))


func test_authored_transport_ship_technologies_and_wiring() -> void:
	assert_eq(SkirmishContentRegistry.UNIT_FILES.size(), 69, "69 units = 61 shared + 8 nation-unique")
	assert_eq(SkirmishContentRegistry.TECHNOLOGY_FILES.size(), 22, "20 existing + 2 transport upgrades")
	var unit_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(TRANSPORT_ID)
	assert_not_null(unit_def, "unit.transport_ship registered")
	if unit_def == null:
		return
	assert_eq(unit_def.validate(), PackedStringArray(), "transport ship validates")
	assert_eq(unit_def.display_name, "Troop Transport")
	assert_eq(unit_def.role, &"naval")
	assert_eq(unit_def.model_key, TRANSPORT_ID)
	assert_eq(unit_def.movement_domain, &"naval")
	assert_true(unit_def.is_naval())
	assert_true(unit_def.is_transport())
	assert_almost_eq(unit_def.max_health, 240.0)
	assert_almost_eq(unit_def.move_speed, 4.6)
	assert_almost_eq(unit_def.attack_damage, 0.0)
	assert_almost_eq(unit_def.attack_range, 4.0)
	assert_almost_eq(unit_def.attack_interval, 1.5)
	assert_almost_eq(unit_def.vision_range, 10.0)
	assert_eq(unit_def.wood_cost, 55)
	assert_eq(unit_def.stone_cost, 0)
	assert_eq(unit_def.gold_cost, 20)
	assert_eq(unit_def.food_cost, 0)
	assert_almost_eq(unit_def.train_time_seconds, 16.0)
	assert_eq(unit_def.population_cost, 1)
	assert_eq(unit_def.transport_capacity, 5)
	assert_true(unit_def.tags.has(&"naval") and unit_def.tags.has(&"ship") and unit_def.tags.has(&"transport"))
	assert_false(TransportRules.can_embark_unit(unit_def), "transport ship itself is not cargo")

	for ship_id: StringName in LEGACY_SHIP_IDS:
		var legacy: UnitDefinition = SkirmishContentRegistry.get_unit_definition(ship_id)
		assert_not_null(legacy, "legacy ship %s" % String(ship_id))
		if legacy != null:
			assert_eq(legacy.transport_capacity, 0, "%s keeps authored default capacity 0" % String(ship_id))
			assert_false(legacy.is_transport())
			assert_eq(TransportRules.get_base_capacity(legacy), 4, "%s legacy fallback capacity 4" % String(ship_id))

	var reinforced: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(REINFORCED_TECH)
	var armored: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(ARMORED_TECH)
	assert_not_null(reinforced, "reinforced transports tech registered")
	assert_not_null(armored, "armored transports tech registered")
	if reinforced == null or armored == null:
		return
	assert_eq(reinforced.validate(), PackedStringArray(), "reinforced tech validates")
	assert_eq(armored.validate(), PackedStringArray(), "armored tech validates")
	assert_eq(reinforced.display_name, "Reinforced Transports")
	assert_eq(reinforced.tier, 2)
	assert_eq(reinforced.transport_capacity_bonus, 3)
	assert_eq(reinforced.required_building, &"building.dock")
	assert_true(reinforced.prerequisite_techs.is_empty())
	assert_eq(reinforced.research_time, 22.0)
	assert_eq(reinforced.get_cost().get("wood"), 60)
	assert_eq(reinforced.get_cost().get("gold"), 30)
	assert_eq(reinforced.stat_modifiers, {})
	assert_eq(armored.display_name, "Armored Transports")
	assert_eq(armored.tier, 3)
	assert_eq(armored.transport_capacity_bonus, 4)
	assert_eq(armored.required_building, &"building.dock")
	assert_eq(armored.prerequisite_techs, [REINFORCED_TECH] as Array[StringName])
	assert_eq(armored.research_time, 30.0)
	assert_eq(armored.get_cost().get("wood"), 90)
	assert_eq(armored.get_cost().get("stone"), 25)
	assert_eq(armored.get_cost().get("gold"), 60)
	assert_eq(armored.stat_modifiers, {})
	assert_eq(TransportRules.get_ship_capacity(unit_def, 0), 5, "starts at 5")
	assert_eq(TransportRules.get_ship_capacity(unit_def, TransportRules.capacity_bonus_from_technologies([REINFORCED_TECH])), 8, "upgrade 1 -> 8")
	assert_eq(TransportRules.get_ship_capacity(unit_def, TransportRules.capacity_bonus_from_technologies([REINFORCED_TECH, ARMORED_TECH])), 12, "upgrade 2 -> 12")

	var feudal: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.feudal")
	var castle: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.castle")
	assert_not_null(feudal)
	assert_not_null(castle)
	if feudal != null and castle != null:
		assert_true(feudal.unlocked_units.has(TRANSPORT_ID), "Feudal unlocks transport ship")
		assert_true(feudal.unlocked_technologies.has(REINFORCED_TECH), "Feudal unlocks reinforced transports")
		assert_true(castle.unlocked_technologies.has(ARMORED_TECH), "Castle unlocks armored transports")
		assert_false(castle.unlocked_technologies.has(REINFORCED_TECH), "reinforced stays Feudal")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(TRANSPORT_ID).age_id, &"age.feudal")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(REINFORCED_TECH).age_id, &"age.feudal")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(ARMORED_TECH).age_id, &"age.castle")

	var dock: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.dock")
	var shipyard: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.shipyard")
	assert_not_null(dock)
	assert_not_null(shipyard)
	if dock != null and shipyard != null:
		assert_eq(dock.trains.size(), 10, "Dock trains 10 hulls")
		assert_eq(shipyard.trains.size(), 11, "Shipyard trains 11 hulls")
		assert_true(dock.trains.has(TRANSPORT_ID), "Dock trains transport ship")
		assert_true(shipyard.trains.has(TRANSPORT_ID), "Shipyard trains transport ship")
		assert_eq(dock.trains.find(TRANSPORT_ID), 1, "transport follows fishing boat in Dock list")
		assert_eq(shipyard.trains.find(TRANSPORT_ID), 1, "transport follows fishing boat in Shipyard list")
		assert_eq(dock.validate(), PackedStringArray())
		assert_eq(shipyard.validate(), PackedStringArray())

	assert_true(PlaceholderModelFactory.is_known_key(TRANSPORT_ID), "model key registered")
	assert_eq(PlaceholderModelFactory.get_display_name(TRANSPORT_ID), "Troop Transport")
	var model: Node3D = PlaceholderModelFactory.build_character_model(TRANSPORT_ID)
	assert_not_null(model, "transport ship model builds")
	if model != null:
		var bounds: AABB = _model_aabb(model)
		assert_true(bounds.position.y > -0.45 and bounds.position.y < 0.25, "keel sits at waterline (min y %.2f)" % bounds.position.y)
		assert_true(bounds.size.y >= 1.8 and bounds.size.y <= 4.2, "ship height %.2f within naval bounds" % bounds.size.y)
		assert_true(bounds.size.z >= 2.4 and bounds.size.z <= 4.6, "hull length %.2f within naval bounds" % bounds.size.z)
		assert_true(bounds.size.x >= 0.9 and bounds.size.x <= 1.55, "broad beam %.2f within naval bounds" % bounds.size.x)
		assert_true(bounds.size.z > bounds.size.x * 1.6, "reads as a long hull (%.2f x %.2f)" % [bounds.size.x, bounds.size.z])
		var mesh_count: int = PlaceholderModelFactory.count_meshes(model)
		assert_true(mesh_count >= 30 and mesh_count < 145, "mesh count %d in ship range" % mesh_count)
		var flagship: Node3D = PlaceholderModelFactory.build_character_model(&"unit.flagship")
		if flagship != null:
			assert_true(mesh_count < PlaceholderModelFactory.count_meshes(flagship), "transport stays below flagship mesh detail")
			assert_true(bounds.size.y < _model_aabb(flagship).size.y, "transport stays below flagship height")
			flagship.free()
		var team_blue_meshes: int = 0
		for child: Node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance: MeshInstance3D = child as MeshInstance3D
			if mesh_instance.material_override != null:
				var mat_name: String = String(mesh_instance.material_override.resource_name)
				if mat_name.begins_with("placeholder_team_blue"):
					team_blue_meshes += 1
		assert_greater(float(team_blue_meshes), 0.0, "transport carries team-blue accents")
		var has_troop_deck: bool = model.get_node_or_null("TroopDeck") != null
		var has_ramps: bool = model.get_node_or_null("BoardingRamps") != null
		assert_true(has_troop_deck and has_ramps, "transport has open troop deck and boarding ramps")
		model.free()


func _model_aabb(root: Node3D) -> AABB:
	var boxes: Array[AABB] = []
	_collect_boxes(root, Transform3D.IDENTITY, boxes)
	var result := AABB()
	for index: int in range(boxes.size()):
		result = boxes[index] if index == 0 else result.merge(boxes[index])
	return result


func _collect_boxes(node: Node3D, parent_xform: Transform3D, boxes: Array[AABB]) -> void:
	var current: Transform3D = parent_xform * node.transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		boxes.append(current * (node as MeshInstance3D).mesh.get_aabb())
	for child: Node in node.get_children():
		if child is Node3D:
			_collect_boxes(child as Node3D, current, boxes)
