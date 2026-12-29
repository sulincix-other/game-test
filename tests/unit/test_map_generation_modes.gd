extends "res://tests/framework/test_case.gd"
## Focused coverage for the `unknown` and `random` generator modes: registry
## metadata/previews, deterministic resolution from the match seed, variation
## across seeds, concrete returned map_type_id, MultiplayerMapValidator
## validity across duel/four, non-recursive registry archetypes and setup state.

const GEN = preload("res://scripts/domain/maps/map_generator.gd")


func before_each() -> void:
	MatchSetupState.reset()


func after_each() -> void:
	MatchSetupState.reset()


func test_registry_modes_metadata_and_previews() -> void:
	var ids: Array[StringName] = MapArchetypeRegistry.get_ids()
	assert_eq(ids.size(), 15, "15 registry entries")
	assert_eq(ids[0], &"unknown", "unknown first")
	assert_eq(ids[1], &"random", "random second")
	assert_eq(ids[2], &"woodland", "woodland third")
	assert_eq(ids[3], &"black_forest", "black_forest fourth")
	assert_eq(ids[4], &"pinewood", "pinewood fifth")
	assert_eq(MapArchetypeRegistry.validate_configs().size(), 0, "registry configs validate: %s" % MapArchetypeRegistry.validate_configs())
	assert_eq(MapArchetypeRegistry.get_concrete_ids().size(), 13, "13 concrete archetypes")
	assert_eq(MapTypeCatalog.get_ids(), ids, "catalog mirrors registry order")
	for mode_id: StringName in [&"unknown", &"random"]:
		assert_true(MapArchetypeRegistry.is_valid_id(mode_id), "%s is valid" % mode_id)
		assert_true(MapArchetypeRegistry.is_mode_id(mode_id), "%s is a generator mode" % mode_id)
		assert_true(MapTypeCatalog.is_mode_id(mode_id), "catalog sees %s as mode" % mode_id)
		assert_false(MapArchetypeRegistry.get_concrete_ids().has(mode_id), "%s is not concrete" % mode_id)
		var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(mode_id)
		assert_not_null(config, "%s config loads" % mode_id)
		if config != null:
			assert_eq(config.base_strategy, mode_id, "%s base strategy" % mode_id)
			assert_eq(config.preview_kind, mode_id, "%s preview kind" % mode_id)
			assert_eq(config.validate().size(), 0, "%s config validates" % mode_id)
		assert_false(MapTypeCatalog.get_label(mode_id).strip_edges().is_empty(), "%s label" % mode_id)
		assert_false(MapTypeCatalog.get_description(mode_id).strip_edges().is_empty(), "%s description" % mode_id)
		assert_true(MapTypeCatalog.get_tags(mode_id).size() > 0, "%s tags" % mode_id)
		var preview: Dictionary = MapTypeCatalog.get_preview(mode_id)
		var model: Dictionary = MapPreviewModel.build_draw_model(preview)
		assert_true(bool(model.get("has_data", false)), "%s draw model has data" % mode_id)
		assert_eq(StringName(String(model.get("kind", &""))), mode_id, "%s draw model kind" % mode_id)
		assert_true((model.get("land", []) as Array).size() > 0, "%s renders land" % mode_id)
		var diorama: Dictionary = MapPreview3DModel.build_diorama(preview)
		assert_true(bool(diorama.get("has_data", false)), "%s diorama has data" % mode_id)
		assert_eq(StringName(String(diorama.get("kind", &""))), mode_id, "%s diorama kind" % mode_id)
		assert_true(bool(diorama.get("is_generator_mode", false)), "%s diorama marks generator mode" % mode_id)
		assert_true((diorama.get("starts", []) as Array).size() > 0, "%s diorama has starts" % mode_id)
	assert_eq(MapTypeCatalog.get_concrete_ids().size(), 13, "catalog concrete ids exclude modes")
	assert_eq(MapSelect.format_picker_count(15, 7), "15 available · 7 more below ▾", "picker header reports 15 available")


func test_mode_resolution_covers_all_concrete_archetypes_and_biomes() -> void:
	var concrete_seen: Dictionary = {}
	var unknown_base_seen: Dictionary = {}
	var biome_seen: Dictionary = {}
	for seed_value: int in range(1, 161):
		var random_base: StringName = GEN.resolve_mode_archetype(seed_value, &"random")
		var unknown_base: StringName = GEN.resolve_mode_archetype(seed_value, &"unknown")
		concrete_seen[random_base] = true
		unknown_base_seen[unknown_base] = true
		biome_seen[GEN.resolve_unknown_biome(seed_value)] = true
		assert_true(MapArchetypeRegistry.CONCRETE_IDS.has(random_base), "random resolves concrete")
		assert_true(MapArchetypeRegistry.CONCRETE_IDS.has(unknown_base), "unknown resolves concrete")
		assert_false(MapArchetypeRegistry.is_mode_id(random_base), "random never returns a mode")
		assert_false(MapArchetypeRegistry.is_mode_id(unknown_base), "unknown never returns a mode")
	assert_eq(concrete_seen.size(), 13, "random can resolve every concrete archetype")
	assert_eq(unknown_base_seen.size(), 13, "unknown can resolve every concrete archetype")
	assert_eq(biome_seen.size(), MapBiomeProfile.BIOME_ORDER.size(), "unknown can roll all four biomes")


func test_random_mode_deterministic_concrete_and_valid() -> void:
	var seeds: Array[int] = [42, 123, 456, 789, 1337, 2024]
	var archetypes_seen: Dictionary = {}
	var signatures_seen: Dictionary = {}
	for seed_value: int in seeds:
		var first: MapDefinition = GEN.generate_for_match(seed_value, &"duel", 2, null, &"random")
		var second: MapDefinition = GEN.generate_for_match(seed_value, &"duel", 2, null, &"random")
		assert_not_null(first, "random seed %d generates" % seed_value)
		assert_not_null(second, "random seed %d repeat generates" % seed_value)
		if first == null or second == null:
			continue
		var expected_id: StringName = GEN.resolve_mode_archetype(seed_value, &"random")
		assert_eq(first.map_type_id, expected_id, "random returns resolved concrete id")
		assert_true(MapArchetypeRegistry.CONCRETE_IDS.has(first.map_type_id), "random map_type_id is concrete")
		assert_false(MapArchetypeRegistry.is_mode_id(first.map_type_id), "random map_type_id is not a mode")
		assert_eq(first.display_name, MapArchetypeRegistry.get_label(first.map_type_id), "random display name is concrete label")
		assert_eq(_signature(first), _signature(second), "random generation is deterministic for seed %d" % seed_value)
		var errors: PackedStringArray = MultiplayerMapValidator.validate(first)
		assert_eq(errors.size(), 0, "random seed %d validates: %s" % [seed_value, errors])
		archetypes_seen[first.map_type_id] = true
		signatures_seen[_signature(first)] = true
	assert_true(archetypes_seen.size() > 1, "random varies concrete archetype across seeds")
	assert_true(signatures_seen.size() > 1, "random varies layout across seeds")


func test_unknown_mode_deterministic_concrete_and_valid() -> void:
	var seeds: Array[int] = [42, 123, 456, 789]
	var archetypes_seen: Dictionary = {}
	var biomes_seen: Dictionary = {}
	var signatures_seen: Dictionary = {}
	for seed_value: int in seeds:
		for size_id: StringName in [MapSizePreset.ID_DUEL, MapSizePreset.ID_FOUR]:
			var players: int = 2 if size_id == MapSizePreset.ID_DUEL else 4
			var first: MapDefinition = GEN.generate_for_match(seed_value, size_id, players, null, &"unknown")
			var second: MapDefinition = GEN.generate_for_match(seed_value, size_id, players, null, &"unknown")
			assert_not_null(first, "unknown seed %d %s generates" % [seed_value, size_id])
			assert_not_null(second, "unknown seed %d %s repeat generates" % [seed_value, size_id])
			if first == null or second == null:
				continue
			var expected_id: StringName = GEN.resolve_mode_archetype(seed_value, &"unknown")
			assert_eq(first.map_type_id, expected_id, "unknown returns concrete base id")
			assert_true(MapArchetypeRegistry.CONCRETE_IDS.has(first.map_type_id), "unknown map_type_id is concrete")
			assert_false(MapArchetypeRegistry.is_mode_id(first.map_type_id), "unknown map_type_id is not a mode")
			assert_true(first.display_name.begins_with("Unknown "), "unknown display name marks Unknown")
			assert_true(first.display_name.contains(MapArchetypeRegistry.get_label(first.map_type_id)), "unknown display name includes concrete name")
			assert_eq(first.biome, GEN.resolve_unknown_biome(seed_value), "unknown applies rolled biome")
			assert_eq(_signature(first), _signature(second), "unknown deterministic for %d/%s" % [seed_value, size_id])
			var errors: PackedStringArray = MultiplayerMapValidator.validate(first)
			assert_eq(errors.size(), 0, "unknown %d/%s validates: %s" % [seed_value, size_id, errors])
			if size_id == MapSizePreset.ID_DUEL:
				archetypes_seen[first.map_type_id] = true
				biomes_seen[first.biome] = true
				signatures_seen[_signature(first)] = true
	assert_true(archetypes_seen.size() > 1, "unknown varies base archetype across seeds")
	assert_true(biomes_seen.size() > 1, "unknown varies biome across seeds")
	assert_true(signatures_seen.size() > 1, "unknown varies layout across seeds")


func test_unknown_mode_generates_each_rolled_biome_validly() -> void:
	var seed_for_biome: Dictionary = {}
	for seed_value: int in range(1, 257):
		var biome: StringName = GEN.resolve_unknown_biome(seed_value)
		if not seed_for_biome.has(biome):
			seed_for_biome[biome] = seed_value
		if seed_for_biome.size() == MapBiomeProfile.BIOME_ORDER.size():
			break
	assert_eq(seed_for_biome.size(), MapBiomeProfile.BIOME_ORDER.size(), "found a seed for each biome")
	for biome: StringName in MapBiomeProfile.BIOME_ORDER:
		var seed_value: int = int(seed_for_biome.get(biome, 0))
		var definition: MapDefinition = GEN.generate_for_match(seed_value, &"duel", 2, null, &"unknown")
		assert_not_null(definition, "unknown biome %s generates" % biome)
		if definition == null:
			continue
		assert_eq(definition.biome, biome, "unknown keeps rolled biome %s" % biome)
		var errors: PackedStringArray = MultiplayerMapValidator.validate(definition)
		assert_eq(errors.size(), 0, "unknown biome %s validates: %s" % [biome, errors])


func test_registry_mode_archetypes_do_not_recurse() -> void:
	for mode_id: StringName in [&"unknown", &"random"]:
		var archetype: MapArchetype = MapArchetypeRegistry.get_archetype(mode_id)
		assert_not_null(archetype, "%s archetype loads" % mode_id)
		if archetype == null:
			continue
		var via_archetype: MapDefinition = archetype.generate(4242, &"duel", 2, null)
		var via_generator: MapDefinition = GEN.generate_for_match(4242, &"duel", 2, null, mode_id)
		assert_not_null(via_archetype, "%s archetype.generate terminates" % mode_id)
		assert_not_null(via_generator, "%s generate_for_match terminates" % mode_id)
		if via_archetype != null and via_generator != null:
			assert_eq(via_archetype.map_type_id, via_generator.map_type_id, "%s archetype path resolves same concrete id" % mode_id)
			assert_eq(_signature(via_archetype), _signature(via_generator), "%s archetype path matches generator" % mode_id)
			assert_true(MapArchetypeRegistry.CONCRETE_IDS.has(via_archetype.map_type_id), "%s returns concrete id" % mode_id)


func test_setup_state_keeps_unknown_and_random_labels() -> void:
	for mode_id: StringName in [&"unknown", &"random"]:
		assert_true(MatchSetupState.set_map_type(mode_id), "%s selectable in setup state" % mode_id)
		assert_eq(MatchSetupState.get_map_type_id(), mode_id, "%s stored" % mode_id)
		assert_eq(MatchSetupState.get_map_type_label(), MapTypeCatalog.get_label(mode_id), "%s label resolves" % mode_id)
		var plan: Dictionary = MatchSetupState.resolve_match_plan(MapSizePreset.ID_FOUR, 777, {}, mode_id)
		assert_eq(StringName(String(plan.get("map_type_id", ""))), mode_id, "plan keeps %s mode" % mode_id)
		var definition: MapDefinition = GEN.generate_for_match(
			int(plan.get("seed", 0)), StringName(String(plan.get("size_id", ""))), 4, null,
			StringName(String(plan.get("map_type_id", "")))
		)
		assert_not_null(definition, "plan generates %s map" % mode_id)
		if definition != null:
			assert_true(MapArchetypeRegistry.CONCRETE_IDS.has(definition.map_type_id), "%s plan resolves concrete at generation" % mode_id)


func test_mode_ids_pass_lobby_network_validation() -> void:
	for mode_id: StringName in [&"unknown", &"random"]:
		var result: Dictionary = RoomRosterSupport.sanitize_option_patch({"map_type_id": String(mode_id)})
		assert_true(bool(result.get("ok", false)), "%s accepted by room settings validation" % mode_id)
		var options: Dictionary = result.get("options", {}) as Dictionary
		assert_eq(String(options.get("map_type_id", "")), String(mode_id), "%s preserved in validated options" % mode_id)
	assert_false(bool(RoomRosterSupport.sanitize_option_patch({"map_type_id": "bogus"}).get("ok", true)), "unknown map id rejected by room settings")


func _signature(definition: MapDefinition) -> String:
	if definition == null:
		return ""
	return "%s|%s|%d|%s|%.3f,%.3f|%s|%d|%s|%d|%d" % [
		String(definition.map_type_id), String(definition.biome), definition.terrain_seed,
		str(definition.spawn_points), definition.spawn_position.x, definition.spawn_position.z,
		definition.map_size_id, definition.forest_centers.size(), str(definition.river_points),
		definition.mountain_centers.size(), definition.extra_water_centers.size(),
	]
