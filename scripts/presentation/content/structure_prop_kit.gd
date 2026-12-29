class_name StructurePropKit
extends RefCounted
## Shared primitive prop helpers for the legacy structure and resource model builders.
##
## Presentation only: no scripts, physics or gameplay state are attached.

const SIDES: Array[float] = [-1.0, 1.0]
const DEFAULT_FLAG_SIZE: Vector2 = Vector2(0.82, 0.55)


static func new_root(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	return root


static func add_crate(parent: Node3D, pos: Vector3, size: float, rot_y: float = 0.0, mat_id: StringName = &"wood") -> Node3D:
	var crate := PlaceholderPalette.group(parent, "Crate", pos, Vector3(0.0, rot_y, 0.0))
	var half_size: float = size * 0.5
	var mid: Vector3 = Vector3(0.0, half_size, 0.0)
	var plate_y: float = size * 0.56
	var plate_z: float = size * 0.52
	var strap_size: Vector3 = Vector3(size + 0.05, size * 0.10, size * 0.10)
	PlaceholderPalette.box(crate, mat_id, Vector3(size, size, size), mid)
	PlaceholderPalette.box(crate, &"wood_dark", Vector3(size + 0.06, size * 0.12, size + 0.06), mid)
	# Iron corner straps and a pale stencil plate make crates read as cargo at RTS zoom.
	for side: float in SIDES:
		var strap_z: float = side * plate_z
		PlaceholderPalette.box(crate, &"wood_dark", Vector3(size * 0.11, size * 1.02, size + 0.045), Vector3(side * size * 0.43, half_size, 0.0))
		PlaceholderPalette.box(crate, &"iron_dark", strap_size, Vector3(0.0, size * 0.14, strap_z))
		PlaceholderPalette.box(crate, &"iron_dark", strap_size, Vector3(0.0, size * 0.86, strap_z))
	PlaceholderPalette.box(crate, &"canvas_dark", Vector3(size * 0.34, size * 0.30, 0.03), Vector3(0.0, plate_y, plate_z))
	PlaceholderPalette.box(crate, &"team_blue", Vector3(size * 0.20, size * 0.07, 0.035), Vector3(0.0, plate_y, size * 0.535))
	return crate


static func add_barrel(parent: Node3D, pos: Vector3, radius: float = 0.28, height: float = 0.66) -> void:
	# Bulged staves with two iron hoops, a pale lid and a bunghole plug.
	var hoop_radius: float = radius * 0.98
	var hoop_height: float = height * 0.09
	PlaceholderPalette.cylinder(parent, &"wood", radius, radius * 0.86, height * 0.40, pos + Vector3(0.0, height * 0.20, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"plank_light", radius * 1.06, radius * 1.06, height * 0.36, pos + Vector3(0.0, height * 0.50, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"wood", radius * 0.86, radius, height * 0.40, pos + Vector3(0.0, height * 0.80, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"iron_dark", hoop_radius, hoop_radius, hoop_height, pos + Vector3(0.0, height * 0.28, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"iron_dark", hoop_radius, hoop_radius, hoop_height, pos + Vector3(0.0, height * 0.72, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"log_end", radius * 0.84, radius * 0.84, 0.05, pos + Vector3(0.0, height + 0.015, 0.0), Vector3.ZERO, 8)


## Standing round archery target on a wooden post, facing +Z.
static func add_target(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var target := PlaceholderPalette.group(parent, "Target", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(target, &"wood", Vector3(0.10, 1.25, 0.10), Vector3(0.0, 0.625, -0.04))
	PlaceholderPalette.box(target, &"wood_dark", Vector3(0.55, 0.10, 0.14), Vector3(0.0, 1.25, -0.06))
	PlaceholderPalette.cylinder(target, &"target_cream", 0.48, 0.48, 0.10, Vector3(0.0, 1.45, 0.02), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.cylinder(target, &"target_red", 0.34, 0.34, 0.12, Vector3(0.0, 1.45, 0.03), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.cylinder(target, &"target_cream", 0.20, 0.20, 0.14, Vector3(0.0, 1.45, 0.04), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.cylinder(target, &"target_red", 0.08, 0.08, 0.16, Vector3(0.0, 1.45, 0.05), Vector3(90.0, 0.0, 0.0), 6)
	return target


## Free-standing banner pole with a blue flag extending toward +X.
static func add_banner(parent: Node3D, pos: Vector3, pole_height: float, flag_size: Vector2 = DEFAULT_FLAG_SIZE, rot_y: float = 0.0) -> Node3D:
	var banner := PlaceholderPalette.group(parent, "Banner", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.045, 0.06, pole_height, Vector3(0.0, pole_height * 0.5, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.09, 0.20, Vector3(0.0, pole_height + 0.06, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"stone_dark", Vector3(0.30, 0.14, 0.30), Vector3(0.0, 0.07, 0.0))
	var flag_half_h: float = flag_size.y * 0.5
	var flag_cx: float = flag_size.x * 0.5 + 0.04
	var flag_y: float = pole_height - flag_half_h - 0.10
	PlaceholderPalette.box(banner, &"wood_light", Vector3(flag_size.x + 0.14, 0.06, 0.06), Vector3(flag_cx, flag_y + flag_half_h + 0.04, 0.0))
	PlaceholderPalette.box(banner, &"team_blue", Vector3(flag_size.x, flag_size.y, 0.055), Vector3(flag_cx, flag_y, 0.0))
	PlaceholderPalette.box(banner, &"team_blue_dark", Vector3(flag_size.x * 0.30, flag_size.y * 0.96, 0.04), Vector3(flag_size.x * 0.22 + 0.04, flag_y, -0.035))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(flag_size.x * 0.36, flag_size.y * 0.16, 0.065), Vector3(flag_size.x * 0.56, flag_y, 0.0))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(flag_size.x * 0.16, flag_size.y * 0.74, 0.065), Vector3(flag_size.x * 0.46, flag_y, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(flag_size.x + 0.06, 0.07, 0.065), Vector3(flag_cx, flag_y - flag_half_h, 0.0))
	PlaceholderPalette.prism(banner, &"team_blue", Vector3(flag_size.x * 0.54, flag_size.y * 0.42, 0.055), Vector3(flag_size.x * 0.31 + 0.04, flag_y - flag_size.y * 0.68, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(flag_size.x * 0.44, 0.055, 0.06), Vector3(flag_size.x * 0.28 + 0.04, flag_y - flag_size.y * 0.98, 0.0))
	return banner


## Framed window with a dark recess, warm emissive panes and a stone/wood sill.
static func add_window(parent: Node3D, pos: Vector3, width: float, height: float, rot_y: float = 0.0, lit: bool = true, sill_mat: StringName = &"wood_dark") -> Node3D:
	var win := PlaceholderPalette.group(parent, "Window", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(win, sill_mat, Vector3(width + 0.16, height + 0.16, 0.08), Vector3(0.0, 0.0, 0.0))
	var pane_mat: StringName = &"window_glow" if lit else &"soot"
	PlaceholderPalette.box(win, pane_mat, Vector3(width, height, 0.10), Vector3(0.0, 0.0, 0.015))
	PlaceholderPalette.box(win, sill_mat, Vector3(0.06, height, 0.115), Vector3(0.0, 0.0, 0.03))
	PlaceholderPalette.box(win, sill_mat, Vector3(width, 0.06, 0.115), Vector3(0.0, 0.0, 0.03))
	PlaceholderPalette.box(win, sill_mat, Vector3(width + 0.26, 0.08, 0.16), Vector3(0.0, -height * 0.5 - 0.09, 0.05))
	PlaceholderPalette.box(win, sill_mat, Vector3(width + 0.22, 0.07, 0.12), Vector3(0.0, height * 0.5 + 0.10, 0.03))
	return win


## Iron fire bowl on a short tripod, with glowing coals and layered emissive flames.
static func add_brazier(parent: Node3D, pos: Vector3, scale: float = 1.0) -> Node3D:
	var brazier := PlaceholderPalette.group(parent, "Brazier", pos)
	for leg_index: int in range(3):
		var angle: float = TAU * float(leg_index) / 3.0
		var sin_a: float = sin(angle)
		var cos_a: float = cos(angle)
		PlaceholderPalette.box(brazier, &"iron_dark", Vector3(0.06, 0.56, 0.06) * scale, Vector3(sin_a * 0.13, 0.26, cos_a * 0.13) * scale, Vector3(rad_to_deg(cos_a) * 12.0, 0.0, rad_to_deg(sin_a) * -12.0))
	PlaceholderPalette.cylinder(brazier, &"iron_dark", 0.26 * scale, 0.16 * scale, 0.20 * scale, Vector3(0.0, 0.56, 0.0) * scale, Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(brazier, &"ember_red", 0.21 * scale, 0.21 * scale, 0.06 * scale, Vector3(0.0, 0.65, 0.0) * scale, Vector3.ZERO, 8)
	PlaceholderPalette.prism(brazier, &"flame_orange", Vector3(0.30, 0.40, 0.30) * scale, Vector3(0.0, 0.86, 0.0) * scale)
	PlaceholderPalette.prism(brazier, &"flame_yellow", Vector3(0.18, 0.34, 0.18) * scale, Vector3(0.02, 0.90, 0.01) * scale, Vector3(0.0, 24.0, 0.0))
	return brazier


## Tied burlap supply sack.
static func add_sack(parent: Node3D, pos: Vector3, radius: float = 0.24, mat_id: StringName = &"canvas") -> void:
	PlaceholderPalette.sphere(parent, mat_id, radius, radius * 1.7, pos + Vector3(0.0, radius * 0.78, 0.0), Vector3(0.0, 0.0, 0.0), 6, 3)
	PlaceholderPalette.cylinder(parent, mat_id, radius * 0.28, radius * 0.42, radius * 0.5, pos + Vector3(0.0, radius * 1.62, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.torus(parent, &"leather_dark", radius * 0.2, radius * 0.34, pos + Vector3(0.0, radius * 1.55, 0.0), Vector3.ZERO, 8, 4)
