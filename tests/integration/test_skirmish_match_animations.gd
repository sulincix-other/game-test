extends "res://tests/framework/test_case.gd"
## Integration checks for the SkirmishMatch -> SkirmishAnimationController wiring.
## Uses the real skirmish_match.tscn + TestValleyMap + SkirmishWorld, AI disabled,
## and advances world + controller explicitly (no real sleeps).

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


func _spawn_match(disable_auto_process: bool = true) -> SkirmishMatch:
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	if disable_auto_process:
		var controller: SkirmishAnimationController = match_scene.get_animation_controller()
		if controller != null:
			controller.set_auto_process(false)
	await wait_physics_frames(3)
	return match_scene


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _militia(world: SkirmishWorld, player_id: int = PLAYER) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if not unit.is_worker():
			return unit
	return null


## Home base building for the player: town center, or the legacy campfire.
func _home_building(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	var fallback: BuildingEntity = null
	for building: BuildingEntity in world.get_buildings(player_id):
		if building == null or building.definition == null:
			continue
		if building.definition.building_id == &"building.town_center":
			return building
		if building.definition.building_id == &"building.campfire":
			fallback = building
	return fallback


func _nearest_resource_node(world: SkirmishWorld, from: Vector3, kind: StringName = &"") -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if not node.is_alive():
			continue
		if kind != &"" and node.resource_kind != kind:
			continue
		var distance: float = node.global_position.distance_squared_to(from)
		if distance < best_distance:
			best = node
			best_distance = distance
	return best


func _expected_tracked(world: SkirmishWorld) -> int:
	return (
		world.get_units(PLAYER).size() + world.get_units(ENEMY).size()
		+ world.get_buildings(PLAYER).size() + world.get_buildings(ENEMY).size()
	)


func _find_open_position(world: SkirmishWorld, building_id: StringName, center: Vector3) -> Vector3:
	for ring: int in range(1, 14):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 1.5 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if bool(world.can_place_building(PLAYER, building_id, candidate, false)["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _step(world: SkirmishWorld, controller: SkirmishAnimationController, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0001:
		var slice: float = minf(step, remaining)
		world.advance(slice)
		controller.advance(slice)
		remaining -= slice


func _snapshot_entity(entity: Node3D) -> Dictionary:
	return {
		"position": entity.global_position,
		"health": float(entity.call("get_health")) if entity.has_method("get_health") else -1.0,
		"task": StringName(entity.call("get_worker_task")) if entity.has_method("get_worker_task") else &"",
	}


func _assert_snapshot_unchanged(entity: Node3D, snapshot: Dictionary, label: String) -> void:
	assert_true(entity.global_position.is_equal_approx(snapshot["position"] as Vector3), label + ": position untouched")
	if entity.has_method("get_health"):
		assert_almost_eq(float(entity.call("get_health")), float(snapshot["health"]), 0.0001, label + ": health untouched")
	if entity.has_method("get_worker_task"):
		assert_eq(StringName(entity.call("get_worker_task")), snapshot["task"] as StringName, label + ": orders untouched")


func test_match_wires_animations_for_gather_move_attack_death_without_gameplay_writes() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var controller: SkirmishAnimationController = match_scene.get_animation_controller()
	assert_not_null(world)
	assert_not_null(controller, "SkirmishMatch exposes its animation controller")
	if world == null or controller == null:
		return
	assert_eq(controller.name, "SkirmishAnimations")
	assert_eq(controller.get_parent(), match_scene)
	assert_eq(controller.get_world(), world)
	assert_eq(controller.get_tracked_count(), _expected_tracked(world), "tracks every unit and building in the match")
	assert_true(world.get_selectables().size() > controller.get_tracked_count(), "resource nodes stay untracked")

	# Animation wiring is independent of fog of war: keep every entity visible
	# so the scripted teleport-and-attack sequence is not gated by vision ticks.
	world.set_match_options({"fog_of_war_enabled": false})
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var militia: SkirmishUnitEntity = _militia(world, PLAYER)
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	assert_not_null(enemy_worker, "enemy worker exists")
	var camp: BuildingEntity = _home_building(world, PLAYER)
	var worker_anim: ProceduralAnimator = controller.get_animator_for(worker.entity_id)
	var militia_anim: ProceduralAnimator = controller.get_animator_for(militia.entity_id)
	var enemy_anim: ProceduralAnimator = controller.get_animator_for(enemy_worker.entity_id)
	assert_not_null(camp, "home building exists")
	if camp == null:
		return
	var camp_anim: ProceduralAnimator = controller.get_animator_for(camp.entity_id)
	assert_not_null(worker_anim, "worker animator exists")
	assert_not_null(militia_anim, "militia animator exists")
	assert_not_null(enemy_anim, "enemy animator exists")
	assert_not_null(camp_anim, "home building animator exists")
	if worker_anim == null or militia_anim == null or enemy_anim == null or camp_anim == null:
		return
	assert_false(worker_anim.is_processing(), "controller is the single clock for tracked animators")
	assert_false(camp_anim.is_processing())

	# Visual-only controller advance changes nothing in gameplay state.
	controller.advance(0.1)
	var worker_snap: Dictionary = _snapshot_entity(worker)
	var militia_snap: Dictionary = _snapshot_entity(militia)
	var camp_snap: Dictionary = _snapshot_entity(camp)
	var resources_snap: Dictionary = world.get_player_resources(PLAYER).duplicate()
	controller.advance(0.5)
	_assert_snapshot_unchanged(worker, worker_snap, "visual-only advance worker")
	_assert_snapshot_unchanged(militia, militia_snap, "visual-only advance militia")
	_assert_snapshot_unchanged(camp, camp_snap, "visual-only advance home building")
	assert_eq(world.get_player_resources(PLAYER), resources_snap, "resources untouched by animation")

	# Gather: request_gather drives GATHER while the real economy loop runs.
	# Make sure a wood drop-off exists even if the home building does not accept wood.
	var has_wood_dropoff: bool = false
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building != null and building.definition != null and building.is_alive() and building.is_constructed() and building.definition.accepts_dropoff(&"wood"):
			has_wood_dropoff = true
			break
	if not has_wood_dropoff:
		var dropoff: BuildingEntity = world.call(
			"_spawn_building", PLAYER, &"building.resource_camp",
			camp.global_position + Vector3(4.5, 0.0, 0.0), true
		) as BuildingEntity
		assert_not_null(dropoff, "wood drop-off spawned for the gather loop")
		world.advance(0.05)
		controller.advance(0.05)
	var node: ResourceNodeEntity = _nearest_resource_node(world, worker.global_position, &"wood")
	assert_not_null(node)
	if node == null:
		return
	assert_true(world.request_gather(PLAYER, [worker.entity_id], node.entity_id))
	world.advance(0.1)
	var worker_before_ctrl: Dictionary = _snapshot_entity(worker)
	controller.advance(0.25)
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.GATHER, "gather task drives GATHER mode")
	assert_true(worker_anim.get_limb_rotation_offset(&"arm_r").x < -0.3, "chopping arm raised")
	_assert_snapshot_unchanged(worker, worker_before_ctrl, "controller tick during gather")
	var wood_before: int = int(world.get_player_resources(PLAYER)["wood"])
	var saw_deliver: bool = false
	var guard: int = 0
	while int(world.get_player_resources(PLAYER)["wood"]) == wood_before and guard < 600:
		world.advance(0.1)
		controller.advance(0.1)
		guard += 1
		if worker.get_worker_task() == &"deliver":
			saw_deliver = true
		assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.GATHER, "gather/deliver stays in GATHER mode")
	assert_true(saw_deliver, "worker reached deliver while animating")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), wood_before + 10, "gather loop still deposits wood")
	assert_true(world.request_stop(PLAYER, [worker.entity_id]))
	controller.advance(0.1)
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "stopped worker idles")

	# Move: MOVE while travelling, IDLE on arrival.
	var bounds: Rect2 = world.get_bounds()
	var destination: Vector3 = militia.global_position + Vector3(2.4, 0.0, 1.5)
	destination.x = clampf(destination.x, bounds.position.x + 1.0, bounds.end.x - 1.0)
	destination.z = clampf(destination.z, bounds.position.y + 1.0, bounds.end.y - 1.0)
	var start_pos: Vector3 = militia.global_position
	assert_true(world.request_move(PLAYER, [militia.entity_id], destination))
	world.advance(0.1)
	var pos_after_world: Vector3 = militia.global_position
	controller.advance(0.1)
	assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.MOVE, "move task drives MOVE mode")
	assert_true(absf(militia_anim.get_limb_rotation_offset(&"leg_l").x) > 0.1, "leg stride plays while travelling")
	assert_true(militia.global_position.is_equal_approx(pos_after_world), "controller never moves units")
	guard = 0
	while militia.get_worker_task() == &"move" and guard < 200:
		world.advance(0.1)
		controller.advance(0.1)
		guard += 1
		if militia.get_worker_task() == &"move":
			assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.MOVE, "still walking")
	assert_eq(militia.get_worker_task(), &"idle", "unit arrived")
	assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "arrived unit idles")
	assert_greater(Vector2(militia.global_position.x - start_pos.x, militia.global_position.z - start_pos.z).length(), 0.4, "gameplay movement happened")

	# Attack: ATTACK mode plus attack/hit pulses from real combat ticks.
	var attack_pulses: Array[int] = [0]
	var enemy_hits: Array[int] = [0]
	militia_anim.attack_triggered.connect(func() -> void: attack_pulses[0] += 1)
	enemy_anim.hit_triggered.connect(func() -> void: enemy_hits[0] += 1)
	militia.global_position = Vector3(0.0, 0.0, 8.0)
	# Defender is a weaker enemy worker placed out of melee reach: the attack
	# task first walks the attacker in (MOVE), switches to ATTACK once inside
	# weapon reach, and the militia reliably wins the resulting exchange.
	enemy_worker.global_position = Vector3(0.0, 0.0, 11.0)
	# Off-screen entities are visually culled by VisibilityCullingController;
	# keep the teleported fight inside the camera frustum so animation plays.
	match_scene.get_camera_rig().set_focus_immediate(Vector3(0.0, 0.0, 9.5))
	var culler: VisibilityCullingController = match_scene.get_visibility_culler()
	if culler != null:
		culler.update_now()
	var enemy_id: int = enemy_worker.entity_id
	var enemy_health_before: float = enemy_worker.get_health()
	assert_true(world.request_attack(PLAYER, [militia.entity_id], enemy_id))
	world.advance(0.1)
	controller.advance(0.1)
	assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.MOVE, "out-of-reach attack task walks first")
	var saw_attack_mode: bool = false
	guard = 0
	while enemy_worker.get_health() >= enemy_health_before and guard < 120:
		world.advance(0.1)
		var health_after_world: float = enemy_worker.get_health()
		controller.advance(0.1)
		guard += 1
		assert_almost_eq(enemy_worker.get_health(), health_after_world, 0.0001, "controller never edits health")
		if militia_anim.get_mode() == ProceduralAnimator.Mode.ATTACK:
			saw_attack_mode = true
	assert_true(saw_attack_mode, "in-reach attack task drives ATTACK mode")
	assert_true(enemy_worker.get_health() < enemy_health_before, "attack landed in the match scene")
	assert_greater(float(attack_pulses[0]), 0.0, "attack swing pulsed on cooldown jump")
	assert_greater(float(enemy_hits[0]), 0.0, "target hit recoil pulsed on health drop")
	assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.ATTACK)

	# Kill the defender through real combat: animator topples, controller untracks.
	var tracked_before: int = controller.get_tracked_count()
	guard = 0
	while enemy_worker.is_alive() and guard < 200:
		world.advance(0.1)
		controller.advance(0.1)
		guard += 1
	assert_false(enemy_worker.is_alive(), "defender dies in combat")
	assert_eq(enemy_anim.get_mode(), ProceduralAnimator.Mode.DEAD, "death topple triggered")
	assert_null(controller.get_animator_for(enemy_id), "dead unit untracked")
	assert_eq(controller.get_tracked_count(), tracked_before - 1, "tracked count drops on removal")
	enemy_anim.advance(1.2)
	assert_almost_eq(enemy_anim.get_root_rotation_offset().x, ProceduralAnimator.FALL_ANGLE, 0.0001, "dead unit settles toppled")
	assert_false(enemy_anim.is_animating())
	controller.advance(0.1)
	assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "attacker idles after target dies")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(enemy_worker), "removed unit freed")
	controller.advance(0.1)
	assert_eq(controller.get_tracked_count(), tracked_before - 1)

	# Freeing the whole match scene is clean.
	match_scene.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(match_scene), "match scene freed cleanly")
