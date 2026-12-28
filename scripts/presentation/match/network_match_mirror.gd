class_name NetworkMatchMirror
extends RefCounted
## Presentation-owned read model for a networked skirmish match.
##
## [SkirmishRoomClient] already validates and mirrors server frames; this helper
## turns the latest accepted snapshot stream into the data the network match
## scene renders: entity/player/resource/site caches, roster/team helpers and a
## deterministic interpolation buffer (10-20 Hz snapshots -> 60 FPS motion).
## It never mutates gameplay state and never invents entities: whatever the
## server filtered out (fog, interest radius) simply is not here.

const INTERP_DELAY: float = 0.1
const SNAP_DISTANCE: float = 5.0
const MAX_DRIFT: float = 0.75
const MAX_CLOCK_STEP: float = 0.25
const SEQ_GAP_SNAP: int = 2

var _roster: MatchRoster = null
var _match_options: Dictionary = {}
var _room_id: String = ""
var _local_slot: int = 0
var _viewer_slot: int = 0
var _seq: int = 0
var _elapsed: float = 0.0
var _clock: float = 0.0
var _has_snapshot: bool = false
var _players: Dictionary = {}
var _entities: Dictionary = {}
var _resources: Dictionary = {}
var _sites: Dictionary = {}
var _relic_pickups: Dictionary = {}
var _samples: Dictionary = {}
var _removed_ids: Array[int] = []
var _winner_player_id: int = 0
var _winner_team_id: int = 0
var _snap_count: int = 0


## Binds room context: roster (teams/nations/names), host match options and the
## local seat. Safe to call again after [method reset].
func configure(room_state: Dictionary, local_slot: int, viewer_slot: int = 0) -> void:
	_room_id = String(room_state.get("room_id", ""))
	_local_slot = maxi(local_slot, 0)
	_viewer_slot = maxi(viewer_slot, 0)
	_match_options = (room_state.get("match_options", {}) as Dictionary).duplicate(true)
	var roster_raw: Variant = room_state.get("roster", {})
	if roster_raw is Dictionary and not (roster_raw as Dictionary).is_empty():
		_roster = MatchRoster.from_dict(roster_raw as Dictionary)
		_roster.resolve_names(_roster.seed)
	else:
		_roster = null


## Clears every mirrored match value (new match / leave room).
func reset() -> void:
	_seq = 0
	_elapsed = 0.0
	_clock = 0.0
	_has_snapshot = false
	_players.clear()
	_entities.clear()
	_resources.clear()
	_sites.clear()
	_relic_pickups.clear()
	_samples.clear()
	_removed_ids.clear()
	_winner_player_id = 0
	_winner_team_id = 0
	_snap_count = 0


## Applies one accepted snapshot (legacy full or compact materialized shape).
## Returns entity ids that disappeared from this viewer's mirror (fog prune or
## death). Stale/duplicate/wrong-room frames are ignored.
func apply_snapshot(snapshot: Dictionary) -> Array[int]:
	_removed_ids.clear()
	if snapshot.is_empty():
		return []
	var kind_text: String = String(snapshot.get("kind", ""))
	if kind_text != SkirmishSnapshot.KIND:
		return []
	var incoming_room: String = String(snapshot.get("room_id", _room_id))
	if not _room_id.is_empty() and not incoming_room.is_empty() and incoming_room != _room_id:
		return []
	var seq: int = int(snapshot.get("seq", 0))
	if seq <= 0 or seq <= _seq:
		return []
	var elapsed: float = maxf(float(snapshot.get("elapsed", 0.0)), 0.0)
	var gap: bool = _has_snapshot and (seq > _seq + SEQ_GAP_SNAP or elapsed + 0.001 < _elapsed)
	var snap_all: bool = not _has_snapshot or gap
	_apply_entities(snapshot.get("entities", []) as Array, elapsed, snap_all)
	_players = (snapshot.get("players", {}) as Dictionary).duplicate(true)
	_resources.clear()
	for raw_node: Variant in snapshot.get("resources", []) as Array:
		if raw_node is Dictionary:
			var node: Dictionary = raw_node as Dictionary
			_resources[int(node.get("id", 0))] = node.duplicate(true)
	_sites.clear()
	for raw_site: Variant in snapshot.get("sites", []) as Array:
		if raw_site is Dictionary:
			var site: Dictionary = raw_site as Dictionary
			var site_id: String = String(site.get("site_id", ""))
			if not site_id.is_empty():
				_sites[site_id] = site.duplicate(true)
	_relic_pickups.clear()
	for pickup: Dictionary in SkirmishSnapshot.sanitize_relic_pickups(snapshot.get("relic_pickups", [])):
		_relic_pickups[int(pickup["entity_id"])] = pickup.duplicate(true)
	_winner_player_id = int(snapshot.get("winner_player_id", 0))
	_winner_team_id = int(snapshot.get("winner_team_id", 0))
	_seq = seq
	_elapsed = elapsed
	if snap_all:
		_snap_count += 1
		_clock = maxf(elapsed - INTERP_DELAY, 0.0)
	elif _clock > elapsed:
		# Quantized elapsed can repeat; never jump the render clock backwards.
		_clock = elapsed
	elif (elapsed - INTERP_DELAY) - _clock > MAX_DRIFT:
		_clock = maxf(elapsed - INTERP_DELAY, 0.0)
	_has_snapshot = true
	return _removed_ids.duplicate()


## Advances the interpolation render clock. Call once per rendered frame with
## the frame delta; deterministic for a given delta/snapshot sequence.
func advance_clock(delta: float) -> void:
	if not _has_snapshot:
		return
	var step: float = clampf(delta, 0.0, MAX_CLOCK_STEP)
	if not is_finite(step):
		return
	_clock += step
	if _clock > _elapsed:
		_clock = _elapsed
	var target: float = _elapsed - INTERP_DELAY
	if target - _clock > MAX_DRIFT:
		_clock = target


## Position for [param entity_id] at the current render clock.
func sample_position(entity_id: int) -> Vector3:
	return sample_position_at(entity_id, _clock)


## Deterministic linear interpolation between the last two samples. Clamped at
## both ends (no unbounded extrapolation).
func sample_position_at(entity_id: int, render_time: float) -> Vector3:
	var sample: Dictionary = _samples.get(entity_id, {}) as Dictionary
	if sample.is_empty():
		return Vector3.ZERO
	var t0: float = float(sample.get("t0", 0.0))
	var p0: Vector3 = sample.get("p0", Vector3.ZERO) as Vector3
	var t1: float = float(sample.get("t1", 0.0))
	var p1: Vector3 = sample.get("p1", Vector3.ZERO) as Vector3
	if render_time <= t0:
		return p0
	if render_time >= t1:
		return p1
	var span: float = t1 - t0
	if span <= 0.0001:
		return p1
	return p0.lerp(p1, clampf((render_time - t0) / span, 0.0, 1.0))


func get_room_id() -> String:
	return _room_id


func get_local_slot() -> int:
	return _local_slot


func get_viewer_slot() -> int:
	return _viewer_slot


func get_roster() -> MatchRoster:
	return _roster


func get_match_options() -> Dictionary:
	return _match_options.duplicate(true)


func get_option_bool(key: String, fallback: bool = false) -> bool:
	return bool(_match_options.get(key, fallback))


func get_option_string(key: String, fallback: String = "") -> String:
	if not _match_options.has(key):
		return fallback
	return String(_match_options[key])


func has_snapshot() -> bool:
	return _has_snapshot


func get_seq() -> int:
	return _seq


func get_elapsed() -> float:
	return _elapsed


func get_render_time() -> float:
	return _clock


func get_snap_count() -> int:
	return _snap_count


func get_winner_player_id() -> int:
	return _winner_player_id


func get_winner_team_id() -> int:
	return _winner_team_id


func get_players() -> Dictionary:
	return _players.duplicate(true)


func get_player_state(player_id: int) -> Dictionary:
	var entry: Variant = _players.get(player_id, null)
	if entry is Dictionary:
		return (entry as Dictionary).duplicate(true)
	return {}


func get_entities() -> Array[Dictionary]:
	var ids: Array = _entities.keys()
	ids.sort()
	var out: Array[Dictionary] = []
	for raw_id: Variant in ids:
		out.append((_entities[raw_id] as Dictionary).duplicate(true))
	return out


func get_entity_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _entities.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids


func get_entity(entity_id: int) -> Dictionary:
	var entry: Variant = _entities.get(entity_id, null)
	if entry is Dictionary:
		return (entry as Dictionary).duplicate(true)
	return {}


func has_entity(entity_id: int) -> bool:
	return _entities.has(entity_id)


func get_entity_count() -> int:
	return _entities.size()


func get_resources() -> Array[Dictionary]:
	var ids: Array = _resources.keys()
	ids.sort()
	var out: Array[Dictionary] = []
	for raw_id: Variant in ids:
		out.append((_resources[raw_id] as Dictionary).duplicate(true))
	return out


func get_resource_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _resources.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids


func get_resource(node_id: int) -> Dictionary:
	var entry: Variant = _resources.get(node_id, null)
	if entry is Dictionary:
		return (entry as Dictionary).duplicate(true)
	return {}


func get_resource_count() -> int:
	return _resources.size()


func get_sites() -> Array[Dictionary]:
	var keys: Array = _sites.keys()
	keys.sort()
	var out: Array[Dictionary] = []
	for raw_key: Variant in keys:
		out.append((_sites[raw_key] as Dictionary).duplicate(true))
	return out


func get_site_count() -> int:
	return _sites.size()


## Active relic pickups visible to this viewer (already fog-filtered by the
## server), sorted by entity id.
func get_relic_pickups() -> Array[Dictionary]:
	var ids: Array = _relic_pickups.keys()
	ids.sort()
	var out: Array[Dictionary] = []
	for raw_id: Variant in ids:
		out.append((_relic_pickups[raw_id] as Dictionary).duplicate(true))
	return out


func get_relic_pickup(entity_id: int) -> Dictionary:
	var entry: Variant = _relic_pickups.get(entity_id, null)
	if entry is Dictionary:
		return (entry as Dictionary).duplicate(true)
	return {}


func get_relic_pickup_count() -> int:
	return _relic_pickups.size()


func get_team_for_player(player_id: int) -> int:
	if _roster != null and _roster.is_active(player_id):
		return _roster.get_team_id(player_id)
	return player_id


func get_local_team() -> int:
	if _local_slot <= 0:
		return 0
	return get_team_for_player(_local_slot)


func is_own_owner(owner: int) -> bool:
	return _local_slot > 0 and owner == _local_slot


func is_allied_owner(owner: int) -> bool:
	if owner <= 0:
		return false
	if owner == _local_slot:
		return true
	var local_team: int = get_local_team()
	return local_team > 0 and get_team_for_player(owner) == local_team


func is_enemy_owner(owner: int) -> bool:
	return owner > 0 and not is_allied_owner(owner)


func get_active_player_ids() -> Array[int]:
	if _roster != null:
		return _roster.get_active_player_ids()
	var ids: Array[int] = []
	for raw_id: Variant in _players.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids


func is_player_eliminated(player_id: int) -> bool:
	return bool(get_player_state(player_id).get("eliminated", false))


## Team score: every member receives the same world team score, so the first
## active member's value is the team total.
func get_team_score(team_id: int) -> int:
	if team_id <= 0:
		return 0
	for player_id: int in get_active_player_ids():
		if get_team_for_player(player_id) == team_id:
			return int(get_player_state(player_id).get("score", 0))
	return 0


func get_player_nation_id(player_id: int) -> StringName:
	if _roster != null and _roster.is_active(player_id):
		var nation_id: StringName = _roster.get_slot_nation(player_id)
		if nation_id != &"":
			return nation_id
	if player_id == 1:
		return NationRegistry.get_default_player_nation_id()
	return NationRegistry.get_default_enemy_nation_id()


## Returns the resolved content definition for a mirrored entity entry, or null.
static func definition_for_entity(entry: Dictionary) -> Resource:
	var kind: StringName = StringName(String(entry.get("kind", &"unit")))
	var def_id: StringName = StringName(String(entry.get("def_id", &"")))
	if kind == &"building":
		return SkirmishContentRegistry.get_building_definition(def_id)
	var unit: UnitDefinition = SkirmishContentRegistry.get_unit_definition(def_id)
	if unit != null:
		return unit
	var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(def_id)
	if hero != null:
		return SkirmishHeroRules.build_unit_definition(hero)
	return null


## Display name for any entity entry (falls back to a humanized id).
static func display_name_for_entity(entry: Dictionary) -> String:
	var definition: Resource = definition_for_entity(entry)
	if definition is UnitDefinition:
		return (definition as UnitDefinition).display_name
	if definition is BuildingDefinition:
		return (definition as BuildingDefinition).display_name
	return SkirmishHudFormat.humanize_unit_id(StringName(String(entry.get("def_id", ""))))


## Estimated population use from mirrored own units (display only; the server
## snapshot does not carry authoritative population/cap fields).
func estimate_population(player_id: int) -> int:
	var total: int = 0
	for raw_id: Variant in _entities.keys():
		var entry: Dictionary = _entities[raw_id] as Dictionary
		if int(entry.get("owner", 0)) != player_id:
			continue
		if StringName(String(entry.get("kind", &"unit"))) != &"unit":
			continue
		var def_id: StringName = StringName(String(entry.get("def_id", &"")))
		var unit: UnitDefinition = SkirmishContentRegistry.get_unit_definition(def_id)
		if unit != null:
			total += unit.population_cost
	return total


func count_entities(owner: int, kind: StringName = &"") -> int:
	var count: int = 0
	for raw_id: Variant in _entities.keys():
		var entry: Dictionary = _entities[raw_id] as Dictionary
		if int(entry.get("owner", 0)) != owner:
			continue
		if kind != &"" and StringName(String(entry.get("kind", &""))) != kind:
			continue
		count += 1
	return count


func _apply_entities(list: Array, elapsed: float, snap_all: bool) -> void:
	var seen: Dictionary = {}
	for raw: Variant in list:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		var entity_id: int = int(entry.get("id", 0))
		if entity_id <= 0:
			continue
		seen[entity_id] = true
		var position := Vector3(
			float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0))
		)
		_update_sample(entity_id, position, elapsed, snap_all)
		_entities[entity_id] = entry.duplicate(true)
	for raw_id: Variant in _entities.keys():
		var existing_id: int = int(raw_id)
		if seen.has(existing_id):
			continue
		_removed_ids.append(existing_id)
		_entities.erase(existing_id)
		_samples.erase(existing_id)


func _update_sample(entity_id: int, position: Vector3, elapsed: float, snap_all: bool) -> void:
	if snap_all or not _samples.has(entity_id):
		_samples[entity_id] = {"t0": elapsed, "p0": position, "t1": elapsed, "p1": position}
		return
	var sample: Dictionary = _samples[entity_id] as Dictionary
	var last_position: Vector3 = sample.get("p1", Vector3.ZERO) as Vector3
	var last_time: float = float(sample.get("t1", 0.0))
	if last_position.distance_to(position) > SNAP_DISTANCE or elapsed < last_time - 0.001:
		_samples[entity_id] = {"t0": elapsed, "p0": position, "t1": elapsed, "p1": position}
		return
	if is_equal_approx(elapsed, last_time):
		sample["p1"] = position
		return
	sample["t0"] = last_time
	sample["p0"] = last_position
	sample["t1"] = elapsed
	sample["p1"] = position
