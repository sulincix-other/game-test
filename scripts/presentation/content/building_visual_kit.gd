class_name BuildingVisualKit
extends RefCounted
## Shared primitive-only prop helpers for the frontier and wave-2 building
## visual pass. Presentation only: no scripts, collision or gameplay state.

static func root(node_name: String) -> Node3D:
	var built := Node3D.new()
	built.name = node_name
	return built


## Framed window: sill/trim backing, glowing pane, cross mullions, ledge and lintel.
static func window(parent: Node3D, pos: Vector3, width: float, height: float, rot_y: float = 0.0, lit: bool = true, trim: StringName = &"wood_dark", node_name: String = "Window") -> Node3D:
	var win := PlaceholderPalette.group(parent, node_name, pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(win, trim, Vector3(width + 0.14, height + 0.14, 0.08), Vector3.ZERO)
	PlaceholderPalette.box(win, &"window_glow" if lit else &"soot", Vector3(width, height, 0.10), Vector3(0.0, 0.0, 0.015))
	PlaceholderPalette.box(win, trim, Vector3(0.05, height, 0.115), Vector3(0.0, 0.0, 0.03))
	PlaceholderPalette.box(win, trim, Vector3(width, 0.05, 0.115), Vector3(0.0, 0.0, 0.03))
	PlaceholderPalette.box(win, trim, Vector3(width + 0.24, 0.075, 0.17), Vector3(0.0, -height * 0.5 - 0.085, 0.05))
	PlaceholderPalette.box(win, trim, Vector3(width + 0.20, 0.065, 0.12), Vector3(0.0, height * 0.5 + 0.095, 0.03))
	return win


## Barrel: bulged staves, two iron hoops and a pale lid.
static func barrel(parent: Node3D, pos: Vector3, radius: float = 0.19, height: float = 0.5) -> void:
	PlaceholderPalette.cylinder(parent, &"wood", radius, radius * 0.86, height * 0.40, pos + Vector3(0.0, height * 0.20, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"plank_light", radius * 1.06, radius * 1.06, height * 0.36, pos + Vector3(0.0, height * 0.50, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"wood", radius * 0.86, radius, height * 0.40, pos + Vector3(0.0, height * 0.80, 0.0), Vector3.ZERO, 8)
	for hoop_y: float in [0.28, 0.72]:
		PlaceholderPalette.cylinder(parent, &"iron_dark", radius * 0.99, radius * 0.99, height * 0.09, pos + Vector3(0.0, height * hoop_y, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"log_end", radius * 0.82, radius * 0.82, 0.045, pos + Vector3(0.0, height + 0.01, 0.0), Vector3.ZERO, 8)


## Crate: framed cube with pale top planks and corner straps.
static func crate(parent: Node3D, pos: Vector3, size: float, rot_y: float = 0.0, mat: StringName = &"wood") -> Node3D:
	var box := PlaceholderPalette.group(parent, "Crate", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(box, mat, Vector3(size, size, size), Vector3(0.0, size * 0.5, 0.0))
	for edge_y: float in [0.08, 0.92]:
		PlaceholderPalette.box(box, &"wood_dark", Vector3(size + 0.04, size * 0.11, size + 0.04), Vector3(0.0, size * edge_y, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(box, &"wood_dark", Vector3(size * 0.12, size * 0.96, size + 0.035), Vector3(side * size * 0.42, size * 0.5, 0.0))
	PlaceholderPalette.box(box, &"plank_light", Vector3(size * 0.62, 0.035, size * 0.62), Vector3(0.0, size + 0.01, 0.0))
	return box


## Tied burlap sack.
static func sack(parent: Node3D, pos: Vector3, radius: float = 0.18, mat: StringName = &"canvas") -> void:
	PlaceholderPalette.sphere(parent, mat, radius, radius * 1.7, pos + Vector3(0.0, radius * 0.78, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(parent, mat, radius * 0.28, radius * 0.42, radius * 0.5, pos + Vector3(0.0, radius * 1.62, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.torus(parent, &"leather_dark", radius * 0.2, radius * 0.34, pos + Vector3(0.0, radius * 1.55, 0.0), Vector3.ZERO, 8, 4)


## Iron fire bowl on three legs with coals and a compact two-tone flame.
static func brazier(parent: Node3D, pos: Vector3, scale_f: float = 0.8) -> Node3D:
	var fire := PlaceholderPalette.group(parent, "Brazier", pos)
	for leg_i: int in range(3):
		var angle: float = TAU * float(leg_i) / 3.0 + 0.4
		PlaceholderPalette.box(fire, &"iron_dark", Vector3(0.055, 0.50, 0.055) * scale_f, Vector3(sin(angle) * 0.12, 0.23, cos(angle) * 0.12) * scale_f, Vector3(rad_to_deg(cos(angle)) * 14.0, 0.0, rad_to_deg(sin(angle)) * -14.0))
	PlaceholderPalette.cylinder(fire, &"iron_dark", 0.24 * scale_f, 0.14 * scale_f, 0.18 * scale_f, Vector3(0.0, 0.50, 0.0) * scale_f, Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(fire, &"ember_red", 0.19 * scale_f, 0.19 * scale_f, 0.05 * scale_f, Vector3(0.0, 0.585, 0.0) * scale_f, Vector3.ZERO, 8)
	PlaceholderPalette.prism(fire, &"flame_orange", Vector3(0.16, 0.18, 0.16) * scale_f, Vector3(0.0, 0.68, 0.0) * scale_f)
	PlaceholderPalette.prism(fire, &"flame_yellow", Vector3(0.08, 0.12, 0.08) * scale_f, Vector3(0.0, 0.69, 0.0) * scale_f, Vector3(0.0, 22.0, 0.0))
	return fire


## Hanging swallowtail banner: gold rod with finials, blue cloth, stripes and emblem.
static func banner(parent: Node3D, node_name: String, pos: Vector3, width: float, height: float, emblem: StringName = &"diamond") -> Node3D:
	var cloth := PlaceholderPalette.group(parent, node_name, pos)
	PlaceholderPalette.box(cloth, &"wood_dark", Vector3(width + 0.18, 0.075, 0.075), Vector3(0.0, height * 0.5 + 0.04, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(cloth, &"gold_bright", 0.055, 0.10, Vector3(side * (width * 0.5 + 0.10), height * 0.5 + 0.04, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(cloth, &"team_blue", Vector3(width, height, 0.05), Vector3.ZERO)
	PlaceholderPalette.box(cloth, &"team_blue_dark", Vector3(width * 0.24, height * 0.97, 0.04), Vector3(width * 0.36, 0.0, -0.02))
	PlaceholderPalette.box(cloth, &"team_blue_light", Vector3(width * 0.13, height * 0.74, 0.058), Vector3(-width * 0.34, 0.04, 0.0))
	PlaceholderPalette.box(cloth, &"gold", Vector3(width, 0.06, 0.062), Vector3(0.0, -height * 0.5, 0.0))
	if emblem == &"cross":
		PlaceholderPalette.box(cloth, &"gold_bright", Vector3(width * 0.14, height * 0.42, 0.06), Vector3(-width * 0.08, 0.06, 0.01))
		PlaceholderPalette.box(cloth, &"gold_bright", Vector3(width * 0.40, height * 0.13, 0.06), Vector3(-width * 0.08, 0.14, 0.01))
	else:
		PlaceholderPalette.box(cloth, &"gold_bright", Vector3(width * 0.22, width * 0.22, 0.06), Vector3(-width * 0.08, 0.04, 0.01), Vector3(0.0, 0.0, 45.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(cloth, &"team_blue", Vector3(width * 0.44, height * 0.28, 0.05), Vector3(side * width * 0.27, -height * 0.62, 0.0), Vector3(0.0, 0.0, 180.0))
	return cloth


## Horizontal swallowtail pennant whose cloth extends toward dir_x from the origin pole.
static func pennant(parent: Node3D, node_name: String, pos: Vector3, width: float, height: float, dir_x: float = 1.0, flag_mat: StringName = &"team_blue") -> Node3D:
	var flag := PlaceholderPalette.group(parent, node_name, pos)
	var dark_mat: StringName = &"team_blue_dark" if flag_mat == &"team_blue" else &"cloth_navy"
	var light_mat: StringName = &"team_blue_light" if flag_mat == &"team_blue" else &"cloth_cream"
	PlaceholderPalette.box(flag, flag_mat, Vector3(width, height, 0.04), Vector3(dir_x * width * 0.5, 0.0, 0.0))
	PlaceholderPalette.box(flag, light_mat, Vector3(width * 0.44, height * 0.26, 0.046), Vector3(dir_x * width * 0.44, 0.0, 0.0))
	PlaceholderPalette.box(flag, &"gold", Vector3(width, 0.05, 0.05), Vector3(dir_x * width * 0.5, height * 0.5, 0.0))
	PlaceholderPalette.box(flag, dark_mat, Vector3(width * 0.16, height * 0.98, 0.036), Vector3(dir_x * width * 0.06, 0.0, -0.01))
	PlaceholderPalette.prism(flag, dark_mat, Vector3(height, width * 0.34, 0.04), Vector3(dir_x * (width + width * 0.17), 0.0, 0.0), Vector3(0.0, 0.0, -90.0 * dir_x))
	return flag


## Box beam stretched between two local points.
static func beam(parent: Node3D, mat: StringName, from: Vector3, to: Vector3, thickness: float = 0.08, depth: float = 0.08, node_name: String = "Beam") -> MeshInstance3D:
	var delta: Vector3 = to - from
	var length: float = delta.length()
	if length <= 0.001:
		length = 0.001
	var mid: Vector3 = (from + to) * 0.5
	var pitch_deg: float = rad_to_deg(-asin(clampf(delta.y / length, -1.0, 1.0)))
	var yaw_deg: float = rad_to_deg(atan2(delta.x, delta.z))
	return PlaceholderPalette.box(parent, mat, Vector3(thickness, depth, length), mid, Vector3(pitch_deg, yaw_deg, 0.0), node_name)


## Round pole (cylinder) stretched between two local points.
static func pole(parent: Node3D, mat: StringName, from: Vector3, to: Vector3, radius: float = 0.03, segments: int = 6, node_name: String = "Pole") -> MeshInstance3D:
	var delta: Vector3 = to - from
	var length: float = maxf(delta.length(), 0.001)
	var mid: Vector3 = (from + to) * 0.5
	var pitch_deg: float = rad_to_deg(acos(clampf(delta.y / length, -1.0, 1.0)))
	var yaw_deg: float = rad_to_deg(atan2(delta.x, delta.z))
	return PlaceholderPalette.cylinder(parent, mat, radius, radius, length, mid, Vector3(pitch_deg, yaw_deg, 0.0), segments, node_name)
