class_name OnboardingHints
extends RefCounted
## First-match hint sequence and its tiny persisted state file.
##
## Presentation-only helper used by [SkirmishHud]: no gameplay state is read or
## mutated. The seen flag lives in its own ConfigFile ([constant SAVE_PATH]) so
## it never touches GameSettings or the persisted settings file, and tests can
## redirect it with [method set_save_path_override].
##
## The sequence is skipped automatically when the game runs headless (the
## automated test runner and dedicated server) unless a test forces it on with
## [method set_force_visible] for its duration.

const SAVE_PATH: String = "user://onboarding.cfg"
const SECTION: String = "onboarding"
const KEY_FIRST_MATCH_HINTS_SEEN: String = "first_match_hints_seen"
const HINT_COUNT: int = 4

const REDUCE_MOTION_KEYS: Array[String] = ["reduce_motion", "reduced_motion", "ui_reduce_motion"]

static var _save_path_override: String = ""
static var _force_visible: bool = false


# --- Persistence --------------------------------------------------------------

static func get_save_path() -> String:
	return _save_path_override if not _save_path_override.is_empty() else SAVE_PATH


## Routes persistence to [param path] (tests). Pass "" to restore the default.
static func set_save_path_override(path: String) -> void:
	_save_path_override = path


static func has_seen_first_match_hints() -> bool:
	var config: ConfigFile = ConfigFile.new()
	var error: Error = config.load(get_save_path())
	if error != OK:
		return false
	return bool(config.get_value(SECTION, KEY_FIRST_MATCH_HINTS_SEEN, false))


## Records that the first-match hint sequence has been completed or dismissed.
static func mark_first_match_hints_seen() -> bool:
	var config: ConfigFile = ConfigFile.new()
	config.load(get_save_path())
	config.set_value(SECTION, KEY_FIRST_MATCH_HINTS_SEEN, true)
	return config.save(get_save_path()) == OK


## Removes the onboarding state file so hints can be seen again (tests/reset).
static func clear_seen() -> bool:
	var path: String = get_save_path()
	if not FileAccess.file_exists(path):
		return true
	var error: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return error == OK or error == ERR_FILE_NOT_FOUND


# --- Environment / motion -----------------------------------------------------

## Tests force the sequence on inside the headless runner; production leaves
## this false so the hint card is skipped automatically in headless runs.
static func set_force_visible(force: bool) -> void:
	_force_visible = force


static func is_force_visible() -> bool:
	return _force_visible


static func is_headless_environment() -> bool:
	return DisplayServer.get_name() == "headless" or OS.has_feature("headless")


## True when the first-match hint card must not be shown in this environment.
static func should_skip_for_environment() -> bool:
	if _force_visible:
		return false
	return is_headless_environment()


## Respects the reduced-motion preference in GameSettings. Falls back to a
## snapshot scan so future key aliases keep short-circuiting the hint fade.
static func is_reduce_motion_enabled() -> bool:
	if GameSettings.is_reduced_motion():
		return true
	var snapshot: Dictionary = GameSettings.get_snapshot()
	for key: String in REDUCE_MOTION_KEYS:
		if bool(snapshot.get(key, false)) or bool(snapshot.get(StringName(key), false)):
			return true
	return false


# --- Hint sequence ------------------------------------------------------------

static func get_hint_count(is_multiplayer: bool = false) -> int:
	return get_hints(is_multiplayer).size()


static func get_hint(index: int, is_multiplayer: bool = false) -> String:
	var hints: Array[String] = get_hints(is_multiplayer)
	if index < 0 or index >= hints.size():
		return ""
	return hints[index]


## First-match tips. Local Skirmish returns the original four hints; passing
## [param is_multiplayer] true returns online-safe tips covering the dedicated
## server, team chat, non-pausing pause menu, Surrender and rematches. Key names
## are read from InputMap so rebound keys flow into the tips automatically.
static func get_hints(is_multiplayer: bool = false) -> Array[String]:
	if is_multiplayer:
		return _get_multiplayer_hints()
	var help_key: String = HelpContentBuilder.get_action_keys_text(&"toggle_help", "F1")
	var log_key: String = HelpContentBuilder.get_action_keys_text(&"toggle_combat_log", "L")
	var carry_key: String = HelpContentBuilder.get_action_keys_text(&"carry_sheep", "Ctrl")
	var hero_key: String = HelpContentBuilder.get_action_keys_text(&"toggle_hero_mode", "T")
	var skill_span: String = _hero_skill_span()
	var hints: Array[String] = [
		"Right-click to move and gather. Your Town Center trains Workers; build a Campfire as a forward rest post.",
		"Press %s for hero mode; %s cast hero skills; heroes recall at the Town Center." % [hero_key, skill_span],
		"Plain right-click slaughters sheep; hold %s to carry it. Trees, rocks and mountains block movement." % carry_key,
		"Press %s for the combat log and %s for the Help Codex." % [log_key, help_key],
	]
	return hints


static func _get_multiplayer_hints() -> Array[String]:
	var help_key: String = HelpContentBuilder.get_action_keys_text(&"toggle_help", "F1")
	var log_key: String = HelpContentBuilder.get_action_keys_text(&"toggle_combat_log", "L")
	var carry_key: String = HelpContentBuilder.get_action_keys_text(&"carry_sheep", "Ctrl")
	var hero_key: String = HelpContentBuilder.get_action_keys_text(&"toggle_hero_mode", "T")
	var skill_span: String = _hero_skill_span()
	var hints: Array[String] = [
		"Online matches run on the dedicated server. Right-click to move and gather; your Town Center trains Workers; build a Campfire as a forward rest post.",
		"Press %s for hero mode; %s cast hero skills; heroes recall at the Town Center. Team chat such as /t coordinates allies." % [hero_key, skill_span],
		"Plain right-click slaughters sheep; hold %s to carry it. Trees, rocks and mountains block movement." % carry_key,
		"The pause menu does not pause the online simulation. It offers Surrender when available, hides Restart Skirmish, and Main Menu leaves the room.",
		"Press %s for the combat log and %s for the Help Codex. After the match, use the result panel to ready for a rematch or return to the menu." % [log_key, help_key],
	]
	return hints


static func _hero_skill_span() -> String:
	var skill_actions: Array[StringName] = [
		&"hero_skill_mount", &"hero_skill_mend", &"hero_skill_retinue", &"hero_skill_nation",
	]
	var keys: Array[String] = []
	for action: StringName in skill_actions:
		var labels: Array[String] = HelpContentBuilder.get_action_keys(action)
		if not labels.is_empty():
			keys.append(labels[0])
	if keys == (["1", "2", "3", "4"] as Array[String]):
		return "1–4"
	if keys.is_empty():
		return "1–4"
	return " / ".join(PackedStringArray(keys))
