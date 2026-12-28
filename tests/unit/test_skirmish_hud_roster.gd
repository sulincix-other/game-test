extends "res://tests/framework/test_case.gd"
## Unit tests for HUD Pass 3e roster tiles: build page sourced from
## world.get_buildable_building_ids_for_player(1), 8x2 paging, icon-first tiles
## with resource mini-badges/tooltips, dimmed unaffordable/prerequisite/age
## gates that ignore clicks and brighten live, and nation-filtered training.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"

const PLAYER_BUILDABLE_IDS: Array[StringName] = [
	&"building.campfire", &"building.resource_camp", &"building.barracks",
	&"building.archery_range", &"building.stable", &"building.workshop",
	&"building.watchtower", &"building.blacksmith", &"building.healing_shrine",
	&"building.wooden_wall", &"building.stone_wall", &"building.market",
	&"building.tavern", &"building.siege_foundry", &"building.command_post",
	&"building.university", &"building.dock", &"building.farm", &"building.field",
	&"building.hunting_lodge", &"building.grand_armory", &"building.monastery",
	&"building.dawnspire_sanctum",
]


class StubBuilding extends Node:
	var definition: Variant = null
	var constructed: bool = true
	var entity_id: int = 5

	func is_alive() -> bool:
		return true

	func is_constructed() -> bool:
		return constructed

	func get_definition() -> Variant:
		return definition


class StubWorld extends Node3D:
	var buildable_ids: Array[StringName] = []
	var locked_ids: Array[StringName] = []
	var build_gates: Dictionary = {}
	var role_summaries: Dictionary = {}
	var nation_id: StringName = &"nation.aurelith"

	func get_buildable_building_ids_for_player(_player_id: int) -> Array[StringName]:
		return buildable_ids.duplicate()

	func is_building_unlocked(_player_id: int, building_id: StringName) -> bool:
		return not locked_ids.has(building_id)

	func get_unlocking_age_definition(_item_id: StringName) -> Variant:
		return {"display_name": "Feudal Age"}

	func can_build_building(_player_id: int, building_id: StringName, _include_cost: bool = true) -> Dictionary:
		if build_gates.has(building_id):
			return (build_gates[building_id] as Dictionary).duplicate()
		return {"ok": true, "reason": &"ok", "missing_prerequisites": []}

	func get_building_role_summary(building_id: StringName) -> String:
		return str(role_summaries.get(building_id, ""))

	func get_player_nation_id(_player_id: int) -> StringName:
		return nation_id

	func get_building_definition(building_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_building_definition(building_id)

	func get_unit_definition(unit_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_unit_definition(unit_id)


func _worker_context() -> Dictionary:
	return {
		"empty": false, "kind": "unit", "owner": "own", "context_key": "unit:3:1",
		"icon_key": &"unit.worker", "kicker": "Your Worker", "title": "Worker",
		"hp_current": 60.0, "hp_max": 60.0, "health_text": "HP 60 / 60",
		"status": "Idle", "has_own_worker": true, "show_focus": true,
	}


func _spawn(ids: Array[StringName] = PLAYER_BUILDABLE_IDS) -> Array:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	var world := StubWorld.new()
	world.name = "StubWorld"
	world.buildable_ids = ids
	add_root_node(world)
	await wait_physics_frames(2)
	hud.configure(world)
	hud.set_selection_context(_worker_context())
	hud.set_build_menu_available(true)
	await wait_physics_frames(1)
	return [hud, world]


func _emit_open_build(hud: SkirmishHud) -> Array[StringName]:
	var clicked: Array[StringName] = []
	hud.build_button_pressed.connect(func(building_id: StringName) -> void: clicked.append(building_id))
	return clicked


func test_build_roster_from_world_pages_icon_tiles_and_no_foreign_tiles() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	hud.update_resources(400, 300, 300, 100)
	await wait_physics_frames(1)
	var clicked: Array[StringName] = _emit_open_build(hud)
	assert_eq(menu.get_context(), &"worker")
	assert_eq(menu.get_active_tab(), &"build")
	assert_eq(hud.get_build_button_ids(), PLAYER_BUILDABLE_IDS, "build tiles mirror the world's player buildable list in order")
	assert_false(hud.get_build_button_ids().has(&"building.forgehold"), "foreign nation unique never appears")
	assert_false(hud.get_build_button_ids().has(&"building.caravanserai"), "foreign nation unique never appears")
	assert_eq(menu.get_page_count(), 2, "23 tiles page 16 + 7")
	assert_eq(menu.get_tile_ids().size(), 16, "first page holds 8x2 tiles")
	var first_button: Button = hud.get_build_button(&"building.barracks")
	assert_not_null(first_button, "Barracks tile on first page")
	assert_true(first_button.size.x >= 72.0 - 0.5, "tile is at least 72 px wide")
	assert_almost_eq(first_button.size.y, 84.0, 0.5, "tile is at least 72x84 (render slot + wrapping name row)")
	assert_null(first_button.icon, "tile no longer uses the 2D Button.icon channel")
	var render: TextureRect = first_button.get_node_or_null(^"TileRender") as TextureRect
	assert_not_null(render, "tile has a dedicated render slot")
	if render != null:
		assert_true(render.mouse_filter == Control.MOUSE_FILTER_IGNORE, "render slot ignores mouse so the tile stays clickable")
		assert_true(render.expand_mode == TextureRect.EXPAND_IGNORE_SIZE, "render slot expands inside the tile")
		assert_eq(render.texture, SkirmishHudIcons.get_icon(&"building.barracks"), "headless render slot falls back to the 2D building icon")
	var tile_name_label: Label = first_button.get_node_or_null(^"NameLabel") as Label
	assert_not_null(tile_name_label, "tile has a name label under the render")
	if tile_name_label != null:
		assert_eq(tile_name_label.text, "Barracks", "name label shows the building display name")
		assert_true(tile_name_label.visible, "name label is visible")
		assert_true(menu.get_tile_name_label("building.barracks") == tile_name_label, "menu exposes the tile name label")
		assert_true(tile_name_label.get_global_rect().position.y >= render.get_global_rect().end.y - 0.5, "name label sits below the render slot")
		assert_true(first_button.get_global_rect().encloses(tile_name_label.get_global_rect()), "name label stays inside the tile")
		assert_false(tile_name_label.clip_text, "tile name label never clips its text")
		assert_true(tile_name_label.get_visible_line_count() >= tile_name_label.get_line_count(), "tile shows every name line")
	assert_eq(first_button.get_meta(&"building_id", &""), &"building.barracks", "tile carries its building id")
	assert_eq(first_button.text, "", "tile has no paragraph text")
	var strip: HFlowContainer = first_button.get_node_or_null(^"CostStrip") as HFlowContainer
	assert_not_null(strip, "tile carries a cost mini-badge strip")
	assert_true(strip.visible, "cost strip visible for paid building")
	var barracks_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	assert_not_null(barracks_def, "barracks definition registered")
	var barracks_cost: Dictionary = barracks_def.get_cost() if barracks_def != null else {}
	var barracks_entries: Array[Dictionary] = SkirmishHudFormat.get_cost_entries(barracks_cost)
	assert_true(not barracks_entries.is_empty(), "barracks has positive cost entries")
	for entry: Dictionary in barracks_entries:
		var kind: StringName = entry.get("kind", &"") as StringName
		assert_not_null(strip.get_node_or_null("CostIcon_%s" % String(kind)), "%s resource icon in cost strip" % String(kind))
		var amount_label: Label = strip.get_node_or_null("CostAmount_%s" % String(kind)) as Label
		assert_true(
			amount_label != null and amount_label.text == str(int(entry.get("amount", 0))),
			"%s amount shown as number" % String(kind)
		)
	var tip: String = menu.get_tile_tooltip("building.barracks")
	assert_true(tip.contains("Barracks"), "tooltip names the tile")
	assert_true(tip.contains("Cost: %s" % SkirmishHudFormat.format_cost(barracks_cost)), "tooltip carries formatted cost")
	assert_true(tip.contains("Click to place"), "tooltip carries state/description")
	var name_label: Label = menu.get_header_name_label()
	assert_eq(name_label.text, "Worker", "compact identity header stays on the left")
	assert_true(menu.get_tab_bar().get_global_rect().end.x <= viewport_width(), "tabs stay inside the band")
	assert_false(hud.press_build_button(&"building.barracks") == false, "affordable Barracks click accepted")
	assert_eq(clicked, [&"building.barracks"], "build_button_pressed emitted with building id")
	var prev_button: Button = menu.get_pager_prev_button()
	var next_button: Button = menu.get_pager_next_button()
	assert_true(prev_button.disabled, "prev disabled on page 1")
	assert_false(next_button.disabled, "next enabled on page 1")
	next_button.pressed.emit()
	await wait_physics_frames(1)
	await get_scene_tree().process_frame
	assert_eq(menu.get_page(), 1, "next pager button advances page")
	assert_eq(menu.get_tile_ids().size(), 7, "second page holds the remaining seven tiles")
	assert_eq(menu.get_page_dots().get_child_count(), 2, "two page dots for two pages")
	assert_true(menu.get_pager_label().text.begins_with("2/2"), "pager label shows 2/2")
	assert_true(next_button.disabled, "next disabled on last page")
	assert_false(prev_button.disabled, "prev enabled on last page")
	prev_button.pressed.emit()
	await wait_physics_frames(1)
	assert_eq(menu.get_page(), 0, "prev button returns to page 1")
	hud.set_build_mode_active(&"building.campfire")
	await wait_physics_frames(1)
	var camp_button: Button = hud.get_build_button(&"building.campfire")
	assert_false(camp_button.disabled, "selected tile stays enabled to cancel")
	var badge: Label = camp_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(badge != null and badge.visible, "selected tile shows placement badge")
	assert_false(hud.is_build_mode_active() == false, "build mode tracked")


func viewport_width() -> float:
	return get_scene_tree().root.get_visible_rect().size.x


func test_build_tiles_dim_when_unaffordable_ignore_clicks_and_brighten_live() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var clicked: Array[StringName] = _emit_open_build(hud)
	hud.update_resources(0, 0, 0, 0)
	await wait_physics_frames(1)
	var camp_button: Button = hud.get_build_button(&"building.campfire")
	assert_not_null(camp_button, "unaffordable tile stays visible (never hidden)")
	assert_true(camp_button.disabled, "unaffordable tile is disabled")
	assert_true(camp_button.modulate.r < 0.75, "unaffordable tile is visibly dimmed")
	assert_true(camp_button.modulate.a > 0.95, "dimmed tile remains legible")
	var lock_icon: TextureRect = camp_button.get_node_or_null(^"LockIcon") as TextureRect
	assert_true(lock_icon != null and lock_icon.visible, "dimmed tile shows grey lock cue")
	assert_false(camp_button.modulate.is_equal_approx(Color(1, 1, 1, 1)), "dim state differs from normal")
	var campfire_definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.campfire")
	assert_not_null(campfire_definition, "campfire definition is registered")
	var tip: String = menu.get_tile_tooltip("building.campfire")
	assert_true(
		tip.contains("Need %d wood" % campfire_definition.wood_cost),
		"tooltip carries short block reason: %s" % tip
	)
	assert_false(hud.press_build_button(&"building.campfire"), "dimmed tile ignores click")
	assert_eq(clicked.size(), 0, "no build request emitted from dimmed click")
	hud.update_resources(200, 0, 0, 0)
	await wait_physics_frames(1)
	camp_button = hud.get_build_button(&"building.campfire")
	assert_false(camp_button.disabled, "tile brightens when resources arrive")
	assert_almost_eq(camp_button.modulate.r, 1.0, 0.01, "affordable tile returns to full brightness")
	assert_false(lock_icon.visible, "lock cue hides when affordable")
	assert_true(menu.get_tile_tooltip("building.campfire").contains("Click to place"), "tooltip updates to ready state")
	var still_dimmed: int = 0
	for building_id: StringName in PLAYER_BUILDABLE_IDS:
		if building_id == &"building.campfire":
			continue
		var affordable: bool = true
		var other_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		var other_cost: Dictionary = other_def.get_cost() if other_def != null else {}
		for kind: StringName in SkirmishHudFormat.RESOURCE_ORDER:
			var need: int = int(other_cost.get(String(kind), other_cost.get(kind, 0)))
			if need > 0 and kind != &"wood":
				affordable = false
		if int(other_cost.get("wood", other_cost.get(&"wood", 0))) > 200:
			affordable = false
		var other_button: Button = hud.get_build_button(building_id)
		if other_button != null and not affordable:
			still_dimmed += 1
			assert_true(other_button.disabled, "%s stays dimmed at 200 wood" % String(building_id))
	assert_true(still_dimmed > 0, "at least one other paid building remains unaffordable")
	assert_true(hud.press_build_button(&"building.campfire"), "affordable tile accepts click")
	assert_eq(clicked, [&"building.campfire"], "build request emitted once")
	assert_eq(menu.get_page(), 0, "affordability refresh keeps the current page")


func test_build_prerequisite_gate_dims_tiles_until_met() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var world: StubWorld = spawned[1] as StubWorld
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var clicked: Array[StringName] = _emit_open_build(hud)
	hud.update_resources(500, 300, 300, 100)
	world.role_summaries[&"building.workshop"] = "Siege workshop: builds catapults and siege engines."
	world.build_gates[&"building.workshop"] = {
		"ok": false, "reason": &"missing_prerequisite",
		"missing_prerequisites": [&"building.resource_camp", &"building.barracks"],
	}
	hud.update_population(3, 10)
	await wait_physics_frames(1)
	var workshop_button: Button = hud.get_build_button(&"building.workshop")
	assert_not_null(workshop_button, "prerequisite-locked tile stays visible")
	assert_true(workshop_button.disabled, "missing-prerequisite tile disabled")
	assert_true(workshop_button.modulate.r < 0.75, "missing-prerequisite tile dimmed")
	var tip: String = menu.get_tile_tooltip("building.workshop")
	assert_true(tip.contains("Requires Resource Camp, Barracks"), "tooltip lists missing prerequisites")
	assert_true(tip.contains("Siege workshop"), "tooltip carries the building role summary")
	assert_false(hud.press_build_button(&"building.workshop"), "prerequisite-locked click ignored")
	assert_eq(clicked.size(), 0, "no request emitted while prerequisites are missing")
	# Constructing the prerequisites unlocks the tile live (next HUD refresh).
	world.build_gates[&"building.workshop"] = {"ok": true, "reason": &"ok", "missing_prerequisites": []}
	hud.update_population(3, 10)
	await wait_physics_frames(1)
	workshop_button = hud.get_build_button(&"building.workshop")
	assert_false(workshop_button.disabled, "tile brightens once prerequisites exist")
	assert_almost_eq(workshop_button.modulate.r, 1.0, 0.01, "unlocked tile full brightness")
	assert_true(hud.press_build_button(&"building.workshop"), "unlocked prerequisite tile accepts click")
	assert_eq(clicked, [&"building.workshop"], "build request emitted after unlock")


func test_age_locked_build_tile_dims_with_short_unlock_reason() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var world: StubWorld = spawned[1] as StubWorld
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	world.locked_ids = [&"building.blacksmith"]
	hud.update_resources(500, 300, 300, 100)
	await wait_physics_frames(1)
	var blacksmith_button: Button = hud.get_build_button(&"building.blacksmith")
	assert_not_null(blacksmith_button, "age-locked tile stays visible")
	assert_true(blacksmith_button.disabled, "age-locked tile disabled")
	assert_true(menu.get_tile_tooltip("building.blacksmith").contains("Requires Feudal Age"), "unlock age named in tooltip")
	assert_false(hud.press_build_button(&"building.blacksmith"), "age-locked click ignored")


func test_train_roster_filters_foreign_nation_and_dims_blocked_tiles() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var world: StubWorld = spawned[1] as StubWorld
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var clicked: Array[StringName] = []
	hud.train_button_pressed.connect(func(unit_id: StringName) -> void: clicked.append(unit_id))
	var stub := StubBuilding.new()
	stub.entity_id = 5
	stub.definition = {
		"building_id": &"building.barracks", "display_name": "Barracks",
		"trains": [&"unit.swordsman", &"unit.ironbreaker", &"unit.dawnblade"],
	}
	add_root_node(stub)
	hud.set_selection_context({
		"empty": false, "kind": "building", "owner": "own", "context_key": "building:5:1",
		"icon_key": &"building.barracks", "kicker": "Your Building", "title": "Barracks",
		"hp_current": 400.0, "hp_max": 400.0, "health_text": "HP 400 / 400",
		"status": "Constructed", "has_own_worker": false, "building_id": &"building.barracks",
		"building_entity_id": 5, "constructed": true, "build_progress": 1.0, "show_focus": true,
	})
	hud.show_train_options(stub)
	hud.update_resources(0, 0, 0, 0)
	hud.update_population(3, 10)
	await wait_physics_frames(1)
	assert_eq(menu.get_context(), &"building")
	assert_eq(menu.get_active_tab(), &"train", "Train tab is default for a constructed building")
	assert_eq(hud.get_train_button_ids(), [&"unit.swordsman", &"unit.dawnblade"], "foreign nation-unique unit is not offered")
	assert_false(hud.get_train_button_ids().has(&"unit.ironbreaker"), "Ironvale unique hidden from Aurelith Barracks")
	var swordsman_button: Button = hud.get_train_button(&"unit.swordsman")
	assert_not_null(swordsman_button, "train tile rendered")
	assert_true(swordsman_button.disabled, "unaffordable train tile dimmed/disabled")
	assert_true(swordsman_button.modulate.r < 0.75, "unaffordable train tile darkened")
	var tip: String = menu.get_tile_tooltip("unit.swordsman")
	assert_true(tip.contains("Swordsman") and tip.contains("Cost:"), "train tooltip carries name and cost")
	assert_false(hud.press_train_button(&"unit.swordsman"), "dimmed train click ignored")
	assert_eq(clicked.size(), 0, "no training request from dimmed click")
	# Active training tile shows progress bar, % badge and status strip caption.
	hud.update_resources(500, 300, 300, 100)
	hud.update_training_queue([{"unit_id": &"unit.swordsman", "is_drill": false}], 0.5)
	await wait_physics_frames(1)
	swordsman_button = hud.get_train_button(&"unit.swordsman")
	assert_false(swordsman_button.disabled, "in-progress unit tile stays clickable to queue another")
	assert_almost_eq(swordsman_button.modulate.r, 1.0, 0.01, "active tile stays bright (distinct from dim)")
	var mini_bar: ProgressBar = swordsman_button.get_node_or_null(^"MiniBar") as ProgressBar
	assert_true(mini_bar != null and mini_bar.visible, "active train tile shows progress bar")
	assert_almost_eq(mini_bar.value, 0.5, 0.01, "progress bar tracks training progress")
	var badge: Label = swordsman_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(badge != null and badge.text == "50%", "active train tile shows percent badge")
	assert_true(menu.get_status_label().text.contains("Swordsman"), "status strip names current unit")
	assert_true(menu.get_status_label().text.contains("50%"), "status strip shows progress percent")
	assert_true(menu.get_status_progress_bar().visible, "status strip shows progress bar")
	# Population cap dims remaining tiles with a short reason.
	hud.update_population(10, 10)
	hud.update_training_queue([], 0.0)
	await wait_physics_frames(1)
	var dawn_button: Button = hud.get_train_button(&"unit.dawnblade")
	assert_true(dawn_button.disabled, "population-capped train tile dimmed")
	assert_true(menu.get_tile_tooltip("unit.dawnblade").contains("Population cap reached"), "tooltip names pop cap block")
	hud.update_population(3, 10)
	await wait_physics_frames(1)
	dawn_button = hud.get_train_button(&"unit.dawnblade")
	assert_false(dawn_button.disabled, "train tile brightens when cap clears")
	assert_true(hud.press_train_button(&"unit.dawnblade"), "affordable train click accepted")
	assert_eq(clicked, [&"unit.dawnblade"], "train_button_pressed emitted")
	assert_eq(world.nation_id, &"nation.aurelith", "stub world nation kept stable")
