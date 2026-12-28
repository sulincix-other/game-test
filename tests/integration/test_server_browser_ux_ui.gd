extends "res://tests/framework/test_case.gd"
## Integration tests for ServerBrowser UX polish: room filter/search, empty
## states, Quick Match hand-off, Esc back/leave/text-focus handling and true
## 1280x720 layout with five room rows visible.

const BROWSER_SCENE: String = "res://scenes/multiplayer/server_browser.tscn"
const LOBBY_PATH: String = "res://scenes/menus/skirmish_lobby.tscn"

var _navs: Array[String] = []


class FakeBridge extends DedicatedServerBridge:
	var join_requests: Array = []
	var create_requests: Array = []
	var leave_requests: int = 0

	func is_connected_client() -> bool:
		return true

	func request_join_room(room_id: String) -> Error:
		join_requests.append(room_id)
		return OK

	func request_create_room(room_name: String) -> Error:
		create_requests.append(room_name)
		return OK

	func request_leave_room() -> Error:
		leave_requests += 1
		return OK

	func request_room_list() -> Error:
		return OK


func before_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	_navs.clear()


func after_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	get_scene_tree().root.content_scale_size = Vector2i(1600, 900)
	get_scene_tree().root.size = Vector2i(1600, 900)


func _summary(
	room_id: String, name_text: String, mode: String, state_name: String, count: int, cap: int, names: Array
) -> Dictionary:
	return {
		"room_id": room_id, "name": name_text, "mode": StringName(mode), "state": StringName(state_name),
		"player_count": count, "max_players": cap, "player_names": names,
		"size_id": "duel" if mode == "duel" else "four",
	}


func _rooms() -> Array:
	return [
		_summary("room-1", "Alpha's Keep", "skirmish", "waiting", 2, 4, ["Alpha", "Bob"]),
		_summary("room-2", "Duel Night", "duel", "waiting", 1, 2, ["Cara"]),
		_summary("room-3", "Grand Host", "skirmish", "in_match", 8, 8, ["Dorn"]),
		_summary("room-4", "Sparring Grounds", "duel", "waiting", 2, 2, ["Elin", "Fenn"]),
		_summary("room-5", "Island Expedition", "skirmish", "waiting", 4, 8, ["Gale", "Haro"]),
	]


func _duel_room() -> Dictionary:
	return {
		"room_id": "room-1", "name": "Duel Night", "mode": &"duel", "max_players": 2,
		"state": &"waiting", "owner_peer_id": 1, "host_peer_id": 1,
		"players": [
			{"peer_id": 1, "name": "Alpha", "slot": 1, "ready": false, "connected": true, "is_ai": false},
			{"peer_id": 2, "name": "Bob", "slot": 2, "ready": false, "connected": true, "is_ai": false},
		],
	}


func _mount_browser() -> Dictionary:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	var browser: ServerBrowser = (load(BROWSER_SCENE) as PackedScene).instantiate() as ServerBrowser
	browser.navigation_enabled = false
	var old_bridge: Node = browser.get_node_or_null(^"Bridge")
	if old_bridge != null:
		browser.remove_child(old_bridge)
		old_bridge.free()
	var bridge := FakeBridge.new()
	bridge.name = "Bridge"
	browser.add_child(bridge)
	add_root_node(browser)
	await wait_physics_frames(2)
	browser.navigation_requested.connect(func(path: String) -> void: _navs.append(path))
	return {"browser": browser, "bridge": bridge}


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


func test_browser_filter_empty_states_and_quick_match_join() -> void:
	var mounted: Dictionary = await _mount_browser()
	var browser: ServerBrowser = mounted["browser"] as ServerBrowser
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	assert_true(browser.is_browser_visible())
	assert_true(browser.is_empty_state_visible())
	assert_eq(browser.get_empty_state_text(), "Connect to a server to see open rooms.")
	assert_eq(browser.get_filter_summary_text(), "No rooms listed")
	var quick: Button = browser.get_quick_match_button()
	assert_true(quick.disabled)
	assert_eq(quick.tooltip_text, "Connect to the server first.")
	var filter: ServerBrowserFilterBar = browser.get_filter_bar()
	assert_not_null(filter)
	var search: LineEdit = filter.get_search_input()
	assert_false(search.editable, "filter disabled before connect")
	assert_true(filter.get_clear_button().disabled)
	browser.press_quick_match()
	assert_eq(browser.get_error_text(), "Connect to the server before quick match.")
	bridge.welcome_received.emit(1, _rooms(), "Test Server")
	await wait_physics_frames(2)
	assert_eq(browser.get_room_row_ids(), ["room-1", "room-2", "room-3", "room-4", "room-5"] as Array[String])
	assert_false(browser.is_empty_state_visible())
	assert_eq(browser.get_empty_state_text(), "")
	assert_eq(browser.get_filter_summary_text(), "5 rooms · 3 joinable")
	assert_false(quick.disabled)
	assert_true(search.editable)
	assert_true(filter.get_clear_button().disabled, "clear disabled while filter is empty")
	browser.set_room_filter("duel", "all")
	await wait_physics_frames(1)
	assert_eq(browser.get_room_row_ids(), ["room-2", "room-4"] as Array[String])
	assert_eq(browser.get_filter_summary_text(), "2 of 5 rooms · 1 joinable")
	assert_false(filter.get_clear_button().disabled)
	search.text = "zzz"
	search.text_changed.emit("zzz")
	await wait_physics_frames(1)
	assert_true(browser.get_room_row_ids().is_empty())
	assert_true(browser.is_empty_state_visible())
	assert_eq(browser.get_empty_state_text(), "No rooms match your filter. Clear the filter to see all rooms.")
	assert_eq(browser.get_filter_summary_text(), "0 of 5 rooms · 0 joinable")
	filter.get_clear_button().pressed.emit()
	await wait_physics_frames(1)
	assert_eq(browser.get_room_row_ids().size(), 5)
	assert_eq(filter.get_query(), "")
	assert_eq(filter.get_mode(), "all")
	assert_true(filter.get_clear_button().disabled)
	var mode_option: OptionButton = filter.get_mode_option()
	mode_option.select(1)
	mode_option.item_selected.emit(1)
	await wait_physics_frames(1)
	assert_eq(filter.get_mode(), "joinable")
	assert_eq(browser.get_room_row_ids(), ["room-1", "room-2", "room-5"] as Array[String])
	assert_eq(browser.get_filter_summary_text(), "3 of 5 rooms · 3 joinable")
	mode_option.select(3)
	mode_option.item_selected.emit(3)
	await wait_physics_frames(1)
	assert_eq(browser.get_room_row_ids(), ["room-2", "room-4"] as Array[String])
	assert_eq(browser.get_filter_summary_text(), "2 of 5 rooms · 1 joinable")
	filter.clear_filter()
	await wait_physics_frames(1)
	browser.press_quick_match()
	assert_eq(_navs, [LOBBY_PATH] as Array[String])
	assert_eq(String(SkirmishLobby.pending_launch.get("action", "")), "join")
	assert_eq(String(SkirmishLobby.pending_launch.get("room_id", "")), "room-1")
	assert_eq(String(SkirmishLobby.pending_launch.get("address", "")), "127.0.0.1")
	assert_eq(int(SkirmishLobby.pending_launch.get("port", 0)), 7000)


func test_browser_quick_match_create_fallback_and_escape_levels() -> void:
	var mounted: Dictionary = await _mount_browser()
	var browser: ServerBrowser = mounted["browser"] as ServerBrowser
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	bridge.welcome_received.emit(1, [
		_summary("room-3", "Grand Host", "skirmish", "in_match", 8, 8, ["Dorn"]),
		_summary("room-4", "Sparring Grounds", "duel", "waiting", 2, 2, ["Elin"]),
	], "Test Server")
	await wait_physics_frames(2)
	var create_input: LineEdit = browser.get("_create_input") as LineEdit
	create_input.text = "Pickup Table"
	browser.press_quick_match()
	assert_eq(String(SkirmishLobby.pending_launch.get("action", "")), "create")
	assert_eq(String(SkirmishLobby.pending_launch.get("room_name", "")), "Pickup Table")
	assert_eq(_navs, [LOBBY_PATH] as Array[String])
	# Esc levels: text focus releases, room lobby leaves the room, browser backs to menu.
	var second: Dictionary = await _mount_browser()
	var browser2: ServerBrowser = second["browser"] as ServerBrowser
	var bridge2: FakeBridge = second["bridge"] as FakeBridge
	bridge2.welcome_received.emit(1, _rooms(), "Test Server")
	bridge2.room_joined_received.emit(_duel_room(), 1)
	await wait_physics_frames(2)
	assert_true(browser2.is_lobby_visible(), "duel room opens the inline lobby")
	browser2.press_escape()
	assert_eq(bridge2.leave_requests, 1, "Esc in the inline room requests leave")
	bridge2.room_left_received.emit(&"")
	await wait_physics_frames(2)
	assert_true(browser2.is_browser_visible(), "room_left returns to the room list")
	assert_true(browser2.get_client().is_connected_phase())
	var search2: LineEdit = browser2.get_filter_bar().get_search_input()
	assert_true(search2.editable)
	search2.grab_focus()
	await wait_physics_frames(1)
	assert_eq(browser2.get_viewport().gui_get_focus_owner(), search2)
	await _push_key(KEY_ESCAPE)
	assert_false(browser2.get_viewport().gui_get_focus_owner() == search2, "focus Esc releases the search field")
	assert_true(browser2.is_browser_visible(), "focus Esc keeps the browser visible")
	assert_true(browser2.get_client().is_connected_phase(), "focus Esc does not disconnect or navigate")
	await _push_key(KEY_ESCAPE)
	assert_false(browser2.get_client().is_connected_phase(), "second Esc backs out to the menu")
	assert_false(DedicatedConnectionState.has_room_context(), "back to menu clears the room context")


func test_browser_true_1280_layout_shows_all_five_rooms() -> void:
	var mounted: Dictionary = await _mount_browser()
	var browser: ServerBrowser = mounted["browser"] as ServerBrowser
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	bridge.welcome_received.emit(1, _rooms(), "Test Server")
	await wait_physics_frames(2)
	var root: Window = get_scene_tree().root
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	await wait_physics_frames(3)
	var viewport_rect: Rect2 = browser.get_viewport_rect()
	assert_eq(viewport_rect.size, Vector2(1280, 720), "logical viewport is 1280x720 for the browser layout proof")
	var filter: ServerBrowserFilterBar = browser.get_filter_bar()
	assert_true(viewport_rect.encloses(filter.get_global_rect()))
	assert_true(viewport_rect.encloses(browser.get_quick_match_button().get_global_rect()))
	var create_button: Button = browser.get("_create_button") as Button
	var skirmish_button: Button = browser.get_create_skirmish_button()
	assert_true(viewport_rect.encloses(create_button.get_global_rect()))
	assert_true(viewport_rect.encloses(skirmish_button.get_global_rect()))
	var list_box: VBoxContainer = browser.get("_room_list_box") as VBoxContainer
	assert_eq(list_box.get_child_count(), 5)
	var scroll: ScrollContainer = list_box.get_parent() as ScrollContainer
	var scroll_rect: Rect2 = scroll.get_global_rect()
	var last_row: Control = list_box.get_child(4) as Control
	assert_true(scroll_rect.encloses(last_row.get_global_rect()), "all five room rows fit at 1280x720: row %s inside %s" % [str(last_row.get_global_rect()), str(scroll_rect)])
	assert_false(browser.is_empty_state_visible())
	assert_true(viewport_rect.encloses(scroll_rect))
	root.content_scale_size = Vector2i(1600, 900)
	root.size = Vector2i(1600, 900)
	await wait_physics_frames(2)
