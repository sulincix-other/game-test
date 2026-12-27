extends "res://tests/framework/test_case.gd"
## Integration tests for HeroSkillService with a stub world and real
## SkirmishUnitEntity instances: mount toggle, Mend Allies, Call Retinue
## (follow / engage / release), the four nation skills, reason matrix and reset.

const PLAYER: int = 1
const ENEMY: int = 2
const HERO_CONFIGS: Dictionary = {
	&"aurelith": {"hero_id": &"hero.aurelith_dawnmarshal", "nation_skill": &"ability.dawn_benediction"},
	&"dunescar": {"hero_id": &"hero.dunescar_sandblade", "nation_skill": &"ability.sandstorm"},
	&"ironvale": {"hero_id": &"hero.ironvale_warden", "nation_skill": &"ability.iron_oath"},
	&"thornwood": {"hero_id": &"hero.thornwood_huntmaster", "nation_skill": &"ability.hawkeye_volley"},
	&"legacy": {"hero_id": &"hero.knight", "nation_skill": &""},
}


## Real SkirmishUnitEntity with the hook COMBAT adds for mounted speed.
class _MountableUnit extends SkirmishUnitEntity:
	var mount_calls: Array[float] = []
	var _mount_multiplier: float = 1.0

	func set_mount_speed_multiplier(mult: float) -> void:
		mount_calls.append(mult)
		_mount_multiplier = mult

	func get_move_speed() -> float:
		return super.get_move_speed() * _mount_multiplier


## Lightweight hostile building implementing the fields the service reads.
class _StubBuilding extends Node3D:
	var entity_id: int = 0
	var owner_player_id: int = 0
	var _state: UnitState = null

	func setup(p_entity_id: int, p_owner: int, health: float = 400.0) -> void:
		entity_id = p_entity_id
		owner_player_id = p_owner
		_state = UnitState.new(p_owner, health)
		name = "StubBuilding_%d" % p_entity_id

	func get_state() -> UnitState:
		return _state

	func is_alive() -> bool:
		return _state != null and _state.is_alive()

	func get_health() -> float:
		return _state.get_current_health() if _state != null else 0.0


class _StubSkillWorld extends Node:
	var live: bool = true
	var heroes_enabled: bool = true
	var auto_attack_enabled: bool = true
	var active_players: Array[int] = [1, 2]
	var eliminated_players: Array[int] = []
	var bounds: Rect2 = Rect2(-60.0, -60.0, 120.0, 120.0)
	var hero_definitions: Dictionary = {}
	var units: Dictionary = {}
	var buildings: Dictionary = {}
	var neutrals: Dictionary = {}
	var feedback: Array[Dictionary] = []
	var damage_log: Array[Dictionary] = []
	var auto_attack_targets: Dictionary = {}
	var respawn_remaining: Dictionary = {}

	func register_unit(unit: SkirmishUnitEntity) -> void:
		units[unit.entity_id] = unit
		if not is_ancestor_of(unit):
			add_child(unit)

	func register_building(building: _StubBuilding) -> void:
		buildings[building.entity_id] = building
		if not is_ancestor_of(building):
			add_child(building)

	func register_neutral(node: Node3D) -> void:
		neutrals[int(node.get("entity_id"))] = node
		if not is_ancestor_of(node):
			add_child(node)

	func forget_unit(entity_id: int) -> void:
		units.erase(entity_id)

	func is_match_live() -> bool:
		return live

	func is_heroes_enabled() -> bool:
		return heroes_enabled

	func is_active_player(player_id: int) -> bool:
		return active_players.has(player_id)

	func is_player_eliminated(player_id: int) -> bool:
		return eliminated_players.has(player_id)

	func is_auto_attack_enabled() -> bool:
		return auto_attack_enabled

	func get_auto_attack_target_id(unit_entity_id: int) -> int:
		return int(auto_attack_targets.get(unit_entity_id, 0))

	func get_hero_respawn_remaining(player_id: int) -> float:
		return float(respawn_remaining.get(player_id, 0.0))

	func get_bounds() -> Rect2:
		return bounds

	func get_player_hero_definition(player_id: int) -> HeroDefinition:
		return hero_definitions.get(player_id) as HeroDefinition

	func is_hero_unit(unit: SkirmishUnitEntity) -> bool:
		return unit != null and unit.has_meta(&"is_hero") and bool(unit.get_meta(&"is_hero"))

	func get_hero_unit(player_id: int) -> SkirmishUnitEntity:
		var best_id: int = 0
		for raw_id: Variant in units.keys():
			var unit: SkirmishUnitEntity = units[raw_id] as SkirmishUnitEntity
			if unit == null or not unit.is_alive() or unit.owner_player_id != player_id:
				continue
			if not is_hero_unit(unit):
				continue
			var entity_id: int = unit.entity_id
			if best_id == 0 or entity_id < best_id:
				best_id = entity_id
		return units.get(best_id) as SkirmishUnitEntity

	func get_units(player_id: int) -> Array[SkirmishUnitEntity]:
		var result: Array[SkirmishUnitEntity] = []
		for raw_id: Variant in units.keys():
			var unit: SkirmishUnitEntity = units[raw_id] as SkirmishUnitEntity
			if unit != null and unit.is_alive() and unit.owner_player_id == player_id:
				result.append(unit)
		return result

	func get_buildings(player_id: int) -> Array[Node3D]:
		var result: Array[Node3D] = []
		for raw_id: Variant in buildings.keys():
			var building: _StubBuilding = buildings[raw_id] as _StubBuilding
			if building != null and building.is_alive() and building.owner_player_id == player_id:
				result.append(building)
		return result

	func get_active_player_ids() -> Array[int]:
		return active_players.duplicate()

	func get_hostile_player_ids(player_id: int) -> Array[int]:
		var result: Array[int] = []
		for other_id: int in active_players:
			if other_id != player_id and is_hostile(player_id, other_id):
				result.append(other_id)
		result.sort()
		return result

	func is_hostile(first_player_id: int, second_player_id: int) -> bool:
		return first_player_id != second_player_id and active_players.has(first_player_id) \
			and active_players.has(second_player_id)

	func get_entity_by_id(id: int) -> Node3D:
		if units.has(id):
			return units[id] as Node3D
		if buildings.has(id):
			return buildings[id] as Node3D
		if neutrals.has(id):
			return neutrals[id] as Node3D
		return null

	func get_unit_by_id(id: int) -> SkirmishUnitEntity:
		return units.get(id) as SkirmishUnitEntity

	func _is_enemy_attack_target(target: Node3D, player_id: int) -> bool:
		if target == null or not is_instance_valid(target):
			return false
		if not (target is SkirmishUnitEntity) and not target.has_method("get_state"):
			return false
		var raw_owner: Variant = target.get("owner_player_id")
		if raw_owner == null or int(raw_owner) <= 0 or int(raw_owner) == player_id:
			return false
		if not is_hostile(player_id, int(raw_owner)):
			return false
		return not target.has_method("is_alive") or bool(target.call("is_alive"))

	func _emit_feedback(player_id: int, message: String, is_error: bool) -> void:
		feedback.append({"player_id": player_id, "message": message, "is_error": is_error})

	func _apply_damage_to_entity(target: Node3D, amount: float, source: Node3D = null) -> void:
		if target == null or not is_instance_valid(target) or amount <= 0.0:
			return
		var state: UnitState = target.call("get_state") as UnitState
		if state == null or not state.is_alive():
			return
		damage_log.append({
			"target_id": int(target.get("entity_id")),
			"amount": amount,
			"source": source,
		})
		state.apply_damage(amount)


# --- Test helpers -----------------------------------------------------------

func _make_world(hero_kind: StringName = &"aurelith", mountable: bool = true) -> _StubSkillWorld:
	var world := _StubSkillWorld.new()
	world.name = "StubSkillWorld"
	add_root_node(world)
	var config: Dictionary = HERO_CONFIGS[hero_kind] as Dictionary
	var hero_id: StringName = config["hero_id"] as StringName
	var hero_def: HeroDefinition = NationHeroCatalog.get_hero_definition(hero_id)
	world.hero_definitions[PLAYER] = hero_def
	var hero: SkirmishUnitEntity = _spawn_hero(world, PLAYER, hero_def, 1, Vector3.ZERO, mountable)
	assert_not_null(hero)
	return world


func _spawn_hero(
	world: _StubSkillWorld,
	owner_id: int,
	hero_def: HeroDefinition,
	entity_id: int,
	position: Vector3,
	mountable: bool = true
) -> SkirmishUnitEntity:
	var unit_def: UnitDefinition = SkirmishHeroRules.build_unit_definition(hero_def)
	var unit: SkirmishUnitEntity = _MountableUnit.new() if mountable else SkirmishUnitEntity.new()
	unit.setup(entity_id, unit_def, owner_id)
	unit.set_meta(&"is_hero", true)
	unit.set_meta(&"hero_id", hero_def.hero_id)
	world.register_unit(unit)
	unit.global_position = position
	return unit


func _spawn_unit(
	world: _StubSkillWorld, owner_id: int, unit_id: StringName, entity_id: int, position: Vector3
) -> SkirmishUnitEntity:
	var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
	assert_not_null(definition, "unit definition %s exists" % String(unit_id))
	var unit := SkirmishUnitEntity.new()
	unit.setup(entity_id, definition, owner_id)
	world.register_unit(unit)
	unit.global_position = position
	return unit


func _spawn_building(
	world: _StubSkillWorld, owner_id: int, entity_id: int, position: Vector3, health: float = 400.0
) -> _StubBuilding:
	var building := _StubBuilding.new()
	building.setup(entity_id, owner_id, health)
	world.register_building(building)
	building.global_position = position
	return building


func _hurt(unit: SkirmishUnitEntity, amount: float) -> void:
	unit.get_state().apply_damage(amount)


func _health(unit: SkirmishUnitEntity) -> float:
	return unit.get_state().get_current_health()


func _messages(world: _StubSkillWorld) -> Array[String]:
	var result: Array[String] = []
	for entry: Dictionary in world.feedback:
		result.append(String(entry.get("message", "")))
	return result


## Simulates the world's move task for followers, then ticks the service once.
func _step_followers(
	service: HeroSkillService, world: _StubSkillWorld, delta: float, steps: int
) -> void:
	for _step: int in range(steps):
		for raw_id: Variant in world.units.keys():
			var unit: SkirmishUnitEntity = world.units[raw_id] as SkirmishUnitEntity
			if unit == null or unit.has_meta(&"is_hero") or unit.owner_player_id != PLAYER:
				continue
			if unit.get_task() == SkirmishUnitEntity.TASK_MOVE:
				if unit.advance_towards(unit.get_move_target(), 0.35, delta):
					unit.order_stop()
		service.tick(delta)


# --- Warhorse ---------------------------------------------------------------

func test_mount_toggle_changes_speed_cooldown_and_death_resets() -> void:
	var world: _StubSkillWorld = _make_world(&"ironvale", true)
	var hero: _MountableUnit = world.get_hero_unit(PLAYER) as _MountableUnit
	assert_not_null(hero)
	if hero == null:
		return
	var base_speed: float = hero.definition.move_speed
	var service := HeroSkillService.new()
	var used: Array[Dictionary] = []
	var mount_events: Array[Dictionary] = []
	service.skill_used.connect(func(payload: Dictionary) -> void: used.append(payload))
	service.mount_changed.connect(func(player_id: int, mounted: bool) -> void:
		mount_events.append({"player_id": player_id, "mounted": mounted})
	)
	service.configure(world)
	assert_false(service.is_hero_mounted(PLAYER))
	assert_almost_eq(hero.get_move_speed(), base_speed, 0.001)
	var first: Dictionary = service.request_skill(PLAYER, &"ability.warhorse")
	assert_true(bool(first.get("ok", false)), "first toggle mounts: %s" % str(first))
	assert_eq(first.get("reason", &"?"), &"")
	assert_eq(first.get("mounted", false), true)
	assert_almost_eq(float(first.get("cooldown_remaining", 0.0)), 2.0, 0.001)
	assert_almost_eq(float(first.get("radius", -1.0)), 0.0, 0.001)
	assert_eq(first.get("affected_ids", [1] as Array[int]), [] as Array[int])
	assert_eq(first.get("retinue_ids", [1] as Array[int]), [] as Array[int])
	assert_true(service.is_hero_mounted(PLAYER))
	assert_almost_eq(hero.get_move_speed(), base_speed * 1.45, 0.001, "mounted speed = base * 1.45")
	assert_almost_eq(hero.get_move_speed(), base_speed * HeroSkillRules.MOUNTED_MOVE_SPEED_MULTIPLIER, 0.001)
	assert_true(hero.mount_calls.has(1.45), "set_mount_speed_multiplier(1.45) called")
	assert_eq(mount_events.size(), 1)
	assert_eq(mount_events[0], {"player_id": PLAYER, "mounted": true})
	assert_eq(_messages(world), ["Warhorse mounted."] as Array[String])
	assert_eq(used.size(), 1)
	var payload: Dictionary = used[0]
	for key: String in [
		"player_id", "hero_entity_id", "ability_id", "origin", "radius", "affected_ids",
		"healed_total", "damage_total", "mounted", "impact_point",
	]:
		assert_true(payload.has(key), "skill_used payload has %s" % key)
	assert_eq(payload.get("player_id", 0), PLAYER)
	assert_eq(payload.get("hero_entity_id", 0), hero.entity_id)
	assert_eq(payload.get("ability_id", &""), &"ability.warhorse")
	assert_eq(payload.get("mounted", false), true)
	# On cooldown: rejected without state change.
	var blocked: Dictionary = service.request_skill(PLAYER, &"ability.warhorse")
	assert_false(bool(blocked.get("ok", true)))
	assert_eq(blocked.get("reason", &""), &"on_cooldown")
	assert_almost_eq(float(blocked.get("cooldown_remaining", 0.0)), 2.0, 0.001)
	assert_eq(blocked.get("mounted", true), true, "rejected toggle keeps mounted state")
	assert_true(service.is_hero_mounted(PLAYER))
	assert_eq(service.can_use(PLAYER, &"ability.warhorse").get("reason", &""), &"on_cooldown")
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.warhorse"), 2.0, 0.001)
	service.tick(1.0)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.warhorse"), 1.0, 0.001)
	var still_blocked: Dictionary = service.request_skill(PLAYER, &"ability.warhorse")
	assert_eq(still_blocked.get("reason", &""), &"on_cooldown")
	service.tick(1.05)
	assert_true(bool(service.can_use(PLAYER, &"ability.warhorse").get("ok", false)), "cooldown elapsed")
	var second: Dictionary = service.request_skill(PLAYER, &"ability.warhorse")
	assert_true(bool(second.get("ok", false)), "second toggle dismounts")
	assert_eq(second.get("mounted", true), false)
	assert_false(service.is_hero_mounted(PLAYER))
	assert_almost_eq(hero.get_move_speed(), base_speed, 0.001, "dismounted speed restored")
	assert_eq(mount_events.size(), 2)
	assert_eq(mount_events[1], {"player_id": PLAYER, "mounted": false})
	assert_eq(_messages(world), ["Warhorse mounted.", "Dismounted."] as Array[String])
	assert_eq(used.size(), 2)
	assert_eq(used[1].get("mounted", true), false)
	# Mount again, then hero death clears the mount and emits mount_changed.
	service.tick(2.05)
	assert_true(bool(service.request_skill(PLAYER, &"ability.warhorse").get("ok", false)))
	assert_true(service.is_hero_mounted(PLAYER))
	_hurt(hero, 100000.0)
	assert_false(hero.is_alive())
	service.tick(0.1)
	assert_false(service.is_hero_mounted(PLAYER), "hero death unmounts")
	assert_eq(mount_events.size(), 4)
	assert_eq(mount_events[3], {"player_id": PLAYER, "mounted": false})
	var dead: Dictionary = service.request_skill(PLAYER, &"ability.warhorse")
	assert_false(bool(dead.get("ok", true)))
	assert_eq(dead.get("reason", &""), &"hero_dead")
	assert_almost_eq(float(dead.get("cooldown_remaining", -1.0)), 0.0, 0.001)
	# A fresh hero entity (respawn) resets cooldowns and can mount again.
	world.forget_unit(hero.entity_id)
	world.respawn_remaining[PLAYER] = 15.0
	assert_eq(service.request_skill(PLAYER, &"ability.warhorse").get("reason", &""), &"hero_dead")
	var respawned: _MountableUnit = _spawn_hero(
		world, PLAYER, world.hero_definitions[PLAYER] as HeroDefinition, 50, Vector3(1.0, 0.0, 0.0)
	) as _MountableUnit
	assert_not_null(respawned)
	world.respawn_remaining.erase(PLAYER)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.warhorse"), 1.9, 0.001, "cooldown keeps ticking while dead")
	service.tick(0.1)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.warhorse"), 0.0, 0.001, "respawn resets cooldowns")
	var remount: Dictionary = service.request_skill(PLAYER, &"ability.warhorse")
	assert_true(bool(remount.get("ok", false)), "respawned hero can mount immediately")
	assert_eq(remount.get("mounted", false), true)
	assert_almost_eq(respawned.get_move_speed(), respawned.definition.move_speed * 1.45, 0.001)


func test_mount_toggle_without_entity_hook_does_not_crash() -> void:
	var world: _StubSkillWorld = _make_world(&"legacy", false)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	# The world contract provides the mount hook on SkirmishUnitEntity when
	# wired; toggling must also succeed without it (guarded call, no crash).
	var has_hook: bool = hero.has_method("set_mount_speed_multiplier")
	var base_speed: float = hero.get_move_speed()
	var service := HeroSkillService.new()
	service.configure(world)
	var result: Dictionary = service.request_skill(PLAYER, &"ability.warhorse")
	assert_true(bool(result.get("ok", false)), "toggle works through the guarded entity hook")
	assert_eq(result.get("mounted", false), true)
	assert_true(service.is_hero_mounted(PLAYER))
	if has_hook:
		assert_almost_eq(hero.get_move_speed(), base_speed * 1.45, 0.001, "mounted speed uses the ability multiplier")
	service.tick(2.1)
	var off: Dictionary = service.request_skill(PLAYER, &"ability.warhorse")
	assert_true(bool(off.get("ok", false)))
	assert_eq(off.get("mounted", true), false)
	assert_false(service.is_hero_mounted(PLAYER))
	if has_hook:
		assert_almost_eq(hero.get_move_speed(), base_speed, 0.001, "dismount restores base speed")


# --- Mend Allies ------------------------------------------------------------

func test_mend_allies_heals_wounded_owned_units_in_radius_only() -> void:
	var world: _StubSkillWorld = _make_world(&"aurelith", true)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	_hurt(hero, 100.0)
	var melee: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 2, Vector3(3.0, 0.0, 0.0))
	_hurt(melee, 20.0)
	var worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", 3, Vector3(-4.0, 0.0, 0.0))
	_hurt(worker, 5.0)
	var far_ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 4, Vector3(9.0, 0.0, 0.0))
	_hurt(far_ally, 20.0)
	var full_ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 5, Vector3(1.0, 0.0, 0.0))
	var enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 6, Vector3(1.5, 0.0, 0.0))
	_hurt(enemy, 50.0)
	var dead_ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 7, Vector3(2.0, 0.0, 0.0))
	dead_ally.get_state().apply_damage(100000.0)
	var service := HeroSkillService.new()
	service.configure(world)
	var used: Array[Dictionary] = []
	service.skill_used.connect(func(payload: Dictionary) -> void: used.append(payload))
	var result: Dictionary = service.request_skill(PLAYER, &"ability.mend_allies")
	assert_true(bool(result.get("ok", false)), "mend accepted: %s" % str(result))
	assert_eq(result.get("reason", &"?"), &"")
	assert_eq(result.get("ability_id", &""), &"ability.mend_allies")
	assert_eq(result.get("affected_ids", [] as Array[int]), [1, 2, 3] as Array[int], "hero + wounded nearby allies, sorted by id")
	assert_almost_eq(float(result.get("healed_total", 0.0)), 60.0, 0.001, "35 hero + 20 melee + 5 worker")
	assert_almost_eq(float(result.get("cooldown_remaining", 0.0)), 18.0, 0.001)
	assert_almost_eq(float(result.get("radius", 0.0)), 6.0, 0.001)
	assert_almost_eq(float(result.get("damage_total", -1.0)), 0.0, 0.001)
	assert_almost_eq(_health(hero), 585.0, 0.001)
	assert_almost_eq(_health(melee), melee.get_max_health(), 0.001, "heal caps at max health")
	assert_almost_eq(_health(worker), worker.get_max_health(), 0.001)
	assert_almost_eq(_health(far_ally), far_ally.get_max_health() - 20.0, 0.001, "out of radius untouched")
	assert_almost_eq(_health(full_ally), full_ally.get_max_health(), 0.001)
	assert_almost_eq(_health(enemy), enemy.get_max_health() - 50.0, 0.001, "enemy never healed")
	assert_almost_eq(_health(dead_ally), 0.0, 0.001, "dead units are never revived")
	assert_eq(_messages(world), ["Mend Allies restored 60 health to 3 units."] as Array[String])
	assert_eq(used.size(), 1)
	assert_eq(used[0].get("ability_id", &""), &"ability.mend_allies")
	assert_eq(used[0].get("affected_ids", [] as Array[int]), [1, 2, 3] as Array[int])
	assert_almost_eq(float(used[0].get("healed_total", 0.0)), 60.0, 0.001)
	assert_eq(used[0].get("origin", Vector3.ONE) as Vector3, Vector3.ZERO)
	# Cooldown blocks, then ticks down; no_targets while nobody is wounded.
	service.tick(5.0)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.mend_allies"), 13.0, 0.001)
	for ally: SkirmishUnitEntity in [hero, melee, worker]:
		ally.get_state().heal(1000.0)
	var cooling: Dictionary = service.request_skill(PLAYER, &"ability.mend_allies")
	assert_eq(cooling.get("reason", &""), &"on_cooldown", "cooldown checked before targets")
	assert_almost_eq(float(cooling.get("cooldown_remaining", 0.0)), 13.0, 0.001)
	service.tick(13.05)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.mend_allies"), 0.0, 0.001)
	var no_targets: Dictionary = service.request_skill(PLAYER, &"ability.mend_allies")
	assert_false(bool(no_targets.get("ok", true)))
	assert_eq(no_targets.get("reason", &""), &"no_targets")
	assert_eq(no_targets.get("affected_ids", [99] as Array[int]), [] as Array[int])
	assert_almost_eq(float(no_targets.get("healed_total", -1.0)), 0.0, 0.001)
	assert_almost_eq(float(no_targets.get("cooldown_remaining", -1.0)), 0.0, 0.001, "no_targets spends no cooldown")
	assert_eq(service.can_use(PLAYER, &"ability.mend_allies").get("reason", &""), &"no_targets")
	_hurt(far_ally, 30.0)
	assert_eq(service.request_skill(PLAYER, &"ability.mend_allies").get("reason", &""), &"no_targets", "wounded unit out of radius does not count")
	_hurt(hero, 40.0)
	assert_true(bool(service.request_skill(PLAYER, &"ability.mend_allies").get("ok", false)), "wounded hero enables mend again")
	assert_almost_eq(_health(hero), hero.get_max_health() - 5.0, 0.001)


# --- Call Retinue -----------------------------------------------------------

func test_call_retinue_selects_eligible_only_and_assigns_slots() -> void:
	var world: _StubSkillWorld = _make_world(&"legacy", true)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var militia_a: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 10, Vector3(2.0, 0.0, 0.0))
	var archer: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.archer", 11, Vector3(0.0, 0.0, 3.0))
	var worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", 12, Vector3(1.0, 0.0, 0.0))
	var boat: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.fishing_boat", 13, Vector3(1.5, 0.0, 0.0))
	var enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 14, Vector3(1.0, 0.0, 0.5))
	var far: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 15, Vector3(16.0, 0.0, 0.0))
	var extra: Array[SkirmishUnitEntity] = []
	for index: int in range(8):
		extra.append(_spawn_unit(world, PLAYER, &"unit.militia", 16 + index, Vector3(4.0 + index * 0.5, 0.0, 0.0)))
	var service := HeroSkillService.new()
	service.configure(world)
	var used: Array[Dictionary] = []
	service.skill_used.connect(func(payload: Dictionary) -> void: used.append(payload))
	var result: Dictionary = service.request_skill(PLAYER, &"ability.call_retinue")
	assert_true(bool(result.get("ok", false)), "retinue called: %s" % str(result))
	var expected: Array[int] = [10, 11, 16, 17, 18, 19, 20, 21]
	assert_eq(result.get("retinue_ids", [] as Array[int]), expected, "closest 8 eligible units, sorted by distance then id")
	assert_eq(service.get_retinue_unit_ids(PLAYER), expected)
	assert_almost_eq(float(result.get("cooldown_remaining", 0.0)), 12.0, 0.001)
	assert_almost_eq(float(result.get("radius", 0.0)), 10.0, 0.001)
	assert_almost_eq(float(result.get("healed_total", -1.0)), 0.0, 0.001)
	assert_almost_eq(float(result.get("damage_total", -1.0)), 0.0, 0.001)
	assert_eq(_messages(world), ["8 soldiers fell in beside your hero."] as Array[String])
	assert_eq(used.size(), 1)
	assert_eq(used[0].get("ability_id", &""), &"ability.call_retinue")
	assert_eq(used[0].get("radius", 0.0) as float, 10.0)
	for index: int in range(expected.size()):
		var member: SkirmishUnitEntity = world.get_unit_by_id(expected[index])
		var slot: Vector3 = HeroSkillRules.get_retinue_slot_position(hero.global_position, hero.rotation.y, index)
		assert_eq(member.get_task(), SkirmishUnitEntity.TASK_MOVE, "member %d walks to its slot" % index)
		assert_eq(member.get_move_target(), slot, "member %d targets slot %d" % [index, index])
	for excluded: SkirmishUnitEntity in [worker, boat, enemy, far, extra[6], extra[7]]:
		assert_eq(excluded.get_task(), SkirmishUnitEntity.TASK_IDLE, "ineligible/overflow unit stays idle")
	assert_true(militia_a != null and archer != null)
	var info: Array[Dictionary] = service.get_hero_skill_info(PLAYER)
	assert_eq(info.size(), 3, "legacy hero gets 3 universal skills")
	var entry: Dictionary = info[2]
	assert_eq(entry.get("ability_id", &""), &"ability.call_retinue")
	assert_eq(entry.get("kind", &""), &"active")
	assert_false(bool(entry.get("ready", true)))
	assert_eq(entry.get("reason", &""), &"on_cooldown")
	assert_almost_eq(float(entry.get("cooldown", 0.0)), 12.0, 0.001)
	assert_almost_eq(float(entry.get("cooldown_remaining", 0.0)), 12.0, 0.001)
	assert_almost_eq(float(entry.get("radius", 0.0)), 10.0, 0.001)
	assert_eq(entry.get("icon_key", &""), &"ability.call_retinue")
	assert_false(bool(service.request_skill(PLAYER, &"ability.call_retinue").get("ok", true)), "cooldown blocks a second call")


func test_call_retinue_followers_move_throttle_engage_resume_and_release() -> void:
	var world: _StubSkillWorld = _make_world(&"legacy", true)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var a: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 10, Vector3(1.0, 0.0, 0.0))
	var b: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 11, Vector3(2.0, 0.0, 0.0))
	var c: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 12, Vector3(3.0, 0.0, 0.0))
	var service := HeroSkillService.new()
	service.configure(world)
	var called: Dictionary = service.request_skill(PLAYER, &"ability.call_retinue")
	assert_true(bool(called.get("ok", false)))
	assert_eq(called.get("retinue_ids", [] as Array[int]), [10, 11, 12] as Array[int])
	var old_targets: Array[Vector3] = [a.get_move_target(), b.get_move_target(), c.get_move_target()]
	for index: int in range(3):
		assert_eq(old_targets[index], HeroSkillRules.get_retinue_slot_position(Vector3.ZERO, 0.0, index))
	# Throttle: hero moved right after the call, reissue waits for the 0.25 s timer.
	hero.global_position = Vector3(0.0, 0.0, 4.0)
	service.tick(0.05)
	assert_eq(a.get_move_target(), old_targets[0], "reissue throttled within 0.25 s")
	assert_eq(b.get_move_target(), old_targets[1])
	service.tick(0.25)
	for index: int in range(3):
		var unit: SkirmishUnitEntity = [a, b, c][index] as SkirmishUnitEntity
		var new_slot: Vector3 = HeroSkillRules.get_retinue_slot_position(hero.global_position, hero.rotation.y, index)
		assert_true(unit.get_task() == SkirmishUnitEntity.TASK_MOVE, "follower %d re-issued move after hero moved" % index)
		assert_eq(unit.get_move_target(), new_slot, "follower %d targets its new slot" % index)
	# Followers walk toward their slots over ticks and settle with order_stop.
	_step_followers(service, world, 0.1, 80)
	for index: int in range(3):
		var unit: SkirmishUnitEntity = [a, b, c][index] as SkirmishUnitEntity
		var slot: Vector3 = HeroSkillRules.get_retinue_slot_position(hero.global_position, hero.rotation.y, index)
		assert_eq(unit.get_task(), SkirmishUnitEntity.TASK_IDLE, "follower %d settled at slot" % index)
		assert_less_equal(HeroSkillRules.planar_distance(unit.global_position, slot), 0.7, "follower %d within arrival distance" % index)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [10, 11, 12] as Array[int])
	# Static hero: settled followers are not re-ordered.
	_step_followers(service, world, 0.1, 5)
	assert_eq(a.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_eq(b.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_eq(c.get_task(), SkirmishUnitEntity.TASK_IDLE)
	# Manual move order releases only that follower.
	a.order_move(Vector3(30.0, 0.0, 30.0))
	service.tick(0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [11, 12] as Array[int], "manually moved follower released")
	assert_eq(a.get_task(), SkirmishUnitEntity.TASK_MOVE, "released unit keeps its manual order")
	# Manual gather order releases.
	b.order_gather(999)
	service.tick(0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [12] as Array[int], "manually tasked worker order releases")
	# Manual attack while auto-attack is disabled releases the at-slot follower.
	var enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 20, Vector3(4.0, 0.0, 4.0))
	world.auto_attack_enabled = false
	c.order_attack(enemy.entity_id)
	service.tick(0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [] as Array[int], "manual attack releases when auto-attack is off")
	# Refresh after cooldown: units near the hero fall in again.
	a.order_stop()
	b.order_stop()
	c.order_stop()
	a.global_position = Vector3(0.0, 0.0, 3.0)
	b.global_position = Vector3(1.0, 0.0, 3.0)
	c.global_position = Vector3(-1.0, 0.0, 3.0)
	enemy.get_state().apply_damage(100000.0)
	_step_followers(service, world, 0.2, 65)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.call_retinue"), 0.0, 0.001)
	world.auto_attack_enabled = true
	var called_again: Dictionary = service.request_skill(PLAYER, &"ability.call_retinue")
	assert_true(bool(called_again.get("ok", false)), "retinue refreshed: %s" % str(called_again))
	assert_eq(service.get_retinue_unit_ids(PLAYER), [10, 11, 12] as Array[int])
	# Live enemy within 8 m of the hero: followers engage via order_attack.
	var near_enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 21, Vector3(5.0, 0.0, 4.0))
	service.tick(0.1)
	for follower: SkirmishUnitEntity in [a, b, c]:
		assert_eq(follower.get_task(), SkirmishUnitEntity.TASK_ATTACK, "follower engages nearby hostile")
		assert_eq(follower.get_task_target_id(), near_enemy.entity_id)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [10, 11, 12] as Array[int], "engaging followers stay in the retinue")
	service.tick(0.3)
	assert_eq(a.get_task_target_id(), near_enemy.entity_id, "attack order is held while the target lives")
	# Target dies: world stops attackers; on the next tick followers resume following.
	near_enemy.get_state().apply_damage(100000.0)
	for follower: SkirmishUnitEntity in [a, b, c]:
		follower.order_stop()
	hero.global_position = Vector3(0.0, 0.0, 7.0)
	service.tick(0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [10, 11, 12] as Array[int], "followers survive target death")
	for index: int in range(3):
		var follower: SkirmishUnitEntity = [a, b, c][index] as SkirmishUnitEntity
		assert_eq(follower.get_task(), SkirmishUnitEntity.TASK_MOVE, "follower %d resumes following" % index)
		assert_eq(follower.get_move_target(), HeroSkillRules.get_retinue_slot_position(hero.global_position, hero.rotation.y, index))
	# Enemy building near the hero also pulls the retinue in.
	_step_followers(service, world, 0.1, 60)
	var tower: _StubBuilding = _spawn_building(world, ENEMY, 30, Vector3(0.0, 0.0, 13.0))
	service.tick(0.1)
	assert_eq(a.get_task(), SkirmishUnitEntity.TASK_ATTACK, "hostile building triggers engagement")
	assert_eq(a.get_task_target_id(), tower.entity_id)
	# Manual stop while the building still stands releases that follower.
	a.order_stop()
	service.tick(0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [11, 12] as Array[int], "manual stop during attack releases")
	# Hero death clears the retinue and unmounts.
	_hurt(hero, 100000.0)
	service.tick(0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [] as Array[int], "hero death clears retinue")
	assert_eq(service.request_skill(PLAYER, &"ability.call_retinue").get("reason", &""), &"hero_dead")


func test_call_retinue_no_targets_neutral_ignored_and_refresh_replaces() -> void:
	var world: _StubSkillWorld = _make_world(&"legacy", true)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	_spawn_unit(world, PLAYER, &"unit.worker", 12, Vector3(1.0, 0.0, 0.0))
	_spawn_unit(world, ENEMY, &"unit.militia", 14, Vector3(25.0, 0.0, 0.0))
	var service := HeroSkillService.new()
	service.configure(world)
	var none: Dictionary = service.request_skill(PLAYER, &"ability.call_retinue")
	assert_false(bool(none.get("ok", true)))
	assert_eq(none.get("reason", &""), &"no_targets")
	assert_eq(none.get("retinue_ids", [9] as Array[int]), [] as Array[int])
	assert_almost_eq(float(none.get("cooldown_remaining", -1.0)), 0.0, 0.001, "no_targets spends no cooldown")
	assert_eq(service.can_use(PLAYER, &"ability.call_retinue").get("reason", &""), &"no_targets")
	assert_true(world.feedback.is_empty(), "no feedback on failed call")
	# Neutral animal-like node near the hero never becomes an engage target.
	var neutral := _StubBuilding.new()
	neutral.setup(40, 0, 50.0)
	world.register_neutral(neutral)
	neutral.global_position = Vector3(2.0, 0.0, 2.0)
	var m1: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 10, Vector3(1.0, 0.0, 0.0))
	var m2: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 11, Vector3(1.5, 0.0, 0.0))
	var first: Dictionary = service.request_skill(PLAYER, &"ability.call_retinue")
	assert_true(bool(first.get("ok", false)), "%s" % str(first))
	assert_eq(first.get("retinue_ids", [] as Array[int]), [10, 11] as Array[int])
	service.tick(0.1)
	assert_eq(m1.get_task(), SkirmishUnitEntity.TASK_MOVE, "neutral node does not trigger an attack order")
	assert_eq(m1.get_task_target_id(), 0)
	# After cooldown, move m2 out of radius and add m3: new call replaces the roster.
	_step_followers(service, world, 0.2, 62)
	m2.global_position = Vector3(20.0, 0.0, 0.0)
	var m3: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.archer", 13, Vector3(2.0, 0.0, 0.0))
	var second: Dictionary = service.request_skill(PLAYER, &"ability.call_retinue")
	assert_true(bool(second.get("ok", false)), "%s" % str(second))
	assert_eq(second.get("retinue_ids", [] as Array[int]), [10, 13] as Array[int], "refreshed roster has only nearby eligible units")
	assert_eq(service.get_retinue_unit_ids(PLAYER), [10, 13] as Array[int])
	assert_eq(_messages(world), ["2 soldiers fell in beside your hero.", "2 soldiers fell in beside your hero."] as Array[String])
	assert_true(m3.get_task() == SkirmishUnitEntity.TASK_MOVE)
	# Retinue dies out: follower death/pruning empties the controller.
	m1.get_state().apply_damage(100000.0)
	m3.get_state().apply_damage(100000.0)
	service.tick(0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [] as Array[int], "dead followers are pruned")


func test_auto_attack_at_slot_is_adopted_instead_of_releasing() -> void:
	var world: _StubSkillWorld = _make_world(&"legacy", true)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var a: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 10, Vector3(1.0, 0.0, 0.0))
	var service := HeroSkillService.new()
	service.configure(world)
	assert_true(bool(service.request_skill(PLAYER, &"ability.call_retinue").get("ok", false)))
	var slot: Vector3 = HeroSkillRules.get_retinue_slot_position(Vector3.ZERO, 0.0, 0)
	a.global_position = slot
	service.tick(0.3)
	service.tick(0.1)
	assert_eq(a.get_task(), SkirmishUnitEntity.TASK_IDLE, "settled at slot")
	var enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 20, Vector3(7.0, 0.0, 0.0))
	# World auto-attack acquires the enemy for the idle follower.
	world.auto_attack_targets[a.entity_id] = enemy.entity_id
	a.order_attack(enemy.entity_id)
	service.tick(0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [10] as Array[int], "auto-attack at slot does not dissolve the retinue")
	assert_eq(a.get_task(), SkirmishUnitEntity.TASK_ATTACK)
	service.tick(0.2)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [10] as Array[int], "keeps fighting while target lives")
	# Target dies, world clears the attack id and stops the unit: follower resumes.
	enemy.get_state().apply_damage(100000.0)
	world.auto_attack_targets.erase(a.entity_id)
	a.order_stop()
	service.tick(0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [10] as Array[int], "follower resumes after auto-attack target dies")
	assert_true(a.get_task() == SkirmishUnitEntity.TASK_IDLE or a.get_task() == SkirmishUnitEntity.TASK_MOVE)
	# Without the explicit auto-attack id, hostile inside vision + auto-attack on is adopted too.
	var enemy_two: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 21, Vector3(6.0, 0.0, 0.0))
	service.tick(0.1)
	assert_eq(a.get_task(), SkirmishUnitEntity.TASK_ATTACK, "nearby hostile pulls the settled follower in")
	assert_eq(a.get_task_target_id(), enemy_two.entity_id)
	enemy_two.get_state().apply_damage(100000.0)
	a.order_stop()
	service.tick(0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [10] as Array[int])


# --- Nation skills ----------------------------------------------------------

func _nation_world(hero_kind: StringName) -> Array:
	var world: _StubSkillWorld = _make_world(hero_kind, true)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	var service := HeroSkillService.new()
	service.configure(world)
	return [world, service, hero]


func test_dawn_benediction_heals_all_owned_in_radius_and_fires_when_full() -> void:
	var setup: Array = _nation_world(&"aurelith")
	var world: _StubSkillWorld = setup[0] as _StubSkillWorld
	var service: HeroSkillService = setup[1] as HeroSkillService
	var hero: SkirmishUnitEntity = setup[2] as SkirmishUnitEntity
	_hurt(hero, 100.0)
	var near_ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 2, Vector3(7.9, 0.0, 0.0))
	_hurt(near_ally, 20.0)
	var full_ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.archer", 3, Vector3(3.0, 0.0, 0.0))
	var far_ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 4, Vector3(8.5, 0.0, 0.0))
	_hurt(far_ally, 20.0)
	var enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 5, Vector3(2.0, 0.0, 0.0))
	_hurt(enemy, 50.0)
	var dead_ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 6, Vector3(1.0, 0.0, 0.0))
	dead_ally.get_state().apply_damage(100000.0)
	assert_eq(service.get_hero_skill_ids(PLAYER), [
		&"ability.warhorse", &"ability.mend_allies", &"ability.call_retinue", &"ability.dawn_benediction",
	] as Array[StringName])
	var result: Dictionary = service.request_skill(PLAYER, &"ability.dawn_benediction")
	assert_true(bool(result.get("ok", false)), "dawn benediction accepted: %s" % str(result))
	assert_eq(result.get("affected_ids", [] as Array[int]), [1, 2] as Array[int], "hero + wounded ally in radius")
	assert_almost_eq(float(result.get("healed_total", 0.0)), 90.0, 0.001, "70 to hero + 20 to militia (capped)")
	assert_almost_eq(float(result.get("cooldown_remaining", 0.0)), 30.0, 0.001)
	assert_almost_eq(float(result.get("radius", 0.0)), 8.0, 0.001)
	assert_almost_eq(float(result.get("damage_total", -1.0)), 0.0, 0.001)
	assert_eq(result.get("origin", Vector3.ONE) as Vector3, Vector3.ZERO)
	assert_eq(result.get("impact_point", Vector3.ONE) as Vector3, Vector3.ZERO)
	assert_almost_eq(_health(hero), hero.get_max_health() - 30.0, 0.001)
	assert_almost_eq(_health(near_ally), near_ally.get_max_health(), 0.001)
	assert_almost_eq(_health(full_ally), full_ally.get_max_health(), 0.001, "full ally untouched")
	assert_almost_eq(_health(far_ally), far_ally.get_max_health() - 20.0, 0.001, "8.5 m ally untouched")
	assert_almost_eq(_health(enemy), enemy.get_max_health() - 50.0, 0.001, "enemy untouched")
	assert_almost_eq(_health(dead_ally), 0.0, 0.001, "dead ally untouched")
	assert_eq(_messages(world), ["Dawn Benediction restored 90 health to 2 units."] as Array[String])
	var blocked: Dictionary = service.request_skill(PLAYER, &"ability.dawn_benediction")
	assert_eq(blocked.get("reason", &""), &"on_cooldown")
	assert_almost_eq(float(blocked.get("cooldown_remaining", 0.0)), 30.0, 0.001)
	service.tick(30.05)
	far_ally.get_state().heal(1000.0)
	enemy.get_state().heal(1000.0)
	_hurt(hero, 0.0)
	hero.get_state().heal(1000.0)
	# Nobody is wounded now; unlike Mend Allies, Dawn Benediction still fires and spends cooldown.
	var full_cast: Dictionary = service.request_skill(PLAYER, &"ability.dawn_benediction")
	assert_true(bool(full_cast.get("ok", false)), "nation skill fires with zero targets: %s" % str(full_cast))
	assert_eq(full_cast.get("affected_ids", [9] as Array[int]), [] as Array[int])
	assert_almost_eq(float(full_cast.get("healed_total", -1.0)), 0.0, 0.001)
	assert_almost_eq(float(full_cast.get("cooldown_remaining", 0.0)), 30.0, 0.001)
	assert_eq(_messages(world)[1], "Dawn Benediction restored 0 health to 0 units.")


func test_sandstorm_damages_enemy_units_only_through_world_pipeline() -> void:
	var setup: Array = _nation_world(&"dunescar")
	var world: _StubSkillWorld = setup[0] as _StubSkillWorld
	var service: HeroSkillService = setup[1] as HeroSkillService
	var hero: SkirmishUnitEntity = setup[2] as SkirmishUnitEntity
	var enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 10, Vector3(5.9, 0.0, 0.0))
	var far_enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.archer", 11, Vector3(6.5, 0.0, 0.0))
	var ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 12, Vector3(2.0, 0.0, 0.0))
	var building: _StubBuilding = _spawn_building(world, ENEMY, 13, Vector3(3.0, 0.0, 0.0), 400.0)
	var neutral: _StubBuilding = _StubBuilding.new()
	neutral.setup(14, 0, 60.0)
	world.register_neutral(neutral)
	neutral.global_position = Vector3(2.0, 0.0, 2.0)
	var enemy_max: float = enemy.get_max_health()
	var result: Dictionary = service.request_skill(PLAYER, &"ability.sandstorm")
	assert_true(bool(result.get("ok", false)), "sandstorm accepted: %s" % str(result))
	assert_eq(result.get("affected_ids", [] as Array[int]), [10] as Array[int], "only enemy unit in 6 m")
	assert_almost_eq(float(result.get("damage_total", 0.0)), 40.0, 0.001)
	assert_almost_eq(float(result.get("healed_total", -1.0)), 0.0, 0.001)
	assert_almost_eq(float(result.get("cooldown_remaining", 0.0)), 25.0, 0.001)
	assert_almost_eq(float(result.get("radius", 0.0)), 6.0, 0.001)
	assert_almost_eq(_health(enemy), enemy_max - 40.0, 0.001, "40 pierce through world damage pipeline")
	assert_almost_eq(_health(far_enemy), far_enemy.get_max_health(), 0.001, "enemy beyond 6 m untouched")
	assert_almost_eq(_health(ally), ally.get_max_health(), 0.001, "allies untouched")
	assert_almost_eq(building.get_health(), 400.0, 0.001, "Sandstorm hits units only")
	assert_almost_eq(neutral.get_health(), 60.0, 0.001, "neutrals untouched")
	assert_eq(world.damage_log.size(), 1)
	assert_eq(world.damage_log[0].get("target_id", 0), 10)
	assert_almost_eq(float(world.damage_log[0].get("amount", 0.0)), 40.0, 0.001)
	assert_true(world.damage_log[0].get("source") == hero, "hero is the damage source")
	assert_eq(_messages(world), ["Sandstorm struck 1 enemies for 40 damage."] as Array[String])
	service.tick(25.05)
	enemy.global_position = Vector3(30.0, 0.0, 0.0)
	var empty: Dictionary = service.request_skill(PLAYER, &"ability.sandstorm")
	assert_true(bool(empty.get("ok", false)), "Sandstorm fires with no enemies in range")
	assert_eq(empty.get("affected_ids", [9] as Array[int]), [] as Array[int])
	assert_almost_eq(float(empty.get("damage_total", -1.0)), 0.0, 0.001)
	assert_almost_eq(float(empty.get("cooldown_remaining", 0.0)), 25.0, 0.001, "no-target nation skill still spends cooldown")
	assert_eq(world.damage_log.size(), 1, "no extra damage calls")
	assert_eq(_messages(world)[1], "Sandstorm struck 0 enemies for 0 damage.")


func test_iron_oath_heals_allies_and_damages_enemies_with_separate_radii() -> void:
	var setup: Array = _nation_world(&"ironvale")
	var world: _StubSkillWorld = setup[0] as _StubSkillWorld
	var service: HeroSkillService = setup[1] as HeroSkillService
	var hero: SkirmishUnitEntity = setup[2] as SkirmishUnitEntity
	_hurt(hero, 40.0)
	var near_ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 2, Vector3(5.9, 0.0, 0.0))
	_hurt(near_ally, 20.0)
	var far_ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.archer", 3, Vector3(6.4, 0.0, 0.0))
	_hurt(far_ally, 20.0)
	var enemy_close: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 10, Vector3(4.9, 0.0, 0.0))
	var enemy_far: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.archer", 11, Vector3(5.5, 0.0, 0.0))
	var enemy_out: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 12, Vector3(12.0, 0.0, 0.0))
	var building: _StubBuilding = _spawn_building(world, ENEMY, 13, Vector3(2.0, 0.0, 0.0), 400.0)
	var result: Dictionary = service.request_skill(PLAYER, &"ability.iron_oath")
	assert_true(bool(result.get("ok", false)), "iron oath accepted: %s" % str(result))
	assert_eq(result.get("affected_ids", [] as Array[int]), [1, 2, 10] as Array[int], "healed + damaged ids sorted")
	assert_almost_eq(float(result.get("healed_total", 0.0)), 55.0, 0.001, "35 to hero + 20 to militia (capped)")
	assert_almost_eq(float(result.get("damage_total", 0.0)), 25.0, 0.001, "25 to enemy in 5 m")
	assert_almost_eq(float(result.get("cooldown_remaining", 0.0)), 28.0, 0.001)
	assert_almost_eq(float(result.get("radius", 0.0)), 6.0, 0.001, "result radius is the ally radius")
	assert_eq(result.get("origin", Vector3.ONE) as Vector3, Vector3.ZERO)
	assert_eq(result.get("impact_point", Vector3.ONE) as Vector3, Vector3.ZERO)
	assert_almost_eq(_health(hero), hero.get_max_health() - 5.0, 0.001)
	assert_almost_eq(_health(near_ally), near_ally.get_max_health(), 0.001, "ally at 5.9 m is healed")
	assert_almost_eq(_health(far_ally), far_ally.get_max_health() - 20.0, 0.001, "ally at 6.4 m is outside heal radius")
	assert_almost_eq(_health(enemy_close), enemy_close.get_max_health() - 25.0, 0.001, "enemy at 4.9 m is struck")
	assert_almost_eq(_health(enemy_far), enemy_far.get_max_health(), 0.001, "enemy at 5.5 m is outside secondary radius")
	assert_almost_eq(_health(enemy_out), enemy_out.get_max_health(), 0.001)
	assert_almost_eq(building.get_health(), 400.0, 0.001, "Iron Oath strikes units only")
	assert_eq(world.damage_log.size(), 1)
	assert_eq(world.damage_log[0].get("target_id", 0), 10)
	assert_almost_eq(float(world.damage_log[0].get("amount", 0.0)), 25.0, 0.001)
	assert_eq(_messages(world), [
		"Iron Oath restored 55 health to 2 allies and struck 1 enemies for 25 damage.",
	] as Array[String])
	service.tick(28.05)
	for ally: SkirmishUnitEntity in [hero, near_ally]:
		ally.get_state().heal(1000.0)
	enemy_close.global_position = Vector3(30.0, 0.0, 0.0)
	var empty: Dictionary = service.request_skill(PLAYER, &"ability.iron_oath")
	assert_true(bool(empty.get("ok", false)), "Iron Oath fires with no targets")
	assert_eq(empty.get("affected_ids", [9] as Array[int]), [] as Array[int])
	assert_almost_eq(float(empty.get("healed_total", -1.0)), 0.0, 0.001)
	assert_almost_eq(float(empty.get("damage_total", -1.0)), 0.0, 0.001)
	assert_eq(_messages(world)[1], "Iron Oath restored 0 health to 0 allies and struck 0 enemies for 0 damage.")


func test_hawkeye_volley_forward_fallback_range_bounds_and_splash() -> void:
	var setup: Array = _nation_world(&"thornwood")
	var world: _StubSkillWorld = setup[0] as _StubSkillWorld
	var service: HeroSkillService = setup[1] as HeroSkillService
	var hero: SkirmishUnitEntity = setup[2] as SkirmishUnitEntity
	hero.rotation.y = 0.0
	var enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 10, Vector3(0.0, 0.0, 8.0))
	var enemy_side: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.archer", 11, Vector3(3.0, 0.0, 8.0))
	var enemy_out: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", 12, Vector3(5.0, 0.0, 8.0))
	var ally: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 13, Vector3(-1.0, 0.0, 8.0))
	var building: _StubBuilding = _spawn_building(world, ENEMY, 14, Vector3(0.0, 0.0, 9.5), 400.0)
	var neutral: _StubBuilding = _StubBuilding.new()
	neutral.setup(15, 0, 80.0)
	world.register_neutral(neutral)
	neutral.global_position = Vector3(0.0, 0.0, 7.5)
	var result: Dictionary = service.request_skill(PLAYER, &"ability.hawkeye_volley")
	assert_true(bool(result.get("ok", false)), "hawkeye accepted: %s" % str(result))
	assert_eq(result.get("impact_point", Vector3.ONE) as Vector3, Vector3(0.0, 0.0, 8.0), "zero target aims 8 m forward")
	assert_eq(result.get("origin", Vector3.ONE) as Vector3, Vector3.ZERO)
	assert_almost_eq(float(result.get("radius", 0.0)), 3.5, 0.001)
	assert_almost_eq(float(result.get("cooldown_remaining", 0.0)), 22.0, 0.001)
	assert_eq(result.get("affected_ids", [] as Array[int]), [10, 11, 14] as Array[int], "enemy units + building in 3.5 m")
	assert_almost_eq(float(result.get("damage_total", 0.0)), 150.0, 0.001, "50 to two units and the building")
	assert_almost_eq(float(result.get("healed_total", -1.0)), 0.0, 0.001)
	assert_almost_eq(_health(enemy), enemy.get_max_health() - 50.0, 0.001)
	assert_almost_eq(_health(enemy_side), enemy_side.get_max_health() - 50.0, 0.001)
	assert_almost_eq(_health(enemy_out), enemy_out.get_max_health(), 0.001, "enemy 5 m from impact untouched")
	assert_almost_eq(_health(ally), ally.get_max_health(), 0.001, "allies are never hit by Hawkeye")
	assert_almost_eq(building.get_health(), 350.0, 0.001, "building inside the blast is struck")
	assert_almost_eq(neutral.get_health(), 80.0, 0.001, "neutrals untouched")
	assert_eq(world.damage_log.size(), 3)
	for entry: Dictionary in world.damage_log:
		assert_almost_eq(float(entry.get("amount", 0.0)), 50.0, 0.001)
		assert_true(entry.get("source") == hero)
	assert_almost_eq(hero.rotation.y, 0.0, 0.001, "hero keeps facing the forward impact")
	assert_eq(_messages(world), ["Hawkeye Volley struck 3 enemies for 150 damage."] as Array[String])
	# Out of range: fails out_of_range, spends no cooldown.
	service.tick(22.05)
	var too_far: Dictionary = service.request_skill(PLAYER, &"ability.hawkeye_volley", Vector3(0.0, 0.0, 20.0))
	assert_false(bool(too_far.get("ok", true)))
	assert_eq(too_far.get("reason", &""), &"out_of_range")
	assert_eq(too_far.get("impact_point", Vector3.ONE) as Vector3, Vector3.ZERO)
	assert_eq(too_far.get("affected_ids", [9] as Array[int]), [] as Array[int])
	assert_almost_eq(float(too_far.get("cooldown_remaining", -1.0)), 0.0, 0.001, "out_of_range spends no cooldown")
	assert_true(bool(service.can_use(PLAYER, &"ability.hawkeye_volley").get("ok", false)))
	var diagonal: Dictionary = service.request_skill(PLAYER, &"ability.hawkeye_volley", Vector3(10.0, 0.0, 10.0))
	assert_eq(diagonal.get("reason", &""), &"out_of_range", "14.14 m diagonal is beyond 14 m")
	# Edge of the map: forward fallback and explicit targets outside bounds fail.
	var edge := Vector3(56.0, 0.0, 0.0)
	hero.global_position = edge
	hero.rotation.y = PI * 0.5
	var edge_forward: Dictionary = service.request_skill(PLAYER, &"ability.hawkeye_volley")
	assert_eq(edge_forward.get("reason", &""), &"out_of_range", "forward 8 m from x=56 leaves bounds")
	var edge_target: Dictionary = service.request_skill(
		PLAYER, &"ability.hawkeye_volley", Vector3(63.0, 0.0, 0.0)
	)
	assert_eq(edge_target.get("reason", &""), &"out_of_range", "explicit out-of-bounds target rejected")
	# Valid aimed cast inside bounds: hero turns toward the impact.
	enemy.get_state().heal(1000.0)
	enemy.global_position = Vector3(50.0, 0.0, 0.0)
	var aimed: Dictionary = service.request_skill(
		PLAYER, &"ability.hawkeye_volley", Vector3(50.0, 0.0, 0.0)
	)
	assert_true(bool(aimed.get("ok", false)), "aimed volley accepted: %s" % str(aimed))
	assert_eq(aimed.get("impact_point", Vector3.ONE) as Vector3, Vector3(50.0, 0.0, 0.0))
	assert_almost_eq(float(aimed.get("damage_total", 0.0)), 50.0, 0.001)
	assert_eq(aimed.get("affected_ids", [] as Array[int]), [10] as Array[int])
	assert_almost_eq(hero.rotation.y, -PI * 0.5, 0.001, "hero faces the impact (-X)")
	# Zero target at a rotated hero aims along that facing.
	service.tick(22.05)
	hero.rotation.y = PI * 0.5
	hero.global_position = Vector3(10.0, 0.0, 0.0)
	enemy.get_state().heal(1000.0)
	enemy.global_position = Vector3(18.0, 0.0, 0.0)
	var rotated: Dictionary = service.request_skill(PLAYER, &"ability.hawkeye_volley")
	assert_true(bool(rotated.get("ok", false)), "%s" % str(rotated))
	var rotated_impact: Vector3 = rotated.get("impact_point", Vector3.ONE) as Vector3
	assert_almost_eq(rotated_impact.x, 18.0, 0.001, "zero target aims 8 m along hero facing (+X)")
	assert_almost_eq(rotated_impact.y, 0.0, 0.001)
	assert_almost_eq(rotated_impact.z, 0.0, 0.001)
	assert_almost_eq(float(rotated.get("damage_total", 0.0)), 50.0, 0.001)


# --- Validation matrix, info entries & reset --------------------------------

func _assert_full_result_shape(result: Dictionary, label: String) -> void:
	var expected_keys: Array[String] = [
		"ok", "reason", "ability_id", "cooldown_remaining", "affected_ids", "healed_total",
		"damage_total", "retinue_ids", "mounted", "impact_point", "origin", "radius",
	]
	assert_eq(result.size(), expected_keys.size(), "%s has exactly the 12 documented keys" % label)
	for key: String in expected_keys:
		assert_true(result.has(key), "%s result has key %s" % [label, key])
	assert_true(result.get("affected_ids") is Array, "%s affected_ids is an Array" % label)
	assert_true(result.get("retinue_ids") is Array, "%s retinue_ids is an Array" % label)
	assert_true(result.get("origin") is Vector3, "%s origin is a Vector3" % label)
	assert_true(result.get("impact_point") is Vector3, "%s impact_point is a Vector3" % label)
	assert_true(result.get("reason") is StringName, "%s reason is a StringName" % label)


func test_reason_matrix_validation_order_and_full_result_shape() -> void:
	var world: _StubSkillWorld = _make_world(&"aurelith", true)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	world.active_players = [1, 2, 3, 4]
	world.eliminated_players = [4]
	_spawn_unit(world, 3, &"unit.militia", 40, Vector3(30.0, 0.0, 30.0))
	var service := HeroSkillService.new()
	service.configure(world)
	# Sanity: full result shape for a success and for a rejection.
	var ok_result: Dictionary = service.request_skill(PLAYER, &"ability.dawn_benediction")
	_assert_full_result_shape(ok_result, "success")
	var on_cd: Dictionary = service.request_skill(PLAYER, &"ability.dawn_benediction")
	_assert_full_result_shape(on_cd, "on_cooldown")
	assert_eq(on_cd.get("reason", &""), &"on_cooldown")
	assert_true(bool(can_use_keys_ok(service.can_use(PLAYER, &"ability.warhorse"))))
	service.tick(40.0)
	# unknown_skill: non-hero ability, unknown id and another nation's skill.
	for skill_id: StringName in [&"ability.rally_cry", &"ability.unknown", &"ability.sandstorm"]:
		var unknown: Dictionary = service.request_skill(PLAYER, skill_id)
		_assert_full_result_shape(unknown, "unknown %s" % String(skill_id))
		assert_false(bool(unknown.get("ok", true)))
		assert_eq(unknown.get("reason", &""), &"unknown_skill", "%s is unknown for an Aurelith hero" % String(skill_id))
		assert_eq(service.can_use(PLAYER, skill_id).get("reason", &""), &"unknown_skill")
	# no_hero: active player without a hero unit (never seen this match).
	var no_hero: Dictionary = service.request_skill(3, &"ability.warhorse")
	assert_eq(no_hero.get("reason", &""), &"no_hero")
	assert_eq(service.can_use(3, &"ability.warhorse").get("reason", &""), &"no_hero")
	# eliminated: inactive player and explicitly eliminated player.
	assert_eq(service.request_skill(9, &"ability.warhorse").get("reason", &""), &"eliminated")
	assert_eq(service.request_skill(4, &"ability.warhorse").get("reason", &""), &"eliminated")
	assert_eq(service.can_use(9, &"ability.warhorse").get("reason", &""), &"eliminated")
	# heroes_disabled.
	world.heroes_enabled = false
	assert_eq(service.request_skill(PLAYER, &"ability.warhorse").get("reason", &""), &"heroes_disabled")
	assert_eq(service.request_skill(9, &"ability.unknown").get("reason", &""), &"heroes_disabled", "heroes_disabled precedes eliminated/unknown")
	world.heroes_enabled = true
	# match_inactive precedes everything.
	world.live = false
	assert_eq(service.request_skill(PLAYER, &"ability.unknown").get("reason", &""), &"match_inactive")
	assert_eq(service.can_use(9, &"ability.unknown").get("reason", &""), &"match_inactive")
	world.live = true
	# hero_dead after the hero falls (seen hero without respawn timer).
	_hurt(hero, 100000.0)
	service.tick(0.1)
	var dead: Dictionary = service.request_skill(PLAYER, &"ability.mend_allies")
	_assert_full_result_shape(dead, "hero_dead")
	assert_eq(dead.get("reason", &""), &"hero_dead")
	assert_eq(service.can_use(PLAYER, &"ability.call_retinue").get("reason", &""), &"hero_dead")
	# Respawn with a fresh hero entity restores usability.
	world.forget_unit(hero.entity_id)
	_spawn_hero(world, PLAYER, world.hero_definitions[PLAYER] as HeroDefinition, 60, Vector3.ZERO)
	assert_true(bool(service.can_use(PLAYER, &"ability.warhorse").get("ok", false)), "respawned hero ready after tick sync")
	# Cooldown is checked before no_targets: spend Call Retinue, then let the
	# eligible soldier die so the skill would have no targets while cooling down.
	var soldier: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 70, Vector3(2.0, 0.0, 0.0))
	assert_true(bool(service.request_skill(PLAYER, &"ability.call_retinue").get("ok", false)))
	soldier.get_state().apply_damage(100000.0)
	service.tick(1.0)
	var cooling: Dictionary = service.request_skill(PLAYER, &"ability.call_retinue")
	assert_eq(cooling.get("reason", &""), &"on_cooldown")
	assert_almost_eq(float(cooling.get("cooldown_remaining", 0.0)), 11.0, 0.001)


func can_use_keys_ok(verdict: Dictionary) -> bool:
	if verdict.size() != 3:
		return false
	return verdict.has("ok") and verdict.has("reason") and verdict.has("cooldown_remaining") \
		and verdict.get("reason") is StringName and verdict.get("ok") is bool \
		and (verdict.get("cooldown_remaining") is float or verdict.get("cooldown_remaining") is int)


func test_hero_skill_info_matrix_per_nation_and_legacy() -> void:
	var expected_by_nation: Dictionary = {
		&"aurelith": &"ability.dawn_benediction",
		&"dunescar": &"ability.sandstorm",
		&"ironvale": &"ability.iron_oath",
		&"thornwood": &"ability.hawkeye_volley",
	}
	for hero_kind: StringName in expected_by_nation.keys():
		var world: _StubSkillWorld = _make_world(hero_kind, true)
		var service := HeroSkillService.new()
		service.configure(world)
		var ids: Array[StringName] = service.get_hero_skill_ids(PLAYER)
		assert_eq(ids.size(), 4, "%s hero has 4 skills" % String(hero_kind))
		assert_eq(ids[3], expected_by_nation[hero_kind] as StringName)
		var info: Array[Dictionary] = service.get_hero_skill_info(PLAYER)
		assert_eq(info.size(), 4)
		assert_eq(info[0].get("ability_id", &""), &"ability.warhorse")
		assert_eq(info[0].get("kind", &""), &"toggle")
		assert_eq(info[0].get("target_type", &""), &"self")
		assert_eq(info[0].get("display_name", &""), "Warhorse")
		assert_false(String(info[0].get("description", "")).strip_edges().is_empty())
		assert_true(bool(info[0].get("ready", false)))
		assert_eq(info[0].get("reason", &"?"), &"")
		assert_almost_eq(float(info[0].get("cooldown", 0.0)), 2.0, 0.001)
		assert_almost_eq(float(info[0].get("cooldown_remaining", -1.0)), 0.0, 0.001)
		assert_almost_eq(float(info[0].get("radius", -1.0)), 0.0, 0.001)
		assert_almost_eq(float(info[0].get("cast_range", -1.0)), 0.0, 0.001)
		assert_eq(info[0].get("icon_key", &""), &"ability.warhorse")
		for index: int in range(1, 4):
			var entry: Dictionary = info[index]
			var expected_keys: Array[String] = [
				"ability_id", "display_name", "description", "kind", "cooldown",
				"cooldown_remaining", "ready", "reason", "radius", "cast_range",
				"target_type", "icon_key",
			]
			assert_eq(entry.size(), expected_keys.size(), "info entry has the 12 documented keys")
			for key: String in expected_keys:
				assert_true(entry.has(key), "info entry has %s" % key)
			assert_eq(entry.get("kind", &""), &"active")
			assert_eq(entry.get("icon_key", &""), entry.get("ability_id", &""))
			assert_false(String(entry.get("display_name", "")).strip_edges().is_empty())
			assert_true(float(entry.get("cooldown", 0.0)) > 0.0)
		# No wounded units and no retinue candidates: active skills report no_targets.
		assert_eq(info[1].get("reason", &""), &"no_targets", "Mend Allies reports no_targets when all full health")
		assert_eq(info[2].get("reason", &""), &"no_targets", "Call Retinue reports no_targets with no soldiers")
		assert_false(bool(info[1].get("ready", true)))
		assert_false(bool(info[2].get("ready", true)))
		var nation_entry: Dictionary = info[3]
		assert_true(bool(nation_entry.get("ready", false)), "nation skill is always ready off cooldown")
		assert_eq(nation_entry.get("reason", &"?"), &"")
	# Legacy hero: universal skills only.
	var legacy_world: _StubSkillWorld = _make_world(&"legacy", true)
	var legacy_service := HeroSkillService.new()
	legacy_service.configure(legacy_world)
	assert_eq(legacy_service.get_hero_skill_ids(PLAYER), [
		&"ability.warhorse", &"ability.mend_allies", &"ability.call_retinue",
	] as Array[StringName])
	assert_eq(legacy_service.get_hero_skill_info(PLAYER).size(), 3)
	assert_eq(legacy_service.request_skill(PLAYER, &"ability.dawn_benediction").get("reason", &""), &"unknown_skill")
	# No hero and no hero definition: empty skill list and info.
	var empty_world := _StubSkillWorld.new()
	empty_world.name = "EmptySkillWorld"
	add_root_node(empty_world)
	empty_world.active_players = [1]
	var empty_service := HeroSkillService.new()
	empty_service.configure(empty_world)
	assert_eq(empty_service.get_hero_skill_ids(1), [] as Array[StringName])
	assert_eq(empty_service.get_hero_skill_info(1), [] as Array[Dictionary])
	assert_eq(empty_service.get_retinue_unit_ids(1), [] as Array[int])
	assert_false(empty_service.is_hero_mounted(1))
	assert_almost_eq(empty_service.get_skill_cooldown_remaining(1, &"ability.warhorse"), 0.0, 0.001)
	# Unconfigured service never crashes: every request is match_inactive.
	var bare := HeroSkillService.new()
	_assert_full_result_shape(bare.request_skill(1, &"ability.warhorse"), "unconfigured")
	assert_eq(bare.request_skill(1, &"ability.warhorse").get("reason", &""), &"match_inactive")
	assert_eq(bare.can_use(1, &"ability.warhorse").get("reason", &""), &"match_inactive")
	bare.tick(1.0)
	bare.reset()
	assert_eq(bare.get_hero_skill_ids(1), [] as Array[StringName])


func test_reset_and_reconfigure_clear_cooldowns_mount_retinue_and_speed() -> void:
	var setup: Array = _nation_world(&"ironvale")
	var world: _StubSkillWorld = setup[0] as _StubSkillWorld
	var service: HeroSkillService = setup[1] as HeroSkillService
	var hero: _MountableUnit = setup[2] as _MountableUnit
	if hero == null:
		return
	_hurt(hero, 60.0)
	var soldier: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", 10, Vector3(2.0, 0.0, 0.0))
	_spawn_unit(world, ENEMY, &"unit.militia", 20, Vector3(1.0, 0.0, 0.0))
	var mount_events: Array[Dictionary] = []
	service.mount_changed.connect(func(player_id: int, mounted: bool) -> void:
		mount_events.append({"player_id": player_id, "mounted": mounted})
	)
	assert_true(bool(service.request_skill(PLAYER, &"ability.warhorse").get("ok", false)))
	assert_true(bool(service.request_skill(PLAYER, &"ability.mend_allies").get("ok", false)))
	assert_true(bool(service.request_skill(PLAYER, &"ability.call_retinue").get("ok", false)))
	assert_true(service.is_hero_mounted(PLAYER))
	assert_eq(service.get_retinue_unit_ids(PLAYER), [10] as Array[int])
	assert_almost_eq(hero.get_move_speed(), hero.definition.move_speed * 1.45, 0.001)
	service.reset()
	assert_false(service.is_hero_mounted(PLAYER), "reset dismounts")
	assert_almost_eq(hero.get_move_speed(), hero.definition.move_speed, 0.001, "reset restores base speed")
	assert_eq(service.get_retinue_unit_ids(PLAYER), [] as Array[int], "reset clears retinue")
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.warhorse"), 0.0, 0.001)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.mend_allies"), 0.0, 0.001)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.call_retinue"), 0.0, 0.001)
	assert_eq(mount_events.size(), 2)
	assert_eq(mount_events[1], {"player_id": PLAYER, "mounted": false}, "reset emits mount_changed(false)")
	# Service remains usable after reset.
	assert_true(bool(service.request_skill(PLAYER, &"ability.warhorse").get("ok", false)))
	assert_true(service.is_hero_mounted(PLAYER))
	# configure() also starts clean and restores a previously mounted hero's speed.
	service.configure(world)
	assert_false(service.is_hero_mounted(PLAYER))
	assert_almost_eq(hero.get_move_speed(), hero.definition.move_speed, 0.001)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.warhorse"), 0.0, 0.001)
	assert_eq(mount_events.size(), 4)
	assert_eq(mount_events[3], {"player_id": PLAYER, "mounted": false})
	# No-op reset when nothing is active.
	service.reset()
	service.reset()
	assert_eq(mount_events.size(), 4)
	# Non-positive/NaN tick deltas are ignored.
	service.tick(0.0)
	service.tick(-1.0)
	service.tick(NAN)
	assert_eq(world.feedback.size(), 4, "no extra feedback from ignored ticks")
