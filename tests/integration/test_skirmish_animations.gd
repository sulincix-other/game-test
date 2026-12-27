extends "res://tests/framework/test_case.gd"
## Headless integration tests for SkirmishAnimationController.
## Real SkirmishWorld + TestValleyMap, AI disabled, fully deterministic via
## world.advance() + controller.advance() (auto-process disabled in tests).

const PLAYER: int = 1
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestSkirmishWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _make_controller(world: SkirmishWorld) -> SkirmishAnimationController:
	var controller := SkirmishAnimationController.new()
	controller.name = "SkirmishAnimations"
	controller.set_auto_process(false)
	add_root_node(controller)
	controller.configure(world)
	return controller


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _floor_units(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if not unit.is_worker():
			result.append(unit)
	return result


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


func _wood_node(world: SkirmishWorld) -> ResourceNodeEntity:
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"wood":
			return node
	return null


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


func _tick(world: SkirmishWorld, controller: SkirmishAnimationController, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0001:
		var slice: float = minf(step, remaining)
		world.advance(slice)
		controller.advance(slice)
		remaining -= slice


func _animator_child_count(node: Node) -> int:
	var count: int = 0
	for child: Node in node.get_children():
		if child is ProceduralAnimator:
			count += 1
	return count


func test_controller_attaches_units_and_buildings_and_ignores_resource_nodes() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var expected: int = _expected_tracked(world)
	assert_greater(float(expected), 0.0)
	assert_eq(controller.get_tracked_count(), expected, "tracks every unit and building")
	assert_true(world.get_selectables().size() > expected, "resource nodes are selectable but not tracked")
	assert_eq(controller.get_world(), world)

	var worker: SkirmishUnitEntity = _workers(world)[0]
	var militia: SkirmishUnitEntity = _floor_units(world)[0]
	var camp: BuildingEntity = _home_building(world, PLAYER)
	var worker_anim: ProceduralAnimator = controller.get_animator_for(worker.entity_id)
	var militia_anim: ProceduralAnimator = controller.get_animator_for(militia.entity_id)
	assert_not_null(camp, "player home building exists")
	if camp == null:
		return
	var camp_anim: ProceduralAnimator = controller.get_animator_for(camp.entity_id)
	assert_not_null(worker_anim, "worker animator attached")
	assert_not_null(militia_anim, "soldier animator attached")
	assert_not_null(camp_anim, "home building animator attached")
	if worker_anim == null or militia_anim == null or camp_anim == null:
		return
	assert_eq(worker_anim.get_host(), worker)
	assert_eq(camp_anim.get_host(), camp)
	assert_false(worker_anim.is_processing(), "controller owns the clock; animator auto-process disabled")
	assert_false(camp_anim.is_processing())
	assert_eq(_animator_child_count(worker), 1)
	assert_eq(_animator_child_count(camp), 1)

	var resource_node: ResourceNodeEntity = _wood_node(world)
	assert_not_null(resource_node)
	if resource_node != null:
		assert_null(controller.get_animator_for(resource_node.entity_id), "resource nodes are ignored")
		assert_eq(_animator_child_count(resource_node), 0)
		assert_false(controller.get_tracked_ids().has(resource_node.entity_id))

	controller.advance(0.1)
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "idle worker stays IDLE")
	assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "idle soldier stays IDLE")
	assert_eq(camp_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "finished campfire idles")
	assert_almost_eq(camp_anim.get_scale_factor(), 1.0, 0.0001)

	controller.refresh_from_world()
	assert_eq(controller.get_tracked_count(), expected, "refresh is idempotent")
	assert_eq(_animator_child_count(worker), 1, "no duplicate animators")
	controller.configure(world)
	assert_eq(controller.get_tracked_count(), expected, "reconfigure keeps one animator per entity")
	assert_eq(_animator_child_count(worker), 1)
	assert_eq(_animator_child_count(camp), 1)
	assert_not_null(controller.get_animator_for(worker.entity_id))
	assert_null(controller.get_animator_for(999999), "unknown ids return null")


func test_worker_gather_build_and_building_construction_animation() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var worker: SkirmishUnitEntity = workers[0]
	var wood_node: ResourceNodeEntity = _wood_node(world)
	var worker_anim: ProceduralAnimator = controller.get_animator_for(worker.entity_id)
	assert_not_null(worker_anim)
	assert_not_null(wood_node)
	if worker_anim == null or wood_node == null:
		return

	# Visual-only advance never writes host transforms, health or orders.
	var pos_before: Vector3 = worker.global_position
	var health_before: float = worker.get_health()
	controller.advance(0.4)
	assert_true(worker.global_position.is_equal_approx(pos_before), "controller never moves a unit")
	assert_almost_eq(worker.get_health(), health_before, 0.0001)
	assert_eq(worker.get_worker_task(), &"idle")
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.IDLE)

	# Gather: task gather/deliver drives GATHER while the worker cycles wood.
	# The campfire is not a drop-off; make sure the player owns one that takes wood.
	var wood_start_camp: BuildingEntity = _home_building(world, PLAYER)
	if _dropoff_building(world, &"wood") == null and wood_start_camp != null:
		var dropoff: BuildingEntity = world.call(
			"_spawn_building", PLAYER, &"building.resource_camp",
			wood_start_camp.global_position + Vector3(4.5, 0.0, 0.0), true
		) as BuildingEntity
		assert_not_null(dropoff, "wood drop-off available for the delivery leg")
		controller.advance(0.05)
	var starting_wood: int = int(world.get_player_resources(PLAYER)["wood"])
	assert_true(world.request_gather(PLAYER, [worker.entity_id], wood_node.entity_id))
	world.advance(0.1)
	var pos_at_tick: Vector3 = worker.global_position
	controller.advance(0.25)
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.GATHER, "gather task drives GATHER")
	assert_true(worker_anim.get_limb_rotation_offset(&"arm_r").x < -0.3, "gather raises chopping arm")
	assert_true(absf(worker_anim.get_limb_rotation_offset(&"tool").x) > 0.05, "gather moves the tool")
	assert_true(worker.global_position.is_equal_approx(pos_at_tick), "controller advance does not move the worker")
	assert_almost_eq(worker.get_health(), health_before, 0.0001)

	var saw_deliver: bool = false
	var guard: int = 0
	while int(world.get_player_resources(PLAYER)["wood"]) == starting_wood and guard < 600:
		world.advance(0.1)
		var tick_pos: Vector3 = worker.global_position
		controller.advance(0.1)
		guard += 1
		if worker.get_worker_task() == &"deliver":
			saw_deliver = true
		assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.GATHER, "gather and deliver both show work mode")
		assert_true(worker.global_position.is_equal_approx(tick_pos), "controller tick never moves the worker")
	assert_true(saw_deliver, "worker reached deliver task during the loop")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), starting_wood + 10, "gameplay gather loop still completes")

	assert_true(world.request_stop(PLAYER, [worker.entity_id]))
	controller.advance(0.1)
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "stopped worker idles")
	assert_eq(worker_anim.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO)

	# Build: request_build spawns a site, attaches its animator, workers hammer
	# and the site stays full scale through construction and completion (only
	# the staged ConstructionVisual shows progress; no growth/pop).
	var camp: BuildingEntity = _home_building(world, PLAYER)
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.barracks", camp.global_position)
	var site_pos: Vector3 = _find_open_position(world, &"building.barracks", camp.global_position)
	assert_true(is_finite(site_pos.x), "found open barracks position")
	if not is_finite(site_pos.x):
		return
	var build_result: Dictionary = world.request_build(
		PLAYER, _ids([workers[0].entity_id, workers[1].entity_id]), &"building.barracks", site_pos
	)
	assert_true(bool(build_result["ok"]), "request_build accepted: %s" % String(build_result.get("reason", "")))
	var site: BuildingEntity = build_result["building"] as BuildingEntity
	assert_not_null(site)
	if site == null:
		return
	var site_anim: ProceduralAnimator = controller.get_animator_for(site.entity_id)
	assert_not_null(site_anim, "new construction site is auto-attached via entity_spawned")
	if site_anim == null:
		return
	var site_visual: Node3D = site.get_visual_root()
	var site_pos_before: Vector3 = site.global_position
	var site_health_before: float = site.get_health()

	controller.advance(0.1)
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.BUILD, "build task drives BUILD")
	assert_eq(controller.get_animator_for(workers[1].entity_id).get_mode(), ProceduralAnimator.Mode.BUILD)
	assert_eq(site_anim.get_mode(), ProceduralAnimator.Mode.BUILD, "construction site build mode")
	assert_almost_eq(site_anim.get_scale_factor(), 1.0, 0.0001, "site animator stays neutral scale")
	assert_false(site_anim.is_spawn_pop_enabled(), "construction site disables completion pop")
	assert_eq(site_visual.scale, Vector3.ONE, "site VisualRoot is full scale ONE from 0%")
	assert_eq(site.get_visual_rest_scale(), Vector3.ONE, "site rest scale is ONE at 0%")
	# Workers may still be travelling to the site (BUILD mode, TRAVEL sub-state);
	# let the world walk them into build reach before checking the hammer cycle.
	guard = 0
	while worker_anim.get_worker_work_state() != WorkerWorkAnimator.State.BUILD and guard < 80:
		world.advance(0.1)
		controller.advance(0.1)
		guard += 1
	assert_eq(worker_anim.get_worker_work_state(), WorkerWorkAnimator.State.BUILD, "builder reaches the site in build state")
	# Sample one full hammer cycle (0.62 s): the arm winds up behind the head
	# (negative x) and swings through the strike (positive x follow-through).
	var hammer_min: float = INF
	var hammer_max: float = -INF
	for _sample: int in range(9):
		controller.advance(0.08)
		var arm_x: float = worker_anim.get_limb_rotation_offset(&"arm_r").x
		hammer_min = minf(hammer_min, arm_x)
		hammer_max = maxf(hammer_max, arm_x)
	assert_true(hammer_min < -0.9, "builder winds the hammer up behind the shoulder")
	assert_true(hammer_max > 0.2, "builder swings the hammer through the strike")
	assert_greater(hammer_max - hammer_min, 1.0, "builder hammering pose cycles between windup and strike")
	assert_eq(site_anim.get_root_position_offset(), Vector3.ZERO, "site construction bob is removed")
	assert_eq(site_anim.get_root_rotation_offset(), Vector3.ZERO, "site construction wobble is removed")

	var saw_progress: bool = false
	var saw_stage_mid: bool = false
	guard = 0
	while not site.is_constructed() and guard < 500:
		world.advance(0.1)
		controller.advance(0.1)
		guard += 1
		if site.is_constructed():
			break
		var progress: float = site.get_construction_progress()
		assert_almost_eq(site_anim.get_scale_factor(), 1.0, 0.0001, "animator scale stays neutral at progress %.2f" % progress)
		assert_eq(site_visual.scale, Vector3.ONE, "VisualRoot never grows/squashes during construction (progress %.2f)" % progress)
		assert_eq(site.get_visual_rest_scale(), Vector3.ONE, "rest scale stays ONE at progress %.2f" % progress)
		var cv: BuildingConstructionVisual = site.get_construction_visual()
		if cv != null:
			assert_eq(cv.scale, Vector3.ONE, "construction stage root stays full size at progress %.2f" % progress)
			if progress >= 0.33 and progress < 0.66:
				saw_stage_mid = true
				assert_eq(cv.get_stage_index(), BuildingConstructionVisual.STAGE_WALLS_SCAFFOLD, "mid-build stage is walls_scaffold")
			if progress >= 0.66:
				assert_eq(cv.get_stage_index(), BuildingConstructionVisual.STAGE_SHELL_SCAFFOLD, "late-build stage is shell_scaffold")
		if progress >= 0.25:
			saw_progress = true
			assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.BUILD, "workers keep hammering")
	assert_true(site.is_constructed(), "construction completed")
	assert_true(saw_progress, "observed construction progressing")
	assert_true(saw_stage_mid, "observed walls_scaffold stage mid-construction")
	assert_eq(site_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "completed building idles")
	assert_almost_eq(site_anim.get_scale_factor(), 1.0, 0.0001)
	assert_almost_eq(site_anim.get_pop_remaining(), 0.0, 0.0001, "completion triggers no spawn pop")
	assert_eq(site_visual.scale, Vector3.ONE, "completion keeps exact full scale (no pop overshoot)")
	assert_eq(site.global_position, site_pos_before, "controller never moves the building")
	assert_almost_eq(site.get_health(), site_health_before, 0.0001, "controller never changes health")
	for _step: int in range(6):
		controller.advance(0.1)
	assert_almost_eq(site_anim.get_pop_remaining(), 0.0, 0.0001, "no delayed pop")
	assert_eq(site_visual.scale, Vector3.ONE, "completed building stays at full scale ONE")
	var done_cv: BuildingConstructionVisual = site.get_construction_visual()
	if done_cv != null:
		assert_false(done_cv.visible, "construction visual hides on completion")
		assert_true(site.get_primary_model().visible, "finished model visible on completion")
	assert_eq(site_anim.get_mode(), ProceduralAnimator.Mode.IDLE)
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "builders idle after completion")
	assert_eq(worker_anim.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO)


func test_attack_pulses_hit_recoil_death_cleanup_and_building_no_recoil() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	var militia_anim: ProceduralAnimator = controller.get_animator_for(militia.entity_id)
	var enemy_anim: ProceduralAnimator = controller.get_animator_for(enemy_militia.entity_id)
	assert_not_null(militia_anim)
	assert_not_null(enemy_anim)
	if militia_anim == null or enemy_anim == null:
		return
	var attack_pulses: Array[int] = [0]
	var enemy_hits: Array[int] = [0]
	militia_anim.attack_triggered.connect(func() -> void: attack_pulses[0] += 1)
	enemy_anim.hit_triggered.connect(func() -> void: enemy_hits[0] += 1)

	# Isolated soldiers on flat ground in melee reach (same setup as combat tests).
	militia.global_position = Vector3(0.0, 0.0, 8.0)
	enemy_militia.global_position = Vector3(0.0, 0.0, 11.5)
	var enemy_id: int = enemy_militia.entity_id
	var enemy_health: float = enemy_militia.get_health()
	assert_true(world.request_attack(PLAYER, [militia.entity_id], enemy_id))
	assert_eq(militia.get_worker_task(), &"attack")
	controller.advance(0.1)
	assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.MOVE, "out-of-reach attack task walks first")
	assert_eq(enemy_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "idle defender stays IDLE")

	var reach: float = militia.get_attack_range() + 0.35
	var saw_approach: bool = false
	var prev_militia_pos: Vector3 = militia.global_position
	var hit_tick_seen: bool = false
	var guard: int = 0
	while enemy_militia.get_health() >= enemy_health and guard < 80:
		world.advance(0.1)
		var militia_pos: Vector3 = militia.global_position
		var enemy_pos: Vector3 = enemy_militia.global_position
		var health_after_world: float = enemy_militia.get_health()
		var moved_dist: float = militia_pos.distance_to(prev_militia_pos)
		prev_militia_pos = militia_pos
		var planar: float = Vector2(militia_pos.x - enemy_pos.x, militia_pos.z - enemy_pos.z).length()
		controller.advance(0.1)
		guard += 1
		assert_true(militia.global_position.is_equal_approx(militia_pos), "controller never moves attacker")
		assert_true(enemy_militia.global_position.is_equal_approx(enemy_pos), "controller never moves target")
		assert_almost_eq(enemy_militia.get_health(), health_after_world, 0.0001, "controller never changes health")
		if planar > reach + 0.01:
			saw_approach = true
			assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.MOVE, "approaching attacker walks instead of striking")
			if moved_dist > 0.001:
				assert_greater(militia_anim.get_gait_speed_ratio(), 0.1, "approaching attacker strides from real displacement")
		else:
			assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.ATTACK, "in-reach attacker plays the attack pose")
		if enemy_militia.get_health() < enemy_health:
			hit_tick_seen = true
			assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.ATTACK)
			assert_greater(float(attack_pulses[0]), 0.0, "cooldown jump pulses attack_triggered")
			assert_greater(float(enemy_hits[0]), 0.0, "target health drop pulses hit_triggered")
			assert_greater(enemy_anim.get_hit_oneshot_remaining(), 0.0, "target hit recoil is active after damage")
			assert_true(enemy_anim.get_root_rotation_offset().x < -0.05, "hit recoil leans the target back")
			assert_true(attack_pulses[0] <= 2, "exactly one attack pulse per swing")
			assert_eq(enemy_hits[0], 1, "exactly one hit pulse per damage drop")
	assert_true(saw_approach, "attacker walked toward the out-of-reach target")
	assert_true(hit_tick_seen, "militia landed its opening hit")
	if not hit_tick_seen:
		return
	assert_almost_eq(enemy_militia.get_health(), enemy_health - militia.get_attack_damage(), 0.01, "first hit damage matches gameplay")

	# Continue real combat until the defender dies.
	var tracked_before: int = controller.get_tracked_count()
	guard = 0
	while enemy_militia.is_alive() and guard < 200:
		world.advance(0.1)
		controller.advance(0.1)
		guard += 1
	assert_false(enemy_militia.is_alive(), "defender dies through real combat ticks")
	assert_eq(enemy_anim.get_mode(), ProceduralAnimator.Mode.DEAD, "death triggered immediately on removal")
	assert_null(controller.get_animator_for(enemy_id), "dead entity no longer tracked")
	assert_eq(controller.get_tracked_count(), tracked_before - 1, "tracked count drops on entity_removed")
	var pulses_at_death: int = attack_pulses[0]
	enemy_anim.advance(0.2)
	assert_true(enemy_anim.get_root_rotation_offset().x > 0.05, "death fall progresses")
	assert_true(enemy_anim.get_root_rotation_offset().x < ProceduralAnimator.FALL_ANGLE, "topple mid-fall")
	enemy_anim.advance(1.2)
	assert_almost_eq(enemy_anim.get_root_rotation_offset().x, ProceduralAnimator.FALL_ANGLE, 0.0001, "dead animator settles toppled")
	assert_false(enemy_anim.is_animating())
	controller.advance(0.1)
	assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "attacker idles when target dies")
	assert_eq(attack_pulses[0], pulses_at_death, "no attack pulses after combat ends")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(enemy_militia), "removed entity was freed by the world")
	controller.advance(0.1)
	assert_eq(controller.get_tracked_count(), tracked_before - 1, "controller stays consistent after freed entity")

	# Building damage: a living building whose health drops never plays hit
	# recoil. Its VisualRoot must stay exactly at rest across repeated hits
	# (health_changed listener + controller fallback both stay silent).
	var camp: BuildingEntity = _home_building(world, PLAYER)
	assert_not_null(camp, "player home building exists for no-recoil check")
	if camp == null:
		return
	var camp_anim: ProceduralAnimator = controller.get_animator_for(camp.entity_id)
	assert_not_null(camp_anim)
	if camp_anim != null:
		assert_false(camp_anim.is_hit_recoil_enabled(), "building animator has hit recoil disabled")
		var camp_hits: Array[int] = [0]
		camp_anim.hit_triggered.connect(func() -> void: camp_hits[0] += 1)
		var camp_root: Node3D = camp.get_visual_root()
		assert_not_null(camp_root, "building VisualRoot exists")
		if camp_root != null:
			var rest_pos: Vector3 = camp_root.position
			var rest_rot: Vector3 = camp_root.rotation
			var rest_scale: Vector3 = camp_root.scale
			var pulses_before: int = camp_anim.get_hit_pulse_count()
			var camp_health_before: float = camp.get_health()
			for _hit: int in range(4):
				camp.get_state().apply_damage(5.0)
				controller.advance(0.03)
				assert_false(ProceduralAnimationBinder.notify_hit(camp), "notify_hit rejects building recoil")
				assert_eq(camp_hits[0], 0, "building health drop never pulses hit_triggered")
				assert_almost_eq(camp_anim.get_hit_oneshot_remaining(), 0.0, 0.0001, "building hit timer stays zero")
				assert_eq(camp_anim.get_hit_pulse_count(), pulses_before, "building hit pulse count stays stable")
				assert_eq(camp_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "finished building stays IDLE")
				assert_true(camp_root.position.is_equal_approx(rest_pos), "building root position never shifts")
				assert_true(camp_root.rotation.is_equal_approx(rest_rot), "building root rotation never rocks")
				assert_true(camp_root.scale.is_equal_approx(rest_scale), "building root scale never pulses")
			assert_almost_eq(camp.get_health(), camp_health_before - 20.0, 0.01, "damage actually landed on the building")
			assert_true(camp.is_alive(), "building survived the recoil probe")
			assert_false(camp_anim.is_animating(), "damaged idle building reports no active animation")
		# Building death still topples/settles through the animator.
		camp.get_state().apply_damage(camp.get_max_health() + 50.0)
		assert_eq(camp_anim.get_mode(), ProceduralAnimator.Mode.DEAD, "building death still triggers death animation")
		camp_anim.advance(1.2)
		assert_almost_eq(camp_anim.get_root_rotation_offset().x, ProceduralAnimator.FALL_ANGLE, 0.0001, "dead building settles toppled")


func test_trained_unit_auto_attaches_move_mode_and_world_restart_is_safe() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var camp: BuildingEntity = _home_building(world, PLAYER)
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var militia_id: int = militia.entity_id
	var militia_anim: ProceduralAnimator = controller.get_animator_for(militia.entity_id)
	assert_not_null(militia_anim)
	if militia_anim == null:
		return
	var tracked_before: int = controller.get_tracked_count()
	var trained: Array[SkirmishUnitEntity] = []
	var trained_had_animator: Array[bool] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		trained.append(unit)
		trained_had_animator.append(controller.get_animator_for(unit.entity_id) != null))

	# Workers are trained at a town center; spawn one next to the camp if the
	# match setup only placed a campfire.
	var trainer: BuildingEntity = _worker_trainer(world, PLAYER)
	if trainer == null:
		trainer = world.call(
			"_spawn_building", PLAYER, &"building.town_center",
			camp.global_position + Vector3(6.0, 0.0, 0.0), true
		) as BuildingEntity
		assert_not_null(trainer, "worker trainer available")
		controller.advance(0.05)
		tracked_before = controller.get_tracked_count()
	var train_result: Dictionary = world.request_train(PLAYER, trainer.entity_id, &"unit.worker")
	assert_true(bool(train_result["ok"]), "training request accepted: %s" % String(train_result.get("reason", "")))
	var guard: int = 0
	while trained.is_empty() and guard < 120:
		world.advance(0.1)
		controller.advance(0.1)
		guard += 1
	assert_eq(trained.size(), 1, "trained unit spawned through world ticks")
	if trained.is_empty():
		return
	var new_unit: SkirmishUnitEntity = trained[0]
	assert_true(trained_had_animator[0], "unit_trained emitted after entity_spawned attached the animator")
	var new_anim: ProceduralAnimator = controller.get_animator_for(new_unit.entity_id)
	assert_not_null(new_anim, "trained unit is tracked automatically")
	if new_anim != null:
		assert_eq(new_anim.get_host(), new_unit)
		assert_false(new_anim.is_processing(), "controller drives trained unit animator")
		assert_eq(new_anim.get_mode(), ProceduralAnimator.Mode.IDLE)
		assert_eq(_animator_child_count(new_unit), 1)
	assert_eq(controller.get_tracked_count(), tracked_before + 1, "tracked count grows with spawn")

	# Move order: MOVE while travelling, IDLE on arrival, host motion untouched.
	var bounds: Rect2 = world.get_bounds()
	var destination: Vector3 = militia.global_position + Vector3(2.4, 0.0, 1.5)
	destination.x = clampf(destination.x, bounds.position.x + 1.0, bounds.end.x - 1.0)
	destination.z = clampf(destination.z, bounds.position.y + 1.0, bounds.end.y - 1.0)
	var start_pos: Vector3 = militia.global_position
	assert_true(world.request_move(PLAYER, [militia.entity_id], destination))
	assert_eq(militia.get_worker_task(), &"move")
	world.advance(0.1)
	var pos_after_world: Vector3 = militia.global_position
	controller.advance(0.1)
	assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.MOVE, "move task drives MOVE")
	assert_true(absf(militia_anim.get_limb_rotation_offset(&"leg_l").x) > 0.1, "leg stride plays while travelling")
	assert_true(militia.global_position.is_equal_approx(pos_after_world), "controller never writes unit position")
	guard = 0
	while militia.get_worker_task() == &"move" and guard < 200:
		world.advance(0.1)
		controller.advance(0.1)
		guard += 1
		if militia.get_worker_task() == &"move":
			assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.MOVE, "still walking")
	assert_eq(militia.get_worker_task(), &"idle", "unit arrived at destination")
	assert_eq(militia_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "arrived unit returns to IDLE")
	assert_eq(militia_anim.get_limb_rotation_offset(&"leg_l"), Vector3.ZERO, "walk offsets reset on arrival")
	assert_greater(Vector2(militia.global_position.x - start_pos.x, militia.global_position.z - start_pos.z).length(), 0.5, "gameplay movement still occurred")

	# World freed underneath the controller: no errors, tracking drops cleanly.
	world.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	controller.advance(0.1)
	assert_eq(controller.get_tracked_count(), 0, "freeing the world clears tracking")
	assert_null(controller.get_world())
	assert_null(controller.get_animator_for(militia_id), "freed world entities are forgotten by id")

	# Reuse the same controller on a fresh world (restart), then detach_all().
	var world2: SkirmishWorld = await _create_world()
	controller.configure(world2)
	assert_eq(controller.get_tracked_count(), _expected_tracked(world2), "controller rebinds to a fresh world")
	var worker2: SkirmishUnitEntity = _workers(world2)[0]
	var worker2_anim: ProceduralAnimator = controller.get_animator_for(worker2.entity_id)
	assert_not_null(worker2_anim)
	if worker2_anim != null:
		world2.advance(0.1)
		controller.advance(0.3)
		assert_greater(absf(worker2_anim.get_root_position_offset().y), 0.001, "fresh world animators tick")
	controller.detach_all()
	await get_scene_tree().process_frame
	assert_eq(controller.get_tracked_count(), 0, "detach_all clears tracking")
	assert_null(ProceduralAnimationBinder.get_animator(worker2), "detach_all removes animators")
	assert_eq(_animator_child_count(worker2), 0)
	assert_almost_eq((worker2.get_visual_root() as Node3D).rotation.x, 0.0, 0.0001, "VisualRoot base restored on detach")
	controller.configure(world2)
	assert_eq(controller.get_tracked_count(), _expected_tracked(world2), "reconfigure after detach_all works")
	controller.detach_all()
	assert_eq(controller.get_tracked_count(), 0)
	controller.queue_free()
	world2.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(controller), "controller freed cleanly")


func _resource_node_of_kind(world: SkirmishWorld, kind: StringName) -> ResourceNodeEntity:
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == kind and node.is_alive() and node.get_remaining() > 0:
			return node
	return null


func _worker_trainer(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building == null or building.definition == null:
			continue
		if building.is_alive() and building.is_constructed() and building.definition.trains.has(&"unit.worker"):
			return building
	return null


func _dropoff_building(world: SkirmishWorld, kind: StringName) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building == null or building.definition == null:
			continue
		if building.is_alive() and building.is_constructed() and building.definition.accepts_dropoff(kind):
			return building
	return null


## Worker work sub-states through the real world + controller: travel stride on
## the way to a tree, chop at the trunk with facing assist + harvest-strike
## phase sync, mining loop on stone, carry pose while delivering, and a clean
## return to idle/legacy when stopped. Presentation only: host yaw never moves.
func test_worker_work_substates_travel_chop_strike_facing_mine_carry_and_stop() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var worker_anim: ProceduralAnimator = controller.get_animator_for(worker.entity_id)
	var tree: ResourceNodeEntity = _resource_node_of_kind(world, &"tree")
	assert_not_null(worker_anim)
	assert_not_null(tree)
	if worker_anim == null or tree == null:
		return
	assert_eq(worker_anim.get_worker_work_state(), WorkerWorkAnimator.State.NONE, "idle worker starts without a work sub-state")
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.IDLE)

	# 1. Gather order on a standing tree: GATHER mode while walking (TRAVEL), then CHOP at the trunk.
	assert_true(world.request_gather(PLAYER, [worker.entity_id], tree.entity_id), "gather request accepted")
	world.advance(0.1)
	controller.advance(0.1)
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.GATHER, "gather drives GATHER mode")
	if worker.get_gather_phase() == SkirmishUnitEntity.PHASE_TO_NODE:
		assert_eq(worker_anim.get_worker_work_state(), WorkerWorkAnimator.State.TRAVEL, "walking to the tree uses the travel stride state")
		assert_false(worker_anim.has_work_facing_target(), "travel does not lock facing")
	var guard: int = 0
	while worker.get_gather_phase() != SkirmishUnitEntity.PHASE_HARVEST and guard < 900:
		world.advance(0.05)
		controller.advance(0.05)
		guard += 1
		if worker.get_gather_phase() != SkirmishUnitEntity.PHASE_HARVEST:
			assert_eq(worker_anim.get_worker_work_state(), WorkerWorkAnimator.State.TRAVEL, "still travelling while walking to the tree")
			assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.GATHER, "walking to gather stays in GATHER mode")
	assert_eq(worker.get_gather_phase(), SkirmishUnitEntity.PHASE_HARVEST, "worker reached the tree")
	assert_true(guard > 1, "worker had to walk to the tree")
	world.advance(0.05)
	controller.advance(0.05)
	assert_eq(worker_anim.get_worker_work_state(), WorkerWorkAnimator.State.CHOP, "stationary tree harvest drives the chop loop")

	# 2. Presentation-only facing assist aims the visual root at the trunk.
	var host_yaw_at_tree: float = worker.global_rotation.y
	for _i: int in range(16):
		controller.advance(0.05)
	var to_tree: Vector3 = tree.global_position - worker.global_position
	var wanted_yaw: float = atan2(to_tree.x, to_tree.z)
	var visual_yaw: float = worker.global_rotation.y + worker_anim.get_facing_yaw_offset()
	assert_true(worker_anim.has_work_facing_target(), "chopping sets a work facing target")
	assert_almost_eq(wrapf(visual_yaw - wanted_yaw, -PI, PI), 0.0, 0.15, "visual root turns to face the trunk")
	assert_almost_eq(worker.global_rotation.y, host_yaw_at_tree, 0.0001, "facing assist never writes the gameplay yaw")

	# 3. World harvest strikes snap the chop cycle to its impact phase.
	var strike_counter: Array[int] = [0]
	var on_strike: Callable = func(_node_id: int, _kind: StringName, _strike_kind: StringName, _hits_done: int, _hits_total: int, _ground_pos: Vector3) -> void:
		strike_counter[0] = int(strike_counter[0]) + 1
	world.harvest_strike.connect(on_strike)
	var synced: bool = false
	guard = 0
	while guard < 60 and not synced and worker.get_worker_task() == &"gather":
		var before: int = int(strike_counter[0])
		world.advance(0.05)
		var struck: bool = int(strike_counter[0]) > before
		controller.advance(0.05)
		guard += 1
		if struck and worker_anim.get_worker_work_state() == WorkerWorkAnimator.State.CHOP:
			synced = true
			var since_impact: float = fposmod(worker_anim.get_work_phase() - WorkerWorkAnimator.CHOP_IMPACT, 1.0)
			assert_true(since_impact <= 0.05 / WorkerWorkAnimator.CHOP_PERIOD + 0.002, "world harvest strike snaps the chop phase to impact (offset %.4f)" % since_impact)
	world.harvest_strike.disconnect(on_strike)
	assert_true(synced, "observed a strike-synced chop frame")

	# 4. Stop clears the sub-state, facing target and returns to legacy idle.
	assert_true(world.request_stop(PLAYER, [worker.entity_id]), "stop accepted")
	world.advance(0.05)
	controller.advance(0.05)
	assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.IDLE, "stopped worker idles")
	assert_eq(worker_anim.get_worker_work_state(), WorkerWorkAnimator.State.NONE, "stopped worker clears the work sub-state")
	assert_false(worker_anim.has_work_facing_target(), "stopped worker drops the facing target")
	worker.clear_carried()

	# 5. Stone node: travelling then the free-running mining loop.
	var stone: ResourceNodeEntity = _resource_node_of_kind(world, &"stone")
	assert_not_null(stone, "test map exposes a stone node")
	if stone == null:
		return
	assert_true(world.request_gather(PLAYER, [worker.entity_id], stone.entity_id), "stone gather request accepted")
	guard = 0
	while worker.get_gather_phase() != SkirmishUnitEntity.PHASE_HARVEST and guard < 1200:
		world.advance(0.05)
		controller.advance(0.05)
		guard += 1
	assert_eq(worker.get_gather_phase(), SkirmishUnitEntity.PHASE_HARVEST, "worker reached the stone node")
	world.advance(0.05)
	controller.advance(0.05)
	assert_eq(worker_anim.get_worker_work_state(), WorkerWorkAnimator.State.MINE, "stationary stone harvest drives the mining loop")
	assert_true(worker_anim.has_work_facing_target(), "mining also faces its node")
	var mine_phase_before: float = worker_anim.get_work_phase()
	for _i: int in range(4):
		world.advance(0.05)
		controller.advance(0.05)
	assert_true(absf(wrapf(worker_anim.get_work_phase() - mine_phase_before, -0.5, 0.5)) > 0.05, "mining work cycle advances while harvesting")
	assert_greater(absf(worker_anim.get_root_rotation_offset().x), 0.02, "mining pose leans the torso")

	# 6. Loaded delivery uses the carry stride pose, not chop, and keeps walking yaw.
	assert_true(world.request_stop(PLAYER, [worker.entity_id]), "stop before delivery setup")
	world.advance(0.05)
	controller.advance(0.05)
	var dropoff: BuildingEntity = _dropoff_building(world, &"gold")
	if dropoff == null:
		dropoff = world.call("_spawn_building", PLAYER, &"building.resource_camp", stone.global_position + Vector3(4.0, 0.0, 0.0), true) as BuildingEntity
	assert_not_null(dropoff, "world has or accepts a gold drop-off")
	if dropoff == null:
		return
	worker.set_carried(&"gold", 10)
	worker.order_deliver(stone.entity_id, dropoff.entity_id)
	world.advance(0.05)
	controller.advance(0.05)
	var saw_carry: bool = worker.get_worker_task() == &"deliver"
	if saw_carry:
		assert_eq(worker_anim.get_mode(), ProceduralAnimator.Mode.GATHER, "delivering stays in GATHER mode")
		assert_eq(worker_anim.get_worker_work_state(), WorkerWorkAnimator.State.CARRY, "loaded delivery drives the carry pose")
		assert_false(worker_anim.has_work_facing_target(), "carry keeps movement facing")
		var leg_before_carry: Vector3 = worker_anim.get_limb_rotation_offset(&"leg_l")
		for _i: int in range(4):
			world.advance(0.05)
			controller.advance(0.05)
		if worker.get_worker_task() == &"deliver":
			assert_eq(worker_anim.get_worker_work_state(), WorkerWorkAnimator.State.CARRY, "still carrying on the way to the drop-off")
			assert_true(worker_anim.get_limb_rotation_offset(&"leg_l") != leg_before_carry, "carry stride animates the legs")
			assert_true(worker_anim.get_limb_rotation_offset(&"arm_r").x < -0.5, "carry slings the tool arm instead of chopping")
	assert_true(saw_carry, "deliver task observed")
