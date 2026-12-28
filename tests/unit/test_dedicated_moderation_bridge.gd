extends "res://tests/framework/test_case.gd"
## Unit tests for the bridge moderation surface: signals, client request
## senders' preconditions/slot bounds, server-side submitted RPC gating without
## a live transport and the known-peer counter used by metrics.


class ConnectedClientBridge extends DedicatedServerBridge:
	func is_connected_client() -> bool:
		return true


func test_moderation_request_senders_validate_connection_and_slot() -> void:
	var offline := DedicatedServerBridge.new()
	assert_eq(offline.request_kick_player(2), ERR_UNCONFIGURED)
	assert_eq(offline.request_transfer_host(2), ERR_UNCONFIGURED)
	offline.free()
	var client := ConnectedClientBridge.new()
	# Slot bounds are rejected locally before any RPC is built.
	for bad_slot: int in [0, -1, 9, 100]:
		assert_eq(client.request_kick_player(bad_slot), ERR_INVALID_PARAMETER, "kick slot %d rejected" % bad_slot)
		assert_eq(client.request_transfer_host(bad_slot), ERR_INVALID_PARAMETER, "transfer slot %d rejected" % bad_slot)
	assert_true(DedicatedServerBridge.is_valid_player_slot(1))
	assert_true(DedicatedServerBridge.is_valid_player_slot(8))
	assert_false(DedicatedServerBridge.is_valid_player_slot(9))
	# Valid slots require a live client transport; without one the sender is
	# still gated by is_connected_client (no RPC is ever issued in tests).
	client.free()


func test_moderation_signals_and_known_peer_counter() -> void:
	var bridge := DedicatedServerBridge.new()
	assert_eq(bridge.get_known_peer_count(), 0)
	bridge.register_peer(101)
	bridge.register_peer(102)
	bridge.register_peer(101)
	assert_eq(bridge.get_known_peer_count(), 2)
	bridge.unregister_peer(101)
	assert_eq(bridge.get_known_peer_count(), 1)
	var seen: Array = []
	bridge.kick_player_requested.connect(func(peer_id: int, target_slot: int) -> void:
		seen.append(["kick", peer_id, target_slot])
	)
	bridge.transfer_host_requested.connect(func(peer_id: int, target_slot: int) -> void:
		seen.append(["transfer", peer_id, target_slot])
	)
	bridge.kick_player_requested.emit(77, 3)
	bridge.transfer_host_requested.emit(77, 4)
	assert_eq(seen, [["kick", 77, 3], ["transfer", 77, 4]] as Array)
	# Direct client->server RPC bodies drop calls on non-server instances.
	bridge.submit_kick_player(2)
	bridge.submit_transfer_host(2)
	assert_eq(seen.size(), 2, "RPC entrypoints are inert without server authority")
	assert_eq(bridge.get_known_peer_count(), 1)
	bridge.reset_transport_state()
	assert_eq(bridge.get_known_peer_count(), 0)
	bridge.free()
