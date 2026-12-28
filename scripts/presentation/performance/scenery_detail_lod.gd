class_name SceneryDetailLod
extends RefCounted
## Size-based detail LOD for dense low-poly tree models.
##
## A placeholder tree model is built from 40-56 separate MeshInstance3D parts
## (two trunk sections + canopy tiers, but also root flares, bark ridges,
## frond skirts, ribbon, axe notch and wood chips). Every part is its own draw
## call in the colour pass and again in the shadow pass, so a single hero-mode
## horizon view submits 5000+ draw calls for ~39 decorative forest trees alone.
##
## Parts smaller than [constant DETAIL_MAX_SIZE_METRES] are sub-pixel or hidden
## behind foliage at range, so this helper stamps a per-part
## [member GeometryInstance3D.visibility_range_end] scaled by the part's world
## size: tiny props vanish after ~12 m, frond skirts after ~29 m and mid-size
## frills after ~38 m, while trunks and canopy bodies (larger than the
## threshold) keep their original range. The engine culls ranged instances in
## C++ with zero per-frame script cost. Presentation only: gameplay entities
## and simulation are untouched.

## Largest part (metres, world scale) that receives a distance range.
const DETAIL_MAX_SIZE_METRES: float = 0.82
## Range end for the smallest parts (chips, flecks, tiny props).
const DETAIL_MIN_RANGE: float = 12.0
## Range end at the size threshold (canopy frills, small lobes).
const DETAIL_MAX_RANGE: float = 38.0
## Size mapped onto [constant DETAIL_MIN_RANGE]; parts below clamp to the min.
const DETAIL_SIZE_FLOOR: float = 0.15
const RANGE_SNAP: float = 0.5
const FORESTS_NODE_NAME: StringName = &"Forests"
const DECORATIVE_TREE_PREFIXES: Array[String] = ["DecoTree_", "Sapling_"]
const META_STAMPED: StringName = &"detail_lod_stamped"
const META_PREV_RANGE: StringName = &"detail_lod_prev_range"
const META_PREV_MARGIN: StringName = &"detail_lod_prev_margin"
const META_PREV_CAST_SHADOW: StringName = &"detail_lod_prev_cast_shadow"
## Tiny decorative parts below this size skip the shadow pass entirely.
const SHADOW_MIN_SIZE_METRES: float = 0.32


## Stamps [code]Forests/Forest_i/DecoTree_*[/code] and [code]Sapling_*[/code]
## models on [param map]. Idempotent; returns the number of parts stamped.
static func apply_to_forests(map: Node3D) -> int:
	if map == null or not is_instance_valid(map):
		return 0
	var forests: Node = map.get_node_or_null(NodePath(String(FORESTS_NODE_NAME)))
	if forests == null:
		return 0
	var touched: int = 0
	for zone: Node in forests.get_children():
		for child: Node in zone.get_children():
			if not (child is Node3D):
				continue
			if not is_decorative_tree_name(String(child.name)):
				continue
			touched += apply_to_subtree(child as Node3D)
	return touched


## True for decorative forest tree nodes ([code]DecoTree_*[/code], [code]Sapling_*[/code]).
static func is_decorative_tree_name(node_name: String) -> bool:
	for prefix: String in DECORATIVE_TREE_PREFIXES:
		if node_name.begins_with(prefix):
			return true
	return false


## Stamps every eligible MeshInstance3D below [param root] (e.g. a decorative
## tree root or a tree resource entity's VisualRoot). Returns parts stamped.
static func apply_to_subtree(root: Node3D, base_scale: Vector3 = Vector3.ONE) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var seed_scale: Vector3 = base_scale
	if root.is_inside_tree():
		seed_scale = root.global_transform.basis.get_scale() * base_scale
	return _apply_recursive(root, seed_scale)


## Removes ranges previously stamped below [param root] (tests / teardown).
static func restore_subtree(root: Node3D) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var restored: int = 0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		if restore_part(node as MeshInstance3D):
			restored += 1
	return restored


## Number of MeshInstance3D parts below [param root] carrying our stamp.
static func count_stamped(root: Node) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var count: int = 0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		if node.has_meta(META_STAMPED):
			count += 1
	return count


## Restores one stamped part to its pre-stamp range (no-op when unstamped).
static func restore_part(mi: MeshInstance3D) -> bool:
	if mi == null or not is_instance_valid(mi) or not mi.has_meta(META_STAMPED):
		return false
	mi.visibility_range_end = float(mi.get_meta(META_PREV_RANGE, 0.0))
	mi.visibility_range_end_margin = float(mi.get_meta(META_PREV_MARGIN, 0.0))
	if mi.has_meta(META_PREV_CAST_SHADOW):
		mi.cast_shadow = int(mi.get_meta(META_PREV_CAST_SHADOW)) as GeometryInstance3D.ShadowCastingSetting
		mi.remove_meta(META_PREV_CAST_SHADOW)
	mi.remove_meta(META_PREV_RANGE)
	mi.remove_meta(META_PREV_MARGIN)
	mi.remove_meta(META_STAMPED)
	return true


## Distance range for a part of [param size_metres] (0 = keep unlimited).
## Non-finite or oversized parts return 0 (untouched).
static func compute_range_end(size_metres: float) -> float:
	if not is_finite(size_metres) or size_metres <= 0.0 or size_metres > DETAIL_MAX_SIZE_METRES:
		return 0.0
	var span: float = DETAIL_MAX_SIZE_METRES - DETAIL_SIZE_FLOOR
	var t: float = clampf((size_metres - DETAIL_SIZE_FLOOR) / maxf(span, 0.0001), 0.0, 1.0)
	# sqrt curve: tiny flecks drop early, frills keep a generous ~29-38 m range.
	return snappedf(lerpf(DETAIL_MIN_RANGE, DETAIL_MAX_RANGE, sqrt(t)), RANGE_SNAP)


## World-space largest AABB dimension of [param mi] under [param world_scale].
static func part_size_metres(mi: MeshInstance3D, world_scale: Vector3) -> float:
	if mi == null or mi.mesh == null:
		return 0.0
	var aabb: AABB = mi.get_aabb()
	return maxf(
		aabb.size.x * absf(world_scale.x),
		maxf(aabb.size.y * absf(world_scale.y), aabb.size.z * absf(world_scale.z))
	)


static func _apply_recursive(node: Node, parent_scale: Vector3, depth: int = 0) -> int:
	if depth > 12:
		return 0
	var touched: int = 0
	for child: Node in node.get_children():
		if child is MultiMeshInstance3D:
			continue
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child as MeshInstance3D
			var local_scale: Vector3 = mi.transform.basis.get_scale()
			var world_scale := Vector3(
				parent_scale.x * local_scale.x,
				parent_scale.y * local_scale.y,
				parent_scale.z * local_scale.z
			)
			if _apply_part(mi, part_size_metres(mi, world_scale)):
				touched += 1
		elif child is Node3D:
			var child_scale: Vector3 = (child as Node3D).transform.basis.get_scale()
			var next_scale := Vector3(
				parent_scale.x * child_scale.x,
				parent_scale.y * child_scale.y,
				parent_scale.z * child_scale.z
			)
			touched += _apply_recursive(child, next_scale, depth + 1)
	return touched


static func _apply_part(mi: MeshInstance3D, size_metres: float) -> bool:
	var range_end: float = compute_range_end(size_metres)
	if range_end <= 0.0:
		return false
	if mi.has_meta(META_STAMPED):
		if is_equal_approx(mi.visibility_range_end, range_end):
			return false
		mi.visibility_range_end = range_end
		return true
	if mi.visibility_range_end > 0.0:
		# Respect an authored range; never widen or override environment data.
		return false
	if size_metres < SHADOW_MIN_SIZE_METRES and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		mi.set_meta(META_PREV_CAST_SHADOW, int(mi.cast_shadow))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta(META_STAMPED, true)
	mi.set_meta(META_PREV_RANGE, mi.visibility_range_end)
	mi.set_meta(META_PREV_MARGIN, mi.visibility_range_end_margin)
	mi.visibility_range_end = range_end
	mi.visibility_range_end_margin = 0.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	return true
