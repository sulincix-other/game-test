extends "res://tests/framework/test_case.gd"
## Headless layout/visual invariants for the hero-camera HUD redesign:
## unified card geometry inside the viewport, skill tray nesting and full skill
## names, procedural icons/crest/level medallion, nation-specific kicker and
## mounted chip placement.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _spawn_match(player_nation: StringName = &"nation.aurelith") -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(player_nation, &"nation.ironvale")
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


func _enter_hero_mode(match_scene: SkirmishMatch) -> HeroModeOverlay:
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	assert_true(controller.enter_hero_mode(), "hero mode enters")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	overlay.refresh_now()
	await get_scene_tree().process_frame
	return overlay


func _assert_inside(inner: Rect2, outer: Rect2, label: String) -> void:
	assert_greater(inner.position.x, outer.position.x - 0.5, "%s left edge inside container" % label)
	assert_greater(inner.position.y, outer.position.y - 0.5, "%s top edge inside container" % label)
	assert_true(inner.end.x <= outer.end.x + 0.5, "%s right edge inside container (%s <= %s)" % [label, inner.end.x, outer.end.x])
	assert_true(inner.end.y <= outer.end.y + 0.5, "%s bottom edge inside container (%s <= %s)" % [label, inner.end.y, outer.end.y])


func _assert_label_fits(label: Label, label_name: String) -> void:
	assert_not_null(label, "%s label exists" % label_name)
	if label == null:
		return
	var font: Font = label.get_theme_font("font")
	var font_size: int = label.get_theme_font_size("font_size")
	var text_width: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	assert_true(
		text_width <= label.size.x + 0.5,
		"%s text is not truncated (%.1f <= %.1f for '%s')" % [label_name, text_width, label.size.x, label.text]
	)


func test_hero_card_fits_viewport_and_skill_tray_is_unified() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var overlay: HeroModeOverlay = await _enter_hero_mode(match_scene)
	assert_true(overlay.is_hero_hud_visible(), "hero HUD visible")
	var card: Control = overlay.find_child("HeroCard", true, false) as Control
	var skill_bar: Control = overlay.find_child("SkillBar", true, false) as Control
	var viewport_rect: Rect2 = overlay.get_viewport().get_visible_rect()
	assert_not_null(card, "HeroCard exists")
	assert_not_null(skill_bar, "SkillBar exists")
	if card == null or skill_bar == null:
		return
	assert_true(card.is_ancestor_of(skill_bar), "skill tray lives inside the unified hero card")
	var card_rect: Rect2 = card.get_global_rect()
	_assert_inside(card_rect, viewport_rect, "hero card")
	assert_almost_eq(viewport_rect.end.y - card_rect.end.y, HeroModeOverlay.CARD_BOTTOM_MARGIN, 1.5, "card keeps its bottom margin")
	assert_almost_eq(card_rect.size.x, HeroModeOverlay.CARD_WIDTH, 1.5, "card uses the shared width constant")
	var bar_rect: Rect2 = skill_bar.get_global_rect()
	_assert_inside(bar_rect, card_rect, "skill tray")
	var visible_slots: Array[int] = []
	for slot_index: int in range(HeroSkillBar.SLOT_COUNT):
		var slot: Control = skill_bar.find_child("SkillSlot%d" % slot_index, true, false) as Control
		assert_not_null(slot, "slot %d exists" % slot_index)
		if slot == null:
			continue
		assert_true(slot.visible, "slot %d visible" % slot_index)
		visible_slots.append(slot_index)
		_assert_inside(slot.get_global_rect(), card_rect, "skill slot %d" % slot_index)
		var icon: TextureRect = slot.find_child("Icon", true, false) as TextureRect
		assert_not_null(icon, "slot %d icon exists" % slot_index)
		if icon != null:
			assert_not_null(icon.texture, "slot %d uses a procedural ability icon" % slot_index)
		_assert_label_fits(slot.find_child("Title", true, false) as Label, "skill slot %d title" % slot_index)
	assert_eq(visible_slots.size(), HeroSkillBar.SLOT_COUNT, "all four skill slots shown")
	_assert_label_fits(overlay.find_child("HeroName", true, false) as Label, "hero name")
	_assert_label_fits(overlay.find_child("HeroKicker", true, false) as Label, "hero kicker")
	_assert_label_fits(overlay.find_child("Controls", true, false) as Label, "controls line")
	_assert_label_fits(overlay.find_child("HealthText", true, false) as Label, "health text")
	assert_true(overlay.is_skill_bar_visible(), "skill bar visible in hero mode")


func test_hero_crest_kicker_and_nation_skill_icon_follow_world_data() -> void:
	var aurelith_scene: SkirmishMatch = await _spawn_match(&"nation.aurelith")
	var aurelith_overlay: HeroModeOverlay = await _enter_hero_mode(aurelith_scene)
	var aurelith_kicker: Label = aurelith_overlay.find_child("HeroKicker", true, false) as Label
	var crest: HeroCrestControl = aurelith_overlay.find_child("Crest", true, false) as HeroCrestControl
	assert_not_null(aurelith_kicker, "kicker exists")
	assert_not_null(crest, "crest exists")
	if aurelith_kicker != null:
		assert_true(aurelith_kicker.text.contains("AURELITH"), "kicker names the player's nation")
		assert_true(aurelith_kicker.text.contains("COMMANDER"), "kicker names the hero class")
		assert_true(aurelith_kicker.text.contains("LV 1"), "kicker shows the progression level")
	if crest != null:
		assert_eq(crest.get_level(), 1, "crest medallion shows the hero level")
		assert_true(crest.custom_minimum_size.x >= 60.0, "crest reserves space for the shield")
	assert_eq(aurelith_overlay.get_skill_slot_name(3), "Dawn Benediction")
	aurelith_scene.queue_free()
	await get_scene_tree().process_frame

	var ironvale_scene: SkirmishMatch = await _spawn_match(&"nation.ironvale")
	var ironvale_overlay: HeroModeOverlay = await _enter_hero_mode(ironvale_scene)
	var ironvale_kicker: Label = ironvale_overlay.find_child("HeroKicker", true, false) as Label
	assert_not_null(ironvale_kicker, "Ironvale kicker exists")
	if ironvale_kicker != null:
		assert_true(ironvale_kicker.text.contains("IRONVALE"), "Ironvale nation shown")
		assert_true(ironvale_kicker.text.contains("KNIGHT"), "Ironvale hero class shown")
	assert_eq(ironvale_overlay.get_hero_name_text(), "Ironvale Warden")
	assert_eq(ironvale_overlay.get_skill_slot_name(3), "Iron Oath")
	var ironvale_bar: Control = ironvale_overlay.find_child("SkillBar", true, false) as Control
	assert_not_null(ironvale_bar)
	if ironvale_bar != null:
		var slot3: Control = ironvale_bar.find_child("SkillSlot3", true, false) as Control
		var icon3: TextureRect = slot3.find_child("Icon", true, false) as TextureRect if slot3 != null else null
		assert_not_null(icon3, "Ironvale slot 3 icon exists")
		if icon3 != null:
			assert_not_null(icon3.texture, "Iron Oath uses its own icon texture")


func test_mounted_chip_and_recall_notice_keep_layout_bounds() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var overlay: HeroModeOverlay = await _enter_hero_mode(match_scene)
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var card: Control = overlay.find_child("HeroCard", true, false) as Control
	var viewport_rect: Rect2 = overlay.get_viewport().get_visible_rect()
	assert_not_null(card, "card exists")
	if card == null:
		return
	var card_rect_before: Rect2 = card.get_global_rect()
	assert_true(controller.request_skill_by_slot(0).get("ok", false), "Warhorse mounts")
	await get_scene_tree().process_frame
	overlay.refresh_now()
	await get_scene_tree().process_frame
	assert_true(overlay.is_mounted_chip_visible(), "mounted chip shown")
	var chip: Control = overlay.find_child("MountedChip", true, false) as Control
	assert_not_null(chip, "mounted chip node exists")
	if chip != null:
		_assert_inside(chip.get_global_rect(), card.get_global_rect(), "mounted chip")
	assert_almost_eq(card.get_global_rect().size.y, card_rect_before.size.y, 0.5, "mounting does not shift the card height")
	assert_eq(overlay.get_skill_slot_name(0), "Dismount")
	assert_true(overlay.get_skill_slot_cooldown_text(0).ends_with("s"), "slot 0 shows cooldown seconds")
	controller.exit_hero_mode(&"toggle")
	await get_scene_tree().process_frame
	var world: Node = match_scene.get_world()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", 1) as SkirmishUnitEntity
	if hero != null:
		world.call("_apply_damage_to_entity", hero, 100000.0)
	overlay.refresh_now()
	await get_scene_tree().process_frame
	assert_true(overlay.is_respawn_notice_visible(), "recall notice visible after hero death")
	var notice: Control = overlay.find_child("RespawnNotice", true, false) as Control
	assert_not_null(notice, "RespawnNotice node stays")
	if notice != null:
		_assert_inside(notice.get_global_rect(), viewport_rect, "respawn notice")
