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
	render.offset_top = RENDER_TOP
	render.offset_right = -RENDER_INSET_X
	render.offset_bottom = RENDER_BOTTOM
	render.texture = SkirmishHudIcons.get_icon(icon_key)
	button.add_child(render)
	var name_label := _make_label("NameLabel", NAME_FONT_SIZE, NAME_COLOR)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.anchor_left = 0.0
	name_label.anchor_top = 0.0
	name_label.anchor_right = 1.0
	name_label.anchor_bottom = 0.0
	name_label.offset_left = 1.0
	name_label.offset_top = NAME_TOP
	name_label.offset_right = -1.0
	name_label.offset_bottom = NAME_BOTTOM
	name_label.text = str(tile.get("name", tile_id))
	button.add_child(name_label)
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


static func _clear_children(node: Node) -> void:
	if node == null:
		return
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
