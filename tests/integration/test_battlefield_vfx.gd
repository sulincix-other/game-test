extends "res://tests/framework/test_case.gd"
## Headless integration tests for BattlefieldVfxController.
## Real SkirmishWorld + TestValleyMap, AI disabled, deterministic stepping via
## world.advance() + controller.advance() (auto-process disabled in tests).

const PLAYER: int = 1
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const VFX_KINDS: Array[StringName] = [
	&"projectile", &"tower_shot", &"hit_spark", &"death_puff",
	&"gather_chip", &"heal_glow", &"campfire_ember",
]

var _world_serial: int = 0


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	_world_serial += 1
	world.name = "TestSkirmishWorld_%d" % _world_serial
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _make_vfx(world: SkirmishWorld, suffix: String = "") -> BattlefieldVfxController:
	var vfx := BattlefieldVfxController.new()
	vfx.name = "BattlefieldVfx%s" % suffix
	vfx.set_auto_process(false)
	add_root_node(vfx)
	vfx.configure(world)
	return vfx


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


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _nearest_resource_node(world: SkirmishWorld, from: Vector3, kind: StringName) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if not node.is_alive() or node.resource_kind != kind:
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


func _find_open_position(world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3) -> Vector3:
	for ring: int in range(1, 14):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 1.5 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if bool(world.can_place_building(player_id, building_id, candidate, false)["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _build_and_wait(world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3) -> BuildingEntity:
	PrerequisiteFixture.ensure_prerequisites(world, player_id, building_id, center)
	var site_pos: Vector3 = _find_open_position(world, player_id, building_id, center)
	if not is_finite(site_pos.x):
		return null
	var worker_ids: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		worker_ids.append(worker.entity_id)
	var result: Dictionary = world.request_build(player_id, worker_ids, building_id, site_pos)
	if not bool(result["ok"]):
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 1200:
		world.advance(0.1)
		guard += 1
	return building


func _train_and_wait(world: SkirmishWorld, building: BuildingEntity, unit_id: StringName) -> SkirmishUnitEntity:
	if building == null or not is_instance_valid(building):
		return null
	var trained: Array[SkirmishUnitEntity] = []
	var callback: Callable = func(unit: SkirmishUnitEntity) -> void:
		if unit != null and unit.definition != null and unit.definition.unit_id == unit_id:
			trained.append(unit)
	world.unit_trained.connect(callback)
	var result: Dictionary = world.request_train(PLAYER, building.entity_id, unit_id)
	var guard: int = 0
	while trained.is_empty() and guard < 1200:
		world.advance(0.1)
		guard += 1
	if world.unit_trained.is_connected(callback):
		world.unit_trained.disconnect(callback)
	if trained.is_empty():
		return null
	return trained[0]


func _tick(world: SkirmishWorld, vfx: BattlefieldVfxController, seconds: float, step: float = 0.05) -> void:
	var remaining: float = seconds
	while remaining > 0.0001:
		var slice: float = minf(step, remaining)
		world.advance(slice)
		vfx.advance(slice)
		assert_less_equal(float(vfx.get_effect_count()), float(vfx.get_max_active_effects()), "active effects never exceed cap")
		remaining -= slice


func _snapshot_entity(entity: Node3D) -> Dictionary:
	var snap: Dictionary = {
		"position": entity.global_position,
		"health": float(entity.call("get_health")) if entity.has_method("get_health") else -1.0,
		"task": StringName(entity.call("get_worker_task")) if entity.has_method("get_worker_task") else &"",
	}
	if entity.has_method("get_task_target_id"):
		snap["target"] = int(entity.call("get_task_target_id"))
	if entity.has_method("get_attack_cooldown"):
		snap["cooldown"] = float(entity.call("get_attack_cooldown"))
	return snap


func _assert_snapshot_unchanged(entity: Node3D, snap: Dictionary, label: String) -> void:
	assert_true(entity.global_position.is_equal_approx(snap["position"] as Vector3), label + ": position unchanged")
	if entity.has_method("get_health"):
		assert_almost_eq(float(entity.call("get_health")), float(snap["health"]), 0.0001, label + ": health unchanged")
	if entity.has_method("get_worker_task"):
		assert_eq(StringName(entity.call("get_worker_task")), snap["task"] as StringName, label + ": order unchanged")
	if entity.has_method("get_task_target_id"):
		assert_eq(int(entity.call("get_task_target_id")), int(snap["target"]), label + ": target unchanged")
	if entity.has_method("get_attack_cooldown"):
		assert_almost_eq(float(entity.call("get_attack_cooldown")), float(snap["cooldown"]), 0.0001, label + ": cooldown unchanged")


func _vfx_container(vfx: BattlefieldVfxController) -> Node3D:
	return vfx.get_node_or_null("VfxEffects") as Node3D


func _effect_roots(vfx: BattlefieldVfxController, kind: StringName) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var container: Node3D = _vfx_container(vfx)
	if container == null:
		return result
	for child: Node in container.get_children():
		if child is Node3D and StringName(str(child.get_meta(&"vfx_kind", &""))) == kind:
			result.append(child as Node3D)
	return result


func _first_part_position(effect_root: Node3D) -> Vector3:
	for child: Node in effect_root.get_children():
		if child is MeshInstance3D:
			return (child as MeshInstance3D).global_position
	return Vector3.INF


func _totals(vfx: BattlefieldVfxController) -> Dictionary:
	var result: Dictionary = {}
	for kind: StringName in VFX_KINDS:
		result[String(kind)] = vfx.get_total_spawned(kind)
	return result


func test_ranged_attack_spawns_traveling_projectile_impact_and_keeps_gameplay_state() -> void:
	var world: SkirmishWorld = await _create_world()
	var vfx: BattlefieldVfxController = _make_vfx(world)
	assert_eq(vfx.get_max_active_effects(), 96)
	assert_eq(vfx.get_effect_count(), 0)
	assert_eq(vfx.get_tracked_count(), _expected_tracked(world), "tracks units and buildings, not resource nodes")
	assert_true(world.get_selectables().size() > vfx.get_tracked_count())
	assert_false(vfx.is_auto_processing())
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var archery: BuildingEntity = _build_and_wait(world, PLAYER, &"building.archery_range", camp.global_position)
	assert_not_null(archery, "archery range built")
	if archery == null:
		return
	assert_true(archery.is_constructed())
	var archer: SkirmishUnitEntity = _train_and_wait(world, archery, &"unit.archer")
	assert_not_null(archer, "archer trained")
	if archer == null:
		return
	assert_eq(vfx.get_tracked_count(), _expected_tracked(world), "newly built/trained entities tracked via world signals")
	var enemy: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	archer.global_position = Vector3(0.0, 0.0, 8.0)
	enemy.global_position = Vector3(0.0, 0.0, 13.0)
	assert_true(world.request_attack(PLAYER, [archer.entity_id], enemy.entity_id))
	var enemy_hp_start: float = enemy.get_health()
	assert_eq(vfx.get_total_spawned(&"projectile"), 0, "no projectile before the first shot")
	var guard: int = 0
	while vfx.get_total_spawned(&"projectile") == 0 and guard < 60:
		world.advance(0.05)
		vfx.advance(0.05)
		guard += 1
		assert_less_equal(float(vfx.get_effect_count()), float(vfx.get_max_active_effects()), "bounded during shot")
	assert_greater(float(vfx.get_total_spawned(&"projectile")), 0.0, "ranged swing spawns projectile")
	if vfx.get_total_spawned(&"projectile") == 0:
		return
	assert_true(vfx.get_active_effect_kinds().has(&"hit_spark"), "hit spark active on first hit")
	var spark_at_shot: int = vfx.get_total_spawned(&"hit_spark")
	var flights: Array[Node3D] = _effect_roots(vfx, &"projectile")
	assert_false(flights.is_empty(), "projectile effect root active under VfxEffects")
	if flights.is_empty():
		return
	var target_point: Vector3 = enemy.global_position + Vector3(0.0, 0.8, 0.0)
	var first_pos: Vector3 = _first_part_position(flights[0])
	var first_dist: float = first_pos.distance_to(target_point)
	var archer_snap: Dictionary = _snapshot_entity(archer)
	var enemy_snap: Dictionary = _snapshot_entity(enemy)
	var resources_snap: Dictionary = world.get_player_resources(PLAYER).duplicate()
	vfx.advance(0.03)
	var moved: Array[Node3D] = _effect_roots(vfx, &"projectile")
	assert_false(moved.is_empty(), "projectile still flying after 0.03 s")
	if not moved.is_empty():
		var second_dist: float = _first_part_position(moved[0]).distance_to(target_point)
		assert_true(second_dist < first_dist, "projectile travels toward the target position")
	assert_true(first_dist > 0.5 and first_dist < 5.5, "projectile is in flight between attacker and target")
	_assert_snapshot_unchanged(archer, archer_snap, "vfx-only advance archer")
	_assert_snapshot_unchanged(enemy, enemy_snap, "vfx-only advance target")
	assert_eq(world.get_player_resources(PLAYER), resources_snap, "vfx-only advance leaves resources untouched")
	guard = 0
	while vfx.get_total_spawned(&"hit_spark") <= spark_at_shot and guard < 20:
		world.advance(0.05)
		vfx.advance(0.05)
		guard += 1
	assert_greater(float(vfx.get_total_spawned(&"hit_spark")), float(spark_at_shot), "projectile arrival bursts into impact spark")
	assert_true(enemy.get_health() < enemy_hp_start, "real combat damage still applied by the world")
	assert_eq(vfx.get_total_spawned(&"tower_shot"), 0, "no tower involved")
	vfx.advance(1.5)
	assert_eq(vfx.get_effect_count(), 0, "all effects expire after enough visual time")
	assert_eq(vfx.get_active_effect_kinds().size(), 0, "no active kinds after expiry")


func test_melee_hit_spark_death_puff_and_vfx_only_advance_is_inert() -> void:
	var world: SkirmishWorld = await _create_world()
	var vfx: BattlefieldVfxController = _make_vfx(world)
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var enemy: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	militia.global_position = Vector3(0.0, 0.0, 8.0)
	enemy.global_position = Vector3(0.0, 0.0, 11.5)
	assert_true(world.request_attack(PLAYER, [militia.entity_id], enemy.entity_id))
	var enemy_hp_start: float = enemy.get_health()
	var guard: int = 0
	while enemy.get_health() >= enemy_hp_start and guard < 100:
		world.advance(0.05)
		vfx.advance(0.05)
		guard += 1
		assert_less_equal(float(vfx.get_effect_count()), float(vfx.get_max_active_effects()), "bounded during melee")
	assert_true(enemy.get_health() < enemy_hp_start, "melee combat landed a hit")
	assert_greater(float(vfx.get_total_spawned(&"hit_spark")), 0.0, "health drop spawns hit_spark")
	assert_eq(vfx.get_total_spawned(&"projectile"), 0, "melee swings do not spawn projectiles")
	assert_true(vfx.get_active_effect_kinds().has(&"hit_spark"), "hit spark active after the hit")
	var tracked_before: int = vfx.get_tracked_count()
	guard = 0
	while enemy.is_alive() and guard < 300:
		world.advance(0.05)
		vfx.advance(0.05)
		guard += 1
		assert_less_equal(float(vfx.get_effect_count()), float(vfx.get_max_active_effects()), "bounded until death")
	assert_false(enemy.is_alive(), "defender dies through real combat ticks")
	assert_greater(float(vfx.get_total_spawned(&"death_puff")), 0.0, "death spawns a dust puff")
	assert_eq(vfx.get_tracked_count(), tracked_before - 1, "removed entity is untracked")
	var mil_snap: Dictionary = _snapshot_entity(militia)
	var res_snap: Dictionary = world.get_player_resources(PLAYER).duplicate()
	vfx.advance(0.5)
	_assert_snapshot_unchanged(militia, mil_snap, "vfx-only advance after combat")
	assert_eq(world.get_player_resources(PLAYER), res_snap, "vfx-only advance never edits resources")
	vfx.advance(1.5)
	assert_eq(vfx.get_effect_count(), 0, "all effects expire without world ticks")
	assert_eq(vfx.get_active_effect_kinds().size(), 0)


func test_gather_chips_campfire_embers_and_healing_shrine_glow() -> void:
	var world: SkirmishWorld = await _create_world()
	var vfx: BattlefieldVfxController = _make_vfx(world)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var node: ResourceNodeEntity = _nearest_resource_node(world, worker.global_position, &"wood")
	assert_not_null(node, "wood node available")
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(camp)
	if node == null or camp == null:
		return
	# Forward Campfires remain the ember VFX source; spawn one near the starter.
	var campfire_pos: Vector3 = _find_open_position(world, PLAYER, &"building.campfire", camp.global_position)
	var campfire: BuildingEntity = world._spawn_building(PLAYER, &"building.campfire", campfire_pos, true)
	assert_not_null(campfire, "forward Campfire exists for ember emission")
	assert_true(world.request_gather(PLAYER, [worker.entity_id], node.entity_id))
	assert_eq(worker.get_worker_task(), &"gather")
	_tick(world, vfx, 1.4, 0.05)
	assert_greater(float(vfx.get_total_spawned(&"gather_chip")), 0.0, "worker gather emits resource chips")
	assert_greater(float(vfx.get_total_spawned(&"campfire_ember")), 0.0, "campfires emit warm embers")
	assert_true(vfx.get_active_effect_kinds().has(&"campfire_ember"), "ember effect active during cycle")
	if worker.get_worker_task() == &"gather":
		assert_true(vfx.get_active_effect_kinds().has(&"gather_chip"), "chips active shortly after emit")
	world.request_stop(PLAYER, [worker.entity_id])
	var shrine: BuildingEntity = _build_and_wait(world, PLAYER, &"building.healing_shrine", camp.global_position)
	assert_not_null(shrine, "healing shrine built")
	if shrine == null:
		return
	assert_true(shrine.is_constructed())
	vfx.clear_effects()
	assert_eq(vfx.get_effect_count(), 0)
	var heal_before: int = vfx.get_total_spawned(&"heal_glow")
	_tick(world, vfx, 1.3, 0.05)
	assert_greater(float(vfx.get_total_spawned(&"heal_glow") - heal_before), 0.0, "healing shrine emits green motes")
	assert_true(vfx.get_active_effect_kinds().has(&"heal_glow"), "heal glow active during cycle")
	vfx.advance(1.5)
	assert_eq(vfx.get_effect_count(), 0, "heal motes expire without world ticks")


func test_tower_shot_inferred_from_health_drop_within_hostile_tower_range() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var tower: BuildingEntity = _build_and_wait(world, PLAYER, &"building.watchtower", camp.global_position)
	assert_not_null(tower, "watchtower built")
	if tower == null:
		return
	assert_true(tower.is_constructed())
	var vfx: BattlefieldVfxController = _make_vfx(world)
	assert_eq(vfx.get_tracked_count(), _expected_tracked(world))
	var enemy: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	enemy.global_position = tower.global_position + Vector3(4.5, 0.0, 0.0)
	var hp_before: float = enemy.get_health()
	world.advance(0.05)
	assert_true(enemy.get_health() < hp_before, "watchtower damaged the enemy unit inside range")
	vfx.advance(0.05)
	assert_greater(float(vfx.get_total_spawned(&"tower_shot")), 0.0, "tower damage inferred as tower_shot")
	var shots: Array[Node3D] = _effect_roots(vfx, &"tower_shot")
	assert_false(shots.is_empty(), "tower bolt effect root active")
	if not shots.is_empty():
		var part_pos: Vector3 = _first_part_position(shots[0])
		assert_greater(part_pos.y, tower.global_position.y + 1.0, "bolt flies from tower-top height")
	assert_greater(float(vfx.get_total_spawned(&"hit_spark")), 0.0, "victim health drop also spawns hit spark")
	vfx.advance(1.5)
	vfx.advance(0.5)
	assert_eq(vfx.get_effect_count(), 0, "tower flight and arrival spark expire")
	assert_eq(vfx.get_active_effect_kinds().size(), 0)


func test_effect_cap_eviction_clear_detach_and_world_freed() -> void:
	var world: SkirmishWorld = await _create_world()
	var stress_spawned: bool = false
	if world.has_method("_spawn_building"):
		stress_spawned = true
		for index: int in range(100):
			var x: float = -20.0 + float(index % 10) * 4.0
			var z: float = 14.0 + float(index / 10) * 2.2
			var created: Variant = world.call("_spawn_building", PLAYER, &"building.campfire", Vector3(x, 0.0, z), true)
			if not (created is Node3D):
				stress_spawned = false
				break
	var campfire_total: int = 0
	for owner_id: int in [PLAYER, ENEMY]:
		for building: BuildingEntity in world.get_buildings(owner_id):
			if building.definition != null and building.definition.building_id == &"building.campfire":
				campfire_total += 1
	var vfx: BattlefieldVfxController = _make_vfx(world)
	assert_eq(vfx.get_tracked_count(), _expected_tracked(world), "tracks all units/buildings")
	_tick(world, vfx, 1.25, 0.05)
	assert_less_equal(float(vfx.get_effect_count()), float(vfx.get_max_active_effects()), "hard cap enforced")
	var embers_before: int = vfx.get_total_spawned(&"campfire_ember")
	assert_greater(float(embers_before), 0.0, "campfire embers spawned")
	if stress_spawned:
		assert_greater(float(campfire_total), 96.0, "stress setup created > cap emitters")
		assert_eq(embers_before, campfire_total, "each campfire emitted once at the 1.2 s cycle")
		assert_eq(vfx.get_effect_count(), vfx.get_max_active_effects(), "cap evicts oldest effects down to 96")
		var container: Node3D = _vfx_container(vfx)
		assert_not_null(container)
		if container != null:
			assert_eq(container.get_child_count(), vfx.get_effect_count(), "evicted effect roots removed immediately")
	vfx.clear_effects()
	assert_eq(vfx.get_effect_count(), 0, "clear_effects empties active effects")
	assert_eq(vfx.get_active_effect_kinds().size(), 0)
	assert_eq(vfx.get_total_spawned(&"campfire_ember"), embers_before, "clear_effects keeps lifetime counters")
	var empty_container: Node3D = _vfx_container(vfx)
	if empty_container != null:
		assert_eq(empty_container.get_child_count(), 0, "container emptied by clear_effects")

	vfx.detach()
	assert_eq(vfx.get_tracked_count(), 0, "detach clears tracking")
	assert_eq(vfx.get_effect_count(), 0)
	assert_eq(vfx.get_total_spawned(&"campfire_ember"), 0, "detach resets counters")
	assert_null(vfx.get_world())
	_tick(world, vfx, 1.25, 0.05)
	assert_eq(vfx.get_tracked_count(), 0, "detached controller ignores world signals/selectables")
	assert_eq(vfx.get_total_spawned(&"campfire_ember"), 0, "detached controller spawns nothing")
	vfx.configure(world)
	assert_eq(vfx.get_tracked_count(), _expected_tracked(world), "reconfigure rebinds existing selectables")
	_tick(world, vfx, 1.25, 0.05)
	assert_greater(float(vfx.get_total_spawned(&"campfire_ember")), 0.0, "reconfigured controller resumes emission")
	assert_less_equal(float(vfx.get_effect_count()), float(vfx.get_max_active_effects()))

	world.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_null(vfx.get_world(), "freed world is released")
	vfx.advance(0.1)
	assert_eq(vfx.get_tracked_count(), 0, "tracking drops safely when the world is freed")
	assert_less_equal(float(vfx.get_effect_count()), float(vfx.get_max_active_effects()))
	vfx.advance(1.5)
	assert_eq(vfx.get_effect_count(), 0, "orphaned effects finish and expire after world free")
	vfx.detach()
	vfx.advance(0.1)
	assert_eq(vfx.get_effect_count(), 0)
	assert_eq(vfx.get_tracked_count(), 0)


func _run_deterministic_sequence(suffix: String) -> Dictionary:
	var world: SkirmishWorld = await _create_world()
	var vfx: BattlefieldVfxController = _make_vfx(world, suffix)
	# Starters are Town Centers; spawn one forward Campfire for ember emission.
	var starter: BuildingEntity = _town_center(world, PLAYER)
	if starter != null:
		var ember_pos: Vector3 = _find_open_position(world, PLAYER, &"building.campfire", starter.global_position)
		world._spawn_building(PLAYER, &"building.campfire", ember_pos, true)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var node: ResourceNodeEntity = _nearest_resource_node(world, worker.global_position, &"wood")
	if node != null:
		world.request_gather(PLAYER, [worker.entity_id], node.entity_id)
	var max_seen: int = 0
	var remaining: float = 2.6
	while remaining > 0.0001:
		world.advance(0.05)
		vfx.advance(0.05)
		max_seen = maxi(max_seen, vfx.get_effect_count())
		remaining -= 0.05
	world.request_stop(PLAYER, [worker.entity_id])
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var enemy: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	militia.global_position = Vector3(0.0, 0.0, 8.0)
	enemy.global_position = Vector3(0.0, 0.0, 11.5)
	world.request_attack(PLAYER, [militia.entity_id], enemy.entity_id)
	var hp_start: float = enemy.get_health()
	var guard: int = 0
	while enemy.get_health() >= hp_start and guard < 100:
		world.advance(0.05)
		vfx.advance(0.05)
		max_seen = maxi(max_seen, vfx.get_effect_count())
		guard += 1
	var totals: Dictionary = _totals(vfx)
	totals["max_active"] = max_seen
	totals["tracked"] = vfx.get_tracked_count()
	world.queue_free()
	vfx.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return totals


func test_deterministic_across_two_identical_runs() -> void:
	var run_a: Dictionary = await _run_deterministic_sequence("_A")
	var run_b: Dictionary = await _run_deterministic_sequence("_B")
	assert_eq(run_a, run_b, "identical scripted sequences produce identical spawn counters")
	assert_greater(float(int(run_a.get("gather_chip", 0))), 0.0, "sequence produced gather chips")
	assert_greater(float(int(run_a.get("campfire_ember", 0))), 0.0, "sequence produced campfire embers")
	assert_greater(float(int(run_a.get("hit_spark", 0))), 0.0, "sequence produced hit sparks")
	assert_true(int(run_a.get("max_active", 0)) <= 96, "peak active never exceeded cap")
