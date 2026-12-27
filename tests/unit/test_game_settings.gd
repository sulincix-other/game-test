extends "res://tests/framework/test_case.gd"
## Unit tests for the persistent GameSettings model (static API).

const TEMP_PATH: String = "user://test_settings.cfg"
const MISSING_PATH: String = "user://__missing_game_settings_test.cfg"


func before_each() -> void:
	_delete_temp()
	GameSettings.load_settings(MISSING_PATH)


func after_each() -> void:
	_delete_temp()
	GameSettings.load_settings(MISSING_PATH)


func _delete_temp() -> void:
	var global_path: String = ProjectSettings.globalize_path(TEMP_PATH)
	if FileAccess.file_exists(TEMP_PATH):
		DirAccess.remove_absolute(global_path)


func test_defaults_and_snapshot_contract() -> void:
	assert_eq(GameSettings.SETTINGS_PATH, "user://settings.cfg")
	var expected_keys: Array[StringName] = [
		&"window_mode", &"vsync_enabled", &"camera_pan_speed", &"camera_edge_pan",
		&"camera_zoom_speed", &"camera_rotate_speed", &"show_controls_in_match",
		&"start_hud_visible", &"auto_attack_enabled", &"fog_of_war_enabled",
		&"fog_start_explored", &"starting_age_id", &"master_volume", &"music_volume",
		&"sfx_volume",
	]
	var snapshot: Dictionary = GameSettings.get_snapshot()
	assert_eq(snapshot.size(), expected_keys.size(), "snapshot exposes all 15 settings")
	assert_eq(GameSettings.KEYS.size(), expected_keys.size(), "KEYS lists every setting")
	for key: StringName in expected_keys:
		assert_true(GameSettings.KEYS.has(key), "KEYS has %s" % key)
	for key: StringName in expected_keys:
		assert_true(snapshot.has(key), "snapshot has %s" % key)
		assert_true(GameSettings.DEFAULT_VALUES.has(key), "DEFAULT_VALUES has %s" % key)
	assert_eq(GameSettings.get_value(&"window_mode"), 0, "Windowed default")
	assert_eq(GameSettings.get_value(&"vsync_enabled"), true, "VSync default on")
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 1.0)
	assert_eq(GameSettings.get_value(&"camera_edge_pan"), true, "edge pan default on")
	assert_almost_eq(float(GameSettings.get_value(&"camera_zoom_speed")), 1.0)
	assert_almost_eq(float(GameSettings.get_value(&"camera_rotate_speed")), 1.0)
	assert_eq(GameSettings.get_value(&"show_controls_in_match"), false, "controls card default OFF")
	assert_eq(GameSettings.get_value(&"start_hud_visible"), true, "HUD starts visible")
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), true, "auto-attack default ON")
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), true, "fog of war default ON")
	assert_eq(GameSettings.get_value(&"fog_start_explored"), false, "map starts unexplored by default")
	assert_true(GameSettings.is_toggle_key(&"auto_attack_enabled"))
	assert_true(GameSettings.is_toggle_key(&"fog_of_war_enabled"))
	assert_true(GameSettings.is_toggle_key(&"fog_start_explored"))
	assert_eq(GameSettings.get_value(&"starting_age_id"), "age.outpost", "starting age default is Outpost stored as String")
	assert_eq(GameSettings.get_starting_age_id(), &"age.outpost", "starting age getter returns StringName")
	assert_true(GameSettings.is_starting_age_key(&"starting_age_id"))
	assert_false(GameSettings.is_starting_age_key(&"fog_of_war_enabled"))
	assert_false(GameSettings.is_toggle_key(&"starting_age_id"), "starting age is an id choice, not a bool toggle")
	assert_eq(GameSettings.STARTING_AGE_IDS, [
		&"age.outpost", &"age.feudal", &"age.castle", &"age.imperial",
	] as Array[StringName], "starting age ids in progression order")
	assert_eq(GameSettings.STARTING_AGE_DEFAULT_ID, &"age.outpost")
	assert_eq(GameSettings.get_starting_age_label(&"age.outpost"), "Outpost Age")
	assert_eq(GameSettings.get_starting_age_label(&"age.feudal"), "Feudal Age")
	assert_eq(GameSettings.get_starting_age_label(&"age.castle"), "Castle Age")
	assert_eq(GameSettings.get_starting_age_label(&"age.imperial"), "Imperial Age")
	assert_eq(GameSettings.get_starting_age_label(&"age.bogus"), "Outpost Age", "unknown label falls back")
	assert_true(GameSettings.is_valid_starting_age_id(&"age.castle"))
	assert_true(GameSettings.is_valid_starting_age_id("age.feudal"), "String accepted")
	assert_false(GameSettings.is_valid_starting_age_id("age.bronze"))
	assert_false(GameSettings.is_valid_starting_age_id(2))
	assert_false(GameSettings.is_valid_starting_age_id(null))
	assert_eq(GameSettings.normalize_starting_age_id(&"age.imperial"), &"age.imperial")
	assert_eq(GameSettings.normalize_starting_age_id("age.castle"), &"age.castle")
	assert_eq(GameSettings.normalize_starting_age_id("nonsense"), &"age.outpost")
	assert_eq(GameSettings.normalize_starting_age_id(99), &"age.outpost")
	assert_eq(GameSettings.get_value(&"master_volume"), 100, "master volume default 100")
	assert_eq(GameSettings.get_value(&"music_volume"), 100, "music volume default 100")
	assert_eq(GameSettings.get_value(&"sfx_volume"), 100, "sfx volume default 100")
	for volume_key: StringName in GameSettings.VOLUME_KEYS:
		assert_true(GameSettings.is_volume_key(volume_key), "volume key %s recognized" % volume_key)
		assert_false(GameSettings.is_toggle_key(volume_key), "volume key is not a toggle")
	assert_false(GameSettings.is_volume_key(&"camera_pan_speed"), "camera slider is not volume")
	# Snapshot is a copy; mutating it never corrupts stored state.
	snapshot[&"camera_pan_speed"] = 9.0
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 1.0, 0.001, "snapshot is isolated")
	# Missing file falls back to defaults.
	assert_true(GameSettings.load_settings(MISSING_PATH), "missing settings file is not an error")
	assert_eq(GameSettings.get_value(&"show_controls_in_match"), false)


func test_set_value_clamps_and_invalid_falls_back() -> void:
	assert_true(GameSettings.set_value(&"camera_pan_speed", 5.0))
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 2.0, 0.001, "pan clamps high")
	assert_true(GameSettings.set_value(&"camera_pan_speed", -3.0))
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 0.5, 0.001, "pan clamps low")
	assert_true(GameSettings.set_value(&"camera_zoom_speed", 0.1))
	assert_almost_eq(float(GameSettings.get_value(&"camera_zoom_speed")), 0.5, 0.001, "zoom clamps low")
	assert_true(GameSettings.set_value(&"camera_rotate_speed", 7))
	assert_almost_eq(float(GameSettings.get_value(&"camera_rotate_speed")), 2.0, 0.001, "rotate clamps high")
	assert_true(GameSettings.set_value(&"camera_pan_speed", NAN))
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 1.0, 0.001, "NaN falls back to default")
	assert_true(GameSettings.set_value(&"camera_pan_speed", "fast"))
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 1.0, 0.001, "wrong type falls back")
	assert_true(GameSettings.set_value(&"window_mode", 1))
	assert_eq(GameSettings.get_value(&"window_mode"), 1, "fullscreen accepted")
	assert_true(GameSettings.set_value(&"window_mode", 7))
	assert_eq(GameSettings.get_value(&"window_mode"), 0, "out-of-range window mode falls back")
	assert_true(GameSettings.set_value(&"window_mode", "fullscreen"))
	assert_eq(GameSettings.get_value(&"window_mode"), 0, "non-numeric window mode falls back")
	assert_true(GameSettings.set_value(&"vsync_enabled", false))
	assert_eq(GameSettings.get_value(&"vsync_enabled"), false)
	assert_true(GameSettings.set_value(&"vsync_enabled", 0))
	assert_eq(GameSettings.get_value(&"vsync_enabled"), true, "non-bool toggle falls back")
	assert_true(GameSettings.set_value(&"camera_edge_pan", false))
	assert_eq(GameSettings.get_value(&"camera_edge_pan"), false)
	assert_true(GameSettings.set_value(&"show_controls_in_match", true))
	assert_eq(GameSettings.get_value(&"show_controls_in_match"), true)
	assert_true(GameSettings.set_value(&"start_hud_visible", false))
	assert_eq(GameSettings.get_value(&"start_hud_visible"), false)
	assert_true(GameSettings.set_value(&"auto_attack_enabled", false))
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), false)
	assert_true(GameSettings.set_value(&"auto_attack_enabled", 0))
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), true, "non-bool falls back to default")
	assert_true(GameSettings.set_value(&"fog_of_war_enabled", false))
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), false)
	assert_true(GameSettings.set_value(&"fog_of_war_enabled", "off"))
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), true, "non-bool falls back to default")
	assert_true(GameSettings.set_value(&"fog_start_explored", true))
	assert_eq(GameSettings.get_value(&"fog_start_explored"), true)
	assert_true(GameSettings.set_value(&"fog_start_explored", 1))
	assert_eq(GameSettings.get_value(&"fog_start_explored"), false, "non-bool falls back to default")
	assert_true(GameSettings.set_value(&"starting_age_id", &"age.feudal"), "StringName age accepted")
	assert_eq(GameSettings.get_value(&"starting_age_id"), "age.feudal", "stored as String")
	assert_eq(GameSettings.get_starting_age_id(), &"age.feudal")
	assert_true(GameSettings.set_value(&"starting_age_id", "age.castle"), "String age accepted")
	assert_eq(GameSettings.get_starting_age_id(), &"age.castle")
	assert_true(GameSettings.set_value(&"starting_age_id", "age.bronze"), "invalid age still sets")
	assert_eq(GameSettings.get_value(&"starting_age_id"), "age.outpost", "unknown age id falls back to Outpost")
	assert_true(GameSettings.set_value(&"starting_age_id", &"age.imperial"))
	assert_true(GameSettings.set_value(&"starting_age_id", 3), "wrong-type age sets default")
	assert_eq(GameSettings.get_starting_age_id(), &"age.outpost", "non-string age falls back to Outpost")
	assert_true(GameSettings.set_value(&"starting_age_id", null))
	assert_eq(GameSettings.get_value(&"starting_age_id"), "age.outpost", "null age falls back to Outpost")
	assert_true(GameSettings.set_value(&"master_volume", 55), "volume accepts int")
	assert_eq(GameSettings.get_value(&"master_volume"), 55)
	assert_true(GameSettings.set_value(&"music_volume", 42.6), "volume rounds float")
	assert_eq(GameSettings.get_value(&"music_volume"), 43, "volume rounds to nearest int")
	assert_true(GameSettings.set_value(&"sfx_volume", 250), "volume clamps high")
	assert_eq(GameSettings.get_value(&"sfx_volume"), 100)
	assert_true(GameSettings.set_value(&"sfx_volume", -20), "volume clamps low")
	assert_eq(GameSettings.get_value(&"sfx_volume"), 0)
	assert_true(GameSettings.set_value(&"master_volume", NAN), "NaN volume falls back")
	assert_eq(GameSettings.get_value(&"master_volume"), 100)
	assert_true(GameSettings.set_value(&"master_volume", "loud"), "non-numeric volume falls back")
	assert_eq(GameSettings.get_value(&"master_volume"), 100)
	assert_false(GameSettings.set_value(&"unknown_key", 1), "unknown key rejected")
	assert_null(GameSettings.get_value(&"unknown_key"))


func test_save_load_round_trip_and_invalid_file_entries() -> void:
	GameSettings.set_value(&"window_mode", 1)
	GameSettings.set_value(&"vsync_enabled", false)
	GameSettings.set_value(&"camera_pan_speed", 1.75)
	GameSettings.set_value(&"camera_edge_pan", false)
	GameSettings.set_value(&"camera_zoom_speed", 0.5)
	GameSettings.set_value(&"camera_rotate_speed", 2.0)
	GameSettings.set_value(&"show_controls_in_match", true)
	GameSettings.set_value(&"start_hud_visible", false)
	GameSettings.set_value(&"auto_attack_enabled", false)
	GameSettings.set_value(&"fog_of_war_enabled", false)
	GameSettings.set_value(&"fog_start_explored", true)
	GameSettings.set_value(&"starting_age_id", "age.imperial")
	GameSettings.set_value(&"master_volume", 80)
	GameSettings.set_value(&"music_volume", 35)
	GameSettings.set_value(&"sfx_volume", 60)
	assert_true(GameSettings.save_settings(TEMP_PATH), "save succeeds")
	assert_true(FileAccess.file_exists(TEMP_PATH), "settings file written")
	assert_true(GameSettings.load_settings(MISSING_PATH), "in-memory reset")
	assert_eq(GameSettings.get_value(&"window_mode"), 0, "reset to defaults before reload")
	assert_true(GameSettings.load_settings(TEMP_PATH), "reload succeeds")
	assert_eq(GameSettings.get_value(&"window_mode"), 1)
	assert_eq(GameSettings.get_value(&"vsync_enabled"), false)
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 1.75, 0.001)
	assert_eq(GameSettings.get_value(&"camera_edge_pan"), false)
	assert_almost_eq(float(GameSettings.get_value(&"camera_zoom_speed")), 0.5, 0.001)
	assert_almost_eq(float(GameSettings.get_value(&"camera_rotate_speed")), 2.0, 0.001)
	assert_eq(GameSettings.get_value(&"show_controls_in_match"), true)
	assert_eq(GameSettings.get_value(&"start_hud_visible"), false)
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), false)
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), false)
	assert_eq(GameSettings.get_value(&"fog_start_explored"), true)
	assert_eq(GameSettings.get_value(&"starting_age_id"), "age.imperial", "starting age survives save/load")
	assert_eq(GameSettings.get_starting_age_id(), &"age.imperial")
	assert_eq(GameSettings.get_value(&"master_volume"), 80)
	assert_eq(GameSettings.get_value(&"music_volume"), 35)
	assert_eq(GameSettings.get_value(&"sfx_volume"), 60)

	# Invalid entries in the file fall back to defaults; numeric ones clamp.
	var config := ConfigFile.new()
	config.set_value(&"settings", "window_mode", 9)
	config.set_value(&"settings", "vsync_enabled", "yes")
	config.set_value(&"settings", "camera_pan_speed", 99.0)
	config.set_value(&"settings", "camera_edge_pan", 3)
	config.set_value(&"settings", "camera_zoom_speed", 0.01)
	config.set_value(&"settings", "camera_rotate_speed", "fast")
	config.set_value(&"settings", "show_controls_in_match", 1)
	config.set_value(&"settings", "start_hud_visible", [])
	config.set_value(&"settings", "auto_attack_enabled", 0)
	config.set_value(&"settings", "fog_of_war_enabled", "yes")
	config.set_value(&"settings", "fog_start_explored", 1)
	config.set_value(&"settings", "starting_age_id", "age.atlantis")
	config.set_value(&"settings", "master_volume", 140)
	config.set_value(&"settings", "music_volume", -5)
	config.set_value(&"settings", "sfx_volume", "loud")
	config.set_value(&"settings", "bogus_setting", 123)
	assert_eq(config.save(TEMP_PATH), OK)
	assert_true(GameSettings.load_settings(TEMP_PATH), "load handles invalid values")
	assert_eq(GameSettings.get_value(&"window_mode"), 0, "invalid mode falls back")
	assert_eq(GameSettings.get_value(&"vsync_enabled"), true, "invalid bool falls back")
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 2.0, 0.001, "file value clamps")
	assert_eq(GameSettings.get_value(&"camera_edge_pan"), true)
	assert_almost_eq(float(GameSettings.get_value(&"camera_zoom_speed")), 0.5, 0.001)
	assert_almost_eq(float(GameSettings.get_value(&"camera_rotate_speed")), 1.0, 0.001)
	assert_eq(GameSettings.get_value(&"show_controls_in_match"), false)
	assert_eq(GameSettings.get_value(&"start_hud_visible"), true)
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), true, "invalid match bool falls back")
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), true, "invalid match bool falls back")
	assert_eq(GameSettings.get_value(&"fog_start_explored"), false, "invalid match bool falls back")
	assert_eq(GameSettings.get_value(&"starting_age_id"), "age.outpost", "invalid starting age falls back to Outpost")
	assert_eq(GameSettings.get_value(&"master_volume"), 100, "file volume clamps high")
	assert_eq(GameSettings.get_value(&"music_volume"), 0, "file volume clamps low")
	assert_eq(GameSettings.get_value(&"sfx_volume"), 100, "invalid file volume falls back")
	assert_false(GameSettings.get_snapshot().has(&"bogus_setting"), "unknown file keys ignored")


func test_reset_defaults_restores_memory_file_and_applies() -> void:
	GameSettings.set_value(&"camera_pan_speed", 2.0)
	GameSettings.set_value(&"show_controls_in_match", true)
	GameSettings.set_value(&"start_hud_visible", false)
	GameSettings.set_value(&"auto_attack_enabled", false)
	GameSettings.set_value(&"fog_of_war_enabled", false)
	GameSettings.set_value(&"fog_start_explored", true)
	GameSettings.set_value(&"starting_age_id", "age.castle")
	GameSettings.set_value(&"master_volume", 25)
	GameSettings.set_value(&"music_volume", 0)
	GameSettings.set_value(&"sfx_volume", 70)
	GameSettings.save_settings(TEMP_PATH)
	GameSettings.reset_defaults(TEMP_PATH)
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 1.0, 0.001)
	assert_eq(GameSettings.get_value(&"show_controls_in_match"), false)
	assert_eq(GameSettings.get_value(&"start_hud_visible"), true)
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), true, "reset restores auto-attack ON")
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), true, "reset restores fog ON")
	assert_eq(GameSettings.get_value(&"fog_start_explored"), false, "reset restores unexplored start")
	assert_eq(GameSettings.get_value(&"starting_age_id"), "age.outpost", "reset restores Outpost starting age")
	assert_eq(GameSettings.get_value(&"master_volume"), 100, "reset restores master volume")
	assert_eq(GameSettings.get_value(&"music_volume"), 100, "reset restores music volume")
	assert_eq(GameSettings.get_value(&"sfx_volume"), 100, "reset restores sfx volume")
	# Reset persisted the match-rule defaults as well.
	GameSettings.set_value(&"fog_of_war_enabled", false)
	GameSettings.set_value(&"starting_age_id", "age.feudal")
	assert_true(GameSettings.load_settings(TEMP_PATH))
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), true, "reset persisted match rules")
	assert_eq(GameSettings.get_value(&"starting_age_id"), "age.outpost", "reset persisted Outpost starting age")
	# The reset was persisted: reloading the same file stays at defaults.
	GameSettings.set_value(&"camera_pan_speed", 0.5)
	assert_true(GameSettings.load_settings(TEMP_PATH))
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 1.0, 0.001, "reset persisted")


func test_get_match_options_returns_validated_booleans() -> void:
	var defaults: Dictionary = GameSettings.get_match_options()
	assert_eq(defaults.size(), 4, "match options expose the three rule booleans plus starting_age_id")
	assert_eq(defaults.get("auto_attack_enabled"), true)
	assert_eq(defaults.get("fog_of_war_enabled"), true)
	assert_eq(defaults.get("fog_start_explored"), false)
	assert_eq(defaults.get("starting_age_id"), "age.outpost", "default starting age id")
	assert_eq(typeof(defaults.get("starting_age_id")), TYPE_STRING, "starting age is a validated String")
	for key: Variant in defaults.keys():
		if String(key) == "starting_age_id":
			continue
		assert_eq(typeof(defaults[key]), TYPE_BOOL, "match option %s is a bool" % String(key))
	GameSettings.set_value(&"auto_attack_enabled", false)
	GameSettings.set_value(&"fog_of_war_enabled", false)
	GameSettings.set_value(&"fog_start_explored", true)
	GameSettings.set_value(&"starting_age_id", &"age.castle")
	var changed: Dictionary = GameSettings.get_match_options()
	assert_eq(changed.get("auto_attack_enabled"), false)
	assert_eq(changed.get("fog_of_war_enabled"), false)
	assert_eq(changed.get("fog_start_explored"), true)
	assert_eq(changed.get("starting_age_id"), "age.castle")
	assert_eq(changed.get("window_mode", "absent"), "absent", "options exclude non-match settings")
	changed["fog_of_war_enabled"] = true
	changed["starting_age_id"] = "age.imperial"
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), false, "options dictionary is isolated")
	assert_eq(GameSettings.get_starting_age_id(), &"age.castle", "starting age option is a copy")
	# Optional non-persisted groups keep their legacy append behavior.
	var territory: Dictionary = GameSettings.get_match_options(true)
	assert_eq(territory.size(), defaults.size() + 3, "territory adds its three keys")
	assert_eq(territory.get("territory_enabled"), true)
	assert_false(territory.has("combat_morale_enabled"), "combat stays opt-in")
	var combat: Dictionary = GameSettings.get_match_options(false, true)
	assert_eq(combat.get("combat_morale_enabled"), false)
	assert_false(combat.has("territory_enabled"))
	var both: Dictionary = GameSettings.get_match_options(true, true)
	assert_eq(both.get("starting_age_id"), "age.castle", "starting age survives optional groups")
	assert_true(both.has("territory_enabled") and both.has("combat_morale_enabled"))
	GameSettings.reset_defaults(TEMP_PATH)
	var restored: Dictionary = GameSettings.get_match_options()
	assert_eq(restored.get("auto_attack_enabled"), true)
	assert_eq(restored.get("fog_of_war_enabled"), true)
	assert_eq(restored.get("fog_start_explored"), false)
	assert_eq(restored.get("starting_age_id"), "age.outpost", "reset restores Outpost starting age")


func test_match_option_keys_and_starting_age_helpers() -> void:
	assert_eq(GameSettings.MATCH_OPTION_KEYS.size(), 4, "four setup-only match option keys")
	for key: StringName in [
		&"auto_attack_enabled", &"fog_of_war_enabled", &"fog_start_explored", &"starting_age_id",
	]:
		assert_true(GameSettings.MATCH_OPTION_KEYS.has(key), "MATCH_OPTION_KEYS lists %s" % String(key))
		assert_true(GameSettings.KEYS.has(key), "KEYS lists %s" % String(key))
		assert_true(GameSettings.DEFAULT_VALUES.has(key), "DEFAULT_VALUES lists %s" % String(key))
	assert_eq(typeof(GameSettings.DEFAULT_VALUES[&"starting_age_id"]), TYPE_STRING, "stored default is String")
	assert_eq(GameSettings.DEFAULT_VALUES[&"starting_age_id"], "age.outpost")
	for age_id: StringName in GameSettings.STARTING_AGE_IDS:
		assert_true(GameSettings.is_valid_starting_age_id(age_id), "%s is valid" % String(age_id))
		assert_false(GameSettings.get_starting_age_label(age_id).is_empty(), "label exists for %s" % String(age_id))
		assert_true(GameSettings.set_value(&"starting_age_id", age_id), "set %s" % String(age_id))
		assert_eq(GameSettings.get_starting_age_id(), age_id, "getter returns %s" % String(age_id))
		assert_eq(GameSettings.get_match_options().get("starting_age_id"), String(age_id))
	# A fresh dictionary copy is returned every call.
	var options: Dictionary = GameSettings.get_match_options()
	options["starting_age_id"] = "mutated"
	assert_eq(GameSettings.get_match_options().get("starting_age_id"), "age.imperial", "match options are fresh copies")


func test_apply_to_engine_is_headless_safe() -> void:
	# Headless runs must never crash or touch display state.
	var server_name: String = DisplayServer.get_name()
	GameSettings.set_value(&"window_mode", 1)
	GameSettings.set_value(&"vsync_enabled", false)
	GameSettings.apply_to_engine()
	GameSettings.set_value(&"window_mode", 0)
	GameSettings.set_value(&"vsync_enabled", true)
	GameSettings.apply_to_engine()
	if server_name == "headless":
		assert_eq(server_name, "headless", "test runner is headless")
	assert_eq(GameSettings.get_value(&"window_mode"), 0, "values remain intact")
	assert_eq(GameSettings.get_value(&"vsync_enabled"), true)


func test_audio_settings_apply_to_buses_and_create_missing() -> void:
	assert_true(AudioSettingsApplier.ensure_buses(), "Managed audio buses exist")
	for bus_name: StringName in AudioSettingsApplier.MANAGED_BUSES:
		assert_true(AudioServer.get_bus_index(bus_name) != -1, "bus %s exists" % bus_name)
	assert_eq(AudioServer.get_bus_index(AudioSettingsApplier.BUS_MASTER), 0, "Master stays at index 0")
	assert_eq(
		AudioServer.get_bus_send(AudioServer.get_bus_index(AudioSettingsApplier.BUS_MUSIC)),
		AudioSettingsApplier.BUS_MASTER, "Music sends to Master"
	)
	assert_eq(
		AudioServer.get_bus_send(AudioServer.get_bus_index(AudioSettingsApplier.BUS_SFX)),
		AudioSettingsApplier.BUS_MASTER, "SFX sends to Master"
	)
	GameSettings.set_value(&"master_volume", 50)
	GameSettings.set_value(&"music_volume", 0)
	GameSettings.set_value(&"sfx_volume", 80)
	GameSettings.apply_to_engine()
	var master_index: int = AudioServer.get_bus_index(AudioSettingsApplier.BUS_MASTER)
	var music_index: int = AudioServer.get_bus_index(AudioSettingsApplier.BUS_MUSIC)
	var sfx_index: int = AudioServer.get_bus_index(AudioSettingsApplier.BUS_SFX)
	assert_almost_eq(AudioServer.get_bus_volume_db(master_index), linear_to_db(0.5), 0.01, "master -6 dB at 50%")
	assert_false(AudioServer.is_bus_mute(master_index), "master unmuted at 50%")
	assert_true(AudioServer.is_bus_mute(music_index), "music muted at 0%")
	assert_almost_eq(
		AudioServer.get_bus_volume_db(sfx_index), linear_to_db(0.8), 0.01, "sfx dB at 80%"
	)
	assert_false(AudioServer.is_bus_mute(sfx_index), "sfx unmuted at 80%")
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_MASTER), 50)
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_MUSIC), 0)
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_SFX), 80)
	# Loading settings re-applies audio values (also on headless).
	GameSettings.load_settings(MISSING_PATH)
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_MASTER), 100, "load restores 100%")
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_MUSIC), 100)
	assert_false(AudioServer.is_bus_mute(music_index), "music unmuted after default reset")
	# Direct applier calls clamp and ignore malformed input safely.
	AudioSettingsApplier.apply_bus_volume(AudioSettingsApplier.BUS_SFX, 999)
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_SFX), 100)
	AudioSettingsApplier.apply_values({"master_volume": "bad", "music_volume": 0})
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_MASTER), 100, "bad entry ignored")
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_MUSIC), 0, "valid entry applied")
	AudioSettingsApplier.reset_buses()
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_MUSIC), 100, "reset_buses restores")
