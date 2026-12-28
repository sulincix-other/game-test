extends "res://tests/framework/test_case.gd"
## Headless integration tests for the skirmish lobby screen (real scene, real
## DedicatedRoomClient + SkirmishRoomClient mirrors, lightweight bridge stub).

const HOST_PEER: int = 1
const GUEST_PEER: int = 2
const THIRD_PEER: int = 3
const FOURTH_PEER: int = 4

var _backs: Array[String] = []
var _starts: Array[Dictionary] = []


class FakeBridge extends DedicatedServerBridge:
	var settings_requests: Array = []
	var ready_requests: Array = []
	var chat_requests: Array = []
	var create_requests: Array = []
	var join_requests: Array = []
	var leave_requests: int = 0
	var connected: bool = true

	func is_connected_client() -> bool:
		return connected

	func request_room_settings(settings: Dictionary) -> Error:
		settings_requests.append(settings.duplicate(true))
		return OK

	func request_set_ready(ready: bool) -> Error:
		ready_requests.append(ready)
		return OK

	func request_chat(channel: StringName, text: String) -> Error:
		chat_requests.append([channel, text])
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


func before_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	_backs.clear()
	_starts.clear()


func after_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()


func _slot(kind: String, peer_id: int = 0, name_text: String = "", nation: String = "", team_id: int = 1, ready: bool = false) -> Dictionary:
	return {
		"kind": kind, "peer_id": peer_id, "name": name_text, "nation_id": nation,
		"team_id": team_id, "ready": ready,
	}


func _closed_slot() -> Dictionary:
	return _slot("closed")


func _roster(size_id: String, team_mode: String, seed_value: int, slots: Array) -> Dictionary:
	var full: Array = slots.duplicate(true)
	for _index: int in range(full.size(), 8):
		full.append(_closed_slot())
	return {"size_id": size_id, "seed": seed_value, "team_mode": team_mode, "slots": full}


func _player(peer_id: int, name_text: String, slot: int, ready: bool, connected: bool = true, is_ai: bool = false) -> Dictionary:
	return {
		"peer_id": peer_id, "name": name_text, "slot": slot, "ready": ready,
		"connected": connected, "is_ai": is_ai,
	}


func _room_with_host_guest(size_id: String = "four", extra: Dictionary = {}) -> Dictionary:
	var four: bool = size_id == "four"
	var slots: Array = [
		_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1),
		_slot("human", GUEST_PEER, "Bob", "nation.ironvale", 2, true),
	]
	if four:
		slots.append(_slot("ai", 0, "", "", 1))
		slots.append(_slot("open", 0, "", "", 2))
	var room: Dictionary = {
		"room_id": "room-1", "name": "Alpha's Keep", "mode": &"skirmish", "state": &"waiting",
		"max_players": 4 if four else 2, "owner_peer_id": HOST_PEER, "host_peer_id": HOST_PEER,
		"players": [_player(HOST_PEER, "Alpha", 1, false), _player(GUEST_PEER, "Bob", 2, true)],
		"roster": _roster(size_id, "two_teams", 4242, slots),
	}
	for key: Variant in extra.keys():
		room[key] = extra[key]
	return room


func _full_eight_room() -> Dictionary:
	var slots: Array = [
		_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1),
		_slot("human", GUEST_PEER, "Bob", "nation.ironvale", 2, true),
		_slot("human", THIRD_PEER, "Cara", "nation.thornwood", 1, true),
		_slot("human", FOURTH_PEER, "Dorn", "nation.dunescar", 2, true),
		_slot("ai", 0, "", "nation.aurelith", 1), _slot("ai", 0, "", "nation.ironvale", 2),
		_slot("ai", 0, "", "nation.thornwood", 1), _slot("ai", 0, "", "nation.dunescar", 2),
	]
	return {
		"room_id": "room-8", "name": "Grand Host", "mode": &"skirmish", "state": &"waiting",
		"max_players": 8, "owner_peer_id": HOST_PEER, "host_peer_id": HOST_PEER,
		"players": [
			_player(HOST_PEER, "Alpha", 1, false), _player(GUEST_PEER, "Bob", 2, true),
			_player(THIRD_PEER, "Cara", 3, true), _player(FOURTH_PEER, "Dorn", 4, true),
		],
		"roster": _roster("eight", "two_teams", 99, slots),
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
	lobby.match_start_requested.connect(func(state: Dictionary) -> void: _starts.append(state))
	await wait_physics_frames(1)
	if not room.is_empty():
		if emit_welcome:
			bridge.welcome_received.emit(peer_id, [], "Test Server")
		bridge.room_joined_received.emit(room, local_slot)
		await wait_physics_frames(1)
	return {"lobby": lobby, "bridge": bridge}


func _button(lobby: SkirmishLobby, widget_name: StringName) -> Button:
	return lobby.get_widget(widget_name) as Button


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


func test_lobby_renders_eight_slot_host_view_with_theme_and_layout() -> void:
	var packed: PackedScene = load("res://scenes/menus/skirmish_lobby.tscn") as PackedScene
	assert_not_null(packed, "skirmish_lobby.tscn must load")
	if packed != null:
		var scene_lobby: SkirmishLobby = packed.instantiate() as SkirmishLobby
		scene_lobby.set_auto_connect(false)
		add_root_node(scene_lobby)
		await wait_physics_frames(1)
		assert_eq(scene_lobby.name, "DedicatedServer")
		assert_not_null(scene_lobby.get_bridge())
		if scene_lobby.get_bridge() != null:
			assert_true(String(scene_lobby.get_bridge().get_path()).ends_with("/DedicatedServer/Bridge"), "bridge keeps the RPC path")
		await cleanup_root_nodes()
		await wait_physics_frames(1)
	var mounted: Dictionary = await _mount_lobby(_room_with_host_guest(), 1, HOST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var view: Dictionary = lobby.get_view()
	assert_true(bool(view["is_host"]))
	assert_eq(lobby.get_header_title_text(), "Alpha's Keep")
	assert_eq(lobby.get_room_id_text(), "ROOM-1")
	assert_eq(lobby.get_state_label_text(), "Waiting for players")
	assert_true(lobby.get_connection_label_text().contains("Test Server"))
	assert_true(lobby.get_connection_label_text().contains("127.0.0.1:7000"))
	assert_eq(lobby.get_capacity_text(), "3 / 4 players  ·  2 Teams")
	assert_eq(lobby.get_roster_hint_text(), "1 open seat must be filled or closed.")
	assert_eq(lobby.get_feedback_text(), "1 open seat must be filled or closed.")
	assert_eq(lobby.get_local_summary_text(), "Slot 1  ·  Alpha")
	assert_eq(lobby.get_host_lock_label().text, "Host controls")
	assert_true(lobby.get_rules_note_text().contains("stay on this host"))
	for slot: int in range(1, 9):
		var row: Control = lobby.get_slot_widget(slot, &"panel")
		assert_not_null(row, "slot row %d exists" % slot)
		assert_true(row.is_visible_in_tree(), "slot row %d visible" % slot)
	var first: String = lobby.get_slot_summary(1)
	assert_true(first.contains("Alpha") and first.contains("Not Ready") and first.contains("Team A") and first.contains("Aurelith Compact") and first.contains("HOST"))
	var second: String = lobby.get_slot_summary(2)
	assert_true(second.contains("Bob") and second.contains("Ready") and second.contains("Team B") and second.contains("Ironvale Clans"))
	var third: String = lobby.get_slot_summary(3)
	assert_true(third.contains("AI Commander") and third.contains("AI — Normal") and third.contains("AI"))
	var fourth: String = lobby.get_slot_summary(4)
	assert_true(fourth.contains("Open seat") and fourth.contains("Waiting for a player"))
	var fifth: String = lobby.get_slot_summary(5)
	assert_true(fifth.contains("Closed") and fifth.contains("Locked"))
	var start_button: Button = _button(lobby, &"start_button")
	assert_true(start_button.visible)
	assert_true(start_button.disabled, "open seat blocks Start")
	assert_eq(start_button.tooltip_text, "1 open seat must be filled or closed.")
	var ready_button: Button = _button(lobby, &"ready_button")
	assert_eq(ready_button.text, "Ready")
	assert_false(ready_button.disabled)
	# Layout fits 1600x900 and 1280x720 without clipping any panel.
	for viewport_size: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		get_scene_tree().root.size = viewport_size
		await wait_physics_frames(2)
		var viewport_rect: Rect2 = lobby.get_viewport_rect()
		for panel: Control in _layout_panels(lobby):
			assert_not_null(panel)
			if panel == null:
				continue
			assert_true(viewport_rect.encloses(panel.get_global_rect()), "%s fits %s: %s inside %s" % [panel.name, str(viewport_size), str(panel.get_global_rect()), str(viewport_rect)])
		var header_rect: Rect2 = lobby.get_node(^"LobbyMargin/LobbyColumn/HeaderPanel").get_global_rect()
		var footer_rect: Rect2 = lobby.get_node(^"LobbyMargin/LobbyColumn/FooterPanel").get_global_rect()
		assert_true(header_rect.end.y <= footer_rect.position.y, "header above footer")
		assert_true(lobby.get_slot_widget(8, &"panel").get_global_rect().end.y <= footer_rect.position.y, "last slot row stays above the footer at %s" % str(viewport_size))
		assert_true(_button(lobby, &"ready_button").get_global_rect().end.x <= viewport_rect.end.x, "ready button inside the right edge")
		assert_true(lobby.get_widget(&"chat_panel").get_global_rect().size.y >= 150.0, "chat card keeps usable height")
	get_scene_tree().root.size = Vector2i(1600, 900)
	await wait_physics_frames(1)


func _layout_panels(lobby: SkirmishLobby) -> Array[Control]:
	var panels: Array[Control] = []
	var column: Node = lobby.get_node_or_null(^"LobbyMargin/LobbyColumn")
	if column != null:
		for child: Node in column.get_children():
			if child is Control:
				panels.append(child as Control)
	var body: Node = lobby.get_node_or_null(^"LobbyMargin/LobbyColumn/LobbyBody")
	if body != null:
		for child: Node in body.get_children():
			if child is Control:
				panels.append(child as Control)
	for slot: int in range(1, 9):
		panels.append(lobby.get_slot_widget(slot, &"panel"))
	panels.append(lobby.get_widget(&"chat_panel"))
	panels.append(lobby.get_widget(&"map_type_option"))
	panels.append(lobby.get_widget(&"seed_input"))
	return panels


func test_guest_view_controls_are_disabled_and_ready_toggle_calls_server() -> void:
	var mounted: Dictionary = await _mount_lobby(_room_with_host_guest(), 2, GUEST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	assert_false(bool(lobby.get_view()["is_host"]))
	assert_eq(lobby.get_host_lock_label().text, "Read-only")
	assert_true(lobby.get_rules_note_text().contains("Read-only"))
	assert_false(_button(lobby, &"start_button").visible, "Start Match is host-only")
	assert_eq(lobby.get_local_summary_text(), "Slot 2  ·  Bob")
	assert_eq(_button(lobby, &"ready_button").text, "Cancel Ready")
	assert_false(_button(lobby, &"ready_button").disabled)
	var team_button: Button = lobby.get_slot_widget(2, &"team_button") as Button
	assert_true(team_button.visible and team_button.disabled, "guest seat team button disabled")
	var nation_option: OptionButton = lobby.get_slot_widget(2, &"nation_option") as OptionButton
	assert_true(nation_option.visible and nation_option.disabled, "guest seat nation option disabled")
	var add_ai: Button = lobby.get_slot_widget(4, &"add_ai") as Button
	assert_true(add_ai.visible and add_ai.disabled, "guest cannot add AI")
	var close_button: Button = lobby.get_slot_widget(4, &"close") as Button
	assert_true(close_button.visible and close_button.disabled, "guest cannot close seats")
	assert_true((lobby.get_widget(&"local_nation_option") as OptionButton).disabled)
	assert_true((lobby.get_widget(&"local_team_option") as OptionButton).disabled)
	assert_true((lobby.get_widget(&"seed_input") as LineEdit).editable == false)
	assert_true(_button(lobby, &"seed_random_button").disabled)
	assert_true(lobby.get_chip_button(&"map_size", &"six").disabled)
	assert_true(lobby.get_chip_button(&"team_mode", &"ffa").disabled)
	assert_true(lobby.get_age_button(&"age.castle").disabled)
	assert_true(lobby.get_rule_button("fog_of_war_enabled").disabled)
	assert_true((lobby.get_widget(&"map_type_option") as OptionButton).disabled)
	# A guest pressing a disabled host control still gets a local rejection.
	team_button.pressed.emit()
	await wait_physics_frames(1)
	assert_eq(lobby.get_feedback_text(), "Only the host can change room settings.")
	assert_true(bridge.settings_requests.is_empty(), "guest settings requests never reach the bridge")
	# Ready toggle sends the inverted ready state through the real client.
	_button(lobby, &"ready_button").pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.ready_requests, [false] as Array)
	# Server echo refreshes the button state.
	var updated: Dictionary = _room_with_host_guest()
	((updated["roster"] as Dictionary)["slots"] as Array)[1] = _slot("human", GUEST_PEER, "Bob", "nation.ironvale", 2, false)
	updated["players"] = [_player(HOST_PEER, "Alpha", 1, false), _player(GUEST_PEER, "Bob", 2, false)]
	bridge.room_updated_received.emit(updated)
	await wait_physics_frames(1)
	assert_eq(_button(lobby, &"ready_button").text, "Ready")
	assert_true(lobby.get_slot_summary(2).contains("Not Ready"))
	assert_eq(lobby.get_roster_hint_text(), "1 open seat must be filled or closed.")


func test_host_roster_actions_send_expected_settings_patches() -> void:
	var mounted: Dictionary = await _mount_lobby(_room_with_host_guest(), 1, HOST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	# Add AI on the clicked open seat.
	(lobby.get_slot_widget(4, &"add_ai") as Button).pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"slots": {4: {"kind": "ai"}}} as Dictionary)
	# Local rate limit blocks immediate repeats.
	(lobby.get_slot_widget(4, &"add_ai") as Button).pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.size(), 1, "second request is rate limited locally")
	assert_true(lobby.get_feedback_text().contains("wait a moment"))
	# Server applies the change: slot 4 becomes an AI seat and Remove appears.
	var with_ai: Dictionary = _room_with_host_guest()
	((with_ai["roster"] as Dictionary)["slots"] as Array)[3] = _slot("ai", 0, "", "", 2)
	lobby.reset_rate_limits()
	bridge.room_updated_received.emit(with_ai)
	await wait_physics_frames(1)
	assert_eq(lobby.get_slot_summary(4), "AI Commander  ·  AI — Normal  ·  Team B  ·  Random  ·  AI")
	assert_true((lobby.get_slot_widget(4, &"add_ai") as Button).visible == false)
	var remove_button: Button = lobby.get_slot_widget(4, &"remove_ai") as Button
	assert_true(remove_button.visible and not remove_button.disabled)
	remove_button.pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"remove_ai": 4} as Dictionary)
	# Cycle team on a human seat and pick a nation for it.
	_advance_clock(lobby, 1000)
	(lobby.get_slot_widget(2, &"team_button") as Button).pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"cycle_team": 2} as Dictionary)
	_advance_clock(lobby, 1000)
	var slot2_nation: OptionButton = lobby.get_slot_widget(2, &"nation_option") as OptionButton
	var thornwood_index: int = _option_index_by_meta(slot2_nation, "nation.thornwood")
	assert_true(thornwood_index >= 0)
	slot2_nation.select(thornwood_index)
	slot2_nation.item_selected.emit(thornwood_index)
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"slots": {2: {"nation_id": "nation.thornwood"}}} as Dictionary)
	# Local pickers target the local seat (host seat 1).
	_advance_clock(lobby, 1000)
	var local_nation: OptionButton = lobby.get_widget(&"local_nation_option") as OptionButton
	var dunescar_index: int = _option_index_by_meta(local_nation, "nation.dunescar", false)
	local_nation.select(dunescar_index)
	local_nation.item_selected.emit(dunescar_index)
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"slots": {1: {"nation_id": "nation.dunescar"}}} as Dictionary)
	_advance_clock(lobby, 1000)
	var local_team: OptionButton = lobby.get_widget(&"local_team_option") as OptionButton
	local_team.select(2)
	local_team.item_selected.emit(2)
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"slots": {1: {"team_id": 3}}} as Dictionary)
	# Close and reopen an open seat.
	_advance_clock(lobby, 1000)
	(lobby.get_slot_widget(4, &"close") as Button).pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"slots": {4: {"kind": "closed"}}} as Dictionary)
	var with_closed: Dictionary = _room_with_host_guest()
	((with_closed["roster"] as Dictionary)["slots"] as Array)[3] = _closed_slot()
	_advance_clock(lobby, 1000)
	bridge.room_updated_received.emit(with_closed)
	await wait_physics_frames(1)
	assert_true(lobby.get_slot_summary(4).contains("Closed"))
	var open_button: Button = lobby.get_slot_widget(4, &"open") as Button
	assert_true(open_button.visible and not open_button.disabled)
	open_button.pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"slots": {4: {"kind": "open"}}} as Dictionary)
	# Server-side rejection surfaces friendly feedback and drops optimistic state.
	bridge.error_received.emit(&"not_host", "Only the host can change room settings.")
	await wait_physics_frames(1)
	assert_eq(lobby.get_feedback_text(), "Only the host can change room settings.")
	bridge.error_received.emit(&"slot_occupied", "slot occupied")
	await wait_physics_frames(1)
	assert_eq(lobby.get_feedback_text(), "That change would displace a seated player.")


func _advance_clock(lobby: SkirmishLobby, delta_ms: int) -> void:
	var current: int = int(lobby.get("_now_ms_override"))
	if current < 0:
		current = 0
	lobby.set_now_ms_override(current + delta_ms)


func _option_index_by_meta(option: OptionButton, value: String, use_meta: bool = true) -> int:
	for index: int in range(option.item_count):
		if use_meta and String(option.get_item_metadata(index)) == value:
			return index
		if not use_meta and option.get_item_text(index).to_lower().contains(value.trim_prefix("nation.")):
			return index
	return -1


func test_host_settings_controls_map_size_team_seed_age_rules_and_territory() -> void:
	var mounted: Dictionary = await _mount_lobby(_room_with_host_guest(), 1, HOST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	# Map size sends {"map_size": id} and shows optimistically before room_updated.
	lobby.get_chip_button(&"map_size", &"six").pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"map_size": "six"} as Dictionary)
	assert_eq(String(lobby.get_view()["size_id"]), "six", "optimistic size display")
	assert_eq(int(lobby.get_view()["capacity"]), 6)
	var six_room: Dictionary = _room_with_host_guest("six")
	_advance_clock(lobby, 1000)
	bridge.room_updated_received.emit(six_room)
	await wait_physics_frames(1)
	assert_eq(int(lobby.get_view()["capacity"]), 6)
	assert_true(lobby.get_capacity_text().contains("/ 6 players"))
	# Team mode chips: 3 active players allow three_teams but not four_teams.
	var four_teams_button: Button = lobby.get_chip_button(&"team_mode", &"four_teams")
	assert_true(four_teams_button.disabled)
	assert_eq(four_teams_button.tooltip_text, "4 Teams needs at least 4 active players.")
	four_teams_button.pressed.emit()
	await wait_physics_frames(1)
	assert_eq(lobby.get_feedback_text(), "4 Teams needs at least 4 active players.")
	_advance_clock(lobby, 1000)
	lobby.get_chip_button(&"team_mode", &"ffa").pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"team_mode": "ffa"} as Dictionary)
	# Invalid seed text is rejected locally.
	_advance_clock(lobby, 1000)
	var seed_input: LineEdit = lobby.get_widget(&"seed_input") as LineEdit
	seed_input.text_submitted.emit("abc")
	await wait_physics_frames(1)
	assert_true(lobby.get_feedback_text().contains("Seed must be a whole number"))
	assert_eq(bridge.settings_requests.back(), {"team_mode": "ffa"} as Dictionary, "no request for bad seed")
	_advance_clock(lobby, 1000)
	seed_input.text_submitted.emit("90210")
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"seed": 90210} as Dictionary)
	# Random seed button sends a valid seed in range.
	_advance_clock(lobby, 1000)
	_button(lobby, &"seed_random_button").pressed.emit()
	await wait_physics_frames(1)
	var random_patch: Dictionary = bridge.settings_requests.back() as Dictionary
	assert_true(random_patch.has("seed"))
	var rolled: int = int(random_patch["seed"])
	assert_true(rolled >= 0 and rolled <= MatchRoster.MAX_SEED)
	# Starting Age is kept on the host while the server does not advertise it.
	_advance_clock(lobby, 1000)
	var requests_before: int = bridge.settings_requests.size()
	lobby.get_age_button(&"age.castle").pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.size(), requests_before, "unsupported starting age stays local")
	assert_eq(String((lobby.get_view()["rules"] as Dictionary)["starting_age_id"]), "age.castle")
	assert_eq(String((lobby.get_view()["rules"] as Dictionary)["starting_age_label"]), "Castle Age")
	assert_true(lobby.get_age_button(&"age.castle").button_pressed)
	assert_true(lobby.get_feedback_text().contains("Kept on this host"))
	# Map type picker updates the preview locally and keeps the selection.
	_advance_clock(lobby, 1000)
	var map_option: OptionButton = lobby.get_widget(&"map_type_option") as OptionButton
	var map_ids: Array = (lobby.get("_ui") as LobbyWidgets)._map_type_ids
	var island_index: int = map_ids.find("island")
	assert_true(island_index >= 0, "island archetype is listed")
	if island_index >= 0:
		map_option.select(island_index)
		map_option.item_selected.emit(island_index)
		await wait_physics_frames(1)
		assert_eq(String((lobby.get_view()["rules"] as Dictionary)["map_type_id"]), "island")
		assert_eq(bridge.settings_requests.size(), requests_before)
	# Rule toggles flip local state; territory score tuning stays local too
	# (matches are unlimited and the old match-clock dropdown is gone).
	_advance_clock(lobby, 1000)
	var fog_button: Button = lobby.get_rule_button("fog_of_war_enabled")
	assert_eq(fog_button.text, "Fog of War: On")
	fog_button.pressed.emit()
	await wait_physics_frames(1)
	assert_eq(fog_button.text, "Fog of War: Off")
	assert_true(fog_button.button_pressed == false)
	assert_false(bool((lobby.get_view()["rules"] as Dictionary)["fog_of_war_enabled"]))
	_advance_clock(lobby, 1000)
	lobby.get_rule_button("territory_enabled").pressed.emit()
	await wait_physics_frames(1)
	assert_true(bool((lobby.get_view()["rules"] as Dictionary)["territory_enabled"]))
	assert_null(lobby.get_widget(&"territory_clock_option"), "match clock dropdown removed")
	_advance_clock(lobby, 1000)
	var score_option: OptionButton = lobby.get_widget(&"territory_score_option") as OptionButton
	assert_not_null(score_option)
	_advance_clock(lobby, 1000)
	score_option.select(2)
	score_option.item_selected.emit(2)
	await wait_physics_frames(1)
	var local_rules_view: Dictionary = lobby.get_view()["rules"] as Dictionary
	assert_eq(int(local_rules_view["match_time_limit_seconds"]), 0, "unlimited sentinel")
	assert_eq(int(local_rules_view["score_target"]), 800)
	assert_eq(String(local_rules_view["territory_summary"]),
		"Capture sites, score target 800. No match time limit.")
	assert_eq(bridge.settings_requests.size(), requests_before, "extended rules never hit an unsupporting server")
	# Once the room advertises extended keys, the same controls send patches.
	var advertised: Dictionary = _room_with_host_guest("six", {
		"settings_capabilities": ["map_type_id", "starting_age_id", "fog_of_war_enabled", "fog_start_explored", "auto_attack_enabled", "territory_enabled", "match_time_limit_seconds", "score_target"],
	})
	((advertised["roster"] as Dictionary)["slots"] as Array)[2] = _slot("ai", 0, "", "", 1)
	_advance_clock(lobby, 1000)
	bridge.room_updated_received.emit(advertised)
	await wait_physics_frames(1)
	assert_true(bool((lobby.get_view()["rules"] as Dictionary)["extended_supported_any"]))
	assert_true(lobby.get_rules_note_text().contains("synced to the server"))
	_advance_clock(lobby, 1000)
	lobby.get_age_button(&"age.imperial").pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"starting_age_id": "age.imperial"} as Dictionary)
	_advance_clock(lobby, 1000)
	var other_index: int = 1 if island_index == 0 else 0
	var expected_map: String = String(map_ids[other_index])
	map_option.select(other_index)
	map_option.item_selected.emit(other_index)
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"map_type_id": expected_map} as Dictionary)
	_advance_clock(lobby, 1000)
	var advertised_fog: Dictionary = advertised.duplicate(true)
	advertised_fog["fog_of_war_enabled"] = true
	bridge.room_updated_received.emit(advertised_fog)
	await wait_physics_frames(1)
	_advance_clock(lobby, 1000)
	lobby.get_rule_button("fog_of_war_enabled").pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"fog_of_war_enabled": false} as Dictionary)
	_advance_clock(lobby, 1000)
	score_option.select(0)
	score_option.item_selected.emit(0)
	await wait_physics_frames(1)
	var tuning_patch: Dictionary = bridge.settings_requests.back() as Dictionary
	assert_eq(tuning_patch, {"score_target": 400} as Dictionary,
		"territory tuning patches only the score target (no match clock)")
	assert_false(tuning_patch.has("match_time_limit_seconds"))
	# Server echo wins over stale local overrides.
	var echoed: Dictionary = advertised.duplicate(true)
	echoed["starting_age_id"] = "age.feudal"
	echoed["map_type_id"] = "mainland"
	_advance_clock(lobby, 1000)
	bridge.room_updated_received.emit(echoed)
	await wait_physics_frames(1)
	var echoed_rules: Dictionary = lobby.get_view()["rules"] as Dictionary
	assert_eq(String(echoed_rules["starting_age_id"]), "age.feudal")
	assert_eq(String(echoed_rules["map_type_id"]), "mainland")


func _plain_index(option: OptionButton, label_part: String) -> int:
	for index: int in range(option.item_count):
		if option.get_item_text(index).to_lower() == label_part or option.get_item_text(index).to_lower().contains(label_part):
			return index
	return -1


func test_start_match_conditions_and_match_start_requested() -> void:
	var mounted: Dictionary = await _mount_lobby(_room_with_host_guest(), 1, HOST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var start_button: Button = _button(lobby, &"start_button")
	assert_true(start_button.disabled)
	assert_eq(start_button.tooltip_text, "1 open seat must be filled or closed.")
	assert_false(lobby.press_start())
	assert_eq(lobby.get_feedback_text(), "1 open seat must be filled or closed.")
	assert_true(bridge.ready_requests.is_empty(), "invalid roster does not ready the host")
	# Fill the open seat with AI: roster becomes valid and Start Match enables.
	var ready_room: Dictionary = _room_with_host_guest()
	((ready_room["roster"] as Dictionary)["slots"] as Array)[3] = _slot("ai", 0, "", "", 2)
	_advance_clock(lobby, 1000)
	bridge.room_updated_received.emit(ready_room)
	await wait_physics_frames(1)
	assert_false(start_button.disabled, "host can start once the roster is valid")
	assert_eq(start_button.tooltip_text, "Set ready and start the match once every seat is filled or closed.")
	_advance_clock(lobby, 1000)
	assert_true(lobby.press_start())
	assert_eq(bridge.ready_requests, [true] as Array)
	# All humans ready: Start disables itself and the hint announces the start.
	var all_ready: Dictionary = ready_room.duplicate(true)
	((all_ready["roster"] as Dictionary)["slots"] as Array)[0] = _slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1, true)
	all_ready["players"] = [_player(HOST_PEER, "Alpha", 1, true), _player(GUEST_PEER, "Bob", 2, true)]
	bridge.room_updated_received.emit(all_ready)
	await wait_physics_frames(1)
	assert_true(start_button.disabled)
	assert_true(start_button.tooltip_text.contains("All players ready"))
	assert_eq(lobby.get_roster_hint_text(), "All players ready — starting the match.")
	assert_eq(_button(lobby, &"ready_button").text, "Cancel Ready")
	# Server starts the match: lobby emits match_start_requested and locks down.
	var in_match: Dictionary = all_ready.duplicate(true)
	in_match["state"] = &"in_match"
	bridge.match_started_received.emit(1, in_match)
	await wait_physics_frames(2)
	assert_eq(_starts.size(), 1, "match_start_requested emitted once")
	assert_eq(String((_starts[0] as Dictionary).get("room_id", "")), "room-1")
	assert_true(lobby.get_feedback_text().contains("Match starting"))
	assert_eq(lobby.get_state_label_text(), "Match in progress")
	assert_true(_button(lobby, &"ready_button").disabled)
	assert_true(start_button.disabled)
	assert_true(_button(lobby, &"leave_button").disabled)
	assert_eq(_button(lobby, &"leave_button").text, "Match in Progress")
	assert_true(lobby.get_chip_button(&"map_size", &"six").disabled)
	lobby.press_escape()
	assert_true(_backs.is_empty(), "Esc does not leave a room in match")
	# A second start event is ignored, and the finish notice refreshes the lobby.
	bridge.match_started_received.emit(1, in_match)
	await wait_physics_frames(1)
	assert_eq(_starts.size(), 1, "transition guard prevents duplicate requests")
	bridge.match_ended_received.emit(1, {"kind": "skirmish"})
	await wait_physics_frames(1)
	assert_true(lobby.get_feedback_text().contains("Match finished"))
	assert_true(lobby.get_feedback_text().contains("Winner: seat 1"))


func test_chat_send_echo_team_channel_validation_and_rate_limit() -> void:
	var mounted: Dictionary = await _mount_lobby(_room_with_host_guest(), 1, HOST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var chat: ChatPanel = lobby.get_chat_panel() as ChatPanel
	assert_not_null(chat)
	assert_true(chat.is_embedded())
	assert_true(chat.get_input_line_edit().editable, "seated host can chat")
	assert_true(chat.get_rendered_lines().is_empty())
	lobby.set_now_ms_override(5000)
	chat.set_text("hello skirmish")
	assert_true(chat.press_send())
	await wait_physics_frames(1)
	assert_eq(bridge.chat_requests.size(), 1)
	assert_eq(bridge.chat_requests[0], [&"global", "hello skirmish"] as Array)
	assert_eq(chat.get_input_line_edit().text, "", "input clears after submit")
	# Server echo replaces the transient local line with the stored entry.
	bridge.chat_entries_received.emit([ChatPolicy.make_entry(1, &"global", 1, "Alpha", 0, "hello skirmish", 1000)])
	await wait_physics_frames(1)
	var lines: Array[String] = chat.get_rendered_lines()
	assert_eq(lines.size(), 1)
	assert_true(lines[0].contains("Alpha") and lines[0].contains("hello skirmish"))
	# Local spam guard: a second send inside the window is dropped with a notice.
	chat.set_text("too fast")
	chat.press_send()
	await wait_physics_frames(1)
	assert_eq(bridge.chat_requests.size(), 1, "rate-limited message not sent")
	assert_eq(chat.get_notice_label().text, "You are sending messages too fast.")
	# Team channel is enabled because the host shares Team A with the AI seat.
	lobby.set_now_ms_override(6000)
	assert_false(chat.get_channel_button(&"team").disabled)
	assert_true(chat.press_channel(&"team"))
	chat.set_text("hold the ford")
	assert_true(chat.press_send())
	await wait_physics_frames(1)
	assert_eq(bridge.chat_requests.size(), 2)
	assert_eq(bridge.chat_requests[1], [&"team", "hold the ford"] as Array)
	bridge.chat_entries_received.emit([ChatPolicy.make_entry(2, &"team", 1, "Alpha", 1, "hold the ford", 1100)])
	await wait_physics_frames(1)
	assert_true(chat.get_rendered_lines().back().contains("[TEAM]"))
	# Blank message shows the shared notice and sends nothing.
	lobby.set_now_ms_override(7000)
	chat.set_text("   ")
	assert_false(chat.press_send())
	assert_eq(chat.get_notice_label().text, "Message is empty.")
	assert_eq(bridge.chat_requests.size(), 2)
	# Client chat notice (server-side validation / rate limit) is surfaced.
	bridge.chat_notice.emit(&"rate_limited", "You are sending messages too fast.")
	await wait_physics_frames(1)
	assert_eq(chat.get_notice_label().text, "You are sending messages too fast.")


func test_leave_confirmation_escape_and_room_closed_notice() -> void:
	var mounted: Dictionary = await _mount_lobby(_room_with_host_guest(), 1, HOST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var leave_button: Button = _button(lobby, &"leave_button")
	assert_eq(leave_button.text, "Leave Room")
	lobby.set_now_ms_override(10000)
	assert_false(lobby.press_leave(), "first press arms the confirmation")
	assert_eq(leave_button.text, "Confirm Leave")
	assert_eq(bridge.leave_requests, 0)
	assert_true(_backs.is_empty())
	# Confirmation expires after LEAVE_CONFIRM_MS (process tick resets the label).
	lobby.set_now_ms_override(10000 + SkirmishLobby.LEAVE_CONFIRM_MS + 10)
	await wait_physics_frames(1)
	assert_eq(leave_button.text, "Leave Room")
	assert_false(lobby.press_leave(), "expired confirmation re-arms")
	lobby.set_now_ms_override(10000 + SkirmishLobby.LEAVE_CONFIRM_MS + 500)
	assert_true(lobby.press_leave(), "second press inside the window leaves")
	await wait_physics_frames(1)
	assert_eq(bridge.leave_requests, 1, "leave intent sent before navigation")
	assert_eq(_backs, ["back"] as Array[String])
	assert_true(DedicatedConnectionState.room_state.is_empty())
	assert_eq(DedicatedConnectionState.room_id, "")
	assert_false(DedicatedConnectionState.connected_before_scene_change)
	# Guest Esc leaves immediately, skipping the confirmation step.
	_backs.clear()
	var guest: Dictionary = await _mount_lobby(_room_with_host_guest(), 2, GUEST_PEER)
	var guest_lobby: SkirmishLobby = guest["lobby"] as SkirmishLobby
	var guest_bridge: FakeBridge = guest["bridge"] as FakeBridge
	guest_lobby.press_escape()
	await wait_physics_frames(1)
	assert_eq(_backs, ["back"] as Array[String])
	assert_eq(guest_bridge.leave_requests, 1)
	# Host closes / leaves the room: notice shown, button turns into Back to Browser.
	_backs.clear()
	var third: Dictionary = await _mount_lobby(_room_with_host_guest(), 2, GUEST_PEER)
	var closed_lobby: SkirmishLobby = third["lobby"] as SkirmishLobby
	var closed_bridge: FakeBridge = third["bridge"] as FakeBridge
	closed_bridge.room_closed_received.emit(&"host_left")
	await wait_physics_frames(1)
	assert_eq(closed_lobby.get_feedback_text(), "The host left the room.")
	assert_eq(closed_lobby.get_state_label_text(), "Waiting for room state")
	assert_eq(_button(closed_lobby, &"leave_button").text, "Back to Browser")
	assert_false(_button(closed_lobby, &"start_button").visible)
	assert_true(_button(closed_lobby, &"ready_button").disabled)
	closed_lobby.press_escape()
	await wait_physics_frames(1)
	assert_eq(_backs, ["back"] as Array[String])


func test_server_browser_skirmish_entries_launch_lobby_and_preserve_duel_flow() -> void:
	DedicatedConnectionState.reset()
	SkirmishLobby.pending_launch = {}
	var packed: PackedScene = load("res://scenes/multiplayer/server_browser.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var browser: ServerBrowser = packed.instantiate() as ServerBrowser
	browser.navigation_enabled = false
	add_root_node(browser)
	await wait_physics_frames(2)
	var nav_paths: Array[String] = []
	browser.navigation_requested.connect(func(path: String) -> void: nav_paths.append(path))
	# Existing duel browser defaults stay intact.
	assert_eq(browser.get_status_text(), "Not connected.")
	assert_eq(browser.get_slot_label_text(1), "Slot 1 — Empty")
	assert_not_null(browser.get_lobby_chat())
	assert_not_null(browser.get_create_skirmish_button())
	assert_eq(browser.get_create_skirmish_button().text, "Create Skirmish Room")
	browser.press_ready()
	browser.press_leave_room()
	# Create Skirmish Room validates host/port and prepares the lobby launch.
	browser.set_connection_fields("10.0.0.7", "7100", "Tester")
	assert_true(browser.press_create_skirmish_room("Alpha Table"))
	assert_eq(SkirmishLobby.pending_launch, {
		"action": "create", "address": "10.0.0.7", "port": 7100,
		"player_name": "Tester", "room_name": "Alpha Table", "room_id": "",
	} as Dictionary)
	assert_eq(nav_paths, ["res://scenes/menus/skirmish_lobby.tscn"] as Array[String])
	assert_eq(SkirmishLobby.consume_launch()["action"], "create")
	assert_true(SkirmishLobby.pending_launch.is_empty(), "launch hand-off is consumed once")
	# Invalid connection fields are rejected locally without leaving the browser.
	browser.set_connection_fields("10.0.0.7", "abc", "Tester")
	assert_false(browser.open_create_skirmish_lobby())
	assert_true(browser.get_error_text().contains("Port must be a whole number"))
	assert_true(SkirmishLobby.pending_launch.is_empty())
	browser.set_connection_fields("   ", "7100", "Tester")
	assert_false(browser.open_create_skirmish_lobby())
	assert_true(browser.get_error_text().contains("Enter the server address"))
	assert_eq(nav_paths.size(), 1)
	# Join hand-off carries the room id.
	browser.set_connection_fields("10.0.0.7", "7100", "Tester")
	assert_true(browser.open_join_skirmish_lobby("room-7"))
	assert_eq(SkirmishLobby.pending_launch, {
		"action": "join", "address": "10.0.0.7", "port": 7100,
		"player_name": "Tester", "room_name": "", "room_id": "room-7",
	} as Dictionary)
	assert_eq(nav_paths.size(), 2)
	SkirmishLobby.pending_launch = {}
	assert_false(browser.open_join_skirmish_lobby("bad room id"))
	assert_true(SkirmishLobby.pending_launch.is_empty())
	# Room summary classification + row button labels.
	var skirmish_summary: Dictionary = {
		"room_id": "room-7", "name": "Skirmish Night", "mode": &"skirmish", "state": &"waiting",
		"player_count": 2, "max_players": 4, "player_names": ["Alpha", "Bob"], "size_id": "four",
	}
	var duel_summary: Dictionary = {
		"room_id": "room-1", "name": "Duel Night", "mode": &"duel", "state": &"waiting",
		"player_count": 1, "max_players": 2, "player_names": ["Alpha"], "size_id": "duel",
	}
	assert_true(ServerBrowser.static_is_skirmish_summary(skirmish_summary))
	assert_false(ServerBrowser.static_is_skirmish_summary(duel_summary))
	assert_true(ServerBrowser.static_is_skirmish_summary({"mode": "duel", "max_players": 8, "size_id": "eight"}))
	var skirmish_row: Control = browser.create_browser_room_row_for_test(skirmish_summary)
	add_root_node(skirmish_row)
	await wait_physics_frames(1)
	var skirmish_buttons: Array[Node] = skirmish_row.find_children("*", "Button", true, false)
	assert_eq(skirmish_buttons.size(), 1)
	assert_eq((skirmish_buttons[0] as Button).text, "Open Lobby")
	var skirmish_texts: Array[String] = []
	for label: Node in skirmish_row.find_children("*", "Label", true, false):
		skirmish_texts.append((label as Label).text)
	assert_true("  ".join(PackedStringArray(skirmish_texts)).contains("Skirmish"))
	var duel_row: Control = browser.create_browser_room_row_for_test(duel_summary)
	add_root_node(duel_row)
	await wait_physics_frames(1)
	var duel_buttons: Array[Node] = duel_row.find_children("*", "Button", true, false)
	assert_eq((duel_buttons[0] as Button).text, "Join", "duel rows keep the inline Join flow")
	# Lobby launch dispatch: after welcome (phase IN_LOBBY) the pending create
	# request is sent and room_joined completes the hand-off.
	var mounted: Dictionary = await _mount_lobby({}, 0, 0)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	bridge.welcome_received.emit(HOST_PEER, [], "Test Server")
	await wait_physics_frames(1)
	assert_eq(lobby.get_connection_label_text(), "Test Server  ·  127.0.0.1:7000  ·  Player")
	lobby.start_from_launch({
		"action": "create", "address": "10.0.0.7", "port": 7100, "player_name": "Tester",
		"room_name": "Alpha Table", "room_id": "",
	}, false)
	await wait_physics_frames(2)
	assert_eq(bridge.create_requests, ["Alpha Table"] as Array)
	lobby.start_from_launch({"action": "join", "address": "127.0.0.1", "port": 7000, "player_name": "Tester", "room_id": ""}, false)
	await wait_physics_frames(1)
	assert_true(lobby.get_feedback_text().contains("No room was selected"))
	# Join launch sends request_join_room once welcome has arrived.
	lobby.start_from_launch({
		"action": "join", "address": "10.0.0.7", "port": 7100, "player_name": "Tester", "room_id": "room-7",
	}, false)
	await wait_physics_frames(2)
	assert_eq(bridge.join_requests, ["room-7"] as Array)
	bridge.room_joined_received.emit(_room_with_host_guest(), 1)
	await wait_physics_frames(1)
	assert_eq(lobby.get_header_title_text(), "Alpha's Keep")
	assert_true(bool(lobby.get_view()["is_host"]))


func test_state_updates_ai_takeover_copy_hygiene_and_full_eight_player_layout() -> void:
	# Guest view: AI takeover moves the host crown and enables host controls.
	var mounted: Dictionary = await _mount_lobby(_room_with_host_guest(), 2, GUEST_PEER)
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var copied: Array[String] = []
	_collect_ui_copy(lobby, copied)
	assert_true(copied.size() > 20, "copy scan sees the lobby widgets")
	for text: String in copied:
		assert_false(_has_bad_copy(text), "guest UI copy is clean: %s" % text)
	assert_false(_button(lobby, &"start_button").visible)
	bridge.player_replaced_by_ai_received.emit(1, "AI (Alpha)")
	await wait_physics_frames(1)
	assert_eq(lobby.get_feedback_text(), "AI took over seat 1 for AI (Alpha).")
	var taken_over: Dictionary = _room_with_host_guest()
	taken_over["host_peer_id"] = GUEST_PEER
	taken_over["owner_peer_id"] = GUEST_PEER
	((taken_over["roster"] as Dictionary)["slots"] as Array)[0] = _slot("ai", 0, "AI (Alpha)", "nation.aurelith", 1)
	taken_over["players"] = [_player(0, "AI (Alpha)", 1, false, true, true), _player(GUEST_PEER, "Bob", 2, true)]
	bridge.room_updated_received.emit(taken_over)
	await wait_physics_frames(1)
	assert_true(bool(lobby.get_view()["is_host"]), "host crown migrated to the guest")
	assert_eq(lobby.get_host_lock_label().text, "Host controls")
	assert_true(_button(lobby, &"start_button").visible)
	assert_eq(lobby.get_local_summary_text(), "Slot 2  ·  Bob")
	assert_eq(lobby.get_slot_summary(1), "AI (Alpha)  ·  AI — Normal  ·  Team A  ·  Aurelith Compact  ·  AI")
	assert_true(lobby.get_slot_summary(2).contains("HOST"))
	var first_team_button: Button = lobby.get_slot_widget(1, &"team_button") as Button
	assert_false(first_team_button.disabled, "new host may edit the takeover AI seat")
	_advance_clock(lobby, 1000)
	lobby.get_chip_button(&"map_size", &"eight").pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.settings_requests.back(), {"map_size": "eight"} as Dictionary)
	# Copy hygiene after the state update.
	copied.clear()
	_collect_ui_copy(lobby, copied)
	for text: String in copied:
		assert_false(_has_bad_copy(text), "state-update UI copy is clean: %s" % text)
	_backs.clear()
	await cleanup_root_nodes()
	await wait_physics_frames(1)
	# 8-player full room: every seat active, Start enabled, layout fits both sizes.
	var grand: Dictionary = await _mount_lobby(_full_eight_room(), 1, HOST_PEER)
	var lobby8: SkirmishLobby = grand["lobby"] as SkirmishLobby
	assert_eq(lobby8.get_capacity_text(), "8 / 8 players  ·  2 Teams")
	assert_eq(lobby8.get_roster_hint_text(), "Waiting for Alpha to ready up.")
	assert_false(_button(lobby8, &"start_button").disabled)
	assert_eq(lobby8.get_slot_summary(1), "Alpha  ·  Not Ready  ·  Team A  ·  Aurelith Compact  ·  HOST")
	assert_eq(lobby8.get_slot_summary(4), "Dorn  ·  Ready  ·  Team B  ·  Dunescar Nomads")
	assert_true(lobby8.get_slot_summary(8).contains("AI Commander") and lobby8.get_slot_summary(8).contains("AI — Normal"))
	assert_false((lobby8.get_slot_widget(8, &"team_button") as Button).disabled)
	var copy8: Array[String] = []
	_collect_ui_copy(lobby8, copy8)
	for text: String in copy8:
		assert_false(_has_bad_copy(text), "8-player UI copy is clean: %s" % text)
	for viewport_size: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		get_scene_tree().root.size = viewport_size
		await wait_physics_frames(2)
		var viewport_rect: Rect2 = lobby8.get_viewport_rect()
		for panel: Control in _layout_panels(lobby8):
			assert_true(viewport_rect.encloses(panel.get_global_rect()), "8p %s fits %s: %s" % [panel.name, str(viewport_size), str(panel.get_global_rect())])
		var roster_panel: Rect2 = lobby8.get_node(^"LobbyMargin/LobbyColumn/LobbyBody/RosterPanel").get_global_rect()
		var right_column: Rect2 = lobby8.get_node(^"LobbyMargin/LobbyColumn/LobbyBody/RightColumn").get_global_rect()
		assert_true(roster_panel.end.x <= right_column.position.x, "roster and right column do not overlap at %s" % str(viewport_size))
		var footer_rect: Rect2 = lobby8.get_node(^"LobbyMargin/LobbyColumn/FooterPanel").get_global_rect()
		assert_true(lobby8.get_slot_widget(8, &"panel").get_global_rect().end.y <= footer_rect.position.y, "8th seat row clears the footer at %s" % str(viewport_size))
		var chat_panel: Control = lobby8.get_widget(&"chat_panel")
		assert_true(chat_panel.get_global_rect().size.y >= 150.0, "chat card keeps 150px at %s" % str(viewport_size))
		assert_true(footer_rect.encloses(_button(lobby8, &"start_button").get_global_rect()), "Start button sits inside the footer")
		assert_true(footer_rect.encloses(lobby8.get_widget(&"local_team_option").get_global_rect()), "local pickers stay inside the footer")
	get_scene_tree().root.size = Vector2i(1600, 900)
	await wait_physics_frames(1)





func test_network_match_handoff_context_keeps_skirmish_slots() -> void:
	assert_true(SkirmishLobby.NETWORK_MATCH_SCENE_PATH.ends_with("network_skirmish_match.tscn"))
	assert_true(ResourceLoader.exists(SkirmishLobby.NETWORK_MATCH_SCENE_PATH), "handoff scene exists")
	var room: Dictionary = _room_with_host_guest()
	NetworkSkirmishMatch.remember_handoff(room, 7, "")
	assert_eq(DedicatedConnectionState.room_id, "room-1")
	assert_eq(DedicatedConnectionState.local_slot, 7, "skirmish slots 3-8 are not clamped to 2")
	assert_eq(String((DedicatedConnectionState.room_state as Dictionary).get("room_id", "")), "room-1")
	assert_true(DedicatedConnectionState.connected_before_scene_change)
	assert_true(DedicatedConnectionState.has_room_context(), "room context helper accepts skirmish seats 1-8")
	NetworkSkirmishMatch.remember_handoff(room, 2, "")
	assert_eq(DedicatedConnectionState.local_slot, 2)
