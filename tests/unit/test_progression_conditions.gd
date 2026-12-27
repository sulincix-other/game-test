extends "res://tests/framework/test_case.gd"
## Tests for canonical progression fields: AgeDefinition cost/time/min_buildings/
## required_techs validation, AgeService gating and authored age conditions.

const ALL_RESOURCE_KINDS: Array[StringName] = [
	&"wood", &"stone", &"gold", &"food", &"iron", &"mana",
]


func _make_age(age_id: StringName, age_order: int) -> AgeDefinition:
	var definition := AgeDefinition.new()
	definition.age_id = age_id
	definition.display_name = "Test %s" % String(age_id)
	definition.description = "Synthetic age."
	definition.order = age_order
	definition.resource_cost = {"wood": 10, "stone": 5, "gold": 2}
	definition.research_time = 4.0
	definition.required_buildings = [] as Array[StringName]
	definition.required_techs = [] as Array[StringName]
	definition.unlocked_units = [] as Array[StringName]
	definition.unlocked_buildings = [] as Array[StringName]
	definition.unlocked_technologies = [] as Array[StringName]
	definition.population_bonus = 0
	return definition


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


func _make_service(definitions: Array[AgeDefinition]) -> AgeService:
	var service: AgeService = AgeService.new()
	service.configure(definitions)
	add_root_node(service)
	service.set_auto_process(false)
	return service


func test_age_definition_canonical_fields_and_legacy_aliases() -> void:
	var age: AgeDefinition = _make_age(&"age.test", 2)
	assert_eq(age.get_cost(), {"wood": 10, "stone": 5, "gold": 2})
	assert_eq(age.get_research_time(), 4.0)
	assert_almost_eq(age.advance_time_seconds, 4.0)
	assert_eq(age.advance_wood_cost, 10)
	assert_eq(age.advance_stone_cost, 5)
	assert_eq(age.advance_gold_cost, 2)
	assert_eq(age.get_advance_cost(), {"wood": 10, "stone": 5, "gold": 2})
	assert_true(age.has_advance_cost())
	assert_false(age.is_first_age())

	# Legacy setters write through to canonical fields.
	age.advance_wood_cost = 20
	age.advance_stone_cost = 15
	age.advance_gold_cost = 7
	age.advance_time_seconds = 9.5
	assert_eq(age.resource_cost, {"wood": 20, "stone": 15, "gold": 7})
	assert_almost_eq(age.research_time, 9.5)
	assert_eq(age.get_cost(), {"wood": 20, "stone": 15, "gold": 7})

	# Canonical extra resource kinds contribute to get_advance_cost only when > 0.
	age.resource_cost = {"wood": 10, "stone": 0, "gold": 0, "iron": 5, "mana": 2, "food": 0}
	assert_eq(age.get_advance_cost(), {"wood": 10, "stone": 0, "gold": 0, "iron": 5, "mana": 2})
	assert_true(age.validate().is_empty(), "valid canonical cost accepted")
	age.resource_cost = {"wood": 0, "stone": 0, "gold": 0}
	assert_eq(age.get_advance_cost(), {"wood": 0, "stone": 0, "gold": 0})
	assert_false(age.has_advance_cost())

	var free_age: AgeDefinition = _make_age(&"age.free", 1)
	free_age.resource_cost = {}
	assert_true(free_age.is_first_age())
	assert_false(free_age.has_advance_cost())
	assert_true(free_age.is_valid(), "first age may be free")


func test_age_definition_validation_rejects_bad_conditions() -> void:
	var baseline: AgeDefinition = _make_age(&"age.valid", 2)
	assert_eq(baseline.validate(), PackedStringArray())

	# Costs: negative and unknown kinds.
	for bad_amount: int in [-1, -50]:
		var bad_cost: AgeDefinition = _make_age(&"age.bad", 2)
		bad_cost.resource_cost = {"wood": bad_amount}
		assert_true(_has_error_containing(bad_cost.validate(), "negative") or _has_error_containing(bad_cost.validate(), "non-negative"), "negative cost %d" % bad_amount)
	for kind: String in ["gems", "population", "Wood"]:
		var bad_kind: AgeDefinition = _make_age(&"age.bad", 2)
		bad_kind.resource_cost = {kind: 5}
		assert_true(_has_error_containing(bad_kind.validate(), "unknown kind"), "unknown cost kind %s" % kind)
	var bad_type: AgeDefinition = _make_age(&"age.bad", 2)
	bad_type.resource_cost = {"wood": "lots"}
	assert_false(bad_type.is_valid(), "non-numeric cost rejected")

	# Research time: finite and positive.
	for bad_time: float in [0.0, -1.0, NAN, INF, -INF]:
		var bad_age: AgeDefinition = _make_age(&"age.bad", 2)
		bad_age.research_time = bad_time
		assert_true(_has_error_containing(bad_age.validate(), "research_time"), "bad time %s" % str(bad_time))
		assert_true(_has_error_containing(bad_age.validate(), "advance_time_seconds"), "legacy time message for %s" % str(bad_time))

	# min_buildings.
	var bad_min: AgeDefinition = _make_age(&"age.bad", 2)
	bad_min.min_buildings = -1
	assert_true(_has_error_containing(bad_min.validate(), "min_buildings"))
	var good_min: AgeDefinition = _make_age(&"age.bad", 2)
	good_min.min_buildings = 3
	assert_true(good_min.is_valid())

	# required_techs: empty and duplicate ids.
	var empty_tech: AgeDefinition = _make_age(&"age.bad", 2)
	empty_tech.required_techs = _ids([""])
	assert_true(_has_error_containing(empty_tech.validate(), "required_techs"))
	var dup_tech: AgeDefinition = _make_age(&"age.bad", 2)
	dup_tech.required_techs = _ids(["tech.agriculture", "tech.agriculture"])
	assert_true(_has_error_containing(dup_tech.validate(), "duplicate"))
	var good_tech: AgeDefinition = _make_age(&"age.bad", 2)
	good_tech.required_techs = _ids(["tech.agriculture", "tech.masonry"])
	assert_true(good_tech.is_valid())

	# All six canonical resource kinds are accepted by validation.
	for kind: StringName in ALL_RESOURCE_KINDS:
		var age_kind: AgeDefinition = _make_age(&"age.bad", 2)
		age_kind.resource_cost = {String(kind): 4}
		assert_true(age_kind.is_valid(), "cost kind %s accepted" % String(kind))


func test_age_service_honors_min_buildings_and_required_techs() -> void:
	var outpost: AgeDefinition = _make_age(&"age.outpost", 1)
	outpost.resource_cost = {}
	var castle: AgeDefinition = _make_age(&"age.castle", 2)
	castle.required_buildings = _ids(["building.barracks"])
	castle.min_buildings = 2
	castle.required_techs = _ids(["tech.agriculture", "tech.masonry"])
	var service: AgeService = _make_service([castle, outpost])

	var started: Array[Dictionary] = []
	service.age_advance_started.connect(func(player_id: int, target_age_id: StringName) -> void:
		started.append({"player": player_id, "target": target_age_id})
	)
	assert_eq(service.get_current_age(1), &"age.outpost")

	# Check order: missing_building, min_buildings, missing_tech, then ok.
	assert_eq(service.can_start_advance(1, []), {"ok": false, "reason": &"missing_building"})
	assert_eq(service.can_start_advance(1, _ids(["building.barracks"])), {"ok": false, "reason": &"min_buildings"})
	var enough_buildings: Array[StringName] = _ids(["building.barracks", "building.campfire"])
	assert_eq(service.can_start_advance(1, enough_buildings), {"ok": false, "reason": &"missing_tech"})
	assert_eq(service.can_start_advance(1, enough_buildings, _ids(["tech.agriculture"])), {"ok": false, "reason": &"missing_tech"})
	assert_eq(service.can_start_advance(1, enough_buildings, _ids(["tech.masonry"])), {"ok": false, "reason": &"missing_tech"})
	var both_techs: Array[StringName] = _ids(["tech.agriculture", "tech.masonry"])
	assert_eq(service.can_start_advance(1, enough_buildings, both_techs), {"ok": true, "reason": &"ok"})

	# start_advance without the optional tech list rejects established tech gates.
	assert_eq(service.start_advance(1, enough_buildings), {"ok": false, "reason": &"missing_tech"})
	assert_eq(started.size(), 0, "rejected advance must not emit started")
	assert_true(bool(service.start_advance(1, enough_buildings, both_techs)["ok"]))
	assert_eq(started.size(), 1)
	assert_eq(started[0], {"player": 1, "target": &"age.castle"})
	assert_true(service.is_advancing(1))
	assert_eq(service.can_start_advance(1, enough_buildings, both_techs), {"ok": false, "reason": &"advancing"})
	service.set_auto_process(false)
	service.advance(4.0)
	assert_eq(service.get_current_age(1), &"age.castle")
	assert_eq(service.can_start_advance(1, enough_buildings, both_techs), {"ok": false, "reason": &"max_age"})


func test_age_service_min_buildings_only_counts_all_completed_buildings() -> void:
	var first: AgeDefinition = _make_age(&"age.a", 1)
	first.resource_cost = {}
	var second: AgeDefinition = _make_age(&"age.b", 2)
	second.min_buildings = 3
	var service: AgeService = _make_service([first, second])
	assert_eq(service.can_start_advance(1, []), {"ok": false, "reason": &"min_buildings"})
	assert_eq(service.can_start_advance(1, _ids(["building.campfire", "building.campfire"])), {"ok": false, "reason": &"min_buildings"})
	assert_eq(service.can_start_advance(1, _ids(["building.campfire", "building.barracks", "building.market"])), {"ok": true, "reason": &"ok"})
	# Legacy call signature remains compatible for ages without tech conditions.
	assert_true(bool(service.start_advance(1, _ids(["building.campfire", "building.barracks", "building.market"]))["ok"]))
	assert_eq(service.get_advancing_to(1), &"age.b")


func test_technology_progression_field_validation() -> void:
	var tech := TechnologyDefinition.new()
	tech.tech_id = &"tech.test"
	tech.display_name = "Test"
	tech.resource_cost = {"wood": 10}
	tech.research_time = 5.0
	assert_true(tech.is_valid())
	assert_eq(tech.get_cost(), {"wood": 10})
	assert_eq(tech.research_time_seconds, 5.0)
	tech.wood_cost = 25
	tech.stone_cost = 10
	tech.gold_cost = 5
	assert_eq(tech.resource_cost, {"wood": 25, "stone": 10, "gold": 5})
	assert_eq(tech.get_cost(), {"wood": 25, "stone": 10, "gold": 5})
	tech.effects = {"gather_rate_multiplier": 1.1}
	assert_eq(tech.stat_modifiers, {"gather_rate_multiplier": 1.1})
	tech.prerequisites = _ids(["tech.base"])
	assert_eq(tech.prerequisite_techs, _ids(["tech.base"]))

	# required_techs chain: joined, deduplicated and validated.
	var chain := TechnologyDefinition.new()
	chain.tech_id = &"tech.chain"
	chain.display_name = "Chain"
	chain.tier = 3
	chain.resource_cost = {"wood": 50}
	chain.research_time = 10.0
	chain.prerequisite_techs = _ids(["tech.a", "tech.shared"])
	chain.required_techs = _ids(["tech.shared", "tech.b"])
	assert_eq(chain.get_all_prerequisite_ids(), _ids(["tech.a", "tech.shared", "tech.b"]))
	assert_true(chain.is_valid())

	var self_req := TechnologyDefinition.new()
	self_req.tech_id = &"tech.self"
	self_req.display_name = "Self"
	self_req.resource_cost = {"wood": 10}
	self_req.research_time = 5.0
	self_req.required_techs = _ids(["tech.self"])
	assert_true(_has_error_containing(self_req.validate(), "itself"))

	var dup_req := TechnologyDefinition.new()
	dup_req.tech_id = &"tech.dup"
	dup_req.display_name = "Dup"
	dup_req.resource_cost = {"wood": 10}
	dup_req.research_time = 5.0
	dup_req.required_techs = _ids(["tech.a", "tech.a"])
	assert_true(_has_error_containing(dup_req.validate(), "duplicate"))

	var empty_req := TechnologyDefinition.new()
	empty_req.tech_id = &"tech.empty"
	empty_req.display_name = "Empty"
	empty_req.resource_cost = {"wood": 10}
	empty_req.research_time = 5.0
	empty_req.required_techs = _ids([""])
	assert_true(_has_error_containing(empty_req.validate(), "required_techs"))

	var bad_cost := TechnologyDefinition.new()
	bad_cost.tech_id = &"tech.bad"
	bad_cost.display_name = "Bad"
	bad_cost.resource_cost = {"wood": -5}
	bad_cost.research_time = 5.0
	assert_true(_has_error_containing(bad_cost.validate(), "non-negative"))
	bad_cost.resource_cost = {"gems": 5}
	assert_true(_has_error_containing(bad_cost.validate(), "unknown kind"))
	bad_cost.resource_cost = {}
	assert_true(_has_error_containing(bad_cost.validate(), "greater than zero"))


func test_authored_age_and_technology_conditions_stay_compatible() -> void:
	var ages: Dictionary = SkirmishContentRegistry.get_age_definitions()
	assert_eq(ages.size(), 4)
	for age_id: StringName in ages.keys():
		var age: AgeDefinition = ages[age_id] as AgeDefinition
		assert_not_null(age)
		if age == null:
			continue
		assert_eq(age.validate(), PackedStringArray(), "age %s" % String(age_id))
		assert_eq(age.get_advance_cost().size(), 3, "legacy 3-key advance cost for %s" % String(age_id))
		assert_almost_eq(age.advance_time_seconds, age.research_time)
		assert_eq(age.min_buildings, 0)
		assert_true(age.required_techs.is_empty(), "authored age tech gates stay optional")
	assert_eq(SkirmishContentRegistry.validate_ages(), PackedStringArray())
	assert_eq(SkirmishContentRegistry.validate_technology_graph(), PackedStringArray())
	var unlocked: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(4)
	assert_eq((unlocked["technologies"] as Array).size(), 20)
	assert_eq((unlocked["units"] as Array).size(), 60)
	assert_eq((unlocked["buildings"] as Array).size(), 31)
