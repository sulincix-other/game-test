class_name MatchSetupBar
extends RefCounted
## Header strip on [NationSelect] that edits the pending match setup held in
## [MatchSetupState] (map size, map type + seed) and mirrors a read-only summary of the
## setup-only match rules from [GameSettings] (starting age, starting resources
## multiplier + the three rule toggles). Full rule controls live on the dedicated Game Setup page; this
## controller only builds and refreshes the existing nodes of the nation select
## header.

signal game_setup_requested()
signal map_size_changed(size_id: StringName)
signal seed_changed(seed: int)

## Matches MatchRoster.MAX_SEED; seeds are positive 32-bit integers.
const SEED_MAX: int = 2147483647
const SEED_ERROR_TOOLTIP: String = "Seed must be a whole number from 1 to 2147483647, or empty for Random."
## Read-only summary of the setup-only match rules (edited on Game Setup).
const SUMMARY_OPTION_ORDER: Array[StringName] = [
	&"fog_of_war_enabled", &"fog_start_explored", &"auto_attack_enabled",
]
const SUMMARY_OPTION_LABELS: Dictionary = {
	&"fog_of_war_enabled": "Fog of War",
	&"fog_start_explored": "Explored start",
	&"auto_attack_enabled": "Auto-attack",
}

var _game_setup_button: Button = null
var _summary_label: Label = null
var _map_size_row: HBoxContainer = null
var _map_size_buttons: Dictionary = {}
var _map_size_normal_style: StyleBoxFlat = null
var _map_size_hover_style: StyleBoxFlat = null
var _map_size_selected_style: StyleBoxFlat = null
var _seed_input: LineEdit = null
var _seed_roll_button: Button = null
var _seed_normal_style: StyleBoxFlat = null
var _seed_focus_style: StyleBoxFlat = null
var _seed_error_style: StyleBoxFlat = null
var _seed_error_active: bool = false
var _updating_seed_input: bool = false


## Binds to the nation select header nodes (via [param scene_root]) and builds
## the map size chips + refreshes every widget. Returns false when nodes are
## missing so the caller can report a broken scene.
func configure(scene_root: Node) -> bool:
	if scene_root == null:
		return false
	_game_setup_button = scene_root.get_node_or_null(^"%GameSetupButton") as Button
	_summary_label = scene_root.get_node_or_null(^"%SetupSummaryLabel") as Label
	_map_size_row = scene_root.get_node_or_null(^"%MapSizeRow") as HBoxContainer
	_seed_input = scene_root.get_node_or_null(^"%SeedInput") as LineEdit
	_seed_roll_button = scene_root.get_node_or_null(^"%SeedRollButton") as Button
	if (
		_game_setup_button == null or _summary_label == null or _map_size_row == null
		or _seed_input == null or _seed_roll_button == null
	):
		return false
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_label.custom_minimum_size = Vector2(540.0, 0.0)
	_build_map_size_buttons()
	_style_widgets()
	_connect_signals()
	refresh()
	return true


## Button that opens the dedicated pre-match Game Setup page.
func get_game_setup_button() -> Button:
	return _game_setup_button


## Current read-only match-rule summary text shown in the header.
func get_summary_text() -> String:
	return _summary_label.text if _summary_label != null else ""


## Label of the map archetype currently stored in [MatchSetupState].
func get_map_type_label() -> String:
	return MatchSetupState.get_map_type_label()


## Map size chip for a MapSizePreset id (null when unknown).
func get_map_size_button(size_id: StringName) -> Button:
	if not MapSizePreset.is_valid_size_id(size_id):
		return null
	return _map_size_buttons.get(size_id, null) as Button


func get_map_size_ids() -> Array[StringName]:
	return MapSizePreset.all_ids()


## Stores the next match's map size in MatchSetupState and refreshes chips.
func press_map_size(size_id: StringName) -> bool:
	if not MatchSetupState.set_map_size(size_id):
		return false
	_refresh_map_size_buttons()
	_refresh_setup_summary()
	map_size_changed.emit(size_id)
	return true


func get_seed_input() -> LineEdit:
	return _seed_input


func get_seed_roll_button() -> Button:
	return _seed_roll_button


## Parses seed text: empty/"Random" = 0 (rolled at Start), else 1..SEED_MAX.
## Returns {"valid": bool, "seed": int, "message": String}.
static func parse_seed_text(text: String) -> Dictionary:
	var stripped: String = text.strip_edges()
	if stripped.is_empty() or stripped.to_lower() == "random":
		return {"valid": true, "seed": 0, "message": ""}
	if not stripped.is_valid_int():
		return {"valid": false, "seed": 0, "message": "Enter a whole number, or leave empty for Random."}
	var value: int = stripped.to_int()
	if value <= 0:
		return {"valid": false, "seed": 0, "message": "Seed must be 1 or more (leave empty for Random)."}
	if value > SEED_MAX:
		return {"valid": false, "seed": 0, "message": "Seed must be %d or less." % SEED_MAX}
	return {"valid": true, "seed": value, "message": ""}


## Commits typed seed text into MatchSetupState; invalid text is rejected and
## the field reverts to the stored value with an error outline.
func commit_seed_text(text: String) -> bool:
	var parsed: Dictionary = parse_seed_text(text)
	if not bool(parsed["valid"]):
		_seed_error_active = true
		_refresh_seed_input()
		return false
	MatchSetupState.set_map_seed(int(parsed["seed"]))
	_seed_error_active = false
	_refresh_seed_input()
	_refresh_setup_summary()
	seed_changed.emit(int(parsed["seed"]))
	return true


## Draws a concrete random positive seed and shows it in the field. Clearing
## the field (or submitting "Random") switches back to Random (seed 0).
func press_seed_roll() -> bool:
	var rolled: int = MatchSetupState.resolve_random_seed()
	MatchSetupState.set_map_seed(rolled)
	_seed_error_active = false
	_refresh_seed_input()
	_refresh_setup_summary()
	seed_changed.emit(rolled)
	return true


## Re-reads MatchSetupState + GameSettings and refreshes every widget.
func refresh() -> void:
	_refresh_map_size_buttons()
	_refresh_seed_input()
	_refresh_setup_summary()


func refresh_summary() -> void:
	_refresh_setup_summary()


# ---------------------------------------------------------------------------
# Wiring
# ---------------------------------------------------------------------------

func _connect_signals() -> void:
	if not _game_setup_button.pressed.is_connected(_on_game_setup_pressed):
		_game_setup_button.pressed.connect(_on_game_setup_pressed)
	if not _seed_input.text_submitted.is_connected(_on_seed_text_submitted):
		_seed_input.text_submitted.connect(_on_seed_text_submitted)
	if not _seed_input.focus_exited.is_connected(_on_seed_focus_exited):
		_seed_input.focus_exited.connect(_on_seed_focus_exited)
	if not _seed_input.text_changed.is_connected(_on_seed_text_changed):
		_seed_input.text_changed.connect(_on_seed_text_changed)
	if not _seed_roll_button.pressed.is_connected(_on_seed_roll_pressed):
		_seed_roll_button.pressed.connect(_on_seed_roll_pressed)


func _on_game_setup_pressed() -> void:
	game_setup_requested.emit()


func _on_seed_text_submitted(text: String) -> void:
	commit_seed_text(text)


func _on_seed_focus_exited() -> void:
	if _seed_input != null:
		commit_seed_text(_seed_input.text)


func _on_seed_text_changed(_new_text: String) -> void:
	if _updating_seed_input or not _seed_error_active:
		return
	_seed_error_active = false
	_apply_seed_style()


func _on_seed_roll_pressed() -> void:
	press_seed_roll()


func _on_map_size_pressed(size_id: StringName) -> void:
	press_map_size(size_id)


# ---------------------------------------------------------------------------
# Widget builders & refresh
# ---------------------------------------------------------------------------

func _build_map_size_buttons() -> void:
	_map_size_normal_style = _make_chip_style(Color(0.086, 0.118, 0.155, 1.0), Color(0.78, 0.635, 0.353, 0.34))
	_map_size_hover_style = _make_chip_style(Color(0.125, 0.165, 0.212, 1.0), Color(0.9, 0.76, 0.48, 0.85))
	_map_size_selected_style = _make_chip_style(Color(0.79, 0.64, 0.35, 1.0), Color(0.98, 0.91, 0.72, 0.92))
	_seed_normal_style = _make_seed_style(Color(0.05, 0.07, 0.1, 1.0), Color(0.78, 0.635, 0.353, 0.5))
	_seed_focus_style = _make_seed_style(Color(0.06, 0.085, 0.12, 1.0), Color(0.94, 0.8, 0.52, 0.9))
	_seed_error_style = _make_seed_style(Color(0.13, 0.055, 0.055, 1.0), Color(0.96, 0.64, 0.54, 0.95))
	_clear_children(_map_size_row)
	_map_size_buttons.clear()
	for size_id: StringName in MapSizePreset.all_ids():
		var chip := Button.new()
		chip.name = "MapSize_%s" % String(size_id)
		chip.toggle_mode = true
		chip.focus_mode = Control.FOCUS_ALL
		chip.custom_minimum_size = Vector2(0, 28)
		WarsOfZurnaTheme.apply_scaled_font(chip, 12)
		chip.tooltip_text = "%s — %s" % [
			MapSizePreset.get_label(size_id),
			String((MapSizePreset.get_preset(size_id) as Dictionary).get("description", "")),
		]
		chip.pressed.connect(_on_map_size_pressed.bind(size_id))
		_map_size_row.add_child(chip)
		_map_size_buttons[size_id] = chip


func _style_widgets() -> void:
	_game_setup_button.add_theme_stylebox_override("normal", _map_size_normal_style)
	_game_setup_button.add_theme_stylebox_override("hover", _map_size_hover_style)
	_game_setup_button.add_theme_stylebox_override("pressed", _map_size_selected_style)
	_game_setup_button.add_theme_stylebox_override("focus", _seed_focus_style)
	for color_name: String in ["font_color", "font_hover_color", "font_focus_color"]:
		_game_setup_button.add_theme_color_override(color_name, Color(0.98, 0.89, 0.66, 1.0))
	_game_setup_button.add_theme_color_override("font_pressed_color", Color(0.08, 0.1, 0.13, 1.0))
	WarsOfZurnaTheme.apply_scaled_font(_seed_input, 13)
	_seed_input.add_theme_color_override("font_color", Color(0.91, 0.92, 0.9, 1.0))
	_seed_input.add_theme_color_override("font_placeholder_color", Color(0.66, 0.71, 0.76, 0.9))
	_seed_input.add_theme_color_override("caret_color", Color(0.98, 0.89, 0.66, 1.0))
	WarsOfZurnaTheme.apply_scaled_font(_seed_roll_button, 12)
	_seed_roll_button.add_theme_stylebox_override("normal", _map_size_normal_style)
	_seed_roll_button.add_theme_stylebox_override("hover", _map_size_hover_style)
	_seed_roll_button.add_theme_stylebox_override("pressed", _map_size_selected_style)
	_seed_roll_button.add_theme_stylebox_override("focus", _seed_focus_style)
	for color_name: String in ["font_color", "font_hover_color", "font_focus_color"]:
		_seed_roll_button.add_theme_color_override(color_name, Color(0.88, 0.9, 0.92, 1.0))
	_seed_roll_button.add_theme_color_override("font_pressed_color", Color(0.08, 0.1, 0.13, 1.0))


func _refresh_map_size_buttons() -> void:
	var current: StringName = MatchSetupState.get_map_size_id()
	for key: Variant in _map_size_buttons.keys():
		var size_id: StringName = key as StringName
		var chip: Button = _map_size_buttons[size_id] as Button
		var selected: bool = size_id == current
		chip.set_pressed_no_signal(selected)
		chip.text = MapSizePreset.get_short_label(size_id)
		chip.add_theme_stylebox_override("normal", _map_size_selected_style if selected else _map_size_normal_style)
		chip.add_theme_stylebox_override("hover", _map_size_selected_style if selected else _map_size_hover_style)
		chip.add_theme_stylebox_override("pressed", _map_size_selected_style)
		chip.add_theme_stylebox_override("hover_pressed", _map_size_selected_style)
		chip.add_theme_stylebox_override("focus", _seed_focus_style)
		var font_color: Color = Color(0.08, 0.1, 0.13, 1.0) if selected else Color(0.88, 0.9, 0.92, 1.0)
		for color_name: String in [
			"font_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color", "font_focus_color",
		]:
			chip.add_theme_color_override(color_name, font_color)


func _refresh_seed_input() -> void:
	if _seed_input == null:
		return
	var seed_value: int = MatchSetupState.get_map_seed()
	_updating_seed_input = true
	_seed_input.text = "" if seed_value <= 0 else str(seed_value)
	_updating_seed_input = false
	_seed_input.placeholder_text = "Random"
	if _seed_error_active:
		_seed_input.tooltip_text = SEED_ERROR_TOOLTIP
	else:
		_seed_input.tooltip_text = "Map seed — leave empty for Random (rolled when the match starts), type a positive number, or press Roll."
	_apply_seed_style()


func _apply_seed_style() -> void:
	if _seed_input == null:
		return
	var normal: StyleBoxFlat = _seed_error_style if _seed_error_active else _seed_normal_style
	var focus: StyleBoxFlat = _seed_error_style if _seed_error_active else _seed_focus_style
	_seed_input.add_theme_stylebox_override("normal", normal)
	_seed_input.add_theme_stylebox_override("focus", focus)
	_seed_input.add_theme_stylebox_override("read_only", normal)


func _refresh_setup_summary() -> void:
	if _summary_label == null:
		return
	var options: Dictionary = GameSettings.get_match_options()
	var parts: PackedStringArray = PackedStringArray()
	parts.append("Map Type: %s" % MatchSetupState.get_map_type_label())
	for key: StringName in SUMMARY_OPTION_ORDER:
		var enabled: bool = bool(options.get(String(key), false))
		parts.append("%s: %s" % [String(SUMMARY_OPTION_LABELS[key]), "On" if enabled else "Off"])
	parts.append("Starting Age: %s" % GameSettings.get_starting_age_label(options.get("starting_age_id", "")))
	parts.append("Starting Resources: %s" % GameSettings.get_starting_resources_label(options.get("starting_resources_multiplier", 1.0)))
	parts.append("AI: %s" % AiProfileCatalog.get_label(MatchSetupState.get_ai_profile_id()))
	_summary_label.text = "  ·  ".join(parts)
	_summary_label.tooltip_text = "Map type and setup-only match rules. Change them on the Game Setup page; they lock in when the match starts."


# ---------------------------------------------------------------------------
# Styling helpers
# ---------------------------------------------------------------------------

func _make_chip_style(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(7)
	box.content_margin_left = 9.0
	box.content_margin_right = 9.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 4.0
	return box


func _make_seed_style(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.content_margin_left = 9.0
	box.content_margin_right = 9.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 4.0
	return box


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
