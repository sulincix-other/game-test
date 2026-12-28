extends "res://tests/framework/test_case.gd"
## Unit tests for the procedural SkirmishHudIcons cache and glyph set.

const UNIT_KEYS: Array[StringName] = [
	&"unit.worker", &"unit.militia", &"unit.swordsman", &"unit.spearman",
	&"unit.halberdier", &"unit.berserker", &"unit.archer", &"unit.crossbowman",
	&"unit.skirmisher", &"unit.longbowman", &"unit.healer", &"unit.banner_bearer",
	&"unit.scout", &"unit.lancer", &"unit.cavalry", &"unit.war_hound",
	&"unit.catapult", &"unit.ballista", &"unit.man_at_arms",
	&"unit.rogue", &"unit.mercenary", &"unit.slinger", &"unit.horse_archer",
	&"unit.pikeman", &"unit.marksman", &"unit.knight", &"unit.royal_guard",
	&"unit.battle_mage", &"unit.alchemist", &"unit.trebuchet",
	&"unit.battering_ram", &"unit.fire_thrower", &"unit.paladin", &"unit.champion",
	&"unit.priest", &"unit.dawnblade", &"unit.luminarch", &"unit.ironbreaker",
	&"unit.runebreaker", &"unit.thornstalker", &"unit.stagrider",
	&"unit.dune_lancer", &"unit.sandcaller",
]

const NAVAL_KEYS: Array[StringName] = [
	&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship",
	&"unit.fire_ship", &"unit.flagship",
	&"unit.scout_skiff", &"unit.merchant_cog", &"unit.ballista_galley",
	&"unit.turtle_ship", &"unit.bombard_galleon",
	&"unit.transport_ship",
]

const BUILDING_KEYS: Array[StringName] = [
	&"building.campfire", &"building.resource_camp", &"building.barracks",
	&"building.archery_range", &"building.stable", &"building.workshop",
	&"building.watchtower", &"building.guard_tower", &"building.ballista_tower",
	&"building.blacksmith", &"building.healing_shrine", &"building.wooden_wall",
	&"building.stone_wall", &"building.reinforced_wall",
	&"building.market", &"building.tavern", &"building.siege_foundry",
	&"building.command_post", &"building.university", &"building.grand_bastion",
	&"building.dock",
	&"building.field", &"building.dawnspire_sanctum", &"building.forgehold",
	&"building.wardengrove_lodge", &"building.caravanserai",
]

const RESOURCE_KEYS: Array[StringName] = [
	&"resource.wood", &"resource.stone", &"resource.gold", &"resource.food",
	&"resource.population", &"resource.berry", &"resource.sheep",
	&"resource.deer", &"resource.boar", &"resource.fish",
]

const OTHER_KEYS: Array[StringName] = [
	&"action.build", &"action.train", &"action.drill", &"action.specialize",
	&"action.focus", &"action.stop", &"action.research", &"action.upgrade",
	&"action.hud_toggle", &"action.chat", &"action.menu",
	&"specialization.worker.farmer", &"specialization.worker.miner",
	&"specialization.worker.builder",
	&"stance.aggressive", &"stance.defend", &"stance.patrol",
	&"tech.agriculture", &"tech.masonry",
]

const AGE_KEYS: Array[StringName] = [
	&"age.outpost", &"age.feudal", &"age.castle", &"age.imperial",
]

const WORKER_ROLE_KEYS: Array[StringName] = [
	&"worker.farmer", &"worker.miner", &"worker.builder",
	&"worker.lumberjack", &"worker.fisherman", &"worker.trader", &"worker.scholar",
]


func _all_required_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	keys.append_array(UNIT_KEYS)
	keys.append_array(NAVAL_KEYS)
	keys.append_array(BUILDING_KEYS)
	keys.append_array(RESOURCE_KEYS)
	keys.append_array(OTHER_KEYS)
	keys.append_array(AGE_KEYS)
	keys.append_array(WORKER_ROLE_KEYS)
	return keys


func _registry_content_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for unit_id: Variant in SkirmishContentRegistry.get_unit_definitions().keys():
		var key: StringName = StringName(str(unit_id))
		if not keys.has(key):
			keys.append(key)
		var unit_def: Variant = SkirmishContentRegistry.get_unit_definition(key)
		if unit_def != null:
			var model_key: StringName = StringName(str(unit_def.get("model_key")))
			if model_key != &"" and not keys.has(model_key):
				keys.append(model_key)
	for building_id: Variant in SkirmishContentRegistry.get_building_definitions().keys():
		var key: StringName = StringName(str(building_id))
		if not keys.has(key):
			keys.append(key)
		var building_def: Variant = SkirmishContentRegistry.get_building_definition(key)
		if building_def != null:
			var model_key: StringName = StringName(str(building_def.get("model_key")))
			if model_key != &"" and not keys.has(model_key):
				keys.append(model_key)
	return keys


func _image_hash(texture: Texture2D) -> int:
	var image: Image = texture.get_image()
	if image == null:
		return 0
	return hash(image.get_data())


func _assert_48_rgba(texture: Texture2D, label: String) -> void:
	assert_not_null(texture, "icon for %s must exist" % label)
	if texture == null:
		return
	assert_eq(texture.get_width(), 48, "%s must be 48 wide" % label)
	assert_eq(texture.get_height(), 48, "%s must be 48 tall" % label)
	var image: Image = texture.get_image()
	assert_not_null(image, "%s must expose image data" % label)
	if image != null:
		assert_true(image.get_format() == Image.FORMAT_RGBA8, "%s must be RGBA8" % label)


func test_all_required_keys_produce_cached_48x48_textures() -> void:
	SkirmishHudIcons.clear_cache()
	assert_eq(SkirmishHudIcons.get_cached_icon_count(), 0)
	var keys: Array[StringName] = _all_required_keys()
	for key: StringName in keys:
		assert_true(SkirmishHudIcons.is_known_key(key), "%s should be a known key" % key)
		_assert_48_rgba(SkirmishHudIcons.get_icon(key), String(key))
	assert_eq(SkirmishHudIcons.get_cached_icon_count(), keys.size(), "every key cached once")
	for key: StringName in keys:
		assert_true(SkirmishHudIcons.get_icon(key) == SkirmishHudIcons.get_icon(key), "%s cached" % key)


func test_registry_content_keys_are_known_and_have_distinct_dedicated_icons() -> void:
	SkirmishHudIcons.clear_cache()
	var registry_keys: Array[StringName] = _registry_content_keys()
	assert_greater(float(registry_keys.size()), 40.0, "registry exposes the expanded roster")
	# Every authored unit/building key and model key must be known and dedicated.
	for key: StringName in registry_keys:
		assert_true(SkirmishHudIcons.is_known_key(key), "registry key %s must be known" % key)
	# All content + ship/dock/resource keys must render unique, non-fallback pixels.
	var keys: Array[StringName] = _registry_content_keys()
	for key: StringName in NAVAL_KEYS:
		if not keys.has(key):
			keys.append(key)
	if not keys.has(&"building.dock"):
		keys.append(&"building.dock")
	for key: StringName in RESOURCE_KEYS:
		if not keys.has(key):
			keys.append(key)
	for unit_id: StringName in UNIT_KEYS:
		assert_true(registry_keys.has(unit_id), "registry should include unit %s" % unit_id)
	for building_id: StringName in BUILDING_KEYS:
		if building_id != &"building.dock":
			assert_true(registry_keys.has(building_id), "registry should include %s" % building_id)
	var fallback_hash: int = _image_hash(SkirmishHudIcons.get_icon(&"mystery.widget"))
	var seen: Dictionary = {}
	for key: StringName in keys:
		var texture: Texture2D = SkirmishHudIcons.get_icon(key)
		_assert_48_rgba(texture, String(key))
		if texture == null:
			continue
		var data_hash: int = _image_hash(texture)
		assert_true(data_hash != fallback_hash, "%s must not use the generic fallback glyph" % key)
		assert_false(seen.has(data_hash), "%s duplicates glyph pixels of %s" % [key, seen.get(data_hash, "")])
		seen[data_hash] = key
		# Glyph pixels must actually be drawn (non-empty alpha coverage).
		var image: Image = texture.get_image()
		var filled: int = 0
		for y: int in range(48):
			for x: int in range(48):
				if image.get_pixel(x, y).a > 0.5:
					filled += 1
		assert_greater(float(filled), 60.0, "%s glyph should have visible pixels" % key)


func test_unknown_keys_are_not_known_and_get_deterministic_generic_fallback() -> void:
	SkirmishHudIcons.clear_cache()
	var unknown: Array[StringName] = [&"mystery.widget", &"unit.dragon", &"", &"totally.unknown"]
	for key: StringName in unknown:
		assert_false(SkirmishHudIcons.is_known_key(key), "unknown key %s must not be known" % key)
		var texture: Texture2D = SkirmishHudIcons.get_icon(key)
		_assert_48_rgba(texture, "unknown %s" % key)
	var first: Texture2D = SkirmishHudIcons.get_icon(&"mystery.widget")
	var hash_before: int = _image_hash(first)
	var known_hash: int = _image_hash(SkirmishHudIcons.get_icon(&"unit.knight"))
	assert_true(hash_before != known_hash, "fallback differs from dedicated knight icon")
	SkirmishHudIcons.clear_cache()
	var regenerated: Texture2D = SkirmishHudIcons.get_icon(&"mystery.widget")
	assert_eq(_image_hash(regenerated), hash_before, "fallback glyph must be deterministic")
	assert_false(first == regenerated, "clear_cache forces regeneration")


func test_icon_keys_accept_full_ids_and_tech_prefix() -> void:
	for key: StringName in [&"unit.knight", &"building.market", &"resource.food", &"unit.war_galley"]:
		assert_true(SkirmishHudIcons.is_known_key(key), "%s known" % key)
		assert_not_null(SkirmishHudIcons.get_icon(key))
	assert_true(SkirmishHudIcons.is_known_key(&"tech.imperial_guard"), "tech keys are dynamic")
	assert_true(SkirmishHudIcons.is_known_key(&"tech.any_future_tech"), "future tech keys stay known")


func test_age_worker_and_tech_keys_have_distinct_known_glyphs() -> void:
	SkirmishHudIcons.clear_cache()
	var fallback_hash: int = _image_hash(SkirmishHudIcons.get_icon(&"mystery.widget"))
	var keys: Array[StringName] = []
	keys.append_array(AGE_KEYS)
	keys.append_array(WORKER_ROLE_KEYS)
	for age_id: StringName in SkirmishContentRegistry.get_age_ids():
		if not keys.has(age_id):
			keys.append(age_id)
	for tech_id: StringName in SkirmishContentRegistry.get_technology_ids():
		keys.append(tech_id)
	for worker_id: StringName in SkirmishContentRegistry.get_worker_specialization_ids():
		if not keys.has(worker_id):
			keys.append(worker_id)
	assert_greater(float(keys.size()), 25.0, "covers ages, worker roles and all technologies")
	var seen: Dictionary = {}
	for key: StringName in keys:
		assert_true(SkirmishHudIcons.is_known_key(key), "%s must be a known key" % key)
		var texture: Texture2D = SkirmishHudIcons.get_icon(key)
		_assert_48_rgba(texture, String(key))
		if texture == null:
			continue
		var data_hash: int = _image_hash(texture)
		assert_true(data_hash != fallback_hash, "%s must not use the generic fallback glyph" % key)
		assert_false(seen.has(data_hash), "%s duplicates glyph pixels of %s" % [key, seen.get(data_hash, "")])
		seen[data_hash] = key
	# Unknown age/worker/tech prefixed keys stay known with dedicated fallbacks.
	for future_key: StringName in [&"age.renaissance", &"worker.architect", &"tech.future_doctrine"]:
		assert_true(SkirmishHudIcons.is_known_key(future_key), "%s stays dynamically known" % future_key)
		_assert_48_rgba(SkirmishHudIcons.get_icon(future_key), String(future_key))


func test_regeneration_is_deterministic_and_cache_resets() -> void:
	SkirmishHudIcons.clear_cache()
	var keys: Array[StringName] = [&"unit.knight", &"unit.war_galley", &"building.market", &"resource.food", &"resource.gold"]
	var before: Dictionary = {}
	for key: StringName in keys:
		before[key] = _image_hash(SkirmishHudIcons.get_icon(key))
	assert_eq(SkirmishHudIcons.get_cached_icon_count(), keys.size())
	SkirmishHudIcons.clear_cache()
	assert_eq(SkirmishHudIcons.get_cached_icon_count(), 0)
	for key: StringName in keys:
		assert_eq(_image_hash(SkirmishHudIcons.get_icon(key)), int(before[key]), "%s deterministic" % key)
	assert_eq(SkirmishHudIcons.get_cached_icon_count(), keys.size())



func test_top_bar_action_glyphs_are_distinct_and_known() -> void:
	SkirmishHudIcons.clear_cache()
	var fallback_hash: int = _image_hash(SkirmishHudIcons.get_icon(&"mystery.widget"))
	var seen: Dictionary = {}
	for key: StringName in [&"action.chat", &"action.menu"]:
		assert_true(SkirmishHudIcons.is_known_key(key), "%s is a known key" % key)
		var texture: Texture2D = SkirmishHudIcons.get_icon(key)
		_assert_48_rgba(texture, String(key))
		assert_not_null(texture, "%s texture exists" % key)
		if texture == null:
			continue
		var data_hash: int = _image_hash(texture)
		assert_true(data_hash != fallback_hash, "%s must not use the generic fallback" % key)
		assert_false(seen.has(data_hash), "%s duplicates glyph pixels of %s" % [key, seen.get(data_hash, "")])
		seen[data_hash] = key
		var image: Image = texture.get_image()
		var filled: int = 0
		for y: int in range(48):
			for x: int in range(48):
				if image.get_pixel(x, y).a > 0.5:
					filled += 1
		assert_greater(float(filled), 60.0, "%s glyph should have visible pixels" % key)
