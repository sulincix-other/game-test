class_name GameSetup
extends Control
## Dedicated pre-match Game Setup page (reachable from the nation select
## screen). Owns the setup-only match options — Starting Age, Starting
## Resources, Fog of War, Map starts explored, Auto-attack — plus the next match's map size, seed and
## AI opponent profile (persisted in [MatchSetupState]).
##
## Match rules persist through [GameSettings] (validated + saved immediately)
## and are snapshotted into [MatchSetupState] when a match starts, so this page
## is the single place to change them and the in-match pause Settings overlay
## never exposes them. Map size + seed live in [MatchSetupState] so nation
## select and this page always mirror the same pending match setup.

signal back_requested()
signal map_select_requested()
signal navigation_requested(scene_path: String)
signal option_changed(key: StringName, value: Variant)
signal map_size_changed(size_id: StringName)
signal seed_changed(seed: int)

const SCENE_NATION_SELECT: String = "res://scenes/menus/nation_select.tscn"
const SCENE_MAP_SELECT: String = "res://scenes/menus/map_select.tscn"
const DESIGN_SIZE: Vector2 = Vector2(1600.0, 900.0)
const SEED_MAX: int = 2147483647
const OPTION_KEYS: Array[StringName] = [
	&"fog_of_war_enabled", &"fog_start_explored", &"auto_attack_enabled",
]
const OPTION_SPECS: Array[Dictionary] = [
	{
		"key": &"fog_of_war_enabled",
		"label": "Fog of War",
		"helper": "Hide areas outside your vision; explored ground stays dimmed.",
	},
	{
		"key": &"fog_start_explored",
		"label": "Map starts explored",
		"helper": "Reveal the whole map at start (enemies still need vision). Applies while Fog of War is on.",
	},
	{
		"key": &"auto_attack_enabled",
		"label": "Auto-attack",
		"helper": "Idle soldiers engage enemy units within vision.",
	},
]
const SEED_EMPTY_HELP: String = "Leave empty or press Random to roll a fresh seed when the match starts. Or enter a whole number from 1 to 2147483647."
const STARTING_AGE_HELPER: String = "Begin the match in this age."
const STARTING_RESOURCES_HELPER: String = "Scales starting wood, stone, gold and food (with nation bonuses). 1x = default."

const COLOR_TEXT: Color = Color(0.91, 0.92, 0.9, 1.0)
const COLOR_DIM: Color = Color(0.68, 0.73, 0.78, 0.96)
const COLOR_BRASS: Color = Color(0.86, 0.74, 0.46, 1.0)
const COLOR_BRASS_BRIGHT: Color = Color(0.98, 0.89, 0.66, 1.0)

# Public test/automation switch: tests disable it so navigation only emits.
var navigation_enabled: bool = true

var _option_buttons: Dictionary = {}
var _starting_age_buttons: Dictionary = {}
var _starting_resources_buttons: Dictionary = {}
var _map_size_buttons: Dictionary = {}
var _ai_profile_buttons: Dictionary = {}
var _options_column: VBoxContainer = null
var _map_size_row: HBoxContainer = null
var _ai_profile_row: HBoxContainer = null
var _ai_profile_description: Label = null
var _seed_input: LineEdit = null
var _seed_random_button: Button = null
var _seed_roll_button: Button = null
var _seed_error_label: Label = null
var _map_size_description: Label = null
var _summary_label: Label = null
var _map_type_preview: MapPreview = null
var _map_type_name: Label = null
var _map_type_description: Label = null
var _map_type_tags_row: HFlowContainer = null
var _map_type_button: Button = null
var _back_button: Button = null
var _seed_normal_style: StyleBoxFlat = null
var _seed_focus_style: StyleBoxFlat = null
var _seed_error_style: StyleBoxFlat = null
var _updating_seed_input: bool = false
var _seed_error_active: bool = false
var _refs_ready: bool = false


func _ready() -> void:
	theme = WarsOfZurnaTheme.get_theme()
	WarsOfZurnaTheme.bind_text_size_refresh(self)
	_ensure_refs()
	if not _refs_ready:
		return
	ControllerHintBar.attach(self, ControllerHintBar.standard_hints())
	_build_option_rows()
	_build_map_size_buttons()
	_build_ai_profile_buttons()
	_style_widgets()
	_connect_signals()
	_apply_responsive_canvas()
	refresh_setup()
	if _back_button != null:
		_back_button.grab_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_responsive_canvas()
		queue_redraw()


## Paints the same slate backdrop, heraldic halo, banners and brass frame as
## the nation select screen.
func _draw() -> void:
	var width: float = maxf(size.x, 1.0)
	var height: float = maxf(size.y, 1.0)
	var top := Color(0.072, 0.102, 0.14, 1.0)
	var bottom := Color(0.026, 0.038, 0.056, 1.0)
	draw_rect(Rect2(0.0, 0.0, width, height), bottom)
	var bands: int = 28
	for index: int in range(bands):
		var t: float = float(index) / float(bands - 1)
		draw_rect(
			Rect2(0.0, height * float(index) / float(bands), width, height / float(bands) + 1.0),
			top.lerp(bottom, t)
		)
	for index: int in range(9):
		var t: float = float(index) / 9.0
		draw_circle(
			Vector2(width * 0.36, height * 0.06),
			width * 0.3 * (1.0 - t * 0.78),
			Color(0.86, 0.67, 0.34, 0.016)
		)
	for side: int in range(2):
		var origin_x: float = 0.0 if side == 0 else width
		var direction: float = 1.0 if side == 0 else -1.0
		for stripe: int in range(3):
			var offset: float = float(stripe) * 46.0
			var band := PackedVector2Array([
				Vector2(origin_x + direction * (offset - 60.0), 0.0),
				Vector2(origin_x + direction * (offset - 6.0), 0.0),
				Vector2(origin_x + direction * (offset + 242.0), height),
				Vector2(origin_x + direction * (offset + 188.0), height),
			])
			draw_colored_polygon(band, Color(0.86, 0.72, 0.44, 0.022))
	draw_rect(Rect2(12.0, 12.0, width - 24.0, height - 24.0), Color(0.8, 0.655, 0.37, 0.22), false, 1.5)
	for corner: Vector2 in [
		Vector2(12.0, 12.0), Vector2(width - 12.0, 12.0),
		Vector2(12.0, height - 12.0), Vector2(width - 12.0, height - 12.0),
	]:
		draw_colored_polygon(PackedVector2Array([
			corner + Vector2(0.0, -6.0), corner + Vector2(6.0, 0.0),
			corner + Vector2(0.0, 6.0), corner + Vector2(-6.0, 0.0),
		]), Color(0.9, 0.77, 0.48, 0.75))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed("ui_cancel"):
		accept_event()
		press_back()


# ---------------------------------------------------------------------------
# Public test/automation API
# ---------------------------------------------------------------------------

## Toggle button for a match-rule key (null when unknown).
func get_option_toggle(key: StringName) -> Button:
	_ensure_refs()
	if not OPTION_KEYS.has(key):
		return null
	return _option_buttons.get(key, null) as Button


func get_option_keys() -> Array[StringName]:
	return OPTION_KEYS.duplicate()


## Flips [param key] through GameSettings, saves it, refreshes and emits.
func press_option(key: StringName) -> bool:
	_ensure_refs()
	if not OPTION_KEYS.has(key):
		return false
	var next_value: bool = not bool(GameSettings.get_value(key))
	if not GameSettings.set_value(key, next_value):
		return false
	var stored: bool = bool(GameSettings.get_value(key))
	GameSettings.save_settings(GameSettings.get_save_path())
	_refresh_options()
	_refresh_summary()
	option_changed.emit(key, stored)
	return true


## Selector button for a valid starting-age id (null when unknown).
func get_starting_age_button(age_id: StringName) -> Button:
	_ensure_refs()
	if not GameSettings.STARTING_AGE_IDS.has(age_id):
		return null
	return _starting_age_buttons.get(age_id, null) as Button


## Copy of the valid starting-age id -> selector Button map.
func get_starting_age_buttons() -> Dictionary:
	_ensure_refs()
	return _starting_age_buttons.duplicate()


func get_starting_age_ids() -> Array[StringName]:
	return GameSettings.STARTING_AGE_IDS.duplicate()


## Current stored starting-age id (always a valid age id).
func get_starting_age_id() -> StringName:
	return GameSettings.get_starting_age_id()


## Stores [param age_id] as the next match's starting age through GameSettings,
## saves it, refreshes and emits option_changed(&"starting_age_id", age_id).
## Unknown ids return false and leave the setting untouched.
func press_starting_age(age_id: StringName) -> bool:
	_ensure_refs()
	if not GameSettings.STARTING_AGE_IDS.has(age_id):
		return false
	if not GameSettings.set_value(GameSettings.STARTING_AGE_KEY, String(age_id)):
		return false
	GameSettings.save_settings(GameSettings.get_save_path())
	_refresh_options()
	_refresh_summary()
	option_changed.emit(GameSettings.STARTING_AGE_KEY, age_id)
	return true


## Selector button for an allowed starting-resources multiplier (null if unknown).
func get_starting_resources_button(multiplier: float) -> Button:
	_ensure_refs()
	if not GameSettings.is_valid_starting_resources_multiplier(multiplier):
		return null
	return _starting_resources_buttons.get(
		GameSettings.normalize_starting_resources_multiplier(multiplier), null
	) as Button

## Copy of the allowed multiplier -> selector Button map.
func get_starting_resources_buttons() -> Dictionary:
	_ensure_refs()
	return _starting_resources_buttons.duplicate()

func get_starting_resources_multipliers() -> Array[float]:
	return GameSettings.STARTING_RESOURCES_MULTIPLIERS.duplicate()

## Current stored starting-resources multiplier (always an allowed value).
func get_starting_resources_multiplier() -> float:
	return GameSettings.get_starting_resources_multiplier()

## Stores [param multiplier] through GameSettings, saves it, refreshes and
## emits option_changed(&"starting_resources_multiplier", multiplier).
func press_starting_resources(multiplier: float) -> bool:
	_ensure_refs()
	if not GameSettings.is_valid_starting_resources_multiplier(multiplier):
		return false
	if not GameSettings.set_value(GameSettings.STARTING_RESOURCES_KEY, multiplier):
		return false
	GameSettings.save_settings(GameSettings.get_save_path())
	_refresh_options()
	_refresh_summary()
	option_changed.emit(GameSettings.STARTING_RESOURCES_KEY, GameSettings.get_starting_resources_multiplier())
	return true


## Selector button for a valid AI profile id (null when unknown).
func get_ai_profile_button(profile_id: StringName) -> Button:
	_ensure_refs()
	if not AiProfileCatalog.is_valid_profile_id(profile_id):
		return null
	return _ai_profile_buttons.get(profile_id, null) as Button


## Copy of the valid AI profile id -> selector Button map.
func get_ai_profile_buttons() -> Dictionary:
	_ensure_refs()
	return _ai_profile_buttons.duplicate()


func get_ai_profile_ids() -> Array[StringName]:
	return AiProfileCatalog.get_ids()


## Current stored AI profile id (always a valid authored profile id).
func get_ai_profile_id() -> StringName:
	return MatchSetupState.get_ai_profile_id()


## Description text currently shown under the AI profile selector.
func get_ai_profile_description_text() -> String:
	_ensure_refs()
	return _ai_profile_description.text if _ai_profile_description != null else ""


## Stores [param profile_id] in MatchSetupState, refreshes and emits
## option_changed(&"ai_profile_id", profile_id). Unknown ids return false.
func press_ai_profile(profile_id: StringName) -> bool:
	_ensure_refs()
	if not MatchSetupState.set_ai_profile_id(profile_id):
		return false
	_refresh_ai_profiles()
	_refresh_summary()
	option_changed.emit(&"ai_profile_id", profile_id)
	return true


## Map size button for a MapSizePreset id (null when unknown).
func get_map_size_button(size_id: StringName) -> Button:
	_ensure_refs()
	if not MapSizePreset.is_valid_size_id(size_id):
		return null
	return _map_size_buttons.get(size_id, null) as Button


func get_map_size_ids() -> Array[StringName]:
	return MapSizePreset.all_ids()


## Stores the next match's map size in MatchSetupState, refreshes and emits.
func press_map_size(size_id: StringName) -> bool:
	_ensure_refs()
	if not MatchSetupState.set_map_size(size_id):
		return false
	_refresh_map_sizes()
	_refresh_summary()
	map_size_changed.emit(size_id)
	return true


func get_seed_input() -> LineEdit:
	_ensure_refs()
	return _seed_input


func get_seed_random_button() -> Button:
	_ensure_refs()
	return _seed_random_button


func get_seed_roll_button() -> Button:
	_ensure_refs()
	return _seed_roll_button


func get_back_button() -> Button:
	_ensure_refs()
	return _back_button


func get_map_type_button() -> Button:
	_ensure_refs()
	return _map_type_button


func get_map_type_preview() -> MapPreview:
	_ensure_refs()
	return _map_type_preview


func get_map_type_name_text() -> String:
	_ensure_refs()
	return _map_type_name.text if _map_type_name != null else ""


## Opens the map selection screen (emits map_select_requested + navigates).
func press_map_type_select() -> bool:
	_ensure_refs()
	map_select_requested.emit()
	_navigate(SCENE_MAP_SELECT)
	return true


func get_seed_error_text() -> String:
	_ensure_refs()
	return _seed_error_label.text if _seed_error_label != null else ""


func get_summary_text() -> String:
	_ensure_refs()
	return _summary_label.text if _summary_label != null else ""


func get_map_size_description_text() -> String:
	_ensure_refs()
	return _map_size_description.text if _map_size_description != null else ""


## Commits typed seed text ("Random"/empty = 0, else 1..SEED_MAX). Invalid text
## leaves MatchSetupState untouched and shows the validation message.
func commit_seed_text(text: String) -> bool:
	_ensure_refs()
	var parsed: Dictionary = MatchSetupBar.parse_seed_text(text)
	if not bool(parsed["valid"]):
		_set_seed_error(String(parsed["message"]))
		return false
	MatchSetupState.set_map_seed(int(parsed["seed"]))
	_set_seed_error("")
	_refresh_seed_value(true)
	_refresh_summary()
	seed_changed.emit(int(parsed["seed"]))
	return true


## Switches the seed to Random (0 = rolled fresh when the match starts).
func press_seed_random() -> bool:
	return commit_seed_text("")


## Draws a concrete random positive seed and stores it.
func press_seed_roll() -> bool:
	_ensure_refs()
	var rolled: int = MatchSetupState.resolve_random_seed()
	return commit_seed_text(str(rolled))


## Returns to the nation select screen.
func press_back() -> bool:
	back_requested.emit()
	_navigate(SCENE_NATION_SELECT)
	return true


## Re-reads GameSettings + MatchSetupState and refreshes every widget.
func refresh_setup() -> void:
	_ensure_refs()
	if not _refs_ready:
		return
	_refresh_options()
	_refresh_map_sizes()
	_refresh_ai_profiles()
	_refresh_map_type()
	_set_seed_error("")
	_refresh_seed_value(true)
	_refresh_summary()


## Uniformly fits the 1600x900 design canvas into any viewport (letterboxing).
static func compute_canvas_fit(viewport_size: Vector2) -> Dictionary:
	var width: float = maxf(viewport_size.x, 1.0)
	var height: float = maxf(viewport_size.y, 1.0)
	var factor: float = minf(width / DESIGN_SIZE.x, height / DESIGN_SIZE.y)
	return {
		"scale": factor,
		"origin": Vector2(
			(width - DESIGN_SIZE.x * factor) * 0.5,
			(height - DESIGN_SIZE.y * factor) * 0.5
		),
	}


# ---------------------------------------------------------------------------
# Wiring
# ---------------------------------------------------------------------------

func _ensure_refs() -> void:
	if _refs_ready:
		return
	_option_buttons.clear()
	_starting_age_buttons.clear()
	_starting_resources_buttons.clear()
	_map_size_buttons.clear()
	_ai_profile_buttons.clear()
	var options_column: VBoxContainer = get_node_or_null(^"%OptionsColumn") as VBoxContainer
	var map_size_row: HBoxContainer = get_node_or_null(^"%MapSizeRow") as HBoxContainer
	_ai_profile_row = get_node_or_null(^"%AiProfileRow") as HBoxContainer
	_ai_profile_description = get_node_or_null(^"%AiProfileDescription") as Label
	_seed_input = get_node_or_null(^"%SeedInput") as LineEdit
	_seed_random_button = get_node_or_null(^"%SeedRandomButton") as Button
	_seed_roll_button = get_node_or_null(^"%SeedRollButton") as Button
	_seed_error_label = get_node_or_null(^"%SeedErrorLabel") as Label
	_map_size_description = get_node_or_null(^"%MapSizeDescription") as Label
	_summary_label = get_node_or_null(^"%SummaryLabel") as Label
	_map_type_preview = get_node_or_null(^"%MapTypePreview") as MapPreview
	_map_type_name = get_node_or_null(^"%MapTypeName") as Label
	_map_type_description = get_node_or_null(^"%MapTypeDescription") as Label
	_map_type_tags_row = get_node_or_null(^"%MapTypeTagsRow") as HFlowContainer
	_map_type_button = get_node_or_null(^"%MapTypeButton") as Button
	_back_button = get_node_or_null(^"%BackButton") as Button
	_refs_ready = (
		options_column != null and map_size_row != null and _seed_input != null
		and _seed_random_button != null and _seed_roll_button != null
		and _seed_error_label != null and _map_size_description != null
		and _summary_label != null and _back_button != null
		and _map_type_preview != null and _map_type_name != null
		and _map_type_description != null and _map_type_tags_row != null
		and _map_type_button != null
		and _ai_profile_row != null and _ai_profile_description != null
	)
	if _refs_ready:
		_options_column = options_column
		_map_size_row = map_size_row
	else:
		push_error("GameSetup: required nodes are missing from game_setup.tscn.")


func _connect_signals() -> void:
	if not _seed_input.text_submitted.is_connected(commit_seed_text):
		_seed_input.text_submitted.connect(commit_seed_text)
	if not _seed_input.focus_exited.is_connected(_on_seed_focus_exited):
		_seed_input.focus_exited.connect(_on_seed_focus_exited)
	if not _seed_input.text_changed.is_connected(_on_seed_text_changed):
		_seed_input.text_changed.connect(_on_seed_text_changed)
	if not _seed_random_button.pressed.is_connected(press_seed_random):
		_seed_random_button.pressed.connect(press_seed_random)
	if not _seed_roll_button.pressed.is_connected(press_seed_roll):
		_seed_roll_button.pressed.connect(press_seed_roll)
	if not _back_button.pressed.is_connected(press_back):
		_back_button.pressed.connect(press_back)
	if not _map_type_button.pressed.is_connected(press_map_type_select):
		_map_type_button.pressed.connect(press_map_type_select)


func _on_seed_focus_exited() -> void:
	if _seed_input != null:
		commit_seed_text(_seed_input.text)


func _on_seed_text_changed(_new_text: String) -> void:
	if _updating_seed_input or not _seed_error_active:
		return
	_set_seed_error("")


func _navigate(scene_path: String) -> void:
	navigation_requested.emit(scene_path)
	if not navigation_enabled or not is_inside_tree():
		return
	var error: Error = LoadingScreen.go_to_scene(scene_path)
	if error != OK:
		push_error("GameSetup: failed to open %s (error %d)." % [scene_path, error])


func _apply_responsive_canvas() -> void:
	var canvas: Control = get_node_or_null(^"PageMargin") as Control
	if canvas == null:
		return
	var fit: Dictionary = compute_canvas_fit(size)
	var factor: float = float(fit["scale"])
	var origin: Vector2 = fit["origin"] as Vector2
	canvas.set_anchors_preset(Control.PRESET_TOP_LEFT)
	canvas.grow_horizontal = Control.GROW_DIRECTION_END
	canvas.grow_vertical = Control.GROW_DIRECTION_END
	canvas.offset_left = origin.x
	canvas.offset_top = origin.y
	canvas.offset_right = origin.x + DESIGN_SIZE.x
	canvas.offset_bottom = origin.y + DESIGN_SIZE.y
	canvas.scale = Vector2(factor, factor)


# ---------------------------------------------------------------------------
# Widget builders
# ---------------------------------------------------------------------------

func _build_option_rows() -> void:
	_clear_children(_options_column)
	_option_buttons.clear()
	_starting_age_buttons.clear()
	_starting_resources_buttons.clear()
	_options_column.add_child(_build_starting_age_row())
	_options_column.add_child(_build_starting_resources_row())
	for spec: Dictionary in OPTION_SPECS:
		var key: StringName = spec["key"] as StringName
		var card := PanelContainer.new()
		card.name = "Row_%s" % String(key)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_row_style())
		var margin := _make_margin(14, 9, 14, 10)
		card.add_child(margin)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		margin.add_child(line)
		var text_box := VBoxContainer.new()
		text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		text_box.add_theme_constant_override("separation", 1)
		line.add_child(text_box)
		text_box.add_child(_make_label(String(spec["label"]), 15, COLOR_TEXT))
		var helper: Label = _make_label(String(spec["helper"]), 12, COLOR_DIM)
		helper.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		helper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.add_child(helper)
		var toggle := Button.new()
		toggle.name = "Toggle_%s" % String(key)
		toggle.custom_minimum_size = Vector2(84, 34)
		toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		toggle.focus_mode = Control.FOCUS_ALL
		toggle.toggle_mode = true
		WarsOfZurnaTheme.apply_scaled_font(toggle, 13)
		_apply_toggle_style(toggle, false)
		toggle.pressed.connect(press_option.bind(key))
		line.add_child(toggle)
		_options_column.add_child(card)
		_option_buttons[key] = toggle


func _build_selector_row(
	key: StringName, title: String, helper_text: String, chips_name: String,
	stacked: bool, chips_separation: int
) -> Dictionary:
	var card := PanelContainer.new()
	card.name = "Row_%s" % String(key)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_row_style())
	var margin := _make_margin(14, 6 if stacked else 8, 14, 6 if stacked else 9)
	card.add_child(margin)
	var outer: BoxContainer = VBoxContainer.new() if stacked else HBoxContainer.new()
	outer.add_theme_constant_override("separation", 4 if stacked else 12)
	margin.add_child(outer)
	var text_box: BoxContainer = HBoxContainer.new() if stacked else VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_box.add_theme_constant_override("separation", 8 if stacked else 1)
	outer.add_child(text_box)
	var title_label: Label = _make_label(title, 15, COLOR_TEXT)
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_box.add_child(title_label)
	var helper: Label = _make_label(helper_text, 12, COLOR_DIM)
	helper.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	helper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	helper.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_box.add_child(helper)
	var chips := HBoxContainer.new()
	chips.name = chips_name
	chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chips.add_theme_constant_override("separation", chips_separation)
	if stacked:
		chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(chips)
	return {"card": card, "chips": chips}


func _make_selector_chip(chip_name: String, label: String, font_size: int) -> Button:
	var chip := Button.new()
	chip.name = chip_name
	chip.toggle_mode = true
	chip.focus_mode = Control.FOCUS_ALL
	chip.custom_minimum_size = Vector2(0, 32)
	WarsOfZurnaTheme.apply_scaled_font(chip, font_size)
	chip.text = label
	return chip


func _build_starting_age_row() -> PanelContainer:
	var parts: Dictionary = _build_selector_row(
		GameSettings.STARTING_AGE_KEY, "Starting Age", STARTING_AGE_HELPER, "StartingAgeRow", false, 6
	)
	var chips: HBoxContainer = parts["chips"] as HBoxContainer
	for age_id: StringName in GameSettings.STARTING_AGE_IDS:
		var chip: Button = _make_selector_chip(
			"StartingAge_%s" % String(age_id).get_slice(".", 1),
			GameSettings.get_starting_age_label(age_id), 12
		)
		chip.pressed.connect(press_starting_age.bind(age_id))
		chips.add_child(chip)
		_starting_age_buttons[age_id] = chip
	return parts["card"] as PanelContainer


func _build_starting_resources_row() -> PanelContainer:
	var parts: Dictionary = _build_selector_row(
		GameSettings.STARTING_RESOURCES_KEY, "Starting Resources", STARTING_RESOURCES_HELPER,
		"StartingResourcesRow", true, 5
	)
	var chips: HBoxContainer = parts["chips"] as HBoxContainer
	for multiplier: float in GameSettings.STARTING_RESOURCES_MULTIPLIERS:
		var chip: Button = _make_selector_chip(
			"StartingResources_%s" % String(GameSettings.get_starting_resources_name(multiplier)),
			GameSettings.get_starting_resources_label(multiplier), 11
		)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.pressed.connect(press_starting_resources.bind(multiplier))
		chips.add_child(chip)
		_starting_resources_buttons[multiplier] = chip
	return parts["card"] as PanelContainer


func _build_map_size_buttons() -> void:
	_clear_children(_map_size_row)
	_map_size_buttons.clear()
	for size_id: StringName in MapSizePreset.all_ids():
		var button := Button.new()
		button.name = "MapSize_%s" % String(size_id)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_ALL
		button.custom_minimum_size = Vector2(0, 34)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		WarsOfZurnaTheme.apply_scaled_font(button, 13)
		button.text = MapSizePreset.get_label(size_id)
		button.pressed.connect(press_map_size.bind(size_id))
		_map_size_row.add_child(button)
		_map_size_buttons[size_id] = button


func _build_ai_profile_buttons() -> void:
	_ai_profile_buttons = GameSetupAiProfiles.build_buttons(_ai_profile_row, press_ai_profile)

func _style_widgets() -> void:
	_seed_normal_style = _make_input_style(Color(0.05, 0.07, 0.1, 1.0), Color(0.78, 0.635, 0.353, 0.5))
	_seed_focus_style = _make_input_style(Color(0.06, 0.085, 0.12, 1.0), Color(0.94, 0.8, 0.52, 0.9))
	_seed_error_style = _make_input_style(Color(0.13, 0.055, 0.055, 1.0), Color(0.96, 0.64, 0.54, 0.95))
	WarsOfZurnaTheme.apply_scaled_font(_seed_input, 15)
	_seed_input.add_theme_color_override("font_color", COLOR_TEXT)
	_seed_input.add_theme_color_override("font_placeholder_color", Color(0.66, 0.71, 0.76, 0.9))
	_seed_input.add_theme_color_override("caret_color", COLOR_BRASS_BRIGHT)
	for button: Button in [_seed_random_button, _seed_roll_button]:
		WarsOfZurnaTheme.apply_scaled_font(button, 13)
		button.add_theme_stylebox_override("normal", _make_chip_style(Color(0.086, 0.118, 0.155, 1.0), Color(0.78, 0.635, 0.353, 0.45)))
		button.add_theme_stylebox_override("hover", _make_chip_style(Color(0.13, 0.17, 0.22, 1.0), Color(0.94, 0.8, 0.52, 0.9)))
		button.add_theme_stylebox_override("pressed", _make_chip_style(Color(0.075, 0.098, 0.13, 1.0), Color(0.9, 0.78, 0.5, 0.9)))
		button.add_theme_stylebox_override("focus", _make_outline_style(Color(0.98, 0.88, 0.62, 0.9), 7, 2))
		button.add_theme_color_override("font_color", COLOR_BRASS_BRIGHT)
		button.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.82, 1.0))
		button.add_theme_color_override("font_pressed_color", Color(0.96, 0.88, 0.68, 1.0))
		button.add_theme_color_override("font_focus_color", COLOR_BRASS_BRIGHT)
	WarsOfZurnaTheme.apply_scaled_font(_map_type_button, 13)
	_map_type_button.add_theme_stylebox_override("normal", _make_chip_style(Color(0.086, 0.118, 0.155, 1.0), Color(0.78, 0.635, 0.353, 0.5)))
	_map_type_button.add_theme_stylebox_override("hover", _make_chip_style(Color(0.13, 0.17, 0.22, 1.0), Color(0.94, 0.8, 0.52, 0.9)))
	_map_type_button.add_theme_stylebox_override("pressed", _make_chip_style(Color(0.075, 0.098, 0.13, 1.0), Color(0.9, 0.78, 0.5, 0.9)))
	_map_type_button.add_theme_stylebox_override("focus", _make_outline_style(Color(0.98, 0.88, 0.62, 0.9), 7, 2))
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_map_type_button.add_theme_color_override(color_name, COLOR_BRASS_BRIGHT)
	_style_back_button()
	_apply_seed_style()


func _style_back_button() -> void:
	var normal := _make_chip_style(Color(0.79, 0.64, 0.35, 1.0), Color(0.98, 0.91, 0.72, 0.92))
	normal.content_margin_left = 26.0
	normal.content_margin_right = 26.0
	normal.content_margin_top = 10.0
	normal.content_margin_bottom = 11.0
	normal.set_corner_radius_all(8)
	normal.shadow_color = Color(0, 0, 0, 0.35)
	normal.shadow_size = 8
	normal.shadow_offset = Vector2(0, 3)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.9, 0.76, 0.45, 1.0)
	hover.border_color = Color(1, 0.96, 0.82, 1)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.66, 0.52, 0.27, 1.0)
	_back_button.add_theme_stylebox_override("normal", normal)
	_back_button.add_theme_stylebox_override("hover", hover)
	_back_button.add_theme_stylebox_override("pressed", pressed)
	_back_button.add_theme_stylebox_override("focus", hover)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_back_button.add_theme_color_override(color_name, Color(0.07, 0.09, 0.12, 1.0))
	WarsOfZurnaTheme.apply_scaled_font(_back_button, 16)


# ---------------------------------------------------------------------------
# Refresh
# ---------------------------------------------------------------------------

func _refresh_options() -> void:
	for key: StringName in OPTION_KEYS:
		var toggle: Button = _option_buttons.get(key, null) as Button
		if toggle == null:
			continue
		var enabled: bool = bool(GameSettings.get_value(key))
		toggle.set_pressed_no_signal(enabled)
		toggle.text = "On" if enabled else "Off"
		_apply_toggle_style(toggle, enabled)
	_refresh_starting_age_buttons()
	_refresh_starting_resources_buttons()


func _refresh_chip_group(buttons: Dictionary, selected_key: Variant, margins: Vector4) -> void:
	var styles: Array[StyleBoxFlat] = []
	for palette: Array in [
		[Color(0.79, 0.64, 0.35, 1.0), Color(0.98, 0.91, 0.72, 0.92)],
		[Color(0.086, 0.118, 0.155, 1.0), Color(0.78, 0.635, 0.353, 0.4)],
		[Color(0.9, 0.76, 0.45, 1.0), Color(1, 0.96, 0.82, 1)],
		[Color(0.9, 0.76, 0.45, 1.0), Color(0.94, 0.8, 0.52, 0.9)],
	]:
		var style := _make_chip_style(palette[0] as Color, palette[1] as Color)
		style.content_margin_left = margins.x
		style.content_margin_right = margins.y
		style.content_margin_top = margins.z
		style.content_margin_bottom = margins.w
		styles.append(style)
	var focus := _make_outline_style(Color(0.98, 0.88, 0.62, 0.9), 7, 2)
	for key: Variant in buttons.keys():
		var chip: Button = buttons[key] as Button
		var selected: bool = key == selected_key
		chip.set_pressed_no_signal(selected)
		chip.add_theme_stylebox_override("normal", styles[0] if selected else styles[1])
		chip.add_theme_stylebox_override("hover", styles[2] if selected else styles[3])
		chip.add_theme_stylebox_override("pressed", styles[0])
		chip.add_theme_stylebox_override("hover_pressed", styles[2])
		chip.add_theme_stylebox_override("focus", focus)
		var font_color: Color = Color(0.08, 0.1, 0.13, 1.0) if selected else Color(0.88, 0.9, 0.92, 1.0)
		for color_name: String in [
			"font_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color", "font_focus_color",
		]:
			chip.add_theme_color_override(color_name, font_color)


func _refresh_starting_age_buttons() -> void:
	_refresh_chip_group(_starting_age_buttons, GameSettings.get_starting_age_id(), Vector4(9, 9, 4, 5))


func _refresh_starting_resources_buttons() -> void:
	_refresh_chip_group(
		_starting_resources_buttons, GameSettings.get_starting_resources_multiplier(), Vector4(6, 6, 4, 5)
	)


func _refresh_map_sizes() -> void:
	var current: StringName = MatchSetupState.get_map_size_id()
	_refresh_chip_group(_map_size_buttons, current, Vector4(10, 10, 6, 7))
	if _map_size_description != null:
		var preset: Dictionary = MapSizePreset.get_preset(current)
		var text: String = "%s — %s Capacity: up to %d players" % [
			MapSizePreset.get_label(current), String(preset.get("description", "")), MapSizePreset.get_capacity(current),
		]
		var multiplier: float = float(preset.get("resource_multiplier", 1.0))
		if not is_equal_approx(multiplier, 1.0):
			text += " · Resource yield ×%.1f" % multiplier
		_map_size_description.text = text + "."


func _refresh_ai_profiles() -> void:
	GameSetupAiProfiles.refresh(
		_ai_profile_buttons, _ai_profile_description, MatchSetupState.get_ai_profile_id()
	)

func _refresh_seed_value(sync_text: bool) -> void:
	if _seed_input == null:
		return
	if sync_text:
		var seed_value: int = MatchSetupState.get_map_seed()
		_updating_seed_input = true
		_seed_input.text = "" if seed_value <= 0 else str(seed_value)
		_updating_seed_input = false
	_seed_input.placeholder_text = "Random"
	_apply_seed_style()


func _apply_seed_style() -> void:
	if _seed_input == null:
		return
	var normal: StyleBoxFlat = _seed_error_style if _seed_error_active else _seed_normal_style
	var focus: StyleBoxFlat = _seed_error_style if _seed_error_active else _seed_focus_style
	_seed_input.add_theme_stylebox_override("normal", normal)
	_seed_input.add_theme_stylebox_override("focus", focus)
	_seed_input.add_theme_stylebox_override("read_only", normal)


func _set_seed_error(message: String) -> void:
	_seed_error_active = not message.is_empty()
	if _seed_error_label != null:
		_seed_error_label.text = message
	_seed_input.tooltip_text = message if _seed_error_active else SEED_EMPTY_HELP
	_apply_seed_style()


func _refresh_summary() -> void:
	if _summary_label == null:
		return
	var size_id: StringName = MatchSetupState.get_map_size_id()
	var seed_value: int = MatchSetupState.get_map_seed()
	var seed_text: String = "Random (rolled at match start)" if seed_value <= 0 else str(seed_value)
	var options: Dictionary = GameSettings.get_match_options()
	_summary_label.text = "Map: %s  ·  Map Type: %s  ·  Seed: %s\nFog of War: %s  ·  Map starts explored: %s  ·  Auto-attack: %s  ·  Starting Age: %s\nStarting Resources: %s  ·  AI Profile: %s" % [
		MapSizePreset.get_label(size_id), MatchSetupState.get_map_type_label(), seed_text,
		_on_off(options.get("fog_of_war_enabled", true)),
		_on_off(options.get("fog_start_explored", false)),
		_on_off(options.get("auto_attack_enabled", true)),
		GameSettings.get_starting_age_label(options.get("starting_age_id", "")),
		GameSettings.get_starting_resources_label(options.get("starting_resources_multiplier", 1.0)),
		AiProfileCatalog.get_label(MatchSetupState.get_ai_profile_id()),
	]


static func _on_off(value: Variant) -> String:
	return "On" if bool(value) else "Off"


func _refresh_map_type() -> void:
	if _map_type_preview == null or _map_type_name == null:
		return
	var type_id: StringName = MatchSetupState.get_map_type_id()
	var label: String = MapTypeCatalog.get_label(type_id)
	var description: String = MapTypeCatalog.get_description(type_id)
	_map_type_preview.set_preview_for_type(type_id)
	_map_type_name.text = label
	_map_type_name.tooltip_text = description
	if _map_type_description != null:
		_map_type_description.text = description
		_map_type_description.visible = not description.is_empty()
	if _map_type_tags_row != null:
		_clear_children(_map_type_tags_row)
		for tag: String in MapTypeCatalog.get_tags(type_id):
			var cleaned: String = tag.strip_edges()
			if cleaned.is_empty():
				continue
			var chip := _make_label(cleaned, 11, COLOR_BRASS)
			chip.add_theme_stylebox_override("normal", _make_tag_style())
			_map_type_tags_row.add_child(chip)
		_map_type_tags_row.visible = _map_type_tags_row.get_child_count() > 0


func _make_tag_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.86, 0.74, 0.46, 0.14)
	box.border_color = Color(0.86, 0.74, 0.46, 0.36)
	box.set_border_width_all(1)
	box.set_corner_radius_all(9)
	box.content_margin_left = 8.0
	box.content_margin_right = 8.0
	box.content_margin_top = 1.0
	box.content_margin_bottom = 2.0
	return box


# ---------------------------------------------------------------------------
# Styling helpers
# ---------------------------------------------------------------------------

func _make_row_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.032, 0.047, 0.068, 0.72)
	box.border_color = Color(0.78, 0.635, 0.353, 0.2)
	box.set_border_width_all(1)
	box.set_corner_radius_all(7)
	return box


func _make_input_style(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(7)
	box.content_margin_left = 12.0
	box.content_margin_right = 12.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 7.0
	return box


func _make_chip_style(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(7)
	box.content_margin_left = 14.0
	box.content_margin_right = 14.0
	box.content_margin_top = 5.0
	box.content_margin_bottom = 6.0
	return box


func _make_outline_style(color: Color, radius: int, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = color
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	return box


func _apply_toggle_style(button: Button, _enabled: bool) -> void:
	WarsOfZurnaTheme.apply_button_role(button, &"ToggleButton")


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_margin(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_bottom", bottom)
	return margin


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
