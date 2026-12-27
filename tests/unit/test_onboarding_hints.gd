extends "res://tests/framework/test_case.gd"
## Unit tests for first-match onboarding hints: sequence shown once, persisted
## flag with a path override, Enter/Esc/click/dismiss controls, non-blocking
## behaviour and environment/disabled/reduced-motion skips.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"
const TEMP_ONBOARDING_PATH: String = "user://test_onboarding_hints.cfg"
const TEMP_SETTINGS_PATH: String = "user://test_onboarding_hints_settings.cfg"
const MISSING_SETTINGS_PATH: String = "user://__missing_onboarding_hints.cfg"
const TURKISH_CHARACTERS: String = "çğıöşüÇĞİÖŞÜ"


func before_each() -> void:
	OnboardingHints.set_save_path_override(TEMP_ONBOARDING_PATH)
	OnboardingHints.clear_seen()
	OnboardingHints.set_force_visible(true)
	KeyBindingService.reset_action(&"toggle_help")
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	var window: Window = get_scene_tree().root
	if window.size != Vector2i(1600, 900):
		window.size = Vector2i(1600, 900)


func after_each() -> void:
	KeyBindingService.reset_action(&"toggle_help")
	OnboardingHints.set_force_visible(false)
	OnboardingHints.set_save_path_override("")
	OnboardingHints.clear_seen()
	GameSettings.set_save_path_override("")
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	for path: String in [TEMP_ONBOARDING_PATH, TEMP_SETTINGS_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _spawn_hud() -> SkirmishHud:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_hud.tscn loads")
	if packed == null:
		return null
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	await wait_physics_frames(2)
	return hud


func _spawn_world_stub() -> Node3D:
	var world := Node3D.new()
	world.name = "StubWorld"
	add_root_node(world)
	return world


func _wait_frames(count: int) -> void:
	for _index: int in range(maxi(count, 1)):
		await get_scene_tree().process_frame


func _push_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await _wait_frames(1)


func _push_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await _wait_frames(1)


func _real_click(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	get_scene_tree().root.push_input(motion)
	await _wait_frames(1)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = position
		event.global_position = position
		if pressed:
			event.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_scene_tree().root.push_input(event)
		await _wait_frames(1)
	await _wait_frames(1)


func _pill_rect(hud: SkirmishHud) -> Rect2:
	var pill: Control = hud.get_onboarding_hint_pill()
	return pill.get_global_rect() if pill != null else Rect2()


func _find_label(node: Node, target_name: String) -> Label:
	if node == null:
		return null
	if node is Label and node.name == target_name:
		return node as Label
	for child: Node in node.get_children():
		var found: Label = _find_label(child, target_name)
		if found != null:
			return found
	return null


# ---------------------------------------------------------------------------
# Hint copy
# ---------------------------------------------------------------------------

func test_hint_sequence_is_data_driven_and_uses_live_keys() -> void:
	var hints: Array[String] = OnboardingHints.get_hints()
	assert_eq(hints.size(), 4, "four first-match hints")
	assert_eq(OnboardingHints.get_hint_count(), 4)
	assert_eq(OnboardingHints.get_hint(0), hints[0])
	assert_eq(OnboardingHints.get_hint(4), "", "out-of-range hint is empty")
	assert_eq(OnboardingHints.get_hint(-1), "", "negative hint index is empty")
	var joined: String = "\n".join(PackedStringArray(hints))
	for expected: String in [
		"Right-click to move and gather", "Town Center", "Campfire",
		"hero mode", "hero skills", "recall at the Town Center",
		"slaughters sheep", "Trees, rocks and mountains block movement",
		"combat log", "Help Codex",
	]:
		assert_true(joined.contains(expected), "hint copy mentions '%s'" % expected)
	assert_true(hints[1].contains(HelpContentBuilder.get_action_keys_text(&"toggle_hero_mode", "T")), "hint 2 reads the hero mode key from InputMap")
	assert_true(hints[1].contains("1–4"), "hint 2 names hero skill keys 1 to 4")
	assert_true(hints[2].contains(HelpContentBuilder.get_action_keys_text(&"carry_sheep", "Ctrl")), "hint 3 reads the carry modifier from InputMap")
	assert_true(hints[3].contains(HelpContentBuilder.get_action_keys_text(&"toggle_combat_log", "L")), "hint 4 reads the combat log key from InputMap")
	assert_true(hints[3].contains(HelpContentBuilder.get_action_keys_text(&"toggle_help", "F1")), "hint 4 reads the help key from InputMap")
	for hint: String in hints:
		assert_false(hint.contains("...") or hint.contains("…"), "hint has no ellipsis: %s" % hint)
		for character: String in TURKISH_CHARACTERS:
			assert_false(hint.contains(character), "hint has no Turkish characters: %s" % hint)


func test_hint_four_tracks_a_rebound_help_key() -> void:
	assert_true(KeyBindingService.has_action(&"toggle_help"), "KeyBindingService manages toggle_help")
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F9
	event.pressed = true
	var result: Dictionary = KeyBindingService.rebind(&"toggle_help", event)
	assert_true(bool(result.get("ok", false)), "toggle_help rebinds to F9: %s" % str(result))
	var hints: Array[String] = OnboardingHints.get_hints()
	assert_true(hints[3].contains("F9"), "hint 4 names the rebound Help key: %s" % hints[3])
	assert_false(hints[3].contains("F1"), "hint 4 drops the old Help key")
	assert_true(hints[3].contains("L"), "hint 4 still names the combat log key")
	assert_true(KeyBindingService.reset_action(&"toggle_help"), "reset toggle_help succeeds")
	assert_true(OnboardingHints.get_hints()[3].contains("F1"), "hint 4 returns to F1 after reset")


# ---------------------------------------------------------------------------
# First-match sequence, persistence and once-per-profile behaviour
# ---------------------------------------------------------------------------

func test_first_match_shows_sequence_once_and_persisted_flag_prevents_repeat() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	if hud == null:
		return
	assert_false(hud.is_onboarding_hint_active(), "no hints before a world is bound")
	var world: Node3D = _spawn_world_stub()
	hud.configure(world)
	await _wait_frames(1)
	assert_true(hud.is_onboarding_hint_active(), "first skirmish starts the hint sequence")
	assert_true(hud.is_onboarding_hint_visible(), "hint pill is visible")
	assert_eq(hud.get_onboarding_hint_index(), 0, "sequence starts at hint 1")
	assert_eq(hud.get_onboarding_hint_text(), OnboardingHints.get_hint(0), "first hint text matches the sequence")
	var pill: Control = hud.get_onboarding_hint_pill()
	assert_not_null(pill, "hint pill exists")
	if pill != null:
		assert_eq(pill.mouse_filter, Control.MOUSE_FILTER_STOP, "hint pill itself consumes clicks")
		assert_eq(pill.get_parent(), hud.get_hud_root(), "hint pill lives in the HUD root")
		var hint_label: Label = _find_label(pill, "HintText")
		assert_not_null(hint_label, "hint text label exists")
		if hint_label != null:
			assert_eq(hint_label.text, OnboardingHints.get_hint(0))
			assert_true(hint_label.autowrap_mode != TextServer.AUTOWRAP_OFF, "hint text wraps instead of clipping")
		var pill_rect: Rect2 = _pill_rect(hud)
		assert_true(Rect2(0, 0, 1600, 900).encloses(pill_rect), "hint pill fits 1600x900: %s" % str(pill_rect))
		var minimap_rect: Rect2 = (hud.get_node(^"%Minimap") as Control).get_global_rect()
		assert_false(pill_rect.intersects(minimap_rect), "hint pill never covers the minimap")
		var strip_rect: Rect2 = (hud.get_node(^"%MatchStrip") as Control).get_global_rect()
		assert_false(pill_rect.intersects(strip_rect), "hint pill never covers the objective strip")
		var top_right_rect: Rect2 = (hud.get_node(^"%TopRightBar") as Control).get_global_rect()
		assert_false(pill_rect.intersects(top_right_rect), "hint pill never covers the menu or chat bar")

	# Advance through every hint via the public API / Enter key path.
	for expected_index: int in range(1, 4):
		assert_true(hud.advance_onboarding_hint(), "advance returns true while hints are active")
		assert_eq(hud.get_onboarding_hint_index(), expected_index, "advance moves to hint %d" % (expected_index + 1))
		assert_eq(hud.get_onboarding_hint_text(), OnboardingHints.get_hint(expected_index))
		assert_false(OnboardingHints.has_seen_first_match_hints(), "seen flag is not written before the sequence completes")
		await _wait_frames(1)
	assert_true(hud.is_onboarding_hint_active(), "last hint is still showing before final advance")
	assert_true(hud.advance_onboarding_hint(), "final advance completes the sequence")
	assert_false(hud.is_onboarding_hint_active(), "sequence finishes after the last hint")
	assert_false(hud.is_onboarding_hint_visible(), "pill hides after completion")
	assert_true(OnboardingHints.has_seen_first_match_hints(), "seen flag persisted")
	var config := ConfigFile.new()
	assert_eq(config.load(TEMP_ONBOARDING_PATH), OK, "onboarding file written at the override path")
	assert_true(bool(config.get_value(OnboardingHints.SECTION, OnboardingHints.KEY_FIRST_MATCH_HINTS_SEEN, false)), "onboarding file holds the seen flag")
	assert_false(FileAccess.file_exists(TEMP_SETTINGS_PATH), "onboarding hints never write the GameSettings file")
	assert_false(hud.advance_onboarding_hint(), "advance is inert after completion")
	assert_false(hud.dismiss_onboarding_hints(), "dismiss is inert after completion")

	# A later skirmish with the same profile does not repeat the sequence.
	var second_hud: SkirmishHud = await _spawn_hud()
	if second_hud == null:
		return
	var second_world: Node3D = _spawn_world_stub()
	second_hud.configure(second_world)
	await _wait_frames(1)
	assert_false(second_hud.is_onboarding_hint_active(), "seen profile skips the hint sequence")
	assert_false(second_hud.is_onboarding_hint_visible(), "seen profile shows no pill")
	assert_false(second_hud.maybe_show_first_match_hints(), "explicit request also skips once seen")

	# Clearing the state lets the sequence appear again (test helper / profile reset).
	assert_true(OnboardingHints.clear_seen(), "clear_seen removes the onboarding file")
	assert_false(OnboardingHints.has_seen_first_match_hints(), "seen flag is gone after reset")
	var third_hud: SkirmishHud = await _spawn_hud()
	if third_hud == null:
		return
	third_hud.configure(_spawn_world_stub())
	await _wait_frames(1)
	assert_true(third_hud.is_onboarding_hint_active(), "cleared profile sees the hints again")


# ---------------------------------------------------------------------------
# Enter / Esc / click / dismiss controls and non-blocking behaviour
# ---------------------------------------------------------------------------

func test_enter_esc_click_and_dismiss_button_controls() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	if hud == null:
		return
	hud.configure(_spawn_world_stub())
	await _wait_frames(1)
	assert_true(hud.is_onboarding_hint_active(), "hints active after configure")
	assert_true(hud.is_hud_visible(), "HUD visible before interacting with hints")
	assert_false(hud.get_hud_hidden_hint().visible, "hidden-HUD hint stays hidden")

	# Enter advances.
	await _push_key(KEY_ENTER)
	assert_eq(hud.get_onboarding_hint_index(), 1, "Enter advances to the next hint")
	assert_true(hud.is_hud_visible(), "Enter on a hint never toggles HUD visibility")
	assert_true(hud.get_hud_root().visible, "HUD root stays visible")
	assert_false(hud.is_combat_log_open(), "Enter on a hint does not open the combat log")

	# ui_accept action advances too.
	await _push_action(&"ui_accept")
	assert_eq(hud.get_onboarding_hint_index(), 2, "ui_accept advances to the next hint")

	# A real left click on the pill advances.
	var pill_center: Vector2 = _pill_rect(hud).get_center()
	await _real_click(pill_center)
	assert_eq(hud.get_onboarding_hint_index(), 3, "clicking the hint pill advances to the last hint")
	assert_true(hud.is_onboarding_hint_active(), "sequence still active on the last hint")
	assert_true(hud.is_hud_visible(), "clicking the hint pill does not change HUD visibility")

	# Esc dismisses the whole sequence and persists the seen flag.
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_onboarding_hint_active(), "Esc dismisses the hint sequence")
	assert_false(hud.is_onboarding_hint_visible(), "pill hides after Esc dismiss")
	assert_true(OnboardingHints.has_seen_first_match_hints(), "Esc dismiss persists the seen flag")
	assert_true(hud.is_hud_visible(), "Esc on a hint does not toggle HUD visibility")
	assert_false(hud.is_combat_log_open(), "Esc on a hint does not open the combat log")

	# Hiding the HUD temporarily hides the pill and blocks hint input; restoring
	# the HUD brings the same hint back. Focus is never stolen from commands.
	OnboardingHints.clear_seen()
	var hud_two: SkirmishHud = await _spawn_hud()
	if hud_two == null:
		return
	hud_two.configure(_spawn_world_stub())
	await _wait_frames(1)
	assert_true(hud_two.is_onboarding_hint_active(), "second HUD starts hints again after clear")
	hud_two.set_hud_visible(false)
	assert_false(hud_two.is_onboarding_hint_visible(), "pill hides with the rest of the HUD")
	await _push_key(KEY_ENTER)
	assert_eq(hud_two.get_onboarding_hint_index(), 0, "Enter is ignored while the HUD is hidden")
	assert_false(OnboardingHints.has_seen_first_match_hints(), "no seen flag written while hidden")
	hud_two.set_hud_visible(true)
	await _wait_frames(1)
	assert_true(hud_two.is_onboarding_hint_visible(), "pill returns with the HUD")
	assert_eq(hud_two.get_onboarding_hint_index(), 0, "hint index is preserved while hidden")

	# Pause-menu input blocking hides the pill without completing the sequence.
	hud_two.set_input_blocked(true)
	assert_false(hud_two.is_onboarding_hint_visible(), "pill hides while HUD input is blocked")
	assert_true(hud_two.is_onboarding_hint_active(), "sequence stays active while blocked")
	hud_two.set_input_blocked(false)
	assert_true(hud_two.is_onboarding_hint_visible(), "pill returns when input is unblocked")

	# The pill's own Dismiss button dismisses immediately.
	var dismiss_button: Button = hud_two.get_onboarding_hint_pill().find_child("HintDismissButton", true, false) as Button
	assert_not_null(dismiss_button, "dismiss button exists on the pill")
	if dismiss_button != null:
		assert_eq(dismiss_button.focus_mode, Control.FOCUS_NONE, "dismiss button never steals keyboard focus from gameplay")
		dismiss_button.pressed.emit()
	await _wait_frames(1)
	assert_false(hud_two.is_onboarding_hint_active(), "Dismiss button ends the sequence")
	assert_false(hud_two.is_onboarding_hint_visible(), "pill hides after Dismiss")
	assert_true(OnboardingHints.has_seen_first_match_hints(), "Dismiss persists the seen flag")
	assert_true(hud_two.is_hud_visible(), "Dismiss leaves the HUD visible")

	# Chat focus keeps Enter for sending messages instead of advancing hints.
	OnboardingHints.clear_seen()
	var hud_three: SkirmishHud = await _spawn_hud()
	if hud_three == null:
		return
	hud_three.configure(_spawn_world_stub())
	await _wait_frames(1)
	var chat_input: LineEdit = hud_three.get_node(^"%ChatInput") as LineEdit
	if chat_input != null:
		chat_input.grab_focus()
		await _wait_frames(1)
		await _push_action(&"ui_accept")
		chat_input.release_focus()
		await _wait_frames(1)
		assert_true(hud_three.is_onboarding_hint_active(), "hint sequence survives Enter typed into chat")
		assert_eq(hud_three.get_onboarding_hint_index(), 0, "Enter while typing in chat does not advance hints")
		assert_false(OnboardingHints.has_seen_first_match_hints(), "Enter while typing in chat does not dismiss hints")


# ---------------------------------------------------------------------------
# Skip rules
# ---------------------------------------------------------------------------

func test_skip_when_disabled_seen_or_headless_without_force() -> void:
	# Headless test runner skips hints unless a test forces them on.
	OnboardingHints.set_force_visible(false)
	assert_true(OnboardingHints.is_headless_environment(), "suite runs headless")
	assert_true(OnboardingHints.should_skip_for_environment(), "headless environment skips hints by default")
	var headless_hud: SkirmishHud = await _spawn_hud()
	if headless_hud == null:
		return
	headless_hud.configure(_spawn_world_stub())
	await _wait_frames(1)
	assert_false(headless_hud.is_onboarding_hint_active(), "headless HUD does not auto-show hints")
	assert_false(headless_hud.is_onboarding_hint_visible(), "no pill is visible in headless runs")
	assert_false(headless_hud.maybe_show_first_match_hints(), "explicit request is skipped in headless runs")
	assert_false(OnboardingHints.has_seen_first_match_hints(), "skipped hints do not mark the profile as seen")

	# Forced on: the public HUD switch can still disable hints.
	OnboardingHints.set_force_visible(true)
	assert_false(OnboardingHints.should_skip_for_environment(), "forced environment shows hints")
	var disabled_hud: SkirmishHud = await _spawn_hud()
	if disabled_hud == null:
		return
	disabled_hud.onboarding_hints_enabled = false
	disabled_hud.configure(_spawn_world_stub())
	await _wait_frames(1)
	assert_false(disabled_hud.is_onboarding_hint_active(), "disabled hints do not show")
	assert_false(disabled_hud.is_onboarding_hint_visible(), "disabled hints show no pill")
	assert_false(OnboardingHints.has_seen_first_match_hints(), "disabled hints do not write the seen flag")

	# Already seen profile.
	assert_true(OnboardingHints.mark_first_match_hints_seen(), "mark seen succeeds")
	var seen_hud: SkirmishHud = await _spawn_hud()
	if seen_hud == null:
		return
	seen_hud.configure(_spawn_world_stub())
	await _wait_frames(1)
	assert_false(seen_hud.is_onboarding_hint_active(), "seen profile skips hints")
	assert_false(seen_hud.is_onboarding_hint_visible(), "seen profile renders no pill")

	# No world bound (bare HUD) never shows hints.
	OnboardingHints.clear_seen()
	var bare_hud: SkirmishHud = await _spawn_hud()
	if bare_hud == null:
		return
	assert_false(bare_hud.is_onboarding_hint_active(), "bare HUD without a world shows no hints")
	assert_false(bare_hud.maybe_show_first_match_hints(), "maybe_show needs a bound world")
	assert_false(OnboardingHints.has_seen_first_match_hints(), "no seen flag without showing")


# ---------------------------------------------------------------------------
# Reduced motion
# ---------------------------------------------------------------------------

func test_reduced_motion_skips_the_hint_fade() -> void:
	if not GameSettings.KEYS.has(&"reduced_motion"):
		assert_false(true, "GameSettings.reduced_motion key is expected for the reduced-motion check")
		return
	assert_true(GameSettings.set_value(&"reduced_motion", true), "reduced_motion can be enabled")
	assert_true(OnboardingHints.is_reduce_motion_enabled(), "helper reports reduced motion")
	var hud: SkirmishHud = await _spawn_hud()
	if hud == null:
		return
	hud.configure(_spawn_world_stub())
	await _wait_frames(1)
	assert_true(hud.is_onboarding_hint_active(), "hints still appear with reduced motion")
	var pill: Control = hud.get_onboarding_hint_pill()
	assert_not_null(pill, "pill exists")
	if pill != null:
		assert_almost_eq(pill.modulate.a, 1.0, 0.001, "reduced motion shows the pill at full opacity immediately")
	assert_true(hud.advance_onboarding_hint(), "advance works with reduced motion")
	if pill != null:
		assert_almost_eq(pill.modulate.a, 1.0, 0.001, "next hint also appears without a fade")

	# With motion allowed the hint starts transparent and fades in.
	OnboardingHints.clear_seen()
	assert_true(GameSettings.set_value(&"reduced_motion", false), "reduced_motion can be disabled")
	assert_false(OnboardingHints.is_reduce_motion_enabled(), "helper reports motion allowed")
	var animated_hud: SkirmishHud = await _spawn_hud()
	if animated_hud == null:
		return
	animated_hud.configure(_spawn_world_stub())
	await _wait_frames(1)
	assert_true(animated_hud.is_onboarding_hint_active(), "hints appear with motion allowed")
	var animated_pill: Control = animated_hud.get_onboarding_hint_pill()
	if animated_pill != null:
		assert_true(animated_pill.modulate.a < 0.5, "motion-allowed hint starts its fade below full opacity, got %.2f" % animated_pill.modulate.a)
		await get_scene_tree().create_timer(0.45).timeout
		assert_true(animated_pill.modulate.a > 0.9, "motion-allowed fade reaches full opacity, got %.2f" % animated_pill.modulate.a)