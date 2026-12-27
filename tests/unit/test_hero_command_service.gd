extends "res://tests/framework/test_case.gd"
## Application-layer tests for local-host move/stop order validation.

const KNIGHT_SCENE_PATH: String = "res://scenes/entities/heroes/knight.tscn"
const BOUNDS := Rect2(-10.0, -8.0, 20.0, 16.0)


func test_unconfigured_service_rejects_move_requests() -> void:
	var service := HeroCommandService.new()
	var rejected: Array[StringName] = _track_rejections(service)
	var hero: HeroEntity = await _spawn_hero()
	assert_false(service.request_move(hero, Vector3.ZERO), "service without bounds must reject")
	assert_eq(rejected, [HeroCommandService.REASON_OUT_OF_BOUNDS])


func test_invalid_hero_and_non_finite_destination_are_rejected() -> void:
	var service := _configured_service()
	var rejected: Array[StringName] = _track_rejections(service)
	assert_false(service.request_move(null, Vector3.ZERO))
	assert_eq(rejected.back(), HeroCommandService.REASON_INVALID_HERO)
	assert_false(service.request_stop(null))

	var hero: HeroEntity = await _spawn_hero()
	assert_false(service.request_move(hero, Vector3(NAN, 0.0, 0.0)))
	assert_eq(rejected.back(), HeroCommandService.REASON_INVALID_DESTINATION)
	assert_false(service.request_move(hero, Vector3(INF, 0.0, 1.0)))
	assert_eq(rejected.back(), HeroCommandService.REASON_INVALID_DESTINATION)
	assert_false(hero.is_moving(), "rejected destinations must not start movement")


func test_move_bounds_acceptance_and_stop() -> void:
	var service := _configured_service()
	var hero: HeroEntity = await _spawn_hero()
	var rejected: Array[StringName] = _track_rejections(service)
	var accepted: Array[Dictionary] = []
	service.move_order_accepted.connect(func(order_hero: HeroEntity, destination: Vector3) -> void:
		accepted.append({"hero": order_hero, "destination": destination})
	)

	assert_false(service.request_move(hero, Vector3(10.01, 0.0, 0.0)), "outside +X edge must be rejected")
	assert_eq(rejected.back(), HeroCommandService.REASON_OUT_OF_BOUNDS)
	assert_false(service.request_move(hero, Vector3(0.0, 0.0, -8.01)), "outside -Z edge must be rejected")
	assert_eq(rejected.back(), HeroCommandService.REASON_OUT_OF_BOUNDS)
	assert_eq(accepted.size(), 0)

	var edge_destination := Vector3(10.0, 0.0, 8.0)
	assert_true(service.request_move(hero, edge_destination), "inclusive bounds edge should be accepted")
	assert_eq(accepted.size(), 1)
	assert_true(accepted[0]["hero"] == hero)
	assert_eq(accepted[0]["destination"], edge_destination)
	assert_true(hero.is_moving(), "accepted move must be applied to the hero")

	assert_true(service.request_stop(hero), "stop on living hero should succeed")
	assert_false(hero.is_moving(), "stop must halt the hero")


func test_dead_hero_orders_are_rejected() -> void:
	var service := _configured_service()
	var hero: HeroEntity = await _spawn_hero()
	var rejected: Array[StringName] = _track_rejections(service)
	hero.get_hero_state().apply_damage(10000.0)
	assert_false(service.request_move(hero, Vector3.ZERO))
	assert_eq(rejected.back(), HeroCommandService.REASON_HERO_DEAD)
	assert_false(service.request_stop(hero))
	assert_eq(rejected.back(), HeroCommandService.REASON_HERO_DEAD)


func _configured_service() -> HeroCommandService:
	var service := HeroCommandService.new()
	service.configure(BOUNDS)
	return service


func _track_rejections(service: HeroCommandService) -> Array[StringName]:
	var reasons: Array[StringName] = []
	service.move_order_rejected.connect(func(_hero: HeroEntity, reason: StringName) -> void:
		reasons.append(reason)
	)
	return reasons


func _spawn_hero() -> HeroEntity:
	var scene: PackedScene = load(KNIGHT_SCENE_PATH) as PackedScene
	assert_not_null(scene, "knight scene should load")
	if scene == null:
		return null
	var hero: HeroEntity = scene.instantiate() as HeroEntity
	assert_not_null(hero, "knight scene must have a HeroEntity root")
	if hero == null:
		return null
	add_root_node(hero)
	await get_scene_tree().process_frame
	return hero
