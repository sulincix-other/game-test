class_name HeroRpgService
extends Node
## Server-side hero RPG state: XP/levels, ability unlocks, relic collection and
## the hero command aura. One state record exists per registered hero instance.
##
## The service publishes EventBus topics `hero_xp_gained`, `hero_leveled_up` and
## `relic_acquired`. Optional event hooks ([method enable_event_bus_hooks]) turn
## `unit_died` / `combat_hit` payloads that carry `killer_hero_id` or
## `attacker_hero_id` into XP grants; they are OFF by default so gameplay never
## depends on subscribers.
##
## HeroDefinition RPG fields (`max_level`, `base_xp_to_level`, `command_aura_*`,
## `relic_slots`, `starting_relic_ids`, `ability_ids`, ...) are read through
## [method Object.get] with documented fallbacks.

const RELIC_DIRECTORY: String = "res://data/relics"
const HERO_DIRECTORY: String = "res://data/heroes"

const REASON_OK: StringName = &"ok"
const REASON_UNKNOWN_HERO: StringName = &"unknown_hero"
const REASON_ALREADY_REGISTERED: StringName = &"already_registered"
const REASON_INVALID_DEFINITION: StringName = &"invalid_definition"
const REASON_INVALID_AMOUNT: StringName = &"invalid_amount"
const REASON_UNKNOWN_RELIC: StringName = &"unknown_relic"
const REASON_INVALID_LEVEL: StringName = &"invalid_level"
const REASON_SOURCE_MISMATCH: StringName = &"source_mismatch"

const SOURCE_STARTING: StringName = &"starting"
const SOURCE_ANY: StringName = &"any"
const TOPIC_HERO_XP_GAINED: StringName = &"hero_xp_gained"
const TOPIC_HERO_LEVELED_UP: StringName = &"hero_leveled_up"
const TOPIC_RELIC_ACQUIRED: StringName = &"relic_acquired"
const TOPIC_UNIT_DIED: StringName = &"unit_died"
const TOPIC_COMBAT_HIT: StringName = &"combat_hit"

const DEFAULT_COMMAND_AURA_RADIUS: float = 6.0
const DEFAULT_COMMAND_AURA_MORALE_BONUS: float = 8.0
const DEFAULT_COMMAND_AURA_DAMAGE_MULTIPLIER: float = 1.05
const DEFAULT_HERO_CLASS: StringName = &"knight"
const DEFAULT_KILL_XP: int = 25
const DEFAULT_XP_PER_DAMAGE: float = 0.25
const AURA_RADIUS_BONUS_KEY: String = "hero_aura_radius_multiplier"
const MANA_EPSILON: float = 0.000001


class HeroRpgState:
	extends RefCounted
	var hero_id: StringName = &""
	var player_id: int = 0
	var definition: HeroDefinition = null
	var progression: HeroProgression = null
	var ability_tree: HeroAbilityTree = null
	var relics: RelicInventory = null
	var pending_mana_units: int = 0
	var pending_mana_fraction: float = 0.0


var _heroes: Dictionary = {}
var _relic_definitions: Dictionary = {}
var _hero_definitions: Dictionary = {}
var _content_loaded: bool = false
var _event_hooks_enabled: bool = false


func _exit_tree() -> void:
	enable_event_bus_hooks(false)


## Installs optional custom content registries (Dictionary or Array of
## definitions). Null arguments load the project data folders instead.
func configure(hero_definitions: Variant = null, relic_definitions: Variant = null) -> void:
	_heroes.clear()
	_hero_definitions = _index_definitions(hero_definitions, HERO_DIRECTORY, &"hero")
	_relic_definitions = _index_definitions(relic_definitions, RELIC_DIRECTORY, &"relic")
	_content_loaded = true


## Clears all registered hero state (content registries stay loaded).
func reset() -> void:
	_heroes.clear()


func get_hero_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for raw_key: Variant in _heroes.keys():
		ids.append(raw_key as StringName)
	_sort_ids(ids)
	return ids


func has_hero(hero_id: StringName) -> bool:
	_ensure_content_loaded()
	return _heroes.has(hero_id)


func unregister_hero(hero_id: StringName) -> bool:
	if not _heroes.has(hero_id):
		return false
	_heroes.erase(hero_id)
	return true


func get_player_id(hero_id: StringName) -> int:
	var state: HeroRpgState = _get_state(hero_id)
	return state.player_id if state != null else -1


func get_hero_definition(hero_id: StringName) -> HeroDefinition:
	var state: HeroRpgState = _get_state(hero_id)
	return state.definition if state != null else null


func get_progression(hero_id: StringName) -> HeroProgression:
	var state: HeroRpgState = _get_state(hero_id)
	return state.progression if state != null else null


func get_ability_tree(hero_id: StringName) -> HeroAbilityTree:
	var state: HeroRpgState = _get_state(hero_id)
	return state.ability_tree if state != null else null


func get_relic_inventory(hero_id: StringName) -> RelicInventory:
	var state: HeroRpgState = _get_state(hero_id)
	return state.relics if state != null else null


## Registers a hero instance, builds its progression/ability/relic state and
## applies `starting_relic_ids` from the definition. [param hero_instance_id]
## overrides the default key ([member HeroDefinition.hero_id]) so multiple
## instances of the same class can coexist.
func register_hero(
	definition: HeroDefinition,
	player_id: int = 0,
	hero_instance_id: Variant = null,
	apply_starting_relics: bool = true
) -> Dictionary:
	_ensure_content_loaded()
	if definition == null:
		return {"ok": false, "reason": REASON_INVALID_DEFINITION, "errors": PackedStringArray(["definition is null"])}
	var errors: PackedStringArray = definition.validate() if definition.has_method("validate") else PackedStringArray()
	if not errors.is_empty():
		return {"ok": false, "reason": REASON_INVALID_DEFINITION, "errors": errors}
	var hero_id: StringName = _resolve_hero_key(definition, hero_instance_id)
	if hero_id == &"":
		return {"ok": false, "reason": REASON_INVALID_DEFINITION, "errors": PackedStringArray(["hero id is empty"])}
	if _heroes.has(hero_id):
		return {"ok": false, "reason": REASON_ALREADY_REGISTERED, "hero_id": hero_id}

	var state := HeroRpgState.new()
	state.hero_id = hero_id
	state.player_id = player_id
	state.definition = definition
	state.progression = HeroProgression.new(definition)
	state.ability_tree = HeroAbilityTree.new()
	state.ability_tree.configure(definition)
	state.relics = RelicInventory.new()
	state.relics.configure(definition)
	_heroes[hero_id] = state

	var starting_ids: Array[StringName] = []
	var missing_ids: Array[StringName] = []
	if apply_starting_relics:
		for relic_id: StringName in _read_string_name_array(definition, "starting_relic_ids"):
			var relic: RelicDefinition = get_relic_definition(relic_id)
			if relic == null:
				missing_ids.append(relic_id)
				continue
			var outcome: Dictionary = collect_relic(hero_id, relic, player_id, SOURCE_STARTING)
			if bool(outcome.get("ok", false)):
				starting_ids.append(relic_id)
	return {
		"ok": true,
		"reason": REASON_OK,
		"hero_id": hero_id,
		"player_id": player_id,
		"level": state.progression.get_level(),
		"starting_relics": starting_ids,
		"missing_starting_relics": missing_ids,
	}


func get_level(hero_id: StringName) -> int:
	var state: HeroRpgState = _get_state(hero_id)
	return state.progression.get_level() if state != null else 0


func get_total_xp(hero_id: StringName) -> int:
	var state: HeroRpgState = _get_state(hero_id)
	return state.progression.get_total_xp() if state != null else 0


func get_xp_to_next(hero_id: StringName) -> int:
	var state: HeroRpgState = _get_state(hero_id)
	return state.progression.get_xp_to_next() if state != null else 0


func get_xp_progress(hero_id: StringName) -> float:
	var state: HeroRpgState = _get_state(hero_id)
	return state.progression.get_xp_progress() if state != null else 0.0


func get_level_bonuses(hero_id: StringName) -> Dictionary:
	var state: HeroRpgState = _get_state(hero_id)
	return state.progression.get_level_bonuses() if state != null else {}


## Grants XP, publishes `hero_xp_gained` plus one `hero_leveled_up` per level
## gained (payload `unlocks` lists the ability ids crossed at that level).
func grant_xp(hero_id: StringName, amount: int) -> Dictionary:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return _failure(REASON_UNKNOWN_HERO, hero_id)
	if amount <= 0:
		return _failure(REASON_INVALID_AMOUNT, hero_id)
	var outcome: Dictionary = state.progression.grant_xp(amount)
	var ok: bool = bool(outcome.get("ok", false))
	outcome["hero_id"] = hero_id
	outcome["player_id"] = state.player_id
	outcome["unlocks"] = [] as Array[StringName]
	if not ok:
		outcome["reason"] = REASON_INVALID_AMOUNT if outcome.get("reason") == HeroProgression.REASON_INVALID_AMOUNT else StringName(outcome.get("reason", &""))
		return outcome

	var unlocks: Array[StringName] = []
	var gained: int = int(outcome.get("gained", 0))
	var total_xp: int = int(outcome.get("total_xp", 0))
	var level: int = int(outcome.get("level", 1))
	EventBus.publish(TOPIC_HERO_XP_GAINED, {
		"hero_id": hero_id,
		"player_id": state.player_id,
		"amount": gained,
		"total_xp": total_xp,
		"level": level,
	})
	var previous_level: int = int(outcome.get("previous_level", level))
	for level_up: Dictionary in outcome.get("level_ups", []) as Array:
		var new_level: int = int(level_up.get("level", level))
		var new_unlocks: Array[StringName] = state.ability_tree.get_newly_unlocked(previous_level, new_level)
		for ability_id: StringName in new_unlocks:
			unlocks.append(ability_id)
		EventBus.publish(TOPIC_HERO_LEVELED_UP, {
			"hero_id": hero_id,
			"player_id": state.player_id,
			"level": new_level,
			"unlocks": new_unlocks,
			"bonuses": level_up.get("bonuses", {}),
		})
		previous_level = new_level
	outcome["unlocks"] = unlocks
	return outcome


## Directly sets a hero's level (e.g. debug/save hooks). Publishes
## `hero_leveled_up` for each level crossed upward.
func set_hero_level(hero_id: StringName, level: int, xp_into_level: int = 0) -> Dictionary:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return _failure(REASON_UNKNOWN_HERO, hero_id)
	if level < HeroProgression.MIN_LEVEL:
		return _failure(REASON_INVALID_LEVEL, hero_id)
	var previous_level: int = state.progression.get_level()
	state.progression.set_level(level, xp_into_level)
	var new_level: int = state.progression.get_level()
	var unlocks: Array[StringName] = []
	if new_level > previous_level:
		for crossed: int in range(previous_level + 1, new_level + 1):
			var crossed_unlocks: Array[StringName] = state.ability_tree.get_newly_unlocked(crossed - 1, crossed)
			for ability_id: StringName in crossed_unlocks:
				unlocks.append(ability_id)
			EventBus.publish(TOPIC_HERO_LEVELED_UP, {
				"hero_id": hero_id,
				"player_id": state.player_id,
				"level": crossed,
				"unlocks": crossed_unlocks,
				"bonuses": HeroProgression.get_level_bonuses_for(crossed, state.definition),
			})
	return {
		"ok": true,
		"reason": REASON_OK,
		"hero_id": hero_id,
		"player_id": state.player_id,
		"previous_level": previous_level,
		"level": new_level,
		"unlocks": unlocks,
		"total_xp": state.progression.get_total_xp(),
	}


func get_unlocked_abilities(hero_id: StringName) -> Array[StringName]:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return [] as Array[StringName]
	return state.ability_tree.get_unlocked_abilities(state.progression.get_level())


func get_ability_entries(hero_id: StringName) -> Array[Dictionary]:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return [] as Array[Dictionary]
	return state.ability_tree.get_entries()


static func _sort_ids(ids: Array[StringName]) -> void:
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))


func _ensure_content_loaded() -> void:
	if not _content_loaded:
		configure(null, null)


func _get_state(hero_id: StringName) -> HeroRpgState:
	_ensure_content_loaded()
	var value: Variant = _heroes.get(hero_id)
	return value as HeroRpgState if value is HeroRpgState else null


func _failure(reason: StringName, hero_id: StringName) -> Dictionary:
	return {"ok": false, "reason": reason, "hero_id": hero_id}


func _resolve_hero_key(definition: HeroDefinition, hero_instance_id: Variant) -> StringName:
	if hero_instance_id is StringName and (hero_instance_id as StringName) != &"":
		return hero_instance_id as StringName
	if hero_instance_id is String and not (hero_instance_id as String).is_empty():
		return StringName(hero_instance_id)
	if hero_instance_id is int:
		return StringName(str(hero_instance_id))
	return definition.hero_id


# --- Content registries ---

func get_relic_definition(relic_id: StringName) -> RelicDefinition:
	_ensure_content_loaded()
	var value: Variant = _relic_definitions.get(relic_id)
	return value as RelicDefinition if value is RelicDefinition else null


func get_relic_ids() -> Array[StringName]:
	_ensure_content_loaded()
	var ids: Array[StringName] = []
	for raw_key: Variant in _relic_definitions.keys():
		ids.append(raw_key as StringName)
	_sort_ids(ids)
	return ids


func get_relic_definitions() -> Dictionary:
	_ensure_content_loaded()
	return _relic_definitions.duplicate()


## Relics filtered by acquisition source (`map_collectible` or `temple`).
func get_relics_by_acquisition(acquisition: StringName) -> Array[RelicDefinition]:
	_ensure_content_loaded()
	var result: Array[RelicDefinition] = []
	var ids: Array[StringName] = get_relic_ids()
	for relic_id: StringName in ids:
		var relic: RelicDefinition = get_relic_definition(relic_id)
		if relic != null and relic.acquisition == acquisition:
			result.append(relic)
	return result


func get_hero_definition_by_id(hero_definition_id: StringName) -> HeroDefinition:
	_ensure_content_loaded()
	var value: Variant = _hero_definitions.get(hero_definition_id)
	return value as HeroDefinition if value is HeroDefinition else null


func get_hero_definition_ids() -> Array[StringName]:
	_ensure_content_loaded()
	var ids: Array[StringName] = []
	for raw_key: Variant in _hero_definitions.keys():
		ids.append(raw_key as StringName)
	_sort_ids(ids)
	return ids


## Resolves a RelicDefinition from an instance, registry id or `res://` path.
func resolve_relic(relic: Variant) -> RelicDefinition:
	_ensure_content_loaded()
	if relic is RelicDefinition:
		return relic as RelicDefinition
	if relic is StringName or relic is String:
		var key: String = String(relic)
		var from_registry: RelicDefinition = get_relic_definition(StringName(key))
		if from_registry != null:
			return from_registry
		if key.begins_with("res://") and ResourceLoader.exists(key):
			return ResourceLoader.load(key) as RelicDefinition
	return null


static func load_relic_definitions(directory: String = RELIC_DIRECTORY) -> Dictionary:
	return _index_definitions(null, directory, &"relic")


static func load_hero_definitions(directory: String = HERO_DIRECTORY) -> Dictionary:
	return _index_definitions(null, directory, &"hero")


static func _index_definitions(source: Variant, directory: String, kind: StringName) -> Dictionary:
	var indexed: Dictionary = {}
	var items: Array = []
	if source is Dictionary:
		for raw_key: Variant in (source as Dictionary).keys():
			items.append((source as Dictionary)[raw_key])
	elif source is Array:
		items = (source as Array).duplicate()
	else:
		var dir: DirAccess = DirAccess.open(directory)
		if dir != null:
			dir.list_dir_begin()
			var entry_name: String = dir.get_next()
			while entry_name != "":
				if not dir.current_is_dir() and entry_name.ends_with(".tres"):
					var path: String = "%s/%s" % [directory, entry_name]
					if ResourceLoader.exists(path):
						var loaded: Resource = ResourceLoader.load(path) as Resource
						if loaded != null:
							items.append(loaded)
				entry_name = dir.get_next()
			dir.list_dir_end()
	for item: Variant in items:
		if not (item is Resource):
			continue
		var resource: Resource = item as Resource
		if resource.has_method("is_valid") and not bool(resource.call("is_valid")):
			continue
		var id: StringName = &""
		if kind == &"relic" and resource is RelicDefinition:
			id = (resource as RelicDefinition).relic_id
		elif kind == &"hero" and resource is HeroDefinition:
			id = (resource as HeroDefinition).hero_id
		else:
			continue
		if id != &"" and not indexed.has(id):
			indexed[id] = resource
	return indexed


# --- Relics ---

## Collects [param relic] for [param hero_id]. [param source] optionally enforces
## the relic's acquisition channel (`map_collectible`, `temple` or `starting`).
## Publishes `relic_acquired` once per newly collected relic.
func collect_relic(
	hero_id: StringName,
	relic: Variant,
	player_id: int = -1,
	source: StringName = &""
) -> Dictionary:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return _failure(REASON_UNKNOWN_HERO, hero_id)
	var resolved: RelicDefinition = resolve_relic(relic)
	if resolved == null:
		return _failure(REASON_UNKNOWN_RELIC, hero_id)
	if source != &"" and source != SOURCE_ANY and source != SOURCE_STARTING and source != resolved.acquisition:
		var mismatch: Dictionary = _failure(REASON_SOURCE_MISMATCH, hero_id)
		mismatch["relic_id"] = resolved.relic_id
		mismatch["expected_source"] = resolved.acquisition
		mismatch["source"] = source
		return mismatch
	var outcome: Dictionary = state.relics.collect(resolved)
	outcome["hero_id"] = hero_id
	outcome["relic_id"] = resolved.relic_id
	if not bool(outcome.get("ok", false)):
		return outcome
	var effective_player: int = player_id if player_id >= 0 else state.player_id
	var effective_source: StringName = source if (source != &"" and source != SOURCE_ANY) else resolved.acquisition
	outcome["player_id"] = effective_player
	outcome["acquisition"] = resolved.acquisition
	outcome["source"] = effective_source
	outcome["bonuses"] = resolved.get_bonuses()
	EventBus.publish(TOPIC_RELIC_ACQUIRED, {
		"hero_id": hero_id,
		"relic_id": resolved.relic_id,
		"player_id": effective_player,
		"equipped": bool(outcome.get("equipped", false)),
		"slot_index": int(outcome.get("slot_index", -1)),
		"acquisition": resolved.acquisition,
		"source": effective_source,
	})
	return outcome


## Collects a world map-collectible relic (rejects temple relics).
func collect_map_relic(hero_id: StringName, relic: Variant, player_id: int = -1) -> Dictionary:
	return collect_relic(hero_id, relic, player_id, RelicDefinition.ACQUISITION_MAP_COLLECTIBLE)


## Collects a temple-stored relic (rejects map collectibles).
func collect_temple_relic(hero_id: StringName, relic: Variant, player_id: int = -1) -> Dictionary:
	return collect_relic(hero_id, relic, player_id, RelicDefinition.ACQUISITION_TEMPLE)


func equip_relic(hero_id: StringName, relic: Variant) -> Dictionary:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return _failure(REASON_UNKNOWN_HERO, hero_id)
	var resolved: RelicDefinition = resolve_relic(relic)
	if resolved == null:
		return _failure(REASON_UNKNOWN_RELIC, hero_id)
	var outcome: Dictionary = state.relics.equip(resolved)
	outcome["hero_id"] = hero_id
	return outcome


func unequip_relic(hero_id: StringName, relic_id: StringName) -> Dictionary:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return _failure(REASON_UNKNOWN_HERO, hero_id)
	var outcome: Dictionary = state.relics.unequip(relic_id)
	outcome["hero_id"] = hero_id
	return outcome


func has_relic(hero_id: StringName, relic_id: StringName) -> bool:
	var state: HeroRpgState = _get_state(hero_id)
	return state.relics.is_owned(relic_id) if state != null else false


func get_owned_relic_ids(hero_id: StringName) -> Array[StringName]:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return [] as Array[StringName]
	return state.relics.get_owned_ids()


func get_equipped_relic_ids(hero_id: StringName) -> Array[StringName]:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return [] as Array[StringName]
	return state.relics.get_equipped_ids()


func get_relic_bonuses(hero_id: StringName) -> Dictionary:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return {}
	return state.relics.get_global_bonuses()


func get_relic_bonus(hero_id: StringName, key: String) -> float:
	var state: HeroRpgState = _get_state(hero_id)
	return state.relics.get_bonus(key) if state != null else 0.0


# --- Command aura, relic income, event hooks ---

## Command aura modifiers for [param hero_id]: radius scaled by equipped relics,
## morale bonus and damage multiplier from the hero definition.
func get_command_aura(hero_id: StringName) -> Dictionary:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return {}
	var definition: HeroDefinition = state.definition
	var base_radius: float = _read_float(definition, "command_aura_radius", DEFAULT_COMMAND_AURA_RADIUS)
	var radius_multiplier: float = state.relics.get_effective_multiplier(AURA_RADIUS_BONUS_KEY)
	return {
		"hero_id": hero_id,
		"player_id": state.player_id,
		"hero_class": _read_string_name(definition, "hero_class", DEFAULT_HERO_CLASS),
		"level": state.progression.get_level(),
		"base_radius": base_radius,
		"radius": base_radius * radius_multiplier,
		"radius_multiplier": radius_multiplier,
		"morale_bonus": _read_float(definition, "command_aura_morale_bonus", DEFAULT_COMMAND_AURA_MORALE_BONUS),
		"damage_multiplier": _read_float(definition, "command_aura_damage_multiplier", DEFAULT_COMMAND_AURA_DAMAGE_MULTIPLIER),
	}


func get_command_aura_radius(hero_id: StringName) -> float:
	return float(get_command_aura(hero_id).get("radius", 0.0))


func get_command_aura_morale_bonus(hero_id: StringName) -> float:
	return float(get_command_aura(hero_id).get("morale_bonus", 0.0))


func get_command_aura_damage_multiplier(hero_id: StringName) -> float:
	return float(get_command_aura(hero_id).get("damage_multiplier", 1.0))


func is_in_command_aura(hero_id: StringName, hero_position: Vector3, unit_position: Vector3) -> bool:
	var aura: Dictionary = get_command_aura(hero_id)
	if aura.is_empty():
		return false
	return _flat_distance(hero_position, unit_position) <= float(aura.get("radius", 0.0))


## Resolves which allied units stand inside the hero's command aura. Each entry
## of [param allies] may be a Dictionary with `position` (and optional `id` /
## `entity_id`) or an Object exposing `global_position` (or `position`).
func apply_command_aura(hero_id: StringName, hero_position: Vector3, allies: Array) -> Dictionary:
	var aura: Dictionary = get_command_aura(hero_id)
	if aura.is_empty():
		return {"hero_id": hero_id, "radius": 0.0, "morale_bonus": 0.0, "damage_multiplier": 1.0, "affected_ids": [], "affected_count": 0, "modifiers": {}}
	var radius: float = float(aura.get("radius", 0.0))
	var morale_bonus: float = float(aura.get("morale_bonus", 0.0))
	var damage_multiplier: float = float(aura.get("damage_multiplier", 1.0))
	var affected_ids: Array = []
	var modifiers: Dictionary = {}
	for index: int in range(allies.size()):
		var ally: Variant = allies[index]
		var position: Vector3 = Vector3.INF
		var unit_id: Variant = index
		if ally is Dictionary:
			var ally_dict: Dictionary = ally as Dictionary
			var raw_position: Variant = ally_dict.get("position", null)
			if raw_position is Vector3:
				position = raw_position as Vector3
			unit_id = ally_dict.get("id", ally_dict.get("entity_id", index))
		elif ally is Object:
			var ally_object: Object = ally as Object
			var raw_object_position: Variant = ally_object.get("global_position")
			if raw_object_position is Vector3:
				position = raw_object_position as Vector3
			else:
				raw_object_position = ally_object.get("position")
				if raw_object_position is Vector3:
					position = raw_object_position as Vector3
			var raw_id: Variant = ally_object.get("entity_id")
			unit_id = raw_id if raw_id != null else index
		if not position.is_finite() or _flat_distance(hero_position, position) > radius:
			continue
		affected_ids.append(unit_id)
		modifiers[unit_id] = {"morale_bonus": morale_bonus, "damage_multiplier": damage_multiplier}
	return {
		"hero_id": hero_id,
		"radius": radius,
		"morale_bonus": morale_bonus,
		"damage_multiplier": damage_multiplier,
		"affected_ids": affected_ids,
		"affected_count": affected_ids.size(),
		"modifiers": modifiers,
	}


## Per-second passive income from equipped relics. The world hook applies
## `gold_income_multiplier` to building gold income and [method take_pending_mana]
## to the player's mana pool.
func get_relic_income(hero_id: StringName) -> Dictionary:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return {"mana_per_second": 0.0, "gold_income_multiplier": 1.0, "gold_income_multiplier_bonus": 0.0}
	var gold_bonus: float = state.relics.get_bonus("gold_income_multiplier")
	return {
		"mana_per_second": state.relics.get_bonus("mana_per_second"),
		"gold_income_multiplier": 1.0 + gold_bonus,
		"gold_income_multiplier_bonus": gold_bonus,
	}


## Advances passive relic income (mana per second) for every registered hero.
func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	_ensure_content_loaded()
	for raw_key: Variant in _heroes.keys():
		var state: HeroRpgState = _heroes[raw_key] as HeroRpgState
		var mana_per_second: float = state.relics.get_bonus("mana_per_second")
		if mana_per_second <= 0.0:
			continue
		state.pending_mana_fraction += mana_per_second * delta
		var whole: int = int(floor(state.pending_mana_fraction + MANA_EPSILON))
		if whole > 0:
			state.pending_mana_units += whole
			state.pending_mana_fraction = maxf(state.pending_mana_fraction - float(whole), 0.0)


func get_pending_mana(hero_id: StringName) -> int:
	var state: HeroRpgState = _get_state(hero_id)
	return state.pending_mana_units if state != null else 0


## Returns and clears the whole mana units accumulated by [method advance].
func take_pending_mana(hero_id: StringName) -> int:
	var state: HeroRpgState = _get_state(hero_id)
	if state == null:
		return 0
	var units: int = state.pending_mana_units
	state.pending_mana_units = 0
	return units


## Toggles EventBus XP hooks. When enabled, `unit_died` payloads carrying
## `killer_hero_id` grant `xp_reward`/`xp` (default [constant DEFAULT_KILL_XP])
## and `combat_hit` payloads carrying `attacker_hero_id` grant `xp_reward` or
## `round(damage * DEFAULT_XP_PER_DAMAGE)`.
func enable_event_bus_hooks(enabled: bool = true) -> void:
	if enabled == _event_hooks_enabled:
		return
	_event_hooks_enabled = enabled
	if enabled:
		EventBus.subscribe(TOPIC_UNIT_DIED, _on_unit_died_event)
		EventBus.subscribe(TOPIC_COMBAT_HIT, _on_combat_hit_event)
	else:
		EventBus.unsubscribe(TOPIC_UNIT_DIED, _on_unit_died_event)
		EventBus.unsubscribe(TOPIC_COMBAT_HIT, _on_combat_hit_event)


func is_event_bus_hooks_enabled() -> bool:
	return _event_hooks_enabled


func _on_unit_died_event(payload: Dictionary) -> void:
	var hero_id: StringName = _hero_key_from_payload(payload.get("killer_hero_id"))
	if hero_id == &"":
		return
	var raw_reward: Variant = payload.get("xp_reward", payload.get("xp", DEFAULT_KILL_XP))
	var amount: int = int(raw_reward) if (raw_reward is int or raw_reward is float) else DEFAULT_KILL_XP
	if amount > 0:
		grant_xp(hero_id, amount)


func _on_combat_hit_event(payload: Dictionary) -> void:
	var hero_id: StringName = _hero_key_from_payload(payload.get("attacker_hero_id"))
	if hero_id == &"":
		return
	var amount: int = 0
	var raw_reward: Variant = payload.get("xp_reward", null)
	if raw_reward is int or raw_reward is float:
		amount = int(raw_reward)
	else:
		var raw_damage: Variant = payload.get("damage", 0.0)
		if raw_damage is int or raw_damage is float:
			amount = int(round(float(raw_damage) * DEFAULT_XP_PER_DAMAGE))
	if amount > 0:
		grant_xp(hero_id, amount)


func _hero_key_from_payload(raw: Variant) -> StringName:
	if raw is StringName:
		return raw as StringName if _heroes.has(raw as StringName) else &""
	if raw is String:
		var key: StringName = StringName(raw)
		return key if _heroes.has(key) else &""
	if raw is int:
		var int_key: StringName = StringName(str(raw))
		return int_key if _heroes.has(int_key) else &""
	return &""


func _flat_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _read_string_name_array(definition: HeroDefinition, property: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	if definition == null:
		return result
	var raw: Variant = definition.get(property)
	if not (raw is Array):
		return result
	for item: Variant in raw as Array:
		if item is StringName and (item as StringName) != &"":
			result.append(item as StringName)
		elif item is String and not (item as String).is_empty():
			result.append(StringName(item))
	return result


func _read_float(definition: HeroDefinition, property: StringName, fallback: float) -> float:
	if definition == null:
		return fallback
	var raw: Variant = definition.get(property)
	if raw is int or raw is float:
		return float(raw)
	return fallback


func _read_string_name(definition: HeroDefinition, property: StringName, fallback: StringName) -> StringName:
	if definition == null:
		return fallback
	var raw: Variant = definition.get(property)
	if raw is StringName and (raw as StringName) != &"":
		return raw as StringName
	return fallback
