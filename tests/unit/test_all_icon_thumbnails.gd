extends "res://tests/framework/test_case.gd"
## Unit tests for the all-icon 3D thumbnail pipeline:
## [IconThumbnailCache] resolves a 3D source for every command-menu tile
## category (buildings, units, worker specs, technologies, ages, actions),
## [IconPropFactory] builds every procedural emblem prop, the menu swaps ready
## thumbnails into worker/train/research/age/upgrade/multi tiles (2D fallback
## headless), and upgrade tiles carry the premium gold frame, UPGRADE tag,
## chevron decor and larger render slot while keeping the name/cost/meta
## contract.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"

const BUILDABLE_IDS: Array[StringName] = [
	&"building.campfire", &"building.house", &"building.resource_camp", &"building.barracks",
	&"building.archery_range", &"building.stable", &"building.workshop",
	&"building.watchtower", &"building.blacksmith", &"building.healing_shrine",
	&"building.wooden_wall", &"building.stone_wall", &"building.market",
	&"building.tavern", &"building.siege_foundry", &"building.command_post",
	&"building.university", &"building.dock", &"building.farm", &"building.field",
	&"building.hunting_lodge", &"building.grand_armory", &"building.monastery",
	&"building.dawnspire_sanctum",
]


class StubWorld extends Node3D:
	var buildable_ids: Array[StringName] = BUILDABLE_IDS.duplicate()

	func get_buildable_building_ids_for_player(_player_id: int) -> Array[StringName]:
		return buildable_ids.duplicate()

	func is_building_unlocked(_player_id: int, _building_id: StringName) -> bool:
		return true

	func get_unlocking_age_definition(_item_id: StringName) -> Variant:
		return {"display_name": "Feudal Age"}

	func can_build_building(_player_id: int, _building_id: StringName, _include_cost: bool = true) -> Dictionary:
		return {"ok": true, "reason": &"ok", "missing_prerequisites": []}

	func get_building_role_summary(_building_id: StringName) -> String:
		return ""

	func get_player_nation_id(_player_id: int) -> StringName:
		return &"nation.aurelith"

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

	func is_unit_unlocked(_player_id: int, _unit_id: StringName) -> bool:
		return true

	func get_age_host_building_id(_player_id: int) -> StringName:
		return &"building.campfire"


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

	func get_cost() -> Dictionary:
		return {}


## Test double: reports rendering available and stores caller-provided stub
## textures after one frame while keeping the real source resolution so
## unsupported keys still fail fast (never cached, never pending).
class FakeIconCache extends IconThumbnailCache:
	var stub_textures: Dictionary = {}
	var blank_ids: Array[StringName] = []

	func is_available() -> bool:
		return true

	func stub_texture(icon_id: StringName, color: Color = Color(0.3, 0.5, 0.7, 1.0)) -> Texture2D:
		if not stub_textures.has(icon_id):
			var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
			image.fill(color)
			stub_textures[icon_id] = ImageTexture.create_from_image(image)
		return stub_textures[icon_id] as Texture2D

	func _render_batch(batch: Array[StringName]) -> void:
		await get_tree().process_frame
		for id: StringName in batch:
			if blank_ids.has(id) or not _pending.has(id):
				continue
			_cache[id] = stub_texture(id)


func _wait_frames(count: int = 3) -> void:
	for _index: int in range(count):
		await get_scene_tree().process_frame


func _wait_for_cache(cache: BuildingThumbnailCache, max_frames: int = 60) -> int:
	var frames: int = 0
	while cache.get_pending_count() > 0 and frames < max_frames:
		await get_scene_tree().process_frame
		frames += 1
	await _wait_frames(2)
	return frames


func _worker_context() -> Dictionary:
	return {
		"empty": false, "kind": "unit", "owner": "own", "context_key": "unit:3:1",
		"icon_key": &"unit.worker", "kicker": "Your Worker", "title": "Worker",
		"hp_current": 60.0, "hp_max": 60.0, "health_text": "HP 60 / 60",
		"status": "Idle", "has_own_worker": true, "show_focus": true,
	}


func _building_context(building_id: StringName, entity_id: int = 5) -> Dictionary:
	return {
		"empty": false, "kind": "building", "owner": "own",
		"context_key": "building:%d:1" % entity_id,
		"icon_key": building_id, "kicker": "Your Building",
		"title": str(SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id))),
		"hp_current": 400.0, "hp_max": 400.0, "health_text": "HP 400 / 400",
		"status": "Operational", "has_own_worker": false,
		"building_id": building_id, "building_entity_id": entity_id,
		"constructed": true, "build_progress": 1.0, "show_focus": true,
	}


func _spawn_hud(with_fake: bool = true) -> Array:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	var world := StubWorld.new()
	world.name = "StubWorld"
	add_root_node(world)
	await wait_physics_frames(2)
	hud.configure(world)
	hud.update_resources(400, 300, 300, 100)
	hud.set_selection_context(_worker_context())
	hud.set_build_menu_available(true)
	await wait_physics_frames(1)
	await get_scene_tree().process_frame
	var fake: FakeIconCache = null
	if with_fake:
		fake = FakeIconCache.new()
		fake.name = "FakeIconCache"
		add_root_node(fake)
		hud.get_command_menu().set_thumbnail_cache(fake)
		await _wait_frames(1)
	return [hud, world, fake]


func _assert_name_under_render(button: Button, label: Label, render: TextureRect, expected_text: String, context: String) -> void:
	assert_not_null(button, "%s: tile exists" % context)
	assert_not_null(label, "%s: name label exists" % context)
	assert_not_null(render, "%s: render slot exists" % context)
	if button == null or label == null or render == null:
		return
	var tile_rect: Rect2 = button.get_global_rect()
	assert_true(label.visible, "%s: name label visible" % context)
	assert_eq(label.text, expected_text, "%s: name label shows the display name" % context)
	assert_true(tile_rect.encloses(render.get_global_rect()), "%s: render slot inside tile" % context)
	assert_true(tile_rect.encloses(label.get_global_rect()), "%s: name label inside tile" % context)
	assert_true(label.get_global_rect().position.y >= render.get_global_rect().end.y - 0.5, "%s: name sits beneath the render" % context)
	assert_true(label.get_global_rect().size.y >= 12.0, "%s: name row is tall enough to read" % context)
	assert_false(label.clip_text, "%s: name label never clips its text" % context)
	assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING, "%s: name label never abbreviates" % context)
	assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "%s: name label wraps long names" % context)
	assert_true(label.get_visible_line_count() >= label.get_line_count(), "%s: every name line stays visible" % context)
	assert_not_null(render.texture, "%s: render slot has a texture" % context)
	assert_false(button.tooltip_text.strip_edges().is_empty(), "%s: tile keeps its tooltip" % context)


func test_resolve_icon_spec_covers_every_tile_category() -> void:
	# Buildings (incl. upgrade target) resolve to their structure model.
	var guard_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.guard_tower")
	assert_not_null(guard_def, "Guard Tower definition loads")
	var guard_spec: Dictionary = IconThumbnailCache.resolve_icon_spec(&"building.guard_tower", guard_def)
	assert_eq(str(guard_spec.get("kind", &"")), "model", "upgrade target resolves a model spec")
	assert_eq(str(guard_spec.get("key", &"")), "building.guard_tower", "upgrade target uses its structure model key")
	assert_eq(str(guard_spec.get("category", &"")), "building", "building spec is categorised as building")
	var alias_spec: Dictionary = IconThumbnailCache.resolve_icon_spec(&"building.alias", {"model_key": &"building.barracks"})
	assert_eq(str(alias_spec.get("key", &"")), "building.barracks", "definition model_key overrides the alias id")
	# Units: every authored unit resolves to a known character model.
	var unit_defs: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	assert_true(unit_defs.size() >= 20, "unit registry has a broad roster")
	for raw_id: Variant in unit_defs.keys():
		var unit_id: StringName = StringName(str(raw_id))
		var unit_spec: Dictionary = IconThumbnailCache.resolve_icon_spec(unit_id, unit_defs[raw_id])
		assert_false(unit_spec.is_empty(), "%s: unit has a 3D source" % unit_id)
		assert_eq(str(unit_spec.get("kind", &"")), "model", "%s: unit uses a real model" % unit_id)
		assert_eq(str(unit_spec.get("category", &"")), "unit", "%s: unit is framed as a unit" % unit_id)
		assert_true(PlaceholderModelFactory.is_known_key(StringName(str(unit_spec.get("key", &"")))), "%s: unit model key is known" % unit_id)
	# Worker specializations resolve to worker props (worker model + tool accent).
	for spec_id: StringName in SkirmishContentRegistry.get_worker_specialization_ids():
		var worker_spec: Dictionary = IconThumbnailCache.resolve_icon_spec(spec_id)
		assert_false(worker_spec.is_empty(), "%s: worker spec has a 3D source" % spec_id)
		assert_eq(str(worker_spec.get("kind", &"")), "prop", "%s: worker spec uses a procedural prop" % spec_id)
		assert_eq(str(worker_spec.get("key", &"")), String(spec_id), "%s: worker spec keeps its prop key" % spec_id)
		assert_eq(str(worker_spec.get("category", &"")), "worker", "%s: worker spec category" % spec_id)
		var long_spec: Dictionary = IconThumbnailCache.resolve_icon_spec(StringName("specialization.%s" % String(spec_id)))
		assert_eq(str(long_spec.get("key", &"")), String(spec_id), "specialization.<id> alias resolves the same prop")
	# Technologies: every authored tech key resolves to its unique emblem prop.
	assert_eq(IconPropFactory.TECH_PROP_KEYS.size(), SkirmishHudIcons.TECH_ORDER.size(), "prop factory covers every ordered tech")
	for tech_key: StringName in IconPropFactory.TECH_PROP_KEYS:
		assert_true(SkirmishHudIcons.TECH_ORDER.has(String(tech_key)), "%s is an authored tech key" % tech_key)
		var tech_spec: Dictionary = IconThumbnailCache.resolve_icon_spec(tech_key)
		assert_eq(str(tech_spec.get("kind", &"")), "prop", "%s: tech uses a prop" % tech_key)
		assert_eq(str(tech_spec.get("key", &"")), String(tech_key), "%s: tech keeps its own prop key" % tech_key)
		assert_eq(str(tech_spec.get("category", &"")), "tech", "%s: tech category" % tech_key)
		assert_eq(int(tech_spec.get("variant", 0)), 0, "%s: authored tech uses variant 0" % tech_key)
	# Ages, actions, stances and resources.
	for age_id: StringName in SkirmishContentRegistry.get_age_ids():
		var age_spec: Dictionary = IconThumbnailCache.resolve_icon_spec(age_id)
		assert_eq(str(age_spec.get("kind", &"")), "prop", "%s: age uses a prop" % age_id)
		assert_eq(str(age_spec.get("key", &"")), String(age_id), "%s: age keeps its prop key" % age_id)
		assert_eq(str(age_spec.get("category", &"")), "age", "%s: age category" % age_id)
	for action_key: StringName in IconPropFactory.ACTION_PROP_KEYS:
		var action_spec: Dictionary = IconThumbnailCache.resolve_icon_spec(action_key)
		assert_eq(str(action_spec.get("key", &"")), String(action_key), "%s: action keeps its prop key" % action_key)
		assert_eq(str(action_spec.get("category", &"")), "action", "%s: action category" % action_key)
	for stance_key: StringName in IconPropFactory.STANCE_PROP_KEYS:
		var stance_spec: Dictionary = IconThumbnailCache.resolve_icon_spec(stance_key)
		assert_eq(str(stance_spec.get("key", &"")), String(stance_key), "%s: stance keeps its prop key" % stance_key)
	for resource_key: StringName in IconPropFactory.RESOURCE_PROP_KEYS:
		var res_spec: Dictionary = IconThumbnailCache.resolve_icon_spec(resource_key)
		assert_eq(str(res_spec.get("key", &"")), String(resource_key), "%s: resource keeps its key" % resource_key)
		if PlaceholderModelFactory.is_known_key(resource_key):
			assert_eq(str(res_spec.get("kind", &"")), "model", "%s: world resource node uses its real structure model" % resource_key)
		else:
			assert_eq(str(res_spec.get("kind", &"")), "prop", "%s: abstract resource uses a prop emblem" % resource_key)
			assert_eq(str(res_spec.get("category", &"")), "resource", "%s: resource category" % resource_key)
	# Unknown keys fail fast; base building cache still rejects non-building keys.
	assert_true(IconThumbnailCache.resolve_icon_spec(&"", null).is_empty(), "empty key has no 3D source")
	assert_false(IconThumbnailCache.has_3d_source(&"totally.unknown"), "unknown key has no 3D source")
	assert_eq(BuildingThumbnailCache.resolve_model_key(&"unit.militia", null), &"", "base cache still rejects unit keys")
	assert_eq(BuildingThumbnailCache.resolve_model_key(&"tech.agriculture", null), &"", "base cache still rejects tech keys")
	assert_eq(BuildingThumbnailCache.resolve_model_key(&"building.barracks", null), &"building.barracks", "base cache still resolves building keys")


func test_prop_factory_builds_meshes_for_every_key() -> void:
	var groups: Array[Dictionary] = [
		{"name": "tech", "keys": IconPropFactory.TECH_PROP_KEYS},
		{"name": "age", "keys": IconPropFactory.AGE_PROP_KEYS},
		{"name": "worker", "keys": IconPropFactory.WORKER_PROP_KEYS},
		{"name": "action", "keys": IconPropFactory.ACTION_PROP_KEYS},
		{"name": "stance", "keys": IconPropFactory.STANCE_PROP_KEYS},
		{"name": "resource", "keys": IconPropFactory.RESOURCE_PROP_KEYS},
	]
	for group: Dictionary in groups:
		var group_name: String = str(group["name"])
		for raw_key: Variant in group["keys"] as Array:
			var key: StringName = StringName(str(raw_key))
			var resolved: Dictionary = IconPropFactory.resolve_prop(key)
			assert_eq(str(resolved.get("prop", &"")), String(key), "%s: resolve_prop keeps its key" % key)
			assert_eq(int(resolved.get("variant", -1)), 0, "%s: resolve_prop uses variant 0" % key)
			var node: Node3D = IconPropFactory.build(key, 0)
			assert_not_null(node, "%s (%s): prop builds" % [key, group_name])
			if node == null:
				continue
			assert_true(PlaceholderModelFactory.count_meshes(node) > 0, "%s: prop contains meshes" % key)
			if group_name == "worker":
				assert_not_null(node.get_node_or_null(^"WorkerModel"), "%s: worker prop includes the real worker model" % key)
			node.free()
	# Unknown members of a known category still get a deterministic emblem.
	var fallbacks: Dictionary = {
		&"tech.unlisted": &"tech.generic", &"age.unlisted": &"age.generic",
		&"action.unlisted": &"action.generic", &"resource.unlisted": &"resource.generic",
	}
	for raw_unknown: Variant in fallbacks.keys():
		var unknown_key: StringName = StringName(str(raw_unknown))
		var expected_prop: StringName = StringName(str(fallbacks[unknown_key]))
		assert_eq(str(IconPropFactory.resolve_prop(unknown_key).get("prop", &"")), String(expected_prop), "%s: falls back to %s" % [unknown_key, expected_prop])
		var fallback_node: Node3D = IconPropFactory.build(expected_prop, 2)
		assert_not_null(fallback_node, "%s: fallback prop builds" % expected_prop)
		if fallback_node != null:
			assert_true(PlaceholderModelFactory.count_meshes(fallback_node) > 0, "%s: fallback prop has meshes" % expected_prop)
			fallback_node.free()
	# Cache model builder seam handles both model and prop specs.
	var cache := IconThumbnailCache.new()
	var unit_model: Node3D = cache._build_model(IconThumbnailCache.resolve_icon_spec(&"unit.militia"))
	assert_not_null(unit_model, "cache builds a unit model from its spec")
	if unit_model != null:
		assert_true(PlaceholderModelFactory.count_meshes(unit_model) > 0, "unit model spec yields meshes")
		unit_model.free()
	var tech_model: Node3D = cache._build_model(IconThumbnailCache.resolve_icon_spec(&"tech.agriculture"))
	assert_not_null(tech_model, "cache builds a tech prop from its spec")
	if tech_model != null:
		assert_true(PlaceholderModelFactory.count_meshes(tech_model) > 0, "tech prop spec yields meshes")
		tech_model.free()
	assert_null(cache._build_model({}), "empty spec builds nothing")
	cache.free()
	if DisplayServer.get_name() == "headless":
		var live := IconThumbnailCache.new()
		live.name = "HeadlessIconCache"
		add_root_node(live)
		assert_false(live.is_available(), "headless icon cache reports unavailable")
		assert_null(live.get_texture(&"tech.agriculture", null), "headless tech thumbnail returns null")
		assert_null(live.get_texture(&"unit.militia", null), "headless unit thumbnail returns null")
		assert_eq(live.get_pending_count(), 0, "headless icon requests queue no captures")
		assert_eq(live.get_cached_count(), 0, "headless icon cache stores nothing")
		live.queue_free()


func test_each_tile_category_swaps_to_3d_thumbnail_when_ready() -> void:
	var spawned: Array = await _spawn_hud(true)
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var fake: FakeIconCache = spawned[2] as FakeIconCache
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_true(hud.get_building_thumbnail_cache() is IconThumbnailCache, "HUD owns the generalized icon cache")
	# Worker tab: specialization prop + Barracks drill unit model.
	hud.show_worker_actions(
		[{"spec_id": &"worker.farmer", "display_name": "Farmer", "description": "", "bonus_summary": "+grain", "cost": {}}],
		[{
			"building_entity_id": 9, "building_id": &"building.barracks", "building_name": "Barracks",
			"unit_id": &"unit.swordsman", "unit_name": "Swordsman", "cost": {}, "time": 4.0,
		}]
	)
	hud.select_command_tab(&"worker")
	await _wait_frames(1)
	await _wait_for_cache(fake)
	var spec_render: TextureRect = menu.get_tile_render("spec:worker.farmer")
	var drill_render: TextureRect = menu.get_tile_render("drill:9:unit.swordsman")
	_assert_name_under_render(menu.get_tile_button("spec:worker.farmer"), menu.get_tile_name_label("spec:worker.farmer"), spec_render, "Farmer", "farmer tile")
	_assert_name_under_render(menu.get_tile_button("drill:9:unit.swordsman"), menu.get_tile_name_label("drill:9:unit.swordsman"), drill_render, "Swordsman", "drill tile")
	assert_true(fake.has_texture(&"worker.farmer"), "worker spec prop is captured and cached")
	assert_true(fake.has_texture(&"unit.swordsman"), "drill unit model is captured and cached")
	if spec_render != null:
		assert_eq(spec_render.texture, fake.stub_textures[&"worker.farmer"], "worker spec tile swaps to its 3D worker prop")
	if drill_render != null:
		assert_eq(drill_render.texture, fake.stub_textures[&"unit.swordsman"], "drill tile swaps to the 3D unit model")
	# Train tab: unit tiles + building header.
	var stub := StubBuilding.new()
	stub.entity_id = 5
	stub.definition = {
		"building_id": &"building.barracks", "display_name": "Barracks",
		"model_key": &"building.barracks", "trains": [&"unit.militia", &"unit.swordsman"], "cost": {},
	}
	add_root_node(stub)
	hud.set_selection_context(_building_context(&"building.barracks", 5))
	hud.show_train_options(stub)
	hud.select_command_tab(&"train")
	await _wait_frames(1)
	await _wait_for_cache(fake)
	assert_eq(menu.get_active_tab(), &"train", "Train tab is active")
	var militia_render: TextureRect = menu.get_tile_render("unit.militia")
	_assert_name_under_render(menu.get_tile_button("unit.militia"), menu.get_tile_name_label("unit.militia"), militia_render, "Militia", "train tile")
	if militia_render != null:
		assert_eq(militia_render.texture, fake.stub_textures[&"unit.militia"], "train tile swaps to the 3D unit model")
	assert_eq(menu.get_header_icon().texture, fake.stub_textures[&"building.barracks"], "header swaps to the 3D building render")
	# Research tab: every barracks technology tile + status icon.
	hud.update_research_snapshot({"entries": [{
		"tech_id": &"tech.arms_mastery", "display_name": "Arms Mastery", "description": "",
		"cost": {}, "status": &"available", "status_text": "Ready",
		"host_building_id": &"building.barracks", "icon_key": &"tech.arms_mastery",
	}]})
	hud.select_command_tab(&"research")
	await _wait_frames(1)
	await _wait_for_cache(fake)
	assert_eq(menu.get_active_tab(), &"research", "Research tab is active")
	var tech_ids: Array[String] = []
	for tech_id: StringName in hud.get_research_row_ids_for_building(&"building.barracks"):
		tech_ids.append(String(tech_id))
	assert_true(tech_ids.size() >= 2, "Barracks hosts multiple technologies")
	for tech_id: String in tech_ids:
		var tech_render: TextureRect = menu.get_tile_render(tech_id)
		_assert_name_under_render(menu.get_tile_button(tech_id), menu.get_tile_name_label(tech_id), tech_render, menu.get_tile_name_label(tech_id).text if menu.get_tile_name_label(tech_id) != null else "", "tech %s" % tech_id)
		if tech_render != null:
			assert_eq(tech_render.texture, fake.stub_textures[StringName(tech_id)], "%s tile swaps to its 3D emblem prop" % tech_id)
	# Age tab: next-age tile + header + status prop.
	hud.show_train_options(null)
	hud.update_research_snapshot({})
	hud.set_selection_context(_building_context(&"building.campfire", 7))
	hud.update_age_status({
		"current_age_id": &"age.outpost", "current_age_name": "Outpost Age",
		"next_age_id": &"age.feudal", "next_age_name": "Feudal Age",
		"advance_visible": true, "can_advance": true, "advancing": false,
		"cost": {&"wood": 10}, "cost_text": "10 wood", "block_reason_text": "",
	})
	hud.select_command_tab(&"age")
	await _wait_frames(1)
	await _wait_for_cache(fake)
	assert_eq(menu.get_active_tab(), &"age", "Age tab is active")
	var age_tile_id: String = "age:age.feudal"
	var age_render: TextureRect = menu.get_tile_render(age_tile_id)
	_assert_name_under_render(menu.get_tile_button(age_tile_id), menu.get_tile_name_label(age_tile_id), age_render, "Feudal Age", "age tile")
	assert_true(fake.has_texture(&"age.feudal"), "age emblem prop is captured and cached")
	if age_render != null:
		assert_eq(age_render.texture, fake.stub_textures[&"age.feudal"], "age tile swaps to its 3D age prop")
	assert_eq(menu.get_header_icon().texture, fake.stub_textures[&"building.campfire"], "header swaps to the 3D Campfire render")
	# Multi selection: chips use 3D unit models.
	hud.set_selection_context({
		"empty": false, "kind": "multi", "owner": "own", "context_key": "multi:1:1",
		"icon_key": &"action.focus", "kicker": "Your Units", "title": "3 units",
		"health_text": "", "status": "3 selected", "has_own_worker": false,
		"chips": [
			{"unit_id": &"unit.militia", "label": "Militia", "count": 2},
			{"unit_id": &"unit.worker", "label": "Worker", "count": 1},
		],
	})
	await _wait_frames(1)
	await _wait_for_cache(fake)
	assert_eq(menu.get_context(), &"multi", "multi context is active")
	var multi0: TextureRect = menu.get_tile_render("multi:0")
	var multi1: TextureRect = menu.get_tile_render("multi:1")
	if multi0 != null:
		assert_eq(multi0.texture, fake.stub_textures[&"unit.militia"], "multi tile swaps to the 3D unit model")
	if multi1 != null:
		assert_eq(multi1.texture, fake.stub_textures[&"unit.worker"], "second multi chip uses its 3D model")
	assert_eq(menu.get_header_icon().texture, fake.stub_textures[&"action.focus"], "multi header uses the 3D focus prop")


func test_upgrade_tile_is_premium_and_keeps_contract() -> void:
	var spawned: Array = await _spawn_hud(true)
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var fake: FakeIconCache = spawned[2] as FakeIconCache
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var guard_stub: Texture2D = fake.stub_texture(&"building.guard_tower", Color(0.8, 0.7, 0.3, 1.0))
	# Snapshot a normal tile for size/style comparison before the tab changes.
	var normal_button: Button = menu.get_tile_button("building.barracks")
	var normal_render: TextureRect = menu.get_tile_render("building.barracks")
	assert_not_null(normal_button, "normal build tile exists for comparison")
	assert_not_null(normal_render, "normal build tile render exists")
	var normal_render_size: Vector2 = normal_render.get_global_rect().size if normal_render != null else Vector2.ZERO
	var normal_border: Color = Color.WHITE
	if normal_button != null:
		var normal_style: StyleBoxFlat = normal_button.get_theme_stylebox("normal") as StyleBoxFlat
		if normal_style != null:
			normal_border = normal_style.border_color
	hud.set_selection_context(_building_context(&"building.watchtower", 5))
	await wait_physics_frames(1)
	hud.show_upgrade_option(5, "Guard Tower", {&"wood": 100, &"stone": 50}, false, 0.0, "")
	hud.select_command_tab(&"upgrade")
	await _wait_frames(1)
	await _wait_for_cache(fake)
	assert_eq(menu.get_active_tab(), &"upgrade", "Upgrade tab is active")
	var button: Button = menu.get_tile_button("upgrade")
	var label: Label = menu.get_tile_name_label("upgrade")
	var render: TextureRect = menu.get_tile_render("upgrade")
	_assert_name_under_render(button, label, render, "Guard Tower", "upgrade tile")
	if button == null or label == null or render == null:
		return
	assert_eq(button.get_meta(&"building_id", &""), &"building.guard_tower", "upgrade tile keeps the target building meta")
	assert_eq(button.text, "", "upgrade tile carries no Button text")
	assert_null(button.icon, "upgrade tile does not use Button.icon")
	# Premium anatomy: warm aura, drawn frame/chevrons, UPGRADE tag, cost backing.
	assert_not_null(button.get_node_or_null(^"UpgradeAura") as Control, "upgrade tile has a warm backdrop aura")
	var decor: Control = button.get_node_or_null(^"UpgradeDecor") as Control
	assert_not_null(decor, "upgrade tile has drawn frame/chevron decor")
	if decor != null:
		assert_eq(decor.mouse_filter, Control.MOUSE_FILTER_IGNORE, "decor never steals clicks")
	var tag: Label = button.get_node_or_null(^"UpgradeTag") as Label
	assert_not_null(tag, "upgrade tile carries the UPGRADE tag")
	if tag != null:
		assert_eq(tag.text, "UPGRADE", "tag reads UPGRADE")
		assert_true(tag.is_visible_in_tree(), "tag is visible on the ready tile")
		assert_true(tag.get_global_rect().size.x > 0.0 and tag.get_global_rect().size.y > 0.0, "tag occupies visible space")
	assert_not_null(button.get_node_or_null(^"CostBacking") as Control, "upgrade cost strip has a backing panel")
	# Larger render slot than a normal tile.
	assert_greater(render.get_global_rect().size.y, normal_render_size.y, "upgrade render slot is taller than a normal tile")
	assert_greater(render.get_global_rect().size.x, normal_render_size.x - 0.5, "upgrade render slot is at least as wide")
	# Warm gold/amber frame with glow, distinct from the default tile frame.
	var frame: StyleBoxFlat = button.get_theme_stylebox("normal") as StyleBoxFlat
	assert_not_null(frame, "upgrade normal style is a StyleBoxFlat")
	if frame != null:
		assert_true(frame.border_width_left >= 2, "upgrade frame has a thick gold border")
		assert_true(frame.border_color.r > 0.85 and frame.border_color.g > 0.65 and frame.border_color.b < 0.55, "upgrade border is warm gold")
		assert_true(frame.shadow_size >= 4, "upgrade frame glows via shadow")
		assert_true(frame.border_color != normal_border, "upgrade frame differs from the default tile frame")
	# Readable name, cost, tooltip and 3D render.
	assert_true(label.visible and label.text == "Guard Tower", "upgrade name is readable")
	assert_almost_eq(label.get_theme_color("font_color").a, 1.0, 0.01, "upgrade name keeps full alpha")
	var strip: HFlowContainer = button.get_node_or_null(^"CostStrip") as HFlowContainer
	assert_true(strip != null and strip.visible and strip.get_child_count() >= 2, "upgrade cost strip shows both costs")
	assert_true(button.tooltip_text.contains("Guard Tower"), "upgrade tooltip names the target")
	assert_eq(render.texture, guard_stub, "upgrade tile renders the 3D upgrade target")
	# Locked/dimmed state keeps readable name, tag and premium frame.
	hud.show_upgrade_option(5, "Guard Tower", {&"wood": 100, &"stone": 50}, false, 0.0, "Requires a later age")
	await _wait_frames(1)
	assert_true(button.disabled, "locked upgrade tile ignores clicks")
	var locked_frame: StyleBoxFlat = button.get_theme_stylebox("normal") as StyleBoxFlat
	assert_true(locked_frame != null, "locked upgrade keeps its styled frame")
	if locked_frame != null:
		assert_true(locked_frame.border_color.r > 0.7, "locked upgrade frame stays warm gold")
	assert_true(button.modulate.r < 0.75 and button.modulate.a > 0.95, "locked upgrade dims without turning transparent")
	assert_true(label.visible and label.text == "Guard Tower" and label.get_theme_color("font_color").a > 0.99, "locked upgrade name stays readable")
	assert_true(tag != null and tag.is_visible_in_tree(), "locked upgrade keeps its UPGRADE tag")
	var lock_icon: TextureRect = button.get_node_or_null(^"LockIcon") as TextureRect
	assert_true(lock_icon != null and lock_icon.visible, "locked upgrade shows the lock cue")
	assert_true(render.texture == guard_stub, "locked upgrade keeps the 3D target render")
	# In-progress state: badge takes the top row, tag yields, progress bar shows.
	hud.show_upgrade_option(5, "Guard Tower", {&"wood": 100, &"stone": 50}, true, 0.5, "")
	await _wait_frames(1)
	assert_true(button.disabled, "in-progress upgrade ignores clicks")
	assert_true(button.has_node("UpgradeDecor"), "in-progress upgrade keeps the premium decor")
	var badge: Label = button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(badge != null and badge.visible and badge.text == "50%", "in-progress upgrade shows its percent badge")
	assert_true(tag != null and not tag.visible, "UPGRADE tag yields to the progress badge")
	if decor != null:
		assert_eq(bool(decor.get("show_tag")), false, "decor hides its tag pill while the badge is shown")
	var bar: ProgressBar = button.get_node_or_null(^"MiniBar") as ProgressBar
	assert_true(bar != null and bar.visible, "in-progress upgrade shows the progress bar")


func test_unavailable_cache_falls_back_to_2d_for_non_building_tiles() -> void:
	var spawned: Array = await _spawn_hud(false)
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var cache: BuildingThumbnailCache = hud.get_building_thumbnail_cache()
	assert_true(cache is IconThumbnailCache, "HUD default cache is the generalized icon cache")
	cache.render_enabled = false
	cache.clear()
	hud.show_worker_actions(
		[{"spec_id": &"worker.farmer", "display_name": "Farmer", "description": "", "bonus_summary": "", "cost": {}}],
		[{
			"building_entity_id": 9, "building_id": &"building.barracks", "building_name": "Barracks",
			"unit_id": &"unit.swordsman", "unit_name": "Swordsman", "cost": {}, "time": 4.0,
		}]
	)
	hud.select_command_tab(&"worker")
	await _wait_frames(2)
	assert_eq(cache.get_pending_count(), 0, "disabled cache queues no captures")
	var spec_render: TextureRect = menu.get_tile_render("spec:worker.farmer")
	var drill_render: TextureRect = menu.get_tile_render("drill:9:unit.swordsman")
	_assert_name_under_render(menu.get_tile_button("spec:worker.farmer"), menu.get_tile_name_label("spec:worker.farmer"), spec_render, "Farmer", "farmer fallback")
	_assert_name_under_render(menu.get_tile_button("drill:9:unit.swordsman"), menu.get_tile_name_label("drill:9:unit.swordsman"), drill_render, "Swordsman", "drill fallback")
	if spec_render != null:
		assert_eq(spec_render.texture, SkirmishHudIcons.get_icon(&"worker.farmer"), "worker spec keeps its 2D icon when 3D is unavailable")
	if drill_render != null:
		assert_eq(drill_render.texture, SkirmishHudIcons.get_icon(&"unit.swordsman"), "drill tile keeps its 2D icon when 3D is unavailable")
