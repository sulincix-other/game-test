extends "res://tests/framework/test_case.gd"
## Application-layer tests for the local duel command endpoint orchestration.

const KNIGHT_SCENE_PATH: String = "res://scenes/entities/heroes/knight.tscn"
const CRIMSON_SCENE_PATH: String = "res://scenes/entities/heroes/crimson_knight.tscn"
const BOUNDS := Rect2(-22.0, -19.0, 44.0, 38.0)


func test_attack_stops_movement_and_move_cancels_attack() -> void:
	var env: Dictionary = await _make_env()
	var knight: HeroEntity = env["knight"]
	var crimson: HeroEntity = env["crimson"]
	var endpoint: LocalDuelCommandEndpoint = env["endpoint"]
	var combat: CombatService = env["combat"]

	assert_true(endpoint.request_move(knight, Vector3(-5.0, 0.0, -5.0)), "valid move should be accepted")
	assert_true(knight.is_moving())
	assert_true(endpoint.request_attack(knight, crimson), "valid attack should be accepted")
	assert_true(combat.get_attack_target(knight) == crimson, "attack target should be stored")
	assert_false(knight.is_moving(), "accepted attack must stop the previous move order")

	assert_true(endpoint.request_move(knight, Vector3(-6.0, 0.0, -5.0)), "second valid move should be accepted")
	assert_false(combat.is_attacking(knight), "accepted move must cancel the active attack")
	assert_true(knight.is_moving())

	assert_true(endpoint.request_attack(knight, crimson))
	assert_true(endpoint.request_stop(knight))
	assert_false(combat.is_attacking(knight), "stop must cancel the active attack")
	assert_false(knight.is_moving(), "stop must halt movement")
	_free_env(env)


func test_rejected_requests_do_not_interrupt_existing_orders() -> void:
	var env: Dictionary = await _make_env()
	var knight: HeroEntity = env["knight"]
	var crimson: HeroEntity = env["crimson"]
	var endpoint: LocalDuelCommandEndpoint = env["endpoint"]
	var combat: CombatService = env["combat"]

	assert_true(endpoint.request_move(knight, Vector3(-5.0, 0.0, -5.0)))
	assert_false(endpoint.request_attack(knight, null), "invalid attack target must be rejected")
	assert_true(knight.is_moving(), "rejected attack must not stop an existing move order")
	assert_false(combat.is_attacking(knight))

	assert_true(endpoint.request_attack(knight, crimson))
	assert_false(endpoint.request_move(knight, Vector3(999.0, 0.0, 999.0)), "out-of-bounds move must be rejected")
	assert_true(combat.get_attack_target(knight) == crimson, "rejected move must not cancel the active attack")

	assert_false(endpoint.request_move(null, Vector3.ZERO), "null hero request must fail safely")
	assert_false(endpoint.request_stop(null))
	assert_false(endpoint.request_attack(null, crimson))
	endpoint.cancel_attack(null)
	_free_env(env)


func test_endpoint_without_services_is_inert() -> void:
	var endpoint := LocalDuelCommandEndpoint.new()
	assert_false(endpoint.request_move(null, Vector3.ZERO))
	assert_false(endpoint.request_stop(null))
	assert_false(endpoint.request_attack(null, null))
	endpoint.cancel_attack(null)
	assert_null(endpoint.get_command_service())
	assert_null(endpoint.get_combat_service())


func _make_env() -> Dictionary:
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE_PATH)
	var crimson: HeroEntity = await _spawn_hero(CRIMSON_SCENE_PATH)
	var command_service := HeroCommandService.new()
	command_service.configure(BOUNDS)
	var combat := CombatService.new()
	combat.set_physics_process(false)
	combat.register_hero(knight)
	combat.register_hero(crimson)
	var endpoint := LocalDuelCommandEndpoint.new()
	endpoint.configure(command_service, combat)
	return {"knight": knight, "crimson": crimson, "command": command_service, "combat": combat, "endpoint": endpoint}


func _free_env(env: Dictionary) -> void:
	var combat: CombatService = env["combat"]
	if combat != null and is_instance_valid(combat):
		combat.free()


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
