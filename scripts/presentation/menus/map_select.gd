class_name MapSelect
extends Control
## Full-screen map archetype (generation type) picker reachable from Game Setup.
##
## Lists every archetype from [MapArchetypeRegistry] (via [MapTypeCatalog]) as a
## rich card with a procedural [MapPreview] schematic, Turkish type name,
## description and tag chips. Clicking a card or pressing Enter on it stores
## the choice in [MatchSetupState] and returns to Game Setup; Back / Esc cancel
## without changing the pending selection.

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
const DEFAULT_FOOTER_HINT: String = "Bir karta tıkla veya Enter'a bas — seçim kaydedilir ve Harita Kurulumu'na dönülür."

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
var _refs_ready: bool = false


func _ready() -> void:
	_ensure_refs()
	if not _refs_ready:
		return
	_build_cards()
	_connect_signals()
	_apply_responsive_canvas()
	_refresh_selection()
	_focus_initial()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_responsive_canvas()
		queue_redraw()


## Slate backdrop with heraldic halo, diagonal banners and brass frame, matching
## the nation select and Game Setup pages.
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
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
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
	_refs_ready = (
		_cards_grid != null and _cards_scroll != null and _empty_label != null
		and _footer_hint != null and _title_label != null and _subtitle_label != null
		and _back_button != null
	)
	if not _refs_ready:
		push_error("MapSelect: required nodes are missing from map_select.tscn.")


func _connect_signals() -> void:
	if not _back_button.pressed.is_connected(_on_back_pressed):
		_back_button.pressed.connect(_on_back_pressed)


func _on_back_pressed() -> void:
	press_back()


func _on_card_pressed(map_type_id: StringName) -> void:
	press_card(map_type_id)


func _navigate(scene_path: String) -> void:
	navigation_requested.emit(scene_path)
	if not navigation_enabled or not is_inside_tree():
		return
	var error: Error = get_tree().change_scene_to_file(scene_path)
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
	elif not _card_buttons.is_empty():
		var first: Button = _card_buttons.values()[0] as Button
		if first != null:
			first.grab_focus()
	elif _back_button != null:
		_back_button.grab_focus()


# ---------------------------------------------------------------------------
# Card construction
# ---------------------------------------------------------------------------

static func _columns_for_count(count: int) -> int:
	if count <= 0:
		return 1
	if count <= 3:
		return count
	if count == 4:
		return 2
	if count <= 6:
		return 3
	return 4


func _build_cards() -> void:
	_clear_children(_cards_grid)
	_card_buttons.clear()
	_card_previews.clear()
	_card_badges.clear()
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	var columns: int = _columns_for_count(ids.size())
	var rows: int = maxi(1, ceili(float(ids.size()) / float(columns)))
	_cards_grid.columns = columns
	_cards_grid.add_theme_constant_override("h_separation", 14)
	_cards_grid.add_theme_constant_override("v_separation", 14)
	# Two rows fill the body height; extra rows scroll instead of clipping.
	var card_min_height: float = 250.0 if rows <= 2 else 232.0
	for map_type_id: StringName in ids:
		var card: Button = _build_card(map_type_id, card_min_height)
		_cards_grid.add_child(card)
		_card_buttons[map_type_id] = card
	_empty_label.visible = ids.is_empty()
	_cards_scroll.visible = not ids.is_empty()


func _build_card(map_type_id: StringName, min_height: float) -> Button:
	var card := Button.new()
	card.name = "Card_%s" % String(map_type_id)
	card.toggle_mode = true
	card.focus_mode = Control.FOCUS_ALL
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(150.0, min_height)
	card.clip_contents = true
	_apply_card_style(card, false)
	var margin := MarginContainer.new()
	margin.name = "Content"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var preview := MapPreview.new()
	preview.name = "Preview_%s" % String(map_type_id)
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.custom_minimum_size = Vector2(0.0, 96.0)
	preview.set_preview_for_type(map_type_id)
	column.add_child(preview)
	_card_previews[map_type_id] = preview
	column.add_child(_build_title_row(map_type_id))
	var tags: PackedStringArray = MapTypeCatalog.get_tags(map_type_id)
	if not tags.is_empty():
		column.add_child(_build_tag_row(tags))
	var description_text: String = MapTypeCatalog.get_description(map_type_id).strip_edges()
	if not description_text.is_empty():
		var description := _make_label(description_text, 12, COLOR_DIM)
		description.name = "Description"
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(description)
	card.pressed.connect(_on_card_pressed.bind(map_type_id))
	return card


func _build_title_row(map_type_id: StringName) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var title := _make_label(MapTypeCatalog.get_label(map_type_id), 19, COLOR_BRASS_TEXT)
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	var badge := _make_label("SEÇİLİ", 10, Color(0.08, 0.1, 0.13, 1.0))
	badge.name = "SelectedBadge"
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("normal", _make_badge_style())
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
		var chip := _make_label(cleaned, 11, COLOR_BRASS)
		chip.add_theme_stylebox_override("normal", _make_tag_style())
		row.add_child(chip)
	return row


func _refresh_selection() -> void:
	var selected_id: StringName = MatchSetupState.get_map_type_id()
	for key: Variant in _card_buttons.keys():
		var map_type_id: StringName = key as StringName
		var card: Button = _card_buttons[map_type_id] as Button
		var selected: bool = map_type_id == selected_id
		card.set_pressed_no_signal(selected)
		card.tooltip_text = "%s — %s" % [
			MapTypeCatalog.get_label(map_type_id), MapTypeCatalog.get_description(map_type_id),
		]
		var badge: Label = _card_badges.get(map_type_id, null) as Label
		if badge != null:
			badge.visible = selected
		var preview: MapPreview = _card_previews.get(map_type_id, null) as MapPreview
		if preview != null:
			preview.modulate = Color(1.0, 1.0, 1.0, 1.0) if selected else Color(0.9, 0.92, 0.95, 0.92)
	if _footer_hint != null:
		_footer_hint.text = "Şu an seçili: %s  ·  %s" % [MatchSetupState.get_map_type_label(), DEFAULT_FOOTER_HINT]


# ---------------------------------------------------------------------------
# Styling helpers
# ---------------------------------------------------------------------------

func _apply_card_style(card: Button, selected: bool) -> void:
	var normal := _make_card_style(
		Color(0.075, 0.102, 0.14, 0.97) if selected else Color(0.052, 0.075, 0.105, 0.97),
		Color(0.98, 0.87, 0.58, 0.95) if selected else Color(0.78, 0.635, 0.37, 0.42),
		2 if selected else 1,
		selected
	)
	var hover := _make_card_style(
		Color(0.09, 0.118, 0.155, 0.98),
		Color(1.0, 0.92, 0.7, 1.0) if selected else Color(0.94, 0.8, 0.52, 0.85),
		2 if selected else 1,
		selected
	)
	card.add_theme_stylebox_override("normal", normal)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", _make_card_style(
		Color(0.075, 0.102, 0.14, 0.98), Color(0.98, 0.87, 0.58, 0.95), 2, true
	))
	card.add_theme_stylebox_override("hover_pressed", _make_card_style(
		Color(0.09, 0.118, 0.155, 0.98), Color(1.0, 0.92, 0.7, 1.0), 2, true
	))
	card.add_theme_stylebox_override("focus", _make_focus_style())
	card.add_theme_stylebox_override("disabled", normal)
	# Button text is unused (rich content is anchored on top); keep it empty.
	card.text = ""


func _make_card_style(bg: Color, border: Color, width: int, selected: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(12)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.42) if selected else Color(0.0, 0.0, 0.0, 0.3)
	box.shadow_size = 14 if selected else 8
	box.shadow_offset = Vector2(0.0, 4.0)
	if selected:
		box.border_color = border
	return box


func _make_focus_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = Color(0.98, 0.88, 0.62, 0.9)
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


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
