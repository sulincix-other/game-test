class_name HeroSkillService
extends RefCounted
## Authoritative hero skill state for one skirmish world: mount toggle (Warhorse),
## nearby heal (Mend Allies), soldier escort retinue (Call Retinue) and the four
## nation-specific skills. Clients only send an intent via [method request_skill];
## this service validates player/hero liveness, match state, hero skill list and
## cooldown, then applies instant effects (through the world damage pipeline for
## damage), starts cooldowns, emits signals and gives player feedback.
##
## Iteration orders are explicit (sorted player/entity ids, slot index order) so
## replaying identical inputs is deterministic. Mounted speed uses
## [code]set_mount_speed_multiplier[/code] when present; older stubs still toggle.

signal skill_used(payload: Dictionary)
signal mount_changed(player_id: int, mounted: bool)

var _world: Node = null
## ability_id -> AbilityDefinition (the seven hero skills).
var _definitions: Dictionary = {}
## player_id -> { ability_id: remaining cooldown seconds }.
var _cooldowns: Dictionary = {}
## player_id -> true while the hero is mounted.
var _mounted: Dictionary = {}
## player_id -> entity id of the currently living hero.
var _hero_ids: Dictionary = {}
## player_ids that have had a living hero this match (dead vs never-spawned).
var _hero_seen: Dictionary = {}
## Escort roster, formation slots, follow/attack loop for Call Retinue.
var _retinue_controller: HeroRetinueController = HeroRetinueController.new()


## Binds the service to [param world] (a SkirmishWorld or compatible stub). Starts clean.
func configure(world: Node) -> void:
	_world = world
	_definitions = HeroSkillRules.load_skill_definitions()
	_retinue_controller.configure(world)
	reset()


## Clears cooldowns, mount state and retinues (new match / tests). Mounted heroes
## still alive in the world get their normal speed back.
func reset() -> void:
	var mounted_players: Array[int] = _sorted_mounted_players()
	for player_id: int in mounted_players:
		var hero: SkirmishUnitEntity = _get_live_hero(player_id)
		if hero != null:
			_apply_mount_state(hero, 1.0, 1.0)
	_cooldowns.clear()
	_mounted.clear()
	_hero_ids.clear()
	_hero_seen.clear()
	_retinue_controller.reset()
	for player_id: int in mounted_players:
		mount_changed.emit(player_id, false)


## Full-shaped failure result so callers never branch on missing keys.
static func build_failure_result(
	ability_id: StringName, reason: StringName, cooldown_remaining: float = 0.0
) -> Dictionary:
	var affected_ids: Array[int] = []
	var retinue_ids: Array[int] = []
	return {
		"ok": false,
		"reason": reason,
		"ability_id": ability_id,
		"cooldown_remaining": _sanitize_cooldown(cooldown_remaining),
		"affected_ids": affected_ids,
		"healed_total": 0.0,
		"damage_total": 0.0,
		"retinue_ids": retinue_ids,
		"mounted": false,
		"impact_point": Vector3.ZERO,
		"origin": Vector3.ZERO,
		"radius": 0.0,
	}


static func _sanitize_cooldown(value: float) -> float:
	if not is_finite(value) or value <= 0.0:
		return 0.0
	return value


static func _empty_int_array() -> Array[int]:
	var empty: Array[int] = []
	return empty


# --- Queries ----------------------------------------------------------------

## Skill ids available to [param player_id]'s hero in HUD order ([] without a known hero).
func get_hero_skill_ids(player_id: int) -> Array[StringName]:
	var hero: SkirmishUnitEntity = _get_live_hero(player_id)
	if hero != null:
		_hero_seen[player_id] = true
		if not _hero_ids.has(player_id) and not _cooldowns.has(player_id) \
				and not _retinue_controller.has_retinue(player_id) and not _mounted.has(player_id):
			_hero_ids[player_id] = hero.entity_id
	var hero_id: StringName = _resolve_hero_id(player_id, hero)
	if hero_id == &"":
		if hero == null:
			return []
		var universal: Array[StringName] = []
		for skill_id: StringName in HeroSkillRules.UNIVERSAL_SKILL_IDS:
			universal.append(skill_id)
		return universal
	return HeroSkillRules.get_skill_ids_for_hero(hero_id)


## Ordered HUD entries for [param player_id]'s hero skills. See docs for keys.
func get_hero_skill_info(player_id: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for skill_id: StringName in get_hero_skill_ids(player_id):
		var definition: AbilityDefinition = _get_definition(skill_id)
		var verdict: Dictionary = can_use(player_id, skill_id)
		var remaining: float = get_skill_cooldown_remaining(player_id, skill_id)
		entries.append({
			"ability_id": skill_id,
			"display_name": definition.display_name if definition != null else String(skill_id),
			"description": definition.description if definition != null else "",
			"kind": HeroSkillRules.get_skill_kind(definition),
			"cooldown": definition.cooldown if definition != null else 0.0,
			"cooldown_remaining": remaining,
			"ready": bool(verdict.get("ok", false)),
			"reason": StringName(verdict.get("reason", HeroSkillRules.REASON_UNKNOWN_SKILL)),
			"radius": definition.radius if definition != null else 0.0,
			"cast_range": definition.cast_range if definition != null else 0.0,
			"target_type": definition.target_type if definition != null else &"self",
			"icon_key": skill_id,
		})
	return entries


## Validates whether [param player_id] may use [param ability_id] right now.
## Returns `{ok: bool, reason: StringName, cooldown_remaining: float}`.
func can_use(player_id: int, ability_id: StringName) -> Dictionary:
	var evaluation: Dictionary = _evaluate_use(player_id, ability_id)
	return {
		"ok": bool(evaluation.get("ok", false)),
		"reason": StringName(evaluation.get("reason", HeroSkillRules.REASON_UNKNOWN_SKILL)),
		"cooldown_remaining": _sanitize_cooldown(float(evaluation.get("cooldown_remaining", 0.0))),
	}


## Remaining cooldown seconds of [param ability_id] for [param player_id] (0 when ready).
func get_skill_cooldown_remaining(player_id: int, ability_id: StringName) -> float:
	var bucket: Dictionary = _cooldowns.get(player_id, {}) as Dictionary
	if not bucket.has(ability_id):
		return 0.0
	return HeroSkillRules.clamp_cooldown(float(bucket[ability_id]))


## True while [param player_id]'s hero is mounted.
func is_hero_mounted(player_id: int) -> bool:
	return _mounted.has(player_id)


## Entity ids currently escorting [param player_id]'s hero, in slot order.
func get_retinue_unit_ids(player_id: int) -> Array[int]:
	return _retinue_controller.get_unit_ids(player_id)


# --- Requests ---------------------------------------------------------------

## Validates and resolves one hero skill use for [param player_id].
## [param target_position] is the world-space ground aim (Hawkeye Volley; zero
## falls back to 8 m ahead of the hero). [param aim_direction] is accepted for
## controller parity and currently unused by the instant effects.
func request_skill(
	player_id: int,
	ability_id: StringName,
	target_position: Vector3 = Vector3.ZERO,
	aim_direction: Vector3 = Vector3.ZERO
) -> Dictionary:
	var evaluation: Dictionary = _evaluate_use(player_id, ability_id)
	var definition: AbilityDefinition = evaluation.get("definition") as AbilityDefinition
	var hero: SkirmishUnitEntity = evaluation.get("hero") as SkirmishUnitEntity
	if not bool(evaluation.get("ok", false)):
		var failure: Dictionary = build_failure_result(
			ability_id,
			StringName(evaluation.get("reason", HeroSkillRules.REASON_UNKNOWN_SKILL)),
			float(evaluation.get("cooldown_remaining", 0.0))
		)
		_fill_context(failure, player_id, hero, definition)
		return failure
	if definition == null or hero == null:
		return build_failure_result(ability_id, HeroSkillRules.REASON_UNKNOWN_SKILL)
	match definition.effect_id:
		HeroSkillRules.EFFECT_MOUNT:
			return _use_warhorse(player_id, hero, definition, ability_id)
		HeroSkillRules.EFFECT_RETINUE:
			return _use_call_retinue(player_id, hero, definition, ability_id)
		HeroSkillRules.EFFECT_HEAL:
			return _use_heal_burst(player_id, hero, definition, ability_id, true)
		HeroSkillRules.EFFECT_BENEDICTION:
			return _use_heal_burst(player_id, hero, definition, ability_id, false)
		HeroSkillRules.EFFECT_SANDSTORM:
			return _use_damage_burst(player_id, hero, definition, ability_id, definition.radius, false)
		HeroSkillRules.EFFECT_IRON_OATH:
			return _use_iron_oath(player_id, hero, definition, ability_id)
		HeroSkillRules.EFFECT_HAWKEYE_VOLLEY:
			return _use_hawkeye_volley(player_id, hero, definition, ability_id, target_position)
	return build_failure_result(ability_id, HeroSkillRules.REASON_UNKNOWN_SKILL)


# --- Tick -------------------------------------------------------------------

## Advances cooldowns by [param delta], syncs hero liveness (clearing mount and
## retinue on hero death; resetting cooldowns on respawn) and drives retinues.
func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_advance_cooldowns(delta)
	if _world == null or not is_instance_valid(_world):
		return
	_sync_hero_states()
	_retinue_controller.tick(delta)


# --- Skill effects ----------------------------------------------------------

func _use_warhorse(
	player_id: int, hero: SkirmishUnitEntity, definition: AbilityDefinition, ability_id: StringName
) -> Dictionary:
	var mounted: bool = not is_hero_mounted(player_id)
	var multiplier: float = (
		HeroSkillRules.resolve_mount_multiplier(definition) if mounted else 1.0
	)
	var damage_taken: float = (
		HeroSkillRules.resolve_mount_damage_taken_multiplier(definition) if mounted else 1.0
	)
	_apply_mount_state(hero, multiplier, damage_taken)
	if mounted:
		_mounted[player_id] = true
	else:
		_mounted.erase(player_id)
	_start_cooldown(player_id, ability_id, definition.cooldown)
	var origin: Vector3 = hero.global_position
	var result: Dictionary = _success_result(player_id, hero, definition, ability_id)
	result["mounted"] = mounted
	result["impact_point"] = origin
	mount_changed.emit(player_id, mounted)
	_emit_feedback(player_id, "Warhorse mounted." if mounted else "Dismounted.", false)
	_emit_skill_used(player_id, hero, result)
	return result


## Heals every living owned unit (hero included) within the ability radius.
## With [param require_wounded] the skill fails `no_targets` (no cooldown) when
## nobody in radius is missing health (Mend Allies); otherwise it always fires.
func _use_heal_burst(
	player_id: int,
	hero: SkirmishUnitEntity,
	definition: AbilityDefinition,
	ability_id: StringName,
	require_wounded: bool
) -> Dictionary:
	var origin: Vector3 = hero.global_position
	var radius: float = maxf(definition.radius, 0.0)
	var healed: Dictionary = _heal_owned_in_radius(
		player_id, origin, radius, definition.heal_per_tick
	)
	var heal_ids: Array[int] = healed.get("ids", _empty_int_array()) as Array[int]
	var healed_total: float = float(healed.get("total", 0.0))
	if require_wounded and heal_ids.is_empty():
		var failure: Dictionary = build_failure_result(ability_id, HeroSkillRules.REASON_NO_TARGETS)
		_fill_context(failure, player_id, hero, definition)
		return failure
	_start_cooldown(player_id, ability_id, definition.cooldown)
	var result: Dictionary = _success_result(player_id, hero, definition, ability_id)
	result["affected_ids"] = heal_ids
	result["healed_total"] = healed_total
	result["impact_point"] = origin
	_emit_feedback(
		player_id,
		"%s restored %s health to %d units." % [
			definition.display_name,
			HeroSkillRules.format_amount(healed_total),
			heal_ids.size(),
		],
		false
	)
	_emit_skill_used(player_id, hero, result)
	return result


## Damages every hostile unit ([param include_buildings] adds hostile buildings)
## within [param radius] of [param center] through the world damage pipeline.
## [param feedback_text] non-empty overrides the default damage summary.
func _use_damage_burst(
	player_id: int,
	hero: SkirmishUnitEntity,
	definition: AbilityDefinition,
	ability_id: StringName,
	radius: float,
	include_buildings: bool,
	center: Vector3 = Vector3.INF,
	feedback_text: String = ""
) -> Dictionary:
	var origin: Vector3 = hero.global_position
	var impact: Vector3 = center if center != Vector3.INF else origin
	var damaged: Dictionary = _damage_hostiles_in_radius(
		player_id, hero, impact, radius, definition.damage_per_tick, include_buildings
	)
	var damage_ids: Array[int] = damaged.get("ids", _empty_int_array()) as Array[int]
	var damage_total: float = float(damaged.get("total", 0.0))
	_start_cooldown(player_id, ability_id, definition.cooldown)
	var result: Dictionary = _success_result(player_id, hero, definition, ability_id)
	result["affected_ids"] = damage_ids
	result["damage_total"] = damage_total
	result["impact_point"] = impact
	var message: String = feedback_text
	if message.is_empty():
		message = "%s struck %d enemies for %s damage." % [
			definition.display_name,
			damage_ids.size(),
			HeroSkillRules.format_amount(damage_total),
		]
	if not message.is_empty():
		_emit_feedback(player_id, message, false)
	_emit_skill_used(player_id, hero, result)
	return result


## Iron Oath: heals owned units in `radius` AND damages enemy units in
## `secondary_radius` (falls back to `radius` when unset), one shared cooldown.
func _use_iron_oath(
	player_id: int, hero: SkirmishUnitEntity, definition: AbilityDefinition, ability_id: StringName
) -> Dictionary:
	var origin: Vector3 = hero.global_position
	var healed: Dictionary = _heal_owned_in_radius(
		player_id, origin, maxf(definition.radius, 0.0), definition.heal_per_tick
	)
	var heal_ids: Array[int] = healed.get("ids", _empty_int_array()) as Array[int]
	var healed_total: float = float(healed.get("total", 0.0))
	var enemy_radius: float = definition.secondary_radius
	if not is_finite(enemy_radius) or enemy_radius <= 0.0:
		enemy_radius = definition.radius
	var damaged: Dictionary = _damage_hostiles_in_radius(
		player_id, hero, origin, maxf(enemy_radius, 0.0), definition.damage_per_tick, false
	)
	var damage_ids: Array[int] = damaged.get("ids", _empty_int_array()) as Array[int]
	var damage_total: float = float(damaged.get("total", 0.0))
	_start_cooldown(player_id, ability_id, definition.cooldown)
	var affected: Array[int] = []
	affected.append_array(heal_ids)
	affected.append_array(damage_ids)
	affected.sort()
	var result: Dictionary = _success_result(player_id, hero, definition, ability_id)
	result["affected_ids"] = affected
	result["healed_total"] = healed_total
	result["damage_total"] = damage_total
	result["impact_point"] = origin
	_emit_feedback(
		player_id,
		"Iron Oath restored %s health to %d allies and struck %d enemies for %s damage." % [
			HeroSkillRules.format_amount(healed_total),
			heal_ids.size(),
			damage_ids.size(),
			HeroSkillRules.format_amount(damage_total),
		],
		false
	)
	_emit_skill_used(player_id, hero, result)
	return result


## Hawkeye Volley: aimed ground strike. Zero [param target_position] aims 8 m
## along the hero's facing; out-of-range/out-of-bounds fails `out_of_range`
## without spending cooldown. Hits hostile units and buildings in `radius`.
func _use_hawkeye_volley(
	player_id: int,
	hero: SkirmishUnitEntity,
	definition: AbilityDefinition,
	ability_id: StringName,
	target_position: Vector3
) -> Dictionary:
	var origin: Vector3 = hero.global_position
	var bounds: Rect2 = _get_bounds()
	var resolved: Dictionary = HeroSkillRules.resolve_ground_target(
		origin, hero.rotation.y, target_position, definition.cast_range, bounds
	)
	if not bool(resolved.get("ok", false)):
		var failure: Dictionary = build_failure_result(ability_id, HeroSkillRules.REASON_OUT_OF_RANGE)
		_fill_context(failure, player_id, hero, definition)
		return failure
	var impact: Vector3 = resolved.get("impact_point", origin) as Vector3
	var facing: Vector3 = impact - origin
	if HeroSkillRules.planar_distance(origin, impact) > HeroSkillRules.EPSILON:
		hero.rotation.y = SkirmishHeroRules.get_facing_yaw(facing)
	var result: Dictionary = _use_damage_burst(
		player_id, hero, definition, ability_id, maxf(definition.radius, 0.0), true,
		impact, ""
	)
	result["impact_point"] = impact
	return result


## Call Retinue: rallies up to RETINUE_MAX_UNITS eligible owned combat units
## within `radius` into deterministic slots around the hero and issues their
## first follow orders immediately. Replaces any previous retinue of the player.
func _use_call_retinue(
	player_id: int, hero: SkirmishUnitEntity, definition: AbilityDefinition, ability_id: StringName
) -> Dictionary:
	var origin: Vector3 = hero.global_position
	var radius: float = maxf(definition.radius, 0.0)
	var candidates: Array[Dictionary] = []
	for unit: SkirmishUnitEntity in _collect_owned_units_sorted(player_id):
		if unit == hero or _is_hero_unit(unit):
			continue
		if not HeroSkillRules.is_retinue_eligible(
			unit.is_alive(), unit.is_worker(), unit.is_naval(), false, unit.get_attack_damage()
		):
			continue
		candidates.append({"entity_id": unit.entity_id, "position": unit.global_position})
	var selected: Array[int] = HeroSkillRules.select_retinue_candidates(
		candidates, origin, radius, HeroSkillRules.RETINUE_MAX_UNITS
	)
	if selected.is_empty():
		var failure: Dictionary = build_failure_result(ability_id, HeroSkillRules.REASON_NO_TARGETS)
		_fill_context(failure, player_id, hero, definition)
		return failure
	_retinue_controller.begin(player_id, hero, selected)
	_start_cooldown(player_id, ability_id, definition.cooldown)
	var retinue_ids: Array[int] = selected.duplicate()
	var result: Dictionary = _success_result(player_id, hero, definition, ability_id)
	result["retinue_ids"] = retinue_ids
	result["impact_point"] = origin
	_emit_feedback(
		player_id, "%d soldiers fell in beside your hero." % retinue_ids.size(), false
	)
	_emit_skill_used(player_id, hero, result)
	return result


# --- Validation & results ---------------------------------------------------

func _get_definition(ability_id: StringName) -> AbilityDefinition:
	if _definitions.is_empty():
		_definitions = HeroSkillRules.load_skill_definitions()
	return _definitions.get(ability_id) as AbilityDefinition


## Shared validation for [method can_use] and [method request_skill].
## Returns `{ok, reason, cooldown_remaining, hero, definition}`.
func _evaluate_use(player_id: int, ability_id: StringName) -> Dictionary:
	if not _is_match_live():
		return _evaluation(false, HeroSkillRules.REASON_MATCH_INACTIVE, 0.0, null, null)
	if not _is_heroes_enabled():
		return _evaluation(false, HeroSkillRules.REASON_HEROES_DISABLED, 0.0, null, null)
	if not _is_player_active(player_id) or _is_player_eliminated(player_id):
		return _evaluation(false, HeroSkillRules.REASON_ELIMINATED, 0.0, null, null)
	if not HeroSkillRules.is_hero_skill(ability_id):
		return _evaluation(false, HeroSkillRules.REASON_UNKNOWN_SKILL, 0.0, null, null)
	var hero: SkirmishUnitEntity = _get_live_hero(player_id)
	var hero_id: StringName = _resolve_hero_id(player_id, hero)
	var allowed: Array[StringName] = (
		HeroSkillRules.get_skill_ids_for_hero(hero_id) if hero_id != &""
		else HeroSkillRules.UNIVERSAL_SKILL_IDS
	)
	if not allowed.has(ability_id):
		return _evaluation(false, HeroSkillRules.REASON_UNKNOWN_SKILL, 0.0, hero, null)
	var definition: AbilityDefinition = _get_definition(ability_id)
	if definition == null:
		return _evaluation(false, HeroSkillRules.REASON_UNKNOWN_SKILL, 0.0, hero, null)
	if hero == null or not hero.is_alive():
		var reason: StringName = _missing_hero_reason(player_id)
		return _evaluation(false, reason, 0.0, hero, definition)
	_note_live_hero(player_id, hero)
	var remaining: float = get_skill_cooldown_remaining(player_id, ability_id)
	if not HeroSkillRules.is_ready(remaining):
		return _evaluation(false, HeroSkillRules.REASON_ON_COOLDOWN, remaining, hero, definition)
	if not _has_skill_targets(player_id, hero, definition):
		return _evaluation(false, HeroSkillRules.REASON_NO_TARGETS, remaining, hero, definition)
	return _evaluation(true, HeroSkillRules.REASON_OK, remaining, hero, definition)


## True when [param definition] has a valid target right now: Mend Allies needs
## a wounded owned unit in radius, Call Retinue needs an eligible owned unit in
## radius; every other skill always has a valid target.
func _has_skill_targets(
	player_id: int, hero: SkirmishUnitEntity, definition: AbilityDefinition
) -> bool:
	if definition.effect_id == HeroSkillRules.EFFECT_HEAL:
		var origin: Vector3 = hero.global_position
		var radius: float = maxf(definition.radius, 0.0)
		for unit: SkirmishUnitEntity in _collect_owned_units_sorted(player_id):
			if not HeroSkillRules.is_in_radius(origin, unit.global_position, radius):
				continue
			var state: UnitState = unit.get_state()
			if state != null and state.is_alive() \
					and state.get_max_health() - state.get_current_health() > HeroSkillRules.EPSILON:
				return true
		return false
	if definition.effect_id == HeroSkillRules.EFFECT_RETINUE:
		var origin: Vector3 = hero.global_position
		var radius: float = maxf(definition.radius, 0.0)
		for unit: SkirmishUnitEntity in _collect_owned_units_sorted(player_id):
			if unit == hero or _is_hero_unit(unit):
				continue
			if not HeroSkillRules.is_retinue_eligible(
				unit.is_alive(), unit.is_worker(), unit.is_naval(), false, unit.get_attack_damage()
			):
				continue
			if HeroSkillRules.is_in_radius(origin, unit.global_position, radius):
				return true
		return false
	return true


func _evaluation(
	ok: bool,
	reason: StringName,
	cooldown_remaining: float,
	hero: SkirmishUnitEntity,
	definition: AbilityDefinition
) -> Dictionary:
	return {
		"ok": ok,
		"reason": reason,
		"cooldown_remaining": cooldown_remaining,
		"hero": hero,
		"definition": definition,
	}


## Distinguishes a fallen hero (`hero_dead`) from one that never spawned (`no_hero`).
func _missing_hero_reason(player_id: int) -> StringName:
	if _hero_seen.has(player_id):
		return HeroSkillRules.REASON_HERO_DEAD
	if _world != null and is_instance_valid(_world) \
			and _world.has_method("get_hero_respawn_remaining"):
		var remaining: float = float(_world.call("get_hero_respawn_remaining", player_id))
		if is_finite(remaining) and remaining > 0.0:
			return HeroSkillRules.REASON_HERO_DEAD
	return HeroSkillRules.REASON_NO_HERO


func _success_result(
	player_id: int, hero: SkirmishUnitEntity, definition: AbilityDefinition, ability_id: StringName
) -> Dictionary:
	var result: Dictionary = build_failure_result(ability_id, HeroSkillRules.REASON_OK, definition.cooldown)
	result["ok"] = true
	_fill_context(result, player_id, hero, definition)
	return result


## Fills contextual keys (origin, radius, mounted, retinue_ids) on [param result].
func _fill_context(
	result: Dictionary, player_id: int, hero: SkirmishUnitEntity, definition: AbilityDefinition
) -> void:
	if hero != null and is_instance_valid(hero):
		result["origin"] = hero.global_position
	if definition != null:
		result["radius"] = maxf(definition.radius, 0.0)
	result["mounted"] = is_hero_mounted(player_id)
	result["retinue_ids"] = get_retinue_unit_ids(player_id)


func _start_cooldown(player_id: int, ability_id: StringName, seconds: float) -> void:
	var safe_seconds: float = _sanitize_cooldown(seconds)
	if safe_seconds <= 0.0:
		return
	var bucket: Dictionary = _cooldowns.get(player_id, {}) as Dictionary
	bucket[ability_id] = safe_seconds
	_cooldowns[player_id] = bucket


func _advance_cooldowns(delta: float) -> void:
	for raw_player: Variant in _cooldowns.keys():
		var player_id: int = int(raw_player)
		var bucket: Dictionary = _cooldowns[raw_player] as Dictionary
		for raw_ability: Variant in bucket.keys():
			var ability_id: StringName = StringName(raw_ability)
			var next: float = HeroSkillRules.roll_cooldown(float(bucket[raw_ability]), delta)
			if next <= 0.0:
				bucket.erase(raw_ability)
			else:
				bucket[raw_ability] = next
		if bucket.is_empty():
			_cooldowns.erase(player_id)


func _emit_skill_used(
	player_id: int, hero: SkirmishUnitEntity, result: Dictionary
) -> void:
	skill_used.emit({
		"player_id": player_id,
		"hero_entity_id": hero.entity_id,
		"ability_id": result.get("ability_id", &"") as StringName,
		"origin": result.get("origin", Vector3.ZERO) as Vector3,
		"radius": float(result.get("radius", 0.0)),
		"affected_ids": (result.get("affected_ids", _empty_int_array()) as Array).duplicate(),
		"healed_total": float(result.get("healed_total", 0.0)),
		"damage_total": float(result.get("damage_total", 0.0)),
		"mounted": bool(result.get("mounted", false)),
		"impact_point": result.get("impact_point", Vector3.ZERO) as Vector3,
	})


func _emit_feedback(player_id: int, message: String, is_error: bool) -> void:
	if _world == null or not is_instance_valid(_world):
		return
	if _world.has_method("_emit_feedback"):
		_world.call("_emit_feedback", player_id, message, is_error)


func _apply_mount_state(
	hero: SkirmishUnitEntity, speed_multiplier: float, damage_taken_multiplier: float
) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_method("set_mount_speed_multiplier"):
		hero.call("set_mount_speed_multiplier", speed_multiplier)
	if hero.has_method("set_mount_damage_taken_multiplier"):
		hero.call("set_mount_damage_taken_multiplier", damage_taken_multiplier)


# --- Hero liveness sync -----------------------------------------------------

## Detects hero death/absence (clears mount + retinue) and respawn/id changes
## (resets that player's cooldowns and runtime state).
func _sync_hero_states() -> void:
	var tracked: Array[int] = _sorted_int_keys(_hero_ids.keys())
	for player_id: int in _sorted_int_keys(_mounted.keys()):
		if not tracked.has(player_id):
			tracked.append(player_id)
	for player_id: int in _sorted_int_keys(_hero_seen.keys()):
		if not tracked.has(player_id):
			tracked.append(player_id)
	tracked.sort()
	for player_id: int in tracked:
		var hero: SkirmishUnitEntity = _get_live_hero(player_id)
		if hero == null:
			if _mounted.has(player_id):
				_clear_mount(player_id, null, true)
			_retinue_controller.clear_player(player_id)
			_hero_ids.erase(player_id)
			continue
		_note_live_hero(player_id, hero)


## Records [param hero] as [param player_id]'s living hero. A new entity id
## (first sighting after a respawn, or a different hero) resets that player's
## cooldowns, retinue and mount state; the same id only updates the seen flag.
func _note_live_hero(player_id: int, hero: SkirmishUnitEntity) -> void:
	_hero_seen[player_id] = true
	var known_id: int = int(_hero_ids.get(player_id, 0))
	if known_id == hero.entity_id:
		return
	if known_id != 0 or _cooldowns.has(player_id) or _retinue_controller.has_retinue(player_id) \
			or _mounted.has(player_id):
		_reset_player_run_state(player_id)
		if _mounted.has(player_id):
			_mounted.erase(player_id)
			mount_changed.emit(player_id, false)
	_hero_ids[player_id] = hero.entity_id


## Clears cooldowns and retinue for [param player_id] (respawn / new hero entity).
func _reset_player_run_state(player_id: int) -> void:
	_cooldowns.erase(player_id)
	_retinue_controller.clear_player(player_id)


## Dismounts [param player_id]: restores normal speed on [param hero] when valid,
## clears the flag and emits [signal mount_changed] when it was mounted.
func _clear_mount(player_id: int, hero: SkirmishUnitEntity, emit_signal_now: bool) -> void:
	if not _mounted.has(player_id):
		return
	_mounted.erase(player_id)
	if hero != null and is_instance_valid(hero):
		_apply_mount_state(hero, 1.0, 1.0)
	if emit_signal_now:
		mount_changed.emit(player_id, false)


# --- World accessors --------------------------------------------------------

func _is_match_live() -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("is_match_live"):
		return bool(_world.call("is_match_live"))
	if _world.has_method("is_match_started") and _world.has_method("is_match_over"):
		return bool(_world.call("is_match_started")) and not bool(_world.call("is_match_over"))
	return false


func _is_heroes_enabled() -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("is_heroes_enabled"):
		return bool(_world.call("is_heroes_enabled"))
	return false


func _is_player_active(player_id: int) -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("is_active_player"):
		return bool(_world.call("is_active_player", player_id))
	return true


func _is_player_eliminated(player_id: int) -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("is_player_eliminated"):
		return bool(_world.call("is_player_eliminated", player_id))
	return false


func _get_bounds() -> Rect2:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_bounds"):
		return Rect2()
	return _world.call("get_bounds") as Rect2


func _is_auto_attack_enabled() -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("is_auto_attack_enabled"):
		return bool(_world.call("is_auto_attack_enabled"))
	return false


func _get_live_hero(player_id: int) -> SkirmishUnitEntity:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_unit"):
		return null
	var raw: Variant = _world.call("get_hero_unit", player_id)
	if not (raw is SkirmishUnitEntity):
		return null
	var unit: SkirmishUnitEntity = raw as SkirmishUnitEntity
	if not is_instance_valid(unit) or not unit.is_alive() or unit.owner_player_id != player_id:
		return null
	if not _is_hero_unit(unit):
		return null
	return unit


func _is_hero_unit(unit: SkirmishUnitEntity) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if _world != null and is_instance_valid(_world) and _world.has_method("is_hero_unit"):
		return bool(_world.call("is_hero_unit", unit))
	return unit.has_meta(&"is_hero") and bool(unit.get_meta(&"is_hero"))


## Hero definition id of [param player_id]'s hero (hero meta or world definition).
func _resolve_hero_id(player_id: int, hero: SkirmishUnitEntity) -> StringName:
	if _world != null and is_instance_valid(_world) \
			and _world.has_method("get_player_hero_definition"):
		var raw_def: Variant = _world.call("get_player_hero_definition", player_id)
		if raw_def is HeroDefinition and (raw_def as HeroDefinition).hero_id != &"":
			return (raw_def as HeroDefinition).hero_id
	if hero != null and is_instance_valid(hero):
		var raw_meta: Variant = hero.get_meta(&"hero_id", &"")
		if raw_meta is StringName:
			return raw_meta as StringName
		if raw_meta is String:
			return StringName(raw_meta)
	return &""


func _get_entity(entity_id: int) -> Node3D:
	if _world == null or not is_instance_valid(_world) or entity_id <= 0:
		return null
	if _world.has_method("get_entity_by_id"):
		var raw: Variant = _world.call("get_entity_by_id", entity_id)
		if raw is Node3D and is_instance_valid(raw as Node3D):
			return raw as Node3D
	return null


func _get_unit_by_id(entity_id: int) -> SkirmishUnitEntity:
	if _world == null or not is_instance_valid(_world) or entity_id <= 0:
		return null
	if _world.has_method("get_unit_by_id"):
		var raw: Variant = _world.call("get_unit_by_id", entity_id)
		if raw is SkirmishUnitEntity and is_instance_valid(raw as SkirmishUnitEntity):
			return raw as SkirmishUnitEntity
	return null


func _get_entity_id(entity: Node3D) -> int:
	if entity == null or not is_instance_valid(entity):
		return 0
	var raw_id: Variant = entity.get("entity_id")
	if raw_id is int:
		return raw_id as int
	if raw_id is float:
		return int(raw_id)
	return 0


# --- Collections & targeting ------------------------------------------------

## Owned living units of [param player_id] sorted by entity id (deterministic).
func _collect_owned_units_sorted(player_id: int) -> Array[SkirmishUnitEntity]:
	var units: Array[SkirmishUnitEntity] = []
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_units"):
		return units
	for raw: Variant in _world.call("get_units", player_id) as Array:
		if raw is SkirmishUnitEntity and is_instance_valid(raw as SkirmishUnitEntity):
			var unit: SkirmishUnitEntity = raw as SkirmishUnitEntity
			if unit.is_alive() and unit.owner_player_id == player_id:
				units.append(unit)
	units.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
		return a.entity_id < b.entity_id
	)
	return units


## Hostile player ids for [param player_id], sorted ascending.
func _collect_hostile_player_ids(player_id: int) -> Array[int]:
	var ids: Array[int] = []
	if _world == null or not is_instance_valid(_world):
		return ids
	if _world.has_method("get_hostile_player_ids"):
		for raw: Variant in _world.call("get_hostile_player_ids", player_id) as Array:
			var hostile_id: int = int(raw)
			if hostile_id > 0 and hostile_id != player_id and not ids.has(hostile_id):
				ids.append(hostile_id)
	elif _world.has_method("get_active_player_ids"):
		for raw: Variant in _world.call("get_active_player_ids", player_id) as Array:
			var other_id: int = int(raw)
			if other_id <= 0 or other_id == player_id or ids.has(other_id):
				continue
			if _world.has_method("is_hostile") \
					and not bool(_world.call("is_hostile", player_id, other_id)):
				continue
			ids.append(other_id)
	ids.sort()
	return ids


## Hostile living units (enemy-owned, never neutral animals) sorted by entity id.
func _collect_hostile_units_sorted(player_id: int) -> Array[SkirmishUnitEntity]:
	var units: Array[SkirmishUnitEntity] = []
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_units"):
		return units
	for hostile_id: int in _collect_hostile_player_ids(player_id):
		for raw: Variant in _world.call("get_units", hostile_id) as Array:
			if not (raw is SkirmishUnitEntity) or not is_instance_valid(raw as SkirmishUnitEntity):
				continue
			var unit: SkirmishUnitEntity = raw as SkirmishUnitEntity
			if unit.owner_player_id == hostile_id and unit.is_alive() \
					and _is_valid_hostile_target(player_id, unit) and not units.has(unit):
				units.append(unit)
	units.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
		return a.entity_id < b.entity_id
	)
	return units


## Hostile living buildings sorted by entity id ([] when world has no get_buildings).
func _collect_hostile_buildings_sorted(player_id: int) -> Array[Node3D]:
	var buildings: Array[Node3D] = []
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_buildings"):
		return buildings
	for hostile_id: int in _collect_hostile_player_ids(player_id):
		for raw: Variant in _world.call("get_buildings", hostile_id) as Array:
			if not (raw is Node3D) or not is_instance_valid(raw as Node3D):
				continue
			var building: Node3D = raw as Node3D
			if int(building.get("owner_player_id")) == hostile_id and _is_valid_hostile_target(player_id, building) \
					and not buildings.has(building):
				buildings.append(building)
	buildings.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return _get_entity_id(a) < _get_entity_id(b)
	)
	return buildings


## True when [param entity] is a living, enemy-owned unit/building for [param player_id].
func _is_valid_hostile_target(player_id: int, entity: Node3D) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if not (entity is SkirmishUnitEntity) and not entity.has_method("get_state"):
		return false
	if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
		return false
	if _world != null and is_instance_valid(_world) \
			and _world.has_method("_is_enemy_attack_target"):
		return bool(_world.call("_is_enemy_attack_target", entity, player_id))
	var raw_owner: Variant = entity.get("owner_player_id")
	if raw_owner == null or int(raw_owner) <= 0 or int(raw_owner) == player_id:
		return false
	return true


# --- Effect helpers ---------------------------------------------------------

## Heals living owned units of [param player_id] within [param radius] of
## [param origin] (hero included) that are missing health. Returns
## `{ids: Array[int], total: float}` with ids sorted ascending; full-health
## units are skipped.
func _heal_owned_in_radius(
	player_id: int, origin: Vector3, radius: float, amount: float
) -> Dictionary:
	var ids: Array[int] = []
	var total: float = 0.0
	if not is_finite(amount) or amount <= 0.0:
		return {"ids": ids, "total": total}
	for unit: SkirmishUnitEntity in _collect_owned_units_sorted(player_id):
		if not HeroSkillRules.is_in_radius(origin, unit.global_position, radius):
			continue
		var state: UnitState = unit.get_state()
		if state == null or not state.is_alive():
			continue
		var before: float = state.get_current_health()
		if state.get_max_health() - before <= HeroSkillRules.EPSILON:
			continue
		state.heal(amount)
		var gained: float = state.get_current_health() - before
		if gained <= HeroSkillRules.EPSILON:
			continue
		ids.append(unit.entity_id)
		total += gained
	return {"ids": ids, "total": total}


## Damages hostile units (plus buildings when [param include_buildings]) within
## [param radius] of [param center] through `world._apply_damage_to_entity`.
## Returns `{ids: Array[int], total: float}` with ids sorted ascending; total is
## the health actually removed (armour/nation multipliers included).
func _damage_hostiles_in_radius(
	player_id: int,
	hero: SkirmishUnitEntity,
	center: Vector3,
	radius: float,
	amount: float,
	include_buildings: bool
) -> Dictionary:
	var ids: Array[int] = []
	var total: float = 0.0
	if not is_finite(amount) or amount <= 0.0:
		return {"ids": ids, "total": total}
	var targets: Array[Node3D] = []
	for unit: SkirmishUnitEntity in _collect_hostile_units_sorted(player_id):
		targets.append(unit)
	if include_buildings:
		for building: Node3D in _collect_hostile_buildings_sorted(player_id):
			targets.append(building)
	targets.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return _get_entity_id(a) < _get_entity_id(b)
	)
	for target: Node3D in targets:
		if not is_instance_valid(target):
			continue
		if not HeroSkillRules.is_in_radius(center, target.global_position, radius):
			continue
		var entity_id: int = _get_entity_id(target)
		if entity_id <= 0 or not _is_valid_hostile_target(player_id, target):
			continue
		var before: float = _read_health(target)
		if not _apply_damage(target, amount, hero):
			continue
		var after: float = _read_health(target) if is_instance_valid(target) else 0.0
		ids.append(entity_id)
		total += maxf(before - after, 0.0)
	return {"ids": ids, "total": total}


func _apply_damage(target: Node3D, amount: float, source: Node3D) -> bool:
	if _world == null or not is_instance_valid(_world) or target == null:
		return false
	if not is_instance_valid(target) or not is_finite(amount) or amount <= 0.0:
		return false
	if _world.has_method("_apply_damage_to_entity"):
		_world.call("_apply_damage_to_entity", target, amount, source)
		return true
	return false


func _read_health(entity: Node3D) -> float:
	if entity == null or not is_instance_valid(entity):
		return 0.0
	if entity.has_method("get_health"):
		return float(entity.call("get_health"))
	if entity.has_method("get_state"):
		var state: Variant = entity.call("get_state")
		if state is Object and (state as Object).has_method("get_current_health"):
			return float((state as Object).call("get_current_health"))
	return 0.0


func _sorted_mounted_players() -> Array[int]:
	return _sorted_int_keys(_mounted.keys())


func _sorted_int_keys(keys: Array) -> Array[int]:
	var ids: Array[int] = []
	for raw: Variant in keys:
		ids.append(int(raw))
	ids.sort()
	return ids
