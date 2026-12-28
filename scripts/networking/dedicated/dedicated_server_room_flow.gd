class_name DedicatedServerRoomFlow
extends RefCounted
## Room lifecycle orchestration (leave/forfeit cleanup, match start, finish,
## room settings) extracted from [DedicatedServer] so the composition root stays
## inside the script size budget. Static helpers operate on the server's
## authoritative registry/bridge/simulation state; every server RPC handler
## delegates here and keeps no duplicated rules.


## Removes [param peer_id] from its room (leave or disconnect outside a match).
## Explicit leave mid-match forfeits: remaining humans get fog-filtered final
## snapshots, the forfeit result line and refreshed room state; an empty room is
## closed and its simulation freed. Returns the registry leave result.
static func handle_leave(server: DedicatedServer, peer_id: int) -> Dictionary:
	var pre_room_id: String = server._registry.get_room_id_for_peer(peer_id)
	var leaver_name: String = server._peer_name_in_room(pre_room_id, peer_id)
	var result: Dictionary = server._registry.leave_room(peer_id)
	if not bool(result.get("ok", false)):
		return result
	var room_id: String = String(result.get("room_id", ""))
	var closed: bool = bool(result.get("closed", false))
	var remaining: Array = result.get("remaining_peers", []) as Array
	server._ops.increment("leaves")
	server._ops.record_audit("room_leave", {"actor": peer_id, "room": room_id, "closed": closed}, server._clock_ms)
	server._log.write_event("room_leave", {"actor": peer_id, "room": room_id}, server._clock_ms)
	var forfeit_result_text: String = ""
	var simulation: Variant = server._get_room_sim(room_id)
	if closed or simulation != null:
		# Explicit leave cancels any pending reconnect deadline for the room.
		server._clear_room_deadlines(room_id)
		server._pause_broadcast_ms.erase(room_id)
		var forfeit_peer: int = int(result.get("forfeit_winner_peer_id", 0))
		var forfeit_slot: int = int(result.get("forfeit_winner_slot", 0))
		var final_by_peer: Dictionary = {}
		if simulation != null and not simulation.is_finished():
			if simulation is SkirmishRoomSimulation:
				# Every remaining connected human gets its own fog-filtered final
				# snapshot (a 3+ human forfeit no longer notifies only the winner).
				for raw_remaining: Variant in remaining:
					var rem_peer: int = int(raw_remaining)
					var rem_slot: int = simulation.get_slot_for_peer(rem_peer)
					if rem_slot > 0:
						final_by_peer[rem_peer] = (simulation as SkirmishRoomSimulation).capture_snapshot_for_slot(rem_slot)
			else:
				var duel_final: Dictionary = simulation.capture_snapshot()
				for raw_remaining: Variant in remaining:
					final_by_peer[int(raw_remaining)] = duel_final
		if not closed and forfeit_peer > 0 and forfeit_slot > 0:
			# Explicit leave mid-match is a forfeit: announce the result in chat
			# like any other match end before the leave line.
			forfeit_result_text = server._match_result_chat_text(room_id, forfeit_slot)
		server._free_simulation(room_id)
		if closed:
			server._registry.close_room(room_id)
		if forfeit_peer > 0:
			for raw_remaining: Variant in remaining:
				var rem_peer: int = int(raw_remaining)
				var rem_snapshot: Dictionary = final_by_peer.get(rem_peer, {}) as Dictionary
				if not rem_snapshot.is_empty():
					server._bridge.send_room_match_ended(rem_peer, forfeit_slot, rem_snapshot)
	if not closed:
		var room: Dictionary = result.get("room", {}) as Dictionary
		for remaining_peer: Variant in remaining:
			server._bridge.send_room_updated(int(remaining_peer), room)
		if not forfeit_result_text.is_empty():
			server._broadcast_system_chat(room_id, forfeit_result_text)
		server._broadcast_system_chat(room_id, "%s left the room." % leaver_name)
	return result


## Starts a duel or skirmish simulation for [param room_id], broadcasts
## match-starting/started to every connected human and records metrics/audit.
static func start_room(server: DedicatedServer, room_id: String, slots: Dictionary, room_state: Dictionary) -> void:
	if server._get_room_sim(room_id) != null:
		return
	# A fresh match never inherits stale pause/deadline bookkeeping.
	server._clear_room_deadlines(room_id)
	server._pause_broadcast_ms.erase(room_id)
	var slot_peers: Dictionary = {}
	var uses_skirmish: bool = server._registry.room_uses_skirmish(room_id)
	var max_slot: int = MatchRoster.MAX_SLOTS if uses_skirmish else DuelRoomSimulation.SLOT_TWO
	for raw_peer: Variant in slots.keys():
		var peer_id: int = int(raw_peer)
		var slot: int = int(slots[raw_peer])
		if peer_id > 0 and slot >= 1 and slot <= max_slot:
			slot_peers[slot] = peer_id
	if uses_skirmish:
		var roster: MatchRoster = server._registry.get_roster(room_id)
		var skirmish := SkirmishRoomSimulation.new()
		skirmish.name = "RoomSim_%s" % room_id.replace("-", "_")
		server.add_child(skirmish)
		server._simulations[room_id] = skirmish
		skirmish.configure(
			room_id, slot_peers, roster, server._on_simulation_snapshot,
			server._on_simulation_event, server._on_simulation_finished, server._on_simulation_feedback,
			server._registry.get_match_options(room_id)
		)
	else:
		var simulation := DuelRoomSimulation.new()
		simulation.name = "RoomSim_%s" % room_id.replace("-", "_")
		server.add_child(simulation)
		server._simulations[room_id] = simulation
		simulation.configure(room_id, slot_peers, server._on_simulation_snapshot, server._on_simulation_finished, server._on_simulation_feedback)
	var connected: Array[int] = server._registry.get_connected_peers(room_id)
	for peer_id: int in connected:
		server._bridge.send_room_match_starting(peer_id, room_state)
	server._ops.increment("matches_started")
	server._ops.record_audit("match_started", {"room": room_id, "peers": connected.size()}, server._clock_ms)
	server._log.write_event("match_started", {"room": room_id, "count": connected.size()}, server._clock_ms)
	for peer_id: int in connected:
		server._bridge.send_room_started(peer_id, server._registry.get_slot_for_peer(peer_id), room_state)
	server._broadcast_system_chat(room_id, "Match started.")
	server._broadcast_chat_history_to_room(room_id)
	server._broadcast_room_list()
	if server._config.verbose:
		printerr("[dedicated] match started room=%s slots=%s" % [room_id, str(slot_peers)])


## Records the authoritative match result, sends per-viewer final snapshots,
## frees the simulation and broadcasts the refreshed room list.
static func simulation_finished(server: DedicatedServer, room_id: String, winner_slot: int, final_snapshot: Dictionary) -> void:
	var simulation: Variant = server._get_room_sim(room_id)
	if simulation == null:
		return
	server._simulations.erase(room_id)
	server._clear_room_deadlines(room_id)
	server._pause_broadcast_ms.erase(room_id)
	var result_text: String = server._match_result_chat_text(room_id, winner_slot)
	server._registry.finish_match(room_id, winner_slot)
	server._ops.increment("matches_finished")
	server._ops.record_audit("match_finished", {"room": room_id, "result": winner_slot}, server._clock_ms)
	server._log.write_event("match_finished", {"room": room_id, "result": winner_slot}, server._clock_ms)
	# AI-taken seats were just released by finish_match; send the result to the
	# connected human peers that remain seated (AI slots get no RPC).
	for peer_id: int in server._registry.get_connected_peers(room_id):
		var peer_final: Dictionary = final_snapshot
		if simulation is SkirmishRoomSimulation:
			var viewer_slot: int = (simulation as SkirmishRoomSimulation).get_slot_for_peer(peer_id)
			if viewer_slot > 0:
				peer_final = (simulation as SkirmishRoomSimulation).capture_snapshot_for_slot(viewer_slot)
		server._bridge.send_room_match_ended(peer_id, winner_slot, peer_final)
	if not result_text.is_empty() and server._registry.has_room(room_id):
		server._broadcast_system_chat(room_id, result_text)
	server._broadcast_room_list()
	simulation.shutdown()
	if server._config.verbose:
		printerr("[dedicated] match finished room=%s winner_slot=%d" % [room_id, winner_slot])


## Host-only room settings update: applies atomically in the registry, then
## broadcasts the refreshed room to every connected room peer.
static func room_settings_requested(server: DedicatedServer, peer_id: int, settings: Dictionary) -> void:
	if peer_id <= 0 or not server._bridge.is_peer_known(peer_id):
		return
	var result: Dictionary = server._registry.apply_room_settings(peer_id, settings)
	if not bool(result.get("ok", false)):
		server._send_registry_error(peer_id, result.get("error", &""))
		return
	var room_id: String = server._registry.get_room_id_for_peer(peer_id)
	var room: Dictionary = result.get("room", {}) as Dictionary
	server._ops.increment("room_settings_updates")
	server._ops.record_audit("room_settings_updated", {"actor": peer_id, "room": room_id}, server._clock_ms)
	for other: int in server._registry.get_connected_peers(room_id):
		server._bridge.send_room_updated(other, room)
	server._broadcast_system_chat(room_id, "Room settings updated.")
	server._broadcast_room_list()
	if server._config != null and server._config.verbose:
		printerr("[dedicated] room settings updated room=%s" % room_id)
