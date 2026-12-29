extends "res://tests/framework/test_case.gd"
## HUD/menu/input/network-intent coverage for worker demolition:
## Dismantle tile + disabled reason + active progress, target-mode routing,
## contextual right-click pick helpers, cursor rules and mirrored intents.

const MENU_VIEWS: GDScript = preload("res://scripts/presentation/skirmish/hud_menu_views.gd")
const MENU_HANDLERS: GDScript = preload("res://scripts/presentation/skirmish/hud_menu_handlers.gd")


class FakeDemolishDef extends Resource:
	var building_id: StringName = &"building.wooden_bridge"
	var display_name: String = "Wooden Bridge"
	var is_bridge: bool = true
	var is_ditch: bool = false
	var trains: Array = []


class FakeBridge extends Node3D:
	var entity_id: int = 20
	var owner_player_id: int = 0
	var definition: FakeDemolishDef = FakeDemolishDef.new()
	var alive: bool = true
	var constructed: bool = true
	var natural: bool = true
	var selected: bool = false
	var radius: float = 1.1

	func get_entity_kind() -> StringName: return &"building"
	func is_alive() -> bool: return alive
	func is_constructed() -> bool: return constructed
	func is_natural_feature() -> bool: return natural
	func is_selectable() -> bool: return false
	func set_selected(value: bool) -> void: selected = value
	func get_selection_radius() -> float: return radius
	func get_display_name() -> String: return definition.display_name
	func get_definition() -> Variant: return definition
	func get_task_target_id() -> int: return 0


class FakeWorker extends Node3D:
	var entity_id: int = 10
	var owner_player_id: int = 1
	var alive: bool = true
	var selected: bool = false

	func get_entity_kind() -> StringName: return &"unit"
	func is_alive() -> bool: return alive
	func is_selectable() -> bool: return alive
	func set_selected(value: bool) -> void: selected = value
	func is_worker() -> bool: return true
	func get_task() -> StringName: return &"idle"
	func get_task_target_id() -> int: return 0


class FakeMenuWorld extends RefCounted:
	var targets: Array[int] = [20]
	var summary: Dictionary = {"active": false}

	func has_demolishable_buildings() -> bool:
		return not targets.is_empty()

	func get_demolishable_building_ids() -> Array[int]:
		return targets.duplicate()

	func get_demolish_summary(_player_id: int) -> Dictionary:
		return summary.duplicate(true)


class FakeMenuHost extends RefCounted:
	signal order_mode_requested(mode: StringName)

	var _world: Object = null
	var _local_player_id: int = 1
	var _spec_options: Array[Dictionary] = []
	var _drill_options: Array[Dictionary] = []
	var _selection_ctx: Dictionary = {"has_own_worker": true}
	var _tiles: Dictionary = {}

	func _has_world_method(method_name: StringName) -> bool:
		return method_name == &"get_demolishable_building_ids"

	func _world_call(method_name: StringName, args: Array = []) -> Variant:
		if _world != null and _world.has_method(method_name):
			return _world.callv(method_name, args)
		return null

	func _bool_world_call(method_name: StringName, args: Array, fallback: bool) -> bool:
		var raw: Variant = _world_call(method_name, args)
		return raw as bool if raw is bool else fallback

	func _can_afford(_cost: Dictionary) -> bool:
		return true

	func get_tile_data(tile_id: String) -> Dictionary:
		return _tiles.get(tile_id, {}) as Dictionary


class FakeInputWorld extends Node3D:
	signal feedback(player_id: int, message: String, is_error: bool)

	var requests: Array[Dictionary] = []
	var bridge: FakeBridge = null

	func get_demolish_targets() -> Array:
		return [bridge] if bridge != null else []

	func request_demolish(player_id: int, worker_ids: Array[int], building_entity_id: int) -> Dictionary:
		requests.append({
			"player_id": player_id, "worker_ids": worker_ids.duplicate(),
			"target_id": building_entity_id,
		})
		return {"ok": true, "reason": &"ok"}

	func is_entity_visible_to(_player_id: int, _entity: Variant) -> bool:
		return true

	func get_selectables() -> Array:
		return []

	func is_position_blocked_for_unit(_x: float, _z: float, _r: float, _domain: StringName) -> bool:
		return false


func _find_demolish_tile(tiles: Array) -> Dictionary:
	for raw: Variant in tiles:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == "order:demolish":
			return raw as Dictionary
	return {}


func test_hud_dismantle_tile_state_disabled_reason_and_target_mode_signal() -> void:
	var world := FakeMenuWorld.new()
	var host := FakeMenuHost.new()
	host._world = world
	var views: RefCounted = MENU_VIEWS.new(host)
	var handlers: RefCounted = MENU_HANDLERS.new(host)
	var view: Dictionary = views.call("_fill_worker_tab", {"context_key": "worker|test"}) as Dictionary
	var tile: Dictionary = _find_demolish_tile(view.get("tiles", []) as Array)
	assert_false(tile.is_empty(), "Worker tab exposes order:demolish tile")
	assert_eq(StringName(str(tile.get("action", &""))), &"order_mode", "tile enters command mode")
	assert_eq(StringName(str((tile.get("meta", {}) as Dictionary).get("mode", &""))), &"demolish", "demolish mode meta")
	assert_eq(StringName(str(tile.get("icon_key", &""))), &"action.demolish", "dedicated icon key")
	assert_eq(str(tile.get("name", "")), "Dismantle", "tile label")
	assert_false(bool(tile.get("disabled", true)), "enabled when neutral bridge/ditch exists")
	assert_true(str(tile.get("tooltip", "")).contains("bridge or ditch"), "tooltip explains target")
	host._tiles["order:demolish"] = tile
	var emitted: Array[StringName] = []
	host.order_mode_requested.connect(func(mode: StringName) -> void: emitted.append(mode))
	handlers.call("_on_menu_tile_pressed", &"order_mode", "order:demolish")
	assert_eq(emitted, [&"demolish"] as Array[StringName], "tile press requests demolish target mode")

	world.summary = {
		"active": true, "building_entity_id": 20, "name": "Wooden Bridge",
		"progress": 0.5, "worker_count": 1,
	}
	view = views.call("_fill_worker_tab", {"context_key": "worker|test"}) as Dictionary
	tile = _find_demolish_tile(view.get("tiles", []) as Array)
	assert_eq(str(tile.get("state", "")), "active", "active demolition styles tile")
	assert_true(str(tile.get("state_text", "")).contains("50%"), "tile shows live progress percent")
	assert_true(str(tile.get("state_text", "")).contains("Wooden Bridge"), "tile names target")
	var status: Dictionary = view.get("status", {}) as Dictionary
	assert_almost_eq(float(status.get("progress", -1.0)), 0.5, 0.001, "status bar mirrors progress")
	assert_true(str(status.get("text", "")).contains("Dismantling"), "status row reports dismantling")

	world.targets = [] as Array[int]
	world.summary = {"active": false}
	view = views.call("_fill_worker_tab", {"context_key": "worker|test"}) as Dictionary
	tile = _find_demolish_tile(view.get("tiles", []) as Array)
	assert_true(bool(tile.get("disabled", false)), "disabled when no bridge/ditch exists")
	assert_true(str(tile.get("state_text", "")).contains("No bridge or ditch"), "disabled reason shown")
	assert_true(str(tile.get("tooltip", "")).contains("No completed neutral"), "tooltip carries disabled reason")

	assert_true(SkirmishHudIcons.is_known_key(&"action.demolish"), "demolish icon key registered")


func test_command_mode_cursor_and_worker_tool_mapping() -> void:
	assert_true(SkirmishCommandInput.MODES.has(SkirmishCommandInput.MODE_DEMOLISH), "demolish mode registered")
	var command_input := SkirmishCommandInput.new()
	assert_true(command_input.begin(SkirmishCommandInput.MODE_DEMOLISH), "mode begins")
	assert_true(command_input.get_hint_text().contains("Dismantle"), "hint names Dismantle")
	assert_true(command_input.get_hint_text().contains("right-click / Esc cancels"), "hint explains cancel")
	var no_target: Dictionary = command_input.issue(null, 1, [7], Vector3.ZERO)
	assert_false(bool(no_target.get("ok", true)), "issue without target is rejected")
	assert_eq(command_input.get_mode(), SkirmishCommandInput.MODE_NONE, "issue clears mode")

	var context := SkirmishCursorRules.CursorContext.new()
	context.own_unit_count = 1
	context.own_worker_count = 1
	context.hover_kind = SkirmishCursorRules.KIND_BUILDING
	context.hover_visible = true
	context.hover_owned = false
	context.hover_demolishable = true
	assert_eq(SkirmishCursorRules.resolve(context), SkirmishCursorRules.CURSOR_DEMOLISH, "right-click hover cursor")
	assert_true(SkirmishCursorRules.resolve_hint(context, SkirmishCursorRules.CURSOR_DEMOLISH).contains("dismantle"))
	context.command_mode = &"demolish"
	context.hover_kind = &""
	context.hover_demolishable = false
	assert_eq(SkirmishCursorRules.resolve(context), SkirmishCursorRules.CURSOR_INVALID, "target mode rejects empty ground")
	context.hover_kind = SkirmishCursorRules.KIND_BUILDING
	context.hover_demolishable = true
	assert_eq(SkirmishCursorRules.resolve(context), SkirmishCursorRules.CURSOR_DEMOLISH, "target mode accepts bridge/ditch")
	assert_true(SkirmishCursorRules.resolve_hint(context, SkirmishCursorRules.CURSOR_DEMOLISH).contains("Dismantle"))
	assert_true(SkirmishCursorRules.is_known_cursor(SkirmishCursorRules.CURSOR_DEMOLISH), "new cursor is in ALL_CURSORS")
	assert_eq(WorkerToolRules.resolve_tool_kind(&"demolish", &"", &"", &""), &"hammer", "demolition uses hammer tool")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"hammer", false), WorkerWorkAnimator.State.BUILD, "hammer sub-state is build pose")


func test_local_right_click_and_target_mode_issue_demolish_request() -> void:
	var world := FakeInputWorld.new()
	add_root_node(world)
	var bridge := FakeBridge.new()
	bridge.position = Vector3.ZERO
	world.bridge = bridge
	world.add_child(bridge)
	var worker := FakeWorker.new()
	worker.position = Vector3(6.0, 0.0, 0.0)
	world.add_child(worker)
	var rig := RtsCameraController.new()
	add_root_node(rig)
	rig.position = Vector3.ZERO
	rig.set_focus_immediate(Vector3.ZERO)
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	var selection := SkirmishSelection.new()
	add_root_node(selection)
	var controller := SkirmishInputController.new()
	add_root_node(controller)
	controller.configure(world, camera, null, null, selection, null, 1)
	selection.select_only(worker)
	assert_false(selection.is_empty(), "fake worker selected")
	var screen: Vector2 = SkirmishPicking.entity_screen_point(camera, bridge)
	assert_true(SkirmishPicking.is_demolishable_neutral_feature(bridge), "fake bridge recognized")
	assert_eq(SkirmishPicking.pick_demolish_target(camera, screen, world, Callable(controller, "_is_entity_visible")), bridge, "ping helper picks bridge")
	controller.handle_command(screen)
	assert_eq(world.requests.size(), 1, "right-click on neutral bridge issues demolition")
	if world.requests.size() == 1:
		var request: Dictionary = world.requests[0]
		assert_eq(int(request.get("player_id", 0)), 1, "local player id sent")
		assert_eq(request.get("worker_ids"), [worker.entity_id] as Array[int], "selected worker ids sent")
		assert_eq(int(request.get("target_id", 0)), bridge.entity_id, "target building id sent")
	world.requests.clear()
	assert_true(controller.begin_command_mode(SkirmishCommandInput.MODE_DEMOLISH), "Dismantle target mode begins")
	assert_true(controller.is_command_mode(), "controller reports active command mode")
	assert_true(controller.handle_command_mode_click(screen, false), "left-click bridge executes target mode")
	assert_eq(world.requests.size(), 1, "target-mode click issues demolition request")
	assert_false(controller.is_command_mode(), "target mode is one-shot")
	world.requests.clear()
	assert_true(controller.begin_command_mode(SkirmishCommandInput.MODE_DEMOLISH), "mode restarts")
	var feedback: Array[bool] = []
	controller.feedback.connect(func(_message: String, is_error: bool) -> void: feedback.append(is_error))
	assert_false(controller.handle_command_mode_click(Vector2(-2000.0, -2000.0), false), "invalid click rejected")
	assert_eq(world.requests.size(), 0, "invalid click issues no request")
	assert_true(feedback.size() > 0 and feedback[0], "invalid click emits error feedback")


func test_network_intents_build_strict_demolish_for_mirrored_natural_feature() -> void:
	var mirror := NetworkMatchMirror.new()
	mirror.configure({"room_id": "r1"}, 1, 1)
	var players: Dictionary = {
		1: SkirmishSnapshot.make_player_entry(0, 0, 0, 0, &"age.outpost", 0, false),
		2: SkirmishSnapshot.make_player_entry(0, 0, 0, 0, &"age.outpost", 0, false),
	}
	var entities: Array = [
		{
			"id": 10, "kind": &"unit", "owner": 1, "def_id": &"unit.worker",
			"x": 0.0, "y": 0.0, "z": 0.0, "health": 45.0, "max_health": 45.0,
			"state": &"idle", "construction": 1.0,
		},
		{
			"id": 20, "kind": &"building", "owner": 0, "def_id": &"building.wooden_bridge",
			"x": 5.0, "y": 0.0, "z": 0.0, "health": 260.0, "max_health": 260.0,
			"state": &"complete", "construction": 1.0,
		},
		{
			"id": 21, "kind": &"building", "owner": 1, "def_id": &"building.house",
			"x": 8.0, "y": 0.0, "z": 0.0, "health": 400.0, "max_health": 400.0,
			"state": &"complete", "construction": 1.0,
		},
	]
	var snapshot: Dictionary = SkirmishSnapshot.build(1, 1, 1.0, players, entities, 0, 0)
	mirror.apply_snapshot(snapshot)
	assert_not_null(mirror.get_entity(20), "mirror keeps neutral bridge entry")
	assert_true(mirror.get_entity(99).is_empty(), "unknown entity absent")
	var bridge_desc: Dictionary = NetworkMatchIntents.describe_entity_target(mirror, 20)
	assert_true(bool(bridge_desc.get("is_demolishable", false)), "mirrored bridge is demolishable")
	assert_true(bool(bridge_desc.get("is_natural_feature", false)), "mirrored bridge flagged natural")
	assert_true(bool(bridge_desc.get("is_bridge", false)), "mirrored bridge flagged bridge")
	var house_desc: Dictionary = NetworkMatchIntents.describe_entity_target(mirror, 21)
	assert_false(bool(house_desc.get("is_demolishable", true)), "owned house is not demolishable")
	var intent: Dictionary = NetworkMatchIntents.context_right_click(mirror, [10], [], bridge_desc, false)
	assert_eq(intent.get("action"), &"demolish", "right-click workers on bridge maps to demolish")
	var params: Dictionary = intent.get("params", {}) as Dictionary
	assert_eq(params.get("worker_ids"), [10] as Array[int], "demolish intent carries worker ids")
	assert_eq(int(params.get("building_entity_id", 0)), 20, "demolish intent carries building id")
	var request: Dictionary = NetworkMatchIntents.to_request(intent, 9)
	assert_false(request.is_empty(), "intent passes strict codec")
	assert_eq(int(request.get("request_id", 0)), 9, "request id attached")
	assert_eq(request.get("action"), &"demolish", "canonical action")
	assert_eq(request.get("worker_ids"), [10] as Array[int], "canonical worker ids")
	assert_eq(int(request.get("building_entity_id", 0)), 20, "canonical target id")
	assert_true(
		NetworkMatchIntents.context_right_click(mirror, [10], [], house_desc, false).is_empty(),
		"right-click on own building does not produce demolish intent"
	)
