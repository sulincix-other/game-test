class_name ForestModelFactory
extends RefCounted
## Builds primitive-only choppable tree species and the cosmetic felled stump.
##
## Keys: resource.tree_pine / tree_oak / tree_birch / tree_maple and resource.stump.
## Every tree rests on y = 0, faces +Z and carries a readable chopping marker at
## trunk height: an axe-cut notch with pale exposed timber and wood chips; no
## ribbon or ring wraps the trunk.
## Canopy silhouettes are distinct: conical layered pine, broad rounded oak,
## slender airy white-barked birch, warm autumn maple, and a low ringed stump.


## AoE2-referenced tile-scale tree proportions (see MapBiomeProfile.TILE_SIZE =
## 1.1 m, House footprint 2.2 m = 2x2 tiles): every tree occupies one 1x1 tile
## footprint in the map layout, its trunk/root/base stays inside that 1.1 m
## footprint, and the canopy overhangs it slightly like AoE2 sprites:
## total height 3.0-4.5 m (pine tallest, maple/birch medium, oak broadest),
## crown diameter 1.6-2.6 m (~1.5-2.4 tiles), trunk radius ~0.13-0.22 m.
## Raw species builders below stay authored at legacy dimensions;
## `_apply_proportions` scales the whole shape to the target height and widens
## only the crown group across x/z.
const TREE_TARGET_HEIGHT: Dictionary = {
	&"resource.tree_pine": 4.4,
	&"resource.tree_oak": 3.6,
	&"resource.tree_birch": 4.2,
	&"resource.tree_maple": 3.9,
}
const TREE_CROWN_GROUP: Dictionary = {
	&"resource.tree_pine": &"BoughTiers",
	&"resource.tree_oak": &"Crown",
	&"resource.tree_birch": &"Canopy",
	&"resource.tree_maple": &"AutumnCrown",
}
## Raw species crown/bounds widths (m) used to derive the horizontal crown scale.
const TREE_RAW_HEIGHT: Dictionary = {
	&"resource.tree_pine": 6.22,
	&"resource.tree_oak": 5.31,
	&"resource.tree_birch": 5.22,
	&"resource.tree_maple": 5.33,
}
const TREE_RAW_WIDTH: Dictionary = {
	&"resource.tree_pine": 1.32,
	&"resource.tree_oak": 1.545,
	&"resource.tree_birch": 1.10,
	&"resource.tree_maple": 1.52,
}
const TREE_TARGET_WIDTH: Dictionary = {
	&"resource.tree_pine": 2.1,
	&"resource.tree_oak": 2.6,
	&"resource.tree_birch": 1.8,
	&"resource.tree_maple": 2.3,
}


## Returns a new model for a forest key, or null when the key is not a tree/stump.
static func build(key: StringName) -> Node3D:
	match key:
		&"resource.tree_pine":
			return _apply_proportions(_build_tree_pine(), key)
		&"resource.tree_oak":
			return _apply_proportions(_build_tree_oak(), key)
		&"resource.tree_birch":
			return _apply_proportions(_build_tree_birch(), key)
		&"resource.tree_maple":
			return _apply_proportions(_build_tree_maple(), key)
		&"resource.stump":
			return _build_stump()
		_:
			push_warning("ForestModelFactory: unknown forest key '%s'." % String(key))
			return null


## Wraps the raw species model so callers can still freely scale the returned
## root (ValleyForests does): root stays unit-scale, an inner "Shape" child
## carries the vertical scale and the crown group is widened across x/z only,
## keeping trunk chopping markers at readable unit height.
static func _apply_proportions(raw: Node3D, key: StringName) -> Node3D:
	if raw == null:
		return null
	var height_scale: float = float(TREE_TARGET_HEIGHT[key]) / float(TREE_RAW_HEIGHT[key])
	var width_scale: float = float(TREE_TARGET_WIDTH[key]) / (float(TREE_RAW_WIDTH[key]) * height_scale)
	var crown: Node3D = raw.find_child(String(TREE_CROWN_GROUP[key]), true, false) as Node3D
	if crown != null:
		crown.scale = Vector3(crown.scale.x * width_scale, crown.scale.y, crown.scale.z * width_scale)
	var outer := Node3D.new()
	outer.name = raw.name
	raw.name = "Shape"
	raw.scale = Vector3.ONE * height_scale
	outer.add_child(raw)
	return outer


# --- Shared chopping-marker helpers -----------------------------------------

## Wedge-shaped axe cut on the trunk front: dark gash, pale timber faces and splinters.
static func _add_axe_notch(root: Node3D, y: float, trunk_radius: float, side: float = -1.0) -> void:
	var notch := PlaceholderPalette.group(root, "AxeNotch", Vector3(side * trunk_radius * 0.30, y, trunk_radius * 0.80))
	PlaceholderPalette.box(notch, &"wood_dark", Vector3(0.19, 0.26, 0.13), Vector3.ZERO, Vector3(0.0, side * -16.0, 0.0))
	PlaceholderPalette.box(notch, &"cut_wood", Vector3(0.20, 0.085, 0.07), Vector3(0.0, 0.10, 0.055), Vector3(26.0, side * -16.0, 0.0))
	PlaceholderPalette.box(notch, &"cut_wood", Vector3(0.18, 0.075, 0.065), Vector3(0.0, -0.05, 0.06), Vector3(-30.0, side * -16.0, 0.0))
	PlaceholderPalette.box(notch, &"ring_wood", Vector3(0.035, 0.21, 0.05), Vector3(0.0, 0.025, 0.085), Vector3(0.0, side * -16.0, 0.0))
	PlaceholderPalette.prism(notch, &"cut_wood", Vector3(0.11, 0.14, 0.05), Vector3(side * -0.13, -0.13, 0.07), Vector3(0.0, side * 24.0, -124.0))


## Scattered pale wood chips around a felled tree base.
static func _add_chips(root: Node3D, node_name: String, origin: Vector3, offsets: Array) -> void:
	var chips := PlaceholderPalette.group(root, node_name, origin)
	for offset: Vector3 in offsets:
		var mat_id: StringName = &"cut_wood" if int(offset.x * 100.0) % 2 == 0 else &"ring_wood"
		PlaceholderPalette.box(chips, mat_id, Vector3(0.11, 0.035, 0.07), offset, Vector3(0.0, offset.x * 140.0, 8.0))
		PlaceholderPalette.prism(chips, &"cut_wood", Vector3(0.09, 0.05, 0.045), offset + Vector3(0.07, 0.0, -0.05), Vector3(0.0, offset.z * 120.0, 0.0))


# --- Pine: tall layered conifer ---------------------------------------------

static func _build_tree_pine() -> Node3D:
	var root := CharacterModelFactory._new_root("PineTreeResourceModel")
	# Thick tapering bark trunk with root flare and bark ridges.
	PlaceholderPalette.cylinder(root, &"bark", 0.19, 0.30, 2.60, Vector3(0.0, 1.30, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"bark", 0.10, 0.19, 2.40, Vector3(0.0, 3.60, 0.0), Vector3.ZERO, 8)
	for root_i: int in range(4):
		var angle: float = 45.0 + 90.0 * float(root_i)
		var dir := Vector3(cos(deg_to_rad(angle)), 0.0, sin(deg_to_rad(angle)))
		PlaceholderPalette.prism(root, &"bark", Vector3(0.20, 0.34, 0.24), dir * 0.26 + Vector3(0.0, 0.14, 0.0), Vector3(0.0, -angle + 90.0, 0.0), 0.5, "RootFlare")
	for ridge: Array in [[-18.0, 1.05], [26.0, 1.55], [-32.0, 2.05]]:
		var ridge_angle: float = float(ridge[0])
		var ridge_dir := Vector3(sin(deg_to_rad(ridge_angle)), 0.0, cos(deg_to_rad(ridge_angle)))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.50, 0.05), ridge_dir * 0.265 + Vector3(0.0, float(ridge[1]), 0.0), Vector3(0.0, ridge_angle, 0.0))
	# Choppable notch and chips at eye-catching trunk height.
	_add_axe_notch(root, 0.92, 0.27, -1.0)
	_add_chips(root, "Chips", Vector3.ZERO, [Vector3(0.34, 0.02, 0.42), Vector3(0.46, 0.02, 0.30), Vector3(-0.36, 0.02, 0.38)])
	# Five layered conical bough tiers, dark base to bright crown tip.
	var tiers: Array = [
		[2.32, 0.66, 1.55, &"pine_leaf_dark"],
		[3.16, 0.60, 1.50, &"pine_leaf"],
		[3.98, 0.50, 1.36, &"pine_leaf_dark"],
		[4.74, 0.38, 1.22, &"pine_leaf"],
		[5.43, 0.24, 1.14, &"pine_leaf_light"],
	]
	var boughs := PlaceholderPalette.group(root, "BoughTiers", Vector3.ZERO)
	for tier_index: int in range(tiers.size()):
		var tier: Array = tiers[tier_index]
		var tier_y: float = float(tier[0])
		var tier_radius: float = float(tier[1])
		var tier_height: float = float(tier[2])
		var tier_mat: StringName = tier[3]
		var shade_mat: StringName = &"pine_leaf_dark" if tier_mat != &"pine_leaf_dark" else &"pine_leaf"
		PlaceholderPalette.cylinder(boughs, tier_mat, 0.02, tier_radius, tier_height, Vector3(0.0, tier_y, 0.0), Vector3.ZERO, 8)
		if tier_index < 4:
			# Drooping skirt of six smaller fronds breaks the cone silhouette.
			var skirt_y: float = tier_y - tier_height * 0.5 + 0.10
			for frond_i: int in range(6):
				var frond_angle: float = 30.0 + 60.0 * float(frond_i) + 18.0 * float(tier_index)
				var frond_dir := Vector3(cos(deg_to_rad(frond_angle)), 0.0, sin(deg_to_rad(frond_angle)))
				var frond_mat: StringName = shade_mat if frond_i % 2 == 0 else tier_mat
				PlaceholderPalette.cylinder(boughs, frond_mat, 0.13, 0.01, 0.44, frond_dir * (tier_radius * 0.74) + Vector3(0.0, skirt_y, 0.0), Vector3(0.0, 0.0, 0.0), 5)
	# Bright leader spike at the very top.
	PlaceholderPalette.cylinder(boughs, &"pine_leaf_light", 0.0, 0.07, 0.34, Vector3(0.0, 6.02, 0.0), Vector3.ZERO, 6)
	return root


# --- Oak: broad gnarled trunk with rounded multi-lobe crown ------------------

static func _build_tree_oak() -> Node3D:
	var root := CharacterModelFactory._new_root("OakTreeResourceModel")
	# Massive gnarled trunk: flared roots, knot bumps and two twisted boughs.
	PlaceholderPalette.cylinder(root, &"bark", 0.23, 0.32, 2.30, Vector3(0.0, 1.15, 0.0), Vector3.ZERO, 9)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.02, 0.33, 0.20, Vector3(0.0, 0.10, 0.0), Vector3.ZERO, 9)
	for root_i: int in range(4):
		var angle: float = 45.0 + 90.0 * float(root_i)
		var dir := Vector3(cos(deg_to_rad(angle)), 0.0, sin(deg_to_rad(angle)))
		PlaceholderPalette.prism(root, &"bark", Vector3(0.26, 0.42, 0.30), dir * 0.30 + Vector3(0.0, 0.16, 0.0), Vector3(0.0, -angle + 90.0, 0.0), 0.5, "RootFlare")
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.22, 0.08), dir * 0.44 + Vector3(0.0, 0.08, 0.0), Vector3(0.0, -angle + 90.0, 0.0))
	PlaceholderPalette.sphere(root, &"wood_dark", 0.12, 0.22, Vector3(0.24, 1.20, 0.12), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"bark", 0.10, 0.18, Vector3(-0.24, 1.62, -0.08), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(root, &"bark", 0.09, 0.15, 1.40, Vector3(-0.42, 2.72, 0.0), Vector3(0.0, 0.0, 34.0), 7)
	PlaceholderPalette.cylinder(root, &"bark", 0.08, 0.14, 1.30, Vector3(0.40, 2.74, 0.04), Vector3(0.0, 0.0, -32.0), 7)
	_add_axe_notch(root, 0.95, 0.29, -1.0)
	_add_chips(root, "Chips", Vector3.ZERO, [Vector3(0.44, 0.02, 0.46), Vector3(0.56, 0.02, 0.34), Vector3(-0.42, 0.02, 0.44)])
	# Wide rounded crown: dark core lobes, mid-green body chunks, lit upper caps.
	var crown := PlaceholderPalette.group(root, "Crown", Vector3.ZERO)
	var lobes: Array = [
		[-0.36, 3.42, 0.14, 0.44, 0.82, &"oak_leaf"],
		[0.36, 3.40, 0.14, 0.44, 0.82, &"oak_leaf"],
		[0.10, 3.32, -0.34, 0.44, 0.80, &"oak_leaf_dark"],
		[-0.30, 3.30, -0.30, 0.38, 0.72, &"oak_leaf_dark"],
		[0.04, 3.30, 0.36, 0.44, 0.82, &"oak_leaf"],
		[0.00, 3.92, 0.04, 0.56, 1.02, &"oak_leaf"],
		[-0.40, 4.18, 0.14, 0.36, 0.72, &"oak_leaf_light"],
		[0.40, 4.10, -0.06, 0.36, 0.72, &"oak_leaf"],
		[0.06, 4.72, 0.02, 0.44, 0.88, &"oak_leaf_light"],
	]
	for lobe: Array in lobes:
		PlaceholderPalette.sphere(crown, lobe[5], float(lobe[3]), float(lobe[4]), Vector3(float(lobe[0]), float(lobe[1]), float(lobe[2])), Vector3.ZERO, 9, 4)
	for cap: Array in [[-0.26, 4.56, 0.24, 0.28, 0.48, &"oak_leaf_light"], [0.30, 4.46, 0.22, 0.26, 0.44, &"oak_leaf_light"], [-0.48, 3.78, 0.34, 0.22, 0.40, &"oak_leaf_light"], [0.50, 3.68, 0.26, 0.22, 0.40, &"oak_leaf"], [-0.10, 5.02, -0.04, 0.24, 0.42, &"oak_leaf_light"]]:
		PlaceholderPalette.sphere(crown, cap[5], float(cap[3]), float(cap[4]), Vector3(float(cap[0]), float(cap[1]), float(cap[2])), Vector3.ZERO, 8, 3)
	# Hanging acorns and leaf clusters under the crown rim.
	for acorn: Vector3 in [Vector3(-0.58, 3.0, 0.34), Vector3(0.20, 2.98, 0.58), Vector3(0.60, 3.06, -0.22)]:
		PlaceholderPalette.sphere(crown, &"wood_light", 0.055, 0.12, acorn, Vector3.ZERO, 6, 3)
		PlaceholderPalette.cylinder(crown, &"wood_dark", 0.065, 0.045, 0.05, acorn + Vector3(0.0, 0.055, 0.0), Vector3.ZERO, 6)
	return root


# --- Birch: slender pale trunk, dark flecks, airy light canopy ---------------

static func _build_tree_birch() -> Node3D:
	var root := CharacterModelFactory._new_root("BirchTreeResourceModel")
	# Slender white-barked trunk in two gently tapered lengths.
	PlaceholderPalette.cylinder(root, &"birch_bark", 0.105, 0.155, 3.10, Vector3(0.0, 1.55, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"birch_bark", 0.055, 0.105, 1.90, Vector3(0.04, 3.55, -0.02), Vector3(0.0, 0.0, -2.0), 7)
	for root_i: int in range(3):
		var angle: float = 60.0 + 120.0 * float(root_i)
		var dir := Vector3(cos(deg_to_rad(angle)), 0.0, sin(deg_to_rad(angle)))
		PlaceholderPalette.prism(root, &"birch_bark", Vector3(0.13, 0.24, 0.16), dir * 0.14 + Vector3(0.0, 0.10, 0.0), Vector3(0.0, -angle + 90.0, 0.0), 0.5, "RootFlare")
	# Dark birch bark flecks and lenticels wrapping the trunk.
	var fleck_data: Array = [
		[0.0, 0.36, 0.98, 0.13, -16.0], [0.0, 1.24, 0.88, 0.10, 22.0], [0.0, 1.72, 1.06, 0.12, -12.0],
		[0.0, 2.24, 0.84, 0.10, 18.0], [0.0, 2.82, 0.94, 0.11, -20.0], [0.0, 3.26, 0.72, 0.09, 12.0],
		[0.0, 3.74, 0.58, 0.09, -10.0], [-0.10, 1.05, 0.30, 0.16, 80.0], [0.12, 2.50, 0.26, 0.14, 84.0],
	]
	for fleck: Array in fleck_data:
		var fleck_y: float = float(fleck[1])
		var r_at_y: float = lerpf(0.155, 0.105, clampf(fleck_y / 3.10, 0.0, 1.0)) if fleck_y <= 3.10 else 0.09
		var fleck_angle: float = float(fleck[4])
		var fdir := Vector3(sin(deg_to_rad(fleck_angle)), 0.0, cos(deg_to_rad(fleck_angle)))
		PlaceholderPalette.box(root, &"birch_bark_dark", Vector3(float(fleck[3]), float(fleck[2]), 0.035), fdir * (r_at_y + 0.005) + Vector3(float(fleck[0]), fleck_y, 0.0), Vector3(0.0, fleck_angle, 0.0))
	# Thin upward branches reaching into the airy crown.
	PlaceholderPalette.cylinder(root, &"birch_bark_dark", 0.035, 0.07, 1.20, Vector3(-0.20, 3.82, 0.06), Vector3(0.0, 0.0, 30.0), 6)
	PlaceholderPalette.cylinder(root, &"birch_bark_dark", 0.03, 0.065, 1.10, Vector3(0.20, 3.70, -0.06), Vector3(0.0, 0.0, -32.0), 6)
	PlaceholderPalette.cylinder(root, &"birch_bark", 0.025, 0.05, 0.86, Vector3(0.0, 3.56, 0.20), Vector3(-34.0, 0.0, 0.0), 6)
	_add_axe_notch(root, 0.82, 0.145, -1.0)
	_add_chips(root, "Chips", Vector3.ZERO, [Vector3(0.24, 0.02, 0.26), Vector3(0.34, 0.02, 0.14), Vector3(-0.22, 0.02, 0.24)])
	# Airy light-green canopy clusters with bright sunlit tips.
	var crown := PlaceholderPalette.group(root, "Canopy", Vector3.ZERO)
	var clusters: Array = [
		[0.02, 4.56, 0.0, 0.34, 0.88, &"birch_leaf"], [-0.28, 4.22, 0.10, 0.26, 0.62, &"birch_leaf"],
		[0.28, 4.12, -0.08, 0.27, 0.64, &"birch_leaf_light"], [0.05, 3.86, 0.28, 0.26, 0.58, &"birch_leaf"],
		[-0.12, 3.66, -0.30, 0.25, 0.56, &"birch_leaf_light"], [0.30, 3.50, 0.12, 0.22, 0.50, &"birch_leaf"],
		[-0.30, 3.42, -0.12, 0.22, 0.48, &"birch_leaf_light"], [0.02, 3.22, 0.06, 0.24, 0.52, &"birch_leaf"],
	]
	for cluster: Array in clusters:
		PlaceholderPalette.sphere(crown, cluster[5], float(cluster[3]), float(cluster[4]), Vector3(float(cluster[0]), float(cluster[1]), float(cluster[2])), Vector3.ZERO, 8, 3)
	for tip: Array in [[-0.08, 4.92, 0.04, 0.16, 0.34, &"birch_leaf_light"], [0.30, 4.42, 0.08, 0.15, 0.30, &"birch_leaf_light"], [-0.34, 4.36, -0.04, 0.14, 0.28, &"birch_leaf_light"], [0.10, 3.66, 0.40, 0.14, 0.28, &"birch_leaf_light"]]:
		PlaceholderPalette.sphere(crown, tip[5], float(tip[3]), float(tip[4]), Vector3(float(tip[0]), float(tip[1]), float(tip[2])), Vector3.ZERO, 7, 3)
	return root


# --- Maple: autumn crown of orange, red and gold chunks ---------------------

static func _build_tree_maple() -> Node3D:
	var root := CharacterModelFactory._new_root("MapleTreeResourceModel")
	PlaceholderPalette.cylinder(root, &"bark", 0.19, 0.27, 2.40, Vector3(0.0, 1.20, 0.0), Vector3.ZERO, 8)
	for root_i: int in range(4):
		var angle: float = 45.0 + 90.0 * float(root_i)
		var dir := Vector3(cos(deg_to_rad(angle)), 0.0, sin(deg_to_rad(angle)))
		PlaceholderPalette.prism(root, &"bark", Vector3(0.20, 0.34, 0.24), dir * 0.24 + Vector3(0.0, 0.14, 0.0), Vector3(0.0, -angle + 90.0, 0.0), 0.5, "RootFlare")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.42, 0.05), Vector3(0.10, 1.35, 0.255), Vector3(0.0, -14.0, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.06, 0.36, 0.05), Vector3(-0.12, 1.80, -0.245), Vector3(0.0, 168.0, 0.0))
	PlaceholderPalette.cylinder(root, &"bark", 0.07, 0.13, 1.10, Vector3(-0.30, 2.82, 0.02), Vector3(0.0, 0.0, 30.0), 6)
	PlaceholderPalette.cylinder(root, &"bark", 0.07, 0.12, 1.05, Vector3(0.28, 2.84, -0.02), Vector3(0.0, 0.0, -28.0), 6)
	_add_axe_notch(root, 0.90, 0.25, -1.0)
	_add_chips(root, "Chips", Vector3.ZERO, [Vector3(0.38, 0.02, 0.38), Vector3(0.46, 0.02, 0.24), Vector3(-0.36, 0.02, 0.34)])
	# Autumn crown: deep red core, orange body, gold and red upper chunks.
	var crown := PlaceholderPalette.group(root, "AutumnCrown", Vector3.ZERO)
	var chunks: Array = [
		[0.00, 3.55, -0.18, 0.50, 0.90, &"maple_red"],
		[-0.33, 3.42, 0.14, 0.45, 0.82, &"maple_orange"],
		[0.33, 3.40, 0.16, 0.45, 0.82, &"maple_orange"],
		[0.02, 3.30, 0.32, 0.43, 0.78, &"maple_orange"],
		[-0.28, 3.96, 0.16, 0.38, 0.70, &"maple_red"],
		[0.30, 3.92, 0.04, 0.38, 0.70, &"maple_gold"],
		[-0.08, 4.08, -0.30, 0.36, 0.66, &"maple_orange"],
		[0.02, 4.88, 0.00, 0.40, 0.84, &"maple_gold"],
		[-0.42, 3.42, 0.38, 0.24, 0.44, &"maple_red"],
		[0.34, 4.44, 0.20, 0.26, 0.48, &"maple_orange"],
		[-0.26, 4.46, -0.14, 0.24, 0.44, &"maple_gold"],
	]
	for chunk: Array in chunks:
		PlaceholderPalette.sphere(crown, chunk[5], float(chunk[3]), float(chunk[4]), Vector3(float(chunk[0]), float(chunk[1]), float(chunk[2])), Vector3.ZERO, 8, 4)
	# Fallen autumn leaves around the roots: kept on the root (not the widened
	# crown group) so the ground footprint stays inside the tree's 1x1 tile.
	for leaf: Array in [[0.34, 0.03, 0.44, &"maple_orange"], [-0.38, 0.03, 0.34, &"maple_red"], [0.10, 0.03, 0.52, &"maple_gold"], [-0.22, 0.03, -0.44, &"maple_orange"]]:
		PlaceholderPalette.prism(root, leaf[3], Vector3(0.14, 0.09, 0.035), Vector3(float(leaf[0]), float(leaf[1]), float(leaf[2])), Vector3(90.0, 0.0, 30.0))
	return root


# --- Stump: low felled trunk with growth rings and chips ---------------------

static func _build_stump() -> Node3D:
	var root := CharacterModelFactory._new_root("StumpResourceModel")
	# Flared roots and squat bark trunk.
	for root_i: int in range(4):
		var angle: float = 45.0 + 90.0 * float(root_i)
		var dir := Vector3(cos(deg_to_rad(angle)), 0.0, sin(deg_to_rad(angle)))
		PlaceholderPalette.prism(root, &"bark", Vector3(0.17, 0.26, 0.20), dir * 0.17 + Vector3(0.0, 0.10, 0.0), Vector3(0.0, -angle + 90.0, 0.0), 0.5, "RootFlare")
	PlaceholderPalette.cylinder(root, &"bark", 0.27, 0.33, 0.44, Vector3(0.0, 0.22, 0.0), Vector3.ZERO, 10)
	# Pale cut surface with concentric growth rings and a heartwood pith.
	PlaceholderPalette.cylinder(root, &"cut_wood", 0.265, 0.29, 0.07, Vector3(0.0, 0.465, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.torus(root, &"ring_wood", 0.07, 0.10, Vector3(0.0, 0.502, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.torus(root, &"log_end", 0.16, 0.19, Vector3(0.0, 0.502, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.torus(root, &"wood_light", 0.215, 0.24, Vector3(0.0, 0.502, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.045, 0.025, Vector3(0.0, 0.505, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.032, 0.022, 0.25), Vector3(0.07, 0.506, 0.07), Vector3(0.0, 38.0, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.028, 0.022, 0.14), Vector3(-0.12, 0.506, -0.04), Vector3(0.0, -52.0, 0.0))
	# Bark ridges and moss patches on the shaded base.
	for ridge_i: int in range(4):
		var ridge_angle: float = 20.0 + 90.0 * float(ridge_i)
		var rdir := Vector3(sin(deg_to_rad(ridge_angle)), 0.0, cos(deg_to_rad(ridge_angle)))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.075, 0.30, 0.05), rdir * 0.30 + Vector3(0.0, 0.22, 0.0), Vector3(0.0, ridge_angle, 0.0))
	PlaceholderPalette.sphere(root, &"moss", 0.08, 0.10, Vector3(0.20, 0.05, 0.17), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"moss", 0.075, 0.095, Vector3(-0.20, 0.05, -0.18), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"bark", Vector3(0.11, 0.16, 0.10), Vector3(0.21, 0.16, -0.13), Vector3(0.0, 24.0, 8.0))
	# Felling cut scar on the front with pale exposed timber.
	var cut := PlaceholderPalette.group(root, "CutScar", Vector3(0.05, 0.24, 0.265))
	PlaceholderPalette.box(cut, &"wood_dark", Vector3(0.20, 0.22, 0.09), Vector3.ZERO, Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(cut, &"cut_wood", Vector3(0.19, 0.09, 0.055), Vector3(0.0, 0.075, 0.035), Vector3(22.0, 0.0, 0.0))
	PlaceholderPalette.box(cut, &"cut_wood", Vector3(0.17, 0.085, 0.055), Vector3(0.0, -0.06, 0.04), Vector3(-26.0, 0.0, 0.0))
	# Scattered wood chips and splinters.
	_add_chips(root, "Chips", Vector3.ZERO, [Vector3(0.20, 0.02, 0.14), Vector3(0.23, 0.02, 0.02), Vector3(-0.22, 0.02, 0.09), Vector3(0.02, 0.02, -0.24), Vector3(-0.04, 0.02, 0.24)])
	return root
