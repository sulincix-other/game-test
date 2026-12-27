class_name SkirmishCommandMenuTiles
extends RefCounted
## Grid-tile factory and cost-badge helpers for [SkirmishCommandMenu].
##
## Keeps the menu script inside its size budget and owns the tile layout
## constants: 72 x 80 px grid tiles show a 47 px render slot ([code]TileRender[/code]:
## cached 3D building thumbnail or 2D icon fallback), a 9 px name row directly
## beneath it ([code]NameLabel[/code]) and a single-row cost strip at the bottom.

const RENDER_INSET_X: float = 2.0
const RENDER_TOP: float = 1.0
const RENDER_BOTTOM: float = 48.0
const NAME_TOP: float = 48.0
const NAME_BOTTOM: float = 61.0
const NAME_FONT_SIZE: int = 9
const COST_STRIP_TOP: float = -16.0
const COST_STRIP_BOTTOM: float = -2.0
const COST_MAX_WIDTH: float = 68.0
const NAME_COLOR := Color(0.945, 0.925, 0.875, 1.0)
const BADGE_COLOR := Color(0.961, 0.855, 0.612, 1.0)
const COST_TEXT_COLOR := Color(0.96, 0.90, 0.72, 1.0)
const UPGRADE_RENDER_TOP: float = 0.0
const UPGRADE_RENDER_BOTTOM: float = 50.0
const UPGRADE_NAME_TOP: float = 50.0
const UPGRADE_NAME_BOTTOM: float = 62.0
const UPGRADE_TAG_TEXT := "UPGRADE"
const UPGRADE_GOLD := Color(1.0, 0.84, 0.46, 1.0)
const UPGRADE_GOLD_BRIGHT := Color(1.0, 0.94, 0.72, 1.0)
const UPGRADE_BG := Color(0.176, 0.129, 0.075, 1.0)
const UPGRADE_BORDER := Color(0.96, 0.76, 0.36, 1.0)


## True for the special upgrade tile (premium gold frame, larger render slot).
static func is_upgrade_tile(tile: Dictionary) -> bool:
	return str(tile.get("action", "")) == "upgrade" or str(tile.get("id", "")) == "upgrade"


## Styleboxes for the premium upgrade tile keyed by the menu's normal style key.
static func upgrade_styleboxes(normal_key: String) -> Dictionary:
	var normal: StyleBoxFlat = _upgrade_box(normal_key)
	var hover: StyleBoxFlat = _upgrade_box("hover")
	return {
		"normal": normal,
		"hover": hover if normal_key == "tile_normal" else normal,
		"pressed": hover,
		"disabled": _upgrade_box("tile_disabled") if normal_key == "tile_disabled" else normal,
	}


static func _upgrade_box(kind: String) -> StyleBoxFlat:
	var bg: Color = UPGRADE_BG
	var border: Color = UPGRADE_BORDER
	var width: int = 2
	var glow: int = 7
	var glow_color := Color(1.0, 0.78, 0.34, 0.34)
	match kind:
		"hover", "tile_hover", "tile_selected":
			bg = Color(0.243, 0.176, 0.094, 1.0)
			border = UPGRADE_GOLD_BRIGHT
			width = 2
			glow = 9
			glow_color = Color(1.0, 0.82, 0.40, 0.55)
		"active", "tile_active":
			bg = Color(0.196, 0.185, 0.118, 1.0)
			border = Color(0.60, 0.92, 0.66, 1.0)
			width = 2
			glow = 6
			glow_color = Color(0.62, 0.92, 0.60, 0.34)
		"researched", "tile_researched":
			bg = Color(0.150, 0.165, 0.098, 1.0)
			border = Color(0.66, 0.86, 0.48, 0.95)
			width = 2
			glow = 4
			glow_color = Color(0.72, 0.88, 0.50, 0.24)
		"tile_disabled", "disabled":
			bg = Color(0.118, 0.098, 0.070, 0.97)
			border = Color(0.80, 0.64, 0.38, 0.62)
			width = 1
			glow = 4
			glow_color = Color(1.0, 0.78, 0.34, 0.16)
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = width
	style.border_width_top = width
	style.border_width_right = width
	style.border_width_bottom = width
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.anti_aliasing = true
	style.shadow_color = glow_color
	style.shadow_size = glow
	style.shadow_offset = Vector2(0.0, 1.0)
	return style

## Cost strip size cascade: (icon px, font px, separation px). The first entry
## that measures <= COST_MAX_WIDTH wins, so every tile keeps a single cost row.
const COST_STRIP_STYLES: Array[Dictionary] = [
	{"icon": 11.0, "font": 9, "sep": 2},
	{"icon": 9.0, "font": 8, "sep": 1},
	{"icon": 8.0, "font": 8, "sep": 1},
	{"icon": 7.0, "font": 7, "sep": 1},
	{"icon": 6.0, "font": 6, "sep": 1},
]


static func sanitize_id(raw: String) -> String:
	return raw.replace(".", "_").replace(":", "_").replace("|", "_").replace(" ", "_").strip_edges()


## Builds one grid tile button with render slot, name row, cost strip, badge,
## progress bar and lock cue. Styleboxes are applied by the menu on refresh.
static func create_tile_button(tile: Dictionary, size: Vector2) -> Button:
	var tile_id: String = str(tile.get("id", ""))
	var button := Button.new()
	button.name = "Tile_%s" % sanitize_id(tile_id)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.custom_minimum_size = size
	button.clip_contents = true
	button.text = ""
	button.icon = null
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var icon_key: StringName = StringName(str(tile.get("icon_key", &"generic")))
	var upgrade: bool = is_upgrade_tile(tile)
	if upgrade:
		var aura := UpgradeTileBackdrop.new()
		aura.name = "UpgradeAura"
		aura.mouse_filter = Control.MOUSE_FILTER_IGNORE
		aura.set_anchors_preset(Control.PRESET_FULL_RECT)
		button.add_child(aura)
	var render := TextureRect.new()
	render.name = "TileRender"
	render.mouse_filter = Control.MOUSE_FILTER_IGNORE
	render.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	render.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	render.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	render.anchor_left = 0.0
	render.anchor_top = 0.0
	render.anchor_right = 1.0
	render.anchor_bottom = 0.0
	render.offset_left = RENDER_INSET_X
	render.offset_top = UPGRADE_RENDER_TOP if upgrade else RENDER_TOP
	render.offset_right = -RENDER_INSET_X
	render.offset_bottom = UPGRADE_RENDER_BOTTOM if upgrade else RENDER_BOTTOM
	render.texture = SkirmishHudIcons.get_icon(icon_key)
	button.add_child(render)
	var name_label := _make_label("NameLabel", NAME_FONT_SIZE, UPGRADE_GOLD_BRIGHT if upgrade else NAME_COLOR)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.anchor_left = 0.0
	name_label.anchor_top = 0.0
	name_label.anchor_right = 1.0
	name_label.anchor_bottom = 0.0
	name_label.offset_left = 1.0
	name_label.offset_top = UPGRADE_NAME_TOP if upgrade else NAME_TOP
	name_label.offset_right = -1.0
	name_label.offset_bottom = UPGRADE_NAME_BOTTOM if upgrade else NAME_BOTTOM
	name_label.text = str(tile.get("name", tile_id))
	button.add_child(name_label)
	if upgrade:
		var decor := UpgradeTileDecor.new()
		decor.name = "UpgradeDecor"
		decor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		decor.set_anchors_preset(Control.PRESET_FULL_RECT)
		button.add_child(decor)
		var tag := _make_label("UpgradeTag", 6, UPGRADE_GOLD_BRIGHT)
		tag.anchor_left = 1.0
		tag.anchor_top = 0.0
		tag.anchor_right = 1.0
		tag.anchor_bottom = 0.0
		tag.offset_left = -53.0
		tag.offset_top = 2.0
		tag.offset_right = -17.0
		tag.offset_bottom = 12.0
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tag.text = UPGRADE_TAG_TEXT
		button.add_child(tag)
		var cost_backing := Panel.new()
		cost_backing.name = "CostBacking"
		cost_backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_backing.anchor_left = 0.0
		cost_backing.anchor_top = 1.0
		cost_backing.anchor_right = 1.0
		cost_backing.anchor_bottom = 1.0
		cost_backing.offset_left = 2.0
		cost_backing.offset_top = COST_STRIP_TOP - 1.0
		cost_backing.offset_right = -2.0
		cost_backing.offset_bottom = COST_STRIP_BOTTOM + 1.0
		cost_backing.add_theme_stylebox_override("panel", _upgrade_cost_backing())
		button.add_child(cost_backing)
	var strip := HFlowContainer.new()
	strip.name = "CostStrip"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.alignment = FlowContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("h_separation", 2)
	strip.add_theme_constant_override("v_separation", 1)
	strip.anchor_left = 0.0
	strip.anchor_top = 1.0
	strip.anchor_right = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_left = 2.0
	strip.offset_top = COST_STRIP_TOP
	strip.offset_right = -2.0
	strip.offset_bottom = COST_STRIP_BOTTOM
	button.add_child(strip)
	var badge := _make_label("BadgeLabel", 9, BADGE_COLOR)
	badge.anchor_left = 1.0
	badge.anchor_top = 0.0
	badge.anchor_right = 1.0
	badge.anchor_bottom = 0.0
	badge.offset_left = -46.0
	badge.offset_top = 1.0
	badge.offset_right = -3.0
	badge.offset_bottom = 15.0
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.add_child(badge)
	var bar := _make_bar("MiniBar", 4.0)
	bar.anchor_left = 0.0
	bar.anchor_top = 0.0
	bar.anchor_right = 1.0
	bar.anchor_bottom = 0.0
	bar.offset_left = 4.0
	bar.offset_top = 2.0
	bar.offset_right = -4.0
	bar.offset_bottom = 6.0
	button.add_child(bar)
	var lock := TextureRect.new()
	lock.name = "LockIcon"
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lock.texture = SkirmishHudIcons.get_icon(&"action.lock")
	lock.anchor_left = 0.0
	lock.anchor_top = 0.0
	lock.anchor_right = 0.0
	lock.anchor_bottom = 0.0
	lock.offset_left = 3.0
	lock.offset_top = 2.0
	lock.offset_right = 17.0
	lock.offset_bottom = 16.0
	lock.visible = false
	button.add_child(lock)
	return button


## Fills the tile cost strip with resource-icon + number mini-badges in one row
## using the widest style from [constant COST_STRIP_STYLES] that fits 68 px.
static func fill_cost_strip(strip: HFlowContainer, cost: Dictionary, font: Font) -> void:
	if strip == null:
		return
	_clear_children(strip)
	var entries: Array[Dictionary] = SkirmishHudFormat.get_cost_entries(cost)
	strip.visible = not entries.is_empty()
	if entries.is_empty():
		return
	var real_font: Font = font if font != null else ThemeDB.fallback_font
	var style: Dictionary = {}
	for candidate: Dictionary in COST_STRIP_STYLES:
		if cost_strip_fits(entries, real_font, float(candidate["icon"]), int(candidate["font"]), int(candidate["sep"]), COST_MAX_WIDTH):
			style = candidate
			break
	if style.is_empty():
		style = COST_STRIP_STYLES[COST_STRIP_STYLES.size() - 1]
	var icon_px: float = float(style["icon"])
	var font_px: int = int(style["font"])
	strip.add_theme_constant_override("h_separation", int(style["sep"]))
	for entry: Dictionary in entries:
		var kind: StringName = StringName(str(entry.get("kind", &"")))
		if kind == &"":
			continue
		var icon := TextureRect.new()
		icon.name = "CostIcon_%s" % String(kind)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = Vector2(icon_px, icon_px)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = SkirmishHudIcons.get_icon(StringName("resource.%s" % String(kind)))
		strip.add_child(icon)
		var label: Label = _make_label("CostAmount_%s" % String(kind), font_px, COST_TEXT_COLOR)
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		label.text = str(int(entry.get("amount", 0)))
		strip.add_child(label)


## True when all cost entries fit one row at the given badge style.
static func cost_strip_fits(entries: Array[Dictionary], font: Font, icon_px: float, font_px: int, sep: int, max_width: float) -> bool:
	if entries.is_empty():
		return true
	var needed: float = 0.0
	var count: int = 0
	for entry: Dictionary in entries:
		var amount_text: String = str(int(entry.get("amount", 0)))
		needed += icon_px + font.get_string_size(amount_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_px).x
		count += 1
	needed += float(maxi(count - 1, 0) * sep)
	return needed <= max_width


## Fills the detail-panel cost row with 14 px resource icons + 10 px numbers.
static func fill_detail_costs(container: HFlowContainer, cost: Dictionary) -> void:
	if container == null:
		return
	_clear_children(container)
	var entries: Array[Dictionary] = SkirmishHudFormat.get_cost_entries(cost)
	container.visible = not entries.is_empty()
	for entry: Dictionary in entries:
		var kind: StringName = StringName(str(entry.get("kind", &"")))
		if kind == &"":
			continue
		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = Vector2(14.0, 14.0)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = SkirmishHudIcons.get_icon(StringName("resource.%s" % String(kind)))
		container.add_child(icon)
		var label: Label = _make_label("DetailCost_%s" % String(kind), 10, BADGE_COLOR)
		label.text = str(int(entry.get("amount", 0)))
		container.add_child(label)


static func _make_label(node_name: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


static func _make_bar(node_name: String, height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = node_name
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 1.0
	bar.custom_minimum_size = Vector2(0.0, height)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.035, 0.045, 0.063, 0.95)
	bg.border_color = Color(0.792, 0.635, 0.353, 0.35)
	bg.border_width_left = 1
	bg.border_width_top = 1
	bg.border_width_right = 1
	bg.border_width_bottom = 1
	bg.corner_radius_top_left = 3
	bg.corner_radius_top_right = 3
	bg.corner_radius_bottom_left = 3
	bg.corner_radius_bottom_right = 3
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.42, 0.82, 0.58, 1.0)
	fg.corner_radius_top_left = 2
	fg.corner_radius_top_right = 2
	fg.corner_radius_bottom_left = 2
	fg.corner_radius_bottom_right = 2
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


static func _upgrade_cost_backing() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.052, 0.024, 0.86)
	style.border_color = Color(0.92, 0.73, 0.36, 0.55)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	style.anti_aliasing = true
	return style


## Warm radial halo drawn behind the upgrade render so the model sits in a glow.
class UpgradeTileBackdrop extends Control:
	func _draw() -> void:
		var center := Vector2(size.x * 0.5, 25.0)
		draw_circle(center, 28.0, Color(1.0, 0.72, 0.28, 0.10))
		draw_circle(center, 20.0, Color(1.0, 0.80, 0.40, 0.13))
		draw_circle(center, 12.0, Color(1.0, 0.90, 0.62, 0.14))
		draw_rect(Rect2(2.0, 1.0, size.x - 4.0, 48.0), Color(1.0, 0.80, 0.42, 0.05), true)


## Gold frame, corner brackets, chevron badge and UPGRADE tag pill overlay.
## The tag pill yields to the state badge (progress %, researched check) so
## active/researched upgrade tiles never stack text on top of each other.
class UpgradeTileDecor extends Control:
	var show_tag: bool = true

	func set_tag_visible(tag_visible: bool) -> void:
		if show_tag == tag_visible:
			return
		show_tag = tag_visible
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var gold := Color(1.0, 0.82, 0.42, 0.92)
		var bright := Color(1.0, 0.95, 0.74, 1.0)
		var soft := Color(1.0, 0.80, 0.40, 0.45)
		draw_rect(Rect2(1.5, 1.5, w - 3.0, h - 3.0), soft, false, 1.0)
		# Bright corner brackets (L-shaped accent strokes).
		var arm: float = 9.0
		var inset: float = 2.0
		draw_line(Vector2(inset, inset + arm), Vector2(inset, inset), bright, 2.0, true)
		draw_line(Vector2(inset, inset), Vector2(inset + arm, inset), bright, 2.0, true)
		draw_line(Vector2(w - inset - arm, inset), Vector2(w - inset, inset), bright, 2.0, true)
		draw_line(Vector2(w - inset, inset), Vector2(w - inset, inset + arm), bright, 2.0, true)
		draw_line(Vector2(inset, h - inset - arm), Vector2(inset, h - inset), gold, 2.0, true)
		draw_line(Vector2(inset, h - inset), Vector2(inset + arm, h - inset), gold, 2.0, true)
		draw_line(Vector2(w - inset - arm, h - inset), Vector2(w - inset, h - inset), gold, 2.0, true)
		draw_line(Vector2(w - inset, h - inset - arm), Vector2(w - inset, h - inset), gold, 2.0, true)
		# Tag pill behind the UPGRADE label (top centre, clear of lock/badge).
		if show_tag:
			var pill := Rect2(w * 0.5 - 18.0, 1.5, 36.0, 10.5)
			draw_rect(pill, Color(0.085, 0.055, 0.022, 0.86), true)
			draw_rect(pill, Color(1.0, 0.82, 0.42, 0.85), false, 1.0)
			draw_line(Vector2(pill.position.x + 4.0, pill.position.y + 1.5), Vector2(pill.end.x - 4.0, pill.position.y + 1.5), Color(1.0, 0.95, 0.74, 0.35), 1.0, true)
		# Up-chevron badge in the lower-left render corner.
		var badge_center := Vector2(12.0, 39.0)
		draw_circle(badge_center, 8.5, Color(0.10, 0.066, 0.025, 0.94))
		draw_arc(badge_center, 8.0, 0.0, TAU, 20, gold, 1.5, true)
		for dy: float in [1.6, -2.4]:
			draw_polyline(PackedVector2Array([
				Vector2(8.4, 39.4 + dy), Vector2(12.0, 35.8 + dy), Vector2(15.6, 39.4 + dy),
			]), bright, 1.8, true)


static func _clear_children(node: Node) -> void:
	if node == null:
		return
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
