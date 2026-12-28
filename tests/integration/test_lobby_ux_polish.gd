extends "res://tests/framework/test_case.gd"
## Integration tests for lobby UX polish: map-type detail line, rematch labels,
## launch/empty-state copy, initial focus, Esc focus release and true 1280x720
## logical layout (content scale disabled via matching content_scale_size).

const HOST_PEER: int = 1
const GUEST_PEER: int = 2
const THIRD_PEER: int = 3

var _backs: Array[String] = []


class FakeBridge extends DedicatedServerBridge:
	var settings_requests: Array = []
	var ready_requests: Array = []
	var join_requests: Array = []
	var create_requests: Array = []
	var leave_requests: int = 0

	func is_connected_client() -> bool:
		return true

	func request_room_settings(settings: Dictionary) -> Error:
		settings_requests.append(settings.duplicate(true))
		return OK

	func request_set_ready(ready: bool) -> Error:
		ready_requests.append(ready)
		return OK

	func request_create_room(room_name: String) -> Error:
		create_requests.append(room_name)
		return OK

	func request_join_room(room_id: String) -> Error:
		join_requests.append(room_id)
		return OK

	func request_leave_room() -> Error:
		leave_requests += 1
		return OK

	func request_chat(_channel: StringName, _text: String) -> Error:
		return OK


func before_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	_backs.clear()


func after_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	get_scene_tree().root.content_scale_size = Vector2i(1600, 900)
	get_scene_tree().root.size = Vector2i(1600, 900)


func _slot(
	kind: String, peer_id: int = 0, name_text: String = "", nation: String = "",
	team_id: int = 1, ready: bool = false
) -> Dictionary:
	return {
		"kind": kind, "peer_id": peer_id, "name": name_text, "nation_id": nation,
		"team_id": team_id, "ready": ready,
	}


func _roster(size_id: String, team_mode: String, seed_value: int, slots: Array) -> Dictionary:
	var full: Array = slots.duplicate(true)
	while full.size() < 8:
		full.append(_slot("closed"))
	return {"size_id": size_id, "seed": seed_value, "team_mode": team_mode, "slots": full}


func _player(peer_id: int, name_text: String, slot: int, ready: bool) -> Dictionary:
	return {"peer_id": peer_id, "name": name_text, "slot": slot, "ready": ready, "connected": true, "is_ai": false}


func _map_options(map_type: String) -> Dictionary:
	return {
		"map_type_id": map_type, "starting_age_id": "age.outpost", "fog_of_war_enabled": true,
		"fog_start_explored": false, "auto_attack_enabled": true, "territory_enabled": false,
		"score_target": 600.0,
	}


func _four_room(state_name: StringName = &"waiting", map_type: String = "mainland", host_ready: bool = false) -> Dictionary:
	return {
		"room_id": "room-1", "name": "Alpha's Keep", "mode": &"skirmish", "state": state_name,
		"max_players": 4, "owner_peer_id": HOST_PEER, "host_peer_id": HOST_PEER,
		"players": [_player(HOST_PEER, "Alpha", 1, host_ready), _player(GUEST_PEER, "Bob", 2, false)],
		"roster": _roster("four", "two_teams", 4242, [
			_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1, host_ready),
			_slot("human", GUEST_PEER, "Bob", "nation.ironvale", 2, false),
			_slot("ai", 0, "", "nation.aurelith", 1), _slot("ai", 0, "", "nation.ironvale", 2),
		]),
		"match_options": _map_options(map_type),
	}


func _eight_room() -> Dictionary:
	return {
		"room_id": "room-8", "name": "Grand Host", "mode": &"skirmish", "state": &"waiting",
		"max_players": 8, "owner_peer_id": HOST_PEER, "host_peer_id": HOST_PEER,
		"players": [
			_player(HOST_PEER, "Alpha", 1, false), _player(GUEST_PEER, "Bob", 2, true),
			_player(THIRD_PEER, "Cara", 3, true), _player(4, "Dorn", 4, true),
		],
		"roster": _roster("eight", "two_teams", 99, [
			_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1),
			_slot("human", GUEST_PEER, "Bob", "nation.ironvale", 2, true),
			_slot("human", THIRD_PEER, "Cara", "nation.thornwood", 1, true),
			_slot("human", 4, "Dorn", "nation.dunescar", 2, true),
			_slot("ai", 0, "", "nation.aurelith", 1), _slot("ai", 0, "", "nation.ironvale", 2),
			_slot("ai", 0, "", "nation.thornwood", 1), _slot("ai", 0, "", "nation.dunescar", 2),
		]),
		"match_options": _map_options("badlands"),
	}


func _mount_lobby(room: Dictionary, local_slot: int, peer_id: int, emit_welcome: bool = true) -> Dictionary:
	var lobby: SkirmishLobby = SkirmishLobby.new()
	lobby.name = "DedicatedServer"
	lobby.set_auto_connect(false)
	lobby.navigation_enabled = false
	var bridge := FakeBridge.new()
	bridge.name = "Bridge"
	lobby.add_child(bridge)
	add_root_node(lobby)
	await wait_physics_frames(1)
	lobby.set_now_ms_override(1000)
	lobby.back_to_browser_requested.connect(func() -> void: _backs.append("back"))
	await wait_physics_frames(1)
	if emit_welcome:
		bridge.welcome_received.emit(peer_id, [], "Test Server")
	if not room.is_empty():
		bridge.room_joined_received.emit(room, local_slot)
	await wait_physics_frames(1)
	return {"lobby": lobby, "bridge": bridge}


func _set_true_window(size: Vector2i) -> void:
	var root: Window = get_scene_tree().root
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = size
	root.size = size
	await wait_physics_frames(2)


func test_lobby_map_type_detail_rematch_labels_and_true_1280_layout() -> void:
	var mounted: Dictionary = await _mount_lobby(_four_room(&"waiting", "island"), 1, HOST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var detail: Label = lobby.get_widget(&"map_type_detail_label") as Label
	assert_not_null(detail)
	var expected_island: String = LobbyUxHelpers.map_type_detail_text(
		MapTypeCatalog.get_label(&"island"), MapTypeCatalog.get_description(&"island")
	)
	assert_eq(detail.text, expected_island, "selected archetype label and description are visible")
	assert_true(detail.is_visible_in_tree())
	var map_option: OptionButton = lobby.get_widget(&"map_type_option") as OptionButton
	var ids: Array = (lobby.get("_ui") as LobbyWidgets)._map_type_ids
	var mainland_index: int = ids.find("mainland")
	assert_true(mainland_index >= 0)
	map_option.select(mainland_index)
	map_option.item_selected.emit(mainland_index)
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"map_type_id": "mainland"} as Dictionary)
	bridge.room_updated_received.emit(_four_room(&"waiting", "mainland"))
	await wait_physics_frames(1)
	assert_eq(detail.text, LobbyUxHelpers.map_type_detail_text(
		MapTypeCatalog.get_label(&"mainland"), MapTypeCatalog.get_description(&"mainland")
	))
	assert_eq((lobby.get_widget(&"start_button") as Button).tooltip_text, "Set ready and start the match once every seat is filled or closed.")
	var ready_button: Button = lobby.get_widget(&"ready_button") as Button
	assert_true(ready_button.tooltip_text.contains("Toggle ready"))
	assert_true((lobby.get_widget(&"leave_button") as Button).tooltip_text.contains("Esc"))
	# Finished room: rematch button wording, shorter hint and tooltip.
	bridge.room_updated_received.emit(_four_room(&"finished", "mainland"))
	await wait_physics_frames(1)
	var start_button: Button = lobby.get_widget(&"start_button") as Button
	assert_eq(ready_button.text, "Ready for Rematch")
	assert_eq(start_button.text, "Start Rematch")
	assert_eq(start_button.tooltip_text, "Start the rematch once every seat is filled or closed.")
	assert_false(start_button.disabled)
	assert_eq(lobby.get_roster_hint_text(), "Ready up for a rematch.")
	assert_eq(lobby.get_feedback_text(), "Ready up for a rematch.")
	assert_true(ready_button.tooltip_text.contains("rematch"))
	bridge.room_updated_received.emit(_four_room(&"finished", "mainland", true))
	await wait_physics_frames(1)
	assert_eq(ready_button.text, "Cancel Rematch Ready")
	assert_eq(ready_button.tooltip_text, "Cancel rematch ready.")
	assert_eq(start_button.tooltip_text, "You are ready — waiting for the other players.")
	# True 1280x720 logical layout with the longest archetype description.
	bridge.room_updated_received.emit(_eight_room())
	await wait_physics_frames(1)
	assert_true(detail.text.begins_with("Badlands — "))
	await _set_true_window(Vector2i(1280, 720))
	var viewport_rect: Rect2 = lobby.get_viewport_rect()
	assert_eq(viewport_rect.size, Vector2(1280, 720), "logical viewport is 1280x720 for the layout proof")
	var footer_rect: Rect2 = lobby.get_node(^"LobbyMargin/LobbyColumn/FooterPanel").get_global_rect()
	var header_rect: Rect2 = lobby.get_node(^"LobbyMargin/LobbyColumn/HeaderPanel").get_global_rect()
	var roster_rect: Rect2 = lobby.get_node(^"LobbyMargin/LobbyColumn/LobbyBody/RosterPanel").get_global_rect()
	var right_rect: Rect2 = lobby.get_node(^"LobbyMargin/LobbyColumn/LobbyBody/RightColumn").get_global_rect()
	var settings_rect: Rect2 = lobby.get_node(^"LobbyMargin/LobbyColumn/LobbyBody/RightColumn/SettingsPanel").get_global_rect()
	var chat_panel: Control = lobby.get_widget(&"chat_panel")
	assert_true(viewport_rect.encloses(footer_rect), "footer is not clipped at 1280x720: %s" % str(footer_rect))
	assert_true(viewport_rect.encloses(header_rect))
	assert_true(viewport_rect.encloses(roster_rect))
	assert_true(viewport_rect.encloses(right_rect))
	assert_true(viewport_rect.encloses(chat_panel.get_global_rect()))
	assert_true(viewport_rect.encloses(start_button.get_global_rect()), "Start Rematch button sits inside the 1280x720 window")
	assert_true(viewport_rect.encloses(ready_button.get_global_rect()), "Ready button sits inside the 1280x720 window")
	assert_true(settings_rect.encloses(detail.get_global_rect()), "map detail line stays inside the settings panel")
	assert_true(chat_panel.get_global_rect().size.y >= 150.0, "chat card keeps 150 px at 1280x720")
	assert_true(roster_rect.end.x <= right_rect.position.x, "roster and right column never overlap")
	assert_true(header_rect.end.y <= roster_rect.position.y)
	assert_true(lobby.get_slot_widget(8, &"panel").get_global_rect().end.y <= footer_rect.position.y, "8th seat row clears the footer")
	assert_true(footer_rect.encloses(lobby.get_widget(&"local_team_option").get_global_rect()))
	await _set_true_window(Vector2i(1600, 900))


func _push_key(keycode: Key) -> void:
	var tree: SceneTree = get_scene_tree()
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		tree.root.push_input(event)
		await tree.process_frame
	await wait_physics_frames(1)


func test_lobby_empty_launch_focus_and_escape_releases_seed_focus() -> void:
	var mounted: Dictionary = await _mount_lobby({}, 0, HOST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	await wait_physics_frames(2)
	var leave_button: Button = lobby.get_widget(&"leave_button") as Button
	var ready_button: Button = lobby.get_widget(&"ready_button") as Button
	assert_true(ready_button.disabled)
	assert_eq(leave_button.text, "Back to Browser", "empty state always offers Back to Browser")
	assert_true(leave_button.tooltip_text.contains("Esc"))
	assert_eq(lobby.get_viewport().gui_get_focus_owner(), leave_button, "initial focus skips disabled Ready and lands on Back to Browser")
	lobby.start_from_launch({
		"action": "join", "address": "127.0.0.1", "port": 7000, "player_name": "Tester", "room_id": "",
	}, false)
	await wait_physics_frames(1)
	assert_true(lobby.get_feedback_text().contains("No room was selected"))
	assert_eq(lobby.get_state_label_text(), "Waiting for room state")
	assert_eq(leave_button.text, "Back to Browser")
	lobby.start_from_launch({
		"action": "join", "address": "127.0.0.1", "port": 7000, "player_name": "Tester", "room_id": "room-7",
	}, false)
	await wait_physics_frames(2)
	assert_eq(bridge.join_requests, ["room-7"] as Array)
	assert_eq(lobby.get_state_label_text(), "Joining room")
	assert_eq(lobby.get_feedback_text(), "Joining the room.")
	bridge.room_joined_received.emit(_four_room(), 1)
	await wait_physics_frames(1)
	assert_eq(lobby.get_header_title_text(), "Alpha's Keep")
	assert_eq(leave_button.text, "Leave Room")
	assert_true(leave_button.tooltip_text.contains("Esc"))
	var seed_input: LineEdit = lobby.get_widget(&"seed_input") as LineEdit
	seed_input.grab_focus()
	await wait_physics_frames(1)
	assert_eq(lobby.get_viewport().gui_get_focus_owner(), seed_input)
	assert_true(seed_input.editable, "host seed field is editable")
	assert_true(seed_input.is_visible_in_tree(), "seed field is visible")
	assert_true(TextFocusGuard.has_text_focus(lobby), "text focus guard detects the focused seed field")
	await _push_key(KEY_ESCAPE)
	assert_true(_backs.is_empty(), "Esc in the seed field releases focus instead of leaving")
	assert_false(lobby.get_viewport().gui_get_focus_owner() == seed_input)
	await _push_key(KEY_ESCAPE)
	assert_eq(_backs, ["back"] as Array[String], "second Esc leaves to the browser")
	assert_eq(bridge.leave_requests, 1)
