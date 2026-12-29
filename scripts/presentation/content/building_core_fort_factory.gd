class_name BuildingCoreFortFactory
extends RefCounted
## Core fortification models: watchtower, guard tower, ballista tower and the
## three wall tiers. Primitive-only, grounded at y=0, front facing +Z.
##
## Wooden palisade chunks stay 2.0 m authored width fitted into the 1.1 m tile
## (XZ scale 0.55). Stone-tier walls match the 2.2 m watchtower width: their
## 2.0 m authored chunks scale XZ by 1.10 (height preserved) so each segment
## fills 2.2 m edge-to-edge. Stone-tier gates span two wall segments (4.4 m):
## their source composes two wall chunks side-by-side around a central doorway
## and uses the same XZ fit, so details stay proportional (no horizontal
## stretch) and height/battlements/team trims match the wall tier.

## Authored 2.0 m wooden palisade -> 1.1 m tile cell (BuildGrid.TILE_SIZE / 2).
const WOODEN_WALL_FIT: float = BuildGrid.TILE_SIZE / 2.0
## Authored 2.0 m stone/reinforced chunk -> 2.2 m watchtower-width wall segment.
const STONE_WALL_FIT: float = 2.2 / 2.0
## The great wall source spans 2.12 m; this fits it into 2.2 m.
const GREAT_WALL_FIT: float = 2.2 / 2.12
## Backward-compatible aliases used by callers/tests.
const WALL_TILE_FIT: float = WOODEN_WALL_FIT
const GREAT_WALL_TILE_FIT: float = GREAT_WALL_FIT
## Authored great wall chunk width in source space (metres along local X).
const GREAT_WALL_SOURCE_WIDTH: float = 2.12
## Authored stone/reinforced wall chunk width in source space.
const STONE_WALL_SOURCE_WIDTH: float = 2.0


## Fits an authored wall/gate model into its footprint width (XZ scaled,
## height preserved). The returned root keeps the source model's name and
## wraps the geometry under a scaled "TileCellFit" pivot.
static func fit_tile_cell(model: Node3D, xz_scale: float = WALL_TILE_FIT) -> Node3D:
	if model == null:
		return null
	var wrapper := Node3D.new()
	wrapper.name = model.name
	var fit := Node3D.new()
	fit.name = "TileCellFit"
	fit.scale = Vector3(xz_scale, 1.0, xz_scale)
	wrapper.add_child(fit)
	model.name = "TileCellSource"
	fit.add_child(model)
	return wrapper


static func handles(key: StringName) -> bool:
	return key in [
		&"building.watchtower", &"building.guard_tower", &"building.ballista_tower",
		&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall",
		&"building.stone_gate", &"building.reinforced_gate", &"building.great_gate",
	]


static func build(key: StringName) -> Node3D:
	match key:
		&"building.watchtower":
			return build_watchtower()
		&"building.guard_tower":
			return build_guard_tower()
		&"building.ballista_tower":
			return build_ballista_tower()
		&"building.wooden_wall":
			return build_wooden_wall()
		&"building.stone_wall":
			return build_stone_wall()
		&"building.reinforced_wall":
			return build_reinforced_wall()
		&"building.stone_gate":
			return build_gate(&"stone_wall")
		&"building.reinforced_gate":
			return build_gate(&"reinforced_wall")
		&"building.great_gate":
			return build_gate(&"great_wall")
	return null


## Wide gate variant of a stone-tier wall: composes two wall chunks side by
## side (2 wall segments = 4.4 m) and frames a central double-leaf doorway with
## flanking stone posts and lintel in source space, then applies the same tier
## XZ fit as the wall so heights, battlements and team trims match exactly.
static func build_gate(wall_key: StringName) -> Node3D:
	if wall_key != &"stone_wall" and wall_key != &"reinforced_wall" and wall_key != &"great_wall":
		return null
	var great: bool = wall_key == &"great_wall"
	var chunk_half: float = GREAT_WALL_SOURCE_WIDTH * 0.5 if great else STONE_WALL_SOURCE_WIDTH * 0.5
	var source := BuildingCoreKit.new_root("GateSourceModel")
	for side: float in [-1.0, 1.0]:
		var chunk: Node3D
		if great:
			chunk = BuildingWave2ModelsC.build_great_wall()
		elif wall_key == &"reinforced_wall":
			chunk = _build_reinforced_wall_source()
		else:
			chunk = _build_stone_wall_source()
		chunk.name = "GateChunkLeft" if side < 0.0 else "GateChunkRight"
		chunk.position = Vector3(side * chunk_half, 0.0, 0.0)
		source.add_child(chunk)
	var post_material: StringName = &"stone"
	var trim_material: StringName = &"gold" if not great else &"iron_dark"
	var face_z: float = 0.44 if great else 0.86
	var gate_h: float = 1.72 if great else 1.86
	var doorway_w: float = 1.28
	# Dark recessed double door centered on the seam between the two chunks.
	PlaceholderPalette.box(source, &"wood_dark", Vector3(doorway_w, gate_h * 0.86, 0.12), Vector3(0.0, gate_h * 0.43, face_z))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(source, &"wood_light", Vector3(doorway_w * 0.44, gate_h * 0.78, 0.05), Vector3(side * doorway_w * 0.24, gate_h * 0.43, face_z + 0.065))
		PlaceholderPalette.box(source, &"iron_dark", Vector3(0.06, gate_h * 0.74, 0.05), Vector3(side * doorway_w * 0.46, gate_h * 0.43, face_z + 0.07))
		# Flanking stone posts and gilded/iron caps framing the portal.
		PlaceholderPalette.box(source, post_material, Vector3(0.22, gate_h + 0.04, 0.38), Vector3(side * (doorway_w * 0.5 + 0.13), (gate_h + 0.04) * 0.5, face_z - 0.04))
		PlaceholderPalette.box(source, trim_material, Vector3(0.27, 0.12, 0.42), Vector3(side * (doorway_w * 0.5 + 0.13), gate_h + 0.10, face_z - 0.04))
		PlaceholderPalette.box(source, &"iron_dark", Vector3(0.24, 0.10, 0.40), Vector3(side * (doorway_w * 0.5 + 0.13), gate_h * 0.54, face_z - 0.04))
		PlaceholderPalette.sphere(source, &"gold_bright", 0.055, 0.11, Vector3(side * 0.14, gate_h * 0.48, face_z + 0.11), Vector3.ZERO, 6, 2)
	# Heavy lintel spanning both posts; central iron portcullis teeth.
	PlaceholderPalette.box(source, post_material, Vector3(doorway_w + 0.52, 0.22, 0.42), Vector3(0.0, gate_h + 0.04, face_z - 0.04))
	PlaceholderPalette.box(source, trim_material, Vector3(doorway_w + 0.62, 0.08, 0.46), Vector3(0.0, gate_h + 0.19, face_z - 0.04))
	for tooth: int in range(4):
		var tx: float = -0.36 + 0.24 * float(tooth)
		PlaceholderPalette.prism(source, &"iron_dark", Vector3(0.08, 0.16, 0.08), Vector3(tx, gate_h + 0.02, face_z + 0.10), Vector3(PI, 0.0, 0.0))
	var fit_scale: float = GREAT_WALL_FIT if great else STONE_WALL_FIT
	var gate_root: Node3D = fit_tile_cell(source, fit_scale)
	gate_root.name = "GateBuildingModel"
	return gate_root


## Palisade segment fitted into one 1.1 m tile cell.
static func build_wooden_wall() -> Node3D:
	return fit_tile_cell(_build_wooden_wall_source(), WOODEN_WALL_FIT)

## Palisade source: two staggered rows of sharpened stakes on buttressed ground sills.
static func _build_wooden_wall_source() -> Node3D:
	var root := BuildingCoreKit.new_root("WoodenWallBuildingModel")
	for sx: float in [-0.62, 0.62]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.16, 0.14, 1.46), Vector3(sx, 0.07, 0.0))
		for sz: float in [-1.0, 1.0]:
			BuildingCoreKit.add_beam(root, &"wood", Vector3(sx, 0.14, sz * 0.60), Vector3(sx, 0.86, sz * 0.30), 0.11)
	# Front row stakes (5) and taller staggered back row (4).
	for i: int in range(5):
		var x: float = -0.72 + 0.36 * float(i)
		var h: float = 1.14 + 0.06 * float(i % 2)
		var mat: StringName = &"bark" if i % 2 == 0 else &"wood"
		PlaceholderPalette.cylinder(root, mat, 0.148, 0.162, h, Vector3(x, h * 0.5, 0.24), Vector3.ZERO, 7)
		PlaceholderPalette.cylinder(root, &"wood", 0.016, 0.148, 0.24, Vector3(x, h + 0.12, 0.24), Vector3.ZERO, 7)
		PlaceholderPalette.cylinder(root, &"log_end" if i % 2 == 0 else &"wood_light", 0.158, 0.158, 0.045, Vector3(x, h - 0.005, 0.24), Vector3.ZERO, 7)
	for i: int in range(4):
		var x: float = -0.66 + 0.44 * float(i)
		var h: float = 1.34 + 0.05 * float(i % 2)
		var mat2: StringName = &"wood" if i % 2 == 0 else &"bark"
		PlaceholderPalette.cylinder(root, mat2, 0.148, 0.162, h, Vector3(x, h * 0.5, -0.24), Vector3.ZERO, 7)
		PlaceholderPalette.cylinder(root, &"wood", 0.016, 0.148, 0.24, Vector3(x, h + 0.12, -0.24), Vector3.ZERO, 7)
		PlaceholderPalette.cylinder(root, &"log_end" if i % 2 == 0 else &"wood_light", 0.158, 0.158, 0.045, Vector3(x, h - 0.005, -0.24), Vector3.ZERO, 7)
	# Front and back rails lashed to the stakes.
	for rail_y: float in [0.40, 0.84]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(1.84, 0.10, 0.08), Vector3(0.0, rail_y, 0.43))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(1.72, 0.10, 0.08), Vector3(0.0, rail_y, -0.43))
		for lx: float in [-0.54, 0.0, 0.54]:
			PlaceholderPalette.box(root, &"rope", Vector3(0.09, 0.13, 0.10), Vector3(lx, rail_y, 0.435))
		for lx2: float in [-0.44, 0.44]:
			PlaceholderPalette.box(root, &"rope", Vector3(0.09, 0.13, 0.10), Vector3(lx2, rail_y, -0.435))
	for bx: float in [-0.80, 0.80]:
		BuildingCoreKit.add_beam(root, &"leather_dark", Vector3(bx - 0.20, 0.84, 0.475), Vector3(bx + 0.20, 0.40, 0.475), 0.065)
	# Side end posts mark tile joints; blue sword banner and moss finish the face.
	for side: float in [-0.92, 0.92]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 1.14, 0.13), Vector3(side, 0.57, 0.0))
		PlaceholderPalette.sphere(root, &"gold", 0.06, 0.11, Vector3(side, 1.17, 0.0), Vector3.ZERO, 6, 2)
	BuildingCoreKit.add_hanging_banner(root, Vector3(0.0, 1.14, 0.455), 0.42, 0.48, 0.0, &"sword")
	for tuft: Vector3 in [Vector3(0.86, 0.07, 0.34), Vector3(-0.82, 0.06, -0.36), Vector3(-0.30, 0.06, 0.40)]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.11, 0.16, tuft, Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"forest_dark", 0.08, 0.12, tuft + Vector3(0.09, 0.02, 0.03), Vector3.ZERO, 5, 2)
	return root

## Crenellated masonry segment fitted into a 2.2 m watchtower-width wall cell.
static func build_stone_wall() -> Node3D:
	return fit_tile_cell(_build_stone_wall_source(), STONE_WALL_FIT)

## Stone wall source: dark plinth, mid-grey wall, capped merlons, arrow slit and team shield.
static func _build_stone_wall_source() -> Node3D:
	var root := BuildingCoreKit.new_root("StoneWallBuildingModel")
	PlaceholderPalette.box(root, &"rock_dark", Vector3(1.92, 0.30, 1.86), Vector3(0.0, 0.15, 0.0))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.76, 1.06, 1.50), Vector3(0.0, 0.83, 0.0))
	# Corner quoins alternate dark, mid and a single pale capstone block.
	for side: float in [-1.0, 1.0]:
		for qy: float in [0.50, 0.84, 1.18]:
			var qmat: StringName = &"rock" if int(qy * 10.0) == 5 else (&"stone_light" if int(qy * 10.0) == 8 else &"stone_dark")
			PlaceholderPalette.box(root, qmat, Vector3(0.24, 0.28, 0.24), Vector3(side * 0.78, qy, 0.68))
			PlaceholderPalette.box(root, qmat, Vector3(0.24, 0.28, 0.24), Vector3(side * 0.78, qy, -0.68))
	# Lighter mortar courses and joints give masonry rhythm on the dark wall face.
	for mortar_y: float in [0.62, 1.02]:
		PlaceholderPalette.box(root, &"rock", Vector3(1.56, 0.035, 0.03), Vector3(0.0, mortar_y, 0.752))
		PlaceholderPalette.box(root, &"rock", Vector3(1.56, 0.035, 0.03), Vector3(0.0, mortar_y, -0.752))
	for joint_x: float in [-0.42, 0.40]:
		PlaceholderPalette.box(root, &"rock", Vector3(0.035, 0.38, 0.03), Vector3(joint_x, 0.82, 0.752))
		PlaceholderPalette.box(root, &"rock", Vector3(0.035, 0.38, 0.03), Vector3(joint_x + 0.02, 0.42, 0.752))
	# Dark cornice, gold string line and shadowed merlons with mid-grey caps.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.88, 0.16, 1.72), Vector3(0.0, 1.42, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(1.70, 0.04, 0.05), Vector3(0.0, 1.33, 0.868))
	for mx: float in [-0.62, 0.0, 0.62]:
		for mz: float in [-0.66, 0.66]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.44, 0.26, 0.28), Vector3(mx, 1.63, mz))
			PlaceholderPalette.box(root, &"rock", Vector3(0.50, 0.065, 0.32), Vector3(mx, 1.785, mz))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.28, 0.26, 0.46), Vector3(side * 0.78, 1.63, 0.0))
		PlaceholderPalette.box(root, &"rock", Vector3(0.32, 0.065, 0.50), Vector3(side * 0.78, 1.785, 0.0))
	# Arrow slit with dressed stone surround.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.13, 0.46, 0.07), Vector3(0.0, 0.94, 0.765))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.05, 0.34, 0.08), Vector3(0.0, 0.94, 0.768))
	PlaceholderPalette.box(root, &"rock", Vector3(0.30, 0.09, 0.09), Vector3(0.0, 1.22, 0.77))
	PlaceholderPalette.box(root, &"rock", Vector3(0.34, 0.09, 0.11), Vector3(0.0, 0.66, 0.77))
	# Team shield on the left, small gold-framed roundel right.
	BuildingCoreKit.add_shield(root, Vector3(-0.48, 0.82, 0.79), 0.21, 0.0, &"team_blue")
	PlaceholderPalette.cylinder(root, &"team_blue_dark", 0.13, 0.13, 0.06, Vector3(0.50, 0.84, 0.79), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(root, &"gold", 0.10, 0.155, Vector3(0.50, 0.84, 0.80), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.12, 0.12, 0.05), Vector3(0.50, 0.84, 0.815), Vector3(0.0, 0.0, 45.0))
	for vine: Vector3 in [Vector3(0.84, 0.28, 0.82), Vector3(-0.86, 0.26, -0.78), Vector3(-0.70, 1.47, 0.80)]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.11, 0.16, vine, Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"forest_dark", 0.08, 0.12, vine + Vector3(0.08, 0.03, 0.03), Vector3.ZERO, 5, 2)
	return root

## Heavy tier fitted into a 2.2 m watchtower-width wall cell.
static func build_reinforced_wall() -> Node3D:
	return fit_tile_cell(_build_reinforced_wall_source(), STONE_WALL_FIT)

## Reinforced wall source: iron-banded masonry, taller spiked merlons and twin bracket braziers.
static func _build_reinforced_wall_source() -> Node3D:
	var root := BuildingCoreKit.new_root("ReinforcedWallBuildingModel")
	PlaceholderPalette.box(root, &"rock_dark", Vector3(1.94, 0.34, 1.88), Vector3(0.0, 0.17, 0.0))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.80, 1.28, 1.54), Vector3(0.0, 0.98, 0.0))
	# Mid-grey corner piers with pale stone band, iron clamps and steel studs.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"rock", Vector3(0.34, 1.30, 0.34), Vector3(sx * 0.80, 0.98, sz * 0.66))
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.36, 0.20, 0.36), Vector3(sx * 0.80, 1.10, sz * 0.66))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.37, 0.16, 0.37), Vector3(sx * 0.80, 0.53, sz * 0.66))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.37, 0.16, 0.37), Vector3(sx * 0.80, 1.44, sz * 0.66))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.16, 1.10, 0.16), Vector3(sx * 0.88, 0.98, sz * 0.74))
			PlaceholderPalette.sphere(root, &"steel_light", 0.05, 0.10, Vector3(sx * 0.88, 1.42, sz * 0.74), Vector3.ZERO, 5, 2)
	# Iron bands wrapping the core with rivets.
	for band_y: float in [0.62, 1.30]:
		for sz: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(1.86, 0.13, 0.07), Vector3(0.0, band_y, sz * 0.80))
			for rx: float in [-0.56, -0.18, 0.18, 0.56]:
				PlaceholderPalette.sphere(root, &"steel_light", 0.045, 0.09, Vector3(rx, band_y, sz * 0.835), Vector3.ZERO, 5, 2)
		for sx: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.07, 0.13, 1.62), Vector3(sx * 0.92, band_y, 0.0))
			for rz: float in [-0.5, 0.0, 0.5]:
				PlaceholderPalette.sphere(root, &"steel_light", 0.045, 0.09, Vector3(sx * 0.955, band_y, rz), Vector3.ZERO, 5, 2)
	# Rock cornice slab, spiked mid-grey merlons with iron caps and steel points.
	PlaceholderPalette.box(root, &"rock", Vector3(1.90, 0.16, 1.74), Vector3(0.0, 1.70, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(1.74, 0.04, 0.05), Vector3(0.0, 1.62, 0.878))
	for mx: float in [-0.62, 0.0, 0.62]:
		for mz: float in [-0.66, 0.66]:
			PlaceholderPalette.box(root, &"rock_dark", Vector3(0.44, 0.24, 0.28), Vector3(mx, 1.90, mz))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.48, 0.06, 0.32), Vector3(mx, 2.02, mz))
			if absf(mx) > 0.3:
				PlaceholderPalette.prism(root, &"steel_light", Vector3(0.10, 0.11, 0.10), Vector3(mx, 2.085, mz))
	for sx: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"rock_dark", Vector3(0.28, 0.24, 0.46), Vector3(sx * 0.78, 1.90, 0.0))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.32, 0.06, 0.50), Vector3(sx * 0.78, 2.02, 0.0))
	# Lit arrow slit framed in mid-grey stone.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.15, 0.48, 0.07), Vector3(0.0, 0.96, 0.785))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.06, 0.36, 0.08), Vector3(0.0, 0.96, 0.79))
	PlaceholderPalette.box(root, &"rock", Vector3(0.32, 0.09, 0.10), Vector3(0.0, 1.25, 0.79))
	PlaceholderPalette.box(root, &"rock", Vector3(0.36, 0.09, 0.12), Vector3(0.0, 0.67, 0.79))
	# Team shields flanking the slit.
	for side: float in [-1.0, 1.0]:
		BuildingCoreKit.add_shield(root, Vector3(side * 0.50, 0.96, 0.83), 0.19, 0.0, &"team_blue", &"cross" if side > 0.0 else &"boss")
	# Twin tripod fire bowls standing guard at the front corners.
	BuildingCoreKit.add_fire_bowl(root, Vector3(-0.68, 0.0, 0.96), 0.82, true)
	BuildingCoreKit.add_fire_bowl(root, Vector3(0.68, 0.0, 0.96), 0.82, true)
	for vine: Vector3 in [Vector3(-0.90, 0.40, 0.74), Vector3(0.88, 1.50, -0.76), Vector3(0.66, 0.20, 0.84)]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.11, 0.16, vine, Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"forest_dark", 0.08, 0.12, vine + Vector3(0.06, 0.08, 0.04), Vector3.ZERO, 5, 2)
	return root

## Tier-1 watch post: square stone shaft, bracketed timber gallery, lit cabin, red gable roof and ladder.
static func build_watchtower() -> Node3D:
	var root := BuildingCoreKit.new_root("WatchtowerBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.10, 0.34, 2.10), Vector3(0.0, 0.17, 0.0))
	PlaceholderPalette.box(root, &"rock", Vector3(0.90, 0.14, 0.28), Vector3(0.0, 0.07, 1.17))
	PlaceholderPalette.box(root, &"rock", Vector3(1.66, 1.98, 1.66), Vector3(0.0, 1.33, 0.0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for qy: float in [0.74, 1.32, 1.90]:
				var qmat: StringName = &"stone_dark" if int(qy * 10.0) == 132 else (&"rock_dark" if int(qy * 10.0) == 74 else &"rock")
				PlaceholderPalette.box(root, qmat, Vector3(0.20, 0.34, 0.20), Vector3(sx * 0.77, qy, sz * 0.77))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.80, 0.14, 1.80), Vector3(0.0, 2.38, 0.0))
	PlaceholderPalette.box(root, &"rock", Vector3(1.86, 0.05, 1.86), Vector3(0.0, 2.465, 0.0))
	# Timber door with stone surround, iron straps, shield and torch.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.72, 1.22, 0.10), Vector3(0.0, 0.95, 0.84))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"rock", Vector3(0.14, 1.34, 0.13), Vector3(side * 0.44, 0.99, 0.83))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.52, 0.08, 0.06), Vector3(0.0, 1.34, 0.90))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.52, 0.08, 0.06), Vector3(0.0, 0.66, 0.90))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.06, 1.16, 0.05), Vector3(side * 0.18, 0.95, 0.895))
	PlaceholderPalette.box(root, &"rock", Vector3(1.08, 0.16, 0.16), Vector3(0.0, 1.68, 0.83))
	PlaceholderPalette.torus(root, &"gold_bright", 0.055, 0.095, Vector3(0.20, 0.95, 0.91), Vector3(90.0, 0.0, 0.0), 8, 4)
	BuildingCoreKit.add_shield(root, Vector3(-0.72, 1.62, 0.85), 0.19, 22.0, &"team_blue")
	BuildingCoreKit.add_torch(root, Vector3(0.62, 1.50, 0.84), 0.0, 0.86)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.07, 0.50, 0.16), Vector3(side * 0.835, 1.86, 0.0))
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.08, 0.38, 0.07), Vector3(side * 0.84, 1.86, 0.0))
	# Bracketed gallery deck and lookout cabin.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			BuildingCoreKit.add_beam(root, &"wood", Vector3(sx * 0.80, 2.42, sz * 0.80), Vector3(sx * 1.02, 2.79, sz * 1.02), 0.10)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.30, 0.14, 2.30), Vector3(0.0, 2.85, 0.0))
	PlaceholderPalette.box(root, &"plank", Vector3(1.50, 0.92, 1.50), Vector3(0.0, 3.38, 0.0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.15, 0.94, 0.15), Vector3(sx * 0.73, 3.38, sz * 0.73))
			BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(sx * 0.70, 2.95, sz * 0.76), Vector3(sx * 0.34, 3.36, sz * 0.76), 0.07)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.62, 0.10, 1.62), Vector3(0.0, 3.82, 0.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(1.62, 0.10, 0.10), Vector3(0.0, 3.76, 0.75))
	PlaceholderPalette.box(root, &"soot", Vector3(0.72, 0.46, 0.06), Vector3(0.0, 3.43, 0.765))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.58, 0.36, 0.08), Vector3(0.0, 3.43, 0.77))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.06, 0.40, 0.10), Vector3(0.0, 3.43, 0.78))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.62, 0.06, 0.10), Vector3(0.0, 3.43, 0.78))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.08, 0.32, 0.40), Vector3(side * 0.755, 3.43, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.40, 0.06), Vector3(side * 0.76, 3.43, 0.0))
	# Deck railing with corner posts.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.10, 0.28, 0.10), Vector3(sx * 1.08, 3.06, sz * 1.08))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(2.24, 0.07, 0.07), Vector3(0.0, 3.20, side * 1.08))
		PlaceholderPalette.box(root, &"wood", Vector3(2.18, 0.05, 0.06), Vector3(0.0, 3.06, side * 1.08))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.07, 2.24), Vector3(side * 1.08, 3.20, 0.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.06, 0.05, 2.18), Vector3(side * 1.08, 3.06, 0.0))
	# Red gable roof, peak flag and deck brazier.
	BuildingCoreKit.add_gable_roof(root, Vector3(0.0, 3.84, 0.0), 2.28, 0.46, 1.86, 0.0, &"roof_red", &"wood_dark", &"roof_rust", 2, 0.09, true)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.028, 0.038, 0.44, Vector3(0.0, 4.52, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.10, Vector3(0.0, 4.77, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 0.25, 0.045), Vector3(0.24, 4.61, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.05, 0.055), Vector3(0.24, 4.47, 0.0))
	BuildingCoreKit.add_fire_bowl(root, Vector3(-0.98, 2.92, 0.98), 0.56, false)
	# Side ladder from ground to gallery.
	for lz: float in [-0.26, 0.26]:
		BuildingCoreKit.add_beam(root, &"wood_light", Vector3(-1.27, 0.0, lz), Vector3(-1.16, 2.94, lz), 0.06)
	for rung: int in range(7):
		var ry: float = 0.36 + 0.38 * float(rung)
		var rx: float = -1.27 + 0.11 * (ry / 2.94)
		BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(rx, ry, -0.28), Vector3(rx, ry, 0.28), 0.055)
	for moss: Vector3 in [Vector3(0.84, 0.36, 0.86), Vector3(-0.84, 0.30, -0.86), Vector3(0.96, 0.24, -0.62)]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.13, 0.19, moss, Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"forest_dark", 0.10, 0.15, moss + Vector3(0.08, 0.08, 0.06), Vector3.ZERO, 5, 2)
	return root

## Round stone guard tower: octagonal plinth, banded shaft, corbelled battlement crown and banner.
static func build_guard_tower() -> Node3D:
	var root := BuildingCoreKit.new_root("GuardTowerBuildingModel")
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.56, 1.66, 0.42, Vector3(0.0, 0.21, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.box(root, &"stone", Vector3(0.86, 0.16, 0.30), Vector3(0.0, 0.08, 1.42))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.90, 0.14, 0.24), Vector3(0.0, 0.31, 1.38))
	PlaceholderPalette.cylinder(root, &"rock", 0.98, 1.14, 2.90, Vector3(0.0, 1.87, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.17, 1.21, 0.11, Vector3(0.0, 1.62, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.03, 1.07, 0.11, Vector3(0.0, 2.89, 0.0), Vector3.ZERO, 10)
	# Arched timber door with stone jambs, voussoirs, iron straps and gold ring.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.72, 1.18, 0.14), Vector3(0.0, 1.01, 1.06))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"rock", Vector3(0.17, 1.36, 0.20), Vector3(side * 0.47, 1.03, 1.03))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.22, 0.20, 0.20), Vector3(side * 0.27, 1.66, 1.03), Vector3(0.0, 0.0, side * -22.0))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.055, 1.10, 0.05), Vector3(side * 0.16, 1.01, 1.135))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.54, 0.08, 0.06), Vector3(side * 0.08, 1.36, 1.15))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.54, 0.08, 0.06), Vector3(side * 0.08, 0.68, 1.15))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.24, 0.26, 0.22), Vector3(0.0, 1.74, 1.04), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.torus(root, &"gold_bright", 0.055, 0.095, Vector3(0.18, 1.02, 1.15), Vector3(90.0, 0.0, 0.0), 8, 4)
	BuildingCoreKit.add_torch(root, Vector3(0.72, 1.50, 1.00), 14.0, 0.85)
	BuildingCoreKit.add_torch(root, Vector3(-0.72, 1.50, 1.00), -14.0, 0.85)
	# Lit arrow slits around the shaft with stone lintels.
	for slit: Vector4 in [Vector4(0.0, 2.33, 1.02, 0.0), Vector4(45.0, 2.21, 1.0, 0.0), Vector4(-45.0, 2.21, 1.0, 0.0), Vector4(90.0, 2.15, 1.0, 0.0), Vector4(-90.0, 2.15, 1.0, 0.0)]:
		var a: float = deg_to_rad(slit.x)
		var dir := Vector3(sin(a), 0.0, cos(a))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.19, 0.62, 0.10), dir * slit.z + Vector3(0.0, slit.y, 0.0), Vector3(0.0, slit.x, 0.0))
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.085, 0.44, 0.11), dir * (slit.z + 0.012) + Vector3(0.0, slit.y, 0.0), Vector3(0.0, slit.x, 0.0))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.32, 0.09, 0.13), dir * (slit.z + 0.02) + Vector3(0.0, slit.y + 0.37, 0.0), Vector3(0.0, slit.x, 0.0))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.34, 0.09, 0.15), dir * (slit.z + 0.02) + Vector3(0.0, slit.y - 0.37, 0.0), Vector3(0.0, slit.x, 0.0))
	# Team shields hung on the lower flanks.
	for side: float in [-1.0, 1.0]:
		var sa: float = deg_to_rad(side * 58.0)
		BuildingCoreKit.add_shield(root, Vector3(sin(sa) * 1.13, 1.30, cos(sa) * 1.13), 0.24, side * 58.0, &"team_blue")
	# Corbelled crown, parapet drum, gold band, walkway, merlons.
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.42, 0.98, 0.34, Vector3(0.0, 3.49, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.44, 1.46, 0.50, Vector3(0.0, 3.91, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"gold", 1.475, 1.475, 0.07, Vector3(0.0, 3.73, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"wood_dark", 1.17, 1.17, 0.07, Vector3(0.0, 4.185, 0.0), Vector3.ZERO, 10)
	for i: int in range(8):
		var ma: float = TAU * float(i) / 8.0 + PI / 8.0
		var mp := Vector3(sin(ma) * 1.28, 4.35, cos(ma) * 1.28)
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.46, 0.34, 0.26), mp, Vector3(0.0, rad_to_deg(ma), 0.0))
		PlaceholderPalette.box(root, &"rock", Vector3(0.50, 0.07, 0.30), mp + Vector3(0.0, 0.205, 0.0), Vector3(0.0, rad_to_deg(ma), 0.0))
	# Banner, deck brazier and supply barrel.
	var banner: Node3D = BuildingCoreKit.add_flag(root, Vector3(-0.72, 4.21, 0.72), 0.62, 0.50, 0.30, 0.0, &"sword")
	banner.name = "Banner"
	BuildingCoreKit.add_fire_bowl(root, Vector3(0.84, 4.21, 0.72), 0.60, false)
	BuildingCoreKit.add_barrel(root, Vector3(0.70, 4.22, -0.62), 0.17, 0.40)
	# Ivy and moss at the plinth.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.22, 0.36, Vector3(side * 1.14, 0.48, 0.92), Vector3.ZERO, 6, 3)
		PlaceholderPalette.sphere(root, &"forest_dark", 0.17, 0.26, Vector3(side * 0.92, 0.78, 0.68), Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.15, 0.22, Vector3(side * 0.80, 0.32, 1.24), Vector3.ZERO, 6, 2)
	return root

## Square siege tower: banded stone shaft, bracketed timber fighting deck and mounted ballista.
static func build_ballista_tower() -> Node3D:
	var root := BuildingCoreKit.new_root("BallistaTowerBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.02, 0.42, 3.02), Vector3(0.0, 0.21, 0.0))
	PlaceholderPalette.box(root, &"rock", Vector3(0.94, 0.15, 0.26), Vector3(0.0, 0.075, 1.52))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.10, 3.52, 2.10), Vector3(0.0, 2.18, 0.0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"rock", Vector3(0.36, 3.52, 0.36), Vector3(sx * 1.02, 2.18, sz * 1.02))
			for by: float in [1.32, 2.72]:
				PlaceholderPalette.box(root, &"stone_dark", Vector3(0.38, 0.22, 0.38), Vector3(sx * 1.02, by, sz * 1.02))
	for band_y: float in [2.12, 3.74]:
		PlaceholderPalette.box(root, &"rock", Vector3(2.34, 0.11, 2.34), Vector3(0.0, band_y, 0.0))
	# Door, stone surround, straps and torches.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.76, 1.26, 0.12), Vector3(0.0, 1.05, 1.07))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"rock", Vector3(0.17, 1.44, 0.17), Vector3(side * 0.47, 1.06, 1.07))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.055, 1.18, 0.05), Vector3(side * 0.18, 1.05, 1.145))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.58, 0.08, 0.06), Vector3(side * 0.06, 1.42, 1.15))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.58, 0.08, 0.06), Vector3(side * 0.06, 0.70, 1.15))
	PlaceholderPalette.box(root, &"rock", Vector3(1.14, 0.17, 0.19), Vector3(0.0, 1.84, 1.07))
	PlaceholderPalette.torus(root, &"gold_bright", 0.06, 0.10, Vector3(0.20, 1.05, 1.155), Vector3(90.0, 0.0, 0.0), 8, 4)
	BuildingCoreKit.add_torch(root, Vector3(0.70, 1.58, 1.08), 12.0, 0.82)
	BuildingCoreKit.add_torch(root, Vector3(-0.70, 1.58, 1.08), -12.0, 0.82)
	# Lit arrow loops on four faces.
	for slit: Vector4 in [Vector4(0.0, 2.92, 1.055, 0.0), Vector4(180.0, 2.92, 1.055, 0.0), Vector4(90.0, 2.92, 1.055, 0.0), Vector4(-90.0, 2.92, 1.055, 0.0)]:
		var a: float = deg_to_rad(slit.x)
		var dir := Vector3(sin(a), 0.0, cos(a))
		var tangent := Vector3(cos(a), 0.0, -sin(a))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.58, 0.09), dir * slit.z + Vector3(0.0, slit.y, 0.0), Vector3(0.0, slit.x, 0.0))
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.09, 0.42, 0.10), dir * (slit.z + 0.01) + Vector3(0.0, slit.y, 0.0), Vector3(0.0, slit.x, 0.0))
		PlaceholderPalette.box(root, &"rock", Vector3(0.34, 0.09, 0.13), dir * (slit.z + 0.01) + Vector3(0.0, slit.y + 0.35, 0.0), Vector3(0.0, slit.x, 0.0))
	for side: float in [-1.0, 1.0]:
		BuildingCoreKit.add_shield(root, Vector3(side * 0.56, 2.66, 1.07), 0.22, 0.0, &"team_blue")
	# Brackets, deck, rim boards and railing.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			BuildingCoreKit.add_beam(root, &"wood", Vector3(sx * 1.02, 3.50, sz * 1.02), Vector3(sx * 1.28, 3.94, sz * 1.28), 0.12)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.76, 0.20, 2.76), Vector3(0.0, 4.04, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(2.80, 0.09, 0.09), Vector3(0.0, 4.11, side * 1.36))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.09, 0.09, 2.80), Vector3(side * 1.36, 4.11, 0.0))
		PlaceholderPalette.box(root, &"wood_light", Vector3(2.62, 0.08, 0.08), Vector3(0.0, 4.79, side * 1.28))
		PlaceholderPalette.box(root, &"wood", Vector3(2.58, 0.06, 0.07), Vector3(0.0, 4.50, side * 1.28))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.08, 2.62), Vector3(side * 1.28, 4.79, 0.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.07, 0.06, 2.58), Vector3(side * 1.28, 4.50, 0.0))
		for sz: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.12, 0.66, 0.12), Vector3(side * 1.28, 4.47, sz * 1.28))
			PlaceholderPalette.sphere(root, &"gold", 0.065, 0.12, Vector3(side * 1.28, 4.83, sz * 1.28), Vector3.ZERO, 6, 2)
	# Mounted ballista aimed forward (+Z).
	var engine := PlaceholderPalette.group(root, "MountedBallista", Vector3(0.0, 4.18, 0.02))
	PlaceholderPalette.box(engine, &"wood_dark", Vector3(0.96, 0.08, 0.96), Vector3(0.0, 0.04, 0.0))
	PlaceholderPalette.box(engine, &"wood", Vector3(0.80, 0.06, 0.80), Vector3(0.0, 0.11, 0.0))
	PlaceholderPalette.cylinder(engine, &"wood_dark", 0.50, 0.58, 0.16, Vector3(0.0, 0.08, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.torus(engine, &"gold", 0.46, 0.58, Vector3(0.0, 0.16, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.box(engine, &"wood", Vector3(0.38, 0.40, 0.42), Vector3(0.0, 0.34, 0.0))
	PlaceholderPalette.box(engine, &"wood_light", Vector3(0.28, 0.20, 1.90), Vector3(0.0, 0.64, 0.26))
	PlaceholderPalette.box(engine, &"wood_dark", Vector3(0.18, 0.12, 1.50), Vector3(0.0, 0.80, 0.34))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(engine, &"wood_light", Vector3(1.18, 0.15, 0.16), Vector3(side * 0.52, 0.66, 0.62), Vector3(0.0, side * 26.0, 0.0))
		PlaceholderPalette.box(engine, &"iron_dark", Vector3(0.18, 0.18, 0.22), Vector3(side * 0.55, 0.66, 0.88), Vector3(0.0, side * 26.0, 0.0))
		PlaceholderPalette.cylinder(engine, &"leather_dark", 0.10, 0.10, 0.38, Vector3(side * 0.17, 0.66, 0.82), Vector3.ZERO, 7)
		PlaceholderPalette.cylinder(engine, &"gold", 0.055, 0.055, 0.42, Vector3(side * 0.17, 0.67, 0.82), Vector3.ZERO, 7)
		BuildingCoreKit.add_beam(engine, &"cloth_cream", Vector3(side * 1.06, 0.68, 0.36), Vector3(0.0, 0.76, -0.42), 0.042)
		PlaceholderPalette.box(engine, &"team_blue", Vector3(0.04, 0.16, 0.40), Vector3(side * 0.155, 0.64, -0.06))
	PlaceholderPalette.cylinder(engine, &"wood_light", 0.062, 0.062, 1.72, Vector3(0.0, 0.82, 0.40), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.prism(engine, &"steel_light", Vector3(0.26, 0.44, 0.15), Vector3(0.0, 0.82, 1.44), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(engine, &"steel_dark", Vector3(0.19, 0.19, 0.10), Vector3(0.0, 0.82, 1.24))
	PlaceholderPalette.box(engine, &"team_blue", Vector3(0.32, 0.32, 0.05), Vector3(0.0, 0.82, -0.36), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(engine, &"gold_bright", Vector3(0.14, 0.14, 0.055), Vector3(0.0, 0.82, -0.36), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.torus(engine, &"gold", 0.34, 0.46, Vector3(0.0, 0.64, -0.66), Vector3(90.0, 0.0, 0.0), 10, 4)
	for spoke: int in range(4):
		var sa: float = TAU * float(spoke) / 4.0 + 0.4
		PlaceholderPalette.box(engine, &"wood_light", Vector3(0.07, 0.40, 0.06), Vector3(cos(sa) * 0.14, 0.64 + sin(sa) * 0.14, -0.66), Vector3(0.0, 0.0, rad_to_deg(sa)))
	PlaceholderPalette.sphere(engine, &"gold_bright", 0.09, 0.17, Vector3(0.0, 0.64, -0.70), Vector3.ZERO, 6, 3)
	# Banner, deck ammo crate and spare bolts.
	var banner: Node3D = BuildingCoreKit.add_flag(root, Vector3(-1.14, 4.14, -1.14), 1.06, 0.58, 0.36, 0.0, &"chevron")
	banner.name = "Banner"
	BuildingCoreKit.add_crate_lite(root, Vector3(0.98, 4.14, 1.00), 0.36, -12.0)
	for bi: int in range(2):
		PlaceholderPalette.cylinder(root, &"wood_light", 0.035, 0.035, 0.86, Vector3(0.93 + 0.05 * float(bi), 4.72, 0.98), Vector3(0.0, 0.0, 14.0), 5)
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.10, 0.18, 0.06), Vector3(0.83 + 0.05 * float(bi), 5.17, 0.98), Vector3(0.0, 0.0, 14.0))
	# Ground props: spare bolt bundle, stone shot pile and ivy.
	for bi2: int in range(2):
		PlaceholderPalette.cylinder(root, &"wood_light", 0.042, 0.048, 1.30, Vector3(-0.84 + 0.18 * float(bi2), 0.63, 1.40), Vector3(-10.0, 0.0, 3.0), 5)
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.13, 0.24, 0.07), Vector3(-0.88 + 0.18 * float(bi2), 1.33, 1.52), Vector3(-10.0, 0.0, 3.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.13, 0.13, 0.05), Vector3(-0.74 + 0.18 * float(bi2), 0.16, 1.51), Vector3(-10.0, 0.0, 3.0))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.26, 0.26, 0.20, Vector3(0.62, 0.10, 1.36), Vector3.ZERO, 8)
	for shot: Vector4 in [Vector4(0.52, 0.34, 1.34, 0.15), Vector4(0.72, 0.34, 1.40, 0.14), Vector4(0.62, 0.50, 1.36, 0.14), Vector4(1.04, 0.15, 1.30, 0.15)]:
		PlaceholderPalette.sphere(root, &"rock_dark" if int(shot.x * 10.0) % 2 == 0 else &"stone_dark", shot.w, shot.w * 1.8, Vector3(shot.x, shot.y, shot.z), Vector3.ZERO, 6, 3)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.22, 0.36, Vector3(side * 1.24, 0.48, 1.20), Vector3.ZERO, 6, 3)
		PlaceholderPalette.sphere(root, &"forest_dark", 0.16, 0.26, Vector3(side * 1.38, 0.78, 1.08), Vector3.ZERO, 5, 2)
	return root
