extends "res://tests/framework/test_case.gd"
## Unit tests for the persisted/selectable Starting Resources multiplier
## (0x / 0.5x / 1x / 5x / 50x / 500x; Standard 1x = legacy defaults).

const KEY: StringName = &"starting_resources_multiplier"
const TEST_CFG: String = "user://test_starting_resources.cfg"


func before_each() -> void:
	GameSettings.set_save_path_override("")
	GameSettings.reset_defaults(TEST_CFG)
	MatchSetupState.reset()


func after_each() -> void:
	GameSettings.set_save_path_override("")
	GameSettings.reset_defaults(TEST_CFG)
	MatchSetupState.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))


func test_constants_defaults_and_match_options() -> void:
	assert_eq(GameSettings.STARTING_RESOURCES_MULTIPLIERS, [0.0, 0.5, 1.0, 5.0, 50.0, 500.0] as Array[float])
	assert_eq(GameSettings.STARTING_RESOURCES_LABELS.size(), 6)
	assert_eq(GameSettings.STARTING_RESOURCES_NAMES.size(), 6)
	var unique_labels: Dictionary = {}
	var unique_names: Dictionary = {}
	for index: int in range(6):
		unique_labels[GameSettings.STARTING_RESOURCES_LABELS[index]] = true
		unique_names[GameSettings.STARTING_RESOURCES_NAMES[index]] = true
		assert_eq(GameSettings.get_starting_resources_choice_index(
			GameSettings.STARTING_RESOURCES_MULTIPLIERS[index]), index, "choice index matches order")
		assert_almost_eq(GameSettings.get_starting_resources_multiplier_at_index(index),
			GameSettings.STARTING_RESOURCES_MULTIPLIERS[index], 0.000001, "index lookup")
	assert_eq(unique_labels.size(), 6, "six distinct labels")
	assert_eq(unique_names.size(), 6, "six distinct names")
	assert_eq(GameSettings.get_starting_resources_label(0.0), "0x (None)")
	assert_eq(GameSettings.get_starting_resources_label(0.5), "0.5x (Low)")
	assert_eq(GameSettings.get_starting_resources_label(1.0), "1x (Standard)")
	assert_eq(GameSettings.get_starting_resources_label(5.0), "5x (High)")
	assert_eq(GameSettings.get_starting_resources_label(50.0), "50x (Extreme)")
	assert_eq(GameSettings.get_starting_resources_label(500.0), "500x (Maximum)")
	assert_almost_eq(GameSettings.DEFAULT_VALUES[KEY], 1.0, 0.000001, "default 1x")
	assert_true(GameSettings.KEYS.has(KEY), "persisted in KEYS")
	assert_true(GameSettings.DEFAULT_VALUES.has(KEY), "present in DEFAULT_VALUES")
	assert_true(GameSettings.MATCH_OPTION_KEYS.has(KEY), "setup match option key")
	assert_true(GameSettings.is_starting_resources_key(KEY), "key helper")
	assert_false(GameSettings.is_toggle_key(KEY), "multiplier is not a bool toggle")
	assert_false(GameSettings.is_choice_key(KEY), "multiplier is not an int enum")
	assert_almost_eq(GameSettings.get_starting_resources_multiplier(), 1.0, 0.000001)
	assert_eq(GameSettings.get_starting_resources_label(), "1x (Standard)", "default label")
	assert_eq(GameSettings.get_starting_resources_name(), &"standard", "default stable name")
	var options: Dictionary = GameSettings.get_match_options()
	assert_true(options.has(KEY), "get_match_options includes multiplier")
	assert_almost_eq(float(options[KEY]), 1.0, 0.000001)
	for value: float in GameSettings.STARTING_RESOURCES_MULTIPLIERS:
		assert_true(GameSettings.set_value(KEY, value), "set %s" % str(value))
		assert_almost_eq(GameSettings.get_starting_resources_multiplier(), value, 0.000001)
		assert_almost_eq(float(GameSettings.get_match_options()[KEY]), value, 0.000001)
		assert_almost_eq(GameSettings.get_snapshot()[KEY], value, 0.000001)


func test_normalization_and_validation_matrix() -> void:
	for pair: Array in [
		[0, 0.0], [0.0, 0.0], [0.5, 0.5], [1, 1.0], [5, 5.0], [50.0, 50.0], [500, 500.0],
		["0", 0.0], ["0x", 0.0], ["0.5x", 0.5], ["1x", 1.0], ["5", 5.0], ["50×", 50.0],
		["500x", 500.0], ["Standard", 1.0], ["low", 0.5], ["extreme", 50.0], ["maximum", 500.0],
	]:
		assert_almost_eq(GameSettings.normalize_starting_resources_multiplier(pair[0]), pair[1], 0.000001,
			"normalize %s" % str(pair[0]))
	for bad: Variant in [-1, -0.5, 2, 3.5, 0.25, 501, NAN, INF, -INF, true, false, null, [], {},
		"", "abc", "2x", "5.5x", "-5"]:
		assert_almost_eq(GameSettings.normalize_starting_resources_multiplier(bad), 1.0, 0.000001,
			"invalid %s falls back to 1x" % str(bad))
		assert_false(GameSettings.is_valid_starting_resources_multiplier(bad),
			"invalid %s rejected" % str(bad))
	for good: Variant in [0, 0.0, 0.5, 1, 1.0, 5, 5.0, 50, 50.0, 500, 500.0]:
		assert_true(GameSettings.is_valid_starting_resources_multiplier(good), "valid %s" % str(good))
	assert_false(GameSettings.is_valid_starting_resources_multiplier("5"), "wire validation rejects strings")
	for index: int in range(6):
		var value: float = GameSettings.STARTING_RESOURCES_MULTIPLIERS[index]
		assert_eq(GameSettings.get_starting_resources_choice_index(value), index)
		assert_eq(GameSettings.get_starting_resources_name(value), GameSettings.STARTING_RESOURCES_NAMES[index])
	assert_eq(GameSettings.get_starting_resources_choice_index(3.5), 2, "unknown index maps to Standard")
	assert_almost_eq(GameSettings.get_starting_resources_multiplier_at_index(-4), 0.0, 0.000001)
	assert_almost_eq(GameSettings.get_starting_resources_multiplier_at_index(99), 500.0, 0.000001)


func test_persist_save_load_reset_and_legacy_configs() -> void:
	assert_true(GameSettings.load_settings(TEST_CFG), "missing file loads defaults")
	assert_almost_eq(GameSettings.get_starting_resources_multiplier(), 1.0, 0.000001, "missing file = 1x")
	# Legacy config without the new key keeps old settings and defaults to 1x.
	var legacy := ConfigFile.new()
	legacy.set_value(GameSettings.SECTION, "auto_attack_enabled", false)
	legacy.set_value(GameSettings.SECTION, "fog_of_war_enabled", false)
	assert_eq(legacy.save(TEST_CFG), OK)
	assert_true(GameSettings.load_settings(TEST_CFG))
	assert_almost_eq(GameSettings.get_starting_resources_multiplier(), 1.0, 0.000001, "legacy config defaults 1x")
	assert_false(bool(GameSettings.get_value(&"auto_attack_enabled")), "legacy values preserved")
	# Corrupt/unknown saved multiplier falls back to 1x.
	for corrupt: Variant in ["banana", 3.5, -5, NAN]:
		var bad := ConfigFile.new()
		bad.set_value(GameSettings.SECTION, String(KEY), corrupt)
		assert_eq(bad.save(TEST_CFG), OK)
		assert_true(GameSettings.load_settings(TEST_CFG))
		assert_almost_eq(GameSettings.get_starting_resources_multiplier(), 1.0, 0.000001, "corrupt %s -> 1x" % str(corrupt))
	# Roundtrip every allowed choice through save/load.
	for value: float in GameSettings.STARTING_RESOURCES_MULTIPLIERS:
		GameSettings.set_save_path_override(TEST_CFG)
		assert_true(GameSettings.set_value(KEY, value))
		assert_true(GameSettings.save_settings(TEST_CFG))
		var stored := ConfigFile.new()
		assert_eq(stored.load(TEST_CFG), OK)
		assert_almost_eq(float(stored.get_value(GameSettings.SECTION, String(KEY), -1.0)), value, 0.000001)
		assert_true(GameSettings.load_settings(TEST_CFG))
		assert_almost_eq(GameSettings.get_starting_resources_multiplier(), value, 0.000001, "roundtrip %s" % str(value))
	GameSettings.set_save_path_override(TEST_CFG)
	GameSettings.set_value(KEY, 500.0)
	GameSettings.reset_defaults(TEST_CFG)
	assert_almost_eq(GameSettings.get_starting_resources_multiplier(), 1.0, 0.000001, "reset restores 1x")
	var after_reset := ConfigFile.new()
	assert_eq(after_reset.load(TEST_CFG), OK)
	assert_almost_eq(float(after_reset.get_value(GameSettings.SECTION, String(KEY), -1.0)), 1.0, 0.000001)


func test_match_setup_state_sanitize_snapshot_and_plan() -> void:
	assert_almost_eq(float(MatchSetupState.OPTION_DEFAULTS[String(KEY)]), 1.0, 0.000001)
	assert_true(MatchSetupState.OPTION_KEYS.has(KEY))
	var defaults: Dictionary = MatchSetupState.sanitize_options({})
	assert_eq(defaults.size(), MatchSetupState.OPTION_KEYS.size())
	assert_almost_eq(float(defaults[String(KEY)]), 1.0, 0.000001, "missing defaults 1x")
	for value: Variant in [0, 0.0, 0.5, 1, 1.0, 5, 5.0, 50, 50.0, 500, 500.0]:
		var clean: Dictionary = MatchSetupState.sanitize_options({String(KEY): value, "extra": 7})
		assert_almost_eq(float(clean[String(KEY)]), float(value), 0.000001, "accept %s" % str(value))
		assert_false(clean.has("extra"), "extra keys dropped")
	for bad: Variant in [-1, 2, 3.5, 0.25, 501, NAN, INF, -INF, true, false, null, [], {},
		"5", "5x", "standard"]:
		var clean: Dictionary = MatchSetupState.sanitize_options({String(KEY): bad})
		assert_almost_eq(float(clean[String(KEY)]), 1.0, 0.000001, "invalid %s -> 1x" % str(bad))
	# StringName key form also accepted.
	var symbol_clean: Dictionary = MatchSetupState.sanitize_options({KEY: 50})
	assert_almost_eq(float(symbol_clean[String(KEY)]), 50.0, 0.000001, "StringName option key")
	# Planner carries the sanitized multiplier.
	var plan: Dictionary = MatchSetupState.resolve_match_plan(&"duel", 123, {String(KEY): 0.0})
	assert_almost_eq(float((plan["options"] as Dictionary)[String(KEY)]), 0.0, 0.000001, "plan 0x")
	var default_plan: Dictionary = MatchSetupState.resolve_match_plan(&"duel", 123, {})
	assert_almost_eq(float((default_plan["options"] as Dictionary)[String(KEY)]), 1.0, 0.000001, "plan default 1x")
	# configure snapshots explicit options and freezes them against later edits.
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 77, &"duel", {String(KEY): 5.0})
	assert_almost_eq(float(MatchSetupState.get_match_options_snapshot()[String(KEY)]), 5.0, 0.000001)
	assert_almost_eq(float((MatchSetupState.resolve_and_store(77)["options"] as Dictionary)[String(KEY)]), 5.0, 0.000001)
	GameSettings.set_value(KEY, 500.0)
	assert_almost_eq(float(MatchSetupState.get_match_options_snapshot()[String(KEY)]), 5.0, 0.000001, "snapshot frozen")
	MatchSetupState.reset()
	# Empty configure options snapshot current GameSettings.
	GameSettings.set_value(KEY, 0.5)
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 78, &"duel", {})
	var consumed: Dictionary = MatchSetupState.consume()
	assert_almost_eq(float((consumed["options"] as Dictionary)[String(KEY)]), 0.5, 0.000001, "configure from settings")
	GameSettings.set_value(KEY, 50.0)
	var restart: Dictionary = MatchSetupState.consume()
	assert_almost_eq(float((restart["options"] as Dictionary)[String(KEY)]), 0.5, 0.000001, "consume keeps snapshot")


func test_network_room_settings_sanitizers_and_summary() -> void:
	assert_almost_eq(float(RoomRosterSupport.OPTION_DEFAULTS["starting_resources_multiplier"]), 1.0, 0.000001)
	assert_true(RoomRosterSupport.OPTION_SETTING_KEYS.has("starting_resources_multiplier"))
	assert_almost_eq(float(RoomRosterSupport.public_match_options({})["starting_resources_multiplier"]), 1.0, 0.000001)
	var legacy_room: Dictionary = {"match_options": {"starting_age_id": "age.feudal", "starting_resources_multiplier": 3.5}}
	assert_almost_eq(float(RoomRosterSupport.public_match_options(legacy_room)["starting_resources_multiplier"]), 1.0, 0.000001, "unknown stored -> 1x")
	for value: Variant in [0, 0.0, 0.5, 1, 5, 5.0, 50, 50.0, 500, 500.0]:
		var patch: Dictionary = RoomRosterSupport.sanitize_option_patch({"starting_resources_multiplier": value})
		assert_true(bool(patch.get("ok", false)), "accept %s" % str(value))
		assert_almost_eq(float((patch["options"] as Dictionary)["starting_resources_multiplier"]), float(value), 0.000001)
		var room: Dictionary = {"match_options": {"starting_resources_multiplier": value}}
		assert_almost_eq(float(RoomRosterSupport.public_match_options(room)["starting_resources_multiplier"]), float(value), 0.000001)
	for bad: Variant in [-1, 2, 3.5, 0.25, 501, NAN, INF, -INF, "5", "5x", true, null, []]:
		assert_false(bool(RoomRosterSupport.sanitize_option_patch({"starting_resources_multiplier": bad}).get("ok", true)),
			"room patch rejects %s" % str(bad))
		var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_settings({"starting_resources_multiplier": bad})
		assert_true(safe.is_empty(), "bridge rejects %s" % str(bad))
	var wire: Dictionary = SkirmishBridgeSanitizer.sanitize_settings({"starting_resources_multiplier": 50})
	assert_almost_eq(float(wire["starting_resources_multiplier"]), 50.0, 0.000001, "bridge accepts int 50")
	# apply_settings + build_summary through a real roster.
	var room_state: Dictionary = {
		"room_id": "room-1", "name": "Room", "state": &"waiting", "host_peer_id": 1,
		"roster": RoomRosterSupport.create_initial_roster(1, "Host"), "players": [],
	}
	var applied: Dictionary = RoomRosterSupport.apply_settings(room_state, 8, {"starting_resources_multiplier": 500.0})
	assert_true(bool(applied.get("ok", false)), "apply_settings accepts 500x")
	assert_almost_eq(float(RoomRosterSupport.public_match_options(room_state)["starting_resources_multiplier"]), 500.0, 0.000001)
	var rejected: Dictionary = RoomRosterSupport.apply_settings(room_state, 8, {"starting_resources_multiplier": 7})
	assert_false(bool(rejected.get("ok", false)), "apply_settings rejects 7x")
	assert_eq(StringName(rejected.get("error", &"")), RoomRosterSupport.ERROR_INVALID_SETTINGS)
	assert_almost_eq(float(RoomRosterSupport.public_match_options(room_state)["starting_resources_multiplier"]), 500.0, 0.000001, "atomic rejection")
	assert_almost_eq(float(RoomRosterSupport.build_summary(room_state)["starting_resources_multiplier"]), 500.0, 0.000001)
	var summary: Dictionary = SkirmishBridgeSanitizer.sanitize_room_summary({"room_id": "room-1", "starting_resources_multiplier": 7})
	assert_almost_eq(float(summary["starting_resources_multiplier"]), 1.0, 0.000001, "summary invalid -> 1x")
	var summary_ok: Dictionary = SkirmishBridgeSanitizer.sanitize_room_summary({"room_id": "room-1", "starting_resources_multiplier": 5})
	assert_almost_eq(float(summary_ok["starting_resources_multiplier"]), 5.0, 0.000001)
	# Client context validation (legacy payloads without key stay valid).
	assert_true(SkirmishClientContext.is_valid_match_options({"fog_of_war_enabled": true}), "legacy options valid")
	for value: Variant in [0, 0.0, 0.5, 1, 5, 5.0, 50, 50.0, 500, 500.0]:
		assert_true(SkirmishClientContext.is_valid_match_options({"starting_resources_multiplier": value}), "client accepts %s" % str(value))
	for bad: Variant in [-1, 2, 3.5, 0.25, 501, NAN, INF, -INF, "5", "5x", true, null]:
		assert_false(SkirmishClientContext.is_valid_match_options({"starting_resources_multiplier": bad}), "client rejects %s" % str(bad))
	# Lobby model extended settings plumbing.
	assert_true(LobbyRosterModel.EXTENDED_SETTINGS_KEYS.has("starting_resources_multiplier"))
	assert_eq(LobbyRosterModel.starting_resources_options().size(), 6)
	var supported_room: Dictionary = {"match_options": {"starting_resources_multiplier": 1.0}}
	var req: Dictionary = LobbyRosterModel.build_settings_request(
		supported_room, &"starting_resources", {"starting_resources_multiplier": 5.0}
	)
	assert_true(bool(req["ok"]), "lobby request ok")
	assert_almost_eq(float((req["patch"] as Dictionary)["starting_resources_multiplier"]), 5.0, 0.000001)
	var bad_req: Dictionary = LobbyRosterModel.build_settings_request(
		supported_room, &"starting_resources", {"starting_resources_multiplier": 3.0}
	)
	assert_false(bool(bad_req["ok"]), "lobby rejects invalid multiplier")
	var unsupported_req: Dictionary = LobbyRosterModel.build_settings_request(
		{"match_options": {}}, &"starting_resources", {"starting_resources_multiplier": 5.0}
	)
	assert_true(bool(unsupported_req["ok"]))
	assert_true((unsupported_req["patch"] as Dictionary).is_empty())
	assert_true((unsupported_req["unsupported"] as Array).has("starting_resources_multiplier"))


func test_scaling_math_rounding_and_clamp() -> void:
	assert_eq(SkirmishWorld.MAX_STARTING_RESOURCE_AMOUNT, 2000000000)
	assert_eq(SkirmishWorld.scale_starting_resource_amount(200, 0.0), 0, "0x always zero")
	assert_eq(SkirmishWorld.scale_starting_resource_amount(230, 0.0), 0, "0x zero even with nation bonus")
	assert_eq(SkirmishWorld.scale_starting_resource_amount(200, 0.5), 100)
	assert_eq(SkirmishWorld.scale_starting_resource_amount(100, 0.5), 50)
	assert_eq(SkirmishWorld.scale_starting_resource_amount(50, 0.5), 25)
	assert_eq(SkirmishWorld.scale_starting_resource_amount(25, 0.5), 13, "12.5 rounds half away from zero")
	assert_eq(SkirmishWorld.scale_starting_resource_amount(101, 0.5), 51, "50.5 rounds half away from zero")
	assert_eq(SkirmishWorld.scale_starting_resource_amount(230, 1.0), 230, "1x exact")
	assert_eq(SkirmishWorld.scale_starting_resource_amount(210, 5.0), 1050)
	assert_eq(SkirmishWorld.scale_starting_resource_amount(210, 50.0), 10500)
	assert_eq(SkirmishWorld.scale_starting_resource_amount(210, 500.0), 105000)
	assert_eq(SkirmishWorld.scale_starting_resource_amount(2000000000, 500.0), 2000000000, "clamped safe int")
	assert_eq(SkirmishWorld.scale_starting_resource_amount(-50, 5.0), 0, "negative base clamped to 0")
	assert_eq(SkirmishWorld.scale_starting_resource_amount(200, 3.0), 200, "unknown multiplier normalizes to 1x")
	assert_eq(SkirmishWorld.scale_starting_resource_amount(200, NAN), 200, "NaN multiplier normalizes to 1x")
