extends RefCounted
## Canvas painter + building anchor helper for [WorldHealthBarLayer].
##
## Split out to keep the layer inside the 1000-line script budget. Pure
## presentation: draws the already-ranked [WorldHealthBarLayer.BarDraw] entries
## and measures building visual tops; no gameplay state is read or mutated.

const ALPHA_EPSILON: float = 0.004
const FALLBACK_ANCHOR_MIN: float = 0.0


static func draw_bars(canvas: Control, bars: Array, display_enabled: bool) -> void:
	if not display_enabled:
		return
	for bar: Variant in bars:
		draw_single_bar(canvas, bar)


static func draw_single_bar(canvas: Control, bar: Variant) -> void:
	var alpha: float = clampf(float(bar.alpha), 0.0, 1.0)
	if alpha <= ALPHA_EPSILON:
		return
	var rect: Rect2 = bar.rect as Rect2
	var border_color: Color = (
		WorldHealthBarLayer.COLOR_BORDER_SELECTED if bool(bar.selected)
		else WorldHealthBarLayer.COLOR_BORDER
	)
	border_color.a *= alpha
	canvas.draw_rect(rect, border_color, true)
	var inner: Rect2 = rect.grow(-HealthBarRules.BAR_BORDER_WIDTH)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return
	var background: Color = WorldHealthBarLayer.COLOR_BACKGROUND
	background.a *= alpha
	canvas.draw_rect(inner, background, true)
	var has_secondary: bool = (bar.secondary_kind as StringName) != &""
	var secondary_block: float = 0.0
	if has_secondary:
		secondary_block = HealthBarRules.BAR_SECONDARY_GAP + HealthBarRules.BAR_SECONDARY_HEIGHT
	var primary_height: float = inner.size.y - secondary_block
	if primary_height <= 0.0:
		return
	var primary_rect: Rect2 = Rect2(inner.position, Vector2(inner.size.x, primary_height))
	var fill_width: float = primary_rect.size.x * clampf(float(bar.fill_ratio), 0.0, 1.0)
	if fill_width > 0.01:
		var fill: Color = bar.fill_color as Color
		fill.a = alpha
		var fill_rect: Rect2 = Rect2(primary_rect.position, Vector2(fill_width, primary_height))
		canvas.draw_rect(fill_rect, fill, true)
		var highlight: Color = (bar.fill_color as Color).lightened(0.38)
		highlight.a = 0.55 * alpha
		canvas.draw_rect(Rect2(fill_rect.position, Vector2(fill_width, 1.0)), highlight, true)
		var edge_width: float = minf(1.0, fill_width)
		var shade: Color = (bar.fill_color as Color).darkened(0.34)
		shade.a = 0.7 * alpha
		canvas.draw_rect(
			Rect2(fill_rect.position + Vector2(fill_width - edge_width, 0.0), Vector2(edge_width, primary_height)),
			shade,
			true
		)
	if has_secondary:
		var strip_y: float = primary_rect.position.y + primary_height + HealthBarRules.BAR_SECONDARY_GAP
		var strip_rect: Rect2 = Rect2(
			Vector2(inner.position.x, strip_y),
			Vector2(inner.size.x, HealthBarRules.BAR_SECONDARY_HEIGHT)
		)
		var strip_width: float = strip_rect.size.x * clampf(float(bar.secondary_progress), 0.0, 1.0)
		if strip_width > 0.01:
			var strip_color: Color = (
				WorldHealthBarLayer.COLOR_UPGRADE
				if (bar.secondary_kind as StringName) == &"upgrade"
				else WorldHealthBarLayer.COLOR_CONSTRUCTION
			)
			strip_color.a = alpha
			canvas.draw_rect(
				Rect2(strip_rect.position, Vector2(strip_width, strip_rect.size.y)),
				strip_color,
				true
			)


## Highest local-space Y of visible meshes under [param root] (root transform
## excluded so the result is metres above the building origin).
static func local_visual_top(root: Node3D) -> float:
	var best: float = -INF
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back() as Array
		var node: Node = item[0] as Node
		var parent_xf: Transform3D = item[1] as Transform3D
		for child: Node in node.get_children():
			if not (child is Node3D):
				continue
			var child_3d: Node3D = child as Node3D
			if not child_3d.visible:
				continue
			var xf: Transform3D = parent_xf * child_3d.transform
			if child_3d is MeshInstance3D:
				var mesh_instance: MeshInstance3D = child_3d as MeshInstance3D
				if mesh_instance.mesh != null:
					var box: AABB = xf * mesh_instance.get_aabb()
					best = maxf(best, box.position.y + box.size.y)
			stack.append([child_3d, xf])
	if best <= -INF or not is_finite(best):
		return 0.0
	return maxf(best, FALLBACK_ANCHOR_MIN)
