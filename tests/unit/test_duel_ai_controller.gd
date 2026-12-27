extends "res://tests/framework/test_case.gd"
## Deterministic tests for the duel AI decision controller.

const KNIGHT_SCENE_PATH: String = "res://scenes/entities/heroes/knight.tscn"
const VANGUARD_SCENE_PATH: String = "res://scenes/entities/heroes/vanguard.tscn"


func test_ai_waits_for_initial_delay_then_requests_attack() -> void:
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE_PATH, Vector3(-2.0, 0.0, 0.0))
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE_PATH, Vector3(1.0, 0.0, 0.0))
	var combat := CombatService.new()
	combat.register_hero(knight)
	combat.register_hero(vanguard)
	var ai := DuelAiController.new()
	ai.initial_delay_seconds = 0.75
	ai.retarget_interval_seconds = 0.4
	var requested: Array[int] = [0]
	ai.attack_requested.connect(func(_attacker: HeroEntity, _target: HeroEntity) -> void:
		requested[0] += 1
	)
	ai.configure(vanguard, knight, combat)
	assert_false(ai.is_enabled())
	ai.advance(5.0)
	assert_false(combat.is_attacking(vanguard), "disabled AI must not issue orders")

	ai.set_enabled(true)
	ai.advance(0.5)
	assert_false(combat.is_attacking(vanguard), "AI must hesitate before engaging")
	ai.advance(0.3)
	assert_true(combat.is_attacking(vanguard), "AI should request an attack after its delay")
	assert_true(combat.get_attack_target(vanguard) == knight)
	assert_eq(requested[0], 1, "one accepted attack order should be emitted once")
	ai.advance(0.4)
	ai.advance(0.4)
	assert_eq(requested[0], 1, "active attack must not be re-requested")
	combat.free()
	ai.free()


func test_ai_stops_when_disabled_or_opponent_falls() -> void:
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE_PATH, Vector3(-2.0, 0.0, 0.0))
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE_PATH, Vector3(1.0, 0.0, 0.0))
	var combat := CombatService.new()
	combat.register_hero(knight)
	combat.register_hero(vanguard)
	var ai := DuelAiController.new()
	ai.initial_delay_seconds = 0.0
	ai.retarget_interval_seconds = 0.1
	ai.configure(vanguard, knight, combat)
	ai.set_enabled(true)
	ai.advance(0.01)
	assert_true(combat.is_attacking(vanguard), "zero-delay AI should engage immediately")

	ai.set_enabled(false)
	assert_false(combat.is_attacking(vanguard), "disabling AI must cancel its attack order")
	ai.set_enabled(true)
	ai.advance(0.01)
	assert_true(combat.is_attacking(vanguard))

	knight.get_hero_state().apply_damage(10000.0)
	combat.advance(0.02)
	assert_false(combat.is_attacking(vanguard), "attack must end when opponent dies")
	ai.advance(1.0)
	assert_false(combat.is_attacking(vanguard), "AI must not re-engage a dead opponent")
	combat.free()
	ai.free()


func test_ai_handles_missing_collaborators_without_errors() -> void:
	var ai := DuelAiController.new()
	ai.set_enabled(true)
	ai.advance(1.0)
	assert_true(ai.is_enabled(), "AI remains enabled but inert without collaborators")
	ai.configure(null, null, null)
	ai.advance(1.0)
	ai.set_enabled(false)
	ai.free()


func _spawn_hero(scene_path: String, position: Vector3) -> HeroEntity:
	var scene: PackedScene = load(scene_path) as PackedScene
	assert_not_null(scene, "hero scene should load: %s" % scene_path)
	if scene == null:
		return null
	var hero: HeroEntity = scene.instantiate() as HeroEntity
	assert_not_null(hero, "hero scene must have a HeroEntity root")
	if hero == null:
		return null
	add_root_node(hero)
	hero.global_position = position
	await get_scene_tree().process_frame
	return hero
