extends "res://tests/framework/test_case.gd"
## Application-layer tests for the per-player TechnologyService.

const TECH_DIR: String = "res://data/technologies"

var _started: Array[Dictionary] = []
var _completed: Array[Dictionary] = []


func before_each() -> void:
	_started.clear()
	_completed.clear()


func _load_authored_tree() -> TechnologyTree:
	var definitions: Array[TechnologyDefinition] = []
	var directory: DirAccess = DirAccess.open(TECH_DIR)
	if directory == null:
		fail("could not open %s" % TECH_DIR)
		return TechnologyTree.new()
	var file_names: Array[String] = []
	for file_name: String in directory.get_files():
		if file_name.ends_with(".tres"):
			file_names.append(file_name)
	file_names.sort()
	for file_name: String in file_names:
		var definition: TechnologyDefinition = load(TECH_DIR.path_join(file_name)) as TechnologyDefinition
		if definition == null:
			fail("failed to load technology %s" % file_name)
			continue
		definitions.append(definition)
	return TechnologyTree.new(definitions)


func _ids(names: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for name: Variant in names:
		result.append(StringName(String(name)))
	return result


func _make_def(tech_id: StringName, tier: int, time_seconds: float) -> TechnologyDefinition:
	var definition: TechnologyDefinition = TechnologyDefinition.new()
	definition.tech_id = tech_id
	definition.display_name = "Test %s" % String(tech_id)
	definition.description = "Test technology."
	definition.tier = tier
	definition.prerequisites = []
	definition.required_building = &""
	definition.wood_cost = 10
	definition.stone_cost = 0
	definition.gold_cost = 0
	definition.research_time_seconds = time_seconds
	definition.effects = {"gather_rate_multiplier": 1.1}
	return definition


func _track(service: TechnologyService) -> void:
	_started.clear()
	_completed.clear()
	service.research_started.connect(func(player_id: int, tech_id: StringName) -> void:
		_started.append({"player_id": player_id, "tech_id": tech_id})
	)
	service.research_completed.connect(func(player_id: int, tech_id: StringName) -> void:
		_completed.append({"player_id": player_id, "tech_id": tech_id})
	)


func _new_service(tree: TechnologyTree) -> TechnologyService:
	var service: TechnologyService = TechnologyService.new()
	service.set_auto_process(false)
	service.configure(tree)
	add_root_node(service)
	_track(service)
	return service


func _signal_log(entries: Array[Dictionary]) -> Array[String]:
	var log: Array[String] = []
	for entry: Dictionary in entries:
		log.append("%d:%s" % [int(entry["player_id"]), String(entry["tech_id"])])
	return log


func test_start_research_gates_and_single_active() -> void:
	var tree: TechnologyTree = _load_authored_tree()
	var service: TechnologyService = _new_service(tree)
	assert_true(service.get_technology_tree() == tree)
	service.configure_player(1)

	var none: Array[StringName] = []
	var resource_camp: Array[StringName] = _ids(["building.resource_camp"])

	# Initial state.
	assert_eq(service.get_researched(1), none)
	assert_false(service.is_researched(1, &"tech.agriculture"))
	assert_eq(service.get_active_research(1), &"")
	assert_eq(service.get_active_progress(1), 0.0)
	assert_eq(service.get_active_remaining(1), 0.0)

	# Unknown tech, missing building, missing prerequisite.
	assert_eq(service.can_start_research(1, &"tech.missing", none), {"ok": false, "reason": &"unknown_tech"})
	assert_eq(service.start_research(1, &"tech.missing", none), {"ok": false, "reason": &"unknown_tech"})
	assert_eq(service.can_start_research(1, &"tech.agriculture", none), {"ok": false, "reason": &"missing_building"})
	assert_eq(service.start_research(1, &"tech.agriculture", none), {"ok": false, "reason": &"missing_building"})
	assert_eq(service.can_start_research(1, &"tech.toolmaking", _ids(["building.resource_camp"])), {"ok": false, "reason": &"missing_prerequisite"})
	assert_false(bool(service.start_research(1, &"tech.toolmaking", _ids(["building.resource_camp"]))["ok"]))
	assert_eq(service.get_active_research(1), &"")
	assert_true(_started.is_empty(), "rejected starts must not emit research_started")

	# Valid start.
	# Agriculture is hosted by the Resource Camp; Campfire alone is not enough.
	assert_eq(service.can_start_research(1, &"tech.agriculture", _ids(["building.campfire"])), {"ok": false, "reason": &"missing_building"})
	assert_eq(service.can_start_research(1, &"tech.agriculture", resource_camp), {"ok": true, "reason": &"ok"})
	assert_eq(service.start_research(1, &"tech.agriculture", resource_camp), {"ok": true, "reason": &"ok"})
	assert_eq(service.get_active_research(1), &"tech.agriculture")
	assert_eq(service.get_active_progress(1), 0.0)
	assert_almost_eq(service.get_active_remaining(1), 12.0, 0.00001)
	assert_false(service.is_researched(1, &"tech.agriculture"), "active research is not completed yet")
	assert_eq(_signal_log(_started), ["1:tech.agriculture"] as Array[String])
	assert_true(_completed.is_empty())

	# Only one active research per player, even for otherwise eligible techs.
	var both: Array[StringName] = _ids(["building.resource_camp", "building.barracks", "building.archery_range"])
	assert_eq(service.can_start_research(1, &"tech.bronze_weapons", both), {"ok": false, "reason": &"research_in_progress"})
	assert_eq(service.can_start_research(1, &"tech.agriculture", both), {"ok": false, "reason": &"research_in_progress"})
	assert_eq(service.start_research(1, &"tech.bronze_weapons", both), {"ok": false, "reason": &"research_in_progress"})
	assert_eq(service.start_research(1, &"tech.unlisted", both), {"ok": false, "reason": &"research_in_progress"})
	assert_eq(service.get_active_research(1), &"tech.agriculture")
	assert_eq(_signal_log(_started), ["1:tech.agriculture"] as Array[String])


func test_advance_progress_completion_once_and_signals() -> void:
	var tree: TechnologyTree = _load_authored_tree()
	var service: TechnologyService = _new_service(tree)
	service.configure_player(1)
	var resource_camp: Array[StringName] = _ids(["building.resource_camp"])

	# Invalid deltas are ignored even with no active research.
	service.advance(1.0)
	service.advance(0.0)
	service.advance(-3.0)
	service.advance(NAN)
	service.advance(INF)
	service.advance(-INF)

	assert_true(bool(service.start_research(1, &"tech.agriculture", resource_camp)["ok"]))
	service.advance(0.0)
	service.advance(-5.0)
	service.advance(NAN)
	service.advance(INF)
	service.advance(-INF)
	assert_eq(service.get_active_progress(1), 0.0, "invalid deltas must not advance progress")
	assert_almost_eq(service.get_active_remaining(1), 12.0, 0.00001)

	service.advance(6.0)
	assert_almost_eq(service.get_active_progress(1), 0.5, 0.00001)
	assert_almost_eq(service.get_active_remaining(1), 6.0, 0.00001)
	assert_eq(service.get_active_research(1), &"tech.agriculture")
	assert_true(_completed.is_empty())

	service.advance(5.999)
	assert_eq(service.get_active_research(1), &"tech.agriculture", "must not complete before full duration")
	assert_almost_eq(service.get_active_remaining(1), 0.001, 0.00001)
	assert_true(_completed.is_empty())

	service.advance(0.001)
	assert_true(service.is_researched(1, &"tech.agriculture"))
	assert_eq(service.get_researched(1), _ids(["tech.agriculture"]))
	assert_eq(service.get_active_research(1), &"")
	assert_eq(service.get_active_progress(1), 0.0)
	assert_eq(service.get_active_remaining(1), 0.0)
	assert_eq(_signal_log(_started), ["1:tech.agriculture"] as Array[String])
	assert_eq(_signal_log(_completed), ["1:tech.agriculture"] as Array[String])

	# Extra time and further advances neither duplicate research nor re-emit.
	service.advance(50.0)
	assert_eq(service.get_researched(1), _ids(["tech.agriculture"]), "research must complete exactly once")
	assert_eq(_signal_log(_completed), ["1:tech.agriculture"] as Array[String])

	# Excess delta on the completing tick is discarded (no carry into next tech).
	assert_true(bool(service.start_research(1, &"tech.toolmaking", _ids(["building.resource_camp"]))["ok"]))
	service.advance(100.0)
	assert_true(service.is_researched(1, &"tech.toolmaking"))
	assert_eq(service.get_researched(1), _ids(["tech.agriculture", "tech.toolmaking"]))
	assert_eq(service.get_active_research(1), &"")
	assert_eq(_signal_log(_completed), ["1:tech.agriculture", "1:tech.toolmaking"] as Array[String])


func test_exact_step_accumulation_completes_once() -> void:
	var tree: TechnologyTree = TechnologyTree.new([_make_def(&"tech.short", 1, 15.0)])
	var service: TechnologyService = _new_service(tree)
	service.configure_player(7)
	var none: Array[StringName] = []
	assert_true(bool(service.start_research(7, &"tech.short", none)["ok"]))
	for _step: int in range(149):
		service.advance(0.1)
	assert_false(service.is_researched(7, &"tech.short"), "14.9s must not complete 15.0s research")
	assert_almost_eq(service.get_active_progress(7), 14.9 / 15.0, 0.0001)
	service.advance(0.1)
	assert_true(service.is_researched(7, &"tech.short"), "150 x 0.1s must complete 15.0s research")
	assert_eq(service.get_researched(7), _ids(["tech.short"]))
	assert_eq(_signal_log(_completed), ["7:tech.short"] as Array[String])


func test_effects_and_multi_player_independence() -> void:
	var tree: TechnologyTree = _load_authored_tree()
	var service: TechnologyService = _new_service(tree)
	service.configure_player(1)
	service.configure_player(2)
	var buildings: Array[StringName] = _ids([
		"building.campfire", "building.resource_camp", "building.barracks",
		"building.archery_range", "building.stable", "building.blacksmith",
	])

	# Player 3 is never configured: reads are neutral and safe.
	var neutral: Dictionary = service.get_effects(3)
	assert_eq(neutral.size(), 10)
	assert_eq(neutral["gather_rate_multiplier"], 1.0)
	assert_eq(neutral["ranged_range_bonus"], 0.0)
	assert_eq(service.get_effect_multiplier(3, "melee_damage_multiplier"), 1.0)
	assert_eq(service.get_effect_bonus(3, "ranged_range_bonus"), 0.0)

	# Active research does not change effects; players research concurrently.
	assert_true(bool(service.start_research(1, &"tech.agriculture", buildings)["ok"]))
	assert_almost_eq(service.get_effect_multiplier(1, "gather_rate_multiplier"), 1.0, 0.00001, "effects apply only on completion")
	assert_true(bool(service.start_research(2, &"tech.fletching", buildings)["ok"]))
	assert_false(bool(service.start_research(1, &"tech.bronze_weapons", buildings)["ok"]), "player 1 already has an active research")

	service.advance(12.0)  # agriculture completes (12s); fletching (14s) at 12/14
	assert_true(service.is_researched(1, &"tech.agriculture"))
	assert_false(service.is_researched(2, &"tech.fletching"))
	assert_almost_eq(service.get_active_progress(2), 12.0 / 14.0, 0.0001)
	assert_almost_eq(service.get_effect_multiplier(1, "gather_rate_multiplier"), 1.15, 0.00001)
	assert_almost_eq(service.get_effect_multiplier(2, "gather_rate_multiplier"), 1.0, 0.00001, "player 2 must not inherit player 1 effects")

	# Player 1 starts toolmaking while player 2 finishes fletching, then bodkin arrow.
	assert_true(bool(service.start_research(1, &"tech.toolmaking", buildings)["ok"]))
	service.advance(2.0)  # fletching completes (14s); toolmaking at 2/16
	assert_true(service.is_researched(2, &"tech.fletching"))
	assert_false(service.is_researched(1, &"tech.toolmaking"))
	assert_almost_eq(service.get_effect_multiplier(2, "ranged_damage_multiplier"), 1.20, 0.00001)
	assert_almost_eq(service.get_effect_multiplier(1, "ranged_damage_multiplier"), 1.0, 0.00001)
	assert_true(bool(service.start_research(2, &"tech.bodkin_arrow", buildings)["ok"]))
	service.advance(14.0)  # toolmaking completes (16s); bodkin at 14/20
	assert_true(service.is_researched(1, &"tech.toolmaking"))
	assert_false(service.is_researched(2, &"tech.bodkin_arrow"))
	service.advance(6.0)  # bodkin completes (20s)
	assert_true(service.is_researched(2, &"tech.bodkin_arrow"))

	assert_eq(service.get_researched(1), _ids(["tech.agriculture", "tech.toolmaking"]))
	assert_eq(service.get_researched(2), _ids(["tech.fletching", "tech.bodkin_arrow"]))
	assert_almost_eq(service.get_effect_multiplier(1, "gather_rate_multiplier"), 1.15 * 1.10, 0.00001)
	assert_almost_eq(service.get_effect_multiplier(1, "build_speed_multiplier"), 1.20, 0.00001)
	assert_almost_eq(service.get_effect_multiplier(1, "ranged_damage_multiplier"), 1.0, 0.00001)
	assert_almost_eq(service.get_effect_bonus(1, "ranged_range_bonus"), 0.0, 0.00001)
	assert_almost_eq(service.get_effect_multiplier(2, "ranged_damage_multiplier"), 1.20 * 1.15, 0.00001)
	assert_almost_eq(service.get_effect_bonus(2, "ranged_range_bonus"), 1.5, 0.00001)
	assert_almost_eq(service.get_effect_multiplier(2, "gather_rate_multiplier"), 1.0, 0.00001)
	assert_almost_eq(service.get_effect_multiplier(2, "train_time_multiplier"), 1.0, 0.00001)
	assert_eq(service.get_effect_multiplier(1, "not_a_key"), 1.0, "unknown multiplier key falls back to 1.0")
	assert_eq(service.get_effect_bonus(1, "not_a_key"), 0.0, "unknown bonus key falls back to 0.0")

	# Signal log preserves completion order and per-player ids.
	assert_eq(_signal_log(_completed), [
		"1:tech.agriculture", "2:tech.fletching", "1:tech.toolmaking", "2:tech.bodkin_arrow",
	] as Array[String])

	# get_researched returns a copy.
	var copy: Array[StringName] = service.get_researched(1)
	copy.append(&"tech.husbandry")
	copy.clear()
	assert_eq(service.get_researched(1), _ids(["tech.agriculture", "tech.toolmaking"]))

	# A completion listener starting the next research is safe (two-phase advance).
	service.configure_player(3)
	var chained: Array[StringName] = []
	service.research_completed.connect(func(player_id: int, tech_id: StringName) -> void:
		if player_id == 3 and tech_id == &"tech.agriculture":
			chained.append(tech_id)
			service.start_research(3, &"tech.toolmaking", buildings)
	)
	assert_true(bool(service.start_research(3, &"tech.agriculture", buildings)["ok"]))
	service.advance(12.0)
	assert_eq(chained, _ids(["tech.agriculture"]))
	assert_eq(service.get_active_research(3), &"tech.toolmaking", "listener can queue the next research")
	assert_false(service.is_researched(3, &"tech.toolmaking"))
	service.advance(16.0)
	assert_eq(service.get_researched(3), _ids(["tech.agriculture", "tech.toolmaking"]))


func test_reset_configure_and_auto_process() -> void:
	var tree: TechnologyTree = _load_authored_tree()
	var service: TechnologyService = TechnologyService.new()
	var none: Array[StringName] = []
	var resource_camp: Array[StringName] = _ids(["building.resource_camp"])

	# Unconfigured service behaves safely.
	assert_null(service.get_technology_tree())
	assert_eq(service.can_start_research(9, &"tech.agriculture", none), {"ok": false, "reason": &"unknown_tech"})
	assert_eq(service.start_research(9, &"tech.agriculture", none), {"ok": false, "reason": &"unknown_tech"})
	assert_eq(service.get_active_research(9), &"")
	assert_eq(service.get_researched(9), none)
	service.advance(5.0)
	var neutral: Dictionary = service.get_effects(9)
	assert_eq(neutral.size(), 10)
	assert_eq(neutral["gather_rate_multiplier"], 1.0)
	assert_eq(service.get_effect_multiplier(9, "move_speed_multiplier"), 1.0)
	assert_eq(service.get_effect_bonus(9, "ranged_range_bonus"), 0.0)

	service.set_auto_process(false)
	service.configure(tree)
	add_root_node(service)
	_track(service)
	assert_false(service.is_auto_process())
	assert_false(service.is_physics_processing(), "auto process disabled for manual ticks")
	service.configure_player(1)
	service.configure_player(1)  # idempotent
	assert_true(bool(service.start_research(1, &"tech.agriculture", resource_camp)["ok"]))
	service.advance(12.0)
	assert_true(service.is_researched(1, &"tech.agriculture"))
	assert_true(bool(service.start_research(1, &"tech.toolmaking", _ids(["building.resource_camp"]))["ok"]))
	service.advance(4.0)
	assert_almost_eq(service.get_active_progress(1), 0.25, 0.0001)

	# configure_player preserves existing progress when called again.
	service.configure_player(1)
	assert_eq(service.get_researched(1), _ids(["tech.agriculture"]))
	assert_eq(service.get_active_research(1), &"tech.toolmaking")

	# Physics frames do not advance while auto process is disabled.
	await wait_physics_frames(3)
	assert_almost_eq(service.get_active_progress(1), 0.25, 0.0001, "manual mode must ignore _physics_process")
	assert_true(service.is_researched(1, &"tech.agriculture"))

	# reset_player clears completed and active research.
	service.reset_player(1)
	assert_eq(service.get_researched(1), none)
	assert_false(service.is_researched(1, &"tech.agriculture"))
	assert_eq(service.get_active_research(1), &"")
	assert_eq(service.get_active_progress(1), 0.0)
	assert_eq(service.get_active_remaining(1), 0.0)
	assert_almost_eq(service.get_effect_multiplier(1, "gather_rate_multiplier"), 1.0, 0.00001)
	assert_eq(service.get_effect_multiplier(1, "build_speed_multiplier"), 1.0)
	assert_true(bool(service.can_start_research(1, &"tech.agriculture", resource_camp)["ok"]), "tech can be researched again after reset")
	assert_true(bool(service.start_research(1, &"tech.agriculture", resource_camp)["ok"]))
	service.reset_player(42)  # unknown player is safe
	assert_eq(service.get_active_research(42), &"")

	# configure() clears all per-player state.
	service.configure(tree)
	assert_eq(service.get_researched(1), none)
	assert_eq(service.get_active_research(1), &"")
	assert_eq(service.get_researched(42), none)
	service.configure_player(1)
	assert_true(bool(service.start_research(1, &"tech.agriculture", resource_camp)["ok"]))

	# Auto process wiring toggles physics processing.
	assert_false(service.is_auto_process(), "configure() must not change the auto-process flag")
	service.set_auto_process(true)
	assert_true(service.is_auto_process())
	assert_true(service.is_physics_processing())
	service.set_auto_process(false)
	assert_false(service.is_physics_processing())

	# Default for a freshly added service is auto process enabled; _physics_process
	# drives advance() and completes a short research within a few frames.
	var fast_service: TechnologyService = TechnologyService.new()
	fast_service.configure(TechnologyTree.new([_make_def(&"tech.instant", 1, 0.05)]))
	add_root_node(fast_service)
	assert_true(fast_service.is_auto_process())
	assert_true(fast_service.is_physics_processing())
	fast_service.configure_player(5)
	assert_true(bool(fast_service.start_research(5, &"tech.instant", none)["ok"]))
	await wait_physics_frames(6)
	assert_true(fast_service.is_researched(5, &"tech.instant"), "auto _physics_process must complete a 0.05s research within 6 physics frames")
	fast_service.set_auto_process(false)

