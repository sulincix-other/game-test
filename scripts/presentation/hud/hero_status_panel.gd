class_name HeroStatusPanel
extends PanelContainer
## Read-only HUD widget that presents one hero's name and authoritative health.
##
## Bind it to a HeroState; it listens to health_changed/died and refreshes its
## ProgressBar and numeric label. It never writes to HeroState, so it is safe
## to use on clients that only mirror replicated state.

const PANEL_MIN_SIZE := Vector2(360.0, 128.0)

const TEAM_BLUE := Color(0.294, 0.565, 0.902, 1.0)
const DEFAULT_SUBTITLE_TEXT := "HERO  ·  TEAM BLUE"
const SUBTITLE_TEXT_LIGHTEN := 0.35
const SLATE_BACKGROUND := Color(0.051, 0.071, 0.098, 0.95)
const GOLD_BORDER := Color(0.780, 0.635, 0.353, 0.62)

const TEXT_PRIMARY := Color(0.933, 0.914, 0.863, 1.0)
const TEXT_MUTED := Color(0.639, 0.686, 0.741, 0.95)
const TEAM_BLUE_TEXT := Color(0.553, 0.722, 0.945, 0.95)
const HEALTHY_TEXT := Color(0.659, 0.831, 0.510, 1.0)
const FALLEN_TEXT := Color(0.933, 0.482, 0.424, 1.0)

const BAR_BACKGROUND := Color(0.024, 0.035, 0.051, 0.96)
const BAR_BORDER := Color(0.780, 0.635, 0.353, 0.42)
const FILL_HEALTHY := Color(0.561, 0.741, 0.365, 1.0)
const FILL_WOUNDED := Color(0.847, 0.678, 0.298, 1.0)
const FILL_CRITICAL := Color(0.847, 0.380, 0.302, 1.0)
const FILL_FALLEN := Color(0.267, 0.290, 0.322, 0.9)

const WOUNDED_THRESHOLD := 0.5
const CRITICAL_THRESHOLD := 0.25

var _bound_state: HeroState = null
var _hero_display_name: String = ""

var _team_accent_color: Color = TEAM_BLUE
var _team_subtitle_text: String = DEFAULT_SUBTITLE_TEXT
var _team_subtitle_color: Color = TEAM_BLUE_TEXT

var _ui_built: bool = false
var _accent_rect: ColorRect
var _subtitle_label: Label
var _hero_name_label: Label
var _health_state_label: Label
var _health_bar: ProgressBar
var _health_value_label: Label
var _health_fill_style: StyleBoxFlat
var _bar_overlay: BarOverlay
var _portrait: PortraitBadge
var _alive_pill_style: StyleBoxFlat
var _fallen_pill_style: StyleBoxFlat


func _init() -> void:
	_ensure_ui()


## Binds the panel to an authoritative hero state. Selection always starts from
## the state's current values, which for a fresh hero is full health.
func bind_state(state: HeroState, hero_display_name: String) -> void:
	_ensure_ui()
	if _bound_state == state:
		_hero_display_name = hero_display_name
		refresh_from_state()
		return

	_disconnect_bound_state()
	_bound_state = state
	_hero_display_name = hero_display_name
	if _bound_state != null:
		if not _bound_state.health_changed.is_connected(_on_health_changed):
			_bound_state.health_changed.connect(_on_health_changed)
		if not _bound_state.died.is_connected(_on_hero_died):
			_bound_state.died.connect(_on_hero_died)
	refresh_from_state()


## Restyles the card for a team (hero, enemy, ally). Safe to call before or
## after bind_state(); it only changes the accent strip and subtitle label.
func set_team_style(accent_color: Color, subtitle_text: String) -> void:
	_ensure_ui()
	_team_accent_color = accent_color
	_team_subtitle_text = subtitle_text
	_team_subtitle_color = accent_color.lightened(SUBTITLE_TEXT_LIGHTEN)
	_accent_rect.color = _team_accent_color
	_subtitle_label.text = _team_subtitle_text
	_subtitle_label.add_theme_color_override("font_color", _team_subtitle_color)
	if _portrait != null:
		_portrait.set_accent(_team_accent_color)


func get_team_accent_color() -> Color:
	_ensure_ui()
	return _team_accent_color


func get_subtitle_text() -> String:
	_ensure_ui()
	return _team_subtitle_text


func get_subtitle_color() -> Color:
	_ensure_ui()
	return _team_subtitle_color


## Stops listening to the bound state and resets the panel to an idle readout.
func unbind_state() -> void:
	_ensure_ui()
	_disconnect_bound_state()
	_bound_state = null
	_hero_display_name = ""
	refresh_from_state()


## Re-reads the bound state and updates every displayed value. Safe to call at
## any time, including when nothing is bound.
func refresh_from_state() -> void:
	_ensure_ui()
	if _bound_state == null:
		_apply_unbound_display()
		return

	var max_health: float = maxf(_bound_state.get_max_health(), 1.0)
	_hero_name_label.text = _resolve_display_name()
	_health_bar.max_value = max_health
	if not _bound_state.is_alive():
		_apply_fallen_display()
		return

	var current_health: float = clampf(_bound_state.get_current_health(), 0.0, max_health)
	_health_bar.value = current_health
	_health_value_label.text = "%d / %d" % [ceili(current_health), ceili(max_health)]
	_health_value_label.add_theme_color_override("font_color", TEXT_PRIMARY)
	_apply_state_pill("ALIVE", HEALTHY_TEXT, _alive_pill_style)
	_apply_fill_color(current_health / max_health)
	_set_bar_overlay(current_health / max_health, true)


func get_bound_state() -> HeroState:
	return _bound_state


func get_displayed_hero_name() -> String:
	_ensure_ui()
	return _hero_name_label.text


func get_health_text() -> String:
	_ensure_ui()
	return _health_value_label.text


func get_health_bar_value() -> float:
	_ensure_ui()
	return _health_bar.value


func get_health_bar_max() -> float:
	_ensure_ui()
	return _health_bar.max_value


## Wheel events over a STOP panel can still fall through to _unhandled_input;
## accept them here so the widget is self-contained for camera zoom guards.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index in [
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
			MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT,
		]:
			accept_event()


func _on_health_changed(_current_health: float, _max_health: float) -> void:
	refresh_from_state()


func _on_hero_died() -> void:
	refresh_from_state()


func _disconnect_bound_state() -> void:
	if _bound_state == null or not is_instance_valid(_bound_state):
		return
	if _bound_state.health_changed.is_connected(_on_health_changed):
		_bound_state.health_changed.disconnect(_on_health_changed)
	if _bound_state.died.is_connected(_on_hero_died):
		_bound_state.died.disconnect(_on_hero_died)


func _resolve_display_name() -> String:
	if not _hero_display_name.strip_edges().is_empty():
		return _hero_display_name
	if _bound_state != null and _bound_state.definition != null:
		return _bound_state.definition.display_name
	return "Hero"


func _apply_unbound_display() -> void:
	_hero_name_label.text = "No hero"
	_apply_state_pill("", TEXT_MUTED, null)
	_health_bar.max_value = 1.0
	_health_bar.value = 0.0
	_health_value_label.text = "-- / --"
	_health_value_label.add_theme_color_override("font_color", TEXT_MUTED)
	_health_fill_style.bg_color = FILL_FALLEN
	_set_bar_overlay(0.0, false)
	if _portrait != null:
		_portrait.set_active(false)


func _apply_fallen_display() -> void:
	_health_bar.value = 0.0
	_health_value_label.text = "Fallen"
	_health_value_label.add_theme_color_override("font_color", FALLEN_TEXT)
	_apply_state_pill("FALLEN", FALLEN_TEXT, _fallen_pill_style)
	_health_fill_style.bg_color = FILL_FALLEN
	_set_bar_overlay(0.0, false)
	if _portrait != null:
		_portrait.set_active(false)


func _apply_state_pill(text: String, text_color: Color, style: StyleBox) -> void:
	_health_state_label.text = text
	_health_state_label.add_theme_color_override("font_color", text_color)
	if style != null:
		_health_state_label.add_theme_stylebox_override("normal", style)


func _set_bar_overlay(fraction: float, active: bool) -> void:
	if _bar_overlay != null:
		_bar_overlay.set_fraction(fraction, active)
	if _portrait != null and active:
		_portrait.set_active(true)


func _apply_fill_color(health_fraction: float) -> void:
	var fill_color: Color = FILL_HEALTHY
	if health_fraction <= CRITICAL_THRESHOLD:
		fill_color = FILL_CRITICAL
	elif health_fraction <= WOUNDED_THRESHOLD:
		fill_color = FILL_WOUNDED
	_health_fill_style.bg_color = fill_color


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	custom_minimum_size = PANEL_MIN_SIZE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _build_panel_style())

	var layout := HBoxContainer.new()
	layout.name = "Layout"
	layout.add_theme_constant_override("separation", 0)
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layout)

	_accent_rect = ColorRect.new()
	_accent_rect.name = "TeamAccent"
	_accent_rect.color = _team_accent_color
	_accent_rect.custom_minimum_size = Vector2(5.0, 0.0)
	_accent_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_accent_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(_accent_rect)

	var margin := MarginContainer.new()
	margin.name = "ContentMargin"
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 8)
	layout.add_child(margin)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 3)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.name = "HeaderRow"
	header.add_theme_constant_override("separation", 9)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(header)

	_portrait = PortraitBadge.new()
	_portrait.name = "PortraitBadge"
	_portrait.custom_minimum_size = Vector2(40.0, 40.0)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait.set_accent(_team_accent_color)
	header.add_child(_portrait)

	_hero_name_label = _make_label("HeroNameLabel", "No hero", 22, TEXT_PRIMARY)
	_hero_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hero_name_label.clip_text = true
	_hero_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_hero_name_label)

	_health_state_label = _make_label("HealthStateLabel", "", 11, HEALTHY_TEXT)
	_health_state_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_health_state_label)

	_subtitle_label = _make_label("TeamLabel", _team_subtitle_text, 11, _team_subtitle_color)
	column.add_child(_subtitle_label)

	_health_bar = ProgressBar.new()
	_health_bar.name = "HealthBar"
	_health_bar.min_value = 0.0
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	_health_bar.show_percentage = false
	_health_bar.custom_minimum_size = Vector2(0.0, 16.0)
	_health_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_health_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_fill_style = _build_bar_style(FILL_HEALTHY)
	_health_bar.add_theme_stylebox_override("background", _build_bar_style(BAR_BACKGROUND, BAR_BORDER))
	_health_bar.add_theme_stylebox_override("fill", _health_fill_style)
	column.add_child(_health_bar)

	_bar_overlay = BarOverlay.new()
	_bar_overlay.name = "BarOverlay"
	_bar_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_bar.add_child(_bar_overlay)
	_bar_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var footer := HBoxContainer.new()
	footer.name = "FooterRow"
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(footer)

	var health_caption := _make_label("HealthCaptionLabel", "HEALTH", 10, TEXT_MUTED)
	health_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	health_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(health_caption)

	_health_value_label = _make_label("HealthValueLabel", "100 / 100", 17, TEXT_PRIMARY)
	_health_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_health_value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(_health_value_label)

	_alive_pill_style = _build_pill_style(HEALTHY_TEXT, Color(0.08, 0.145, 0.085, 0.92))
	_fallen_pill_style = _build_pill_style(FALLEN_TEXT, Color(0.17, 0.075, 0.065, 0.94))
	_apply_unbound_display()


func _make_label(node_name: String, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _build_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = SLATE_BACKGROUND
	style.border_color = GOLD_BORDER
	style.set_border_width_all(1)
	style.border_width_left = 0
	style.set_corner_radius_all(8)
	style.corner_radius_top_left = 0
	style.corner_radius_bottom_left = 0
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0.0, 3.0)
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


func _build_bar_style(fill_color: Color, border_color: Color = Color(0.0, 0.0, 0.0, 0.0)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill_color
	style.border_color = border_color
	style.set_border_width_all(1 if border_color.a > 0.0 else 0)
	style.set_corner_radius_all(5)
	return style


func _build_pill_style(tint: Color, background: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = Color(tint.r, tint.g, tint.b, 0.6)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 2.0
	return style


## Draws gloss/highlight sheen over the filled part of the bar plus eight
## segment ticks so health loss reads at a glance without changing the ProgressBar.
class BarOverlay extends Control:
	var _fraction: float = 0.0
	var _active: bool = false

	func set_fraction(fraction: float, active: bool) -> void:
		_fraction = clampf(fraction, 0.0, 1.0)
		_active = active
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if _active and _fraction > 0.0:
			var filled: float = w * _fraction
			if filled > 8.0:
				draw_rect(Rect2(2.5, 2.0, filled - 5.0, h * 0.34), Color(1.0, 1.0, 1.0, 0.17))
				draw_rect(Rect2(2.5, 2.0, filled - 5.0, 1.2), Color(1.0, 1.0, 1.0, 0.24))
				draw_rect(Rect2(2.5, h - 4.0, filled - 5.0, 2.0), Color(0.0, 0.0, 0.0, 0.14))
		# Segment ticks (8 divisions) with a faint highlight edge.
		for index: int in range(1, 8):
			var x: float = w * float(index) / 8.0
			draw_line(Vector2(x, 1.0), Vector2(x, h - 1.0), Color(0.0, 0.0, 0.0, 0.36), 1.0)
			draw_line(Vector2(x + 1.0, 2.0), Vector2(x + 1.0, h - 2.0), Color(1.0, 1.0, 1.0, 0.06), 1.0)


## Round team-accented badge with a procedural knight helm glyph. Reads as the
## bound hero portrait on both the blue hero card and the crimson enemy card.
class PortraitBadge extends Control:
	var _accent: Color = Color(0.294, 0.565, 0.902, 1.0)
	var _active: bool = true

	func set_accent(accent: Color) -> void:
		_accent = accent
		queue_redraw()

	func set_active(active: bool) -> void:
		if _active == active:
			return
		_active = active
		modulate = Color(1.0, 1.0, 1.0, 1.0) if active else Color(0.82, 0.84, 0.88, 0.72)
		queue_redraw()

	func _draw() -> void:
		var scale_f: float = minf(size.x, size.y) / 40.0
		draw_set_transform(Vector2((size.x - 40.0 * scale_f) * 0.5, (size.y - 40.0 * scale_f) * 0.5), 0.0, Vector2(scale_f, scale_f))
		var accent_light: Color = _accent.lightened(0.28)
		var center := Vector2(20.0, 20.0)
		draw_circle(center, 19.0, Color(0.063, 0.098, 0.145, 1.0))
		draw_circle(center, 16.6, Color(0.086, 0.131, 0.188, 1.0))
		draw_arc(center, 18.6, 0.0, TAU, 36, accent_light, 2.2, true)
		draw_arc(center, 16.4, -2.5, -0.55, 14, Color(1.0, 1.0, 1.0, 0.18), 1.4, true)
		# Plume crest behind the helm dome.
		draw_arc(Vector2(20.0, 15.0), 7.2, PI * 1.06, PI * 1.94, 14, accent_light, 3.0, true)
		draw_circle(Vector2(20.0, 7.4), 2.3, accent_light)
		# Bucket helm: steel left face + shaded right face.
		draw_colored_polygon(PackedVector2Array([
			Vector2(12.5, 14.5), Vector2(15.0, 10.0), Vector2(20.0, 8.5), Vector2(20.0, 31.0),
			Vector2(17.5, 30.5), Vector2(14.0, 27.5), Vector2(12.0, 21.5),
		]), Color(0.878, 0.871, 0.816, 1.0))
		draw_colored_polygon(PackedVector2Array([
			Vector2(20.0, 8.5), Vector2(25.0, 10.0), Vector2(27.5, 14.5), Vector2(28.0, 21.5),
			Vector2(26.0, 27.5), Vector2(22.5, 30.5), Vector2(20.0, 31.0),
		]), Color(0.745, 0.757, 0.729, 1.0))
		# Visor slits.
		draw_rect(Rect2(13.6, 16.6, 12.8, 3.0), Color(0.047, 0.075, 0.110, 1.0))
		draw_rect(Rect2(19.1, 16.6, 1.8, 8.2), Color(0.047, 0.075, 0.110, 1.0))
		draw_rect(Rect2(18.2, 12.6, 3.6, 1.6), Color(0.86, 0.73, 0.46, 0.9))
