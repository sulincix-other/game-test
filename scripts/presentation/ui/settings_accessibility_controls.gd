class_name SettingsAccessibilityControls
extends RefCounted
## Gamepad adjustment + post-rebuild focus restore helpers for SettingsOverlay.
##
## Kept separate from settings_overlay.gd so the overlay stays under the
## maintainability line budget. Pure UI plumbing: static helpers receive the
## overlay's control dictionaries and never touch gameplay state.


## Handles D-pad Left/Right on a focused slider or choice row (Godot's HSlider
## and OptionButton popup do not consume joypad buttons on their own in every
## build). Returns true when the event was consumed.
static func handle_joypad_adjust(
	event: InputEvent,
	owner: Control,
	sliders: Dictionary,
	choices: Dictionary,
	on_choice_selected: Callable
) -> bool:
	var joy: InputEventJoypadButton = event as InputEventJoypadButton
	if joy == null or not joy.pressed:
		return false
	var direction: float = 0.0
	if joy.button_index == JOY_BUTTON_DPAD_RIGHT:
		direction = 1.0
	elif joy.button_index == JOY_BUTTON_DPAD_LEFT:
		direction = -1.0
	if is_zero_approx(direction):
		return false
	if owner == null:
		return false
	for key: Variant in sliders.keys():
		if sliders[key] != owner:
			continue
		var slider: HSlider = owner as HSlider
		if slider == null:
			return false
		slider.value = clampf(slider.value + slider.step * direction, slider.min_value, slider.max_value)
		return true
	for key: Variant in choices.keys():
		if choices[key] != owner:
			continue
		var choice: OptionButton = owner as OptionButton
		if choice == null or choice.item_count <= 0 or choice.get_popup().visible:
			return false
		var next_index: int = posmod(choice.selected + int(direction), choice.item_count)
		if next_index != choice.selected and on_choice_selected.is_valid():
			on_choice_selected.call(key as StringName, next_index)
		return true
	return false


## Setting key owning [param owner] (used to restore focus after a text-size
## rebuild replaces the dynamic rows/controls).
static func focused_setting_key(
	owner: Control,
	choices: Dictionary,
	toggles: Dictionary,
	sliders: Dictionary,
	window_buttons: Dictionary
) -> StringName:
	if owner == null:
		return &""
	for key: Variant in choices.keys():
		if choices[key] == owner:
			return key as StringName
	for key: Variant in toggles.keys():
		if toggles[key] == owner:
			return key as StringName
	for key: Variant in sliders.keys():
		if sliders[key] == owner:
			return key as StringName
	for mode: Variant in window_buttons.keys():
		if window_buttons[mode] == owner:
			return &"window_mode"
	return &""


## Re-focuses the control for [param key] after a rebuild; returns true when a
## visible control accepted focus.
static func focus_setting_key(
	key: StringName,
	choices: Dictionary,
	toggles: Dictionary,
	sliders: Dictionary,
	window_buttons: Dictionary
) -> bool:
	if key == &"window_mode":
		for mode: Variant in window_buttons.keys():
			var mode_button: Button = window_buttons[mode] as Button
			if mode_button != null and mode_button.is_visible_in_tree():
				mode_button.grab_focus()
				return true
		return false
	var control: Control = choices.get(key, null) as Control
	if control == null:
		control = toggles.get(key, null) as Control
	if control == null:
		control = sliders.get(key, null) as Control
	if control != null and control.is_visible_in_tree():
		control.grab_focus()
		return true
	return false
