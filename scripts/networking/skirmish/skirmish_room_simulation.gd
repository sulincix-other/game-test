class_name SkirmishRoomSimulation
extends Node3D
## Server-only authoritative skirmish simulation for one dedicated-server room.
##
## Owns a hidden [TestValleyMap], a [SkirmishWorld] configured from the room's
## [MatchRoster] and the AI controllers for AI/takeover slots. It exposes the
## same room-facing surface as [DuelRoomSimulation] (pause, rebind, AI takeover,
## snapshot capture, shutdown) plus a bounded, validated command intent entry
## point ([method handle_command]) with per-slot monotonic request-id dedupe and
## a per-slot [CommandRateLimiter]. Every gameplay rule stays in SkirmishWorld:
## ownership, team, cost, placement, production and victory are validated there.

const SNAPSHOT_INTERVAL_SECONDS: float = 0.05
const MAX_SNAPSHOTS_PER_STEP: int = 4
const COMMANDS_PER_SECOND: int = 20
const MAX_REQUEST_IDS_TRACKED: int = 256
const MAX_ENTITY_IDS_PER_COMMAND: int = 64
const MAX_ID_TEXT_LENGTH: int = 64
const MAP_SCENE: PackedScene = preload("res://scenes/maps/test_valley.tscn")
const TOO_MANY_COMMANDS_FEEDBACK: String = "Too many commands - slow down."
const INVALID_COMMAND_FEEDBACK: String = "Invalid command."
const MATCH_OVER_FEEDBACK: String = "Match has ended."
const MATCH_PAUSED_FEEDBACK: String = "Match is paused."
const AI_CONTROLLED_FEEDBACK: String = "AI controls this slot."
const STALE_COMMAND_FEEDBACK: String = "Stale command."
const RATE_LIMIT_FEEDBACK_INTERVAL_SECONDS: float = 1.0
const ACTION_KEYS: Dictionary = {
	&"move": ["entity_ids", "destination"],
	&"stop": ["entity_ids"],
	&"attack": ["unit_ids", "target_entity_id"],
	&"gather": ["worker_ids", "node_entity_id"],
	&"build": ["worker_ids", "building_id", "position"],
	&"train": ["building_entity_id", "unit_id"],
	&"research": ["tech_id"],
	&"advance_age": [],
}

var auto_tick: bool = false

var _configured: bool = false
var _shutdown: bool = false
var _room_id: String = ""
var _peer_for_slot: Dictionary = {}
var _slot_for_peer: Dictionary = {}
var _on_snapshot: Callable = Callable()
var _on_event: Callable = Callable()
var _on_finished: Callable = Callable()
var _on_feedback: Callable = Callable()
var _roster: MatchRoster = null
var _map: TestValleyMap = null
var _world: SkirmishWorld = null
var _takeover_slots: Dictionary = {}
var _local_ai: Dictionary = {}
var _finished: bool = false
var _winner_slot: int = -1
var _paused: bool = false
var _snapshot_seq: int = 0
var _event_seq: int = 0
var _tick: int = 0
var _elapsed_seconds: float = 0.0
var _snapshot_accumulator: float = 0.0
var _rate_limiter: CommandRateLimiter = CommandRateLimiter.new(COMMANDS_PER_SECOND, 1.0)
var _request_state: Dictionary = {}
var _pending_events: Array[Dictionary] = []
var _last_rate_feedback_time: Dictionary = {}


func _ready() -> void:
	if _configured:
		_refresh_navigation()


func _physics_process(delta: float) -> void:
	if auto_tick:
		advance(delta)


## Builds the hidden authoritative skirmish world for [param room_id].
## [param slot_peers] maps slot (1..8) -> peer_id. Callbacks:
##   on_snapshot(room_id: String, snapshot: Dictionary)
##   on_event(room_id: String, events: Array)
##   on_finished(room_id: String, winner_slot: int, final_snapshot: Dictionary)
##   on_feedback(peer_id: int, message: String, is_error: bool)
func configure(
	room_id: String,
	slot_peers: Dictionary,
	roster: MatchRoster,
	on_snapshot: Callable,
	on_event: Callable,
	on_finished: Callable,
	on_feedback: Callable
) -> void:
	if _configured or _shutdown or roster == null:
		return
	_room_id = room_id.strip_edges()
	_roster = roster.duplicate_roster()
	_roster.resolve_names(_roster.seed)
	_peer_for_slot.clear()
	_slot_for_peer.clear()
	for raw_slot: Variant in slot_peers.keys():
		var slot: int = int(raw_slot)
		var peer_id: int = int(slot_peers[raw_slot])
		if slot < 1 or slot > MatchRoster.MAX_SLOTS or peer_id <= 0:
			continue
		if _roster.get_slot_kind(slot) != MatchRoster.KIND_HUMAN:
			continue
		var existing: int = int(_slot_for_peer.get(peer_id, 0))
		if existing != 0 and existing != slot:
			continue
		_peer_for_slot[slot] = peer_id
		_slot_for_peer[peer_id] = slot
	_on_snapshot = on_snapshot
	_on_event = on_event
	_on_finished = on_finished
	_on_feedback = on_feedback
	_configured = true
	_build_world()


func _build_world() -> void:
	_map = MAP_SCENE.instantiate() as TestValleyMap
	if _map == null:
		_feedback_raw(INVALID_COMMAND_FEEDBACK, true)
		return
	_map.name = "SkirmishMap"
	add_child(_map)
	_map.visible = false
	var size_id: StringName = _roster.size_id
	var player_count: int = maxi(_roster.get_player_count(), 2)
	var definition: MapDefinition = MapGenerator.generate_for_match(
		_roster.seed, size_id, player_count, _map.definition
	)
	_map.rebuild_for_definition(definition)
	_world = SkirmishWorld.new()
	_world.name = "SkirmishWorld"
	add_child(_world)
	_world.configure(_map, {}, {}, _roster)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.set_ai_enabled(true)
	_world.feedback.connect(_on_world_feedback)
	_world.start_match()
	_world.match_ended.connect(_on_world_match_ended)
	_world.player_eliminated.connect(_on_world_player_eliminated)
	_world.entity_removed.connect(_on_world_entity_removed)
	_world.entity_spawned.connect(_on_world_entity_spawned)
	_world.building_completed.connect(_on_world_building_completed)
	_world.unit_trained.connect(_on_world_unit_trained)
	_world.research_started.connect(_on_world_research_started)
	_world.research_completed.connect(_on_world_research_completed)
	_world.age_advance_started.connect(_on_world_age_advance_started)
	_world.age_advanced.connect(_on_world_age_advanced)


func _refresh_navigation() -> void:
	if _map != null and is_instance_valid(_map) and _map.has_method("refresh_navigation"):
		_map.call("refresh_navigation")


## Advances the room by [param delta] seconds: world simulation (including AI
## controllers), reliable event flush, then snapshots at 20 Hz. Paused or
## finished rooms do not advance. [method capture_snapshot] still works.
func advance(delta: float) -> void:
	if _shutdown or not _configured or _world == null:
		return
	if not is_finite(delta) or delta <= 0.0 or _paused or _finished:
		return
	_tick += 1
	_elapsed_seconds += delta
	_step_local_ai(delta)
	if not _finished:
		_world.advance(delta)
	_flush_events()
	if _finished:
		return
	_snapshot_accumulator += delta
	var emitted: int = 0
	while _snapshot_accumulator >= SNAPSHOT_INTERVAL_SECONDS and emitted < MAX_SNAPSHOTS_PER_STEP:
		_snapshot_accumulator -= SNAPSHOT_INTERVAL_SECONDS
		_snapshot_seq += 1
		if not _on_snapshot.is_null():
			_on_snapshot.call(_room_id, _build_snapshot(_snapshot_seq))
		emitted += 1
	if _snapshot_accumulator >= SNAPSHOT_INTERVAL_SECONDS:
		_snapshot_accumulator = 0.0


func _step_local_ai(delta: float) -> void:
	for entry: Variant in _local_ai.values():
		var controller: SkirmishAiController = entry as SkirmishAiController
		if controller != null and is_instance_valid(controller):
			controller.advance(delta)


## Sends a pre-formatted feedback line to the human owner of [param slot].
func report_feedback(slot: int, message: String, is_error: bool) -> void:
	_send_feedback(slot, message, is_error)


func set_paused(paused: bool) -> void:
	if _shutdown:
		return
	_paused = paused


func is_paused() -> bool:
	return _paused


## Re-binds [param slot]'s peer mapping to a reconnected peer. Fails for AI
## slots, invalid slots and peers already bound to another seat.
func rebind_slot_peer(slot: int, new_peer_id: int) -> bool:
	if _shutdown or not _configured or _finished or _roster == null:
		return false
	if slot < 1 or slot > MatchRoster.MAX_SLOTS or new_peer_id <= 0:
		return false
	if _roster.get_slot_kind(slot) != MatchRoster.KIND_HUMAN or is_ai_slot(slot):
		return false
	var previous_slot: int = int(_slot_for_peer.get(new_peer_id, 0))
	if previous_slot != 0 and previous_slot != slot:
		return false
	var old_peer: int = int(_peer_for_slot.get(slot, 0))
	if old_peer == new_peer_id:
		return true
	if old_peer > 0 and int(_slot_for_peer.get(old_peer, 0)) == slot:
		_slot_for_peer.erase(old_peer)
	_peer_for_slot[slot] = new_peer_id
	_slot_for_peer[new_peer_id] = slot
	return true


## Hands [param slot]'s nation/team/economy to server-side AI (grace expiry).
## Roster slot becomes AI when allowed; slot 1 keeps its protected human roster
## entry and is driven by a simulation-owned [SkirmishAiController] instead.
func enable_ai_for_slot(slot: int) -> bool:
	if _shutdown or not _configured or _finished or _roster == null or _world == null:
		return false
	if slot < 1 or slot > MatchRoster.MAX_SLOTS:
		return false
	if not _roster.is_active(slot):
		return false
	if is_ai_slot(slot):
		return true
	var saved_team: int = _roster.get_slot_team(slot)
	var saved_nation: StringName = _roster.get_slot_nation(slot)
	var saved_name: String = _roster.get_slot_name(slot)
	var takeover_name: String = ReconnectPolicy.takeover_name(saved_name)
	_takeover_slots[slot] = true
	var old_peer: int = int(_peer_for_slot.get(slot, 0))
	if old_peer > 0:
		_slot_for_peer.erase(old_peer)
	_peer_for_slot.erase(slot)
	var changed: bool = _roster.set_player_kind(slot, MatchRoster.KIND_AI)
	if changed:
		_roster.set_slot_team(slot, saved_team)
		if saved_nation != &"":
			_roster.set_slot_nation(slot, saved_nation)
		_roster.set_slot_name(slot, takeover_name)
		_world.set_roster(_roster)
		var controller: SkirmishAiController = _world.get_ai_controller(slot)
		if controller != null:
			controller.set_enabled(true)
			controller.reset_timers()
			return true
	var local := SkirmishAiController.new()
	local.name = "TakeoverAi%d" % slot
	add_child(local)
	local.set_physics_process(false)
	local.set_process(false)
	local.configure(_world, slot)
	local.set_enabled(true)
	local.reset_timers()
	_local_ai[slot] = local
	return true


## True when [param slot] is AI-controlled (roster AI or takeover AI).
func is_ai_slot(slot: int) -> bool:
	if _takeover_slots.has(slot):
		return true
	if _roster == null or slot < 1 or slot > MatchRoster.MAX_SLOTS:
		return false
	if not _roster.is_active(slot):
		return false
	return _roster.get_slot_kind(slot) == MatchRoster.KIND_AI


## Entry point for one validated client command intent. [param slot] is the
## authenticated sender's seat (mapped by the server from the transport peer).
## Returns true only when the world accepted the command.
func handle_command(slot: int, request: Dictionary) -> bool:
	if _shutdown or not _configured or _world == null:
		return false
	if _finished or _winner_slot >= 0:
		_send_feedback(slot, MATCH_OVER_FEEDBACK, true)
		return false
	if _paused:
		_send_feedback(slot, MATCH_PAUSED_FEEDBACK, true)
		return false
	if not _is_controllable_slot(slot):
		if is_ai_slot(slot) or (_roster != null and slot >= 1 and slot <= MatchRoster.MAX_SLOTS and _roster.get_slot_kind(slot) == MatchRoster.KIND_AI):
			_send_feedback(slot, AI_CONTROLLED_FEEDBACK, true)
		return false
	var request_id: int = _read_request_id(request.get("request_id", null))
	if request_id <= 0:
		_send_feedback(slot, INVALID_COMMAND_FEEDBACK, true)
		return false
	var state: Dictionary = _request_state.get(slot, {}) as Dictionary
	var seen: Dictionary = state.get("seen", {}) as Dictionary
	if seen.has(request_id):
		return false
	var last_id: int = int(state.get("last_id", 0))
	if request_id <= last_id:
		_send_feedback(slot, STALE_COMMAND_FEEDBACK, true)
		return false
	if not _rate_limiter.allow(slot, _elapsed_seconds):
		_send_rate_limited_feedback(slot)
		return false
	var normalized: Dictionary = _validate_request(request)
	if normalized.is_empty():
		_send_feedback(slot, INVALID_COMMAND_FEEDBACK, true)
		return false
	_record_request_id(slot, request_id, state, seen)
	var action: StringName = normalized["action"] as StringName
	var accepted: bool = _execute_action(slot, action, normalized)
	_flush_events()
	return accepted


func _is_controllable_slot(slot: int) -> bool:
	if slot < 1 or slot > MatchRoster.MAX_SLOTS or not _peer_for_slot.has(slot):
		return false
	if _takeover_slots.has(slot) or _roster == null:
		return false
	if not _roster.is_active(slot):
		return false
	return _roster.get_slot_kind(slot) == MatchRoster.KIND_HUMAN


func _read_request_id(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT:
		return -1
	var value: int = int(raw)
	if value <= 0 or value > SkirmishSnapshot.MAX_ID:
		return -1
	return value


func _validate_request(request: Dictionary) -> Dictionary:
	if request.is_empty():
		return {}
	var fields: Dictionary = {}
	for raw_key: Variant in request.keys():
		if not (raw_key is String or raw_key is StringName):
			return {}
		var key: String = String(raw_key)
		if fields.has(key):
			return {}
		fields[key] = request[raw_key]
	var action_value: Variant = fields.get("action", null)
	if not (action_value is String or action_value is StringName):
		return {}
	var action: StringName = StringName(String(action_value).strip_edges().to_lower())
	if not ACTION_KEYS.has(action):
		return {}
	var expected: Array = ACTION_KEYS[action] as Array
	var allowed: Array = ["request_id", "action"]
	allowed.append_array(expected)
	for key: String in fields.keys():
		if not allowed.has(key):
			return {}
	var out: Dictionary = {"action": action}
	match action:
		&"move":
			var ids: Variant = _read_ids(fields.get("entity_ids", null))
			var destination: Variant = _read_vector(fields.get("destination", null))
			if ids == null or destination == null:
				return {}
			out["entity_ids"] = ids
			out["destination"] = destination
		&"stop":
			var stop_ids: Variant = _read_ids(fields.get("entity_ids", null))
			if stop_ids == null:
				return {}
			out["entity_ids"] = stop_ids
		&"attack":
			var attack_ids: Variant = _read_ids(fields.get("unit_ids", null))
			var target_id: int = _read_entity_id(fields.get("target_entity_id", null))
			if attack_ids == null or target_id <= 0:
				return {}
			out["unit_ids"] = attack_ids
			out["target_entity_id"] = target_id
		&"gather":
			var gather_ids: Variant = _read_ids(fields.get("worker_ids", null))
			var node_id: int = _read_entity_id(fields.get("node_entity_id", null))
			if gather_ids == null or node_id <= 0:
				return {}
			out["worker_ids"] = gather_ids
			out["node_entity_id"] = node_id
		&"build":
			var build_ids: Variant = _read_ids(fields.get("worker_ids", null))
			var building_id: StringName = _read_id_text(fields.get("building_id", null))
			var position: Variant = _read_vector(fields.get("position", null))
			if build_ids == null or String(building_id).is_empty() or position == null:
				return {}
			out["worker_ids"] = build_ids
			out["building_id"] = building_id
			out["position"] = position
		&"train":
			var building_entity_id: int = _read_entity_id(fields.get("building_entity_id", null))
			var unit_id: StringName = _read_id_text(fields.get("unit_id", null))
			if building_entity_id <= 0 or String(unit_id).is_empty():
				return {}
			out["building_entity_id"] = building_entity_id
			out["unit_id"] = unit_id
		&"research":
			var tech_id: StringName = _read_id_text(fields.get("tech_id", null))
			if String(tech_id).is_empty():
				return {}
			out["tech_id"] = tech_id
		&"advance_age":
			pass
	return out


func _read_entity_id(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT:
		return -1
	var value: int = int(raw)
	if value <= 0 or value > SkirmishSnapshot.MAX_ID:
		return -1
	return value


func _read_ids(raw: Variant) -> Variant:
	if not (raw is Array):
		return null
	var source: Array = raw as Array
	if source.is_empty() or source.size() > MAX_ENTITY_IDS_PER_COMMAND:
		return null
	var ids: Array[int] = []
	for item: Variant in source:
		var entity_id: int = _read_entity_id(item)
		if entity_id <= 0:
			return null
		ids.append(entity_id)
	return ids


func _read_vector(raw: Variant) -> Variant:
	if not (raw is Vector3):
		return null
	var value: Vector3 = raw as Vector3
	if not value.is_finite():
		return null
	if absf(value.x) > SkirmishSnapshot.MAX_COORD or absf(value.y) > SkirmishSnapshot.MAX_COORD or absf(value.z) > SkirmishSnapshot.MAX_COORD:
		return null
	return value


func _read_id_text(raw: Variant) -> StringName:
	if not (raw is String or raw is StringName):
		return &""
	var text: String = String(raw).strip_edges().to_lower()
	if text.is_empty() or text.length() > MAX_ID_TEXT_LENGTH:
		return &""
	for index: int in range(text.length()):
		var code: int = text.unicode_at(index)
		var ok: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 46 or code == 95 or code == 45
		if not ok:
			return &""
	return StringName(text)


func _execute_action(slot: int, action: StringName, params: Dictionary) -> bool:
	match action:
		&"move":
			return _world.request_move(slot, params["entity_ids"] as Array[int], params["destination"] as Vector3)
		&"stop":
			return _world.request_stop(slot, params["entity_ids"] as Array[int])
		&"attack":
			return _world.request_attack(slot, params["unit_ids"] as Array[int], int(params["target_entity_id"]))
		&"gather":
			return _world.request_gather(slot, params["worker_ids"] as Array[int], int(params["node_entity_id"]))
		&"build":
			var built: Dictionary = _world.request_build(
				slot, params["worker_ids"] as Array[int], params["building_id"] as StringName,
				params["position"] as Vector3
			)
			return bool(built.get("ok", false))
		&"train":
			var trained: Dictionary = _world.request_train(
				slot, int(params["building_entity_id"]), params["unit_id"] as StringName
			)
			return bool(trained.get("ok", false))
		&"research":
			var researched: Dictionary = _world.request_research(slot, params["tech_id"] as StringName)
			return bool(researched.get("ok", false))
		&"advance_age":
			var advanced: Dictionary = _world.request_advance_age(slot)
			return bool(advanced.get("ok", false))
	return false


func _record_request_id(slot: int, request_id: int, state: Dictionary, seen: Dictionary) -> void:
	var order: Array = state.get("order", []) as Array
	seen[request_id] = true
	order.append(request_id)
	while order.size() > MAX_REQUEST_IDS_TRACKED:
		var oldest: int = int(order.pop_front())
		seen.erase(oldest)
	state["last_id"] = request_id
	state["seen"] = seen
	state["order"] = order
	_request_state[slot] = state


func _send_rate_limited_feedback(slot: int) -> void:
	var now: float = _elapsed_seconds
	var last_time: float = float(_last_rate_feedback_time.get(slot, -RATE_LIMIT_FEEDBACK_INTERVAL_SECONDS - 1.0))
	if now - last_time < RATE_LIMIT_FEEDBACK_INTERVAL_SECONDS:
		return
	_last_rate_feedback_time[slot] = now
	_send_feedback(slot, TOO_MANY_COMMANDS_FEEDBACK, true)


# --- Snapshots and reliable events ---------------------------------------------

func _build_snapshot(seq: int) -> Dictionary:
	var players: Dictionary = {}
	var entities: Array = []
	if _world != null and _roster != null:
		for player_id: int in _roster.get_active_player_ids():
			var wallet: Dictionary = _world.get_player_resources(player_id)
			var team_id: int = _roster.get_team_id(player_id)
			var score: int = int(round(_world.get_team_score(team_id)))
			players[player_id] = SkirmishSnapshot.make_player_entry(
				int(wallet.get("wood", 0)), int(wallet.get("stone", 0)),
				int(wallet.get("gold", 0)), int(wallet.get("food", 0)),
				_world.get_current_age(player_id), score, _world.is_player_eliminated(player_id)
			)
			for unit: SkirmishUnitEntity in _world.get_units(player_id):
				if unit == null or not is_instance_valid(unit) or not unit.is_alive() or unit.definition == null:
					continue
				var task: StringName = unit.get_task()
				if String(task).is_empty():
					task = &"idle"
				entities.append(SkirmishSnapshot.make_entity_entry(
					unit.entity_id, &"unit", player_id, unit.definition.unit_id,
					unit.global_position, unit.get_health(), unit.get_max_health(), task, 1.0
				))
			for building: BuildingEntity in _world.get_buildings(player_id):
				if building == null or not is_instance_valid(building) or not building.is_alive() or building.definition == null:
					continue
				var complete: bool = building.is_constructed()
				entities.append(SkirmishSnapshot.make_entity_entry(
					building.entity_id, &"building", player_id, building.definition.building_id,
					building.global_position, building.get_health(), building.get_max_health(),
					&"complete" if complete else &"construction",
					1.0 if complete else building.get_construction_progress()
				))
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["id"]) < int(b["id"])
	)
	var winner_player: int = 0
	var winner_team: int = 0
	if _finished or _world.is_match_over():
		winner_player = _winner_slot if _finished else _world.get_winner_player_id()
		winner_player = maxi(winner_player, 0)
		if winner_player > 0 and _roster != null:
			winner_team = _roster.get_team_id(winner_player)
		elif _world.is_match_over():
			winner_team = maxi(_world.get_winner_team_id(), 0)
	return SkirmishSnapshot.build(
		seq, _tick, _elapsed_seconds, players, entities, winner_player, winner_team
	)


func _queue_event(event_type: StringName, fields: Dictionary) -> void:
	_event_seq += 1
	var event: Dictionary = {"seq": _event_seq, "tick": _tick, "type": event_type}
	for key: Variant in fields.keys():
		event[key] = fields[key]
	var safe: Dictionary = SkirmishSnapshot.sanitize_event(event)
	if not safe.is_empty():
		_pending_events.append(safe)


func _flush_events() -> void:
	if _pending_events.is_empty() or _on_event.is_null():
		_pending_events.clear()
		return
	var pending: Array[Dictionary] = _pending_events.duplicate()
	_pending_events.clear()
	var index: int = 0
	while index < pending.size():
		var batch: Array = []
		while index < pending.size() and batch.size() < SkirmishSnapshot.MAX_EVENTS_PER_PACKET:
			batch.append(pending[index])
			index += 1
		_on_event.call(_room_id, batch)


func _on_world_entity_spawned(entity: Node3D) -> void:
	if _finished or not (entity is BuildingEntity):
		return
	var building: BuildingEntity = entity as BuildingEntity
	if building.definition == null:
		return
	_queue_event(&"building_placed", {
		"entity_id": building.entity_id, "owner": building.owner_player_id,
		"def_id": building.definition.building_id,
		"x": building.global_position.x, "y": building.global_position.y, "z": building.global_position.z,
	})


func _on_world_building_completed(building: BuildingEntity) -> void:
	if _finished or building == null or building.definition == null:
		return
	_queue_event(&"building_completed", {
		"entity_id": building.entity_id, "owner": building.owner_player_id,
		"def_id": building.definition.building_id,
	})


func _on_world_unit_trained(unit: SkirmishUnitEntity) -> void:
	if _finished or unit == null or unit.definition == null:
		return
	_queue_event(&"unit_trained", {
		"entity_id": unit.entity_id, "owner": unit.owner_player_id,
		"def_id": unit.definition.unit_id,
	})


func _on_world_entity_removed(entity_id: int) -> void:
	if _finished or entity_id <= 0:
		return
	_queue_event(&"entity_removed", {"entity_id": entity_id})


func _on_world_research_started(player_id: int, tech_id: StringName) -> void:
	if _finished:
		return
	_queue_event(&"research_started", {"owner": player_id, "tech_id": tech_id})


func _on_world_research_completed(player_id: int, tech_id: StringName) -> void:
	if _finished:
		return
	_queue_event(&"research_completed", {"owner": player_id, "tech_id": tech_id})


func _on_world_age_advance_started(player_id: int, target_age_id: StringName) -> void:
	if _finished:
		return
	_queue_event(&"age_advance_started", {"owner": player_id, "target_age_id": target_age_id})


func _on_world_age_advanced(player_id: int, previous_age_id: StringName, new_age_id: StringName) -> void:
	if _finished:
		return
	_queue_event(&"age_advanced", {
		"owner": player_id, "previous_age_id": previous_age_id, "new_age_id": new_age_id,
	})


func _on_world_player_eliminated(player_id: int) -> void:
	if _finished:
		return
	_queue_event(&"player_eliminated", {"player_id": player_id})


func _on_world_match_ended(winner_player_id: int) -> void:
	if _finished or _shutdown:
		return
	var winner: int = winner_player_id
	if winner < 0 or (_roster != null and not _roster.is_active(winner)):
		winner = 0
	var winner_team: int = _roster.get_team_id(winner) if (winner > 0 and _roster != null) else 0
	_finished = true
	_winner_slot = winner
	_queue_event(&"match_ended", {"winner_player_id": winner, "winner_team_id": winner_team})
	_flush_events()
	_snapshot_seq += 1
	var final_snapshot: Dictionary = _build_snapshot(_snapshot_seq)
	if not _on_finished.is_null():
		_on_finished.call(_room_id, _winner_slot, final_snapshot)


func _on_world_feedback(player_id: int, message: String, is_error: bool) -> void:
	_send_feedback(player_id, message, is_error)


func _send_feedback(slot: int, message: String, is_error: bool) -> void:
	var peer_id: int = int(_peer_for_slot.get(slot, 0))
	if peer_id <= 0 or _on_feedback.is_null():
		return
	_on_feedback.call(peer_id, message, is_error)


func _feedback_raw(message: String, is_error: bool) -> void:
	for raw_slot: Variant in _peer_for_slot.keys():
		_send_feedback(int(raw_slot), message, is_error)


# --- Queries -------------------------------------------------------------------

func capture_snapshot() -> Dictionary:
	if not _configured or _world == null:
		return {}
	_snapshot_seq += 1
	return _build_snapshot(_snapshot_seq)


func get_room_id() -> String:
	return _room_id


func get_slot_for_peer(peer_id: int) -> int:
	return int(_slot_for_peer.get(peer_id, 0))


func get_peer_for_slot(slot: int) -> int:
	return int(_peer_for_slot.get(slot, 0))


func get_active_player_ids() -> Array[int]:
	if _roster == null:
		return [] as Array[int]
	return _roster.get_active_player_ids()


## Winning player id (1..8), 0 for a draw, or -1 while running.
func get_winner_slot() -> int:
	return _winner_slot


func get_winner_team_id() -> int:
	if _winner_slot <= 0 or _roster == null:
		return 0
	return _roster.get_team_id(_winner_slot)


func is_finished() -> bool:
	return _finished


func is_configured() -> bool:
	return _configured


func get_map() -> TestValleyMap:
	return _map


func get_world() -> SkirmishWorld:
	return _world


func get_roster() -> MatchRoster:
	return _roster.duplicate_roster() if _roster != null else null


func get_rate_limiter() -> CommandRateLimiter:
	return _rate_limiter


## Authoritative room clock in seconds (advances only while unpaused and live).
func get_elapsed_seconds() -> float:
	return _elapsed_seconds


func shutdown() -> void:
	if _shutdown:
		return
	_shutdown = true
	_finished = true
	_paused = false
	_on_snapshot = Callable()
	_on_event = Callable()
	_on_finished = Callable()
	_on_feedback = Callable()
	for entry: Variant in _local_ai.values():
		var controller: SkirmishAiController = entry as SkirmishAiController
		if controller != null and is_instance_valid(controller):
			controller.set_enabled(false)
	_local_ai.clear()
	if _world != null and is_instance_valid(_world):
		_world.set_ai_enabled(false)
		_disconnect_world(&"feedback", _on_world_feedback)
		_disconnect_world(&"match_ended", _on_world_match_ended)
		_disconnect_world(&"player_eliminated", _on_world_player_eliminated)
		_disconnect_world(&"entity_removed", _on_world_entity_removed)
		_disconnect_world(&"entity_spawned", _on_world_entity_spawned)
		_disconnect_world(&"building_completed", _on_world_building_completed)
		_disconnect_world(&"unit_trained", _on_world_unit_trained)
		_disconnect_world(&"research_started", _on_world_research_started)
		_disconnect_world(&"research_completed", _on_world_research_completed)
		_disconnect_world(&"age_advance_started", _on_world_age_advance_started)
		_disconnect_world(&"age_advanced", _on_world_age_advanced)
	if is_inside_tree() or get_parent() != null:
		queue_free()
	else:
		free()


func _disconnect_world(signal_name: StringName, callable: Callable) -> void:
	if _world != null and is_instance_valid(_world) and _world.is_connected(signal_name, callable):
		_world.disconnect(signal_name, callable)
