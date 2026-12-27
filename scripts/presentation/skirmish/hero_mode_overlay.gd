class_name HeroModeOverlay
extends CanvasLayer
## Presentation-only overlay for the nation hero: a compact RTS hint chip
## ("T — Hero Mode · <name>") plus a third-person HUD (crosshair, hero name,
## health bar, controls line, transient toast, respawn countdown). Reads hero
## state from the authoritative world each frame and never mutates gameplay.

const BG_COLOR := Color(0.0706, 0.0863, 0.1098, 0.93)
const BORDER_COLOR := Color(0.78, 0.635, 0.353, 0.55)
const GOLD_COLOR := Color(0.92, 0.80, 0.52, 1.0)
const TEXT_COLOR := Color(0.94, 0.94, 0.92, 1.0)
const MUTED_COLOR := Color(0.72, 0.76, 0.80, 0.95)
const HP_FILL_COLOR := Color(0.44, 0.76, 0.42, 1.0)
const HP_LOW_COLOR := Color(0.86, 0.36, 0.28, 1.0)
const HP_BACK_COLOR := Color(0.16, 0.18, 0.21, 0.95)
const TOAST_SECONDS: float = 1.5
const HINT_TEXT_FORMAT: String = "T — Hero Mode · %s"
const RESPAWN_TEXT_FORMAT: String = "%s has fallen — returning in %ds"
const CONTROLS_TEXT: String = "WASD Move  ·  Mouse Look  ·  LMB Attack  ·  Shift Sprint  ·  T Back to RTS"

var _world: Node = null
var _controller: HeroThirdPersonController = null
var _local_player_id: int = 1
var _built: bool = false
var _hint_panel: PanelContainer = null
var _hint_label: Label = null
var _hero_root: Control = null
var _hero_card: PanelContainer = null
var _crosshair: Control = null
var _hero_name_label: Label = null
var _health_bar: Control = null
var _health_text_label: Label = null
var _controls_label: Label = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_remaining: float = 0.0
var _hint_text_cache: String = ""
var _name_text_cache: String = ""
var _health_text_cache: String = ""
var _health_ratio: float = 1.0
var _last_health_bar_ratio: float = -1.0


func _ready() -> void:
	layer = 12
	_ensure_built()


## Binds the overlay to the live world and the hero controller.
func configure(world: Node, controller: HeroThirdPersonController, local_player_id: int = 1) -> void:
	_world = world
	_local_player_id = local_player_id
	if _controller != controller:
		if _controller != null and is_instance_valid(_controller) and _controller.feedback.is_connected(_on_feedback):
			_controller.feedback.disconnect(_on_feedback)
		_controller = controller
		if _controller != null and not _controller.feedback.is_connected(_on_feedback):
			_controller.feedback.connect(_on_feedback)
	_ensure_built()
	_refresh()


func is_hero_hint_visible() -> bool:
	_ensure_built()
	return _hint_panel != null and _hint_panel.visible


func is_hero_hud_visible() -> bool:
	_ensure_built()
	return _hero_root != null and _hero_root.visible


func is_toast_visible() -> bool:
	_ensure_built()
	return _toast_panel != null and _toast_panel.visible


func get_hint_text() -> String:
	return _hint_label.text if _hint_label != null else ""


func get_hero_name_text() -> String:
	return _hero_name_label.text if _hero_name_label != null else ""


func get_health_text() -> String:
	return _health_text_label.text if _health_text_label != null else ""


func get_controls_text() -> String:
	return _controls_label.text if _controls_label != null else ""


func get_toast_text() -> String:
	return _toast_label.text if _toast_label != null else ""


func _process(delta: float) -> void:
	if _toast_remaining > 0.0:
		_toast_remaining = maxf(_toast_remaining - delta, 0.0)
		if _toast_panel != null:
			_toast_panel.visible = _toast_remaining > 0.0
	_refresh()


func _on_feedback(message: String, is_error: bool) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.62, 1.0) if is_error else TEXT_COLOR)
	_toast_panel.visible = true
	_toast_remaining = TOAST_SECONDS


func _refresh() -> void:
	if not _built:
		return
	var heroes_enabled: bool = _is_heroes_enabled()
	var active: bool = _controller != null and is_instance_valid(_controller) and _controller.is_hero_mode_active()
	var hero: SkirmishUnitEntity = _get_hero_unit() if heroes_enabled else null
	var hud_visible: bool = heroes_enabled and active and hero != null
	_hero_root.visible = hud_visible
	_hint_panel.visible = false
	if heroes_enabled and not active:
		if hero != null:
			_set_hint_text(HINT_TEXT_FORMAT % hero.get_display_name())
			_hint_panel.visible = true
		else:
			var remaining: float = _get_respawn_remaining()
			if remaining > 0.0:
				_set_hint_text(RESPAWN_TEXT_FORMAT % [_get_hero_name(), int(ceil(remaining))])
				_hint_panel.visible = true
	if not hud_visible or hero == null:
		return
	var health: float = hero.get_health()
	var max_health: float = maxf(hero.get_max_health(), 1.0)
	_set_label_text(_hero_name_label, hero.get_display_name(), "_name_text_cache")
	_health_ratio = clampf(health / max_health, 0.0, 1.0)
	_set_label_text(_health_text_label, "%d / %d" % [int(ceil(health)), int(round(max_health))], "_health_text_cache")
	if not is_equal_approx(_health_ratio, _last_health_bar_ratio):
		_last_health_bar_ratio = _health_ratio
		if _health_bar != null and _health_bar.has_method("set_ratio"):
			_health_bar.call("set_ratio", _health_ratio)


func _set_hint_text(text: String) -> void:
	if text == _hint_text_cache or _hint_label == null:
		return
	_hint_text_cache = text
	_hint_label.text = text


func _set_label_text(label: Label, text: String, cache_key: String) -> void:
	if label == null:
		return
	var current: String = String(get(cache_key))
	if current == text:
		return
	set(cache_key, text)
	label.text = text


func _is_heroes_enabled() -> bool:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("is_heroes_enabled"):
		return false
	return bool(_world.call("is_heroes_enabled"))


func _get_hero_unit() -> SkirmishUnitEntity:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_unit"):
		return null
	return _world.call("get_hero_unit", _local_player_id) as SkirmishUnitEntity


func _get_respawn_remaining() -> float:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_respawn_remaining"):
		return 0.0
	return maxf(float(_world.call("get_hero_respawn_remaining", _local_player_id)), 0.0)


func _get_hero_name() -> String:
	if _world != null and is_instance_valid(_world) and _world.has_method("get_player_hero_definition"):
		var definition: HeroDefinition = _world.call("get_player_hero_definition", _local_player_id) as HeroDefinition
		if definition != null:
			return definition.display_name
	return "Hero"


func _build_styles() -> Dictionary:
	var panel := StyleBoxFlat.new()
	panel.bg_color = BG_COLOR
	panel.border_color = BORDER_COLOR
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(6)
	panel.content_margin_left = 16.0
	panel.content_margin_right = 16.0
	panel.content_margin_top = 8.0
	panel.content_margin_bottom = 8.0
	panel.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	panel.shadow_size = 6
	panel.shadow_offset = Vector2(0.0, 2.0)
	return {"panel": panel}


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	layer = 12
	var styles: Dictionary = _build_styles()
	var panel_style: StyleBoxFlat = styles["panel"] as StyleBoxFlat
	_build_hint_chip(panel_style)
	_build_hero_hud(panel_style)


func _build_hint_chip(panel_style: StyleBoxFlat) -> void:
	_hint_panel = PanelContainer.new()
	_hint_panel.name = "HeroModeHint"
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_panel.add_theme_stylebox_override("panel", panel_style)
	_hint_panel.anchor_left = 0.5
	_hint_panel.anchor_right = 0.5
	_hint_panel.anchor_top = 1.0
	_hint_panel.anchor_bottom = 1.0
	_hint_panel.offset_left = -205.0
	_hint_panel.offset_right = 205.0
	_hint_panel.offset_top = -50.0
	_hint_panel.offset_bottom = -14.0
	_hint_panel.visible = false
	add_child(_hint_panel)
	_hint_label = Label.new()
	_hint_label.name = "HintLabel"
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 15)
	_hint_label.add_theme_color_override("font_color", GOLD_COLOR)
	_hint_panel.add_child(_hint_label)


func _build_hero_hud(panel_style: StyleBoxFlat) -> void:
	_hero_root = Control.new()
	_hero_root.name = "HeroHudRoot"
	_hero_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hero_root.visible = false
	add_child(_hero_root)

	_crosshair = CrosshairControl.new()
	_crosshair.name = "Crosshair"
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.offset_left = -14.0
	_crosshair.offset_right = 14.0
	_crosshair.offset_top = -14.0
	_crosshair.offset_bottom = 14.0
	_hero_root.add_child(_crosshair)

	_hero_card = PanelContainer.new()
	_hero_card.name = "HeroCard"
	_hero_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_card.add_theme_stylebox_override("panel", panel_style)
	_hero_card.anchor_left = 0.5
	_hero_card.anchor_right = 0.5
	_hero_card.anchor_top = 1.0
	_hero_card.anchor_bottom = 1.0
	_hero_card.offset_left = -330.0
	_hero_card.offset_right = 330.0
	_hero_card.offset_top = -122.0
	_hero_card.offset_bottom = -16.0
	_hero_root.add_child(_hero_card)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	_hero_card.add_child(column)

	_hero_name_label = Label.new()
	_hero_name_label.name = "HeroName"
	_hero_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_name_label.add_theme_font_size_override("font_size", 20)
	_hero_name_label.add_theme_color_override("font_color", GOLD_COLOR)
	column.add_child(_hero_name_label)

	var health_row := HBoxContainer.new()
	health_row.name = "HealthRow"
	health_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_row.alignment = BoxContainer.ALIGNMENT_CENTER
	health_row.add_theme_constant_override("separation", 10)
	column.add_child(health_row)
	_health_bar = HealthBarControl.new()
	_health_bar.name = "HealthBar"
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_bar.custom_minimum_size = Vector2(420.0, 16.0)
	_health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	health_row.add_child(_health_bar)
	_health_text_label = Label.new()
	_health_text_label.name = "HealthText"
	_health_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_text_label.custom_minimum_size = Vector2(110.0, 0.0)
	_health_text_label.add_theme_font_size_override("font_size", 15)
	_health_text_label.add_theme_color_override("font_color", TEXT_COLOR)
	health_row.add_child(_health_text_label)

	_controls_label = Label.new()
	_controls_label.name = "Controls"
	_controls_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_label.text = CONTROLS_TEXT
	_controls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls_label.add_theme_font_size_override("font_size", 13)
	_controls_label.add_theme_color_override("font_color", MUTED_COLOR)
	column.add_child(_controls_label)

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "HeroToast"
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", panel_style)
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_top = 0.16
	_toast_panel.anchor_bottom = 0.16
	_toast_panel.offset_left = -220.0
	_toast_panel.offset_right = 220.0
	_toast_panel.offset_top = -18.0
	_toast_panel.offset_bottom = 18.0
	_toast_panel.visible = false
	add_child(_toast_panel)
	_toast_label = Label.new()
	_toast_label.name = "ToastLabel"
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 15)
	_toast_label.add_theme_color_override("font_color", TEXT_COLOR)
	_toast_panel.add_child(_toast_label)


class CrosshairControl:
	extends Control
	## Minimal center reticle: dark outline ring + centre dot + four ticks.

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		draw_arc(center, 9.0, 0.0, TAU, 28, Color(0.0, 0.0, 0.0, 0.55), 3.2, true)
		draw_arc(center, 9.0, 0.0, TAU, 28, Color(0.97, 0.95, 0.88, 0.95), 1.6, true)
		draw_circle(center, 2.6, Color(0.0, 0.0, 0.0, 0.55))
		draw_circle(center, 1.5, Color(0.97, 0.95, 0.88, 0.98))
		for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(center + direction * 11.0, center + direction * 14.0, Color(0.97, 0.95, 0.88, 0.9), 1.8, true)


class HealthBarControl:
	extends Control
	## Rounded-looking bar drawn with flat rects; green above 35% else red.

	var _ratio: float = 1.0

	func set_ratio(ratio: float) -> void:
		var clamped: float = clampf(ratio, 0.0, 1.0)
		if is_equal_approx(clamped, _ratio):
			return
		_ratio = clamped
		queue_redraw()

	func get_ratio() -> float:
		return _ratio

	func _draw() -> void:
		var full := Rect2(Vector2.ZERO, size)
		draw_rect(full, Color(0.0, 0.0, 0.0, 0.55))
		var inner := Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0))
		draw_rect(inner, Color(0.16, 0.18, 0.21, 0.95))
		var fill_width: float = maxf(inner.size.x * _ratio, 0.0)
		if fill_width > 0.0:
			var fill_color: Color = Color(0.44, 0.76, 0.42, 1.0) if _ratio > 0.35 else Color(0.86, 0.36, 0.28, 1.0)
			draw_rect(Rect2(inner.position, Vector2(fill_width, inner.size.y)), fill_color)
		draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2(1.0, 1.0)), Color(0.92, 0.80, 0.52, 0.75), false, 1.0)
