class_name KeyBindingCapture
extends RefCounted
## Modal "Press a key" capture dialog for key rebinding (presentation only).
##
## Builds a full-rect blocking layer on top of the Settings overlay root with a
## centered dialog: title, prompt, conflict status, Swap and Cancel buttons.
## Keyboard input is forwarded by the owner via [method handle_key_event];
## accepted rebinds, swaps and resets persist through [KeyBindingService].

signal keybinds_changed()
signal status_message(text: String)

var _layer: Control = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _prompt_label: Label = null
var _status_label: Label = null
var _swap_button: Button = null
var _cancel_button: Button = null
var _action: StringName = &""
var _conflict_event: InputEvent = null
var _conflict_action: StringName = &""


## Builds (or rebuilds, freeing any previous layer) the capture dialog inside
## [param host] using the current [WarsOfZurnaTheme] text scale. Cancels any
## active capture.
func build(host: Control) -> void:
	_cancel_silently()
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_panel = null
	_title_label = null
	_prompt_label = null
	_status_label = null
	_swap_button = null
	_cancel_button = null
	if host == null:
		return
	_layer = Control.new()
	_layer.name = "RebindCapture"
	_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.visible = false
	host.add_child(_layer)
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.name = "CaptureBackdrop"
	backdrop.color = Color(0.012, 0.02, 0.035, 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.name = "CaptureCenter"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.name = "CapturePanel"
	_panel.custom_minimum_size = Vector2(WarsOfZurnaTheme.scale_size(440.0), 0.0)
	_panel.add_theme_stylebox_override(
		"panel",
		WarsOfZurnaTheme.panel_box(
			Color(0.058, 0.075, 0.102, 0.99), Color(0.82, 0.69, 0.43, 0.92), 10, 1, 20, 6.0
		)
	)
	center.add_child(_panel)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 18)
	_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	_title_label = Label.new()
	_title_label.name = "CaptureTitleLabel"
	_title_label.theme_type_variation = &"CardTitleLabel"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(18))
	column.add_child(_title_label)
	_prompt_label = Label.new()
	_prompt_label.name = "CapturePromptLabel"
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt_label.add_theme_color_override("font_color", Color(0.89, 0.9, 0.88, 0.97))
	_prompt_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(14))
	column.add_child(_prompt_label)
	_status_label = Label.new()
	_status_label.name = "CaptureStatusLabel"
	_status_label.visible = false
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_color_override("font_color", WarsOfZurnaTheme.ERROR)
	_status_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(13))
	column.add_child(_status_label)
	var buttons := HBoxContainer.new()
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	_swap_button = Button.new()
	_swap_button.name = "CaptureSwapButton"
	_swap_button.text = "Swap binding"
	_swap_button.visible = false
	_swap_button.focus_mode = Control.FOCUS_ALL
	WarsOfZurnaTheme.apply_button_role(_swap_button, &"GhostButton", 13)
	_swap_button.pressed.connect(_on_swap_pressed)
	buttons.add_child(_swap_button)
	_cancel_button = Button.new()
	_cancel_button.name = "CaptureCancelButton"
	_cancel_button.text = "Cancel"
	_cancel_button.focus_mode = Control.FOCUS_ALL
	WarsOfZurnaTheme.apply_button_role(_cancel_button, &"PrimaryButton", 13)
	_cancel_button.pressed.connect(_on_cancel_pressed)
	buttons.add_child(_cancel_button)


## Frees the dialog layer (used when the overlay leaves the tree).
func dispose() -> void:
	_cancel_silently()
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_panel = null
	_title_label = null
	_prompt_label = null
	_status_label = null
	_swap_button = null
	_cancel_button = null


func is_active() -> bool:
	return not _action.is_empty()


func get_action() -> StringName:
	return _action


func get_title_text() -> String:
	return _title_label.text if _title_label != null else ""


func get_prompt_text() -> String:
	return _prompt_label.text if _prompt_label != null else ""


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func get_swap_button() -> Button:
	return _swap_button


func get_cancel_button() -> Button:
	return _cancel_button


func get_panel() -> PanelContainer:
	return _panel


## Opens the capture dialog for [param action]. Returns false for unknown actions.
func start(action: StringName) -> bool:
	if _layer == null or not KeyBindingService.has_action(action):
		return false
	_action = action
	_conflict_event = null
	_conflict_action = &""
	_title_label.text = "REBIND %s" % KeyBindingService.get_action_label(action).to_upper()
	_prompt_label.text = "Press a key. Esc cancels."
	_status_label.text = ""
	_status_label.visible = false
	_swap_button.text = "Swap binding"
	_swap_button.visible = false
	_panel.visible = true
	_layer.visible = true
	_cancel_button.grab_focus()
	return true


## Closes the dialog without changing any binding and reports the cancel.
func cancel() -> void:
	if not is_active():
		return
	_close_internal()
	status_message.emit("Rebind cancelled.")


## Performs the offered swap for the current conflict (if any).
func confirm_swap() -> bool:
	if not is_active() or _conflict_event == null:
		return false
	var action: StringName = _action
	var other_label: String = KeyBindingService.get_action_label(_conflict_action)
	var result: Dictionary = KeyBindingService.rebind(action, _conflict_event, true)
	if not bool(result.get("ok", false)):
		_show_status("Cannot swap: %s has no other binding." % other_label)
		return false
	KeyBindingService.save()
	_close_internal()
	status_message.emit("%s and %s swapped." % [
		KeyBindingService.get_action_label(action), other_label,
	])
	keybinds_changed.emit()
	return true


## Processes a pressed (non-echo) key event while capturing. Esc is handled by
## the owner before this call so the dialog can be cancelled without closing
## the overlay.
func handle_key_event(event: InputEventKey) -> void:
	if not is_active():
		return
	var action: StringName = _action
	var result: Dictionary = KeyBindingService.rebind(action, event, false)
	if bool(result.get("ok", false)):
		KeyBindingService.save()
		_close_internal()
		status_message.emit("%s rebound to %s." % [
			KeyBindingService.get_action_label(action),
			KeyBindingService.get_primary_key_label(action),
		])
		keybinds_changed.emit()
		return
	var reason: String = String(result.get("reason", ""))
	if reason == "conflict":
		_conflict_event = event.duplicate(true) as InputEvent
		_conflict_action = result.get("conflict_action", &"") as StringName
		var conflict_label: String = String(result.get("conflict_label", ""))
		var pressed_label: String = KeyBindingService.format_event_label(event)
		_show_status(
			"%s is already bound to %s. Pick another key or swap." % [pressed_label, conflict_label]
		)
		_swap_button.text = "Swap with %s" % conflict_label
		_swap_button.visible = true
		return
	_conflict_event = null
	_conflict_action = &""
	_swap_button.visible = false
	_show_status("That key cannot be bound. Press another key or Esc to cancel.")


## Closes the dialog without emitting any status message.
func cancel_silently() -> void:
	_close_internal()


func _on_swap_pressed() -> void:
	confirm_swap()


func _on_cancel_pressed() -> void:
	cancel()


func _show_status(message: String) -> void:
	if _status_label == null:
		return
	_status_label.text = message
	_status_label.visible = not message.is_empty()


func _close_internal() -> void:
	_action = &""
	_conflict_event = null
	_conflict_action = &""
	if _layer != null and is_instance_valid(_layer):
		_layer.visible = false


func _cancel_silently() -> void:
	_close_internal()
