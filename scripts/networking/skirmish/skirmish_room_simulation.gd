class_name SkirmishRoomSimulation
extends Node3D
## Server-only authoritative skirmish simulation for one dedicated-server room.
##
## Owns a hidden [TestValleyMap], a [SkirmishWorld] configured from the room's
## [MatchRoster] and the AI controllers for AI/takeover slots. It exposes the
## room-facing surface (pause, rebind, AI takeover, snapshot capture, shutdown)
## plus a bounded, validated command intent entry
## point ([method handle_command]) with per-slot monotonic request-id dedupe and
## a per-slot [CommandRateLimiter]. Every gameplay rule stays in SkirmishWorld:
## ownership, team, cost, placement, production and victory are validated there.

const SNAPSHOT_INTERVAL_SECONDS: float = 0.05
const MAX_SNAPSHOTS_PER_STEP: int = 4
const COMMANDS_PER_SECOND: int = 20
const MAX_REQUEST_IDS_TRACKED: int = 256
const MAX_ENTITY_IDS_PER_COMMAND: int = SkirmishCommandCodec.MAX_ENTITY_IDS
const MAX_ID_TEXT_LENGTH: int = SkirmishCommandCodec.MAX_ID_TEXT
const RESYNC_COOLDOWN_SECONDS: float = 0.1
const MAP_SCENE: PackedScene = preload("res://scenes/maps/test_valley.tscn")
const TOO_MANY_COMMANDS_FEEDBACK: String = "Too many commands - slow down."
const INVALID_COMMAND_FEEDBACK: String = "Invalid command."
const MATCH_OVER_FEEDBACK: String = "Match has ended."
const MATCH_PAUSED_FEEDBACK: String = "Match is paused."
const AI_CONTROLLED_FEEDBACK: String = "AI controls this slot."
const STALE_COMMAND_FEEDBACK: String = "Stale command."
const RATE_LIMIT_FEEDBACK_INTERVAL_SECONDS: float = 1.0
const EVENT_AUDIENCE_OWNER: int = 1
const EVENT_AUDIENCE_GLOBAL: int = 2
const EVENT_AUDIENCE_POSITION: int = 3
const EVENT_AUDIENCE_SELF: int = 4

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
var _match_options: Dictionary = {}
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
var _last_resync_time: Dictionary = {}
var _sync: SkirmishViewSync = SkirmishViewSync.new()
var _entity_info: Dictionary = {}   # entity_id -> {owner, position} for removal events

func _ready() -> void:
	if _configured:
		_refresh_navigation()

func _physics_process(delta: float) -> void:
	if auto_tick:
		advance(delta)

## Builds the hidden authoritative skirmish world for [param room_id].
## [param slot_peers] maps slot (1..8) -> peer_id; [param match_options] carries
## host-selected world options (fog, auto-attack, heroes, starting age,
## territory, combat morale). Callbacks:
##   on_snapshot(room_id: String, frames_by_slot: Dictionary) -> slot: Array[envelope]
##   on_event(room_id: String, batches_by_slot: Dictionary) -> slot: Array[Array[event]]
##   on_finished(room_id: String, winner_slot: int, final_snapshot: Dictionary)
##   on_feedback(peer_id: int, message: String, is_error: bool)
func configure(
	room_id: String,
	slot_peers: Dictionary,
	roster: MatchRoster,
	on_snapshot: Callable,
	on_event: Callable,
	on_finished: Callable,
	on_feedback: Callable,
	match_options: Dictionary = {}
) -> void:
	if _configured or _shutdown or roster == null:
		return
	_room_id = room_id.strip_edges()
	_roster = roster.duplicate_roster()
	_roster.resolve_names(_roster.seed)
	_match_options = match_options.duplicate(true) if match_options != null else {}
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
	var map_type_id: StringName = StringName(String(_match_options.get("map_type_id", "mainland")))
	var definition: MapDefinition = MapGenerator.generate_for_match(
		_roster.seed, size_id, player_count, _map.definition, map_type_id
	)
	_map.rebuild_for_definition(definition)
	_world = SkirmishWorld.new()
	_world.name = "SkirmishWorld"
	add_child(_world)
	_world.configure(_map, {}, _match_options, _roster)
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
	_world.building_upgraded.connect(_on_world_building_upgraded)
	_world.worker_specialized.connect(_on_world_worker_specialized)
	_world.hero_spawned.connect(_on_world_hero_spawned)
	_world.hero_died.connect(_on_world_hero_died)
	_world.hero_skill_used.connect(_on_world_hero_skill_used)
	_world.hero_mount_changed.connect(_on_world_hero_mount_changed)
	_world.hero_leveled_up.connect(_on_world_hero_leveled_up)
	_world.hero_relic_picked_up.connect(_on_world_hero_relic_picked_up)
	_world.hero_relic_dropped.connect(_on_world_hero_relic_dropped)
	_world.relic_drop_ping.connect(_on_world_relic_drop_ping)
	_world.wall_breached.connect(_on_world_wall_breached)
	_world.tree_felled.connect(_on_world_tree_felled)
	_world.animal_killed.connect(_on_world_animal_killed)
	_world.livestock_owner_changed.connect(_on_world_livestock_owner_changed)
	_world.capture_site_owner_changed.connect(_on_world_capture_site_owner_changed)
	_world.unit_converted.connect(_on_world_unit_converted)
	_world.under_attack_alert.connect(_on_world_under_attack_alert)
	_sync.reset()
	_refresh_entity_info()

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
		_emit_stream_frames(_snapshot_seq)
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
	# A rebound/resumed viewer may have missed frames: restart its sync with a
	# keyframe and a fresh resource stream.
	_sync.reset_viewer(slot)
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
	_sync.reset_viewer(slot)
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
	return SkirmishCommandCodec.sanitize(request)

func _execute_action(slot: int, action: StringName, params: Dictionary) -> bool:
	return SkirmishCommandExecutor.execute(_world, slot, action, params)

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

func _bound_human_slots() -> Array[int]:
	var slots: Array[int] = []
	if _roster == null:
		return slots
	for raw_slot: Variant in _peer_for_slot.keys():
		var slot: int = int(raw_slot)
		if slot < 1 or slot > MatchRoster.MAX_SLOTS or _takeover_slots.has(slot):
			continue
		if not _roster.is_active(slot) or _roster.get_slot_kind(slot) != MatchRoster.KIND_HUMAN:
			continue
		slots.append(slot)
	slots.sort()
	return slots

func _winner_fields() -> Dictionary:
	var match_over: bool = _finished or (_world != null and _world.is_match_over())
	if not match_over:
		return {"has_winner": false, "player": 0, "team": 0}
	var winner_player: int = 0
	var winner_team: int = 0
	if _world != null and _world.is_match_over():
		winner_player = int(_world.get_winner_player_id())
		if _finished and _winner_slot >= 0:
			winner_player = _winner_slot
		winner_player = maxi(winner_player, 0)
		if winner_player > 0 and _roster != null:
			winner_team = _roster.get_team_id(winner_player)
		else:
			winner_team = maxi(int(_world.get_winner_team_id()), 0)
	elif _finished:
		winner_player = maxi(_winner_slot, 0)
		if winner_player > 0 and _roster != null:
			winner_team = _roster.get_team_id(winner_player)
	return {"has_winner": true, "player": winner_player, "team": winner_team}

## Streams fog-filtered compact frames at 20 Hz: one envelope list per bound
## human slot (chunked when a frame exceeds the MTU budget).
func _emit_stream_frames(seq: int) -> void:
	if _world == null or _roster == null:
		return
	if _on_snapshot.is_null():
		_refresh_entity_info()
		return
	var viewer_slots: Array[int] = _bound_human_slots()
	if viewer_slots.is_empty():
		_refresh_entity_info()
		return
	# One per-frame extraction is shared by frame encoding and removal-event
	# metadata; no second all-entity scan per snapshot.
	var shared: Dictionary = SkirmishInterest.build_shared_context(_world, _roster)
	if shared.is_empty():
		_refresh_entity_info()
	else:
		SkirmishInterest.apply_shared_entity_info(shared, _entity_info)
	var winner: Dictionary = _winner_fields()
	var frames: Dictionary = _sync.build_frames(
		seq, _tick, _elapsed_seconds, _world, _roster, viewer_slots,
		int(winner["player"]), int(winner["team"]), bool(winner["has_winner"]), shared
	)
	if not frames.is_empty():
		_on_snapshot.call(_room_id, frames)

func _refresh_entity_info() -> void:
	if _world == null or _roster == null:
		return
	var active_ids: Array[int] = _roster.get_active_player_ids()
	var active_lookup: Dictionary = {}
	for player_id: int in active_ids:
		active_lookup[player_id] = true
	var owner_snapshot: Dictionary = _world.get_alive_entities_by_owner()
	var units_by_owner: Dictionary = owner_snapshot.get("units", {}) as Dictionary
	for raw_owner: Variant in units_by_owner.keys():
		var player_id: int = int(raw_owner)
		if not active_lookup.has(player_id):
			continue
		for raw_unit: Variant in units_by_owner[raw_owner] as Array:
			var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
			if unit != null and is_instance_valid(unit) and unit.is_alive():
				_store_entity_info(unit.entity_id, player_id, unit.global_position)
	var buildings_by_owner: Dictionary = owner_snapshot.get("buildings", {}) as Dictionary
	for raw_owner: Variant in buildings_by_owner.keys():
		var building_owner: int = int(raw_owner)
		if building_owner != 0 and not active_lookup.has(building_owner):
			continue
		for raw_building: Variant in buildings_by_owner[raw_owner] as Array:
			var building: BuildingEntity = raw_building as BuildingEntity
			if building == null or not is_instance_valid(building) or not building.is_alive():
				continue
			if building_owner == 0 and not building.is_natural_feature():
				continue
			_store_entity_info(building.entity_id, building_owner, building.global_position)

func _store_entity_info(entity_id: int, owner_id: int, position: Vector3) -> void:
	var info: Dictionary = _entity_info.get(entity_id, {}) as Dictionary
	if info.is_empty():
		_entity_info[entity_id] = {"owner": owner_id, "position": position}
		return
	info["owner"] = owner_id
	info["position"] = position

## Legacy full snapshot for one viewer (filtered by fog/interest). Used for
## resume_session_result and final match results.
func _build_legacy_snapshot_for(seq: int, viewer_slot: int) -> Dictionary:
	if _world == null or _roster == null:
		return {}
	var state: Dictionary = SkirmishInterest.build_state(_world, _roster, viewer_slot)
	var winner: Dictionary = _winner_fields()
	return SkirmishInterest.state_to_legacy(
		seq, _tick, _elapsed_seconds, state, int(winner["player"]), int(winner["team"])
	)

func _build_snapshot(seq: int) -> Dictionary:
	var slots: Array[int] = _bound_human_slots()
	var viewer_slot: int = slots[0] if not slots.is_empty() else 1
	return _build_legacy_snapshot_for(seq, viewer_slot)

## Queues one reliable event. [param audience]: EVENT_AUDIENCE_OWNER (owner +
## allies always; enemies only when [param position] is visible), GLOBAL
## (everyone; objectives/results/eliminations) or POSITION (any viewer that can
## see [param position]). [param owner] must be the acting player id (never 0)
## for OWNER events.
func _queue_event(
	event_type: StringName, fields: Dictionary, audience: int = EVENT_AUDIENCE_GLOBAL,
	owner: int = 0, position: Variant = null
) -> void:
	_event_seq += 1
	var event: Dictionary = {"seq": _event_seq, "tick": _tick, "type": event_type}
	for key: Variant in fields.keys():
		event[key] = fields[key]
	var safe: Dictionary = SkirmishSnapshot.sanitize_event(event)
	if safe.is_empty():
		return
	_pending_events.append({
		"event": safe, "audience": audience, "owner": owner, "position": position,
	})

func _flush_events() -> void:
	if _pending_events.is_empty():
		return
	var pending: Array[Dictionary] = _pending_events.duplicate()
	_pending_events.clear()
	if _on_event.is_null() or _roster == null:
		return
	var slots: Array[int] = _bound_human_slots()
	if slots.is_empty():
		return
	var batches_by_slot: Dictionary = {}
	for slot: int in slots:
		var visible: Array[Dictionary] = []
		for wrapper: Dictionary in pending:
			if _event_visible_to(wrapper, slot):
				visible.append(wrapper["event"] as Dictionary)
		if visible.is_empty():
			continue
		var batches: Array = []
		var index: int = 0
		while index < visible.size():
			var batch: Array = []
			while index < visible.size() and batch.size() < SkirmishSnapshot.MAX_EVENTS_PER_PACKET:
				batch.append(visible[index])
				index += 1
			batches.append(batch)
		batches_by_slot[slot] = batches
	if not batches_by_slot.is_empty():
		_on_event.call(_room_id, batches_by_slot)

## Per-viewer event audience filter: no enemy-private outcomes leak; enemy
## actions are sent only when their position is visible/within interest.
func _event_visible_to(wrapper: Dictionary, viewer_slot: int) -> bool:
	var audience: int = int(wrapper.get("audience", EVENT_AUDIENCE_GLOBAL))
	if audience == EVENT_AUDIENCE_GLOBAL:
		return true
	var position: Variant = wrapper.get("position", null)
	if audience == EVENT_AUDIENCE_POSITION:
		return _position_visible_to(viewer_slot, position)
	if audience == EVENT_AUDIENCE_SELF:
		return int(wrapper.get("owner", 0)) == viewer_slot
	# EVENT_AUDIENCE_OWNER
	var owner_id: int = int(wrapper.get("owner", 0))
	if owner_id <= 0:
		return false
	if owner_id == viewer_slot:
		return true
	if _roster != null and _roster.get_team_id(owner_id) == _roster.get_team_id(viewer_slot):
		return true
	return _position_visible_to(viewer_slot, position)

func _position_visible_to(viewer_slot: int, position: Variant) -> bool:
	if _world == null or not (position is Vector3):
		return false
	var pos: Vector3 = position as Vector3
	if _world.is_fog_enabled():
		return _world.is_position_visible_to(viewer_slot, pos)
	if _roster == null:
		return true
	var viewer_team: int = _roster.get_team_id(viewer_slot)
	var anchors: Array[Vector3] = []
	for player_id: int in _roster.get_active_player_ids():
		var allied: bool = player_id == viewer_slot or (
			viewer_team > 0 and _roster.get_team_id(player_id) == viewer_team
		)
		if not allied:
			continue
		for unit: SkirmishUnitEntity in _world.get_units(player_id):
			if unit != null and is_instance_valid(unit) and unit.is_alive():
				anchors.append(unit.global_position)
		for building: BuildingEntity in _world.get_buildings(player_id):
			if building != null and is_instance_valid(building) and building.is_alive():
				anchors.append(building.global_position)
	if anchors.is_empty():
		return true
	for anchor: Vector3 in anchors:
		var dx: float = pos.x - anchor.x
		var dz: float = pos.z - anchor.z
		if dx * dx + dz * dz <= SkirmishInterest.INTEREST_RADIUS_SQ:
			return true
	return false

func _on_world_entity_spawned(entity: Node3D) -> void:
	if _finished or not (entity is BuildingEntity):
		return
	var building: BuildingEntity = entity as BuildingEntity
	if building.definition == null:
		return
	_store_entity_info(building.entity_id, building.owner_player_id, building.global_position)
	_queue_event(&"building_placed", {
		"entity_id": building.entity_id, "owner": building.owner_player_id,
		"def_id": building.definition.building_id,
		"x": building.global_position.x, "y": building.global_position.y, "z": building.global_position.z,
	}, EVENT_AUDIENCE_OWNER, building.owner_player_id, building.global_position)

func _on_world_building_completed(building: BuildingEntity) -> void:
	if _finished or building == null or building.definition == null:
		return
	_queue_event(&"building_completed", {
		"entity_id": building.entity_id, "owner": building.owner_player_id,
		"def_id": building.definition.building_id,
	}, EVENT_AUDIENCE_OWNER, building.owner_player_id, building.global_position)

func _on_world_unit_trained(unit: SkirmishUnitEntity) -> void:
	if _finished or unit == null or unit.definition == null:
		return
	_store_entity_info(unit.entity_id, unit.owner_player_id, unit.global_position)
	_queue_event(&"unit_trained", {
		"entity_id": unit.entity_id, "owner": unit.owner_player_id,
		"def_id": unit.definition.unit_id,
	}, EVENT_AUDIENCE_OWNER, unit.owner_player_id, unit.global_position)

func _on_world_entity_removed(entity_id: int) -> void:
	if _finished or entity_id <= 0:
		return
	var info: Dictionary = _entity_info.get(entity_id, {}) as Dictionary
	_entity_info.erase(entity_id)
	var owner_id: int = int(info.get("owner", 0))
	var position: Variant = info.get("position", null)
	if owner_id <= 0:
		if position is Vector3:
			_queue_event(&"entity_removed", {"entity_id": entity_id}, EVENT_AUDIENCE_POSITION, 0, position)
		else:
			_queue_event(&"entity_removed", {"entity_id": entity_id}, EVENT_AUDIENCE_GLOBAL, 0)
		return
	_queue_event(&"entity_removed", {"entity_id": entity_id}, EVENT_AUDIENCE_OWNER, owner_id, position)

func _on_world_research_started(player_id: int, tech_id: StringName) -> void:
	if _finished:
		return
	_queue_event(&"research_started", {"owner": player_id, "tech_id": tech_id}, EVENT_AUDIENCE_OWNER, player_id)

func _on_world_research_completed(player_id: int, tech_id: StringName) -> void:
	if _finished:
		return
	_queue_event(&"research_completed", {"owner": player_id, "tech_id": tech_id}, EVENT_AUDIENCE_OWNER, player_id)

func _on_world_age_advance_started(player_id: int, target_age_id: StringName) -> void:
	if _finished:
		return
	_queue_event(&"age_advance_started", {"owner": player_id, "target_age_id": target_age_id}, EVENT_AUDIENCE_OWNER, player_id)

func _on_world_age_advanced(player_id: int, previous_age_id: StringName, new_age_id: StringName) -> void:
	if _finished:
		return
	_queue_event(&"age_advanced", {
		"owner": player_id, "previous_age_id": previous_age_id, "new_age_id": new_age_id,
	}, EVENT_AUDIENCE_OWNER, player_id)

func _on_world_building_upgraded(building: BuildingEntity, previous_id: StringName, new_id: StringName) -> void:
	if _finished or building == null:
		return
	_queue_event(&"building_upgraded", {
		"entity_id": building.entity_id, "owner": building.owner_player_id,
		"previous_id": previous_id, "new_id": new_id,
	}, EVENT_AUDIENCE_OWNER, building.owner_player_id, building.global_position)

func _on_world_worker_specialized(worker: SkirmishUnitEntity, specialization_id: StringName) -> void:
	if _finished or worker == null:
		return
	_queue_event(&"worker_specialized", {
		"entity_id": worker.entity_id, "owner": worker.owner_player_id,
		"specialization_id": specialization_id,
	}, EVENT_AUDIENCE_OWNER, worker.owner_player_id, worker.global_position)

func _on_world_hero_spawned(player_id: int, hero: SkirmishUnitEntity) -> void:
	if _finished or hero == null or hero.definition == null:
		return
	_queue_event(&"hero_spawned", {
		"entity_id": hero.entity_id, "owner": player_id, "hero_id": hero.definition.unit_id,
	}, EVENT_AUDIENCE_OWNER, player_id, hero.global_position)

func _on_world_hero_died(player_id: int, hero_id: StringName) -> void:
	if _finished:
		return
	_queue_event(&"hero_died", {"owner": player_id, "hero_id": hero_id}, EVENT_AUDIENCE_OWNER, player_id)

func _on_world_hero_skill_used(payload: Dictionary) -> void:
	if _finished or payload.is_empty():
		return
	var player_id: int = int(payload.get("player_id", 0))
	var ability_id: Variant = payload.get("ability_id", &"")
	if player_id <= 0:
		return
	var origin: Variant = payload.get("origin", null)
	_queue_event(&"hero_skill_used", {
		"owner": player_id, "ability_id": ability_id,
	}, EVENT_AUDIENCE_OWNER, player_id, origin)

func _on_world_hero_mount_changed(player_id: int, mounted: bool) -> void:
	if _finished:
		return
	var hero: SkirmishUnitEntity = _world.get_hero_unit(player_id) if _world != null else null
	var position: Variant = hero.global_position if hero != null and is_instance_valid(hero) else null
	_queue_event(&"hero_mount_changed", {"owner": player_id, "mounted": mounted}, EVENT_AUDIENCE_OWNER, player_id, position)

func _on_world_hero_leveled_up(player_id: int, level: int, _unlocked_abilities: Array[StringName]) -> void:
	if _finished or player_id <= 0 or level <= 0: return
	var hero: SkirmishUnitEntity = _world.get_hero_unit(player_id) if _world != null else null
	_queue_event(&"hero_leveled_up", {"owner": player_id, "level": level}, EVENT_AUDIENCE_OWNER, player_id, hero.global_position if hero != null and is_instance_valid(hero) else null)

func _on_world_hero_relic_picked_up(player_id: int, relic_id: StringName, position: Vector3) -> void:
	if _finished or player_id <= 0 or relic_id == &"": return
	_queue_event(&"relic_picked_up", {"owner": player_id, "relic_id": relic_id}, EVENT_AUDIENCE_OWNER, player_id, position)

func _on_world_hero_relic_dropped(player_id: int, relic_id: StringName, position: Vector3) -> void:
	if _finished or player_id <= 0 or relic_id == &"": return
	_queue_event(&"relic_dropped", {"owner": player_id, "relic_id": relic_id}, EVENT_AUDIENCE_POSITION, 0, position)

func _on_world_relic_drop_ping(player_id: int, relic_id: StringName, position: Vector3) -> void:
	if _finished or player_id <= 0 or relic_id == &"" or not position.is_finite(): return
	_queue_event(&"relic_drop_ping", {
		"owner": player_id, "relic_id": relic_id,
		"x": position.x, "y": position.y, "z": position.z,
	}, EVENT_AUDIENCE_GLOBAL, 0, position)

func _on_world_wall_breached(payload: Dictionary) -> void:
	if _finished or payload.is_empty():
		return
	var entity_id: int = int(payload.get("entity_id", 0))
	var owner_id: int = int(payload.get("owner_player_id", 0))
	if entity_id <= 0:
		return
	_queue_event(&"wall_breached", {
		"entity_id": entity_id, "owner": owner_id,
	}, EVENT_AUDIENCE_OWNER, owner_id, payload.get("position", null))

func _on_world_tree_felled(node_id: int, world_position: Vector3, _variant: StringName) -> void:
	if _finished:
		return
	_queue_event(&"tree_felled", {
		"node_id": node_id, "x": world_position.x, "y": world_position.y, "z": world_position.z,
	}, EVENT_AUDIENCE_POSITION, 0, world_position)

func _on_world_animal_killed(node_id: int, kind: StringName, world_position: Vector3, _by_combat: bool) -> void:
	if _finished:
		return
	_queue_event(&"animal_killed", {
		"node_id": node_id, "kind": kind,
		"x": world_position.x, "y": world_position.y, "z": world_position.z,
	}, EVENT_AUDIENCE_POSITION, 0, world_position)

func _on_world_livestock_owner_changed(sheep_id: int, previous_owner: int, new_owner: int) -> void:
	if _finished:
		return
	_queue_event(&"livestock_owner_changed", {
		"sheep_id": sheep_id, "previous_owner": previous_owner, "new_owner": new_owner,
	}, EVENT_AUDIENCE_GLOBAL, 0)

func _on_world_capture_site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int) -> void:
	if _finished:
		return
	_queue_event(&"site_captured", {
		"site_id": site_id, "owner_team": owner_team, "capturing_team": capturing_team,
	}, EVENT_AUDIENCE_GLOBAL, 0)

func _on_world_unit_converted(unit: SkirmishUnitEntity, from_player_id: int, to_player_id: int, _duration: float) -> void:
	if _finished or unit == null:
		return
	_queue_event(&"unit_converted", {
		"entity_id": unit.entity_id, "from_owner": from_player_id, "to_owner": to_player_id,
	}, EVENT_AUDIENCE_OWNER, to_player_id, unit.global_position)

func _on_world_under_attack_alert(
	player_id: int, entity_id: int, position: Vector3, severity: StringName
) -> void:
	if _finished or _world == null or player_id <= 0 or entity_id <= 0:
		return
	var entity: Node3D = _world.get_entity_by_id(entity_id) as Node3D
	var def_id: StringName = &""
	if entity is BuildingEntity and (entity as BuildingEntity).definition != null:
		def_id = (entity as BuildingEntity).definition.building_id
	elif entity is SkirmishUnitEntity and (entity as SkirmishUnitEntity).definition != null:
		def_id = (entity as SkirmishUnitEntity).definition.unit_id
	if def_id == &"":
		return
	_queue_event(&"under_attack_alert", {
		"owner": player_id, "entity_id": entity_id, "def_id": def_id,
		"severity": severity, "x": position.x, "y": position.y, "z": position.z,
	}, EVENT_AUDIENCE_SELF, player_id, position)


func _on_world_player_eliminated(player_id: int) -> void:
	if _finished:
		return
	_queue_event(&"player_eliminated", {"player_id": player_id}, EVENT_AUDIENCE_GLOBAL)

func _on_world_match_ended(winner_player_id: int) -> void:
	if _finished or _shutdown:
		return
	var winner: int = winner_player_id
	if winner < 0 or (_roster != null and not _roster.is_active(winner)):
		winner = 0
	var winner_team: int = _roster.get_team_id(winner) if (winner > 0 and _roster != null) else 0
	_finished = true
	_winner_slot = winner
	_queue_event(&"match_ended", {"winner_player_id": winner, "winner_team_id": winner_team}, EVENT_AUDIENCE_GLOBAL)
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

## Viewer-filtered legacy full snapshot for [param slot] (resume/reconnect).
## Resets that viewer's sync so the next streamed frame is a keyframe and
## resource nodes are streamed again; other viewers are unaffected.
func capture_snapshot_for_slot(slot: int) -> Dictionary:
	if not _configured or _world == null:
		return {}
	_snapshot_seq += 1
	var viewer_slot: int = clampi(slot, 1, MatchRoster.MAX_SLOTS)
	var state: Dictionary = SkirmishInterest.build_state(_world, _roster, viewer_slot)
	var winner: Dictionary = _winner_fields()
	var legacy: Dictionary = SkirmishInterest.state_to_legacy(
		_snapshot_seq, _tick, _elapsed_seconds, state,
		int(winner["player"]), int(winner["team"])
	)
	_sync.seed_legacy_state(viewer_slot, _snapshot_seq, state)
	return legacy

## Records a viewer acknowledgement for compact delta baselines.
func handle_ack(slot: int, seq: int) -> bool:
	if _shutdown or not _configured:
		return false
	return _sync.handle_ack(slot, seq)

## Client reported a missing delta baseline; throttled keyframe request.
func handle_resync(slot: int) -> bool:
	if _shutdown or not _configured or slot < 1 or slot > MatchRoster.MAX_SLOTS:
		return false
	var now: float = _elapsed_seconds
	var last: float = float(_last_resync_time.get(slot, -RESYNC_COOLDOWN_SECONDS - 1.0))
	if now - last < RESYNC_COOLDOWN_SECONDS:
		return false
	_last_resync_time[slot] = now
	_sync.handle_resync(slot)
	return true

## Forces the next streamed frame for every viewer to be a keyframe.
func request_keyframe_all() -> void:
	_sync.request_keyframe_all()

## Per-viewer sync diagnostics (acked/sent seq, keyframes, deltas, resources).
func get_sync_stats(slot: int) -> Dictionary:
	return _sync.get_stats(slot)

func get_match_options() -> Dictionary:
	return _match_options.duplicate(true)

## Map archetype used to generate this room's world map (default "mainland").
func get_map_type_id() -> StringName:
	return StringName(String(_match_options.get("map_type_id", "mainland")))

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
		_disconnect_world(&"building_upgraded", _on_world_building_upgraded)
		_disconnect_world(&"worker_specialized", _on_world_worker_specialized)
		_disconnect_world(&"hero_spawned", _on_world_hero_spawned)
		_disconnect_world(&"hero_died", _on_world_hero_died)
		_disconnect_world(&"hero_skill_used", _on_world_hero_skill_used)
		_disconnect_world(&"hero_mount_changed", _on_world_hero_mount_changed)
		_disconnect_world(&"hero_leveled_up", _on_world_hero_leveled_up)
		_disconnect_world(&"hero_relic_picked_up", _on_world_hero_relic_picked_up)
		_disconnect_world(&"hero_relic_dropped", _on_world_hero_relic_dropped)
		_disconnect_world(&"relic_drop_ping", _on_world_relic_drop_ping)
		_disconnect_world(&"wall_breached", _on_world_wall_breached)
		_disconnect_world(&"tree_felled", _on_world_tree_felled)
		_disconnect_world(&"animal_killed", _on_world_animal_killed)
		_disconnect_world(&"livestock_owner_changed", _on_world_livestock_owner_changed)
		_disconnect_world(&"capture_site_owner_changed", _on_world_capture_site_owner_changed)
		_disconnect_world(&"unit_converted", _on_world_unit_converted)
		_disconnect_world(&"under_attack_alert", _on_world_under_attack_alert)
	_sync.reset()
	_entity_info.clear()
	_pending_events.clear()
	# queue_free() is safe for detached nodes too (and resolves in exported builds).
	queue_free()

func _disconnect_world(signal_name: StringName, callable: Callable) -> void:
	if _world != null and is_instance_valid(_world) and _world.is_connected(signal_name, callable):
		_world.disconnect(signal_name, callable)
