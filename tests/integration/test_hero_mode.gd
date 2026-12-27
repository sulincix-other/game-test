extends "res://tests/framework/test_case.gd"
## Headless integration tests for hero mode in the real Skirmish match scene:
## nation hero spawn, T toggle + camera switch + RTS input lockdown, WASD
## movement relative to the hero camera, mouse look, LMB strike, hero death
## auto-exit with respawn countdown, pause-menu interaction and overlay text.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


## Minimal duck-typed Town Center recall world for overlay-only notice tests.
class RecallStubWorld extends Node:
	var fallen: bool = true
	var can_recall: Dictionary = {}
	var recall_cost: Dictionary = {}
	var definition: HeroDefinition = null

	func is_heroes_enabled() -> bool:
		return true

	func get_hero_unit(_player_id: int) -> SkirmishUnitEntity:
		return null

	func get_player_hero_definition(_player_id: int) -> HeroDefinition:
		return definition

	func has_fallen_hero(_player_id: int) -> bool:
		return fallen

	func can_recall_hero(_player_id: int) -> Dictionary:
		return can_recall

	func get_hero_recall_cost(_player_id: int) -> Dictionary:
		return recall_cost


## World without the recall API (old timer-only rescue path).
class LegacyRespawnStubWorld extends Node:
	var remaining: float = 12.5
	var definition: HeroDefinition = null

	func is_heroes_enabled() -> bool:
		return true

	func get_hero_unit(_player_id: int) -> SkirmishUnitEntity:
		return null

	func get_player_hero_definition(_player_id: int) -> HeroDefinition:
		return definition

	func get_hero_respawn_remaining(_player_id: int) -> float:
		return remaining


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	Input.action_release("camera_pan_up")
	Input.action_release("camera_pan_down")
	Input.action_release("camera_pan_left")
	Input.action_release("camera_pan_right")
	Input.action_release("hero_sprint")
	Input.action_release("hero_ranged_aim")
	Input.action_release("hero_attack")
	EventBus.reset()


func _spawn_match(player_nation: StringName = &"nation.aurelith", enemy_nation: StringName = &"nation.ironvale") -> SkirmishMatch:
	MatchSetupState.reset()
	if player_nation != &"" and enemy_nation != &"":
		MatchSetupState.configure(player_nation, enemy_nation)
		MatchSetupState.resolve_and_store(4242)
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Node3D = match_scene.get_world()
	if world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	return match_scene


func _advance(world: Node, seconds: float, step: float = 0.05) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not bool(world.call("is_match_over")):
		var slice: float = minf(step, remaining)
		world.call("advance", slice)
		remaining -= slice


func _find_empty_spot(world: Node, hero: SkirmishUnitEntity) -> Vector3:
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	var obstacles: Array[Vector3] = []
	for node: Variant in world.call("get_resource_nodes"):
		var node_entity: Node3D = node as Node3D
		if node_entity != null:
			obstacles.append(node_entity.global_position)
	for building: Variant in world.call("get_buildings", PLAYER):
		obstacles.append((building as Node3D).global_position)
	for building: Variant in world.call("get_buildings", ENEMY):
		obstacles.append((building as Node3D).global_position)
	for unit: Variant in world.call("get_units", PLAYER):
		if not is_same(unit, hero):
			obstacles.append((unit as Node3D).global_position)
	for unit: Variant in world.call("get_units", ENEMY):
		obstacles.append((unit as Node3D).global_position)
	var best := hero.global_position
	var best_clearance: float = -1.0
	# Keep the hero away from the playable rim so the camera boom is not clamped.
	var inset: float = minf(10.0, minf(bounds.size.x, bounds.size.y) * 0.25)
	var x: float = bounds.position.x + inset
	while x <= bounds.end.x - inset:
		var z: float = bounds.position.y + inset
		while z <= bounds.end.y - inset:
			var nearest: float = INF
			for obstacle: Vector3 in obstacles:
				nearest = minf(nearest, Vector2(x - obstacle.x, z - obstacle.z).length())
			if nearest > best_clearance:
				best_clearance = nearest
				best = Vector3(x, hero.global_position.y, z)
			z += 2.5
		x += 2.5
	return best


func _action_event(action: StringName, pressed: bool = true) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func _has_visible_overlay_text(overlay: HeroModeOverlay, needle: String) -> bool:
	for node: Node in overlay.find_children("*", "Label", true, false):
		var label: Label = node as Label
		if label != null and label.is_visible_in_tree() and label.text.contains(needle):
			return true
	return false


## Tops up the player's wallet through the world's ResourceInventory so a paid
## Town Center recall is affordable in tests.
func _grant_resources(world: Node, player_id: int, amounts: Dictionary) -> void:
	var economies: Variant = world.get("_economies")
	if not (economies is Dictionary):
		return
	var inventory: ResourceInventory = (economies as Dictionary).get(player_id) as ResourceInventory
	if inventory == null:
		return
	for key: Variant in amounts.keys():
		var amount: int = roundi(float(amounts[key]))
		if amount > 0:
			inventory.add(StringName(String(key)), amount)


func test_match_spawns_nation_heroes_without_hero_mode_hint_chip() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	assert_true(bool(world.call("is_heroes_enabled")), "skirmish match requests nation heroes")
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero, "player hero spawned at start")
	if hero == null:
		return
	assert_eq(hero.get_display_name(), "Aurelith Dawnmarshal")
	var enemy_hero: SkirmishUnitEntity = world.call("get_hero_unit", ENEMY) as SkirmishUnitEntity
	assert_not_null(enemy_hero, "enemy nation hero also spawned")
	if enemy_hero != null:
		assert_eq(enemy_hero.get_display_name(), "Ironvale Warden")
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	assert_not_null(controller)
	assert_not_null(overlay)
	if controller == null or overlay == null:
		return
	await get_scene_tree().process_frame
	assert_false(controller.is_hero_mode_active(), "hero mode starts off; RTS view is active")
	assert_true(match_scene.get_camera_rig().get_camera().current, "RTS camera is current by default")
	assert_false(overlay.is_hero_hud_visible(), "third-person HUD hidden in RTS mode")
	assert_true(overlay.find_child("HeroModeHint", true, false) == null, "bottom-centre HeroModeHint chip is not created")
	assert_true(overlay.find_child("RespawnNotice", true, false) != null, "respawn notice node stays for hero death")
	assert_false(overlay.is_respawn_notice_visible(), "no bottom-centre notice while the hero is alive")
	assert_eq(overlay.get_respawn_notice_text(), "")
	assert_false(_has_visible_overlay_text(overlay, "Hero Mode"), "RTS view shows no 'Hero Mode' chip")
	assert_false(_has_visible_overlay_text(overlay, "T — "), "RTS view shows no T-key hint chip")


func _expected_health_text(hero: SkirmishUnitEntity) -> String:
	if hero == null:
		return ""
	return "%d / %d" % [int(ceil(hero.get_health())), int(round(hero.get_max_health()))]


func test_toggle_switches_camera_and_locks_rts_commands() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var input_controller: SkirmishInputController = match_scene.get_input_controller()
	var world: Node = match_scene.get_world()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(controller)
	if controller == null or overlay == null:
		return
	assert_true(controller.toggle_hero_mode(), "T enters hero mode")
	assert_true(controller.is_hero_mode_active())
	assert_true(controller.get_camera().current, "hero camera becomes current")
	assert_false(rig.get_camera().current, "RTS camera deactivated")
	assert_false(rig.is_processing(), "RTS rig paused while hero mode is active")
	assert_false(input_controller.are_commands_enabled(), "RTS click/order input locked in hero mode")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(overlay.is_hero_hud_visible(), "hero HUD visible in third person")
	assert_false(overlay.is_respawn_notice_visible(), "no respawn notice while the hero is alive")
	assert_false(_has_visible_overlay_text(overlay, "Hero Mode"), "hero HUD shows no 'Hero Mode' chip")
	assert_eq(overlay.get_hero_name_text(), "Aurelith Dawnmarshal")
	# Balance data owns max health; the HUD must mirror the live hero values.
	assert_eq(overlay.get_health_text(), _expected_health_text(hero))
	assert_true(overlay.get_controls_text().contains("WASD"), "controls line lists movement")
	assert_true(overlay.get_controls_text().contains("RMB Aim"), "controls line lists ranged aim")
	assert_true(overlay.get_controls_text().contains("LMB Shoot"), "controls line lists ranged fire")
	assert_true(overlay.get_controls_text().contains("T Back to RTS"))
	var hero_def: HeroDefinition = world.call("get_player_hero_definition", PLAYER) as HeroDefinition
	assert_not_null(hero_def, "hero definition resolves for the ranged status line")
	if hero_def != null and hero_def.has_ranged_attack():
		assert_eq(
			overlay.get_ranged_status_text(),
			"Range %d m · %s · Ready" % [roundi(hero_def.ranged_range), String(SkirmishHeroRangedRules.resolve_projectile_kind(hero_def))],
			"ranged status shows range, projectile kind and Ready"
		)
	assert_false(overlay.is_ranged_aim_active())
	assert_false(overlay.is_aim_chip_visible(), "aim chip hidden until RMB is held")

	assert_false(controller.toggle_hero_mode(), "T again returns to RTS")
	assert_false(controller.is_hero_mode_active())
	assert_true(rig.get_camera().current, "RTS camera restored")
	assert_true(controller.get_camera() == null or not controller.get_camera().current)
	assert_true(rig.is_processing(), "RTS rig processing restored")
	assert_true(input_controller.are_commands_enabled(), "RTS commands re-enabled")
	await get_scene_tree().process_frame
	assert_false(overlay.is_hero_hud_visible())
	assert_false(overlay.is_respawn_notice_visible(), "returning to RTS shows no bottom-centre chip")
	assert_false(_has_visible_overlay_text(overlay, "Hero Mode"), "returning to RTS does not restore a 'Hero Mode' chip")
	assert_eq(overlay.get_ranged_status_text(), "", "ranged status hides with the hero HUD")

	# Toggle event through _unhandled_input, Esc cancels hero mode without pausing.
	controller._unhandled_input(_action_event(&"toggle_hero_mode", true))
	assert_true(controller.is_hero_mode_active(), "toggle action event enters hero mode")
	match_scene._unhandled_input(_action_event(&"cancel_action", true))
	assert_false(controller.is_hero_mode_active(), "Esc exits hero mode")
	assert_false(match_scene.is_pause_menu_open(), "Esc in hero mode does not open the pause menu")
	assert_true(rig.get_camera().current)


func test_wasd_moves_hero_relative_to_camera_and_look_turns_camera() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	assert_not_null(controller)
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero)
	if controller == null or hero == null:
		return
	assert_true(controller.enter_hero_mode())
	var start: Vector3 = hero.global_position
	Input.action_press("camera_pan_up")
	await wait_physics_frames(10)
	Input.action_release("camera_pan_up")
	await wait_physics_frames(2)
	var moved: Vector3 = hero.global_position - start
	moved.y = 0.0
	assert_greater(moved.length(), 0.25, "holding W moves the hero")
	var forward: Vector3 = SkirmishHeroRules.get_forward_from_yaw(controller.get_yaw_radians())
	assert_greater(moved.normalized().dot(forward), 0.95, "W moves along the hero camera's forward direction")
	assert_false(hero.is_moving(), "releasing W stops the walk")

	# Mouse look turns the camera; W then follows the new forward direction.
	var yaw_before: float = controller.get_yaw_radians()
	controller.apply_look_delta(Vector2(-300.0, -40.0))
	assert_true(absf(wrapf(controller.get_yaw_radians() - yaw_before, -PI, PI)) > 0.3, "mouse X turns camera yaw")
	await get_scene_tree().process_frame
	var turned_forward: Vector3 = SkirmishHeroRules.get_forward_from_yaw(controller.get_yaw_radians())
	var second_start: Vector3 = hero.global_position
	Input.action_press("camera_pan_up")
	Input.action_press("hero_sprint")
	await wait_physics_frames(10)
	Input.action_release("hero_sprint")
	Input.action_release("camera_pan_up")
	await wait_physics_frames(2)
	var turned_move: Vector3 = hero.global_position - second_start
	turned_move.y = 0.0
	assert_greater(turned_move.length(), 0.3, "W moves after turning the camera")
	assert_greater(turned_move.normalized().dot(turned_forward), 0.9, "movement follows the turned camera")
	# Sprint covers more distance than a normal walk over the same frame count.
	assert_greater(turned_move.length(), moved.length() * 1.2, "sprint step is longer than walk")
	assert_true(controller.toggle_hero_mode() == false, "back to RTS")


func test_perform_attack_strikes_target_in_aim_cone_and_toasts_on_miss() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	assert_not_null(controller)
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero)
	if controller == null or hero == null or overlay == null:
		return
	hero.global_position = _find_empty_spot(world, hero)
	world.call("snap_unit_to_ground", hero)
	# World physics is paused in this suite: sync fog grids after the scripted
	# teleport so the scripted enemy ahead counts as visible to the hero.
	if world.has_method("_update_visibility"):
		world.call("_update_visibility")
	assert_true(controller.enter_hero_mode())
	await get_scene_tree().process_frame
	assert_eq(controller.perform_attack(), 0, "no target in reach returns 0")
	await get_scene_tree().process_frame
	assert_true(overlay.is_toast_visible(), "miss shows a transient toast")
	assert_eq(overlay.get_toast_text(), "No enemy in reach.")
	var forward: Vector3 = SkirmishHeroRules.get_forward_from_yaw(controller.get_yaw_radians())
	var enemy: SkirmishUnitEntity = world.call("_spawn_unit", ENEMY, &"unit.worker", hero.global_position + forward * 1.6) as SkirmishUnitEntity
	assert_not_null(enemy)
	if enemy == null:
		return
	if world.has_method("_update_visibility"):
		world.call("_update_visibility")
	var enemy_id: int = enemy.entity_id
	var health_before: float = enemy.get_health()
	assert_eq(controller.perform_attack(), enemy_id, "LMB strike picks the enemy ahead")
	_advance(world, 1.4)
	assert_true(world.call("get_unit_by_id", enemy_id) == null or enemy.get_health() < health_before, "hero strike damages through the world attack tick")
	controller.exit_hero_mode(&"toggle")


func test_hero_death_exits_hero_mode_and_shows_recall_notice() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	assert_not_null(controller)
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero)
	if controller == null or hero == null or overlay == null:
		return
	assert_true(controller.enter_hero_mode())
	world.call("_apply_damage_to_entity", hero, 100000.0)
	await wait_physics_frames(3)
	assert_false(controller.is_hero_mode_active(), "hero death drops back to RTS view")
	assert_true(rig.get_camera().current, "RTS camera restored after hero death")
	await get_scene_tree().process_frame
	assert_false(overlay.is_hero_hud_visible())
	assert_true(overlay.is_respawn_notice_visible(), "Town Center recall notice visible while hero is fallen")
	var notice: String = overlay.get_respawn_notice_text()
	assert_true(notice.contains("Aurelith Dawnmarshal has fallen"), "notice names the fallen hero")
	assert_true(notice.contains("Town Center"), "notice points at the Town Center recall")
	assert_false(notice.contains("returning in"), "old automatic-respawn countdown is never shown")
	assert_false(notice.contains("has returned"), "free auto-respawn message is never shown")
	assert_false(_has_visible_overlay_text(overlay, "Hero Mode"), "death notice does not show the removed hint chip")
	assert_false(controller.enter_hero_mode(), "cannot enter hero mode while hero is dead")
	assert_false(controller.toggle_hero_mode(), "T is also blocked while the hero is dead")
	var recall_api: bool = world.has_method("has_fallen_hero") and world.has_method("can_recall_hero") and world.has_method("request_recall_hero")
	if not recall_api:
		# Transitional world (old timer still present): the notice must already be
		# the recall text, and it hides again when the hero returns.
		_advance(world, SkirmishHeroRules.HERO_RESPAWN_SECONDS + 0.5, 0.2)
		await get_scene_tree().process_frame
		var legacy_returned: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
		assert_not_null(legacy_returned, "hero returned through the legacy world timer")
		assert_false(overlay.is_respawn_notice_visible(), "recall notice hides once the hero is back")
		assert_eq(overlay.get_respawn_notice_text(), "")
		assert_false(_has_visible_overlay_text(overlay, "Hero Mode"), "respawned RTS view shows no 'Hero Mode' chip")
		assert_true(controller.enter_hero_mode(), "hero mode works again after the hero returns")
		await get_scene_tree().process_frame
		await get_scene_tree().process_frame
		assert_true(overlay.is_hero_hud_visible())
		assert_eq(overlay.get_health_text(), _expected_health_text(legacy_returned))
		controller.exit_hero_mode(&"toggle")
		return
	# Paid Town Center recall world: no automatic respawn, notice persists.
	_advance(world, SkirmishHeroRules.HERO_RESPAWN_SECONDS + 8.0, 0.2)
	await get_scene_tree().process_frame
	assert_true(world.call("get_hero_unit", PLAYER) == null, "fallen hero does not auto-respawn after the old timer")
	assert_true(overlay.is_respawn_notice_visible(), "recall notice persists until the hero is recalled")
	var cost_raw: Variant = world.call("get_hero_recall_cost", PLAYER)
	var cost: Dictionary = cost_raw as Dictionary if cost_raw is Dictionary else {}
	_grant_resources(world, PLAYER, cost)
	var recall_raw: Variant = world.call("request_recall_hero", PLAYER)
	var recall: Dictionary = recall_raw as Dictionary if recall_raw is Dictionary else {}
	assert_true(bool(recall.get("ok", false)), "Town Center recall succeeds once the cost is paid: %s" % var_to_str(recall))
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	var returned: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(returned, "recalled hero spawned at the Town Center")
	assert_false(overlay.is_respawn_notice_visible(), "recall notice hides after a successful recall")
	assert_eq(overlay.get_respawn_notice_text(), "")
	assert_false(_has_visible_overlay_text(overlay, "Hero Mode"), "RTS view after recall shows no 'Hero Mode' chip")
	assert_true(controller.enter_hero_mode(), "hero mode works again after paid recall")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(overlay.is_hero_hud_visible())
	assert_eq(overlay.get_hero_name_text(), "Aurelith Dawnmarshal")
	assert_eq(overlay.get_health_text(), _expected_health_text(returned))
	# Controls work on the recalled hero.
	var start: Vector3 = returned.global_position
	Input.action_press("camera_pan_up")
	await wait_physics_frames(10)
	Input.action_release("camera_pan_up")
	await wait_physics_frames(2)
	var moved: Vector3 = returned.global_position - start
	moved.y = 0.0
	assert_greater(moved.length(), 0.25, "recalled hero moves with W after re-entering hero mode")
	controller.exit_hero_mode(&"toggle")


func test_recall_notice_text_variants_with_cost_and_town_center_states() -> void:
	var overlay := HeroModeOverlay.new()
	add_root_node(overlay)
	var stub := RecallStubWorld.new()
	add_root_node(stub)
	var definition := HeroDefinition.new()
	definition.display_name = "Aurelith Dawnmarshal"
	stub.definition = definition
	stub.fallen = true
	stub.recall_cost = {"gold": 150, "food": 100}
	stub.can_recall = {
		"ok": true, "reason": &"", "cost": {"gold": 150, "food": 100}, "missing": {},
		"hero_id": &"hero.aurelith_dawnmarshal", "hero_name": "Aurelith Dawnmarshal", "town_center_id": 7,
	}
	overlay.configure(stub, null, PLAYER)
	await get_scene_tree().process_frame
	assert_true(overlay.is_respawn_notice_visible(), "recall notice visible while hero is fallen")
	assert_eq(overlay.get_respawn_notice_text(),
		"Aurelith Dawnmarshal has fallen — recall at the Town Center (150 gold, 100 food)")
	assert_false(overlay.get_respawn_notice_text().contains("returning in"), "no countdown wording")

	# Zero/negative amounts are omitted from the compact cost.
	stub.can_recall = {
		"ok": true, "reason": &"", "cost": {"gold": 150, "food": 0, "wood": -5}, "missing": {},
		"hero_name": "Aurelith Dawnmarshal",
	}
	overlay.refresh_now()
	assert_eq(overlay.get_respawn_notice_text(),
		"Aurelith Dawnmarshal has fallen — recall at the Town Center (150 gold)")

	# Missing Town Center: prompt to build one, no cost line.
	stub.can_recall = {
		"ok": false, "reason": &"town_center_required", "cost": {"gold": 150, "food": 100}, "missing": {},
		"hero_name": "Aurelith Dawnmarshal",
	}
	overlay.refresh_now()
	assert_eq(overlay.get_respawn_notice_text(),
		"Aurelith Dawnmarshal has fallen — build a Town Center to recall")

	# Not enough resources: keep the cost and name the shortfall.
	stub.can_recall = {
		"ok": false, "reason": &"not_enough_resources", "cost": {"gold": 150, "food": 100},
		"missing": {"gold": 50}, "hero_name": "Aurelith Dawnmarshal",
	}
	overlay.refresh_now()
	assert_eq(overlay.get_respawn_notice_text(),
		"Aurelith Dawnmarshal has fallen — recall at the Town Center (150 gold, 100 food) — need 50 gold")

	stub.can_recall = {
		"ok": false, "reason": &"not_enough_resources", "cost": {"gold": 150, "food": 100},
		"missing": {"gold": 50, "food": 25}, "hero_name": "Aurelith Dawnmarshal",
	}
	overlay.refresh_now()
	assert_eq(overlay.get_respawn_notice_text(),
		"Aurelith Dawnmarshal has fallen — recall at the Town Center (150 gold, 100 food) — need 50 gold, 25 food")

	# Empty missing dict while the reason still reports insufficient funds.
	stub.can_recall = {
		"ok": false, "reason": &"not_enough_resources", "cost": {"gold": 150, "food": 100},
		"missing": {}, "hero_name": "Aurelith Dawnmarshal",
	}
	overlay.refresh_now()
	assert_true(overlay.get_respawn_notice_text().ends_with("— not enough resources"),
		"insufficient funds without a shortfall list falls back to plain wording")

	# Cost only via get_hero_recall_cost when can_recall_hero omits cost.
	stub.can_recall = {"ok": true, "reason": &"", "hero_name": "Aurelith Dawnmarshal"}
	stub.recall_cost = {"gold": 75}
	overlay.refresh_now()
	assert_eq(overlay.get_respawn_notice_text(),
		"Aurelith Dawnmarshal has fallen — recall at the Town Center (75 gold)")

	# Name falls back to the hero definition, then to the last known name.
	stub.can_recall = {"ok": true, "reason": &"", "cost": {"food": 40}}
	overlay.refresh_now()
	stub.definition = null
	overlay.refresh_now()
	assert_eq(overlay.get_respawn_notice_text(),
		"Aurelith Dawnmarshal has fallen — recall at the Town Center (40 food)")

	# Recall succeeds (hero_spawned): notice hides.
	stub.fallen = false
	stub.can_recall = {"ok": false, "reason": &"hero_alive", "cost": {"food": 40}}
	overlay.refresh_now()
	assert_false(overlay.is_respawn_notice_visible(), "notice hides once the hero is back")
	assert_eq(overlay.get_respawn_notice_text(), "")

	# A stale hero_alive/no_fallen_hero answer never shows the notice.
	stub.fallen = true
	stub.can_recall = {"ok": false, "reason": &"no_fallen_hero"}
	overlay.refresh_now()
	assert_false(overlay.is_respawn_notice_visible(), "no notice when the world reports no fallen hero")


func test_recall_notice_degrades_to_plain_text_without_recall_api() -> void:
	var overlay := HeroModeOverlay.new()
	add_root_node(overlay)
	var stub := LegacyRespawnStubWorld.new()
	add_root_node(stub)
	var definition := HeroDefinition.new()
	definition.display_name = "Aurelith Dawnmarshal"
	stub.definition = definition
	overlay.configure(stub, null, PLAYER)
	await get_scene_tree().process_frame
	assert_true(overlay.is_respawn_notice_visible(), "fallback recall notice visible while the hero is dead")
	assert_eq(overlay.get_respawn_notice_text(),
		"Aurelith Dawnmarshal has fallen — recall at the Town Center",
		"plain recall text without cost when the recall API is absent")
	assert_false(overlay.get_respawn_notice_text().contains("returning in"), "never shows the old countdown")
	stub.remaining = 0.0
	overlay.refresh_now()
	assert_false(overlay.is_respawn_notice_visible(), "fallback notice hides when the hero is back")


func test_pause_menu_exits_hero_mode_and_restores_rts() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	assert_not_null(controller)
	if controller == null:
		return
	assert_true(controller.enter_hero_mode())
	match_scene.open_pause_menu()
	assert_true(match_scene.is_pause_menu_open())
	assert_false(controller.is_hero_mode_active(), "opening the pause menu leaves hero mode")
	assert_true(rig.get_camera().current)
	assert_false(controller.toggle_hero_mode(), "hero mode cannot start while paused")
	match_scene.close_pause_menu()
	assert_false(match_scene.is_pause_menu_open())
	assert_true(controller.toggle_hero_mode(), "controls re-enable after closing the pause menu")
	controller.exit_hero_mode(&"toggle")


func test_ranged_aim_reticle_chip_and_lmb_routes_to_ranged_fire() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	assert_not_null(controller)
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero)
	if controller == null or hero == null or overlay == null:
		return
	var definition: HeroDefinition = world.call("get_player_hero_definition", PLAYER) as HeroDefinition
	assert_not_null(definition)
	if definition == null or not definition.has_ranged_attack():
		return
	hero.global_position = _find_empty_spot(world, hero)
	world.call("snap_unit_to_ground", hero)
	if world.has_method("_update_visibility"):
		world.call("_update_visibility")
	assert_true(controller.enter_hero_mode())
	await get_scene_tree().process_frame

	Input.action_press("hero_ranged_aim")
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	assert_true(controller.is_ranged_aiming(), "holding RMB enters ranged aim")
	assert_true(overlay.is_ranged_aim_active(), "overlay reticle switches to ranged aim")
	assert_true(overlay.is_aim_chip_visible(), "aim chip appears while aiming")
	assert_eq(overlay.get_aim_chip_text(), "Aim: RMB  ·  Shoot: LMB")

	# LMB while aiming routes to the authoritative ranged request, not melee.
	var fired: Array[Dictionary] = []
	controller.ranged_shot_fired.connect(func(result: Dictionary) -> void: fired.append(result))
	var attacks: Array[int] = []
	controller.attack_performed.connect(func(target_id: int) -> void: attacks.append(target_id))
	controller._unhandled_input(_action_event(&"hero_attack", true))
	assert_eq(fired.size(), 1, "LMB while aiming requests a ranged shot")
	assert_eq(attacks.size(), 1, "ranged fire reports attack_performed for the overlay")
	if fired.size() == 1:
		assert_true(bool(fired[0].get("ok", false)), "ranged request accepted by the world service")
	var service: HeroRangedAttackService = world.call("get_hero_ranged_service") as HeroRangedAttackService
	assert_not_null(service, "world exposes the ranged service")
	if service == null:
		return
	var remaining: float = service.get_cooldown_remaining(hero.entity_id)
	assert_true(remaining > 0.0, "ranged shot starts the authoritative cooldown")
	overlay.refresh_now()
	assert_true(overlay.get_ranged_status_text().contains("Reloading"), "status shows reloading during cooldown")
	assert_true(overlay.get_ranged_status_text().contains("Range %d m" % roundi(definition.ranged_range)))

	# Firing again during cooldown is rejected with a feedback toast.
	var rejected: Dictionary = controller.perform_ranged_attack()
	assert_false(bool(rejected.get("ok", true)), "cooldown rejects a second shot")
	assert_eq(rejected.get("reason", &""), SkirmishHeroRangedRules.REASON_COOLDOWN)
	assert_true(overlay.is_toast_visible(), "cooldown refusal shows a toast")
	assert_eq(overlay.get_toast_text(), "Ranged attack recharging (%.1fs)." % service.get_cooldown_remaining(hero.entity_id))

	Input.action_release("hero_ranged_aim")
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	assert_false(controller.is_ranged_aiming(), "releasing RMB leaves ranged aim")
	assert_false(overlay.is_ranged_aim_active(), "overlay reticle reverts on release")
	assert_false(overlay.is_aim_chip_visible(), "aim chip hides on release")
	controller.exit_hero_mode(&"toggle")


func test_ranged_shot_hit_and_miss_feedback_with_wired_fx() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	var fx: HeroRangedProjectileFx = match_scene.get_hero_ranged_fx()
	assert_not_null(controller)
	assert_not_null(fx, "match wires the pooled hero ranged FX node")
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero)
	if controller == null or hero == null or overlay == null or fx == null:
		return
	fx.set_auto_process(false)
	assert_true(fx.is_bound_to_service(), "ranged FX binds the world service")
	var definition: HeroDefinition = world.call("get_player_hero_definition", PLAYER) as HeroDefinition
	var service: HeroRangedAttackService = world.call("get_hero_ranged_service") as HeroRangedAttackService
	assert_not_null(definition)
	assert_not_null(service)
	if definition == null or service == null:
		return
	assert_eq(fx.get_pool_size(SkirmishHeroRangedRules.resolve_projectile_kind(definition)), 4, "projectile pool built for the hero kind")
	hero.global_position = _find_empty_spot(world, hero)
	world.call("snap_unit_to_ground", hero)
	if world.has_method("_update_visibility"):
		world.call("_update_visibility")
	assert_true(controller.enter_hero_mode())
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(overlay.get_hero_name_text(), hero.get_display_name())
	await get_scene_tree().process_frame

	var forward: Vector3 = SkirmishHeroRules.get_forward_from_yaw(controller.get_yaw_radians())
	var enemy: SkirmishUnitEntity = world.call("_spawn_unit", ENEMY, &"unit.worker", hero.global_position + forward * 6.0) as SkirmishUnitEntity
	assert_not_null(enemy)
	if enemy == null:
		return
	if world.has_method("_update_visibility"):
		world.call("_update_visibility")
	var enemy_id: int = enemy.entity_id
	var health_before: float = enemy.get_health()
	var resolved: Array[Dictionary] = []
	service.shot_resolved.connect(func(shot: Dictionary) -> void: resolved.append(shot))

	var result: Dictionary = controller.perform_ranged_attack()
	assert_true(bool(result.get("ok", false)), "ranged shot fires")
	assert_eq(int(result.get("target_entity_id", 0)), enemy_id, "aim-cone target picked by the service")
	assert_eq(fx.get_active_projectile_count(), 1, "pooled projectile FX starts flying on shot_fired")
	overlay.refresh_now()
	assert_true(overlay.get_ranged_status_text().contains("Reloading"))
	_advance(world, float(result.get("travel_time", 0.2)) + 0.05, 0.02)
	assert_eq(resolved.size(), 1, "ranged shot resolves after its travel time")
	assert_true(bool(resolved[0].get("hit", false)), "shot hit the enemy in the aim cone")
	assert_true(enemy.get_health() < health_before or world.call("get_unit_by_id", enemy_id) == null, "hit damages through the world pipeline")
	assert_eq(overlay.get_toast_text(), "Hit for %d" % roundi(float(resolved[0].get("applied_damage", 0.0))), "hit toast reports applied damage")
	assert_true(overlay.is_attack_flash_active(), "hit flashes the crosshair gold")
	fx.advance(float(result.get("travel_time", 0.2)) + 0.05)
	assert_eq(fx.get_active_projectile_count(), 0, "FX lands and pools the projectile")
	# Cooldown ticks out, then turn around and fire into empty space -> miss.
	_advance(world, definition.ranged_interval + 0.2, 0.05)
	overlay.refresh_now()
	assert_true(overlay.get_ranged_status_text().contains("Ready"), "cooldown elapses after the interval")
	controller.apply_look_delta(Vector2(-PI / HeroThirdPersonController.MOUSE_SENSITIVITY, 0.0))
	await get_scene_tree().process_frame
	var miss: Dictionary = controller.perform_ranged_attack()
	assert_true(bool(miss.get("ok", false)), "skill shot with no target is still accepted")
	assert_eq(int(miss.get("target_entity_id", 0)), 0, "no hostile in the reversed aim cone")
	_advance(world, float(miss.get("travel_time", 0.5)) + 0.05, 0.02)
	assert_eq(resolved.size(), 2, "miss shot resolves")
	assert_false(bool(resolved[1].get("hit", true)), "miss resolves as a miss")
	assert_eq(overlay.get_toast_text(), "Missed.", "miss shows a muted toast")
	assert_true(overlay.is_attack_flash_active(), "miss flashes the crosshair muted")
	# Miss throttle: let the flash fade (toast stays, cooldown still active), then
	# resolve a second quick miss inside the 0.6 s throttle window.
	overlay._process(0.5)
	assert_false(overlay.is_attack_flash_active(), "miss flash fades quickly")
	assert_true(overlay.is_toast_visible(), "miss toast outlives the flash")
	_advance(world, definition.ranged_interval + 0.2, 0.05)
	var miss2: Dictionary = controller.perform_ranged_attack()
	assert_true(bool(miss2.get("ok", false)), "second miss shot fires")
	_advance(world, float(miss2.get("travel_time", 0.5)) + 0.05, 0.02)
	assert_eq(resolved.size(), 3, "second miss resolves")
	assert_false(bool(resolved[2].get("hit", true)), "second shot is also a miss")
	assert_eq(int(miss2.get("target_entity_id", -1)), 0)
	assert_false(overlay.is_attack_flash_active(), "throttled miss does not restart the flash")
	# After the throttle window expires the next miss flashes again.
	overlay._process(0.7)
	_advance(world, definition.ranged_interval + 0.2, 0.05)
	var miss3: Dictionary = controller.perform_ranged_attack()
	assert_true(bool(miss3.get("ok", false)), "third miss shot fires")
	_advance(world, float(miss3.get("travel_time", 0.5)) + 0.05, 0.02)
	assert_eq(resolved.size(), 4, "third miss resolves")
	assert_true(overlay.is_attack_flash_active(), "unthrottled miss flashes again")
	controller.exit_hero_mode(&"toggle")
