extends "res://tests/framework/test_case.gd"
## Unit tests for accessibility options: UI scale, text size theme scaling,
## colorblind palettes/cues, reduced motion (camera snap + toast timing) and
## tooltip delay wiring.

const MISSING_PATH: String = "user://__missing_accessibility_test.cfg"
const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"
const TEST_BOUNDS := Rect2(-20.0, -17.0, 40.0, 20.0)


func before_each() -> void:
	GameSettings.load_settings(MISSING_PATH)
	WarsOfZurnaTheme.get_theme()


func after_each() -> void:
	GameSettings.load_settings(MISSING_PATH)
	WarsOfZurnaTheme.get_theme()
	get_scene_tree().root.content_scale_factor = 1.0


func test_ui_scale_and_tooltip_delay_apply_to_engine() -> void:
	var tree: SceneTree = get_scene_tree()
	assert_almost_eq(tree.root.content_scale_factor, 1.0, 0.001, "default UI scale is 1.0")
	assert_true(GameSettings.set_value(&"ui_scale", 1.25))
	GameSettings.apply_to_engine()
	assert_almost_eq(tree.root.content_scale_factor, 1.25, 0.001, "UI scale drives Window.content_scale_factor")
	GameSettings.set_value(&"ui_scale", 5.0)
	GameSettings.apply_to_engine()
	assert_almost_eq(tree.root.content_scale_factor, 1.3, 0.001, "UI scale clamps to 1.3 in engine")
	GameSettings.set_value(&"ui_scale", 1.0)
	GameSettings.apply_to_engine()
	assert_almost_eq(tree.root.content_scale_factor, 1.0, 0.001, "UI scale restored")
	# Tooltip delay is pushed into the engine project setting live.
	GameSettings.set_value(&"tooltip_delay_seconds", 1.25)
	GameSettings.apply_to_engine()
	assert_almost_eq(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", -1.0)), 1.25, 0.001, "tooltip delay applied")
	GameSettings.set_value(&"tooltip_delay_seconds", 9.0)
	GameSettings.apply_to_engine()
	assert_almost_eq(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", -1.0)), 2.0, 0.001, "tooltip delay clamps")
	GameSettings.reset_defaults(MISSING_PATH)
	assert_almost_eq(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", -1.0)), 0.35, 0.001, "reset restores tooltip delay")


func test_text_size_scales_shared_theme_in_place() -> void:
	var theme_default: Theme = WarsOfZurnaTheme.get_theme()
	assert_eq(theme_default.get_font_size(&"font_size", &"Label"), 15, "normal Label font 15")
	assert_eq(theme_default.get_font_size(&"font_size", &"Button"), 16, "normal Button font 16")
	assert_eq(theme_default.get_font_size(&"font_size", &"KickerLabel"), 12, "normal KickerLabel font 12")
	assert_eq(theme_default.get_font_size(&"font_size", &"CardTitleLabel"), 19, "normal CardTitleLabel font 19")
	assert_eq(theme_default.default_font_size, 15)
	assert_eq(WarsOfZurnaTheme.scale_font_size(15), 15, "normal scale identity")
	assert_almost_eq(WarsOfZurnaTheme.scale_size(34.0), 34.0, 0.001)
	# Large text (1.15x): same Theme object updates in place.
	GameSettings.set_value(&"text_size", GameSettings.TEXT_SIZE_LARGE)
	assert_almost_eq(GameSettings.get_text_size_scale(), 1.15, 0.001)
	var theme_large: Theme = WarsOfZurnaTheme.get_theme()
	assert_true(theme_large == theme_default, "theme object is mutated in place so live controls refresh")
	assert_eq(theme_large.get_font_size(&"font_size", &"Label"), 17, "Label 15 -> 17 at large")
	assert_eq(theme_large.get_font_size(&"font_size", &"Button"), 18, "Button 16 -> 18 at large")
	assert_eq(theme_large.get_font_size(&"font_size", &"KickerLabel"), 14, "Kicker 12 -> 14 at large")
	assert_eq(theme_large.get_font_size(&"font_size", &"CardTitleLabel"), 22, "CardTitle 19 -> 22 at large")
	assert_eq(theme_large.default_font_size, 17)
	assert_eq(WarsOfZurnaTheme.scale_font_size(15), 17)
	assert_eq(WarsOfZurnaTheme.scale_font_size(12), 14)
	assert_almost_eq(WarsOfZurnaTheme.scale_size(34.0), 39.0, 0.001)
	# Small text (0.9x).
	GameSettings.set_value(&"text_size", GameSettings.TEXT_SIZE_SMALL)
	var theme_small: Theme = WarsOfZurnaTheme.get_theme()
	assert_true(theme_small == theme_default, "same theme object at small")
	assert_eq(theme_small.get_font_size(&"font_size", &"Label"), 14, "Label 15 -> 14 at small")
	assert_eq(theme_small.get_font_size(&"font_size", &"Button"), 14, "Button 16 -> 14 at small")
	assert_eq(theme_small.get_font_size(&"font_size", &"KickerLabel"), 11, "Kicker 12 -> 11 at small")
	assert_eq(theme_small.get_font_size(&"font_size", &"KickerLabel"), WarsOfZurnaTheme.scale_font_size(12))
	# A Control using the theme sees the scaled size live, without re-assigning.
	var label := Label.new()
	label.text = "Sample"
	add_root_node(label)
	label.theme = WarsOfZurnaTheme.get_theme()
	await wait_physics_frames(1)
	assert_eq(label.get_theme_font_size("font_size"), 14, "control inherits small font size")
	GameSettings.set_value(&"text_size", GameSettings.TEXT_SIZE_LARGE)
	WarsOfZurnaTheme.get_theme()
	await wait_physics_frames(1)
	assert_eq(label.get_theme_font_size("font_size"), 17, "existing control updates live to large font")


func test_colorblind_palettes_are_distinct_and_cues_are_non_color() -> void:
	assert_eq(AccessibilityPalette.get_active_mode(), AccessibilityPalette.MODE_OFF)
	for mode: int in range(0, 5):
		var first: Color = AccessibilityPalette.team_color(1, mode)
		var second: Color = AccessibilityPalette.team_color(2, mode)
		assert_true(first != second, "mode %d has distinct team colors" % mode)
		assert_true(
			AccessibilityPalette.validity_color(true, mode) != AccessibilityPalette.validity_color(false, mode),
			"mode %d has distinct validity colors" % mode
		)
		assert_true(
			AccessibilityPalette.result_color(&"win", mode) != AccessibilityPalette.result_color(&"loss", mode),
			"mode %d has distinct result colors" % mode
		)
	var off_team: Color = AccessibilityPalette.team_color(2, AccessibilityPalette.MODE_OFF)
	var deutan_team: Color = AccessibilityPalette.team_color(2, AccessibilityPalette.MODE_DEUTERANOPIA)
	var protan_team: Color = AccessibilityPalette.team_color(2, AccessibilityPalette.MODE_PROTANOPIA)
	var tritan_team: Color = AccessibilityPalette.team_color(2, AccessibilityPalette.MODE_TRITANOPIA)
	var contrast_team: Color = AccessibilityPalette.team_color(2, AccessibilityPalette.MODE_HIGH_CONTRAST)
	assert_true(off_team != deutan_team, "deuteranopia swaps red for orange")
	assert_true(protan_team != deutan_team, "protanopia palette differs from deuteranopia")
	assert_true(tritan_team != protan_team and tritan_team != off_team, "tritanopia palette differs")
	assert_true(contrast_team.r > 0.9 and contrast_team.g > 0.5 and contrast_team.b < 0.2, "high contrast uses bright amber")
	assert_false(AccessibilityPalette.cues_enabled(AccessibilityPalette.MODE_OFF), "no extra cues when off")
	for mode: int in [1, 2, 3, 4]:
		assert_true(AccessibilityPalette.cues_enabled(mode), "cues enabled for mode %d" % mode)
		assert_eq(AccessibilityPalette.team_glyph(1, mode), "●", "team 1 circle glyph")
		assert_eq(AccessibilityPalette.team_glyph(2, mode), "▲", "team 2 triangle glyph")
		assert_eq(AccessibilityPalette.validity_glyph(true, mode), "✓")
		assert_eq(AccessibilityPalette.validity_glyph(false, mode), "✕")
		assert_eq(AccessibilityPalette.validity_pattern(true, mode), "solid")
		assert_eq(AccessibilityPalette.validity_pattern(false, mode), "hatched", "invalid cue uses hatch pattern")
		assert_eq(AccessibilityPalette.result_glyph(&"win", mode), "✓")
		assert_eq(AccessibilityPalette.result_glyph(&"loss", mode), "✕")
		assert_eq(AccessibilityPalette.result_glyph(&"draw", mode), "=")
	assert_eq(AccessibilityPalette.team_glyph(1, AccessibilityPalette.MODE_OFF), "", "no team glyph when off")
	assert_eq(AccessibilityPalette.validity_glyph(false, AccessibilityPalette.MODE_OFF), "")
	assert_eq(AccessibilityPalette.validity_pattern(false, AccessibilityPalette.MODE_OFF), "solid")
	assert_eq(AccessibilityPalette.team_shape(1), "circle")
	assert_eq(AccessibilityPalette.team_shape(2), "triangle")
	assert_eq(AccessibilityPalette.validity_color(true, AccessibilityPalette.MODE_OFF).g > 0.7, true, "off valid is green")
	assert_eq(AccessibilityPalette.normalize_outcome(&"victory"), &"win")
	assert_eq(AccessibilityPalette.normalize_outcome(&"defeat"), &"loss")
	assert_eq(AccessibilityPalette.normalize_mode(99), AccessibilityPalette.MODE_HIGH_CONTRAST)
	# Active mode follows the persisted setting and drives default arguments.
	GameSettings.set_value(&"colorblind_mode", GameSettings.COLORBLIND_PROTANOPIA)
	assert_eq(AccessibilityPalette.get_active_mode(), AccessibilityPalette.MODE_PROTANOPIA)
	assert_eq(AccessibilityPalette.team_color(2), AccessibilityPalette.team_color(2, AccessibilityPalette.MODE_PROTANOPIA))
	assert_eq(AccessibilityPalette.team_glyph(2), "▲")
	GameSettings.set_value(&"colorblind_mode", GameSettings.COLORBLIND_OFF)
	assert_eq(AccessibilityPalette.get_active_mode(), AccessibilityPalette.MODE_OFF)


func test_hud_accessibility_cues_toast_duration_and_reduced_motion() -> void:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish HUD scene loads")
	if packed == null:
		return
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	await wait_physics_frames(2)
	var feedback_label: Label = hud.get_node("%FeedbackLabel") as Label
	# Default mode: plain text, error gets a non-color cross cue.
	hud.show_feedback("Moving.", false)
	assert_eq(feedback_label.text, "Moving.", "normal toast has no glyph when colorblind mode off")
	assert_eq(hud.get_feedback_cue_glyph(), "")
	hud.show_feedback("Blocked.", true)
	assert_eq(feedback_label.text, "✕  Blocked.", "error toast prefixes a cross cue")
	assert_eq(hud.get_feedback_text(), "Blocked.", "raw feedback text unchanged")
	assert_eq(hud.get_feedback_cue_glyph(), "✕")
	# Colorblind mode swaps toast color and adds shape cues.
	GameSettings.set_value(&"colorblind_mode", GameSettings.COLORBLIND_DEUTERANOPIA)
	hud.show_feedback("Blocked.", true)
	var error_color: Color = feedback_label.get_theme_color("font_color")
	assert_eq(error_color, AccessibilityPalette.toast_color(true), "error toast uses palette color")
	hud.show_feedback("Moving.", false)
	var normal_color: Color = feedback_label.get_theme_color("font_color")
	assert_eq(normal_color, AccessibilityPalette.toast_color(false), "normal toast uses palette color")
	assert_true(feedback_label.text.begins_with("●  "), "circle cue on normal toast in colorblind mode")
	assert_true(normal_color != error_color, "normal and error toast colors stay distinct")
	var cue: Dictionary = hud.get_team_cue(1)
	assert_eq(String(cue.get("glyph", "")), "●", "team 1 cue glyph")
	assert_eq(String(cue.get("shape", "")), "circle")
	assert_eq(cue.get("color", Color.BLACK as Color) as Color, AccessibilityPalette.team_color(1), "team cue color from palette")
	var enemy_cue: Dictionary = hud.get_team_cue(2)
	assert_eq(String(enemy_cue.get("glyph", "")), "▲", "team 2 cue glyph")
	hud.hide_result()
	hud.show_result("VICTORY", "Enemy Town Center destroyed.")
	var cue_label: Label = hud.get_node_or_null("Root/ResultOverlay/ResultCenter/ResultPanel/ResultMargin/ResultColumn/ResultCueLabel") as Label
	assert_not_null(cue_label, "result cue label created in colorblind mode")
	if cue_label != null:
		assert_true(cue_label.visible, "result cue visible in colorblind mode")
		assert_eq(cue_label.text, "✓", "victory cue glyph")
		assert_eq(cue_label.get_theme_color("font_color"), AccessibilityPalette.result_color(&"win"), "victory palette color")
	var title_label: Label = hud.get_node("%ResultTitleLabel") as Label
	assert_eq(title_label.text, "VICTORY", "result title text unchanged by cue")
	hud.show_result("DEFEAT", "Town Center lost.")
	if cue_label != null:
		assert_eq(cue_label.text, "✕", "defeat cue glyph")
		assert_eq(cue_label.get_theme_color("font_color"), AccessibilityPalette.result_color(&"loss"))
	hud.hide_result()
	GameSettings.set_value(&"colorblind_mode", GameSettings.COLORBLIND_OFF)
	hud.show_result("VICTORY", "Enemy Town Center destroyed.")
	var off_title: Label = hud.get_node("%ResultTitleLabel") as Label
	assert_eq(off_title.get_theme_color("font_color"), AccessibilityPalette.result_color(&"win", 0), "off mode keeps original victory color")
	if cue_label != null:
		assert_false(cue_label.visible, "result cue hidden when colorblind mode off")
	# Toast duration + reduced motion timing.
	GameSettings.set_value(&"hud_toast_seconds", 6.0)
	GameSettings.set_value(&"reduced_motion", false)
	assert_almost_eq(hud.get_effective_toast_duration_seconds(), 6.0, 0.001, "toast duration follows setting")
	GameSettings.set_value(&"reduced_motion", true)
	assert_almost_eq(hud.get_effective_toast_duration_seconds(), 2.0, 0.001, "reduced motion caps toast duration")
	GameSettings.set_value(&"hud_toast_seconds", 2.0)
	assert_almost_eq(hud.get_effective_toast_duration_seconds(), 2.0, 0.001, "reduced motion never lengthens toasts")
	GameSettings.set_value(&"hud_toast_seconds", 4.0)
	GameSettings.set_value(&"reduced_motion", false)
	assert_almost_eq(hud.get_effective_toast_duration_seconds(), 4.0, 0.001)


func test_reduced_motion_camera_snaps_pan_and_zoom() -> void:
	var smooth_rig: RtsCameraController = _spawn_rig()
	smooth_rig.smooth_speed = 12.0
	smooth_rig.configure_bounds(TEST_BOUNDS)
	smooth_rig.set_focus_immediate(Vector3.ZERO)
	await wait_physics_frames(1)
	assert_almost_eq(smooth_rig.get_effective_smooth_speed(), 12.0, 0.001, "default smoothing keeps smooth_speed")
	smooth_rig.pan_by_world_offset(Vector3(6.0, 0.0, 2.0))
	await wait_physics_frames(1)
	var smooth_gap: float = smooth_rig.get_focus_point().distance_to(Vector3(6.0, 0.0, 2.0))
	assert_greater(smooth_gap, 0.5, "normal motion eases toward the pan target over a frame")
	var fast_rig: RtsCameraController = _spawn_rig()
	fast_rig.smooth_speed = 12.0
	fast_rig.configure_bounds(TEST_BOUNDS)
	GameSettings.set_value(&"reduced_motion", true)
	assert_almost_eq(fast_rig.get_effective_smooth_speed(), 0.0, 0.001, "reduced motion disables smoothing")
	fast_rig.set_focus_immediate(Vector3.ZERO)
	await wait_physics_frames(1)
	fast_rig.pan_by_world_offset(Vector3(6.0, 0.0, 2.0))
	await wait_physics_frames(1)
	assert_almost_eq(fast_rig.get_focus_point().x, 6.0, 0.001, "pan snaps to target in reduced motion")
	assert_almost_eq(fast_rig.get_focus_point().z, 2.0, 0.001, "pan snaps on both axes in reduced motion")
	var camera: Camera3D = fast_rig.get_camera()
	var start_distance: float = camera.position.length()
	fast_rig.zoom_by(2.0)
	await wait_physics_frames(1)
	var expected_distance: float = start_distance - fast_rig.get_zoom_step_at_distance(fast_rig.starting_distance) * 2.0
	assert_almost_eq(camera.position.length(), expected_distance, 0.05, "zoom snaps to target in reduced motion")
	fast_rig.zoom_by(-1.0)
	await wait_physics_frames(1)
	assert_almost_eq(
		camera.position.length(),
		expected_distance + fast_rig.get_zoom_step_at_distance(expected_distance),
		0.05, "zoom-out snaps in reduced motion"
	)
	# Turning reduced motion back off restores easing without restarting the rig.
	GameSettings.set_value(&"reduced_motion", false)
	assert_almost_eq(fast_rig.get_effective_smooth_speed(), 12.0, 0.001, "smoothing resumes live")
	fast_rig.pan_by_world_offset(Vector3(4.0, 0.0, 0.0))
	await wait_physics_frames(1)
	var resumed_gap: float = fast_rig.get_focus_point().distance_to(Vector3(10.0, 0.0, 2.0))
	assert_greater(resumed_gap, 0.5, "easing resumes after disabling reduced motion")


func _spawn_rig() -> RtsCameraController:
	var rig := RtsCameraController.new()
	rig.name = "AccessibilityTestCameraRig"
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	add_root_node(rig)
	return rig
