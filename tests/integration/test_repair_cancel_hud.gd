extends "res://tests/framework/test_case.gd"
## Local HUD/UX tests for cancel/refund/repair lifecycle tiles and feedback.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const AGRICULTURE: StringName = &"tech.agriculture"


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn must load")
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	match_scene.get_camera_rig().edge_pan_enabled = false
	await wait_physics_frames(6)
	var hud: SkirmishHud = match_scene.get_hud()
	hud.onboarding_hints_enabled = false
	hud.dismiss_onboarding_hints()
	hud.show_feedback("", false)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _stock(world: Variant, amount: int = 5000) -> void:
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		world.call("deposit_resource", PLAYER, kind, amount)


func _workers(world: Variant, player_id: int = PLAYER) -> Array:
	var result: Array = []
	for unit: Variant in world.call("get_units", player_id):
		if unit != null and is_instance_valid(unit) and bool(unit.call("is_worker")):
			result.append(unit)
	return result


func _worker_ids(world: Variant) -> Array[int]:
	var ids: Array[int] = []
	for worker: Variant in _workers(world):
		ids.append(int(worker.get("entity_id")))
	return ids


func _find_build_position(world: Variant, building_id: StringName) -> Vector3:
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	var base: Vector3 = Vector3.ZERO
	var own_buildings: Array = world.call("get_buildings", PLAYER)
	if not own_buildings.is_empty():
		base = (own_buildings[0] as Node3D).global_position
	for radius: int in range(3, 30):
		for step: int in range(24):
			var angle: float = TAU * float(step) / 24.0
			var x: float = base.x + cos(angle) * float(radius)
			var z: float = base.z + sin(angle) * float(radius)
			if not bounds.has_point(Vector2(x, z)):
				continue
			var check: Variant = world.call("can_place_building", PLAYER, building_id, Vector3(x, 0.0, z), true)
			if check is Dictionary and bool((check as Dictionary).get("ok", false)):
				return check.get("position", Vector3(x, 0.0, z)) as Vector3
	return Vector3(9999.0, 0.0, 9999.0)


func _select(match_scene: SkirmishMatch, entities: Array) -> void:
	match_scene.get_selection().select_many(entities)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	await get_scene_tree().process_frame


func _box(control: Control) -> Rect2:
	return control.get_global_rect()


func _force_age_order(world: Variant, target_order: int) -> void:
	var age_service: AgeService = world.call("get_age_service") as AgeService
	var guard: int = 0
	while age_service.get_current_age_order(PLAYER) < target_order and guard < 5:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(PLAYER)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		if not bool(age_service.start_advance(PLAYER, completed).get("ok", false)):
			return
		world.call("advance", next_age.advance_time_seconds + 0.2)
	_stock(world)


func _advance_until(world: Variant, condition: Callable, max_seconds: float, step: float = 0.2) -> float:
	var elapsed: float = 0.0
	while not bool(condition.call()) and elapsed < max_seconds:
		world.call("advance", step)
		elapsed += step
	return elapsed if bool(condition.call()) else -1.0


func test_construction_cancel_and_repair_tiles_feedback_and_status() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	_stock(world)
	# --- Cancel construction site tile in the build-progress list view.
	var spot: Vector3 = _find_build_position(world, &"building.barracks")
	assert_true(spot.x < 9000.0, "found a valid barracks placement spot")
	if spot.x >= 9000.0:
		return
	var worker_ids: Array[int] = _worker_ids(world)
	var resources_before: Dictionary = (world.call("get_player_resources", PLAYER) as Dictionary).duplicate(true)
	var placed: Dictionary = world.call("request_build", PLAYER, worker_ids, &"building.barracks", spot) as Dictionary
	assert_true(bool(placed.get("ok", false)), "barracks site placed")
	var site: Variant = placed.get("building")
	if site == null:
		return
	var site_id: int = int(site.get("entity_id"))
	await _select(match_scene, [site])
	assert_eq(menu.get_context(), &"building_progress", "own site opens build-progress view")
	assert_eq(menu.get_tab_ids().size(), 0, "site still exposes no tabs")
	var cancel_button: Button = menu.get_tile_button("cancel_construction")
	assert_not_null(cancel_button, "cancel construction row rendered")
	if cancel_button == null:
		return
	var cancel_data: Dictionary = menu.get_tile_data("cancel_construction")
	assert_false(bool(cancel_data.get("dim", true)), "cancel construction row is enabled")
	assert_true(str(cancel_data.get("text", "")).contains("Cancel construction"), "row label names cancel")
	assert_true(menu.get_tile_tooltip("cancel_construction").contains("refund"), "row tooltip explains refund")
	assert_true(_box(menu).encloses(_box(cancel_button)), "cancel row sits inside the command menu")
	await wait_physics_frames(1)
	cancel_button.pressed.emit()
	await wait_physics_frames(2)
	assert_null(world.call("get_building_by_id", site_id), "canceled site removed from world")
	assert_eq(world.call("get_player_resources", PLAYER), resources_before, "cancel refunded exact placement cost")
	assert_true(hud.get_feedback_text().contains("Construction canceled"), "cancel feedback shown (%s)" % hud.get_feedback_text())
	assert_true(hud.get_feedback_text().contains("refunded"), "feedback names refund amount")
	assert_false(hud.is_feedback_error(), "cancel feedback is not an error")
	assert_true(match_scene.get_selection().is_empty(), "canceled site removed from selection")
	assert_false(menu.is_visible_in_tree() and menu.get_context() == &"building_progress", "progress view leaves after cancel")
	# --- Repair tile in the Worker tab for a damaged own building.
	var barracks_pos: Vector3 = _find_build_position(world, &"building.barracks")
	var barracks: Variant = world.call("_spawn_building", PLAYER, &"building.barracks", barracks_pos, true)
	assert_not_null(barracks, "constructed barracks spawned")
	if barracks == null:
		return
	var barracks_id: int = int(barracks.get("entity_id"))
	barracks.get_state().apply_damage(120.0)
	await _select(match_scene, [barracks])
	assert_true(hud.get_selection_status_text().contains("Damaged"), "damaged building status prompts repair")
	var worker_list: Array = _workers(world)
	assert_greater(float(worker_list.size()), 0.0, "own workers exist")
	await _select(match_scene, worker_list)
	assert_eq(menu.get_context(), &"worker", "worker selection opens worker context")
	menu.tab_selected.emit(&"worker")
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	var repair_tile_id: String = "repair:%d" % barracks_id
	var repair_button: Button = menu.get_tile_button(repair_tile_id)
	assert_not_null(repair_button, "repair tile rendered for damaged building")
	if repair_button == null:
		return
	var repair_data: Dictionary = menu.get_tile_data(repair_tile_id)
	assert_false(bool(repair_data.get("dim", true)), "affordable repair tile enabled")
	assert_true(str(repair_data.get("state_text", "")).contains("Repair 120 HP"), "repair state names missing HP (%s)" % str(repair_data.get("state_text", "")))
	var repair_tip: String = menu.get_tile_tooltip(repair_tile_id)
	assert_true(repair_tip.contains("Repair Barracks") and repair_tip.contains("Cost:"), "repair tooltip names building and cost (%s)" % repair_tip)
	var definition: BuildingDefinition = world.call("get_building_definition", &"building.barracks") as BuildingDefinition
	var expected_cost: Dictionary = RepairRules.repair_cost(
		definition.get_cost(), float(barracks.call("get_health")), float(barracks.call("get_max_health"))
	)
	var resources_before_repair: Dictionary = (world.call("get_player_resources", PLAYER) as Dictionary).duplicate(true)
	await wait_physics_frames(1)
	repair_button.pressed.emit()
	await wait_physics_frames(2)
	assert_true(bool(world.call("is_building_being_repaired", barracks_id)), "repair starts from HUD tile")
	assert_true(hud.get_feedback_text().contains("Repair started: Barracks"), "repair start feedback shown (%s)" % hud.get_feedback_text())
	var resources_after_start: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	for kind: String in ["wood", "stone", "gold", "food"]:
		assert_eq(
			int(resources_after_start.get(kind, 0)),
			int(resources_before_repair.get(kind, 0)) - int(expected_cost.get(kind, 0)),
			"repair %s cost charged once" % kind
		)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	var active_data: Dictionary = menu.get_tile_data(repair_tile_id)
	assert_true(bool(active_data.get("dim", false)), "active repair tile dims")
	assert_true(str(active_data.get("state_text", "")).contains("Repairing"), "active repair tile names progress (%s)" % str(active_data.get("state_text", "")))
	await _select(match_scene, [barracks])
	assert_true(hud.get_selection_status_text().contains("Repairing"), "building status shows repairing (%s)" % hud.get_selection_status_text())
	var done_elapsed: float = _advance_until(
		world,
		func() -> bool: return not bool(world.call("is_building_being_repaired", barracks_id)),
		150.0
	)
	assert_true(done_elapsed > 0.0, "repair completes through world ticks")
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	assert_true(hud.get_feedback_text().contains("Barracks repaired."), "repair completion feedback shown (%s)" % hud.get_feedback_text())
	assert_false(hud.get_selection_status_text().contains("Damaged"), "status no longer damaged after repair")
	assert_almost_eq(float(barracks.call("get_health")), float(barracks.call("get_max_health")), 0.001)
	assert_eq(world.call("get_player_resources", PLAYER), resources_after_start, "no extra repair charges after start")


func test_production_research_and_upgrade_cancel_tiles_and_feedback() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	_stock(world)
	# --- Production queue cancel tile on the Train tab.
	var town_center: Variant = null
	for building: Variant in world.call("get_buildings", PLAYER):
		var definition: Variant = building.call("get_definition")
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.town_center":
			town_center = building
			break
	assert_not_null(town_center, "starting Town Center exists")
	if town_center == null:
		return
	await _select(match_scene, [town_center])
	assert_eq(menu.get_context(), &"building", "Town Center opens building context")
	assert_eq(menu.get_active_tab(), &"train", "Train tab is the default")
	assert_null(menu.get_tile_button("cancel_production"), "no cancel production tile when queue is empty")
	var resources_before_train: Dictionary = (world.call("get_player_resources", PLAYER) as Dictionary).duplicate(true)
	assert_true(hud.press_train_button(&"unit.worker"), "train Worker button queues a unit")
	await wait_physics_frames(2)
	var cancel_prod_button: Button = menu.get_tile_button("cancel_production")
	assert_not_null(cancel_prod_button, "cancel production tile appears with a queued unit")
	if cancel_prod_button == null:
		return
	var cancel_prod_tip: String = menu.get_tile_tooltip("cancel_production")
	assert_true(cancel_prod_tip.contains("Cancel Worker") and cancel_prod_tip.contains("refund"), "cancel production tooltip names unit and refund (%s)" % cancel_prod_tip)
	var cancel_prod_data: Dictionary = menu.get_tile_data("cancel_production")
	assert_true(str(cancel_prod_data.get("state_text", "")).contains("Refund"), "cancel production tile states refund")
	assert_true(_box(menu).encloses(_box(cancel_prod_button)), "cancel production tile sits inside menu")
	var resources_after_train: Dictionary = (world.call("get_player_resources", PLAYER) as Dictionary).duplicate(true)
	cancel_prod_button.pressed.emit()
	await wait_physics_frames(2)
	assert_true((world.call("get_production_queue", int(town_center.get("entity_id"))) as Array).is_empty(), "queue emptied by cancel tile")
	assert_eq(world.call("get_player_resources", PLAYER), resources_before_train, "production cancel refunded paid cost")
	assert_true(hud.get_feedback_text().contains("Production canceled: Worker"), "production cancel feedback shown (%s)" % hud.get_feedback_text())
	assert_true(hud.get_feedback_text().contains("refunded"), "production feedback names refund")
	assert_false(hud.is_feedback_error(), "production cancel is not an error")
	assert_null(menu.get_tile_button("cancel_production"), "cancel production tile disappears on empty queue")
	# --- Research cancel tile on the host building's Research tab.
	var camp_pos: Vector3 = _find_build_position(world, &"building.resource_camp")
	assert_true(camp_pos.x < 9000.0, "found a valid Resource Camp spot")
	if camp_pos.x >= 9000.0:
		return
	var camp: Variant = world.call("_spawn_building", PLAYER, &"building.resource_camp", camp_pos, true)
	assert_not_null(camp, "Resource Camp spawned")
	if camp == null:
		return
	await wait_physics_frames(1)
	await _select(match_scene, [camp])
	assert_true(menu.get_tab_ids().has(&"research"), "Resource Camp hosts Research tab")
	if menu.get_active_tab() != &"research":
		menu.tab_selected.emit(&"research")
		await wait_physics_frames(2)
	assert_null(menu.get_tile_button("cancel_research"), "no cancel research tile while idle")
	var agriculture_button: Button = menu.get_tile_button("tech.agriculture")
	assert_not_null(agriculture_button, "Agriculture tile exists on Research tab")
	if agriculture_button == null:
		return
	assert_false(agriculture_button.disabled, "Agriculture available at start")
	var resources_before_research: Dictionary = (world.call("get_player_resources", PLAYER) as Dictionary).duplicate(true)
	agriculture_button.pressed.emit()
	await wait_physics_frames(2)
	assert_eq(StringName(str(world.call("get_active_research", PLAYER))), AGRICULTURE, "research started from tile")
	assert_true((world.call("get_researched_technologies", PLAYER) as Array).is_empty(), "tech not yet researched")
	var cancel_research_button: Button = menu.get_tile_button("cancel_research")
	assert_not_null(cancel_research_button, "cancel research tile appears while active")
	if cancel_research_button == null:
		return
	var cancel_research_tip: String = menu.get_tile_tooltip("cancel_research")
	assert_true(cancel_research_tip.contains("Cancel research on Agriculture") and cancel_research_tip.contains("refund"), "cancel research tooltip names tech and refund (%s)" % cancel_research_tip)
	cancel_research_button.pressed.emit()
	await wait_physics_frames(2)
	assert_eq(StringName(str(world.call("get_active_research", PLAYER))), &"", "research cleared by cancel tile")
	assert_eq(world.call("get_player_resources", PLAYER), resources_before_research, "research cancel refunded paid cost")
	assert_true((world.call("get_researched_technologies", PLAYER) as Array).is_empty(), "canceled research stays unresearched")
	assert_true(hud.get_feedback_text().contains("Research canceled: Agriculture"), "research cancel feedback shown (%s)" % hud.get_feedback_text())
	assert_true(hud.get_feedback_text().contains("refunded"), "research feedback names refund")
	assert_null(menu.get_tile_button("cancel_research"), "cancel research tile disappears when idle")
	# --- Upgrade cancel tile on an upgrading building's Upgrade tab.
	_force_age_order(world, 2)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	var tower_pos: Vector3 = _find_build_position(world, &"building.watchtower")
	assert_true(tower_pos.x < 9000.0, "found a valid Watchtower spot")
	if tower_pos.x >= 9000.0:
		return
	var tower: Variant = world.call("_spawn_building", PLAYER, &"building.watchtower", tower_pos, true)
	assert_not_null(tower, "Watchtower spawned")
	if tower == null:
		return
	var tower_id: int = int(tower.get("entity_id"))
	await wait_physics_frames(1)
	await _select(match_scene, [tower])
	assert_true(hud.is_upgrade_option_visible(), "Watchtower exposes Upgrade tab")
	if menu.get_active_tab() != &"upgrade":
		menu.tab_selected.emit(&"upgrade")
		await wait_physics_frames(2)
	assert_null(menu.get_tile_button("cancel_upgrade"), "no cancel upgrade tile before upgrading")
	var upgrade_button: Button = menu.get_tile_button("upgrade")
	assert_not_null(upgrade_button, "upgrade tile rendered")
	if upgrade_button == null:
		return
	assert_false(upgrade_button.disabled, "Guard Tower upgrade unlocked and affordable")
	var resources_before_upgrade: Dictionary = (world.call("get_player_resources", PLAYER) as Dictionary).duplicate(true)
	upgrade_button.pressed.emit()
	await wait_physics_frames(2)
	assert_true(bool(tower.call("is_upgrading")), "upgrade started from tile")
	var cancel_upgrade_button: Button = menu.get_tile_button("cancel_upgrade")
	assert_not_null(cancel_upgrade_button, "cancel upgrade tile appears while upgrading")
	if cancel_upgrade_button == null:
		return
	var cancel_upgrade_tip: String = menu.get_tile_tooltip("cancel_upgrade")
	assert_true(cancel_upgrade_tip.contains("Cancel upgrade to Guard Tower") and cancel_upgrade_tip.contains("refund"), "cancel upgrade tooltip names target and refund (%s)" % cancel_upgrade_tip)
	cancel_upgrade_button.pressed.emit()
	await wait_physics_frames(2)
	assert_true(is_instance_valid(tower) and not bool(tower.call("is_upgrading")), "upgrade canceled from tile")
	assert_eq(tower.call("get_upgrade_target_id"), &"", "upgrade target cleared after cancel")
	assert_eq(world.call("get_player_resources", PLAYER), resources_before_upgrade, "upgrade cancel refunded paid cost")
	assert_true(hud.get_feedback_text().contains("Upgrade canceled: Guard Tower"), "upgrade cancel feedback shown (%s)" % hud.get_feedback_text())
	assert_true(hud.get_feedback_text().contains("refunded"), "upgrade feedback names refund")
	var refreshed_tower: Variant = world.call("get_building_by_id", tower_id)
	assert_not_null(refreshed_tower, "tower remains alive after cancel")
	if refreshed_tower != null:
		var refreshed_def: Variant = refreshed_tower.call("get_definition")
		assert_eq(StringName(str(refreshed_def.get("building_id"))), &"building.watchtower", "previous tier retained after cancel")
	assert_null(menu.get_tile_button("cancel_upgrade"), "cancel upgrade tile disappears after cancel")


class LifecycleFakeBridge extends DedicatedServerBridge:
	var commands: Array[Dictionary] = []

	func is_connected_client() -> bool:
		return true

	func is_server_side() -> bool:
		return false

	func request_skirmish_command(request: Dictionary) -> Error:
		commands.append(request.duplicate(true))
		return OK

	func request_skirmish_ack(_room_id: String, _seq: int) -> Error:
		return OK

	func request_skirmish_resync(_room_id: String) -> Error:
		return OK

	func request_set_ready(_ready: bool) -> Error:
		return OK

	func request_leave_room() -> Error:
		return OK

	func request_chat(_channel: StringName, _text: String) -> Error:
		return OK

	func request_chat_history() -> Error:
		return OK


func _network_room_state() -> Dictionary:
	var roster: MatchRoster = MatchRoster.create_lobby(1001, "Alpha", &"duel")
	roster.set_seed(4242)
	roster.set_player_kind(2, MatchRoster.KIND_HUMAN, 2002, "Beta")
	roster.apply_team_mode(&"two_teams")
	roster.set_slot_nation(1, &"nation.aurelith")
	roster.set_slot_nation(2, &"nation.ironvale")
	roster.set_slot_team(1, 1)
	roster.set_slot_team(2, 2)
	roster.resolve_names(4242)
	return {
		"room_id": "lifecycle-hud-room", "name": "Lifecycle HUD", "state": &"in_match",
		"max_players": 2, "mode": &"skirmish", "roster": roster.to_dict(),
		"match_options": {
			"fog_of_war_enabled": false, "fog_start_explored": true,
			"heroes_enabled": false, "territory_enabled": false,
			"starting_age_id": "age.outpost", "score_target": 600,
			"match_time_limit_seconds": 900, "auto_attack_enabled": false,
		},
		"players": [
			{"slot": 1, "name": "Alpha", "is_ai": false, "connected": true},
			{"slot": 2, "name": "Beta", "is_ai": false, "connected": true},
		],
	}


func _mount_network_match() -> Dictionary:
	var room_state: Dictionary = _network_room_state()
	NetworkSkirmishMatch.remember_handoff(room_state, 1, "")
	var packed: PackedScene = load("res://scenes/match/network_skirmish_match.tscn") as PackedScene
	var match_node: NetworkSkirmishMatch = packed.instantiate() as NetworkSkirmishMatch
	var old_bridge: Node = match_node.get_node("Bridge")
	match_node.remove_child(old_bridge)
	old_bridge.free()
	var fake := LifecycleFakeBridge.new()
	fake.name = "Bridge"
	match_node.add_child(fake)
	add_root_node(match_node)
	await wait_physics_frames(3)
	return {"match": match_node, "bridge": fake}


func _push_lifecycle_snapshot(match_node: NetworkSkirmishMatch) -> void:
	var entries: Array = [
		{"id": 10, "kind": &"building", "owner": 1, "def_id": &"building.town_center", "x": 0.0, "y": 0.0, "z": 0.0,
			"health": 800.0, "max_health": 800.0, "state": &"complete", "construction": 1.0},
		{"id": 11, "kind": &"building", "owner": 1, "def_id": &"building.resource_camp", "x": 6.0, "y": 0.0, "z": 0.0,
			"health": 400.0, "max_health": 400.0, "state": &"complete", "construction": 1.0},
		{"id": 12, "kind": &"building", "owner": 1, "def_id": &"building.barracks", "x": -6.0, "y": 0.0, "z": 0.0,
			"health": 520.0, "max_health": 520.0, "state": &"construction", "construction": 0.3},
		{"id": 13, "kind": &"unit", "owner": 1, "def_id": &"unit.worker", "x": 4.0, "y": 0.0, "z": 4.0,
			"health": 45.0, "max_health": 45.0, "state": &"idle", "construction": 1.0},
		{"id": 14, "kind": &"building", "owner": 1, "def_id": &"building.barracks", "x": 8.0, "y": 0.0, "z": 0.0,
			"health": 300.0, "max_health": 520.0, "state": &"complete", "construction": 1.0,
			"queue_count": 2, "queue_unit_id": &"unit.militia", "queue_progress": 0.2},
		{"id": 20, "kind": &"building", "owner": 2, "def_id": &"building.town_center", "x": 30.0, "y": 0.0, "z": 30.0,
			"health": 800.0, "max_health": 800.0, "state": &"complete", "construction": 1.0},
	]
	var players: Dictionary = {
		1: {"wood": 300, "stone": 100, "gold": 80, "food": 300, "age": &"age.outpost", "score": 0,
			"eliminated": false, "pop_used": 1, "pop_cap": 20, "age_advancing": false,
			"age_progress": 0.0, "age_remaining": 0.0, "research_id": AGRICULTURE,
			"research_progress": 0.4, "research_remaining": 9.6, "hero_level": 0, "hero_xp": 0,
			"hero_relic_id": &"", "researched_mask": 0},
		2: {"wood": 150, "stone": 80, "gold": 40, "food": 90, "age": &"age.outpost", "score": 0,
			"eliminated": false, "pop_used": 0, "pop_cap": 10, "age_advancing": false,
			"age_progress": 0.0, "age_remaining": 0.0, "research_id": &"",
			"research_progress": 0.0, "research_remaining": 0.0, "hero_level": 0, "hero_xp": 0,
			"hero_relic_id": &"", "researched_mask": 0},
	}
	match_node.get_skirmish_client().snapshot_accepted.emit({
		"kind": "skirmish", "seq": 1, "tick": 2, "elapsed": 4.0,
		"players": players, "entities": entries, "resources": [], "sites": [],
		"winner_player_id": 0, "winner_team_id": 0, "you_slot": 0,
	})


func _settle_frames() -> void:
	for _index: int in range(2):
		await get_scene_tree().process_frame
	await wait_physics_frames(2)
	await get_scene_tree().process_frame


func test_network_hud_lifecycle_tiles_send_validated_intents() -> void:
	var mounted: Dictionary = await _mount_network_match()
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var fake: LifecycleFakeBridge = mounted["bridge"] as LifecycleFakeBridge
	_push_lifecycle_snapshot(match_node)
	await wait_physics_frames(2)
	var hud: SkirmishHud = match_node.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var input: NetworkMatchInput = match_node.get_input()
	# Construction site cancel tile -> cancel_construction intent.
	input.select_ids([12])
	await _settle_frames()
	assert_eq(menu.get_context(), &"building_progress", "network own site uses build-progress context")
	var site_cancel: Button = menu.get_tile_button("cancel_construction")
	assert_not_null(site_cancel, "network HUD exposes cancel construction row")
	if site_cancel == null:
		return
	assert_true(menu.get_tile_tooltip("cancel_construction").contains("refund"), "network site cancel tooltip explains refund")
	site_cancel.pressed.emit()
	await _settle_frames()
	assert_true(not fake.commands.is_empty(), "network cancel construction command sent")
	if not fake.commands.is_empty():
		var cmd: Dictionary = fake.commands.back()
		assert_eq(cmd.get("action"), &"cancel_construction")
		assert_eq(int(cmd.get("building_entity_id", 0)), 12)
		assert_false(cmd.has("refund"), "client never sends refund outcome")
	# Worker repair tile -> repair intent with selected worker ids.
	input.select_ids([13])
	await _settle_frames()
	assert_eq(menu.get_context(), &"worker", "network worker selection opens worker context")
	menu.tab_selected.emit(&"worker")
	await _settle_frames()
	var repair_tile_id: String = "repair:14"
	var repair_button: Button = menu.get_tile_button(repair_tile_id)
	assert_not_null(repair_button, "network HUD exposes repair tile for damaged building")
	if repair_button == null:
		return
	assert_true(menu.get_tile_tooltip(repair_tile_id).contains("Repair Barracks"), "network repair tooltip names building")
	repair_button.pressed.emit()
	await _settle_frames()
	if not fake.commands.is_empty():
		var cmd: Dictionary = fake.commands.back()
		assert_eq(cmd.get("action"), &"repair")
		assert_eq(int(cmd.get("building_entity_id", 0)), 14)
		assert_eq(cmd.get("worker_ids"), [13] as Array[int], "repair intent carries selected own worker ids")
	# Production queue cancel tile -> cancel_production intent.
	input.select_ids([14])
	await _settle_frames()
	if menu.get_active_tab() != &"train" and menu.get_tab_ids().has(&"train"):
		menu.tab_selected.emit(&"train")
		await _settle_frames()
	var prod_cancel: Button = menu.get_tile_button("cancel_production")
	assert_not_null(prod_cancel, "network HUD exposes production cancel tile")
	if prod_cancel == null:
		return
	prod_cancel.pressed.emit()
	await _settle_frames()
	if not fake.commands.is_empty():
		var cmd: Dictionary = fake.commands.back()
		assert_eq(cmd.get("action"), &"cancel_production")
		assert_eq(int(cmd.get("building_entity_id", 0)), 14)
		assert_eq(int(cmd.get("index", 99)), -1, "cancel production defaults to last entry")
	# Active research cancel tile -> cancel_research intent.
	input.select_ids([11])
	await _settle_frames()
	if menu.get_active_tab() != &"research" and menu.get_tab_ids().has(&"research"):
		menu.tab_selected.emit(&"research")
		await _settle_frames()
	var research_cancel: Button = menu.get_tile_button("cancel_research")
	assert_not_null(research_cancel, "network HUD exposes active research cancel tile")
	if research_cancel != null:
		research_cancel.pressed.emit()
		await _settle_frames()
		if not fake.commands.is_empty():
			var cmd: Dictionary = fake.commands.back()
			assert_eq(cmd.get("action"), &"cancel_research")
			assert_eq(cmd.get("tech_id"), AGRICULTURE)
	assert_eq(fake.commands.size(), 4, "one validated command per lifecycle tile press")
