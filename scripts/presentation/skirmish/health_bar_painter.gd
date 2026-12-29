extends RefCounted
## Canvas painter + building anchor helper for [WorldHealthBarLayer].
##
## Split out to keep the layer inside the 1000-line script budget. Pure
## presentation: draws the already-ranked [WorldHealthBarLayer.BarDraw] entries
## and measures building visual tops; no gameplay state is read or mutated.

const ALPHA_EPSILON: float = 0.004
const FALLBACK_ANCHOR_MIN: float = 0.0
const MAX_DRAW_DISTANCE: float = 150.0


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


static func build_bar_draw(
	layer: WorldHealthBarLayer,
	entry: WorldHealthBarLayer.Entry,
	obs: HealthBarRules.Observation,
	entity: Node3D,
	camera: Camera3D,
	viewport_size: Vector2
) -> WorldHealthBarLayer.BarDraw:
	var anchor_height: float = entry.anchor_height
	var footprint: Vector2 = Vector2.ZERO
	if obs.kind == HealthBarRules.KIND_BUILDING:
		footprint = entry.footprint if entry.footprint.x > 0.0 and entry.footprint.y > 0.0 else layer._read_footprint(entity)
		anchor_height = building_anchor_height(layer, entry, obs, entity, footprint)
	var world_anchor: Vector3 = entity.global_position + Vector3(0.0, anchor_height, 0.0)
	var camera_distance: float = camera.global_position.distance_to(world_anchor)
	if camera_distance > MAX_DRAW_DISTANCE or camera.is_position_behind(world_anchor):
		return null
	var screen_point: Vector2 = camera.unproject_position(world_anchor)
	if not HealthBarRules.is_point_visible(
		screen_point, viewport_size, HealthBarRules.SCREEN_MARGIN
	):
		return null
	var zoom: float = HealthBarRules.zoom_scale(camera_distance)
	var width: float = 0.0
	if obs.kind == HealthBarRules.KIND_BUILDING:
		width = HealthBarRules.building_bar_width(footprint, zoom)
	else:
		width = HealthBarRules.unit_bar_width(obs.selection_radius, obs.is_hero, zoom)
	var secondary_kind: StringName = HealthBarRules.secondary_kind(obs)
	var emphasized: bool = (
		obs.kind == HealthBarRules.KIND_UNIT and (obs.selected or obs.is_hero)
	)
	var height: float = HealthBarRules.bar_height(emphasized, secondary_kind != &"")
	var draw: WorldHealthBarLayer.BarDraw = WorldHealthBarLayer.BarDraw.new()
	if not layer._bar_pool.is_empty():
		draw = layer._bar_pool.pop_back() as WorldHealthBarLayer.BarDraw
	draw.entity_id = obs.entity_id
	draw.kind = obs.kind
	draw.rect = HealthBarRules.bar_rect(screen_point, width, height)
	draw.anchor_screen = screen_point
	draw.fill_ratio = HealthBarRules.health_fill_ratio(obs)
	draw.fill_color = fill_color(obs)
	draw.secondary_kind = secondary_kind
	draw.secondary_progress = HealthBarRules.secondary_progress(obs)
	draw.selected = obs.selected
	draw.hostile = obs.hostile
	draw.emphasized = emphasized
	draw.needed = entry.needed
	draw.alpha = entry.alpha
	draw.priority = obs.priority
	return draw


static func fill_color(obs: HealthBarRules.Observation) -> Color:
	if obs.hostile:
		return WorldHealthBarLayer.COLOR_ENEMY
	if obs.owner_player_id <= 0:
		return WorldHealthBarLayer.COLOR_NEUTRAL
	return WorldHealthBarLayer.COLOR_OWN


static func building_anchor_height(
	layer: WorldHealthBarLayer,
	entry: WorldHealthBarLayer.Entry,
	obs: HealthBarRules.Observation,
	entity: Node3D,
	footprint: Vector2
) -> float:
	var visual_root: Node3D = null
	if entity.has_method("get_visual_root"):
		visual_root = entity.call("get_visual_root") as Node3D
	var root_id: int = 0
	if visual_root != null and is_instance_valid(visual_root):
		root_id = visual_root.get_instance_id()
	var definition_key: int = 0
	var definition: Variant = entity.get("definition")
	if definition != null and definition is Resource:
		definition_key = StringName(str((definition as Resource).get("model_key"))).hash()
	var cache_key: int = root_id * 31 + definition_key * 7 + (1 if obs.constructed else 0)
	var cached: Dictionary = layer._building_anchor_cache.get(entry.entity_id, {}) as Dictionary
	if not cached.is_empty() and int(cached.get("key", -1)) == cache_key:
		return float(cached.get("height", 0.0))
	var height: float = HealthBarRules.building_fallback_anchor_height(footprint)
	if visual_root != null and is_instance_valid(visual_root):
		var top: float = local_visual_top(visual_root)
		if top > 0.0:
			height = HealthBarRules.clamp_building_anchor_height(
				top + HealthBarRules.BUILDING_VISUAL_MARGIN
			)
	layer._building_anchor_cache[entry.entity_id] = {"key": cache_key, "height": height}
	return height
