extends "res://tests/framework/test_case.gd"
## Headless integration tests for host moderation controls in the skirmish
## lobby: Kick / Transfer Host buttons, host/guest visibility, local guards,
## server echo/error feedback, kicked navigation hand-off, drain notices and
## 1600x900 + 1280x720 layout with the extra row controls.

const HOST_PEER: int = 1
const GUEST_PEER: int = 2

var _backs: Array[String] = []
var _lefts: Array[StringName] = []


class FakeBridge extends DedicatedServerBridge:
	var kick_requests: Array[int] = []
	var transfer_requests: Array[int] = []
	var leave_requests: int = 0
	var ready_requests: Array = []
	var connected: bool = true

	func is_connected_client() -> bool:
		return connected

	func request_kick_player(target_slot: int) -> Error:
		kick_requests.append(target_slot)
		return OK

	func request_transfer_host(target_slot: int) -> Error:
		transfer_requests.append(target_slot)
		return OK

	func request_leave_room() -> Error:
		leave_requests += 1
		return OK

	func request_set_ready(ready: bool) -> Error:
		ready_requests.append(ready)
		return OK

	func request_chat(_channel: StringName, _text: String) -> Error:
		return OK


func before_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	_backs.clear()
	_lefts.clear()


func after_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	get_scene_tree().root.size = Vector2i(1600, 900)


func _slot(kind: String, peer_id: int = 0, name_text: String = "", team_id: int = 1, ready: bool = false) -> Dictionary:
	return {"kind": kind, "peer_id": peer_id, "name": name_text, "nation_id": "nation.aurelith", "team_id": team_id, "ready": ready}


func _player(peer_id: int, name_text: String, slot: int, ready: bool = false) -> Dictionary:
	return {"peer_id": peer_id, "name": name_text, "slot": slot, "ready": ready, "connected": true, "is_ai": false}


func _room(state_name: String = "waiting") -> Dictionary:
	var slots: Array = [
		_slot("human", HOST_PEER, "Alpha", 1), _slot("human", GUEST_PEER, "Bob", 2, true),
		_slot("ai", 0, "", 1), _slot("open", 0, "", 2),
		_slot("closed"), _slot("closed"), _slot("closed"), _slot("closed"),
	]
	return {
		"room_id": "room-1", "name": "Alpha's Keep", "mode": &"skirmish", "state": StringName(state_name),
		"max_players": 4, "owner_peer_id": HOST_PEER, "host_peer_id": HOST_PEER,
		"players": [_player(HOST_PEER, "Alpha", 1), _player(GUEST_PEER, "Bob", 2, true)],
		"roster": {"size_id": "four", "seed": 4242, "team_mode": "two_teams", "slots": slots},
	}


func _mount_lobby(room: Dictionary, local_slot: int, peer_id: int) -> Dictionary:
	var lobby: SkirmishLobby = (load("res://scenes/menus/skirmish_lobby.tscn") as PackedScene).instantiate() as SkirmishLobby
	lobby.set_auto_connect(false)
	lobby.navigation_enabled = false
	var existing_bridge: Node = lobby.get_node_or_null(^"Bridge")
	if existing_bridge != null:
		lobby.remove_child(existing_bridge)
		existing_bridge.free()
	var bridge := FakeBridge.new()
	bridge.name = "Bridge"
	lobby.add_child(bridge)
	add_root_node(lobby)
	await wait_physics_frames(1)
	lobby.back_to_browser_requested.connect(func() -> void: _backs.append("back"))
	lobby.room_left.connect(func(reason: StringName) -> void: _lefts.append(reason))
	if not room.is_empty():
		bridge.welcome_received.emit(peer_id, [], "Test Server")
		bridge.room_joined_received.emit(room, local_slot)
	await wait_physics_frames(1)
	return {"lobby": lobby, "bridge": bridge}


func _button(lobby: SkirmishLobby, slot: int, key: StringName) -> Button:
	return lobby.get_slot_widget(slot, key) as Button


func _has_bad_copy(text: String) -> bool:
	if text.contains("...") or text.contains("…"):
		return true
	for bad: String in ["ç", "ğ", "ı", "ö", "ş", "ü", "Ç", "Ğ", "İ", "Ö", "Ş", "Ü"]:
		if text.contains(bad):
			return true
	return false


func _collect_ui_copy(node: Node, found: Array[String]) -> void:
	if node is Label:
		found.append((node as Label).text)
		found.append((node as Label).tooltip_text)
	elif node is OptionButton:
		var option: OptionButton = node as OptionButton
		for index: int in range(option.item_count):
			found.append(option.get_item_text(index))
		found.append(option.tooltip_text)
	elif node is Button:
		found.append((node as Button).text)
		found.append((node as Button).tooltip_text)
	elif node is LineEdit:
		found.append((node as LineEdit).text)
		found.append((node as LineEdit).placeholder_text)
		found.append((node as LineEdit).tooltip_text)
	for child: Node in node.get_children():
		_collect_ui_copy(child, found)


func test_host_kick_transfer_controls_guest_visibility_and_layout() -> void:
	var mounted: Dictionary = await _mount_lobby(_room(), 1, HOST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var view: Dictionary = lobby.get_view()
	assert_true(bool(view["is_host"]))
	assert_true(bool(view["can_moderate"]))
	# Host's own row, AI and open seats never show moderation buttons.
	for slot_number: int in [1, 3, 4, 5]:
		assert_false(_button(lobby, slot_number, &"kick").visible, "slot %d kick hidden" % slot_number)
		assert_false(_button(lobby, slot_number, &"transfer_host").visible, "slot %d transfer hidden" % slot_number)
	# Slot 2 (guest Bob) shows enabled Kick + Transfer with tooltips.
	var kick: Button = _button(lobby, 2, &"kick")
	var transfer: Button = _button(lobby, 2, &"transfer_host")
	assert_true(kick.visible and not kick.disabled)
	assert_true(transfer.visible and not transfer.disabled)
	assert_eq(kick.text, "Kick")
	assert_eq(transfer.text, "Transfer")
	assert_eq(kick.tooltip_text, LobbyModerationModel.KICK_TOOLTIP_READY)
	assert_eq(transfer.tooltip_text, LobbyModerationModel.TRANSFER_TOOLTIP_READY)
	# Extra row controls fit inside each slot row and the viewport at 1600/1280.
	for viewport_size: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		get_scene_tree().root.size = viewport_size
		await wait_physics_frames(2)
		var viewport_rect: Rect2 = lobby.get_viewport_rect()
		var panel_rect: Rect2 = (lobby.get_slot_widget(2, &"panel") as Control).get_global_rect()
		var kick_rect: Rect2 = kick.get_global_rect()
		var transfer_rect: Rect2 = transfer.get_global_rect()
		assert_true(viewport_rect.encloses(panel_rect), "slot row inside %s" % str(viewport_size))
		assert_true(kick_rect.size.x >= 30.0 and kick_rect.size.y >= 24.0, "kick button usable at %s" % str(viewport_size))
		assert_true(transfer_rect.size.x >= 40.0 and transfer_rect.size.y >= 24.0, "transfer button usable at %s" % str(viewport_size))
		assert_true(kick_rect.position.x >= panel_rect.position.x - 0.5 and kick_rect.end.x <= panel_rect.end.x + 0.5, "kick inside row at %s: %s in %s" % [str(viewport_size), str(kick_rect), str(panel_rect)])
		assert_true(transfer_rect.position.x >= panel_rect.position.x - 0.5 and transfer_rect.end.x <= panel_rect.end.x + 0.5, "transfer inside row at %s: %s in %s" % [str(viewport_size), str(transfer_rect), str(panel_rect)])
		assert_true(kick_rect.end.x <= transfer_rect.position.x + 0.5, "kick/transfer do not overlap at %s" % str(viewport_size))
		assert_true(viewport_rect.encloses(kick_rect) and viewport_rect.encloses(transfer_rect), "moderation buttons inside viewport at %s" % str(viewport_size))
	get_scene_tree().root.size = Vector2i(1600, 900)
	await wait_physics_frames(1)
	# Pressing Kick / Transfer sends the exact intent slot through the bridge.
	kick.pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.kick_requests, [2] as Array[int])
	assert_eq(lobby.get_feedback_text(), "Removal request sent for seat 2.")
	transfer.pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.transfer_requests, [2] as Array[int])
	assert_eq(lobby.get_feedback_text(), "Host transfer requested for seat 2.")
	# Server echoes the transfer: local host becomes a guest, controls disappear.
	var transferred: Dictionary = _room()
	transferred["host_peer_id"] = GUEST_PEER
	transferred["owner_peer_id"] = GUEST_PEER
	bridge.room_updated_received.emit(transferred)
	await wait_physics_frames(1)
	assert_false(bool(lobby.get_view()["is_host"]))
	assert_false(bool(lobby.get_view()["can_moderate"]))
	for slot_number: int in range(1, 9):
		assert_false(_button(lobby, slot_number, &"kick").visible)
		assert_false(_button(lobby, slot_number, &"transfer_host").visible)
	# All visible lobby copy is ASCII English without ellipsis truncation.
	var copy: Array[String] = []
	_collect_ui_copy(lobby, copy)
	for text: String in copy:
		assert_false(_has_bad_copy(text), "copy hygiene: " + text)
	# Echo of a kick frees the seat and hides its moderation buttons.
	await cleanup_root_nodes()
	await wait_physics_frames(1)
	var kicked_mount: Dictionary = await _mount_lobby(_room(), 1, HOST_PEER)
	var kicked_lobby: SkirmishLobby = kicked_mount["lobby"] as SkirmishLobby
	var kicked_bridge: FakeBridge = kicked_mount["bridge"] as FakeBridge
	var after_kick: Dictionary = _room()
	(after_kick["roster"] as Dictionary)["slots"] = [
		_slot("human", HOST_PEER, "Alpha", 1), _slot("open", 0, "", 2),
		_slot("ai", 0, "", 1), _slot("open", 0, "", 2), _slot("closed"), _slot("closed"), _slot("closed"), _slot("closed"),
	]
	after_kick["players"] = [_player(HOST_PEER, "Alpha", 1)]
	kicked_bridge.room_updated_received.emit(after_kick)
	await wait_physics_frames(1)
	assert_false((kicked_lobby.get_slot_widget(2, &"kick") as Button).visible)
	assert_true(kicked_lobby.get_slot_summary(2).contains("Open seat"))
	await cleanup_root_nodes()


func test_guest_guard_kicked_navigation_drain_notice_and_in_match_state() -> void:
	# Guest: moderation buttons hidden and local guard rejects forced presses.
	var guest_mount: Dictionary = await _mount_lobby(_room(), 2, GUEST_PEER)
	var guest_lobby: SkirmishLobby = guest_mount["lobby"] as SkirmishLobby
	var guest_bridge: FakeBridge = guest_mount["bridge"] as FakeBridge
	for slot_number: int in range(1, 9):
		assert_false((guest_lobby.get_slot_widget(slot_number, &"kick") as Button).visible)
		assert_false((guest_lobby.get_slot_widget(slot_number, &"transfer_host") as Button).visible)
	assert_false(guest_lobby.press_kick_slot(1))
	assert_eq(guest_lobby.get_feedback_text(), "Only the host can manage players.")
	assert_false(guest_lobby.press_transfer_host_slot(1))
	(guest_lobby.get_slot_widget(1, &"kick") as Button).pressed.emit()
	await wait_physics_frames(1)
	assert_true(guest_bridge.kick_requests.is_empty())
	assert_true(guest_bridge.transfer_requests.is_empty())
	assert_eq(guest_lobby.get_room_state()["room_id"], "room-1")
	await cleanup_root_nodes()
	await wait_physics_frames(1)
	# Kicked: feedback shown, room state cleared, browser navigation requested.
	var host_mount: Dictionary = await _mount_lobby(_room(), 1, HOST_PEER)
	var host_lobby: SkirmishLobby = host_mount["lobby"] as SkirmishLobby
	var host_bridge: FakeBridge = host_mount["bridge"] as FakeBridge
	_backs.clear()
	_lefts.clear()
	host_bridge.room_left_received.emit(&"kicked")
	await wait_physics_frames(1)
	assert_eq(host_lobby.get_feedback_text(), "You were removed from the room.")
	assert_eq(_lefts.size(), 1)
	assert_eq(_lefts[0], &"kicked")
	assert_eq(_backs, ["back"] as Array[String])
	assert_eq(host_bridge.leave_requests, 0, "kicked client does not send another leave intent")
	assert_true(host_lobby.get_room_state().is_empty())
	await cleanup_root_nodes()
	await wait_physics_frames(1)
	# Drain notice + room closed with reason `draining`.
	var drain_mount: Dictionary = await _mount_lobby(_room(), 1, HOST_PEER)
	var drain_lobby: SkirmishLobby = drain_mount["lobby"] as SkirmishLobby
	var drain_bridge: FakeBridge = drain_mount["bridge"] as FakeBridge
	_lefts.clear()
	var notice: String = "Server is draining (Maintenance window). New rooms and joins are paused."
	drain_bridge.notice_received.emit(notice)
	await wait_physics_frames(1)
	assert_eq(drain_lobby.get_feedback_text(), notice)
	drain_bridge.room_closed_received.emit(&"draining")
	await wait_physics_frames(1)
	assert_eq(drain_lobby.get_feedback_text(), "The server is shutting down for maintenance.")
	assert_eq(_lefts.size(), 1)
	assert_eq(_lefts[0], &"draining")
	assert_true(drain_lobby.get_room_state().is_empty())
	await cleanup_root_nodes()
	await wait_physics_frames(1)
	# In-match host: moderation row controls stay visible but disabled with reason.
	var match_mount: Dictionary = await _mount_lobby(_room("in_match"), 1, HOST_PEER)
	var match_lobby: SkirmishLobby = match_mount["lobby"] as SkirmishLobby
	var match_bridge: FakeBridge = match_mount["bridge"] as FakeBridge
	var match_kick: Button = match_lobby.get_slot_widget(2, &"kick") as Button
	var match_transfer: Button = match_lobby.get_slot_widget(2, &"transfer_host") as Button
	assert_true(match_kick.visible and match_kick.disabled)
	assert_true(match_transfer.visible and match_transfer.disabled)
	assert_eq(match_kick.tooltip_text, LobbyModerationModel.KICK_TOOLTIP_IN_MATCH)
	assert_eq(match_transfer.tooltip_text, LobbyModerationModel.TRANSFER_TOOLTIP_IN_MATCH)
	assert_false(match_lobby.press_kick_slot(2))
	assert_eq(match_lobby.get_feedback_text(), "Players cannot be managed while a match is in progress.")
	match_kick.pressed.emit()
	await wait_physics_frames(1)
	assert_true(match_bridge.kick_requests.is_empty())
	# Server error codes humanize to friendly copy in the footer.
	match_bridge.error_received.emit(&"invalid_target", "raw server text")
	await wait_physics_frames(1)
	assert_eq(match_lobby.get_feedback_text(), "That player cannot be selected for this action.")
	match_bridge.error_received.emit(&"kicked_cooldown", "raw server text")
	await wait_physics_frames(1)
	assert_true(match_lobby.get_feedback_text().contains("removed from a room"))
	await cleanup_root_nodes()
