extends "res://tests/framework/test_case.gd"
## MAP-VERIFY (Part 2): integration checks for map-type preview metadata,
## catalog/registry consistency, deterministic archetype x size resolution,
## buildable base space and spawn reachability across 2..8 players.
##
## Preview metadata contract consumed by map select ([MapTypeCatalog],
## [MapArchetypeRegistry], [MapPreviewModel]): `kind`, `land`, `water`, `river`,
## `accent`, `biome` (valid MapDefinition.BIOME_IDS id), `biome_label`
## (non-empty), `land_color` / `water_color` (opaque valid Colors), `features`
## (non-empty array of display strings), `recommended_players` (range covering
## 2..max preset capacity = 8). Generated [MapDefinition]s must carry valid
## `biome`, `map_type_id`, `map_id`, `display_name` and capacity metadata.
##
## Buildable-space thresholds (measured minima over archetypes/presets/counts):
## - MapOpenness.buildable_space: every spawn clearing keeps at least
##   MIN_CLEARING_BUILD_SLOTS = 8 production-footprint (3.3 m) slots and
##   CLEARING_OPEN_FRACTION_MIN = 0.50 open clearing samples (measured min
##   10 slots / 0.53 on sea islets, 78 slots / 0.71 elsewhere).
## - Town-Center footprint (4.4 m) slots inside the clearing >= 4 per spawn
##   (measured min 5 on cramped sea islets, >= 43 elsewhere); on non-sea
##   archetypes the Town Center is also buildable exactly at the spawn point.
##   Sea islets relax tree clearance to 2.2 m (MapResourceLayout._spawn_limit),
##   so a tree can overlap the exact spawn-centre TC square; the clearing still
##   offers >= 4 TC-sized sites.
## - Whole-map buildable fraction: sea >= 0.025, others >= 0.10 (small
##   footprint); structure/large fractions >= 0.015 / >= 0.005 sea (measured
##   minimum 0.008 large on cramped sea/duel islets), else >= 0.10 / >= 0.08;
##   central-plain structure buildable fraction >= 0.15 on non-sea archetypes
##   (measured min 0.16 on island/six 6p with full-terrain bounds; 0.22 on
##   island/eight 8p, 0.26+ elsewhere).
## - Spawn ring fairness: `(max - min) / max` radius spread <= 0.12 for any
##   2-player map and <= 0.22 for 3..8 players; pairwise spawn spacing >= 8 m
##   (measured worst 0.089 / 0.170 / 16.7 m).
## - Reachability (1 m grid flood over dry land, fords passable, water, ridge
##   cores and mountain cores blocked): non-sea spawns reach the centre, their
##   home nodes and every contested pile; sea spawns reach their own island's
##   home nodes, and each contested pile sits either on a spawn island
##   (reachable by land from that spawn) or on the neutral spawn-less central
##   island (naval crossing by design).

const ARCHETYPES: Array[StringName] = [&"mainland", &"ponds", &"island", &"sea", &"oasis"]
const METADATA_SEEDS: Array[int] = [317]
const MATRIX_SEED: int = 317
const ALT_SEED: int = 4243
const LAYOUT_FIELDS: Array[StringName] = [
	&"spawn_points", &"spawn_position", &"opposing_spawn", &"water_center",
	&"water_radius", &"river_points", &"river_width", &"ford_points",
	&"extra_water_centers", &"extra_water_radii", &"land_centers", &"land_radii",
	&"ridge_centers", &"ridge_radius", &"ridge_height", &"pass_points",
	&"forest_centers", &"forest_radii", &"forest_themes", &"terrain_seed",
	&"biome", &"map_size_id", &"map_type_id", &"player_capacity",
	&"ground_size", &"playable_bounds",
]
const MIN_CLEARING_BUILD_SLOTS: int = 8
const CLEARING_OPEN_FRACTION_MIN: float = 0.50
const MIN_TC_SLOTS_PER_SPAWN: int = 4
const PAIR_RADIUS_SPREAD_MAX_2P: float = 0.12
const RING_RADIUS_SPREAD_MAX: float = 0.22
const MIN_SPAWN_PAIR_SPACING: float = 8.0

static var _cache: Dictionary = {}


func _entry(type_id: StringName, size_id: StringName, seed_value: int, count: int = -1) -> Dictionary:
	var cap: int = MapSizePreset.get_capacity(size_id)
	var players: int = cap if count <= 0 else clampi(count, 2, cap)
	var key: String = "%s|%s|%d|%d" % [String(type_id), String(size_id), players, seed_value]
	if _cache.has(key):
		return _cache[key] as Dictionary
	var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, players, null, type_id)
	var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
	var entry: Dictionary = {"definition": definition, "layout": layout}
	_cache[key] = entry
	return entry


## Deterministic cached results per generated definition: several tests assert
## the same heavy validation/buildable-space report for the same entry.
func _validated(entry: Dictionary) -> PackedStringArray:
	if not entry.has("validation"):
		entry["validation"] = MapGenerator.validate_multiplayer_definition(entry["definition"] as MapDefinition)
	return entry["validation"] as PackedStringArray


func _buildable(entry: Dictionary) -> Dictionary:
	if not entry.has("buildable"):
		entry["buildable"] = MapOpenness.buildable_space(
			entry["definition"] as MapDefinition, entry["layout"] as Array[Dictionary]
		)
	return entry["buildable"] as Dictionary


func _node_grid(entry: Dictionary) -> Dictionary:
	if not entry.has("node_grid"):
		entry["node_grid"] = MapOpenness.build_layout_grid(entry["layout"] as Array[Dictionary])
	return entry["node_grid"] as Dictionary


func _label(type_id: StringName, size_id: StringName, seed_value: int, count: int, definition: MapDefinition) -> String:
	return "%s/%s/p%d/seed=%d" % [String(type_id), String(size_id), count, seed_value]


## Parses a recommended-player range such as "2–8" or "2-8 players" into
## Vector2i(min, max); returns (-1, -1) when unparseable.
func _parse_recommended_range(text: String) -> Vector2i:
	var cleaned: String = text.strip_edges().to_lower().replace("players", "").replace("player", "").strip_edges()
	for separator: String in ["–", "—", "-", "..", "to"]:
		if cleaned.contains(separator):
			var parts: PackedStringArray = cleaned.split(separator, false)
			if parts.size() == 2 and parts[0].strip_edges().is_valid_int() and parts[1].strip_edges().is_valid_int():
				var low: int = int(parts[0].strip_edges())
				var high: int = int(parts[1].strip_edges())
				return Vector2i(mini(low, high), maxi(low, high))
	if cleaned.is_valid_int():
		var single: int = int(cleaned)
		return Vector2i(single, single)
	return Vector2i(-1, -1)


func _assert_color(value: Variant, tag: String) -> void:
	assert_true(value is Color, "%s is a Color" % tag)
	if not (value is Color):
		return
	var color: Color = value as Color
	assert_true(is_finite(color.r) and is_finite(color.g) and is_finite(color.b) and is_finite(color.a), "%s channels finite" % tag)
	assert_true(color.r >= 0.0 and color.r <= 1.0 and color.g >= 0.0 and color.g <= 1.0 and color.b >= 0.0 and color.b <= 1.0, "%s rgb within 0..1 (%s)" % [tag, str(color)])
	assert_true(color.a >= 0.99, "%s opaque (alpha %.2f)" % [tag, color.a])


# --- Tests ------------------------------------------------------------------

func test_catalog_and_registry_advertise_complete_valid_metadata() -> void:
	var registry_ids: Array[StringName] = MapArchetypeRegistry.get_ids()
	var catalog_ids: Array[StringName] = MapTypeCatalog.get_ids()
	assert_eq(catalog_ids, registry_ids, "MapTypeCatalog lists the registry archetypes in order")
	assert_eq(catalog_ids.size(), 10, "all ten archetypes are selectable")
	var max_capacity: int = 0
	for size_id: StringName in MapSizePreset.all_ids():
		max_capacity = maxi(max_capacity, MapSizePreset.get_capacity(size_id))
		assert_true(MapSizePreset.is_valid_size_id(size_id), "size preset %s valid" % String(size_id))
	assert_eq(max_capacity, 8, "largest preset supports 8 players")
	assert_true(MapTypeCatalog.has_registry(), "catalog resolves the domain registry")
	var labels: Dictionary = {}
	for type_id: StringName in catalog_ids:
		var tag: String = String(type_id)
		assert_true(registry_ids.has(type_id), "%s registered in MapArchetypeRegistry" % tag)
		assert_true(MapArchetypeRegistry.is_valid_id(type_id), "%s is_valid_id" % tag)
		assert_eq(MapArchetypeRegistry.normalize(type_id), type_id, "%s registry normalize identity" % tag)
		assert_eq(MapTypeCatalog.normalize(type_id), type_id, "%s catalog normalize identity" % tag)
		var archetype: MapArchetype = MapArchetypeRegistry.get_archetype(type_id)
		assert_not_null(archetype, "%s archetype instance exists" % tag)
		# --- map select label / description / tags metadata
		var label: String = MapTypeCatalog.get_label(type_id)
		var description: String = MapTypeCatalog.get_description(type_id)
		var tags: PackedStringArray = MapTypeCatalog.get_tags(type_id)
		assert_false(label.strip_edges().is_empty(), "%s label non-empty" % tag)
		assert_false(labels.has(label), "%s label '%s' is distinct across archetypes" % [tag, label])
		labels[label] = true
		assert_false(description.strip_edges().is_empty(), "%s description non-empty" % tag)
		assert_true(tags.size() > 0, "%s tags non-empty" % tag)
		for chip: String in tags:
			assert_false(chip.strip_edges().is_empty(), "%s tag text non-empty" % tag)
		assert_eq(label, MapArchetypeRegistry.get_label(type_id), "%s catalog/registry label agree" % tag)
		assert_eq(description, MapArchetypeRegistry.get_description(type_id), "%s catalog/registry description agree" % tag)
		assert_eq(tags, MapArchetypeRegistry.get_tags(type_id), "%s catalog/registry tags agree" % tag)
		# --- preview metadata dictionary
		var preview: Dictionary = MapArchetypeRegistry.get_preview(type_id)
		assert_eq(MapTypeCatalog.get_preview(type_id), preview, "%s catalog/registry preview agree" % tag)
		assert_eq(preview.get("kind"), type_id, "%s preview kind matches id" % tag)
		for shape_key: String in ["land", "water"]:
			var shapes: Variant = preview.get(shape_key)
			assert_true(shapes is Array, "%s preview %s is an Array" % [tag, shape_key])
			if shapes is Array:
				for entry: Variant in (shapes as Array):
					assert_true(entry is Dictionary, "%s preview %s entry is a Dictionary" % [tag, shape_key])
					if entry is Dictionary:
						var shape: Dictionary = entry as Dictionary
						var center: Vector2 = shape.get("center", Vector2(9.0, 9.0)) as Vector2
						var radius: float = float(shape.get("radius", -1.0))
						assert_true(absf(center.x) <= 1.0 and absf(center.y) <= 1.0, "%s preview %s center normalized within [-1,1]" % [tag, shape_key])
						assert_true(radius > 0.0 and radius <= 1.2, "%s preview %s radius valid (%.2f)" % [tag, shape_key, radius])
		var river: Variant = preview.get("river")
		assert_true(river is PackedVector2Array, "%s preview river is PackedVector2Array" % tag)
		if river is PackedVector2Array:
			for point: Vector2 in (river as PackedVector2Array):
				assert_true(absf(point.x) <= 1.0 and absf(point.y) <= 1.0, "%s preview river point normalized" % tag)
		var biome_value: Variant = preview.get("biome")
		assert_true(biome_value is StringName, "%s preview biome is StringName" % tag)
		var biome: StringName = biome_value as StringName if biome_value is StringName else &""
		assert_true(MapDefinition.BIOME_IDS.has(biome), "%s preview biome '%s' is a valid biome id" % [tag, String(biome)])
		assert_true(MapBiomeProfile.TREE_PROFILES.has(biome), "%s preview biome '%s' has a tree profile" % [tag, String(biome)])
		var biome_label: Variant = preview.get("biome_label")
		assert_true(biome_label is String and not String(biome_label).strip_edges().is_empty(), "%s preview biome_label non-empty" % tag)
		assert_eq(String(biome_label), String(MapBiomeProfile.BIOME_LABELS.get(biome, "")), "%s preview biome_label matches biome catalog" % tag)
		_assert_color(preview.get("accent"), "%s preview accent" % tag)
		_assert_color(preview.get("land_color"), "%s preview land_color" % tag)
		_assert_color(preview.get("water_color"), "%s preview water_color" % tag)
		assert_true(preview.get("land_color") != preview.get("water_color"), "%s land_color differs from water_color" % tag)
		var features_value: Variant = preview.get("features")
		assert_true(features_value is Array, "%s preview features is an Array" % tag)
		var seen_features: Dictionary = {}
		if features_value is Array:
			assert_true((features_value as Array).size() > 0, "%s preview features non-empty" % tag)
			for feature: Variant in (features_value as Array):
				assert_true(feature is String, "%s preview feature entry is String" % tag)
				if feature is String:
					var text: String = String(feature)
					assert_false(text.strip_edges().is_empty(), "%s preview feature text non-empty" % tag)
					assert_false(seen_features.has(text), "%s preview feature '%s' listed once" % [tag, text])
					seen_features[text] = true
		var recommended: Variant = preview.get("recommended_players")
		assert_true(recommended is String and not String(recommended).strip_edges().is_empty(), "%s preview recommended_players non-empty String" % tag)
		var recommended_range: Vector2i = _parse_recommended_range(String(recommended))
		assert_true(recommended_range.x >= 2 and recommended_range.y <= 8 and recommended_range.x <= recommended_range.y, "%s recommended_players '%s' parses to a valid 2..8 range" % [tag, String(recommended)])
		assert_true(recommended_range.x <= 2 and recommended_range.y >= max_capacity, "%s recommended range %s covers every supported capacity 2..%d" % [tag, str(recommended_range), max_capacity])
		# --- registry/catalog accessors mirror the raw preview
		assert_eq(MapArchetypeRegistry.get_biome(type_id), biome, "%s registry get_biome" % tag)
		assert_eq(MapTypeCatalog.get_biome(type_id), biome, "%s catalog get_biome" % tag)
		assert_eq(MapTypeCatalog.get_biome_label(type_id), String(biome_label), "%s catalog get_biome_label" % tag)
		assert_eq(MapArchetypeRegistry.get_biome_label(type_id), String(biome_label), "%s registry get_biome_label" % tag)
		assert_eq(MapTypeCatalog.get_land_color(type_id), preview.get("land_color") as Color, "%s catalog land color" % tag)
		assert_eq(MapTypeCatalog.get_water_color(type_id), preview.get("water_color") as Color, "%s catalog water color" % tag)
		assert_eq(MapArchetypeRegistry.get_land_color(type_id), preview.get("land_color") as Color, "%s registry land color" % tag)
		assert_eq(MapArchetypeRegistry.get_water_color(type_id), preview.get("water_color") as Color, "%s registry water color" % tag)
		assert_eq(MapTypeCatalog.get_recommended_players(type_id), String(recommended), "%s catalog recommended_players" % tag)
		assert_eq(MapArchetypeRegistry.get_recommended_players(type_id), String(recommended), "%s registry recommended_players" % tag)
		assert_eq(MapArchetypeRegistry.get_features(type_id).size(), seen_features.size(), "%s registry features count" % tag)
		var catalog_features: PackedStringArray = MapTypeCatalog.get_features(type_id)
		assert_eq(catalog_features.size(), seen_features.size(), "%s catalog features count" % tag)
		# --- draw model consumed by map select
		var model: Dictionary = MapPreviewModel.build_draw_model(preview)
		assert_eq(model["kind"], type_id, "%s draw model kind" % tag)
		assert_eq(model["has_data"], true, "%s draw model has data" % tag)
		# MapPreviewModel resolves raw biome ids through its palette aliases
		# (meadow -> temperate, forest -> woodland, swamp -> marsh, desert -> desert).
		var palette_biome: StringName = MapPreviewModel.BIOME_ALIASES.get(biome, biome) as StringName
		assert_eq(model["biome"], palette_biome, "%s draw model biome palette" % tag)
		assert_eq(model["biome_label"], String(biome_label), "%s draw model biome label" % tag)
		assert_eq(model["land_color"], preview.get("land_color") as Color, "%s draw model land color" % tag)
		assert_eq(model["water_color"], preview.get("water_color") as Color, "%s draw model water color" % tag)
		assert_eq(model["accent"], preview.get("accent") as Color, "%s draw model accent" % tag)
		assert_true(String(model["recommended_players"]).ends_with("players"), "%s draw model recommended text readable" % tag)
		assert_true((model["starts"] as Array).size() >= 2, "%s draw model shows >= 2 starts" % tag)
		assert_eq((model["markers"] as Array).size(), (model["starts"] as Array).size() + 1, "%s draw model objective + player markers" % tag)
		assert_true((model["land"] as Array).size() >= 1, "%s draw model has land shapes" % tag)
		assert_eq(model, MapPreviewModel.build_draw_model(preview), "%s draw model deterministic" % tag)
	# --- normalization / fallbacks used by map select
	assert_eq(MapTypeCatalog.normalize(&""), &"mainland", "empty id falls back to mainland")
	assert_eq(MapTypeCatalog.normalize(&"atlantis"), &"mainland", "unknown id falls back to mainland")
	assert_eq(MapArchetypeRegistry.normalize(&"atlantis"), &"mainland", "registry unknown id falls back to mainland")
	assert_eq(MapTypeCatalog.get_label(&"atlantis"), MapTypeCatalog.get_label(&"mainland"), "unknown id label falls back to mainland")
	assert_false(MapTypeCatalog.get_description(&"atlantis").is_empty(), "unknown id description still resolves")
	assert_eq(MapArchetypeRegistry.get_biome(&"oasis"), &"desert", "oasis preview biome is desert")
	assert_eq(MapArchetypeRegistry.get_biome(&"mainland"), &"meadow", "mainland preview biome is meadow")


func test_generated_definitions_carry_valid_metadata_for_every_archetype_and_size() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in MapSizePreset.all_ids():
			var capacity: int = MapSizePreset.get_capacity(size_id)
			for seed_value: int in METADATA_SEEDS:
				var entry: Dictionary = _entry(type_id, size_id, seed_value)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var label: String = _label(type_id, size_id, seed_value, capacity, definition)
				assert_eq(definition.validate(), PackedStringArray(), "%s definition validates" % label)
				assert_eq(_validated(entry), PackedStringArray(), "%s multiplayer validator" % label)
				assert_eq(definition.map_type_id, type_id, "%s map_type_id matches requested archetype" % label)
				assert_eq(definition.map_size_id, size_id, "%s map_size_id matches preset" % label)
				assert_eq(definition.player_capacity, capacity, "%s player_capacity matches preset" % label)
				assert_eq(definition.get_spawn_count(), capacity, "%s spawn count matches capacity" % label)
				assert_eq(definition.terrain_seed, seed_value, "%s terrain_seed stamped" % label)
				# Full-terrain playable bounds: no hidden black rim beyond the map edge
				# (playable_bounds == ground_size = preset ground_size).
				var preset: Dictionary = MapSizePreset.get_preset(size_id)
				assert_eq(definition.ground_size, preset["ground_size"] as Vector2, "%s ground_size matches preset" % label)
				assert_eq(definition.playable_bounds, Rect2(-definition.ground_size * 0.5, definition.ground_size), "%s playable_bounds equals full ground_size (no hidden rim)" % label)
				assert_eq(definition.playable_bounds.size, definition.ground_size, "%s playable area equals ground area" % label)
				assert_false(String(definition.map_id).strip_edges().is_empty(), "%s map_id non-empty" % label)
				assert_false(definition.display_name.strip_edges().is_empty(), "%s display_name non-empty" % label)
				assert_true(MapDefinition.BIOME_IDS.has(definition.biome), "%s biome '%s' is a valid biome id" % [label, String(definition.biome)])
				if type_id == &"oasis":
					assert_eq(definition.biome, &"desert", "%s oasis definition biome is desert" % label)
				else:
					assert_eq(definition.biome, MapBiomeProfile.biome_for_seed(seed_value), "%s seed-driven biome assignment" % label)
				# Preview metadata advertised for the definition's archetype stays valid
				# and covers the definition's player capacity.
				var preview: Dictionary = MapTypeCatalog.get_preview(definition.map_type_id)
				assert_false(preview.is_empty(), "%s catalog resolves preview for its type" % label)
				assert_eq(preview.get("kind"), definition.map_type_id, "%s preview kind matches definition type" % label)
				assert_true(MapDefinition.BIOME_IDS.has(preview.get("biome") as StringName), "%s preview biome valid" % label)
				assert_false(String(MapTypeCatalog.get_biome_label(definition.map_type_id)).strip_edges().is_empty(), "%s preview biome_label non-empty" % label)
				_assert_color(preview.get("accent"), "%s preview accent" % label)
				_assert_color(preview.get("land_color"), "%s preview land_color" % label)
				_assert_color(preview.get("water_color"), "%s preview water_color" % label)
				assert_true((preview.get("features") as Array).size() > 0, "%s preview features non-empty" % label)
				var range_values: Vector2i = _parse_recommended_range(MapTypeCatalog.get_recommended_players(definition.map_type_id))
				assert_true(range_values.x >= 2 and range_values.x <= definition.player_capacity and range_values.y >= definition.player_capacity, "%s recommended range %s covers capacity %d" % [label, str(range_values), capacity])
				assert_false(MapTypeCatalog.get_label(definition.map_type_id).strip_edges().is_empty(), "%s map select label non-empty" % label)
				assert_false(MapTypeCatalog.get_description(definition.map_type_id).strip_edges().is_empty(), "%s map select description non-empty" % label)
				assert_true(MapTypeCatalog.get_tags(definition.map_type_id).size() > 0, "%s map select tags non-empty" % label)
				var model: Dictionary = MapPreviewModel.build_draw_model(preview)
				assert_true(String(model["recommended_players"]).ends_with("players"), "%s draw model recommended text" % label)
				assert_true((model["starts"] as Array).size() >= 2, "%s draw model player starts" % label)
				# Spawn helpers agree with replicated spawn metadata.
				for slot: int in range(definition.get_spawn_count()):
					assert_eq(definition.get_spawn_xz(slot), definition.spawn_points[slot], "%s spawn_points[%d] matches get_spawn_xz" % [label, slot])
				if not definition.spawn_points.is_empty():
					assert_eq(definition.spawn_position, Vector3(definition.spawn_points[0].x, 0.0, definition.spawn_points[0].y), "%s spawn_position matches slot 0" % label)
					assert_eq(definition.opposing_spawn, Vector3(definition.spawn_points[1].x, 0.0, definition.spawn_points[1].y), "%s opposing_spawn matches slot 1" % label)


func test_archetype_and_size_matrix_resolves_distinct_deterministic_definitions() -> void:
	for size_id: StringName in MapSizePreset.all_ids():
		var capacity: int = MapSizePreset.get_capacity(size_id)
		var by_type: Dictionary = {}
		for type_id: StringName in ARCHETYPES:
			var label: String = "%s/%s/seed=%d" % [String(type_id), String(size_id), MATRIX_SEED]
			var cached: Dictionary = _entry(type_id, size_id, MATRIX_SEED, capacity)
			var first: MapDefinition = cached["definition"] as MapDefinition
			assert_eq(_validated(cached), PackedStringArray(), "%s validates" % label)
			assert_eq(first.map_type_id, type_id, "%s resolves requested archetype" % label)
			assert_eq(first.map_size_id, size_id, "%s resolves requested size" % label)
			assert_eq(first.player_capacity, capacity, "%s capacity from preset" % label)
			assert_eq(first.get_spawn_count(), capacity, "%s spawn count from capacity" % label)
			var first_layout: Array[Dictionary] = cached["layout"] as Array[Dictionary]
			assert_eq(first_layout.size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(first)), "%s layout total follows profile" % label)
			by_type[type_id] = {"definition": first, "layout": first_layout}
		# Same seed + size, different archetypes -> distinct map definitions & layouts.
		for i: int in range(ARCHETYPES.size()):
			for j: int in range(i + 1, ARCHETYPES.size()):
				var type_a: StringName = ARCHETYPES[i]
				var type_b: StringName = ARCHETYPES[j]
				var def_a: MapDefinition = (by_type[type_a] as Dictionary)["definition"] as MapDefinition
				var def_b: MapDefinition = (by_type[type_b] as Dictionary)["definition"] as MapDefinition
				var label: String = "%s/%s vs %s/%s seed=%d" % [String(type_a), String(size_id), String(type_b), String(size_id), MATRIX_SEED]
				assert_true(def_a != def_b, "%s definitions differ" % label)
				assert_true(def_a.map_type_id != def_b.map_type_id, "%s map_type_id differs" % label)
				assert_true((by_type[type_a] as Dictionary)["layout"] != (by_type[type_b] as Dictionary)["layout"], "%s resource layouts differ" % label)
				var differing: int = 0
				for field: StringName in [&"spawn_points", &"water_center", &"water_radius", &"river_points", &"ford_points", &"extra_water_centers", &"land_centers", &"land_radii", &"ridge_centers", &"forest_centers"]:
					if def_a.get(field) != def_b.get(field):
						differing += 1
				assert_true(differing >= 2, "%s layout fields differ in >= 2 aspects (got %d)" % [label, differing])
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in [&"duel", &"four"]:
			var capacity: int = MapSizePreset.get_capacity(size_id)
			var base: MapDefinition = (_entry(type_id, size_id, MATRIX_SEED, capacity)["definition"]) as MapDefinition
			var other: MapDefinition = MapGenerator.generate_for_match(ALT_SEED, size_id, capacity, null, type_id)
			var label: String = "%s/%s seeds %d vs %d" % [String(type_id), String(size_id), MATRIX_SEED, ALT_SEED]
			assert_eq(MapGenerator.validate_multiplayer_definition(other), PackedStringArray(), "%s alt seed validates" % label)
			var differing: int = 0
			for field: StringName in [&"spawn_points", &"spawn_position", &"water_center", &"river_points", &"ford_points", &"extra_water_centers", &"land_centers", &"land_radii", &"ridge_centers", &"forest_centers"]:
				if base.get(field) != other.get(field):
					differing += 1
			assert_true(differing >= 2, "%s different seeds differ in >= 2 layout aspects (got %d)" % [label, differing])
			var base_layout: Array[Dictionary] = MapGenerator.build_resource_layout(base)
			var other_layout: Array[Dictionary] = MapGenerator.build_resource_layout(other)
			assert_true(base_layout != other_layout, "%s different seeds produce distinct resource layouts" % label)
			assert_eq(other_layout.size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(other)), "%s alt seed layout total" % label)
	# Unknown/empty archetype ids fall back to mainland without error.
	for fallback_id: StringName in [&"atlantis", &"", &"MAINLAND"]:
		var fallback: MapDefinition = MapGenerator.generate_for_match(55, &"four", 4, null, fallback_id)
		var mainland: MapDefinition = MapGenerator.generate_for_match(55, &"four", 4, null, &"mainland")
		assert_eq(fallback.map_type_id, &"mainland", "fallback id '%s' resolves to mainland" % String(fallback_id))
		for field: StringName in LAYOUT_FIELDS:
			assert_eq(fallback.get(field), mainland.get(field), "fallback id '%s' matches mainland %s" % [String(fallback_id), String(field)])
		assert_eq(MapGenerator.build_resource_layout(fallback), MapGenerator.build_resource_layout(mainland), "fallback id '%s' layout matches mainland" % String(fallback_id))
	# Size preset metadata used by setup screens is complete and consistent.
	var labels_seen: Dictionary = {}
	for size_id: StringName in MapSizePreset.all_ids():
		var preset: Dictionary = MapSizePreset.get_preset(size_id)
		var tag: String = String(size_id)
		assert_false(MapSizePreset.get_label(size_id).strip_edges().is_empty(), "%s preset label non-empty" % tag)
		assert_false(labels_seen.has(MapSizePreset.get_label(size_id)), "%s preset label distinct" % tag)
		labels_seen[MapSizePreset.get_label(size_id)] = true
		assert_false((preset.get("description", "") as String).strip_edges().is_empty(), "%s preset description non-empty" % tag)
		assert_false(MapSizePreset.get_short_label(size_id).strip_edges().is_empty(), "%s preset short label non-empty" % tag)
		var cap: int = MapSizePreset.get_capacity(size_id)
		assert_true(cap >= 2 and cap <= 8, "%s capacity within 2..8" % tag)
		assert_true(MapSizePreset.is_valid_player_count(size_id, 2), "%s supports two players" % tag)
		assert_true(MapSizePreset.is_valid_player_count(size_id, cap), "%s supports its capacity" % tag)
		assert_false(MapSizePreset.is_valid_player_count(size_id, 1), "%s rejects fewer than two players" % tag)
		assert_false(MapSizePreset.is_valid_player_count(size_id, cap + 1), "%s rejects more than capacity" % tag)
		assert_true(MapSizePreset.is_valid_size_id(size_id), "%s valid size id" % tag)
		assert_eq(MapSizePreset.normalize(size_id), size_id, "%s normalize identity" % tag)
		# The authored playable area covers the full terrain ground (no hidden rim).
		assert_eq(preset.get("playable_size"), preset.get("ground_size"), "%s playable_size equals ground_size (no hidden map-edge rim)" % tag)
		assert_eq(preset.get("ground_size"), (preset.get("playable_size") as Vector2), "%s ground_size mirrors playable_size" % tag)
	assert_eq(MapSizePreset.normalize(&"gigantic"), MapSizePreset.ID_DUEL, "unknown size id falls back to duel")
	assert_eq(MapSizePreset.get_capacity(&"gigantic"), 2, "unknown size capacity falls back to duel capacity")


func test_spawns_have_buildable_base_space_and_fair_positions() -> void:
	var mid_counts: Dictionary = {&"duel": 2, &"four": 3, &"six": 5, &"eight": 6, &"huge": 7}
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in [&"duel", &"four", &"eight"]:
			var capacity: int = MapSizePreset.get_capacity(size_id)
			var counts: Array[int] = [capacity]
			if size_id == &"four":
				counts.append(2)
			for count: int in counts:
				for seed_value: int in METADATA_SEEDS:
					var entry: Dictionary = _entry(type_id, size_id, seed_value, count)
					var definition: MapDefinition = entry["definition"] as MapDefinition
					var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
					var label: String = _label(type_id, size_id, seed_value, count, definition)
					assert_eq(definition.get_spawn_count(), count, "%s spawn count matches requested players" % label)
					assert_eq(definition.player_capacity, capacity, "%s player_capacity stays at preset capacity" % label)
					assert_eq(definition.validate(), PackedStringArray(), "%s validates" % label)
					_assert_spawn_and_buildable_space(entry, type_id, size_id, label)
			# Intermediate 2..8 player counts resolve valid maps with the same contract.
			var mid_count: int = int(mid_counts.get(size_id, capacity))
			if (type_id == &"mainland" or type_id == &"sea") and size_id == &"six" and mid_count != 2 and mid_count != capacity:
				var entry: Dictionary = _entry(type_id, size_id, 11, mid_count)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
				var label: String = _label(type_id, size_id, 11, mid_count, definition)
				assert_eq(definition.get_spawn_count(), mid_count, "%s intermediate player count resolves" % label)
				assert_eq(definition.player_capacity, capacity, "%s capacity remains preset capacity" % label)
				assert_eq(_validated(entry), PackedStringArray(), "%s intermediate count validates" % label)
				assert_eq(layout.size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(definition)), "%s intermediate count layout total" % label)
				var metrics: Dictionary = _buildable(entry)
				assert_true(int(metrics["min_clearing_build_slots"]) >= MIN_CLEARING_BUILD_SLOTS, "%s intermediate count base build slots %d >= %d" % [label, int(metrics["min_clearing_build_slots"]), MIN_CLEARING_BUILD_SLOTS])
				assert_true(MapDefinition.BIOME_IDS.has(definition.biome), "%s intermediate count biome valid" % label)


func _assert_spawn_and_buildable_space(entry: Dictionary, type_id: StringName, size_id: StringName, label: String) -> void:
	var definition: MapDefinition = entry["definition"] as MapDefinition
	var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
	var players: int = definition.get_spawn_count()
	var metrics: Dictionary = _buildable(entry)
	var node_grid: Dictionary = _node_grid(entry)
	var spawns: Array[Vector2] = _spawns(definition)
	var usable: Rect2 = definition.playable_bounds.grow(-2.5)
	var open_fractions: Array = metrics["clearing_open_fractions"] as Array
	var slots: Array = metrics["clearing_build_slots"] as Array
	assert_eq(open_fractions.size(), players, "%s clearing open fractions per spawn" % label)
	assert_eq(slots.size(), players, "%s clearing build slots per spawn" % label)
	for si: int in range(players):
		var spawn: Vector2 = spawns[si]
		var tag: String = "%s spawn=%d" % [label, si]
		# --- spawn point terrain safety
		assert_true(usable.has_point(spawn), "%s inside playable bounds inset 2.5 m" % tag)
		assert_false(TerrainShape.is_water(definition, spawn.x, spawn.y, 0.0), "%s spawn not in water" % tag)
		assert_false(TerrainShape.is_ford(definition, spawn.x, spawn.y), "%s spawn not on a ford" % tag)
		assert_false(TerrainShape.is_terrain_blocked(definition, spawn.x, spawn.y, 0.0), "%s spawn outside mountain cores" % tag)
		assert_true(TerrainShape.is_land(definition, spawn.x, spawn.y), "%s spawn on dry land" % tag)
		for zi: int in range(definition.forest_centers.size()):
			var gap: float = spawn.distance_to(definition.forest_centers[zi]) - definition.forest_radii[zi]
			assert_true(gap >= 1.0, "%s spawn keeps clear of forest zone %d (gap %.2f >= 1.0)" % [tag, zi, gap])
		for ridge: Vector2 in definition.ridge_centers:
			assert_true(spawn.distance_to(ridge) >= definition.ridge_radius * 0.5 + 2.5 - 0.01, "%s spawn clear of ridge cores" % tag)
		for item: Dictionary in layout:
			var node_pos: Vector2 = item["pos"] as Vector2
			assert_true(node_pos.distance_to(spawn) >= 3.0 - 0.02, "%s spawn keeps 3 m node clearance (%s at %.2f)" % [tag, String(item["kind"]), node_pos.distance_to(spawn)])
		# --- generous contiguous buildable base clearing
		var clearing_radius: float = float((metrics["clearing_radii"] as Array)[si])
		assert_true(clearing_radius >= 3.7, "%s buildable clearing radius %.2f >= 3.7 m" % [tag, clearing_radius])
		var open_fraction: float = float(open_fractions[si])
		assert_true(open_fraction >= CLEARING_OPEN_FRACTION_MIN, "%s clearing open fraction %.2f >= %.2f" % [tag, open_fraction, CLEARING_OPEN_FRACTION_MIN])
		var build_slots: int = int(slots[si])
		assert_true(build_slots >= MIN_CLEARING_BUILD_SLOTS, "%s clearing build slots %d >= %d (Town Center + several buildings)" % [tag, build_slots, MIN_CLEARING_BUILD_SLOTS])
		# Town-Center footprint (4.4 m square) sites inside the clearing.
		var tc_slots: int = _count_tc_slots(definition, layout, spawn, MapOpenness.spawn_clearing_radius(definition, spawn), node_grid)
		assert_true(tc_slots >= MIN_TC_SLOTS_PER_SPAWN, "%s Town-Center-sized sites in clearing %d >= %d" % [tag, tc_slots, MIN_TC_SLOTS_PER_SPAWN])
		if type_id != &"sea":
			assert_true(MapOpenness.is_site_buildable(definition, layout, spawn, MapOpenness.LARGE_FOOTPRINT_HALF), "%s Town Center footprint buildable at spawn point" % tag)
	assert_true(int(metrics["min_clearing_build_slots"]) >= MIN_CLEARING_BUILD_SLOTS, "%s min_clearing_build_slots %d >= %d" % [label, int(metrics["min_clearing_build_slots"]), MIN_CLEARING_BUILD_SLOTS])
	assert_true(float(metrics["min_clearing_open_fraction"]) >= CLEARING_OPEN_FRACTION_MIN, "%s min clearing open fraction >= %.2f" % [label, CLEARING_OPEN_FRACTION_MIN])
	# --- whole-map buildable space (sea islets are mostly ocean by design)
	var sea: bool = type_id == &"sea"
	assert_true(float(metrics["buildable_area_fraction"]) >= (0.025 if sea else 0.10), "%s whole-map small buildable fraction %.3f" % [label, float(metrics["buildable_area_fraction"])])
	assert_true(float(metrics["structure_buildable_area_fraction"]) >= (0.015 if sea else 0.10), "%s whole-map structure buildable fraction %.3f" % [label, float(metrics["structure_buildable_area_fraction"])])
	assert_true(float(metrics["large_buildable_area_fraction"]) >= (0.005 if sea else 0.08), "%s whole-map large buildable fraction %.3f" % [label, float(metrics["large_buildable_area_fraction"])])
	if not sea:
		assert_true(float(metrics["center_buildable_fraction"]) >= 0.15, "%s central plain buildable fraction %.2f >= 0.15" % [label, float(metrics["center_buildable_fraction"])])
	# --- spawn ring fairness and spacing
	var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
	var radii: Array[float] = []
	for spawn: Vector2 in spawns:
		radii.append(spawn.distance_to(center))
	var spread: float = _relative_spread(radii)
	if players == 2:
		assert_true(spread <= PAIR_RADIUS_SPREAD_MAX_2P, "%s 2-player spawn radii fair: spread %.3f <= %.2f (radii=%s)" % [label, spread, PAIR_RADIUS_SPREAD_MAX_2P, _fmt(radii)])
	else:
		assert_true(spread <= RING_RADIUS_SPREAD_MAX, "%s %d-player spawn radii fair: spread %.3f <= %.2f (radii=%s)" % [label, players, spread, RING_RADIUS_SPREAD_MAX, _fmt(radii)])
	var min_pair: float = INF
	for a: int in range(players):
		for b: int in range(a + 1, players):
			min_pair = minf(min_pair, spawns[a].distance_to(spawns[b]))
	assert_true(min_pair >= MIN_SPAWN_PAIR_SPACING, "%s spawn pair spacing %.2f >= %.1f m" % [label, min_pair, MIN_SPAWN_PAIR_SPACING])
	# --- land/naval reachability
	_assert_spawn_reachability(definition, layout, spawns, sea, label)


func _spawns(definition: MapDefinition) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for index: int in range(definition.get_spawn_count()):
		out.append(definition.get_spawn_xz(index))
	return out


func _count_tc_slots(definition: MapDefinition, layout: Array[Dictionary], spawn: Vector2, clearing_radius: float, grid: Dictionary = {}) -> int:
	if grid.is_empty():
		grid = MapOpenness.build_layout_grid(layout)
	var count: int = 0
	var steps: int = maxi(int(floor(clearing_radius / MapOpenness.CLEARING_SLOT_STEP)), 1)
	for row: int in range(-steps, steps + 1):
		for col: int in range(-steps, steps + 1):
			var offset := Vector2(float(col) * MapOpenness.CLEARING_SLOT_STEP, float(row) * MapOpenness.CLEARING_SLOT_STEP)
			if offset.length() > clearing_radius - MapOpenness.BUILDABLE_FOOTPRINT_HALF:
				continue
			if MapOpenness.is_site_buildable(definition, layout, spawn + offset, MapOpenness.LARGE_FOOTPRINT_HALF, grid):
				count += 1
	return count


func _relative_spread(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var low: float = INF
	var high: float = 0.0
	for value: float in values:
		low = minf(low, value)
		high = maxf(high, value)
	return (high - low) / maxf(high, 0.001)


func _fmt(values: Array[float]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for value: float in values:
		parts.append("%.1f" % value)
	return "[%s]" % ", ".join(parts)


## Order-based home / contested node positions (mirrors MapResourceLayout.build
## section order) used only for reachability flood targets.
func _home_and_contested_positions(definition: MapDefinition, layout: Array[Dictionary]) -> Dictionary:
	var players: int = definition.get_spawn_count()
	var ocean: bool = definition.has_ocean()
	var by_kind: Dictionary = {}
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		if not by_kind.has(kind):
			by_kind[kind] = [] as Array[Dictionary]
		(by_kind[kind] as Array[Dictionary]).append(entry)
	var gold_count: int = MapBiomeProfile.contested_gold_clusters(players) * MapBiomeProfile.CONTESTED_GOLD_CLUSTER
	var stone_count: int = MapBiomeProfile.contested_stone_clusters(players) * MapBiomeProfile.CONTESTED_STONE_CLUSTER
	var gold: Array[Dictionary] = by_kind.get(&"gold", [] as Array[Dictionary]) as Array[Dictionary]
	var stone: Array[Dictionary] = by_kind.get(&"stone", [] as Array[Dictionary]) as Array[Dictionary]
	var contested: Array[Vector2] = []
	if ocean:
		for index: int in range(gold_count):
			contested.append(gold[index]["pos"] as Vector2)
		for index: int in range(stone_count):
			contested.append(stone[index]["pos"] as Vector2)
	else:
		for index: int in range(gold.size() - gold_count, gold.size()):
			contested.append(gold[index]["pos"] as Vector2)
		for index: int in range(stone.size() - stone_count, stone.size()):
			contested.append(stone[index]["pos"] as Vector2)
	var home_gold: Array = gold.slice(gold_count) if ocean else gold.slice(0, gold.size() - gold_count)
	var home_stone: Array = stone.slice(stone_count) if ocean else stone.slice(0, stone.size() - stone_count)
	var berries: Array = by_kind.get(&"berry", []) as Array
	var sheep: Array = by_kind.get(&"sheep", []) as Array
	var deer: Array = by_kind.get(&"deer", []) as Array
	var boar: Array = by_kind.get(&"boar", []) as Array
	var wood: Array = by_kind.get(&"wood", []) as Array
	var home: Array = []
	var gold_home_start: int = 0
	var stone_home_start: int = 0
	for si: int in range(players):
		var nodes: Array[Vector2] = []
		# AoE2-style cluster contract: multi-node home gold/stone mine clusters,
		# 6-bush berry patch, 8 sheep, 3-deer herd, 2 boars and 2 wood stacks.
		for offset: int in range(MapBiomeProfile.GOLD_HOME_CLUSTER):
			nodes.append((home_gold[gold_home_start + offset] as Dictionary)["pos"] as Vector2)
		gold_home_start += MapBiomeProfile.GOLD_HOME_CLUSTER
		for offset: int in range(MapBiomeProfile.STONE_HOME_CLUSTER):
			nodes.append((home_stone[stone_home_start + offset] as Dictionary)["pos"] as Vector2)
		stone_home_start += MapBiomeProfile.STONE_HOME_CLUSTER
		for offset: int in range(MapBiomeProfile.BERRY_PATCH_SIZE):
			nodes.append((berries[si * MapBiomeProfile.BERRY_PATCH_SIZE + offset] as Dictionary)["pos"] as Vector2)
		for offset: int in range(MapBiomeProfile.SHEEP_PER_PLAYER):
			nodes.append((sheep[si * MapBiomeProfile.SHEEP_PER_PLAYER + offset] as Dictionary)["pos"] as Vector2)
		for offset: int in range(MapBiomeProfile.DEER_HERD_SIZE):
			nodes.append((deer[si * MapBiomeProfile.DEER_HERD_SIZE + offset] as Dictionary)["pos"] as Vector2)
		for offset: int in range(MapBiomeProfile.BOARS_PER_PLAYER):
			nodes.append((boar[si * MapBiomeProfile.BOARS_PER_PLAYER + offset] as Dictionary)["pos"] as Vector2)
		for offset: int in range(MapBiomeProfile.WOOD_STACKS_PER_PLAYER):
			nodes.append((wood[si * MapBiomeProfile.WOOD_STACKS_PER_PLAYER + offset] as Dictionary)["pos"] as Vector2)
		home.append(nodes)
	return {"home": home, "contested": contested}


func _assert_spawn_reachability(definition: MapDefinition, layout: Array[Dictionary], spawns: Array[Vector2], sea: bool, label: String) -> void:
	var grid: Dictionary = _flood_from_spawns(definition, spawns)
	var targets: Dictionary = _home_and_contested_positions(definition, layout)
	var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
	for si: int in range(spawns.size()):
		var home_nodes: Array = targets["home"][si] as Array
		var reached: int = 0
		for node_pos: Vector2 in home_nodes:
			if _cell_visited(grid, node_pos, si):
				reached += 1
		assert_eq(reached, home_nodes.size(), "%s spawn %d reaches all %d home resource nodes on foot" % [label, si, home_nodes.size()])
		if not sea:
			assert_true(_cell_visited(grid, center, si), "%s spawn %d reaches the map centre on foot" % [label, si])
	for node_pos: Vector2 in targets["contested"] as Array:
		var reachable: bool = false
		for si: int in range(spawns.size()):
			if _cell_visited(grid, node_pos, si):
				reachable = true
				break
		if not reachable and sea:
			# Sea maps: neutral contested piles may sit on the spawn-less central island (naval).
			for land_index: int in range(definition.land_centers.size()):
				var has_spawn: bool = false
				for spawn: Vector2 in spawns:
					if spawn.distance_to(definition.land_centers[land_index]) <= 0.25:
						has_spawn = true
				if not has_spawn and node_pos.distance_to(definition.land_centers[land_index]) <= definition.land_radii[land_index] * 1.05:
					reachable = true
					break
		assert_true(reachable, "%s contested node %s reachable by land from a spawn%s" % [label, str(node_pos), " or sits on the neutral central island" if sea else ""])


func _flood_from_spawns(definition: MapDefinition, spawns: Array[Vector2]) -> Dictionary:
	var usable: Rect2 = definition.playable_bounds.grow(-1.0)
	var step: float = maxf(1.0, minf(usable.size.x, usable.size.y) / 90.0)
	var cols: int = int(floor(usable.size.x / step)) + 1
	var rows: int = int(floor(usable.size.y / step)) + 1
	var blocked := PackedByteArray()
	blocked.resize(cols * rows)
	for row: int in range(rows):
		var z: float = usable.position.y + float(row) * step
		for col: int in range(cols):
			var x: float = usable.position.x + float(col) * step
			var is_blocked: bool = false
			if not TerrainShape.is_ford(definition, x, z):
				if TerrainShape.is_water(definition, x, z, 0.0) or TerrainShape.is_terrain_blocked(definition, x, z, 0.0):
					is_blocked = true
				else:
					for ridge: Vector2 in definition.ridge_centers:
						if Vector2(x, z).distance_to(ridge) < definition.ridge_radius * 0.5:
							is_blocked = true
							break
			blocked[row * cols + col] = 1 if is_blocked else 0
	var visits: Array = []
	for spawn: Vector2 in spawns:
		var start: int = _nearest_open_cell(blocked, cols, rows, usable, spawn, step, 4)
		var visited := PackedByteArray()
		visited.resize(cols * rows)
		if start >= 0:
			var queue := PackedInt32Array([start])
			visited[start] = 1
			var head: int = 0
			while head < queue.size():
				var idx: int = queue[head]
				head += 1
				var col: int = idx % cols
				var row: int = idx / cols
				if col > 0 and visited[idx - 1] == 0 and blocked[idx - 1] == 0:
					visited[idx - 1] = 1
					queue.append(idx - 1)
				if col < cols - 1 and visited[idx + 1] == 0 and blocked[idx + 1] == 0:
					visited[idx + 1] = 1
					queue.append(idx + 1)
				if row > 0 and visited[idx - cols] == 0 and blocked[idx - cols] == 0:
					visited[idx - cols] = 1
					queue.append(idx - cols)
				if row < rows - 1 and visited[idx + cols] == 0 and blocked[idx + cols] == 0:
					visited[idx + cols] = 1
					queue.append(idx + cols)
		visits.append(visited)
	return {"visits": visits, "cols": cols, "rows": rows, "usable": usable, "step": step}


func _nearest_open_cell(blocked: PackedByteArray, cols: int, rows: int, usable: Rect2, point: Vector2, step: float, max_ring: int) -> int:
	var base_col: int = clampi(int(round((point.x - usable.position.x) / step)), 0, cols - 1)
	var base_row: int = clampi(int(round((point.y - usable.position.y) / step)), 0, rows - 1)
	for radius: int in range(0, max_ring + 1):
		for row: int in range(maxi(base_row - radius, 0), mini(base_row + radius + 1, rows)):
			for col: int in range(maxi(base_col - radius, 0), mini(base_col + radius + 1, cols)):
				var idx: int = row * cols + col
				if blocked[idx] == 0:
					return idx
	return -1


func _cell_visited(grid: Dictionary, point: Vector2, spawn_index: int) -> bool:
	var usable: Rect2 = grid["usable"] as Rect2
	var step: float = float(grid["step"])
	var cols: int = int(grid["cols"])
	var rows: int = int(grid["rows"])
	var base_col: int = clampi(int(round((point.x - usable.position.x) / step)), 0, cols - 1)
	var base_row: int = clampi(int(round((point.y - usable.position.y) / step)), 0, rows - 1)
	var visited: PackedByteArray = (grid["visits"] as Array)[spawn_index] as PackedByteArray
	for radius: int in range(0, 4):
		for row: int in range(maxi(base_row - radius, 0), mini(base_row + radius + 1, rows)):
			for col: int in range(maxi(base_col - radius, 0), mini(base_col + radius + 1, cols)):
				if visited[row * cols + col] != 0:
					return true
	return false
