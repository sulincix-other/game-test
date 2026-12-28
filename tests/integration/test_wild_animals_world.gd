extends "res://tests/framework/test_case.gd"
## Headless integration tests for AoE2-style wild animal behavior in
## SkirmishWorld: deer graze/wander, proximity + herd flee with a new settled
## home, damage flee, blocker/water/bounds avoidance; boar calm wander + melee
## defense, enrage/chase/attack around a blocking wall, leash/return, death to
## carcass; plus deterministic pure behavior state machines.

const PLAYER: int = 1
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestWildAnimalsWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _spot_clear(
	world: SkirmishWorld, point: Vector2, clearance: float, unit_clearance: float
) -> bool:
	for ring: float in [0.0, clearance * 0.5, clearance]:
		var samples: int = 1 if ring <= 0.0 else 12
		for step: int in range(samples):
			var angle: float = 0.0 if samples == 1 else TAU * float(step) / float(samples)
			var x: float = point.x + cos(angle) * ring
			var z: float = point.y + sin(angle) * ring
			if not world._is_wild_animal_position_walkable(x, z):
				return false
	var pos3 := Vector3(point.x, 0.0, point.y)
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_alive() and _planar(unit.global_position, pos3) < unit_clearance:
			return false
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.is_alive() and _planar(building.global_position, pos3) < clearance + 2.5:
			return false
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_alive() and _planar(node.global_position, pos3) < clearance + 1.5:
			return false
	return true


## Scans the map grid deterministically for an open land spot with the
## requested clearance from blockers, units, buildings and resource nodes.
func _find_open_spot(
	world: SkirmishWorld, clearance: float, unit_clearance: float, start_index: int = 0
) -> Vector2:
	var bounds: Rect2 = world.get_bounds().grow(-(clearance + 0.6))
	var step: float = 1.5
	var y: float = bounds.position.y
	var found_index: int = 0
	while y <= bounds.end.y:
		var x: float = bounds.position.x
		while x <= bounds.end.x:
			var point := Vector2(x, y)
			if _spot_clear(world, point, clearance, unit_clearance):
				if found_index >= start_index:
					return point
				found_index += 1
			x += step
		y += step
	return Vector2(INF, INF)


func _spawn_worker(world: SkirmishWorld, position: Vector3) -> SkirmishUnitEntity:
	var worker: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", position) as SkirmishUnitEntity
	assert_not_null(worker, "worker spawned")
	return worker


func _spawn_animal(world: SkirmishWorld, kind: StringName, point: Vector2) -> ResourceNodeEntity:
	var amount: int = 150 if kind == &"deer" else (200 if kind == &"boar" else 110)
	var node: ResourceNodeEntity = world._spawn_resource_node(kind, amount, point)
	assert_not_null(node, "%s spawned" % String(kind))
	return node


func _assert_finite_position(world: SkirmishWorld, node: ResourceNodeEntity, label: String) -> void:
	var pos: Vector3 = node.global_position
	assert_true(is_finite(pos.x) and is_finite(pos.z), "%s position finite" % label)
	assert_true(
		world.get_bounds().grow(-0.2).has_point(Vector2(pos.x, pos.z)),
		"%s stays inside bounds (%.2f,%.2f)" % [label, pos.x, pos.z]
	)
	assert_false(
		world.is_water_position(pos.x, pos.z, 0.05),
		"%s stays dry (%.2f,%.2f)" % [label, pos.x, pos.z]
	)
	assert_false(
		world.is_position_blocked_for_unit(pos.x, pos.z, 0.2, &"land"),
		"%s never enters blocker (%.2f,%.2f)" % [label, pos.x, pos.z]
	)


func test_deer_wanders_slowly_while_calm() -> void:
	var world: SkirmishWorld = await _create_world()
	var spot: Vector2 = _find_open_spot(world, 2.0, 12.0)
	assert_true(is_finite(spot.x), "open deer spot found")
	if not is_finite(spot.x):
		return
	var deer: ResourceNodeEntity = _spawn_animal(world, &"deer", spot)
	var start: Vector3 = deer.global_position
	var max_speed: float = 0.0
	var saw_walk: bool = false
	var saw_graze: bool = false
	for _step: int in range(70):
		world.advance(0.1)
		var mode: StringName = deer.get_behavior_mode()
		if mode == &"walk":
			saw_walk = true
		elif mode == &"graze":
			saw_graze = true
		assert_false(mode == &"flee" or mode == &"alert", "calm deer never alerts without units")
		max_speed = maxf(max_speed, deer.get_behavior_speed())
		_assert_finite_position(world, deer, "calm deer")
	assert_true(saw_graze, "calm deer grazes")
	assert_true(saw_walk, "calm deer takes wander steps")
	assert_greater(_planar(deer.global_position, start), 0.25, "calm deer visibly wanders")
	assert_greater(max_speed, 0.4, "calm deer walk speed measurable")
	assert_less_equal(max_speed, DeerBehavior.WALK_SPEED + 0.001, "calm deer stays at slow walk speed")


func test_deer_herd_startles_flees_and_settles_new_home() -> void:
	var world: SkirmishWorld = await _create_world()
	var spot: Vector2 = _find_open_spot(world, 2.6, 14.0)
	assert_true(is_finite(spot.x), "open herd spot found")
	if not is_finite(spot.x):
		return
	var deer_a: ResourceNodeEntity = _spawn_animal(world, &"deer", spot)
	var deer_b: ResourceNodeEntity = _spawn_animal(world, &"deer", spot + Vector2(2.2, 0.0))
	var deer_c: ResourceNodeEntity = _spawn_animal(world, &"deer", spot + Vector2(-1.6, 1.6))
	var old_home: Vector3 = deer_a.get_home_position()
	var scout_pos := Vector3(spot.x - 2.4, 0.0, spot.y)
	var scout: SkirmishUnitEntity = _spawn_worker(world, scout_pos)
	scout.global_position = world._ground_position(scout_pos)
	var before_a: float = _planar(scout.global_position, deer_a.global_position)
	var before_b: float = _planar(scout.global_position, deer_b.global_position)
	var before_c: float = _planar(scout.global_position, deer_c.global_position)
	var saw_alert: bool = false
	var saw_flee: bool = false
	var max_flee_speed: float = 0.0
	var saw_herd_flee: bool = false
	for _step: int in range(55):
		world.advance(0.1)
		var mode_a: StringName = deer_a.get_behavior_mode()
		if mode_a == &"alert":
			saw_alert = true
		if mode_a == &"flee":
			saw_flee = true
			max_flee_speed = maxf(max_flee_speed, deer_a.get_behavior_speed())
		for other: ResourceNodeEntity in [deer_b, deer_c]:
			var other_mode: StringName = other.get_behavior_mode()
			if other_mode == &"flee" or other_mode == &"alert":
				saw_herd_flee = true
			_assert_finite_position(world, other, "herd deer")
		_assert_finite_position(world, deer_a, "lead deer")
	assert_true(saw_alert, "approaching unit alerts deer")
	assert_true(saw_flee, "deer bolts after alert")
	assert_true(max_flee_speed >= DeerBehavior.FLEE_SPEED * 0.9, "deer flees at bolt speed")
	assert_true(saw_herd_flee, "herd neighbours startle from the same threat")
	var after_a: float = _planar(scout.global_position, deer_a.global_position)
	var after_b: float = _planar(scout.global_position, deer_b.global_position)
	var after_c: float = _planar(scout.global_position, deer_c.global_position)
	assert_greater(after_a, before_a + 0.5, "lead deer flees away from proximity threat")
	assert_greater(after_b + after_c, before_b + before_c + 0.5, "herd neighbours flee too")
	var settled_mode: StringName = deer_a.get_behavior_mode()
	assert_true(settled_mode == &"graze" or settled_mode == &"walk", "deer settles after flee burst")
	var new_home: Vector3 = deer_a.get_home_position()
	assert_greater(_planar(new_home, old_home), 0.8, "flee settles a new home instead of snapping back")
	assert_less_equal(_planar(new_home, deer_a.get_home_position()), 0.01, "new home is stable")
	assert_less_equal(_planar(new_home, old_home), DeerBehavior.LEASH_RADIUS + 0.5, "single bolt stays within the flee leash")
	# With the threat still far, the deer stays around its new home and does not
	# snap back to the old one or get re-panicked by still-fleeing neighbours.
	var settled_pos: Vector3 = deer_a.global_position
	var re_alerts: int = 0
	for _step: int in range(40):
		world.advance(0.1)
		if deer_a.get_behavior_mode() == &"alert" or deer_a.get_behavior_mode() == &"flee":
			re_alerts += 1
		_assert_finite_position(world, deer_a, "settled deer")
	assert_eq(re_alerts, 0, "settled deer is not re-panicked by the herd")
	assert_less_equal(_planar(deer_a.global_position, new_home), DeerBehavior.WANDER_RADIUS + 0.6, "deer grazes near settled home")
	assert_less_equal(_planar(deer_a.global_position, old_home), DeerBehavior.LEASH_RADIUS + DeerBehavior.WANDER_RADIUS + 1.0, "deer never snaps to old home")
	assert_true(settled_pos.distance_to(deer_a.global_position) < 5.0, "settled deer moves slowly near home")


func test_deer_damage_flees_from_attacker_and_carcass_is_inert() -> void:
	var world: SkirmishWorld = await _create_world()
	var spot: Vector2 = _find_open_spot(world, 2.4, 14.0)
	if not is_finite(spot.x):
		assert_true(false, "open spot found")
		return
	var deer: ResourceNodeEntity = _spawn_animal(world, &"deer", spot)
	var attacker: SkirmishUnitEntity = _spawn_worker(world, Vector3(spot.x - 2.0, 0.0, spot.y))
	attacker.global_position = world._ground_position(attacker.global_position)
	var before: float = _planar(attacker.global_position, deer.global_position)
	var max_before: float = deer.get_max_health()
	# World combat pipeline reports the attacker and deals damage.
	world._apply_damage_to_entity(deer, 10.0, attacker)
	assert_almost_eq(deer.get_health(), max_before - 10.0, 0.01, "combat damage hits moving deer")
	assert_eq(deer.get_behavior_target_id(), attacker.entity_id, "deer records attacker id as threat source")
	assert_true(deer.get_behavior_threat_position().distance_to(attacker.global_position) < 0.01, "deer records threat position")
	var saw_alert_or_flee: bool = false
	for _step: int in range(20):
		world.advance(0.1)
		var mode: StringName = deer.get_behavior_mode()
		if mode == &"alert" or mode == &"flee":
			saw_alert_or_flee = true
		_assert_finite_position(world, deer, "hit deer")
	assert_greater(_planar(attacker.global_position, deer.global_position), before + 0.8, "hit deer bolts from attacker")
	assert_true(saw_alert_or_flee, "hit deer is alert/flee")
	var final_pos: Vector3 = deer.global_position
	assert_true(deer.apply_damage(1000.0), "lethal damage kills deer")
	assert_eq(deer.get_stage(), ResourceNodeEntity.STAGE_CARCASS, "dead deer becomes carcass")
	assert_eq(deer.get_behavior_mode(), &"carcass", "deer carcass mode")
	world.advance(1.0)
	assert_almost_eq(deer.global_position.distance_to(final_pos), 0.0, 0.01, "deer carcass stays at death spot")


func test_deer_never_enters_water_or_blockers_when_fleeing_at_map_edges() -> void:
	var world: SkirmishWorld = await _create_world()
	var definition: MapDefinition = world.get_map_definition()
	assert_not_null(definition, "map definition")
	if definition == null:
		return
	var shore: Vector2 = Vector2.INF
	var threat_pos: Vector3 = Vector3.ZERO
	for step: int in range(64):
		var angle: float = TAU * float(step) / 64.0
		var dir := Vector2(cos(angle), sin(angle))
		var edge: float = TerrainShape.water_edge_radius(definition, angle)
		for offset: float in [0.9, 1.4, 2.0]:
			var cand: Vector2 = definition.water_center + dir * (edge + offset)
			if not world.get_bounds().grow(-1.0).has_point(cand):
				continue
			if world.is_water_position(cand.x, cand.y, 0.05):
				continue
			if not world._is_wild_animal_position_walkable(cand.x, cand.y):
				continue
			shore = cand
			# Threat inland so "away from threat" points at the lake.
			threat_pos = Vector3(cand.x + dir.x * 2.5, 0.0, cand.y + dir.y * 2.5)
			break
		if is_finite(shore.x):
			break
	assert_true(is_finite(shore.x), "lake shoreline spot found")
	if not is_finite(shore.x):
		return
	var deer: ResourceNodeEntity = _spawn_animal(world, &"deer", shore)
	deer.note_threat(threat_pos, 9001)
	var water_hits: int = 0
	var blocker_hits: int = 0
	for _step: int in range(45):
		world.advance(0.1)
		var pos: Vector3 = deer.global_position
		if world.is_water_position(pos.x, pos.z, 0.05):
			water_hits += 1
		if world.is_position_blocked_for_unit(pos.x, pos.z, 0.2, &"land"):
			blocker_hits += 1
		if not world.get_bounds().grow(-0.2).has_point(Vector2(pos.x, pos.z)):
			blocker_hits += 1
	assert_eq(water_hits, 0, "fleeing deer never enters water")
	assert_eq(blocker_hits, 0, "fleeing deer stays out of blockers and outside bounds")
	# Cornered at the water edge the deer stops instead of jittering into it.
	var pos_before: Vector3 = deer.global_position
	world.advance(0.5)
	var drift: float = _planar(pos_before, deer.global_position)
	assert_less_equal(drift, DeerBehavior.FLEE_SPEED * 0.5 + 0.05, "cornered deer does not jitter through water")


func test_boar_wanders_calmly_and_defends_melee_range_only() -> void:
	var world: SkirmishWorld = await _create_world()
	var spot: Vector2 = _find_open_spot(world, 2.4, 12.0)
	assert_true(is_finite(spot.x), "open boar spot found")
	if not is_finite(spot.x):
		return
	var boar: ResourceNodeEntity = _spawn_animal(world, &"boar", spot)
	var start: Vector3 = boar.global_position
	var max_walk_speed: float = 0.0
	var saw_walk: bool = false
	for _step: int in range(70):
		world.advance(0.1)
		if boar.get_behavior_mode() == &"walk":
			saw_walk = true
		max_walk_speed = maxf(max_walk_speed, boar.get_behavior_speed())
		_assert_finite_position(world, boar, "calm boar")
	assert_true(saw_walk, "calm boar snuffles around")
	assert_greater(_planar(boar.global_position, start), 0.15, "calm boar visibly wanders")
	assert_less_equal(max_walk_speed, BoarBehavior.WALK_SPEED + 0.001, "calm boar moves slowly")
	assert_false(boar.is_boar_enraged(), "calm boar is not enraged")
	# A unit within melee range is gored once per interval without chasing.
	var boar_pos: Vector3 = boar.global_position
	var worker: SkirmishUnitEntity = _spawn_worker(world, boar_pos + Vector3(1.0, 0.0, 0.0))
	worker.global_position = world._ground_position(worker.global_position)
	var health_before: float = worker.get_health()
	world.advance(1.5)
	assert_almost_eq(worker.get_health(), health_before - BoarBehavior.ATTACK_DAMAGE, 0.01, "calm boar gores a unit in melee range once per interval")
	assert_false(boar.is_boar_enraged(), "melee defense does not enrage a calm boar")
	assert_greater(boar.get_attack_pulse_count(), 0, "melee attack increments the attack pulse")
	var health_after: float = worker.get_health()
	worker.global_position = boar_pos + Vector3(5.0, 0.0, 0.0)
	worker.global_position = world._ground_position(worker.global_position)
	world.advance(3.0)
	assert_almost_eq(worker.get_health(), health_after, 0.01, "calm boar never hits from 5 m away")


func test_boar_enrages_chases_around_wall_and_gored_attacker() -> void:
	var world: SkirmishWorld = await _create_world()
	var center: Vector2 = _find_open_spot(world, 4.0, 14.0)
	assert_true(is_finite(center.x), "open boar chase clearing found")
	if not is_finite(center.x):
		return
	var boar: ResourceNodeEntity = _spawn_animal(world, &"boar", center + Vector2(-3.2, 0.0))
	var worker: SkirmishUnitEntity = _spawn_worker(world, Vector3(center.x + 3.2, 0.0, center.y))
	worker.global_position = world._ground_position(worker.global_position)
	# Blocking wall directly across the straight line between boar and worker.
	var wall: BuildingEntity = world._spawn_building(
		PLAYER, &"building.wooden_wall", Vector3(center.x, 0.0, center.y), true, PI * 0.5
	)
	assert_not_null(wall, "blocking wall spawned")
	if wall == null:
		return
	var start_distance: float = _planar(boar.global_position, worker.global_position)
	assert_greater(start_distance, 5.5, "boar starts well outside melee range")
	boar.note_threat(worker.global_position, worker.entity_id)
	boar.apply_damage(10.0)
	assert_true(boar.is_boar_enraged(), "attacked boar enrages")
	assert_eq(boar.get_behavior_target_id(), worker.entity_id, "boar targets its attacker")
	var health_before: float = worker.get_health()
	var saw_charge: bool = false
	var max_charge_speed: float = 0.0
	var blocker_violations: int = 0
	var min_distance: float = start_distance
	for _step: int in range(90):
		world.advance(0.1)
		if boar.get_behavior_mode() == &"charge":
			saw_charge = true
			max_charge_speed = maxf(max_charge_speed, boar.get_behavior_speed())
		var pos: Vector3 = boar.global_position
		if world.is_position_blocked_for_unit(pos.x, pos.z, 0.2, &"land"):
			blocker_violations += 1
		var distance: float = _planar(pos, worker.global_position)
		min_distance = minf(min_distance, distance)
		if worker.get_health() < health_before:
			break
	assert_true(saw_charge, "enraged boar charges")
	assert_greater(max_charge_speed, BoarBehavior.WALK_SPEED + 1.5, "charge speed far exceeds calm walk")
	assert_eq(blocker_violations, 0, "charging boar never enters blockers or the wall")
	assert_less_equal(min_distance, BoarBehavior.ATTACK_RANGE + 0.25, "boar closes to melee range")
	assert_greater(min_distance, 0.8, "boar stops at melee range instead of overlapping the target")
	assert_less_equal(worker.get_health(), health_before - BoarBehavior.ATTACK_DAMAGE + 0.01, "boar gores the attacker in range")
	assert_greater(boar.get_attack_pulse_count(), 0, "gore increments attack pulse for animation")
	assert_true(_planar(boar.get_home_position(), Vector3(center.x - 3.2, 0.0, center.y)) < 0.1, "boar home remains the calm anchor")
	assert_true(boar.global_position.distance_to(Vector3(center.x - 3.2, 0.0, center.y)) > 1.5, "boar moved off home to chase")


func test_boar_leash_return_target_death_and_carcass_food() -> void:
	var world: SkirmishWorld = await _create_world()
	var center: Vector2 = _find_open_spot(world, 3.0, 14.0)
	assert_true(is_finite(center.x), "open boar leash clearing found")
	if not is_finite(center.x):
		return
	var boar: ResourceNodeEntity = _spawn_animal(world, &"boar", center)
	var home: Vector3 = boar.get_home_position()
	var worker: SkirmishUnitEntity = _spawn_worker(world, Vector3(center.x + 4.0, 0.0, center.y))
	worker.global_position = world._ground_position(worker.global_position)
	boar.note_threat(worker.global_position, worker.entity_id)
	boar.apply_damage(10.0)
	for _step: int in range(20):
		world.advance(0.1)
	assert_true(_planar(boar.global_position, home) > 1.0, "boar chases attacker off home")
	var wounded_health: float = boar.get_health()
	# Kiting: target leaves the home aggro leash, boar gives up and returns calm.
	worker.global_position = Vector3(center.x + BoarBehavior.AGGRO_LEASH_RADIUS + 8.0, 0.0, center.y)
	worker.global_position = world._ground_position(worker.global_position)
	var saw_return: bool = false
	var returned: bool = false
	for _step: int in range(140):
		world.advance(0.1)
		var mode: StringName = boar.get_behavior_mode()
		if mode == &"return":
			saw_return = true
		if (
			not boar.is_boar_enraged() and _planar(boar.global_position, home) <= 0.6
			and (mode == &"graze" or mode == &"walk")
		):
			returned = true
			break
	assert_true(saw_return, "boar returns home after target leaves leash")
	assert_true(returned, "boar reaches home and calms down")
	assert_false(boar.is_boar_enraged(), "returned boar is calm")
	assert_true(boar.get_behavior_mode() == &"graze" or boar.get_behavior_mode() == &"walk", "returned boar resumes grazing")
	assert_almost_eq(boar.get_health(), wounded_health, 0.01, "boar never heals while returning")
	# Target death also ends the chase.
	var victim: SkirmishUnitEntity = _spawn_worker(world, boar.global_position + Vector3(3.0, 0.0, 0.0))
	victim.global_position = world._ground_position(victim.global_position)
	boar.note_threat(victim.global_position, victim.entity_id)
	var victim_state: UnitState = victim.get_state()
	victim_state.apply_damage(99999.0)
	for _step: int in range(10):
		world.advance(0.1)
	assert_false(boar.is_boar_enraged(), "boar gives up when its target dies")
	# Death keeps the 200-food carcass and stops all movement.
	boar.note_threat(worker.global_position, worker.entity_id)
	var death_pos: Vector3 = boar.global_position
	assert_true(boar.apply_damage(9999.0), "lethal damage kills boar")
	assert_eq(boar.get_stage(), ResourceNodeEntity.STAGE_CARCASS, "dead boar becomes carcass")
	assert_eq(boar.get_remaining(), 200, "boar carcass keeps its 200 food yield")
	assert_eq(boar.get_behavior_mode(), &"carcass", "boar carcass mode")
	world.advance(1.0)
	assert_almost_eq(boar.global_position.distance_to(death_pos), 0.0, 0.01, "boar carcass stays put")


func test_sheep_behavior_remains_unchanged_and_wild_behaviors_are_deterministic() -> void:
	var world: SkirmishWorld = await _create_world()
	var spot: Vector2 = _find_open_spot(world, 2.0, 12.0)
	if not is_finite(spot.x):
		assert_true(false, "open sheep spot found")
		return
	var sheep: ResourceNodeEntity = _spawn_animal(world, &"sheep", spot)
	assert_eq(sheep.get_behavior_mode(), &"graze", "new sheep starts grazing")
	for _step: int in range(40):
		world.advance(0.1)
		var mode: StringName = sheep.get_behavior_mode()
		assert_true(mode == &"graze" or mode == &"walk", "sheep calm modes unchanged")
		assert_false(sheep.is_sheep_distressed(), "undisturbed sheep stays calm")
	# Pure behavior state machines are deterministic for identical seeds/inputs.
	var walkable := func(x: float, z: float) -> bool:
		return x > -40.0 and x < 40.0 and z > -40.0 and z < 40.0
	var deer_runs: Array = []
	var boar_runs: Array = []
	for _run: int in range(2):
		var deer: DeerBehavior = DeerBehavior.new(77)
		deer.reset_home(Vector3.ZERO, true)
		deer.alert_threat(Vector3(-2.0, 0.0, 0.0), 5)
		var deer_pos := Vector3.ZERO
		var deer_yaw: float = 0.0
		var deer_trace: Array[Vector3] = []
		for tick: int in range(60):
			var step: Dictionary = deer.advance(0.1, deer_pos, deer_yaw, [], walkable)
			deer_pos = step["position"] as Vector3
			deer_yaw = float(step["yaw"])
			if tick % 6 == 0:
				deer_trace.append(deer_pos)
		deer_runs.append(deer_trace)
		var boar: BoarBehavior = BoarBehavior.new(88)
		boar.reset_home(Vector3.ZERO, true)
		var boar_pos := Vector3.ZERO
		var boar_yaw: float = 0.0
		var boar_trace: Array[Vector3] = []
		for tick: int in range(60):
			if tick == 10:
				boar.enrage_unknown()
			var step: Dictionary = boar.advance(0.1, boar_pos, boar_yaw, [], walkable)
			boar_pos = step["position"] as Vector3
			boar_yaw = float(step["yaw"])
			if tick % 6 == 0:
				boar_trace.append(boar_pos)
		boar_runs.append(boar_trace)
	assert_eq(deer_runs[0], deer_runs[1], "deer behavior deterministic across identical runs")
	assert_eq(boar_runs[0], boar_runs[1], "boar behavior deterministic across identical runs")
