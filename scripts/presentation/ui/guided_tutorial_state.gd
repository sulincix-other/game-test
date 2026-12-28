class_name GuidedTutorialState
extends RefCounted
## Tiny persisted state for the optional guided first-match tutorial.
##
## Kept separate from [OnboardingHints] and from GameSettings: the file lives at
## [constant SAVE_PATH] and only stores two flags (`completed`, `skipped`) in
## its own section. Tests redirect it with [method set_save_path_override] and
## force the panel on in the headless runner with [method set_force_visible].
## Nothing here reads or mutates gameplay state.

const SAVE_PATH: String = "user://guided_tutorial.cfg"
const SECTION: String = "guided_tutorial"
const KEY_COMPLETED: String = "completed"
const KEY_SKIPPED: String = "skipped"

static var _save_path_override: String = ""
static var _force_visible: bool = false


# --- Persistence --------------------------------------------------------------

static func get_save_path() -> String:
	return _save_path_override if not _save_path_override.is_empty() else SAVE_PATH


## Routes persistence to [param path] (tests). Pass "" to restore the default.
static func set_save_path_override(path: String) -> void:
	_save_path_override = path


static func _load() -> ConfigFile:
	var config: ConfigFile = ConfigFile.new()
	config.load(get_save_path())
	return config


static func _save_flag(key: String, value: bool) -> bool:
	var config: ConfigFile = _load()
	config.set_value(SECTION, key, value)
	return config.save(get_save_path()) == OK


static func has_completed() -> bool:
	return bool(_load().get_value(SECTION, KEY_COMPLETED, false))


static func is_skipped() -> bool:
	return bool(_load().get_value(SECTION, KEY_SKIPPED, false))


## Records full completion; clears any earlier skip flag.
static func mark_completed() -> bool:
	var config: ConfigFile = _load()
	config.set_value(SECTION, KEY_COMPLETED, true)
	config.set_value(SECTION, KEY_SKIPPED, false)
	return config.save(get_save_path()) == OK


## Records a skip (ignored once the tutorial has been completed).
static func mark_skipped() -> bool:
	if has_completed():
		return false
	return _save_flag(KEY_SKIPPED, true)


## Clears a skip when the player reopens the tutorial from its launcher chip.
static func clear_skipped() -> bool:
	if not is_skipped():
		return true
	return _save_flag(KEY_SKIPPED, false)


## Removes the tutorial state file so the panel can appear again (tests/reset).
static func clear_progress() -> bool:
	var path: String = get_save_path()
	if not FileAccess.file_exists(path):
		return true
	var error: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return error == OK or error == ERR_FILE_NOT_FOUND


# --- Environment / overrides --------------------------------------------------

## Tests force the panel on inside the headless runner; production leaves this
## false so the panel is skipped automatically in headless runs.
static func set_force_visible(force: bool) -> void:
	_force_visible = force


static func is_force_visible() -> bool:
	return _force_visible


static func is_headless_environment() -> bool:
	return DisplayServer.get_name() == "headless" or OS.has_feature("headless")


static func should_skip_for_environment() -> bool:
	if _force_visible:
		return false
	return is_headless_environment()


## True on a fresh profile: visible environment, neither completed nor skipped.
static func should_auto_show() -> bool:
	if should_skip_for_environment():
		return false
	return not has_completed() and not is_skipped()
