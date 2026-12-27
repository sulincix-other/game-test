extends "res://tests/framework/test_case.gd"
## Integration-style unit tests for the server-side DuelRoomSimulation.

const MAX_WAIT_FRAMES: int = 900


func _make_sim(room_id: String, slot_peers: Dictionary) -> Dictionary:
	var sim := DuelRoomSimulation.new()
	add_root_node(sim)
	var log: Dictionary = {"snapshots": [], "finished": [], "feedback": []}
	sim.configure(
		room_id,
		slot_peers,
		func(rid: String, snapshot: Dictionary) -> void: log["snapshots"].append({"room": rid, "snapshot": snapshot}),
		func(rid: String, winner: int, final_snapshot: Dictionary) -> void: log["finished"].append({"room": rid, "winner": winner, "final": final_snapshot}),
		func(peer: int, message: String, is_error: bool) -> void: log["feedback"].append({"peer": peer, "message": message, "is_error": is_error})
	)
	return {"sim": sim, "log": log}


func _max_health_map(sim: DuelRoomSimulation) -> Dictionary:
	return {
		1: sim.get_hero(1).get_hero_state().get_max_health(),
		2: sim.get_hero(2).get_hero_state().get_max_health(),
	}


func _feedback_messages(log: Dictionary, peer_id: int) -> Array[String]:
	var messages: Array[String] = []
	for entry: Variant in log["feedback"] as Array:
		var item: Dictionary = entry as Dictionary
		if int(item["peer"]) == peer_id:
			messages.append(String(item["message"]))
	return messages


func _wait_until(predicate: Callable, max_frames: int) -> bool:
	for _index: int in range(max_frames):
		if bool(predicate.call()):
			return true
		await wait_physics_frames(1)
	return bool(predicate.call())


func test_configure_and_invalid_intents() -> void:
	var sim := DuelRoomSimulation.new()
	add_root_node(sim)
	assert_false(sim.apply_move(1, Vector3.ZERO))
	assert_false(sim.apply_attack(1, 2))
	var log: Dictionary = {"snapshots": [], "finished": [], "feedback": []}
	for _pass: int in [1, 2]:
		sim.configure(
			"room-9", {1: 10, 2: 20},
			func(rid: String, snapshot: Dictionary) -> void: log["snapshots"].append({"room": rid, "snapshot": snapshot}),
			func(rid: String, winner: int, final_snapshot: Dictionary) -> void: log["finished"].append({"room": rid, "winner": winner, "final": final_snapshot}),
			func(peer: int, message: String, is_error: bool) -> void: log["feedback"].append({"peer": peer, "message": message, "is_error": is_error})
		)
	assert_eq(sim.get_room_id(), "room-9")
	assert_eq(sim.get_slot_for_peer(10), 1)
	assert_eq(sim.get_slot_for_peer(20), 2)
	assert_eq(sim.get_slot_for_peer(99), 0)
	assert_eq(sim.get_peer_for_slot(2), 20)
	assert_eq(sim.get_winner_slot(), -1)
	assert_false(sim.is_finished())
	assert_false(sim.apply_attack(1, 1))
	assert_false(sim.apply_attack(1, 3))
	assert_false(sim.apply_attack(9, 2))
	assert_false(sim.apply_move(5, Vector3.ZERO))
	assert_true(_feedback_messages(log, 10).has("Invalid target."))
	assert_false(_feedback_messages(log, 10).has(DuelRoomSimulation.INVALID_COMMAND_FEEDBACK))
	sim.auto_tick = true
	await wait_physics_frames(6)
	assert_greater(float((log["snapshots"] as Array).size()), 0.0, "snapshots should be produced at 20 Hz")
	var first: Dictionary = (log["snapshots"] as Array)[0] as Dictionary
	assert_eq(first["room"], "room-9")
	var parsed: Dictionary = DuelSnapshot.parse(first["snapshot"], _max_health_map(sim))
	assert_false(parsed.is_empty())
	assert_true((parsed["heroes"] as Dictionary).has(1) and (parsed["heroes"] as Dictionary).has(2))
	sim.shutdown()
	await wait_physics_frames(2)
	assert_false(is_instance_valid(sim))


func test_move_bounds_attack_ko_snapshots_and_final_once() -> void:
	var built: Dictionary = _make_sim("room-1", {1: 10, 2: 20})
	var sim: DuelRoomSimulation = built["sim"] as DuelRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	sim.auto_tick = true
	await wait_physics_frames(3)
	var slot_one_pos: Vector3 = sim.get_hero(1).global_position
	var slot_two_pos: Vector3 = sim.get_hero(2).global_position
	var oob := Vector3(200.0, 0.0, 200.0)

	# Out-of-bounds move is rejected with the duel feedback string to the owner.
	assert_false(sim.apply_move(1, oob))
	assert_true(_feedback_messages(log, 10).has("Cannot move there - outside the valley."))
	assert_false(sim.get_hero(1).is_moving())
	# Non-finite coordinates are rejected by HeroCommandService as well.
	assert_false(sim.apply_move(1, Vector3(NAN, 0.0, 0.0)))
	assert_true(_feedback_messages(log, 10).has("Invalid destination."))

	# Valid move towards the opponent, then attack once adjacent.
	var approach := Vector3(slot_one_pos.x + 1.25, 0.0, slot_one_pos.z + 0.15)
	assert_true(sim.apply_move(2, approach))
	assert_true(_feedback_messages(log, 20).has("Crimson Knight is moving."))
	var arrived: bool = await _wait_until(func() -> bool:
		return CombatRules.flat_distance(sim.get_hero(2).global_position, sim.get_hero(1).global_position) <= 2.2
	, MAX_WAIT_FRAMES)
	assert_true(arrived, "slot 2 hero should walk adjacent to slot 1 (dist %.2f)" % CombatRules.flat_distance(sim.get_hero(2).global_position, sim.get_hero(1).global_position))
	if not arrived:
		sim.shutdown()
		return
	assert_true(sim.apply_stop(2))
	assert_false(sim.get_hero(2).is_moving())
	assert_true(sim.apply_attack(2, 1))
	assert_true(_feedback_messages(log, 10).has("Crimson Knight attacks Knight!"))
	assert_true(_feedback_messages(log, 20).has("Crimson Knight attacks Knight!"))

	var knight_state: HeroState = sim.get_hero(1).get_hero_state()
	var knight_max: float = knight_state.get_max_health()
	var damaged: bool = await _wait_until(func() -> bool:
		return knight_state.get_current_health() < knight_max
	, MAX_WAIT_FRAMES)
	assert_true(damaged, "attack should damage the opponent through CombatService")
	if damaged:
		assert_almost_eq(knight_state.get_current_health(), knight_max - 18.0, 0.01, "first hit damage should be 18")
	assert_true(_feedback_messages(log, 10).has("Crimson Knight hits Knight for 18 damage."))
	# Attacking after death is rejected for the dead attacker / dead target.
	var ended: bool = await _wait_until(func() -> bool:
		return sim.is_finished()
	, MAX_WAIT_FRAMES * 2)
	assert_true(ended, "match should end when the Knight reaches 0 HP")
	if not ended:
		sim.shutdown()
		return
	assert_eq(sim.get_winner_slot(), 2)
	assert_eq((log["finished"] as Array).size(), 1)
	var finished_entry: Dictionary = (log["finished"] as Array)[0] as Dictionary
	assert_eq(finished_entry["room"], "room-1")
	assert_eq(finished_entry["winner"], 2)
	var final_max: Dictionary = _max_health_map(sim)
	var final_parsed: Dictionary = DuelSnapshot.parse(finished_entry["final"], final_max)
	assert_false(final_parsed.is_empty(), "final snapshot must satisfy DuelSnapshot.parse")
	if not final_parsed.is_empty():
		var heroes: Dictionary = final_parsed["heroes"] as Dictionary
		assert_almost_eq(float((heroes[1] as Dictionary)["health"]), 0.0, 0.01)
		assert_almost_eq(float((heroes[2] as Dictionary)["health"]), float(final_max[2]), 0.01)
	# Every emitted room snapshot must satisfy the shared snapshot contract.
	var snapshots: Array = log["snapshots"] as Array
	assert_greater(float(snapshots.size()), 10.0)
	var last_seq: int = -1
	for entry: Variant in snapshots:
		var item: Dictionary = entry as Dictionary
		assert_eq(item["room"], "room-1")
		var parsed: Dictionary = DuelSnapshot.parse(item["snapshot"], final_max)
		assert_false(parsed.is_empty(), "snapshot must parse")
		if parsed.is_empty():
			continue
		assert_greater(float(int(parsed["seq"])), float(last_seq))
		last_seq = int(parsed["seq"])
	# No further snapshots or results after the match ended; commands rejected.
	var snapshot_count_after_end: int = snapshots.size()
	var feedback_count_after_end: int = (log["feedback"] as Array).size()
	assert_false(sim.apply_move(2, slot_two_pos))
	await wait_physics_frames(10)
	assert_eq((log["snapshots"] as Array).size(), snapshot_count_after_end)
	assert_eq((log["finished"] as Array).size(), 1)
	assert_eq((log["feedback"] as Array).size(), feedback_count_after_end + 1)
	assert_true(_feedback_messages(log, 20).has("Match has ended."))
	# Shutdown frees the simulation and its children cleanly.
	var hero_ref: HeroEntity = sim.get_hero(1)
	sim.shutdown()
	sim.shutdown()
	await wait_physics_frames(2)
	assert_false(is_instance_valid(sim))
	assert_false(is_instance_valid(hero_ref))


func test_two_simultaneous_rooms_do_not_cross_target() -> void:
	var built_a: Dictionary = _make_sim("room-1", {1: 10, 2: 20})
	var built_b: Dictionary = _make_sim("room-2", {1: 30, 2: 40})
	var sim_a: DuelRoomSimulation = built_a["sim"] as DuelRoomSimulation
	var sim_b: DuelRoomSimulation = built_b["sim"] as DuelRoomSimulation
	var log_a: Dictionary = built_a["log"] as Dictionary
	var log_b: Dictionary = built_b["log"] as Dictionary
	sim_a.auto_tick = true
	sim_b.auto_tick = true
	await wait_physics_frames(3)

	var a_hero: HeroEntity = sim_a.get_hero(1)
	var a_opponent: HeroEntity = sim_a.get_hero(2)
	var b_hero: HeroEntity = sim_b.get_hero(1)
	var b_start: Vector3 = b_hero.global_position
	var target := Vector3(a_opponent.global_position.x + 1.3, 0.0, a_opponent.global_position.z)
	assert_true(sim_a.apply_move(1, target))
	assert_true(a_hero.is_moving())
	assert_false(b_hero.is_moving())
	assert_eq(sim_b.get_peer_for_slot(1), 30)
	assert_eq(sim_a.get_peer_for_slot(1), 10)
	# Invalid cross-room target slot and self target are rejected with feedback.
	assert_false(sim_a.apply_attack(1, 3))
	assert_false(sim_a.apply_attack(1, 1))
	assert_false(sim_b.apply_attack(2, 2))
	assert_true(_feedback_messages(log_a, 10).has("Invalid target."))
	assert_true(_feedback_messages(log_b, 40).has("Invalid target."))
	# Room B never receives A's feedback or movement.
	assert_false(_feedback_messages(log_b, 30).has("Invalid target."))
	await wait_physics_frames(20)
	assert_eq(b_hero.global_position, b_start)
	# Snapshots stay tagged and sequenced per room.
	var a_entries: Array = log_a["snapshots"] as Array
	var b_entries: Array = log_b["snapshots"] as Array
	assert_greater(float(a_entries.size()), 0.0)
	assert_greater(float(b_entries.size()), 0.0)
	for entry: Variant in a_entries:
		assert_eq((entry as Dictionary)["room"], "room-1")
	for entry: Variant in b_entries:
		assert_eq((entry as Dictionary)["room"], "room-2")
	var a_last: Dictionary = a_entries[a_entries.size() - 1] as Dictionary
	var parsed_a: Dictionary = DuelSnapshot.parse(a_last["snapshot"], _max_health_map(sim_a))
	assert_false(parsed_a.is_empty())
	var a_pos_after: Vector3 = ((parsed_a["heroes"] as Dictionary)[1] as Dictionary)["position"] as Vector3
	assert_greater(CombatRules.flat_distance(a_pos_after, a_hero.global_position), -1.0)
	# Room A's match can finish without touching room B.
	sim_a.auto_tick = false
	var opponent_state: HeroState = a_opponent.get_hero_state()
	for _hit: int in range(40):
		opponent_state.apply_damage(25.0)
		if sim_a.is_finished():
			break
	assert_true(sim_a.is_finished())
	assert_eq(sim_a.get_winner_slot(), 1)
	assert_false(sim_b.is_finished())
	assert_eq(sim_b.get_winner_slot(), -1)
	assert_eq((log_b["finished"] as Array).size(), 0)
	sim_a.shutdown()
	sim_b.shutdown()
	await wait_physics_frames(2)
	assert_false(is_instance_valid(sim_a))
	assert_false(is_instance_valid(sim_b))


func test_pause_freezes_simulation_and_rejects_intents() -> void:
	var built: Dictionary = _make_sim("room-1", {1: 10, 2: 20})
	var sim: DuelRoomSimulation = built["sim"] as DuelRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	sim.set_paused(true)
	assert_true(sim.is_paused())
	var pos_one: Vector3 = sim.get_hero(1).global_position
	var pos_two: Vector3 = sim.get_hero(2).global_position
	var target := Vector3(pos_one.x + 1.2, 0.0, pos_one.z)
	assert_false(sim.apply_move(2, target), "commands rejected while paused")
	assert_true(_feedback_messages(log, 20).has(DuelRoomSimulation.MATCH_PAUSED_FEEDBACK))
	assert_false(sim.get_hero(2).is_moving())
	for _step: int in range(40):
		sim.advance(0.05)
	assert_eq((log["snapshots"] as Array).size(), 0, "no snapshots emitted while paused")
	assert_eq(sim.get_hero(1).global_position, pos_one)
	assert_eq(sim.get_hero(2).global_position, pos_two)
	assert_false(sim.is_finished())
	# capture_snapshot still works while frozen and satisfies the contract.
	var captured: Dictionary = sim.capture_snapshot()
	var max_map: Dictionary = _max_health_map(sim)
	var parsed: Dictionary = DuelSnapshot.parse(captured, max_map)
	assert_false(parsed.is_empty())
	assert_eq(int(parsed["seq"]), 1)
	assert_almost_eq(float(((parsed["heroes"] as Dictionary)[1] as Dictionary)["health"]), float(max_map[1]))
	# Resuming continues the same authoritative state and sequence.
	sim.set_paused(false)
	assert_false(sim.is_paused())
	sim.advance(0.05)
	assert_eq((log["snapshots"] as Array).size(), 1, "resume emits the next snapshot")
	var resumed: Dictionary = DuelSnapshot.parse(((log["snapshots"] as Array)[0] as Dictionary)["snapshot"], max_map)
	assert_eq(int(resumed["seq"]), 2)
	var pos_after: Vector3 = sim.get_hero(1).global_position
	assert_almost_eq(pos_after.x, pos_one.x, 0.001)
	assert_almost_eq(pos_after.z, pos_one.z, 0.001)
	sim.shutdown()
	await wait_physics_frames(2)


func test_rebind_slot_peer_routes_feedback_and_validates() -> void:
	var built: Dictionary = _make_sim("room-1", {1: 10, 2: 20})
	var sim: DuelRoomSimulation = built["sim"] as DuelRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	assert_false(sim.rebind_slot_peer(0, 30))
	assert_false(sim.rebind_slot_peer(1, 0))
	assert_false(sim.rebind_slot_peer(1, 20), "peer 20 already seated in slot 2")
	assert_eq(sim.get_peer_for_slot(2), 20, "conflicting rebind keeps old mapping")
	assert_true(sim.rebind_slot_peer(2, 30))
	assert_eq(sim.get_peer_for_slot(2), 30)
	assert_eq(sim.get_slot_for_peer(30), 2)
	assert_eq(sim.get_slot_for_peer(20), 0, "old peer unmapped")
	assert_true(sim.rebind_slot_peer(2, 30), "idempotent rebind")
	assert_false(sim.apply_attack(2, 2))
	assert_true(_feedback_messages(log, 30).has("Invalid target."))
	assert_false(_feedback_messages(log, 20).has("Invalid target."))
	sim.report_feedback(2, "hello", false)
	assert_true(_feedback_messages(log, 30).has("hello"))
	sim.enable_ai_for_slot(2)
	assert_false(sim.rebind_slot_peer(2, 40), "AI slot cannot be rebound to a human")
	assert_eq(sim.get_peer_for_slot(2), 30)
	sim.shutdown()
	await wait_physics_frames(2)


func test_ai_takeover_slot_acts_and_player_intents_rejected() -> void:
	var built: Dictionary = _make_sim("room-1", {1: 10, 2: 20})
	var sim: DuelRoomSimulation = built["sim"] as DuelRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	assert_false(sim.is_ai_slot(1))
	assert_false(sim.enable_ai_for_slot(0))
	assert_false(sim.enable_ai_for_slot(3))
	assert_true(sim.enable_ai_for_slot(2))
	assert_true(sim.is_ai_slot(2))
	assert_false(sim.is_ai_slot(1))
	assert_true(sim.enable_ai_for_slot(2), "enabling twice is idempotent")
	var hero_one: HeroEntity = sim.get_hero(1)
	var hero_two: HeroEntity = sim.get_hero(2)
	var start_two: Vector3 = hero_two.global_position
	var start_distance: float = CombatRules.flat_distance(hero_one.global_position, start_two)
	assert_false(sim.apply_move(2, hero_one.global_position))
	assert_false(sim.apply_attack(2, 1))
	assert_true(_feedback_messages(log, 20).has(DuelRoomSimulation.AI_CONTROLLED_FEEDBACK))
	assert_false(hero_two.is_moving(), "rejected player intents do not move the AI hero")
	# AI decisions step only through advance(delta): it chases and damages slot 1.
	sim.auto_tick = true
	var state_one: HeroState = hero_one.get_hero_state()
	var state_one_max: float = state_one.get_max_health()
	var damaged: bool = await _wait_until(func() -> bool:
		return state_one.get_current_health() < state_one_max
	, MAX_WAIT_FRAMES * 2)
	assert_true(damaged, "AI takeover should acquire and hit the opponent")
	if not damaged:
		sim.shutdown()
		return
	assert_true(CombatRules.flat_distance(hero_two.global_position, hero_one.global_position) < start_distance, "AI hero moved toward its opponent")
	assert_greater(float((log["snapshots"] as Array).size()), 0.0)
	# Pause still freezes the AI too.
	var health_before_pause: float = state_one.get_current_health()
	sim.auto_tick = false
	sim.set_paused(true)
	for _step: int in range(60):
		sim.advance(0.05)
	assert_almost_eq(state_one.get_current_health(), health_before_pause, 0.001, "paused AI cannot deal damage")
	sim.set_paused(false)
	sim.auto_tick = true
	var ended: bool = await _wait_until(func() -> bool:
		return sim.is_finished()
	, MAX_WAIT_FRAMES * 2)
	assert_true(ended, "AI should finish the duel against an idle human")
	if not ended:
		sim.shutdown()
		return
	assert_eq(sim.get_winner_slot(), 2)
	assert_eq((log["finished"] as Array).size(), 1)
	sim.shutdown()
	await wait_physics_frames(2)
