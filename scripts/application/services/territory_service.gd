class_name TerritoryService
extends RefCounted
## Server-authoritative territory controller for SkirmishWorld (P0-04).
##
## Owns the runtime state of every placed capture site (owner team, capture
## progress, capturing team, contested flag), the per-team scores, the elapsed
## match clock and victory resolution. All rules delegate to [TerritoryRules]
## and [TerritoryVictoryRules]; this service only gathers unit presence from
## the world, applies state transitions and reports events back to the world.
##
## Matches are unlimited: there is no countdown and elapsed time never ends a
## match. [signal time_warning] is kept only for API compatibility and is never
## emitted.
##
## Disabled by default so legacy worlds without territory options behave
## exactly as before (no sites, no score victory).

signal site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int)
signal site_contested_changed(site_id: StringName, contested: bool)
signal score_changed(team_id: int, score: float)
## Legacy compatibility signal: unlimited matches never emit a timer warning.
signal time_warning(seconds_remaining: float)
## Emitted when territory rules decide a winner. reason is one of the
## TerritoryVictoryRules REASON_* constants.
signal victory_decided(winner_team_id: int, reason: StringName)
## Emitted when an owned site pays its income trickle to [param player_id].
signal site_income_paid(site_id: StringName, player_id: int, income: Dictionary)

const OPTION_ENABLED: String = "territory_enabled"
const OPTION_TIME_LIMIT: String = "match_time_limit_seconds"
const OPTION_SCORE_TARGET: String = "score_target"
const SITE_ID_PREFIX: String = "site."
const EXCLUDE_NAVAL: bool = true

var _enabled: bool = false
var _world: Node = null
var _definitions: Array[CaptureSiteDefinition] = []
var _definition_by_id: Dictionary = {}
var _sites: Dictionary = {}          # site_id StringName -> runtime state Dictionary
var _site_order: Array[StringName] = []
var _team_scores: Dictionary = {}    # int team_id -> float score
var _last_floor_scores: Dictionary = {}
var _clock: Dictionary = TerritoryVictoryRules.make_state(
	TerritoryVictoryRules.DEFAULT_TIME_LIMIT_SECONDS, TerritoryVictoryRules.DEFAULT_SCORE_TARGET
)
var _finished: bool = false
var _winner_team_id: int = 0
var _reason: StringName = &""
var _decided_this_step: bool = false


## Loads the authored site definitions and resets runtime state. When
## [param enabled] is false the service stays inert (legacy default).
func configure(world: Node, enabled: bool, options: Dictionary = {}) -> void:
	_world = world
	_enabled = enabled
	reset(options)


## Resets sites, scores and clock for a new match. Site placement is performed
## separately by [method place_sites] once the world has spawned its forces.
func reset(options: Dictionary = {}) -> void:
	_definitions = CaptureSiteRegistry.get_definitions()
	_definition_by_id.clear()
	for definition: CaptureSiteDefinition in _definitions:
		if definition != null:
			_definition_by_id[definition.site_id] = definition
	_sites.clear()
	_site_order.clear()
	_team_scores.clear()
	_last_floor_scores.clear()
	_finished = false
	_winner_team_id = 0
	_reason = &""
	_decided_this_step = false
	_clock = TerritoryVictoryRules.make_state(
		TerritoryVictoryRules.sanitize_time_limit(options.get(OPTION_TIME_LIMIT, TerritoryVictoryRules.DEFAULT_TIME_LIMIT_SECONDS)),
		TerritoryVictoryRules.sanitize_score_target(options.get(OPTION_SCORE_TARGET, TerritoryVictoryRules.DEFAULT_SCORE_TARGET))
	)


func is_enabled() -> bool:
	return _enabled


func is_finished() -> bool:
	return _finished


func get_winner_team_id() -> int:
	return _winner_team_id


func get_reason() -> StringName:
	return _reason


func get_elapsed_seconds() -> float:
	return float(_clock.get("elapsed_seconds", 0.0))


## Unlimited sentinel: always 0.0 (no match time limit; never means "expired").
func get_time_remaining() -> float:
	return TerritoryVictoryRules.time_remaining(_clock) if _enabled else TerritoryVictoryRules.UNLIMITED_TIME_LIMIT


## Always 0.0: matches have no time limit.
func get_time_limit_seconds() -> float:
	return float(_clock.get("time_limit_seconds", TerritoryVictoryRules.UNLIMITED_TIME_LIMIT))


func get_score_target() -> float:
	return float(_clock.get("score_target", TerritoryVictoryRules.DEFAULT_SCORE_TARGET))


func is_sudden_death() -> bool:
	return bool(_clock.get("sudden_death", false))


func get_team_score(team_id: int) -> float:
	return float(_team_scores.get(team_id, 0.0))


func get_team_scores() -> Dictionary:
	var result: Dictionary = {}
	for raw_team: Variant in _team_scores.keys():
		result[int(raw_team)] = float(_team_scores[raw_team])
	return result


func get_definitions() -> Array[CaptureSiteDefinition]:
	return _definitions.duplicate()


## Registers one placed site at [param position] with an optional initial owner.
func add_site(definition: CaptureSiteDefinition, position: Vector3, owner_team: int = 0) -> bool:
	if definition == null or _sites.has(definition.site_id):
		return false
	if String(definition.site_id).strip_edges().is_empty():
		return false
	_sites[definition.site_id] = TerritoryRules.make_state(position, owner_team)
	_site_order.append(definition.site_id)
	return true


func has_site(site_id: StringName) -> bool:
	return _sites.has(site_id)


## Ordered placed site ids (matches placement order / definition order).
func get_site_ids() -> Array[StringName]:
	return _site_order.duplicate()


## Read-only snapshot of every placed site:
## [{site_id, definition, position, owner_team, capturing_team, progress,
##   contested, score_contribution}] in placement order.
func get_sites() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for site_id: StringName in _site_order:
		var state: Dictionary = _sites[site_id] as Dictionary
		rows.append({
			"site_id": site_id,
			"definition": _definition_for(site_id),
			"position": state.get("position", Vector3.ZERO) as Vector3,
			"owner_team": int(state.get(TerritoryRules.STATE_OWNER, 0)),
			"capturing_team": int(state.get(TerritoryRules.STATE_CAPTURING, 0)),
			"progress": float(state.get(TerritoryRules.STATE_PROGRESS, 0.0)),
			"contested": bool(state.get(TerritoryRules.STATE_CONTESTED, false)),
		})
	return rows


func get_site(site_id: StringName) -> Dictionary:
	if not _sites.has(site_id):
		return {}
	var state: Dictionary = _sites[site_id] as Dictionary
	return {
		"site_id": site_id,
		"definition": _definition_for(site_id),
		"position": state.get("position", Vector3.ZERO) as Vector3,
		"owner_team": int(state.get(TerritoryRules.STATE_OWNER, 0)),
		"capturing_team": int(state.get(TerritoryRules.STATE_CAPTURING, 0)),
		"progress": float(state.get(TerritoryRules.STATE_PROGRESS, 0.0)),
		"contested": bool(state.get(TerritoryRules.STATE_CONTESTED, false)),
	}


func get_site_owner_team(site_id: StringName) -> int:
	var state: Dictionary = _sites.get(site_id, {}) as Dictionary
	return int(state.get(TerritoryRules.STATE_OWNER, 0))


func get_site_capture_progress(site_id: StringName) -> float:
	var state: Dictionary = _sites.get(site_id, {}) as Dictionary
	return float(state.get(TerritoryRules.STATE_PROGRESS, 0.0))


func get_site_capturing_team(site_id: StringName) -> int:
	var state: Dictionary = _sites.get(site_id, {}) as Dictionary
	return int(state.get(TerritoryRules.STATE_CAPTURING, 0))


func is_site_contested(site_id: StringName) -> bool:
	var state: Dictionary = _sites.get(site_id, {}) as Dictionary
	return bool(state.get(TerritoryRules.STATE_CONTESTED, false))


func get_site_position(site_id: StringName) -> Vector3:
	var state: Dictionary = _sites.get(site_id, {}) as Dictionary
	return state.get("position", Vector3.ZERO) as Vector3


## Adds a delta to a team's score (test/fixture hook and internal accrual).
func add_team_score(team_id: int, amount: float) -> void:
	if team_id <= 0 or not is_finite(amount) or amount == 0.0:
		return
	var next: float = maxf(get_team_score(team_id) + amount, 0.0)
	_team_scores[team_id] = next
	_emit_score_if_changed(team_id, next)


## Advances territory for one authoritative world tick. Safe no-op when
## disabled or finished. Emits signals via callbacks and returns true when a
## victory was decided on this tick.
func tick(delta: float) -> bool:
	if not _enabled or _finished or _world == null:
		return false
	if not is_finite(delta) or delta <= 0.0:
		return false
	_decided_this_step = false
	var active_ids: Array[int] = _active_player_ids()
	var alive_teams: Array[int] = _alive_teams(active_ids)
	# Snapshot living non-naval unit positions per team once per tick so each
	# site only runs the radius check instead of re-fetching every army list.
	var team_presence: Array[Dictionary] = _snapshot_team_presence(active_ids)
	var captured_teams: Array[int] = []
	for site_id: StringName in _site_order:
		var definition: CaptureSiteDefinition = _definition_for(site_id)
		if definition == null:
			continue
		var state: Dictionary = _sites[site_id] as Dictionary
		var team_counts: Dictionary = _collect_team_counts(
			state.get("position", Vector3.ZERO) as Vector3, definition.capture_radius, team_presence
		)
		var result: Dictionary = TerritoryRules.step_site(state, definition, team_counts, delta)
		state[TerritoryRules.STATE_OWNER] = int(result[TerritoryRules.STATE_OWNER])
		state[TerritoryRules.STATE_CAPTURING] = int(result[TerritoryRules.STATE_CAPTURING])
		state[TerritoryRules.STATE_PROGRESS] = float(result["progress"])
		state[TerritoryRules.STATE_CONTESTED] = bool(result[TerritoryRules.STATE_CONTESTED])
		if bool(result.get("contested_changed", false)):
			site_contested_changed.emit(site_id, bool(result[TerritoryRules.STATE_CONTESTED]))
		if bool(result.get("owner_changed", false)):
			var new_owner: int = int(result[TerritoryRules.STATE_OWNER])
			site_owner_changed.emit(site_id, new_owner, new_owner)
			if new_owner > 0 and alive_teams.has(new_owner) and not captured_teams.has(new_owner):
				captured_teams.append(new_owner)
			state["income_accumulator"] = 0.0
		_accrue_site_score(site_id, definition, state, alive_teams, delta)
		_accrue_site_income(site_id, definition, state, active_ids, alive_teams, delta)
	return _step_clock(delta, alive_teams, captured_teams)


func _step_clock(delta: float, alive_teams: Array[int], captured_teams: Array[int]) -> bool:
	var next: Dictionary = TerritoryVictoryRules.step(
		_clock, get_team_scores(), alive_teams, captured_teams, delta
	)
	_clock = next
	if not bool(next.get("finished", false)):
		return false
	_finished = true
	_winner_team_id = int(next.get("winner_team_id", 0))
	_reason = next.get("reason", &"") as StringName
	_decided_this_step = true
	victory_decided.emit(_winner_team_id, _reason)
	return true


## Records an external finish (town-center destruction / elimination win) so
## territory stops ticking and never double-declares a winner.
func mark_finished(winner_team_id: int, reason: StringName) -> void:
	_finished = true
	_winner_team_id = winner_team_id
	_reason = reason
	_clock["finished"] = true
	_clock["winner_team_id"] = winner_team_id
	_clock["reason"] = reason


## End-of-match summary for the world result dictionary.
func get_result(winner_player_id: int) -> Dictionary:
	return {
		"winner_player_id": winner_player_id,
		"winner_team_id": _winner_team_id,
		"reason": _reason,
		"elapsed_seconds": get_elapsed_seconds(),
		"team_scores": get_team_scores(),
		"sudden_death": is_sudden_death(),
		"score_target": get_score_target(),
		"time_limit_seconds": get_time_limit_seconds(),
	}


func _active_player_ids() -> Array[int]:
	if _world is SkirmishWorld:
		var typed: Array[int] = (_world as SkirmishWorld).get_active_player_ids()
		typed.sort()
		return typed
	if _world != null and _world.has_method("get_active_player_ids"):
		var raw: Variant = _world.call("get_active_player_ids")
		if raw is Array:
			var ids: Array[int] = []
			for value: Variant in raw as Array:
				ids.append(int(value))
			ids.sort()
			return ids
	return [] as Array[int]


func _alive_teams(active_ids: Array[int]) -> Array[int]:
	var teams: Array[int] = []
	for player_id: int in active_ids:
		if _world.has_method("is_player_eliminated") and bool(_world.call("is_player_eliminated", player_id)):
			continue
		var team_id: int = _team_of(player_id)
		if team_id > 0 and not teams.has(team_id):
			teams.append(team_id)
	teams.sort()
	return teams


func _team_of(player_id: int) -> int:
	if _world != null and _world.has_method("get_player_team"):
		return int(_world.call("get_player_team", player_id))
	return 0


func _snapshot_team_presence(active_ids: Array[int]) -> Array[Dictionary]:
	if _world is SkirmishWorld:
		return _snapshot_team_presence_skirmish(_world as SkirmishWorld, active_ids)
	var presence: Array[Dictionary] = []
	for player_id: int in active_ids:
		if _world.has_method("is_player_eliminated") and bool(_world.call("is_player_eliminated", player_id)):
			continue
		var team_id: int = _team_of(player_id)
		if team_id <= 0:
			continue
		var positions := PackedVector3Array()
		if _world.has_method("get_units"):
			var raw: Variant = _world.call("get_units", player_id)
			if raw is Array:
				for raw_unit: Variant in raw as Array:
					var unit: Node3D = raw_unit as Node3D
					if unit == null or not is_instance_valid(unit):
						continue
					if EXCLUDE_NAVAL:
						if unit is SkirmishUnitEntity:
							if (unit as SkirmishUnitEntity)._is_naval_cached:
								continue
						elif unit.has_method("is_naval") and bool(unit.call("is_naval")):
							continue
					if unit is SkirmishUnitEntity:
						var unit_state: UnitState = (unit as SkirmishUnitEntity)._state
						if unit_state == null or not unit_state._is_alive:
							continue
					elif unit.has_method("is_alive") and not bool(unit.call("is_alive")):
						continue
					positions.append(unit.global_position)
		presence.append({"team": team_id, "positions": positions})
	return presence


## Typed fast path: one pass over the world's unit list fills every player's
## position buffer instead of calling get_units (which rescans all units per
## player and allocates an intermediate array on every territory tick).
func _snapshot_team_presence_skirmish(
	world: SkirmishWorld, active_ids: Array[int]
) -> Array[Dictionary]:
	var presence: Array[Dictionary] = []
	var entry_by_owner: Dictionary = {}
	var positions_by_entry: Array[PackedVector3Array] = []
	for player_id: int in active_ids:
		if world.is_player_eliminated(player_id):
			continue
		var team_id: int = world.get_player_team(player_id)
		if team_id <= 0:
			continue
		entry_by_owner[player_id] = presence.size()
		presence.append({"team": team_id, "positions": PackedVector3Array()})
		positions_by_entry.append(PackedVector3Array())
	for raw_unit: SkirmishUnitEntity in world._unit_entities:
		if not is_instance_valid(raw_unit):
			continue
		if raw_unit._is_naval_cached:
			continue
		var unit_state: UnitState = raw_unit._state
		if unit_state == null or not unit_state._is_alive:
			continue
		var entry_index: Variant = entry_by_owner.get(raw_unit.owner_player_id)
		if entry_index == null:
			continue
		var index_int: int = int(entry_index)
		var entry_positions: PackedVector3Array = positions_by_entry[index_int]
		entry_positions.append(raw_unit.global_position)
		positions_by_entry[index_int] = entry_positions
	for index: int in range(presence.size()):
		presence[index]["positions"] = positions_by_entry[index]
	return presence


func _collect_team_counts(site_position: Vector3, radius: float, team_presence: Array[Dictionary]) -> Dictionary:
	var counts: Dictionary = {}
	if radius <= 0.0 or not is_finite(radius):
		return counts
	var radius_sq: float = radius * radius
	var site_x: float = site_position.x
	var site_z: float = site_position.z
	for source: Dictionary in team_presence:
		var team_id: int = int(source.get("team", 0))
		var positions: PackedVector3Array = source.get("positions", PackedVector3Array()) as PackedVector3Array
		var found: int = 0
		for position: Vector3 in positions:
			var dx: float = position.x - site_x
			var dz: float = position.z - site_z
			if dx * dx + dz * dz <= radius_sq:
				found += 1
		if found > 0:
			counts[team_id] = int(counts.get(team_id, 0)) + found
	return counts


func _definition_for(site_id: StringName) -> CaptureSiteDefinition:
	return _definition_by_id.get(site_id) as CaptureSiteDefinition


func _accrue_site_score(
	site_id: StringName,
	definition: CaptureSiteDefinition,
	state: Dictionary,
	alive_teams: Array[int],
	delta: float
) -> void:
	var owner_team: int = int(state.get(TerritoryRules.STATE_OWNER, 0))
	if owner_team <= 0 or definition.score_per_second <= 0.0 or not alive_teams.has(owner_team):
		return
	var next: float = TerritoryRules.accrue_team_score(
		get_team_score(owner_team), definition.score_per_second, delta
	)
	_team_scores[owner_team] = next
	_emit_score_if_changed(owner_team, next)


func _emit_score_if_changed(team_id: int, score: float) -> void:
	var floored: float = floorf(score)
	var previous: float = float(_last_floor_scores.get(team_id, -1.0))
	if floored == previous and previous >= 0.0:
		return
	_last_floor_scores[team_id] = floored
	score_changed.emit(team_id, score)


func _accrue_site_income(
	site_id: StringName,
	definition: CaptureSiteDefinition,
	state: Dictionary,
	active_ids: Array[int],
	alive_teams: Array[int],
	delta: float
) -> void:
	var owner_team: int = int(state.get(TerritoryRules.STATE_OWNER, 0))
	# Passive resource income condition (PassiveIncomeRules.site_owned): an owned
	# site pays only while its owning team is alive and the site is uncontested.
	# A contested site freezes its income accumulator (no payout, no progress lost).
	if not PassiveIncomeRules.is_site_income_active(
		owner_team,
		alive_teams.has(owner_team),
		bool(state.get(TerritoryRules.STATE_CONTESTED, false))
	):
		return
	if not definition.has_income():
		return
	var interval: float = maxf(definition.income_interval, 0.5)
	var accum: float = float(state.get("income_accumulator", 0.0)) + delta
	if accum < interval:
		state["income_accumulator"] = accum
		return
	var payouts: int = int(floor(accum / interval))
	state["income_accumulator"] = accum - float(payouts) * interval
	var income: Dictionary = definition.get_income_per_interval()
	for _payout: int in range(payouts):
		for player_id: int in active_ids:
			if _team_of(player_id) != owner_team:
				continue
			if _world.has_method("is_player_eliminated") and bool(_world.call("is_player_eliminated", player_id)):
				continue
			_grant_income(player_id, income)
			site_income_paid.emit(site_id, player_id, income.duplicate())


func _grant_income(player_id: int, income: Dictionary) -> void:
	if _world != null and _world.has_method("grant_territory_income"):
		_world.call("grant_territory_income", player_id, income)
