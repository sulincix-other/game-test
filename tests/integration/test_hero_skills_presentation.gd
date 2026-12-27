extends "res://tests/framework/test_case.gd"
## Headless integration tests for hero skill presentation in the real Skirmish
## match scene: skill input actions, 10 Hz skill bar + mounted chip in the hero
## overlay, controller slot requests (1-4), pooled skill VFX, and the warhorse
## mount presenter (rider lift, dismount restore, death/recall cleanup).

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


## Minimal duck-typed world for skill-input helper tests (records requests).
class SkillStubWorld extends Node:
	var entries: Array[Dictionary] = []
	var last_ability: StringName = &""
	var last_target: Vector3 = Vector3.ZERO
	var last_aim: Vector3 = Vector3.ZERO
	var request_count: int = 0
	var mounted: bool = false

	func get_hero_skills(_player_id: int) -> Array[Dictionary]:
		return entries

	func request_hero_skill(
		_player_id: int,
		ability_id: StringName,
		target_position: Vector3 = Vector3.ZERO,
		aim_direction: Vector3 = Vector3.ZERO
	) -> Dictionary:
		request_count += 1
		last_ability = ability_id
		last_target = target_position
		last_aim = aim_direction
		return {
			"ok": true,
			"reason": &"",
			"ability_id": ability_id,
			"cooldown_remaining": 1.0,
			"mounted": mounted,
		}

	func get_bounds() -> Rect2:
		return Rect2(-40.0, -40.0, 80.0, 80.0)

	func is_hero_mounted(_player_id: int) -> bool:
		return mounted


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	Input.action_release("camera_pan_up")
	Input.action_release("camera_pan_down")
	Input.action_release("hero_sprint")
	Input.action_release("hero_ranged_aim")
	EventBus.reset()


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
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


func _advance(world: Node, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not bool(world.call("is_match_over")):
		var slice: float = minf(step, remaining)
		world.call("advance", slice)
		remaining -= slice


func _action_event(action: StringName, pressed: bool = true) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func _display_name(ability_id: StringName) -> String:
	match ability_id:
		HeroSkillRules.ABILITY_WARHORSE:
			return "Warhorse"
		HeroSkillRules.ABILITY_MEND_ALLIES:
			return "Mend Allies"
		HeroSkillRules.ABILITY_CALL_RETINUE:
			return "Call Retinue"
		HeroSkillRules.ABILITY_DAWN_BENEDICTION:
			return "Dawn Benediction"
		HeroSkillRules.ABILITY_SANDSTORM:
			return "Sandstorm"
		HeroSkillRules.ABILITY_IRON_OATH:
			return "Iron Oath"
		HeroSkillRules.ABILITY_HAWKEYE_VOLLEY:
			return "Hawkeye Volley"
		_:
			return String(ability_id)


func _skill_entries(ids: Array[StringName]) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for ability_id: StringName in ids:
		entries.append({
			"ability_id": ability_id,
			"display_name": _display_name(ability_id),
			"kind": HeroSkillRules.SKILL_KIND_TOGGLE if ability_id == HeroSkillRules.ABILITY_WARHORSE else HeroSkillRules.SKILL_KIND_ACTIVE,
			"cooldown": 10.0,
			"cooldown_remaining": 0.0,
			"ready": true,
			"reason": HeroSkillRules.REASON_OK,
			"target_type": &"ground" if ability_id == HeroSkillRules.ABILITY_HAWKEYE_VOLLEY else &"self",
			"cast_range": 14.0 if ability_id == HeroSkillRules.ABILITY_HAWKEYE_VOLLEY else 0.0,
		})
	return entries


func test_skill_input_actions_slot_mapping_and_ground_aim() -> void:
	for action: StringName in HeroSkillInput.SLOT_ACTIONS:
		assert_true(InputMap.has_action(action), "%s action is defined" % String(action))
		assert_eq(HeroSkillInput.slot_for_action(action), HeroSkillInput.SLOT_ACTIONS.find(action))
	assert_true(InputMap.has_action(&"toggle_combat_log"), "combat log shortcut action exists")
	assert_eq(HeroSkillInput.slot_for_action(&"toggle_combat_log"), -1)
	assert_eq(HeroSkillInput.slot_for_event(_action_event(&"hero_skill_mend")), 1)
	assert_eq(HeroSkillInput.slot_for_event(_action_event(&"hero_skill_nation")), 3)
	for slot: int in range(HeroSkillInput.SLOT_ACTIONS.size()):
		var bound_codes: Array[int] = []
		for raw_event: InputEvent in InputMap.action_get_events(HeroSkillInput.SLOT_ACTIONS[slot]):
			if raw_event is InputEventKey:
				bound_codes.append((raw_event as InputEventKey).physical_keycode)
		assert_true(bound_codes.has(KEY_1 + slot), "%s is bound to key %d" % [String(HeroSkillInput.SLOT_ACTIONS[slot]), slot + 1])
	var log_codes: Array[int] = []
	for raw_log_event: InputEvent in InputMap.action_get_events(&"toggle_combat_log"):
		if raw_log_event is InputEventKey:
			log_codes.append((raw_log_event as InputEventKey).physical_keycode)
	assert_true(log_codes.has(KEY_L), "toggle_combat_log is bound to L")
	assert_eq(HeroSkillInput.slot_for_event(_action_event(&"hero_skill_mount", false)), -1)
	var echo_event := InputEventKey.new()
	echo_event.physical_keycode = KEY_1
	echo_event.pressed = true
	echo_event.echo = true
	assert_eq(HeroSkillInput.slot_for_event(echo_event), -1, "echo key repeats are ignored")
	# Ground-targeted skill aim: crosshair ray clamped to cast range and bounds.
	var stub: SkillStubWorld = SkillStubWorld.new()
	add_root_node(stub)
	var stub_ids: Array[StringName] = [HeroSkillRules.ABILITY_WARHORSE, HeroSkillRules.ABILITY_MEND_ALLIES, HeroSkillRules.ABILITY_CALL_RETINUE, HeroSkillRules.ABILITY_HAWKEYE_VOLLEY]
	stub.entries = _skill_entries(stub_ids)
	var hero: SkirmishUnitEntity = SkirmishUnitEntity.new()
	add_root_node(hero)
	hero.global_position = Vector3(0.0, 0.0, 0.0)
	hero.rotation = Vector3.ZERO
	var camera := Camera3D.new()
	add_root_node(camera)
	camera.global_position = Vector3(0.0, 8.0, -6.0)
	camera.look_at(Vector3(0.0, 0.0, 6.0), Vector3.UP)
	var forward := Vector3(0.0, 0.0, 1.0)
	var self_result: Dictionary = HeroSkillInput.request_slot(stub, PLAYER, hero, camera, forward, 0)
	assert_true(bool(self_result.get("ok", false)))
	assert_eq(stub.last_ability, HeroSkillRules.ABILITY_WARHORSE)
	assert_eq(stub.last_target, Vector3.ZERO, "self/area skills send no ground target")
	assert_eq(stub.last_aim, forward)
	var ground_result: Dictionary = HeroSkillInput.request_slot(stub, PLAYER, hero, camera, forward, 3)
	assert_true(bool(ground_result.get("ok", false)))
	assert_eq(stub.last_ability, HeroSkillRules.ABILITY_HAWKEYE_VOLLEY)
	assert_almost_eq(stub.last_target.z, 6.0, 0.15, "crosshair ground hit inside range is used as the target")
	assert_almost_eq(stub.last_target.x, 0.0, 0.05)
	camera.look_at(Vector3(0.0, 0.0, 24.0), Vector3.UP)
	HeroSkillInput.request_slot(stub, PLAYER, hero, camera, forward, 3)
	assert_almost_eq(stub.last_target.z, 14.0, 0.05, "crosshair hit beyond range clamps to cast range (14 m)")
	assert_almost_eq(stub.last_target.x, 0.0, 0.01)
	# Hero near the map edge aiming outward: target is clamped inside the bounds.
	hero.global_position = Vector3(0.0, 0.0, 38.0)
	var edge_target: Vector3 = HeroSkillInput.resolve_ground_aim(null, hero, forward, 14.0, stub.get_bounds())
	assert_less_equal(edge_target.z, 39.5, "ground aim stays inside the inset map bounds")
	assert_greater(edge_target.z, 38.0)
	# Fallback entries when the world lacks get_hero_skills.
	var legacy_world: Node = Node.new()
	add_root_node(legacy_world)
	var no_skills: Array[StringName] = HeroSkillInput.get_ability_ids(legacy_world, PLAYER, null)
	assert_eq(no_skills.size(), 0, "no world API and no hero yields no slots")
	assert_eq(HeroSkillInput.failure_message(HeroSkillRules.REASON_OUT_OF_RANGE), "Target is out of range.")
	assert_eq(HeroSkillInput.failure_message(HeroSkillRules.REASON_NO_TARGETS), "No valid targets in range.")
	assert_eq(HeroSkillInput.failure_message(HeroSkillRules.REASON_ON_COOLDOWN, 4.26), "Skill recharging (4.3s).")
	assert_true(HeroSkillInput.failure_message(HeroSkillRules.REASON_HERO_DEAD).contains("not available"))


func test_hero_skill_bar_lists_slots_and_states_without_world_api() -> void:
	var bar: HeroSkillBar = HeroSkillBar.new()
	add_root_node(bar)
	assert_false(bar.is_bar_visible(), "bar starts empty")
	var ids: Array[StringName] = HeroSkillRules.get_skill_ids_for_hero(&"hero.aurelith_dawnmarshal")
	assert_eq(ids.size(), 4, "nation hero has four slots")
	var entries: Array[Dictionary] = _skill_entries(ids)
	entries[1]["ready"] = false
	entries[1]["reason"] = HeroSkillRules.REASON_NO_TARGETS
	entries[2]["cooldown_remaining"] = 7.26
	entries[2]["ready"] = false
	bar.update_entries(entries, false)
	assert_true(bar.is_bar_visible())
	assert_eq(bar.get_ability_ids(), ids)
	assert_eq(bar.get_slot_key_text(0), "1")
	assert_eq(bar.get_slot_key_text(3), "4")
	assert_eq(bar.get_slot_name(0), "Warhorse")
	assert_eq(bar.get_slot_name(3), "Dawn Benediction")
	assert_true(bar.is_slot_ready(0))
	assert_eq(bar.get_slot_state_text(0), "Ready")
	assert_false(bar.is_slot_ready(1))
	assert_eq(bar.get_slot_state_text(1), "No targets")
	assert_false(bar.is_slot_ready(2))
	assert_eq(bar.get_slot_state_text(2), "7.3s", "cooldown counts down in the slot")
	assert_eq(bar.get_slot_state_text(3), "Ready")
	# Mounted: Warhorse flips to Dismount without changing the slot.
	bar.update_entries(entries, true)
	assert_eq(bar.get_slot_name(0), "Dismount")
	var two_ids: Array[StringName] = [ids[0], ids[3]]
	bar.update_entries(_skill_entries(two_ids), false)
	assert_eq(bar.get_ability_ids().size(), 2)
	assert_eq(bar.get_slot_name(1), "Dawn Benediction")
	assert_eq(bar.get_slot_name(2), "", "unused slot returns empty name")
	bar.update_entries([], false)
	assert_false(bar.is_bar_visible(), "empty entries hide the bar")


func test_hero_mode_skill_bar_mount_request_and_presenter() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	var presenter: HeroMountPresenter = match_scene.get_hero_mount_presenter()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(controller)
	assert_not_null(overlay)
	assert_not_null(presenter)
	assert_not_null(hero)
	if controller == null or overlay == null or presenter == null or hero == null:
		return
	overlay.refresh_now()
	assert_false(overlay.is_skill_bar_visible(), "skill bar hidden in RTS view")
	assert_true(controller.enter_hero_mode())
	await get_scene_tree().process_frame
	overlay.refresh_now()
	var ids: Array[StringName] = controller.get_hero_skill_ability_ids()
	assert_eq(ids, HeroSkillRules.get_skill_ids_for_hero(&"hero.aurelith_dawnmarshal"))
	assert_true(overlay.is_skill_bar_visible(), "skill bar shown in hero mode")
	assert_eq(overlay.get_skill_slot_ability_ids(), ids)
	assert_eq(overlay.get_skill_slot_key_text(0), "1")
	assert_eq(overlay.get_skill_slot_name(0), "Warhorse")
	assert_eq(overlay.get_skill_slot_name(1), "Mend Allies")
	assert_eq(overlay.get_skill_slot_name(2), "Call Retinue")
	assert_eq(overlay.get_skill_slot_name(3), "Dawn Benediction")
	assert_true(overlay.is_skill_slot_ready(0))
	assert_eq(overlay.get_skill_slot_cooldown_text(0), "Ready")
	assert_false(overlay.is_skill_slot_ready(1), "Mend Allies needs a wounded ally")
	assert_eq(overlay.get_skill_slot_cooldown_text(1), "No targets")
	assert_false(overlay.is_mounted_chip_visible(), "not mounted at start")
	assert_eq(overlay.get_mounted_chip_text(), "Mounted · +45% speed")
	var visual_root: Node3D = hero.call("get_visual_root") as Node3D
	var rider: Node3D = visual_root.get_child(0) as Node3D
	assert_almost_eq(rider.position.y, 0.0, 0.001)
	# Key 1 (hero_skill_mount) through _unhandled_input mounts the hero.
	controller.call("_unhandled_input", _action_event(&"hero_skill_mount"))
	assert_true(bool(world.call("is_hero_mounted", PLAYER)), "key 1 mounts via the world service")
	assert_true(presenter.is_mounted(PLAYER), "mount presenter reacts to hero_mount_changed")
	var horse: Node3D = presenter.get_horse(PLAYER)
	assert_not_null(horse)
	if horse != null:
		assert_eq(String(horse.name), "MountHorse")
		assert_true(horse.get_parent() == visual_root)
		assert_greater(float(PlaceholderPalette.count_meshes(horse)), 20.0, "warhorse model has body, caparison and saddle parts")
	assert_almost_eq(rider.position.y, presenter.get_seat_lift(), 0.001, "rider lifted onto the saddle")
	assert_eq(presenter.get_lifted_node_count(PLAYER), 1)
	var horse_children: Array = visual_root.get_children().filter(func(c: Node) -> bool: return String(c.name) == "MountHorse")
	assert_eq(horse_children.size(), 1, "exactly one horse under the visual root")
	var pivot: Vector3 = controller.call("_hero_pivot_at", hero.global_position) as Vector3
	assert_almost_eq(pivot.y, hero.global_position.y + HeroThirdPersonController.PIVOT_HEIGHT + HeroThirdPersonController.MOUNT_PIVOT_RISE, 0.001, "camera pivot rises while mounted")
	overlay.refresh_now()
	assert_true(overlay.is_mounted_chip_visible(), "mounted chip visible")
	assert_eq(overlay.get_mounted_chip_text(), "Mounted · +45% speed")
	assert_eq(overlay.get_skill_slot_name(0), "Dismount")
	assert_false(overlay.is_skill_slot_ready(0), "mount toggle is on its 2 s cooldown")
	assert_true(overlay.get_skill_slot_cooldown_text(0).ends_with("s"))
	# Immediate second press fails on cooldown with a toast; no double horse.
	var blocked: Dictionary = controller.request_skill_by_slot(0)
	assert_false(bool(blocked.get("ok", false)))
	assert_eq(StringName(blocked.get("reason", &"")), HeroSkillRules.REASON_ON_COOLDOWN)
	assert_true(overlay.is_toast_visible())
	assert_true(overlay.get_toast_text().begins_with("Skill recharging ("), "cooldown failure toasts: %s" % overlay.get_toast_text())
	assert_true(presenter.is_mounted(PLAYER), "rejected request keeps the mount")
	# Cooldown elapses -> slot Ready -> key 1 dismounts and restores the rider.
	_advance(world, 2.2)
	overlay.refresh_now()
	assert_true(overlay.is_skill_slot_ready(0), "mount toggle ready after 2 s")
	assert_eq(overlay.get_skill_slot_cooldown_text(0), "Ready")
	var dismount: Dictionary = controller.request_skill_by_slot(0)
	assert_true(bool(dismount.get("ok", false)), "dismount request succeeds")
	assert_false(bool(world.call("is_hero_mounted", PLAYER)))
	assert_false(presenter.is_mounted(PLAYER), "presenter dismounts on hero_mount_changed")
	assert_null(presenter.get_horse(PLAYER))
	assert_null(visual_root.get_node_or_null("MountHorse"), "horse node removed from the visual root")
	assert_almost_eq(rider.position.y, 0.0, 0.001, "rider rest transform restored")
	overlay.refresh_now()
	assert_false(overlay.is_mounted_chip_visible(), "mounted chip hides after dismount")
	assert_eq(overlay.get_skill_slot_name(0), "Warhorse")
	# Slot bounds and inactive hero mode.
	assert_true(controller.request_skill_by_slot(9).is_empty(), "out-of-range slot returns empty")
	controller.exit_hero_mode(&"toggle")
	await get_scene_tree().process_frame
	overlay.refresh_now()
	assert_false(overlay.is_skill_bar_visible(), "skill bar hidden back in RTS view")
	assert_true(controller.request_skill_by_slot(0).is_empty(), "skills only fire in hero mode")


func test_skill_vfx_pooled_effects_mount_dawn_and_hawkeye_expire() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	var vfx: HeroSkillVfx = match_scene.get_hero_skill_vfx()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(vfx)
	assert_not_null(overlay)
	if vfx == null or overlay == null or hero == null or controller == null:
		return
	vfx.set_auto_process(false)
	vfx.reset()
	assert_false(vfx.has_active_effects())
	assert_true(controller.enter_hero_mode())
	await get_scene_tree().process_frame
	# Mount toggle -> one ring + pulse from hero_mount_changed (never doubled).
	var mount_result: Dictionary = controller.request_skill_by_slot(0)
	assert_true(bool(mount_result.get("ok", false)))
	assert_eq(vfx.get_active_ring_count(), 1, "mount spawns exactly one ring")
	assert_eq(vfx.get_active_pulse_count(), 1)
	assert_eq(vfx.get_last_effect_kind(), &"mount")
	assert_eq(vfx.get_spawned_count(), 2)
	vfx.advance(HeroSkillVfx.MOUNT_DURATION + 0.05)
	assert_false(vfx.has_active_effects(), "mount effect expires within 1 s")
	# Dawn Benediction fires without targets, starts its cooldown and shows VFX.
	var dawn_result: Dictionary = controller.request_skill_by_slot(3)
	assert_true(bool(dawn_result.get("ok", false)), "Dawn Benediction fires with no targets: %s" % var_to_str(dawn_result))
	assert_eq(vfx.get_last_effect_kind(), &"benediction")
	assert_true(vfx.get_active_ring_count() >= 1)
	assert_true(vfx.has_active_effects())
	overlay.refresh_now()
	assert_false(overlay.is_skill_slot_ready(3), "Dawn Benediction on cooldown")
	var first_text: String = overlay.get_skill_slot_cooldown_text(3)
	assert_true(first_text.ends_with("s"), "cooldown text counts seconds: %s" % first_text)
	assert_almost_eq(first_text.trim_suffix("s").to_float(), 30.0, 0.1, "cooldown starts at 30 s")
	_advance(world, 5.0)
	vfx.advance(0.4)
	assert_true(vfx.has_active_effects(), "ring still playing at 0.4 s")
	vfx.advance(0.6)
	assert_false(vfx.has_active_effects(), "skill effect expires within 0.9 s")
	overlay.refresh_now()
	assert_almost_eq(overlay.get_skill_slot_cooldown_text(3).trim_suffix("s").to_float(), 25.0, 0.2, "cooldown text ticks down with world.advance")
	assert_less_equal(float(HeroSkillVfx.MAX_EFFECT_DURATION), 1.0, "all skill effects are capped at 1 s")
	# Hawkeye Volley cosmetic payload: impact ring + pulse + six falling streaks.
	vfx.reset()
	vfx.call("_on_hero_skill_used", {
		"player_id": PLAYER,
		"ability_id": HeroSkillRules.ABILITY_HAWKEYE_VOLLEY,
		"origin": hero.global_position,
		"impact_point": hero.global_position + Vector3(0.0, 0.0, 6.0),
		"radius": 3.5,
		"affected_ids": [],
	})
	assert_eq(vfx.get_last_effect_kind(), &"hawkeye")
	assert_eq(vfx.get_active_streak_count(), HeroSkillVfx.STREAK_COUNT)
	vfx.advance(HeroSkillVfx.STREAK_DURATION + 0.02)
	assert_eq(vfx.get_active_streak_count(), 0, "volley streaks land and hide")
	vfx.advance(0.6)
	assert_false(vfx.has_active_effects())
	controller.exit_hero_mode(&"toggle")


func _toggle_mount(world: Node) -> Dictionary:
	var raw: Variant = world.call("request_hero_toggle_mount", PLAYER)
	return raw as Dictionary if raw is Dictionary else {}


func test_mount_presenter_dedupes_restores_and_cleans_up_on_death_and_recall() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var presenter: HeroMountPresenter = match_scene.get_hero_mount_presenter()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(presenter)
	assert_not_null(hero)
	if presenter == null or hero == null:
		return
	var visual_root: Node3D = hero.call("get_visual_root") as Node3D
	var rider: Node3D = visual_root.get_child(0) as Node3D
	# A stale leftover horse node must not cause double lifting or duplicates.
	var stale: Node3D = Node3D.new()
	stale.name = "MountHorse"
	visual_root.add_child(stale)
	presenter.apply_mount_state(PLAYER, true)
	assert_true(presenter.is_mounted(PLAYER))
	assert_almost_eq(rider.position.y, presenter.get_seat_lift(), 0.001, "stale horse does not double-lift the rider")
	var horses: Array = visual_root.get_children().filter(func(c: Node) -> bool: return String(c.name) == "MountHorse")
	assert_eq(horses.size(), 1, "stale MountHorse replaced by a single fresh horse")
	presenter.apply_mount_state(PLAYER, true)
	assert_almost_eq(rider.position.y, presenter.get_seat_lift(), 0.001, "repeat mount is idempotent")
	presenter.clear_all()
	assert_false(presenter.is_mounted(PLAYER))
	assert_almost_eq(rider.position.y, 0.0, 0.001)
	assert_null(visual_root.get_node_or_null("MountHorse"))
	assert_eq(presenter.get_mounted_player_ids().size(), 0)
	# Real mount -> hero dies -> presenter clears the horse.
	assert_true(bool(_toggle_mount(world).get("ok", false)), "world mount toggle succeeds")
	assert_true(presenter.is_mounted(PLAYER))
	world.call("_apply_damage_to_entity", hero, 100000.0)
	await wait_physics_frames(2)
	assert_false(presenter.is_mounted(PLAYER), "hero death clears the mount visual")
	assert_null(presenter.get_horse(PLAYER))
	if is_instance_valid(visual_root):
		assert_null(visual_root.get_node_or_null("MountHorse"), "dead hero's horse is removed")
	# Paid recall spawns a fresh, unmounted hero.
	var cost: Dictionary = world.call("get_hero_recall_cost", PLAYER) as Dictionary
	var inventory: ResourceInventory = (world.get("_economies") as Dictionary).get(PLAYER) as ResourceInventory
	if inventory != null:
		for key: Variant in cost.keys():
			inventory.add(StringName(String(key)), int(cost[key]))
	var recall: Dictionary = world.call("request_recall_hero", PLAYER) as Dictionary
	assert_true(bool(recall.get("ok", false)), "paid recall succeeds: %s" % var_to_str(recall))
	await wait_physics_frames(2)
	var recalled: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(recalled)
	assert_false(presenter.is_mounted(PLAYER), "recalled hero starts unmounted")
	if recalled != null:
		var recalled_root: Node3D = recalled.call("get_visual_root") as Node3D
		assert_null(recalled_root.get_node_or_null("MountHorse"))
		_advance(world, 2.2)
		assert_true(bool(_toggle_mount(world).get("ok", false)), "new hero can mount after recall")
		presenter.sync_now()
		assert_true(presenter.is_mounted(PLAYER), "presenter shows the horse on the recalled hero")
		assert_not_null(presenter.get_horse(PLAYER))
		var new_horses: Array = recalled_root.get_children().filter(func(c: Node) -> bool: return String(c.name) == "MountHorse")
		assert_eq(new_horses.size(), 1, "sync_now never duplicates the horse")
	presenter.clear_all()
	assert_false(presenter.is_mounted(PLAYER))
