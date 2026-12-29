class_name HeroSkillBar
extends PanelContainer
## Presentation-only four-slot hero skill tray (keys 1-4) shown in hero mode.
##
## Fed with the ordered entries from `world.get_hero_skills(player_id)` by
## [HeroModeOverlay] at 10 Hz. Each slot shows its keycap hint, procedural
## ability glyph, skill name ("Dismount" while mounted), cooldown / ready /
## blocked state and a thin cooldown-recovery strip. Ready slots use a bright
## brass frame; blocked slots dim. [method set_compact_mode] switches to the
## compact bottom-right corner tray (key + icon + state on top, full-width name
## below) so skill indicators stay legible without a large panel. Never
## requests skills or mutates gameplay.

const SLOT_COUNT: int = 4
const KEY_HINTS: Array[String] = ["1", "2", "3", "4"]
const READY_EPSILON: float = 0.05
const SLOT_SEPARATION: int = 8
const SLOT_MIN_HEIGHT: float = 56.0
const DEFAULT_KEY_BADGE_SIZE: float = 18.0
const DEFAULT_ICON_SIZE: float = 30.0
const COMPACT_SLOT_SEPARATION: int = 6
const COMPACT_SLOT_MIN_WIDTH: float = 104.0
const COMPACT_SLOT_MIN_HEIGHT: float = 44.0
const COMPACT_KEY_BADGE_SIZE: float = 16.0
const COMPACT_ICON_SIZE: float = 22.0
const COMPACT_CONTENT_MARGIN_H: float = 4.0
const COMPACT_CONTENT_MARGIN_TOP: float = 3.0
const COMPACT_CONTENT_MARGIN_BOTTOM: float = 2.0

const READY_BG := Color(0.105, 0.138, 0.178, 0.97)
const READY_BORDER := Color(0.945, 0.815, 0.505, 0.92)
const COOLDOWN_BG := Color(0.068, 0.086, 0.112, 0.95)
const COOLDOWN_BORDER := Color(0.792, 0.635, 0.353, 0.56)
const BLOCKED_BG := Color(0.050, 0.063, 0.082, 0.92)
const BLOCKED_BORDER := Color(0.560, 0.620, 0.690, 0.28)
const KEY_BADGE_BG := Color(0.030, 0.043, 0.063, 0.94)
const KEY_BADGE_BORDER := Color(0.858, 0.714, 0.420, 0.72)
const TEXT_COLOR := Color(0.945, 0.925, 0.875, 1.0)
const READY_TEXT_COLOR := Color(0.961, 0.855, 0.612, 1.0)
const COOLDOWN_TEXT_COLOR := Color(0.930, 0.800, 0.520, 1.0)
const MUTED_COLOR := Color(0.660, 0.710, 0.770, 0.96)

var _slots: Array[PanelContainer] = []
var _key_badges: Array[PanelContainer] = []
var _key_labels: Array[Label] = []
var _name_labels: Array[Label] = []
var _state_labels: Array[Label] = []
var _icons: Array[TextureRect] = []
var _strips: Array[SlotCooldownStrip] = []
var _ability_ids: Array[StringName] = []
var _state_texts: Array[String] = []
var _ready_flags: Array[bool] = []
var _slot_kinds: Array[StringName] = []
var _row: HBoxContainer = null
var _signature: String = ""
var _built: bool = false
var _compact: bool = false
var _slot_styles: Dictionary = {}
var _key_badge_style: StyleBoxFlat = null
var _last_entries: Array[Dictionary] = []
var _last_mounted: bool = false
var _has_entries_data: bool = false


func _ready() -> void:
	_ensure_built()


## Switches between the roomy in-card tray and the compact bottom-right tray.
func set_compact_mode(enabled: bool) -> void:
	if _compact == enabled:
		return
	_compact = enabled
	if not _built:
		_ensure_built()
		return
	_build_slot_styles()
	_rebuild_row()
	if _has_entries_data:
		update_entries(_last_entries, _last_mounted)


func is_compact_mode() -> bool:
	return _compact


## True when at least one slot is currently shown.
func is_bar_visible() -> bool:
	_ensure_built()
	for slot: PanelContainer in _slots:
		if slot.visible:
			return true
	return false


## Ability id shown in [param slot] (empty when the slot is empty).
func get_slot_ability_id(slot: int) -> StringName:
	if slot < 0 or slot >= _ability_ids.size() or not _slots[slot].visible:
		return &""
	return _ability_ids[slot]


## Skill title shown in [param slot].
func get_slot_name(slot: int) -> String:
	if slot < 0 or slot >= _name_labels.size() or not _slots[slot].visible:
		return ""
	return _name_labels[slot].text


## Cooldown / state text shown in [param slot] ("Ready", "12.3s", ...).
func get_slot_state_text(slot: int) -> String:
	if slot < 0 or slot >= _state_texts.size() or not _slots[slot].visible:
		return ""
	return _state_texts[slot]


## True when [param slot] is shown and usable right now.
func is_slot_ready(slot: int) -> bool:
	if slot < 0 or slot >= _ready_flags.size() or not _slots[slot].visible:
		return false
	return _ready_flags[slot]


## Ability ids of all visible slots in HUD order.
func get_ability_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for slot: int in range(SLOT_COUNT):
		if not _slots.is_empty() and _slots[slot].visible:
			ids.append(_ability_ids[slot])
	return ids


## Key hint label text of [param slot] ("1".."4").
func get_slot_key_text(slot: int) -> String:
	if slot < 0 or slot >= _key_labels.size():
		return ""
	return _key_labels[slot].text


## Applies the world's ordered skill entries (max four) and mounted state.
func update_entries(entries: Array[Dictionary], mounted: bool) -> void:
	_ensure_built()
	_last_entries = entries.duplicate(true)
	_last_mounted = mounted
	_has_entries_data = true
	var ids: Array[StringName] = []
	var states: Array[String] = []
	var readies: Array[bool] = []
	var names: Array[String] = []
	var kinds: Array[StringName] = []
	var ratios: Array[float] = []
	var sig_parts: PackedStringArray = PackedStringArray()
	for slot: int in range(SLOT_COUNT):
		if slot >= entries.size():
			sig_parts.append("-")
			continue
		var entry: Dictionary = entries[slot]
		var ability_id: StringName = StringName(entry.get("ability_id", &""))
		var remaining: float = float(entry.get("cooldown_remaining", 0.0))
		var cooldown: float = maxf(float(entry.get("cooldown", 0.0)), 0.0)
		var ready: bool = bool(entry.get("ready", false)) and remaining <= READY_EPSILON
		var title: String = HeroSkillInput.slot_display_name(entry, mounted)
		var state: String = _state_text(entry, remaining, ready)
		var kind: StringName = &"blocked"
		var ratio: float = 0.0
		if ready:
			kind = &"ready"
			ratio = 1.0
		elif remaining > READY_EPSILON:
			kind = &"cooldown"
			ratio = 1.0 - clampf(remaining / cooldown, 0.0, 1.0) if cooldown > READY_EPSILON else 0.0
		ids.append(ability_id)
		states.append(state)
		readies.append(ready)
		names.append(title)
		kinds.append(kind)
		ratios.append(ratio)
		sig_parts.append("%s|%s|%s|%d|%s" % [String(ability_id), title, state, 1 if ready else 0, String(kind)])
	_ability_ids = ids
	_state_texts = states
	_ready_flags = readies
	_slot_kinds = kinds
	var signature: String = ";".join(sig_parts)
	if signature == _signature:
		return
	_signature = signature
	for slot: int in range(SLOT_COUNT):
		var slot_panel: PanelContainer = _slots[slot]
		var shown: bool = slot < entries.size()
		slot_panel.visible = shown
		if not shown:
			continue
		var kind: StringName = kinds[slot]
		var ready_now: bool = readies[slot]
		_apply_slot_style(slot_panel, kind)
		_icons[slot].texture = SkirmishHudIcons.get_icon(_icon_key_for(ids[slot]))
		if ready_now:
			_icons[slot].modulate = Color(1.0, 1.0, 1.0, 1.0)
		elif kind == &"cooldown":
			_icons[slot].modulate = Color(0.86, 0.88, 0.93, 0.90)
		else:
			_icons[slot].modulate = Color(0.56, 0.60, 0.66, 0.82)
		_name_labels[slot].text = names[slot]
		_name_labels[slot].add_theme_color_override("font_color", TEXT_COLOR if ready_now or kind == &"cooldown" else MUTED_COLOR)
		_state_labels[slot].text = states[slot]
		var state_color: Color = READY_TEXT_COLOR
		if kind == &"cooldown":
			state_color = COOLDOWN_TEXT_COLOR
		elif not ready_now:
			state_color = MUTED_COLOR
		_state_labels[slot].add_theme_color_override("font_color", state_color)
		_key_labels[slot].add_theme_color_override("font_color", READY_TEXT_COLOR if ready_now else MUTED_COLOR)
		_strips[slot].set_state(ratios[slot], kind)


func _icon_key_for(ability_id: StringName) -> StringName:
	if ability_id != &"" and SkirmishHudIcons.is_known_key(ability_id):
		return ability_id
	return &"action.hero"


func _state_text(entry: Dictionary, remaining: float, ready: bool) -> String:
	if remaining > READY_EPSILON:
		return "%.1fs" % remaining
	if ready:
		return "Ready"
	match StringName(entry.get("reason", &"")):
		HeroSkillRules.REASON_NO_TARGETS:
			return "No targets"
		HeroSkillRules.REASON_HERO_DEAD, HeroSkillRules.REASON_NO_HERO, HeroSkillRules.REASON_HEROES_DISABLED:
			return "Unavailable"
		_:
			return "Blocked"


func _build_slot_styles() -> void:
	_slot_styles = {
		"ready": _make_slot_style(READY_BG, READY_BORDER, 2),
		"cooldown": _make_slot_style(COOLDOWN_BG, COOLDOWN_BORDER, 2),
		"blocked": _make_slot_style(BLOCKED_BG, BLOCKED_BORDER, 1),
	}
	_key_badge_style = StyleBoxFlat.new()
	_key_badge_style.bg_color = KEY_BADGE_BG
	_key_badge_style.border_color = KEY_BADGE_BORDER
	_key_badge_style.set_border_width_all(1)
	_key_badge_style.set_corner_radius_all(4)
	_key_badge_style.anti_aliasing = true


func _make_slot_style(bg: Color, border: Color, bottom_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.border_width_bottom = bottom_width
	style.set_corner_radius_all(6 if _compact else 7)
	style.anti_aliasing = true
	style.content_margin_left = COMPACT_CONTENT_MARGIN_H if _compact else 6.0
	style.content_margin_right = COMPACT_CONTENT_MARGIN_H if _compact else 6.0
	style.content_margin_top = COMPACT_CONTENT_MARGIN_TOP if _compact else 4.0
	style.content_margin_bottom = COMPACT_CONTENT_MARGIN_BOTTOM if _compact else 3.0
	return style


func _apply_slot_style(slot_panel: PanelContainer, kind: StringName) -> void:
	var key: String = String(kind)
	if _slot_styles.has(key):
		slot_panel.add_theme_stylebox_override("panel", _slot_styles[key] as StyleBoxFlat)


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_slot_styles()
	name = "SkillBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_rebuild_row()


func _rebuild_row() -> void:
	if _row != null and is_instance_valid(_row):
		remove_child(_row)
		_row.queue_free()
	_row = null
	_slots.clear()
	_key_badges.clear()
	_key_labels.clear()
	_name_labels.clear()
	_state_labels.clear()
	_icons.clear()
	_strips.clear()
	_slot_kinds.clear()
	_signature = ""
	_row = HBoxContainer.new()
	_row.name = "Slots"
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", COMPACT_SLOT_SEPARATION if _compact else SLOT_SEPARATION)
	add_child(_row)
	for slot_index: int in range(SLOT_COUNT):
		if _compact:
			_build_compact_slot(slot_index)
		else:
			_build_regular_slot(slot_index)


func _make_slot_panel(slot_index: int) -> PanelContainer:
	var slot_panel := PanelContainer.new()
	slot_panel.name = "SkillSlot%d" % slot_index
	slot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_panel.custom_minimum_size = Vector2(
		COMPACT_SLOT_MIN_WIDTH if _compact else 0.0,
		COMPACT_SLOT_MIN_HEIGHT if _compact else SLOT_MIN_HEIGHT
	)
	slot_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_panel.add_theme_stylebox_override("panel", _slot_styles["blocked"] as StyleBoxFlat)
	slot_panel.visible = false
	_row.add_child(slot_panel)
	_slots.append(slot_panel)
	return slot_panel


func _make_key_badge(slot_index: int, font_size: int) -> PanelContainer:
	var key_badge := PanelContainer.new()
	key_badge.name = "KeyBadge"
	key_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_size: float = COMPACT_KEY_BADGE_SIZE if _compact else DEFAULT_KEY_BADGE_SIZE
	key_badge.custom_minimum_size = Vector2(badge_size, badge_size)
	key_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key_badge.add_theme_stylebox_override("panel", _key_badge_style)
	var key_label := Label.new()
	key_label.name = "Key"
	key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_label.text = KEY_HINTS[slot_index]
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"strong"))
	key_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(font_size))
	key_label.add_theme_color_override("font_color", READY_TEXT_COLOR)
	key_badge.add_child(key_label)
	_key_badges.append(key_badge)
	_key_labels.append(key_label)
	return key_badge


func _make_icon() -> TextureRect:
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_size: float = COMPACT_ICON_SIZE if _compact else DEFAULT_ICON_SIZE
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.texture = SkirmishHudIcons.get_icon(&"action.hero")
	_icons.append(icon)
	return icon


func _make_name_label(font_size: int) -> Label:
	var name_label := Label.new()
	name_label.name = "Title"
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"strong"))
	name_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(font_size))
	name_label.add_theme_color_override("font_color", TEXT_COLOR)
	_name_labels.append(name_label)
	return name_label


func _make_state_label(font_size: int) -> Label:
	var state_label := Label.new()
	state_label.name = "State"
	state_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state_label.clip_text = true
	state_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	state_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"body"))
	state_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(font_size))
	state_label.add_theme_color_override("font_color", MUTED_COLOR)
	_state_labels.append(state_label)
	return state_label


func _build_compact_slot(slot_index: int) -> void:
	var slot_panel: PanelContainer = _make_slot_panel(slot_index)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 1)
	slot_panel.add_child(column)
	# Row 1: keycap + glyph + cooldown/ready state on one compact line.
	var top_row := HBoxContainer.new()
	top_row.name = "MainRow"
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 3)
	column.add_child(top_row)
	top_row.add_child(_make_key_badge(slot_index, 10))
	top_row.add_child(_make_icon())
	var state_label: Label = _make_state_label(10)
	state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	state_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(state_label)
	# Row 2: full-width skill name so long titles stay readable.
	var name_label: Label = _make_name_label(11)
	column.add_child(name_label)
	var strip := SlotCooldownStrip.new()
	strip.name = "CooldownStrip"
	column.add_child(strip)
	_strips.append(strip)


func _build_regular_slot(slot_index: int) -> void:
	var slot_panel: PanelContainer = _make_slot_panel(slot_index)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	slot_panel.add_child(column)
	var main_row := HBoxContainer.new()
	main_row.name = "MainRow"
	main_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_row.add_theme_constant_override("separation", 5)
	column.add_child(main_row)
	main_row.add_child(_make_key_badge(slot_index, 11))
	main_row.add_child(_make_icon())
	var text_column := VBoxContainer.new()
	text_column.name = "Text"
	text_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_column.add_theme_constant_override("separation", 0)
	main_row.add_child(text_column)
	text_column.add_child(_make_name_label(12))
	text_column.add_child(_make_state_label(11))
	var strip := SlotCooldownStrip.new()
	strip.name = "CooldownStrip"
	column.add_child(strip)
	_strips.append(strip)


class SlotCooldownStrip:
	extends Control
	## Thin bottom strip on each skill slot: full brass line when ready,
	## recovering gold fill during cooldown, empty when blocked.

	const TRACK_COLOR := Color(0.0, 0.0, 0.0, 0.42)
	const READY_COLOR := Color(0.94, 0.80, 0.48, 0.62)
	const COOLDOWN_COLOR := Color(0.96, 0.78, 0.36, 0.92)

	var _ratio: float = 0.0
	var _kind: StringName = &"blocked"

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0.0, 3.0)

	func set_state(ratio: float, kind: StringName) -> void:
		var next_ratio: float = clampf(ratio, 0.0, 1.0)
		if is_equal_approx(next_ratio, _ratio) and kind == _kind:
			return
		_ratio = next_ratio
		_kind = kind
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), TRACK_COLOR)
		if _ratio <= 0.0:
			return
		var fill_color: Color = READY_COLOR if _kind == &"ready" else COOLDOWN_COLOR
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * _ratio, size.y)), fill_color)
