extends "res://tests/framework/test_case.gd"
## Headless integration coverage for P1-01 combat tactics wiring in
## [SkirmishWorld]: DamageMatrix × CounterRules combat, SiegeRules wall breach,
## opt-in MoraleRules rout/recovery, AmphibiousRules landings and read-only
## counter hints. Expected numbers derive from definitions/rules so balance
## tuning does not break the wiring assertions.

const PLAYER: int = 1
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _create_world(options: Dictionary = {}) -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "CombatTacticsWorld"
	add_root_node(world)
	world.configure(map, {}, options)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _find_dry_point(world: SkirmishWorld, near: Vector3, min_distance: float = 0.0) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var start_x: float = clampf(near.x, bounds.position.x + 2.0, bounds.end.x - 2.0)
	var start_z: float = clampf(near.z, bounds.position.y + 2.0, bounds.end.y - 2.0)
	for ring: int in range(0, 48):
		for slot: int in range(16):
			var angle: float = TAU * float(slot) / 16.0
			var radius: float = float(ring) * 1.2
			var x: float = start_x + cos(angle) * radius
			var z: float = start_z + sin(angle) * radius
			var candidate := Vector3(x, 0.0, z)
			if not bounds.has_point(Vector2(x, z)):
				continue
			if world.is_water_position(x, z):
				continue
			if min_distance > 0.0 and _planar(candidate, near) < min_distance:
				continue
			return candidate
	return Vector3.ZERO


func _find_dry_pair(world: SkirmishWorld, spacing: float) -> Array[Vector3]:
	var bounds: Rect2 = world.get_bounds()
	var y: float = 0.0
	var x: float = bounds.position.x + 2.0
	while x < bounds.end.x - 2.0:
		y = bounds.position.y + 2.0
		while y < bounds.end.y - 2.0:
			var first := Vector3(x, 0.0, y)
			var second := Vector3(x + spacing, 0.0, y)
			if (
				bounds.has_point(Vector2(first.x, first.z))
				and bounds.has_point(Vector2(second.x, second.z))
				and not world.is_water_position(first.x, first.z)
				and not world.is_water_position(second.x, second.z)
			):
				return [first, second]
			y += 1.5
		x += 1.5
	return [Vector3.ZERO, Vector3.ZERO]


func _hit_once(
	world: SkirmishWorld, attacker: SkirmishUnitEntity, target: Node3D, max_ticks: int = 20
) -> float:
	var state: UnitState = target.call("get_state") as UnitState
	var before: float = state.get_current_health()
	assert_true(world.request_attack(PLAYER, _ids([attacker.entity_id]), int(target.get("entity_id"))))
	for _i: int in range(max_ticks):
		world.advance(0.1)
		if state.get_current_health() < before - 0.001:
			break
	return before - state.get_current_health()


func _simulate(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func test_counter_matchups_live_and_neutral_legacy_parity() -> void:
	var world: SkirmishWorld = await _create_world()
	var resolver: SkirmishCombatResolver = world.get_combat_resolver()
	# 1) Spearman > Cavalry (tag bonus migrated to data).
	var pair: Array[Vector3] = _find_dry_pair(world, 1.2)
	var spearman: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.spearman", pair[0])
	var cavalry: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.cavalry", pair[1])
	var spear_expected: Dictionary = resolver.resolve_damage(
		spearman.definition, cavalry.definition, spearman.get_attack_damage()
	)
	assert_greater(float(spear_expected["tag_multiplier"]), 1.0, "spearman data carries a cavalry tag bonus")
	assert_greater(float(spear_expected["damage"]), spearman.get_attack_damage())
	var spear_damage: float = _hit_once(world, spearman, cavalry)
	assert_almost_eq(spear_damage, float(spear_expected["damage"]), 0.02, "spearman live hit uses counter bonus")
	# 2) Archer > light infantry (Militia carries the light_infantry tag).
	var pair2: Array[Vector3] = _find_dry_pair(world, 2.0)
	var archer: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.archer", pair2[0])
	var militia: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", pair2[1])
	var archer_expected: Dictionary = resolver.resolve_damage(
		archer.definition, militia.definition, archer.get_attack_damage()
	)
	assert_true(archer.definition.tags.has(&"ranged"))
	assert_true(militia.definition.tags.has(&"light_infantry"))
	assert_greater(float(archer_expected["tag_multiplier"]), 1.0)
	assert_greater(float(archer_expected["damage"]), archer.get_attack_damage())
	var archer_damage: float = _hit_once(world, archer, militia)
	assert_almost_eq(archer_damage, float(archer_expected["damage"]), 0.02, "archer live hit uses pierce × light-infantry bonus")
	# 3) Crossbow > armored infantry (Legionnaire carries the armored_infantry tag).
	var pair3: Array[Vector3] = _find_dry_pair(world, 2.0)
	var crossbow: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.crossbowman", pair3[0])
	var legionnaire: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.legionnaire", pair3[1])
	var crossbow_expected: Dictionary = resolver.resolve_damage(
		crossbow.definition, legionnaire.definition, crossbow.get_attack_damage()
	)
	assert_true(legionnaire.definition.tags.has(&"armored_infantry"))
	assert_greater(float(crossbow_expected["tag_multiplier"]), 1.0)
	assert_almost_eq(float(crossbow_expected["matrix_multiplier"]), 0.7, 0.001, "pierce vs heavy armor 0.7")
	var crossbow_damage: float = _hit_once(world, crossbow, legionnaire)
	assert_almost_eq(crossbow_damage, float(crossbow_expected["damage"]), 0.02, "crossbow live hit uses anti-armor bonus")
	# 4) Cavalry > ranged / siege tags.
	var cavalry_archer: Dictionary = resolver.resolve_damage(cavalry.definition, archer.definition, 20.0)
	assert_greater(float(cavalry_archer["tag_multiplier"]), 1.0, "cavalry has a ranged tag bonus")
	var catapult_def: UnitDefinition = world.get_unit_definition(&"unit.catapult")
	var cavalry_siege: Dictionary = resolver.resolve_damage(cavalry.definition, catapult_def, 20.0)
	assert_greater(float(cavalry_siege["tag_multiplier"]), 1.0, "cavalry has a siege tag bonus")
	# Neutral unconfigured content stays legacy exact (slash × light = 1.0, no tags).
	var neutral_attacker := UnitDefinition.new()
	neutral_attacker.unit_id = &"unit.test_neutral_a"
	neutral_attacker.display_name = "Neutral A"
	neutral_attacker.max_health = 100.0
	neutral_attacker.attack_damage = 20.0
	neutral_attacker.attack_range = 2.0
	neutral_attacker.attack_interval = 1.0
	var neutral_target := UnitDefinition.new()
	neutral_target.unit_id = &"unit.test_neutral_b"
	neutral_target.display_name = "Neutral B"
	neutral_target.max_health = 100.0
	var neutral_pair: Array[Vector3] = _find_dry_pair(world, 1.2)
	var neutral_a: SkirmishUnitEntity = world._spawn_unit_with_definition(PLAYER, neutral_attacker, neutral_pair[0])
	var neutral_b: SkirmishUnitEntity = world._spawn_unit_with_definition(ENEMY, neutral_target, neutral_pair[1])
	var neutral_hit: float = _hit_once(world, neutral_a, neutral_b)
	assert_almost_eq(neutral_hit, 20.0, 0.001, "neutral legacy content deals unchanged damage")
	var direct: Dictionary = resolver.resolve_damage(UnitDefinition.new(), UnitDefinition.new(), 25.0)
	assert_almost_eq(float(direct["damage"]), 25.0, 0.001)


func _morale_setup(world: SkirmishWorld) -> Dictionary:
	var pair: Array[Vector3] = _find_dry_pair(world, 2.0)
	var base: Vector3 = pair[0]
	var target: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", base)
	var allies: Array[SkirmishUnitEntity] = []
	for index: int in range(3):
		allies.append(world._spawn_unit(PLAYER, &"unit.militia", base + Vector3(0.5 * float(index + 1), 0.0, 0.0)))
	var enemy: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", pair[1])
	return {"target": target, "allies": allies, "enemy": enemy}


func test_morale_rout_triggers_only_when_enabled_and_recovers() -> void:
	# Legacy default world: morale option off -> no tracking, no rout, no signals.
	var legacy_world: SkirmishWorld = await _create_world()
	assert_false(legacy_world.is_combat_morale_enabled(), "morale is opt-in for legacy worlds")
	assert_eq(legacy_world.get_combat_options(), {"combat_morale_enabled": false})
	var legacy_events: Array[Dictionary] = []
	legacy_world.unit_morale_changed.connect(func(payload: Dictionary) -> void:
		legacy_events.append(payload))
	var legacy: Dictionary = _morale_setup(legacy_world)
	var legacy_target: SkirmishUnitEntity = legacy["target"] as SkirmishUnitEntity
	var legacy_enemy: SkirmishUnitEntity = legacy["enemy"] as SkirmishUnitEntity
	for ally: SkirmishUnitEntity in legacy["allies"] as Array:
		legacy_world._apply_damage_to_entity(ally, 999.0, legacy_enemy)
	assert_false(legacy_world.get_combat_resolver().is_routed(legacy_target.entity_id))
	assert_eq(legacy_events.size(), 0, "disabled morale emits no rout/morale feedback")
	# Enabled world: damage shocks + ally deaths route, then out-of-combat time recovers.
	var world: SkirmishWorld = await _create_world({"combat_morale_enabled": true})
	assert_true(world.is_combat_morale_enabled())
	var events: Array[Dictionary] = []
	world.unit_morale_changed.connect(func(payload: Dictionary) -> void:
		events.append(payload.duplicate(true)))
	var setup: Dictionary = _morale_setup(world)
	var target: SkirmishUnitEntity = setup["target"] as SkirmishUnitEntity
	var enemy: SkirmishUnitEntity = setup["enemy"] as SkirmishUnitEntity
	var resolver: SkirmishCombatResolver = world.get_combat_resolver()
	assert_true(resolver.has_unit(target.entity_id))
	assert_eq(resolver.get_morale_state(target.entity_id), MoraleRules.STATE_STEADY)
	world._apply_damage_to_entity(target, 15.0, enemy)
	world._apply_damage_to_entity(target, 15.0, enemy)
	assert_true(resolver.get_morale(target.entity_id) < MoraleRules.DEFAULT_MORALE, "damage shocks lower morale")
	for ally: SkirmishUnitEntity in setup["allies"] as Array:
		world._apply_damage_to_entity(ally, 999.0, enemy)
	assert_true(resolver.is_routed(target.entity_id), "cumulative damage + ally-loss shocks route the unit")
	assert_eq(resolver.get_morale_state(target.entity_id), MoraleRules.STATE_ROUTED)
	assert_false(resolver.can_unit_act(target.entity_id), "routed units cannot attack")
	assert_true(events.any(func(entry: Dictionary) -> bool:
		return int(entry.get("entity_id", 0)) == target.entity_id and bool(entry.get("became_routed", false))
	), "rout transition emitted on unit_morale_changed")
	_simulate(world, 20.0)
	assert_false(resolver.is_routed(target.entity_id), "out-of-combat recovery clears rout")
	assert_true(events.any(func(entry: Dictionary) -> bool:
		return int(entry.get("entity_id", 0)) == target.entity_id and bool(entry.get("recovered", false))
	), "recovery transition emitted")
	assert_true(target.is_alive(), "routed target survived and recovered")


func test_wall_siege_breach_threshold_opens_movement() -> void:
	var world: SkirmishWorld = await _create_world()
	var pair: Array[Vector3] = _find_dry_pair(world, 1.7)
	var wall_pos: Vector3 = pair[1]
	# 1x1 tile walls have 120-660 HP; the great wall (660 HP) keeps the first
	# ram hit above the 35% breach threshold so the breach transition is tested.
	var wall: BuildingEntity = world._spawn_building(ENEMY, &"building.great_wall", wall_pos, true)
	assert_not_null(wall)
	if wall == null:
		return
	var ram: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.battering_ram", pair[0])
	assert_not_null(ram)
	if ram == null:
		return
	assert_true(world.is_position_blocked_by_wall(wall_pos.x, wall_pos.z), "intact completed wall blocks")
	var before_state: Dictionary = world.get_wall_breach_state(wall.entity_id)
	assert_true(bool(before_state["is_wall"]))
	assert_false(bool(before_state["is_breached"]))
	assert_true(bool(before_state["blocks_movement"]))
	var expected: Dictionary = world.get_combat_resolver().resolve_damage(
		ram.definition, wall.definition, ram.get_attack_damage()
	)
	assert_almost_eq(float(expected["matrix_multiplier"]), 1.5, 0.001, "siege × fortified = 1.5")
	assert_greater(float(expected["wall_multiplier"]), 1.0, "siege role/tag wall bonus applies")
	assert_greater(float(expected["damage"]), ram.get_attack_damage() * 2.0)
	var breach_events: Array[Dictionary] = []
	world.wall_breached.connect(func(payload: Dictionary) -> void:
		breach_events.append(payload.duplicate(true)))
	var hp_before: float = wall.get_health()
	assert_true(world.request_attack(PLAYER, _ids([ram.entity_id]), wall.entity_id))
	world.advance(0.1)
	var first_hit: float = hp_before - wall.get_health()
	assert_almost_eq(first_hit, float(expected["damage"]), 0.02, "ram live hit uses siege × wall multipliers")
	assert_true(wall.is_alive(), "first hit leaves wall standing")
	assert_false(world.is_wall_breached(wall.entity_id), "above breach threshold")
	assert_true(world.is_position_blocked_by_wall(wall_pos.x, wall_pos.z), "non-breached wall still blocks")
	assert_eq(breach_events.size(), 0)
	var guard: int = 0
	while breach_events.is_empty() and wall.is_alive() and guard < 150:
		world.advance(0.1)
		guard += 1
	assert_eq(breach_events.size(), 1, "wall_breached signal emitted once at threshold")
	assert_true(wall.is_alive(), "breached wall remains alive/targetable")
	assert_true(world.is_wall_breached(wall.entity_id))
	assert_true(bool(wall.get_meta(&"wall_breached", false)), "visual state hook metadata set")
	assert_false(world.is_position_blocked_by_wall(wall_pos.x, wall_pos.z), "breached wall stops blocking")
	var after_state: Dictionary = world.get_wall_breach_state(wall.entity_id)
	assert_true(bool(after_state["is_breached"]))
	assert_false(bool(after_state["blocks_movement"]))
	assert_true(bool(after_state["breach_emitted"]))
	assert_true(breach_events[0].has("breach_threshold"))
	assert_true(breach_events[0].has("siege_keyword"))


func test_counter_hint_getters_are_read_only_and_ranked() -> void:
	var world: SkirmishWorld = await _create_world()
	var spearman_hint: Dictionary = world.get_counter_hint(&"unit.spearman", &"unit.cavalry")
	assert_eq(spearman_hint["advantage"], &"strong")
	assert_greater(float(spearman_hint["multiplier"]), 1.15)
	assert_true((spearman_hint["matched_tags"] as Array).has(&"cavalry"))
	var archer_hint: Dictionary = world.get_counter_hint(
		world.get_unit_definition(&"unit.archer"), world.get_unit_definition(&"unit.militia")
	)
	assert_eq(archer_hint["advantage"], &"strong")
	var crossbow_hint: Dictionary = world.get_counter_hint(&"unit.crossbowman", &"unit.legionnaire")
	assert_eq(crossbow_hint["advantage"], &"strong")
	var pair: Array[Vector3] = _find_dry_pair(world, 1.2)
	var spear_unit: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.spearman", pair[0])
	var cavalry_unit: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.cavalry", pair[1])
	var entity_hint: Dictionary = world.get_counter_hint_for_entities(
		spear_unit.entity_id, cavalry_unit.entity_id
	)
	assert_eq(int(entity_hint["attacker_id"]), spear_unit.entity_id)
	assert_eq(int(entity_hint["target_id"]), cavalry_unit.entity_id)
	assert_eq(entity_hint["advantage"], &"strong")
	var ranked: Array[Dictionary] = world.get_counter_hints_for_target(&"unit.cavalry")
	assert_greater(float(ranked.size()), 4.0)
	assert_greater(float(ranked[0]["multiplier"]), 1.15)
	assert_eq(ranked[0]["advantage"], &"strong")
	var alias_ranked: Array[Dictionary] = world.get_counter_advice_for_target(&"unit.cavalry")
	assert_eq(alias_ranked.size(), ranked.size())
	# Read-only: asking for hints never spends resources or mutates units.
	assert_eq(world.get_player_resources(PLAYER).get("wood"), 200)


func test_combat_options_contract_keeps_legacy_dicts() -> void:
	assert_eq(GameSettings.get_match_options().size(), 4, "legacy three bools plus starting_age_id")
	assert_eq(GameSettings.get_combat_tactics_match_options(), {"combat_morale_enabled": false})
	assert_eq(
		GameSettings.get_snapshot().size(), GameSettings.KEYS.size(),
		"snapshot exposes every persisted setting key"
	)
	assert_false(GameSettings.get_match_options(true).has("combat_morale_enabled"))
	assert_true(GameSettings.get_match_options(true, true).has("combat_morale_enabled"))
	var world: SkirmishWorld = await _create_world()
	assert_eq(world.get_match_options(), {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"fog_start_explored": false, "heroes_enabled": false,
		"starting_age_id": "age.outpost",
	} as Dictionary, "world option dict keeps legacy options plus default starting age")
	var bad_world: SkirmishWorld = await _create_world({"combat_morale_enabled": "yes"})
	assert_false(bad_world.is_combat_morale_enabled(), "non-bool combat options are ignored")


func _find_shore_pair(world: SkirmishWorld) -> Array[Vector3]:
	var definition: MapDefinition = world.get_map_definition()
	if definition == null or definition.water_radius <= 0.0:
		return []
	var bounds: Rect2 = world.get_bounds()
	for step: int in range(48):
		var angle: float = TAU * float(step) / 48.0
		var edge: float = TerrainShape.water_edge_radius(definition, angle)
		for land_outset: float in [0.7, 1.0, 1.3, 1.6, 1.9]:
			var lx: float = definition.water_center.x + cos(angle) * (edge + land_outset)
			var lz: float = definition.water_center.y + sin(angle) * (edge + land_outset)
			if not bounds.has_point(Vector2(lx, lz)):
				continue
			if world.is_water_position(lx, lz):
				continue
			if world.is_position_blocked_by_wall(lx, lz):
				continue
			var land_pos := Vector3(lx, 0.0, lz)
			for ship_inset: float in [1.8, 1.4, 1.0, 0.6, 0.3]:
				var sx: float = definition.water_center.x + cos(angle) * (edge - ship_inset)
				var sz: float = definition.water_center.y + sin(angle) * (edge - ship_inset)
				if not world.is_water_position(sx, sz) or not world.is_naval_water_position(sx, sz, 0.1):
					continue
				var ship_pos := Vector3(sx, 0.0, sz)
				if _planar(ship_pos, land_pos) > 2.1:
					continue
				return [ship_pos, land_pos]
	return []


func _find_far_dry_point(world: SkirmishWorld, from: Vector3, min_distance: float) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var x: float = bounds.position.x + 2.0
	while x < bounds.end.x - 2.0:
		var z: float = bounds.position.y + 2.0
		while z < bounds.end.y - 2.0:
			var candidate := Vector3(x, 0.0, z)
			if (
				_planar(candidate, from) >= min_distance
				and not world.is_water_position(x, z)
				and not world.is_position_blocked_by_wall(x, z)
			):
				return candidate
			z += 2.0
		x += 2.0
	return Vector3.ZERO


func test_amphibious_landing_valid_shore_ford_and_invalid_targets() -> void:
	var world: SkirmishWorld = await _create_world()
	var shore_pair: Array[Vector3] = _find_shore_pair(world)
	assert_eq(shore_pair.size(), 2, "test map has a lake shore pair")
	if shore_pair.size() < 2:
		return
	var ship_pos: Vector3 = shore_pair[0]
	var land_pos: Vector3 = shore_pair[1]
	var ship: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.war_galley", ship_pos)
	var passenger: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", land_pos)
	assert_not_null(ship)
	assert_not_null(passenger)
	if ship == null or passenger == null:
		return
	var validation: Dictionary = world.validate_ship_landing(ship.entity_id, land_pos)
	assert_true(bool(validation["ok"]), "shore target accepted: %s" % str(validation))
	assert_eq(validation["kind"], AmphibiousRules.KIND_SHORE)
	assert_true(bool(world.get_ship_landing_target(ship.entity_id)["ok"]), "nearest valid landing found")
	var landing_events: Array[Dictionary] = []
	world.amphibious_landing.connect(func(payload: Dictionary) -> void:
		landing_events.append(payload.duplicate(true)))
	assert_true(world.request_embark_unit(PLAYER, ship.entity_id, passenger.entity_id), "land unit embarks")
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 1)
	assert_eq(world.get_ship_cargo(ship.entity_id)[0]["unit_id"], &"unit.militia")
	assert_null(world.get_unit_by_id(passenger.entity_id), "embarked passenger leaves the field")
	var landing: Dictionary = world.request_ship_landing(PLAYER, ship.entity_id, land_pos)
	assert_true(bool(landing["ok"]), "disembark landing accepted: %s" % str(landing))
	assert_eq(landing["kind"], AmphibiousRules.KIND_SHORE)
	assert_eq(landing["unit_id"], &"unit.militia")
	assert_greater(float(int(landing["entity_id"])), 0.0)
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 0)
	assert_eq(landing_events.size(), 1, "amphibious_landing signal emitted")
	var landed: SkirmishUnitEntity = world.get_unit_by_id(int(landing["entity_id"]))
	assert_not_null(landed, "passenger disembarks as a live land unit")
	if landed != null:
		assert_eq(landed.owner_player_id, PLAYER)
		assert_false(landed.is_naval())
		assert_less_equal(_planar(landed.global_position, land_pos), 0.25, "spawns at the landing point")
	# Open-water landing rejected without emitting.
	var center: Vector2 = world.get_map_definition().water_center
	var water_target := Vector3(center.x, 0.0, center.y)
	var water_check: Dictionary = world.validate_ship_landing(ship.entity_id, water_target)
	assert_false(bool(water_check["ok"]))
	assert_eq(water_check["reason"], AmphibiousRules.REASON_TARGET_IN_WATER)
	assert_false(bool(world.request_ship_landing(PLAYER, ship.entity_id, water_target)["ok"]))
	assert_eq(landing_events.size(), 1, "rejected landing emits no signal")
	# Distant dry target rejected as too_far.
	var far_target: Vector3 = _find_far_dry_point(world, ship_pos, 4.0)
	var far_check: Dictionary = world.validate_ship_landing(ship.entity_id, far_target)
	assert_false(bool(far_check["ok"]))
	assert_eq(far_check["reason"], AmphibiousRules.REASON_TOO_FAR)
	# A wall footprint blocks the landing.
	var wall: BuildingEntity = world._spawn_building(ENEMY, &"building.wooden_wall", land_pos, true)
	assert_not_null(wall)
	if wall != null:
		var blocked_check: Dictionary = world.validate_ship_landing(ship.entity_id, land_pos)
		assert_false(bool(blocked_check["ok"]))
		assert_eq(blocked_check["reason"], AmphibiousRules.REASON_BLOCKED)
	# Ford landing accepted with kind=ford.
	var definition: MapDefinition = world.get_map_definition()
	if definition != null and not definition.ford_points.is_empty():
		var ford: Vector2 = definition.ford_points[0]
		var ford_target := Vector3(ford.x, 0.0, ford.y)
		var ford_ship: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.war_galley", ford_target + Vector3(0.8, 0.0, 0.0))
		assert_not_null(ford_ship)
		if ford_ship != null:
			var ford_check: Dictionary = world.validate_ship_landing(ford_ship.entity_id, ford_target)
			assert_true(bool(ford_check["ok"]), "ford landing accepted: %s" % str(ford_check))
			assert_eq(ford_check["kind"], AmphibiousRules.KIND_FORD)
			var ford_landing: Dictionary = world.request_ship_landing(PLAYER, ford_ship.entity_id, ford_target)
			assert_true(bool(ford_landing["ok"]))
			assert_eq(ford_landing["kind"], AmphibiousRules.KIND_FORD)
			assert_eq(landing_events.size(), 2)


func _find_dry_pair_near(world: SkirmishWorld, anchor: Vector3, spacing: float) -> Array[Vector3]:
	var bounds: Rect2 = world.get_bounds()
	for ring: int in range(0, 48):
		for slot: int in range(16):
			var angle: float = TAU * float(slot) / 16.0
			var radius: float = float(ring) * 1.2
			var x: float = anchor.x + cos(angle) * radius
			var z: float = anchor.z + sin(angle) * radius
			var first := Vector3(x, 0.0, z)
			var second := Vector3(x + spacing, 0.0, z)
			if not bounds.has_point(Vector2(first.x, first.z)) or not bounds.has_point(Vector2(second.x, second.z)):
				continue
			if world.is_water_position(first.x, first.z) or world.is_water_position(second.x, second.z):
				continue
			return [first, second]
	return [Vector3.ZERO, Vector3.ZERO]


func _run_determinism_battle(world: SkirmishWorld) -> Array[Dictionary]:
	var anchors: Array[Vector3] = [Vector3(-14.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(14.0, 0.0, 0.0)]
	var matchups: Array[Array] = [
		[&"unit.spearman", &"unit.cavalry", 1.2],
		[&"unit.archer", &"unit.militia", 2.0],
		[&"unit.crossbowman", &"unit.legionnaire", 2.0],
	]
	var units: Array[SkirmishUnitEntity] = []
	for index: int in range(matchups.size()):
		var entry: Array = matchups[index]
		var pair: Array[Vector3] = _find_dry_pair_near(world, anchors[index], float(entry[2]))
		var attacker: SkirmishUnitEntity = world._spawn_unit(PLAYER, entry[0] as StringName, pair[0])
		var target: SkirmishUnitEntity = world._spawn_unit(ENEMY, entry[1] as StringName, pair[1])
		units.append(attacker)
		units.append(target)
		world.request_attack(PLAYER, _ids([attacker.entity_id]), target.entity_id)
	_simulate(world, 12.0)
	var snapshot: Array[Dictionary] = []
	for unit: SkirmishUnitEntity in units:
		if unit == null or not is_instance_valid(unit):
			continue
		snapshot.append({
			"id": unit.entity_id,
			"x": unit.global_position.x,
			"z": unit.global_position.z,
			"health": unit.get_health() if unit.is_alive() else 0.0,
			"alive": unit.is_alive(),
			"morale": world.get_combat_resolver().get_morale(unit.entity_id),
			"state": world.get_combat_resolver().get_morale_state(unit.entity_id),
		})
	return snapshot


func test_fixed_match_determinism_with_morale_enabled() -> void:
	var first_world: SkirmishWorld = await _create_world({"combat_morale_enabled": true})
	var first_snapshot: Array[Dictionary] = _run_determinism_battle(first_world)
	var second_world: SkirmishWorld = await _create_world({"combat_morale_enabled": true})
	var second_snapshot: Array[Dictionary] = _run_determinism_battle(second_world)
	assert_greater(float(first_snapshot.size()), 0.0)
	assert_eq(first_snapshot.size(), second_snapshot.size(), "same units processed in both runs")
	for index: int in range(first_snapshot.size()):
		var a: Dictionary = first_snapshot[index]
		var b: Dictionary = second_snapshot[index]
		assert_eq(a["id"], b["id"])
		assert_eq(a["alive"], b["alive"])
		assert_eq(a["state"], b["state"])
		assert_almost_eq(float(a["health"]), float(b["health"]), 0.0001)
		assert_almost_eq(float(a["morale"]), float(b["morale"]), 0.0001)
		assert_almost_eq(float(a["x"]), float(b["x"]), 0.0001)
		assert_almost_eq(float(a["z"]), float(b["z"]), 0.0001)
