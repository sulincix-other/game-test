extends SceneTree
## Visual QA screenshot harness (P2-07).
##
## Captures the primary UI surfaces and the skirmish HUD straight from a real
## X11/Wayland window so reviewers can eyeball layout, contrast and HUD
## readability without running a manual playthrough.
##
## Usage (needs a display; exits 0 and prints SCREENSHOTS_SKIPPED when headless):
##   DISPLAY=:0 godot --path <project> --script res://tools/capture_screenshots.gd
## Optional environment overrides:
##   WARS_OF_ZURNA_SHOT_DIR=<absolute output directory>
##   (default: /tmp/opencode/wars_of_zurna_screens)
##
## Design notes:
## - No pixel-diff / golden-image assertions: captures are advisory artifacts
##   for human review, so GPU/driver/font differences never fail CI.
## - Settings writes are redirected to a scratch user:// file; the player's
##   real settings and progress are never modified.
## - Output is written outside res:// so captures are never committed.

const DEFAULT_OUT_DIR: String = "/tmp/opencode/wars_of_zurna_screens"
const WINDOW_SIZE: Vector2i = Vector2i(1600, 900)
const SETTINGS_SAVE_OVERRIDE: String = "user://__wars_of_zurna_shots_scratch.cfg"
const MISSING_SETTINGS_PATH: String = "user://__wars_of_zurna_shots_missing.cfg"

## Ordered capture list. "frames" is how many process frames to let layout,
## tween and animation state settle before grabbing the viewport.
const SHOTS: Array[Dictionary] = [
	{"id": "01_main_menu", "scene": "res://scenes/menus/main_menu.tscn", "frames": 12},
	{"id": "02_nation_select", "scene": "res://scenes/menus/nation_select.tscn", "frames": 12},
	{"id": "03_game_setup", "scene": "res://scenes/menus/game_setup.tscn", "frames": 12},
	{"id": "04_settings_overlay", "scene": "res://scenes/ui/settings_overlay.tscn", "frames": 12, "setup": "settings"},
	{"id": "05_content_gallery", "scene": "res://scenes/bootstrap/content_gallery.tscn", "frames": 20},
	{"id": "06_skirmish_hud", "scene": "res://scenes/match/skirmish_match.tscn", "frames": 45, "setup": "match"},
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if _is_headless():
		print("SCREENSHOTS_SKIPPED reason=headless (set DISPLAY and rerun without --headless to capture)")
		quit(0)
		return
	var out_dir: String = OS.get_environment("WARS_OF_ZURNA_SHOT_DIR").strip_edges()
	if out_dir.is_empty():
		out_dir = DEFAULT_OUT_DIR
	var dir_error: Error = DirAccess.make_dir_recursive_absolute(out_dir)
	if dir_error != OK and not DirAccess.dir_exists_absolute(out_dir):
		print("SCREENSHOTS_FAILED reason=cannot_create_dir dir=%s error=%d" % [out_dir, int(dir_error)])
		quit(1)
		return
	GameSettings.set_save_path_override(SETTINGS_SAVE_OVERRIDE)
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	root.size = WINDOW_SIZE
	await process_frame
	await process_frame
	print("SCREENSHOTS_START dir=%s display=%s window=%dx%d" % [
		out_dir, DisplayServer.get_name(), root.size.x, root.size.y,
	])
	var captured: int = 0
	var failed: int = 0
	for shot: Dictionary in SHOTS:
		if await _capture_shot(shot, out_dir):
			captured += 1
		else:
			failed += 1
	GameSettings.set_save_path_override("")
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	print("SCREENSHOTS_DONE captured=%d failed=%d dir=%s" % [captured, failed, out_dir])
	await process_frame
	await process_frame
	quit(0 if failed == 0 else 1)


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless" or OS.has_feature("headless")


func _capture_shot(shot: Dictionary, out_dir: String) -> bool:
	var shot_id: String = String(shot.get("id", "shot"))
	var scene_path: String = String(shot.get("scene", ""))
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		print("SHOT_FAILED id=%s reason=scene_load_failed scene=%s" % [shot_id, scene_path])
		return false
	var setup: String = String(shot.get("setup", ""))
	if setup == "match":
		MatchSetupState.reset()
	var instance: Node = packed.instantiate() as Node
	if instance == null:
		print("SHOT_FAILED id=%s reason=instantiate_failed scene=%s" % [shot_id, scene_path])
		return false
	if shot_id == "01_main_menu" and "navigation_enabled" in instance:
		instance.set("navigation_enabled", false)
	root.add_child(instance)
	if setup == "settings" and instance.has_method("open"):
		instance.call("open", &"game")
	var settle_frames: int = int(shot.get("frames", 10))
	for _index: int in range(settle_frames):
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		print("SHOT_FAILED id=%s reason=empty_viewport_image" % shot_id)
		_release_instance(instance, setup)
		return false
	var path: String = "%s/%s.png" % [out_dir, shot_id]
	var save_error: Error = image.save_png(path)
	if save_error != OK:
		print("SHOT_FAILED id=%s reason=save_png_failed error=%d path=%s" % [shot_id, int(save_error), path])
		_release_instance(instance, setup)
		return false
	var bytes: int = 0
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file != null:
		bytes = file.get_length()
		file.close()
	print("SHOT %s path=%s size=%dx%d bytes=%d" % [shot_id, path, image.get_width(), image.get_height(), bytes])
	_release_instance(instance, setup)
	await process_frame
	await process_frame
	return true


func _release_instance(instance: Node, setup: String) -> void:
	if is_instance_valid(instance):
		instance.queue_free()
	if setup == "match":
		MatchSetupState.reset()
		EventBus.reset()
