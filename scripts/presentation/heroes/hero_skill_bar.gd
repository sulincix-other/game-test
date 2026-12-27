class_name HeroSkillBar
extends PanelContainer
## Presentation-only four-slot hero skill bar (keys 1-4) shown in hero mode.
##
## Fed with the ordered entries from `world.get_hero_skills(player_id)` by
## [HeroModeOverlay] at 10 Hz. Each slot shows its key hint, skill name
## ("Dismount" while mounted) and cooldown / ready / blocked state, dimmed when
## unavailable. Never requests skills or mutates gameplay state itself.

const SLOT_COUNT: int = 4
const KEY_HINTS: Array[String] = ["1", "2", "3", "4"]
const READY_EPSILON: float = 0.05
const BG_COLOR := Color(0.0706, 0.0863, 0.1098, 0.93)
const BORDER_COLOR := Color(0.78, 0.635, 0.353, 0.55)
const GOLD_COLOR := Color(0.92, 0.80, 0.52, 1.0)
const TEXT_COLOR := Color(0.94, 0.94, 0.92, 1.0)
const MUTED_COLOR := Color(0.64, 0.68, 0.72, 0.95)
const SLOT_BG_COLOR := Color(0.0, 0.0, 0.0, 0.32)
const SLOT_MIN_SIZE := Vector2(136.0, 50.0)
const SLOT_SEPARATION: int = 6

var _slots: Array[PanelContainer] = []
var _key_labels: Array[Label] = []
var _name_labels: Array[Label] = []
var _state_labels: Array[Label] = []
var _ability_ids: Array[StringName] = []
var _state_texts: Array[String] = []
var _ready_flags: Array[bool] = []
var _signature: String = ""
var _built: bool = false


func _ready() -> void:
	_ensure_built()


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
	var ids: Array[StringName] = []
	var states: Array[String] = []
	var readies: Array[bool] = []
	var names: Array[String] = []
	var sig_parts: PackedStringArray = PackedStringArray()
	for slot: int in range(SLOT_COUNT):
		if slot >= entries.size():
			sig_parts.append("-")
			continue
		var entry: Dictionary = entries[slot]
		var ability_id: StringName = StringName(entry.get("ability_id", &""))
		var remaining: float = float(entry.get("cooldown_remaining", 0.0))
		var ready: bool = bool(entry.get("ready", false)) and remaining <= READY_EPSILON
		var title: String = HeroSkillInput.slot_display_name(entry, mounted)
		var state: String = _state_text(entry, remaining, ready)
		ids.append(ability_id)
		states.append(state)
		readies.append(ready)
		names.append(title)
		sig_parts.append("%s|%s|%s|%d" % [String(ability_id), title, state, 1 if ready else 0])
	_ability_ids = ids
	_state_texts = states
	_ready_flags = readies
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
		var ready_now: bool = readies[slot]
		_name_labels[slot].text = names[slot]
		_name_labels[slot].add_theme_color_override("font_color", TEXT_COLOR if ready_now else MUTED_COLOR)
		_state_labels[slot].text = states[slot]
		_state_labels[slot].add_theme_color_override("font_color", GOLD_COLOR if ready_now else MUTED_COLOR)
		slot_panel.modulate = Color(1.0, 1.0, 1.0, 1.0) if ready_now else Color(0.74, 0.76, 0.80, 1.0)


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


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	name = "SkillBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = BG_COLOR
	style.border_color = BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0.0, 2.0)
	add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.name = "Slots"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", SLOT_SEPARATION)
	add_child(row)
	for slot_index: int in range(SLOT_COUNT):
		var slot_panel := PanelContainer.new()
		slot_panel.name = "SkillSlot%d" % slot_index
		slot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_panel.custom_minimum_size = SLOT_MIN_SIZE
		slot_panel.visible = false
		var slot_style := StyleBoxFlat.new()
		slot_style.bg_color = SLOT_BG_COLOR
		slot_style.border_color = BORDER_COLOR
		slot_style.set_border_width_all(1)
		slot_style.set_corner_radius_all(5)
		slot_style.content_margin_left = 8.0
		slot_style.content_margin_right = 8.0
		slot_style.content_margin_top = 4.0
		slot_style.content_margin_bottom = 4.0
		slot_panel.add_theme_stylebox_override("panel", slot_style)
		row.add_child(slot_panel)
		var column := VBoxContainer.new()
		column.name = "Column"
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", 1)
		slot_panel.add_child(column)
		var top_row := HBoxContainer.new()
		top_row.name = "TopRow"
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_theme_constant_override("separation", 6)
		column.add_child(top_row)
		var key_label := Label.new()
		key_label.name = "Key"
		key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_label.text = KEY_HINTS[slot_index]
		key_label.add_theme_font_size_override("font_size", 12)
		key_label.add_theme_color_override("font_color", GOLD_COLOR)
		top_row.add_child(key_label)
		var name_label := Label.new()
		name_label.name = "Title"
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", 13)
		name_label.add_theme_color_override("font_color", TEXT_COLOR)
		top_row.add_child(name_label)
		var state_label := Label.new()
		state_label.name = "State"
		state_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		state_label.add_theme_font_size_override("font_size", 12)
		state_label.add_theme_color_override("font_color", MUTED_COLOR)
		column.add_child(state_label)
		_slots.append(slot_panel)
		_key_labels.append(key_label)
		_name_labels.append(name_label)
		_state_labels.append(state_label)
