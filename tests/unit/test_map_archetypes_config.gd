extends "res://tests/framework/test_case.gd"
## Data-driven map archetype config contract: all 10 map types come from
## MapArchetypeConfig resources under data/maps/archetypes, validate cleanly,
## preserve the legacy 5 preview/metadata dicts and expose stable preview
## dictionaries + base strategies with no hardcoded archetype scripts.

const EXPECTED_IDS: Array[StringName] = [
	&"mainland", &"ponds", &"island", &"sea", &"oasis",
	&"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands",
]
const LEGACY_LABELS: Dictionary = {
	&"mainland": "Mainland Valley",
	&"ponds": "Ponds Plain",
	&"island": "Island",
	&"sea": "Sea Archipelago",
	&"oasis": "Desert Oasis",
}
const NEW_LABELS: Dictionary = {
	&"highlands": "Highlands",
	&"riverlands": "River Delta",
	&"twin_lakes": "Twin Lakes",
	&"badlands": "Badlands",
	&"marshlands": "Marshlands",
}
const PREVIEW_KEYS: Array[String] = [
	"kind", "land", "water", "river", "accent", "biome", "biome_label",
	"land_color", "water_color", "features", "recommended_players",
]


func test_registry_loads_ten_unique_configs_from_data_files() -> void:
	assert_eq(MapArchetypeRegistry.get_ids(), EXPECTED_IDS, "registry order lists all 10 archetypes")
	assert_eq(MapArchetypeRegistry.get_ids().size(), 10, "ten selectable map archetypes")
	assert_eq(MapArchetypeRegistry.validate_configs(), PackedStringArray(), "all configs validate cleanly")
	assert_eq(MapArchetypeRegistry.ARCHETYPE_CONFIG_PATHS.size(), 10, "config path table lists 10 entries")
	var labels: Dictionary = {}
	var strategies: Dictionary = {}
	for type_id: StringName in EXPECTED_IDS:
		var path: String = String(MapArchetypeRegistry.ARCHETYPE_CONFIG_PATHS.get(type_id, ""))
		assert_true(path.begins_with("res://data/maps/archetypes/") and path.ends_with(".tres"), "%s config lives under data/maps/archetypes" % String(type_id))
		assert_true(ResourceLoader.exists(path), "%s config resource exists" % String(type_id))
		var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(type_id)
		assert_not_null(config, "%s config loads" % String(type_id))
		if config == null:
			continue
		assert_eq(config.archetype_id, type_id, "%s config id matches registry" % String(type_id))
		assert_eq(config.validate(), PackedStringArray(), "%s config validate() clean" % String(type_id))
		assert_true(MapArchetypeConfig.VALID_STRATEGIES.has(config.base_strategy), "%s base strategy valid" % String(type_id))
		strategies[config.base_strategy] = true
		assert_eq(config.preview_kind, type_id, "%s preview kind matches id" % String(type_id))
		if LEGACY_LABELS.has(type_id):
			assert_eq(config.display_name, String(LEGACY_LABELS[type_id]), "%s legacy label preserved" % String(type_id))
		if NEW_LABELS.has(type_id):
			assert_eq(config.display_name, String(NEW_LABELS[type_id]), "%s new label preserved" % String(type_id))
		assert_false(labels.has(config.display_name), "%s label distinct" % String(type_id))
		labels[config.display_name] = true
		var archetype: MapArchetype = MapArchetypeRegistry.get_archetype(type_id)
		assert_true(archetype is ConfigurableMapArchetype, "%s archetype is config-backed" % String(type_id))
		if archetype is ConfigurableMapArchetype:
			assert_eq((archetype as ConfigurableMapArchetype).get_config(), config, "%s wrapper shares registry config" % String(type_id))
		assert_eq(archetype.get_id(), type_id)
		assert_eq(archetype.get_display_name(), config.display_name)
		assert_eq(archetype.get_description(), config.description)
		assert_eq(archetype.get_tags(), config.tags)
		assert_eq(archetype.get_preview(), config.build_preview())
	assert_eq(strategies.size(), MapArchetypeConfig.VALID_STRATEGIES.size(), "every declared base strategy has a registered config")
	assert_eq(MapTypeCatalog.get_ids(), EXPECTED_IDS, "catalog lists all 10 in registry order")
	assert_eq(MapTypeCatalog.get_base_strategy(&"highlands"), &"highlands", "catalog exposes base strategy")
	assert_eq(MapTypeCatalog.get_base_strategy(&"unknown_id"), &"mainland", "unknown base strategy falls back to mainland")
	assert_false(DirAccess.dir_exists_absolute("res://scripts/domain/maps/archetypes"), "no hardcoded per-archetype script directory remains")
	# Forced biome archetypes vs seed-driven legacy archetypes.
	var forced: Dictionary = {
		&"mainland": &"", &"ponds": &"", &"island": &"", &"sea": &"",
		&"oasis": &"desert", &"highlands": &"meadow", &"riverlands": &"meadow",
		&"twin_lakes": &"meadow", &"badlands": &"desert", &"marshlands": &"swamp",
	}
	for type_id: StringName in EXPECTED_IDS:
		var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(type_id)
		if config == null:
			continue
		assert_eq(config.biome_id, forced[type_id] as StringName, "%s forced biome config" % String(type_id))
		if not config.biome_id.is_empty():
			assert_eq(config.preview_biome, config.biome_id, "%s preview biome matches forced biome" % String(type_id))
		assert_eq(MapBiomeProfile.default_biome(type_id), config.biome_id, "%s default_biome delegates to config" % String(type_id))


func test_preview_dictionaries_keep_contract_for_every_archetype() -> void:
	for type_id: StringName in EXPECTED_IDS:
		var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(type_id)
		var preview: Dictionary = MapArchetypeRegistry.get_preview(type_id)
		var tag: String = String(type_id)
		for key: String in PREVIEW_KEYS:
			assert_true(preview.has(key), "%s preview has %s" % [tag, key])
		assert_eq(preview.get("kind"), type_id, "%s preview kind" % tag)
		assert_eq(preview.get("biome") as StringName, config.preview_biome, "%s preview biome" % tag)
		assert_eq(preview.get("biome_label"), String(MapBiomeProfile.BIOME_LABELS[config.preview_biome]), "%s preview biome label" % tag)
		assert_true(preview.get("accent") is Color, "%s preview accent Color" % tag)
		assert_true(preview.get("land_color") is Color, "%s preview land_color Color" % tag)
		assert_true(preview.get("water_color") is Color, "%s preview water_color Color" % tag)
		assert_true(preview.get("land_color") != preview.get("water_color"), "%s land/water colors differ" % tag)
		assert_true(preview.get("river") is PackedVector2Array, "%s preview river packed polyline" % tag)
		assert_true(preview.get("land") is Array, "%s preview land Array" % tag)
		assert_true(preview.get("water") is Array, "%s preview water Array" % tag)
		assert_true(preview.get("features") is Array, "%s preview features Array" % tag)
		var features: Array = preview.get("features") as Array
		assert_true(features.size() >= 5, "%s preview advertises features" % tag)
		assert_true(features.has("Mountains") and features.has("Hills"), "%s preview advertises Mountains/Hills" % tag)
		var seen: Dictionary = {}
		for feature: Variant in features:
			assert_true(feature is String and not String(feature).strip_edges().is_empty(), "%s feature string" % tag)
			assert_false(seen.has(String(feature)), "%s feature '%s' listed once" % [tag, String(feature)])
			seen[String(feature)] = true
		for list_key: String in ["land", "water"]:
			for raw_entry: Variant in preview.get(list_key) as Array:
				var entry: Dictionary = raw_entry as Dictionary
				var center: Vector2 = entry.get("center", Vector2(9.0, 9.0)) as Vector2
				var radius: float = float(entry.get("radius", -1.0))
				assert_true(absf(center.x) <= 1.0 and absf(center.y) <= 1.0, "%s %s center normalized" % [tag, list_key])
				assert_true(radius > 0.0 and radius <= 1.2, "%s %s radius valid" % [tag, list_key])
		for point: Vector2 in preview.get("river") as PackedVector2Array:
			assert_true(absf(point.x) <= 1.0 and absf(point.y) <= 1.0, "%s river point normalized" % tag)
		assert_eq(MapTypeCatalog.get_preview(type_id), preview, "%s catalog preview mirrors registry" % tag)
		assert_eq(MapTypeCatalog.get_label(type_id), MapArchetypeRegistry.get_label(type_id), "%s label accessor" % tag)
		assert_eq(MapTypeCatalog.get_description(type_id), MapArchetypeRegistry.get_description(type_id), "%s description accessor" % tag)
		assert_eq(MapTypeCatalog.get_tags(type_id), MapArchetypeRegistry.get_tags(type_id), "%s tags accessor" % tag)
		assert_eq(MapTypeCatalog.get_features(type_id).size(), features.size(), "%s features accessor" % tag)
		assert_true(MapTypeCatalog.get_recommended_players(type_id).contains("2"), "%s recommended range covers 2 players" % tag)
		assert_true(MapTypeCatalog.get_recommended_players(type_id).contains("8"), "%s recommended range covers 8 players" % tag)
	# Legacy preview metadata stays byte-for-byte compatible.
	assert_eq(MapArchetypeRegistry.get_label(&"mainland"), "Mainland Valley")
	assert_eq(MapArchetypeRegistry.get_label(&"sea"), "Sea Archipelago")
	var mainland_preview: Dictionary = MapArchetypeRegistry.get_preview(&"mainland")
	var mainland_water: Array = mainland_preview.get("water") as Array
	assert_eq(mainland_water.size(), 1, "mainland preview keeps one lake disc")
	assert_eq((mainland_water[0] as Dictionary).get("center"), Vector2(-0.38, 0.36))
	assert_almost_eq(float((mainland_water[0] as Dictionary).get("radius")), 0.22, 0.000001, "mainland preview lake radius")
	assert_eq(mainland_preview.get("river"), PackedVector2Array([
		Vector2(0.86, -0.22), Vector2(0.62, -0.42), Vector2(0.74, -0.72), Vector2(0.5, -0.9),
	]))
	assert_eq(mainland_preview.get("land_color"), Color(0.45, 0.66, 0.38))
	assert_eq(mainland_preview.get("accent"), Color(0.42, 0.68, 0.44))
	var sea_preview: Dictionary = MapArchetypeRegistry.get_preview(&"sea")
	assert_eq((sea_preview.get("land") as Array).size(), 5, "sea preview keeps 5 island discs")
	assert_eq((sea_preview.get("water") as Array).size(), 1, "sea preview keeps ocean disc")
	# New previews consume the same draw-model + 3D diorama pipeline.
	for type_id: StringName in [&"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands"]:
		var preview: Dictionary = MapTypeCatalog.get_preview(type_id)
		var draw: Dictionary = MapPreviewModel.build_draw_model(preview)
		assert_true(bool(draw.get("has_data", false)), "%s draw model has data" % String(type_id))
		assert_true((draw.get("land") as Array).size() >= 1, "%s draw model land" % String(type_id))
		var spec: Dictionary = MapPreview3DModel.build_diorama(preview)
		assert_true((spec.get("land") as Array).size() >= 1, "%s 3D diorama land" % String(type_id))
		assert_true((spec.get("trees") as Array).size() >= 6, "%s 3D diorama forests" % String(type_id))
		assert_eq((spec.get("sites") as Array).size(), MapPreview3DModel.DEFAULT_SITE_COUNT, "%s 3D diorama capture sites" % String(type_id))
	for terrain_type: StringName in [&"highlands", &"badlands"]:
		var preview: Dictionary = MapTypeCatalog.get_preview(terrain_type)
		assert_true(preview.has("mountain_centers") and preview.has("hill_centers"), "%s preview carries terrain peaks/hills" % String(terrain_type))
		var spec: Dictionary = MapPreview3DModel.build_diorama(preview)
		assert_true((spec.get("mountains") as Array).size() >= 2, "%s diorama shows rocky peaks" % String(terrain_type))
		assert_true((spec.get("hills") as Array).size() >= 2, "%s diorama shows hills" % String(terrain_type))


func test_invalid_config_values_are_rejected_by_validate() -> void:
	var base: MapArchetypeConfig = MapArchetypeRegistry.get_config(&"highlands")
	assert_not_null(base, "highlands config loads")
	if base == null:
		return
	var cases: Array[Dictionary] = [
		{"archetype_id": &"", "needle": "archetype_id"},
		{"display_name": "", "needle": "display_name"},
		{"description": " ", "needle": "description"},
		{"tags": PackedStringArray(), "needle": "tags"},
		{"base_strategy": &"atlantis", "needle": "base_strategy"},
		{"biome_id": &"lava", "needle": "biome_id"},
		{"preview_kind": &"other", "needle": "preview_kind"},
		{"preview_biome": &"lava", "needle": "preview_biome"},
		{"preview_biome_label": "", "needle": "preview_biome_label"},
		{"preview_accent": Color(0.2, 0.2, 0.2, 0.2), "needle": "preview_accent"},
		{"preview_water_color": Color(0.42, 0.56, 0.36, 1.0), "needle": "preview_water_color"},
		{"preview_water_radii": PackedFloat32Array([0.2, 0.3, 0.4]), "needle": "preview_water_radii"},
		{"preview_land_centers": PackedVector2Array([Vector2(1.5, 0.0)]), "needle": "preview_land_centers"},
		{"preview_land_radii": PackedFloat32Array([0.0]), "needle": "preview_land_radii"},
		{"preview_river": PackedVector2Array([Vector2(0.0, 0.0)]), "needle": "preview_river"},
		{"preview_features": PackedStringArray(), "needle": "preview_features"},
		{"preview_features": PackedStringArray(["Mountains", "Mountains"]), "needle": "more than once"},
		{"preview_mountain_radii": PackedFloat32Array([0.2]), "needle": "preview_mountain"},
		{"pond_counts": PackedInt32Array([2, 2, 2]), "needle": "pond_counts"},
		{"pond_counts": PackedInt32Array([2, 2, 1, 3, 3]), "needle": "pond_counts"},
		{"pond_radius_min": 9.0, "pond_radius_max": 8.0, "needle": "pond radius"},
		{"pond_radius_max": 20.0, "needle": "pond radius"},
		{"river_width_min": 12.0, "needle": "river width"},
		{"river_leg_fraction_min": 0.9, "needle": "river leg"},
		{"river_min_span_fraction": 0.9, "needle": "river_min_span_fraction"},
		{"river_attempts": 2, "needle": "river_attempts"},
		{"river_enabled": false, "river_required": true, "needle": "river_required"},
		{"ridge_pairs": 3, "needle": "ridge_pairs"},
		{"mountain_pair_bonus": 5, "needle": "mountain_pair_bonus"},
		{"hill_pair_bonus": 9, "needle": "hill_pair_bonus"},
		{"mountain_radius_scale": 2.0, "needle": "mountain_radius_scale"},
		{"hill_radius_scale": 0.1, "needle": "hill_radius_scale"},
		{"forest_radius_scale": 2.0, "needle": "forest_radius_scale"},
		{"forest_density_multiplier": 3.0, "needle": "forest_density_multiplier"},
		{"extra_clump_cap": 99, "needle": "extra_clump_cap"},
		{"resource_multiplier": 9.0, "needle": "resource_multiplier"},
	]
	for case_data: Dictionary in cases:
		var broken: MapArchetypeConfig = base.duplicate(true) as MapArchetypeConfig
		for field_name: Variant in case_data.keys():
			if String(field_name) == "needle":
				continue
			broken.set(String(field_name), case_data[field_name])
		var errors: PackedStringArray = broken.validate()
		var needle: String = String(case_data["needle"])
		var found: bool = false
		for message: String in errors:
			if message.contains(needle):
				found = true
				break
		assert_true(found, "config validate rejects %s (%s)" % [needle, str(errors)])


func test_config_parameters_drive_generated_maps() -> void:
	# Twin Lakes: two large mirrored ponds, no river, boosted fish budget.
	var twin: MapDefinition = MapGenerator.generate_for_match(317, &"duel", 2, null, &"twin_lakes")
	assert_eq(twin.validate(), PackedStringArray(), "twin lakes validates")
	assert_eq(twin.map_type_id, &"twin_lakes")
	assert_eq(twin.biome, &"meadow", "twin lakes forced meadow biome")
	assert_eq(twin.extra_water_centers.size(), 2, "twin lakes has exactly two lakes")
	assert_eq(twin.river_points.size(), 0, "twin lakes has no river")
	for index: int in range(twin.extra_water_radii.size()):
		var radius: float = twin.extra_water_radii[index]
		assert_true(radius >= 8.4 - 0.001 and radius <= 10.4 + 0.001, "twin lake %d radius in authored range (%.2f)" % [index, radius])
	var center: Vector2 = twin.playable_bounds.position + twin.playable_bounds.size * 0.5
	var twin_mid: Vector2 = (twin.extra_water_centers[0] + twin.extra_water_centers[1]) * 0.5
	assert_true(twin_mid.distance_to(center) <= 0.01, "twin lakes sit opposite around the map centre (%.3f m)" % twin_mid.distance_to(center))
	var preset_mult: float = float(MapSizePreset.get_preset(&"duel")["resource_multiplier"])
	var base_budget: int = MapBiomeProfile.fish_total(2, preset_mult, 0)
	assert_true(MapBiomeProfile.fish_budget(twin) >= base_budget, "twin lakes fish budget boosted by resource_multiplier")
	# Highlands: two ridge pairs, extra hills/mountains, meadow biome.
	var highlands: MapDefinition = MapGenerator.generate_for_match(317, &"duel", 2, null, &"highlands")
	assert_eq(highlands.validate(), PackedStringArray(), "highlands validates")
	assert_eq(highlands.map_type_id, &"highlands")
	assert_eq(highlands.biome, &"meadow", "highlands forced meadow biome")
	assert_eq(highlands.ridge_centers.size(), 4, "highlands config places two ridge pairs")
	assert_eq(highlands.pass_points.size(), 2, "highlands has one pass per ridge pair")
	assert_true(highlands.hill_centers.size() >= 6, "highlands adds extra hills (%d)" % highlands.hill_centers.size())
	assert_true(highlands.mountain_centers.size() >= 2, "highlands carries rocky mountains")
	# Marshlands: swamp biome, water-biased dense woodlines, many ponds.
	var marsh: MapDefinition = MapGenerator.generate_for_match(317, &"duel", 2, null, &"marshlands")
	assert_eq(marsh.validate(), PackedStringArray(), "marshlands validates")
	assert_eq(marsh.biome, &"swamp", "marshlands forced swamp biome")
	assert_eq(marsh.extra_water_centers.size(), 3, "marshlands duel places its configured 3 ponds")
	var marsh_profile: Dictionary = MapBiomeProfile.tree_profile(marsh.biome, marsh.map_type_id)
	assert_true(bool(marsh_profile["near_water"]), "marshlands woodlines are water-biased")
	assert_true(MapBiomeProfile.trees_per_player(marsh_profile) >= 90, "marshlands uses dense swamp tree budget")
	# Badlands: arid steppe biome, sparse desert treeline, rock pools.
	var badlands: MapDefinition = MapGenerator.generate_for_match(317, &"duel", 2, null, &"badlands")
	assert_eq(badlands.validate(), PackedStringArray(), "badlands validates")
	assert_eq(badlands.biome, &"desert", "badlands forced desert biome")
	assert_eq(badlands.extra_water_centers.size(), 2, "badlands duel places its configured 2 rock pools")
	var bad_profile: Dictionary = MapBiomeProfile.tree_profile(badlands.biome, badlands.map_type_id)
	assert_true(MapBiomeProfile.trees_per_player(bad_profile) <= 30, "badlands tree budget is sparse")
	# Riverlands: required broad river with fords and boosted resources.
	var river: MapDefinition = MapGenerator.generate_for_match(317, &"duel", 2, null, &"riverlands")
	assert_eq(river.validate(), PackedStringArray(), "riverlands validates")
	assert_eq(river.biome, &"meadow", "riverlands forced meadow biome")
	assert_true(river.has_river(), "riverlands always places its main river")
	assert_true(river.river_width >= 6.0 - 0.001 and river.river_width <= 7.4 + 0.001, "riverlands broad river width")
	assert_true(river.ford_points.size() >= 2, "riverlands river comes with wide fords")
	assert_true(MapBiomeProfile.fish_budget(river) >= MapBiomeProfile.fish_total(2, preset_mult, 0), "riverlands fish budget boosted")
