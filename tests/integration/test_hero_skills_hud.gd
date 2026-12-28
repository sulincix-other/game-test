extends "res://tests/framework/test_case.gd"
## Integration tests for the RTS HUD Hero tab on the real SkirmishMatch +
## SkirmishWorld composition: selecting the own nation hero exposes the Hero
## tab with the real world skill entries, pressing Warhorse mounts the hero,
## shows world feedback and a cooldown badge, ticking the world re-enables the
## tile as Dismount, pressing again dismounts, and Mend Allies heals the
## wounded hero, starts its cooldown and dims the tile with a seconds badge.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
	MatchSetupState.resolve_and_store(4242)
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
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _settle() -> void:
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await wait_physics_frames(2)


func _advance_world(world: Variant, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0:
		var slice: float = minf(step, remaining)
		world.call("advance", slice)
		remaining -= slice


func _select_hero(match_scene: SkirmishMatch, hero: Variant) -> SkirmishCommandMenu:
	match_scene.get_selection().select_only(hero)
	match_scene.refresh_hud()
	await _settle()
	return match_scene.get_hud().get_command_menu()


func _tile_for_ability(hud: SkirmishHud, ability_id: StringName) -> String:
	for tile_id: String in hud.get_hero_skill_tile_ids():
		if hud.get_hero_skill_tile_ability_id(tile_id) == ability_id:
			return tile_id
	return ""


func test_hero_tab_warhorse_mount_dismount_and_mend_heal_flow() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	assert_true(world.has_method("get_hero_skills") and world.has_method("request_hero_skill") and world.has_method("is_hero_mounted"), "world exposes the hero skill API")
	if not world.has_method("get_hero_skills"):
		return
	var hero: Variant = world.call("get_hero_unit", PLAYER)
	assert_not_null(hero, "own nation hero spawned at match start")
	if hero == null:
		return
	var hero_id: int = int(hero.get("entity_id"))
	var menu: SkirmishCommandMenu = await _select_hero(match_scene, hero)
	assert_eq(menu.get_context(), &"hero", "selecting the own nation hero uses the hero context")
	assert_eq(menu.get_tab_ids(), [&"hero"], "hero selection exposes the Hero tab")
	assert_eq(menu.get_active_tab(), &"hero", "Hero tab is active")
	assert_eq(hud.get_hero_skill_active_tab_id(), &"hero", "HUD reports the active hero tab id")
	var tile_ids: Array[String] = hud.get_hero_skill_tile_ids()
	assert_eq(tile_ids.size(), 4, "four hero skill tiles come from the real world (%s)" % str(tile_ids))
	assert_eq(hud.get_hero_skill_tile_ability_id(tile_ids[0]), &"ability.warhorse", "first tile is Warhorse")
	assert_eq(hud.get_hero_skill_tile_ability_id(tile_ids[1]), &"ability.mend_allies", "second tile is Mend Allies")
	assert_eq(hud.get_hero_skill_tile_ability_id(tile_ids[2]), &"ability.call_retinue", "third tile is Call Retinue")
	var nation_tile_id: String = tile_ids[3] if tile_ids.size() > 3 else ""
	if not nation_tile_id.is_empty():
		assert_true(hud.get_hero_skill_tile_ability_id(nation_tile_id) != &"", "fourth tile is the nation skill")
		assert_true(SkirmishHudIcons.is_known_key(hud.get_hero_skill_tile_ability_id(nation_tile_id)), "nation skill icon key is registered")
	var warhorse_id: String = _tile_for_ability(hud, &"ability.warhorse")
	var mend_id: String = _tile_for_ability(hud, &"ability.mend_allies")
	assert_false(warhorse_id.is_empty() or mend_id.is_empty(), "warhorse and mend tile ids found")
	if warhorse_id.is_empty() or mend_id.is_empty():
		return
	# --- Warhorse mount -----------------------------------------------------
	var warhorse_btn: Button = hud.get_tile_button(warhorse_id)
	assert_not_null(warhorse_btn, "Warhorse tile button exists")
	if warhorse_btn == null:
		return
	assert_false(warhorse_btn.disabled, "Warhorse tile is clickable while ready")
	hud.show_feedback("", false)
	warhorse_btn.pressed.emit()
	await _settle()
	assert_true(bool(world.call("is_hero_mounted", PLAYER)), "pressing Warhorse mounts the hero in the world")
	assert_true(hud.get_feedback_text().contains("Warhorse mounted."), "mount feedback shown (%s)" % hud.get_feedback_text())
	assert_true(not hud.is_feedback_error(), "mount feedback is not an error")
	var mounted_data: Dictionary = hud.get_tile_data(warhorse_id)
	assert_eq(String(mounted_data.get("name", "")), "Dismount", "mounted tile reads Dismount")
	assert_true(bool(mounted_data.get("disabled", false)), "Warhorse tile is on cooldown right after mounting")
	assert_true(String(mounted_data.get("badge", "")).ends_with("s"), "cooldown badge shows remaining seconds (%s)" % String(mounted_data.get("badge", "")))
	assert_true(String(mounted_data.get("state_text", "")).contains("On cooldown"), "cooldown state text shown (%s)" % String(mounted_data.get("state_text", "")))
	var log_text: String = "\n".join(hud.get_combat_log_entry_texts())
	assert_true(log_text.contains("Warhorse mounted."), "hero skill feedback reaches the combat log")
	# Tick the world past the warhorse cooldown and refresh via the HUD tick.
	_advance_world(world, 11.0)
	match_scene.refresh_hud()
	hud.refresh_resource_insights()
	await _settle()
	var ready_dismount: Dictionary = hud.get_tile_data(warhorse_id)
	assert_false(bool(ready_dismount.get("disabled", true)), "Warhorse tile re-enables after the cooldown")
	assert_eq(String(ready_dismount.get("name", "")), "Dismount", "mounted tile still offers Dismount")
	assert_eq(String(ready_dismount.get("state_text", "")), "Mounted — click to dismount", "mounted state text")
	var dismount_btn: Button = hud.get_tile_button(warhorse_id)
	assert_not_null(dismount_btn, "Dismount tile button exists")
	if dismount_btn != null:
		hud.show_feedback("", false)
		dismount_btn.pressed.emit()
		await _settle()
		assert_false(bool(world.call("is_hero_mounted", PLAYER)), "pressing Dismount dismounts the hero")
		assert_true(hud.get_feedback_text().contains("Dismounted."), "dismount feedback shown (%s)" % hud.get_feedback_text())
	# --- Mend Allies heals the wounded hero ---------------------------------
	if menu.get_active_tab() != &"hero":
		menu.tab_selected.emit(&"hero")
		await _settle()
	match_scene.get_selection().select_only(hero)
	match_scene.refresh_hud()
	await _settle()
	var hp_before: float = float(hero.call("get_health"))
	world.call("_apply_damage_to_entity", hero, 40.0)
	var hp_wounded: float = float(hero.call("get_health"))
	assert_true(hp_wounded < hp_before, "hero is wounded before Mend Allies (%.1f -> %.1f)" % [hp_before, hp_wounded])
	# The HUD tick recomputes tile readiness from the world (now a valid target).
	hud.refresh_resource_insights()
	await _settle()
	var mend_btn: Button = hud.get_tile_button(mend_id)
	assert_not_null(mend_btn, "Mend Allies tile button exists")
	if mend_btn == null:
		return
	assert_false(mend_btn.disabled, "Mend Allies tile is clickable while the hero is wounded in range")
	hud.show_feedback("", false)
	mend_btn.pressed.emit()
	await _settle()
	var hp_after: float = float(hero.call("get_health"))
	assert_true(hp_after > hp_wounded, "Mend Allies heals the hero (%.1f -> %.1f)" % [hp_wounded, hp_after])
	var mend_data: Dictionary = hud.get_tile_data(mend_id)
	assert_true(bool(mend_data.get("disabled", false)), "Mend Allies tile enters cooldown after use")
	assert_true(bool(mend_data.get("dim", false)), "Mend Allies tile is dimmed during cooldown")
	var mend_badge: String = String(mend_data.get("badge", ""))
	assert_true(mend_badge.ends_with("s"), "Mend Allies shows a cooldown seconds badge (%s)" % mend_badge)
	assert_true(String(mend_data.get("state_text", "")).contains(mend_badge), "cooldown state text names the badge seconds")
	assert_true(not hud.get_feedback_text().is_empty() and not hud.is_feedback_error(), "Mend Allies shows success feedback (%s)" % hud.get_feedback_text())
	# Cooldown values mirror the real world after the tick.
	var remaining_raw: Variant = world.call("can_use_hero_skill", PLAYER, &"ability.mend_allies")
	if remaining_raw is Dictionary:
		assert_false(bool((remaining_raw as Dictionary).get("ok", true)), "world reports mend on cooldown")
		assert_eq(StringName(str((remaining_raw as Dictionary).get("reason", &""))), &"on_cooldown", "world reason is on_cooldown")
	assert_true(hero_id > 0, "hero entity id valid")
	assert_true(ENEMY > 0, "enemy constant referenced")
