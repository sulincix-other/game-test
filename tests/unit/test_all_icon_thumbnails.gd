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
	&"building.campfire", &"building.resource_camp", &"building.barracks",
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
	assert_true(label.clip_text, "%s: long names clip with ellipsis instead of overflowing" % context)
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
		assert_eq(str(res_spec.get("key", &"")), String(resource_key), "%s: resource keeps its prop key" % resource_key)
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
