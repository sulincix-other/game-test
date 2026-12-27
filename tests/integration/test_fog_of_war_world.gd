extends "res://tests/framework/test_case.gd"
## Headless integration tests for SkirmishWorld fog of war (phase 2).

const PLAYER: int = 1
const ENEMY: int = 2
const DEFAULT_OPTIONS: Dictionary = {
	"auto_attack_enabled": false,
	"fog_of_war_enabled": false,
	"fog_start_explored": false,
	"heroes_enabled": false,
	"starting_age_id": "age.outpost",
}


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _make_map() -> TestValleyMap:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _create_world(options: Dictionary = {}) -> SkirmishWorld:
	var map: TestValleyMap = await _make_map()
	var world := SkirmishWorld.new()
	world.name = "TestFogWorld"
	add_root_node(world)
	world.configure(map, {}, options)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _camp(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _first_unit(world: SkirmishWorld, player_id: int, unit_id: StringName) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.definition != null and unit.definition.unit_id == unit_id:
			return unit
	return null


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_options_defaults_sanitization_and_copy() -> void:
	var world: SkirmishWorld = await _create_world()
	assert_false(world.is_fog_enabled(), "fog default off")
	assert_false(world.is_auto_attack_enabled(), "auto-attack default off")
	assert_eq(world.get_match_options(), DEFAULT_OPTIONS, "legacy-neutral defaults")
	assert_false(world.get_visibility_service().is_enabled(), "service disabled by default")
	world.set_match_options({
		"fog_of_war_enabled": true,
		"auto_attack_enabled": "yes",
		"fog_start_explored": 1,
		"unknown_key": true,
	})
	var merged: Dictionary = world.get_match_options()
	assert_true(world.is_fog_enabled(), "bool option applied")
	assert_false(world.is_auto_attack_enabled(), "non-bool ignored")
	assert_false(bool(merged.get("fog_start_explored", true)), "int is not bool")
	assert_false(merged.has("unknown_key"), "unknown key ignored")
	world.set_match_options({"auto_attack_enabled": true})
	assert_true(world.is_auto_attack_enabled())
	assert_true(world.is_fog_enabled(), "merge keeps earlier option")
	merged["fog_of_war_enabled"] = false
	assert_true(world.is_fog_enabled(), "get_match_options returns a copy")


func test_unexplored_start_lights_camp_and_hides_distant_enemy() -> void:
	var world: SkirmishWorld = await _create_world({"fog_of_war_enabled": true})
	var own_camp: BuildingEntity = _camp(world, PLAYER)
	var enemy_camp: BuildingEntity = _camp(world, ENEMY)
	var own_militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var enemy_militia: SkirmishUnitEntity = _first_unit(world, ENEMY, &"unit.militia")
	assert_true(world.is_fog_enabled())
	assert_false(world.is_auto_attack_enabled())
	assert_eq(world.get_fog_state_at(PLAYER, own_camp.global_position), FogGrid.STATE_VISIBLE, "camp lit")
	assert_eq(world.get_fog_state_at(PLAYER, own_militia.global_position), FogGrid.STATE_VISIBLE)
	assert_true(world.is_position_visible_to(PLAYER, own_camp.global_position))
	assert_eq(world.get_fog_state_at(PLAYER, enemy_camp.global_position), FogGrid.STATE_UNEXPLORED, "enemy camp unexplored")
	assert_false(world.is_position_explored_to(PLAYER, enemy_camp.global_position))
	assert_false(world.is_position_visible_to(PLAYER, enemy_militia.global_position))
	assert_false(world.is_entity_visible_to(PLAYER, enemy_camp), "hidden enemy building")
	assert_false(world.is_entity_visible_to(PLAYER, enemy_camp.entity_id), "hidden by id")
	assert_false(world.is_entity_visible_to(PLAYER, enemy_militia), "hidden enemy unit")
	assert_true(world.is_entity_visible_to(PLAYER, own_camp), "own building always visible")
	assert_true(world.is_entity_visible_to(PLAYER, own_militia.entity_id), "own unit always visible")
	assert_eq(world.get_fog_state_at(ENEMY, enemy_camp.global_position), FogGrid.STATE_VISIBLE)
	assert_true(world.is_entity_visible_to(ENEMY, enemy_militia))
	assert_eq(world.get_visible_enemy_unit_ids(PLAYER).size(), 0, "no enemy units visible at start")
	assert_almost_eq(world.get_entity_vision_range(own_militia), 9.0, 0.001)
	assert_almost_eq(world.get_entity_vision_range(own_camp), 15.0, 0.001)
	assert_almost_eq(world.get_entity_vision_range(null), 0.0, 0.001)
	assert_false(world.is_entity_visible_to(PLAYER, null))
	assert_false(world.is_entity_visible_to(PLAYER, 999999))


func test_visibility_updated_signal_only_on_revision_change() -> void:
	var map: TestValleyMap = await _make_map()
	var world := SkirmishWorld.new()
	world.name = "TestFogSignalWorld"
	add_root_node(world)
	world.configure(map, {}, {"fog_of_war_enabled": true})
	world.set_ai_enabled(false)
	world.set_physics_process(false)
	var events: Array[int] = []
	world.visibility_updated.connect(func(player_id: int) -> void:
		events.append(player_id)
	)
	world.start_match()
	assert_true(events.has(PLAYER), "start reveal emits for viewer 1")
	assert_true(events.has(ENEMY), "start reveal emits for viewer 2")
	events.clear()
	var revision_before: int = world.get_visibility_service().get_revision(PLAYER)
	_advance(world, 0.25)
	assert_eq(events.size(), 0, "idle ticks do not re-emit")
	assert_eq(world.get_visibility_service().get_revision(PLAYER), revision_before, "revision stable while idle")
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], Vector3(-12.0, 0.0, -7.0)))
	_advance(world, 3.0)
	assert_greater(float(world.get_visibility_service().get_revision(PLAYER)), float(revision_before), "movement bumps revision")
	assert_true(events.has(PLAYER), "movement emits for viewer 1")
	# Fog disabled: legacy world emits nothing and does no grid work.
	var off_world: SkirmishWorld = await _create_world()
	var off_events: Array[int] = []
	off_world.visibility_updated.connect(func(player_id: int) -> void:
		off_events.append(player_id)
	)
	_advance(off_world, 0.5)
	assert_eq(off_events.size(), 0, "fog-off world never emits")
	assert_false(off_world.get_visibility_service().is_enabled())


func test_move_reveals_and_leaving_dims_to_explored() -> void:
	var world: SkirmishWorld = await _create_world({"fog_of_war_enabled": true})
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var start: Vector3 = militia.global_position
	# Outside the starter town center (vision 15) + hero/worker coverage.
	var far_post := Vector3(-2.0, 0.0, -24.0)
	var probe := Vector3(-1.0, 0.0, -26.0)
	assert_eq(world.get_fog_state_at(PLAYER, probe), FogGrid.STATE_UNEXPLORED, "probe unexplored at start")
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], far_post))
	_advance(world, 8.0)
	assert_less_equal(_planar(militia.global_position, far_post), 0.5, "militia reached far post")
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_eq(world.get_fog_state_at(PLAYER, probe), FogGrid.STATE_VISIBLE, "moving unit reveals new area")
	assert_true(world.is_position_visible_to(PLAYER, probe))
	assert_true(world.is_position_explored_to(PLAYER, probe))
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], start))
	_advance(world, 8.0)
	assert_less_equal(_planar(militia.global_position, start), 0.5, "militia returned")
	assert_eq(world.get_fog_state_at(PLAYER, probe), FogGrid.STATE_EXPLORED, "abandoned area dims to explored")
	assert_true(world.is_position_explored_to(PLAYER, probe))
	assert_false(world.is_position_visible_to(PLAYER, probe))
	assert_eq(world.get_fog_state_at(PLAYER, start), FogGrid.STATE_VISIBLE, "camp area stays lit")


func test_enemy_hidden_until_vision_reaches_it() -> void:
	var world: SkirmishWorld = await _create_world({"fog_of_war_enabled": true})
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var enemy_camp: BuildingEntity = _camp(world, ENEMY)
	var enemy_pos := Vector3(0.0, 0.0, -25.0)
	var scout_post := Vector3(4.0, 0.0, -20.0)
	var enemy: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.militia", enemy_pos
	) as SkirmishUnitEntity
	assert_not_null(enemy)
	assert_false(world.is_position_visible_to(PLAYER, enemy.global_position), "spawn hidden")
	assert_eq(world.get_fog_state_at(PLAYER, enemy.global_position), FogGrid.STATE_UNEXPLORED)
	assert_false(world.is_entity_visible_to(PLAYER, enemy))
	assert_false(world.get_visible_enemy_unit_ids(PLAYER).has(enemy.entity_id))
	assert_false(world.is_entity_visible_to(PLAYER, enemy_camp), "enemy building hidden")
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], scout_post))
	_advance(world, 7.0)
	assert_less_equal(_planar(militia.global_position, scout_post), 0.5, "scout arrived")
	assert_true(world.is_position_visible_to(PLAYER, enemy.global_position), "enemy position revealed")
	assert_true(world.is_position_explored_to(PLAYER, enemy.global_position))
	assert_true(world.is_entity_visible_to(PLAYER, enemy), "enemy now visible")
	assert_eq(world.get_visible_enemy_unit_ids(PLAYER), [enemy.entity_id] as Array[int], "visible enemy list sorted")
	assert_false(world.is_entity_visible_to(PLAYER, enemy_camp), "enemy camp still out of sight")


func test_fog_disabled_reports_everything_visible() -> void:
	var world: SkirmishWorld = await _create_world()
	var own_militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var enemy_camp: BuildingEntity = _camp(world, ENEMY)
	var enemy_militia: SkirmishUnitEntity = _first_unit(world, ENEMY, &"unit.militia")
	assert_false(world.is_fog_enabled())
	assert_false(world.get_visibility_service().is_enabled())
	assert_false(world.is_auto_attack_enabled())
	assert_eq(world.get_fog_state_at(PLAYER, enemy_camp.global_position), FogGrid.STATE_VISIBLE)
	assert_true(world.is_position_visible_to(PLAYER, enemy_camp.global_position))
	assert_true(world.is_position_explored_to(PLAYER, enemy_militia.global_position))
	assert_true(world.is_entity_visible_to(PLAYER, enemy_camp), "fog off: enemy building visible")
	assert_true(world.is_entity_visible_to(PLAYER, enemy_militia.entity_id), "fog off: enemy unit visible")
	var expected_ids: Array[int] = []
	for unit: SkirmishUnitEntity in world.get_units(ENEMY):
		expected_ids.append(unit.entity_id)
	expected_ids.sort()
	assert_eq(world.get_visible_enemy_unit_ids(PLAYER), expected_ids, "all enemy units visible")
	assert_true(world.request_attack(PLAYER, [own_militia.entity_id] as Array[int], enemy_camp.entity_id), "fog off attack accepted")


func test_fog_start_explored_marks_all_explored_and_camp_visible() -> void:
	var world: SkirmishWorld = await _create_world({
		"fog_of_war_enabled": true,
		"fog_start_explored": true,
	})
	var own_camp: BuildingEntity = _camp(world, PLAYER)
	var enemy_camp: BuildingEntity = _camp(world, ENEMY)
	var enemy_militia: SkirmishUnitEntity = _first_unit(world, ENEMY, &"unit.militia")
	var grid: FogGrid = world.get_visibility_service().get_grid(PLAYER)
	assert_not_null(grid)
	assert_eq(grid.get_explored_cell_count(), grid.get_cols() * grid.get_rows(), "every cell discovered")
	assert_eq(world.get_fog_state_at(PLAYER, enemy_camp.global_position), FogGrid.STATE_EXPLORED, "enemy camp dimmed not visible")
	assert_true(world.is_position_explored_to(PLAYER, enemy_camp.global_position))
	assert_false(world.is_position_visible_to(PLAYER, enemy_camp.global_position))
	assert_false(world.is_entity_visible_to(PLAYER, enemy_camp), "explored enemy still needs vision")
	assert_false(world.is_entity_visible_to(PLAYER, enemy_militia))
	assert_eq(world.get_visible_enemy_unit_ids(PLAYER).size(), 0)
	assert_eq(world.get_fog_state_at(PLAYER, own_camp.global_position), FogGrid.STATE_VISIBLE, "camp lit over explored")
	assert_eq(grid.get_state_at(Vector3(28.0, 0.0, 25.0)), FogGrid.STATE_EXPLORED, "far corner remembered")
	assert_true(world.is_entity_visible_to(PLAYER, own_camp), "own camp visible")
	assert_true(world.is_entity_visible_to(PLAYER, _first_unit(world, PLAYER, &"unit.militia")))


func test_request_attack_rejects_hidden_target_with_feedback() -> void:
	var world: SkirmishWorld = await _create_world({"fog_of_war_enabled": true})
	var own_militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var hidden_enemy: SkirmishUnitEntity = _first_unit(world, ENEMY, &"unit.militia")
	var messages: Array[String] = []
	var errors: Array[bool] = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			messages.append(message)
			errors.append(is_error)
	)
	assert_false(
		world.request_attack(PLAYER, [own_militia.entity_id] as Array[int], hidden_enemy.entity_id),
		"hidden enemy rejected"
	)
	assert_eq(own_militia.get_task(), SkirmishUnitEntity.TASK_IDLE, "no attack order issued")
	assert_true(messages.has("Target is hidden by fog of war."), "fog rejection feedback: %s" % str(messages))
	assert_true(errors.has(true), "rejection is flagged as error")
	messages.clear()
	var own_camp: BuildingEntity = _camp(world, PLAYER)
	assert_not_null(own_camp, "own starting Town Center present")
	var visible_enemy: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.worker", own_camp.global_position + Vector3(2.5, 0.0, 2.5)
	) as SkirmishUnitEntity
	assert_not_null(visible_enemy)
	assert_true(world.is_entity_visible_to(PLAYER, visible_enemy), "nearby enemy visible via camp")
	assert_true(
		world.request_attack(PLAYER, [own_militia.entity_id] as Array[int], visible_enemy.entity_id),
		"visible enemy accepted"
	)
	assert_eq(own_militia.get_task(), SkirmishUnitEntity.TASK_ATTACK)
	assert_eq(own_militia.get_task_target_id(), visible_enemy.entity_id)
	assert_false(messages.has("Target is hidden by fog of war."), "no fog feedback on visible target")
