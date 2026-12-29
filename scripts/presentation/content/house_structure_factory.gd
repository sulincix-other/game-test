class_name HouseStructureFactory
extends RefCounted
## Primitive-only low-poly timber-frame House (population building) model.
##
## Returns a fresh Node3D centred on its 2.2 m footprint at x/z = 0, base on
## y = 0, readable front facing +Z. A plastered timber-frame cottage on a stone
## plinth with a steep terracotta roof, gabled dormer, stone chimney, shuttered
## glowing windows, timber porch, woodpile, barrel, path and picket fence.
## Contains only Node3D / MeshInstance3D nodes: no scripts, physics or state.

const BODY_X: float = -0.12
const BODY_Z: float = -0.12
const PAD_TOP_Y: float = 0.08
const PLINTH_TOP_Y: float = 0.50
const WALL_FRONT_Z: float = 0.42
const WALL_BACK_Z: float = -0.66
const WALL_LEFT_X: float = -0.90
const WALL_RIGHT_X: float = 0.66
const WALL_TOP_Y: float = 2.02
const RIDGE_Y: float = 2.80
const ROOF_PITCH_DEG: float = 52.0
const ROOF_HALF_LEN: float = 0.65
const ROOF_LENGTH_X: float = 1.92
const SLOPE_RUN_HALF: float = 0.39
const SLOPE_DROP_HALF: float = 0.4992


static func handles(key: StringName) -> bool:
	return key == &"building.house"


static func build() -> Node3D:
	var root := BuildingVisualKit.root("HouseBuildingModel")
	_add_ground_and_path(root)
	_add_cottage_shell(root)
	_add_timber_frame(root)
	_add_roof(root)
	_add_dormer(root)
	_add_chimney(root)
	_add_door_and_porch(root)
	_add_windows(root)
	_add_yard_details(root)
	_add_fence(root)
	return PropBuilder.decorate(root, &"building.house")


# --- Yard base ---------------------------------------------------------------

static func _add_ground_and_path(root: Node3D) -> void:
	PlaceholderPalette.box(root, &"bark", Vector3(2.58, 0.08, 2.32), Vector3(0.0, 0.04, 0.02))
	PlaceholderPalette.box(root, &"sand", Vector3(2.34, 0.035, 0.50), Vector3(0.0, 0.078, 0.90))
	# Stepping stones from the porch step toward the garden gate.
	var stones: Array[Vector2] = [Vector2(-0.52, 0.82), Vector2(-0.47, 0.95), Vector2(-0.55, 1.07)]
	for index: int in range(stones.size()):
		var stone: Vector2 = stones[index]
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.32, 0.035, 0.15), Vector3(stone.x, 0.103, stone.y), Vector3(0.0, 6.0 * float(index) - 6.0, 0.0))


# --- Cottage shell -----------------------------------------------------------

static func _add_cottage_shell(root: Node3D) -> void:
	# Stone plinth with a projecting water table and two darker blocks.
	PlaceholderPalette.box(root, &"stone", Vector3(1.70, 0.42, 1.22), Vector3(BODY_X, PAD_TOP_Y + 0.21, BODY_Z))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.76, 0.07, 1.28), Vector3(BODY_X, PLINTH_TOP_Y - 0.035, BODY_Z))
	# Plastered wall body and gable triangles under the roof.
	PlaceholderPalette.box(root, &"plaster", Vector3(1.56, 1.52, 1.08), Vector3(BODY_X, PLINTH_TOP_Y + 0.76, BODY_Z))
	for side: float in [-1.0, 1.0]:
		var gable_x: float = BODY_X + side * 0.78
		PlaceholderPalette.prism(root, &"plaster", Vector3(1.08, 0.78, 0.10), Vector3(gable_x - side * 0.02, WALL_TOP_Y + 0.37, BODY_Z), Vector3(0.0, 90.0, 0.0))
		# Gable framing: king post and collar beam on each plaster gable.
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.08, 0.72, 0.09), Vector3(gable_x + side * 0.035, WALL_TOP_Y + 0.38, BODY_Z))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.075, 0.09, 0.86), Vector3(gable_x + side * 0.035, WALL_TOP_Y + 0.25, BODY_Z))


# --- Timber framing ----------------------------------------------------------

static func _add_timber_frame(root: Node3D) -> void:
	# Four corner posts wrapping the plaster between plinth and roof plate.
	for side: float in [-1.0, 1.0]:
		for depth: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 1.52, 0.12), Vector3(BODY_X + side * 0.755, PLINTH_TOP_Y + 0.76, BODY_Z + depth * 0.555))
	# Sill beam and top plate on the front and back walls, top wall plates on the sides.
	for depth: float in [-1.0, 1.0]:
		var face_z: float = BODY_Z + depth * 0.56
		PlaceholderPalette.box(root, &"wood_dark", Vector3(1.64, 0.11, 0.10), Vector3(BODY_X, PLINTH_TOP_Y + 0.07, face_z))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(1.64, 0.10, 0.10), Vector3(BODY_X, WALL_TOP_Y - 0.10, face_z))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.10, 1.10), Vector3(BODY_X + side * 0.80, WALL_TOP_Y - 0.10, BODY_Z))
	# Front lintel rail, stud between door and window, and upper chevron braces.
	var front_z: float = WALL_FRONT_Z + 0.035
	PlaceholderPalette.box(root, &"wood", Vector3(1.46, 0.085, 0.08), Vector3(BODY_X, 1.67, front_z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.46, 0.10), Vector3(-0.14, PLINTH_TOP_Y + 0.79, front_z))
	BuildingVisualKit.beam(root, &"wood_dark", Vector3(-0.86, 1.69, front_z), Vector3(-0.58, 1.87, front_z), 0.075, 0.085, "FrameBrace")
	BuildingVisualKit.beam(root, &"wood_dark", Vector3(-0.22, 1.87, front_z), Vector3(-0.46, 1.69, front_z), 0.065, 0.085, "FrameBrace")
	BuildingVisualKit.beam(root, &"wood_dark", Vector3(0.02, 1.87, front_z), Vector3(0.24, 1.69, front_z), 0.065, 0.085, "FrameBrace")
	BuildingVisualKit.beam(root, &"wood_dark", Vector3(0.64, 1.69, front_z), Vector3(0.46, 1.87, front_z), 0.075, 0.085, "FrameBrace")


# --- Roof --------------------------------------------------------------------

static func _add_roof(root: Node3D) -> void:
	# Two steep terracotta slabs with shingle courses, ridge cap and bargeboards.
	for side: float in [-1.0, 1.0]:
		var slope := PlaceholderPalette.group(
			root, "FrontRoofSlope" if side > 0.0 else "BackRoofSlope",
			Vector3(BODY_X, RIDGE_Y - SLOPE_DROP_HALF, BODY_Z + side * SLOPE_RUN_HALF),
			Vector3(ROOF_PITCH_DEG * side, 0.0, 0.0)
		)
		PlaceholderPalette.box(slope, &"roof_red", Vector3(ROOF_LENGTH_X, 0.10, ROOF_HALF_LEN * 2.0), Vector3.ZERO)
		PlaceholderPalette.box(slope, &"roof_rust", Vector3(ROOF_LENGTH_X + 0.02, 0.04, 0.11), Vector3(0.0, 0.058, 0.20))
		PlaceholderPalette.box(slope, &"wood_dark", Vector3(ROOF_LENGTH_X + 0.03, 0.11, 0.07), Vector3(0.0, -0.015, ROOF_HALF_LEN - 0.015))
	# Raised ridge cap with darker crest tiles and two small gold finials.
	PlaceholderPalette.box(root, &"crimson", Vector3(ROOF_LENGTH_X + 0.06, 0.12, 0.17), Vector3(BODY_X, RIDGE_Y + 0.055, BODY_Z))
	PlaceholderPalette.box(root, &"roof_rust", Vector3(ROOF_LENGTH_X + 0.08, 0.05, 0.10), Vector3(BODY_X, RIDGE_Y + 0.125, BODY_Z))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.10, Vector3(BODY_X + side * 0.985, RIDGE_Y + 0.11, BODY_Z), Vector3.ZERO, 6, 3)
		# Raked bargeboards on both gable ends.
		for depth: float in [-1.0, 1.0]:
			BuildingVisualKit.beam(root, &"wood_dark",
				Vector3(BODY_X + side * 0.94, RIDGE_Y - 0.01, BODY_Z),
				Vector3(BODY_X + side * 0.94, RIDGE_Y - 1.00, BODY_Z + depth * 0.78),
				0.075, 0.13, "BargeBoard")


# --- Dormer ------------------------------------------------------------------

static func _add_dormer(root: Node3D) -> void:
	var dormer := PlaceholderPalette.group(root, "GabledDormer", Vector3(-0.40, 0.0, 0.22))
	PlaceholderPalette.box(dormer, &"plaster", Vector3(0.46, 0.40, 0.42), Vector3(0.0, 2.36, 0.0))
	PlaceholderPalette.prism(dormer, &"roof_rust", Vector3(0.62, 0.28, 0.56), Vector3(0.0, 2.68, -0.02))
	PlaceholderPalette.box(dormer, &"crimson", Vector3(0.68, 0.06, 0.10), Vector3(0.0, 2.83, -0.02))
	PlaceholderPalette.box(dormer, &"wood_dark", Vector3(0.32, 0.32, 0.07), Vector3(0.0, 2.40, 0.225))
	PlaceholderPalette.box(dormer, &"window_glow", Vector3(0.22, 0.22, 0.075), Vector3(0.0, 2.40, 0.245))


# --- Chimney -----------------------------------------------------------------

static func _add_chimney(root: Node3D) -> void:
	var chimney_x: float = 0.44
	var chimney_z: float = -0.42
	# Stone stack rising through the rear slope with a sloped roof flashing.
	PlaceholderPalette.box(root, &"stone", Vector3(0.38, 2.00, 0.38), Vector3(chimney_x, 2.42, chimney_z))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.44, 0.10, 0.44), Vector3(chimney_x, 2.40, chimney_z), Vector3(-ROOF_PITCH_DEG, 0.0, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.48, 0.10, 0.48), Vector3(chimney_x, 3.46, chimney_z))
	PlaceholderPalette.box(root, &"soot", Vector3(0.30, 0.07, 0.30), Vector3(chimney_x, 3.535, chimney_z))
	PlaceholderPalette.cylinder(root, &"roof_rust", 0.095, 0.115, 0.16, Vector3(chimney_x, 3.62, chimney_z), Vector3.ZERO, 8)
	# Two soft smoke puffs drifting away from the pot.
	PlaceholderPalette.sphere(root, &"smoke", 0.085, 0.16, Vector3(chimney_x + 0.02, 3.80, chimney_z), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"smoke", 0.055, 0.11, Vector3(chimney_x + 0.09, 3.885, chimney_z - 0.03), Vector3.ZERO, 6, 3)


# --- Door and porch ----------------------------------------------------------

static func _add_door_and_porch(root: Node3D) -> void:
	var door_x: float = -0.52
	# Timber door frame, lintel, plank leaf, iron straps and gold ring handle.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.64, 1.08, 0.11), Vector3(door_x, 1.04, WALL_FRONT_Z + 0.035))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.84, 0.11, 0.13), Vector3(door_x, 1.615, WALL_FRONT_Z + 0.045))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.50, 0.97, 0.07), Vector3(door_x, 1.035, WALL_FRONT_Z + 0.095))
	PlaceholderPalette.box(root, &"wood", Vector3(0.07, 0.94, 0.03), Vector3(door_x, 1.035, WALL_FRONT_Z + 0.132))
	for strap_y: float in [0.72, 1.34]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.46, 0.055, 0.03), Vector3(door_x, strap_y, WALL_FRONT_Z + 0.14))
	PlaceholderPalette.torus(root, &"gold_bright", 0.035, 0.07, Vector3(door_x + 0.14, 1.02, WALL_FRONT_Z + 0.155), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Blue house plaque with gold cross bar above the lintel.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.26, 0.20, 0.05), Vector3(door_x, 1.77, WALL_FRONT_Z + 0.105))
	# Stone doorstep and flanking timber posts holding a sloped porch roof.
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.76, 0.13, 0.36), Vector3(door_x, 0.145, 0.63))
	for post_x: float in [-0.90, -0.14]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 1.44, 0.12), Vector3(post_x, 0.82, 0.72))
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(post_x, 1.32, 0.72), Vector3(post_x * 0.86 - 0.07, 1.62, 0.46), 0.065, 0.07, "PorchBrace")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.98, 0.11, 0.12), Vector3(door_x, 1.57, 0.72))
	var porch_roof := PlaceholderPalette.group(root, "PorchRoof", Vector3(door_x, 1.67, 0.66), Vector3(20.0, 0.0, 0.0))
	PlaceholderPalette.box(porch_roof, &"roof_red", Vector3(1.10, 0.08, 0.62), Vector3.ZERO)
	PlaceholderPalette.box(porch_roof, &"roof_rust", Vector3(1.12, 0.04, 0.10), Vector3(0.0, 0.055, 0.22))
	PlaceholderPalette.box(porch_roof, &"crimson", Vector3(1.14, 0.065, 0.09), Vector3(0.0, 0.04, -0.28))
	# Hanging warm lantern on the porch's right post.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.055, 0.16, 0.055), Vector3(-0.14, 1.56, 0.82))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.11, 0.15, 0.11), Vector3(-0.14, 1.43, 0.82))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.14, 0.04, 0.14), Vector3(-0.14, 1.35, 0.82))
	# Bench under the front window.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.46, 0.07, 0.22), Vector3(0.28, 0.38, 0.56))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.46, 0.24, 0.06), Vector3(0.28, 0.58, 0.45))


# --- Shuttered windows -------------------------------------------------------

static func _add_windows(root: Node3D) -> void:
	# Front window right of the door with team-blue shutters and a flower box.
	_add_shuttered_window(root, Vector3(0.27, 1.27, WALL_FRONT_Z + 0.03), 0.0, 0.36, 0.38, true)
	# Right gable wall window with shutters plus a round attic light above it.
	_add_shuttered_window(root, Vector3(WALL_RIGHT_X + 0.045, 1.27, -0.32), 90.0, 0.32, 0.36, false)
	PlaceholderPalette.torus(root, &"wood_dark", 0.105, 0.155, Vector3(WALL_RIGHT_X + 0.025, 2.33, BODY_Z), Vector3(0.0, 0.0, 90.0), 10, 4)
	PlaceholderPalette.cylinder(root, &"window_glow", 0.105, 0.105, 0.05, Vector3(WALL_RIGHT_X + 0.03, 2.33, BODY_Z), Vector3(0.0, 0.0, 90.0), 10)
	# Left gable wall casement window keeps the rear-side view finished.
	_add_shuttered_window(root, Vector3(WALL_LEFT_X - 0.045, 1.27, 0.04), -90.0, 0.32, 0.36, false, false)


static func _add_shuttered_window(parent: Node3D, pos: Vector3, rot_y: float, width: float, height: float, flower_box: bool, shutters: bool = true) -> void:
	var frame := PlaceholderPalette.group(parent, "HouseWindow", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(frame, &"wood_dark", Vector3(width + 0.15, height + 0.15, 0.085), Vector3.ZERO)
	PlaceholderPalette.box(frame, &"window_glow", Vector3(width, height, 0.10), Vector3(0.0, 0.0, 0.02))
	PlaceholderPalette.box(frame, &"wood_dark", Vector3(0.05, height, 0.115), Vector3(0.0, 0.0, 0.035))
	PlaceholderPalette.box(frame, &"wood_dark", Vector3(width, 0.05, 0.115), Vector3(0.0, 0.0, 0.035))
	PlaceholderPalette.box(frame, &"wood_dark", Vector3(width + 0.26, 0.075, 0.17), Vector3(0.0, -height * 0.5 - 0.095, 0.05))
	if shutters:
		for side: float in [-1.0, 1.0]:
			var shutter_x: float = side * (width * 0.5 + 0.105)
			PlaceholderPalette.box(frame, &"team_blue", Vector3(0.15, height + 0.06, 0.06), Vector3(shutter_x, 0.0, 0.045))
	if flower_box:
		PlaceholderPalette.box(frame, &"wood", Vector3(width + 0.16, 0.13, 0.16), Vector3(0.0, -height * 0.5 - 0.185, 0.115))
		PlaceholderPalette.sphere(frame, &"crimson", 0.05, 0.10, Vector3(-0.15, -height * 0.5 - 0.10, 0.13), Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(frame, &"gold_bright", 0.05, 0.10, Vector3(0.0, -height * 0.5 - 0.08, 0.14), Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(frame, &"crimson", 0.045, 0.09, Vector3(0.15, -height * 0.5 - 0.10, 0.13), Vector3.ZERO, 6, 2)


# --- Yard details ------------------------------------------------------------

static func _add_yard_details(root: Node3D) -> void:
	# Stacked woodpile under a sloped lean-to board on the right of the cottage.
	var woodpile := PlaceholderPalette.group(root, "Woodpile", Vector3(0.94, PAD_TOP_Y, 0.54))
	var log_rows: Array = [[-0.15, 0.0, 0.15], [-0.075, 0.075]]
	for row_index: int in range(log_rows.size()):
		var offsets: Array = log_rows[row_index] as Array
		for offset_value: Variant in offsets:
			var offset: float = float(offset_value)
			var log_y: float = 0.085 + 0.145 * float(row_index)
			PlaceholderPalette.cylinder(woodpile, &"bark", 0.072, 0.072, 0.50, Vector3(0.0, log_y, offset), Vector3(0.0, 0.0, 90.0), 8)
			PlaceholderPalette.cylinder(woodpile, &"log_end", 0.06, 0.06, 0.03, Vector3(0.262, log_y, offset), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.box(woodpile, &"roof_rust", Vector3(0.70, 0.055, 0.66), Vector3(0.0, 0.58, 0.0), Vector3(11.0, 0.0, 0.0))
	# Chopping stump with an upright axe beside the woodpile.
	var stump := PlaceholderPalette.group(root, "ChoppingStump", Vector3(1.08, PAD_TOP_Y, 0.24))
	PlaceholderPalette.cylinder(stump, &"bark", 0.125, 0.145, 0.28, Vector3(0.0, 0.14, 0.0), Vector3.ZERO, 9)
	BuildingVisualKit.beam(stump, &"wood_dark", Vector3(0.02, 0.28, 0.02), Vector3(0.14, 0.58, 0.07), 0.045, 0.045, "AxeHandle")
	PlaceholderPalette.box(stump, &"steel", Vector3(0.17, 0.14, 0.045), Vector3(0.14, 0.58, 0.07), Vector3(0.0, 0.0, -24.0))
	# Water barrel and burlap sack on the left corner by the porch.
	BuildingVisualKit.barrel(root, Vector3(-1.03, 0.105, 0.70), 0.16, 0.42)
	PlaceholderPalette.sphere(root, &"canvas", 0.13, 0.28, Vector3(-1.06, 0.24, 0.42), Vector3.ZERO, 7, 3)
	# Team pennant on a tall pole rising from the rear-right roof corner.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 1.45, 0.07), Vector3(0.80, 2.40, -0.66))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(0.80, 3.13, -0.66), Vector3.ZERO, 6, 3)
	var flag := PlaceholderPalette.group(root, "HousePennant", Vector3(0.84, 2.92, -0.66))
	PlaceholderPalette.box(flag, &"team_blue", Vector3(0.30, 0.24, 0.045), Vector3(0.15, 0.0, 0.0))
	PlaceholderPalette.box(flag, &"gold", Vector3(0.30, 0.055, 0.052), Vector3(0.15, -0.10, 0.0))
	PlaceholderPalette.prism(flag, &"team_blue_dark", Vector3(0.22, 0.13, 0.045), Vector3(0.36, 0.0, 0.0), Vector3(0.0, 0.0, -90.0))


# --- Picket fence ------------------------------------------------------------

static func _add_fence(root: Node3D) -> void:
	# Front garden fence right of the gate gap, aligned with the stepping stones.
	var fence_z: float = 1.12
	var start_x: float = -0.10
	var end_x: float = 1.24
	var length: float = end_x - start_x
	PlaceholderPalette.box(root, &"wood", Vector3(length, 0.05, 0.045), Vector3((start_x + end_x) * 0.5, 0.28, fence_z))
	PlaceholderPalette.box(root, &"wood", Vector3(length, 0.05, 0.045), Vector3((start_x + end_x) * 0.5, 0.46, fence_z))
	for index: int in range(5):
		var picket_x: float = start_x + 0.07 + (length - 0.14) * float(index) / 4.0
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.065, 0.50, 0.055), Vector3(picket_x, 0.33, fence_z))
		PlaceholderPalette.prism(root, &"plank_light", Vector3(0.065, 0.09, 0.055), Vector3(picket_x, 0.625, fence_z))
	# Gate posts with gold caps flanking the path gap.
	for gate_x: float in [-0.84, -0.20]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 0.72, 0.11), Vector3(gate_x, 0.42, fence_z))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(gate_x, 0.82, fence_z), Vector3.ZERO, 6, 3)
