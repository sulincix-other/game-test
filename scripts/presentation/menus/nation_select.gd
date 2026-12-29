class_name NationSelect
extends Control
## Presentation-only nation selection screen shown before a skirmish.
##
## Shows every registered fictional nation card plus a Random card and a hero
## picker listing every authored [NationHeroCatalog] hero (default follows the
## picked nation's own hero until the player explicitly chooses another).
## Selecting a card updates the detail panel and status line; the player also
## picks the AI opponent's nation (Random by default). "Start Skirmish" resolves
## choices through [MatchSetupState] (rolling random picks once with a fresh
## seed) and navigates to the skirmish scene; outcomes are decided only here at
## match setup and stay server-authoritative inside the simulation.

signal start_requested(player_nation_id: StringName, enemy_nation_id: StringName)
signal back_requested()
signal navigation_requested(scene_path: String)
signal game_setup_requested()

const SCENE_SKIRMISH: String = "res://scenes/match/skirmish_match.tscn"
const SCENE_MAIN_MENU: String = "res://scenes/menus/main_menu.tscn"
const SCENE_GAME_SETUP: String = "res://scenes/menus/game_setup.tscn"
const DESIGN_SIZE: Vector2 = Vector2(1600.0, 900.0)
const RANDOM_CHOICE: StringName = &"random"
const DEFAULT_PLAYER_CHOICE: StringName = &"nation.aurelith"
const DEFAULT_ENEMY_CHOICE: StringName = &"random"

const COLOR_TEXT: Color = Color(0.91, 0.92, 0.9, 1.0)
const COLOR_DIM: Color = Color(0.68, 0.73, 0.78, 0.96)
const COLOR_BRASS: Color = Color(0.86, 0.74, 0.46, 1.0)
const COLOR_BRASS_BRIGHT: Color = Color(0.98, 0.89, 0.66, 1.0)
const COLOR_GOOD: Color = Color(0.72, 0.87, 0.58, 1.0)
const COLOR_BAD: Color = Color(0.96, 0.64, 0.54, 1.0)
const COLOR_SELECTED_FILL: Color = Color(0.094, 0.126, 0.162, 1.0)

# Public test/automation switch: tests disable it so navigation only emits.
var navigation_enabled: bool = true

var _player_choice: StringName = DEFAULT_PLAYER_CHOICE
var _enemy_choice: StringName = DEFAULT_ENEMY_CHOICE
var _status_text: String = ""
var _card_buttons: Dictionary = {}      # short StringName -> Button
var _card_markers: Dictionary = {}      # short StringName -> Label
var _enemy_buttons: Dictionary = {}     # choice key (StringName) -> Button
var _enemy_normal_style: StyleBoxFlat = null
var _enemy_selected_style: StyleBoxFlat = null
var _detail_emblem: NationEmblem = null
var _detail_kicker: Label = null
var _detail_name: Label = null
var _detail_motto: Label = null
var _detail_description: Label = null
var _detail_nation_info: Control = null
var _detail_strengths: VBoxContainer = null
var _detail_weaknesses: VBoxContainer = null
var _detail_roster: VBoxContainer = null
var _detail_random_note: Label = null
var _status_label: Label = null
var _enemy_value_label: Label = null
var _start_button: Button = null
var _back_button: Button = null
var _setup_bar: MatchSetupBar = null
var _hero_picker: PanelContainer = null
var _hero_buttons: Dictionary = {}     # hero id (StringName) -> Button
var _hero_value_label: Label = null
var _hero_auto_button: Button = null
var _hero_normal_style: StyleBoxFlat = null
var _hero_selected_style: StyleBoxFlat = null
var _refs_ready: bool = false


func _ready() -> void:
	theme = WarsOfZurnaTheme.get_theme()
	WarsOfZurnaTheme.bind_text_size_refresh(self)
	_ensure_refs()
	var menu_music := MenuMusicController.new()
	menu_music.name = MenuMusicController.NODE_NAME
	add_child(menu_music)
	ControllerHintBar.attach(self, ControllerHintBar.standard_hints())
	if _refs_ready:
		_build_player_cards()
		_build_enemy_buttons()
		_connect_signals()
		_apply_responsive_canvas()
		select_player_choice(_player_choice)
		select_enemy_choice(_enemy_choice)
		_refresh_hero_picker()
		NationSelectIcons.apply(self)
		if _start_button != null:
			_start_button.grab_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_responsive_canvas()
		queue_redraw()


## Paints the slate backdrop, warm heraldic halo and brass frame behind the UI.
func _draw() -> void:
	var width: float = maxf(size.x, 1.0)
	var height: float = maxf(size.y, 1.0)
	var top := Color(0.072, 0.102, 0.14, 1.0)
	var bottom := Color(0.026, 0.038, 0.056, 1.0)
	draw_rect(Rect2(0.0, 0.0, width, height), bottom)
	var bands: int = 28
	for index: int in range(bands):
		var t: float = float(index) / float(bands - 1)
		var band_color: Color = top.lerp(bottom, t)
		draw_rect(Rect2(0.0, height * float(index) / float(bands), width, height / float(bands) + 1.0), band_color)
	# Warm heraldic halo behind the header.
	for index: int in range(9):
		var t: float = float(index) / 9.0
		draw_circle(
			Vector2(width * 0.36, height * 0.06),
			width * 0.3 * (1.0 - t * 0.78),
			Color(0.86, 0.67, 0.34, 0.016)
		)
	# Faint diagonal banners at both edges.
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
	# Brass frame and corner diamonds.
	draw_rect(Rect2(12.0, 12.0, width - 24.0, height - 24.0), Color(0.8, 0.655, 0.37, 0.22), false, 1.5)
	for corner: Vector2 in [
		Vector2(12.0, 12.0), Vector2(width - 12.0, 12.0),
		Vector2(12.0, height - 12.0), Vector2(width - 12.0, height - 12.0),
	]:
		_draw_diamond(corner, 6.0, Color(0.9, 0.77, 0.48, 0.75))


func _draw_diamond(center: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -radius), center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius), center + Vector2(-radius, 0.0),
	]), color)


# ---------------------------------------------------------------------------
# Public test/automation API
# ---------------------------------------------------------------------------

func get_selected_player_choice() -> StringName:
	return _player_choice


## Selects a player nation (&"nation.<id>" or short id) or &"random".
func select_player_choice(id: StringName) -> bool:
	var normalized: StringName = NationRegistry.normalize_choice(id)
	if String(normalized).is_empty():
		return false
	_player_choice = normalized
	_refresh_player_cards()
	_refresh_hero_picker()
	_refresh_detail()
	_update_status()
	return true


## Hero picker button for [param hero_id] (null when unknown).
func get_hero_button(hero_id: StringName) -> Button:
	_ensure_refs()
	return _hero_buttons.get(hero_id, null) as Button if NationHeroCatalog.is_valid_hero_id(hero_id) else null
## Copy of the hero id -> Button picker map.
func get_hero_buttons() -> Dictionary:
	_ensure_refs()
	return _hero_buttons.duplicate()
## Hero picker panel container (visible pre-match hero choice widget).
func get_hero_picker() -> PanelContainer:
	_ensure_refs()
	return _hero_picker
## Effective hero id for the current nation pick (explicit or nation default;
## empty while Random nation is selected and no hero was explicitly chosen).
func get_selected_player_hero_id() -> StringName:
	if MatchSetupState.has_explicit_player_hero():
		return MatchSetupState.get_explicit_player_hero_id()
	if _player_choice == RANDOM_CHOICE:
		return &""
	var hero: HeroDefinition = NationHeroCatalog.get_nation_hero_definition(
		NationRegistry.get_nation_definition(_player_choice)
	)
	return hero.hero_id if hero != null else &""
## Summary line shown in the picker header (hero name + class).
func get_hero_value_text() -> String:
	_ensure_refs()
	return _hero_value_label.text if _hero_value_label != null else ""
## Explicitly selects [param hero_id] for the player (validated against the
## authored catalog). Empty clears back to the nation's own hero.
func select_player_hero_id(hero_id: StringName) -> bool:
	if String(hero_id).strip_edges().is_empty():
		return press_hero_auto()
	if not NationHeroCatalog.is_valid_hero_id(hero_id) or not MatchSetupState.set_player_hero_id(hero_id):
		return false
	_refresh_after_hero_choice()
	return true
## Clears the explicit pick so the chosen nation's own hero is used again.
func press_hero_auto() -> bool:
	MatchSetupState.set_player_hero_id(&"")
	_refresh_after_hero_choice()
	return true
func _refresh_after_hero_choice() -> void:
	_refresh_hero_picker()
	_refresh_detail()
	_update_status()


func get_enemy_choice() -> StringName:
	return _enemy_choice


## Selects the AI opponent's nation (&"nation.<id>" or short id) or &"random".
func select_enemy_choice(id: StringName) -> bool:
	var normalized: StringName = NationRegistry.normalize_choice(id)
	if String(normalized).is_empty():
		return false
	_enemy_choice = normalized
	_refresh_enemy_buttons()
	_update_status()
	return true


## Resolves both choices through MatchSetupState and requests the skirmish.
func press_start() -> bool:
	if String(_player_choice).is_empty() or String(_enemy_choice).is_empty():
		return false
	# Snapshot the setup-only match rules + map size/seed at match start.
	MatchSetupState.configure(
		_player_choice, _enemy_choice, MatchSetupState.get_map_seed(),
		MatchSetupState.get_map_size_id(), {}, MatchSetupState.get_map_type_id()
	)
	var resolved: Dictionary = MatchSetupState.resolve_and_store()
	var player_id: StringName = resolved["player_nation_id"] as StringName
	var enemy_id: StringName = resolved["enemy_nation_id"] as StringName
	var rolled: Array[String] = []
	if bool(resolved["player_rolled"]):
		rolled.append("your nation")
	if bool(resolved["enemy_rolled"]):
		rolled.append("your opponent")
	var roll_note: String = ""
	if not rolled.is_empty():
		roll_note = " The fates rolled %s." % " and ".join(PackedStringArray(rolled))
	var resolved_hero: HeroDefinition = NationHeroCatalog.get_hero_definition(
		resolved.get("player_hero_id", &"") as StringName
	)
	var hero_note: String = resolved_hero.display_name if resolved_hero != null else "Nation hero"
	_status_text = "Starting skirmish — %s (%s) vs %s.%s %s · %s · Seed %d." % [
		_nation_display_name(player_id), hero_note, _nation_display_name(enemy_id), roll_note,
		MapSizePreset.get_label(MatchSetupState.get_map_size_id()),
		MatchSetupState.get_map_type_label(), int(resolved["seed"]),
	]
	if _status_label != null:
		_status_label.text = _status_text
	start_requested.emit(player_id, enemy_id)
	_navigate(SCENE_SKIRMISH)
	return true


func press_back() -> bool:
	back_requested.emit()
	_navigate(SCENE_MAIN_MENU)
	return true


## Card button for &"random", a full nation id or a short id (null when unknown).
func get_nation_card(id: StringName) -> Button:
	_ensure_refs()
	var normalized: StringName = NationRegistry.normalize_choice(id)
	if String(normalized).is_empty():
		return null
	return _card_buttons.get(_choice_key(normalized)) as Button


## Enemy selector button for &"random", a full nation id or a short id.
func get_enemy_button(id: StringName) -> Button:
	_ensure_refs()
	var normalized: StringName = NationRegistry.normalize_choice(id)
	if String(normalized).is_empty():
		return null
	return _enemy_buttons.get(_choice_key(normalized)) as Button


func get_start_button() -> Button:
	_ensure_refs()
	return _start_button


func get_back_button() -> Button:
	_ensure_refs()
	return _back_button


func get_status_text() -> String:
	return _status_text


## Button that opens the dedicated pre-match Game Setup page.
func get_game_setup_button() -> Button:
	_ensure_refs()
	return _setup_bar.get_game_setup_button() if _setup_bar != null else null


## Current read-only match-rule summary text shown in the header.
func get_setup_summary_text() -> String:
	_ensure_refs()
	return _setup_bar.get_summary_text() if _setup_bar != null else ""


## Map size chip for a MapSizePreset id (null when unknown).
func get_map_size_button(size_id: StringName) -> Button:
	_ensure_refs()
	return _setup_bar.get_map_size_button(size_id) if _setup_bar != null else null


func get_map_size_ids() -> Array[StringName]:
	return MapSizePreset.all_ids()


## Stores the next match's map size in MatchSetupState and refreshes chips.
func press_map_size(size_id: StringName) -> bool:
	_ensure_refs()
	return _setup_bar.press_map_size(size_id) if _setup_bar != null else false


func get_seed_input() -> LineEdit:
	_ensure_refs()
	return _setup_bar.get_seed_input() if _setup_bar != null else null


func get_seed_roll_button() -> Button:
	_ensure_refs()
	return _setup_bar.get_seed_roll_button() if _setup_bar != null else null


## Commits typed seed text into MatchSetupState; invalid text is rejected and
## the field reverts to the stored value with an error outline.
func commit_seed_text(text: String) -> bool:
	_ensure_refs()
	return _setup_bar.commit_seed_text(text) if _setup_bar != null else false


## Draws a concrete random positive seed and shows it in the field. Clearing
## the field (or submitting "Random") switches back to Random (seed 0).
func press_seed_roll() -> bool:
	_ensure_refs()
	return _setup_bar.press_seed_roll() if _setup_bar != null else false


## Requests the Game Setup page (navigates there when navigation is enabled).
func press_game_setup() -> bool:
	_ensure_refs()
	game_setup_requested.emit()
	_navigate(SCENE_GAME_SETUP)
	return true


## Re-reads the match-rule summary (call after returning from Game Setup).
func refresh_setup_summary() -> void:
	_ensure_refs()
	if _setup_bar != null:
		_setup_bar.refresh_summary()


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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed("ui_cancel"):
		accept_event()
		press_back()


func _navigate(scene_path: String) -> void:
	navigation_requested.emit(scene_path)
	if not navigation_enabled or not is_inside_tree():
		return
	var error: Error = LoadingScreen.go_to_scene(scene_path)
	if error != OK:
		push_error("NationSelect: failed to open %s (error %d)." % [scene_path, error])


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
# Reference wiring
# ---------------------------------------------------------------------------

func _ensure_refs() -> void:
	if _refs_ready:
		return
	_detail_emblem = get_node_or_null(^"%DetailEmblem") as NationEmblem
	_detail_kicker = get_node_or_null(^"%DetailKicker") as Label
	_detail_name = get_node_or_null(^"%DetailName") as Label
	_detail_motto = get_node_or_null(^"%DetailMotto") as Label
	_detail_description = get_node_or_null(^"%DetailDescription") as Label
	_detail_nation_info = get_node_or_null(^"%DetailNationInfo") as Control
	_detail_strengths = get_node_or_null(^"%DetailStrengths") as VBoxContainer
	_detail_weaknesses = get_node_or_null(^"%DetailWeaknesses") as VBoxContainer
	_detail_roster = get_node_or_null(^"%DetailRoster") as VBoxContainer
	_detail_random_note = get_node_or_null(^"%DetailRandomNote") as Label
	_status_label = get_node_or_null(^"%StatusLabel") as Label
	_enemy_value_label = get_node_or_null(^"%EnemyValue") as Label
	_start_button = get_node_or_null(^"%StartButton") as Button
	_back_button = get_node_or_null(^"%BackButton") as Button
	var short_ids: Array[StringName] = _nation_short_ids()
	for short_id: StringName in short_ids:
		var card: Button = get_node_or_null(NodePath("%%NationCard_%s" % String(short_id))) as Button
		if card != null:
			_card_buttons[short_id] = card
	var random_card: Button = get_node_or_null(^"%NationCard_random") as Button
	if random_card != null:
		_card_buttons[RANDOM_CHOICE] = random_card
	var enemy_keys: Array[StringName] = [RANDOM_CHOICE]
	enemy_keys.append_array(NationRegistry.get_nation_ids())
	for enemy_key: StringName in enemy_keys:
		var enemy_button: Button = get_node_or_null(NodePath("%%EnemyButton_%s" % String(_choice_key(enemy_key)))) as Button
		if enemy_button != null:
			_enemy_buttons[_choice_key(enemy_key)] = enemy_button
	_setup_bar = MatchSetupBar.new()
	var setup_ready: bool = _setup_bar.configure(self)
	if setup_ready:
		_setup_bar.game_setup_requested.connect(press_game_setup)
	_build_hero_picker()
	var expected_cards: int = short_ids.size() + 1
	_refs_ready = (
		_detail_emblem != null and _detail_strengths != null and _detail_weaknesses != null
		and _detail_roster != null and _status_label != null and _start_button != null
		and _back_button != null
		and _card_buttons.size() == expected_cards and _enemy_buttons.size() == expected_cards
		and _hero_picker != null and _hero_buttons.size() == NationHeroCatalog.get_hero_ids().size()
		and setup_ready
	)
	if not _refs_ready:
		push_error("NationSelect: required nodes are missing from nation_select.tscn.")


func _connect_signals() -> void:
	for short_id: Variant in _card_buttons.keys():
		var card: Button = _card_buttons[short_id] as Button
		if not card.pressed.is_connected(_on_player_card_pressed.bind(short_id as StringName)):
			card.pressed.connect(_on_player_card_pressed.bind(short_id as StringName))
	for enemy_key: Variant in _enemy_buttons.keys():
		var enemy_button: Button = _enemy_buttons[enemy_key] as Button
		if not enemy_button.pressed.is_connected(_on_enemy_button_pressed.bind(enemy_key as StringName)):
			enemy_button.pressed.connect(_on_enemy_button_pressed.bind(enemy_key as StringName))
	if not _start_button.pressed.is_connected(_on_start_pressed):
		_start_button.pressed.connect(_on_start_pressed)
	if not _back_button.pressed.is_connected(_on_back_pressed):
		_back_button.pressed.connect(_on_back_pressed)


func _on_player_card_pressed(choice: StringName) -> void:
	select_player_choice(choice)


func _on_enemy_button_pressed(choice: StringName) -> void:
	select_enemy_choice(choice)


func _on_start_pressed() -> void:
	press_start()


func _on_back_pressed() -> void:
	press_back()


# ---------------------------------------------------------------------------
# Player cards
# ---------------------------------------------------------------------------

func _build_player_cards() -> void:
	for short_id: StringName in _nation_short_ids():
		var card: Button = _card_buttons.get(short_id) as Button
		var definition: NationDefinition = NationRegistry.get_nation_definition(StringName("nation.%s" % String(short_id)))
		if card == null or definition == null:
			continue
		_clear_children(card)
		card.clip_contents = true
		var content: MarginContainer = _make_margin(14, 11, 14, 11)
		_add_full_rect(content, card)
		var column: VBoxContainer = _make_vbox(6)
		content.add_child(column)
		# Header: emblem + name/motto + selected marker.
		var header: HBoxContainer = _make_hbox(10)
		column.add_child(header)
		var emblem := NationEmblem.new()
		emblem.custom_minimum_size = Vector2(46, 52)
		emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		emblem.configure_for_nation(definition)
		header.add_child(emblem)
		var title_box: VBoxContainer = _make_vbox(0)
		title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		header.add_child(title_box)
		title_box.add_child(_make_label(definition.display_name, 19, COLOR_BRASS_BRIGHT, &"HeadingLabel"))
		var motto_label: Label = _make_label("\"%s\"" % definition.motto, 12, Color(0.8, 0.74, 0.58, 0.95))
		motto_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title_box.add_child(motto_label)
		var marker: Label = _make_label("SELECTED", 10, COLOR_BRASS_BRIGHT, &"KickerLabel")
		marker.custom_minimum_size = Vector2(56, 0)
		marker.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		marker.visible = false
		header.add_child(marker)
		_card_markers[short_id] = marker
		# Traits: strengths then weaknesses, full-width rows.
		var traits: VBoxContainer = _make_vbox(1)
		traits.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(traits)
		traits.add_child(_make_label("STRENGTHS", 10, COLOR_GOOD, &"KickerLabel"))
		for line: String in definition.strengths:
			traits.add_child(_make_trait_row(line, COLOR_GOOD, 12))
		var gap: Control = Control.new()
		gap.custom_minimum_size = Vector2(0, 4)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		traits.add_child(gap)
		traits.add_child(_make_label("WEAKNESSES", 10, COLOR_BAD, &"KickerLabel"))
		for line: String in definition.weaknesses:
			traits.add_child(_make_trait_row(line, COLOR_BAD, 12))
	# Random card: horizontal strip.
	var random_card: Button = _card_buttons.get(RANDOM_CHOICE) as Button
	if random_card != null:
		_clear_children(random_card)
		random_card.clip_contents = true
		var strip: MarginContainer = _make_margin(14, 7, 14, 7)
		_add_full_rect(strip, random_card)
		var row: HBoxContainer = _make_hbox(12)
		strip.add_child(row)
		var sigil := NationEmblem.new()
		sigil.custom_minimum_size = Vector2(40, 44)
		sigil.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sigil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sigil.configure_random()
		row.add_child(sigil)
		var text_box: VBoxContainer = _make_vbox(0)
		text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(text_box)
		text_box.add_child(_make_label("Random", 19, COLOR_BRASS_BRIGHT, &"HeadingLabel"))
		text_box.add_child(_make_label("Let fate decide.", 13, Color(0.8, 0.82, 0.84, 0.95)))
		var random_marker: Label = _make_label("SELECTED", 10, COLOR_BRASS_BRIGHT, &"KickerLabel")
		random_marker.custom_minimum_size = Vector2(56, 0)
		random_marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		random_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		random_marker.visible = false
		row.add_child(random_marker)
		_card_markers[RANDOM_CHOICE] = random_marker


func _refresh_player_cards() -> void:
	for short_id: Variant in _card_buttons.keys():
		var key: StringName = short_id as StringName
		var card: Button = _card_buttons[key] as Button
		var selected: bool = key == _choice_key(_player_choice)
		var accent: Color = COLOR_BRASS
		if key != RANDOM_CHOICE:
			var definition: NationDefinition = NationRegistry.get_nation_definition(StringName("nation.%s" % String(key)))
			if definition != null:
				accent = definition.primary_color.lightened(0.2)
		var normal_style: StyleBoxFlat = _make_card_style(
			COLOR_SELECTED_FILL if selected else Color(0.056, 0.08, 0.112, 0.96),
			accent if selected else Color(0.78, 0.635, 0.353, 0.32),
			2 if selected else 1, 5 if selected else 1, selected
		)
		var hover_style: StyleBoxFlat = _make_card_style(
			Color(0.11, 0.142, 0.18, 0.99) if selected else Color(0.082, 0.114, 0.154, 0.98),
			accent if selected else Color(0.9, 0.77, 0.48, 0.85),
			2 if selected else 1, 5 if selected else 1, selected
		)
		var pressed_style: StyleBoxFlat = _make_card_style(
			Color(0.07, 0.094, 0.126, 1.0), accent if selected else Color(0.9, 0.77, 0.48, 0.85),
			2 if selected else 1, 5 if selected else 1, false
		)
		var focus_style: StyleBoxFlat = _make_card_style(Color(0, 0, 0, 0), Color(0.95, 0.84, 0.58, 0.9), 2, 2, false)
		card.add_theme_stylebox_override("normal", normal_style)
		card.add_theme_stylebox_override("hover", hover_style)
		card.add_theme_stylebox_override("pressed", pressed_style)
		card.add_theme_stylebox_override("focus", focus_style)
		var marker: Label = _card_markers.get(key) as Label
		if marker != null:
			marker.visible = selected


# ---------------------------------------------------------------------------
# Enemy selector
# ---------------------------------------------------------------------------

func _build_enemy_buttons() -> void:
	_enemy_normal_style = _make_card_style(Color(0.086, 0.118, 0.155, 1.0), Color(0.78, 0.635, 0.353, 0.34), 1, 1, false)
	_enemy_selected_style = _make_card_style(Color(0.15, 0.185, 0.225, 1.0), Color(0.95, 0.83, 0.55, 0.95), 2, 2, false)
	for enemy_key: Variant in _enemy_buttons.keys():
		var button: Button = _enemy_buttons[enemy_key] as Button
		var choice: StringName = NationRegistry.normalize_choice(enemy_key)
		button.focus_mode = Control.FOCUS_ALL
		button.text = _enemy_button_text(choice)
		button.tooltip_text = _choice_tooltip(choice)


func _refresh_enemy_buttons() -> void:
	for enemy_key: Variant in _enemy_buttons.keys():
		var key: StringName = enemy_key as StringName
		var button: Button = _enemy_buttons[key] as Button
		var selected: bool = key == _choice_key(_enemy_choice)
		var marker: String = "● " if selected else ""
		button.text = marker + _enemy_button_text(NationRegistry.normalize_choice(key))
		var style: StyleBoxFlat = _enemy_selected_style if selected else _enemy_normal_style
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("hover", _enemy_selected_style)
		button.add_theme_stylebox_override("pressed", _enemy_selected_style)
		button.add_theme_color_override("font_color", COLOR_BRASS_BRIGHT if selected else Color(0.9, 0.89, 0.84, 1.0))
	if _enemy_value_label != null:
		if _enemy_choice == RANDOM_CHOICE:
			_enemy_value_label.text = "Random — rolled when you start"
		else:
			_enemy_value_label.text = _nation_display_name(_enemy_choice)


# ---------------------------------------------------------------------------
# Detail panel & status
# ---------------------------------------------------------------------------

func _refresh_detail() -> void:
	if _detail_emblem == null:
		return
	if _player_choice == RANDOM_CHOICE:
		_detail_emblem.configure_random()
		_detail_kicker.text = "RANDOM NATION"
		_detail_name.text = "Random"
		_detail_motto.text = "\"Surprise me — the fates choose.\""
		_detail_description.text = "Random nation — one of %d is rolled at match start." % NationRegistry.get_nation_ids().size()
		_detail_nation_info.visible = false
		_detail_random_note.visible = true
		_detail_random_note.text = "• Nation and opponent roll at Start\n• Unique building, two units, own hero\n• Pick a card to inspect traits"
		return
	var definition: NationDefinition = NationRegistry.get_nation_definition(_player_choice)
	if definition == null:
		return
	_detail_emblem.configure_for_nation(definition)
	_detail_kicker.text = "YOUR NATION"
	_detail_name.text = definition.display_name
	_detail_motto.text = "\"%s\"" % definition.motto
	_detail_description.text = definition.description
	var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(
		get_selected_player_hero_id()
	)
	if hero == null:
		hero = NationHeroCatalog.get_nation_hero_definition(definition)
	if hero != null:
		_detail_description.text += "\nHero: %s (%s) · press T in battle." % [hero.display_name, _hero_class_label(hero.hero_class)]
	_detail_nation_info.visible = true
	_detail_random_note.visible = false
	_fill_trait_rows(_detail_strengths, definition.strengths, COLOR_GOOD, 13)
	_fill_trait_rows(_detail_weaknesses, definition.weaknesses, COLOR_BAD, 13)
	_fill_roster(definition)


func _fill_trait_rows(container: VBoxContainer, entries: Array[String], color: Color, font_size: int) -> void:
	_clear_children(container)
	for entry: String in entries:
		container.add_child(_make_trait_row(entry, color, font_size))


func _fill_roster(definition: NationDefinition) -> void:
	_clear_children(_detail_roster)
	for building_id: StringName in definition.unique_buildings:
		var building_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		var building_title: String = building_def.display_name if building_def != null else String(building_id)
		_detail_roster.add_child(_make_roster_row(
			"B", "UNIQUE BUILDING", building_title,
			_unlock_age_name(definition, building_id), definition.accent_color
		))
	for unit_id: StringName in definition.unique_units:
		var unit_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
		var unit_title: String = unit_def.display_name if unit_def != null else String(unit_id)
		var role_text: String = String(unit_def.role).to_upper() if unit_def != null else "UNIT"
		_detail_roster.add_child(_make_roster_row(
			"U", "UNIQUE UNIT  ·  %s" % role_text, unit_title,
			_unlock_age_name(definition, unit_id), definition.accent_color
		))


func _make_roster_row(badge: String, caption: String, title: String, age_name: String, accent_color: Color) -> HBoxContainer:
	var row: HBoxContainer = _make_hbox(9)
	var badge_panel := PanelContainer.new()
	badge_panel.custom_minimum_size = Vector2(26, 26)
	badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color(accent_color.r * 0.26, accent_color.g * 0.26, accent_color.b * 0.26, 0.92)
	badge_style.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.85)
	badge_style.set_border_width_all(1)
	badge_style.set_corner_radius_all(5)
	badge_panel.add_theme_stylebox_override("panel", badge_style)
	row.add_child(badge_panel)
	var badge_label: Label = _make_label(badge, 12, COLOR_BRASS_BRIGHT)
	badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_panel.add_child(badge_label)
	var text_box: VBoxContainer = _make_vbox(0)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text_box)
	text_box.add_child(_make_label(caption, 10, Color(0.74, 0.69, 0.56, 0.95), &"KickerLabel"))
	var value_row: HBoxContainer = _make_hbox(8)
	text_box.add_child(value_row)
	var title_label: Label = _make_label(title, 14, COLOR_TEXT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_row.add_child(title_label)
	var age_label: Label = _make_label(age_name, 11, Color(0.66, 0.72, 0.78, 0.92))
	age_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value_row.add_child(age_label)
	return row


func _unlock_age_name(definition: NationDefinition, item_id: StringName) -> String:
	var age_id: StringName = definition.get_unlock_age_id(item_id)
	var age_def: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
	if age_def != null and not age_def.display_name.is_empty():
		return age_def.display_name
	return "Unknown Age"


func _update_status() -> void:
	if _status_label == null:
		return
	var player_text: String = "Random (fates choose)" if _player_choice == RANDOM_CHOICE else _nation_display_name(_player_choice)
	var enemy_text: String = "Random (fates choose)" if _enemy_choice == RANDOM_CHOICE else _nation_display_name(_enemy_choice)
	var hero_text: String = get_hero_value_text()
	if hero_text.is_empty():
		hero_text = "Nation hero"
	_status_text = "Your nation: %s   ·   Hero: %s   ·   Opponent (AI): %s" % [player_text, hero_text, enemy_text]
	_status_label.text = _status_text

func _build_hero_picker() -> void:
	if _hero_picker != null:
		return
	var left_column: Node = get_node_or_null(^"PageMargin/Page/Body/LeftColumn")
	var hero_ids: Array[StringName] = NationHeroCatalog.get_hero_ids()
	if left_column == null or hero_ids.is_empty():
		return
	_hero_picker = PanelContainer.new()
	_hero_picker.name = "HeroPicker"
	_hero_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_picker.add_theme_stylebox_override("panel", _make_card_style(Color(0.04, 0.06, 0.086, 0.94), Color(0.78, 0.635, 0.353, 0.36), 1, 1, false))
	left_column.add_child(_hero_picker)
	var margin: MarginContainer = _make_margin(12, 7, 12, 8)
	_hero_picker.add_child(margin)
	var column: VBoxContainer = _make_vbox(5)
	margin.add_child(column)
	var header: HBoxContainer = _make_hbox(8)
	column.add_child(header)
	header.add_child(_make_label("YOUR HERO", 11, COLOR_BRASS, &"KickerLabel"))
	_hero_value_label = _make_label("", 12, COLOR_TEXT)
	_hero_value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_hero_value_label)
	_hero_auto_button = Button.new()
	_hero_auto_button.name = "HeroAutoButton"
	_hero_auto_button.text = "Nation Default"
	_hero_auto_button.tooltip_text = "Follow your nation's own hero (auto-updates when you change nation)."
	_hero_auto_button.focus_mode = Control.FOCUS_ALL
	_hero_auto_button.custom_minimum_size = Vector2(0, 24)
	WarsOfZurnaTheme.apply_scaled_font(_hero_auto_button, 10)
	_hero_auto_button.pressed.connect(press_hero_auto)
	NationSelectIcons.decorate_auto_button(_hero_auto_button)
	header.add_child(_hero_auto_button)
	_hero_normal_style = _make_card_style(Color(0.075, 0.102, 0.136, 1.0), Color(0.78, 0.635, 0.353, 0.32), 1, 1, false)
	_hero_selected_style = _make_card_style(Color(0.155, 0.19, 0.23, 1.0), Color(0.95, 0.83, 0.55, 0.95), 2, 2, false)
	var grid := GridContainer.new()
	grid.name = "HeroGrid"
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	column.add_child(grid)
	for hero_id: StringName in hero_ids:
		var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(hero_id)
		if hero == null:
			continue
		var button := Button.new()
		var class_label: String = _hero_class_label(hero.hero_class)
		button.name = "HeroButton_%s" % String(hero_id).trim_prefix("hero.")
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_ALL
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 34)
		button.text = "%s\n%s" % [hero.display_name, class_label]
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text = "%s · %s — HP %d · Attack %d · Move %.1f" % [
			hero.display_name, class_label, int(hero.max_health), int(hero.attack_damage), hero.move_speed,
		]
		WarsOfZurnaTheme.apply_scaled_font(button, 10)
		NationSelectIcons.decorate_hero_button(button, hero.hero_class)
		button.pressed.connect(select_player_hero_id.bind(hero_id))
		grid.add_child(button)
		_hero_buttons[hero_id] = button

func _refresh_hero_picker() -> void:
	if _hero_picker == null:
		return
	var selected_id: StringName = get_selected_player_hero_id()
	var explicit: bool = MatchSetupState.has_explicit_player_hero()
	for hero_key: Variant in _hero_buttons.keys():
		var hero_id: StringName = hero_key as StringName
		var button: Button = _hero_buttons[hero_id] as Button
		var selected: bool = hero_id == selected_id
		button.set_pressed_no_signal(selected)
		var style: StyleBoxFlat = _hero_selected_style if selected else _hero_normal_style
		button.add_theme_stylebox_override("normal", style)
		for state_name: String in ["hover", "pressed"]:
			button.add_theme_stylebox_override(state_name, _hero_selected_style)
		var font_color: Color = COLOR_BRASS_BRIGHT if selected else COLOR_TEXT
		for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(color_name, font_color)
	if _hero_auto_button != null:
		_hero_auto_button.disabled = not explicit
		_hero_auto_button.add_theme_stylebox_override("normal", _hero_normal_style if explicit else _hero_selected_style)
		for state_name: String in ["hover", "pressed", "disabled", "focus"]:
			_hero_auto_button.add_theme_stylebox_override(state_name, _hero_selected_style)
	if _hero_value_label != null:
		var selected_hero: HeroDefinition = NationHeroCatalog.get_hero_definition(selected_id)
		if selected_hero == null:
			_hero_value_label.text = "Auto — nation hero (rolled with nation)"
		else:
			var suffix: String = "" if explicit else " · nation default"
			_hero_value_label.text = "%s · %s%s" % [selected_hero.display_name, _hero_class_label(selected_hero.hero_class), suffix]
static func _hero_class_label(hero_class: StringName) -> String:
	var text: String = String(hero_class).strip_edges()
	return text.capitalize() if not text.is_empty() else "Hero"

# ---------------------------------------------------------------------------
# Small UI builders
# ---------------------------------------------------------------------------

## Short node-key ids (e.g. &"aurelith") derived from [NationRegistry] order.
static func _nation_short_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for nation_id: StringName in NationRegistry.get_nation_ids():
		ids.append(StringName(String(nation_id).trim_prefix("nation.")))
	return ids


func _choice_key(choice: StringName) -> StringName:
	var normalized: StringName = NationRegistry.normalize_choice(choice)
	if normalized == RANDOM_CHOICE:
		return RANDOM_CHOICE
	if String(normalized).is_empty():
		return &""
	return StringName(String(normalized).trim_prefix("nation."))


func _nation_display_name(nation_id: StringName) -> String:
	var definition: NationDefinition = NationRegistry.get_nation_definition(nation_id)
	if definition == null:
		return String(nation_id)
	return definition.display_name


func _enemy_button_text(choice: StringName) -> String:
	if choice == RANDOM_CHOICE:
		return "Random"
	var definition: NationDefinition = NationRegistry.get_nation_definition(choice)
	if definition == null:
		return String(choice)
	return definition.display_name.get_slice(" ", 0)


func _choice_tooltip(choice: StringName) -> String:
	if choice == RANDOM_CHOICE:
		return "Random opponent — rolled when you start the skirmish."
	var definition: NationDefinition = NationRegistry.get_nation_definition(choice)
	if definition == null:
		return ""
	return "%s — \"%s\"" % [definition.display_name, definition.motto]


func _make_card_style(bg: Color, border: Color, width: int, left_width: int, glow: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = left_width
	box.border_width_top = width
	box.border_width_right = width
	box.border_width_bottom = width
	box.set_corner_radius_all(10)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.42 if glow else 0.26)
	box.shadow_size = 14 if glow else 6
	box.shadow_offset = Vector2(0.0, 4.0 if glow else 2.0)
	box.set_content_margin_all(0.0)
	return box


func _make_trait_row(text: String, color: Color, font_size: int) -> HBoxContainer:
	var row: HBoxContainer = _make_hbox(6)
	row.add_child(UiIconHelper.make_icon(NationSelectIcons.trait_glyph_for_color(color), 14))
	var label: Label = _make_label(text, font_size, COLOR_TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


func _make_label(text: String, font_size: int, color: Color, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.text = text
	if not variation.is_empty():
		label.theme_type_variation = variation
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


func _make_vbox(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	return box


func _make_hbox(separation: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	return box


func _add_full_rect(child: Control, parent: Control) -> void:
	parent.add_child(child)
	child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
