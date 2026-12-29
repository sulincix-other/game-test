extends "res://tests/framework/test_case.gd"
## Cross-checks the authoritative map archetype registry against every place
## that lists, counts or previews maps: MapTypeCatalog, the real MapSelect
## scene, LobbyRosterModel/LobbyWidgets, GameSetup, NationSelect and the JSON
## map libraries/assets.

const MAP_SELECT_SCENE: String = "res://scenes/menus/map_select.tscn"
const GAME_SETUP_SCENE: String = "res://scenes/menus/game_setup.tscn"
const NATION_SELECT_SCENE: String = "res://scenes/menus/nation_select.tscn"


func before_each() -> void:
	MatchSetupState.reset()


func after_each() -> void:
	MatchSetupState.reset()


func test_registry_catalog_and_preview_metadata_consistent() -> void:
	var ids: Array[StringName] = MapArchetypeRegistry.get_ids()
	assert_eq(ids.size(), 15, "registry exposes 13 concrete archetypes + unknown/random modes")
	assert_eq(ids[0], &"unknown", "unknown mode is listed first")
	assert_eq(ids[1], &"random", "random mode is listed second")
	assert_eq(ids[2], &"woodland", "woodland forest map is listed third")
	assert_eq(ids[3], &"black_forest", "black_forest forest map is listed fourth")
	assert_eq(ids[4], &"pinewood", "pinewood forest map is listed fifth")
	assert_eq(MapArchetypeRegistry.get_concrete_ids().size(), 13, "13 concrete archetypes")
	assert_eq(MapArchetypeRegistry.validate_configs().size(), 0, "registry configs validate")
	assert_true(MapTypeCatalog.has_registry(), "MapTypeCatalog resolves the domain registry")
	assert_eq(MapTypeCatalog.get_ids(), ids, "catalog order matches registry order")
	var unique: Dictionary = {}
	for map_type_id: StringName in ids:
		assert_false(unique.has(map_type_id), "registry id %s is unique" % map_type_id)
		unique[map_type_id] = true
		assert_true(MapArchetypeRegistry.is_valid_id(map_type_id), "registry id is valid")
		var label: String = MapTypeCatalog.get_label(map_type_id)
		assert_false(label.strip_edges().is_empty(), "%s has a label" % map_type_id)
		assert_eq(label, MapArchetypeRegistry.get_label(map_type_id), "%s label matches registry" % map_type_id)
		assert_false(MapTypeCatalog.get_description(map_type_id).strip_edges().is_empty(), "%s has description" % map_type_id)
		assert_true(MapTypeCatalog.get_tags(map_type_id).size() > 0, "%s has tags" % map_type_id)
		assert_false(MapTypeCatalog.get_biome_label(map_type_id).strip_edges().is_empty(), "%s has biome label" % map_type_id)
		assert_true(MapBiomeProfile.BIOME_ORDER.has(MapTypeCatalog.get_biome(map_type_id)), "%s biome is valid" % map_type_id)
		var preview: Dictionary = MapTypeCatalog.get_preview(map_type_id)
		assert_eq(StringName(String(preview.get("kind", &""))), map_type_id, "%s preview kind matches id" % map_type_id)
		assert_true(MapTypeCatalog.get_features(map_type_id).size() > 0, "%s exposes preview features" % map_type_id)
		assert_false(MapTypeCatalog.get_recommended_players(map_type_id).strip_edges().is_empty(), "%s recommends player counts" % map_type_id)
		var model: Dictionary = MapPreviewModel.build_draw_model(preview)
		assert_true(bool(model.get("has_data", false)), "%s preview builds draw model data" % map_type_id)
		assert_eq(StringName(String(model.get("kind", &""))), map_type_id, "%s draw model kind matches id" % map_type_id)
		assert_eq(String(model.get("biome_label", "")), MapTypeCatalog.get_biome_label(map_type_id), "%s preview biome label" % map_type_id)
		assert_true((model.get("land", []) as Array).size() > 0, "%s preview renders land" % map_type_id)
		assert_true(String(model.get("recommended_players", "")).contains("players"), "%s recommended players text" % map_type_id)
		var diorama: Dictionary = MapPreview3DModel.build_diorama(preview)
		assert_true(bool(diorama.get("has_data", false)), "%s 3D diorama spec has data" % map_type_id)
		assert_true((diorama.get("starts", []) as Array).size() > 0, "%s 3D diorama has spawn camps" % map_type_id)
		assert_eq(StringName(String(diorama.get("kind", &""))), map_type_id, "%s 3D diorama keeps kind" % map_type_id)


func test_map_select_scene_cards_match_registry() -> void:
	var scene: PackedScene = load(MAP_SELECT_SCENE) as PackedScene
	assert_not_null(scene, "map select scene loads")
	var map_select: Control = scene.instantiate() as Control
	map_select.set("navigation_enabled", false)
	add_root_node(map_select)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	assert_eq(ids.size(), 15, "catalog exposes 15 selectable entries")
	assert_eq(int(map_select.call("get_card_count")), ids.size(), "map select builds one card per registry archetype")
	assert_eq(map_select.call("get_card_ids"), ids, "map select card order matches registry order")
	assert_eq(String(map_select.call("get_title_text")), "Select Map Type", "map select title")
	var picker_text: String = String(map_select.call("get_picker_count_text"))
	assert_true(picker_text.begins_with("%d available" % ids.size()), "picker header reports registry count, got '%s'" % picker_text)
	assert_true(picker_text.begins_with("15 available"), "picker header reports 15 available, got '%s'" % picker_text)
	var more_below: int = int(map_select.call("get_more_cards_below"))
	assert_eq(picker_text, MapSelect.format_picker_count(ids.size(), more_below), "picker count matches visible overflow")
	var cards_scroll: Control = map_select.get_node_or_null(^"%CardsScroll") as Control
	assert_not_null(cards_scroll, "map select has cards scroll")
	for top_id: StringName in [&"unknown", &"random", &"woodland", &"black_forest", &"pinewood"]:
		var top_card: Button = map_select.call("get_card", top_id) as Button
		assert_not_null(top_card, "top card exists for %s" % top_id)
		if top_card != null and cards_scroll != null:
			var scroll_rect: Rect2 = cards_scroll.get_global_rect()
			var card_rect: Rect2 = top_card.get_global_rect()
			assert_true(card_rect.position.y < scroll_rect.end.y and card_rect.end.y > scroll_rect.position.y,
				"%s card is immediately visible at top of picker" % top_id)
	for map_type_id: StringName in ids:
		var card: Button = map_select.call("get_card", map_type_id) as Button
		assert_not_null(card, "card exists for %s" % map_type_id)
		var preview: MapPreview = map_select.call("get_card_preview", map_type_id) as MapPreview
		assert_not_null(preview, "card preview exists for %s" % map_type_id)
		if preview != null:
			var model: Dictionary = preview.get_model()
			assert_eq(StringName(String(model.get("kind", &""))), map_type_id, "card preview kind for %s" % map_type_id)
			assert_true(bool(model.get("has_data", false)), "card preview has data for %s" % map_type_id)
		assert_true(bool(map_select.call("preview_card", map_type_id)), "preview_card accepts %s" % map_type_id)
		assert_eq(StringName(map_select.call("get_hero_type_id")), map_type_id, "hero preview follows %s" % map_type_id)
		assert_eq(String(map_select.call("get_hero_title_text")), MapTypeCatalog.get_label(map_type_id), "hero title for %s" % map_type_id)
		assert_false(String(map_select.call("get_hero_description_text")).strip_edges().is_empty(), "hero description for %s" % map_type_id)
		var chip_texts: Array = map_select.call("get_hero_chip_texts") as Array
		assert_true(chip_texts.has(MapTypeCatalog.get_biome_label(map_type_id)), "hero biome chip for %s" % map_type_id)
	var before_id: StringName = MatchSetupState.get_map_type_id()
	assert_false(bool(map_select.call("select_type", &"not_a_real_map")), "unknown map type rejected")
	assert_eq(MatchSetupState.get_map_type_id(), before_id, "rejected selection leaves stored map type untouched")
	for mode_id: StringName in [&"unknown", &"random", &"woodland", &"black_forest", &"pinewood"]:
		assert_true(bool(map_select.call("select_type", mode_id)), "%s mode/forest card selects" % mode_id)
		assert_eq(MatchSetupState.get_map_type_id(), mode_id, "%s mode stored in MatchSetupState" % mode_id)
		assert_eq(StringName(map_select.call("get_selected_type_id")), mode_id, "map select reflects %s selection" % mode_id)
		assert_eq(MatchSetupState.get_map_type_label(), MapTypeCatalog.get_label(mode_id), "%s label resolves" % mode_id)
	var target_id: StringName = ids[ids.size() - 1]
	assert_true(bool(map_select.call("select_type", target_id)), "valid map type selected")
	assert_eq(MatchSetupState.get_map_type_id(), target_id, "selection stored in MatchSetupState")
	assert_eq(StringName(map_select.call("get_selected_type_id")), target_id, "map select reflects stored selection")


func test_lobby_and_game_setup_options_match_registry() -> void:
	var ids: Array[StringName] = MapArchetypeRegistry.get_ids()
	assert_eq(ids.size(), 15, "registry has 15 entries for lobby/game setup")
	var options: Array[Dictionary] = LobbyRosterModel.map_type_options()
	assert_eq(options.size(), ids.size(), "lobby map options match registry count")
	assert_eq(options.size(), 15, "lobby exposes 15 map options")
	for index: int in range(ids.size()):
		var option: Dictionary = options[index]
		assert_eq(String(option.get("id", "")), String(ids[index]), "lobby option id order")
		assert_eq(String(option.get("label", "")), MapTypeCatalog.get_label(ids[index]), "lobby option label")
		assert_eq(String(option.get("description", "")), MapTypeCatalog.get_description(ids[index]), "lobby option description")

	var lobby_root := Control.new()
	add_root_node(lobby_root)
	var widgets := LobbyWidgets.new()
	widgets.build(lobby_root)
	await get_scene_tree().process_frame
	var option_button: OptionButton = lobby_root.find_child("MapTypeOption", true, false) as OptionButton
	assert_not_null(option_button, "lobby builds map type OptionButton")
	if option_button != null:
		assert_eq(option_button.item_count, ids.size(), "lobby OptionButton has one entry per archetype")
		for index: int in range(ids.size()):
			assert_eq(option_button.get_item_text(index), MapTypeCatalog.get_label(ids[index]), "lobby OptionButton label order")
			assert_eq(option_button.get_item_tooltip(index), MapTypeCatalog.get_description(ids[index]), "lobby OptionButton tooltip")

	var setup_scene: PackedScene = load(GAME_SETUP_SCENE) as PackedScene
	assert_not_null(setup_scene, "game setup scene loads")
	var game_setup: Control = setup_scene.instantiate() as Control
	game_setup.set("navigation_enabled", false)
	add_root_node(game_setup)
	await get_scene_tree().process_frame
	assert_eq(String(game_setup.call("get_map_type_name_text")), MapTypeCatalog.get_label(MatchSetupState.get_map_type_id()), "game setup map type label matches stored selection")
	var alternate_id: StringName = ids[ids.size() - 1]
	assert_true(MatchSetupState.set_map_type(alternate_id), "store alternate map type")
	game_setup.call("refresh_setup")
	assert_eq(String(game_setup.call("get_map_type_name_text")), MapTypeCatalog.get_label(alternate_id), "game setup refreshes map type label")
	assert_true(String(game_setup.call("get_summary_text")).contains(MapTypeCatalog.get_label(alternate_id)), "game setup summary reflects map type")
	for mode_id: StringName in [&"unknown", &"random", &"woodland", &"black_forest", &"pinewood"]:
		assert_true(MatchSetupState.set_map_type(mode_id), "store %s mode/forest" % mode_id)
		game_setup.call("refresh_setup")
		assert_eq(String(game_setup.call("get_map_type_name_text")), MapTypeCatalog.get_label(mode_id), "game setup refreshes %s label" % mode_id)
		assert_true(String(game_setup.call("get_summary_text")).contains(MapTypeCatalog.get_label(mode_id)), "game setup summary reflects %s mode" % mode_id)
	var size_ids: Array = game_setup.call("get_map_size_ids") as Array
	assert_eq(size_ids, MapSizePreset.all_ids(), "game setup map size chips match size presets")
	assert_eq(size_ids.size(), MapSizePreset.PRESETS.size(), "game setup size count matches presets")
	for size_id: StringName in MapSizePreset.all_ids():
		assert_not_null(game_setup.call("get_map_size_button", size_id), "map size button exists for %s" % size_id)
	var ai_ids: Array = game_setup.call("get_ai_profile_ids") as Array
	assert_eq(ai_ids, AiProfileCatalog.get_ids(), "game setup AI profiles match catalog")
	var ai_buttons: Dictionary = game_setup.call("get_ai_profile_buttons") as Dictionary
	assert_eq(ai_buttons.size(), AiProfileCatalog.get_ids().size(), "game setup builds a button per AI profile")
	var registry_age_ids: Array[StringName] = SkirmishContentRegistry.get_age_ids()
	assert_eq(GameSettings.STARTING_AGE_IDS, registry_age_ids, "starting age options match content age registry")
	for age_id: StringName in registry_age_ids:
		assert_false(GameSettings.get_starting_age_label(age_id).strip_edges().is_empty(), "starting age label for %s" % age_id)
	assert_eq((game_setup.call("get_starting_age_ids") as Array).size(), registry_age_ids.size(), "game setup starting age count")
	assert_eq((game_setup.call("get_starting_age_buttons") as Dictionary).size(), registry_age_ids.size(), "game setup starting age buttons")
	var nation_option_list: Array[Dictionary] = LobbyRosterModel.nation_options()
	var nation_ids: Array[StringName] = NationRegistry.get_nation_ids()
	assert_eq(nation_option_list.size(), nation_ids.size() + 1, "lobby nation options are Random + registered nations")
	for nation_index: int in range(nation_ids.size()):
		assert_eq(String(nation_option_list[nation_index + 1].get("id", "")), String(nation_ids[nation_index]), "lobby nation option order")
	assert_eq((game_setup.call("get_starting_resources_multipliers") as Array).size(), GameSettings.STARTING_RESOURCES_MULTIPLIERS.size(), "game setup starting resources count")
	assert_eq((game_setup.call("get_starting_resources_buttons") as Dictionary).size(), GameSettings.STARTING_RESOURCES_MULTIPLIERS.size(), "game setup starting resources buttons")


func test_nation_select_cards_match_registry() -> void:
	assert_true(MatchSetupState.set_map_type(&"unknown"), "store unknown mode before opening nation select")
	var scene: PackedScene = load(NATION_SELECT_SCENE) as PackedScene
	assert_not_null(scene, "nation select scene loads")
	var nation_select: Control = scene.instantiate() as Control
	nation_select.set("navigation_enabled", false)
	add_root_node(nation_select)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(String(nation_select.call("get_setup_summary_text")).contains(MapTypeCatalog.get_label(&"unknown")), "nation select summary reflects unknown mode")
	assert_not_null(nation_select.call("get_nation_card", &"random"), "random nation card exists")
	assert_not_null(nation_select.call("get_enemy_button", &"random"), "random enemy button exists")
	assert_null(nation_select.call("get_nation_card", &"missing_nation"), "unknown nation card rejected")
	for nation_id: StringName in NationRegistry.get_nation_ids():
		var card: Button = nation_select.call("get_nation_card", nation_id) as Button
		var enemy_button: Button = nation_select.call("get_enemy_button", nation_id) as Button
		assert_not_null(card, "player card exists for %s" % nation_id)
		assert_not_null(enemy_button, "enemy button exists for %s" % nation_id)
		assert_true(bool(nation_select.call("select_player_choice", nation_id)), "player nation selectable: %s" % nation_id)
		assert_eq(StringName(nation_select.call("get_selected_player_choice")), nation_id, "player choice stored: %s" % nation_id)
		assert_true(bool(nation_select.call("select_enemy_choice", nation_id)), "enemy nation selectable: %s" % nation_id)
		assert_eq(StringName(nation_select.call("get_enemy_choice")), nation_id, "enemy choice stored: %s" % nation_id)
	var nation_definition: NationDefinition = NationRegistry.get_nation_definition(NationRegistry.get_nation_ids()[0])
	assert_not_null(nation_definition, "nation definition loads")


func test_map_json_libraries_and_asset_files_consistent() -> void:
	var registry_ids: Array[StringName] = MapArchetypeRegistry.get_ids()
	var concrete_ids: Array[StringName] = MapArchetypeRegistry.get_concrete_ids()
	var library: Dictionary = MapDefinitionFromJson.load_maps_library(true)
	var data_library: Dictionary = MapDefinitionFromJson.load_maps_library(false)
	var maps: Array = library.get("maps", []) as Array
	var data_maps: Array = data_library.get("maps", []) as Array
	assert_eq(registry_ids.size(), 15, "registry includes unknown/random modes and 3 forest maps")
	assert_eq(concrete_ids.size(), 13, "thirteen concrete archetypes")
	assert_eq(maps.size(), concrete_ids.size() + 1 + MapArchetypeRegistry.MODE_IDS.size(),
		"asset map library is 13 concrete + authored Test Valley + 2 generator modes")
	assert_eq(maps.size(), 16, "map library keeps 16 entries")
	assert_eq(data_maps.size(), maps.size(), "data/maps library mirrors assets/maps library")
	assert_eq(MapDefinitionFromJson.get_all_map_ids(), _map_ids(maps), "library accessor matches raw library")
	var library_ids: Dictionary = {}
	for map_data: Dictionary in maps:
		var map_id: String = String(map_data.get("map_id", ""))
		assert_false(map_id.is_empty(), "library entry has map_id")
		assert_false(library_ids.has(map_id), "duplicate map_id in library: %s" % map_id)
		library_ids[map_id] = true
		var archetype_id: String = String(map_data.get("archetype_id", ""))
		var archetype_key: StringName = StringName(archetype_id)
		assert_true(MapArchetypeRegistry.is_valid_id(archetype_key), "library map %s uses a valid archetype (%s)" % [map_id, archetype_id])
		var display_name: String = String(map_data.get("display_name", ""))
		var is_mode: bool = MapArchetypeRegistry.is_mode_id(archetype_key)
		if is_mode:
			assert_eq(String(map_data.get("mode", "")), map_id, "mode library entry %s declares its mode" % map_id)
			assert_eq(map_id, archetype_id, "mode library entry %s keys its own mode id" % map_id)
			assert_eq(display_name, MapArchetypeRegistry.get_label(archetype_key), "mode library label for %s" % map_id)
			assert_true(int(map_data.get("seed", 0)) != 0, "mode entry %s has an explicit seed" % map_id)
			assert_true(MapSizePreset.is_valid_size_id(StringName(String(map_data.get("map_size_id", "")))), "mode entry %s has a valid map_size_id" % map_id)
			assert_true(int(map_data.get("player_capacity", 0)) >= 2, "mode entry %s has player_capacity" % map_id)
		else:
			assert_true(String(map_data.get("mode", "")).is_empty(), "concrete entries have no mode flag")
			for layout_key: String in ["ground_size", "playable_bounds", "spawn_points", "water", "forests", "terrain_features", "strategic_resources", "biome", "archetype_id"]:
				assert_true(map_data.has(layout_key), "layout map %s carries explicit %s" % [map_id, layout_key])
			var resources: Dictionary = map_data.get("strategic_resources", {}) as Dictionary
			assert_true((resources.get("gold_clusters", []) as Array).size() > 0, "layout map %s defines gold clusters" % map_id)
			assert_true((resources.get("stone_clusters", []) as Array).size() > 0, "layout map %s defines stone clusters" % map_id)
			if map_id == "map.test_valley":
				assert_eq(display_name, "Test Valley", "authored map keeps its name")
			else:
				assert_eq(archetype_id, map_id, "archetype map %s keys its own archetype" % map_id)
				assert_eq(display_name, MapArchetypeRegistry.get_label(archetype_key), "library label matches registry for %s" % map_id)
		var definition: MapDefinition = MapDefinitionFromJson.create_map_definition(map_id)
		assert_not_null(definition, "library map %s creates a definition" % map_id)
		if definition != null:
			var errors: PackedStringArray = definition.validate()
			assert_eq(errors.size(), 0, "library map %s validates: %s" % [map_id, errors])
			if is_mode:
				assert_true(MapArchetypeRegistry.get_concrete_ids().has(definition.map_type_id), "mode map %s resolves a concrete map_type_id" % map_id)
				assert_false(MapArchetypeRegistry.is_mode_id(definition.map_type_id), "mode map %s map_type_id is concrete" % map_id)
				assert_false(definition.display_name.strip_edges().is_empty(), "mode map %s resolves a concrete display name" % map_id)
				assert_true(definition.forest_centers.size() > 0 or definition.has_ocean(), "mode map %s resolves a concrete layout" % map_id)
			else:
				assert_eq(definition.display_name, display_name, "definition name matches library for %s" % map_id)
	for map_type_id: StringName in registry_ids:
		assert_true(library_ids.has(String(map_type_id)), "map library includes registry entry %s" % map_type_id)
	assert_true(library_ids.has("map.test_valley"), "map library includes authored Test Valley")
	for map_id: String in _map_ids(data_maps):
		assert_true(library_ids.has(map_id), "data library id %s also exists in asset library" % map_id)

	# Every individual assets/maps/<id>.json must match its library entry, and
	# no stale orphan map JSON may remain in the folder.
	var dir: DirAccess = DirAccess.open("res://assets/maps")
	assert_not_null(dir, "assets/maps opens")
	var expected_files: Dictionary = {}
	for map_data: Dictionary in maps:
		var map_id_text: String = String(map_data.get("map_id", ""))
		var filename: String = "%s.json" % map_id_text.to_lower().replace(".", "_")
		expected_files[filename] = true
		var path: String = "res://assets/maps/%s" % filename
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		assert_not_null(file, "individual map JSON exists: %s" % path)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			assert_true(parsed is Dictionary, "%s parses as object" % path)
			if parsed is Dictionary:
				var entry: Dictionary = parsed as Dictionary
				assert_eq(String(entry.get("map_id", "")), map_id_text, "%s map_id matches library" % filename)
				assert_eq(String(entry.get("display_name", "")), String(map_data.get("display_name", "")), "%s display_name matches library" % filename)
				assert_eq(String(entry.get("archetype_id", "")), String(map_data.get("archetype_id", "")), "%s archetype_id matches library" % filename)
				if MapArchetypeRegistry.is_mode_id(StringName(String(entry.get("archetype_id", "")))):
					assert_eq(String(entry.get("mode", "")), map_id_text, "%s declares its mode" % filename)
	dir.list_dir_begin()
	var file_entry: String = dir.get_next()
	while not file_entry.is_empty():
		if not dir.current_is_dir() and file_entry.ends_with(".json") and file_entry != "maps_library.json":
			assert_true(expected_files.has(file_entry), "no orphan/stale map JSON in assets/maps: %s" % file_entry)
		file_entry = dir.get_next()
	dir.list_dir_end()


func _map_ids(maps: Array) -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for map_data: Dictionary in maps:
		ids.append(String(map_data.get("map_id", "")))
	return ids
