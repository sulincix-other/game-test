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


func _ready() -> void:
	_build()


func _build() -> void:
	if _built or not is_node_ready():
		return
	_built = true
	theme = BannerfallTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	_reason_label = Label.new()
	_reason_label.name = "ReasonLabel"
	_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reason_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reason_label.add_theme_font_size_override("font_size", 15)
	_reason_label.add_theme_color_override("font_color", COLOR_REASON)
	add_child(_reason_label)
	_winner_label = Label.new()
	_winner_label.name = "WinnerLabel"
	_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_winner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_winner_label.add_theme_font_size_override("font_size", 13)
	_winner_label.add_theme_color_override("font_color", COLOR_TEXT)
	add_child(_winner_label)
	_meta_label = Label.new()
	_meta_label.name = "MetaLabel"
	_meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_meta_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meta_label.add_theme_font_size_override("font_size", 11)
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
	BannerfallTheme.apply_button_role(_rematch_button, &"PrimaryButton", 16)
	_rematch_button.pressed.connect(_on_rematch_pressed)
	buttons.add_child(_rematch_button)
	_return_button = Button.new()
	_return_button.name = "ReturnToMenuButton"
	_return_button.text = MatchResultModel.MENU_LABEL
	_return_button.custom_minimum_size = Vector2(170.0, 42.0)
	BannerfallTheme.apply_button_role(_return_button, &"GhostButton", 15)
	_return_button.pressed.connect(_on_return_pressed)
	buttons.add_child(_return_button)
	visible = false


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
	visible = true


func _add_stat_row(row: Dictionary) -> void:
	var key: String = str(row.get("key", ""))
	var label := Label.new()
	label.name = "StatLabel_%s" % key
	label.text = str(row.get("label", key))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", COLOR_MUTED)
	_stats_grid.add_child(label)
	var value := Label.new()
	value.name = "StatValue_%s" % key
	value.text = str(row.get("value", MatchResultModel.UNAVAILABLE))
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value.add_theme_font_size_override("font_size", 13)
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


func _on_rematch_pressed() -> void:
	rematch_requested.emit()


func _on_return_pressed() -> void:
	return_to_menu_requested.emit()