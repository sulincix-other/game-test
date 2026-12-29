extends "res://tests/framework/test_case.gd"
## Pure/headless tests for multi-building HUD selection, merged command menu
## rules (train/research/upgrade dedupe + owner ids) and tile intent routing.

const RULES: GDScript = preload("res://scripts/presentation/skirmish/hud_multi_building_rules.gd")
const HANDLERS: GDScript = preload("res://scripts/presentation/skirmish/hud_menu_handlers.gd")
const MENU_STATE: GDScript = preload("res://scripts/presentation/skirmish/hud_menu_state.gd")
const SELECTION_PRESENTER: GDScript = preload("res://scripts/presentation/skirmish/hud_multi_selection_presenter.gd")


class FakeDef:
	extends Resource
	var building_id: StringName = &""
	var display_name: String = ""
	var trains: Array = []
	var upgrade_options: Array = []
	var upgrades_to: StringName = &""
	var field_food_capacity: float = 0.0
	var income_gold_per_second: float = 0.0
	var income_food_per_second: float = 0.0
	var dropoff_kinds: Array = []


class FakeBuilding:
	extends RefCounted
	var entity_id: int = 0
	var owner_player_id: int = 1
	var definition: FakeDef = null
	var constructed: bool = true
	var upgrading: bool = false
	var upgrade_progress: float = 0.0
	var upgrade_target_id: StringName = &""
	var health: float = 400.0
	var max_health: float = 400.0

	func get_entity_kind() -> StringName:
		return &"building"

	func get_definition() -> Variant:
		return definition

	func get_display_name() -> String:
		return definition.display_name if definition != null else "Building"

	func is_constructed() -> bool:
		return constructed

	func get_construction_progress() -> float:
		return 1.0 if constructed else 0.5

	func is_upgrading() -> bool:
		return upgrading

	func get_upgrade_progress() -> float:
		return upgrade_progress

	func get_upgrade_target_id() -> StringName:
		return upgrade_target_id

	func get_health() -> float:
		return health

	func get_max_health() -> float:
		return max_health


class FakeWorld:
	extends RefCounted
	var entities: Dictionary = {}
	var options: Dictionary = {}
	var techs: Dictionary = {}
	var queues: Dictionary = {}

	func get_entity_by_id(entity_id: int) -> Variant:
		return entities.get(entity_id)

	func get_upgrade_options(entity_id: int, _player_id: int = 0) -> Array:
		return options.get(entity_id, []) as Array

	func get_technologies_for_building(building_id: StringName) -> Array:
		return techs.get(building_id, []) as Array

	func get_age_host_building_id(_player_id: int) -> StringName:
		return &"building.town_center"

	func can_recall_hero(_player_id: int) -> Dictionary:
		return {"ok": false, "reason": &"hero_alive"}

	func get_production_queue_entries(entity_id: int) -> Array:
		return queues.get(entity_id, []) as Array

	func get_production_progress(_entity_id: int) -> float:
		return 0.0


class FakeHost:
	extends RefCounted
	signal research_requested(tech_id: StringName)
	signal upgrade_requested(building_entity_id: int)
	signal upgrade_option_requested(building_entity_id: int, target_id: StringName)

	var defs: Dictionary = {}
	var world: FakeWorld = FakeWorld.new()
	var _selection_ctx: Dictionary = {}
	var _local_player_id: int = 1
	var _world: Variant = null
	var _controls_visible: bool = true
	var _research_entries: Array = []
	var _research_active_id: StringName = &""
	var _research_active_name: String = ""
	var _research_active_progress: float = 0.0
	var _research_active_remaining: float = 0.0
	var _next_age_name: String = "Feudal Age"
	var _age_advance_visible: bool = true
	var _tile_data: Dictionary = {}
	var _upgrade_entity_id: int = 0
	var _upgrade_tile_options: Dictionary = {}

	func _init() -> void:
		_world = world

	func get_tile_data(tile_id: String) -> Dictionary:
		return _tile_data.get(tile_id, {}) as Dictionary

	func _lookup_definition(method_name: StringName, content_id: StringName) -> Variant:
		if method_name == &"get_building_definition":
			return defs.get(content_id)
		return null

	func _building_display_name(building_id: StringName) -> String:
		var definition: Variant = defs.get(building_id)
		if definition != null:
			return str((definition as FakeDef).display_name)
		return String(building_id)

	func _def_get(definition: Variant, key: String, fallback: Variant = null) -> Variant:
		if definition == null:
			return fallback
		var value: Variant = (definition as Object).get(key)
		return value if value != null else fallback

	func _world_call(method_name: StringName, args: Array = []) -> Variant:
		if _world == null or not _world.has_method(method_name):
			return null
		return _world.callv(method_name, args)

	func _world_has_upgrade_options() -> bool:
		return _world != null and _world.has_method(&"get_upgrade_options")

	func _hero_recall_supported() -> bool:
		return _world != null and _world.has_method(&"can_recall_hero")

	func get_age_icon_key() -> StringName:
		return &"age.outpost"

	func _host_building_tech_ids(building_id: StringName) -> Array[StringName]:
		var out: Array[StringName] = []
		var raw: Variant = _world_call(&"get_technologies_for_building", [building_id])
		if raw is Array:
			for entry: Variant in raw as Array:
				out.append(StringName(str(entry)))
		return out

	func _normalize_upgrade_option(raw: Dictionary) -> Dictionary:
		var name_text: String = str(raw.get("name", raw.get("display_name", ""))).strip_edges()
		if name_text.is_empty():
			return {}
		var target_id: StringName = StringName(str(raw.get("target_id", &"")))
		var option_id: StringName = StringName(str(raw.get("option_id", &"")))
		return {
			"option_id": option_id if option_id != &"" else target_id,
			"target_id": target_id, "name": name_text,
			"cost": (raw.get("cost", {}) as Dictionary).duplicate(true),
			"time": float(raw.get("time", 0.0)),
			"available": bool(raw.get("available", true)),
			"reason": StringName(str(raw.get("reason", &""))),
			"reason_text": str(raw.get("reason_text", "")),
			"legacy": false,
		}


func _descriptor(
	entity_id: int, building_id: StringName, name: String, hp: float = 400.0
) -> Dictionary:
	return {
		"entity_id": entity_id, "building_id": building_id, "display_name": name,
		"hp_current": hp, "hp_max": 400.0, "constructed": true,
		"build_progress": 1.0, "category": "Military", "features": ["Trains"],
	}


func test_selection_context_groups_chips_title_and_stable_key() -> void:
	var mixed: Array[Dictionary] = [
		_descriptor(10, &"building.barracks", "Barracks"),
		_descriptor(20, &"building.archery_range", "Archery Range"),
		_descriptor(30, &"building.barracks", "Barracks"),
	]
	var built: Dictionary = RULES.build_selection_context(mixed, 1)
	var ctx: Dictionary = built.get("context", {}) as Dictionary
	var chips: Array = built.get("chips", []) as Array
	assert_eq(str(ctx.get("kind", "")), "buildings")
	assert_eq(str(ctx.get("kicker", "")), "Your Buildings")
	assert_eq(str(ctx.get("title", "")), "Barracks ×2 · Archery Range")
	assert_eq(ctx.get("building_ids", []), [10, 20, 30] as Array[int])
	assert_eq(ctx.get("building_types", []), [
		&"building.barracks", &"building.archery_range", &"building.barracks",
	] as Array[StringName])
	assert_eq(int(ctx.get("primary_entity_id", 0)), 10)
	assert_eq(StringName(str(ctx.get("primary_building_id", &""))), &"building.barracks")
	assert_eq(int(chips.size()), 2)
	assert_eq(int((chips[0] as Dictionary).get("count", 0)), 2)
	assert_eq(int((chips[1] as Dictionary).get("count", 0)), 1)
	assert_almost_eq(float(ctx.get("hp_current", 0.0)), 1200.0, 0.001)
	assert_true(str(ctx.get("status", "")).contains("Military"))
	var reversed: Array[Dictionary] = [mixed[2], mixed[1], mixed[0]]
	var built_reversed: Dictionary = RULES.build_selection_context(reversed, 1)
	assert_eq(
		str((built_reversed.get("context", {}) as Dictionary).get("context_key", "")),
		str(ctx.get("context_key", "")), "context key stable by sorted ids/types"
	)


func test_merge_train_and_queues_across_mixed_buildings() -> void:
	var entries: Array[Dictionary] = [
		{"entity_id": 10, "constructed": true, "unit_ids": [&"unit.militia", &"unit.spearman"]},
		{"entity_id": 30, "constructed": true, "unit_ids": [&"unit.militia"]},
		{"entity_id": 20, "constructed": true, "unit_ids": [&"unit.archer"]},
		{"entity_id": 40, "constructed": true, "unit_ids": []},
		{"entity_id": 50, "constructed": false, "unit_ids": [&"unit.worker"]},
	]
	var merged: Array[StringName] = RULES.merge_train_unit_ids(entries)
	assert_eq(merged, [&"unit.militia", &"unit.spearman", &"unit.archer"] as Array[StringName])
	assert_eq(RULES.train_owner_entity_ids(&"unit.militia", entries), [10, 30] as Array[int])
	assert_eq(RULES.train_owner_entity_ids(&"unit.archer", entries), [20] as Array[int])
	var full_queue: Array = [{"unit_id": &"unit.militia"}, {"unit_id": &"unit.militia"}, {"unit_id": &"unit.militia"}]
	var room_queue: Array = [{"unit_id": &"unit.militia"}]
	var closed: Dictionary = RULES.summarize_train_queues(&"unit.militia", [
		{"entity_id": 10, "queue": full_queue, "progress": 0.4},
		{"entity_id": 30, "queue": full_queue, "progress": 0.1},
	], 3)
	assert_false(bool(closed.get("any_room", true)), "all eligible queues full")
	assert_eq(int(closed.get("queued_count", 0)), 6)
	assert_eq(int(closed.get("active_entity_id", 0)), 10)
	var open_summary: Dictionary = RULES.summarize_train_queues(&"unit.militia", [
		{"entity_id": 10, "queue": full_queue, "progress": 0.4},
		{"entity_id": 30, "queue": room_queue, "progress": 0.1},
	], 3)
	assert_true(bool(open_summary.get("any_room", false)), "one eligible building has room")
	assert_eq(int(open_summary.get("queued_count", 0)), 4)


func test_merge_research_and_upgrade_owner_contract() -> void:
	var tech_entries: Array[Dictionary] = [
		{"entity_id": 10, "constructed": true, "tech_ids": [&"tech.iron_weapons", &"tech.chain_mail"]},
		{"entity_id": 20, "constructed": true, "tech_ids": [&"tech.bodkin_arrow", &"tech.iron_weapons"]},
		{"entity_id": 30, "constructed": false, "tech_ids": [&"tech.agriculture"]},
	]
	assert_eq(
		RULES.merge_tech_ids(tech_entries),
		[&"tech.iron_weapons", &"tech.chain_mail", &"tech.bodkin_arrow"] as Array[StringName],
		"deduped deterministic research union, unconstructed ignored"
	)
	var upgrade_entries: Array[Dictionary] = [
		{
			"entity_id": 20, "building_id": &"building.archery_range", "display_name": "Archery Range",
			"constructed": true, "upgrading": false, "options": [
				{"option_id": &"building.watchtower", "target_id": &"building.watchtower", "name": "Watchtower", "available": true, "cost": {}},
				{"option_id": &"building.guard_tower", "target_id": &"building.guard_tower", "name": "Guard Tower", "available": false, "reason": &"not_enough_resources", "cost": {}},
			],
		},
		{
			"entity_id": 10, "building_id": &"building.barracks", "display_name": "Barracks",
			"constructed": true, "upgrading": false, "options": [
				{"option_id": &"building.guard_tower", "target_id": &"building.guard_tower", "name": "Guard Tower", "available": true, "cost": {}},
			],
		},
		{
			"entity_id": 30, "building_id": &"building.farm", "display_name": "Farm",
			"constructed": true, "options": [],
		},
	]
	var merged: Array[Dictionary] = RULES.merge_upgrade_entries(upgrade_entries)
	assert_eq(merged.size(), 2, "duplicate target deduped to one tile")
	assert_eq(int((merged[0] as Dictionary).get("building_entity_id", 0)), 10, "sorted owner order")
	assert_eq(StringName(str((merged[0] as Dictionary).get("target_id", &""))), &"building.guard_tower")
	assert_eq(str((merged[0] as Dictionary).get("owner_building_name", "")), "Barracks")
	assert_eq(int((merged[1] as Dictionary).get("building_entity_id", 0)), 20)
	assert_eq(StringName(str((merged[1] as Dictionary).get("target_id", &""))), &"building.watchtower")
	var available_entries: Array[Dictionary] = [
		{
			"entity_id": 10, "building_id": &"building.barracks", "display_name": "Barracks",
			"constructed": true, "options": [
				{"option_id": &"building.watchtower", "target_id": &"building.watchtower", "name": "Watchtower", "available": false, "cost": {}},
			],
		},
		{
			"entity_id": 20, "building_id": &"building.archery_range", "display_name": "Archery Range",
			"constructed": true, "options": [
				{"option_id": &"building.watchtower", "target_id": &"building.watchtower", "name": "Watchtower", "available": true, "cost": {}},
			],
		},
	]
	var preferred: Array[Dictionary] = RULES.merge_upgrade_entries(available_entries)
	assert_eq(preferred.size(), 1)
	assert_eq(int((preferred[0] as Dictionary).get("building_entity_id", 0)), 20, "available owner preferred")


func test_merged_tabs_visible_for_barracks_archery_farm_town_center() -> void:
	var host := FakeHost.new()
	var barracks_def := FakeDef.new()
	barracks_def.building_id = &"building.barracks"
	barracks_def.display_name = "Barracks"
	barracks_def.trains = [&"unit.militia", &"unit.spearman"]
	var archery_def := FakeDef.new()
	archery_def.building_id = &"building.archery_range"
	archery_def.display_name = "Archery Range"
	archery_def.trains = [&"unit.archer"]
	var farm_def := FakeDef.new()
	farm_def.building_id = &"building.farm"
	farm_def.display_name = "Farm"
	farm_def.field_food_capacity = 150.0
	var tc_def := FakeDef.new()
	tc_def.building_id = &"building.town_center"
	tc_def.display_name = "Town Center"
	tc_def.trains = [&"unit.worker"]
	host.defs = {
		&"building.barracks": barracks_def, &"building.archery_range": archery_def,
		&"building.farm": farm_def, &"building.town_center": tc_def,
	}
	for spec: Array in [
		[10, barracks_def], [20, archery_def], [30, farm_def], [40, tc_def],
	]:
		var building := FakeBuilding.new()
		building.entity_id = int(spec[0])
		building.definition = spec[1] as FakeDef
		host.world.entities[int(spec[0])] = building
	host.world.techs = {
		&"building.barracks": [&"tech.iron_weapons", &"tech.chain_mail"],
		&"building.archery_range": [&"tech.bodkin_arrow", &"tech.iron_weapons"],
	}
	host.world.options = {
		10: [{"option_id": &"building.watchtower", "target_id": &"building.watchtower", "name": "Watchtower", "available": true, "cost": {}}],
		20: [{"option_id": &"building.watchtower", "target_id": &"building.watchtower", "name": "Watchtower", "available": false, "cost": {}}],
	}
	host._selection_ctx = {
		"kind": "buildings", "owner": "own",
		"building_ids": [10, 20, 30, 40] as Array[int],
		"building_types": [
			&"building.barracks", &"building.archery_range", &"building.farm", &"building.town_center",
		] as Array[StringName],
		"constructed_building_ids": [10, 20, 30, 40] as Array[int],
	}
	var state: Variant = MENU_STATE.new(host)
	var infos: Array[Dictionary] = state.multi_building_infos()
	assert_eq(infos.size(), 4)
	assert_eq(state.multi_train_unit_ids(infos), [
		&"unit.militia", &"unit.spearman", &"unit.archer", &"unit.worker",
	] as Array[StringName], "all selected categories' trainable units merged")
	assert_eq(state.multi_tech_ids(infos), [
		&"tech.iron_weapons", &"tech.chain_mail", &"tech.bodkin_arrow",
	] as Array[StringName])
	var upgrades: Array[Dictionary] = state.multi_upgrade_entries(infos)
	assert_eq(upgrades.size(), 1, "duplicate upgrade target collapsed")
	assert_eq(int((upgrades[0] as Dictionary).get("building_entity_id", 0)), 10)
	var tabs: Array[Dictionary] = state.multi_building_tabs(infos)
	var tab_ids: Array[StringName] = []
	for tab: Dictionary in tabs:
		tab_ids.append(StringName(str(tab.get("id", &""))))
	for expected: StringName in [&"train", &"research", &"age", &"upgrade", &"hero", &"garrison", &"controls"]:
		assert_true(tab_ids.has(expected), "tab %s visible" % String(expected))
	# Two garrison hosts cannot share one unambiguous alarm order -> tab hidden.
	var second_tc := FakeBuilding.new()
	second_tc.entity_id = 41
	second_tc.definition = tc_def
	host.world.entities[41] = second_tc
	host._selection_ctx["building_ids"] = [10, 20, 30, 40, 41] as Array[int]
	host._selection_ctx["constructed_building_ids"] = [10, 20, 30, 40, 41] as Array[int]
	var multi_tabs: Array[Dictionary] = state.multi_building_tabs(state.multi_building_infos())
	var multi_tab_ids: Array[StringName] = []
	for tab: Dictionary in multi_tabs:
		multi_tab_ids.append(StringName(str(tab.get("id", &""))))
	assert_false(multi_tab_ids.has(&"garrison"), "ambiguous multi-host garrison tab hidden")


func test_handlers_research_once_and_upgrade_specific_owner() -> void:
	var host := FakeHost.new()
	var handler: Variant = HANDLERS.new(host)
	var research_calls: Array[StringName] = []
	host.research_requested.connect(func(tech_id: StringName) -> void:
		research_calls.append(tech_id)
	)
	handler._on_menu_tile_pressed(&"research", "tech.iron_weapons")
	assert_eq(research_calls.size(), 1, "research emits exactly once per click")
	assert_eq(research_calls[0], &"tech.iron_weapons")
	var upgrade_calls: Array = []
	host.upgrade_option_requested.connect(func(entity_id: int, target_id: StringName) -> void:
		upgrade_calls.append([entity_id, target_id])
	)
	var legacy_calls: Array[int] = []
	host.upgrade_requested.connect(func(entity_id: int) -> void:
		legacy_calls.append(entity_id)
	)
	host._upgrade_entity_id = 999
	host._upgrade_tile_options = {
		"upgrade": {"target_id": &"building.guard_tower"},
	}
	host._tile_data = {
		"upgrade": {"meta": {"building_entity_id": 20, "target_id": &"building.guard_tower"}},
	}
	handler._on_menu_tile_pressed(&"upgrade", "upgrade")
	assert_eq(upgrade_calls.size(), 1, "one upgrade order per click")
	assert_eq(int(upgrade_calls[0][0]), 20, "only the tile's owner building is targeted")
	assert_eq(StringName(str(upgrade_calls[0][1])), &"building.guard_tower")
	assert_eq(legacy_calls, [20] as Array[int])
	# Second duplicate target belongs to a different owner tile id -> specific owner again.
	host._upgrade_tile_options["upgrade:watchtower"] = {"target_id": &"building.watchtower"}
	host._tile_data["upgrade:watchtower"] = {
		"meta": {"building_entity_id": 10, "target_id": &"building.watchtower"},
	}
	handler._on_menu_tile_pressed(&"upgrade", "upgrade:watchtower")
	assert_eq(upgrade_calls.size(), 2)
	assert_eq(int(upgrade_calls[1][0]), 10)
	assert_eq(StringName(str(upgrade_calls[1][1])), &"building.watchtower")


func test_local_descriptor_reports_features_and_category() -> void:
	var world := FakeWorld.new()
	var barracks_def := FakeDef.new()
	barracks_def.building_id = &"building.barracks"
	barracks_def.display_name = "Barracks"
	barracks_def.trains = [&"unit.militia"]
	var building := FakeBuilding.new()
	building.entity_id = 10
	building.definition = barracks_def
	world.techs = {&"building.barracks": [&"tech.iron_weapons"]}
	world.options = {
		10: [{"option_id": &"building.watchtower", "target_id": &"building.watchtower", "name": "Watchtower", "available": true}],
	}
	var descriptor: Dictionary = SELECTION_PRESENTER.local_descriptor(world, building, 1)
	assert_eq(StringName(str(descriptor.get("building_id", &""))), &"building.barracks")
	assert_eq(str(descriptor.get("category", "")), "Military")
	var features: Array = descriptor.get("features", []) as Array
	assert_true(features.has("Trains"))
	assert_true(features.has("Research"))
	assert_true(features.has("Upgrades"))
	assert_false(features.has("Age"))


class CaptureHud:
	extends RefCounted
	var chips: Array = []
	var context: Dictionary = {}

	func set_selection_chips(next_chips: Array, _overflow: int = 0) -> void:
		chips = next_chips.duplicate(true)

	func set_selection_context(next_context: Dictionary) -> void:
		context = next_context.duplicate(true)


func test_network_and_local_cards_share_context_contract() -> void:
	var world := FakeWorld.new()
	var defs: Dictionary = {}
	for spec: Array in [
		[&"building.barracks", "Barracks", [&"unit.militia"]],
		[&"building.archery_range", "Archery Range", [&"unit.archer"]],
		[&"building.farm", "Farm", []],
	]:
		var definition := FakeDef.new()
		definition.building_id = spec[0] as StringName
		definition.display_name = spec[1] as String
		definition.trains = spec[2] as Array
		if definition.building_id == &"building.farm":
			definition.field_food_capacity = 150.0
		defs[definition.building_id] = definition
	var buildings: Array = []
	for index: int in range(3):
		var building := FakeBuilding.new()
		building.entity_id = 10 + index
		building.definition = defs[[&"building.barracks", &"building.archery_range", &"building.farm"][index]] as FakeDef
		world.entities[building.entity_id] = building
		buildings.append(building)
	world.techs = {&"building.barracks": [&"tech.iron_weapons"]}
	var local_hud := CaptureHud.new()
	var network_hud := CaptureHud.new()
	SELECTION_PRESENTER.apply_local_card(local_hud, world, buildings, 1)
	SELECTION_PRESENTER.apply_network_card(network_hud, world, buildings, 1)
	assert_eq(str(network_hud.context.get("kind", "")), "buildings")
	assert_eq(
		str(network_hud.context.get("context_key", "")),
		str(local_hud.context.get("context_key", "")), "local/network stable key parity"
	)
	assert_eq(
		str(network_hud.context.get("title", "")),
		str(local_hud.context.get("title", "")), "local/network title parity"
	)
	assert_eq(network_hud.chips.size(), 3)
	assert_eq(local_hud.chips.size(), 3)
	assert_eq(
		str(network_hud.context.get("status", "")),
		str(local_hud.context.get("status", "")), "local/network status parity"
	)
