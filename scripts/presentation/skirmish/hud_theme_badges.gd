class_name HudThemeResourceBadge
extends Control
## Procedural rounded-square resource badge: dark-bronze outer plate with warm
## drop shadow, leather inner well and a thin brass/gold rim framing the live
## resource icon texture. Wraps the existing TextureRect so dynamic icons keep
## updating through the original HUD references without touching layout rows.

const BADGE_SIZE: float = 26.0
const ICON_INSET: float = 3.0
const RING_INSET: float = 2.0

var _outer_style: StyleBoxFlat = null
var _inner_style: StyleBoxFlat = null


func _init() -> void:
	custom_minimum_size = Vector2(BADGE_SIZE, BADGE_SIZE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outer_style = HudThemeTokens.resource_badge_outer_box()
	_inner_style = HudThemeTokens.resource_badge_inner_box()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	draw_style_box(_outer_style, rect)
	draw_style_box(_inner_style, rect.grow(-RING_INSET))


## Wraps [param icon] in a badge in place inside its HBox row, preserving the
## icon's index/size/expand settings and the row's columns. Idempotent.
static func attach_to_row(row: Control, icon: TextureRect, badge_name: String) -> HudThemeResourceBadge:
	if row == null or icon == null or not is_instance_valid(row) or not is_instance_valid(icon):
		return null
	var existing: HudThemeResourceBadge = row.get_node_or_null(badge_name) as HudThemeResourceBadge
	if existing != null:
		if icon.get_parent() != existing and icon.get_parent() != null:
			icon.get_parent().remove_child(icon)
			existing.add_child(icon)
			_fit_icon(icon)
		return existing
	var index: int = icon.get_index()
	var parent: Node = icon.get_parent()
	if parent != null:
		parent.remove_child(icon)
	var badge := HudThemeResourceBadge.new()
	badge.name = badge_name
	row.add_child(badge)
	row.move_child(badge, mini(index, row.get_child_count() - 1))
	badge.add_child(icon)
	_fit_icon(icon)
	return badge


static func _fit_icon(icon: TextureRect) -> void:
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = ICON_INSET
	icon.offset_top = ICON_INSET
	icon.offset_right = -ICON_INSET
	icon.offset_bottom = -ICON_INSET
	icon.size_flags_horizontal = Control.SIZE_FILL
	icon.size_flags_vertical = Control.SIZE_FILL
