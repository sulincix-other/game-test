extends "res://tests/framework/test_case.gd"
## Unit tests for the RTS HUD Hero tab: own nation hero selection exposes the
## Hero tab with the four world-provided hero skill tiles, cooldown badges and
## disabled reasons, mounted Warhorse naming, click intent emission, live
## cooldown refresh and graceful fallback without the world skill API.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"


class LegacyWorld extends Node3D:
	func get_building_definition(building_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_building_definition(building_id)

	func get_building_role_summary(_building_id: StringName) -> String:
		return ""

	func get_technologies_for_building(_building_id: StringName) -> Array[StringName]:
		return []


class StubHero extends Node3D:
	var entity_id: int = 5


class SkillWorld extends LegacyWorld:
	var skills: Array[Dictionary] = []
	var mounted: bool = false
	var hero: StubHero = null
	var skill_queries: int = 0

	func get_hero_skills(_player_id: int) -> Array[Dictionary]:
		skill_queries += 1
		return skills.duplicate(true)

	func is_hero_mounted(_player_id: int) -> bool:
		return mounted

	func get_hero_unit(_player_id: int) -> Variant:
		return hero


func _skill(
	ability_id: StringName, display_name: String, ready: bool = true,
	reason: StringName = &"", remaining: float = 0.0, cooldown: float = 12.0,
	kind: String = "active", description: String = "A hero skill."
) -> Dictionary:
	return {
		"ability_id": ability_id, "display_name": display_name,
		"description": description, "kind": kind, "cooldown": cooldown,
		"cooldown_remaining": remaining, "ready": ready, "reason": reason,
		"radius": 6.0, "cast_range": 0.0, "target_type": &"self",
		"icon_key": ability_id,
	}


func _default_skills() -> Array[Dictionary]:
	return [
		_skill(&"ability.warhorse", "Warhorse", true, &"", 0.0, 10.0, "toggle", "Ride or dismount your warhorse."),
		_skill(&"ability.mend_allies", "Mend Allies", true, &"", 0.0, 12.0, "active", "Heal nearby units."),
		_skill(&"ability.call_retinue", "Call Retinue", true, &"", 0.0, 20.0, "active", "Soldiers join your hero."),
		_skill(&"ability.dawn_benediction", "Dawn Benediction", true, &"", 0.0, 25.0, "active", "Nation heal burst."),
	]


func _hero_context(entity_id: int = 5, owner: String = "own", kind: String = "unit", has_own_worker: bool = false) -> Dictionary:
	return {
		"empty": false, "kind": kind, "owner": owner,
		"context_key": "%s:%d:1" % [kind, entity_id],
		"entity_id": entity_id,
		"icon_key": &"unit.dawnblade", "kicker": "Your Unit", "title": "Aurelith Dawnmarshal",
		"hp_current": 500.0, "hp_max": 500.0, "health_text": "HP 500 / 500",
		"status": "Idle", "status_tooltip": "Idle",
		"has_own_worker": has_own_worker, "show_focus": true,
	}


func _spawn(world: Node3D) -> SkirmishHud:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	add_root_node(world)
	await wait_physics_frames(2)
	hud.configure(world)
	await wait_physics_frames(1)
	await get_scene_tree().process_frame
	return hud


func _new_skill_world() -> SkillWorld:
	var world := SkillWorld.new()
	world.hero = StubHero.new()
	world.hero.entity_id = 5
	world.skills = _default_skills()
	return world


func _settle() -> void:
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func test_hero_selection_exposes_hero_tab_and_four_skill_tiles_with_clicks() -> void:
	var world: SkillWorld = _new_skill_world()
	var hud: SkirmishHud = await _spawn(world)
	var requests: Array[StringName] = []
	hud.hero_skill_requested.connect(func(ability_id: StringName) -> void: requests.append(ability_id))
	hud.set_selection_context(_hero_context())
	await _settle()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_eq(menu.get_context(), &"hero", "own hero selection uses the hero context")
	assert_eq(menu.get_tab_ids(), [&"hero"], "hero context exposes the Hero tab")
	assert_eq(menu.get_active_tab(), &"hero", "Hero tab is active by default")
	assert_eq(hud.get_hero_skill_active_tab_id(), &"hero", "active hero tab id is exposed")
	var expected_ids: Array[String] = [
		"hero_skill:ability.warhorse", "hero_skill:ability.mend_allies",
		"hero_skill:ability.call_retinue", "hero_skill:ability.dawn_benediction",
	]
	assert_eq(hud.get_hero_skill_tile_ids(), expected_ids, "four hero skill tiles in world order")
	assert_eq(menu.get_all_tile_ids(), expected_ids, "menu renders the four skill tiles")
	var expected_names: Array[String] = ["Warhorse", "Mend Allies", "Call Retinue", "Dawn Benediction"]
	var expected_abilities: Array[StringName] = [
		&"ability.warhorse", &"ability.mend_allies", &"ability.call_retinue", &"ability.dawn_benediction",
	]
	for index: int in range(expected_ids.size()):
		var tile_id: String = expected_ids[index]
		var data: Dictionary = hud.get_tile_data(tile_id)
		assert_eq(StringName(str(data.get("action", &""))), &"hero_skill", "tile action for %s" % tile_id)
		assert_eq(String(data.get("name", "")), expected_names[index], "tile name for %s" % tile_id)
		assert_eq(StringName(str(data.get("icon_key", &""))), expected_abilities[index], "tile icon key for %s" % tile_id)
		assert_false(bool(data.get("dim", true)), "ready tile is not dimmed: %s" % tile_id)
		assert_false(bool(data.get("disabled", true)), "ready tile is clickable: %s" % tile_id)
		assert_eq(String(data.get("badge", "")), "", "ready tile has no cooldown badge: %s" % tile_id)
		assert_true(SkirmishHudIcons.is_known_key(expected_abilities[index]), "dedicated icon registered for %s" % String(expected_abilities[index]))
		assert_not_null(SkirmishHudIcons.get_icon(expected_abilities[index]), "icon texture generated for %s" % String(expected_abilities[index]))
		assert_eq(hud.get_hero_skill_tile_ability_id(tile_id), expected_abilities[index], "ability id decoded from %s" % tile_id)
		var tooltip: String = hud.get_tile_tooltip(tile_id)
		assert_true(tooltip.contains("A hero skill") or tooltip.contains("Ride or dismount") or tooltip.contains("Heal nearby") or tooltip.contains("Soldiers join") or tooltip.contains("Nation heal"), "tooltip includes the description for %s" % tile_id)
		assert_true(tooltip.contains("Cooldown: "), "tooltip includes the cooldown for %s" % tile_id)
		var button: Button = hud.get_tile_button(tile_id)
		assert_not_null(button, "tile button exists for %s" % tile_id)
		if button != null:
			assert_false(button.disabled, "button enabled for %s" % tile_id)
			button.pressed.emit()
			await get_scene_tree().process_frame
	assert_eq(requests, expected_abilities, "clicking each tile emits hero_skill_requested with its ability id")
	assert_true(SkirmishHudIcons.is_known_key(&"action.hero"), "Hero tab icon key is registered")
	assert_not_null(SkirmishHudIcons.get_icon(&"action.hero"), "Hero tab icon texture generated")


func test_cooldown_badge_reason_states_and_live_tick_refresh() -> void:
	var world: SkillWorld = _new_skill_world()
	world.skills[1] = _skill(&"ability.mend_allies", "Mend Allies", false, &"on_cooldown", 7.2, 12.0, "active", "Heal nearby units.")
	world.skills[2] = _skill(&"ability.call_retinue", "Call Retinue", false, &"no_targets", 0.0, 20.0, "active", "Soldiers join your hero.")
	var hud: SkirmishHud = await _spawn(world)
	hud.set_selection_context(_hero_context())
	await _settle()
	var ready_tile: Dictionary = hud.get_tile_data("hero_skill:ability.warhorse")
	assert_false(bool(ready_tile.get("disabled", true)), "ready warhorse tile stays enabled")
	var cd_tile: Dictionary = hud.get_tile_data("hero_skill:ability.mend_allies")
	assert_true(bool(cd_tile.get("dim", false)), "cooldown tile is dimmed")
	assert_true(bool(cd_tile.get("disabled", false)), "cooldown tile is disabled")
	assert_eq(String(cd_tile.get("badge", "")), "8s", "cooldown badge rounds seconds up")
	assert_true(String(cd_tile.get("state_text", "")).contains("8s"), "cooldown state text names the seconds (%s)" % String(cd_tile.get("state_text", "")))
	assert_true(hud.get_tile_tooltip("hero_skill:ability.mend_allies").contains("8s"), "cooldown tooltip names the seconds")
	var reason_tile: Dictionary = hud.get_tile_data("hero_skill:ability.call_retinue")
	assert_true(bool(reason_tile.get("dim", false)), "reason tile is dimmed")
	assert_true(bool(reason_tile.get("disabled", false)), "reason tile is disabled")
	assert_eq(String(reason_tile.get("state_text", "")), "No targets in range", "reason uses the human readable text")
	assert_eq(String(reason_tile.get("badge", "")), "", "reason tile has no cooldown badge")
	assert_true(hud.get_tile_tooltip("hero_skill:ability.call_retinue").contains("No targets in range"), "reason tooltip repeats the state")
	var warhorse: Button = hud.get_tile_button("hero_skill:ability.warhorse")
	if warhorse != null:
		assert_false(warhorse.disabled, "warhorse toggle stays clickable while ready")
	# Live cooldown tick: the HUD 0.5 s insights tick refreshes changed tiles.
	world.skills[1] = _skill(&"ability.mend_allies", "Mend Allies", false, &"on_cooldown", 3.0, 12.0, "active", "Heal nearby units.")
	hud.refresh_resource_insights()
	await _settle()
	assert_eq(String(hud.get_tile_data("hero_skill:ability.mend_allies").get("badge", "")), "3s", "tick refreshes the cooldown badge")
	world.skills[1] = _skill(&"ability.mend_allies", "Mend Allies", true, &"", 0.0, 12.0, "active", "Heal nearby units.")
	world.skills[2] = _skill(&"ability.call_retinue", "Call Retinue", true, &"", 0.0, 20.0, "active", "Soldiers join your hero.")
	hud.refresh_resource_insights()
	await _settle()
	var recovered: Dictionary = hud.get_tile_data("hero_skill:ability.mend_allies")
	assert_false(bool(recovered.get("disabled", true)), "tile re-enables when the cooldown ends")
	assert_eq(String(recovered.get("badge", "")), "", "cooldown badge clears when ready")
	var recovered_reason: Dictionary = hud.get_tile_data("hero_skill:ability.call_retinue")
	assert_false(bool(recovered_reason.get("disabled", true)), "no_targets tile re-enables when targets exist")
	assert_eq(String(recovered_reason.get("state_text", "")), "Ready", "ready state text")


func test_warhorse_tile_reflects_mounted_state_and_dismount_name() -> void:
	var world: SkillWorld = _new_skill_world()
	var hud: SkirmishHud = await _spawn(world)
	hud.set_selection_context(_hero_context())
	await _settle()
	var on_foot: Dictionary = hud.get_tile_data("hero_skill:ability.warhorse")
	assert_eq(String(on_foot.get("name", "")), "Warhorse", "unmounted tile uses the skill display name")
	assert_eq(String(on_foot.get("state_text", "")), "Click to ride", "unmounted state invites mounting")
	assert_true(hud.get_tile_tooltip("hero_skill:ability.warhorse").contains("Click to ride"), "unmounted tooltip names the state")
	assert_false(String(hud.get_command_menu().get_view().get("status", {}).get("text", "")).contains("Mounted"), "status strip omits Mounted while on foot")
	world.mounted = true
	hud.refresh_resource_insights()
	await _settle()
	var mounted_tile: Dictionary = hud.get_tile_data("hero_skill:ability.warhorse")
	assert_eq(String(mounted_tile.get("name", "")), "Dismount", "mounted tile offers Dismount")
	assert_eq(String(mounted_tile.get("state_text", "")), "Mounted — click to dismount", "mounted state names dismounting")
	assert_true(hud.get_tile_tooltip("hero_skill:ability.warhorse").contains("Mounted"), "mounted tooltip names the mounted state")
	assert_false(bool(mounted_tile.get("disabled", true)), "mounted toggle stays enabled when ready")
	assert_true(String(hud.get_command_menu().get_view().get("status", {}).get("text", "")).contains("Mounted"), "status strip reports the mounted hero")
	var mounted_button: Button = hud.get_tile_button("hero_skill:ability.warhorse")
	if mounted_button != null:
		var requests: Array[StringName] = []
		hud.hero_skill_requested.connect(func(ability_id: StringName) -> void: requests.append(ability_id))
		mounted_button.pressed.emit()
		await get_scene_tree().process_frame
		assert_eq(requests, [&"ability.warhorse"], "Dismount tile still emits the warhorse ability id")


func test_hero_tab_hidden_for_legacy_world_non_hero_and_empty_skills() -> void:
	var legacy := LegacyWorld.new()
	var legacy_hud: SkirmishHud = await _spawn(legacy)
	legacy_hud.set_selection_context(_hero_context())
	await _settle()
	var legacy_menu: SkirmishCommandMenu = legacy_hud.get_command_menu()
	assert_eq(legacy_menu.get_context(), &"card", "world without hero skill API keeps the plain unit card")
	assert_eq(legacy_menu.get_tab_ids().size(), 0, "legacy world exposes no Hero tab")
	assert_eq(legacy_hud.get_hero_skill_active_tab_id(), &"", "no hero tab id on legacy world")
	assert_eq(legacy_hud.get_hero_skill_tile_ids().size(), 0, "no hero skill tiles on legacy world")

	var world: SkillWorld = _new_skill_world()
	var hud: SkirmishHud = await _spawn(world)
	# Enemy hero is never commandable.
	hud.set_selection_context(_hero_context(5, "enemy"))
	await _settle()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_eq(menu.get_context(), &"card", "enemy hero uses the identity card")
	assert_eq(menu.get_tab_ids().size(), 0, "enemy hero exposes no Hero tab")
	# Another own soldier (not the nation hero) keeps the plain card.
	hud.set_selection_context(_hero_context(9, "own"))
	await _settle()
	assert_eq(menu.get_context(), &"card", "non-hero own soldier keeps the card context")
	assert_eq(hud.get_hero_skill_tile_ids().size(), 0, "non-hero selection shows no skill tiles")
	# Own worker keeps worker tabs.
	hud.set_selection_context(_hero_context(7, "own", "unit", true))
	await _settle()
	assert_eq(menu.get_context(), &"worker", "worker selection still uses worker tabs")
	assert_false(menu.get_tab_ids().has(&"hero"), "worker tabs do not include Hero")
	# Selected hero whose world skill list is empty falls back to the card.
	hud.set_selection_context(_hero_context(5, "own"))
	await _settle()
	world.skills = [] as Array[Dictionary]
	hud.refresh_resource_insights()
	await _settle()
	assert_eq(menu.get_context(), &"card", "empty skill list falls back to the unit card")
	assert_eq(hud.get_hero_skill_active_tab_id(), &"", "no hero tab when the skill list is empty")
