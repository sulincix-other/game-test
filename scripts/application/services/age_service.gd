class_name AgeService
extends Node
## Server-side per-player age progression: current age, one active advance per
## player, deterministic timers, age perks and population bonus.
##
## Pure simulation state: the service never touches resources. Callers validate
## affordability and pay [method AgeDefinition.get_advance_cost] around
## [method start_advance] (check, pay atomically, start; refund if start fails).
## Auto-processing is OFF by default; the world ticks [method advance] after
## research/production (or enables it through [method set_auto_process]).

signal age_advance_started(player_id: int, target_age_id: StringName)
signal age_advanced(player_id: int, previous_age_id: StringName, new_age_id: StringName)

const REASON_OK: StringName = &"ok"
const REASON_MAX_AGE: StringName = &"max_age"
const REASON_ADVANCING: StringName = &"advancing"
const REASON_MISSING_BUILDING: StringName = &"missing_building"
const REASON_MIN_BUILDINGS: StringName = &"min_buildings"
const REASON_MISSING_TECH: StringName = &"missing_tech"
## Float residue absorbed so exact-duration steps complete reliably.
const COMPLETION_EPSILON: float = 0.000001


class PlayerAgeState:
	extends RefCounted
	var current_index: int = 0
	var advancing_to_index: int = -1
	var elapsed: float = 0.0


var _ages: Array[AgeDefinition] = []      # sorted by order ascending
var _players: Dictionary = {}             # int player_id -> PlayerAgeState
var _auto_process: bool = false
var _starting_index: int = 0              # index in _ages every new player starts at
var _starting_id: StringName = &""        # canonical starting age id (&"" = first age)


func _ready() -> void:
	set_physics_process(_auto_process)


func _physics_process(delta: float) -> void:
	advance(delta)


## Installs [param age_definitions] (Array of [AgeDefinition] or Dictionary
## id -> definition), sorted by [member AgeDefinition.order] ascending, and
## clears all per-player state. [param starting_age_id] optionally selects the
## age every newly configured/reset player starts in (empty or unknown falls
## back to the lowest-order age); when omitted, a previously selected starting
## age is kept if it still exists in the new definitions.
func configure(age_definitions: Variant, starting_age_id: StringName = &"") -> void:
	_ages.clear()
	_players.clear()
	_starting_index = 0
	var requested_id: StringName = starting_age_id
	if String(requested_id).is_empty():
		requested_id = _starting_id
	_starting_id = &""
	if age_definitions == null:
		return
	var definitions: Array[AgeDefinition] = []
	if age_definitions is Dictionary:
		var dictionary: Dictionary = age_definitions as Dictionary
		for raw_key: Variant in dictionary.keys():
			var value: Variant = dictionary[raw_key]
			if value is AgeDefinition:
				definitions.append(value as AgeDefinition)
	elif age_definitions is Array:
		for item: Variant in age_definitions as Array:
			if item is AgeDefinition:
				definitions.append(item as AgeDefinition)
	# Insertion sort by order keeps input order for equal orders.
	for index: int in range(1, definitions.size()):
		var cursor: int = index
		while cursor > 0 and definitions[cursor].order < definitions[cursor - 1].order:
			var swap: AgeDefinition = definitions[cursor - 1]
			definitions[cursor - 1] = definitions[cursor]
			definitions[cursor] = swap
			cursor -= 1
	_ages = definitions
	if _ages.is_empty():
		return
	var resolved_index: int = _find_age_index(requested_id)
	if resolved_index < 0:
		return
	_starting_index = resolved_index
	_starting_id = _ages[_starting_index].age_id


## Selects the age newly configured/reset players start in. Validates against
## the configured ages, so call it after [method configure]. Unknown/empty ids
## return false and keep the current selection. Players already configured keep
## their progress (use [method reset_player] to restart them at the new age).
func set_starting_age(age_id: StringName) -> bool:
	if _ages.is_empty():
		return false
	var index: int = _find_age_index(age_id)
	if index < 0:
		return false
	_starting_index = index
	_starting_id = _ages[index].age_id
	return true


## Resolved starting age id (&"" when no ages are configured).
func get_starting_age() -> StringName:
	if _ages.is_empty():
		return &""
	return _ages[clampi(_starting_index, 0, _ages.size() - 1)].age_id


## Order of the configured starting age (0 when no ages are configured).
func get_starting_age_order() -> int:
	if _ages.is_empty():
		return 0
	return _ages[clampi(_starting_index, 0, _ages.size() - 1)].order


func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_physics_process(enabled)


func is_auto_process() -> bool:
	return _auto_process


## Initializes [param player_id] at the configured starting age (first age by
## default). Idempotent: existing progress is preserved.
func configure_player(player_id: int) -> void:
	if not _players.has(player_id):
		_players[player_id] = _make_player_state()


## Returns [param player_id] to the configured starting age and discards any
## active advance.
func reset_player(player_id: int) -> void:
	_players[player_id] = _make_player_state()


func get_current_age(player_id: int) -> StringName:
	var definition: AgeDefinition = get_current_age_definition(player_id)
	if definition == null:
		return &""
	return definition.age_id


func get_current_age_definition(player_id: int) -> AgeDefinition:
	if _ages.is_empty():
		return null
	return _ages[_current_index(player_id)]


func get_current_age_order(player_id: int) -> int:
	var definition: AgeDefinition = get_current_age_definition(player_id)
	if definition == null:
		return 0
	return definition.order


## Next age definition, or null when the player is already at the final age.
func get_next_age_definition(player_id: int) -> AgeDefinition:
	if _ages.is_empty():
		return null
	var next_index: int = _current_index(player_id) + 1
	if next_index >= _ages.size():
		return null
	return _ages[next_index]


func is_advancing(player_id: int) -> bool:
	var state: PlayerAgeState = _get_state(player_id)
	return state != null and state.advancing_to_index >= 0 and state.advancing_to_index < _ages.size()


## Target age id of the active advance, or &"" when idle.
func get_advancing_to(player_id: int) -> StringName:
	var target: AgeDefinition = _get_advancing_target(player_id)
	if target == null:
		return &""
	return target.age_id


## Advance progress in [0.0, 1.0]; 0.0 when not advancing.
func get_advance_progress(player_id: int) -> float:
	var target: AgeDefinition = _get_advancing_target(player_id)
	var state: PlayerAgeState = _get_state(player_id)
	if target == null or state == null:
		return 0.0
	return clampf(state.elapsed / target.advance_time_seconds, 0.0, 1.0)


## Seconds remaining on the active advance; 0.0 when not advancing.
func get_advance_remaining(player_id: int) -> float:
	var target: AgeDefinition = _get_advancing_target(player_id)
	var state: PlayerAgeState = _get_state(player_id)
	if target == null or state == null:
		return 0.0
	return clampf(target.advance_time_seconds - state.elapsed, 0.0, target.advance_time_seconds)


## Gate for advancing to the next age. Reasons: ok, max_age, advancing,
## missing_building (any required building of the next age is not completed),
## min_buildings (fewer completed buildings than the age requires) and
## missing_tech (any required_techs entry not in [param researched_techs]).
## [param researched_techs] is optional for backwards compatibility.
func can_start_advance(
	player_id: int,
	completed_buildings: Array[StringName],
	researched_techs: Array[StringName] = []
) -> Dictionary:
	if _ages.is_empty():
		return {"ok": false, "reason": REASON_MAX_AGE}
	var state: PlayerAgeState = _get_state(player_id)
	if state != null and state.advancing_to_index >= 0:
		return {"ok": false, "reason": REASON_ADVANCING}
	var next_index: int = _current_index(player_id) + 1
	if next_index >= _ages.size():
		return {"ok": false, "reason": REASON_MAX_AGE}
	var next_definition: AgeDefinition = _ages[next_index]
	for required: StringName in next_definition.required_buildings:
		if not _has_completed_family_building(completed_buildings, required):
			return {"ok": false, "reason": REASON_MISSING_BUILDING}
	if completed_buildings.size() < next_definition.min_buildings:
		return {"ok": false, "reason": REASON_MIN_BUILDINGS}
	for required_tech: StringName in next_definition.required_techs:
		if not researched_techs.has(required_tech):
			return {"ok": false, "reason": REASON_MISSING_TECH}
	return {"ok": true, "reason": REASON_OK}


## True when [param completed_buildings] contains [param required] directly or
## any tier in its primary upgrade family (e.g. Veteran/Elite Barracks satisfy
## a base Barracks age requirement).
func _has_completed_family_building(completed_buildings: Array[StringName], required: StringName) -> bool:
	if completed_buildings.has(required):
		return true
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(required)
	for family_id: StringName in family:
		if completed_buildings.has(family_id):
			return true
	return false


## Starts advancing to the next age when [method can_start_advance] allows it.
## Emits [signal age_advance_started]. Costs are handled by the caller.
func start_advance(
	player_id: int,
	completed_buildings: Array[StringName],
	researched_techs: Array[StringName] = []
) -> Dictionary:
	var check: Dictionary = can_start_advance(player_id, completed_buildings, researched_techs)
	if not bool(check.get("ok", false)):
		return check
	var state: PlayerAgeState = _ensure_state(player_id)
	state.current_index = clampi(state.current_index, 0, _ages.size() - 1)
	state.advancing_to_index = state.current_index + 1
	state.elapsed = 0.0
	age_advance_started.emit(player_id, _ages[state.advancing_to_index].age_id)
	return {"ok": true, "reason": REASON_OK}


## Deterministic tick: advances every active age advance by [param delta] seconds
## and completes those that reach the target age's advance_time_seconds.
## Non-finite or non-positive deltas are ignored. Excess time is discarded, each
## advance completes once and emits [signal age_advanced] after all timers have
## been updated (so listeners may start the next advance safely).
func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _ages.is_empty():
		return
	var completions: Array[Dictionary] = []
	for raw_player_id: Variant in _players.keys():
		var completion: Dictionary = _advance_player_state(int(raw_player_id), delta)
		if not completion.is_empty():
			completions.append(completion)
	for completion: Dictionary in completions:
		age_advanced.emit(
			int(completion["player_id"]),
			completion["previous_id"] as StringName,
			completion["new_id"] as StringName
		)


## Advances only [param player_id]'s active age advance by [param delta] seconds
## (used when a player-specific speed multiplier scales age progress).
func advance_player(player_id: int, delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _ages.is_empty():
		return
	var completion: Dictionary = _advance_player_state(player_id, delta)
	if not completion.is_empty():
		age_advanced.emit(
			int(completion["player_id"]),
			completion["previous_id"] as StringName,
			completion["new_id"] as StringName
		)


func _advance_player_state(player_id: int, delta: float) -> Dictionary:
	var state: PlayerAgeState = _players.get(player_id) as PlayerAgeState
	if state == null or state.advancing_to_index < 0 or state.advancing_to_index >= _ages.size():
		return {}
	var target: AgeDefinition = _ages[state.advancing_to_index]
	if not is_finite(target.advance_time_seconds) or target.advance_time_seconds <= 0.0:
		# Defensive: an unknown or malformed target cannot progress.
		state.advancing_to_index = -1
		state.elapsed = 0.0
		return {}
	state.elapsed += delta
	if state.elapsed + COMPLETION_EPSILON < target.advance_time_seconds:
		return {}
	var previous_id: StringName = _ages[clampi(state.current_index, 0, _ages.size() - 1)].age_id
	state.current_index = state.advancing_to_index
	state.advancing_to_index = -1
	state.elapsed = 0.0
	return {
		"player_id": player_id,
		"previous_id": previous_id,
		"new_id": target.age_id,
	}


## Active age perks of the player's current age (all 10 canonical effect keys).
## Neutral defaults when no ages are configured.
func get_perk_effects(player_id: int) -> Dictionary:
	var definition: AgeDefinition = get_current_age_definition(player_id)
	if definition == null:
		var empty: Dictionary = {}
		return SkirmishTechBonuses.combine_effects(empty, empty)
	return definition.get_perk_effects()


func get_population_bonus(player_id: int) -> int:
	var definition: AgeDefinition = get_current_age_definition(player_id)
	if definition == null:
		return 0
	return definition.population_bonus


func _get_state(player_id: int) -> PlayerAgeState:
	return _players.get(player_id) as PlayerAgeState


func _ensure_state(player_id: int) -> PlayerAgeState:
	configure_player(player_id)
	return _players[player_id] as PlayerAgeState


func _current_index(player_id: int) -> int:
	var state: PlayerAgeState = _get_state(player_id)
	if state == null:
		if _ages.is_empty():
			return 0
		return clampi(_starting_index, 0, _ages.size() - 1)
	return clampi(state.current_index, 0, maxi(_ages.size() - 1, 0))


func _make_player_state() -> PlayerAgeState:
	var state := PlayerAgeState.new()
	if not _ages.is_empty():
		state.current_index = clampi(_starting_index, 0, _ages.size() - 1)
	return state


func _find_age_index(age_id: StringName) -> int:
	if String(age_id).is_empty():
		return -1
	for index: int in range(_ages.size()):
		if _ages[index].age_id == age_id:
			return index
	return -1


func _get_advancing_target(player_id: int) -> AgeDefinition:
	if _ages.is_empty():
		return null
	var state: PlayerAgeState = _get_state(player_id)
	if state == null or state.advancing_to_index < 0 or state.advancing_to_index >= _ages.size():
		return null
	return _ages[state.advancing_to_index]
