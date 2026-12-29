class_name MapSelect
extends Control
## Full-screen map archetype (generation type) picker reachable from Game Setup.
##
## Left: a large hero detail panel with an animated [MapPreview], type name,
## description, biome + tag chips, recommended player count and a Select /
## Selected action. Right: a scrollable two-column grid of premium cards (map
## preview, name, selected badge, one-line description, tags) driven by
## [MapTypeCatalog]. Clicking a card, pressing Enter on it or pressing the hero
## Select button stores the choice in [MatchSetupState] and returns to Game
## Setup; Back / Esc cancel without changing the pending selection. Hovering or
## focusing a card previews it in the hero panel.

signal back_requested()
signal selection_made(map_type_id: StringName)
signal navigation_requested(scene_path: String)

const SCENE_GAME_SETUP: String = "res://scenes/menus/game_setup.tscn"
const DESIGN_SIZE: Vector2 = Vector2(1600.0, 900.0)
const COLOR_TEXT: Color = Color(0.91, 0.92, 0.9, 1.0)
const COLOR_DIM: Color = Color(0.7, 0.75, 0.8, 0.96)
const COLOR_BRASS: Color = Color(0.86, 0.74, 0.46, 1.0)
const COLOR_BRASS_BRIGHT: Color = Color(0.98, 0.89, 0.66, 1.0)
const COLOR_BRASS_TEXT: Color = Color(0.957, 0.867, 0.635, 1.0)
const COLOR_BIOME_TEXT: Color = Color(0.78, 0.94, 0.88, 0.96)
const COLOR_BIOME_BORDER: Color = Color(0.45, 0.85, 0.72, 0.48)
const COLOR_BIOME_BG: Color = Color(0.45, 0.85, 0.72, 0.12)
const CARD_SURFACE: Color = Color(0.055, 0.08, 0.112, 1.0)
const CARD_BG: Color = Color(0.055, 0.08, 0.112, 0.98)
const CARD_HOVER_BG: Color = Color(0.078, 0.105, 0.142, 0.99)
const CARD_SELECTED_BG: Color = Color(0.082, 0.112, 0.15, 0.99)
const CARD_SELECTED_HOVER_BG: Color = Color(0.1, 0.132, 0.172, 1.0)
const COLUMNS: int = 2
## Compact cards keep four rows visible at 1600x900 and 1280x720 while a
## fifth row peeks above the footer as a scroll affordance for larger registry
## sets (15 entries = 8 visible + 7 below; Unknown/Random/Forest sit on top).
const CARD_MIN_HEIGHT: float = 156.0
const CARD_PREVIEW_MIN_HEIGHT: float = 62.0
const CARD_SEPARATION: int = 12
const CARD_PADDING: int = 8
const DEFAULT_FOOTER_HINT: String = "Click a card or press Enter — your choice is saved and you return to Game Setup."
const HERO_BUTTON_SELECT_TEXT: String = "Select"
const HERO_BUTTON_SELECTED_TEXT: String = "Selected"
const HERO_PLAYERS_PREFIX: String = "Recommended: "
const HERO_EMPTY_DESCRIPTION: String = "No description available."
const HERO_FOOTER_HINT: String = "Hover or focus a card to preview it here, then select it."
const PICKER_COUNT_FORMAT: String = "%d available"
const ENTRANCE_DURATION: float = 0.28

# Public test/automation switch: tests disable it so navigation only emits.
var navigation_enabled: bool = true

var _card_buttons: Dictionary = {}
var _card_previews: Dictionary = {}
var _card_badges: Dictionary = {}
var _cards_grid: GridContainer = null
var _cards_scroll: ScrollContainer = null
var _empty_label: Label = null
var _footer_hint: Label = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _back_button: Button = null
var _hero_panel: PanelContainer = null
var _hero_preview: MapPreview = null
var _hero_title: Label = null
var _hero_description: Label = null
var _hero_players: Label = null
var _hero_chips: HFlowContainer = null
var _hero_select_button: Button = null
var _hero_state_badge: Label = null
var _picker_count: Label = null
var _refs_ready: bool = false
var _hovered_card_id: StringName = &""
var _focused_card_id: StringName = &""
var _previewed_card_id: StringName = &""
var _hero_type_id: StringName = &""
var _hero_loaded: bool = false
var _entrance_tween: Tween = null


func _ready() -> void:
	theme = WarsOfZurnaTheme.get_theme()
	WarsOfZurnaTheme.bind_text_size_refresh(self)
	_ensure_refs()
	if not _refs_ready:
		return
	ControllerHintBar.attach(self, ControllerHintBar.standard_hints())
	_style_static_nodes()
	_build_cards()
	_connect_signals()
	_apply_responsive_canvas()
	_refresh_selection()
	_update_scroll_affordance.call_deferred()
	_focus_initial()
	_play_entrance()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_responsive_canvas()
		queue_redraw()


## Slate backdrop with heraldic halo, diagonal banners, faint cartographic
## contours and a brass frame, matching the nation select and Game Setup pages.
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
			draw_colored_polygon(PackedVector2Array([
				Vector2(origin_x + direction * (offset - 60.0), 0.0),
				Vector2(origin_x + direction * (offset - 6.0), 0.0),
				Vector2(origin_x + direction * (offset + 242.0), height),
				Vector2(origin_x + direction * (offset + 188.0), height),
			]), Color(0.86, 0.72, 0.44, 0.022))
	# Faint cartographic contour motif behind the header, like an unrolled chart.
	var chart_center := Vector2(width * 0.72, height * 0.04)
	for ring: int in range(6):
		var radius: float = 120.0 + float(ring) * 86.0
		draw_arc(chart_center, radius, 0.25, PI - 0.25, 48, Color(0.86, 0.74, 0.46, 0.03), 1.2, true)
		draw_arc(chart_center, radius * 0.72, 0.4, PI - 0.4, 32, Color(0.62, 0.78, 0.86, 0.022), 1.0, true)
	for line_index: int in range(5):
		var y: float = height * (0.62 + 0.07 * float(line_index))
		draw_line(Vector2(0.0, y), Vector2(width, y - 34.0), Color(0.7, 0.8, 0.88, 0.018), 1.0)
	# Soft edge vignette so the central panels read first.
	for edge: int in range(5):
		var alpha: float = 0.05 * (1.0 - float(edge) / 5.0)
		var band: float = 26.0
		draw_rect(Rect2(0.0, float(edge) * band * 0.6, width, band), Color(0.015, 0.025, 0.04, alpha * 0.6))
		draw_rect(Rect2(0.0, height - band - float(edge) * band * 0.6, width, band), Color(0.01, 0.02, 0.035, alpha))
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

func get_card_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key: Variant in _card_buttons.keys():
		ids.append(key as StringName)
	return ids


func get_card_count() -> int:
	_ensure_refs()
	return _card_buttons.size()


## Card button for a registry archetype id (null when unknown).
func get_card(map_type_id: StringName) -> Button:
	_ensure_refs()
	return _card_buttons.get(map_type_id, null) as Button


## Procedural preview control inside the card for [param map_type_id].
func get_card_preview(map_type_id: StringName) -> MapPreview:
	_ensure_refs()
	return _card_previews.get(map_type_id, null) as MapPreview


func get_back_button() -> Button:
	_ensure_refs()
	return _back_button


func get_selected_type_id() -> StringName:
	return MatchSetupState.get_map_type_id()


func get_title_text() -> String:
	_ensure_refs()
	return _title_label.text if _title_label != null else ""


func get_subtitle_text() -> String:
	_ensure_refs()
	return _subtitle_label.text if _subtitle_label != null else ""


func get_footer_hint_text() -> String:
	_ensure_refs()
	return _footer_hint.text if _footer_hint != null else ""


func get_hero_panel() -> Control:
	_ensure_refs()
	return _hero_panel


func get_hero_preview() -> MapPreview:
	_ensure_refs()
	return _hero_preview


func get_hero_type_id() -> StringName:
	return _hero_type_id


func get_hero_title_text() -> String:
	_ensure_refs()
	return _hero_title.text if _hero_title != null else ""


func get_hero_description_text() -> String:
	_ensure_refs()
	return _hero_description.text if _hero_description != null else ""


func get_hero_players_text() -> String:
	_ensure_refs()
	return _hero_players.text if _hero_players != null else ""


func get_hero_chip_texts() -> Array[String]:
	var texts: Array[String] = []
	if _hero_chips == null:
		return texts
	for child: Node in _hero_chips.get_children():
		if child is Label:
			texts.append((child as Label).text)
	return texts


func get_hero_select_button() -> Button:
	_ensure_refs()
	return _hero_select_button


func get_hero_select_button_text() -> String:
	_ensure_refs()
	return _hero_select_button.text if _hero_select_button != null else ""


func get_hero_state_badge() -> Label:
	_ensure_refs()
	return _hero_state_badge


func is_hero_selected_state() -> bool:
	return not _hero_type_id.is_empty() and _hero_type_id == get_selected_type_id()


func get_picker_count_text() -> String:
	_ensure_refs()
	return _picker_count.text if _picker_count != null else ""


## Picker header label copy: total count plus how many cards still sit below
## the visible scroll area.
static func format_picker_count(total: int, more_below: int) -> String:
	var base: String = PICKER_COUNT_FORMAT % maxi(total, 0)
	if more_below <= 0:
		return base
	return "%s · %d more below ▾" % [base, more_below]


func get_more_cards_below() -> int:
	return _count_cards_below_view()


## Shows [param map_type_id] in the hero detail panel without selecting it.
func preview_card(map_type_id: StringName) -> bool:
	_ensure_refs()
	if not _refs_ready or not _card_buttons.has(map_type_id):
		return false
	_previewed_card_id = map_type_id
	_sync_preview_state(true)
	return true


## Alias for [method preview_card] used by hover-driven automation.
func hover_card(map_type_id: StringName) -> bool:
	return preview_card(map_type_id)


## Activates the hero panel Select button for the currently previewed type.
func press_hero_select() -> bool:
	_ensure_refs()
	if _hero_type_id.is_empty():
		return false
	return select_type(_hero_type_id)


## Stores [param map_type_id] as the pending map type and returns to Game Setup.
## Unknown ids are rejected without emitting or navigating.
func select_type(map_type_id: StringName) -> bool:
	_ensure_refs()
	if not MatchSetupState.set_map_type(map_type_id):
		return false
	_refresh_selection()
	selection_made.emit(map_type_id)
	_navigate(SCENE_GAME_SETUP)
	return true


## Card activation (click / Enter): selects the card's archetype and returns.
func press_card(map_type_id: StringName) -> bool:
	return select_type(map_type_id)


## Cancels without changing the pending selection and returns to Game Setup.
func press_back() -> bool:
	back_requested.emit()
	_navigate(SCENE_GAME_SETUP)
	return true


## Rebuilds every card from the registry and re-applies the selected highlight.
func refresh_cards() -> void:
	_ensure_refs()
	if not _refs_ready:
		return
	_build_cards()
	_refresh_selection()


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
	_cards_grid = get_node_or_null(^"%CardsGrid") as GridContainer
	_cards_scroll = get_node_or_null(^"%CardsScroll") as ScrollContainer
	_empty_label = get_node_or_null(^"%EmptyLabel") as Label
	_footer_hint = get_node_or_null(^"%FooterHint") as Label
	_title_label = get_node_or_null(^"%TitleLabel") as Label
	_subtitle_label = get_node_or_null(^"%SubtitleLabel") as Label
	_back_button = get_node_or_null(^"%BackButton") as Button
	_hero_panel = get_node_or_null(^"%HeroPanel") as PanelContainer
	_hero_preview = get_node_or_null(^"%HeroPreview") as MapPreview
	_hero_title = get_node_or_null(^"%HeroTitleLabel") as Label
	_hero_description = get_node_or_null(^"%HeroDescription") as Label
	_hero_players = get_node_or_null(^"%HeroPlayersLabel") as Label
	_hero_chips = get_node_or_null(^"%HeroChips") as HFlowContainer
	_hero_select_button = get_node_or_null(^"%HeroSelectButton") as Button
	_hero_state_badge = get_node_or_null(^"%HeroStateBadge") as Label
	_picker_count = get_node_or_null(^"%PickerCountLabel") as Label
	_refs_ready = (
		_cards_grid != null and _cards_scroll != null and _empty_label != null
		and _footer_hint != null and _title_label != null and _subtitle_label != null
		and _back_button != null and _hero_panel != null and _hero_preview != null
		and _hero_title != null and _hero_description != null and _hero_players != null
		and _hero_chips != null and _hero_select_button != null
		and _hero_state_badge != null and _picker_count != null
	)
	if not _refs_ready:
		push_error("MapSelect: required nodes are missing from map_select.tscn.")


func _style_static_nodes() -> void:
	_hero_preview.set_surface_color(CARD_SURFACE)
	_hero_preview.ambient_motion = true
	_hero_preview.tooltip_text = ""
	_hero_state_badge.add_theme_stylebox_override("normal", _make_badge_style())
	_hero_state_badge.visible = false
	_hero_players.tooltip_text = "Suggested player count for this terrain layout."
	_hero_footer_hint_text()
	_apply_hero_button_style(false)
	if _cards_scroll != null:
		_cards_scroll.follow_focus = true


func _hero_footer_hint_text() -> void:
	var hint: Label = get_node_or_null(^"PageMargin/Page/Body/HeroPanel/HeroMargin/HeroColumn/HeroFooter/HeroFooterHint") as Label
	if hint != null:
		hint.text = HERO_FOOTER_HINT


func _connect_signals() -> void:
	if not _back_button.pressed.is_connected(_on_back_pressed):
		_back_button.pressed.connect(_on_back_pressed)
	if _hero_select_button != null and not _hero_select_button.pressed.is_connected(_on_hero_select_pressed):
		_hero_select_button.pressed.connect(_on_hero_select_pressed)
	if _cards_scroll != null:
		if not _cards_scroll.resized.is_connected(_update_scroll_affordance):
			_cards_scroll.resized.connect(_update_scroll_affordance)
		var bar: VScrollBar = _cards_scroll.get_v_scroll_bar()
		if bar != null:
			if not bar.value_changed.is_connected(_on_cards_scroll_changed):
				bar.value_changed.connect(_on_cards_scroll_changed)
			if not bar.changed.is_connected(_update_scroll_affordance):
				bar.changed.connect(_update_scroll_affordance)


func _on_cards_scroll_changed(_value: float) -> void:
	_update_scroll_affordance()


func _count_cards_below_view() -> int:
	if _cards_scroll == null or _card_buttons.is_empty():
		return 0
	var scroll_rect: Rect2 = _cards_scroll.get_global_rect()
	var count: int = 0
	for key: Variant in _card_buttons.keys():
		var card: Button = _card_buttons[key] as Button
		if card == null or not card.is_visible_in_tree():
			continue
		var rect: Rect2 = card.get_global_rect()
		if rect.end.y > scroll_rect.end.y + 2.0:
			count += 1
	return count


func _update_scroll_affordance() -> void:
	if not _refs_ready or _picker_count == null or _cards_scroll == null:
		return
	if _card_buttons.is_empty():
		_picker_count.text = PICKER_COUNT_FORMAT % 0
		return
	_picker_count.text = format_picker_count(_card_buttons.size(), _count_cards_below_view())


func _on_back_pressed() -> void:
	press_back()


func _on_hero_select_pressed() -> void:
	press_hero_select()


func _on_card_pressed(map_type_id: StringName) -> void:
	press_card(map_type_id)


func _on_card_mouse_entered(map_type_id: StringName) -> void:
	_hovered_card_id = map_type_id
	_previewed_card_id = map_type_id
	_sync_preview_state(true)


func _on_card_mouse_exited(map_type_id: StringName) -> void:
	if _hovered_card_id == map_type_id:
		_hovered_card_id = &""
		_sync_preview_state(true)


func _on_card_focus_entered(map_type_id: StringName) -> void:
	_focused_card_id = map_type_id
	_previewed_card_id = map_type_id
	_sync_preview_state(true)


func _on_card_focus_exited(map_type_id: StringName) -> void:
	if _focused_card_id == map_type_id:
		_focused_card_id = &""
		_sync_preview_state(true)


func _navigate(scene_path: String) -> void:
	navigation_requested.emit(scene_path)
	if not navigation_enabled or not is_inside_tree():
		return
	var error: Error = LoadingScreen.go_to_scene(scene_path)
	if error != OK:
		push_error("MapSelect: failed to open %s (error %d)." % [scene_path, error])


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


func _focus_initial() -> void:
	var selected: Button = get_card(MatchSetupState.get_map_type_id())
	if selected != null:
		selected.grab_focus()
		return
	if not _card_buttons.is_empty():
		var first: Button = _card_buttons.values()[0] as Button
		if first != null:
			first.grab_focus()
			return
	if _back_button != null:
		_back_button.grab_focus()


func _play_entrance() -> void:
	var page: Control = get_node_or_null(^"PageMargin/Page") as Control
	if page == null or not is_inside_tree() or MapPreview.prefers_reduced_motion():
		return
	if _entrance_tween != null and _entrance_tween.is_valid():
		_entrance_tween.kill()
	page.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_entrance_tween = create_tween()
	_entrance_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_entrance_tween.tween_property(page, "modulate:a", 1.0, ENTRANCE_DURATION)


# ---------------------------------------------------------------------------
# Card construction
# ---------------------------------------------------------------------------

func _build_cards() -> void:
	_clear_children(_cards_grid)
	_card_buttons.clear()
	_card_previews.clear()
	_card_badges.clear()
	_hovered_card_id = &""
	_focused_card_id = &""
	_previewed_card_id = &""
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	_cards_grid.columns = COLUMNS
	_cards_grid.add_theme_constant_override("h_separation", CARD_SEPARATION)
	_cards_grid.add_theme_constant_override("v_separation", CARD_SEPARATION)
	for map_type_id: StringName in ids:
		var card: Button = _build_card(map_type_id)
		_cards_grid.add_child(card)
		_card_buttons[map_type_id] = card
	_empty_label.visible = ids.is_empty()
	_cards_scroll.visible = not ids.is_empty()
	_picker_count.text = format_picker_count(ids.size(), 0)
	_wire_focus_neighbors(ids)
	_update_scroll_affordance.call_deferred()


func _wire_focus_neighbors(ids: Array[StringName]) -> void:
	var count: int = ids.size()
	for index: int in range(count):
		var card: Button = _card_buttons[ids[index]] as Button
		var column: int = index % COLUMNS
		if column > 0 and index - 1 >= 0:
			var left: Button = _card_buttons[ids[index - 1]] as Button
			card.focus_neighbor_left = card.get_path_to(left)
		if column < COLUMNS - 1 and index + 1 < count:
			var right: Button = _card_buttons[ids[index + 1]] as Button
			card.focus_neighbor_right = card.get_path_to(right)
		if index >= COLUMNS:
			var above: Button = _card_buttons[ids[index - COLUMNS]] as Button
			card.focus_neighbor_top = card.get_path_to(above)
		if index + COLUMNS < count:
			var below: Button = _card_buttons[ids[index + COLUMNS]] as Button
			card.focus_neighbor_bottom = card.get_path_to(below)


func _build_card(map_type_id: StringName) -> Button:
	var card := Button.new()
	card.name = "Card_%s" % String(map_type_id)
	card.toggle_mode = true
	card.focus_mode = Control.FOCUS_ALL
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(160.0, CARD_MIN_HEIGHT)
	card.clip_contents = true
	_apply_card_style(card)
	var margin := MarginContainer.new()
	margin.name = "Content"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", CARD_PADDING)
	margin.add_theme_constant_override("margin_top", CARD_PADDING)
	margin.add_theme_constant_override("margin_right", CARD_PADDING)
	margin.add_theme_constant_override("margin_bottom", CARD_PADDING)
	card.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	var preview := MapPreview.new()
	preview.name = "Preview_%s" % String(map_type_id)
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.custom_minimum_size = Vector2(0.0, CARD_PREVIEW_MIN_HEIGHT)
	preview.set_surface_color(CARD_SURFACE)
	preview.set_preview_for_type(map_type_id)
	column.add_child(preview)
	_card_previews[map_type_id] = preview
	column.add_child(_build_title_row(map_type_id))
	var description_text: String = MapTypeCatalog.get_description(map_type_id).strip_edges()
	var description := _make_label(description_text, 13, COLOR_DIM)
	description.name = "Description"
	# Single-line card budget: trim on a word boundary with a visible ellipsis
	# instead of clipping mid-word; the full sentence stays in the tooltip and
	# in the hero detail panel.
	description.autowrap_mode = TextServer.AUTOWRAP_OFF
	description.clip_text = true
	description.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.tooltip_text = description_text
	description.visible = not description_text.is_empty()
	column.add_child(description)
	var tags: PackedStringArray = MapTypeCatalog.get_tags(map_type_id)
	if not tags.is_empty():
		column.add_child(_build_tag_row(tags))
	card.pressed.connect(_on_card_pressed.bind(map_type_id))
	card.mouse_entered.connect(_on_card_mouse_entered.bind(map_type_id))
	card.mouse_exited.connect(_on_card_mouse_exited.bind(map_type_id))
	card.focus_entered.connect(_on_card_focus_entered.bind(map_type_id))
	card.focus_exited.connect(_on_card_focus_exited.bind(map_type_id))
	return card


func _build_title_row(map_type_id: StringName) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var title := _make_label(MapTypeCatalog.get_label(map_type_id), 17, COLOR_BRASS_TEXT)
	title.name = "Title"
	title.theme_type_variation = &"CardTitleLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.clip_text = true
	row.add_child(title)
	var badge := _make_label("SELECTED", 10, Color(0.08, 0.1, 0.13, 1.0))
	badge.name = "SelectedBadge"
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("normal", _make_badge_style())
	badge.visible = false
	row.add_child(badge)
	_card_badges[map_type_id] = badge
	return row


func _build_tag_row(tags: PackedStringArray) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.name = "Tags"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	for tag: String in tags:
		var cleaned: String = tag.strip_edges()
		if cleaned.is_empty():
			continue
		row.add_child(_make_chip(cleaned, false, 11))
	row.visible = row.get_child_count() > 0
	return row


# ---------------------------------------------------------------------------
# Selection, hero preview and interaction state
# ---------------------------------------------------------------------------

func _sync_preview_state(animate: bool) -> void:
	if not _refs_ready:
		return
	var selected_id: StringName = MatchSetupState.get_map_type_id()
	var ids: Array[StringName] = get_card_ids()
	var hovered_id: StringName = _hovered_card_id if ids.has(_hovered_card_id) else &""
	var focused_id: StringName = _focused_card_id if ids.has(_focused_card_id) else &""
	var target_id: StringName = _previewed_card_id if ids.has(_previewed_card_id) else selected_id
	if not ids.has(target_id):
		target_id = selected_id
	for key: Variant in _card_previews.keys():
		var map_type_id: StringName = key as StringName
		var preview: MapPreview = _card_previews[map_type_id] as MapPreview
		if preview == null:
			continue
		preview.set_interaction_state(
			map_type_id == hovered_id, map_type_id == selected_id, map_type_id == focused_id, animate
		)
	if not _hero_loaded or target_id != _hero_type_id:
		_update_hero(target_id, animate)
	else:
		_update_hero_selection_state(target_id, animate)


func _update_hero(map_type_id: StringName, animate: bool) -> void:
	if _hero_preview == null:
		return
	_hero_type_id = map_type_id
	_hero_loaded = true
	_hero_preview.set_preview_for_type(map_type_id)
	var model: Dictionary = _hero_preview.get_model()
	var label: String = MapTypeCatalog.get_label(map_type_id)
	var description: String = MapTypeCatalog.get_description(map_type_id).strip_edges()
	_hero_title.text = label
	_hero_description.text = description if not description.is_empty() else HERO_EMPTY_DESCRIPTION
	_hero_description.tooltip_text = description
	var recommended: String = str(model.get("recommended_players", MapPreview.DEFAULT_RECOMMENDED))
	_hero_players.text = HERO_PLAYERS_PREFIX + recommended
	_rebuild_hero_chips(map_type_id, str(model.get("biome_label", "")))
	_update_hero_selection_state(map_type_id, animate)


func _update_hero_selection_state(map_type_id: StringName, animate: bool) -> void:
	var selected: bool = map_type_id == get_selected_type_id()
	_hero_select_button.text = HERO_BUTTON_SELECTED_TEXT if selected else HERO_BUTTON_SELECT_TEXT
	_hero_state_badge.visible = selected
	_apply_hero_button_style(selected)
	if _hero_preview != null:
		_hero_preview.set_interaction_state(false, selected, false, animate)


func _rebuild_hero_chips(map_type_id: StringName, biome_label: String) -> void:
	_clear_children(_hero_chips)
	var biome_text: String = biome_label.strip_edges()
	if not biome_text.is_empty():
		var biome_chip: Label = _make_chip(biome_text, true, 11)
		biome_chip.name = "BiomeChip"
		biome_chip.tooltip_text = "Terrain biome"
		_hero_chips.add_child(biome_chip)
	for tag: String in MapTypeCatalog.get_tags(map_type_id):
		var cleaned: String = tag.strip_edges()
		if not cleaned.is_empty():
			_hero_chips.add_child(_make_chip(cleaned, false, 11))


func _refresh_selection() -> void:
	if not _refs_ready:
		return
	var selected_id: StringName = MatchSetupState.get_map_type_id()
	for key: Variant in _card_buttons.keys():
		var map_type_id: StringName = key as StringName
		var card: Button = _card_buttons[map_type_id] as Button
		var selected: bool = map_type_id == selected_id
		card.set_pressed_no_signal(selected)
		card.tooltip_text = ""
		var badge: Label = _card_badges.get(map_type_id, null) as Label
		if badge != null:
			badge.visible = selected
	if _footer_hint != null:
		_footer_hint.text = "Currently selected: %s  ·  %s" % [MatchSetupState.get_map_type_label(), DEFAULT_FOOTER_HINT]
	_previewed_card_id = selected_id
	_sync_preview_state(false)


# ---------------------------------------------------------------------------
# Styling helpers
# ---------------------------------------------------------------------------

func _apply_card_style(card: Button) -> void:
	card.add_theme_stylebox_override("normal", _make_card_style(
		CARD_BG, Color(0.78, 0.635, 0.37, 0.42), 1, 8
	))
	card.add_theme_stylebox_override("hover", _make_card_style(
		CARD_HOVER_BG, Color(0.96, 0.84, 0.58, 0.96), 2, 14
	))
	card.add_theme_stylebox_override("pressed", _make_card_style(
		CARD_SELECTED_BG, Color(0.98, 0.87, 0.58, 0.95), 2, 16
	))
	card.add_theme_stylebox_override("hover_pressed", _make_card_style(
		CARD_SELECTED_HOVER_BG, Color(1.0, 0.92, 0.7, 1.0), 2, 18
	))
	card.add_theme_stylebox_override("focus", _make_focus_style())
	card.add_theme_stylebox_override("disabled", _make_card_style(
		CARD_BG, Color(0.78, 0.635, 0.37, 0.42), 1, 8
	))
	# Button text is unused (rich content is anchored on top); keep it empty.
	card.text = ""


func _make_card_style(bg: Color, border: Color, width: int, shadow_size: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(12)
	box.anti_aliasing = true
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.42 if width > 1 else 0.3)
	box.shadow_size = shadow_size
	box.shadow_offset = Vector2(0.0, 4.0)
	return box


func _make_focus_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = Color(0.98, 0.88, 0.62, 0.92)
	box.set_border_width_all(2)
	box.set_corner_radius_all(12)
	box.expand_margin_left = 3.0
	box.expand_margin_right = 3.0
	box.expand_margin_top = 3.0
	box.expand_margin_bottom = 3.0
	return box


func _make_badge_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.86, 0.74, 0.46, 1.0)
	box.border_color = Color(0.98, 0.91, 0.72, 0.9)
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.content_margin_left = 8.0
	box.content_margin_right = 8.0
	box.content_margin_top = 2.0
	box.content_margin_bottom = 3.0
	return box


func _make_tag_style() -> StyleBoxFlat:
	return _make_chip_style(false)


func _make_chip_style(biome: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = COLOR_BIOME_BG if biome else Color(0.86, 0.74, 0.46, 0.14)
	box.border_color = COLOR_BIOME_BORDER if biome else Color(0.86, 0.74, 0.46, 0.36)
	box.set_border_width_all(1)
	box.set_corner_radius_all(9)
	box.content_margin_left = 8.0
	box.content_margin_right = 8.0
	box.content_margin_top = 2.0
	box.content_margin_bottom = 3.0
	return box


func _make_chip(text: String, biome: bool, font_size: int) -> Label:
	var chip: Label = _make_label(text, font_size, COLOR_BIOME_TEXT if biome else COLOR_BRASS)
	chip.theme_type_variation = &"StrongLabel"
	chip.add_theme_stylebox_override("normal", _make_chip_style(biome))
	return chip


func _apply_hero_button_style(selected: bool) -> void:
	if _hero_select_button == null:
		return
	var normal_bg := Color(0.17, 0.30, 0.2, 0.98) if selected else Color(0.76, 0.61, 0.33, 1.0)
	var normal_border := Color(0.62, 0.84, 0.56, 0.9) if selected else Color(0.98, 0.91, 0.72, 0.95)
	var hover_bg := Color(0.21, 0.36, 0.24, 1.0) if selected else Color(0.89, 0.74, 0.43, 1.0)
	var hover_border := Color(0.76, 0.93, 0.68, 1.0) if selected else Color(1.0, 0.96, 0.82, 1.0)
	var pressed_bg := Color(0.12, 0.22, 0.15, 1.0) if selected else Color(0.64, 0.5, 0.26, 1.0)
	var font_color := Color(0.87, 0.95, 0.83, 1.0) if selected else Color(0.07, 0.09, 0.12, 1.0)
	var font_hover := Color(0.94, 0.99, 0.92, 1.0) if selected else Color(0.05, 0.07, 0.1, 1.0)
	_hero_select_button.add_theme_stylebox_override("normal", WarsOfZurnaTheme.button_box(normal_bg, normal_border, 8, 22.0, 9.0, 2, 6))
	_hero_select_button.add_theme_stylebox_override("hover", WarsOfZurnaTheme.button_box(hover_bg, hover_border, 8, 22.0, 9.0, 2, 10))
	_hero_select_button.add_theme_stylebox_override("pressed", WarsOfZurnaTheme.button_box(pressed_bg, normal_border, 8, 22.0, 9.0, 1, 0))
	_hero_select_button.add_theme_stylebox_override("focus", WarsOfZurnaTheme.outline_box(WarsOfZurnaTheme.FOCUS, 10, 2, 2.0))
	_hero_select_button.add_theme_color_override("font_color", font_color)
	_hero_select_button.add_theme_color_override("font_hover_color", font_hover)
	_hero_select_button.add_theme_color_override("font_pressed_color", font_color)
	_hero_select_button.add_theme_color_override("font_focus_color", font_hover)
	_hero_select_button.add_theme_font_override("font", WarsOfZurnaTheme.font(&"button"))
	WarsOfZurnaTheme.apply_scaled_font(_hero_select_button, 17)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
