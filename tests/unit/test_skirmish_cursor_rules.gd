extends "res://tests/framework/test_case.gd"
## Headless unit tests for SkirmishCursorRules (pure context-cursor mapping)
## and the static cursor asset table of SkirmishCursorController.

const RULES := preload("res://scripts/presentation/skirmish/skirmish_cursor_rules.gd")
const CTRL := preload("res://scripts/presentation/skirmish/skirmish_cursor_controller.gd")


class StubUnitDefinition extends RefCounted:
	var naval: bool = false

	func is_naval() -> bool:
		return naval


class StubBuildingDefinition extends RefCounted:
	var trains: Array = []
	var dropoff_kinds: Array = []


class StubWorld extends RefCounted:
	var naval_ids: Array[StringName] = []

	func get_unit_definition(unit_id: StringName) -> Variant:
		if not naval_ids.has(unit_id) and unit_id != &"unit.land":
			return null
		var definition := StubUnitDefinition.new()
		definition.naval = naval_ids.has(unit_id) and unit_id != &"unit.land"
		return definition


func _ctx() -> RULES.CursorContext:
	return RULES.CursorContext.new()


func _worker_ctx() -> RULES.CursorContext:
	var context: RULES.CursorContext = _ctx()
	context.own_unit_count = 1
	context.own_worker_count = 1
	return context


func _militia_ctx() -> RULES.CursorContext:
	var context: RULES.CursorContext = _ctx()
	context.own_unit_count = 1
	return context


func _resource(context: RULES.CursorContext, kind: StringName, gatherable: bool = true, live_sheep: bool = false) -> void:
	context.hover_kind = RULES.KIND_RESOURCE_NODE
	context.hover_resource_kind = kind
	context.hover_resource_gatherable = gatherable
	context.hover_resource_live_sheep = live_sheep


func _building(context: RULES.CursorContext, owned: bool, enemy: bool = false) -> void:
	context.hover_kind = RULES.KIND_BUILDING
	context.hover_owned = owned
	context.hover_enemy = enemy


func test_cursor_catalog_and_texture_assets_are_complete() -> void:
	assert_eq(RULES.ALL_CURSORS.size(), 12, "twelve semantic cursors (default + eleven icons)")
	assert_eq(RULES.ALL_CURSORS[0], RULES.CURSOR_DEFAULT, "default arrow stays first")
	var seen: Array[StringName] = []
	for cursor_id: StringName in RULES.ALL_CURSORS:
		assert_false(seen.has(cursor_id), "cursor id %s is unique" % String(cursor_id))
		seen.append(cursor_id)
		assert_true(RULES.is_known_cursor(cursor_id), "%s is known" % String(cursor_id))
	assert_false(RULES.is_known_cursor(&"nope"), "unknown ids are rejected")
	assert_false(CTRL.TEXTURE_PATHS.has(RULES.CURSOR_DEFAULT), "default uses the system arrow")
	assert_eq(CTRL.TEXTURE_PATHS.size(), RULES.ALL_CURSORS.size() - 1, "every custom cursor has one icon")
	for cursor_id: StringName in RULES.ALL_CURSORS:
		if cursor_id == RULES.CURSOR_DEFAULT:
			continue
		assert_true(CTRL.TEXTURE_PATHS.has(cursor_id), "%s has a texture path" % String(cursor_id))
		var path: String = String(CTRL.TEXTURE_PATHS.get(cursor_id, ""))
		assert_true(path.begins_with("res://assets/ui/cursors/"), "%s lives in the cursor asset folder" % String(cursor_id))
		assert_true(ResourceLoader.exists(path), "%s exists: %s" % [String(cursor_id), path])
		var texture: Texture2D = load(path) as Texture2D
		assert_not_null(texture, "%s loads as Texture2D" % String(cursor_id))
		if texture != null:
			assert_eq(texture.get_size(), Vector2(48.0, 48.0), "%s is authored at 48x48" % String(cursor_id))
		var hotspot: Vector2i = CTRL.HOTSPOTS.get(cursor_id, Vector2i(-1, -1)) as Vector2i
		assert_true(hotspot.x >= 0 and hotspot.x <= 48 and hotspot.y >= 0 and hotspot.y <= 48, "%s hotspot inside the icon" % String(cursor_id))


func test_default_when_idle_disabled_or_ui_hovered() -> void:
	assert_eq(RULES.resolve(_ctx()), RULES.CURSOR_DEFAULT, "nothing selected + empty hover is default")
	assert_eq(RULES.resolve(null), RULES.CURSOR_DEFAULT, "null context is default")
	var disabled: RULES.CursorContext = _worker_ctx()
	_resource(disabled, &"tree")
	disabled.commands_enabled = false
	assert_eq(RULES.resolve(disabled), RULES.CURSOR_DEFAULT, "disabled commands (pause/match over) force default")
	var ui: RULES.CursorContext = _worker_ctx()
	_resource(ui, &"tree")
	ui.ui_hovered = true
	assert_eq(RULES.resolve(ui), RULES.CURSOR_DEFAULT, "HUD/UI hover always shows default")
	var both: RULES.CursorContext = _worker_ctx()
	_resource(both, &"tree")
	both.commands_enabled = false
	both.ui_hovered = true
	assert_eq(RULES.resolve(both), RULES.CURSOR_DEFAULT)
	var empty_hover: RULES.CursorContext = _worker_ctx()
	assert_eq(RULES.resolve(empty_hover), RULES.CURSOR_DEFAULT, "empty ground with units selected stays default (move)")


func test_build_placement_mode_uses_hammer_or_not_allowed() -> void:
	var context: RULES.CursorContext = _worker_ctx()
	_resource(context, &"tree")
	context.build_mode = true
	context.build_valid = true
	assert_eq(RULES.resolve(context), RULES.CURSOR_BUILD, "valid ghost shows the hammer even over a tree")
	context.build_valid = false
	assert_eq(RULES.resolve(context), RULES.CURSOR_INVALID, "invalid ghost shows not-allowed")
	context.ui_hovered = true
	assert_eq(RULES.resolve(context), RULES.CURSOR_DEFAULT, "UI hover beats build mode")
	context.ui_hovered = false
	context.commands_enabled = false
	assert_eq(RULES.resolve(context), RULES.CURSOR_DEFAULT, "disabled commands beat build mode")


func test_hero_mode_aim_target_shows_sword_only_when_live() -> void:
	var context: RULES.CursorContext = _ctx()
	context.hero_mode = true
	assert_eq(RULES.resolve(context), RULES.CURSOR_DEFAULT, "hero camera without aim target is default")
	context.hero_aim_enemy = true
	assert_eq(RULES.resolve(context), RULES.CURSOR_ATTACK, "valid visible aim target shows the sword")
	context.commands_enabled = false
	assert_eq(RULES.resolve(context), RULES.CURSOR_DEFAULT, "paused/disabled hero mode falls back to default")


func test_worker_resource_cursors_follow_tool_family() -> void:
	for kind: StringName in [&"tree", &"wood", &"logs"]:
		var wood: RULES.CursorContext = _worker_ctx()
		_resource(wood, kind)
		assert_eq(RULES.resolve(wood), RULES.CURSOR_GATHER_WOOD, "%s -> axe" % String(kind))
	for kind: StringName in [&"stone", &"gold", &"iron"]:
		var stone: RULES.CursorContext = _worker_ctx()
		_resource(stone, kind)
		assert_eq(RULES.resolve(stone), RULES.CURSOR_GATHER_STONE, "%s -> pickaxe" % String(kind))
	for kind: StringName in [&"berry", &"fish", &"deer", &"boar", &"sheep"]:
		var food: RULES.CursorContext = _worker_ctx()
		_resource(food, kind)
		assert_eq(RULES.resolve(food), RULES.CURSOR_GATHER_FOOD, "%s -> basket" % String(kind))
	var sheep: RULES.CursorContext = _worker_ctx()
	_resource(sheep, &"sheep", true, true)
	assert_eq(RULES.resolve(sheep), RULES.CURSOR_CARRY, "live sheep is carried with the grab hand")
	var depleted: RULES.CursorContext = _worker_ctx()
	_resource(depleted, &"tree", false)
	assert_eq(RULES.resolve(depleted), RULES.CURSOR_DEFAULT, "depleted node falls back to default")
	var unknown: RULES.CursorContext = _worker_ctx()
	_resource(unknown, &"mana_crystal")
	assert_eq(RULES.resolve(unknown), RULES.CURSOR_DEFAULT, "unknown resource kind stays default")
	var hidden: RULES.CursorContext = _worker_ctx()
	_resource(hidden, &"tree")
	hidden.hover_visible = false
	assert_eq(RULES.resolve(hidden), RULES.CURSOR_DEFAULT, "fog-hidden resource stays default")
	for kind: StringName in [&"tree", &"stone", &"berry"]:
		var soldier: RULES.CursorContext = _militia_ctx()
		_resource(soldier, kind)
		assert_eq(RULES.resolve(soldier), RULES.CURSOR_DEFAULT, "military-only selection cannot gather %s" % String(kind))


func test_worker_building_cursors_build_field_and_deliver() -> void:
	var site: RULES.CursorContext = _worker_ctx()
	_building(site, true)
	site.hover_building_incomplete = true
	assert_eq(RULES.resolve(site), RULES.CURSOR_BUILD, "own incomplete site assigns build (hammer)")
	var field: RULES.CursorContext = _worker_ctx()
	_building(field, true)
	field.hover_building_field_ready = true
	assert_eq(RULES.resolve(field), RULES.CURSOR_GATHER_FOOD, "ready own field is tended with the basket")
	var deliver: RULES.CursorContext = _worker_ctx()
	_building(deliver, true)
	deliver.hover_building_dropoff = true
	deliver.hover_dropoff_kinds = [&"wood", &"stone", &"gold", &"food"]
	deliver.carried_kinds = [&"wood"]
	assert_eq(RULES.resolve(deliver), RULES.CURSOR_DELIVER, "carrying worker over own drop-off shows the sack")
	deliver.carried_kinds = [&"wood", &"stone"]
	assert_eq(RULES.resolve(deliver), RULES.CURSOR_DELIVER, "mixed compatible cargo still delivers")
	deliver.hover_dropoff_kinds = [&"wood", &"stone", &"gold"]
	deliver.carried_kinds = [&"wood"]
	assert_eq(RULES.resolve(deliver), RULES.CURSOR_DELIVER, "resource camp accepts wood")
	deliver.carried_kinds = [&"wood", &"food"]
	assert_eq(RULES.resolve(deliver), RULES.CURSOR_DEFAULT, "any incompatible carried kind rejects the batch")
	deliver.hover_dropoff_kinds = [&"wood"]
	deliver.carried_kinds = []
	assert_eq(RULES.resolve(deliver), RULES.CURSOR_DEFAULT, "empty cargo shows no deliver cursor")
	var plain: RULES.CursorContext = _worker_ctx()
	_building(plain, true)
	assert_eq(RULES.resolve(plain), RULES.CURSOR_DEFAULT, "own finished non-dropoff building is default")
	var soldier: RULES.CursorContext = _militia_ctx()
	_building(soldier, true)
	soldier.hover_building_incomplete = true
	assert_eq(RULES.resolve(soldier), RULES.CURSOR_DEFAULT, "military units cannot assign build")


func test_enemy_targets_show_sword_and_hidden_ones_are_default() -> void:
	for setup: String in ["worker_unit", "worker_building", "militia_unit", "militia_building"]:
		var context: RULES.CursorContext = _worker_ctx() if setup.begins_with("worker") else _militia_ctx()
		if setup.ends_with("building"):
			_building(context, false, true)
		else:
			context.hover_kind = RULES.KIND_UNIT
			context.hover_enemy = true
		assert_eq(RULES.resolve(context), RULES.CURSOR_ATTACK, "%s vs enemy -> sword" % setup)
		context.hover_visible = false
		assert_eq(RULES.resolve(context), RULES.CURSOR_DEFAULT, "%s fog-hidden enemy -> default" % setup)
	var own_unit: RULES.CursorContext = _militia_ctx()
	own_unit.hover_kind = RULES.KIND_UNIT
	assert_eq(RULES.resolve(own_unit), RULES.CURSOR_DEFAULT, "own unit hover is default")
	var neutral_building: RULES.CursorContext = _worker_ctx()
	_building(neutral_building, false)
	assert_eq(RULES.resolve(neutral_building), RULES.CURSOR_DEFAULT, "neutral/foreign-flagless building is default")
	var enemy_over_own_priority: RULES.CursorContext = _worker_ctx()
	_building(enemy_over_own_priority, false, true)
	enemy_over_own_priority.carried_kinds = [&"wood"]
	enemy_over_own_priority.hover_dropoff_kinds = [&"wood"]
	assert_eq(RULES.resolve(enemy_over_own_priority), RULES.CURSOR_ATTACK, "non-owned building is never a worker job")
	var enemy_unit_with_cargo: RULES.CursorContext = _worker_ctx()
	enemy_unit_with_cargo.hover_kind = RULES.KIND_UNIT
	enemy_unit_with_cargo.hover_enemy = true
	enemy_unit_with_cargo.carried_kinds = [&"wood"]
	assert_eq(RULES.resolve(enemy_unit_with_cargo), RULES.CURSOR_ATTACK, "carrying worker over enemy unit attacks")


func test_building_only_selection_shows_rally_flag_over_valid_ground() -> void:
	var rally: RULES.CursorContext = _ctx()
	rally.own_building_count = 1
	rally.rally_ready = true
	assert_eq(RULES.resolve(rally), RULES.CURSOR_RALLY, "own producer + empty valid ground -> flag")
	rally.ground_valid = false
	assert_eq(RULES.resolve(rally), RULES.CURSOR_DEFAULT, "no ground under the mouse -> default")
	rally.ground_valid = true
	rally.hover_kind = RULES.KIND_RESOURCE_NODE
	rally.hover_resource_kind = &"tree"
	rally.hover_resource_gatherable = true
	assert_eq(RULES.resolve(rally), RULES.CURSOR_DEFAULT, "rally flag only on empty ground")
	var not_ready: RULES.CursorContext = _ctx()
	not_ready.own_building_count = 1
	assert_eq(RULES.resolve(not_ready), RULES.CURSOR_DEFAULT, "non-production/incomplete building never shows the flag")
	var mixed_units: RULES.CursorContext = _worker_ctx()
	mixed_units.own_building_count = 1
	mixed_units.rally_ready = true
	assert_eq(RULES.resolve(mixed_units), RULES.CURSOR_DEFAULT, "own units keep command priority over building rally")
	var empty: RULES.CursorContext = _ctx()
	assert_eq(RULES.resolve(empty), RULES.CURSOR_DEFAULT, "no selection -> default")


func test_pure_helpers_match_world_rules() -> void:
	assert_eq(RULES.resource_cursor_for_kind(&"tree"), RULES.CURSOR_GATHER_WOOD)
	assert_eq(RULES.resource_cursor_for_kind(&"gold"), RULES.CURSOR_GATHER_STONE)
	assert_eq(RULES.resource_cursor_for_kind(&"berry"), RULES.CURSOR_GATHER_FOOD)
	assert_eq(RULES.resource_cursor_for_kind(&"unknown"), RULES.CURSOR_DEFAULT)
	assert_true(RULES.dropoff_accepts([&"wood", &"food"], &"wood"))
	assert_false(RULES.dropoff_accepts([&"food"], &"wood"))
	assert_false(RULES.dropoff_accepts([&"wood"], &""), "empty cargo kind is never accepted")
	assert_false(RULES.can_deliver_cargo([], [&"wood"]), "non-dropoff accepts nothing")
	assert_false(RULES.can_deliver_cargo([&"wood"], []), "nothing carried -> no deliver")
	assert_true(RULES.can_deliver_cargo([&"wood", &"food"], [&"wood", &"food"]))
	assert_false(RULES.can_deliver_cargo([&"food"], [&"wood", &"food"]))
	var dock := StubBuildingDefinition.new()
	dock.trains = [&"unit.fishing_boat", &"unit.warship"]
	var land := StubBuildingDefinition.new()
	land.trains = [&"unit.worker"]
	var none := StubBuildingDefinition.new()
	var world := StubWorld.new()
	world.naval_ids = [&"unit.fishing_boat", &"unit.warship"]
	assert_true(RULES.is_producer_definition(dock), "definition with trains is a producer")
	assert_false(RULES.is_producer_definition(none), "definition without trains is not a producer")
	assert_false(RULES.is_producer_definition(null), "null definition is not a producer")
	assert_true(RULES.is_naval_producer(dock, world), "all-naval producer detected")
	assert_false(RULES.is_naval_producer(land, world), "land producer detected")
	assert_false(RULES.is_naval_producer(none, world), "empty producer is not naval")
	assert_false(RULES.is_naval_producer(dock, null), "missing world falls back to land producer")


func _selected_land_ship_ctx(land_count: int, ship_count: int) -> RULES.CursorContext:
	var context: RULES.CursorContext = _ctx()
	context.own_unit_count = land_count + ship_count
	context.selected_land_unit_count = land_count
	context.selected_ship_count = ship_count
	return context


func test_transport_embark_cursor_and_hints_follow_selection_and_capacity() -> void:
	var context: RULES.CursorContext = _selected_land_ship_ctx(2, 0)
	context.hover_kind = RULES.KIND_UNIT
	context.hover_owned = true
	context.hover_visible = true
	context.hover_own_ship = true
	context.hover_ship_free_slots = 3
	assert_eq(RULES.resolve(context), RULES.CURSOR_EMBARK, "land units over an own ship with free slots show embark")
	assert_eq(RULES.resolve_hint(context, RULES.CURSOR_EMBARK), RULES.HINT_EMBARK, "embark hint text")
	assert_eq(RULES.resolve_hint(context, RULES.CURSOR_DEFAULT), "", "no hint for plain default cursor")
	# Worker + land units selected still embarks (own workers are land units too).
	context.own_worker_count = 1
	assert_eq(RULES.resolve(context), RULES.CURSOR_EMBARK, "worker+land selection keeps embark cursor")
	# Full ship resolves to the invalid cursor with an explanatory hint.
	context.hover_ship_free_slots = 0
	assert_eq(RULES.resolve(context), RULES.CURSOR_INVALID, "full ship shows not-allowed")
	assert_eq(RULES.resolve_hint(context, RULES.CURSOR_INVALID), RULES.HINT_SHIP_FULL, "full ship hint explains capacity")
	# Hovering an own non-ship/non-own unit stays default, enemy stays sword.
	context.hover_own_ship = false
	assert_eq(RULES.resolve(context), RULES.CURSOR_DEFAULT, "own land unit hover is default")
	context.hover_owned = false
	context.hover_enemy = true
	assert_eq(RULES.resolve(context), RULES.CURSOR_ATTACK, "enemy unit keeps attack cursor")
	# UI hovered / disabled still default.
	var ui: RULES.CursorContext = _selected_land_ship_ctx(2, 0)
	ui.hover_kind = RULES.KIND_UNIT
	ui.hover_owned = true
	ui.hover_own_ship = true
	ui.hover_ship_free_slots = 1
	ui.ui_hovered = true
	assert_eq(RULES.resolve(ui), RULES.CURSOR_DEFAULT, "UI hover beats embark cursor")
	ui.ui_hovered = false
	ui.commands_enabled = false
	assert_eq(RULES.resolve(ui), RULES.CURSOR_DEFAULT, "disabled commands beat embark cursor")


func test_transport_landing_cursor_requires_loaded_ship_only_and_valid_target() -> void:
	var context: RULES.CursorContext = _selected_land_ship_ctx(0, 1)
	context.selected_ship_has_cargo = true
	context.hover_landing_valid = true
	assert_eq(RULES.resolve(context), RULES.CURSOR_LAND, "loaded ship over valid ground shows landing cursor")
	assert_eq(RULES.resolve_hint(context, RULES.CURSOR_LAND), RULES.HINT_LAND, "landing hint text")
	context.hover_landing_valid = false
	assert_eq(RULES.resolve(context), RULES.CURSOR_DEFAULT, "invalid shore stays default")
	context.hover_landing_valid = true
	context.selected_ship_has_cargo = false
	assert_eq(RULES.resolve(context), RULES.CURSOR_DEFAULT, "empty ship has no landing cursor")
	# Own Dock hover works the same way for loaded ship-only selections.
	var dock: RULES.CursorContext = _selected_land_ship_ctx(0, 1)
	dock.selected_ship_has_cargo = true
	dock.hover_landing_valid = true
	dock.hover_kind = RULES.KIND_BUILDING
	dock.hover_owned = true
	dock.hover_visible = true
	assert_eq(RULES.resolve(dock), RULES.CURSOR_LAND, "loaded ship over valid own Dock shows landing cursor")
	dock.hover_owned = false
	assert_eq(RULES.resolve(dock), RULES.CURSOR_DEFAULT, "enemy building never shows landing cursor")
	# Mixed land+ship selection never uses the ship-only landing cursor.
	var mixed: RULES.CursorContext = _selected_land_ship_ctx(1, 1)
	mixed.selected_ship_has_cargo = true
	mixed.hover_landing_valid = true
	assert_eq(RULES.resolve(mixed), RULES.CURSOR_DEFAULT, "mixed selection keeps normal move semantics")
	# Resource hover with ships-only selection stays default (no gather cursors).
	var fish: RULES.CursorContext = _selected_land_ship_ctx(0, 1)
	fish.selected_ship_has_cargo = true
	fish.hover_kind = RULES.KIND_RESOURCE_NODE
	fish.hover_resource_kind = &"fish"
	fish.hover_resource_gatherable = true
	fish.hover_landing_valid = true
	assert_eq(RULES.resolve(fish), RULES.CURSOR_DEFAULT, "ships-only resource hover is not a gather/landing cursor")


func test_loaded_ship_blocked_landing_hint_only_for_ship_only_selection() -> void:
	var context: RULES.CursorContext = _selected_land_ship_ctx(0, 1)
	context.selected_ship_has_cargo = true
	context.hover_landing_blocked = true
	assert_eq(RULES.resolve(context), RULES.CURSOR_DEFAULT, "blocked dry landing keeps the default cursor")
	assert_eq(
		RULES.resolve_hint(context, RULES.CURSOR_DEFAULT),
		RULES.HINT_NO_LANDING,
		"blocked dry landing explains there is no land spot"
	)
	context.hover_landing_valid = true
	assert_eq(RULES.resolve_hint(context, RULES.CURSOR_LAND), RULES.HINT_LAND, "valid landing keeps its hint")
	context.hover_landing_valid = false
	context.hover_landing_blocked = false
	assert_eq(RULES.resolve_hint(context, RULES.CURSOR_DEFAULT), "", "no blocked flag -> no landing hint")
	var mixed: RULES.CursorContext = _selected_land_ship_ctx(1, 1)
	mixed.selected_ship_has_cargo = true
	mixed.hover_landing_blocked = true
	assert_eq(
		RULES.resolve_hint(mixed, RULES.CURSOR_DEFAULT), "",
		"mixed selection never shows the ship-only landing failure hint"
	)
