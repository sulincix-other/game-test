class_name SkirmishCommandMenuCostStrip
extends HFlowContainer
## Batched cost-strip data holder for command-menu grid tiles.
##
## Keeps the historical HFlowContainer type and hidden CostIcon_* /
## CostAmount_* child nodes for API/tests, while [SkirmishCommandMenuCostOverlay]
## draws every visible strip of a section in one canvas item (icons grouped by
## shared resource texture, then all outlined text) instead of dozens of
## per-tile icon/label draw items.

const OUTLINE_SCALE: int = 2

var entries: Array[Dictionary] = []
var cost_font: Font = null
var icon_px: float = 11.0
var font_px: int = 9
var render_font_px: int = 9
var sep: int = 2
var text_color: Color = Color(0.96, 0.90, 0.72, 1.0)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = FlowContainer.ALIGNMENT_CENTER
	add_theme_constant_override("h_separation", 2)
	add_theme_constant_override("v_separation", 1)


## Applies one tile's chosen cost-strip style. Rebuilds hidden metadata children
## only when the caller's signature changed (fill_cost_strip checks that).
func set_batched_entries(
	entries_in: Array[Dictionary],
	font_in: Font,
	icon_px_in: float,
	font_px_in: int,
	sep_in: int,
	text_color_in: Color
) -> void:
	entries = entries_in
	cost_font = font_in
	icon_px = icon_px_in
	font_px = font_px_in
	render_font_px = WarsOfZurnaTheme.scale_font_size(font_px_in)
	sep = sep_in
	text_color = text_color_in
	alignment = FlowContainer.ALIGNMENT_CENTER
	add_theme_constant_override("h_separation", sep)
	add_theme_constant_override("v_separation", 1)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for entry: Dictionary in entries:
		var kind: StringName = StringName(str(entry.get("kind", &"")))
		var amount: int = int(entry.get("amount", 0))
		var icon := TextureRect.new()
		icon.name = "CostIcon_%s" % String(kind)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = Vector2(icon_px, icon_px)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = SkirmishHudIcons.get_icon(StringName("resource.%s" % String(kind)))
		icon.visible = false
		add_child(icon)
		var label := Label.new()
		label.name = "CostAmount_%s" % String(kind)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.clip_text = false
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		label.add_theme_font_size_override("font_size", render_font_px)
		label.add_theme_color_override("font_color", text_color)
		label.text = str(amount)
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		label.visible = false
		add_child(label)
	queue_redraw()


## Draws every visible strip in [param strips] into [param canvas] grouped for
## minimal draw-call switching. [param xform] maps global coordinates into the
## overlay's local space.
static func draw_batch(
	canvas: CanvasItem,
	strips: Array[SkirmishCommandMenuCostStrip],
	xform: Transform2D
) -> void:
	if canvas == null or strips.is_empty():
		return
	var icon_groups: Dictionary = {}
	var texts: Array[Dictionary] = []
	var outline_color: Color = WarsOfZurnaTheme.OUTLINE
	for strip: SkirmishCommandMenuCostStrip in strips:
		if strip == null or not is_instance_valid(strip):
			continue
		if not strip.is_visible_in_tree() or strip.entries.is_empty():
			continue
		var host: Control = strip.get_parent() as Control
		if host != null and not host.is_visible_in_tree():
			continue
		var font: Font = strip.cost_font
		if font == null:
			continue
		var rect: Rect2
		var grid: Control = host.get_parent() as Control if host != null else null
		if grid != null:
			# Use layout position from the grid, ignoring transient hover/press
			# scale tweens on the button so cached overlay draws stay aligned.
			var grid_xform: Transform2D = xform * grid.get_global_transform()
			rect = grid_xform * Rect2(host.position + strip.position, strip.size)
		else:
			rect = xform * strip.get_global_rect()
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		var mod_color: Color = host.modulate if host != null else Color.WHITE
		var fill_color: Color = _modulated(strip.text_color, mod_color)
		var outline_mod: Color = _modulated(outline_color, mod_color)
		# Recompute live so Accessibility text-size changes take effect on redraw.
		var render_px: int = WarsOfZurnaTheme.scale_font_size(strip.font_px)
		var ipx: float = strip.icon_px
		var sep_px: float = float(strip.sep)
		var widths: Array[float] = []
		var total: float = 0.0
		for entry: Dictionary in strip.entries:
			var amount_text: String = str(int(entry.get("amount", 0)))
			var text_width: float = font.get_string_size(
				amount_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, render_px
			).x
			widths.append(text_width)
			total += ipx + text_width
		total += sep_px * float(maxi(strip.entries.size() * 2 - 1, 0))
		var x: float = rect.position.x + maxf((rect.size.x - total) * 0.5, 0.0)
		var ascent: float = font.get_ascent(render_px)
		var descent: float = font.get_descent(render_px)
		var baseline: float = rect.position.y + (rect.size.y - (ascent + descent)) * 0.5 + ascent
		for index: int in range(strip.entries.size()):
			var entry: Dictionary = strip.entries[index]
			var kind_text: String = String(str(entry.get("kind", &"")))
			var texture: Texture2D = SkirmishHudIcons.get_icon(StringName("resource.%s" % kind_text))
			if texture != null:
				var icon_rect := Rect2(
					x, rect.position.y + (rect.size.y - ipx) * 0.5, ipx, ipx
				)
				if not icon_groups.has(texture):
					icon_groups[texture] = []
				(icon_groups[texture] as Array).append({"rect": icon_rect, "color": mod_color})
			x += ipx + sep_px
			texts.append({
				"font": font,
				"pos": Vector2(x, baseline),
				"text": str(int(entry.get("amount", 0))),
				"size": render_px,
				"color": fill_color,
				"outline": outline_mod,
			})
			x += widths[index] + sep_px
	for raw_texture: Variant in icon_groups.keys():
		var tex: Texture2D = raw_texture as Texture2D
		if tex == null:
			continue
		for item: Variant in icon_groups[raw_texture] as Array:
			var icon_item: Dictionary = item as Dictionary
			canvas.draw_texture_rect(
				tex, icon_item["rect"] as Rect2, false, icon_item["color"] as Color
			)
	for item: Dictionary in texts:
		canvas.draw_string_outline(
			item["font"] as Font,
			item["pos"] as Vector2,
			str(item["text"]),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			int(item["size"]),
			OUTLINE_SCALE,
			item["outline"] as Color
		)
	for item: Dictionary in texts:
		canvas.draw_string(
			item["font"] as Font,
			item["pos"] as Vector2,
			str(item["text"]),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			int(item["size"]),
			item["color"] as Color
		)


static func _modulated(color: Color, mod_color: Color) -> Color:
	return Color(
		color.r * mod_color.r, color.g * mod_color.g,
		color.b * mod_color.b, color.a * mod_color.a
	)
