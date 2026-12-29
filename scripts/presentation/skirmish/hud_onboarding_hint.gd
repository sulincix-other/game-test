class_name HudOnboardingHint
extends RefCounted
## Owns the first-match onboarding hint card: profile gate, pill construction,
## step navigation, visibility sync and the fade tween. Presentation only.

const WIDTH: float = 660.0
const BOTTOM_OFFSET: float = 254.0
const FADE_SECONDS: float = 0.18

var _active: bool = false
var _finished: bool = false
var _index: int = 0
var _pill: PanelContainer = null
var _kicker: Label = null
var _icon: TextureRect = null
var _label: Label = null
var _dots: Label = null
var _tween: Tween = null
var _host: CanvasLayer = null
var _hud_visible: bool = true
var _input_blocked: bool = false
var _is_multiplayer: bool = false

## Shows the card when this profile has not completed the sequence yet, the
## HUD is bound to a world and the environment is not headless.
func maybe_show(
	host: CanvasLayer, root: Control, enabled: bool, world_bound: bool,
	is_multiplayer: bool = false
) -> bool:
	_is_multiplayer = is_multiplayer
	if _active:
		_refresh_view()
		return true
	if _finished or not enabled:
		return false
	if not world_bound or host == null or not host.is_node_ready():
		return false
	if OnboardingHints.should_skip_for_environment():
		return false
	if OnboardingHints.has_seen_first_match_hints():
		_finished = true
		return false
	_host = host
	_begin(root)
	return _active

## Updates whether the active sequence uses online or local hint copy.
func set_multiplayer(is_multiplayer: bool) -> void:
	if _is_multiplayer == is_multiplayer:
		return
	_is_multiplayer = is_multiplayer
	if not _active:
		return
	var count: int = OnboardingHints.get_hint_count(_is_multiplayer)
	if _index >= count:
		_index = maxi(count - 1, 0)
	_refresh_view()

func is_multiplayer() -> bool:
	return _is_multiplayer

## Advances to the next hint; advancing past the last completes the sequence.
func advance() -> bool:
	if not _active:
		return false
	var count: int = OnboardingHints.get_hint_count(_is_multiplayer)
	if _index + 1 >= count:
		_finish()
		return true
	_index += 1
	_refresh_view()
	_animate_in()
	return true

## Dismisses the whole sequence and records the seen flag.
func dismiss() -> bool:
	if not _active:
		return false
	_finish()
	return true

func is_active() -> bool:
	return _active

func is_visible() -> bool:
	return _pill != null and _pill.visible

func get_index() -> int:
	return _index

func get_hint_text() -> String:
	if not _active:
		return ""
	return OnboardingHints.get_hint(_index, _is_multiplayer)

func get_pill() -> Control:
	return _pill

## Syncs card visibility with the current HUD visibility and input-block state.
func sync_visible(hud_visible: bool, input_blocked: bool) -> void:
	_hud_visible = hud_visible
	_input_blocked = input_blocked
	_apply_visibility()

func _apply_visibility() -> void:
	if _pill == null or not is_instance_valid(_pill):
		return
	_pill.visible = _hud_visible and _active and not _input_blocked

func kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null

func _begin(root: Control) -> void:
	_index = 0
	_active = true
	_finished = false
	_ensure_pill(root)
	_refresh_view()
	_animate_in()

func _finish() -> void:
	_active = false
	_finished = true
	OnboardingHints.mark_first_match_hints_seen()
	_apply_visibility()

func _ensure_pill(root: Control) -> void:
	if _pill != null and is_instance_valid(_pill):
		return
	var pill := PanelContainer.new()
	pill.name = "OnboardingHintPill"
	pill.mouse_filter = Control.MOUSE_FILTER_STOP
	pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pill.anchor_left = 0.5
	pill.anchor_right = 0.5
	pill.anchor_top = 1.0
	pill.anchor_bottom = 1.0
	var half_width: float = WIDTH * 0.5
	pill.offset_left = -half_width
	pill.offset_right = half_width
	pill.offset_top = -BOTTOM_OFFSET
	pill.offset_bottom = -BOTTOM_OFFSET
	pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pill.custom_minimum_size = Vector2(WIDTH, 0.0)
	pill.add_theme_stylebox_override(
		"panel",
		WarsOfZurnaTheme.panel_box(Color(0.045, 0.062, 0.086, 0.96), Color(0.82, 0.69, 0.43, 0.78), 10, 1, 10, 3.0)
	)
	pill.gui_input.connect(_on_gui_input)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 9)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 9)
	pill.add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)
	_icon = UiIconHelper.make_icon(&"ui.controls", 22)
	_icon.name = "HintIcon"
	header.add_child(_icon)
	_kicker = Label.new()
	_kicker.name = "HintKicker"
	_kicker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kicker.add_theme_font_override("font", WarsOfZurnaTheme.font(&"kicker"))
	_kicker.add_theme_color_override("font_color", Color(0.882, 0.753, 0.49, 0.95))
	WarsOfZurnaTheme.apply_scaled_font(_kicker, 11)
	header.add_child(_kicker)
	var skip_button := Button.new()
	skip_button.name = "HintDismissButton"
	skip_button.text = "Dismiss (Esc)"
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.mouse_filter = Control.MOUSE_FILTER_STOP
	skip_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	WarsOfZurnaTheme.apply_button_role(skip_button, &"GhostButton", 11)
	UiIconHelper.attach_icon_button(skip_button, &"ui.close", "Dismiss hint (Esc)", 14)
	skip_button.pressed.connect(dismiss)
	header.add_child(skip_button)
	_label = Label.new()
	_label.name = "HintText"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_color_override("font_color", Color(0.945, 0.925, 0.875, 1.0))
	WarsOfZurnaTheme.apply_scaled_font(_label, 15)
	column.add_child(_label)
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 8)
	column.add_child(footer)
	var interaction := Label.new()
	interaction.name = "HintInteraction"
	interaction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interaction.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	interaction.text = "Enter / Click — next · Esc — close"
	interaction.add_theme_color_override("font_color", Color(0.64, 0.7, 0.76, 0.9))
	WarsOfZurnaTheme.apply_scaled_font(interaction, 11)
	footer.add_child(interaction)
	_dots = Label.new()
	_dots.name = "HintCounter"
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.add_theme_color_override("font_color", Color(0.925, 0.855, 0.686, 1.0))
	WarsOfZurnaTheme.apply_scaled_font(_dots, 11)
	footer.add_child(_dots)
	_pill = pill
	_pill.visible = false
	root.add_child(pill)

func _refresh_view() -> void:
	if _pill == null:
		return
	var hints: Array[String] = OnboardingHints.get_hints(_is_multiplayer)
	var count: int = hints.size()
	if not _active or _index < 0 or _index >= count:
		_apply_visibility()
		return
	_kicker.text = "TIP %d / %d" % [_index + 1, count]
	_label.text = hints[_index]
	if _icon != null:
		_icon.texture = UiGlyphIcons.get_icon(OnboardingHints.get_hint_glyph(_index))
	_dots.text = "%d / %d" % [_index + 1, count]
	_apply_visibility()

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			advance()
			if _pill != null:
				_pill.accept_event()

func _animate_in() -> void:
	if _pill == null:
		return
	kill_tween()
	if OnboardingHints.is_reduce_motion_enabled() or _host == null or not _host.is_inside_tree():
		_pill.modulate = Color(1.0, 1.0, 1.0, 1.0)
		return
	_pill.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_tween = _host.create_tween()
	_tween.tween_property(_pill, "modulate:a", 1.0, FADE_SECONDS)
