class_name SkirmishRoomClient
extends RefCounted
## Client-side skirmish room endpoint and headless mirror state.
##
## Companion to [DedicatedRoomClient] (which owns the ENet transport, lobby
## phase, reconnect token and chat): this helper understands the skirmish
## subset of the room protocol — room roster/state, host settings requests,
## monotonic command intents, validated [SkirmishSnapshot] streams, reliable
## event batches, pause/resume and AI-takeover notifications. It never trusts
## or predicts gameplay outcomes: everything it exposes comes from server RPCs.

signal room_changed(room_state: Dictionary)
signal roster_changed(roster: Dictionary)
signal match_started(room_state: Dictionary, local_slot: int)
signal snapshot_accepted(parsed_snapshot: Dictionary)
signal event_received(event: Dictionary)
signal feedback_received(message: String, is_error: bool)
signal match_finished(winner_player_id: int, winner_team_id: int, final_snapshot: Dictionary)
signal pause_changed(paused: bool, pause_state: Dictionary)
signal resumed(room_state: Dictionary)
signal resume_result(ok: bool, error_code: StringName, message: String)
signal local_ai_takeover(slot: int, ai_name: String)

var _bridge: DedicatedServerBridge = null
var _room_state: Dictionary = {}
var _roster: Dictionary = {}
var _local_slot: int = 0
var _in_match: bool = false
var _match_over: bool = false
var _paused: bool = false
var _pause_state: Dictionary = {}
var _last_snapshot_seq: int = 0
var _last_snapshot: Dictionary = {}
var _last_event_seq: int = 0
var _queued_events: Array[Dictionary] = []
var _winner_player_id: int = -1
var _winner_team_id: int = 0
var _final_snapshot: Dictionary = {}
var _next_request_id: int = 0
var _last_feedback_message: String = ""
var _last_feedback_error: bool = false
var _feedback_count: int = 0
var _local_ai_slot: int = 0
var _ai_takeover_name: String = ""
## Compact snapshot mirror state (rebuilt from full/delta frames).
var _viewer_slot: int = 0
var _entity_cache: Dictionary = {}
var _players_cache: Dictionary = {}
var _resource_cache: Dictionary = {}
var _sites_cache: Dictionary = {}
var _relic_cache: Array[Dictionary] = []
var _state_history: Dictionary = {}
var _state_history_order: Array[int] = []
var _chunks: Dictionary = {}
var _last_resync_ms: int = -10000
var _sync_stats: Dictionary = {}
const STATE_HISTORY_SIZE: int = 16
const RESYNC_COOLDOWN_MS: int = 500


## Wires this helper to the scene's bridge node (must be inside the tree).
func configure(bridge: DedicatedServerBridge) -> void:
	if _bridge != null:
		detach()
	_bridge = bridge
	if _bridge == null:
		return
	_bridge.room_joined_received.connect(_on_room_joined_received)
	_bridge.room_updated_received.connect(_on_room_updated_received)
	_bridge.match_starting_received.connect(_on_match_starting_received)
	_bridge.match_started_received.connect(_on_match_started_received)
	_bridge.room_left_received.connect(_on_room_left_received)
	_bridge.room_closed_received.connect(_on_room_closed_received)
	_bridge.snapshot_received.connect(_on_snapshot_received)
	_bridge.skirmish_events_received.connect(_on_skirmish_events)
	_bridge.match_ended_received.connect(_on_match_ended_received)
	_bridge.feedback_received.connect(_on_feedback_received)
	_bridge.match_paused_received.connect(_on_match_paused_received)
	_bridge.match_resumed_received.connect(_on_match_resumed_received)
	_bridge.player_replaced_by_ai_received.connect(_on_player_replaced_by_ai_received)
	_bridge.resume_session_result_received.connect(_on_resume_session_result_received)


## Disconnects bridge signals; safe to call multiple times.
func detach() -> void:
	if _bridge == null or not is_instance_valid(_bridge):
		_bridge = null
		return
	var pairs: Array = [
		[&"room_joined_received", _on_room_joined_received],
		[&"room_updated_received", _on_room_updated_received],
		[&"match_starting_received", _on_match_starting_received],
		[&"match_started_received", _on_match_started_received],
		[&"room_left_received", _on_room_left_received],
		[&"room_closed_received", _on_room_closed_received],
		[&"snapshot_received", _on_snapshot_received],
		[&"skirmish_events_received", _on_skirmish_events],
		[&"match_ended_received", _on_match_ended_received],
		[&"feedback_received", _on_feedback_received],
		[&"match_paused_received", _on_match_paused_received],
		[&"match_resumed_received", _on_match_resumed_received],
		[&"player_replaced_by_ai_received", _on_player_replaced_by_ai_received],
		[&"resume_session_result_received", _on_resume_session_result_received],
	]
	for pair: Variant in pairs:
		var entry: Array = pair as Array
		var sig: StringName = entry[0] as StringName
		var cb: Callable = entry[1] as Callable
		if _bridge.is_connected(sig, cb):
			_bridge.disconnect(sig, cb)
	_bridge = null


func is_configured() -> bool:
	return _bridge != null and is_instance_valid(_bridge)


## Restores room + live match context after a scene handoff (the transport peer
## is already seated and the match is running), without replaying a synthetic
## match_started bridge signal. Validates room id, seat 1..8, roster and match
## options before mutating the mirror; returns false and leaves the client
## untouched on invalid input. Emits `match_started(room_state, local_slot)`
## once after applying the context.
func restore_match_context(room_state: Dictionary, local_slot: int) -> bool:
	if not _bridge_active() or not SkirmishClientContext.is_valid(room_state, local_slot):
		return false
	_local_slot = local_slot
	_reset_match_state()
	_in_match = true
	_apply_room_state(room_state)
	match_started.emit(_room_state.duplicate(true), _local_slot)
	return true


# --- Requests ------------------------------------------------------------------

## Host-only: sends a room settings change (map size, seed, teams, AI slots,
## nations, open/closed slots). Non-host requests are rejected by the server.
func request_settings(settings: Dictionary) -> Error:
	if not _bridge_active():
		return ERR_UNCONFIGURED
	return _bridge.request_room_settings(settings)


func request_ready(ready: bool) -> Error:
	if not _bridge_active():
		return ERR_UNCONFIGURED
	return _bridge.request_set_ready(ready)


func request_leave() -> Error:
	if not _bridge_active():
		return ERR_UNCONFIGURED
	return _bridge.request_leave_room()


## Builds, validates and sends one command intent with the next monotonic
## request id. Returns the request id on success or 0 when rejected locally.
func send_action(action: StringName, params: Dictionary = {}) -> int:
	if not can_issue_commands():
		return 0
	var candidate_id: int = _next_request_id + 1
	var request: Dictionary = params.duplicate(true)
	request["request_id"] = candidate_id
	request["action"] = action
	var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_command(request)
	if safe.is_empty():
		return 0
	_next_request_id = candidate_id
	var error: Error = _bridge.request_skirmish_command(safe)
	return candidate_id if error == OK else 0


func request_move(entity_ids: Array, destination: Vector3) -> int:
	return send_action(&"move", {"entity_ids": entity_ids, "destination": destination})


func request_stop(entity_ids: Array) -> int:
	return send_action(&"stop", {"entity_ids": entity_ids})


func request_attack(unit_ids: Array, target_entity_id: int) -> int:
	return send_action(&"attack", {"unit_ids": unit_ids, "target_entity_id": target_entity_id})


func request_gather(worker_ids: Array, node_entity_id: int) -> int:
	return send_action(&"gather", {"worker_ids": worker_ids, "node_entity_id": node_entity_id})


func request_build(
	worker_ids: Array, building_id: StringName, position: Vector3, yaw: float = 0.0
) -> int:
	return send_action(&"build", {
		"worker_ids": worker_ids, "building_id": building_id, "position": position, "yaw": yaw,
	})


func request_train(building_entity_id: int, unit_id: StringName) -> int:
	return send_action(&"train", {"building_entity_id": building_entity_id, "unit_id": unit_id})


func request_research(tech_id: StringName) -> int:
	return send_action(&"research", {"tech_id": tech_id})


func request_advance_age() -> int:
	return send_action(&"advance_age", {})


func request_build_wall_line(worker_ids: Array, building_id: StringName, positions: Array, yaws: Array = []) -> int:
	var params: Dictionary = {"worker_ids": worker_ids, "building_id": building_id, "positions": positions}
	if not yaws.is_empty():
		params["yaws"] = yaws
	return send_action(&"build_wall_line", params)


func request_upgrade_building(building_entity_id: int, target_id: StringName = &"") -> int:
	var params: Dictionary = {"building_entity_id": building_entity_id}
	if String(target_id) != "":
		params["target_id"] = target_id
	return send_action(&"upgrade_building", params)


func request_cancel_construction(building_entity_id: int) -> int:
	return send_action(&"cancel_construction", {"building_entity_id": building_entity_id})


func request_cancel_production(building_entity_id: int, index: int = -1) -> int:
	var params: Dictionary = {"building_entity_id": building_entity_id}
	if index >= 0:
		params["index"] = index
	return send_action(&"cancel_production", params)


func request_cancel_research(tech_id: StringName) -> int:
	return send_action(&"cancel_research", {"tech_id": tech_id})


func request_cancel_upgrade(building_entity_id: int) -> int:
	return send_action(&"cancel_upgrade", {"building_entity_id": building_entity_id})


func request_repair(worker_ids: Array, building_entity_id: int) -> int:
	return send_action(&"repair", {"worker_ids": worker_ids, "building_entity_id": building_entity_id})


func request_specialize_worker(worker_entity_id: int, specialization_id: StringName) -> int:
	return send_action(&"specialize_worker", {
		"worker_entity_id": worker_entity_id, "specialization_id": specialization_id,
	})


func request_drill_worker(worker_entity_id: int, building_entity_id: int, unit_id: StringName) -> int:
	return send_action(&"drill_worker", {
		"worker_entity_id": worker_entity_id, "building_entity_id": building_entity_id, "unit_id": unit_id,
	})


func request_set_rally(building_ids: Array, position: Vector3) -> int:
	return send_action(&"set_rally", {"building_ids": building_ids, "position": position})


func request_clear_rally(building_ids: Array) -> int:
	return send_action(&"clear_rally", {"building_ids": building_ids})


func request_assign_build(worker_ids: Array, building_entity_id: int) -> int:
	return send_action(&"assign_build", {"worker_ids": worker_ids, "building_entity_id": building_entity_id})


func request_work_field(worker_ids: Array, building_entity_id: int) -> int:
	return send_action(&"work_field", {"worker_ids": worker_ids, "building_entity_id": building_entity_id})


func request_move_livestock(sheep_ids: Array, destination: Vector3) -> int:
	return send_action(&"move_livestock", {"sheep_ids": sheep_ids, "destination": destination})


func request_stop_livestock(sheep_ids: Array) -> int:
	return send_action(&"stop_livestock", {"sheep_ids": sheep_ids})


func request_carry_sheep(worker_ids: Array, sheep_entity_id: int) -> int:
	return send_action(&"carry_sheep", {"worker_ids": worker_ids, "sheep_entity_id": sheep_entity_id})


func request_embark(ship_entity_id: int, unit_entity_id: int) -> int:
	return send_action(&"embark", {"ship_entity_id": ship_entity_id, "unit_entity_id": unit_entity_id})


func request_land(ship_entity_id: int, target_position: Vector3) -> int:
	return send_action(&"land", {"ship_entity_id": ship_entity_id, "target_position": target_position})


func request_convert(priest_entity_id: int, target_entity_id: int) -> int:
	return send_action(&"convert", {"priest_entity_id": priest_entity_id, "target_entity_id": target_entity_id})


func request_hero_move(hero_entity_id: int, move_direction: Vector3, delta: float, look_direction: Vector3 = Vector3.ZERO, sprint: bool = false) -> int:
	return send_action(&"hero_move", {
		"hero_entity_id": hero_entity_id, "move_direction": move_direction, "delta": delta,
		"look_direction": look_direction, "sprint": sprint,
	})


func request_hero_attack(hero_entity_id: int, target_entity_id: int) -> int:
	return send_action(&"hero_attack", {"hero_entity_id": hero_entity_id, "target_entity_id": target_entity_id})


func request_hero_ranged_attack(hero_entity_id: int, aim_direction: Vector3, aim_distance: float = -1.0) -> int:
	var params: Dictionary = {"hero_entity_id": hero_entity_id, "aim_direction": aim_direction}
	if aim_distance >= 0.0:
		params["aim_distance"] = aim_distance
	return send_action(&"hero_ranged_attack", params)


func request_hero_skill(ability_id: StringName, target_position: Vector3 = Vector3.ZERO, aim_direction: Vector3 = Vector3.ZERO) -> int:
	var params: Dictionary = {"ability_id": ability_id}
	if target_position != Vector3.ZERO:
		params["target_position"] = target_position
	if aim_direction != Vector3.ZERO:
		params["aim_direction"] = aim_direction
	return send_action(&"hero_skill", params)


func request_recall_hero() -> int:
	return send_action(&"recall_hero", {})


func request_hero_toggle_mount(hero_entity_id: int = 0) -> int:
	var params: Dictionary = {}
	if hero_entity_id > 0:
		params["hero_entity_id"] = hero_entity_id
	return send_action(&"hero_toggle_mount", params)


# --- Mirror state getters ------------------------------------------------------

func is_in_match() -> bool:
	return _in_match


func can_issue_commands() -> bool:
	if not _bridge_active() or not _bridge.is_connected_client():
		return false
	if not _in_match or _match_over or _paused:
		return false
	if _local_slot <= 0 or _local_ai_slot == _local_slot:
		return false
	return true


func get_room_state() -> Dictionary:
	return _room_state.duplicate(true)


func get_room_id() -> String:
	return String(_room_state.get("room_id", ""))


func get_local_slot() -> int:
	return _local_slot


func get_local_peer_id() -> int:
	if not _bridge_active() or not _bridge.is_connected_client():
		return 0
	return _bridge.multiplayer.get_unique_id()


func get_roster() -> Dictionary:
	return _roster.duplicate(true)


func is_host() -> bool:
	if _room_state.is_empty():
		return false
	var peer_id: int = get_local_peer_id()
	return peer_id > 0 and peer_id == int(_room_state.get("host_peer_id", 0))


func get_next_request_id() -> int:
	return _next_request_id + 1


func get_last_snapshot() -> Dictionary:
	return _last_snapshot.duplicate(true)


func get_last_snapshot_seq() -> int:
	return _last_snapshot_seq


func get_last_snapshot_tick() -> int:
	return int(_last_snapshot.get("tick", -1))


func get_last_snapshot_elapsed() -> float:
	return float(_last_snapshot.get("elapsed", 0.0))


func get_player_state(player_id: int) -> Dictionary:
	var players: Dictionary = _last_snapshot.get("players", {}) as Dictionary
	if not players.has(player_id):
		return {}
	return (players[player_id] as Dictionary).duplicate(true)


## Player economy + extended progress state with stable keys (defaults filled
## for legacy snapshots / players without semantic metadata).
func get_player_economy_state(player_id: int) -> Dictionary:
	var players: Dictionary = _last_snapshot.get("players", {}) as Dictionary
	if not players.has(player_id):
		return {}
	var raw: Dictionary = players[player_id] as Dictionary
	var entry: Dictionary = raw.duplicate(true)
	entry["pop_used"] = int(raw.get("pop_used", 0))
	entry["pop_cap"] = int(raw.get("pop_cap", 0))
	entry["age_advancing"] = bool(raw.get("age_advancing", false))
	entry["age_progress"] = float(raw.get("age_progress", 0.0))
	entry["age_remaining"] = float(raw.get("age_remaining", 0.0))
	entry["research_id"] = raw.get("research_id", &"") as StringName
	entry["research_progress"] = float(raw.get("research_progress", 0.0))
	entry["research_remaining"] = float(raw.get("research_remaining", 0.0))
	entry["hero_level"] = int(raw.get("hero_level", 0))
	entry["hero_xp"] = int(raw.get("hero_xp", 0))
	entry["hero_relic_id"] = raw.get("hero_relic_id", &"") as StringName
	entry["researched_mask"] = int(raw.get("researched_mask", 0))
	return entry


## Snapshot-backed hero RPG progression for [param player_id]. Legacy frames
## without hero fields and players without a hero return `{}`. The XP curve
## uses the shared default curve (all authored heroes use base 100, x1.35,
## max level 10); NetworkHudWorld enriches it with the player's hero definition.
func get_hero_progression(player_id: int) -> Dictionary:
	var players: Dictionary = _last_snapshot.get("players", {}) as Dictionary
	if not players.has(player_id):
		return {}
	var raw: Dictionary = players[player_id] as Dictionary
	var level: int = int(raw.get("hero_level", 0))
	var relic_id: StringName = raw.get("hero_relic_id", &"") as StringName
	if level <= 0 and relic_id == &"":
		return {}
	var safe_level: int = maxi(level, 1)
	var xp: int = maxi(int(raw.get("hero_xp", 0)), 0)
	var max_level: int = HeroProgression.get_max_level_for(null)
	var xp_to_next: int = HeroProgression.get_xp_to_next_for_level(safe_level, null)
	var is_max: bool = xp_to_next <= 0 or safe_level >= max_level
	var progress: float = 1.0
	if not is_max and xp_to_next > 0:
		progress = clampf(float(xp) / float(xp_to_next), 0.0, 1.0)
	var total_xp: int = HeroProgression.get_cumulative_xp_for(safe_level, null) + xp
	return {
		"player_id": player_id,
		"level": safe_level,
		"xp": xp,
		"xp_to_next": xp_to_next,
		"xp_progress": progress,
		"max_level": max_level,
		"total_xp": total_xp,
		"is_max_level": is_max,
		"relic_id": relic_id,
		"stat_bonuses": HeroProgression.get_level_bonuses_for(safe_level, null),
	}


func get_population_state(player_id: int) -> Dictionary:
	var entry: Dictionary = get_player_economy_state(player_id)
	if entry.is_empty():
		return {}
	return {"used": int(entry["pop_used"]), "cap": int(entry["pop_cap"])}


func get_age_progress(player_id: int) -> Dictionary:
	var entry: Dictionary = get_player_economy_state(player_id)
	if entry.is_empty():
		return {}
	var advancing: bool = bool(entry["age_advancing"])
	return {
		"age": entry.get("age", &"") as StringName, "advancing": advancing,
		"progress": float(entry["age_progress"]) if advancing else 0.0,
		"remaining": float(entry["age_remaining"]) if advancing else 0.0,
	}


func get_research_state(player_id: int) -> Dictionary:
	var entry: Dictionary = get_player_economy_state(player_id)
	if entry.is_empty():
		return {}
	var tech_id: StringName = entry["research_id"] as StringName
	var active: bool = String(tech_id) != ""
	return {
		"active": active, "tech_id": tech_id,
		"progress": float(entry["research_progress"]) if active else 0.0,
		"remaining": float(entry["research_remaining"]) if active else 0.0,
	}


## Active research entries for HUD lists (empty or one {tech_id, progress, remaining}).
func get_researches(player_id: int) -> Array[Dictionary]:
	var state: Dictionary = get_research_state(player_id)
	if state.is_empty() or not bool(state["active"]):
		return [] as Array[Dictionary]
	return [{"tech_id": state["tech_id"], "progress": state["progress"], "remaining": state["remaining"]}]


## Building production queue summary from the mirror entity entry ("" / 0 when idle).
func get_building_production_state(building_entity_id: int) -> Dictionary:
	var entry: Dictionary = get_entity_state(building_entity_id)
	if entry.is_empty() or (entry.get("kind", &"") as StringName) != &"building":
		return {}
	return {
		"queue_count": int(entry.get("queue_count", 0)),
		"queue_unit_id": entry.get("queue_unit_id", &"") as StringName,
		"queue_progress": float(entry.get("queue_progress", 0.0)),
	}


func get_entity_state(entity_id: int) -> Dictionary:
	for raw: Variant in _last_snapshot.get("entities", []) as Array:
		var entry: Dictionary = raw as Dictionary
		if int(entry.get("id", 0)) == entity_id:
			return entry.duplicate(true)
	return {}


func get_entity_count() -> int:
	return (_last_snapshot.get("entities", []) as Array).size()


## Viewer slot encoded in compact frames (0 before the first frame).
func get_viewer_slot() -> int:
	return _viewer_slot


## Last known resource nodes for this viewer's explored/visible area, sorted by id.
func get_resource_nodes() -> Array[Dictionary]:
	var ids: Array = _resource_cache.keys()
	ids.sort()
	var out: Array[Dictionary] = []
	for raw_id: Variant in ids:
		out.append((_resource_cache[raw_id] as Dictionary).duplicate(true))
	return out


func get_resource_node_count() -> int:
	return _resource_cache.size()


## Territory capture sites (global), sorted by site id.
func get_sites() -> Array[Dictionary]:
	var ids: Array = _sites_cache.keys()
	ids.sort()
	var out: Array[Dictionary] = []
	for raw_id: Variant in ids:
		out.append((_sites_cache[raw_id] as Dictionary).duplicate(true))
	return out


func get_sync_stats() -> Dictionary:
	return _sync_stats.duplicate(true)


## Returns queued reliable events (FIFO, copies) and clears the queue.
func take_events() -> Array[Dictionary]:
	var drained: Array[Dictionary] = _queued_events.duplicate(true)
	_queued_events.clear()
	return drained


func get_queued_event_count() -> int:
	return _queued_events.size()


func is_paused() -> bool:
	return _paused


func get_pause_state() -> Dictionary:
	return _pause_state.duplicate(true)


func is_match_over() -> bool:
	return _match_over


func get_winner_player_id() -> int:
	return _winner_player_id


func get_winner_team_id() -> int:
	return _winner_team_id


func get_final_snapshot() -> Dictionary:
	return _final_snapshot.duplicate(true)


func get_last_feedback() -> Dictionary:
	return {
		"message": _last_feedback_message, "is_error": _last_feedback_error,
		"count": _feedback_count,
	}


func is_local_ai_taken_over() -> bool:
	return _local_slot > 0 and _local_ai_slot == _local_slot


func get_ai_takeover_name() -> String:
	return _ai_takeover_name


# --- Bridge handlers -----------------------------------------------------------

func _bridge_active() -> bool:
	return _bridge != null and is_instance_valid(_bridge) and _bridge.is_inside_tree()


func _apply_room_state(room_state: Dictionary) -> void:
	_room_state = room_state.duplicate(true)
	_roster = (_room_state.get("roster", {}) as Dictionary).duplicate(true)
	roster_changed.emit(_roster.duplicate(true))
	room_changed.emit(_room_state.duplicate(true))


func _reset_match_state() -> void:
	_last_snapshot_seq = 0
	_last_snapshot = {}
	_last_event_seq = 0
	_queued_events.clear()
	_match_over = false
	_paused = false
	_pause_state = {}
	_winner_player_id = -1
	_winner_team_id = 0
	_final_snapshot = {}
	_local_ai_slot = 0
	_ai_takeover_name = ""
	_viewer_slot = 0
	_entity_cache.clear()
	_players_cache.clear()
	_resource_cache.clear()
	_sites_cache.clear()
	_relic_cache.clear()
	_state_history.clear()
	_state_history_order.clear()
	_chunks.clear()
	_last_resync_ms = -10000
	_sync_stats = {
		"legacy_frames": 0, "keyframes": 0, "deltas": 0, "chunks": 0,
		"duplicate_frames": 0, "stale_frames": 0, "missing_base": 0,
		"invalid_frames": 0, "resync_requests": 0, "last_frame_bytes": 0,
		"max_frame_bytes": 0,
	}


func _on_room_joined_received(room_state: Dictionary, assigned_slot: int) -> void:
	_local_slot = assigned_slot
	_in_match = false
	_apply_room_state(room_state)


func _on_room_updated_received(room_state: Dictionary) -> void:
	_apply_room_state(room_state)


func _on_match_starting_received(room_state: Dictionary) -> void:
	_apply_room_state(room_state)


func _on_match_started_received(assigned_slot: int, room_state: Dictionary) -> void:
	_local_slot = assigned_slot
	_reset_match_state()
	_in_match = true
	_apply_room_state(room_state)
	match_started.emit(_room_state.duplicate(true), _local_slot)


func _on_room_left_received(_reason: StringName) -> void:
	_clear_room()


func _on_room_closed_received(_reason: StringName) -> void:
	_clear_room()


func _clear_room() -> void:
	_room_state = {}
	_roster = {}
	_local_slot = 0
	_in_match = false
	_reset_match_state()
	roster_changed.emit({})
	room_changed.emit({})


func _on_snapshot_received(room_id: String, snapshot: Dictionary) -> void:
	var accepted: Dictionary = _accept_snapshot(room_id, snapshot)
	if accepted.is_empty():
		return
	snapshot_accepted.emit(accepted.duplicate(true))


## Validates room id + sequence and applies legacy full or compact full/delta
## frames: chunk reassembly, base lookup in the state history, resource cache
## upserts/removals, ack and resync request when a delta baseline is missing.
func _accept_snapshot(room_id: String, snapshot: Dictionary) -> Dictionary:
	if not _in_match and not _match_over:
		return {}
	var expected_room: String = get_room_id()
	if expected_room.is_empty() or room_id != expected_room:
		return {}
	var kind_value: Variant = snapshot.get("kind", null)
	if typeof(kind_value) == TYPE_STRING and String(kind_value) == SkirmishSnapshot.KIND_COMPACT:
		return _accept_compact_frame(snapshot)
	return _accept_legacy_snapshot(snapshot)


func _accept_legacy_snapshot(snapshot: Dictionary) -> Dictionary:
	var parsed: Dictionary = SkirmishSnapshot.parse(snapshot)
	if parsed.is_empty():
		return {}
	var seq: int = int(parsed["seq"])
	if seq <= _last_snapshot_seq:
		_bump_stat("stale_frames")
		return {}
	_entity_cache = {}
	for raw: Variant in parsed["entities"] as Array:
		var entry: Dictionary = (raw as Dictionary).duplicate(true)
		# Legacy snapshots omit the additive semantic fields: fill stable defaults.
		entry["yaw"] = float(entry.get("yaw", 0.0))
		entry["mounted"] = bool(entry.get("mounted", false))
		entry["queue_count"] = int(entry.get("queue_count", 0))
		entry["queue_unit_id"] = entry.get("queue_unit_id", &"") as StringName
		entry["queue_progress"] = float(entry.get("queue_progress", 0.0))
		SkirmishWireDetails.apply_defaults(entry)
		_entity_cache[int(entry["id"])] = entry
	_players_cache = (parsed["players"] as Dictionary).duplicate(true)
	_sites_cache = {}
	_relic_cache = [] as Array[Dictionary]
	_resource_cache = {}
	_state_history.clear()
	_state_history_order.clear()
	_chunks.clear()
	_store_client_history(seq)
	_viewer_slot = _local_slot
	_last_snapshot_seq = seq
	_bump_stat("legacy_frames")
	_last_snapshot = _materialize_snapshot(parsed, _local_slot)
	return _last_snapshot


func _accept_compact_frame(envelope: Dictionary) -> Dictionary:
	var meta: Dictionary = SkirmishWire.validate_envelope(envelope)
	if meta.is_empty():
		_bump_stat("invalid_frames")
		return {}
	if _local_slot > 0 and int(meta["viewer"]) != _local_slot:
		_bump_stat("invalid_frames")
		return {}
	var frame_bytes: int = (envelope["f"] as PackedByteArray).size()
	_sync_stats["last_frame_bytes"] = frame_bytes
	_sync_stats["max_frame_bytes"] = maxi(int(_sync_stats.get("max_frame_bytes", 0)), frame_bytes)
	var seq: int = int(meta["seq"])
	if seq <= _last_snapshot_seq:
		_chunks.erase(seq)
		_bump_stat("duplicate_frames" if _last_snapshot_seq == seq else "stale_frames")
		return {}
	var complete: Dictionary = _collect_chunks(meta)
	if complete.is_empty():
		return {}
	var payload: PackedByteArray = complete["payload"] as PackedByteArray
	var delta: bool = bool(complete["delta"])
	var base_state: Dictionary = {}
	if delta:
		var base_seq: int = int(complete["base_seq"])
		if base_seq == _last_snapshot_seq:
			base_state = {"players": _players_cache, "entities": _entity_cache, "sites": _sites_cache, "relic_pickups": _relic_cache}
		elif _state_history.has(base_seq):
			base_state = _state_history[base_seq] as Dictionary
		else:
			_bump_stat("missing_base")
			_request_resync()
			return {}
	var decoded: Dictionary = SkirmishWire.decode_payload(complete, payload, base_state)
	if not bool(decoded.get("ok", false)):
		if (decoded.get("error", &"") as StringName) == &"missing_base":
			_bump_stat("missing_base")
			_request_resync()
		else:
			_bump_stat("invalid_frames")
		return {}
	var state: Dictionary = decoded["state"] as Dictionary
	_players_cache = state["players"] as Dictionary
	_entity_cache = state["entities"] as Dictionary
	_sites_cache = state["sites"] as Dictionary
	_relic_cache = state.get("relic_pickups", [] as Array[Dictionary]) as Array[Dictionary]
	for raw_node: Variant in state["resource_upserts"] as Array:
		var node: Dictionary = raw_node as Dictionary
		_resource_cache[int(node["id"])] = node.duplicate(true)
	for raw_id: Variant in state["resource_removals"] as Array:
		_resource_cache.erase(int(raw_id))
	_viewer_slot = int(complete["viewer"])
	_last_snapshot_seq = seq
	_store_client_history(seq)
	_bump_stat("deltas" if delta else "keyframes")
	var header: Dictionary = {
		"seq": seq, "tick": int(complete["tick"]), "elapsed": float(complete["elapsed"]),
		"winner_player_id": int(complete["winner_player"]),
		"winner_team_id": int(complete["winner_team"]),
	}
	_last_snapshot = _materialize_snapshot(header, _viewer_slot)
	_send_ack(seq)
	return _last_snapshot


func _collect_chunks(meta: Dictionary) -> Dictionary:
	var seq: int = int(meta["seq"])
	var count: int = int(meta["chunk_count"])
	if count <= 1:
		if int(meta["chunk_index"]) != 0:
			_bump_stat("invalid_frames")
			return {}
		return meta
	var entry: Dictionary = _chunks.get(seq, {}) as Dictionary
	if (
		entry.is_empty() or int(entry.get("count", 0)) != count
		or bool(entry.get("delta", false)) != bool(meta["delta"])
		or int(entry.get("base_seq", -1)) != int(meta["base_seq"])
		or int(entry.get("viewer", -1)) != int(meta["viewer"])
	):
		entry = {
			"count": count, "parts": [], "delta": bool(meta["delta"]),
			"base_seq": int(meta["base_seq"]), "viewer": int(meta["viewer"]), "meta": meta,
		}
		var fresh_parts: Array = entry["parts"] as Array
		fresh_parts.resize(count)
		_chunks[seq] = entry
	var parts: Array = entry["parts"] as Array
	parts[int(meta["chunk_index"])] = meta["payload"]
	_bump_stat("chunks")
	for index: int in range(count):
		if parts[index] == null:
			return {}
	var payload := PackedByteArray()
	for index: int in range(count):
		payload.append_array(parts[index] as PackedByteArray)
	_chunks.erase(seq)
	for raw_key: Variant in _chunks.keys():
		if int(raw_key) < seq - 8:
			_chunks.erase(raw_key)
	var complete: Dictionary = (entry["meta"] as Dictionary).duplicate()
	complete["payload"] = payload
	return complete


func _store_client_history(seq: int) -> void:
	if not _state_history.has(seq):
		_state_history_order.append(seq)
	_state_history[seq] = {"players": _players_cache, "entities": _entity_cache, "sites": _sites_cache, "relic_pickups": _relic_cache}
	while _state_history_order.size() > STATE_HISTORY_SIZE:
		var oldest: int = int(_state_history_order.pop_front())
		_state_history.erase(oldest)


func _materialize_snapshot(header: Dictionary, viewer: int) -> Dictionary:
	var entities: Array = []
	for entry: Variant in _entity_cache.values():
		entities.append((entry as Dictionary).duplicate(true))
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["id"]) < int(b["id"])
	)
	var resources: Array = []
	for entry: Variant in _resource_cache.values():
		resources.append((entry as Dictionary).duplicate(true))
	resources.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["id"]) < int(b["id"])
	)
	var sites: Array = []
	for entry: Variant in _sites_cache.values():
		sites.append((entry as Dictionary).duplicate(true))
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["site_id"]) < String(b["site_id"])
	)
	return {
		"kind": "skirmish", "seq": int(header["seq"]), "tick": int(header["tick"]),
		"elapsed": snappedf(float(header["elapsed"]), 0.1),
		"players": _players_cache.duplicate(true), "entities": entities,
		"resources": resources, "sites": sites, "relic_pickups": _relic_cache.duplicate(true),
		"winner_player_id": int(header.get("winner_player_id", 0)),
		"winner_team_id": int(header.get("winner_team_id", 0)),
		"you_slot": viewer,
	}


func _send_ack(seq: int) -> void:
	if not _bridge_active() or not _bridge.is_connected_client():
		return
	var room_id: String = get_room_id()
	if room_id.is_empty():
		return
	_bridge.request_skirmish_ack(room_id, seq)


func _request_resync() -> void:
	if not _bridge_active() or not _bridge.is_connected_client():
		return
	var room_id: String = get_room_id()
	if room_id.is_empty():
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_resync_ms < RESYNC_COOLDOWN_MS:
		return
	_last_resync_ms = now_ms
	_bump_stat("resync_requests")
	_bridge.request_skirmish_resync(room_id)


func _bump_stat(key: String) -> void:
	_sync_stats[key] = int(_sync_stats.get(key, 0)) + 1


func _on_skirmish_events(events: Array) -> void:
	for raw: Variant in events:
		var event: Dictionary = SkirmishSnapshot.sanitize_event(raw)
		if event.is_empty():
			continue
		var seq: int = int(event["seq"])
		if seq <= _last_event_seq:
			continue
		_last_event_seq = seq
		_queued_events.append(event)
		event_received.emit(event.duplicate(true))


func _on_match_ended_received(winner_slot: int, final_snapshot: Dictionary) -> void:
	_in_match = false
	_match_over = true
	_paused = false
	_pause_state = {}
	_winner_player_id = winner_slot
	var parsed_final: Dictionary = SkirmishSnapshot.parse(final_snapshot)
	_final_snapshot = parsed_final if not parsed_final.is_empty() else final_snapshot.duplicate(true)
	_winner_team_id = 0
	if winner_slot > 0:
		if not parsed_final.is_empty():
			_winner_team_id = int(parsed_final.get("winner_team_id", 0))
		if _winner_team_id <= 0 and not _roster.is_empty():
			_winner_team_id = MatchRoster.from_dict(_roster).get_team_id(winner_slot)
	match_finished.emit(_winner_player_id, _winner_team_id, _final_snapshot.duplicate(true))


func _on_feedback_received(message: String, is_error: bool) -> void:
	_last_feedback_message = message
	_last_feedback_error = is_error
	_feedback_count += 1
	feedback_received.emit(message, is_error)


func _on_match_paused_received(pause_state: Dictionary) -> void:
	_pause_state = pause_state.duplicate(true)
	_paused = bool(_pause_state.get("paused", false))
	pause_changed.emit(_paused, _pause_state.duplicate(true))


func _on_match_resumed_received(room_state: Dictionary) -> void:
	_paused = false
	_pause_state = {"paused": false, "players": [], "min_remaining_ms": 0, "label": ""}
	_apply_room_state(room_state)
	pause_changed.emit(false, _pause_state.duplicate(true))
	resumed.emit(_room_state.duplicate(true))


func _on_player_replaced_by_ai_received(slot: int, player_name: String) -> void:
	if slot > 0 and slot == _local_slot:
		_local_ai_slot = slot
		_ai_takeover_name = player_name
	local_ai_takeover.emit(slot, player_name)


func _on_resume_session_result_received(ok: bool, room_state: Dictionary, assigned_slot: int, snapshot: Dictionary, error_code: StringName, message: String) -> void:
	if not ok:
		_last_feedback_message = message
		_last_feedback_error = true
		_feedback_count += 1
		resume_result.emit(false, error_code, message)
		return
	_local_slot = assigned_slot
	_apply_room_state(room_state)
	_in_match = (room_state.get("state", &"") as StringName) == &"in_match"
	_paused = false
	_pause_state = {}
	if _in_match and not snapshot.is_empty():
		var parsed: Dictionary = _accept_snapshot(get_room_id(), snapshot)
		if not parsed.is_empty():
			snapshot_accepted.emit(parsed.duplicate(true))
	resume_result.emit(true, &"", "")
