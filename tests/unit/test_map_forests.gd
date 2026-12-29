extends "res://tests/framework/test_case.gd"
## Focused coverage for the forest map archetypes (woodland, black_forest,
## pinewood): registry/UI metadata, forest biome + dense-forest configs,
## validation across duel/four, determinism, distinct layouts and JSON defs.

const GEN = preload("res://scripts/domain/maps/map_generator.gd")
const FOREST_IDS: Array[StringName] = [&"woodland", &"black_forest", &"pinewood"]
const EXPECTED_NAMES: Dictionary = {
	&"woodland": "Woodland", &"black_forest": "Black Forest", &"pinewood": "Pinewood",
}


func test_forest_archetypes_registered_after_modes_with_metadata() -> void:
	var ids: Array[StringName] = MapArchetypeRegistry.get_ids()
	assert_eq(ids.size(), 15, "registry exposes 15 selectable entries")
	assert_eq(ids[0], &"unknown", "unknown first")
	assert_eq(ids[1], &"random", "random second")
	assert_eq(ids[2], &"woodland", "woodland third")
	assert_eq(ids[3], &"black_forest", "black_forest fourth")
	assert_eq(ids[4], &"pinewood", "pinewood fifth")
	assert_eq(MapArchetypeRegistry.get_concrete_ids().size(), 13, "13 concrete archetypes")
	assert_eq(MapArchetypeRegistry.validate_configs().size(), 0, "registry configs validate: %s" % MapArchetypeRegistry.validate_configs())
	for id: StringName in FOREST_IDS:
		assert_true(MapArchetypeRegistry.is_valid_id(id), "%s is registered" % id)
		assert_false(MapArchetypeRegistry.is_mode_id(id), "%s is a concrete map" % id)
		assert_true(MapArchetypeRegistry.get_concrete_ids().has(id), "%s is concrete" % id)
		assert_eq(MapArchetypeRegistry.get_label(id), String(EXPECTED_NAMES[id]), "%s label" % id)
		var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(id)
		assert_not_null(config, "%s config loads" % id)
		if config == null:
			continue
		assert_eq(config.base_strategy, id, "%s uses its own data-driven strategy" % id)
		assert_eq(config.biome_id, &"forest", "%s forces forest biome" % id)
		assert_eq(config.preview_biome, &"forest", "%s preview advertises forest biome" % id)
		assert_eq(config.validate().size(), 0, "%s config validates: %s" % [id, config.validate()])
		assert_true(config.forest_density_multiplier >= 1.25, "%s has high forest density" % id)
		assert_true(config.forest_radius_scale > 1.0, "%s has enlarged forest radii" % id)
		assert_true(config.extra_clump_cap >= 6, "%s raises extra clump cap" % id)
		assert_true(MapTypeCatalog.get_tags(id).size() > 0, "%s has tags" % id)
		assert_true(MapTypeCatalog.get_features(id).size() > 0, "%s has features" % id)
		var preview: Dictionary = MapTypeCatalog.get_preview(id)
		var model: Dictionary = MapPreviewModel.build_draw_model(preview)
		assert_true(bool(model.get("has_data", false)), "%s draw model has data" % id)
		assert_eq(StringName(String(model.get("kind", &""))), id, "%s draw model kind" % id)
		assert_eq(StringName(String(model.get("biome", &""))), &"woodland", "%s maps to woodland palette" % id)
		var diorama: Dictionary = MapPreview3DModel.build_diorama(preview)
		assert_true(bool(diorama.get("has_data", false)), "%s diorama has data" % id)
		assert_true(bool(diorama.get("is_forest_map", false)), "%s diorama is forest map" % id)
		assert_true(float(diorama.get("forest_density_scale", 1.0)) > 1.0, "%s diorama is denser than open maps" % id)
		assert_true((diorama.get("trees", []) as Array).size() > 0, "%s diorama renders trees" % id)


func test_forest_configs_have_distinct_geography() -> void:
	var woodland: MapArchetypeConfig = MapArchetypeRegistry.get_config(&"woodland")
	var black_forest: MapArchetypeConfig = MapArchetypeRegistry.get_config(&"black_forest")
	var pinewood: MapArchetypeConfig = MapArchetypeRegistry.get_config(&"pinewood")
	assert_not_null(woodland, "woodland config")
	assert_not_null(black_forest, "black_forest config")
	assert_not_null(pinewood, "pinewood config")
	if woodland == null or black_forest == null or pinewood == null:
		return
	assert_true(woodland.river_enabled, "woodland has a winding creek")
	assert_false(black_forest.river_enabled, "black_forest has no river")
	assert_false(pinewood.river_enabled, "pinewood has no river")
	assert_eq(black_forest.ridge_pairs, 2, "black_forest has twin ridge pairs")
	assert_eq(black_forest.mountain_pair_bonus, 2, "black_forest has extra peaks")
	assert_eq(black_forest.hill_pair_bonus, 0, "black_forest has no hill bonus")
	assert_eq(pinewood.ridge_pairs, 1, "pinewood has a single ridge pair")
	assert_eq(pinewood.hill_pair_bonus, 2, "pinewood has rolling hills")
	assert_true(black_forest.forest_density_multiplier > pinewood.forest_density_multiplier, "black_forest denser than pinewood")
	assert_true(pinewood.forest_density_multiplier > woodland.forest_density_multiplier, "pinewood denser than woodland")
	assert_eq(woodland.river_strategy, &"winding_creek", "woodland uses the winding S creek")
	assert_false(black_forest.river_enabled, "black_forest disables river geometry")
	var signatures: Dictionary = {}
	for id: StringName in FOREST_IDS:
		var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(id)
		if config == null:
			continue
		signatures["%s|%s|%d|%d|%d|%.2f" % [
			str(config.river_enabled), str(config.pond_counts), config.ridge_pairs,
			config.mountain_pair_bonus, config.hill_pair_bonus, config.forest_density_multiplier,
		]] = true
	assert_eq(signatures.size(), FOREST_IDS.size(), "each forest config has distinct geography")


func test_forest_map_generation_valid_deterministic_and_dense() -> void:
	for id: StringName in FOREST_IDS:
		for size_id: StringName in [MapSizePreset.ID_DUEL, MapSizePreset.ID_FOUR]:
			var players: int = 2 if size_id == MapSizePreset.ID_DUEL else 4
			for seed_value: int in [61]:
				var first: MapDefinition = GEN.generate_for_match(seed_value, size_id, players, null, id)
				var second: MapDefinition = GEN.generate_for_match(seed_value, size_id, players, null, id)
				assert_not_null(first, "%s %s/%d generates" % [String(id), String(size_id), seed_value])
				assert_not_null(second, "%s %s/%d repeat" % [String(id), String(size_id), seed_value])
				if first == null or second == null:
					continue
				assert_eq(first.map_type_id, id, "%s keeps map_type_id" % String(id))
				assert_eq(first.biome, &"forest", "%s forces forest biome" % String(id))
				assert_true(first.forest_centers.size() > 0, "%s has forests" % String(id))
				assert_eq(first.validate().size(), 0, "%s %s validates: %s" % [String(id), String(size_id), first.validate()])
				assert_eq(MultiplayerMapValidator.validate(first).size(), 0, "%s %s multiplayer validates: %s" % [String(id), String(size_id), MultiplayerMapValidator.validate(first)])
				assert_eq(_signature(first), _signature(second), "%s %s/%d deterministic" % [String(id), String(size_id), seed_value])
			var dense: MapDefinition = GEN.generate_for_match(42, size_id, players, null, id)
			var open: MapDefinition = GEN.generate_for_match(42, size_id, players, null, &"mainland")
			assert_not_null(dense, "%s %s dense sample" % [String(id), String(size_id)])
			assert_not_null(open, "mainland %s open sample" % String(size_id))
			if dense != null and open != null:
				var dense_per_player: float = float(MapBiomeProfile.woodline_tree_budget(dense)) / float(players)
				var open_per_player: float = float(MapBiomeProfile.woodline_tree_budget(open)) / float(players)
				assert_true(dense_per_player > open_per_player * 1.5, "%s %s is clearly denser in trees (%.0f vs %.0f)" % [String(id), String(size_id), dense_per_player, open_per_player])
	for size_id: StringName in [MapSizePreset.ID_DUEL, MapSizePreset.ID_FOUR]:
		var players: int = 2 if size_id == MapSizePreset.ID_DUEL else 4
		var signatures: Dictionary = {}
		var budgets: Dictionary = {}
		for id: StringName in FOREST_IDS:
			var definition: MapDefinition = GEN.generate_for_match(42, size_id, players, null, id)
			assert_not_null(definition, "%s %s distinct sample" % [String(id), String(size_id)])
			if definition == null:
				continue
			signatures[_signature(definition)] = true
			budgets[MapBiomeProfile.woodline_tree_budget(definition)] = true
		assert_eq(signatures.size(), FOREST_IDS.size(), "forest maps produce distinct %s layouts" % String(size_id))
		assert_true(budgets.size() > 1, "forest maps vary tree budgets across %s" % String(size_id))


func test_forest_json_definitions_valid_and_match_generator() -> void:
	var black_budget: int = 0
	var light_budget: int = 0
	for id: StringName in FOREST_IDS:
		var raw: Dictionary = MapDefinitionFromJson.get_map_by_id(String(id))
		assert_false(raw.is_empty(), "%s JSON exists" % String(id))
		if raw.is_empty():
			continue
		assert_eq(String(raw.get("biome", "")), "forest", "%s JSON biome forest" % String(id))
		var definition: MapDefinition = MapDefinitionFromJson.create_map_definition(String(id))
		assert_not_null(definition, "%s JSON creates definition" % String(id))
		if definition == null:
			continue
		assert_eq(definition.validate().size(), 0, "%s JSON definition validates: %s" % [String(id), definition.validate()])
		assert_eq(MultiplayerMapValidator.validate(definition).size(), 0, "%s JSON multiplayer validates" % String(id))
		assert_eq(definition.biome, &"forest", "%s JSON loaded biome forest" % String(id))
		assert_true(definition.forest_centers.size() >= 10, "%s JSON definition is heavily forested" % String(id))
		var budget: int = MapBiomeProfile.woodline_tree_budget(definition)
		if id == &"black_forest":
			black_budget = budget
		elif id == &"woodland":
			light_budget = budget
	assert_true(black_budget > light_budget, "black_forest JSON tree budget exceeds woodland")


func _signature(definition: MapDefinition) -> String:
	if definition == null:
		return ""
	return "%s|%s|%d|%s|%d|%d|%d|%s|%s" % [
		String(definition.map_type_id), String(definition.biome), definition.forest_centers.size(),
		str(definition.extra_water_centers), definition.mountain_centers.size(),
		definition.hill_centers.size(), definition.ridge_centers.size(),
		str(definition.river_points), str(definition.spawn_points),
	]
