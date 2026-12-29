class_name CharacterModelBase
extends RefCounted
## Shared rig and body helpers for primitive-only low-poly character models.
##
## Every helper returns a fresh Node3D facing +Z with feet resting on y = 0.
## Models contain only Node3D / MeshInstance3D nodes: no scripts, no physics,
## no gameplay state.

## Shared mirror pair; avoids allocating a new array in every builder loop.
const MIRROR_SIDES: Array[float] = [-1.0, 1.0]


static func new_root(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	return root


## Pivoted leg group at the hip: rotations swing the whole leg column, while
## the boxes keep their exact rest-pose world transform and added AABB.
static func rider_pivot(root: Node3D, leg_x: float, pivot_y: float) -> Node3D:
	var suffix: String = "Left" if leg_x < 0.0 else "Right"
	return PlaceholderPalette.group(root, "RiderLeg" + suffix, Vector3(leg_x, pivot_y, 0.0))


## Quadruped leg pivot (front = +Z, left = -X). Named QuadLegFL/FR/RL/RR so
## [UnitGaitRules] can drive the diagonal trot pairs without touching weapons.
static func quad_pivot_name(leg_x: float, end_z: float) -> String:
	return "QuadLeg" + ("F" if end_z > 0.0 else "R") + ("L" if leg_x < 0.0 else "R")


static func quad_pivot(root: Node3D, leg_x: float, end_z: float, pivot_y: float) -> Node3D:
	return PlaceholderPalette.group(root, quad_pivot_name(leg_x, end_z), Vector3(leg_x, pivot_y, end_z))


static func quad_pivot_node(root: Node3D, leg_x: float, end_z: float) -> Node3D:
	return root.get_node_or_null(quad_pivot_name(leg_x, end_z)) as Node3D


## Adds a box to [param pivot] using its original root-space rest position.
static func box_on_pivot(pivot: Node3D, mat_id: StringName, size: Vector3, rest_pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, node_name: String = "Box") -> MeshInstance3D:
	return PlaceholderPalette.box(pivot, mat_id, size, rest_pos - pivot.position, rot_deg, node_name)


static func add_legs(root: Node3D, leg_mat: StringName, boot_mat: StringName, hip_y: float = 0.84, spread: float = 0.15, leg_width: float = 0.17) -> void:
	var leg_height: float = hip_y - 0.14
	var leg_size: Vector3 = Vector3(leg_width, leg_height, leg_width + 0.03)
	var leg_y: float = 0.14 + leg_height * 0.5
	var knee_size: Vector3 = Vector3(leg_width * 0.86, leg_height * 0.24, leg_width * 0.5)
	var knee_y: float = 0.14 + leg_height * 0.52
	var knee_z: float = leg_width * 0.5 + 0.02
	var shaft_size: Vector3 = Vector3(leg_width + 0.035, leg_height * 0.34, leg_width + 0.05)
	var shaft_y: float = 0.14 + leg_height * 0.17
	var cuff_size: Vector3 = Vector3(leg_width + 0.07, 0.06, leg_width + 0.08)
	var cuff_y: float = 0.14 + leg_height * 0.34
	var foot_size: Vector3 = Vector3(leg_width + 0.05, 0.15, leg_width + 0.13)
	var toe_size: Vector3 = Vector3(leg_width - 0.01, 0.11, 0.10)
	var toe_z: float = leg_width * 0.5 + 0.13
	for side: float in MIRROR_SIDES:
		var x: float = side * spread
		var side_name: String = "Left" if side < 0.0 else "Right"
		var leg_pivot: Node3D = PlaceholderPalette.group(root, "Leg" + side_name, Vector3(x, hip_y, 0.0))
		box_on_pivot(leg_pivot, leg_mat, leg_size, Vector3(x, leg_y, 0.0))
		# Knee cop and thigh highlight give the leg a readable joint at RTS zoom.
		box_on_pivot(leg_pivot, boot_mat, knee_size, Vector3(x, knee_y, knee_z))
		# Tall boot shaft, folded cuff and squared toe.
		box_on_pivot(leg_pivot, boot_mat, shaft_size, Vector3(x, shaft_y, 0.0))
		box_on_pivot(leg_pivot, &"leather_dark", cuff_size, Vector3(x, cuff_y, 0.0))
		box_on_pivot(leg_pivot, boot_mat, foot_size, Vector3(x, 0.075, 0.045))
		box_on_pivot(leg_pivot, boot_mat, toe_size, Vector3(x, 0.06, toe_z))


## Arm pivot at the shoulder; arm hangs along local -Y so rotations pose it.
## Hand center sits at local (0, -(length + 0.05), 0).
static func add_arm(root: Node3D, node_name: String, side: float, rot_deg: Vector3, sleeve_mat: StringName, hand_mat: StringName, length: float = 0.58, thickness: float = 0.16, shoulder_x: float = 0.39, shoulder_y: float = 1.40) -> Node3D:
	var pivot := PlaceholderPalette.group(root, node_name, Vector3(side * shoulder_x, shoulder_y, 0.0), rot_deg)
	var cuff_width: float = thickness * 1.06
	var hand_width: float = thickness * 0.92
	# Rounded shoulder cap, upper sleeve, rolled cuff and gauntlet hand.
	PlaceholderPalette.sphere(pivot, sleeve_mat, thickness * 0.66, thickness * 1.44, Vector3.ONE * 0.0, Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(pivot, sleeve_mat, Vector3(thickness, length, thickness), Vector3(0.0, -length * 0.5, 0.0))
	PlaceholderPalette.box(pivot, hand_mat, Vector3(cuff_width, 0.09, cuff_width), Vector3(0.0, -length + 0.02, 0.0))
	PlaceholderPalette.box(pivot, hand_mat, Vector3(hand_width, 0.16, hand_width), Vector3(0.0, -length - 0.06, 0.0))
	return pivot


## Adds the same accessory box to both arm pivots (left then right).
static func add_twin_arm_box(arm_left: Node3D, arm_right: Node3D, mat_id: StringName, size: Vector3, pos: Vector3) -> void:
	PlaceholderPalette.box(arm_left, mat_id, size, pos)
	PlaceholderPalette.box(arm_right, mat_id, size, pos)


static func add_head(root: Node3D, center_y: float = 1.66) -> void:
	PlaceholderPalette.box(root, &"skin", Vector3(0.32, 0.32, 0.32), Vector3(0.0, center_y, 0.0))
	# Neck, nose, eyes, brow shadow and a hair cap behind the crown.
	PlaceholderPalette.box(root, &"skin", Vector3(0.16, 0.12, 0.16), Vector3(0.0, center_y - 0.20, 0.0))
	PlaceholderPalette.box(root, &"skin", Vector3(0.07, 0.09, 0.08), Vector3(0.0, center_y - 0.03, 0.185))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.065, 0.045, 0.03), Vector3(-0.085, center_y + 0.035, 0.166))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.065, 0.045, 0.03), Vector3(0.085, center_y + 0.035, 0.166))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.345, 0.16, 0.34), Vector3(0.0, center_y + 0.09, -0.03))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.34, 0.22, 0.12), Vector3(0.0, center_y - 0.03, -0.13))
