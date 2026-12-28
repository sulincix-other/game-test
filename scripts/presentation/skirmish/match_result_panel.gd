class_name MatchResultPanel
extends VBoxContainer
## Rich result details hosted inside SkirmishHud's ResultOverlay: reason line,
## winner/team, map/seed/nation/hero meta, stat table and Rematch / Return to
## Menu buttons. Presentation-only: emits intent signals to the HUD/match.

signal rematch_requested()
signal return_to_menu_requested()

const COLOR_REASON := Color(0.925, 0.827, 0.573, 1.0)
const COLOR_TEXT := Color(0.898, 0.88, 0.82, 0.96)
const COLOR_MUTED := Color(0.68, 0.73, 0.79, 0.94)

var _built: bool = false
var _rows: Array[Dictionary] = []
var _reason_label: Label = null
var _winner_label: Label = null
var _meta_label: Label = null
var _stats_grid: GridContainer = null
var _stats_box: PanelContainer = null
var _stat_labels: Dictionary = {}
var _rematch_button: Button = null
var _return_button: Button = null
var _controller_hint: Label = null


func _ready() -> void:
	_build()


func _build() -> void:
	if _built or not is_node_ready():
		return
	_built = true
	theme = WarsOfZurnaTheme.get_theme()
	if not theme.changed.is_connected(_on_theme_changed):
		theme.changed.connect(_on_theme_changed)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	_reason_label = Label.new()
	_reason_label.name = "ReasonLabel"
	_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reason_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reason_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(_reason_label, 15)
	_reason_label.add_theme_color_override("font_color", COLOR_REASON)
	add_child(_reason_label)
	_winner_label = Label.new()
	_winner_label.name = "WinnerLabel"
	_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_winner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_winner_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_winner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(_winner_label, 13)
	_winner_label.add_theme_color_override("font_color", COLOR_TEXT)
	add_child(_winner_label)
	_meta_label = Label.new()
	_meta_label.name = "MetaLabel"
	_meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_meta_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_meta_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(_meta_label, 12)
	_meta_label.add_theme_color_override("font_color", COLOR_MUTED)
	add_child(_meta_label)
	_stats_box = PanelContainer.new()
	_stats_box.name = "StatsPanel"
	_stats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.058, 0.076, 0.72)
	style.border_color = Color(0.78, 0.635, 0.353, 0.22)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	_stats_box.add_theme_stylebox_override("panel", style)
	add_child(_stats_box)
	_stats_grid = GridContainer.new()
	_stats_grid.name = "StatsGrid"
	_stats_grid.columns = 2
	_stats_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats_grid.add_theme_constant_override("h_separation", 18)
	_stats_grid.add_theme_constant_override("v_separation", 2)
	_stats_box.add_child(_stats_grid)
	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons.add_theme_constant_override("separation", 12)
	add_child(buttons)
	_rematch_button = Button.new()
	_rematch_button.name = "RematchButton"
	_rematch_button.text = MatchResultModel.REMATCH_LABEL
	_rematch_button.custom_minimum_size = Vector2(170.0, 42.0)
	WarsOfZurnaTheme.apply_button_role(_rematch_button, &"PrimaryButton", 16)
	_rematch_button.pressed.connect(_on_rematch_pressed)
	buttons.add_child(_rematch_button)
	_return_button = Button.new()
	_return_button.name = "ReturnToMenuButton"
	_return_button.text = MatchResultModel.MENU_LABEL
	_return_button.custom_minimum_size = Vector2(170.0, 42.0)
	WarsOfZurnaTheme.apply_button_role(_return_button, &"GhostButton", 15)
	_return_button.pressed.connect(_on_return_pressed)
	buttons.add_child(_return_button)
	_controller_hint = Label.new()
	_controller_hint.name = "ControllerHint"
	_controller_hint.text = "[D-pad] Navigate   [A] Select   [B] Back"
	_controller_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controller_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controller_hint.add_theme_color_override("font_color", Color(0.93, 0.86, 0.68, 0.95))
	WarsOfZurnaTheme.apply_scaled_font(_controller_hint, 12)
	_controller_hint.visible = false
	add_child(_controller_hint)
	_rematch_button.focus_neighbor_right = _rematch_button.get_path_to(_return_button)
	_return_button.focus_neighbor_left = _return_button.get_path_to(_rematch_button)
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	visible = false


## Keyboard/gamepad users land on the primary result action when the panel
## becomes visible instead of having no focused control.
func _request_result_focus() -> void:
	if not _built or not visible or not is_visible_in_tree():
		return
	if _rematch_button == null or not _rematch_button.is_visible_in_tree():
		return
	var viewport: Viewport = get_viewport()
	if viewport != null:
		var owner: Control = viewport.gui_get_focus_owner()
		if owner != null and is_ancestor_of(owner):
			return
	_rematch_button.grab_focus()


func _input(event: InputEvent) -> void:
	if _controller_hint == null:
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_controller_hint.visible = visible
	elif event is InputEventKey or event is InputEventMouseButton:
		if event.is_pressed():
			_controller_hint.visible = false


func _on_visibility_changed() -> void:
	if visible:
		if _controller_hint != null:
			_controller_hint.visible = ControllerHintBar.is_gamepad_last_input()
		_request_result_focus.call_deferred()


func _on_theme_changed() -> void:
	WarsOfZurnaTheme.refresh_scaled_fonts(self)


## Applies a view built by [MatchResultModel.build_view].
func apply_view(view: Dictionary) -> void:
	_build()
	if not _built:
		return
	_reason_label.text = str(view.get("reason_text", ""))
	_winner_label.text = str(view.get("winner_text", ""))
	_meta_label.text = str(view.get("meta_text", ""))
	_meta_label.visible = not _meta_label.text.is_empty()
	_rematch_button.text = str(view.get("rematch_label", MatchResultModel.REMATCH_LABEL))
	_return_button.text = str(view.get("menu_label", MatchResultModel.MENU_LABEL))
	_rows.clear()
	for child: Node in _stats_grid.get_children():
		_stats_grid.remove_child(child)
		child.queue_free()
	_stat_labels.clear()
	var raw_rows: Variant = view.get("stats", [])
	if raw_rows is Array:
		for raw_row: Variant in raw_rows as Array:
			if raw_row is Dictionary:
				_rows.append((raw_row as Dictionary).duplicate(true))
				_add_stat_row(raw_row as Dictionary)
	_stats_box.visible = not _rows.is_empty()
	WarsOfZurnaTheme.refresh_scaled_fonts(self)
	visible = true
	_request_result_focus.call_deferred()


func _add_stat_row(row: Dictionary) -> void:
	var key: String = str(row.get("key", ""))
	var label := Label.new()
	label.name = "StatLabel_%s" % key
	label.text = str(row.get("label", key))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(label, 13)
	label.add_theme_color_override("font_color", COLOR_MUTED)
	_stats_grid.add_child(label)
	var value := Label.new()
	value.name = "StatValue_%s" % key
	value.text = str(row.get("value", MatchResultModel.UNAVAILABLE))
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(value, 13)
	value.add_theme_color_override("font_color", COLOR_TEXT)
	_stats_grid.add_child(value)
	_stat_labels[key] = value


func clear() -> void:
	if _built:
		visible = false


func get_reason_text() -> String:
	return _reason_label.text if _reason_label != null else ""


func get_winner_text() -> String:
	return _winner_label.text if _winner_label != null else ""


func get_meta_text() -> String:
	return _meta_label.text if _meta_label != null else ""


func get_stat_rows() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for row: Dictionary in _rows:
		copy.append(row.duplicate(true))
	return copy


func get_stat_value(key: String) -> String:
	var label: Label = _stat_labels.get(key) as Label
	return label.text if label != null else ""


func get_stat_row_count() -> int:
	return _rows.size()


func get_rematch_button() -> Button:
	return _rematch_button


func get_return_button() -> Button:
	return _return_button


## Controller glyph hint row (visible while a gamepad was the last input).
func get_controller_hint_label() -> Label:
	return _controller_hint


func _on_rematch_pressed() -> void:
	rematch_requested.emit()


func _on_return_pressed() -> void:
	return_to_menu_requested.emit()