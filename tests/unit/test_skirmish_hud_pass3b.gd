extends "res://tests/framework/test_case.gd"
## Unit tests for HUD Pass 3e building-hosted progression: the Research tab
## lists only the selected host building's technologies, the Age tab appears
## only on the age host building, and active research/age progress renders
## inside those pages (never as a global progression card).

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"


class StubBuilding extends Node:
	var definition: Variant = null
	var entity_id: int = 5

	func is_alive() -> bool:
		return true

	func is_constructed() -> bool:
		return true

	func get_definition() -> Variant:
		return definition


class StubWorld extends Node3D:
	var age_host: StringName = &"building.campfire"
	var locked_units: Array[StringName] = []

	func get_building_definition(building_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_building_definition(building_id)

	func get_unit_definition(unit_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_unit_definition(unit_id)

	func get_technology_definition(tech_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_technology_definition(tech_id)

	func get_technologies_for_building(building_id: StringName) -> Array[StringName]:
		var ids: Array[StringName] = []
		for tech_id: StringName in SkirmishContentRegistry.get_technology_ids():
			var definition: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
			if definition != null and definition.required_building == building_id:
				ids.append(tech_id)
		return ids

	func get_age_host_building_id(_player_id: int) -> StringName:
		return age_host

	func get_player_nation_id(_player_id: int) -> StringName:
		return &"nation.aurelith"

	func is_unit_unlocked(_player_id: int, unit_id: StringName) -> bool:
		return not locked_units.has(unit_id)

	func is_building_unlocked(_player_id: int, _building_id: StringName) -> bool:
		return true

	func get_unlocking_age_definition(_item_id: StringName) -> Variant:
		return {"display_name": "Feudal Age"}

	func get_building_role_summary(_building_id: StringName) -> String:
		return ""

	func can_build_building(_player_id: int, _building_id: StringName, _include_cost: bool = true) -> Dictionary:
		return {"ok": true, "reason": &"ok", "missing_prerequisites": []}


func _spawn() -> Array:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	var world := StubWorld.new()
	world.name = "StubWorld"
	add_root_node(world)
	await wait_physics_frames(2)
	hud.configure(world)
	return [hud, world]


func _building_context(building_id: StringName, entity_id: int) -> Dictionary:
	return {
		"empty": false, "kind": "building", "owner": "own",
		"context_key": "building:%d:1" % entity_id,
		"icon_key": building_id, "kicker": "Your Building",
		"title": str(SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id))),
		"hp_current": 400.0, "hp_max": 400.0, "health_text": "HP 400 / 400",
		"status": "Constructed", "has_own_worker": false,
		"building_id": building_id, "building_entity_id": entity_id,
		"constructed": true, "build_progress": 1.0, "show_focus": true,
	}


func _snapshot_for(tech_ids: Array[StringName], overrides: Dictionary = {}) -> Dictionary:
	var entries: Array[Dictionary] = []
	for tech_id: StringName in tech_ids:
		var definition: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
		var cost: Dictionary = definition.get_cost() if definition != null else {}
		var status: StringName = &"available"
		var status_text: String = "Click to research"
		if overrides.has(tech_id):
			var entry_override: Dictionary = overrides[tech_id] as Dictionary
			status = StringName(str(entry_override.get("status", status)))
			status_text = str(entry_override.get("status_text", status_text))
		entries.append({
			"tech_id": tech_id,
			"display_name": definition.display_name if definition != null else String(tech_id),
			"description": definition.description if definition != null else "",
			"cost": cost.duplicate(), "cost_text": SkirmishHudFormat.format_compact_cost(cost),
			"status": status, "status_text": status_text,
			"host_building_id": definition.required_building if definition != null else &"",
			"icon_key": tech_id,
		})
	var result: Dictionary = {
		"active_id": &"", "active_name": "", "active_progress": 0.0, "active_remaining": 0.0,
		"entries": entries,
	}
	for key: Variant in overrides.get("__snapshot__", {}).keys():
		result[key] = (overrides.get("__snapshot__", {}) as Dictionary)[key]
	return result


func test_research_tab_lists_only_host_building_techs_with_states() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var world: StubWorld = spawned[1] as StubWorld
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var requests: Array[StringName] = []
	hud.research_requested.connect(func(tech_id: StringName) -> void: requests.append(tech_id))
	var barracks_hosted: Array[StringName] = world.get_technologies_for_building(&"building.barracks")
	assert_greater(float(barracks_hosted.size()), 1.0, "Barracks hosts multiple techs in real data")
	var stub := StubBuilding.new()
	stub.entity_id = 5
	stub.definition = {"building_id": &"building.barracks", "display_name": "Barracks", "trains": []}
	add_root_node(stub)
	hud.set_selection_context(_building_context(&"building.barracks", 5))
	hud.show_train_options(stub)
	hud.update_resources(999, 999, 999, 999)
	var researched_id: StringName = barracks_hosted[0]
	var locked_id: StringName = barracks_hosted[barracks_hosted.size() - 1]
	var available_id: StringName = &""
	for candidate: StringName in barracks_hosted:
		if candidate != researched_id and candidate != locked_id:
			available_id = candidate
			break
	var overrides: Dictionary = {
		researched_id: {"status": &"researched", "status_text": "Researched"},
		locked_id: {"status": &"locked", "status_text": "Requires Chain Mail"},
	}
	hud.update_research_snapshot(_snapshot_for(barracks_hosted, overrides))
	await wait_physics_frames(1)
	assert_eq(menu.get_context(), &"building")
	assert_true(menu.get_tab_ids().has(&"research"), "Barracks shows the Research tab")
	assert_false(menu.get_tab_ids().has(&"age"), "non-host Barracks has no Age tab")
	assert_false(menu.get_tab_ids().has(&"train"), "building with empty train roster has no Train tab")
	assert_eq(menu.get_active_tab(), &"research", "only tab becomes active")
	var tile_ids: Array[String] = menu.get_all_tile_ids()
	assert_eq(tile_ids.size(), barracks_hosted.size(), "Research tab lists every hosted tech")
	for tech_id: StringName in barracks_hosted:
		assert_true(tile_ids.has(String(tech_id)), "hosted tech %s present" % tech_id)
	for foreign_id: StringName in SkirmishContentRegistry.get_technology_ids():
		if barracks_hosted.has(foreign_id):
			continue
		assert_false(tile_ids.has(String(foreign_id)), "foreign tech %s never appears in Barracks" % foreign_id)
		assert_null(menu.get_tile_button(String(foreign_id)), "no button/tile for foreign tech %s" % foreign_id)
		assert_false(menu.get_tile_tooltip(String(foreign_id)).contains("Barracks"), "no leaked tooltip for %s" % foreign_id)
	var researched_button: Button = menu.get_tile_button(String(researched_id))
	assert_true(researched_button.disabled, "researched tile is not clickable")
	assert_almost_eq(researched_button.modulate.r, 1.0, 0.01, "researched tile stays distinct from dimmed (bright)")
	var researched_badge: Label = researched_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(researched_badge != null and researched_badge.text == "✓", "researched tile shows check badge")
	assert_true(menu.get_tile_tooltip(String(researched_id)).contains("Researched"), "researched tooltip state")
	var locked_button: Button = menu.get_tile_button(String(locked_id))
	assert_true(locked_button.disabled, "locked tile disabled")
	assert_true(locked_button.modulate.r < 0.75, "locked tile dimmed")
	assert_true(menu.get_tile_tooltip(String(locked_id)).contains("Requires Chain Mail"), "locked tooltip carries short reason")
	if available_id != &"":
		var available_button: Button = menu.get_tile_button(String(available_id))
		assert_false(available_button.disabled, "available affordable tile enabled")
		assert_false(hud.press_research_tile(available_id) == false, "available research click accepted")
		assert_eq(requests, [available_id], "research_requested emitted with tech id")
		assert_false(hud.press_research_tile(locked_id), "locked research click ignored")
		assert_false(hud.press_research_tile(researched_id), "researched tile click ignored")
		assert_eq(requests.size(), 1, "ignored clicks emit no request")
		# Active research progress lives on the tile + status strip.
		var active_snapshot: Dictionary = _snapshot_for(barracks_hosted, {
			researched_id: {"status": &"researched", "status_text": "Researched"},
			locked_id: {"status": &"locked", "status_text": "Requires Chain Mail"},
			available_id: {"status": &"active", "status_text": "Researching"},
			&"__snapshot__": {"active_id": available_id, "active_name": "Active Tech", "active_progress": 0.35, "active_remaining": 20.0},
		})
		hud.update_research_snapshot(active_snapshot)
		await wait_physics_frames(1)
		var active_button: Button = menu.get_tile_button(String(available_id))
		assert_true(active_button.disabled, "active research tile locked while in progress")
		assert_almost_eq(active_button.modulate.r, 1.0, 0.01, "active tile stays bright (distinct from dim)")
		var active_bar: ProgressBar = active_button.get_node_or_null(^"MiniBar") as ProgressBar
		assert_true(active_bar != null and active_bar.visible, "active research shows tile progress bar")
		assert_almost_eq(active_bar.value, 0.35, 0.01, "tile bar tracks research progress")
		var active_badge: Label = active_button.get_node_or_null(^"BadgeLabel") as Label
		assert_true(active_badge != null and active_badge.text == "35%", "tile shows percent badge")
		assert_true(menu.get_status_progress_bar().visible, "status strip shows research progress")
		assert_almost_eq(menu.get_status_progress_bar().value, 0.35, 0.01)
		assert_true(menu.get_status_label().text.contains("Researching"), "status strip says Researching")
		assert_true(menu.get_status_label().text.contains("35%"), "status strip shows percent")
		assert_eq(hud.get_active_research_text(), "Active Tech", "active research name tracked")
	# Unaffordable available tech dims with short reason and brightens live.
	hud.update_resources(0, 0, 0, 0)
	if available_id != &"":
		hud.update_research_snapshot(_snapshot_for(barracks_hosted, overrides))
		await wait_physics_frames(1)
		var broke_button: Button = hud.get_tile_button(String(available_id))
		assert_true(broke_button == null or broke_button.disabled, "unaffordable available tech is dimmed")
		if broke_button != null:
			assert_true(hud.get_tile_tooltip(String(available_id)).contains("Need"), "unaffordable research tooltip carries need")
			assert_false(hud.press_research_tile(available_id), "unaffordable research click ignored")
		hud.update_resources(999, 999, 999, 999)
		await wait_physics_frames(1)
		var rich_button: Button = hud.get_tile_button(String(available_id))
		assert_not_null(rich_button, "tech tile stays visible")
		assert_false(rich_button.disabled, "research tile brightens when affordable again")


func test_age_tab_only_on_host_building_and_progress_is_host_local() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var world: StubWorld = spawned[1] as StubWorld
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	hud.update_resources(999, 999, 999, 999)
	hud.update_age_status({
		"current_age_id": &"age.outpost", "current_age_name": "Outpost Age",
		"next_age_id": &"age.feudal", "next_age_name": "Feudal Age",
		"advancing": true, "progress": 0.6, "remaining": 8.0,
		"cost": {&"wood": 80, &"stone": 40}, "can_advance": false, "advance_visible": true,
	})
	var blacksmith_snapshot: Dictionary = _snapshot_for(world.get_technologies_for_building(&"building.blacksmith"))
	hud.update_research_snapshot(blacksmith_snapshot)
	hud.set_selection_context(_building_context(&"building.blacksmith", 7))
	await wait_physics_frames(1)
	assert_eq(menu.get_tab_ids(), [&"research"], "Blacksmith shows Research but never Age")
	assert_false(menu.get_tab_ids().has(&"age"), "age tab hidden on non-host building even while advancing")
	assert_eq(menu.get_active_tab(), &"research")
	assert_false(menu.get_status_progress_bar().visible, "age progress does not leak into Blacksmith menu")
	assert_false(menu.get_status_label().text.contains("Advancing"), "no global age progress pill")
	assert_true(menu.get_status_label().text.contains("No active research"), "non-host menu reports its own lack of active research")
	# Selecting the age host (Campfire) shows the Age tab with live progress.
	var stub := StubBuilding.new()
	stub.entity_id = 4
	stub.definition = {"building_id": &"building.campfire", "display_name": "Campfire", "trains": [&"unit.worker"]}
	add_root_node(stub)
	hud.set_selection_context(_building_context(&"building.campfire", 4))
	hud.show_train_options(stub)
	await wait_physics_frames(1)
	assert_eq(menu.get_tab_ids(), [&"train", &"age"], "Campfire hosts Train + Age only")
	assert_false(menu.get_tab_ids().has(&"research"), "Campfire hosts no technologies")
	hud.select_command_tab(&"age")
	await wait_physics_frames(1)
	var age_button: Button = menu.get_tile_button("age:age.feudal")
	assert_not_null(age_button, "advancing host shows the next-age tile")
	assert_true(age_button.disabled, "advancing age tile not clickable mid-advance")
	var age_bar: ProgressBar = age_button.get_node_or_null(^"MiniBar") as ProgressBar
	assert_true(age_bar != null and age_bar.visible, "age tile shows progress bar")
	assert_almost_eq(age_bar.value, 0.6, 0.01, "age progress tracked")
	var age_badge: Label = age_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(age_badge != null and age_badge.text == "60%", "age tile shows percent")
	assert_true(menu.get_status_progress_bar().visible, "campfire status strip shows advance progress")
	assert_true(menu.get_status_label().text.contains("Advancing"), "status strip names advance")
	# When the world host changes, the Age tab follows the world helper.
	world.age_host = &"building.blacksmith"
	hud.set_selection_context(_building_context(&"building.blacksmith", 7))
	await wait_physics_frames(1)
	assert_true(menu.get_tab_ids().has(&"age"), "Age tab follows get_age_host_building_id from the world")
	assert_true(menu.get_tab_ids().has(&"research"), "host still keeps its Research tab")
	world.age_host = &"building.campfire"
	hud.set_selection_context(_building_context(&"building.blacksmith", 7))
	hud.set_selection_context(_building_context(&"building.barracks", 5))
	await wait_physics_frames(1)
	assert_false(menu.get_tab_ids().has(&"age"), "Age tab disappears once the building is not the host")


func test_multi_selection_and_foreign_or_node_identity_cards() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	hud.set_selection_chips([
		{"unit_id": &"unit.militia", "icon_key": &"unit.militia", "label": "Militia", "count": 3},
		{"unit_id": &"unit.archer", "icon_key": &"unit.archer", "label": "Archer", "count": 2},
	], 0)
	hud.set_selection_context({
		"empty": false, "kind": "multi", "owner": "own", "context_key": "multi:1,2,3,4,5",
		"icon_key": &"action.focus", "kicker": "Your Units", "title": "Militia ×3 · Archer ×2",
		"hp_current": 260.0, "hp_max": 300.0, "health_text": "HP 260 / 300",
		"status": "Melee 3 · Ranged 2", "has_own_worker": false, "show_focus": true,
		"chips_overflow": 0,
	})
	await wait_physics_frames(1)
	assert_eq(menu.get_context(), &"multi", "multi-selection uses grid icon overview")
	assert_eq(menu.get_view().get("mode", ""), "grid", "multi-selection uses tile grid")
	assert_eq(menu.get_tile_ids(), ["multi:0", "multi:1"], "one tile per distinct unit type")
	var militia_button: Button = menu.get_tile_button("multi:0")
	assert_not_null(militia_button, "grouped militia tile exists")
	var badge: Label = militia_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(badge != null and badge.text == "×3", "grouped tile shows unit count badge")
	assert_eq(menu.get_tabs().size() if menu.has_method("get_tabs") else menu.get_tab_ids().size(), 0, "multi-selection has no action tabs")
	assert_true(menu.get_header_name_label().text.contains("Militia"), "header names the group")
	assert_true(menu.get_header_hp_bar().visible, "header shows group HP bar")
	assert_almost_eq(menu.get_header_hp_bar().value, 260.0 / 300.0, 0.01, "group HP bar tracks totals")
	var enemy_entries: Dictionary = {
		"empty": false, "kind": "unit", "owner": "enemy", "context_key": "unit:88:1",
		"icon_key": &"unit.swordsman", "kicker": "Enemy Unit", "title": "Swordsman",
		"hp_current": 40.0, "hp_max": 120.0, "health_text": "HP 40 / 120",
		"status": "Attacking\nCounter with: Archer", "has_own_worker": false, "show_focus": true,
	}
	hud.set_selection_context(enemy_entries)
	await wait_physics_frames(1)
	assert_eq(menu.get_context(), &"card", "enemy unit shows identity card only")
	assert_eq(menu.get_tab_ids().size(), 0, "enemy card has no tabs")
	assert_eq(menu.get_view().get("mode", ""), "list")
	assert_eq(menu.get_header_kicker_label().text, "Enemy Unit")
	assert_eq(menu.get_header_status_label().text, "Attacking", "header keeps first status line only")
	assert_true(menu.get_header_status_label().tooltip_text.contains("Counter with"), "full status in tooltip")
	assert_eq(menu.get_all_tile_ids().size(), 1, "card body skips the status line the header already shows")
	assert_eq(str(menu.get_tile_data("info:0").get("text", "")), "Counter with: Archer", "card body carries the counter hint")
	assert_false(menu.get_pager_label().is_visible_in_tree(), "single-page identity card hides the pager")
	var node_context: Dictionary = {
		"empty": false, "kind": "resource_node", "owner": "neutral", "context_key": "resource_node:31:1",
		"icon_key": &"resource.wood", "kicker": "Resource Node", "title": "Birch Tree",
		"hp_current": 0.0, "hp_max": 0.0, "health_text": "",
		"status": "Tree deposit  ·  142 / 142 remaining", "has_own_worker": false, "show_focus": true,
	}
	hud.set_selection_context(node_context)
	await wait_physics_frames(1)
	assert_eq(menu.get_context(), &"card", "resource node shows identity card only")
	assert_eq(menu.get_tab_ids().size(), 0)
	assert_false(menu.get_header_hp_bar().visible, "resource node hides HP bar")
	assert_eq(menu.get_header_status_label().text, "Tree deposit  ·  142 / 142 remaining", "node remaining amount shown")
	assert_eq(menu.get_header_icon().texture, SkirmishHudIcons.get_icon(&"resource.wood"), "node header uses resource icon")
