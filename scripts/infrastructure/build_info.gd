class_name BuildInfo
extends RefCounted
## Read-only build and version metadata for the menu, logs and release smoke.
##
## Version comes from ProjectSettings `application/config/version`; the build
## label comes from `wars_of_zurna/build_label` when set and otherwise falls back
## to [constant BUILD_LABEL]. The commit is resolved from the
## `WARS_OF_ZURNA_BUILD_COMMIT` environment override (set by `tools/export_*.sh`)
## or `git rev-parse --short HEAD` when a `.git` directory sits next to the
## project. Exported builds without either report [constant COMMIT_FALLBACK].
## Nothing here mutates state, touches the scene tree or depends on presentation.

const VERSION_SETTING: String = "application/config/version"
const BUILD_LABEL_SETTING: String = "wars_of_zurna/build_label"
const VERSION_FALLBACK: String = "0.0.0"
const BUILD_LABEL: String = "release"
const COMMIT_FALLBACK: String = "dev"
const COMMIT_ENV: String = "WARS_OF_ZURNA_BUILD_COMMIT"
const DEDICATED_SERVER_FEATURE: String = "dedicated_server"
const MAX_COMMIT_LENGTH: int = 40

static var _commit_cache: String = ""
static var _commit_resolved: bool = false


## Project version, e.g. "1.2.1".
static func version() -> String:
	var raw: String = str(ProjectSettings.get_setting(VERSION_SETTING, VERSION_FALLBACK)).strip_edges()
	return raw if not raw.is_empty() else VERSION_FALLBACK


## Release channel or milestone label, e.g. "release".
static func build_label() -> String:
	var raw: String = str(ProjectSettings.get_setting(BUILD_LABEL_SETTING, BUILD_LABEL)).strip_edges()
	return raw if not raw.is_empty() else BUILD_LABEL


## Engine version string, e.g. "4.8.stable.official.6b1d9928d".
static func godot_version() -> String:
	return str(Engine.get_version_info().get("string", "unknown"))


## Short git commit (or `WARS_OF_ZURNA_BUILD_COMMIT` override), "dev" without git.
static func commit_short() -> String:
	if _commit_resolved:
		return _commit_cache
	_commit_resolved = true
	_commit_cache = _resolve_commit()
	return _commit_cache


## True for builds exported with the dedicated-server preset feature tag.
static func is_dedicated_server_build() -> bool:
	return OS.has_feature(DEDICATED_SERVER_FEATURE)


## True when running from an exported pack instead of the editor binary.
static func is_exported_build() -> bool:
	return OS.has_feature("template")


## Compact version label for the main menu top bar, e.g. "RELEASE  ·  v1.2.1".
static func menu_version_text() -> String:
	return "%s  ·  v%s" % [build_label().to_upper(), version()]


## One-line stamp for logs and release smoke, e.g.
## "Wars of Zurna v1.2.1 (release) | Godot 4.8.stable.official.6b1d9928d | commit dev".
static func summary() -> String:
	return "Wars of Zurna v%s (%s) | Godot %s | commit %s" % [
		version(), build_label(), godot_version(), commit_short(),
	]


## Clears the cached commit lookup (tests and harnesses that change env vars).
static func reset_cache() -> void:
	_commit_cache = ""
	_commit_resolved = false


## Normalizes `git rev-parse --short HEAD` output into a safe lowercase hex
## token. Empty, multiline-non-first or unexpected output yields "dev".
static func normalize_commit(raw: String) -> String:
	var trimmed: String = raw.strip_edges()
	if trimmed.is_empty():
		return COMMIT_FALLBACK
	var line: String = trimmed.split("\n")[0].strip_edges()
	if line.is_empty() or line.length() > MAX_COMMIT_LENGTH:
		return COMMIT_FALLBACK
	for index: int in range(line.length()):
		var code: int = line.unicode_at(index)
		var is_digit: bool = code >= 48 and code <= 57
		var is_lower_hex: bool = code >= 97 and code <= 102
		if not is_digit and not is_lower_hex:
			return COMMIT_FALLBACK
	return line


static func _resolve_commit() -> String:
	var override: String = OS.get_environment(COMMIT_ENV).strip_edges()
	if not override.is_empty():
		return normalize_commit(override)
	var project_dir: String = ProjectSettings.globalize_path("res://").trim_suffix("/")
	if project_dir.is_empty() or not DirAccess.dir_exists_absolute(project_dir.path_join(".git")):
		return COMMIT_FALLBACK
	var output: Array = []
	var exit_code: int = OS.execute(
		"git", PackedStringArray(["-C", project_dir, "rev-parse", "--short", "HEAD"]), output, true
	)
	if exit_code != 0 or output.is_empty():
		return COMMIT_FALLBACK
	return normalize_commit(str(output[0]))
