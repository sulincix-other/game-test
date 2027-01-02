class_name SkirmishHeroRpgService
extends RefCounted
## Authoritative skirmish hero RPG state: per-player XP/levels, unlocked hero
## abilities, relic inventory/effects, deterministic relic pickups, pickup
## channeling, relic drops on hero death and passive relic mana income.
##
## Bound to a SkirmishWorld-compatible node (duck-typed, like HeroSkillService).
## Clients only move heroes; pickups happen from validated world state and every
## XP award goes through [method award_hero_xp] with a known source. Domain math
## lives in [HeroProgression], [HeroAbilityTree], [RelicInventory] and
## [HeroRpgRules].

signal hero_xp_changed(player_id: int, progression: Dictionary)
signal hero_leveled_up(player_id: int, level: int, unlocked_abilities: Array[StringName])
signal relic_picked_up(player_id: int, relic_id: StringName, entity_id: int)
signal relic_dropped(player_id: int, relic_id: StringName, entity_id: int, position: Vector3)
## Emitted once 15 s after a dropped relic remains unclaimed (minimap ping).
signal relic_drop_ping(player_id: int, relic_id: StringName, position: Vector3)
## Emitted whenever a player's equipped relic set changes (starting relics too).
signal relic_effects_changed(player_id: int)


class PlayerRpgState:
	extends RefCounted
	var player_id: int = 0
	var hero_id: StringName = &""
	var definition: HeroDefinition = null
	var progression: HeroProgression = null
	var ability_tree: HeroAbilityTree = null
	var inventory: RelicInventory = null
	var mana_fraction: float = 0.0


var _world: Node = null
var _relic_definitions: Dictionary = {}
var _relic_ids: Array[StringName] = []
var _ability_library: Dictionary = {}
var _players: Dictionary = {}
var _pickups: Dictionary = {}
var _channels: Dictionary = {}
var _channel_blocked: Dictionary = {}
var _fallback_pickup_id: int = 100000


## Binds the service to [param world] and reloads relic/ability definitions.
func configure(world: Node) -> void:
	_world = world
	_relic_definitions = HeroRpgService.load_relic_definitions()
	_relic_ids = HeroRpgRules.sort_relic_ids(_relic_definitions.keys())
	_ability_library = HeroAbilityTree.load_ability_library()
	reset()


## Clears all per-match RPG state, pickups and channels (new match / configure).
func reset() -> void:
	_players.clear()
	_pickups.clear()
	_channels.clear()
	_channel_blocked.clear()


## Registers [param player_id]'s hero progression once per match. Starting
## relics come from HeroDefinition.starting_relic_ids, honoring one unique
## world copy per relic id; duplicate/unknown ids are skipped cleanly.
func register_hero(player_id: int, definition: HeroDefinition) -> void:
	if player_id <= 0 or definition == null or _players.has(player_id):
		return
	var state := PlayerRpgState.new()
	state.player_id = player_id
	state.hero_id = definition.hero_id
	state.definition = definition
	state.progression = HeroProgression.new(definition)
	state.ability_tree = HeroAbilityTree.new()
	state.ability_tree.configure(definition, {}, _ability_library)
	state.inventory = RelicInventory.new()
	state.inventory.configure(definition)
	_players[player_id] = state
	for relic_id: StringName in definition.starting_relic_ids:
		var relic: RelicDefinition = _relic_definitions.get(relic_id) as RelicDefinition
		if relic == null:
			continue
		if _is_relic_owned_by_any(relic_id, player_id) or not state.inventory.has_free_slot():
			continue
		state.inventory.collect(relic)


func has_player(player_id: int) -> bool:
	return _players.has(player_id)


func get_hero_id(player_id: int) -> StringName:
	var state: PlayerRpgState = _get_state(player_id)
	return state.hero_id if state != null else &""


func get_definition(player_id: int) -> HeroDefinition:
	var state: PlayerRpgState = _get_state(player_id)
	return state.definition if state != null else null


func get_hero_level(player_id: int) -> int:
	var state: PlayerRpgState = _get_state(player_id)
	return state.progression.get_level() if state != null else 0


## Full progression view for HUD/inspect/network/tests ({} without a hero).
func get_hero_progression(player_id: int) -> Dictionary:
	var state: PlayerRpgState = _get_state(player_id)
	if state == null:
		return {}
	var progression: HeroProgression = state.progression
	var level: int = progression.get_level()
	var unlocked: Array[StringName] = state.ability_tree.get_unlocked_abilities(level)
	var next_unlock: Dictionary = {}
	var class_unlock_entries: Array[Dictionary] = []
	for entry: Dictionary in state.ability_tree.get_entries():
		class_unlock_entries.append({
			"ability_id": entry.get("ability_id", &"") as StringName,
			"display_name": str(entry.get("display_name", "")),
			"unlock_level": int(entry.get("unlock_level", 0)),
			"category": "class_ability",
			"is_active_skill": false,
		})
		if next_unlock.is_empty() and int(entry.get("unlock_level", 0)) > level:
			next_unlock = {
				"ability_id": entry.get("ability_id", &"") as StringName,
				"display_name": str(entry.get("display_name", "")),
				"unlock_level": int(entry.get("unlock_level", 0)),
				"category": "class_ability",
				"is_active_skill": false,
			}
	if not next_unlock.is_empty():
		next_unlock["headline"] = "Next class unlock: %s" % HeroSkillRules.format_class_unlock_text(next_unlock)
	var active_skill_ids: Array[StringName] = HeroSkillRules.get_skill_ids_for_hero(state.hero_id)
	var active_skill_names: Array[String] = HeroSkillRules.get_skill_display_names(state.hero_id)
	var primary_relic_id: StringName = &""
	var relic_name: String = ""
	var relic_summary: String = ""
	var equipped_ids: Array[StringName] = state.inventory.get_equipped_ids()
	if not equipped_ids.is_empty():
		primary_relic_id = equipped_ids[0]
		var relic: RelicDefinition = _relic_definitions.get(primary_relic_id) as RelicDefinition
		if relic != null:
			relic_name = relic.display_name
			relic_summary = HeroRpgRules.summarize_bonuses(relic.get_bonuses())
	return {
		"player_id": player_id,
		"hero_id": state.hero_id,
		"level": level,
		"xp": progression.get_xp_into_level(),
		"xp_to_next": progression.get_xp_to_next(),
		"xp_progress": progression.get_xp_progress(),
		"max_level": progression.get_max_level(),
		"total_xp": progression.get_total_xp(),
		"is_max_level": progression.is_max_level(),
		"stat_bonuses": progression.get_level_bonuses(),
		"unlocked_abilities": unlocked,
		"next_unlock": next_unlock,
		"class_unlock_entries": class_unlock_entries,
		"active_skill_ids": active_skill_ids,
		"active_skill_names": active_skill_names,
		"relic_id": primary_relic_id,
		"relic_name": relic_name,
		"relic_summary": relic_summary,
		"owned_relic_ids": state.inventory.get_owned_ids(),
		"equipped_relic_ids": equipped_ids,
		"relic_bonuses": state.inventory.get_global_bonuses(),
		"relic_slots": state.inventory.get_slot_count(),
		"relic_slots_used": equipped_ids.size(),
	}


## Relic inventory view for one player ({} when the player has no hero state).
func get_hero_relic(player_id: int) -> Dictionary:
	var state: PlayerRpgState = _get_state(player_id)
	if state == null:
		return {}
	var equipped_ids: Array[StringName] = state.inventory.get_equipped_ids()
	var owned_ids: Array[StringName] = state.inventory.get_owned_ids()
	var summaries: Array[Dictionary] = []
	for relic_id: StringName in owned_ids:
		var relic: RelicDefinition = _relic_definitions.get(relic_id) as RelicDefinition
		summaries.append({
			"relic_id": relic_id,
			"display_name": relic.display_name if relic != null else String(relic_id),
			"summary": HeroRpgRules.summarize_bonuses(relic.get_bonuses()) if relic != null else "",
			"equipped": equipped_ids.has(relic_id),
		})
	var primary_id: StringName = equipped_ids[0] if not equipped_ids.is_empty() else &""
	var primary: RelicDefinition = _relic_definitions.get(primary_id) as RelicDefinition
	return {
		"player_id": player_id,
		"hero_id": state.hero_id,
		"relic_id": primary_id,
		"relic_name": primary.display_name if primary != null else "",
		"relic_summary": HeroRpgRules.summarize_bonuses(primary.get_bonuses()) if primary != null else "",
		"owned_relic_ids": owned_ids,
		"equipped_relic_ids": equipped_ids,
		"bonuses": state.inventory.get_global_bonuses(),
		"slots": state.inventory.get_slot_count(),
		"slots_used": equipped_ids.size(),
		"relics": summaries,
	}


func get_relic_bonus(player_id: int, key: String) -> float:
	var state: PlayerRpgState = _get_state(player_id)
	return state.inventory.get_bonus(key) if state != null else 0.0


func get_relic_multiplier(player_id: int, key: String) -> float:
	return 1.0 + maxf(get_relic_bonus(player_id, key), 0.0)


## Aggregated authoritative modifiers for one player (neutral when absent).
func get_player_modifiers(player_id: int) -> Dictionary:
	var state: PlayerRpgState = _get_state(player_id)
	if state == null:
		return {
			"has_hero": false,
			"gold_income_multiplier": 1.0, "move_speed_multiplier": 1.0,
			"armor_multiplier": 1.0, "building_health_multiplier": 1.0,
			"hero_aura_radius_multiplier": 1.0, "mana_per_second": 0.0,
			"ranged_range_bonus": 0.0, "lifesteal_fraction": 0.0,
			"command_aura_radius": 0.0, "command_aura_damage_multiplier": 1.0,
			"command_aura_morale_bonus": 0.0,
			"level_bonuses": {}, "relic_bonuses": {},
		}
	var bonuses: Dictionary = state.inventory.get_global_bonuses()
	var definition: HeroDefinition = state.definition
	var aura_base: float = definition.command_aura_radius if definition != null else 0.0
	return {
		"has_hero": true,
		"gold_income_multiplier": 1.0 + float(bonuses.get("gold_income_multiplier", 0.0)),
		"move_speed_multiplier": 1.0 + float(bonuses.get("move_speed_multiplier", 0.0)),
		"armor_multiplier": 1.0 + float(bonuses.get("armor_multiplier", 0.0)),
		"building_health_multiplier": 1.0 + float(bonuses.get("building_health_multiplier", 0.0)),
		"hero_aura_radius_multiplier": 1.0 + float(bonuses.get("hero_aura_radius_multiplier", 0.0)),
		"mana_per_second": float(bonuses.get("mana_per_second", 0.0)),
		"ranged_range_bonus": float(bonuses.get("ranged_range_bonus", 0.0)),
		"lifesteal_fraction": float(bonuses.get("lifesteal_fraction", 0.0)),
		"command_aura_radius": aura_base * (1.0 + float(bonuses.get("hero_aura_radius_multiplier", 0.0))),
		"command_aura_damage_multiplier": definition.command_aura_damage_multiplier if definition != null else 1.0,
		"command_aura_morale_bonus": definition.command_aura_morale_bonus if definition != null else 0.0,
		"level_bonuses": state.progression.get_level_bonuses(),
		"relic_bonuses": bonuses.duplicate(true),
	}


func get_relic_definition(relic_id: StringName) -> RelicDefinition:
	return _relic_definitions.get(relic_id) as RelicDefinition


func get_relic_ids() -> Array[StringName]:
	return _relic_ids.duplicate()


## Human-readable effect summary for one relic id ("" when unknown).
func get_relic_effect_summary(relic_id: StringName) -> String:
	var relic: RelicDefinition = _relic_definitions.get(relic_id) as RelicDefinition
	return HeroRpgRules.summarize_bonuses(relic.get_bonuses()) if relic != null else ""


## Display name of one ability id from the loaded ability library.
func get_ability_display_name(ability_id: StringName) -> String:
	var definition: Variant = _ability_library.get(ability_id)
	if definition is AbilityDefinition:
		return (definition as AbilityDefinition).display_name
	return String(ability_id)


# --- XP awards ---------------------------------------------------------------

## Validates and grants [param amount] XP from [param source] to [param player_id]'s
## living hero. Rejects dead/missing heroes, eliminated/inactive players, ended
## matches, unknown sources and non-positive/oversized amounts.
func award_hero_xp(player_id: int, amount: int, source: StringName) -> Dictionary:
	var result: Dictionary = _base_award_result(player_id, amount, source)
	var gate: StringName = _gate_player(player_id, true)
	if gate != HeroRpgRules.REASON_OK:
		var state_for_gate: PlayerRpgState = _get_state(player_id)
		if state_for_gate != null:
			result["hero_id"] = state_for_gate.hero_id
		result["reason"] = gate
		return result
	var state: PlayerRpgState = _get_state(player_id)
	if state == null:
		result["reason"] = HeroRpgRules.REASON_NO_HERO
		return result
	result["hero_id"] = state.hero_id
	var validation: StringName = HeroRpgRules.validate_award(amount, source)
	if validation != HeroRpgRules.REASON_OK:
		result["reason"] = validation
		return result
	var previous_level: int = state.progression.get_level()
	var outcome: Dictionary = state.progression.grant_xp(amount)
	result["level"] = state.progression.get_level()
	result["xp"] = state.progression.get_xp_into_level()
	result["xp_to_next"] = state.progression.get_xp_to_next()
	result["total_xp"] = state.progression.get_total_xp()
	if not bool(outcome.get("ok", false)):
		var reason: StringName = StringName(outcome.get("reason", &""))
		result["reason"] = HeroRpgRules.REASON_MAX_LEVEL if reason == HeroProgression.REASON_MAX_LEVEL else HeroRpgRules.REASON_INVALID_AMOUNT
		return result
	result["ok"] = true
	result["reason"] = HeroRpgRules.REASON_OK
	result["gained"] = int(outcome.get("gained", 0))
	result["previous_level"] = previous_level
	result["levels_gained"] = int(outcome.get("levels_gained", 0))
	var unlocked: Array[StringName] = []
	for level_up: Dictionary in outcome.get("level_ups", []) as Array:
		var new_level: int = int(level_up.get("level", state.progression.get_level()))
		var newly: Array[StringName] = state.ability_tree.get_newly_unlocked(previous_level, new_level)
		for ability_id: StringName in newly:
			unlocked.append(ability_id)
		hero_leveled_up.emit(player_id, new_level, newly)
		previous_level = new_level
	result["unlocked_abilities"] = unlocked
	hero_xp_changed.emit(player_id, get_hero_progression(player_id))
	return result


## Convenience objective bonus using the data-driven default when [param amount]
## is negative (or omitted).
func award_objective_xp(player_id: int, amount: int = -1) -> Dictionary:
	var resolved: int = amount if amount >= 0 else HeroRpgRules.XP_OBJECTIVE
	return award_hero_xp(player_id, resolved, HeroRpgRules.SOURCE_OBJECTIVE)


func _base_award_result(player_id: int, amount: int, source: StringName) -> Dictionary:
	var state: PlayerRpgState = _get_state(player_id)
	var level: int = state.progression.get_level() if state != null else 0
	var xp: int = state.progression.get_xp_into_level() if state != null else 0
	var xp_to_next: int = state.progression.get_xp_to_next() if state != null else 0
	var total_xp: int = state.progression.get_total_xp() if state != null else 0
	return {
		"ok": false, "reason": &"", "player_id": player_id,
		"hero_id": state.hero_id if state != null else &"",
		"source": source, "requested": amount, "gained": 0,
		"previous_level": level, "level": level, "levels_gained": 0,
		"xp": xp, "xp_to_next": xp_to_next, "total_xp": total_xp,
		"unlocked_abilities": [] as Array[StringName],
	}


# --- Relic pickups / drops ---------------------------------------------------

## Creates one neutral relic pickup and returns its entity id (0 on rejection).
func spawn_relic_pickup(
	relic_id: StringName, position: Vector3,
	dropped_by_player_id: int = 0, dropped: bool = false
) -> int:
	if not _relic_definitions.has(relic_id) or not position.is_finite():
		return 0
	if _is_relic_owned_by_any(relic_id, 0) or _has_pickup_for_relic(relic_id):
		return 0
	return _create_pickup(relic_id, position, dropped_by_player_id, dropped)


## Relic ids with no current owner and no active pickup, sorted deterministically.
func get_unowned_relic_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for relic_id: StringName in _relic_ids:
		if _is_relic_owned_by_any(relic_id, 0) or _has_pickup_for_relic(relic_id):
			continue
		result.append(relic_id)
	return result


## Deterministic read-only snapshot of every active relic pickup.
func get_relic_pickups() -> Array[Dictionary]:
	var ids: Array[int] = []
	for raw_id: Variant in _pickups.keys():
		ids.append(int(raw_id))
	ids.sort()
	var result: Array[Dictionary] = []
	for entity_id: int in ids:
		result.append((_pickups[entity_id] as Dictionary).duplicate(true))
	return result


func get_relic_pickup(entity_id: int) -> Dictionary:
	if entity_id <= 0 or not _pickups.has(entity_id):
		return {}
	return (_pickups[entity_id] as Dictionary).duplicate(true)


## Repositions one active pickup (admin/tests; validates the new position).
func move_relic_pickup(entity_id: int, position: Vector3) -> bool:
	if entity_id <= 0 or not _pickups.has(entity_id) or not position.is_finite():
		return false
	var pickup: Dictionary = _pickups[entity_id] as Dictionary
	var grounded: Vector3 = _ground_position(position)
	pickup["position"] = grounded
	pickup["x"] = grounded.x
	pickup["z"] = grounded.z
	return true


## Validated pickup request (explicit intent / tests). The hero must be alive,
## owned by an active player, within [constant HeroRpgRules.PICKUP_RADIUS] and
## have a free relic slot; the relic must be unowned.
func request_pickup_relic(player_id: int, entity_id: int, hero_id: int = 0) -> Dictionary:
	var pickup: Dictionary = _pickups.get(entity_id, {}) as Dictionary
	var result: Dictionary = _pickup_failure(
		pickup.get("relic_id", &"") as StringName, entity_id, HeroRpgRules.REASON_UNKNOWN_PICKUP
	)
	var gate: StringName = _gate_player(player_id, true)
	if gate != HeroRpgRules.REASON_OK:
		result["reason"] = gate
		return result
	var hero: Node3D = _get_live_hero(player_id)
	if hero == null:
		result["reason"] = HeroRpgRules.REASON_HERO_DEAD
		return result
	if hero_id > 0 and int(hero.get("entity_id")) != hero_id:
		result["reason"] = HeroRpgRules.REASON_INVALID_HERO
		return result
	if pickup.is_empty():
		return result
	var relic_id: StringName = pickup.get("relic_id", &"") as StringName
	var position: Vector3 = pickup.get("position", Vector3.ZERO) as Vector3
	if not HeroRpgRules.is_within_pickup_radius(hero.global_position, position):
		result["reason"] = HeroRpgRules.REASON_TOO_FAR
		return result
	return _collect_pickup(player_id, pickup, entity_id, hero)


## Drops every relic owned by [param player_id] as neutral pickups around the
## death position, removes them from the hero inventory and clears channels.
func drop_hero_relics(player_id: int, death_position: Vector3) -> Array[Dictionary]:
	var state: PlayerRpgState = _get_state(player_id)
	_channels.erase(player_id)
	_channel_blocked.erase(player_id)
	var dropped: Array[Dictionary] = []
	if state == null:
		return dropped
	var owned: Array[StringName] = state.inventory.get_owned_ids()
	owned.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	if owned.is_empty():
		return dropped
	var offsets: Array[Vector3] = HeroRpgRules.get_drop_offsets(owned.size())
	for index: int in range(owned.size()):
		var relic_id: StringName = owned[index]
		state.inventory.remove_relic(relic_id)
		var spot: Vector3 = death_position + offsets[index]
		spot = _ground_position(spot)
		var pickup_id: int = _create_pickup(relic_id, spot, player_id, true)
		if pickup_id <= 0:
			continue
		var pickup: Dictionary = (_pickups[pickup_id] as Dictionary).duplicate(true)
		dropped.append(pickup)
		relic_dropped.emit(player_id, relic_id, pickup_id, spot)
	if not dropped.is_empty():
		relic_effects_changed.emit(player_id)
	return dropped


## Advances passive relic mana income, dropped-relic ping timers and pickup
## channeling for all players.
func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not _is_match_live() or not _is_heroes_enabled():
		return
	_advance_mana_income(delta)
	_advance_drop_pings(delta)
	for player_id: int in _sorted_player_ids():
		if not _is_player_usable(player_id):
			_channels.erase(player_id)
			continue
		var hero: Node3D = _get_live_hero(player_id)
		if hero == null:
			_channels.erase(player_id)
			continue
		if _channel_blocked.has(player_id):
			continue
		var pickup_id: int = _nearest_pickup_in_range(hero.global_position)
		if pickup_id <= 0:
			_channels.erase(player_id)
			continue
		var channel: Dictionary = _channels.get(player_id, {}) as Dictionary
		var elapsed: float = 0.0
		if int(channel.get("entity_id", 0)) == pickup_id:
			elapsed = float(channel.get("elapsed", 0.0))
		elapsed += delta
		if elapsed + HeroRpgRules.CHANNEL_EPSILON >= HeroRpgRules.PICKUP_CHANNEL_SECONDS:
			var outcome: Dictionary = _collect_pickup(player_id, _pickups[pickup_id] as Dictionary, pickup_id, hero)
			if bool(outcome.get("ok", false)):
				_channels.erase(player_id)
			else:
				_channel_blocked[player_id] = true
			continue
		_channels[player_id] = {"entity_id": pickup_id, "elapsed": elapsed}


# --- Internals ---------------------------------------------------------------

func _advance_mana_income(delta: float) -> void:
	for player_id: int in _sorted_player_ids():
		if not _is_player_usable(player_id):
			continue
		# Mana Crystal passive requires a living hero carrying the relic; relics
		# drop on death, and the live-hero check enforces the condition directly.
		if _get_live_hero(player_id) == null:
			continue
		var state: PlayerRpgState = _get_state(player_id)
		if state == null:
			continue
		var rate: float = state.inventory.get_bonus("mana_per_second")
		if rate <= 0.0:
			continue
		state.mana_fraction += rate * delta
		var whole: int = int(floor(state.mana_fraction + 0.000001))
		if whole > 0:
			state.mana_fraction = maxf(state.mana_fraction - float(whole), 0.0)
			if _world != null and is_instance_valid(_world) and _world.has_method("deposit_gathered_resource"):
				_world.call("deposit_gathered_resource", player_id, &"mana", whole)


func _advance_drop_pings(delta: float) -> void:
	var ids: Array[int] = []
	for raw_id: Variant in _pickups.keys():
		ids.append(int(raw_id))
	ids.sort()
	for entity_id: int in ids:
		if not _pickups.has(entity_id):
			continue
		var pickup: Dictionary = _pickups[entity_id] as Dictionary
		if not bool(pickup.get("dropped", false)) or bool(pickup.get("drop_ping_sent", false)):
			continue
		var elapsed: float = float(pickup.get("drop_ping_elapsed", 0.0)) + delta
		pickup["drop_ping_elapsed"] = elapsed
		if elapsed + 0.0001 < HeroRpgRules.DROP_PING_DELAY_SECONDS:
			continue
		pickup["drop_ping_sent"] = true
		relic_drop_ping.emit(
			int(pickup.get("dropped_by_player_id", 0)),
			pickup.get("relic_id", &"") as StringName,
			pickup.get("position", Vector3.ZERO) as Vector3
		)


func _collect_pickup(
	player_id: int, pickup: Dictionary, entity_id: int, hero: Node3D
) -> Dictionary:
	var relic_id: StringName = pickup.get("relic_id", &"") as StringName
	var state: PlayerRpgState = _get_state(player_id)
	if state == null:
		return _pickup_failure(relic_id, entity_id, HeroRpgRules.REASON_NO_HERO)
	var relic: RelicDefinition = _relic_definitions.get(relic_id) as RelicDefinition
	if relic == null:
		return _pickup_failure(relic_id, entity_id, HeroRpgRules.REASON_UNKNOWN_RELIC)
	if state.inventory.is_owned(relic_id) or _is_relic_owned_by_any(relic_id, player_id):
		return _pickup_failure(relic_id, entity_id, HeroRpgRules.REASON_RELIC_OWNED)
	if not state.inventory.has_free_slot():
		return _pickup_failure(relic_id, entity_id, HeroRpgRules.REASON_SLOTS_FULL)
	var outcome: Dictionary = state.inventory.collect(relic)
	if not bool(outcome.get("ok", false)):
		return _pickup_failure(relic_id, entity_id, HeroRpgRules.REASON_SLOTS_FULL)
	_pickups.erase(entity_id)
	_channels.erase(player_id)
	_channel_blocked.erase(player_id)
	relic_picked_up.emit(player_id, relic_id, entity_id)
	relic_effects_changed.emit(player_id)
	var hero_position: Vector3 = hero.global_position if hero != null and is_instance_valid(hero) else Vector3.ZERO
	var result: Dictionary = _pickup_failure(relic_id, entity_id, HeroRpgRules.REASON_OK)
	result["ok"] = true
	result["relic_name"] = relic.display_name
	result["relic_summary"] = HeroRpgRules.summarize_bonuses(relic.get_bonuses())
	result["equipped"] = true
	result["slot_index"] = int(outcome.get("slot_index", -1))
	result["position"] = hero_position
	return result


func _pickup_failure(relic_id: StringName, entity_id: int, reason: StringName) -> Dictionary:
	return {
		"ok": false, "reason": reason, "entity_id": entity_id,
		"relic_id": relic_id, "relic_name": "", "relic_summary": "",
		"equipped": false, "slot_index": -1, "position": Vector3.ZERO,
	}


func _create_pickup(
	relic_id: StringName, position: Vector3, dropped_by_player_id: int, dropped: bool
) -> int:
	var relic: RelicDefinition = _relic_definitions.get(relic_id) as RelicDefinition
	if relic == null:
		return 0
	var entity_id: int = _allocate_pickup_id()
	var record: Dictionary = {
		"entity_id": entity_id,
		"relic_id": relic_id,
		"relic_name": relic.display_name,
		"relic_summary": HeroRpgRules.summarize_bonuses(relic.get_bonuses()),
		"acquisition": relic.acquisition,
		"position": position,
		"x": position.x,
		"z": position.z,
		"dropped": dropped,
		"dropped_by_player_id": dropped_by_player_id,
		"drop_ping_elapsed": 0.0,
		"drop_ping_sent": not dropped,
	}
	_pickups[entity_id] = record
	return entity_id


func _allocate_pickup_id() -> int:
	if _world != null and is_instance_valid(_world) and _world.has_method("_allocate_pickup_entity_id"):
		var raw: Variant = _world.call("_allocate_pickup_entity_id")
		if raw is int and int(raw) > 0:
			return int(raw)
	_fallback_pickup_id += 1
	return _fallback_pickup_id


func _ground_position(position: Vector3) -> Vector3:
	if _world != null and is_instance_valid(_world) and _world.has_method("_ground_height_at"):
		var y: Variant = _world.call("_ground_height_at", position.x, position.z)
		if (y is float or y is int) and is_finite(float(y)):
			return Vector3(position.x, float(y), position.z)
	return position


func _nearest_pickup_in_range(origin: Vector3) -> int:
	var best_id: int = 0
	var best_distance: float = INF
	var ids: Array[int] = []
	for raw_id: Variant in _pickups.keys():
		ids.append(int(raw_id))
	ids.sort()
	for entity_id: int in ids:
		var pickup: Dictionary = _pickups[entity_id] as Dictionary
		var position: Vector3 = pickup.get("position", Vector3.ZERO) as Vector3
		if not HeroRpgRules.is_within_pickup_radius(origin, position):
			continue
		var distance: float = HeroRpgRules.planar_distance(origin, position)
		if best_id == 0 or distance < best_distance - 0.0001:
			best_id = entity_id
			best_distance = distance
	return best_id


func _has_pickup_for_relic(relic_id: StringName) -> bool:
	for raw_id: Variant in _pickups.keys():
		var pickup: Dictionary = _pickups[raw_id] as Dictionary
		if (pickup.get("relic_id", &"") as StringName) == relic_id:
			return true
	return false


func _is_relic_owned_by_any(relic_id: StringName, exclude_player_id: int) -> bool:
	for raw_id: Variant in _players.keys():
		var player_id: int = int(raw_id)
		if player_id == exclude_player_id:
			continue
		var state: PlayerRpgState = _players[raw_id] as PlayerRpgState
		if state != null and state.inventory.is_owned(relic_id):
			return true
	return false


func _get_state(player_id: int) -> PlayerRpgState:
	if not _players.has(player_id):
		return null
	return _players[player_id] as PlayerRpgState


func _sorted_player_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _players.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids


func _get_live_hero(player_id: int) -> Node3D:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_unit"):
		return null
	var raw: Variant = _world.call("get_hero_unit", player_id)
	if not (raw is Node3D) or not is_instance_valid(raw as Node3D):
		return null
	var hero: Node3D = raw as Node3D
	if hero.has_method("is_alive") and not bool(hero.call("is_alive")):
		return null
	return hero


func _gate_player(player_id: int, require_live_hero: bool) -> StringName:
	if not _is_match_live():
		return HeroRpgRules.REASON_MATCH_OVER
	if not _is_heroes_enabled():
		return HeroRpgRules.REASON_HEROES_DISABLED
	if not _is_active_player(player_id) or _is_player_eliminated(player_id):
		return HeroRpgRules.REASON_ELIMINATED
	if not _players.has(player_id):
		return HeroRpgRules.REASON_NO_HERO
	if require_live_hero and _get_live_hero(player_id) == null:
		return HeroRpgRules.REASON_HERO_DEAD
	return HeroRpgRules.REASON_OK


func _is_player_usable(player_id: int) -> bool:
	return _is_active_player(player_id) and not _is_player_eliminated(player_id)


func _is_match_live() -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("is_match_live"):
		return bool(_world.call("is_match_live"))
	return bool(_world.call("is_match_started")) and not bool(_world.call("is_match_over"))


func _is_heroes_enabled() -> bool:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("is_heroes_enabled"):
		return false
	return bool(_world.call("is_heroes_enabled"))


func _is_active_player(player_id: int) -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("is_active_player"):
		return bool(_world.call("is_active_player", player_id))
	return true


func _is_player_eliminated(player_id: int) -> bool:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("is_player_eliminated"):
		return false
	return bool(_world.call("is_player_eliminated", player_id))
