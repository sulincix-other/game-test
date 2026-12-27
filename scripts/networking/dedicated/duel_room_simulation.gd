class_name DuelRoomSimulation
extends Node3D
## Server-only authoritative duel simulation for ONE dedicated-server room.
##
## Owned and created by the dedicated server when a room starts; never
## instantiated on clients. It composes the same authoritative services as the
## listen-server host ([HeroCommandService], [CombatService], [DuelMatchService],
## [LocalDuelCommandEndpoint]) around a minimal hidden world (TestValley map +
## Knight slot 1 + Crimson Knight slot 2). There is no camera, HUD, input or AI.
## Every room owns independent nodes and services, so concurrent rooms cannot
## interfere with each other.

const SNAPSHOT_INTERVAL_SECONDS: float = 0.05
const MAX_SNAPSHOTS_PER_STEP: int = 4
const SLOT_ONE: int = 1
const SLOT_TWO: int = 2
const DRAW_SLOT: int = 0
const NO_WINNER_SLOT: int = -1
const HERO_SPAWN_Y_OFFSET: float = 0.05
const KNIGHT_SCENE: PackedScene = preload("res://scenes/entities/heroes/knight.tscn")
const CRIMSON_KNIGHT_SCENE: PackedScene = preload("res://scenes/entities/heroes/crimson_knight.tscn")
const MAP_SCENE: PackedScene = preload("res://scenes/maps/test_valley.tscn")
const TOO_MANY_COMMANDS_FEEDBACK: String = "Too many commands - slow down."
const INVALID_COMMAND_FEEDBACK: String = "Invalid command."
const INVALID_TARGET_FEEDBACK: String = "Invalid target."
const MATCH_OVER_FEEDBACK: String = "Match has ended."
const MATCH_PAUSED_FEEDBACK: String = "Match is paused."
const AI_CONTROLLED_FEEDBACK: String = "AI controls this hero."

## When true the simulation steps itself in [_physics_process] (tests). The
## dedicated server leaves this off and calls [method advance] from its own
## fixed tick.
var auto_tick: bool = false

var _configured: bool = false
var _shutdown: bool = false
var _room_id: String = ""
var _peer_for_slot: Dictionary = {}   # slot (int) -> peer_id (int)
var _slot_for_peer: Dictionary = {}   # peer_id (int) -> slot (int)
var _on_snapshot: Callable = Callable()
var _on_finished: Callable = Callable()
var _on_feedback: Callable = Callable()
var _map: TestValleyMap = null
var _knight: HeroEntity = null
var _crimson: HeroEntity = null
var _command_service: HeroCommandService = null
var _combat_service: CombatService = null
var _endpoint: LocalDuelCommandEndpoint = null
var _match_service: DuelMatchService = null
var _finished: bool = false
var _winner_slot: int = NO_WINNER_SLOT
var _paused: bool = false
var _ai_controllers: Dictionary = {}   # slot (int) -> DuelAiController
var _snapshot_seq: int = 0
var _snapshot_accumulator: float = 0.0
var _last_rate_limit_feedback_ms: int = -1000
const RATE_LIMIT_FEEDBACK_INTERVAL_MS: int = 1000


func _ready() -> void:
	if _configured:
		_refresh_navigation()


func _physics_process(delta: float) -> void:
	if auto_tick:
		advance(delta)


## Builds the hidden authoritative world for [param room_id].
## [param slot_peers] maps slot (1/2) -> peer_id. Callbacks:
##   on_snapshot(room_id: String, snapshot: Dictionary)
##   on_finished(room_id: String, winner_slot: int, final_snapshot: Dictionary)
##   on_feedback(peer_id: int, message: String, is_error: bool)
func configure(
	room_id: String,
	slot_peers: Dictionary,
	on_snapshot: Callable,
	on_finished: Callable,
	on_feedback: Callable
) -> void:
	if _configured or _shutdown:
		return
	_room_id = room_id.strip_edges()
	_peer_for_slot.clear()
	_slot_for_peer.clear()
	for slot: int in [SLOT_ONE, SLOT_TWO]:
		var peer_id: int = int(slot_peers.get(slot, 0))
		if peer_id > 0:
			_peer_for_slot[slot] = peer_id
			_slot_for_peer[peer_id] = slot
	_on_snapshot = on_snapshot
	_on_finished = on_finished
	_on_feedback = on_feedback
	_configured = true
	_build_world()
	_refresh_navigation()


func _build_world() -> void:
	_map = MAP_SCENE.instantiate() as TestValleyMap
	if _map == null:
		_feedback_raw(INVALID_COMMAND_FEEDBACK, true)
		return
	_map.name = "TestValley"
	add_child(_map)
	_map.visible = false
	_knight = KNIGHT_SCENE.instantiate() as HeroEntity
	_crimson = CRIMSON_KNIGHT_SCENE.instantiate() as HeroEntity
	if _knight == null or _crimson == null:
		_feedback_raw(INVALID_COMMAND_FEEDBACK, true)
		return
	_knight.name = "Knight"
	_crimson.name = "CrimsonKnight"
	_knight.owner_peer_id = SLOT_ONE
	_crimson.owner_peer_id = SLOT_TWO
	add_child(_knight)
	add_child(_crimson)
	var offset := Vector3(0.0, HERO_SPAWN_Y_OFFSET, 0.0)
	_knight.global_position = _map.get_spawn_position() + offset
	_crimson.global_position = _map.get_opposing_spawn_position() + offset
	for hero: HeroEntity in [_knight, _crimson]:
		hero.visible = false
		# Stepped deterministically from [method advance] only.
		hero.set_physics_process(false)
		hero.set_process(false)
	_command_service = HeroCommandService.new()
	_command_service.configure(_map.get_playable_bounds())
	_command_service.move_order_accepted.connect(_on_move_order_accepted)
	_command_service.move_order_rejected.connect(_on_move_order_rejected)
	_combat_service = CombatService.new()
	_combat_service.name = "CombatService"
	add_child(_combat_service)
	_combat_service.set_physics_process(false)
	_combat_service.register_hero(_knight)
	_combat_service.register_hero(_crimson)
	_combat_service.attack_order_accepted.connect(_on_attack_order_accepted)
	_combat_service.attack_order_rejected.connect(_on_attack_order_rejected)
	_combat_service.attack_resolved.connect(_on_attack_resolved)
	_endpoint = LocalDuelCommandEndpoint.new()
	_endpoint.configure(_command_service, _combat_service)
	_match_service = DuelMatchService.new()
	_match_service.name = "DuelMatchFlow"
	add_child(_match_service)
	_match_service.configure(_knight, _crimson)
	_match_service.match_ended.connect(_on_match_ended)


func _refresh_navigation() -> void:
	if not is_inside_tree() or _map == null:
		return
	var world: World3D = get_world_3d()
	if world != null:
		NavigationServer3D.map_force_update(world.navigation_map)


# --- Authoritative intents -----------------------------------------------------

## Applies a validated move intent for [param slot]. Returns true when accepted.
func apply_move(slot: int, destination: Vector3) -> bool:
	var hero: HeroEntity = _gate_intent(slot)
	if hero == null:
		return false
	return _endpoint.request_move(hero, destination)


## Stops the hero in [param slot]. Returns true when accepted.
func apply_stop(slot: int) -> bool:
	var hero: HeroEntity = _gate_intent(slot)
	if hero == null:
		return false
	return _endpoint.request_stop(hero)


## Orders [param slot] to attack [param target_slot] (must be the opponent).
func apply_attack(slot: int, target_slot: int) -> bool:
	var hero: HeroEntity = _gate_intent(slot)
	if hero == null:
		return false
	if target_slot < SLOT_ONE or target_slot > SLOT_TWO or target_slot == slot:
		_send_feedback(slot, INVALID_TARGET_FEEDBACK, true)
		return false
	var target: HeroEntity = _hero_for_slot(target_slot)
	if target == null or not target.is_selectable():
		_send_feedback(slot, "Target has already fallen.", true)
		return false
	return _endpoint.request_attack(hero, target)


## Advances the room by [param delta] seconds: AI decisions, hero movement,
## combat, then snapshots at 20 Hz. Called by the dedicated server's fixed
## physics tick. While [method set_paused] is active nothing advances: no AI,
## hero physics, combat or snapshot timers run, so the match resumes from the
## exact same state. [method capture_snapshot] still works while paused.
func advance(delta: float) -> void:
	if _shutdown or not _configured or not is_finite(delta) or delta <= 0.0:
		return
	if _paused:
		return
	if not _finished and _endpoint != null:
		for entry: Variant in _ai_controllers.values():
			var controller: DuelAiController = entry as DuelAiController
			if controller != null and is_instance_valid(controller):
				controller.advance(delta)
		for hero: HeroEntity in [_knight, _crimson]:
			if hero != null and is_instance_valid(hero):
				hero._physics_process(delta)
		if _combat_service != null:
			_combat_service.advance(delta)
	if _finished or _on_snapshot.is_null():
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


## Sends a pre-formatted feedback line to the owner of [param slot].
func report_feedback(slot: int, message: String, is_error: bool) -> void:
	_send_feedback(slot, message, is_error)


## Pauses or resumes simulation advancement (disconnect grace window).
func set_paused(paused: bool) -> void:
	if _shutdown:
		return
	_paused = paused


## True while the simulation is frozen for a reconnect grace window.
func is_paused() -> bool:
	return _paused


## Re-binds [param slot]'s peer mapping to a reconnected peer so snapshots and
## feedback route to the new peer id. Fails for AI-controlled slots.
func rebind_slot_peer(slot: int, new_peer_id: int) -> bool:
	if _shutdown or not _configured or _finished:
		return false
	if slot != SLOT_ONE and slot != SLOT_TWO:
		return false
	if new_peer_id <= 0 or _ai_controllers.has(slot):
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


## Hands [param slot]'s hero to the server-authoritative [DuelAiController]
## (grace window expired). AI orders still go through the same CombatService
## as human intents. Returns true when the slot is AI-controlled afterwards.
func enable_ai_for_slot(slot: int) -> bool:
	if _shutdown or not _configured or _finished:
		return false
	if slot != SLOT_ONE and slot != SLOT_TWO:
		return false
	if _ai_controllers.has(slot):
		return true
	var hero: HeroEntity = _hero_for_slot(slot)
	var opponent: HeroEntity = _hero_for_slot(SLOT_TWO if slot == SLOT_ONE else SLOT_ONE)
	if hero == null or opponent == null or _combat_service == null:
		return false
	var controller := DuelAiController.new()
	controller.name = "AiControllerSlot%d" % slot
	add_child(controller)
	# Stepped deterministically from [method advance] only (never frame-driven).
	controller.set_physics_process(false)
	controller.set_process(false)
	controller.configure(hero, opponent, _combat_service)
	controller.set_enabled(true)
	controller.reset_timers()
	_ai_controllers[slot] = controller
	return true


## True when [param slot] is currently controlled by the takeover AI.
func is_ai_slot(slot: int) -> bool:
	return _ai_controllers.has(slot)


## Builds a fresh snapshot of the current authoritative state (used for
## forfeit results when a player leaves or disconnects mid-match).
func capture_snapshot() -> Dictionary:
	if not _configured:
		return {}
	_snapshot_seq += 1
	return _build_snapshot(_snapshot_seq)


# --- Queries -------------------------------------------------------------------

func get_room_id() -> String:
	return _room_id


func get_slot_for_peer(peer_id: int) -> int:
	return int(_slot_for_peer.get(peer_id, 0))


func get_peer_for_slot(slot: int) -> int:
	return int(_peer_for_slot.get(slot, 0))


## Winner slot (0 draw, 1 or 2), or -1 while the match is still running.
func get_winner_slot() -> int:
	return _winner_slot


func is_finished() -> bool:
	return _finished


func is_configured() -> bool:
	return _configured


func get_hero(slot: int) -> HeroEntity:
	return _hero_for_slot(slot)


func get_map() -> TestValleyMap:
	return _map


func get_combat_service() -> CombatService:
	return _combat_service


func get_command_service() -> HeroCommandService:
	return _command_service


func get_match_service() -> DuelMatchService:
	return _match_service


## Cancels combat and frees the simulation (and all child nodes) cleanly.
func shutdown() -> void:
	if _shutdown:
		return
	_shutdown = true
	_finished = true
	_paused = false
	_on_snapshot = Callable()
	_on_finished = Callable()
	_on_feedback = Callable()
	for entry: Variant in _ai_controllers.values():
		var controller: DuelAiController = entry as DuelAiController
		if controller != null and is_instance_valid(controller):
			controller.set_enabled(false)
	_ai_controllers.clear()
	if _combat_service != null and is_instance_valid(_combat_service):
		_combat_service.cancel_attack(_knight)
		_combat_service.cancel_attack(_crimson)
	if _match_service != null and is_instance_valid(_match_service):
		if _match_service.match_ended.is_connected(_on_match_ended):
			_match_service.match_ended.disconnect(_on_match_ended)
	# When the server is being torn down its children are already out of the
	# tree but still owned by the locked parent; defer instead of freeing now.
	# queue_free() is safe for detached nodes too (and resolves in exported builds).
	queue_free()


# --- Internals -----------------------------------------------------------------

func _gate_intent(slot: int) -> HeroEntity:
	if _shutdown or not _configured:
		return null
	if _finished:
		_send_feedback(slot, MATCH_OVER_FEEDBACK, true)
		return null
	if _ai_controllers.has(slot):
		_send_feedback(slot, AI_CONTROLLED_FEEDBACK, true)
		return null
	if _paused:
		_send_feedback(slot, MATCH_PAUSED_FEEDBACK, true)
		return null
	var hero: HeroEntity = _hero_for_slot(slot)
	if hero == null or _endpoint == null:
		_send_feedback(slot, INVALID_COMMAND_FEEDBACK, true)
		return null
	return hero


func _hero_for_slot(slot: int) -> HeroEntity:
	if slot == SLOT_ONE:
		return _knight
	if slot == SLOT_TWO:
		return _crimson
	return null


func _slot_for_hero(hero: HeroEntity) -> int:
	if hero == null:
		return 0
	if hero == _knight:
		return SLOT_ONE
	if hero == _crimson:
		return SLOT_TWO
	return 0


func _build_snapshot(seq: int) -> Dictionary:
	return DuelSnapshot.build(seq, [
		DuelSnapshot.make_hero_entry(SLOT_ONE, _hero_position(_knight), _hero_yaw(_knight), _hero_health(_knight)),
		DuelSnapshot.make_hero_entry(SLOT_TWO, _hero_position(_crimson), _hero_yaw(_crimson), _hero_health(_crimson)),
	])


func _hero_position(hero: HeroEntity) -> Vector3:
	if hero == null or not is_instance_valid(hero):
		return Vector3.ZERO
	return hero.global_position


func _hero_yaw(hero: HeroEntity) -> float:
	if hero == null or not is_instance_valid(hero):
		return 0.0
	var visual_root: Node3D = hero.get_node_or_null(HeroEntity.VISUAL_ROOT_PATH) as Node3D
	return visual_root.rotation.y if visual_root != null else 0.0


func _hero_health(hero: HeroEntity) -> float:
	if hero == null or not is_instance_valid(hero):
		return 0.0
	var state: HeroState = hero.get_hero_state()
	return state.get_current_health() if state != null else 0.0


func _hero_name(hero: HeroEntity) -> String:
	if hero != null and is_instance_valid(hero) and hero.get_hero_state() != null:
		var definition: HeroDefinition = hero.get_hero_state().definition
		if definition != null and not definition.display_name.strip_edges().is_empty():
			return definition.display_name
	return "Hero"


func _on_move_order_accepted(hero: HeroEntity, _destination: Vector3) -> void:
	if _finished or _shutdown:
		return
	_send_feedback(_slot_for_hero(hero), "%s is moving." % _hero_name(hero), false)


func _on_move_order_rejected(hero: HeroEntity, reason: StringName) -> void:
	if _finished or _shutdown:
		return
	_send_feedback(_slot_for_hero(hero), _move_rejection_message(hero, reason), true)


func _on_attack_order_accepted(attacker: HeroEntity, target: HeroEntity) -> void:
	if _finished or _shutdown:
		return
	_broadcast_feedback("%s attacks %s!" % [_hero_name(attacker), _hero_name(target)], false)


func _on_attack_order_rejected(attacker: HeroEntity, reason: StringName) -> void:
	if _finished or _shutdown:
		return
	_send_feedback(_slot_for_hero(attacker), _attack_rejection_message(attacker, reason), true)


func _on_attack_resolved(attacker: HeroEntity, target: HeroEntity, damage: float) -> void:
	if _finished or _shutdown:
		return
	_broadcast_feedback(
		"%s hits %s for %d damage." % [_hero_name(attacker), _hero_name(target), int(round(damage))],
		false
	)


func _on_match_ended(outcome: StringName) -> void:
	if _finished or _shutdown:
		return
	_finished = true
	_winner_slot = _winner_slot_for_outcome(outcome)
	if _combat_service != null and is_instance_valid(_combat_service):
		_combat_service.cancel_attack(_knight)
		_combat_service.cancel_attack(_crimson)
	_snapshot_seq += 1
	var final_snapshot: Dictionary = _build_snapshot(_snapshot_seq)
	var snapshot_callback: Callable = _on_snapshot
	var finished_callback: Callable = _on_finished
	_on_snapshot = Callable()
	_on_finished = Callable()
	if not snapshot_callback.is_null():
		snapshot_callback.call(_room_id, final_snapshot)
	if not finished_callback.is_null():
		finished_callback.call(_room_id, _winner_slot, final_snapshot)


func _winner_slot_for_outcome(outcome: StringName) -> int:
	if outcome == DuelMatchService.OUTCOME_PLAYER_WON:
		return SLOT_ONE
	if outcome == DuelMatchService.OUTCOME_PLAYER_LOST:
		return SLOT_TWO
	return DRAW_SLOT


func _move_rejection_message(hero: HeroEntity, reason: StringName) -> String:
	match reason:
		HeroCommandService.REASON_OUT_OF_BOUNDS:
			return "Cannot move there - outside the valley."
		HeroCommandService.REASON_HERO_DEAD:
			return "%s has fallen." % _hero_name(hero)
		HeroCommandService.REASON_INVALID_DESTINATION:
			return "Invalid destination."
		HeroCommandService.REASON_INVALID_HERO:
			return "No controllable hero."
	return "Order rejected."


func _attack_rejection_message(attacker: HeroEntity, reason: StringName) -> String:
	match reason:
		CombatService.REASON_SAME_TEAM:
			return "Cannot attack an ally."
		CombatService.REASON_TARGET_DEAD:
			return "Target has already fallen."
		CombatService.REASON_ATTACKER_DEAD:
			return "%s has fallen." % _hero_name(attacker)
		CombatService.REASON_SELF_TARGET:
			return "Cannot attack yourself."
		CombatService.REASON_NOT_REGISTERED:
			return "Combat is not ready."
	return "Invalid target."


func _send_feedback(slot: int, message: String, is_error: bool) -> void:
	if _on_feedback.is_null():
		return
	var peer_id: int = int(_peer_for_slot.get(slot, 0))
	if peer_id <= 0:
		return
	_on_feedback.call(peer_id, message, is_error)


func _broadcast_feedback(message: String, is_error: bool) -> void:
	if _on_feedback.is_null():
		return
	for slot: int in [SLOT_ONE, SLOT_TWO]:
		var peer_id: int = int(_peer_for_slot.get(slot, 0))
		if peer_id > 0:
			_on_feedback.call(peer_id, message, is_error)


func _feedback_raw(message: String, is_error: bool) -> void:
	_broadcast_feedback(message, is_error)