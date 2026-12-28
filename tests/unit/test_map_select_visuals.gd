extends "res://tests/framework/test_case.gd"
## Unit tests for the procedural map-select illustration model (MapPreviewModel
## through MapPreview.build_draw_model): every registered archetype produces
## shoreline / forest / contour / marker layers deterministically, optional
## metadata keys (biome, biome_label, land_color, water_color, accent, features,
## forests, starts, recommended_players) are consumed, and unknown or malformed
## keys fall back safely without failing.

const KNOWN_KEYS: Array[String] = [
	"kind", "biome", "biome_label", "land", "water", "ponds", "river", "rivers",
	"paths", "accent", "land_color", "water_color", "shoreline", "forests",
	"mountains", "hills", "contours", "features", "starts", "sites",
	"site_radius", "markers", "recommended_players", "has_data",
]


func test_registered_archetype_models_include_illustration_layers() -> void:
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	assert_true(ids.size() >= 1, "at least one map archetype is registered")
	for map_type_id: StringName in ids:
		var preview: Dictionary = MapTypeCatalog.get_preview(map_type_id)
		var model: Dictionary = MapPreview.build_draw_model(preview)
		var tag: String = String(map_type_id)
		assert_eq(model["has_data"], true, "%s has preview data" % tag)
		assert_false((model["biome_label"] as String).is_empty(), "%s has a biome label" % tag)
		assert_true(model["accent"] is Color, "%s accent is a Color" % tag)
		assert_true(model["land_color"] is Color, "%s land_color is a Color" % tag)
		assert_true(model["water_color"] is Color, "%s water_color is a Color" % tag)
		assert_true((model["land"] as Array).size() >= 1, "%s has land layer" % tag)
		assert_eq((model["shoreline"] as Array).size(), (model["land"] as Array).size(),
			"%s shoreline layer covers every landmass" % tag)
		assert_true((model["forests"] as Array).size() >= 1, "%s has forest clusters" % tag)
		assert_true((model["contours"] as Array).size() >= 1, "%s has contour strokes" % tag)
		var starts: Array = model["starts"] as Array
		assert_true(starts.size() >= 2, "%s has at least two player starts" % tag)
		var markers: Array = model["markers"] as Array
		assert_eq(markers.size(), starts.size() + 1, "%s draws objective plus player markers" % tag)
		var objective: Dictionary = markers[0] as Dictionary
		assert_eq(objective["kind"], &"objective", "%s first marker is the objective" % tag)
		assert_eq(objective["center"], Vector2.ZERO, "%s objective sits at map centre" % tag)
		for marker: Variant in markers:
			var data: Dictionary = marker as Dictionary
			var center: Vector2 = data["center"] as Vector2
			assert_true(absf(center.x) <= MapPreview.MAX_CENTER and absf(center.y) <= MapPreview.MAX_CENTER,
				"%s marker stays inside map bounds" % tag)
		var recommended: String = model["recommended_players"] as String
		assert_true(recommended.ends_with("players"), "%s recommended count is readable" % tag)
		var again: Dictionary = MapPreview.build_draw_model(preview)
		assert_eq(model, again, "%s model is deterministic" % tag)
		for key: Variant in model.keys():
			assert_true(KNOWN_KEYS.has(String(key)), "%s model exposes only known keys" % tag)


func test_optional_metadata_keys_are_consumed() -> void:
	var preview: Dictionary = {
		"kind": &"woodland",
		"biome": &"desert",
		"biome_label": "Golden Dunes",
		"accent": Color(0.9, 0.7, 0.3),
		"land_color": Color(0.7, 0.6, 0.35),
		"water_color": Color(0.1, 0.4, 0.5),
		"land": [{"center": Vector2.ZERO, "radius": 0.8}],
		"water": [],
		"river": PackedVector2Array(),
		"features": [
			"forest", "ridge", "gold",
			{"kind": "path", "points": PackedVector2Array([Vector2(-0.6, 0.2), Vector2(0.6, -0.2)])},
			{"type": "river", "points": [Vector2(-0.8, -0.4), Vector2(-0.4, -0.1), Vector2(-0.7, 0.3)]},
			{"kind": "pond", "center": Vector2(-0.3, 0.1), "radius": 0.12},
			{"kind": "gold_mine", "center": Vector2(0.3, 0.2), "radius": 0.05},
			{"kind": "mystery_feature", "center": Vector2(0.1, 0.1)},
			{"kind": "invalid_feature", "center": "not-a-vector"},
		],
		"forests": [{"center": Vector2(0.45, 0.4), "radius": 0.2}],
		"starts": [Vector2(-0.5, -0.5), {"position": Vector2(0.5, 0.5)}],
		"recommended_players": [2, 4, 8],
		"unknown_key": 42,
		"another_unknown": {"nested": true},
	}
	var model: Dictionary = MapPreview.build_draw_model(preview)
	assert_eq(model["biome"], &"desert", "biome key is normalized")
	assert_eq(model["biome_label"], "Golden Dunes", "explicit biome_label wins")
	assert_eq(model["accent"], Color(0.9, 0.7, 0.3), "explicit accent kept")
	assert_eq(model["land_color"], Color(0.7, 0.6, 0.35), "explicit land_color kept")
	assert_eq(model["water_color"], Color(0.1, 0.4, 0.5), "explicit water_color kept")
	assert_eq(model["recommended_players"], "2, 4, 8 players", "array recommendation is formatted")
	assert_eq((model["paths"] as Array).size(), 1, "path feature becomes a path polyline")
	assert_eq((model["rivers"] as Array).size(), 1, "river feature becomes an extra river")
	assert_eq((model["ponds"] as Array).size(), 1, "pond feature becomes a pond shape")
	assert_true((model["forests"] as Array).size() >= 2, "explicit forests plus feature clusters kept")
	var features: Array = model["features"] as Array
	assert_eq(features.size(), 9, "every feature entry with a kind is kept")
	var kinds: Array[StringName] = []
	for entry: Variant in features:
		kinds.append((entry as Dictionary)["kind"] as StringName)
	assert_true(kinds.has(&"mystery_feature"), "unknown feature kinds are kept safely")
	assert_eq((model["starts"] as Array).size(), 2, "explicit starts override default slots")
	assert_eq(((model["starts"] as Array)[0] as Dictionary)["center"], Vector2(-0.5, -0.5), "first start kept")
	assert_eq(((model["starts"] as Array)[1] as Dictionary)["center"], Vector2(0.5, 0.5), "dict start kept")
	assert_eq((model["markers"] as Array).size(), 3, "objective plus two player markers")
	assert_false(model.has("unknown_key"), "unknown top-level keys are ignored")
	assert_false(model.has("another_unknown"), "unknown nested keys are ignored")
	var empty_meta: Dictionary = MapPreview.build_draw_model({
		"land": [{"center": Vector2.ZERO, "radius": 0.8}],
		"biome": &"crystal_forest",
		"features": ["forest", "ridge", "gold"],
	})
	assert_eq(empty_meta["biome_label"], "Crystal Forest", "unknown biome gets a readable label")
	assert_eq(empty_meta["land_color"], (MapPreviewModel.BIOME_PALETTES[&"temperate"] as Dictionary)["land"],
		"unknown biome falls back to the temperate palette")
	assert_true((empty_meta["forests"] as Array).size() >= 1, "string forest feature still adds clusters")
	assert_true((empty_meta["contours"] as Array).size() >= 3, "string ridge feature adds contour strokes")
	assert_eq((empty_meta["features"] as Array).size(), 3, "string features are normalized")
	assert_eq((empty_meta["starts"] as Array).size(), MapPreview.DEFAULT_START_SLOTS, "default starts used")


func test_recommended_players_formats_safely() -> void:
	assert_eq(MapPreview.recommended_players_text(8), "8 players", "single int")
	assert_eq(MapPreview.recommended_players_text("2-8"), "2-8 players", "range string")
	assert_eq(MapPreview.recommended_players_text("4 players"), "4 players", "existing label kept")
	assert_eq(MapPreview.recommended_players_text([2, 4]), "2-4 players", "two-element pair")
	assert_eq(MapPreview.recommended_players_text(["2", "6"]), "2, 6 players", "string array")
	assert_eq(MapPreview.recommended_players_text({"min": 2, "max": 6}), "2-6 players", "dictionary range")
	assert_eq(MapPreview.recommended_players_text(null), MapPreview.DEFAULT_RECOMMENDED, "null default")
	assert_eq(MapPreview.recommended_players_text(-3), MapPreview.DEFAULT_RECOMMENDED, "negative default")
	assert_eq(MapPreview.recommended_players_text([]), MapPreview.DEFAULT_RECOMMENDED, "empty array default")


func test_unknown_and_malformed_metadata_fall_back() -> void:
	var model: Dictionary = MapPreview.build_draw_model({
		"biome": 7,
		"biome_label": Vector2(1, 2),
		"land_color": "red",
		"water_color": Vector2(0, 1),
		"accent": 12,
		"features": "not-an-array",
		"forests": {"center": Vector2.ZERO},
		"starts": [1, "bad", Vector2(9.0, -9.0)],
		"recommended_players": {},
	})
	assert_eq(model["biome"], &"temperate", "invalid biome falls back")
	assert_eq(model["biome_label"], "Temperate", "invalid biome label falls back")
	assert_eq(model["accent"], MapPreview.DEFAULT_ACCENT, "invalid accent falls back")
	assert_eq(model["recommended_players"], MapPreview.DEFAULT_RECOMMENDED, "invalid recommendation falls back")
	assert_eq((model["features"] as Array).size(), 0, "invalid features list ignored")
	assert_eq((model["starts"] as Array).size(), 1, "only valid start entries are kept")
	assert_eq(((model["starts"] as Array)[0] as Dictionary)["center"], Vector2(1.6, -1.6), "start clamped")
	assert_eq((model["land"] as Array).size(), 1, "fallback landmass drawn")
	assert_eq((model["shoreline"] as Array).size(), 1, "fallback shoreline present")
	assert_true((model["markers"] as Array).size() == 2, "objective plus clamped start")
	assert_eq(model["has_data"], false, "no valid data flagged")


func test_preview_control_state_machine_and_fallback_draw() -> void:
	var preview := MapPreview.new()
	preview.size = Vector2(420.0, 260.0)
	add_root_node(preview)
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	assert_true(ids.size() >= 1, "registry has ids")
	var first_id: StringName = ids[0]
	preview.set_preview_for_type(first_id)
	await get_scene_tree().process_frame
	assert_eq(preview.get_model(), MapPreview.build_draw_model(MapTypeCatalog.get_preview(first_id)),
		"control model matches pure builder")
	assert_false(preview.is_selected_state(), "not selected initially")
	preview.set_interaction_state(true, true, true, false)
	assert_true(preview.is_hover_state(), "hover state set")
	assert_true(preview.is_selected_state(), "selected state set")
	assert_true(preview.is_focus_state(), "focus state set")
	assert_almost_eq(preview.get_hover_amount(), 1.0, 0.001, "immediate hover amount")
	assert_almost_eq(preview.get_select_amount(), 1.0, 0.001, "immediate selected amount")
	preview.set_interaction_state(false, false, false, false)
	assert_almost_eq(preview.get_select_amount(), 0.0, 0.001, "cleared selected amount")
	preview.set_preview({})
	await get_scene_tree().process_frame
	assert_eq(preview.get_model()["has_data"], false, "empty preview draws fallback")
	preview.set_preview({"land": "bad", "accent": 5, "features": [null, 3, {"kind": 5}]})
	await get_scene_tree().process_frame
	assert_eq(preview.get_model()["has_data"], false, "malformed preview still safe")
	preview.queue_free()
	await get_scene_tree().process_frame
