extends "res://tests/framework/test_case.gd"
## Domain/application tests for the authoritative duel result owner.

const KNIGHT_SCENE_PATH: String = "res://scenes/entities/heroes/knight.tscn"
const VANGUARD_SCENE_PATH: String = "res://scenes/entities/heroes/vanguard.tscn"


func test_enemy_death_declares_player_victory_once() -> void:
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE_PATH)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE_PATH)
	var flow := DuelMatchService.new()
	var outcomes: Array[StringName] = []
	flow.match_ended.connect(func(outcome: StringName) -> void:
		outcomes.append(outcome)
	)
	flow.configure(knight, vanguard)
	assert_false(flow.is_finished())
	assert_eq(flow.get_outcome(), &"")

	vanguard.get_hero_state().apply_damage(10000.0)
	assert_true(flow.is_finished(), "duel should finish when the enemy dies")
	assert_eq(flow.get_outcome(), DuelMatchService.OUTCOME_PLAYER_WON)
	assert_eq(outcomes, [DuelMatchService.OUTCOME_PLAYER_WON], "result must be emitted exactly once")
	vanguard.get_hero_state().apply_damage(10.0)
	assert_eq(outcomes.size(), 1, "dead heroes cannot finish the match twice")
	flow.free()


func test_player_death_declares_defeat() -> void:
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE_PATH)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE_PATH)
	var flow := DuelMatchService.new()
	var outcomes: Array[StringName] = []
	flow.match_ended.connect(func(outcome: StringName) -> void:
		outcomes.append(outcome)
	)
	flow.configure(knight, vanguard)
	knight.get_hero_state().apply_damage(10000.0)
	assert_true(flow.is_finished())
	assert_eq(flow.get_outcome(), DuelMatchService.OUTCOME_PLAYER_LOST)
	assert_eq(outcomes, [DuelMatchService.OUTCOME_PLAYER_LOST])
	flow.free()


func test_reconfigure_resets_finished_state() -> void:
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE_PATH)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE_PATH)
	var flow := DuelMatchService.new()
	flow.configure(knight, vanguard)
	knight.get_hero_state().apply_damage(10000.0)
	assert_true(flow.is_finished())
	flow.configure(knight, vanguard)
	assert_false(flow.is_finished(), "reconfiguring should reset the previous result")
	assert_eq(flow.get_outcome(), &"")
	flow.configure(null, null)
	assert_false(flow.is_finished())
	flow.free()


func _spawn_hero(scene_path: String) -> HeroEntity:
	var scene: PackedScene = load(scene_path) as PackedScene
	assert_not_null(scene, "hero scene should load: %s" % scene_path)
	if scene == null:
		return null
	var hero: HeroEntity = scene.instantiate() as HeroEntity
	assert_not_null(hero)
	if hero == null:
		return null
	add_root_node(hero)
	await get_scene_tree().process_frame
	return hero
