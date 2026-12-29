class_name GameSettings
extends RefCounted
## Persistent, validated user settings for Wars of Zurna (static API).
##
## Settings are stored in a small ConfigFile at [constant SETTINGS_PATH] and
## applied live: display/vsync through [method apply_to_engine] (skipped on the
## headless display server), camera multipliers read by [RtsCameraController]
## HUD/startup visibility read by [SkirmishHud] / [SkirmishMatch], and audio
## volumes applied to Master/Music/SFX buses by [AudioSettingsApplier].
## Accessibility keys (UI scale, text size, colorblind palette, reduced motion,
## toast duration, tooltip delay) are documented in
## docs/integration/accessibility_settings.md. Key rebinding lives in the
## separate [KeyBindingService] (user://keybinds.cfg) and is bootstrapped from
## [method ensure_loaded] so boot paths need no extra wiring.

const SETTINGS_PATH: String = "user://settings.cfg"
const SECTION: String = "settings"

const WINDOW_MODE_WINDOWED: int = 0
const WINDOW_MODE_FULLSCREEN: int = 1

const DEFAULT_VALUES: Dictionary = {
	&"window_mode": 0,
	&"vsync_enabled": true,
	&"graphics_quality": 1,
	&"camera_pan_speed": 1.0,
	&"camera_edge_pan": true,
	&"camera_zoom_speed": 1.0,
	&"show_controls_in_match": false,
	&"start_hud_visible": true,
	&"auto_attack_enabled": true,
	&"fog_of_war_enabled": true,
	&"fog_start_explored": false,
	&"starting_age_id": "age.outpost",
	&"starting_resources_multiplier": 1.0,
	&"master_volume": 100,
	&"music_volume": 100,
	&"sfx_volume": 100,
	&"ui_scale": 1.0,
	&"text_size": 1,
	&"colorblind_mode": 0,
	&"reduced_motion": false,
	&"hud_toast_seconds": 4.0,
	&"tooltip_delay_seconds": 0.35,
}

const KEYS: Array[StringName] = [
	&"window_mode",
	&"vsync_enabled",
	&"graphics_quality",
	&"camera_pan_speed",
	&"camera_edge_pan",
	&"camera_zoom_speed",
	&"show_controls_in_match",
	&"start_hud_visible",
	&"auto_attack_enabled",
	&"fog_of_war_enabled",
	&"fog_start_explored",
	&"starting_age_id",
	&"starting_resources_multiplier",
	&"master_volume",
	&"music_volume",
	&"sfx_volume",
	&"ui_scale",
	&"text_size",
	&"colorblind_mode",
	&"reduced_motion",
	&"hud_toast_seconds",
	&"tooltip_delay_seconds",
]

const MATCH_OPTION_KEYS: Array[StringName] = [
	&"auto_attack_enabled",
	&"fog_of_war_enabled",
	&"fog_start_explored",
	&"starting_age_id",
	&"starting_resources_multiplier",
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

## Persisted setup-only "Starting Resources" rule: multiplies each player's
## total starting grant (wood/stone/gold/food, base + nation bonus). Stored as
## one of [constant STARTING_RESOURCES_MULTIPLIERS] (1.0 = Standard, the legacy
## balance). Lives in KEYS / DEFAULT_VALUES / MATCH_OPTION_KEYS like Starting
## Age; unknown/missing values fall back to 1.0x.
const STARTING_RESOURCES_KEY: StringName = &"starting_resources_multiplier"
const STARTING_RESOURCES_DEFAULT_MULTIPLIER: float = 1.0
const STARTING_RESOURCES_MULTIPLIERS: Array[float] = [0.0, 0.5, 1.0, 5.0, 50.0, 500.0]
const STARTING_RESOURCES_NAMES: Array[StringName] = [
	&"none", &"low", &"standard", &"high", &"extreme", &"maximum",
]
const STARTING_RESOURCES_LABELS: Array[String] = [
	"0x (None)", "0.5x (Low)", "1x (Standard)", "5x (High)", "50x (Extreme)", "500x (Maximum)",
]
const STARTING_RESOURCES_EPSILON: float = 0.000001

## Non-persisted territory rule defaults (P0-04). These are never written to
## settings.cfg and never appear in KEYS/DEFAULT_VALUES/get_snapshot, so the
## persisted keys stay untouched. Pass them to SkirmishWorld via
## configure(..., options) to activate territory control. Matches are unlimited:
## match_time_limit_seconds stays as a tolerated compatibility key whose value
## is always 0 (no match clock).
const TERRITORY_MATCH_OPTIONS: Dictionary = {
	"territory_enabled": true,
	"match_time_limit_seconds": 0,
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

## Graphics quality preset (GPU/CPU relief). 0 Low, 1 Medium (default), 2 High.
## Applied live by [GraphicsSettingsApplier] (viewport MSAA/scaling, shadow atlas,
## active WorldEnvironment glow/fog and DirectionalLight3D shadow reach).
const GRAPHICS_QUALITY_LOW: int = 0
const GRAPHICS_QUALITY_MEDIUM: int = 1
const GRAPHICS_QUALITY_HIGH: int = 2
const GRAPHICS_QUALITY_MIN: int = GRAPHICS_QUALITY_LOW
const GRAPHICS_QUALITY_MAX: int = GRAPHICS_QUALITY_HIGH
const GRAPHICS_QUALITY_DEFAULT: int = GRAPHICS_QUALITY_MEDIUM
const GRAPHICS_QUALITY_WEB_DEFAULT: int = GRAPHICS_QUALITY_LOW
const GRAPHICS_QUALITY_NAMES: Array[StringName] = [&"low", &"medium", &"high"]
const GRAPHICS_QUALITY_LABELS: Array[String] = ["Low", "Medium", "High"]

const CAMERA_RANGE_MIN: float = 0.5
const CAMERA_RANGE_MAX: float = 2.0
const VOLUME_MIN: int = 0
const VOLUME_MAX: int = 100

## Accessibility settings (docs/integration/accessibility_settings.md).
## ui_scale is applied through Window.content_scale_factor (0.8..1.3, snapped
## to 0.05); text_size is an enum scaled through WarsOfZurnaTheme.
const UI_SCALE_MIN: float = 0.8
const UI_SCALE_MAX: float = 1.3
const UI_SCALE_STEP: float = 0.05
const UI_SCALE_DEFAULT: float = 1.0

const TEXT_SIZE_SMALL: int = 0
const TEXT_SIZE_NORMAL: int = 1
const TEXT_SIZE_LARGE: int = 2
const TEXT_SIZE_MIN: int = TEXT_SIZE_SMALL
const TEXT_SIZE_MAX: int = TEXT_SIZE_LARGE
const TEXT_SIZE_DEFAULT: int = TEXT_SIZE_NORMAL
const TEXT_SIZE_NAMES: Array[StringName] = [&"small", &"normal", &"large"]
const TEXT_SIZE_LABELS: Array[String] = ["Small", "Normal", "Large"]
const TEXT_SIZE_SCALES: Dictionary = {
	TEXT_SIZE_SMALL: 0.9,
	TEXT_SIZE_NORMAL: 1.0,
	TEXT_SIZE_LARGE: 1.15,
}

const COLORBLIND_OFF: int = 0
const COLORBLIND_DEUTERANOPIA: int = 1
const COLORBLIND_PROTANOPIA: int = 2
const COLORBLIND_TRITANOPIA: int = 3
const COLORBLIND_HIGH_CONTRAST: int = 4
const COLORBLIND_MIN: int = COLORBLIND_OFF
const COLORBLIND_MAX: int = COLORBLIND_HIGH_CONTRAST
const COLORBLIND_DEFAULT: int = COLORBLIND_OFF
const COLORBLIND_NAMES: Array[StringName] = [
	&"off", &"deuteranopia", &"protanopia", &"tritanopia", &"high_contrast",
]
const COLORBLIND_LABELS: Array[String] = [
	"Off", "Deuteranopia", "Protanopia", "Tritanopia", "High contrast",
]

const TOAST_DURATION_MIN: float = 2.0
const TOAST_DURATION_MAX: float = 8.0
const TOAST_DURATION_DEFAULT: float = 4.0
const TOOLTIP_DELAY_MIN: float = 0.0
const TOOLTIP_DELAY_MAX: float = 2.0
const TOOLTIP_DELAY_DEFAULT: float = 0.35

const ACCESSIBILITY_KEYS: Array[StringName] = [
	&"ui_scale",
	&"text_size",
	&"colorblind_mode",
	&"reduced_motion",
	&"hud_toast_seconds",
	&"tooltip_delay_seconds",
]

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
	# Key rebinding lives in its own ConfigFile; bootstrapping it here covers
	# every entry point that already calls GameSettings.ensure_loaded().
	KeyBindingService.ensure_loaded()


## Recommended first-run graphics preset for platform + hardware capabilities:
## Web/mobile builds and low-end desktops (software/virtual/weak GPU, <=2 CPU
## cores or <4 GiB RAM, see [HardwareCapabilityDetector]) default to Low
## (60% render scale, no MSAA/shadows/glow/fog); other desktops keep Medium.
## Used only when settings.cfg has no saved graphics_quality choice, so a
## manual Low/Medium/High selection always wins and persists.
static func get_recommended_graphics_quality() -> int:
	return compute_recommended_graphics_quality(
		OS.has_feature("web"),
		OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"),
		HardwareCapabilityDetector.detect_low_end_hardware()
	)


## Pure platform/hardware policy used by [method get_recommended_graphics_quality].
static func compute_recommended_graphics_quality(
	is_web: bool, is_mobile: bool, low_end_hardware: bool = false
) -> int:
	if is_web or is_mobile or low_end_hardware:
		return GRAPHICS_QUALITY_WEB_DEFAULT
	return GRAPHICS_QUALITY_DEFAULT


## Loads settings from [param path]. Missing files or invalid entries fall back
## to [constant DEFAULT_VALUES] (with a platform-recommended graphics preset
## when no graphics_quality choice was saved). Applies the loaded values to the
## engine.
static func load_settings(path: String = SETTINGS_PATH) -> bool:
	_values = DEFAULT_VALUES.duplicate(true)
	var config := ConfigFile.new()
	var error: Error = config.load(path)
	var has_saved_graphics_quality: bool = false
	if error == OK:
		has_saved_graphics_quality = config.has_section_key(SECTION, String(&"graphics_quality"))
		for key: StringName in KEYS:
			if config.has_section_key(SECTION, String(key)):
				_values[key] = _sanitize(key, config.get_value(SECTION, String(key)))
	elif error != ERR_FILE_NOT_FOUND:
		push_warning("GameSettings: could not read '%s' (error %d); using defaults." % [path, int(error)])
	if not has_saved_graphics_quality:
		_values[&"graphics_quality"] = get_recommended_graphics_quality()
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
		"starting_resources_multiplier": float(get_starting_resources_multiplier()),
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


## Current validated starting-resources multiplier (always one of
## [constant STARTING_RESOURCES_MULTIPLIERS]; Standard 1.0x by default).
static func get_starting_resources_multiplier() -> float:
	_ensure_defaults()
	return normalize_starting_resources_multiplier(
		_values.get(STARTING_RESOURCES_KEY, STARTING_RESOURCES_DEFAULT_MULTIPLIER)
	)


## True when [param value] is a numeric (int/float) finite value matching one
## of [constant STARTING_RESOURCES_MULTIPLIERS]. Strings/NaN/negative/unknown
## values are rejected so network payloads and JSON sanitizers fail closed.
static func is_valid_starting_resources_multiplier(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	var numeric: float = float(value)
	if not is_finite(numeric):
		return false
	for allowed: float in STARTING_RESOURCES_MULTIPLIERS:
		if absf(numeric - allowed) <= STARTING_RESOURCES_EPSILON:
			return true
	return false


## Normalizes [param value] to one of [constant STARTING_RESOURCES_MULTIPLIERS]:
## accepts exact numeric ints/floats plus case-insensitive text forms ("5",
## "5x", "0.5×", "standard", ...). Anything else falls back to Standard 1.0x.
static func normalize_starting_resources_multiplier(value: Variant) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		var numeric: float = float(value)
		if is_finite(numeric):
			for allowed: float in STARTING_RESOURCES_MULTIPLIERS:
				if absf(numeric - allowed) <= STARTING_RESOURCES_EPSILON:
					return allowed
		return STARTING_RESOURCES_DEFAULT_MULTIPLIER
	if typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME:
		var text: String = String(value).strip_edges().to_lower()
		if text.ends_with("x") or text.ends_with("×"):
			text = text.substr(0, text.length() - 1).strip_edges()
		for index: int in range(STARTING_RESOURCES_NAMES.size()):
			if String(STARTING_RESOURCES_NAMES[index]) == text:
				return STARTING_RESOURCES_MULTIPLIERS[index]
		if text.is_valid_float():
			return normalize_starting_resources_multiplier(text.to_float())
	return STARTING_RESOURCES_DEFAULT_MULTIPLIER


## 0..5 index of [param value] (null = current setting) in
## [constant STARTING_RESOURCES_MULTIPLIERS]; unknown values map to Standard.
static func get_starting_resources_choice_index(value: Variant = null) -> int:
	var resolved: float = (
		get_starting_resources_multiplier() if value == null
		else normalize_starting_resources_multiplier(value)
	)
	for index: int in range(STARTING_RESOURCES_MULTIPLIERS.size()):
		if is_equal_approx(STARTING_RESOURCES_MULTIPLIERS[index], resolved):
			return index
	return 2


## Multiplier at clamped choice [param index] (0..5).
static func get_starting_resources_multiplier_at_index(index: int) -> float:
	return STARTING_RESOURCES_MULTIPLIERS[clampi(index, 0, STARTING_RESOURCES_MULTIPLIERS.size() - 1)]


## Stable name for [param value] ("none", "low", "standard", "high",
## "extreme", "maximum"); null = current setting.
static func get_starting_resources_name(value: Variant = null) -> StringName:
	return STARTING_RESOURCES_NAMES[get_starting_resources_choice_index(value)]


## Display label for [param value] ("1x (Standard)" etc.); null = current.
static func get_starting_resources_label(value: Variant = null) -> String:
	return STARTING_RESOURCES_LABELS[get_starting_resources_choice_index(value)]


## True when [param key] is the persisted starting-resources setup rule.
static func is_starting_resources_key(key: StringName) -> bool:
	return key == STARTING_RESOURCES_KEY


## Applies display-only settings to the engine. Safe no-op on headless servers
## and during automated tests.
static func apply_to_engine() -> void:
	_ensure_defaults()
	AudioSettingsApplier.apply_values(_values)
	GraphicsSettingsApplier.apply_quality(int(_values.get(&"graphics_quality", GRAPHICS_QUALITY_DEFAULT)))
	ProjectSettings.set_setting(
		"gui/timers/tooltip_delay_sec",
		float(_values.get(&"tooltip_delay_seconds", TOOLTIP_DELAY_DEFAULT))
	)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var target_scale: float = float(_values.get(&"ui_scale", UI_SCALE_DEFAULT))
		if not is_equal_approx(tree.root.content_scale_factor, target_scale):
			tree.root.content_scale_factor = target_scale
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
	return key == &"camera_pan_speed" or key == &"camera_zoom_speed"


## True when [param key] is one of the 0..100 volume sliders.
static func is_volume_key(key: StringName) -> bool:
	return VOLUME_KEYS.has(key)


## True when [param key] is one of the boolean toggle settings.
static func is_toggle_key(key: StringName) -> bool:
	return (
		key == &"vsync_enabled" or key == &"camera_edge_pan"
		or key == &"show_controls_in_match" or key == &"start_hud_visible"
		or key == &"reduced_motion"
		or (MATCH_OPTION_KEYS.has(key) and key != STARTING_AGE_KEY and key != STARTING_RESOURCES_KEY)
	)


## True when [param key] is one of the six persisted accessibility settings.
static func is_accessibility_key(key: StringName) -> bool:
	return ACCESSIBILITY_KEYS.has(key)


## True when [param key] is the UI scale slider (0.8..1.3, step 0.05).
static func is_ui_scale_key(key: StringName) -> bool:
	return key == &"ui_scale"


## True when [param key] is one of the enum choice settings (text size,
## colorblind palette, graphics quality).
static func is_choice_key(key: StringName) -> bool:
	return key == &"text_size" or key == &"colorblind_mode" or key == &"graphics_quality"


## Clamps integral numeric input into [constant GRAPHICS_QUALITY_MIN]..[constant GRAPHICS_QUALITY_MAX]
## and maps stable names ("low", "medium", "high"); invalid input falls back to Medium.
static func normalize_graphics_quality(value: Variant) -> int:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		var numeric: float = float(value)
		if is_finite(numeric):
			return clampi(int(roundf(numeric)), GRAPHICS_QUALITY_MIN, GRAPHICS_QUALITY_MAX)
		return GRAPHICS_QUALITY_DEFAULT
	if typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME:
		var normalized: String = String(value).strip_edges().to_lower().replace("-", "_").replace(" ", "_")
		for index: int in range(GRAPHICS_QUALITY_NAMES.size()):
			if String(GRAPHICS_QUALITY_NAMES[index]) == normalized:
				return clampi(index, GRAPHICS_QUALITY_MIN, GRAPHICS_QUALITY_MAX)
	return GRAPHICS_QUALITY_DEFAULT


## Current validated graphics quality preset (0 Low, 1 Medium, 2 High).
static func get_graphics_quality() -> int:
	_ensure_defaults()
	return normalize_graphics_quality(_values.get(&"graphics_quality", GRAPHICS_QUALITY_DEFAULT))


## Label for a graphics quality preset ("Low", "Medium", "High").
static func get_graphics_quality_label(value: Variant = null) -> String:
	var resolved: int = (
		get_graphics_quality() if value == null else normalize_graphics_quality(value)
	)
	return String(GRAPHICS_QUALITY_LABELS[clampi(resolved, GRAPHICS_QUALITY_MIN, GRAPHICS_QUALITY_MAX)])


## Stable name for a graphics quality preset ("low", "medium", "high").
static func get_graphics_quality_name(value: Variant = null) -> StringName:
	var resolved: int = (
		get_graphics_quality() if value == null else normalize_graphics_quality(value)
	)
	return GRAPHICS_QUALITY_NAMES[clampi(resolved, GRAPHICS_QUALITY_MIN, GRAPHICS_QUALITY_MAX)]


## Font scale factor for [param value] (0 small 0.9, 1 normal 1.0, 2 large 1.15).
static func get_text_size_scale(value: Variant = null) -> float:
	var resolved: int = TEXT_SIZE_DEFAULT
	if value == null:
		resolved = int(get_value(&"text_size"))
	else:
		resolved = _sanitize(&"text_size", value) as int
	return float(TEXT_SIZE_SCALES.get(resolved, 1.0))


## Label for a text-size enum value ("Small", "Normal", "Large").
static func get_text_size_label(value: Variant = null) -> String:
	var resolved: int = int(get_value(&"text_size")) if value == null else int(_sanitize(&"text_size", value))
	return String(TEXT_SIZE_LABELS[clampi(resolved, TEXT_SIZE_MIN, TEXT_SIZE_MAX)])


## Stable name for a text-size enum value ("small", "normal", "large").
static func get_text_size_name(value: Variant = null) -> StringName:
	var resolved: int = int(get_value(&"text_size")) if value == null else int(_sanitize(&"text_size", value))
	return TEXT_SIZE_NAMES[clampi(resolved, TEXT_SIZE_MIN, TEXT_SIZE_MAX)]


## Label for a colorblind palette enum value ("Off" ... "High contrast").
static func get_colorblind_label(value: Variant = null) -> String:
	var resolved: int = int(get_value(&"colorblind_mode")) if value == null else int(_sanitize(&"colorblind_mode", value))
	return String(COLORBLIND_LABELS[clampi(resolved, COLORBLIND_MIN, COLORBLIND_MAX)])


## Stable name for a colorblind palette enum value ("off" ... "high_contrast").
static func get_colorblind_name(value: Variant = null) -> StringName:
	var resolved: int = int(get_value(&"colorblind_mode")) if value == null else int(_sanitize(&"colorblind_mode", value))
	return COLORBLIND_NAMES[clampi(resolved, COLORBLIND_MIN, COLORBLIND_MAX)]


## True when the reduced-motion setting is enabled.
static func is_reduced_motion() -> bool:
	return bool(get_value(&"reduced_motion"))


## Clamped toast duration in seconds (2..8, default 4); reduced motion shortens
## it further through [method get_effective_toast_seconds].
static func get_toast_seconds() -> float:
	return float(get_value(&"hud_toast_seconds"))


## Toast lifetime after the reduced-motion preference is applied.
static func get_effective_toast_seconds() -> float:
	var seconds: float = get_toast_seconds()
	if is_reduced_motion():
		return minf(seconds, 2.0)
	return seconds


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
		&"graphics_quality":
			return normalize_graphics_quality(value)
		&"camera_pan_speed", &"camera_zoom_speed":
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
		&"starting_resources_multiplier":
			return normalize_starting_resources_multiplier(value)
		&"ui_scale":
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				var scale_value: float = float(value)
				if is_finite(scale_value):
					var clamped: float = clampf(scale_value, UI_SCALE_MIN, UI_SCALE_MAX)
					return snappedf(clamped, UI_SCALE_STEP)
			return fallback
		&"text_size":
			return _sanitize_enum(value, TEXT_SIZE_NAMES, TEXT_SIZE_MIN, TEXT_SIZE_MAX, TEXT_SIZE_DEFAULT)
		&"colorblind_mode":
			return _sanitize_enum(
				value, COLORBLIND_NAMES, COLORBLIND_MIN, COLORBLIND_MAX, COLORBLIND_DEFAULT
			)
		&"hud_toast_seconds":
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				var toast_value: float = float(value)
				if is_finite(toast_value):
					return clampf(toast_value, TOAST_DURATION_MIN, TOAST_DURATION_MAX)
			return fallback
		&"tooltip_delay_seconds":
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				var delay_value: float = float(value)
				if is_finite(delay_value):
					return clampf(delay_value, TOOLTIP_DELAY_MIN, TOOLTIP_DELAY_MAX)
			return fallback
		_:
			if typeof(value) == TYPE_BOOL:
				return value
			return fallback


## Sanitizes an integer enum setting (accepts integral numbers or stable names
## from [param names]); invalid or out-of-range values fall back to [param fallback].
static func _sanitize_enum(
	value: Variant, names: Array[StringName], minimum: int, maximum: int, fallback: int
) -> int:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		var numeric: float = float(value)
		var index: int = int(numeric)
		if is_finite(numeric) and is_equal_approx(numeric, float(index)) and index >= minimum and index <= maximum:
			return index
		return fallback
	if typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME:
		var normalized: String = String(value).strip_edges().to_lower().replace("-", "_").replace(" ", "_")
		for index: int in range(names.size()):
			if String(names[index]) == normalized:
				return index
	return fallback
