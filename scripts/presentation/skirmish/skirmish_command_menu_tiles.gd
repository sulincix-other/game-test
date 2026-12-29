class_name SkirmishCommandMenuTiles
extends RefCounted
## Grid-tile factory and cost-badge helpers for [SkirmishCommandMenu].
##
## Keeps the menu script inside its size budget and owns the tile layout
## constants: grid tiles are 76-80 x 84 px and widen (or wrap their name onto
## a second line) so every label shows its full text. Each tile shows a
## render slot ([code]TileRender[/code]: cached 3D thumbnail or 2D icon
## fallback), a wrapping 9 px name row ([code]NameLabel[/code]) beneath it and
## a single-row cost strip at the bottom.

const RENDER_INSET_X: float = 2.0
const RENDER_TOP: float = 1.0
const RENDER_BOTTOM_SINGLE: float = 42.0
const RENDER_BOTTOM_WRAPPED: float = 32.0
const NAME_FONT_SIZE: int = 9
## Height kept clear under the name label for the cost strip.
const COST_BAND_HEIGHT: float = 16.0
const COST_STRIP_TOP: float = -15.0
const COST_STRIP_BOTTOM: float = -2.0
const COST_MAX_WIDTH: float = 68.0
const NAME_INSET_X: float = 2.0
const NAME_COLOR := Color(0.945, 0.925, 0.875, 1.0)
const BADGE_COLOR := Color(0.961, 0.855, 0.612, 1.0)
const COST_TEXT_COLOR := Color(0.96, 0.90, 0.72, 1.0)
const UPGRADE_RENDER_TOP: float = 0.0
const UPGRADE_RENDER_BOTTOM_SINGLE: float = 42.0
const UPGRADE_RENDER_BOTTOM_WRAPPED: float = 32.0
const UPGRADE_TAG_TEXT := "UPGRADE"
const UPGRADE_GOLD := Color(1.0, 0.84, 0.46, 1.0)
const UPGRADE_GOLD_BRIGHT := Color(1.0, 0.94, 0.72, 1.0)
const UPGRADE_BG := Color(0.176, 0.129, 0.075, 1.0)
const UPGRADE_BORDER := Color(0.96, 0.76, 0.36, 1.0)
## Uniform tile width band: tiles stay 76-80 px wide so the grid feels steady
## across tabs and pages; names that do not fit wrap onto a second line
## instead of being abbreviated with an ellipsis.
const MIN_TILE_WIDTH: float = 76.0
const MAX_TILE_WIDTH: float = 80.0
const TILE_HEIGHT: float = 84.0
const LIST_ROW_FONT_SIZE: int = 11


## Measures one page of tiles against the width available for the grid.
## Tiles grow within [constant MIN_TILE_WIDTH]..[constant MAX_TILE_WIDTH] to
## fit names on one line and switch to the two-line name template when the
## viewport is too narrow for every name on the page.
## Returns {"tile_width": float, "tile_height": float, "wrapped": bool}.
static func measure_page_layout(
	tiles: Array[Dictionary], font: Font, grid_available_width: float, columns: int, column_gap: int
) -> Dictionary:
	var real_font: Font = font if font != null else ThemeDB.fallback_font
	var safe_columns: int = maxi(columns, 1)
	var usable_width: float = grid_available_width - float(column_gap * (safe_columns - 1))
	var max_column_width: float = maxf(floorf(usable_width / float(safe_columns)), MIN_TILE_WIDTH)
	var widest_natural: float = MIN_TILE_WIDTH
	for tile: Dictionary in tiles:
		var natural: float = _single_line_width(real_font, tile_name(tile)) + NAME_INSET_X * 2.0 + 4.0
		widest_natural = maxf(widest_natural, ceilf(natural))
	var tile_width: float = clampf(widest_natural, MIN_TILE_WIDTH, minf(MAX_TILE_WIDTH, max_column_width))
	var text_width: float = tile_width - NAME_INSET_X * 2.0 - 1.0
	var wrapped: bool = false
	for tile: Dictionary in tiles:
		if _single_line_width(real_font, tile_name(tile)) > text_width:
			wrapped = true
			break
	return {"tile_width": tile_width, "tile_height": TILE_HEIGHT, "wrapped": wrapped}


## Tile width for a grid laid out at [param grid_width] with [param columns].
static func tile_width_for_grid(grid_width: float, columns: int, gap: int) -> float:
	var grid_w: float = grid_width - float(gap * (maxi(columns, 1) - 1))
	return maxf(grid_w / float(maxi(columns, 1)), MIN_TILE_WIDTH)


## Height a list row needs for its full text wrapped at [param text_width].
static func list_row_height(
	tile: Dictionary, font: Font, content_width: float, min_height: float, font_size: int
) -> float:
	var real_font: Font = font if font != null else ThemeDB.fallback_font
	var text: String = str(tile.get("text", tile.get("name", tile.get("id", ""))))
	var reserved: float = 14.0
	if not str(tile.get("key_text", "")).is_empty():
		reserved += 42.0 + 7.0
	if StringName(str(tile.get("icon_key", &""))) != &"":
		reserved += 20.0 + 7.0
	var text_width: float = maxf(content_width - reserved, 80.0)
	var text_size: Vector2 = real_font.get_multiline_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, text_width, font_size
	)
	return maxf(min_height, ceilf(text_size.y) + 6.0)


## Display name for a tile dictionary (falls back to text, then id).
static func tile_name(tile: Dictionary) -> String:
	var raw: String = str(tile.get("name", tile.get("text", tile.get("id", ""))))
	return raw.strip_edges()


static func _single_line_width(font: Font, text: String) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, NAME_FONT_SIZE).x


## True for the special upgrade tile (premium gold frame, larger render slot).
static func is_upgrade_tile(tile: Dictionary) -> bool:
	return str(tile.get("action", "")) == "upgrade" or str(tile.get("id", "")) == "upgrade"


## Styleboxes for the premium upgrade tile keyed by the menu's normal style key.
static var _upgrade_style_cache: Dictionary = {}

static func upgrade_styleboxes(normal_key: String) -> Dictionary:
	if _upgrade_style_cache.has(normal_key):
		return _upgrade_style_cache[normal_key] as Dictionary
	var normal: StyleBoxFlat = _upgrade_box(normal_key)
	var hover: StyleBoxFlat = _upgrade_box("hover")
	var cached: Dictionary = {
		"normal": normal,
		"hover": hover if normal_key == "tile_normal" else normal,
		"pressed": hover,
		"disabled": _upgrade_box("tile_disabled") if normal_key == "tile_disabled" else normal,
	}
	_upgrade_style_cache[normal_key] = cached
	return cached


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


## Builds one grid tile button with render slot, wrapping name row, cost strip,
## badge, progress bar and lock cue. Styleboxes are applied by the menu on
## refresh. [param wrapped] selects the taller two-line name template.
static func create_tile_button(tile: Dictionary, size: Vector2, wrapped: bool = false) -> Button:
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
	var render_top: float = UPGRADE_RENDER_TOP if upgrade else RENDER_TOP
	var render_bottom: float = 0.0
	if upgrade:
		render_bottom = UPGRADE_RENDER_BOTTOM_WRAPPED if wrapped else UPGRADE_RENDER_BOTTOM_SINGLE
	else:
		render_bottom = RENDER_BOTTOM_WRAPPED if wrapped else RENDER_BOTTOM_SINGLE
	if upgrade:
		var aura := UpgradeTileBackdrop.new()
		aura.name = "UpgradeAura"
		aura.mouse_filter = Control.MOUSE_FILTER_IGNORE
		aura.set_anchors_preset(Control.PRESET_FULL_RECT)
		aura.render_bottom = render_bottom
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
	render.offset_top = render_top
	render.offset_right = -RENDER_INSET_X
	render.offset_bottom = render_bottom
	render.texture = SkirmishHudIcons.get_icon(icon_key)
	button.add_child(render)
	var name_label := _make_label("NameLabel", NAME_FONT_SIZE, UPGRADE_GOLD_BRIGHT if upgrade else NAME_COLOR)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.anchor_left = 0.0
	name_label.anchor_top = 0.0
	name_label.anchor_right = 1.0
	name_label.anchor_bottom = 1.0
	name_label.offset_left = NAME_INSET_X
	name_label.offset_top = render_bottom
	name_label.offset_right = -NAME_INSET_X
	name_label.offset_bottom = -COST_BAND_HEIGHT
	name_label.text = tile_name(tile)
	button.add_child(name_label)
	if upgrade:
		var decor := UpgradeTileDecor.new()
		decor.name = "UpgradeDecor"
		decor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		decor.set_anchors_preset(Control.PRESET_FULL_RECT)
		decor.render_bottom = render_bottom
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
	var strip := SkirmishCommandMenuCostStrip.new()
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
	var key_text: String = str(tile.get("key_text", ""))
	if not key_text.is_empty():
		var key_cap := PanelContainer.new()
		key_cap.name = "KeyCap"
		key_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_cap.anchor_left = 0.0
		key_cap.anchor_top = 0.0
		key_cap.offset_left = 3.0
		key_cap.offset_top = 2.0
		key_cap.offset_right = 3.0
		key_cap.offset_bottom = 2.0
		var key_style: StyleBoxFlat = HudThemeTokens.chip_box(HudThemeTokens.LEATHER_CHIP, HudThemeTokens.BRASS_RIM, 4, 4.0, 0.0, 1)
		key_style.content_margin_bottom = 1.0
		key_cap.add_theme_stylebox_override("panel", key_style)
		var key_label: Label = _make_label("KeyLabel", 9, BADGE_COLOR)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_label.text = key_text
		key_cap.add_child(key_label)
		button.add_child(key_cap)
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
	# Drawn batched by SkirmishCommandMenuCostOverlay (same texture/rect);
	# keep the visible TextureRect as the state/geometry API node.
	lock.texture = null
	lock.set_meta(&"batched_icon_key", &"action.lock")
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
	if not upgrade:
		HudThemeFrameOverlay.attach(
			button, HudThemeTokens.tile_inner_accent("tile_normal"), 4, false
		)
	HudThemeMotion.attach(button)
	return button


## Fills the tile cost strip with resource-icon + number mini-badges in one row
## using the widest style from [constant COST_STRIP_STYLES] that fits 68 px.
static func fill_cost_strip(strip: HFlowContainer, cost: Dictionary, font: Font, max_width: float = COST_MAX_WIDTH) -> void:
	if strip == null:
		return
	var entries: Array[Dictionary] = SkirmishHudFormat.get_cost_entries(cost)
	var sig_parts: Array[String] = []
	for entry: Dictionary in entries:
		sig_parts.append("%s:%d" % [String(entry.get("kind", &"")), int(entry.get("amount", 0))])
	var cost_sig: String = "%s|%.0f" % [",".join(sig_parts), max_width]
	if str(strip.get_meta(&"cost_sig", "")) == cost_sig:
		return
	strip.set_meta(&"cost_sig", cost_sig)
	_clear_children(strip)
	strip.visible = not entries.is_empty()
	if entries.is_empty():
		return
	var real_font: Font = font if font != null else ThemeDB.fallback_font
	var style: Dictionary = {}
	for candidate: Dictionary in COST_STRIP_STYLES:
		if cost_strip_fits(entries, real_font, float(candidate["icon"]), int(candidate["font"]), int(candidate["sep"]), max_width):
			style = candidate
			break
	if style.is_empty():
		style = COST_STRIP_STYLES[COST_STRIP_STYLES.size() - 1]
	var icon_px: float = float(style["icon"])
	var font_px: int = int(style["font"])
	strip.add_theme_constant_override("h_separation", int(style["sep"]))
	if strip is SkirmishCommandMenuCostStrip:
		(strip as SkirmishCommandMenuCostStrip).set_batched_entries(
			entries, real_font, icon_px, font_px, int(style["sep"]), COST_TEXT_COLOR
		)
		return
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
	var entries: Array[Dictionary] = SkirmishHudFormat.get_cost_entries(cost)
	var sig_parts: Array[String] = []
	for entry: Dictionary in entries:
		sig_parts.append("%s:%d" % [String(entry.get("kind", &"")), int(entry.get("amount", 0))])
	var detail_sig: String = ",".join(sig_parts)
	if str(container.get_meta(&"detail_cost_sig", "")) == detail_sig:
		return
	container.set_meta(&"detail_cost_sig", detail_sig)
	_clear_children(container)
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
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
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
	var bg: StyleBoxFlat = HudThemeTokens.bar_track_box()
	var fg: StyleBoxFlat = HudThemeTokens.bar_fill_box(Color(0.58, 0.82, 0.48, 1.0), 2)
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
	var render_bottom: float = RENDER_BOTTOM_SINGLE

	func _draw() -> void:
		var center := Vector2(size.x * 0.5, (render_bottom + RENDER_TOP) * 0.5)
		draw_circle(center, 28.0, Color(1.0, 0.72, 0.28, 0.10))
		draw_circle(center, 20.0, Color(1.0, 0.80, 0.40, 0.13))
		draw_circle(center, 12.0, Color(1.0, 0.90, 0.62, 0.14))
		draw_rect(Rect2(2.0, RENDER_TOP, size.x - 4.0, render_bottom - RENDER_TOP), Color(1.0, 0.80, 0.42, 0.05), true)


## Gold frame, corner brackets, chevron badge and UPGRADE tag pill overlay.
## The tag pill yields to the state badge (progress %, researched check) so
## active/researched upgrade tiles never stack text on top of each other.
class UpgradeTileDecor extends Control:
	var show_tag: bool = true
	var render_bottom: float = RENDER_BOTTOM_SINGLE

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
		var badge_center := Vector2(12.0, render_bottom - 3.0)
		draw_circle(badge_center, 8.5, Color(0.10, 0.066, 0.025, 0.94))
		draw_arc(badge_center, 8.0, 0.0, TAU, 20, gold, 1.5, true)
		for dy: float in [1.6, -2.4]:
			draw_polyline(PackedVector2Array([
				badge_center + Vector2(-3.6, 0.4 + dy), badge_center + Vector2(0.0, -3.2 + dy), badge_center + Vector2(3.6, 0.4 + dy),
			]), bright, 1.8, true)


## True when [param event] is a pressed right mouse button. The event is
## accepted on [param control] so the inspect gesture never triggers the tile's
## left-click action, spends resources or closes the menu.
static func consume_inspect_click(event: InputEvent, control: Control) -> bool:
	if not (event is InputEventMouseButton):
		return false
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		if control != null:
			control.accept_event()
		return true
	return false


## Clears all children of [param node] (used by section panels when paging).
static func clear_children(node: Node) -> void:
	_clear_children(node)


## Builds one list row (keycap + icon + wrapping text) for help/log/card views.
static func create_list_row(tile: Dictionary, styles: Dictionary, row_height: float) -> Button:
	var tile_id: String = str(tile.get("id", ""))
	var button := Button.new()
	button.name = "Row_%s" % sanitize_id(tile_id)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.custom_minimum_size = Vector2(0.0, row_height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_contents = true
	button.text = ""
	button.add_theme_stylebox_override("normal", styles["row_normal"] as StyleBoxFlat)
	button.add_theme_stylebox_override("hover", styles["row_hover"] as StyleBoxFlat)
	button.add_theme_stylebox_override("pressed", styles["row_hover"] as StyleBoxFlat)
	button.add_theme_stylebox_override("disabled", styles["row_normal"] as StyleBoxFlat)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	HudThemeFrameOverlay.attach(
		button, Color(HudThemeTokens.GOLD_SOFT.r, HudThemeTokens.GOLD_SOFT.g, HudThemeTokens.GOLD_SOFT.b, 0.46), 4, false
	)
	HudThemeMotion.attach(button)
	var box := HBoxContainer.new()
	box.name = "RowBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 0.0
	box.anchor_top = 0.0
	box.anchor_right = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 6.0
	box.offset_top = 2.0
	box.offset_right = -8.0
	box.offset_bottom = -2.0
	box.add_theme_constant_override("separation", 7)
	button.add_child(box)
	var key_text: String = str(tile.get("key_text", ""))
	if not key_text.is_empty():
		var key_panel := PanelContainer.new()
		key_panel.name = "KeyCap"
		key_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_panel.custom_minimum_size = Vector2(42.0, 0.0)
		key_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		key_panel.add_theme_stylebox_override("panel", styles["keycap"] as StyleBoxFlat)
		var key_label: Label = _make_label("KeyLabel", 10, BADGE_COLOR)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_label.text = key_text
		key_panel.add_child(key_label)
		box.add_child(key_panel)
	var icon_key: StringName = StringName(str(tile.get("icon_key", &"")))
	if icon_key != &"":
		var icon := TextureRect.new()
		icon.name = "RowIcon"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = Vector2(20.0, 20.0)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = SkirmishHudIcons.get_icon(icon_key)
		box.add_child(icon)
	var label: Label = _make_label("RowLabel", LIST_ROW_FONT_SIZE, NAME_COLOR)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = str(tile.get("text", tile.get("name", tile_id)))
	var raw_color: Variant = tile.get("text_color", null)
	if raw_color is Color:
		label.add_theme_color_override("font_color", raw_color as Color)
	box.add_child(label)
	return button


## Applies live tile visuals (render texture, name, stylebox state, cost strip,
## badge, mini progress bar, lock cue) to an existing grid tile or list row.
static func apply_tile_visual(
	button: Button,
	tile: Dictionary,
	styles: Dictionary,
	list_mode: bool,
	tile_width: float,
	font: Font,
	render_texture: Texture2D,
	icon_resolver: Callable
) -> void:
	if button == null:
		return
	var sig_state: String = str(tile.get("state", "normal"))
	var sig_disabled: bool = bool(tile.get("disabled", false))
	var sig_dim: bool = bool(tile.get("dim", false)) or sig_state == "locked"
	var sig_icon: String = str(tile.get("icon_key", &""))
	var sig_cost: String = str(tile.get("cost", {}))
	var sig_badge: String = str(tile.get("badge", ""))
	var sig_progress: float = float(tile.get("progress", -1.0))
	var sig_tooltip: String = str(tile.get("tooltip", ""))
	var sig_meta: String = str(tile.get("meta", null))
	var sig_name: String = tile_name(tile)
	var sig_text: String = str(tile.get("text", sig_name))
	var sig_render: int = render_texture.get_instance_id() if render_texture != null else 0
	var visual_sig: String = "%s|%s|%s|%s|%s|%s|%s|%s|%.2f|%s|%s|%s|%s|%d|%s" % [
		str(list_mode), sig_state, str(sig_disabled), str(sig_dim), sig_icon, sig_cost,
		sig_badge, sig_tooltip, sig_progress, sig_meta, sig_name, sig_text,
		str(tile.get("text_color", "")), sig_render, str(tile.get("key_text", "")),
	]
	if str(button.get_meta(&"visual_sig", "")) == visual_sig:
		return
	button.set_meta(&"visual_sig", visual_sig)
	var state: String = str(tile.get("state", "normal"))
	var disabled: bool = bool(tile.get("disabled", false))
	var dim: bool = bool(tile.get("dim", false)) or state == "locked"
	button.tooltip_text = str(tile.get("tooltip", ""))
	button.set_meta(&"icon_key", StringName(str(tile.get("icon_key", &""))))
	button.set_meta(&"accessible_name", tile_name(tile))
	button.set_meta(&"tile_state", str(tile.get("state", "normal")))
	var raw_meta: Variant = tile.get("meta", null)
	if raw_meta is Dictionary:
		for meta_key: Variant in (raw_meta as Dictionary).keys():
			button.set_meta(StringName(str(meta_key)), (raw_meta as Dictionary)[meta_key])
	if list_mode:
		button.disabled = false
		var row_label: Label = button.get_node_or_null(^"RowLabel") as Label
		if row_label != null:
			var row_text: String = str(tile.get("text", tile.get("name", tile.get("id", ""))))
			if row_label.text != row_text:
				row_label.text = row_text
			var raw_text_color: Variant = tile.get("text_color", null)
			if raw_text_color is Color:
				row_label.add_theme_color_override("font_color", raw_text_color as Color)
		var row_icon: TextureRect = button.get_node_or_null(^"RowIcon") as TextureRect
		var row_icon_key: StringName = StringName(str(tile.get("icon_key", &"")))
		if row_icon != null and row_icon_key != &"" and icon_resolver.is_valid():
			row_icon.texture = icon_resolver.call(row_icon_key) as Texture2D
		button.modulate = Color(0.70, 0.64, 0.55, 1.0) if dim else Color(1.0, 1.0, 1.0, 1.0)
		if dim:
			HudThemeMotion.reset(button)
		return
	var dimmed: bool = (dim or state == "locked") and state != "active" and state != "researched"
	button.disabled = disabled or dimmed
	var render: TextureRect = button.get_node_or_null(^"TileRender") as TextureRect
	if render != null:
		render.texture = render_texture
	var name_label: Label = button.get_node_or_null(^"NameLabel") as Label
	if name_label != null:
		name_label.text = tile_name(tile)
	var normal_key: String = "tile_normal"
	if state == "active":
		normal_key = "tile_active"
	elif state == "researched":
		normal_key = "tile_researched"
	elif state == "selected":
		normal_key = "tile_selected"
	elif dimmed or disabled:
		normal_key = "tile_disabled"
	if is_upgrade_tile(tile):
		var up_styles: Dictionary = upgrade_styleboxes(normal_key)
		button.add_theme_stylebox_override("normal", up_styles["normal"])
		button.add_theme_stylebox_override("hover", up_styles["hover"])
		button.add_theme_stylebox_override("pressed", up_styles["pressed"])
		button.add_theme_stylebox_override("disabled", up_styles["disabled"])
	else:
		button.add_theme_stylebox_override("normal", styles[normal_key])
		button.add_theme_stylebox_override("hover", styles[normal_key] if normal_key != "tile_normal" else styles["tile_hover"])
		button.add_theme_stylebox_override("pressed", styles["tile_pressed"])
		button.add_theme_stylebox_override("disabled", styles[normal_key])
		var inner_frame: HudThemeFrameOverlay = button.get_node_or_null(^"HudInnerFrame") as HudThemeFrameOverlay
		if inner_frame != null:
			inner_frame.set_accent(HudThemeTokens.tile_inner_accent(normal_key))
	if dimmed or disabled:
		HudThemeMotion.reset(button)
	button.modulate = Color(0.68, 0.62, 0.53, 1.0) if dimmed else Color(1.0, 1.0, 1.0, 1.0)
	var lock_icon: TextureRect = button.get_node_or_null(^"LockIcon") as TextureRect
	if lock_icon != null:
		lock_icon.visible = dimmed
	var strip: HFlowContainer = button.get_node_or_null(^"CostStrip") as HFlowContainer
	var raw_cost: Variant = tile.get("cost", {})
	var strip_width: float = maxf((tile_width if tile_width > 0.0 else MIN_TILE_WIDTH) - 4.0, 20.0)
	fill_cost_strip(strip, raw_cost as Dictionary if raw_cost is Dictionary else {}, font, strip_width)
	var badge: Label = button.get_node_or_null(^"BadgeLabel") as Label
	if badge != null:
		badge.text = str(tile.get("badge", ""))
		badge.visible = not badge.text.is_empty()
		var badge_color: Color = BADGE_COLOR
		if state == "researched":
			badge_color = Color(0.56, 0.90, 0.55, 1.0)
		elif state == "active":
			badge_color = Color(0.55, 0.92, 0.70, 1.0)
		badge.add_theme_color_override("font_color", badge_color)
	if is_upgrade_tile(tile):
		var badge_shown: bool = badge != null and badge.visible
		var up_tag: Label = button.get_node_or_null(^"UpgradeTag") as Label
		if up_tag != null:
			up_tag.visible = not badge_shown
		var up_decor: Control = button.get_node_or_null(^"UpgradeDecor") as Control
		if up_decor != null and up_decor.has_method("set_tag_visible"):
			up_decor.call("set_tag_visible", not badge_shown)
	var bar: ProgressBar = button.get_node_or_null(^"MiniBar") as ProgressBar
	if bar != null:
		var progress: float = float(tile.get("progress", -1.0))
		bar.visible = progress >= 0.0
		if bar.visible:
			bar.value = clampf(progress, 0.0, 1.0)


static func _clear_children(node: Node) -> void:
	if node == null:
		return
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
