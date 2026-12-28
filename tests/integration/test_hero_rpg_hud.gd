extends "res://tests/framework/test_case.gd"
## HUD/inspect tests for hero RPG progression and relics: shared HUD hero card
## text from a stub world context, inspect hero progression/relic sections,
## dedicated relic inspect pages for all 8 relics, and the live SkirmishMatch
## HUD/inspect flow after XP level-up and relic pickup.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"
const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const TURKISH_CHARACTERS: String = "çğıöşüÇĞİÖŞÜ"
const PLAYER: int = 1


class RpgStubWorld extends Node3D:
	func get_building_definition(building_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_building_definition(building_id)

	func get_building_role_summary(_building_id: StringName) -> String:
		return ""

	func get_technologies_for_building(_building_id: StringName) -> Array[StringName]:
		return []


func _settle() -> void:
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await wait_physics_frames(2)


func _assert_clean_copy(text: String, context: String) -> void:
	assert_false(text.contains("..."), "%s: no ASCII ellipsis" % context)
	assert_false(text.contains("…"), "%s: no ellipsis character" % context)
	for character: String in TURKISH_CHARACTERS:
		assert_false(text.contains(character), "%s: no Turkish characters" % context)


func _progress() -> Dictionary:
	return {
		"player_id": PLAYER, "hero_id": &"hero.aurelith_dawnmarshal",
		"level": 2, "xp": 60, "xp_to_next": 135, "xp_progress": 60.0 / 135.0,
		"max_level": 10, "total_xp": 160, "is_max_level": false,
		"stat_bonuses": {"max_health_bonus": 12.0, "attack_damage_bonus": 2.0, "armor_bonus": 1.0},
		"unlocked_abilities": [&"ability.command_aura", &"ability.rally_cry"] as Array[StringName],
		"next_unlock": {"ability_id": &"ability.healing_aura", "display_name": "Healing Aura", "unlock_level": 3},
		"relic_id": &"relic.sunstone", "relic_name": "Sunstone",
		"relic_summary": "+10% gold income",
		"owned_relic_ids": [&"relic.sunstone", &"relic.ancient_crown"] as Array[StringName],
		"equipped_relic_ids": [&"relic.sunstone", &"relic.ancient_crown"] as Array[StringName],
		"relic_bonuses": {"gold_income_multiplier": 0.10, "hero_aura_radius_multiplier": 0.15},
		"relic_slots": 3, "relic_slots_used": 2,
	}


func test_shared_hud_hero_card_and_relic_inspect_pages() -> void:
	var world := RpgStubWorld.new()
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	assert_not_null(packed)
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	add_root_node(world)
	await wait_physics_frames(2)
	hud.configure(world)
	await _settle()
	var progression: Dictionary = _progress()
	var context: Dictionary = {
		"empty": false, "kind": "unit", "owner": "own",
		"context_key": "unit:7:1", "entity_id": 7,
		"icon_key": &"hero.aurelith_dawnmarshal", "kicker": "Your Unit",
		"title": "Aurelith Dawnmarshal",
		"hp_current": 532.0, "hp_max": 532.0, "health_text": "HP 532 / 532",
		"status": "Infantry  ·  Ready\n%s" % SkirmishHudFormat.build_hero_rpg_context(progression).get("hero_rpg_text", ""),
		"status_tooltip": "", "has_own_worker": false, "show_focus": true,
	}
	context.merge(SkirmishHudFormat.build_hero_rpg_context(progression), true)
	context["status_tooltip"] = context["status"]
	hud.set_selection_context(context)
	await _settle()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_eq(menu.get_header_status_label().text, "Lv 2 · XP 60/135 · Sunstone", "hero header shows level, XP and relic")
	var tooltip: String = menu.get_header_status_label().tooltip_text
	assert_true(tooltip.contains("Level 2 / 10"), "tooltip carries level")
	assert_true(tooltip.contains("XP 60 / 135"), "tooltip carries XP progress")
	assert_true(tooltip.contains("Next class unlock: Healing Aura (level 3)"), "tooltip carries next class unlock")
	assert_true(tooltip.contains("Relic: Sunstone — +10% gold income (2/3 slots)"), "tooltip carries relic effect")
	_assert_clean_copy(context["status"] as String, "hero status")

	# Inspect builder: hero page carries progression + relic/loot sections.
	var inspect_selection: Dictionary = context.duplicate(true)
	var hero_page: Dictionary = InspectContentBuilder.build({
		"kind": &"hero", "id": "hero.aurelith_dawnmarshal", "selection": inspect_selection,
	})
	assert_true(bool(hero_page.get("ok", false)))
	var hero_text: String = InspectContentBuilder.flatten_page_text(hero_page)
	for expected: String in [
		"HERO PROGRESSION", "RELICS & LOOT", "Level 2 / 10", "XP 60 / 135",
		"Next unlock", "Healing Aura (level 3)", "Sunstone — +10% gold income",
		"Ancient Crown", "Drop on death", "Level 1 to 2: 100 XP",
	]:
		assert_true(hero_text.contains(expected), "hero inspect contains %s" % expected)
	_assert_clean_copy(hero_text, "hero inspect page")

	# Every relic definition has a clean inspect page with its real effects.
	var relics: Dictionary = HeroRpgService.load_relic_definitions()
	assert_eq(relics.size(), 8)
	for raw_id: Variant in relics.keys():
		var relic: RelicDefinition = relics[raw_id] as RelicDefinition
		var page: Dictionary = InspectContentBuilder.build({"kind": &"relic", "id": String(relic.relic_id)})
		assert_true(bool(page.get("ok", false)), "relic page ok for %s" % relic.relic_id)
		assert_eq(page.get("kind"), &"relic")
		assert_eq(page.get("title"), relic.display_name)
		var text: String = InspectContentBuilder.flatten_page_text(page)
		assert_true(text.contains("RELIC EFFECTS"), "effects section for %s" % relic.relic_id)
		assert_true(text.contains("ACQUISITION & DROP"), "acquisition section for %s" % relic.relic_id)
		assert_true(text.contains(HeroRpgRules.summarize_bonuses(relic.get_bonuses())), "effect summary for %s" % relic.relic_id)
		_assert_clean_copy(text, "relic page %s" % relic.relic_id)
	var sunstone_page: Dictionary = InspectContentBuilder.build({
		"kind": &"relic", "id": "relic.sunstone",
		"pickup": {"dropped": true, "dropped_by_player_id": 2, "position": Vector3(1.0, 0.0, -2.0)},
	})
	var sunstone_text: String = InspectContentBuilder.flatten_page_text(sunstone_page)
	assert_true(sunstone_text.contains("+10% gold income"))
	assert_true(sunstone_text.contains("Dropped by Player 2"))
	assert_true(sunstone_text.contains("Hero within 2.5 m for 1 s"))
	var missing: Dictionary = InspectContentBuilder.build({"kind": &"relic", "id": "relic.none"})
	assert_false(bool(missing.get("ok", true)))
	assert_true(bool(missing.get("missing_definition", false)))

	# HUD method opens a relic pickup/loot inspect page and closes cleanly.
	var pickup: Dictionary = {
		"entity_id": 55, "relic_id": &"relic.sunstone", "relic_name": "Sunstone",
		"position": Vector3(3.0, 0.0, 4.0), "dropped": false, "dropped_by_player_id": 0,
	}
	assert_true(hud.open_relic_inspect(&"relic.sunstone", pickup), "open_relic_inspect succeeds")
	var overlay: InspectOverlay = hud.get_inspect_overlay()
	assert_true(overlay.is_open())
	assert_eq(overlay.get_page().get("kind"), &"relic")
	assert_true(overlay.get_page_text().contains("Sunstone"))
	hud.close_inspect()
	assert_false(hud.is_inspect_open())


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


func test_live_match_hud_and_inspect_show_level_xp_and_relic() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var hero: Variant = world.call("get_hero_unit", PLAYER)
	assert_not_null(hero, "own hero spawned")
	if hero == null:
		return
	match_scene.get_selection().select_only(hero)
	match_scene.refresh_hud()
	await _settle()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_true(menu.get_header_status_label().text.begins_with("Lv 1 · XP 0/100"), "initial header shows level/XP (%s)" % menu.get_header_status_label().text)
	assert_true(menu.get_header_status_label().text.contains("Sunstone"), "initial header names active relic")
	assert_eq(menu.get_context(), &"hero")
	var view: Dictionary = menu.get_view()
	assert_true(str((view.get("detail", {}) as Dictionary).get("hint", "")).contains("Relic: Sunstone — +10% gold income"), "hero tab detail shows relic effect")
	assert_true(str((view.get("status", {}) as Dictionary).get("tooltip", "")).contains("Next class unlock"), "status tooltip carries next class unlock")

	# Level up and pick up a second relic through the authoritative world.
	var xp_result: Dictionary = world.call("award_hero_xp", PLAYER, 100, &"objective")
	assert_true(bool(xp_result.get("ok", false)), "level up accepted")
	var pickup: Dictionary = {}
	for raw: Dictionary in world.call("get_relic_pickups"):
		if raw.get("relic_id") == &"relic.ancient_crown":
			pickup = raw
			break
	assert_false(pickup.is_empty())
	if not pickup.is_empty():
		(hero as Node3D).global_position = pickup.get("position", Vector3.ZERO) as Vector3
		var picked: Dictionary = world.call("request_pickup_relic", PLAYER, int(pickup.get("entity_id", 0)), int(hero.get("entity_id")))
		assert_true(bool(picked.get("ok", false)), "crown pickup accepted")
	match_scene.refresh_hud()
	await _settle()
	assert_true(menu.get_header_status_label().text.begins_with("Lv 2 · XP 0/135"), "header updates after level up (%s)" % menu.get_header_status_label().text)
	var header_tooltip: String = menu.get_header_status_label().tooltip_text
	assert_true(header_tooltip.contains("Level 2 / 10"), "tooltip carries level 2")
	assert_true(header_tooltip.contains("Relic: Sunstone — +10% gold income"), "tooltip carries active relic effect")

	# Hero inspect page carries live rows and sections.
	assert_true(hud.open_selection_inspect(), "selection inspect opens for hero")
	var overlay: InspectOverlay = hud.get_inspect_overlay()
	var page: Dictionary = overlay.get_page()
	assert_eq(page.get("kind"), &"hero")
	var page_text: String = overlay.get_page_text()
	for expected: String in [
		"CURRENT SELECTION", "Level 2 / 10", "XP 0 / 135", "Next unlock",
		"Relic", "Sunstone — +10% gold income", "HERO PROGRESSION", "RELICS & LOOT",
		"Ancient Crown", "Owned relics",
	]:
		assert_true(page_text.contains(expected), "live hero inspect contains %s" % expected)
	_assert_clean_copy(page_text, "live hero inspect")
	hud.close_inspect()
	await _settle()
	assert_false(hud.is_inspect_open())
