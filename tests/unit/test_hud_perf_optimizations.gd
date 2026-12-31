extends "res://tests/framework/test_case.gd"
## HUD draw/update cost guardrails: single-item inner-frame decor adoption,
## constant hidden command-menu fast path and the live-match thumbnail guard.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"
const LIFECYCLE_SCRIPT: GDScript = preload("res://scripts/presentation/skirmish/match3_lifecycle.gd")


class PassiveSelection extends RefCounted:
	var count: int = 0
	var prune_calls: int = 0
	func get_count() -> int: return count
	func prune_invalid() -> void: prune_calls += 1


class PassiveHudSync extends RefCounted:
	var selected_calls: int = 0
	var progression_checks: int = 0
	func refresh_selected_entity() -> void: selected_calls += 1
	func refresh_progression_if_due() -> void: progression_checks += 1


class PassiveProvider extends RefCounted:
	var advances: int = 0
	func advance(_delta: float) -> void:
		advances += 1


class PassiveMatch extends Node3D:
	const HUD_REFRESH_INTERVAL: float = 0.1
	const TERRITORY_VISUAL_SYNC_INTERVAL: float = 0.2
	var _backend_ready: bool = true
	var _menu_paused: bool = false
	var _human_view: bool = true
	var _tutorial_refresh_accumulator: float = 0.0
	var _territory_sync_accumulator: float = 0.0
	var _refresh_accumulator: float = 0.0
	var _carry_refresh_accumulator: float = 0.0
	var _tutorial_mode: StringName = &"inactive"
	var _selection: PassiveSelection = PassiveSelection.new()
	var _hud_sync: PassiveHudSync = PassiveHudSync.new()
	var _threat_provider: Variant = null
	var _combat_log_provider: Variant = null
	var _territory_visuals: Variant = null
	var _carry_indicators: Variant = null
	var _cursor_controller: Variant = null
	var _world: Variant = null
	var full_hud_refresh_calls: int = 0
	func has_local_human_viewer() -> bool: return _human_view
	func _advance_tutorial_timer(_delta: float) -> void: pass
	func _refresh_guided_tutorial(_force: bool) -> void: pass
	func _refresh_hud(_force: bool) -> void: full_hud_refresh_calls += 1


func _spawn_hud() -> SkirmishHud:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	return hud


func test_hud_decor_draws_adopted_inner_frames_in_one_item() -> void:
	var hud: SkirmishHud = _spawn_hud()
	await get_scene_tree().process_frame
	var decor: SkirmishHudDecor = hud.get_node_or_null("Root/HudDecor") as SkirmishHudDecor
	assert_not_null(decor, "HUD decor layer exists")
	var idle_overlay: HudThemeFrameOverlay = hud.get_node_or_null(
		"Root/IdleWorkersButton/HudInnerFrame"
	) as HudThemeFrameOverlay
	assert_not_null(idle_overlay, "idle button keeps its HudInnerFrame node")
	if decor != null and idle_overlay != null:
		assert_true(idle_overlay.is_adopted_by_decor(), "idle overlay adopted by decor")
		assert_false(idle_overlay.visible, "adopted overlay node is hidden (no extra draw item)")
		assert_true((decor.get("_overlays") as Array).has(idle_overlay), "decor tracks adopted overlay")
	var hidden_overlay: HudThemeFrameOverlay = hud.get_node_or_null(
		"HudHiddenHint/HudInnerFrame"
	) as HudThemeFrameOverlay
	assert_not_null(hidden_overlay, "hidden hint keeps its overlay")
	if hidden_overlay != null:
		assert_false(hidden_overlay.is_adopted_by_decor(), "hidden hint draws its own frame")
	var result_overlay: HudThemeFrameOverlay = hud.get_node_or_null(
		"Root/ResultOverlay/ResultCenter/ResultPanel/HudInnerFrame"
	) as HudThemeFrameOverlay
	assert_not_null(result_overlay, "result panel keeps its overlay")
	if result_overlay != null:
		assert_false(result_overlay.is_adopted_by_decor(), "modal result frame stays self-drawn")
	var menu: Control = hud.get_node_or_null("Root/CommandMenu") as Control
	assert_not_null(menu, "command menu exists")
	if decor != null and menu != null:
		var button := Button.new()
		button.custom_minimum_size = Vector2(80.0, 80.0)
		menu.add_child(button)
		var overlay: HudThemeFrameOverlay = HudThemeFrameOverlay.attach(
			button, HudThemeTokens.GOLD_SOFT, 4, false
		)
		assert_not_null(overlay, "tile-style overlay attaches")
		if overlay != null:
			assert_true(overlay.is_adopted_by_decor(), "runtime overlay adopted")
			assert_false(overlay.visible, "runtime overlay node hidden")
			overlay.set_accent(Color(1.0, 0.2, 0.2, 0.8))
			assert_eq(overlay.accent, Color(1.0, 0.2, 0.2, 0.8), "accent update preserved")
		button.queue_free()
		await get_scene_tree().process_frame
		if overlay != null:
			assert_false((decor.get("_overlays") as Array).has(overlay), "freed overlay pruned")
	await cleanup_root_nodes()


func test_hidden_command_menu_uses_constant_fast_path() -> void:
	var hud: SkirmishHud = _spawn_hud()
	await get_scene_tree().process_frame
	hud._on_menu_dirty()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_not_null(menu, "command menu exists")
	if menu != null:
		assert_false(menu.visible, "command menu hidden with no selection")
		assert_eq(menu.get_context(), &"hidden", "hidden context")
		assert_eq(String(hud.get("_menu_applied_signature")), "hidden", "fast-path signature")
		var view: Dictionary = menu.get_view()
		assert_eq(bool(view.get("visible", true)), false, "hidden view not visible")
		assert_eq(view.get("context", &""), &"hidden", "hidden view context")
		var header: Dictionary = view.get("header", {}) as Dictionary
		assert_eq(bool(header.get("show_focus", true)), false, "hidden header compact")
		assert_eq((view.get("tiles", ["x"]) as Array).size(), 0, "hidden view has no tiles")
	await cleanup_root_nodes()


func test_cost_strip_and_lock_cues_keep_api_nodes_batched() -> void:
	var button: Button = SkirmishCommandMenuTiles.create_tile_button({
		"id": "test_tile", "name": "Test", "icon_key": &"building.barracks",
		"cost": {&"wood": 15, &"food": 35}, "tooltip": "Test",
		"state": "normal", "dim": false, "disabled": false,
	}, Vector2(80.0, 84.0), false)
	assert_not_null(button, "tile factory returns a button")
	if button == null:
		return
	add_root_node(button)
	var strip: HFlowContainer = button.get_node_or_null(^"CostStrip") as HFlowContainer
	assert_true(strip is SkirmishCommandMenuCostStrip, "cost strip keeps HFlowContainer subclass")
	if strip != null:
		SkirmishCommandMenuTiles.fill_cost_strip(
			strip, {&"wood": 15, &"food": 35}, WarsOfZurnaTheme.font(&"body"), 76.0
		)
		assert_true(strip.visible, "paid tile cost strip stays visible")
		assert_eq(strip.get_child_count(), 4, "cost strip child API nodes preserved")
		var wood_icon: TextureRect = strip.get_node_or_null(^"CostIcon_wood") as TextureRect
		var food_icon: TextureRect = strip.get_node_or_null(^"CostIcon_food") as TextureRect
		var wood_amount: Label = strip.get_node_or_null(^"CostAmount_wood") as Label
		var food_amount: Label = strip.get_node_or_null(^"CostAmount_food") as Label
		assert_not_null(wood_icon, "wood icon node preserved")
		assert_not_null(food_icon, "food icon node preserved")
		assert_true(wood_amount != null and wood_amount.text == "15", "wood amount text preserved")
		assert_true(food_amount != null and food_amount.text == "35", "food amount text preserved")
		for child: Node in strip.get_children():
			if child is CanvasItem:
				assert_false((child as CanvasItem).visible, "cost child is batched (not drawn individually)")
		var batched: SkirmishCommandMenuCostStrip = strip as SkirmishCommandMenuCostStrip
		assert_eq(batched.entries.size(), 2, "batched strip stores draw entries")
		assert_eq(batched.entries[0].get("kind"), &"wood", "batched entry order preserved")
	var lock_icon: TextureRect = button.get_node_or_null(^"LockIcon") as TextureRect
	assert_not_null(lock_icon, "lock cue node preserved")
	if lock_icon != null:
		assert_true(lock_icon.texture == null, "lock texture batched in section overlay")
		assert_eq(lock_icon.get_meta(&"batched_icon_key", &""), &"action.lock", "lock icon key recorded")
		assert_false(lock_icon.visible, "lock starts hidden until dimmed")
	await cleanup_root_nodes()


func test_live_hud_group_marks_match_active_for_thumbnail_guard() -> void:
	var tree: SceneTree = get_scene_tree()
	assert_false(
		BuildingThumbnailCache.live_match_hud_active(tree),
		"no live match HUD initially"
	)
	var hud: SkirmishHud = _spawn_hud()
	await tree.process_frame
	assert_true(hud.is_in_group(&"skirmish_hud_active"), "skirmish HUD joins live-match group")
	assert_true(
		BuildingThumbnailCache.live_match_hud_active(tree),
		"live match HUD detected for background capture suspension"
	)
	var cache := IconThumbnailCache.new()
	assert_false(cache.suspend_when_live_match, "background suspend defaults off")
	cache.free()
	await cleanup_root_nodes()
	assert_false(
		BuildingThumbnailCache.live_match_hud_active(tree),
		"live match guard clears after HUD cleanup"
	)


func test_lifecycle_ticks_hud_only_for_selected_entity_or_progression() -> void:
	var stub := PassiveMatch.new()
	add_root_node(stub)
	var lifecycle: RefCounted = LIFECYCLE_SCRIPT.new()
	lifecycle.set("_match", stub)
	for _index: int in range(30):
		lifecycle.process(1.0 / 30.0)
	assert_eq(stub.full_hud_refresh_calls, 0, "idle lifecycle never runs full HUD polling")
	assert_eq(stub._hud_sync.selected_calls, 0, "empty selection does not rebuild selection panels")
	assert_greater(float(stub._hud_sync.progression_checks), 0.0, "progression check is cheap and still runs")
	stub._selection.count = 1
	for _index: int in range(15):
		lifecycle.process(1.0 / 30.0)
	assert_eq(stub.full_hud_refresh_calls, 0, "selected tick uses selected-entity path, not full HUD refresh")
	assert_greater(float(stub._hud_sync.selected_calls), 0.0, "selected entity dynamic panel tick runs")
	stub.queue_free()


func test_ai_only_lifecycle_skips_hud_providers_and_panels() -> void:
	var stub := PassiveMatch.new()
	stub._human_view = false
	stub._selection.count = 1
	var threat := PassiveProvider.new()
	var combat_log := PassiveProvider.new()
	stub._threat_provider = threat
	stub._combat_log_provider = combat_log
	add_root_node(stub)
	var lifecycle: RefCounted = LIFECYCLE_SCRIPT.new()
	lifecycle.set("_match", stub)
	for _index: int in range(30):
		lifecycle.process(1.0 / 30.0)
	assert_eq(stub.full_hud_refresh_calls, 0, "AI-only lifecycle never full-refreshes HUD")
	assert_eq(stub._hud_sync.selected_calls, 0, "AI-only lifecycle skips selected panels")
	assert_eq(stub._hud_sync.progression_checks, 0, "AI-only lifecycle skips progression polling")
	assert_eq(threat.advances, 0, "minimap threat provider not advanced without minimap")
	assert_eq(combat_log.advances, 0, "combat log provider not advanced without HUD")
	stub.queue_free()
