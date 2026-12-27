extends "res://tests/framework/test_case.gd"
## AI profile data + AiProfileDefinition contract tests.

const EXPECTED_IDS: Array[StringName] = [
	&"ai_profile.aggressive_rusher",
	&"ai_profile.economic_boomer",
	&"ai_profile.magic_arcane",
	&"ai_profile.naval_dominator",
	&"ai_profile.turtle_defender",
]


func test_all_five_profiles_load_and_validate() -> void:
	var profiles: Dictionary = AiProfileDefinition.load_profiles()
	assert_eq(profiles.size(), 5, "five authored AI profiles must load")
	for profile_id: StringName in EXPECTED_IDS:
		assert_true(profiles.has(profile_id), "missing profile %s" % String(profile_id))
		var profile: AiProfileDefinition = profiles.get(profile_id, null) as AiProfileDefinition
		assert_not_null(profile, "profile %s must be an AiProfileDefinition" % String(profile_id))
		if profile == null:
			continue
		assert_true(profile is ContentResource, "profiles extend ContentResource")
		assert_eq(profile.get_resource_id(), profile_id)
		assert_eq(profile.get_content_kind(), &"ai_profile")
		assert_eq(profile.validate().size(), 0, "%s validation: %s" % [String(profile_id), str(profile.validate())])
		assert_true(profile.is_valid())
		assert_false(profile.get_display_name().is_empty())
		assert_true(profile.enabled)


func test_profile_tres_files_exist_in_data_folder() -> void:
	var dir: DirAccess = DirAccess.open("res://data/ai_profiles")
	assert_not_null(dir, "data/ai_profiles must exist")
	if dir == null:
		return
	var count: int = 0
	for entry: String in dir.get_files():
		if entry.ends_with(".tres"):
			count += 1
	assert_eq(count, 5)
	for file_name: String in [
		"aggressive_rusher.tres", "turtle_defender.tres", "economic_boomer.tres",
		"naval_dominator.tres", "magic_arcane.tres",
	]:
		var resource: Resource = load("res://data/ai_profiles/%s" % file_name) as Resource
		assert_not_null(resource, "%s must load" % file_name)
		assert_true(resource is AiProfileDefinition)


func test_profiles_have_distinct_personalities() -> void:
	var p: Dictionary = AiProfileDefinition.load_profiles()
	var rusher: AiProfileDefinition = p[&"ai_profile.aggressive_rusher"] as AiProfileDefinition
	var turtle: AiProfileDefinition = p[&"ai_profile.turtle_defender"] as AiProfileDefinition
	var boomer: AiProfileDefinition = p[&"ai_profile.economic_boomer"] as AiProfileDefinition
	var naval: AiProfileDefinition = p[&"ai_profile.naval_dominator"] as AiProfileDefinition
	var arcane: AiProfileDefinition = p[&"ai_profile.magic_arcane"] as AiProfileDefinition
	# Aggressive rusher: highest aggression, early first attack, low economy.
	assert_greater(rusher.aggression, 0.8)
	for other: AiProfileDefinition in [turtle, boomer, naval, arcane]:
		assert_greater(rusher.aggression, other.aggression, "rusher is most aggressive")
		assert_greater(rusher.attack_timings[0], 0.0)
		assert_less_equal(rusher.attack_timings[0], other.attack_timings[0], "rusher attacks first")
	# Turtle: highest defense, lowest aggression, earliest defend threshold.
	assert_greater(turtle.defense, 0.8)
	assert_less_equal(turtle.defense, 1.0)
	assert_less_equal(turtle.aggression, 0.25)
	assert_greater(turtle.attack_timings[0], rusher.attack_timings[0])
	# Economic boomer: highest economy, late first attack, high age priority.
	assert_greater(boomer.economy, 0.9)
	assert_greater(boomer.age_advance_priority, rusher.age_advance_priority)
	assert_greater(boomer.target_workers, rusher.target_workers)
	assert_greater(boomer.attack_timings[0], rusher.attack_timings[0])
	# Naval dominator: naval weight + naval preferences + fleet cap.
	assert_greater(naval.naval, 0.9)
	assert_greater(naval.max_ships, 3)
	assert_true(naval.preferred_units.has(&"unit.war_galley"))
	assert_true(naval.build_priorities.has(&"building.dock"))
	assert_greater(naval.get_resource_weight(&"wood", 0.0), naval.get_resource_weight(&"stone", 0.0))
	# Magic arcane: magic weight + mana priority + casters.
	assert_greater(arcane.magic, 0.9)
	assert_true(arcane.preferred_units.has(&"unit.battle_mage"))
	var arcane_weights: Dictionary = arcane.get_resource_weights()
	var highest_kind: StringName = &""
	var highest_value: float = -1.0
	for kind: StringName in arcane_weights.keys():
		if float(arcane_weights[kind]) > highest_value:
			highest_value = float(arcane_weights[kind])
			highest_kind = kind as StringName
	assert_eq(highest_kind, &"mana", "arcane profile prioritises mana highest")


func test_profile_fields_are_complete_and_well_formed() -> void:
	var profiles: Dictionary = AiProfileDefinition.load_profiles()
	for profile_id: StringName in profiles.keys():
		var profile: AiProfileDefinition = profiles[profile_id] as AiProfileDefinition
		var label: String = String(profile_id)
		for weight: float in [profile.aggression, profile.defense, profile.economy, profile.naval, profile.magic, profile.age_advance_priority]:
			assert_true(weight >= 0.0 and weight <= 1.0, "%s weight in 0..1" % label)
		assert_greater(float(profile.attack_timings.size()), 0.0)
		for index: int in range(1, profile.attack_timings.size()):
			assert_true(profile.attack_timings[index] > profile.attack_timings[index - 1], "%s timings ascending" % label)
		assert_greater(float(profile.build_priorities.size()), 0.0)
		assert_greater(float(profile.train_priorities.size()), 0.0)
		assert_greater(float(profile.preferred_units.size()), 0.0)
		assert_greater(float(profile.preferred_buildings.size()), 0.0)
		var weights: Dictionary = profile.get_resource_weights()
		assert_eq(weights.size(), 6, "%s exposes six resource weights" % label)
		for kind: StringName in AiProfileDefinition.RESOURCE_KINDS:
			assert_true(weights.has(kind), "%s missing %s" % [label, String(kind)])
			assert_greater(float(weights[kind]), 0.0)
		assert_greater(float(profile.counter_weights.size()), 0.0)
		assert_greater(float(profile.attack_advantage_threshold), 0.0)
		assert_greater(float(profile.siege_advantage_threshold), 0.0)
		assert_true(profile.target_workers > 0)
		var thresholds: Dictionary = profile.get_retreat_thresholds()
		for key: String in ["loss_ratio", "health_ratio", "morale", "threat"]:
			assert_true(thresholds.has(key), "%s retreat thresholds missing %s" % [label, key])


func test_profile_helpers_and_timing_queries() -> void:
	var rusher: AiProfileDefinition = AiProfileDefinition.load_profile(&"ai_profile.aggressive_rusher")
	assert_not_null(rusher)
	if rusher == null:
		return
	assert_eq(rusher.get_resource_weight(&"nonexistent", 0.77), 0.77)
	assert_eq(rusher.get_counter_weight(&"nonexistent"), 1.0)
	assert_greater(rusher.get_counter_weight(&"unit.spearman"), 1.0)
	assert_false(rusher.is_attack_timing_reached(0.0))
	assert_true(rusher.is_attack_timing_reached(rusher.attack_timings[0]))
	assert_eq(rusher.get_reached_timing_index(rusher.attack_timings[0] - 1.0), -1)
	assert_eq(rusher.get_reached_timing_index(rusher.attack_timings[0]), 0)
	assert_eq(rusher.get_reached_timing_index(rusher.attack_timings[1] + 0.5), 1)
	assert_null(AiProfileDefinition.load_profile(&"ai_profile.unknown"))


func test_validation_rejects_bad_profiles() -> void:
	var profile: AiProfileDefinition = AiProfileDefinition.new()
	assert_false(profile.is_valid(), "empty default profile must be invalid")
	assert_true(profile.validate().size() >= 2)
	profile.profile_id = &"ai_profile.test_bad"
	profile.display_name = "Bad"
	assert_true(profile.is_valid(), "valid base: %s" % str(profile.validate()))
	profile.aggression = 1.4
	assert_false(profile.is_valid())
	profile.aggression = 0.5
	profile.defense = -0.1
	assert_false(profile.is_valid())
	profile.defense = 0.5
	profile.attack_timings = [200.0, 100.0] as Array[float]
	assert_false(profile.is_valid(), "unsorted timings rejected")
	profile.attack_timings = [-5.0] as Array[float]
	assert_false(profile.is_valid(), "negative timing rejected")
	profile.attack_timings = [100.0, 200.0] as Array[float]
	profile.resource_priorities = {&"crystals": 1.0}
	assert_false(profile.is_valid(), "unknown resource key rejected")
	profile.resource_priorities = {&"wood": -2.0}
	assert_false(profile.is_valid(), "negative resource weight rejected")
	profile.resource_priorities = {&"wood": 1.2, &"mana": 0.4}
	profile.counter_weights = {&"unit.archer": -1.0}
	assert_false(profile.is_valid(), "negative counter weight rejected")
	profile.counter_weights = {&"unit.archer": 1.2}
	assert_eq(profile.validate().size(), 0, "valid after fixes: %s" % str(profile.validate()))
