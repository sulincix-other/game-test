extends "res://tests/framework/test_case.gd"
## TechTreeDataProvider: registry graph generation, state derivation
## (locked/available/researching/researched/age_locked), canonical + legacy
## field duck-typing, cycle safety and tech_tree_refreshed publication.


class FixtureTech extends Resource:
	var tech_id: StringName = &""
	var display_name: String = ""
	var description: String = ""
	var tier: int = 1
	var resource_cost: Dictionary = {}
	var research_time: float = 5.0
	var prerequisite_techs: Array[StringName] = []
	var unlocked_units: Array[StringName] = []
	var unlocked_buildings: Array[StringName] = []
	var stat_modifiers: Dictionary = {}
	var required_building: StringName = &""

	func get_cost() -> Dictionary:
		return resource_cost

	func get_research_time() -> float:
		return research_time

	func get_resource_id() -> StringName:
		return tech_id


class LegacyTech extends Resource:
	var tech_id: StringName = &""
	var display_name: String = ""
	var tier: int = 1
	var prerequisites: Array[StringName] = []
	var wood_cost: int = 0
	var stone_cost: int = 0
	var gold_cost: int = 0
	var research_time_seconds: float = 3.0
	var effects: Dictionary = {}
	var unlocked_units: Array[StringName] = []
	var unlocked_buildings: Array[StringName] = []


class FixtureAge extends Resource:
	var age_id: StringName = &""
	var display_name: String = ""
	var order: int = 1
	var unlocked_technologies: Array[StringName] = []


class StubBuilding extends RefCounted:
	var definition: Variant = null
	var constructed: bool = true

	func is_constructed() -> bool:
		return constructed

	func get_definition() -> Variant:
		return definition


class StubWorld extends RefCounted:
	var researched: Array[StringName] = []
	var active: StringName = &""
	var progress: float = 0.0
	var age_id: StringName = &""
	var buildings: Array = []

	func get_researched_technologies(_player_id: int) -> Array[StringName]:
		return researched

	func get_active_research(_player_id: int) -> StringName:
		return active

	func get_research_progress(_player_id: int) -> float:
		return progress

	func get_current_age(_player_id: int) -> StringName:
		return age_id

	func get_buildings(_player_id: int) -> Array:
		return buildings


var _refreshes: Array[Dictionary] = []


func after_each() -> void:
	EventBus.reset()
	_refreshes.clear()


func _on_refresh(payload: Dictionary) -> void:
	_refreshes.append(payload)


func _preqs(tech_id: StringName) -> Array[StringName]:
	var definition: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
	assert_not_null(definition, "registry must provide %s" % String(tech_id))
	if definition == null:
		return []
	var canonical: Variant = definition.get("prerequisite_techs")
	var raw: Variant = canonical if canonical is Array else definition.prerequisites
	var result: Array[StringName] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			result.append(StringName(item))
	return result


func test_registry_graph_default_state() -> void:
	var provider := TechTreeDataProvider.new()
	var snapshot: Dictionary = provider.build({"current_age_order": 99})
	var generated: int = int(snapshot.get("generated_count", 0))
	assert_greater(float(generated), 14.0, "all registry technologies are represented")
	var by_id: Dictionary = snapshot["by_id"] as Dictionary
	var nodes: Array = snapshot["nodes"] as Array
	assert_eq(nodes.size(), generated)
	var agriculture: Dictionary = by_id.get(&"tech.agriculture", {}) as Dictionary
	assert_false(agriculture.is_empty(), "tech.agriculture must exist in the registry graph")
	assert_eq(agriculture.get("state", &""), TechTreeDataProvider.STATE_AVAILABLE, "tier-1 tech with no prerequisites starts available")
	var unlock_unit_nodes: int = 0
	var unlock_building_nodes: int = 0
	var modifier_nodes: int = 0
	for raw_node: Variant in nodes:
		var node: Dictionary = raw_node as Dictionary
		var state: StringName = node["state"] as StringName
		assert_true(TechTreeDataProvider.VALID_STATES.has(state), "valid state for %s" % String(node["id"]))
		for key: String in ["cost", "research_time", "prerequisites", "missing_prerequisites", "unlocked_units", "unlocked_buildings", "stat_modifiers", "age_id", "age_order", "age_locked", "tier", "display_name", "icon_path"]:
			assert_true(node.has(key), "node %s has key %s" % [String(node["id"]), key])
		if not (node["unlocked_units"] as Array).is_empty():
			unlock_unit_nodes += 1
		if not (node["unlocked_buildings"] as Array).is_empty():
			unlock_building_nodes += 1
		if not (node["stat_modifiers"] as Dictionary).is_empty():
			modifier_nodes += 1
	assert_greater(float(unlock_unit_nodes), 0.0, "some technologies advertise unlocked units")
	assert_greater(float(unlock_building_nodes), 0.0, "some technologies advertise unlocked buildings")
	assert_eq(modifier_nodes, generated, "every technology exposes its stat modifiers dictionary")
	var definition: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(&"tech.agriculture")
	if definition != null:
		var expected_time: float = float(definition.call("get_research_time")) if definition.has_method("get_research_time") else definition.research_time_seconds
		assert_almost_eq(float(agriculture["research_time"]), expected_time, 0.001)
		var expected_cost: Dictionary = definition.get_cost()
		var actual_cost: Dictionary = agriculture["cost"] as Dictionary
		for key: Variant in expected_cost.keys():
			assert_eq(int(actual_cost.get(String(key), 0)), int(expected_cost[key]), "cost[%s] mirrors definition" % String(key))
	var toolmaking: Dictionary = by_id.get(&"tech.toolmaking", {}) as Dictionary
	if not toolmaking.is_empty():
		assert_eq(toolmaking["state"], TechTreeDataProvider.STATE_LOCKED)
		assert_true((toolmaking["missing_prerequisites"] as Array).has(&"tech.agriculture"))


func test_researched_and_researching_states() -> void:
	var provider := TechTreeDataProvider.new()
	var prereqs: Array[StringName] = _preqs(&"tech.toolmaking")
	var base_state: Dictionary = {"researched": prereqs, "current_age_order": 99}
	var available_node: Dictionary = provider.get_node(&"tech.toolmaking", base_state)
	if not available_node.is_empty():
		assert_eq(available_node["state"], TechTreeDataProvider.STATE_AVAILABLE, "all prerequisites researched unlocks the tech")
		assert_eq(provider.get_node(&"tech.agriculture", base_state)["state"], TechTreeDataProvider.STATE_RESEARCHED)
	var researching_state: Dictionary = {"researched": prereqs, "active_research": &"tech.toolmaking", "research_progress": 0.4, "current_age_order": 99}
	var researching: Dictionary = provider.get_node(&"tech.toolmaking", researching_state)
	assert_eq(researching["state"], TechTreeDataProvider.STATE_RESEARCHING)
	var done_state: Dictionary = {"researched": prereqs + [&"tech.toolmaking"] as Array[StringName], "active_research": &"tech.toolmaking", "current_age_order": 99}
	assert_eq(provider.get_node(&"tech.toolmaking", done_state)["state"], TechTreeDataProvider.STATE_RESEARCHED, "researched wins over researching")


func test_age_locking() -> void:
	var provider := TechTreeDataProvider.new()
	var age_def: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(&"tech.iron_weapons")
	if age_def == null or age_def.order <= 1:
		return
	var prereqs: Array[StringName] = _preqs(&"tech.iron_weapons")
	var early: Dictionary = provider.get_node(&"tech.iron_weapons", {"researched": prereqs})
	assert_eq(early["state"], TechTreeDataProvider.STATE_AGE_LOCKED, "later-age tech is age_locked in the first age")
	assert_true(bool(early["age_locked"]))
	assert_eq(int(early["age_order"]), age_def.order)
	assert_eq(StringName(early["age_id"]), age_def.age_id)
	var unlocked: Dictionary = provider.get_node(&"tech.iron_weapons", {"researched": prereqs, "current_age": age_def.age_id})
	assert_eq(unlocked["state"], TechTreeDataProvider.STATE_AVAILABLE, "same age + prerequisites makes it available")
	assert_false(bool(unlocked["age_locked"]))
	var explicit_order: Dictionary = provider.get_node(&"tech.iron_weapons", {"researched": prereqs, "current_age_order": age_def.order})
	assert_eq(explicit_order["state"], TechTreeDataProvider.STATE_AVAILABLE)
	var snapshot: Dictionary = provider.build({"current_age": age_def.age_id})
	var ages: Array = snapshot["ages"] as Array
	assert_greater(float(ages.size()), 1.0)
	var current_count: int = 0
	for raw_age: Variant in ages:
		if bool((raw_age as Dictionary).get("current", false)):
			current_count += 1
	assert_eq(current_count, 1, "exactly one age is current")


func test_cycle_safety_fixture() -> void:
	var tech_a := FixtureTech.new()
	tech_a.tech_id = &"tech.a"
	tech_a.prerequisite_techs = [&"tech.b"] as Array[StringName]
	var tech_b := FixtureTech.new()
	tech_b.tech_id = &"tech.b"
	tech_b.prerequisite_techs = [&"tech.a"] as Array[StringName]
	var tech_c := FixtureTech.new()
	tech_c.tech_id = &"tech.c"
	tech_c.prerequisite_techs = [&"tech.a"] as Array[StringName]
	var tech_d := FixtureTech.new()
	tech_d.tech_id = &"tech.d"
	tech_d.prerequisite_techs = [&"tech.ghost"] as Array[StringName]
	var tech_e := FixtureTech.new()
	tech_e.tech_id = &"tech.e"
	tech_e.prerequisite_techs = [&"tech.e"] as Array[StringName]
	var tech_ok := FixtureTech.new()
	tech_ok.tech_id = &"tech.ok"
	tech_ok.prerequisite_techs = [&"tech.a"] as Array[StringName]
	tech_ok.display_name = "Okay Tech"
	var definitions: Dictionary = {
		&"tech.a": tech_a, &"tech.b": tech_b, &"tech.c": tech_c, &"tech.d": tech_d, &"tech.e": tech_e, &"tech.ok": tech_ok,
	}
	var provider := TechTreeDataProvider.new()
	var snapshot: Dictionary = provider.build_from_definitions(definitions, {}, {})
	var by_id: Dictionary = snapshot["by_id"] as Dictionary
	for cyclic_id: StringName in [&"tech.a", &"tech.b", &"tech.c", &"tech.e", &"tech.ok"]:
		var node: Dictionary = by_id[cyclic_id] as Dictionary
		assert_eq(node["state"], TechTreeDataProvider.STATE_LOCKED, "%s must not be available in a cycle" % String(cyclic_id))
		assert_true(bool(node["cycle_blocked"]), "%s is flagged cycle_blocked" % String(cyclic_id))
	var ghost_node: Dictionary = by_id[&"tech.d"] as Dictionary
	assert_eq(ghost_node["state"], TechTreeDataProvider.STATE_LOCKED)
	assert_true((ghost_node["unknown_prerequisites"] as Array).has(&"tech.ghost"))
	var cyclic: Array = snapshot["cyclic_ids"] as Array
	for expected_id: StringName in [&"tech.a", &"tech.b", &"tech.c", &"tech.e", &"tech.ok"]:
		assert_true(cyclic.has(expected_id), "cyclic_ids contains %s" % String(expected_id))
	assert_false(cyclic.has(&"tech.d"), "unknown prerequisite is not a cycle")
	var edges: Array = snapshot["edges"] as Array
	assert_eq(edges.size(), 6, "every prerequisite produces an edge")


func test_canonical_and_legacy_duck_typing() -> void:
	var canonical := FixtureTech.new()
	canonical.tech_id = &"tech.canonical"
	canonical.display_name = "Canonical Arms"
	canonical.description = "Uses canonical fields."
	canonical.resource_cost = {"wood": 70, "iron": 5, "mana": 2}
	canonical.research_time = 12.5
	canonical.prerequisite_techs = [&"tech.base"] as Array[StringName]
	canonical.unlocked_units = [&"unit.pikeman"] as Array[StringName]
	canonical.unlocked_buildings = [&"building.armory"] as Array[StringName]
	canonical.stat_modifiers = {"melee_damage_multiplier": 1.2}
	canonical.tier = 3
	var legacy := LegacyTech.new()
	legacy.tech_id = &"tech.legacy"
	legacy.display_name = "Legacy Ways"
	legacy.prerequisites = [&"tech.canonical"] as Array[StringName]
	legacy.wood_cost = 40
	legacy.gold_cost = 15
	legacy.research_time_seconds = 9.0
	legacy.effects = {"gather_rate_multiplier": 1.1}
	var base := FixtureTech.new()
	base.tech_id = &"tech.base"
	var definitions: Dictionary = {&"tech.canonical": canonical, &"tech.legacy": legacy, &"tech.base": base}
	var provider := TechTreeDataProvider.new()
	var snapshot: Dictionary = provider.build_from_definitions(definitions, {}, {"researched": [&"tech.base"] as Array[StringName]})
	var by_id: Dictionary = snapshot["by_id"] as Dictionary
	var cn: Dictionary = by_id[&"tech.canonical"] as Dictionary
	assert_eq(cn["display_name"], "Canonical Arms")
	assert_eq(cn["state"], TechTreeDataProvider.STATE_AVAILABLE)
	assert_eq(int(cn["cost"].get("wood", 0)), 70)
	assert_eq(int(cn["cost"].get("iron", 0)), 5)
	assert_eq(int(cn["cost"].get("mana", 0)), 2)
	assert_almost_eq(float(cn["research_time"]), 12.5)
	assert_eq(cn["unlocked_units"], [&"unit.pikeman"] as Array[StringName])
	assert_eq(cn["unlocked_buildings"], [&"building.armory"] as Array[StringName])
	assert_almost_eq(float((cn["stat_modifiers"] as Dictionary).get("melee_damage_multiplier", 0.0)), 1.2)
	assert_eq(int(cn["tier"]), 3)
	assert_eq(cn["icon_path"], "")
	var lg: Dictionary = by_id[&"tech.legacy"] as Dictionary
	assert_eq(lg["display_name"], "Legacy Ways")
	assert_eq(lg["state"], TechTreeDataProvider.STATE_LOCKED, "missing canonical prerequisite locks legacy tech")
	assert_eq(int(lg["cost"].get("wood", 0)), 40)
	assert_eq(int(lg["cost"].get("gold", 0)), 15)
	assert_almost_eq(float(lg["research_time"]), 9.0)
	assert_almost_eq(float((lg["stat_modifiers"] as Dictionary).get("gather_rate_multiplier", 0.0)), 1.1)
	var advanced: Dictionary = provider.build_from_definitions(definitions, {}, {"researched": [&"tech.base", &"tech.canonical"] as Array[StringName]})
	assert_eq(((advanced["by_id"] as Dictionary)[&"tech.legacy"] as Dictionary)["state"], TechTreeDataProvider.STATE_AVAILABLE)


func test_fixture_ages_and_required_building() -> void:
	var tech := FixtureTech.new()
	tech.tech_id = &"tech.siege"
	tech.required_building = &"building.workshop"
	var age_one := FixtureAge.new()
	age_one.age_id = &"age.one"
	age_one.display_name = "Age One"
	age_one.order = 1
	var age_two := FixtureAge.new()
	age_two.age_id = &"age.two"
	age_two.display_name = "Age Two"
	age_two.order = 2
	age_two.unlocked_technologies = [&"tech.siege"] as Array[StringName]
	var definitions: Dictionary = {&"tech.siege": tech}
	var ages: Dictionary = {&"age.one": age_one, &"age.two": age_two}
	var provider := TechTreeDataProvider.new()
	var first_age: Dictionary = provider.build_from_definitions(definitions, ages, {})
	var node: Dictionary = (first_age["by_id"] as Dictionary)[&"tech.siege"] as Dictionary
	assert_eq(node["state"], TechTreeDataProvider.STATE_AGE_LOCKED)
	assert_false(bool(node["building_requirement_met"]))
	assert_eq(first_age["current_age_id"], &"age.one")
	var second_age: Dictionary = provider.build_from_definitions(definitions, ages, {"current_age": &"age.two"})
	var unlocked: Dictionary = (second_age["by_id"] as Dictionary)[&"tech.siege"] as Dictionary
	assert_eq(unlocked["state"], TechTreeDataProvider.STATE_AVAILABLE, "building requirement is reported separately from state")
	assert_false(bool(unlocked["building_requirement_met"]))
	var built: Dictionary = provider.build_from_definitions(definitions, ages, {"current_age": &"age.two", "completed_buildings": [&"building.workshop"] as Array[StringName]})
	assert_true(bool(((built["by_id"] as Dictionary)[&"tech.siege"] as Dictionary)["building_requirement_met"]))


func test_state_from_world_and_publish_refresh() -> void:
	var world := StubWorld.new()
	world.researched = [&"tech.agriculture"] as Array[StringName]
	world.active = &"tech.toolmaking"
	world.progress = 0.5
	world.age_id = &"age.outpost"
	var building := StubBuilding.new()
	var building_def := SkirmishContentRegistry.get_building_definition(&"building.barracks")
	building.definition = building_def
	world.buildings = [building]
	var state: Dictionary = TechTreeDataProvider.state_from_world(world, 1)
	assert_eq(state.get("active_research", &""), &"tech.toolmaking")
	assert_almost_eq(float(state.get("research_progress", 0.0)), 0.5)
	assert_eq(state.get("current_age", &""), &"age.outpost")
	assert_true((state.get("completed_buildings", []) as Array).has(&"building.barracks"))
	assert_eq(TechTreeDataProvider.state_from_world(null, 1).size(), 0)
	var provider := TechTreeDataProvider.new()
	var snapshot: Dictionary = provider.build(state)
	assert_eq((snapshot["by_id"] as Dictionary)[&"tech.toolmaking"]["state"], TechTreeDataProvider.STATE_RESEARCHING)
	assert_eq((snapshot["by_id"] as Dictionary)[&"tech.agriculture"]["state"], TechTreeDataProvider.STATE_RESEARCHED)
	assert_true(EventBus.subscribe(&"tech_tree_refreshed", Callable(self, "_on_refresh")))
	var delivered: int = provider.publish_refresh(1, state)
	assert_eq(delivered, 1)
	assert_eq(_refreshes.size(), 1)
	var payload: Dictionary = _refreshes[0]
	assert_eq(int(payload.get("player_id", 0)), 1)
	assert_true((payload.get("available_techs", []) as Array).has(&"tech.bronze_weapons"))
	assert_true((payload.get("researched_techs", []) as Array).has(&"tech.agriculture"))
	assert_eq(payload.get("active_research", &""), &"tech.toolmaking")
	assert_eq(int(payload.get("node_count", 0)), int(snapshot["generated_count"]))


func test_helper_accessors_and_unknown_ids() -> void:
	var provider := TechTreeDataProvider.new()
	var state: Dictionary = {"researched": [&"tech.agriculture"] as Array[StringName], "current_age_order": 99}
	var nodes: Array[Dictionary] = provider.get_nodes(state)
	var edges: Array[Dictionary] = provider.get_edges(state)
	assert_eq(nodes.size(), provider.build(state)["generated_count"])
	assert_greater(float(edges.size()), 10.0)
	var available: Array[StringName] = provider.get_available_tech_ids(state)
	assert_true(available.has(&"tech.toolmaking"))
	assert_false(available.has(&"tech.agriculture"))
	var node: Dictionary = provider.get_node(&"tech.toolmaking", state)
	assert_eq(node.get("state", &""), TechTreeDataProvider.STATE_AVAILABLE)
	assert_true(provider.get_node(&"tech.does_not_exist", state).is_empty())
	assert_false((node.get("stat_modifiers", {}) as Dictionary).is_empty())
	(node["stat_modifiers"] as Dictionary)["mutated"] = true
	assert_false((provider.get_node(&"tech.toolmaking", state)["stat_modifiers"] as Dictionary).has("mutated"), "snapshots are copies")
