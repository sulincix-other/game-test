extends "res://tests/framework/test_case.gd"
## Release readiness configuration checks (scorecard category 18).
##
## Verifies export_presets.cfg (five presets: Linux, Windows, dedicated server,
## Web and Android), tools/export_*.sh + tools/release_smoke.sh (existence,
## executable bit, bash -n syntax, preset/path consistency), mobile/Web project
## settings, BuildInfo metadata, .gitignore coverage and release documentation.
## No test needs network access or installed export templates; template
## availability is checked by the export scripts (exit 3).

const PRESETS_PATH: String = "res://export_presets.cfg"
const LINUX_PRESET: String = "Linux Client"
const WINDOWS_PRESET: String = "Windows Client"
const SERVER_PRESET: String = "Linux Dedicated Server"
const LINUX_OUTPUT: String = "build/WarsOfZurna.x86_64"
const WINDOWS_OUTPUT: String = "build/WarsOfZurna.exe"
const SERVER_OUTPUT: String = "build/WarsOfZurnaServer.x86_64"
const WEB_PRESET: String = "Web"
const ANDROID_PRESET: String = "Android"
const WEB_OUTPUT: String = "build/web/index.html"
const WEB_ZIP_OUTPUT: String = "build/WarsOfZurna-web.zip"
const ANDROID_OUTPUT: String = "build/android/WarsOfZurna.apk"
const ANDROID_DEBUG_OUTPUT: String = "build/android/WarsOfZurna-debug.apk"
const ANDROID_PACKAGE: String = "com.warsofzurna.game"
const MAIN_MENU_SCENE: String = "res://scenes/menus/main_menu.tscn"
const DEDICATED_SERVER_SCENE: String = "res://scenes/server/dedicated_server.tscn"
const EXPECTED_VERSION: String = "1.1.0"
const EXPECTED_WINDOWS_VERSION: String = "1.1.0.0"
const REQUIRED_EXCLUDES: Array[String] = [
	"tests/*", "docs/*", "tools/*", "source_archives/*", "*.md", "AGENTS.md", "export_presets.cfg",
]
const REQUIRED_KEPT_PREFIXES: Array[String] = ["data/", "scenes/", "scripts/", "assets/"]
const EXPORT_SCRIPTS: Array[String] = [
	"res://tools/export_linux.sh",
	"res://tools/export_windows.sh",
	"res://tools/export_dedicated_server.sh",
	"res://tools/export_web.sh",
	"res://tools/export_android.sh",
	"res://tools/export_all.sh",
	"res://tools/release_smoke.sh",
]
const RELEASE_MANIFEST: String = "res://tools/release_manifest.sh"
const RELEASE_WORKFLOW: String = "res://.github/workflows/release.yml"
const CI_WORKFLOW: String = "res://.github/workflows/ci.yml"


func _read_text(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text: String = file.get_as_text()
	file.close()
	return text


func _contains(haystack: String, needle: String, label: String) -> void:
	assert_true(haystack.contains(needle), "%s must contain '%s'" % [label, needle])


func _comma_list(value: Variant) -> Array[String]:
	var result: Array[String] = []
	for raw: String in str(value).split(","):
		var item: String = raw.strip_edges()
		if not item.is_empty():
			result.append(item)
	return result


func _find_preset_section(presets: ConfigFile, preset_name: String) -> String:
	for raw_section: String in presets.get_sections():
		if raw_section.begins_with("preset.") and not raw_section.ends_with(".options"):
			if str(presets.get_value(raw_section, "name", "")) == preset_name:
				return raw_section
	return ""


func _preset_specs() -> Array[Dictionary]:
	var specs: Array[Dictionary] = [
		{"name": LINUX_PRESET, "platform": "Linux", "path": LINUX_OUTPUT, "runnable": true, "dedicated": false, "features": "", "desktop": true},
		{"name": WINDOWS_PRESET, "platform": "Windows Desktop", "path": WINDOWS_OUTPUT, "runnable": false, "dedicated": false, "features": "", "desktop": true},
		{"name": SERVER_PRESET, "platform": "Linux", "path": SERVER_OUTPUT, "runnable": false, "dedicated": true, "features": "dedicated_server", "desktop": true},
		{"name": WEB_PRESET, "platform": "Web", "path": WEB_OUTPUT, "runnable": true, "dedicated": false, "features": "", "desktop": false},
		{"name": ANDROID_PRESET, "platform": "Android", "path": ANDROID_OUTPUT, "runnable": true, "dedicated": false, "features": "", "desktop": false},
	]
	return specs


func test_export_presets_define_five_valid_presets() -> void:
	var presets: ConfigFile = ConfigFile.new()
	var error: Error = presets.load(PRESETS_PATH)
	assert_eq(error, OK, "export_presets.cfg must parse")
	if error != OK:
		return
	var names: Array[String] = []
	for raw_section: String in presets.get_sections():
		if raw_section.begins_with("preset.") and not raw_section.ends_with(".options"):
			names.append(str(presets.get_value(raw_section, "name", "")))
	names.sort()
	var expected_names: Array[String] = [LINUX_PRESET, SERVER_PRESET, WINDOWS_PRESET, WEB_PRESET, ANDROID_PRESET]
	expected_names.sort()
	assert_eq(names, expected_names, "export_presets.cfg must define exactly the five release presets")

	for spec: Dictionary in _preset_specs():
		var preset_name: String = String(spec["name"])
		var section: String = _find_preset_section(presets, preset_name)
		assert_true(not section.is_empty(), "preset '%s' must exist" % preset_name)
		if section.is_empty():
			continue
		var options: String = section + ".options"
		assert_true(presets.has_section(options), "%s must exist" % options)
		assert_eq(presets.get_value(section, "platform", ""), spec["platform"], "%s platform" % preset_name)
		assert_eq(presets.get_value(section, "export_path", ""), spec["path"], "%s export_path" % preset_name)
		assert_eq(presets.get_value(section, "runnable", true), spec["runnable"], "%s runnable" % preset_name)
		assert_eq(presets.get_value(section, "dedicated_server", true), spec["dedicated"], "%s dedicated_server" % preset_name)
		var features: String = String(spec["features"])
		assert_eq(String(presets.get_value(section, "custom_features", "x")), features, "%s custom_features" % preset_name)
		assert_eq(presets.get_value(section, "export_filter", ""), "all_resources", "%s export_filter" % preset_name)
		assert_eq(presets.get_value(section, "script_export_mode", -1), 2, "%s script_export_mode" % preset_name)
		assert_eq(presets.get_value(section, "encrypt_pck", true), false, "%s encrypt_pck" % preset_name)
		assert_eq(presets.get_value(section, "encrypt_directory", true), false, "%s encrypt_directory" % preset_name)
		assert_eq(presets.get_value(options, "custom_template/debug", "x"), "", "%s uses built-in debug template" % preset_name)
		assert_eq(presets.get_value(options, "custom_template/release", "x"), "", "%s uses built-in release template" % preset_name)
		assert_false(presets.has_section_key(options, "application/run/main_scene"),
			"%s must not set application/run/main_scene (not a Godot 4.8 export option)" % preset_name)

		var excludes: Array[String] = _comma_list(presets.get_value(section, "exclude_filter", ""))
		for required: String in REQUIRED_EXCLUDES:
			assert_true(excludes.has(required), "%s exclude_filter must contain '%s'" % [preset_name, required])
		for excluded: String in excludes:
			for kept: String in REQUIRED_KEPT_PREFIXES:
				assert_false(excluded.begins_with(kept), "%s exclude_filter must not exclude '%s'" % [preset_name, excluded])

		if bool(spec["desktop"]):
			assert_eq(presets.get_value(options, "binary_format/architecture", ""), "x86_64", "%s architecture" % preset_name)
			assert_eq(presets.get_value(options, "binary_format/embed_pck", false), true, "%s embed_pck" % preset_name)

		if preset_name == WINDOWS_PRESET:
			assert_eq(presets.get_value(options, "application/modify_resources", true), false,
				"Windows preset exports deterministically without rcedit")
			assert_eq(presets.get_value(options, "application/product_name", ""), "Wars of Zurna", "Windows product_name")
			assert_eq(presets.get_value(options, "application/file_version", ""), EXPECTED_WINDOWS_VERSION, "Windows file_version")
			assert_eq(presets.get_value(options, "application/product_version", ""), EXPECTED_WINDOWS_VERSION, "Windows product_version")
			assert_true(not String(presets.get_value(options, "application/file_description", "")).is_empty(), "Windows file_description")
		elif preset_name == WEB_PRESET:
			assert_eq(presets.get_value(options, "variant/thread_support", true), false, "Web single-threaded (no COOP/COEP requirement)")
			assert_eq(presets.get_value(options, "variant/extensions_support", true), false, "Web GDExtension support off")
			assert_eq(presets.get_value(options, "vram_texture_compression/for_desktop", false), true, "Web desktop VRAM compression on")
			assert_eq(presets.get_value(options, "vram_texture_compression/for_mobile", true), false, "Web mobile VRAM compression off")
			assert_eq(presets.get_value(options, "html/canvas_resize_policy", -1), 2, "Web canvas resize policy")
			assert_eq(presets.get_value(options, "html/focus_canvas_on_start", false), true, "Web focus canvas on start")
			assert_eq(presets.get_value(options, "html/experimental_virtual_keyboard", false), true, "Web virtual keyboard helper")
			assert_eq(presets.get_value(options, "html/export_icon", false), true, "Web icon export")
			assert_eq(presets.get_value(options, "progressive_web_app/enabled", true), false, "Web PWA disabled")
		elif preset_name == ANDROID_PRESET:
			assert_eq(presets.get_value(options, "gradle_build/use_gradle_build", true), false, "Android uses prebuilt APK template")
			assert_eq(presets.get_value(options, "architectures/arm64-v8a", false), true, "Android arm64-v8a enabled")
			assert_eq(presets.get_value(options, "architectures/armeabi-v7a", true), false, "Android 32-bit ARM disabled")
			assert_eq(presets.get_value(options, "architectures/x86_64", false), true, "Android x86_64 enabled (emulator)")
			assert_eq(presets.get_value(options, "version/code", 0), 2, "Android version code")
			assert_eq(presets.get_value(options, "version/name", ""), EXPECTED_VERSION, "Android version name")
			assert_eq(presets.get_value(options, "package/unique_name", ""), ANDROID_PACKAGE, "Android package id")
			assert_eq(presets.get_value(options, "package/name", ""), "Wars of Zurna", "Android app label")
			assert_eq(presets.get_value(options, "package/signed", false), true, "Android APK signed")
			assert_eq(presets.get_value(options, "screen/immersive_mode", false), true, "Android immersive mode")
			assert_eq(presets.get_value(options, "permissions/internet", false), true, "Android INTERNET permission")


func test_mobile_and_web_project_settings() -> void:
	assert_eq(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", false), true,
		"touch emulates mouse for single-finger selection/drag and HUD clicks")
	assert_eq(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", true), false,
		"mouse input must not synthesize touches")
	assert_eq(ProjectSettings.get_setting("display/window/handheld/orientation", -1), 0,
		"handheld orientation is landscape (0)")
	assert_eq(ProjectSettings.get_setting("display/window/energy_saving/keep_screen_on", false), true,
		"screen stays on during matches")
	assert_eq(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc", false), true,
		"ETC2/ASTC import enabled for Android export")
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""), "gl_compatibility",
		"desktop renderer stays GL Compatibility for Web/GL")
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", ""), "gl_compatibility",
		"mobile renderer stays GL Compatibility")


func test_dedicated_server_and_menu_hooks_match_presets() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene", ""), MAIN_MENU_SCENE, "project main scene stays the menu")
	assert_true(ResourceLoader.exists(MAIN_MENU_SCENE), "main menu scene must exist")
	assert_true(ResourceLoader.exists(DEDICATED_SERVER_SCENE), "dedicated server scene must exist")
	var menu_source: String = _read_text("res://scripts/presentation/menus/main_menu.gd")
	_contains(menu_source, "BuildInfo.is_dedicated_server_build()", "main_menu.gd dedicated-server feature route")
	_contains(menu_source, "BuildInfo.menu_version_text()", "main_menu.gd version stamp hook")
	_contains(menu_source, "SCENE_DEDICATED_SERVER", "main_menu.gd server scene constant")
	assert_less_equal(float(menu_source.find("BuildInfo.is_dedicated_server_build()")), float(menu_source.find("parse_launch_args(args)")),
		"dedicated-server feature route must run before the menu argument parser")
	_contains(menu_source, 'PageMargin/Page/TopBar/VersionLabel', "main_menu.gd version label path")
	assert_true(not BuildInfo.summary().is_empty(), "BuildInfo global class must resolve")


func test_export_scripts_are_executable_and_pass_bash_syntax() -> void:
	for script_path: String in EXPORT_SCRIPTS:
		assert_true(FileAccess.file_exists(script_path), "%s must exist" % script_path)
		var abs_path: String = ProjectSettings.globalize_path(script_path)
		var output: Array = []
		var syntax_code: int = OS.execute("bash", PackedStringArray(["-n", abs_path]), output, true)
		assert_eq(syntax_code, 0, "bash -n %s failed: %s" % [script_path, str(output)])
		var exec_code: int = OS.execute("test", PackedStringArray(["-x", abs_path]), output, false)
		assert_eq(exec_code, 0, "%s must be executable (chmod +x)" % script_path)
		var text: String = _read_text(script_path)
		assert_true(text.begins_with("#!/usr/bin/env bash"), "%s needs a bash shebang" % script_path)
		_contains(text, "set -euo pipefail", script_path)
		_contains(text, "export_common.sh", script_path)
	var helper_path: String = "res://tools/export_common.sh"
	assert_true(FileAccess.file_exists(helper_path), "tools/export_common.sh must exist")
	var helper_abs: String = ProjectSettings.globalize_path(helper_path)
	var helper_output: Array = []
	assert_eq(OS.execute("bash", PackedStringArray(["-n", helper_abs]), helper_output, true), 0,
		"bash -n export_common.sh failed: %s" % str(helper_output))


func test_scripts_match_presets_and_cover_export_and_smoke_flow() -> void:
	var helper: String = _read_text("res://tools/export_common.sh")
	for needle: String in ["export_templates", "--export-release", "--export-pack", "BF_EXIT_NO_TEMPLATES=3", "WARS_OF_ZURNA_BUILD_COMMIT"]:
		_contains(helper, needle, "tools/export_common.sh")
	var linux_script: String = _read_text("res://tools/export_linux.sh")
	_contains(linux_script, '"Linux Client"', "tools/export_linux.sh")
	_contains(linux_script, LINUX_OUTPUT, "tools/export_linux.sh")
	_contains(linux_script, "linux_release.x86_64", "tools/export_linux.sh")
	var windows_script: String = _read_text("res://tools/export_windows.sh")
	_contains(windows_script, '"Windows Client"', "tools/export_windows.sh")
	_contains(windows_script, WINDOWS_OUTPUT, "tools/export_windows.sh")
	_contains(windows_script, "windows_release_x86_64.exe", "tools/export_windows.sh")
	var server_script: String = _read_text("res://tools/export_dedicated_server.sh")
	_contains(server_script, '"Linux Dedicated Server"', "tools/export_dedicated_server.sh")
	_contains(server_script, SERVER_OUTPUT, "tools/export_dedicated_server.sh")
	var web_script: String = _read_text("res://tools/export_web.sh")
	for needle: String in ["\"Web\"", WEB_OUTPUT, WEB_ZIP_OUTPUT, "web_release.zip", "web_nothreads_release.zip", "--export-release", "index.wasm", "index.pck"]:
		_contains(web_script, needle, "tools/export_web.sh")
	var android_script: String = _read_text("res://tools/export_android.sh")
	for needle: String in ["\"Android\"", ANDROID_OUTPUT, ANDROID_DEBUG_OUTPUT, "android_debug.apk", "--export-debug", "--release", "GODOT_ANDROID_KEYSTORE_RELEASE", "com.warsofzurna.game", "apksigner"]:
		_contains(android_script, needle, "tools/export_android.sh")
	var all_script: String = _read_text("res://tools/export_all.sh")
	_contains(all_script, "TARGETS=(linux windows server web android)", "tools/export_all.sh")
	_contains(all_script, "export_dedicated_server.sh", "tools/export_all.sh")
	_contains(all_script, "web) bf_print_artifact", "tools/export_all.sh (web summary)")
	_contains(all_script, "android) bf_print_artifact", "tools/export_all.sh (android summary)")
	var smoke: String = _read_text("res://tools/release_smoke.sh")
	for needle: String in [
		"--quit-after", "ready port=", "listening port=", "bf_export_pack", "export_linux.sh",
		"export_dedicated_server.sh", "smoke_client_menu.log", "smoke_client_skirmish.log",
		"smoke_server.log", "--skirmish", "BF_EXIT_NO_TEMPLATES",
	]:
		_contains(smoke, needle, "tools/release_smoke.sh")
	for name: String in [LINUX_PRESET, WINDOWS_PRESET, SERVER_PRESET]:
		_contains(smoke, name, "tools/release_smoke.sh (preset names)")


func test_build_info_exposes_version_build_and_engine_fields() -> void:
	var project_text: String = _read_text("res://project.godot")
	_contains(project_text, 'config/version="%s"' % EXPECTED_VERSION, "project.godot")
	_contains(project_text, 'config/description="Competitive multiplayer hybrid RTS + hero action"', "project.godot product description")
	_contains(project_text, 'run/main_scene="%s"' % MAIN_MENU_SCENE, "project.godot")
	assert_eq(BuildInfo.version(), EXPECTED_VERSION, "BuildInfo.version reads application/config/version")
	assert_eq(BuildInfo.version(), str(ProjectSettings.get_setting("application/config/version", "")))
	assert_eq(BuildInfo.build_label(), BuildInfo.BUILD_LABEL, "BuildInfo.build_label falls back to BUILD_LABEL")
	assert_true(not BuildInfo.build_label().is_empty(), "build label must not be empty")
	var engine_info: Dictionary = Engine.get_version_info()
	assert_eq(BuildInfo.godot_version(), str(engine_info.get("string", "")), "BuildInfo.godot_version matches Engine")
	assert_true(BuildInfo.godot_version().begins_with("4.8"), "release builds target Godot 4.8")
	var menu_text: String = BuildInfo.menu_version_text()
	_contains(menu_text, "v%s" % EXPECTED_VERSION, "menu version text")
	_contains(menu_text, BuildInfo.build_label().to_upper(), "menu version text")
	assert_eq(menu_text, "RELEASE  ·  v%s" % EXPECTED_VERSION, "release menu stamp")
	var summary: String = BuildInfo.summary()
	_contains(summary, "Wars of Zurna v%s" % EXPECTED_VERSION, "build summary")
	_contains(summary, "(release)", "build summary release label")
	_contains(summary, BuildInfo.godot_version(), "build summary")
	_contains(summary, "commit ", "build summary")
	assert_false(BuildInfo.is_dedicated_server_build(), "unit test run has no dedicated_server feature tag")
	assert_false(BuildInfo.is_exported_build(), "unit test run uses the editor binary, not an exported pack")


func test_build_info_commit_resolution_is_safe() -> void:
	assert_eq(BuildInfo.normalize_commit("abc1234\n"), "abc1234", "trailing newline stripped")
	assert_eq(BuildInfo.normalize_commit("  deadbeef  "), "deadbeef", "whitespace stripped")
	assert_eq(BuildInfo.normalize_commit("abc123\ndef456"), "abc123", "first line wins")
	assert_eq(BuildInfo.normalize_commit(""), "dev", "empty commit falls back")
	assert_eq(BuildInfo.normalize_commit("not a sha"), "dev", "non-hex commit rejected")
	assert_eq(BuildInfo.normalize_commit("ABC123"), "dev", "uppercase commit rejected")
	assert_eq(BuildInfo.normalize_commit("a".repeat(41)), "dev", "overlong commit rejected")

	var original_env: String = OS.get_environment(BuildInfo.COMMIT_ENV)
	OS.set_environment(BuildInfo.COMMIT_ENV, "abc1234")
	BuildInfo.reset_cache()
	assert_eq(BuildInfo.commit_short(), "abc1234", "WARS_OF_ZURNA_BUILD_COMMIT overrides git lookup")
	OS.set_environment(BuildInfo.COMMIT_ENV, "bad commit")
	BuildInfo.reset_cache()
	assert_eq(BuildInfo.commit_short(), "dev", "invalid env override falls back to dev")
	if original_env.is_empty():
		OS.unset_environment(BuildInfo.COMMIT_ENV)
	else:
		OS.set_environment(BuildInfo.COMMIT_ENV, original_env)
	BuildInfo.reset_cache()
	var current: String = BuildInfo.commit_short()
	assert_true(not current.is_empty(), "commit_short must never be empty")
	assert_eq(BuildInfo.normalize_commit(current), current, "commit_short is 'dev' or lowercase hex")
	_contains(BuildInfo.summary(), "commit %s" % current, "summary includes resolved commit")


func test_gitignore_covers_build_outputs() -> void:
	var gitignore: String = _read_text("res://.gitignore")
	var patterns: Array[String] = []
	for raw_line: String in gitignore.split("\n"):
		var line: String = raw_line.strip_edges()
		if not line.is_empty() and not line.begins_with("#"):
			patterns.append(line)
	for pattern: String in [".godot/", "build/", "*.pck", "WarsOfZurna.x86_64", "WarsOfZurnaServer.x86_64", "WarsOfZurna.exe"]:
		assert_true(patterns.has(pattern), ".gitignore must list '%s'" % pattern)
	for output_rel: String in [LINUX_OUTPUT, WINDOWS_OUTPUT, SERVER_OUTPUT, WEB_OUTPUT, WEB_ZIP_OUTPUT, ANDROID_OUTPUT, ANDROID_DEBUG_OUTPUT]:
		assert_true(output_rel.begins_with("build/"), "artifact %s must stay inside ignored build/" % output_rel)


func test_readme_and_release_docs_cover_clean_checkout_flow() -> void:
	var readme: String = _read_text("res://README.md")
	assert_true(readme.length() > 1000, "README.md must be present")
	for needle: String in [
		"Godot 4.8", "Quick start", "--import", "--skirmish", "tools/start_dedicated_server.sh",
		"tools/export_all.sh", "tools/release_smoke.sh", "docs/RELEASE.md",
		"docs/integration/release_export.md", "Known limitations", "Windows", SERVER_OUTPUT,
	]:
		_contains(readme, needle, "README.md")
	var release_doc: String = _read_text("res://docs/RELEASE.md")
	assert_true(release_doc.length() > 1500, "docs/RELEASE.md must be present")
	for needle: String in [
		LINUX_PRESET, WINDOWS_PRESET, SERVER_PRESET, LINUX_OUTPUT, WINDOWS_OUTPUT, SERVER_OUTPUT,
		"export_templates/4.8.stable", "Godot_v4.8-stable_export_templates.tpz",
		"--headless -- --port=", "rcedit", "application/modify_resources", "--export-pack",
		"tools/release_smoke.sh", "Exit codes", "Known limitations", "dedicated_server",
	]:
		_contains(release_doc, needle, "docs/RELEASE.md")
	var integration_doc: String = _read_text("res://docs/integration/release_export.md")
	assert_true(integration_doc.length() > 400, "docs/integration/release_export.md must be present")
	for needle: String in [LINUX_PRESET, WINDOWS_PRESET, SERVER_PRESET, "test_release_config.gd", "tools/release_smoke.sh"]:
		_contains(integration_doc, needle, "docs/integration/release_export.md")
	var credits: String = _read_text("res://docs/ASSET_CREDITS.md")
	assert_true(not credits.is_empty(), "docs/ASSET_CREDITS.md must remain present")


func test_release_manifest_script_is_executable_and_checksum_ready() -> void:
	assert_true(FileAccess.file_exists(RELEASE_MANIFEST), "tools/release_manifest.sh must exist")
	var abs_path: String = ProjectSettings.globalize_path(RELEASE_MANIFEST)
	var output: Array = []
	assert_eq(OS.execute("bash", PackedStringArray(["-n", abs_path]), output, true), 0,
		"bash -n release_manifest.sh failed: %s" % str(output))
	assert_eq(OS.execute("test", PackedStringArray(["-x", abs_path]), output, false), 0,
		"tools/release_manifest.sh must be executable")
	var script: String = _read_text(RELEASE_MANIFEST)
	assert_true(script.begins_with("#!/usr/bin/env bash"), "release_manifest.sh needs a bash shebang")
	for needle: String in [
		"set -euo pipefail", "SHA256SUMS", "BUILD_INFO.txt", "sha256sum", "shasum -a 256",
		"WarsOfZurna.x86_64", "WarsOfZurnaServer.x86_64", "WarsOfZurna.exe",
		"WarsOfZurna-web.zip", "WarsOfZurna-debug.apk", "android/",
		"WARS_OF_ZURNA_BUILD_COMMIT", "sha256sum -c release/SHA256SUMS", "unsigned portable release build",
	]:
		_contains(script, needle, "tools/release_manifest.sh")
	var all_script: String = _read_text("res://tools/export_all.sh")
	_contains(all_script, "tools/release_manifest.sh", "tools/export_all.sh next-step hint")


func test_release_workflow_defines_export_checksums_and_smoke_jobs() -> void:
	assert_true(FileAccess.file_exists(RELEASE_WORKFLOW), ".github/workflows/release.yml must exist")
	var workflow: String = _read_text(RELEASE_WORKFLOW)
	for needle: String in [
		"name: Release", "workflow_dispatch", "tags:", "v*", "release-export", "linux-server-smoke",
		"windows-smoke", "Godot 4.8 stable", "4.8-stable", "windows_release_x86_64.exe",
		"web_nothreads_release.zip", "android_debug.apk", "tools/export_web.sh", "tools/export_android.sh",
		"setup-java@v4", "WarsOfZurna-web.zip", "build/web/index.wasm", "tools/export_all.sh",
		"tools/release_manifest.sh", "sha256sum -c release/SHA256SUMS",
		"actions/upload-artifact@v4", "actions/download-artifact@v4", "wars-of-zurna-release",
		"build/WarsOfZurna.x86_64", "build/WarsOfZurnaServer.x86_64", "build/WarsOfZurna.exe",
		"build/release/SHA256SUMS", "build/release/BUILD_INFO.txt",
		"SMOKE_REBUILD: \"0\"", "tools/release_smoke.sh", "windows-latest",
		"continue-on-error: true", "run_windows_smoke", "WarsOfZurna.exe",
		"--quit-after", "--skirmish", "Get-FileHash",
	]:
		_contains(workflow, needle, ".github/workflows/release.yml")
	assert_true(FileAccess.file_exists(CI_WORKFLOW), ".github/workflows/ci.yml must remain present")
	var ci: String = _read_text(CI_WORKFLOW)
	for needle: String in ["fast-checks", "release-smoke", "tools/run_fast_checks.sh", "run_release_smoke"]:
		_contains(ci, needle, ".github/workflows/ci.yml")


func test_github_release_workflow_publishes_tagged_latest_outputs() -> void:
	var workflow: String = _read_text(RELEASE_WORKFLOW)
	for needle: String in [
		"prepare-release", "should_release", "publish_release", "contents: write",
		"branches:", "master", "git ls-remote", "refs/tags/", "release_title", "prerelease",
		"gh release create", "gh release upload", "gh release edit", "--latest", "--target",
		"ANDROID_KEYSTORE_BASE64", "ANDROID_KEY_ALIAS", "ANDROID_KEYSTORE_PASSWORD",
		"export_android.sh --release", "export_android.sh --debug",
		"GODOT_ANDROID_KEYSTORE_RELEASE_PATH", "editor_settings-4.8.tres",
		"RELEASE_ASSETS_SHA256SUMS", "release_body.md", "WarsOfZurna.apk", "WarsOfZurna-debug.apk",
		"WarsOfZurna-web.zip", "PAGES_URL", "build/android/*.apk",
		"RELEASE_NOTES_${VERSION}.md",
	]:
		_contains(workflow, needle, ".github/workflows/release.yml (publishing/tagging)")
	assert_false(workflow.contains("git add -A"), "release workflow never stages the whole worktree")


func test_pages_workflow_builds_and_deploys_webgl_to_github_pages() -> void:
	var pages_workflow: String = "res://.github/workflows/pages.yml"
	assert_true(FileAccess.file_exists(pages_workflow), ".github/workflows/pages.yml must exist")
	var workflow: String = _read_text(pages_workflow)
	for needle: String in [
		"name: Pages (WebGL)", "workflow_dispatch", "branches:", "master", "paths:",
		"tools/export_web.sh", "web_nothreads_release.zip", "build/web/index.html",
		"index.wasm", "index.pck", ".nojekyll", "*.import",
		"actions/upload-pages-artifact@v3", "actions/configure-pages@v5",
		"actions/deploy-pages@v4", "actions/download-artifact@v4",
		"github-pages", "pages: write", "id-token: write", "PAGES_TOKEN",
		"enablement", "github-pages", "gh-pages", "x-access-token",
		"Detect GitHub Pages enablement", "Pages disabled", "publish-gh-pages",
	]:
		_contains(workflow, needle, ".github/workflows/pages.yml")
	var doc: String = "res://docs/integration/github_release_pages.md"
	assert_true(FileAccess.file_exists(doc), "GitHub Release/Pages integration doc must exist")
	var doc_text: String = _read_text(doc)
	for needle: String in [
		"gh release create", "v1.1.0", "ANDROID_KEYSTORE_BASE64", "PAGES_TOKEN",
		"Settings", "Pages", "gh-pages", "https://sulincix-other.github.io/game-test/",
		"wss://", "Windows", "debug",
	]:
		_contains(doc_text, needle, "docs/integration/github_release_pages.md")


func test_release_docs_cover_artifacts_truth_and_limitations() -> void:
	var artifacts_doc: String = _read_text("res://docs/RELEASE_ARTIFACTS.md")
	assert_true(artifacts_doc.length() > 1200, "docs/RELEASE_ARTIFACTS.md must be present")
	for needle: String in [
		"WarsOfZurna.x86_64", "WarsOfZurnaServer.x86_64", "WarsOfZurna.exe", "SHA256SUMS",
		"BUILD_INFO.txt", "tools/export_all.sh", "tools/release_manifest.sh",
		"tools/release_smoke.sh", "release.yml", "windows-smoke", "unverified",
		"code signing", "installer", "Rollback",
	]:
		_contains(artifacts_doc, needle, "docs/RELEASE_ARTIFACTS.md")
	var checklist: String = _read_text("res://docs/RELEASE_CHECKLIST.md")
	for needle: String in [
		"release.yml", "ci.yml", "tools/release_manifest.sh", "SHA256SUMS",
		"Windows runtime", "not run", "Sign-off log",
	]:
		_contains(checklist, needle, "docs/RELEASE_CHECKLIST.md")
	var limits: String = _read_text("res://docs/KNOWN_LIMITATIONS.md")
	for needle: String in [
		"Windows", "unverified", "Command layer", "Hero RPG", "Performance",
		"release.yml", "Hosted CI", "installer",
	]:
		_contains(limits, needle, "docs/KNOWN_LIMITATIONS.md")
	var changelog: String = _read_text("res://docs/CHANGELOG.md")
	for needle: String in ["Unreleased after 1.0.0", "1.1.0", "1.0.0", "release", "0.1.0-prototype", "Keep a Changelog", "v1.0.0"]:
		_contains(changelog, needle, "docs/CHANGELOG.md")
	var release_notes: String = _read_text("res://docs/RELEASE_NOTES_1.1.0.md")
	assert_true(release_notes.length() > 800, "docs/RELEASE_NOTES_1.1.0.md must be present")
	for needle: String in ["Wars of Zurna 1.1.0", "Skirmish vs AI", "Multiplayer", "Known limitations", "Windows"]:
		_contains(release_notes, needle, "docs/RELEASE_NOTES_1.1.0.md")
	var old_release_notes: String = _read_text("res://docs/RELEASE_NOTES_1.0.0.md")
	assert_true(old_release_notes.length() > 800, "docs/RELEASE_NOTES_1.0.0.md remains available as history")
	var readiness: String = _read_text("res://docs/integration/release_readiness.md")
	assert_true(readiness.length() > 600, "docs/integration/release_readiness.md must be present")
	for needle: String in ["tools/release_manifest.sh", "release.yml", "Windows runtime", "/tmp/opencode/release_artifacts"]:
		_contains(readiness, needle, "docs/integration/release_readiness.md")
	var stale_claim: String = "No automated CI workflow exists"
	for path: String in [
		"res://README.md", "res://docs/RELEASE.md", "res://docs/RELEASE_CHECKLIST.md",
		"res://docs/TESTING.md", "res://docs/TECHNICAL_DESIGN.md", "res://docs/KNOWN_LIMITATIONS.md",
	]:
		assert_false(_read_text(path).contains(stale_claim), "%s must not claim no CI workflow exists" % path)
