extends "res://tests/framework/test_case.gd"
## End-to-end pure checks for the setup-only Starting Age rule:
## GameSettings (persisted default/validation) -> MatchSetupState snapshot ->
## resolve_match_plan option -> AgeService starting age.

const MISSING_SETTINGS_PATH: String = "user://__missing_starting_age_setting.cfg"


func before_each() -> void:
	MatchSetupState.reset()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)


func after_each() -> void:
	MatchSetupState.reset()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)


func _plan_for_current_setup(seed_value: int = 4242) -> Dictionary:
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", seed_value)
	MatchSetupState.resolve_and_store()
	var consumed: Dictionary = MatchSetupState.consume()
	return MatchSetupState.resolve_match_plan(
		consumed.get("map_size_id", &"duel") as StringName,
		int(consumed.get("seed", 0)),
		consumed.get("options", {}) as Dictionary,
		consumed.get("map_type_id", &"") as StringName
	)


func _make_age_service() -> AgeService:
	var service := AgeService.new()
	service.configure(SkirmishContentRegistry.get_age_definitions())
	return service


func test_default_starting_age_flows_from_settings_to_plan_and_age_service() -> void:
	assert_eq(GameSettings.get_starting_age_id(), &"age.outpost")
	var options: Dictionary = GameSettings.get_match_options()
	assert_eq(options.size(), 4, "three bool rules + starting_age_id")
	assert_eq(options.get("starting_age_id"), "age.outpost")
	assert_eq(typeof(options.get("starting_age_id")), TYPE_STRING)
	var plan: Dictionary = _plan_for_current_setup()
	assert_eq(plan["options"].get("starting_age_id"), "age.outpost", "default setup freezes Outpost")
	var service: AgeService = _make_age_service()
	assert_eq(service.get_starting_age(), &"age.outpost", "AgeService defaults to the first age")
	assert_true(service.set_starting_age(StringName(String(plan["options"]["starting_age_id"]))))
	service.configure_player(1)
	assert_eq(service.get_current_age(1), &"age.outpost")
	assert_eq(service.get_current_age_order(1), 1)
	assert_eq(service.get_population_bonus(1), 0)
	service.free()


func test_selected_starting_age_is_frozen_until_the_next_match() -> void:
	assert_true(GameSettings.set_value(&"starting_age_id", &"age.castle"))
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 77)
	# Later settings edits must not alter this match's snapshot.
	assert_true(GameSettings.set_value(&"starting_age_id", &"age.imperial"))
	var first: Dictionary = MatchSetupState.consume()
	assert_eq(first["options"].get("starting_age_id"), "age.castle", "start snapshot frozen at Castle")
	var plan: Dictionary = MatchSetupState.resolve_match_plan(
		&"duel", 77, first["options"] as Dictionary
	)
	assert_eq(plan["options"].get("starting_age_id"), "age.castle")
	var service: AgeService = _make_age_service()
	assert_true(service.set_starting_age(StringName(String(plan["options"]["starting_age_id"]))))
	service.configure_player(1)
	assert_eq(service.get_current_age(1), &"age.castle", "player spawns in the planned starting age")
	assert_eq(service.get_population_bonus(1), 10)
	assert_eq(service.get_next_age_definition(1).age_id, &"age.imperial")
	# The next match snapshots the edited GameSettings value.
	var next_plan: Dictionary = _plan_for_current_setup(88)
	assert_eq(next_plan["options"].get("starting_age_id"), "age.imperial")
	service.configure(SkirmishContentRegistry.get_age_definitions(), &"age.outpost")
	service.configure_player(1)
	assert_eq(service.get_current_age(1), &"age.outpost")
	service.free()


func test_every_valid_starting_age_reaches_age_service_with_matching_order() -> void:
	var service: AgeService = _make_age_service()
	for age_id: StringName in GameSettings.STARTING_AGE_IDS:
		assert_true(GameSettings.set_value(&"starting_age_id", age_id))
		var plan: Dictionary = _plan_for_current_setup(1000 + service.get_starting_age_order())
		assert_eq(plan["options"].get("starting_age_id"), String(age_id), "plan carries %s" % String(age_id))
		var planned_id: StringName = StringName(String(plan["options"]["starting_age_id"]))
		assert_true(service.set_starting_age(planned_id), "AgeService accepts planned %s" % String(age_id))
		assert_eq(service.get_starting_age(), age_id)
		assert_eq(service.get_starting_age_order(), int(SkirmishContentRegistry.get_age_definition(age_id).order))
		service.reset_player(1)
		assert_eq(service.get_current_age(1), age_id, "reset places player in %s" % String(age_id))
		var definition: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
		assert_eq(service.get_population_bonus(1), definition.population_bonus, "pop bonus for %s" % String(age_id))
	service.free()


func test_invalid_starting_age_normalizes_at_every_layer() -> void:
	# GameSettings layer.
	assert_true(GameSettings.set_value(&"starting_age_id", "age.bronze"))
	assert_eq(GameSettings.get_value(&"starting_age_id"), "age.outpost")
	assert_eq(GameSettings.get_starting_age_id(), &"age.outpost")
	assert_true(GameSettings.set_value(&"starting_age_id", 5))
	assert_eq(GameSettings.get_starting_age_id(), &"age.outpost")
	# MatchSetupState layer (unknown, wrong type, missing, StringName).
	for bad: Variant in ["age.bronze", &"age.bronze", "", 7, null, {}]:
		var clean: Dictionary = MatchSetupState.sanitize_options({"starting_age_id": bad})
		assert_eq(clean.get("starting_age_id"), "age.outpost", "bad option %s -> outpost" % str(bad))
		assert_eq(clean.size(), 4, "sanitized options stay four keys")
	var from_name: Dictionary = MatchSetupState.sanitize_options({"starting_age_id": &"age.feudal"})
	assert_eq(from_name.get("starting_age_id"), "age.feudal", "StringName normalized to String")
	assert_eq(typeof(from_name.get("starting_age_id")), TYPE_STRING)
	# Planner layer.
	var invalid_plan: Dictionary = MatchSetupState.resolve_match_plan(
		&"duel", 12, {"starting_age_id": "age.unknown", "extra": true}
	)
	assert_eq(invalid_plan["options"].get("starting_age_id"), "age.outpost")
	assert_false((invalid_plan["options"] as Dictionary).has("extra"))
	# AgeService layer: unknown id rejected, previous starting age kept.
	var service: AgeService = _make_age_service()
	assert_false(service.set_starting_age(&"age.unknown"), "unknown age rejected")
	assert_eq(service.get_starting_age(), &"age.outpost", "rejected id leaves Outpost")
	assert_true(service.set_starting_age(&"age.feudal"))
	assert_false(service.set_starting_age(&""), "empty age rejected")
	assert_false(service.set_starting_age(&"age.unknown"), "unknown age rejected")
	assert_eq(service.get_starting_age(), &"age.feudal", "rejected ids never overwrite a valid selection")
	service.free()
