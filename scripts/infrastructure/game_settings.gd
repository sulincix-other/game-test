class_name GameSettings
extends RefCounted
## Persistent, validated user settings for Bannerfall (static API).
##
## Settings are stored in a small ConfigFile at [constant SETTINGS_PATH] and
## applied live: display/vsync through [method apply_to_engine] (skipped on the
## headless display server), camera multipliers read by [RtsCameraController]
## HUD/startup visibility read by [SkirmishHud] / [SkirmishMatch], and audio
## volumes applied to Master/Music/SFX buses by [AudioSettingsApplier].
## Key rebinding is not implemented yet.

const SETTINGS_PATH: String = "user://settings.cfg"
const SECTION: String = "settings"

const WINDOW_MODE_WINDOWED: int = 0
const WINDOW_MODE_FULLSCREEN: int = 1

const DEFAULT_VALUES: Dictionary = {
	&"window_mode": 0,
	&"vsync_enabled": true,
	&"camera_pan_speed": 1.0,
	&"camera_edge_pan": true,
	&"camera_zoom_speed": 1.0,
	&"camera_rotate_speed": 1.0,
	&"show_controls_in_match": false,
	&"start_hud_visible": true,
	&"auto_attack_enabled": true,
	&"fog_of_war_enabled": true,
	&"fog_start_explored": false,
	&"starting_age_id": "age.outpost",
	&"master_volume": 100,
	&"music_volume": 100,
	&"sfx_volume": 100,
}

const KEYS: Array[StringName] = [
	&"window_mode",
	&"vsync_enabled",
	&"camera_pan_speed",
	&"camera_edge_pan",
	&"camera_zoom_speed",
	&"camera_rotate_speed",
	&"show_controls_in_match",
	&"start_hud_visible",
	&"auto_attack_enabled",
	&"fog_of_war_enabled",
	&"fog_start_explored",
	&"starting_age_id",
	&"master_volume",
	&"music_volume",
	&"sfx_volume",
]

const MATCH_OPTION_KEYS: Array[StringName] = [
	&"auto_attack_enabled",
	&"fog_of_war_enabled",
	&"fog_start_explored",
	&"starting_age_id",
]

## Persisted setup-only "Starting Age" rule: one of [constant STARTING_AGE_IDS]
## stored as its String id ("age.outpost" by default). It lives in KEYS /
## DEFAULT_VALUES / MATCH_OPTION_KEYS so the Settings overlay reset/edit paths
## keep skipping it, but it is an id choice rather than a boolean toggle.
const STARTING_AGE_KEY: StringName = &"starting_age_id"
const STARTING_AGE_DEFAULT_ID: StringName = &"age.outpost"
const STARTING_AGE_IDS: Array[StringName] = [
	&"age.outpost", &"age.feudal", &"age.castle", &"age.imperial",
]
const STARTING_AGE_LABELS: Dictionary = {
	&"age.outpost": "Outpost Age",
	&"age.feudal": "Feudal Age",
	&"age.castle": "Castle Age",
	&"age.imperial": "Imperial Age",
}

## Non-persisted territory/match-clock rule defaults (P0-04). These are never
## written to settings.cfg and never appear in KEYS/DEFAULT_VALUES/get_snapshot,
## so the 15 persisted keys stay untouched. Pass them to SkirmishWorld via
## configure(..., options) to activate territory control.
const TERRITORY_MATCH_OPTIONS: Dictionary = {
	"territory_enabled": true,
	"match_time_limit_seconds": 900,
	"score_target": 600,
}

## Non-persisted combat-tactics option defaults (P1-01). Morale/rout stays off
## unless a caller explicitly opts in, keeping legacy damage/balance behavior.
## Never persisted: not in KEYS, DEFAULT_VALUES or get_snapshot().
const COMBAT_TACTICS_MATCH_OPTIONS: Dictionary = {
	"combat_morale_enabled": false,
}

const VOLUME_KEYS: Array[StringName] = [
	&"master_volume",
	&"music_volume",
	&"sfx_volume",
]

const CAMERA_RANGE_MIN: float = 0.5
const CAMERA_RANGE_MAX: float = 2.0
const VOLUME_MIN: int = 0
const VOLUME_MAX: int = 100

static var _values: Dictionary = {}
static var _bootstrapped: bool = false
static var _save_path_override: String = ""


## Path used by automatic saves (SETTINGS_PATH unless a test override is set).
static func get_save_path() -> String:
	return _save_path_override if not _save_path_override.is_empty() else SETTINGS_PATH


## Routes automatic saves to [param path] (test hook). Pass "" to restore.
static func set_save_path_override(path: String) -> void:
	_save_path_override = path


## Loads settings once at application startup (main menu); tests that want a
## fresh read can call [method load_settings] directly at any time.
static func ensure_loaded(path: String = SETTINGS_PATH) -> void:
	if _bootstrapped:
		return
	_bootstrapped = true
	load_settings(path)


## Loads settings from [param path]. Missing files or invalid entries fall back
## to [constant DEFAULT_VALUES]. Applies the loaded values to the engine.
static func load_settings(path: String = SETTINGS_PATH) -> bool:
	_values = DEFAULT_VALUES.duplicate(true)
	var config := ConfigFile.new()
	var error: Error = config.load(path)
	if error == OK:
		for key: StringName in KEYS:
			if config.has_section_key(SECTION, String(key)):
				_values[key] = _sanitize(key, config.get_value(SECTION, String(key)))
	elif error != ERR_FILE_NOT_FOUND:
		push_warning("GameSettings: could not read '%s' (error %d); using defaults." % [path, int(error)])
	apply_to_engine()
	return error == OK or error == ERR_FILE_NOT_FOUND


## Writes the current values to [param path]. Returns true on success.
static func save_settings(path: String = SETTINGS_PATH) -> bool:
	_ensure_defaults()
	var config := ConfigFile.new()
	for key: StringName in KEYS:
		config.set_value(SECTION, String(key), _values[key])
	var error: Error = config.save(path)
	if error != OK:
		push_warning("GameSettings: could not save '%s' (error %d)." % [path, int(error)])
		return false
	return true


## Restores every setting to its default, saves it and applies it.
static func reset_defaults(path: String = SETTINGS_PATH) -> void:
	_values = DEFAULT_VALUES.duplicate(true)
	save_settings(path)
	apply_to_engine()


## Validates, clamps and stores a single setting. Unknown keys return false.
static func set_value(key: StringName, value: Variant) -> bool:
	if not DEFAULT_VALUES.has(key):
		return false
	_ensure_defaults()
	_values[key] = _sanitize(key, value)
	return true


## Returns the current (validated) value for [param key], or null if unknown.
static func get_value(key: StringName) -> Variant:
	_ensure_defaults()
	return _values.get(key, null)


## Returns a shallow copy of every current setting value.
static func get_snapshot() -> Dictionary:
	_ensure_defaults()
	return _values.duplicate(true)


## Setup-only match rules consumed by the skirmish wiring. Returns the
## validated setup dictionary: the three legacy booleans plus the validated
## starting age id String ("starting_age_id", see [method get_starting_age_id]
## and docs/integration/starting_age.md); pass [param include_territory] = true
## to append the non-persisted territory keys and [param include_combat] = true
## to append the non-persisted combat-tactics keys.
static func get_match_options(include_territory: bool = false, include_combat: bool = false) -> Dictionary:
	_ensure_defaults()
	var options: Dictionary = {
		"auto_attack_enabled": bool(_values.get(&"auto_attack_enabled", true)),
		"fog_of_war_enabled": bool(_values.get(&"fog_of_war_enabled", true)),
		"fog_start_explored": bool(_values.get(&"fog_start_explored", false)),
		"starting_age_id": String(get_starting_age_id()),
	}
	if include_territory:
		var territory: Dictionary = get_territory_match_options()
		for key: Variant in territory.keys():
			options[key] = territory[key]
	if include_combat:
		var combat: Dictionary = get_combat_tactics_match_options()
		for key: Variant in combat.keys():
			options[key] = combat[key]
	return options


## Non-persisted territory rule keys for SkirmishWorld.configure(options):
## {territory_enabled: true, match_time_limit_seconds: 900, score_target: 600}.
static func get_territory_match_options() -> Dictionary:
	return TERRITORY_MATCH_OPTIONS.duplicate(true)


## Non-persisted combat-tactics option keys for SkirmishWorld.configure(options):
## {combat_morale_enabled: false}. Legacy callers keep morale off unless opted in.
static func get_combat_tactics_match_options() -> Dictionary:
	return COMBAT_TACTICS_MATCH_OPTIONS.duplicate(true)


## Current validated starting age id (always one of [constant STARTING_AGE_IDS];
## Outpost Age by default).
static func get_starting_age_id() -> StringName:
	_ensure_defaults()
	return normalize_starting_age_id(_values.get(STARTING_AGE_KEY, "age.outpost"))


## Normalizes [param value] (String or StringName naming a valid age) to a
## [constant STARTING_AGE_IDS] id; anything else falls back to Outpost Age.
static func normalize_starting_age_id(value: Variant) -> StringName:
	if typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME:
		var age_id: StringName = StringName(String(value))
		if STARTING_AGE_IDS.has(age_id):
			return age_id
	return STARTING_AGE_DEFAULT_ID


## True when [param value] is a String/StringName naming a valid starting age.
static func is_valid_starting_age_id(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING and typeof(value) != TYPE_STRING_NAME:
		return false
	return STARTING_AGE_IDS.has(StringName(String(value)))


## Display label for a starting-age id (unknown/empty ids show Outpost Age).
static func get_starting_age_label(value: Variant = &"") -> String:
	return String(STARTING_AGE_LABELS.get(normalize_starting_age_id(value), "Outpost Age"))


## True when [param key] is the persisted starting-age setup rule.
static func is_starting_age_key(key: StringName) -> bool:
	return key == STARTING_AGE_KEY


## Applies display-only settings to the engine. Safe no-op on headless servers
## and during automated tests.
static func apply_to_engine() -> void:
	_ensure_defaults()
	AudioSettingsApplier.apply_values(_values)
	if DisplayServer.get_name() == "headless":
		return
	var fullscreen: bool = int(_values.get(&"window_mode", WINDOW_MODE_WINDOWED)) == WINDOW_MODE_FULLSCREEN
	var target_mode: DisplayServer.WindowMode = (
		DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	)
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)
	var vsync_mode: DisplayServer.VSyncMode = (
		DisplayServer.VSYNC_ENABLED if bool(_values.get(&"vsync_enabled", true)) else DisplayServer.VSYNC_DISABLED
	)
	if DisplayServer.window_get_vsync_mode() != vsync_mode:
		DisplayServer.window_set_vsync_mode(vsync_mode)


## True when [param key] is one of the float camera multipliers.
static func is_slider_key(key: StringName) -> bool:
	return key == &"camera_pan_speed" or key == &"camera_zoom_speed" or key == &"camera_rotate_speed"


## True when [param key] is one of the 0..100 volume sliders.
static func is_volume_key(key: StringName) -> bool:
	return VOLUME_KEYS.has(key)


## True when [param key] is one of the boolean toggle settings.
static func is_toggle_key(key: StringName) -> bool:
	return (
		key == &"vsync_enabled" or key == &"camera_edge_pan"
		or key == &"show_controls_in_match" or key == &"start_hud_visible"
		or (MATCH_OPTION_KEYS.has(key) and key != STARTING_AGE_KEY)
	)


static func _ensure_defaults() -> void:
	if _values.is_empty():
		_values = DEFAULT_VALUES.duplicate(true)


static func _sanitize(key: StringName, value: Variant) -> Variant:
	var fallback: Variant = DEFAULT_VALUES[key]
	match key:
		&"window_mode":
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				var mode_float: float = float(value)
				var mode: int = int(value)
				if is_finite(mode_float) and is_equal_approx(mode_float, float(mode)) and (
					mode == WINDOW_MODE_WINDOWED or mode == WINDOW_MODE_FULLSCREEN
				):
					return mode
			return fallback
		&"camera_pan_speed", &"camera_zoom_speed", &"camera_rotate_speed":
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				var numeric: float = float(value)
				if is_finite(numeric):
					return clampf(numeric, CAMERA_RANGE_MIN, CAMERA_RANGE_MAX)
			return fallback
		&"master_volume", &"music_volume", &"sfx_volume":
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				var volume_float: float = float(value)
				if is_finite(volume_float):
					return clampi(int(roundf(volume_float)), VOLUME_MIN, VOLUME_MAX)
			return fallback
		&"starting_age_id":
			return String(normalize_starting_age_id(value))
		_:
			if typeof(value) == TYPE_BOOL:
				return value
			return fallback
