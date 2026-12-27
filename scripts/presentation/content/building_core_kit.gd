class_name BuildingCoreKit
extends RefCounted
## Shared primitive-prop helpers for the core building visual pass.
## Presentation only: no scripts, physics or gameplay state are attached.

static func new_root(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	return root

## Thick gable roof: ridge along local Z, eave line at base_pos.y, ridge top at +rise.
static func add_gable_roof(parent: Node3D, base_pos: Vector3, span: float, rise: float, ridge_len: float, rot_y: float = 0.0, roof_mat: StringName = &"roof_slate", trim_mat: StringName = &"wood_dark", course_mat: StringName = &"stone_dark", courses: int = 3, thickness: float = 0.10, finials: bool = true) -> Node3D:
	var roof := PlaceholderPalette.group(parent, "GableRoof", base_pos, Vector3(0.0, rot_y, 0.0))
	var slopes := PlaceholderPalette.group(roof, "Slopes", Vector3.ZERO, Vector3(0.0, 90.0, 0.0))
	var half: float = span * 0.5
	var slope_len: float = sqrt(half * half + rise * rise)
	var theta: float = rad_to_deg(atan2(rise, half))
	for side: float in [1.0, -1.0]:
		var down := Vector3(0.0, -rise, side * half) / slope_len
		var normal := Vector3(0.0, half, side * rise) / slope_len
		var top_center: Vector3 = Vector3(0.0, rise, 0.0) + down * (slope_len * 0.5)
		PlaceholderPalette.box(slopes, roof_mat, Vector3(ridge_len, thickness, slope_len), top_center - normal * (thickness * 0.5), Vector3(side * theta, 0.0, 0.0))
		for i: int in range(courses):
			var frac: float = (float(i) + 0.62) / float(courses)
			var cpos: Vector3 = Vector3(0.0, rise, 0.0) + down * (slope_len * frac) + normal * 0.030
			PlaceholderPalette.box(slopes, course_mat, Vector3(ridge_len * 0.97, 0.055, 0.14), cpos, Vector3(side * theta, 0.0, 0.0))
		var eave: Vector3 = Vector3(0.0, 0.0, side * half) - normal * (thickness * 0.25)
		PlaceholderPalette.box(slopes, trim_mat, Vector3(ridge_len + 0.06, thickness + 0.07, 0.09), eave, Vector3(side * theta, 0.0, 0.0))
	# Ridge cap and gold finials run along local Z after the slopes group's 90 degree turn.
	PlaceholderPalette.box(roof, trim_mat, Vector3(0.17, 0.12, ridge_len + 0.06), Vector3(0.0, rise + 0.04, 0.0))
	if finials:
		for end_z: float in [-ridge_len * 0.5, ridge_len * 0.5]:
			PlaceholderPalette.sphere(roof, &"gold", 0.07, 0.14, Vector3(0.0, rise + 0.10, end_z), Vector3.ZERO, 6, 3)
	return roof

## Round shield with timber back, team face, gold rim and boss; faces +Z local.
static func add_shield(parent: Node3D, pos: Vector3, radius: float, rot_y: float = 0.0, face_mat: StringName = &"team_blue", emblem: StringName = &"boss") -> Node3D:
	var g := PlaceholderPalette.group(parent, "Shield", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.cylinder(g, &"wood_dark", radius, radius, radius * 0.16, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.cylinder(g, face_mat, radius * 0.86, radius * 0.86, radius * 0.10, Vector3(0.0, 0.0, radius * 0.09), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(g, &"gold", radius * 0.80, radius * 1.0, Vector3(0.0, 0.0, radius * 0.06), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.sphere(g, &"gold_bright", radius * 0.26, radius * 0.36, Vector3(0.0, 0.0, radius * 0.18), Vector3.ZERO, 6, 3)
	if emblem == &"cross":
		PlaceholderPalette.box(g, &"gold", Vector3(radius * 0.16, radius * 0.74, 0.05), Vector3(0.0, 0.0, radius * 0.15))
		PlaceholderPalette.box(g, &"gold", Vector3(radius * 0.60, radius * 0.16, 0.05), Vector3(0.0, radius * 0.06, radius * 0.15))
	return g

## Wall torch sconce facing +Z local.
static func add_torch(parent: Node3D, pos: Vector3, rot_y: float = 0.0, scale: float = 1.0) -> Node3D:
	var g := PlaceholderPalette.group(parent, "Torch", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(g, &"iron_dark", Vector3(0.07, 0.22, 0.18) * scale, Vector3(0.0, -0.06, 0.07) * scale)
	PlaceholderPalette.cylinder(g, &"wood_dark", 0.05 * scale, 0.065 * scale, 0.34 * scale, Vector3(0.0, 0.02, 0.14) * scale, Vector3(24.0, 0.0, 0.0), 6)
	PlaceholderPalette.prism(g, &"crimson", Vector3(0.17, 0.30, 0.17) * scale, Vector3(0.0, 0.27, 0.22) * scale)
	PlaceholderPalette.prism(g, &"flame_red", Vector3(0.085, 0.18, 0.085) * scale, Vector3(0.0, 0.26, 0.225) * scale, Vector3(0.0, 20.0, 0.0))
	return g

## Adds an emblem (gold diamond, cross, chevron, sword, gear or leaf) on a +Z facing cloth panel.
static func add_emblem(g: Node3D, center: Vector3, w: float, h: float, emblem: StringName, z_off: float = 0.0) -> void:
	match emblem:
		&"diamond":
			PlaceholderPalette.box(g, &"gold_bright", Vector3(w * 0.46, w * 0.46, 0.05), center + Vector3(0.0, 0.0, z_off), Vector3(0.0, 0.0, 45.0))
		&"cross":
			PlaceholderPalette.box(g, &"gold_bright", Vector3(w * 0.17, h * 0.52, 0.05), center + Vector3(0.0, 0.0, z_off))
			PlaceholderPalette.box(g, &"gold_bright", Vector3(w * 0.56, h * 0.14, 0.051), center + Vector3(0.0, h * 0.08, z_off))
		&"chevron":
			for side: float in [-1.0, 1.0]:
				PlaceholderPalette.box(g, &"gold_bright", Vector3(w * 0.15, h * 0.34, 0.05), center + Vector3(side * w * 0.12, 0.0, z_off), Vector3(0.0, 0.0, side * 32.0))
		&"sword":
			PlaceholderPalette.box(g, &"steel_light", Vector3(w * 0.12, h * 0.50, 0.05), center + Vector3(0.0, 0.0, z_off))
			PlaceholderPalette.box(g, &"gold_bright", Vector3(w * 0.44, h * 0.08, 0.052), center + Vector3(0.0, h * 0.14, z_off))
			PlaceholderPalette.box(g, &"gold_bright", Vector3(w * 0.11, h * 0.14, 0.052), center + Vector3(0.0, -h * 0.22, z_off))
		&"gear":
			PlaceholderPalette.cylinder(g, &"gold_bright", w * 0.28, w * 0.28, 0.05, center + Vector3(0.0, 0.0, z_off), Vector3(90.0, 0.0, 0.0), 8)
			PlaceholderPalette.cylinder(g, &"team_blue_dark", w * 0.11, w * 0.11, 0.07, center + Vector3(0.0, 0.0, z_off + 0.01), Vector3(90.0, 0.0, 0.0), 6)
		&"leaf":
			PlaceholderPalette.box(g, &"gold_bright", Vector3(w * 0.13, h * 0.42, 0.05), center + Vector3(0.0, 0.0, z_off))
			for side: float in [-1.0, 1.0]:
				PlaceholderPalette.box(g, &"leaf_green", Vector3(w * 0.20, h * 0.20, 0.05), center + Vector3(side * w * 0.15, 0.0, z_off - 0.01), Vector3(0.0, 0.0, side * 42.0))
		&"anvil":
			PlaceholderPalette.box(g, &"gold_bright", Vector3(w * 0.50, h * 0.16, 0.05), center + Vector3(0.0, h * 0.06, z_off))
			PlaceholderPalette.box(g, &"gold_bright", Vector3(w * 0.18, h * 0.22, 0.05), center + Vector3(-w * 0.06, -h * 0.10, z_off))
			PlaceholderPalette.box(g, &"gold_bright", Vector3(w * 0.34, h * 0.10, 0.05), center + Vector3(-w * 0.08, -h * 0.24, z_off))
		_:
			pass

## Iron fire bowl with ember bed and orange-dominant flame; optional tripod legs.
static func add_fire_bowl(parent: Node3D, pos: Vector3, scale: float = 1.0, legs: bool = true) -> Node3D:
	var g := PlaceholderPalette.group(parent, "FireBowl", pos)
	var base_y: float = 0.48 if legs else 0.0
	if legs:
		for i: int in range(3):
			var a: float = TAU * float(i) / 3.0
			PlaceholderPalette.box(g, &"iron_dark", Vector3(0.05, 0.52, 0.05) * scale, Vector3(sin(a) * 0.12, 0.25, cos(a) * 0.12) * scale, Vector3(cos(a) * 11.0, 0.0, -sin(a) * 11.0))
		PlaceholderPalette.torus(g, &"iron_dark", 0.10, 0.14, Vector3(0.0, 0.26 * scale, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(g, &"iron_dark", 0.22 * scale, 0.13 * scale, 0.17 * scale, Vector3(0.0, (base_y + 0.08) * scale, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(g, &"ember_red", 0.19 * scale, 0.19 * scale, 0.05 * scale, Vector3(0.0, (base_y + 0.17) * scale, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.prism(g, &"crimson", Vector3(0.29, 0.42, 0.29) * scale, Vector3(0.0, (base_y + 0.36) * scale, 0.0))
	PlaceholderPalette.prism(g, &"flame_red", Vector3(0.15, 0.30, 0.15) * scale, Vector3(0.08 * scale, (base_y + 0.40) * scale, 0.02 * scale), Vector3(0.0, 24.0, 12.0))
	PlaceholderPalette.prism(g, &"flame_orange", Vector3(0.10, 0.20, 0.10) * scale, Vector3(0.0, (base_y + 0.31) * scale, 0.02 * scale))
	return g

## Pole-mounted flag flying toward +X, with base collar, finial and emblem.
static func add_flag(parent: Node3D, pos: Vector3, pole_h: float, flag_w: float = 0.54, flag_h: float = 0.34, rot_y: float = 0.0, emblem: StringName = &"diamond") -> Node3D:
	var g := PlaceholderPalette.group(parent, "Flag", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.cylinder(g, &"stone_dark", 0.11, 0.14, 0.12, Vector3(0.0, 0.06, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(g, &"wood_dark", 0.032, 0.048, pole_h, Vector3(0.0, pole_h * 0.5, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(g, &"gold_bright", 0.07, 0.15, Vector3(0.0, pole_h + 0.05, 0.0), Vector3.ZERO, 6, 3)
	var fy: float = pole_h - flag_h * 0.5 - 0.10
	var fx: float = 0.06 + flag_w * 0.5
	PlaceholderPalette.box(g, &"team_blue", Vector3(flag_w, flag_h, 0.045), Vector3(fx, fy, 0.0))
	PlaceholderPalette.box(g, &"team_blue_dark", Vector3(flag_w * 0.26, flag_h * 0.98, 0.04), Vector3(0.07 + flag_w * 0.13, fy, -0.006))
	PlaceholderPalette.box(g, &"team_blue_light", Vector3(flag_w * 0.96, flag_h * 0.16, 0.05), Vector3(fx, fy + flag_h * 0.40, 0.0))
	PlaceholderPalette.box(g, &"gold", Vector3(flag_w + 0.03, 0.055, 0.055), Vector3(fx, fy - flag_h * 0.5, 0.0))
	add_emblem(g, Vector3(fx + 0.01, fy - 0.01, 0.032), flag_w * 0.8, flag_h * 0.7, emblem)
	return g

## Hanging banner anchored at its top bar; the swallow-tailed cloth drops along -Y and faces +Z.
static func add_hanging_banner(parent: Node3D, pos: Vector3, width: float, height: float, rot_y: float = 0.0, emblem: StringName = &"diamond") -> Node3D:
	var g := PlaceholderPalette.group(parent, "HangingBanner", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(g, &"gold", Vector3(width + 0.14, 0.06, 0.065), Vector3(0.0, 0.0, 0.04))
	var cy: float = -height * 0.5 - 0.03
	PlaceholderPalette.box(g, &"team_blue", Vector3(width, height, 0.045), Vector3(0.0, cy, 0.03))
	PlaceholderPalette.box(g, &"team_blue_light", Vector3(width * 0.94, height * 0.10, 0.05), Vector3(0.0, cy + height * 0.44, 0.03))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(g, &"team_blue", Vector3(width * 0.5, height * 0.22, 0.045), Vector3(side * width * 0.25, cy - height * 0.5 - height * 0.10 + 0.02, 0.03), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(g, &"gold", Vector3(width + 0.02, 0.05, 0.055), Vector3(0.0, cy - height * 0.5, 0.03))
	add_emblem(g, Vector3(0.01, cy + height * 0.06, 0.042), width * 0.9, height * 0.72, emblem)
	return g

## Pole (optionally leaning in X or Z) carrying a hanging banner that stays vertical.
static func add_banner_pole(parent: Node3D, pos: Vector3, pole_h: float, banner_w: float, banner_h: float, rot_y: float = 0.0, emblem: StringName = &"diamond", lean_x: float = 0.0, lean_z: float = 0.0) -> void:
	var pole := PlaceholderPalette.group(parent, "BannerPole", pos, Vector3(lean_z, 0.0, lean_x))
	PlaceholderPalette.cylinder(pole, &"stone_dark", 0.09, 0.11, 0.10, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, 6)
	if absf(lean_x) < 0.01 and absf(lean_z) < 0.01:
		PlaceholderPalette.cylinder(pole, &"wood_dark", 0.032, 0.046, pole_h, Vector3(0.0, pole_h * 0.5, 0.0), Vector3.ZERO, 6)
	else:
		PlaceholderPalette.box(pole, &"wood_dark", Vector3(0.075, pole_h, 0.075), Vector3(0.0, pole_h * 0.5, 0.0))
	PlaceholderPalette.sphere(pole, &"gold_bright", 0.065, 0.13, Vector3(0.0, pole_h + 0.04, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(pole, &"gold", Vector3(0.11, 0.20, 0.05), Vector3(0.0, pole_h + 0.15, 0.0))
	var rot: Vector3 = Vector3(deg_to_rad(lean_z), 0.0, deg_to_rad(lean_x))
	var basis: Basis = Basis.from_euler(rot)
	var top: Vector3 = pos + basis * Vector3(0.0, pole_h - 0.06, 0.0)
	var facing: Vector3 = Vector3(sin(deg_to_rad(rot_y)), 0.0, cos(deg_to_rad(rot_y))) * 0.075
	add_hanging_banner(parent, top + facing, banner_w, banner_h, rot_y, emblem)

## Spoked cogwheel with rim torus, hub and teeth; axle along local Z, rot_y turns it.
static func add_cogwheel(parent: Node3D, pos: Vector3, radius: float, teeth: int = 10, thickness: float = 0.10, mat: StringName = &"bronze", hub_mat: StringName = &"iron_dark", rot_y: float = 0.0, spokes: int = 6) -> Node3D:
	var g := PlaceholderPalette.group(parent, "Cogwheel", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.cylinder(g, mat, radius * 0.82, radius * 0.82, thickness * 0.7, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 16)
	PlaceholderPalette.torus(g, hub_mat, radius * 0.74, radius * 0.94, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 16, 6)
	for i: int in range(teeth):
		var a: float = TAU * float(i) / float(teeth)
		PlaceholderPalette.box(g, mat, Vector3(radius * 0.26, radius * 0.28, thickness), Vector3(cos(a) * radius * 0.98, sin(a) * radius * 0.98, 0.0), Vector3(0.0, 0.0, rad_to_deg(a)))
	PlaceholderPalette.cylinder(g, hub_mat, radius * 0.24, radius * 0.24, thickness + 0.10, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.sphere(g, &"gold_bright", radius * 0.12, radius * 0.24, Vector3(0.0, 0.0, thickness * 0.5 + 0.09), Vector3.ZERO, 6, 3)
	for i: int in range(spokes):
		var a2: float = TAU * float(i) / float(spokes) + 0.26
		PlaceholderPalette.box(g, hub_mat, Vector3(radius * 0.11, radius * 0.62, thickness + 0.035), Vector3(cos(a2) * radius * 0.42, sin(a2) * radius * 0.42, 0.0), Vector3(0.0, 0.0, rad_to_deg(a2)))
	return g

## Short curling wisp of smoke puffs rising from a chimney top.
static func add_smoke(parent: Node3D, pos: Vector3, scale: float = 1.0, drift: Vector3 = Vector3.ZERO, puffs: int = 4) -> void:
	var d: Vector3 = drift if drift != Vector3.ZERO else Vector3(0.20, 0.0, -0.06)
	for i: int in range(puffs):
		var t: float = float(i)
		var r: float = (0.16 - 0.026 * t) * scale
		var p: Vector3 = pos + Vector3(d.x * t * scale, (0.10 + 0.23 * t) * scale, d.z * t * scale)
		PlaceholderPalette.sphere(parent, &"smoke", r, r * 1.5, p, Vector3(0.0, 24.0 * t, 0.0), 6, 3)

## Log leaning inward from a fire ring toward the fire centre.
static func add_teepee_log(parent: Node3D, base_pos: Vector3, azimuth_deg: float, tilt_deg: float, length: float, radius: float) -> void:
	var g := PlaceholderPalette.group(parent, "TeepeeLog", base_pos, Vector3(0.0, azimuth_deg, 0.0))
	var tilt: float = deg_to_rad(tilt_deg)
	var axis := Vector3(0.0, cos(tilt), -sin(tilt))
	var center: Vector3 = axis * (length * 0.5 - 0.02)
	PlaceholderPalette.cylinder(g, &"bark", radius, radius * 1.12, length, center, Vector3(-tilt_deg, 0.0, 0.0), 7)
	PlaceholderPalette.cylinder(g, &"log_end", radius * 0.86, radius * 0.86, 0.045, axis * (length - 0.03), Vector3(-tilt_deg, 0.0, 0.0), 7)
	PlaceholderPalette.cylinder(g, &"soot", radius * 1.06, radius * 1.06, length * 0.30, axis * (length * 0.80), Vector3(-tilt_deg, 0.0, 0.0), 7)

## Symmetric diagonal brace beam between two world points (square section).
static func add_beam(parent: Node3D, mat: StringName, from_pos: Vector3, to_pos: Vector3, thickness: float = 0.09) -> void:
	var delta: Vector3 = to_pos - from_pos
	var length: float = delta.length()
	if length < 0.001:
		return
	var mid: Vector3 = (from_pos + to_pos) * 0.5
	var node := PlaceholderPalette.box(parent, mat, Vector3(thickness, thickness, length), mid)
	var z_axis: Vector3 = delta / length
	var x_axis: Vector3 = Vector3.UP.cross(z_axis)
	if x_axis.length() < 0.01:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	node.basis = Basis(x_axis, y_axis, z_axis)

## Barrel helper with team-neutral wood staves, hoops, pale lid and plug.
static func add_barrel(parent: Node3D, pos: Vector3, radius: float = 0.24, height: float = 0.58) -> void:
	PlaceholderPalette.cylinder(parent, &"wood", radius, radius * 0.86, height * 0.40, pos + Vector3(0.0, height * 0.20, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"plank_light", radius * 1.06, radius * 1.06, height * 0.36, pos + Vector3(0.0, height * 0.50, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"wood", radius * 0.86, radius, height * 0.40, pos + Vector3(0.0, height * 0.80, 0.0), Vector3.ZERO, 8)
	for hoop_y: float in [0.28, 0.72]:
		PlaceholderPalette.cylinder(parent, &"iron_dark", radius * 0.99, radius * 0.99, height * 0.08, pos + Vector3(0.0, height * hoop_y, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"plank", radius * 0.84, radius * 0.84, 0.04, pos + Vector3(0.0, height + 0.01, 0.0), Vector3.ZERO, 8)

## Lean three-part window (frame, lit pane, sill) for dense facades with a mesh budget.
static func add_window_lite(parent: Node3D, pos: Vector3, w: float, h: float, rot_y: float = 0.0) -> void:
	var g := PlaceholderPalette.group(parent, "WindowLite", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(g, &"wood_dark", Vector3(w + 0.10, h + 0.10, 0.07), Vector3.ZERO)
	PlaceholderPalette.box(g, &"window_glow", Vector3(w, h, 0.08), Vector3(0.0, 0.0, 0.015))
	PlaceholderPalette.box(g, &"stone_dark", Vector3(w + 0.18, 0.07, 0.12), Vector3(0.0, -h * 0.5 - 0.06, 0.03))

## Lightweight iron-banded crate (body, lid, two bands) for mesh-budgeted props.
static func add_crate_lite(parent: Node3D, pos: Vector3, size: float, rot_y: float = 0.0) -> void:
	var g := PlaceholderPalette.group(parent, "CrateLite", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(g, &"wood", Vector3(size, size * 0.84, size), Vector3(0.0, size * 0.42, 0.0))
	PlaceholderPalette.box(g, &"plank", Vector3(size + 0.04, size * 0.14, size + 0.04), Vector3(0.0, size * 0.90, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(g, &"iron_dark", Vector3(size * 0.12, size * 0.86, size + 0.05), Vector3(side * size * 0.30, size * 0.42, 0.0))
