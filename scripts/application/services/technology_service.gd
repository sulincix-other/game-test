class_name TechnologyService
extends Node
## Server-side per-player technology research: one active research per player,
## deterministic timers, completed-tech tracking and aggregated effect lookups.
##
## Pure simulation state: the service never touches resources. Callers validate
## affordability and pay [method TechnologyDefinition.get_cost] around
## [method start_research] (check first, pay atomically, then start).
##
## Note: [method Node.get_tree] is reserved by Godot and cannot be overridden by
## scripts, so the configured [TechnologyTree] is exposed through
## [method get_technology_tree] instead of `get_tree()`.

signal research_started(player_id: int, tech_id: StringName)
signal research_completed(player_id: int, tech_id: StringName)
signal research_canceled(player_id: int, tech_id: StringName)

const REASON_OK: StringName = &"ok"
const REASON_UNKNOWN_TECH: StringName = &"unknown_tech"
const REASON_ALREADY_RESEARCHED: StringName = &"already_researched"
const REASON_MISSING_PREREQUISITE: StringName = &"missing_prerequisite"
const REASON_MISSING_BUILDING: StringName = &"missing_building"
const REASON_RESEARCH_IN_PROGRESS: StringName = &"research_in_progress"
const REASON_NOT_IN_PROGRESS: StringName = &"not_in_progress"
## Float residue absorbed so exact-duration steps complete reliably.
const COMPLETION_EPSILON: float = 0.000001


class PlayerResearchState:
	extends RefCounted
	var researched: Array[StringName] = []
	var active_tech_id: StringName = &""
	var elapsed: float = 0.0


var _tree: TechnologyTree = null
var _players: Dictionary = {}          # int player_id -> PlayerResearchState
var _auto_process: bool = true


func _ready() -> void:
	set_physics_process(_auto_process)


func _physics_process(delta: float) -> void:
	advance(delta)


## Installs [param tree] and clears all per-player research state.
func configure(tree: TechnologyTree) -> void:
	_tree = tree
	_players.clear()


## Returns the configured tree. Named `get_technology_tree` because
## [method Node.get_tree] cannot be overridden in GDScript.
func get_technology_tree() -> TechnologyTree:
	return _tree


## Enables/disables automatic [_physics_process] ticking (disable in tests that
## drive [method advance] manually).
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_physics_process(enabled)


func is_auto_process() -> bool:
	return _auto_process


## Initializes empty research state for [param player_id]. Idempotent: existing
## progress is preserved.
func configure_player(player_id: int) -> void:
	if not _players.has(player_id):
		_players[player_id] = PlayerResearchState.new()


## Clears completed techs and discards any active research for [param player_id].
func reset_player(player_id: int) -> void:
	_players[player_id] = PlayerResearchState.new()


## Copy of completed technology ids in completion order.
func get_researched(player_id: int) -> Array[StringName]:
	var result: Array[StringName] = []
	var state: PlayerResearchState = _get_state(player_id)
	if state != null:
		for tech_id: StringName in state.researched:
			result.append(tech_id)
	return result


func is_researched(player_id: int, tech_id: StringName) -> bool:
	var state: PlayerResearchState = _get_state(player_id)
	return state != null and not String(tech_id).is_empty() and state.researched.has(tech_id)


## Active technology id, or &"" when idle.
func get_active_research(player_id: int) -> StringName:
	var state: PlayerResearchState = _get_state(player_id)
	if state == null:
		return &""
	return state.active_tech_id


## Active research progress in [0.0, 1.0]; 0.0 when idle.
func get_active_progress(player_id: int) -> float:
	var definition: TechnologyDefinition = _get_active_definition(player_id)
	var state: PlayerResearchState = _get_state(player_id)
	if definition == null or state == null:
		return 0.0
	return clampf(state.elapsed / definition.research_time_seconds, 0.0, 1.0)


## Seconds remaining on the active research; 0.0 when idle.
func get_active_remaining(player_id: int) -> float:
	var definition: TechnologyDefinition = _get_active_definition(player_id)
	var state: PlayerResearchState = _get_state(player_id)
	if definition == null or state == null:
		return 0.0
	return clampf(definition.research_time_seconds - state.elapsed, 0.0, definition.research_time_seconds)


## Expands completed building ids with every tier in their primary upgrade
## family so an upgraded Barracks/Archery Range/Stable satisfies its base
## building's technology host requirement.
func _expand_tier_family_buildings(completed_buildings: Array[StringName]) -> Array[StringName]:
	var expanded: Array[StringName] = []
	for building_id: StringName in completed_buildings:
		var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
		if family.is_empty():
			if not expanded.has(building_id):
				expanded.append(building_id)
			continue
		for family_id: StringName in family:
			if not expanded.has(family_id):
				expanded.append(family_id)
	return expanded


## Gate for starting research. Rejects with &"research_in_progress" while any
## research is active, otherwise defers to [method TechnologyTree.can_research].
func can_start_research(
	player_id: int,
	tech_id: StringName,
	completed_buildings: Array[StringName]
) -> Dictionary:
	if _tree == null:
		return {"ok": false, "reason": REASON_UNKNOWN_TECH}
	var state: PlayerResearchState = _get_state(player_id)
	if state != null and state.active_tech_id != &"":
		return {"ok": false, "reason": REASON_RESEARCH_IN_PROGRESS}
	var researched: Array[StringName] = []
	if state != null:
		researched = state.researched
	return _tree.can_research(tech_id, researched, _expand_tier_family_buildings(completed_buildings))


## Starts research when [method can_start_research] allows it. Emits
## [signal research_started]. Costs are handled by the caller, not here.
func start_research(
	player_id: int,
	tech_id: StringName,
	completed_buildings: Array[StringName]
) -> Dictionary:
	var check: Dictionary = can_start_research(player_id, tech_id, completed_buildings)
	if not bool(check.get("ok", false)):
		return check
	var state: PlayerResearchState = _ensure_state(player_id)
	state.active_tech_id = tech_id
	state.elapsed = 0.0
	research_started.emit(player_id, tech_id)
	return {"ok": true, "reason": REASON_OK}


## Side-effect-free validation for canceling active research. Only the exact
## tech currently being researched by [param player_id] can be canceled;
## completed techs, idle players and other techs reject without mutation.
func can_cancel_research(player_id: int, tech_id: StringName) -> Dictionary:
	if _tree == null or _tree.get_definition(tech_id) == null:
		return {"ok": false, "reason": REASON_UNKNOWN_TECH}
	var state: PlayerResearchState = _get_state(player_id)
	if state == null:
		return {"ok": false, "reason": REASON_NOT_IN_PROGRESS}
	if state.researched.has(tech_id):
		return {"ok": false, "reason": REASON_ALREADY_RESEARCHED}
	if state.active_tech_id == &"" or state.active_tech_id != tech_id:
		return {"ok": false, "reason": REASON_NOT_IN_PROGRESS}
	return {"ok": true, "reason": REASON_OK}


## Stops the active research of [param player_id] when it matches [param
## tech_id]: progress resets to 0, the tech stays unresearched/restartable and
## no effects are applied. Emits [signal research_canceled]. Resource refunds
## are handled by the caller, not here.
func cancel_research(player_id: int, tech_id: StringName) -> Dictionary:
	var check: Dictionary = can_cancel_research(player_id, tech_id)
	if not bool(check.get("ok", false)):
		return check
	var state: PlayerResearchState = _ensure_state(player_id)
	state.active_tech_id = &""
	state.elapsed = 0.0
	research_canceled.emit(player_id, tech_id)
	return {"ok": true, "reason": REASON_OK}


## Deterministic tick: advances every active research by [param delta] seconds
## and completes those that reach their research time. Invalid or non-positive
## deltas are ignored. Excess time beyond completion is discarded and each
## research completes once, emitting [signal research_completed].
func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _tree == null:
		return
	var completions: Array[Dictionary] = []
	for raw_player_id: Variant in _players.keys():
		var completion: Dictionary = _advance_player_state(int(raw_player_id), delta)
		if not completion.is_empty():
			completions.append(completion)
	for completion: Dictionary in completions:
		research_completed.emit(int(completion["player_id"]), completion["tech_id"] as StringName)


## Advances only [param player_id]'s active research by [param delta] seconds
## (used when a player-specific speed multiplier scales research progress).
func advance_player(player_id: int, delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _tree == null:
		return
	var completion: Dictionary = _advance_player_state(player_id, delta)
	if not completion.is_empty():
		research_completed.emit(int(completion["player_id"]), completion["tech_id"] as StringName)


func _advance_player_state(player_id: int, delta: float) -> Dictionary:
	var state: PlayerResearchState = _players.get(player_id) as PlayerResearchState
	if state == null or state.active_tech_id == &"":
		return {}
	var definition: TechnologyDefinition = _tree.get_definition(state.active_tech_id)
	if definition == null or definition.research_time_seconds <= 0.0:
		# Defensive: an unknown or malformed active entry cannot progress.
		state.active_tech_id = &""
		state.elapsed = 0.0
		return {}
	state.elapsed += delta
	if state.elapsed + COMPLETION_EPSILON < definition.research_time_seconds:
		return {}
	var completed_id: StringName = state.active_tech_id
	state.active_tech_id = &""
	state.elapsed = 0.0
	if not state.researched.has(completed_id):
		state.researched.append(completed_id)
	return {"player_id": player_id, "tech_id": completed_id}


## Aggregated effects of the player's completed technologies. Every known effect
## key is present with its neutral default when nothing is researched.
func get_effects(player_id: int) -> Dictionary:
	if _tree == null:
		return _neutral_effects()
	var state: PlayerResearchState = _get_state(player_id)
	if state == null:
		var none: Array[StringName] = []
		return _tree.aggregate_effects(none)
	return _tree.aggregate_effects(state.researched)


## Aggregated multiplier for [param key]; 1.0 when unknown or no tree.
func get_effect_multiplier(player_id: int, key: String) -> float:
	return float(get_effects(player_id).get(key, 1.0))


## Aggregated additive bonus for [param key]; 0.0 when unknown or no tree.
func get_effect_bonus(player_id: int, key: String) -> float:
	return float(get_effects(player_id).get(key, 0.0))


func _neutral_effects() -> Dictionary:
	var result: Dictionary = {}
	for key: String in TechnologyDefinition.MULTIPLIER_EFFECT_KEYS:
		result[key] = 1.0
	for key: String in TechnologyDefinition.ADDITIVE_EFFECT_KEYS:
		result[key] = 0.0
	return result


func _get_state(player_id: int) -> PlayerResearchState:
	return _players.get(player_id) as PlayerResearchState


func _ensure_state(player_id: int) -> PlayerResearchState:
	configure_player(player_id)
	return _players[player_id] as PlayerResearchState


func _get_active_definition(player_id: int) -> TechnologyDefinition:
	var state: PlayerResearchState = _get_state(player_id)
	if state == null or state.active_tech_id == &"" or _tree == null:
		return null
	var definition: TechnologyDefinition = _tree.get_definition(state.active_tech_id)
	if definition == null or definition.research_time_seconds <= 0.0:
		return null
	return definition
