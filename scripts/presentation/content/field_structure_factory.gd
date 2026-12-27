class_name FieldStructureFactory
extends RefCounted
## Primitive-only low-poly model for the worker-tended Field (`building.field`).
##
## Layout: an open tilled soil bed with four raised furrow rows (golden wheat
## rows under the `FieldCrops` group, hidden stubble/seedlings under
## `FieldStubble`), a low split-rail fence with a front gate gap, a scarecrow
## with straw hat and team pennant, a 3.05 m team-blue gate banner, a water
## barrel with bucket, seed sacks and a leaning hoe. Grounded at y = 0,
## centered, front facing +Z, bounds 3.18 x 3.11 x 2.63 m (W x H x D), 141
## meshes, kept inside the 3.0 x 2.6 footprint plus 0.25 m and the 2.8-7.6 m
## building height / 5..145 mesh bands used by the model tests.
##
## `FieldCrops` / `FieldStubble` node names and default visibility are the
## runtime contract used by BuildingEntity.apply_field_visual().

const CROP_TOP_Y: float = 0.22
const WHEAT_COLUMNS: Array[float] = [-1.04, -0.675, -0.31, 0.055, 0.42]
const FURROW_ROWS: Array[float] = [-0.72, -0.24, 0.24, 0.72]
const FENCE_X_MIN: float = -1.55
const FENCE_X_MAX: float = 1.45
const FENCE_Z: float = 1.28
const GATE_HALF_WIDTH: float = 0.42


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "FieldStructureModel"
	_add_soil_bed(root)
	_add_crops(root)
	_add_stubble(root)
	_add_fence(root)
	_add_scarecrow(root)
	_add_barrel_and_bucket(root)
	_add_seed_sacks(root)
	_add_hoe(root)
	_add_gate_pennant(root)
	return root


static func _add_soil_bed(root: Node3D) -> void:
	var bed := PlaceholderPalette.group(root, "SoilBed")
	PlaceholderPalette.box(bed, &"bark", Vector3(1.86, 0.12, 2.10), Vector3(-0.375, 0.06, 0.0), Vector3.ZERO, "TilledSoil")
	PlaceholderPalette.box(bed, &"leather_dark", Vector3(1.94, 0.05, 0.12), Vector3(-0.375, 0.025, 1.10), Vector3.ZERO, "BedEdge")
	PlaceholderPalette.box(bed, &"leather_dark", Vector3(1.94, 0.05, 0.12), Vector3(-0.375, 0.025, -1.10), Vector3.ZERO, "BedEdge")
	for row_z: float in FURROW_ROWS:
		PlaceholderPalette.box(
			bed, &"leather_dark", Vector3(1.68, 0.10, 0.22),
			Vector3(-0.375, CROP_TOP_Y - 0.05, row_z), Vector3.ZERO, "Furrow"
		)


static func _add_crops(root: Node3D) -> void:
	var crops := PlaceholderPalette.group(root, "FieldCrops")
	for row_z: float in FURROW_ROWS:
		for column_x: float in WHEAT_COLUMNS:
			_add_wheat_stalk(crops, Vector3(column_x, CROP_TOP_Y, row_z))


static func _add_wheat_stalk(parent: Node3D, base: Vector3) -> void:
	PlaceholderPalette.cylinder(
		parent, &"hay", 0.022, 0.038, 0.46, base + Vector3(0.0, 0.23, 0.0), Vector3.ZERO, 5, "Stalk"
	)
	PlaceholderPalette.sphere(
		parent, &"gold", 0.055, 0.19, base + Vector3(0.0, 0.55, 0.0), Vector3(0.0, 0.0, 8.0), 5, 3, "GrainHead"
	)


static func _add_stubble(root: Node3D) -> void:
	var stubble := PlaceholderPalette.group(root, "FieldStubble")
	stubble.visible = false
	for row_index: int in range(FURROW_ROWS.size()):
		var row_z: float = FURROW_ROWS[row_index]
		for column_index: int in range(WHEAT_COLUMNS.size()):
			var column_x: float = WHEAT_COLUMNS[column_index]
			var base := Vector3(column_x, CROP_TOP_Y, row_z)
			PlaceholderPalette.cylinder(
				stubble, &"thatch", 0.03, 0.05, 0.11, base + Vector3(0.0, 0.055, 0.0), Vector3.ZERO, 5, "Stubble"
			)
			if (row_index + column_index) % 2 == 0 and row_index % 2 == 0:
				PlaceholderPalette.box(
					stubble, &"forest_light", Vector3(0.07, 0.10, 0.07),
					base + Vector3(0.03, 0.14, 0.04), Vector3(0.0, 18.0 * float(row_index), 12.0), "Seedling"
				)


static func _add_fence(root: Node3D) -> void:
	var fence := PlaceholderPalette.group(root, "SplitRailFence")
	var post_positions: Array[Vector2] = [
		Vector2(FENCE_X_MIN, -FENCE_Z), Vector2(-0.05, -FENCE_Z),
		Vector2(FENCE_X_MAX, -FENCE_Z),
		Vector2(FENCE_X_MIN, 0.0), Vector2(FENCE_X_MAX, 0.0),
		Vector2(FENCE_X_MIN, FENCE_Z), Vector2(FENCE_X_MAX, FENCE_Z),
	]
	for post: Vector2 in post_positions:
		_add_fence_post(fence, Vector3(post.x, 0.0, post.y), 0.60, false)
	for rail_y: float in [0.23, 0.42]:
		_add_rail_x(fence, rail_y, -FENCE_Z, FENCE_X_MIN, FENCE_X_MAX)
		_add_rail_x(fence, rail_y, FENCE_Z, FENCE_X_MIN, -GATE_HALF_WIDTH)
		_add_rail_x(fence, rail_y, FENCE_Z, GATE_HALF_WIDTH, FENCE_X_MAX)
		_add_rail_z(fence, rail_y, FENCE_X_MIN, -FENCE_Z, FENCE_Z)
		_add_rail_z(fence, rail_y, FENCE_X_MAX, -FENCE_Z, FENCE_Z)
	# Taller capped gate posts frame the front opening.
	_add_fence_post(fence, Vector3(-GATE_HALF_WIDTH, 0.0, FENCE_Z), 0.76, true)
	_add_fence_post(fence, Vector3(GATE_HALF_WIDTH, 0.0, FENCE_Z), 0.76, true)


static func _add_fence_post(parent: Node3D, base: Vector3, height: float, capped: bool) -> void:
	PlaceholderPalette.box(
		parent, &"wood", Vector3(0.10, height, 0.10), base + Vector3(0.0, height * 0.5, 0.0),
		Vector3.ZERO, "FencePost"
	)
	if capped:
		PlaceholderPalette.box(
			parent, &"wood_dark", Vector3(0.15, 0.06, 0.15), base + Vector3(0.0, height + 0.03, 0.0),
			Vector3.ZERO, "PostCap"
		)
		PlaceholderPalette.sphere(
			parent, &"gold_bright", 0.05, 0.09, base + Vector3(0.0, height + 0.10, 0.0),
			Vector3.ZERO, 6, 2, "PostFinial"
		)


static func _add_rail_x(parent: Node3D, y: float, z: float, from_x: float, to_x: float) -> void:
	var length: float = absf(to_x - from_x)
	if length <= 0.01:
		return
	PlaceholderPalette.box(
		parent, &"plank", Vector3(length, 0.065, 0.05),
		Vector3((from_x + to_x) * 0.5, y, z), Vector3.ZERO, "Rail"
	)


static func _add_rail_z(parent: Node3D, y: float, x: float, from_z: float, to_z: float) -> void:
	var length: float = absf(to_z - from_z)
	if length <= 0.01:
		return
	PlaceholderPalette.box(
		parent, &"plank", Vector3(0.05, 0.065, length),
		Vector3(x, y, (from_z + to_z) * 0.5), Vector3.ZERO, "Rail"
	)


static func _add_scarecrow(root: Node3D) -> void:
	var crow := PlaceholderPalette.group(root, "Scarecrow", Vector3(-1.05, 0.0, -0.92), Vector3(0.0, 10.0, 0.0))
	# Post, crossbar and straw-stuffed arms.
	PlaceholderPalette.box(crow, &"wood_dark", Vector3(0.085, 1.48, 0.085), Vector3(0.0, 0.74, 0.0), Vector3.ZERO, "Post")
	PlaceholderPalette.box(crow, &"wood", Vector3(0.86, 0.07, 0.07), Vector3(0.0, 1.18, 0.0), Vector3.ZERO, "Crossbar")
	PlaceholderPalette.box(crow, &"team_blue_dark", Vector3(0.28, 0.16, 0.13), Vector3(-0.33, 1.18, 0.0), Vector3.ZERO, "Sleeve")
	PlaceholderPalette.box(crow, &"team_blue_dark", Vector3(0.28, 0.16, 0.13), Vector3(0.33, 1.18, 0.0), Vector3.ZERO, "Sleeve")
	PlaceholderPalette.sphere(crow, &"hay", 0.085, 0.18, Vector3(-0.50, 1.18, 0.0), Vector3.ZERO, 6, 3, "StrawHand")
	PlaceholderPalette.sphere(crow, &"hay", 0.085, 0.18, Vector3(0.50, 1.18, 0.0), Vector3.ZERO, 6, 3, "StrawHand")
	# Team-blue patched tunic and rope belt.
	PlaceholderPalette.box(crow, &"team_blue", Vector3(0.44, 0.50, 0.20), Vector3(0.0, 0.92, 0.0), Vector3.ZERO, "Tunic")
	PlaceholderPalette.box(crow, &"team_blue_light", Vector3(0.15, 0.15, 0.035), Vector3(0.08, 0.98, 0.11), Vector3(0.0, 0.0, 45.0), "Patch")
	PlaceholderPalette.box(crow, &"rope", Vector3(0.48, 0.055, 0.23), Vector3(0.0, 0.70, 0.0), Vector3.ZERO, "Belt")
	# Burlap sack head with stitched eyes and a wide straw hat.
	PlaceholderPalette.sphere(crow, &"canvas", 0.16, 0.32, Vector3(0.0, 1.38, 0.0), Vector3.ZERO, 7, 3, "Head")
	PlaceholderPalette.box(crow, &"soot", Vector3(0.045, 0.05, 0.03), Vector3(-0.06, 1.41, 0.15), Vector3.ZERO, "Eye")
	PlaceholderPalette.box(crow, &"soot", Vector3(0.045, 0.05, 0.03), Vector3(0.06, 1.41, 0.15), Vector3.ZERO, "Eye")
	PlaceholderPalette.box(crow, &"soot", Vector3(0.13, 0.03, 0.03), Vector3(0.0, 1.32, 0.15), Vector3.ZERO, "Mouth")
	PlaceholderPalette.cylinder(crow, &"thatch", 0.27, 0.28, 0.06, Vector3(0.0, 1.545, 0.0), Vector3(0.0, 0.0, 6.0), 9, "HatBrim")
	PlaceholderPalette.cylinder(crow, &"thatch", 0.03, 0.17, 0.26, Vector3(0.01, 1.70, 0.0), Vector3(0.0, 0.0, 6.0), 8, "HatCrown")
	PlaceholderPalette.cylinder(crow, &"team_blue", 0.165, 0.172, 0.055, Vector3(0.0, 1.60, 0.0), Vector3(0.0, 0.0, 6.0), 8, "HatBand")
	PlaceholderPalette.sphere(crow, &"gold_bright", 0.04, 0.07, Vector3(0.10, 1.62, 0.13), Vector3.ZERO, 5, 2, "HatBadge")
	# Team pennant on a short staff fixed to the scarecrow's arm.
	PlaceholderPalette.box(crow, &"wood_light", Vector3(0.045, 0.95, 0.045), Vector3(0.30, 1.35, 0.06), Vector3.ZERO, "PennantPole")
	PlaceholderPalette.sphere(crow, &"gold_bright", 0.045, 0.08, Vector3(0.30, 1.85, 0.06), Vector3.ZERO, 5, 2, "PennantFinial")
	PlaceholderPalette.prism(
		crow, &"team_blue", Vector3(0.44, 0.24, 0.035), Vector3(0.53, 1.68, 0.06),
		Vector3(0.0, 0.0, -90.0), 0.0, "Pennant"
	)
	PlaceholderPalette.box(crow, &"gold", Vector3(0.06, 0.26, 0.045), Vector3(0.325, 1.68, 0.06), Vector3.ZERO, "PennantTrim")


static func _add_barrel_and_bucket(root: Node3D) -> void:
	var barrel := PlaceholderPalette.group(root, "WaterBarrel", Vector3(1.06, 0.0, -0.62))
	PlaceholderPalette.cylinder(barrel, &"plank", 0.21, 0.19, 0.48, Vector3(0.0, 0.24, 0.0), Vector3.ZERO, 10, "Staves")
	PlaceholderPalette.torus(barrel, &"iron_dark", 0.195, 0.225, Vector3(0.0, 0.10, 0.0), Vector3.ZERO, 10, 4, "Band")
	PlaceholderPalette.torus(barrel, &"iron_dark", 0.195, 0.225, Vector3(0.0, 0.38, 0.0), Vector3.ZERO, 10, 4, "Band")
	PlaceholderPalette.cylinder(barrel, &"water_blue", 0.18, 0.18, 0.04, Vector3(0.0, 0.485, 0.0), Vector3.ZERO, 10, "Water")
	PlaceholderPalette.box(barrel, &"wood_dark", Vector3(0.05, 0.05, 0.42), Vector3(0.0, 0.52, 0.0), Vector3(0.0, 0.0, 0.0), "LidBar")
	var bucket := PlaceholderPalette.group(root, "WellBucket", Vector3(1.30, 0.0, -0.24), Vector3(0.0, 22.0, 8.0))
	PlaceholderPalette.cylinder(bucket, &"wood_light", 0.105, 0.085, 0.17, Vector3(0.0, 0.09, 0.0), Vector3.ZERO, 8, "BucketBody")
	PlaceholderPalette.torus(bucket, &"iron_dark", 0.10, 0.112, Vector3(0.0, 0.135, 0.0), Vector3.ZERO, 8, 4, "BucketBand")
	PlaceholderPalette.torus(bucket, &"rope", 0.09, 0.108, Vector3(0.0, 0.21, 0.0), Vector3(90.0, 0.0, 0.0), 8, 4, "BucketHandle")


static func _add_seed_sacks(root: Node3D) -> void:
	var sacks := PlaceholderPalette.group(root, "SeedSacks", Vector3(1.08, 0.0, 0.46))
	PlaceholderPalette.sphere(sacks, &"canvas", 0.18, 0.36, Vector3(0.0, 0.18, 0.0), Vector3(0.0, 15.0, 0.0), 7, 3, "Sack")
	PlaceholderPalette.cylinder(sacks, &"rope", 0.05, 0.075, 0.07, Vector3(0.0, 0.36, 0.0), Vector3.ZERO, 6, "SackTie")
	PlaceholderPalette.sphere(sacks, &"canvas_dark", 0.145, 0.29, Vector3(0.17, 0.145, 0.22), Vector3(0.0, -20.0, 0.0), 7, 3, "Sack")
	PlaceholderPalette.sphere(sacks, &"gold", 0.055, 0.07, Vector3(-0.20, 0.035, 0.13), Vector3.ZERO, 6, 2, "SpilledGrain")
	PlaceholderPalette.sphere(sacks, &"gold", 0.04, 0.055, Vector3(-0.27, 0.028, 0.05), Vector3.ZERO, 5, 2, "SpilledGrain")


static func _add_hoe(root: Node3D) -> void:
	var hoe := PlaceholderPalette.group(root, "LeaningHoe", Vector3(1.36, 0.58, 0.04), Vector3(0.0, 0.0, -17.0))
	PlaceholderPalette.box(hoe, &"wood_light", Vector3(0.05, 1.14, 0.05), Vector3.ZERO, Vector3.ZERO, "Handle")
	PlaceholderPalette.box(hoe, &"steel", Vector3(0.24, 0.06, 0.05), Vector3(-0.10, -0.55, 0.0), Vector3(0.0, 0.0, -12.0), "Blade")
	PlaceholderPalette.box(hoe, &"iron_dark", Vector3(0.07, 0.09, 0.07), Vector3(0.0, -0.53, 0.0), Vector3.ZERO, "Socket")


static func _add_gate_pennant(root: Node3D) -> void:
	# Tall team-blue gate banner on the right gate post, visible from the front.
	# The 3.05 m pole gives the Field a readable skyline silhouette at RTS zoom
	# (other buildings are at least 2.8 m tall).
	var gate := PlaceholderPalette.group(root, "GateBanner", Vector3(GATE_HALF_WIDTH, 0.0, FENCE_Z))
	PlaceholderPalette.box(gate, &"wood_light", Vector3(0.065, 2.95, 0.065), Vector3(0.0, 1.475, 0.0), Vector3.ZERO, "BannerPole")
	PlaceholderPalette.sphere(gate, &"gold_bright", 0.065, 0.12, Vector3(0.0, 3.02, 0.0), Vector3.ZERO, 6, 2, "BannerFinial")
	PlaceholderPalette.box(gate, &"wood_dark", Vector3(0.52, 0.045, 0.045), Vector3(0.21, 2.80, 0.0), Vector3.ZERO, "BannerCrossbar")
	PlaceholderPalette.box(gate, &"team_blue", Vector3(0.40, 0.66, 0.035), Vector3(0.22, 2.42, 0.0), Vector3.ZERO, "BannerCloth")
	PlaceholderPalette.box(gate, &"team_blue_light", Vector3(0.15, 0.15, 0.045), Vector3(0.22, 2.44, 0.0), Vector3(0.0, 0.0, 45.0), "BannerEmblem")
	PlaceholderPalette.box(gate, &"gold", Vector3(0.42, 0.045, 0.045), Vector3(0.22, 2.755, 0.0), Vector3.ZERO, "BannerTopTrim")
	PlaceholderPalette.box(gate, &"gold", Vector3(0.42, 0.045, 0.045), Vector3(0.22, 2.085, 0.0), Vector3.ZERO, "BannerBottomTrim")
	PlaceholderPalette.prism(
		gate, &"team_blue", Vector3(0.22, 0.16, 0.035), Vector3(0.22, 2.02, 0.0),
		Vector3(0.0, 0.0, 180.0), 0.0, "BannerTail"
	)
