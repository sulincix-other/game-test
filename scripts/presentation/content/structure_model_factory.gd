class_name StructureModelFactory
extends RefCounted
## Builds primitive-only low-poly buildings and resource node placeholder models.
##
## Each builder returns a fresh Node3D centered on its footprint at x/z = 0 with
## the base resting on y = 0 and the readable front facing +Z. Models contain
## only Node3D / MeshInstance3D nodes: no scripts, no physics, no gameplay state.

## Watchtower is the tier-1 tower, so its 7.5 m original build is scaled to ~4.6 m
## to leave headroom for the taller Guard Tower (~5.2 m) and Ballista Tower (~5.6 m).
const WATCHTOWER_SCALE: float = 0.62


## Returns a new model for a known structure/resource key, or null if unknown.
static func build(key: StringName) -> Node3D:
	# Core fortifications and settlement halls live in split factories (visual pass).
	if BuildingCoreFortFactory.handles(key):
		return BuildingCoreFortFactory.build(key)
	if BuildingCoreHallFactory.handles(key):
		return BuildingCoreHallFactory.build(key)
	if SaplingModelFactory.is_known_key(key):
		return SaplingModelFactory.build(key)
	match key:
		&"building.house":
			return HouseStructureFactory.build()
		&"building.campfire":
			return _build_campfire()
		&"building.barracks":
			return _build_barracks()
		&"building.archery_range":
			return _build_archery_range()
		&"building.stable":
			return _build_stable()
		&"building.workshop":
			return _build_workshop()
		&"building.watchtower":
			return _build_watchtower()
		&"building.resource_camp":
			return _build_resource_camp()
		&"building.blacksmith":
			return _build_blacksmith()
		&"building.healing_shrine":
			return _build_healing_shrine()
		&"building.wooden_wall":
			return _build_wooden_wall()
		&"building.stone_wall":
			return _build_stone_wall()
		&"building.reinforced_wall":
			return _build_reinforced_wall()
		&"building.guard_tower":
			return _build_guard_tower()
		&"building.ballista_tower":
			return _build_ballista_tower()
		&"resource.wood":
			return _build_wood_resource()
		&"resource.stone":
			return _build_stone_resource()
		&"resource.gold":
			return _build_gold_resource()
		&"building.market", &"building.tavern", &"building.siege_foundry", &"building.command_post", &"building.university", &"building.grand_bastion", &"building.dock", &"resource.berry", &"resource.sheep", &"resource.deer", &"resource.boar", &"resource.fish":
			return FrontierStructureFactory.build(key)
		&"resource.tree_pine", &"resource.tree_oak", &"resource.tree_birch", &"resource.tree_maple", &"resource.stump":
			return ForestModelFactory.build(key)
		&"building.farm", &"building.mill", &"building.hunting_lodge", &"building.grand_armory", &"building.monastery", &"building.bazaar", &"building.great_wall", &"building.shipyard":
			return Wave2StructureFactory.build(key)
		&"building.dawnspire_sanctum", &"building.forgehold", &"building.wardengrove_lodge", &"building.caravanserai":
			return NationStructureFactory.build(key)
		_:
			push_warning("StructureModelFactory: unknown structure key '%s'." % String(key))
			return null


# --- Shared prop helpers ----------------------------------------------------

static func _new_root(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	return root


static func _add_crate(parent: Node3D, pos: Vector3, size: float, rot_y: float = 0.0, mat_id: StringName = &"wood") -> Node3D:
	var crate := PlaceholderPalette.group(parent, "Crate", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(crate, mat_id, Vector3(size, size, size), Vector3(0.0, size * 0.5, 0.0))
	PlaceholderPalette.box(crate, &"wood_dark", Vector3(size + 0.06, size * 0.12, size + 0.06), Vector3(0.0, size * 0.5, 0.0))
	# Iron corner straps and a pale stencil plate make crates read as cargo at RTS zoom.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(crate, &"wood_dark", Vector3(size * 0.11, size * 1.02, size + 0.045), Vector3(side * size * 0.43, size * 0.5, 0.0))
		PlaceholderPalette.box(crate, &"iron_dark", Vector3(size + 0.05, size * 0.10, size * 0.10), Vector3(0.0, size * 0.14, side * size * 0.52))
		PlaceholderPalette.box(crate, &"iron_dark", Vector3(size + 0.05, size * 0.10, size * 0.10), Vector3(0.0, size * 0.86, side * size * 0.52))
	PlaceholderPalette.box(crate, &"canvas_dark", Vector3(size * 0.34, size * 0.30, 0.03), Vector3(0.0, size * 0.56, size * 0.52))
	PlaceholderPalette.box(crate, &"team_blue", Vector3(size * 0.20, size * 0.07, 0.035), Vector3(0.0, size * 0.56, size * 0.535))
	return crate


static func _add_barrel(parent: Node3D, pos: Vector3, radius: float = 0.28, height: float = 0.66) -> void:
	# Bulged staves with two iron hoops, a pale lid and a bunghole plug.
	PlaceholderPalette.cylinder(parent, &"wood", radius, radius * 0.86, height * 0.40, pos + Vector3(0.0, height * 0.20, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"plank_light", radius * 1.06, radius * 1.06, height * 0.36, pos + Vector3(0.0, height * 0.50, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"wood", radius * 0.86, radius, height * 0.40, pos + Vector3(0.0, height * 0.80, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"iron_dark", radius * 0.98, radius * 0.98, height * 0.09, pos + Vector3(0.0, height * 0.28, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"iron_dark", radius * 0.98, radius * 0.98, height * 0.09, pos + Vector3(0.0, height * 0.72, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, &"log_end", radius * 0.84, radius * 0.84, 0.05, pos + Vector3(0.0, height + 0.015, 0.0), Vector3.ZERO, 8)


## Standing round archery target on a wooden post, facing +Z.
static func _add_target(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var target := PlaceholderPalette.group(parent, "Target", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(target, &"wood", Vector3(0.10, 1.25, 0.10), Vector3(0.0, 0.625, -0.04))
	PlaceholderPalette.box(target, &"wood_dark", Vector3(0.55, 0.10, 0.14), Vector3(0.0, 1.25, -0.06))
	PlaceholderPalette.cylinder(target, &"target_cream", 0.48, 0.48, 0.10, Vector3(0.0, 1.45, 0.02), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.cylinder(target, &"target_red", 0.34, 0.34, 0.12, Vector3(0.0, 1.45, 0.03), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.cylinder(target, &"target_cream", 0.20, 0.20, 0.14, Vector3(0.0, 1.45, 0.04), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.cylinder(target, &"target_red", 0.08, 0.08, 0.16, Vector3(0.0, 1.45, 0.05), Vector3(90.0, 0.0, 0.0), 6)
	return target


## Free-standing banner pole with a blue flag extending toward +X.
static func _add_banner(parent: Node3D, pos: Vector3, pole_height: float, flag_size: Vector2 = Vector2(0.82, 0.55), rot_y: float = 0.0) -> Node3D:
	var banner := PlaceholderPalette.group(parent, "Banner", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.045, 0.06, pole_height, Vector3(0.0, pole_height * 0.5, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.09, 0.20, Vector3(0.0, pole_height + 0.06, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"stone_dark", Vector3(0.30, 0.14, 0.30), Vector3(0.0, 0.07, 0.0))
	var flag_y: float = pole_height - flag_size.y * 0.5 - 0.10
	PlaceholderPalette.box(banner, &"wood_light", Vector3(flag_size.x + 0.14, 0.06, 0.06), Vector3(flag_size.x * 0.5 + 0.04, flag_y + flag_size.y * 0.5 + 0.04, 0.0))
	PlaceholderPalette.box(banner, &"team_blue", Vector3(flag_size.x, flag_size.y, 0.055), Vector3(flag_size.x * 0.5 + 0.04, flag_y, 0.0))
	PlaceholderPalette.box(banner, &"team_blue_dark", Vector3(flag_size.x * 0.30, flag_size.y * 0.96, 0.04), Vector3(flag_size.x * 0.22 + 0.04, flag_y, -0.035))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(flag_size.x * 0.36, flag_size.y * 0.16, 0.065), Vector3(flag_size.x * 0.56, flag_y, 0.0))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(flag_size.x * 0.16, flag_size.y * 0.74, 0.065), Vector3(flag_size.x * 0.46, flag_y, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(flag_size.x + 0.06, 0.07, 0.065), Vector3(flag_size.x * 0.5 + 0.04, flag_y - flag_size.y * 0.5, 0.0))
	PlaceholderPalette.prism(banner, &"team_blue", Vector3(flag_size.x * 0.54, flag_size.y * 0.42, 0.055), Vector3(flag_size.x * 0.31 + 0.04, flag_y - flag_size.y * 0.68, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(flag_size.x * 0.44, 0.055, 0.06), Vector3(flag_size.x * 0.28 + 0.04, flag_y - flag_size.y * 0.98, 0.0))
	return banner


## Framed window with a dark recess, warm emissive panes and a stone/wood sill.
static func _add_window(parent: Node3D, pos: Vector3, width: float, height: float, rot_y: float = 0.0, lit: bool = true, sill_mat: StringName = &"wood_dark") -> Node3D:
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
static func _add_brazier(parent: Node3D, pos: Vector3, scale: float = 1.0) -> Node3D:
	var brazier := PlaceholderPalette.group(parent, "Brazier", pos)
	for leg_index: int in range(3):
		var angle: float = TAU * float(leg_index) / 3.0
		PlaceholderPalette.box(brazier, &"iron_dark", Vector3(0.06, 0.56, 0.06) * scale, Vector3(sin(angle) * 0.13, 0.26, cos(angle) * 0.13) * scale, Vector3(rad_to_deg(cos(angle)) * 12.0, 0.0, rad_to_deg(sin(angle)) * -12.0))
	PlaceholderPalette.cylinder(brazier, &"iron_dark", 0.26 * scale, 0.16 * scale, 0.20 * scale, Vector3(0.0, 0.56, 0.0) * scale, Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(brazier, &"ember_red", 0.21 * scale, 0.21 * scale, 0.06 * scale, Vector3(0.0, 0.65, 0.0) * scale, Vector3.ZERO, 8)
	PlaceholderPalette.prism(brazier, &"flame_orange", Vector3(0.30, 0.40, 0.30) * scale, Vector3(0.0, 0.86, 0.0) * scale)
	PlaceholderPalette.prism(brazier, &"flame_yellow", Vector3(0.18, 0.34, 0.18) * scale, Vector3(0.02, 0.90, 0.01) * scale, Vector3(0.0, 24.0, 0.0))
	return brazier


## Tied burlap supply sack.
static func _add_sack(parent: Node3D, pos: Vector3, radius: float = 0.24, mat_id: StringName = &"canvas") -> void:
	PlaceholderPalette.sphere(parent, mat_id, radius, radius * 1.7, pos + Vector3(0.0, radius * 0.78, 0.0), Vector3(0.0, 0.0, 0.0), 6, 3)
	PlaceholderPalette.cylinder(parent, mat_id, radius * 0.28, radius * 0.42, radius * 0.5, pos + Vector3(0.0, radius * 1.62, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.torus(parent, &"leather_dark", radius * 0.2, radius * 0.34, pos + Vector3(0.0, radius * 1.55, 0.0), Vector3.ZERO, 8, 4)


# --- Buildings --------------------------------------------------------------

static func _build_campfire() -> Node3D:
	var root := _new_root("CampfireBuildingModel")
	# Double ring of chunky fire stones with moss flecks on the outer ring.
	for index: int in range(9):
		var angle: float = TAU * float(index) / 9.0
		var stone_pos := Vector3(cos(angle) * 0.64, 0.12, sin(angle) * 0.64)
		PlaceholderPalette.sphere(root, &"rock_light" if index % 3 == 0 else (&"rock" if index % 2 == 0 else &"stone_dark"), 0.19 + 0.025 * float(index % 2), 0.34, stone_pos, Vector3(0.0, rad_to_deg(angle) + 18.0, 0.0), 6, 2)
	for index: int in range(4):
		var inner_angle: float = TAU * (float(index) + 0.5) / 4.0
		PlaceholderPalette.sphere(root, &"stone_dark", 0.15, 0.26, Vector3(cos(inner_angle) * 0.36, 0.09, sin(inner_angle) * 0.36), Vector3(0.0, rad_to_deg(inner_angle), 0.0), 6, 2)
	# Glowing ember bed and ash patch.
	PlaceholderPalette.cylinder(root, &"soot", 0.40, 0.44, 0.07, Vector3(0.0, 0.035, 0.0), Vector3.ZERO, 9)
	PlaceholderPalette.cylinder(root, &"ember_red", 0.26, 0.30, 0.07, Vector3(0.0, 0.07, 0.0), Vector3.ZERO, 8)
	# Criss-crossed charred logs with pale cut ends poking out.
	for yaw: float in [-52.0, 50.0, 0.0, 104.0]:
		PlaceholderPalette.cylinder(root, &"wood_dark", 0.08, 0.095, 1.02, Vector3(0.0, 0.19, 0.0), Vector3(90.0, yaw, 0.0), 6)
		var end_x: float = sin(deg_to_rad(yaw)) * 0.52
		var end_z: float = cos(deg_to_rad(yaw)) * 0.52
		PlaceholderPalette.cylinder(root, &"bark", 0.075, 0.075, 0.07, Vector3(end_x, 0.19, end_z), Vector3(90.0, yaw + 90.0, 0.0), 6)
	# Layered flame prisms and floating ember sparks.
	PlaceholderPalette.prism(root, &"flame_red", Vector3(0.62, 0.74, 0.62), Vector3(0.0, 0.56, 0.0))
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.44, 0.86, 0.44), Vector3(0.05, 0.74, 0.02), Vector3(0.0, 22.0, 0.0))
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.26, 0.62, 0.26), Vector3(-0.22, 0.62, 0.08), Vector3(0.0, 40.0, 14.0))
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.24, 0.66, 0.24), Vector3(-0.02, 0.76, -0.02), Vector3(0.0, 40.0, 0.0))
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.13, 0.42, 0.13), Vector3(0.02, 0.72, 0.04), Vector3(0.0, 14.0, 0.0))
	for spark: Vector3 in [Vector3(0.22, 1.28, 0.05), Vector3(-0.18, 1.42, -0.10), Vector3(0.05, 1.58, 0.12), Vector3(-0.06, 1.20, 0.20)]:
		PlaceholderPalette.sphere(root, &"flame_yellow", 0.045, 0.10, spark, Vector3.ZERO, 5, 2)
	# Chopping block with axe, firewood bundle and two log benches beside the ring.
	PlaceholderPalette.cylinder(root, &"bark", 0.20, 0.22, 0.34, Vector3(1.22, 0.17, 0.20), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"log_end", 0.185, 0.185, 0.05, Vector3(1.22, 0.355, 0.20), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.055, 0.60, 0.055), Vector3(1.28, 0.60, 0.20), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.24, 0.17, 0.07), Vector3(1.15, 0.42, 0.20), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.08, 0.23, 0.05), Vector3(1.00, 0.38, 0.20), Vector3(0.0, 0.0, -22.0))
	for log_i: int in range(3):
		PlaceholderPalette.cylinder(root, &"bark", 0.105, 0.105, 0.82, Vector3(1.05 + 0.10 * float(log_i), 0.10 + 0.18 * float(log_i >= 2), 0.78 + 0.02 * float(log_i)), Vector3(0.0, 12.0, 90.0), 6)
		PlaceholderPalette.cylinder(root, &"log_end", 0.09, 0.09, 0.05, Vector3(1.46 + 0.10 * float(log_i), 0.10 + 0.18 * float(log_i >= 2), 0.86 + 0.02 * float(log_i)), Vector3(0.0, 12.0, 90.0), 6)
	for bench: Vector3 in [Vector3(-0.25, 0.16, 1.12), Vector3(-1.10, 0.16, -0.55)]:
		PlaceholderPalette.cylinder(root, &"bark", 0.16, 0.18, 1.05, bench, Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.145, 0.145, 0.06, bench + Vector3(0.54, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.145, 0.145, 0.06, bench + Vector3(-0.54, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 7)
	# Small blue pennant planted behind the ring.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.045, 1.25, Vector3(-1.55, 0.62, -0.35), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 0.26, 0.045), Vector3(-1.33, 1.08, -0.35))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.05, 0.055), Vector3(-1.33, 0.93, -0.35))
	return root


static func _build_barracks() -> Node3D:
	var root := _new_root("BarracksBuildingModel")
	# Stone plinth, steps and timber-framed hall.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(5.4, 0.30, 5.6), Vector3(0.0, 0.15, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.9, 0.18, 0.7), Vector3(0.0, 0.09, 3.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.5, 0.18, 0.5), Vector3(0.0, 0.27, 2.85))
	PlaceholderPalette.box(root, &"plank", Vector3(4.4, 2.1, 4.4), Vector3(0.0, 1.35, 0.0))
	for x: float in [-2.08, 2.08]:
		for z: float in [-2.08, 2.08]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.26, 2.2, 0.26), Vector3(x, 1.40, z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.55, 0.20, 0.24), Vector3(0.0, 2.36, 2.12))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.24, 0.20, 4.55), Vector3(2.15, 2.36, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.24, 0.20, 4.55), Vector3(-2.15, 2.36, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.10, 1.55, 0.10), Vector3(0.0, 1.10, 2.23))
	PlaceholderPalette.box(root, &"gold", Vector3(1.20, 0.12, 0.12), Vector3(0.0, 1.93, 2.24))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.50, 0.50, 0.08), Vector3(-1.42, 1.55, 2.22))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.50, 0.50, 0.08), Vector3(1.42, 1.55, 2.22))
	# Steep slate roof with ridge beam and blue/gold gable emblem.
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(5.3, 1.85, 5.3), Vector3(0.0, 3.32, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.22, 0.18, 5.42), Vector3(0.0, 4.25, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.56, 0.56, 0.08), Vector3(0.0, 3.28, 2.66), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.24, 0.09), Vector3(0.0, 3.28, 2.67), Vector3(0.0, 0.0, 45.0))
	# Raised blue banner and supply barrels out front.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.95, 0.28, 0.65), Vector3(2.25, 0.14, 2.75))
	_add_banner(root, Vector3(2.25, 0.28, 2.75), 3.3, Vector2(0.80, 0.52), 0.0)
	_add_barrel(root, Vector3(-2.15, 0.0, 2.50), 0.29, 0.62)
	_add_barrel(root, Vector3(-1.55, 0.0, 2.90), 0.25, 0.54)
	# Beauty pass: timber studs and braces, lit flanking windows, door hardware, shingle bands.
	for stud_x: float in [-1.78, -0.64, 0.64, 1.78]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 2.10, 0.10), Vector3(stud_x, 1.35, 2.23))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.5, 0.14, 0.11), Vector3(0.0, 1.62, 2.23))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.36, 0.34, 0.05), Vector3(side * 1.42, 1.55, 2.26))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.42, 0.06, 0.075), Vector3(side * 1.42, 1.55, 2.275))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.06, 0.38, 0.075), Vector3(side * 1.42, 1.55, 2.275))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.58, 0.08, 0.10), Vector3(side * 1.42, 1.32, 2.27))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.07, 0.06), Vector3(side * 0.34, 1.62, 2.30))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.07, 0.06), Vector3(side * 0.34, 0.80, 2.30))
	# Slate shingle courses on the front roof slope, gold ridge finials and stepped gable trim.
	for course_y: float in [2.98, 3.46, 3.92]:
		var course_z: float = (4.25 - course_y) * 1.432
		PlaceholderPalette.box(root, &"stone_dark", Vector3(5.10, 0.085, 0.22), Vector3(0.0, course_y, course_z + 0.02), Vector3(35.0, 0.0, 0.0))
	for ridge_end: float in [-2.72, 2.72]:
		PlaceholderPalette.sphere(root, &"gold", 0.13, 0.24, Vector3(0.0, 4.28, ridge_end), Vector3.ZERO, 6, 3)
	# Weapon rack along the right wall: spear, sword, axe and a spare shield.
	var rack := PlaceholderPalette.group(root, "WeaponRack", Vector3(2.42, 0.30, 0.55), Vector3(0.0, 90.0, 0.0))
	PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.10, 1.20, 0.10), Vector3(-0.62, 0.60, 0.0))
	PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.10, 1.20, 0.10), Vector3(0.62, 0.60, 0.0))
	PlaceholderPalette.box(rack, &"wood", Vector3(1.38, 0.10, 0.12), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(rack, &"wood", Vector3(1.38, 0.10, 0.12), Vector3(0.0, 0.36, 0.0))
	for spear_x: float in [-0.42, -0.10]:
		PlaceholderPalette.cylinder(rack, &"wood_light", 0.03, 0.035, 1.52, Vector3(spear_x, 0.82, 0.04), Vector3.ZERO, 5)
		PlaceholderPalette.prism(rack, &"steel_light", Vector3(0.10, 0.26, 0.05), Vector3(spear_x, 1.68, 0.04))
	PlaceholderPalette.box(rack, &"steel_light", Vector3(0.09, 0.76, 0.045), Vector3(0.22, 0.86, 0.05))
	PlaceholderPalette.box(rack, &"gold", Vector3(0.28, 0.07, 0.07), Vector3(0.22, 1.22, 0.05))
	PlaceholderPalette.cylinder(rack, &"team_blue", 0.24, 0.24, 0.06, Vector3(0.46, 0.74, 0.06), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(rack, &"gold", 0.19, 0.27, Vector3(0.46, 0.74, 0.09), Vector3(90.0, 0.0, 0.0), 9, 4)
	# Padded training dummy beside the steps.
	var dummy := PlaceholderPalette.group(root, "TrainingDummy", Vector3(-2.55, 0.0, 3.10), Vector3(0.0, 18.0, 0.0))
	PlaceholderPalette.cylinder(dummy, &"wood_dark", 0.09, 0.11, 1.62, Vector3(0.0, 0.81, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.box(dummy, &"wood_dark", Vector3(1.02, 0.10, 0.10), Vector3(0.0, 1.26, 0.0))
	PlaceholderPalette.cylinder(dummy, &"canvas_dark", 0.24, 0.27, 0.72, Vector3(0.0, 1.04, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(dummy, &"canvas", 0.17, 0.32, Vector3(0.0, 1.58, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.torus(dummy, &"target_red", 0.22, 0.285, Vector3(0.0, 1.04, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.torus(dummy, &"target_red", 0.12, 0.17, Vector3(0.0, 1.58, 0.0), Vector3.ZERO, 8, 4)
	return root


static func _build_archery_range() -> Node3D:
	var root := _new_root("ArcheryRangeBuildingModel")
	# Open-front shelter with a red gabled roof.
	for x: float in [-1.85, 1.85]:
		for z: float in [-2.25, 0.05]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.18, 2.3, 0.18), Vector3(x, 1.15, z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.0, 0.16, 0.18), Vector3(0.0, 2.36, 0.05))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.0, 0.16, 0.18), Vector3(0.0, 2.36, -2.25))
	PlaceholderPalette.box(root, &"plank", Vector3(3.6, 1.8, 0.12), Vector3(0.0, 1.25, -2.28))
	PlaceholderPalette.prism(root, &"roof_red", Vector3(4.7, 1.05, 3.05), Vector3(0.0, 2.97, -1.10))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.16, 0.14, 3.12), Vector3(0.0, 3.50, -1.10))
	# Rack wall with two hung bows and a supply table.
	PlaceholderPalette.cylinder(root, &"wood_light", 0.05, 0.05, 1.5, Vector3(-0.9, 1.45, -2.16), Vector3.ZERO, 5)
	PlaceholderPalette.cylinder(root, &"wood_light", 0.05, 0.05, 1.5, Vector3(0.9, 1.45, -2.16), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"wood", Vector3(2.0, 0.12, 0.65), Vector3(0.0, 0.92, -0.55))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.9, 0.12), Vector3(-0.8, 0.45, -0.55))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.9, 0.12), Vector3(0.8, 0.45, -0.55))
	# Two standing targets out in the lane.
	_add_target(root, Vector3(-1.25, 0.0, 1.65), 10.0)
	_add_target(root, Vector3(1.35, 0.0, 1.35), -12.0)
	# Straw bale, arrow crate and a small blue pennant.
	PlaceholderPalette.box(root, &"hay", Vector3(0.85, 0.45, 0.55), Vector3(-1.95, 0.225, 1.80), Vector3(0.0, 20.0, 0.0))
	_add_crate(root, Vector3(2.25, 0.0, 2.0), 0.55, -18.0)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.045, 0.045, 1.15, Vector3(1.85, 2.90, 0.05), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.56, 0.34, 0.045), Vector3(2.15, 3.28, 0.05))
	# Beauty pass: thatched roof courses, painted eave board, bow rack and arrow bundles.
	for eave_side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.16, 2.30, 0.16), Vector3(eave_side * 1.98, 1.15, -0.72))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.86, 0.12), Vector3(eave_side * 1.62, 2.02, -0.72), Vector3(0.0, 0.0, eave_side * 32.0))
	for strap_x: float in [-1.42, 0.0, 1.42]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 0.92, 0.08), Vector3(strap_x, 3.06, 0.46), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(4.78, 0.10, 0.12), Vector3(0.0, 2.42, 0.42))
	PlaceholderPalette.box(root, &"gold", Vector3(4.78, 0.10, 0.12), Vector3(0.0, 2.42, -2.62))
	# Hanging bows and quivers on the back rack wall.
	for rack_x: float in [-1.25, 1.25]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.92, 0.07), Vector3(rack_x - 0.16, 1.62, -2.16), Vector3(0.0, 0.0, 14.0))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.78, 0.07), Vector3(rack_x - 0.02, 1.44, -2.16), Vector3(0.0, 0.0, -20.0))
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.025, 1.50, 0.025), Vector3(rack_x - 0.10, 1.60, -2.14))
		PlaceholderPalette.box(root, &"gold", Vector3(0.11, 0.08, 0.10), Vector3(rack_x - 0.10, 1.98, -2.16))
		PlaceholderPalette.box(root, &"leather", Vector3(0.20, 0.55, 0.18), Vector3(rack_x + 0.34, 1.30, -2.14), Vector3(0.0, 0.0, 12.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.18, 0.14, 0.17), Vector3(rack_x + 0.30, 1.60, -2.14), Vector3(0.0, 0.0, 12.0))
	# Arrow bundles, straw bales and a small barrel by the targets.
	for arrow_i: int in range(4):
		var arrow_x: float = 1.86 + 0.07 * float(arrow_i)
		PlaceholderPalette.cylinder(root, &"wood_light", 0.022, 0.022, 0.78, Vector3(arrow_x, 0.34, 2.34 + 0.05 * float(arrow_i)), Vector3(0.0, 0.0, 8.0), 5)
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.09, 0.12, 0.03), Vector3(arrow_x + 0.06, 0.70, 2.34 + 0.05 * float(arrow_i)), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.13, 0.13, 0.30, Vector3(2.02, 0.15, 2.42), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"hay", Vector3(0.86, 0.42, 0.54), Vector3(0.78, 0.21, 2.42), Vector3(0.0, -14.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.45, 0.57), Vector3(0.70, 0.21, 2.42), Vector3(0.0, -14.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.45, 0.57), Vector3(0.88, 0.21, 2.42), Vector3(0.0, -14.0, 0.0))
	_add_sack(root, Vector3(-2.62, 0.0, 0.72), 0.24)
	# Warm hanging lantern on the front post.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.34, 0.07, 0.07), Vector3(2.02, 2.22, 0.05))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.15, 0.20, 0.15), Vector3(2.16, 2.08, 0.05))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.10, 0.14, 0.16), Vector3(2.16, 2.08, 0.05))
	return root


static func _build_stable() -> Node3D:
	var root := _new_root("StableBuildingModel")
	# Stone footing and roofed timber stall.
	PlaceholderPalette.box(root, &"stone", Vector3(4.6, 0.26, 2.8), Vector3(0.0, 0.13, -0.85))
	for x: float in [-2.05, 2.05]:
		for z: float in [-2.0, 0.25]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.20, 2.2, 0.20), Vector3(x, 1.30, z))
	PlaceholderPalette.box(root, &"plank", Vector3(4.0, 1.8, 0.14), Vector3(0.0, 1.16, -2.02))
	PlaceholderPalette.box(root, &"plank", Vector3(0.14, 1.8, 2.2), Vector3(-2.06, 1.16, -0.88))
	PlaceholderPalette.box(root, &"plank", Vector3(0.14, 1.8, 2.2), Vector3(2.06, 1.16, -0.88))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 1.6, 2.1), Vector3(-0.75, 1.05, -0.88))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 1.6, 2.1), Vector3(0.75, 1.05, -0.88))
	PlaceholderPalette.box(root, &"hay", Vector3(1.2, 0.5, 0.5), Vector3(0.0, 0.52, 0.15))
	PlaceholderPalette.prism(root, &"roof_green", Vector3(4.9, 1.25, 3.4), Vector3(0.0, 3.00, -0.85))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 0.15, 3.5), Vector3(0.0, 3.62, -0.85))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.40, 0.40, 0.08), Vector3(0.0, 3.05, 0.88), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.17, 0.17, 0.09), Vector3(0.0, 3.05, 0.89), Vector3(0.0, 0.0, 45.0))
	# Paddock fence with an open center gate and a feed trough.
	for x: float in [-2.40, -0.90, 0.90, 2.40]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 0.82, 0.13), Vector3(x, 0.41, 1.85))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(1.55, 0.10, 0.08), Vector3(side * 1.65, 0.58, 1.85))
		PlaceholderPalette.box(root, &"wood_light", Vector3(1.55, 0.10, 0.08), Vector3(side * 1.65, 0.30, 1.85))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.10, 1.75), Vector3(side * 2.40, 0.58, 1.0))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.10, 1.75), Vector3(side * 2.40, 0.30, 1.0))
	PlaceholderPalette.box(root, &"wood", Vector3(1.1, 0.32, 0.42), Vector3(1.60, 0.16, 1.25))
	PlaceholderPalette.box(root, &"water_blue", Vector3(0.94, 0.05, 0.28), Vector3(1.60, 0.30, 1.25))
	PlaceholderPalette.box(root, &"log_end", Vector3(0.06, 0.35, 0.44), Vector3(1.06, 0.175, 1.25))
	PlaceholderPalette.box(root, &"log_end", Vector3(0.06, 0.35, 0.44), Vector3(2.14, 0.175, 1.25))
	# Beauty pass: a bay horse resting in the right stall, hay and bucket in the left.
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.62, 0.66, 1.20), Vector3(1.38, 1.02, -0.95))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.34, 0.74, 0.40), Vector3(1.34, 1.38, -0.24), Vector3(34.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.26, 0.28, 0.50), Vector3(1.30, 1.62, 0.12), Vector3(22.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.20, 0.16, 0.22), Vector3(1.29, 1.53, 0.34), Vector3(22.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.10, 0.58, 0.16), Vector3(1.34, 1.50, -0.34), Vector3(34.0, 0.0, 0.0))
	for ear_side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, &"horse_bay", Vector3(0.07, 0.15, 0.06), Vector3(1.30 + ear_side * 0.09, 1.82, 0.02), Vector3(-8.0, 0.0, ear_side * -10.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(1.30 + ear_side * 0.12, 1.68, 0.22))
	for leg_side: float in [-1.0, 1.0]:
		for leg_z: float in [-1.36, -0.58]:
			PlaceholderPalette.box(root, &"horse_dark", Vector3(0.15, 0.74, 0.17), Vector3(1.38 + leg_side * 0.20, 0.37, leg_z))
			PlaceholderPalette.box(root, &"steel_dark", Vector3(0.18, 0.10, 0.20), Vector3(1.38 + leg_side * 0.20, 0.05, leg_z + 0.02))
	PlaceholderPalette.box(root, &"leather", Vector3(0.66, 0.08, 0.52), Vector3(1.38, 1.36, -0.92))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.70, 0.05, 0.56), Vector3(1.38, 1.31, -0.92))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.26, 0.34, 0.04), Vector3(1.38, 0.98, -0.33))
	PlaceholderPalette.box(root, &"gold", Vector3(0.28, 0.06, 0.05), Vector3(1.38, 1.18, -0.33))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.10, 0.44, 0.12), Vector3(1.38, 1.02, -1.58), Vector3(-18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hay", Vector3(0.62, 0.36, 0.70), Vector3(-1.38, 0.20, -1.20))
	PlaceholderPalette.box(root, &"hay", Vector3(0.52, 0.34, 0.58), Vector3(-1.36, 0.54, -1.24), Vector3(0.0, 14.0, 0.0))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.16, 0.13, 0.32, Vector3(-1.36, 0.16, -0.22), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"water_blue", 0.13, 0.13, 0.04, Vector3(-1.36, 0.30, -0.22), Vector3.ZERO, 7)
	# Shingle courses, gold eave rods, ridge finials and a horseshoe sign.
	for course_y: float in [2.78, 3.16]:
		var course_z: float = (3.62 - course_y) * 1.285
		PlaceholderPalette.box(root, &"wood_dark", Vector3(4.72, 0.07, 0.24), Vector3(0.0, course_y, course_z + 0.02), Vector3(37.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"roof_green", Vector3(4.70, 0.06, 0.20), Vector3(0.0, course_y + 0.07, course_z - 0.08), Vector3(37.0, 0.0, 0.0))
	for eave_side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.08, 3.44), Vector3(eave_side * 2.46, 2.40, -0.85))
	for ridge_end: float in [-2.62, 0.92]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.11, 0.20, Vector3(0.0, 3.66, ridge_end), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.08, 0.30), Vector3(-2.06, 2.02, 0.30))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.15, 0.22, 0.15), Vector3(-2.16, 1.84, 0.30))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.16, 0.16, 0.10), Vector3(-2.16, 1.84, 0.30))
	_add_sack(root, Vector3(2.20, 0.0, 1.48), 0.22)
	PlaceholderPalette.box(root, &"hay", Vector3(0.78, 0.44, 0.52), Vector3(-2.32, 0.22, 1.55), Vector3(0.0, 38.0, 0.0))
	return root


static func _build_workshop() -> Node3D:
	var root := _new_root("WorkshopBuildingModel")
	# Stone ground floor with light corner stones; timber upper storey.
	PlaceholderPalette.box(root, &"stone", Vector3(4.4, 1.5, 3.8), Vector3(0.0, 0.75, 0.0))
	for x: float in [-2.08, 2.08]:
		for z: float in [-1.78, 1.78]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.42, 1.5, 0.42), Vector3(x, 0.75, z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.85, 0.16, 4.25), Vector3(0.0, 1.54, 0.0))
	PlaceholderPalette.box(root, &"plank", Vector3(4.55, 1.3, 3.95), Vector3(0.0, 2.22, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.85, 0.16, 4.25), Vector3(0.0, 2.90, 0.0))
	for x: float in [-2.22, 2.22]:
		for z: float in [-1.93, 1.93]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.2, 1.3, 0.2), Vector3(x, 2.22, z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.15, 1.25, 0.10), Vector3(0.0, 0.64, 1.92))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.45, 0.16, 0.16), Vector3(0.0, 1.31, 1.94))
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(5.4, 1.45, 4.8), Vector3(0.0, 3.66, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.2, 0.16, 4.92), Vector3(0.0, 4.40, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.46, 0.08), Vector3(0.0, 3.62, 2.42), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.20, 0.20, 0.09), Vector3(0.0, 3.62, 2.43), Vector3(0.0, 0.0, 45.0))
	# Hoist crane with hanging cargo crate.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.10, 0.13, 4.6, Vector3(2.45, 2.3, 1.35), Vector3.ZERO, 6)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.15, 0.15, 2.1), Vector3(2.45, 4.42, 1.85))
	PlaceholderPalette.box(root, &"wood", Vector3(0.11, 0.11, 1.45), Vector3(2.45, 3.92, 1.78), Vector3(42.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.04, 1.05, 0.04), Vector3(2.45, 3.85, 2.78))
	_add_crate(root, Vector3(2.45, 2.20, 2.78), 0.6, 20.0, &"wood_light")
	# Stump and anvil beside the door.
	PlaceholderPalette.cylinder(root, &"bark", 0.30, 0.32, 0.48, Vector3(-2.40, 0.24, 2.35), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.58, 0.22, 0.28), Vector3(-2.40, 0.60, 2.35))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.14, 0.18), Vector3(-2.05, 0.64, 2.35))
	# Beauty pass: plaster infill with timber studs, lit windows, shingles, gear and yard props.
	PlaceholderPalette.box(root, &"plaster", Vector3(4.30, 1.14, 0.07), Vector3(0.0, 2.22, 2.00))
	PlaceholderPalette.box(root, &"plaster_dark", Vector3(0.07, 1.14, 3.70), Vector3(2.28, 2.22, 0.0))
	PlaceholderPalette.box(root, &"plaster_dark", Vector3(0.07, 1.14, 3.70), Vector3(-2.28, 2.22, 0.0))
	for stud_x: float in [-1.62, -0.54, 0.54, 1.62]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 1.28, 0.10), Vector3(stud_x, 2.22, 2.02))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.66, 0.14, 0.12), Vector3(0.0, 2.64, 2.02))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.66, 0.14, 0.12), Vector3(0.0, 1.80, 2.02))
	for side: float in [-1.0, 1.0]:
		# Lit upper windows with cross mullions and sills; lower stone windows with iron lintels.
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.34, 0.40, 0.05), Vector3(side * 1.12, 2.26, 2.05))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.46, 0.075), Vector3(side * 1.12, 2.26, 2.06))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.42, 0.07, 0.075), Vector3(side * 1.12, 2.26, 2.06))
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.46, 0.56, 0.05), Vector3(side * 1.45, 0.86, 1.93))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.60, 0.10, 0.10), Vector3(side * 1.45, 1.20, 1.95))
		# Side wall upper window and timber brace.
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.05, 0.40, 0.34), Vector3(side * 2.31, 2.26, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.12, 1.32), Vector3(side * 2.30, 2.66, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.12, 1.32), Vector3(side * 2.30, 1.80, 0.0))
		PlaceholderPalette.sphere(root, &"leaf_green", 0.13, 0.22, Vector3(side * 1.36, 0.64, 2.02))
	# Shingle courses, gold eave rods, gable clock emblem and ridge finials.
	for course_y: float in [3.34, 3.80]:
		var course_z: float = (4.40 - course_y) * 1.655
		PlaceholderPalette.box(root, &"stone_dark", Vector3(5.16, 0.085, 0.24), Vector3(0.0, course_y, course_z + 0.02), Vector3(36.0, 0.0, 0.0))
	for ridge_end: float in [-2.46, 2.46]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.11, 0.20, Vector3(0.0, 4.44, ridge_end), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(root, &"gold", 0.34, 0.34, 0.08, Vector3(-0.95, 3.92, 2.10), Vector3(45.0, 0.0, 0.0), 10)
	PlaceholderPalette.cylinder(root, &"cloth_cream", 0.26, 0.26, 0.09, Vector3(-0.95, 3.94, 2.12), Vector3(45.0, 0.0, 0.0), 10)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.05, 0.20, 0.10), Vector3(-0.95, 3.98, 2.15), Vector3(0.0, 0.0, 28.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.05, 0.16, 0.10), Vector3(-0.90, 3.93, 2.16), Vector3(0.0, 0.0, -64.0))
	# Yard: brass hoist gear, lumber stack, tool rack and coal bin.
	var gear_a := PlaceholderPalette.group(root, "GearA", Vector3(1.94, 1.28, 1.97))
	PlaceholderPalette.cylinder(gear_a, &"bronze", 0.26, 0.26, 0.09, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.cylinder(gear_a, &"iron_dark", 0.09, 0.09, 0.12, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 6)
	for tooth: int in range(4):
		var tooth_angle: float = TAU * float(tooth) / 4.0 + 0.4
		PlaceholderPalette.box(gear_a, &"bronze", Vector3(0.13, 0.13, 0.085), Vector3(cos(tooth_angle) * 0.29, sin(tooth_angle) * 0.29, 0.0), Vector3(0.0, 0.0, rad_to_deg(tooth_angle)))
	for log_i: int in range(2):
		PlaceholderPalette.cylinder(root, &"plank_light", 0.11, 0.11, 1.30, Vector3(2.86, 0.11 + 0.19 * float(log_i), -1.55 + 0.22 * float(log_i)), Vector3(90.0, 0.0, 0.0), 6)
		PlaceholderPalette.cylinder(root, &"log_end", 0.095, 0.095, 0.05, Vector3(2.86, 0.11 + 0.19 * float(log_i), -0.87 + 0.22 * float(log_i)), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.20, 0.10), Vector3(2.82, 0.60, 2.18))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.20, 0.10), Vector3(3.28, 0.60, 2.18))
	PlaceholderPalette.box(root, &"wood", Vector3(0.60, 0.10, 0.12), Vector3(3.05, 1.06, 2.18))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.24, 0.12, 0.07), Vector3(2.96, 0.94, 2.25))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.06, 0.60, 0.06), Vector3(2.96, 0.72, 2.25))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.06, 0.54, 0.05), Vector3(3.18, 0.72, 2.25), Vector3(0.0, 0.0, 24.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.20, 0.07, 0.07), Vector3(3.26, 0.98, 2.25))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.0, 0.34, 0.60), Vector3(2.90, 0.17, 1.26))
	PlaceholderPalette.sphere(root, &"soot", 0.27, 0.34, Vector3(2.90, 0.40, 1.26), Vector3(0.0, 24.0, 0.0), 6, 2)
	return root


static func _build_watchtower() -> Node3D:
	var root := _new_root("WatchtowerBuildingModel")
	# Stone plinth and tapering stone shaft with light bands.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.3, 0.6, 3.3), Vector3(0.0, 0.3, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(2.35, 3.2, 2.35), Vector3(0.0, 2.2, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.52, 0.26, 2.52), Vector3(0.0, 2.05, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.52, 0.26, 2.52), Vector3(0.0, 3.62, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.82, 1.35, 0.10), Vector3(0.0, 1.28, 1.18))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.04, 0.20, 0.16), Vector3(0.0, 2.04, 1.18))
	# Timber gallery on struts.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.3, 0.22, 3.3), Vector3(0.0, 3.94, 0.0))
	for x: float in [-1.42, 1.42]:
		for z: float in [-1.42, 1.42]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.16, 0.62, 0.16), Vector3(x, 3.52, z))
	# Lookout cabin with railing and window slit.
	PlaceholderPalette.box(root, &"plank", Vector3(2.2, 1.5, 2.2), Vector3(0.0, 4.80, 0.0))
	for x: float in [-1.08, 1.08]:
		for z: float in [-1.08, 1.08]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 1.5, 0.18), Vector3(x, 4.80, z))
	for z: float in [-1.6, 1.6]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(3.3, 0.11, 0.11), Vector3(0.0, 5.12, z))
	for x: float in [-1.6, 1.6]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.11, 0.11, 3.3), Vector3(x, 5.12, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.72, 0.52, 0.06), Vector3(0.0, 4.92, 1.11))
	# Red pitched roof, ridge beam and blue watch flag.
	PlaceholderPalette.prism(root, &"roof_red", Vector3(3.5, 1.15, 3.5), Vector3(0.0, 6.13, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 0.15, 3.6), Vector3(0.0, 6.74, 0.0))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.04, 0.045, 0.72, Vector3(0.0, 7.10, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.62, 0.36, 0.045), Vector3(0.34, 7.24, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.65, 0.06, 0.055), Vector3(0.34, 7.05, 0.0))
	# Beauty pass: quoin blocks, lit arrow windows, hanging shields, ladder and gallery brazier.
	for quoin_z: float in [-1.02, 0.0, 1.02]:
		for side: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.30, 0.36, 0.30), Vector3(side * 1.18, 2.95, quoin_z))
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.30, 0.30, 0.30), Vector3(side * 1.18, 1.35, quoin_z))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.16, 0.44, 0.07), Vector3(side * 1.20, 2.62, 0.0))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.52, 0.05), Vector3(side * 1.21, 2.62, 0.0))
		PlaceholderPalette.cylinder(root, &"team_blue", 0.30, 0.30, 0.07, Vector3(side * 1.30, 3.10, 0.44), Vector3(0.0, 0.0, 90.0), 9)
		PlaceholderPalette.torus(root, &"gold", 0.24, 0.32, Vector3(side * 1.34, 3.10, 0.44), Vector3(0.0, 0.0, 90.0), 9, 4)
		PlaceholderPalette.cylinder(root, &"gold_bright", 0.08, 0.08, 0.07, Vector3(side * 1.36, 3.10, 0.44), Vector3(0.0, 0.0, 90.0), 6)
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.13, 0.14, 2.30), Vector3(side * 1.28, 4.24, 0.0))
		for rung_y: float in [4.44, 4.64, 4.84]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 0.07, 0.12), Vector3(side * 1.28, rung_y, -1.05))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.32, 0.44, 0.07), Vector3(0.0, 4.90, 1.12))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.42, 0.08, 0.10), Vector3(0.0, 4.64, 1.13))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.08, 0.50, 0.09), Vector3(0.0, 4.90, 1.13))
	_add_brazier(root, Vector3(-1.30, 4.10, 1.05), 0.72)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.14, Vector3(0.0, 6.86, 0.0))
	# Baseline Watchtower sits below the Guard/Ballista tower upgrade tiers.
	root.scale = Vector3.ONE * WATCHTOWER_SCALE
	return root


static func _build_resource_camp() -> Node3D:
	var root := _new_root("ResourceCampBuildingModel")
	# Main canvas tent with ridge pole, doorway and blue pennant.
	PlaceholderPalette.prism(root, &"canvas", Vector3(3.6, 2.35, 3.4), Vector3(0.0, 1.18, -0.80))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.14, 3.5), Vector3(0.0, 2.38, -0.80))
	PlaceholderPalette.box(root, &"soot", Vector3(0.95, 1.45, 0.08), Vector3(0.0, 0.73, 0.92))
	PlaceholderPalette.box(root, &"gold", Vector3(1.08, 0.10, 0.10), Vector3(0.0, 1.45, 0.93))
	for x: float in [-1.35, 1.35]:
		PlaceholderPalette.box(root, &"canvas_dark", Vector3(0.26, 0.12, 3.42), Vector3(x, 0.70, -0.80))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.04, 0.045, 1.15, Vector3(0.0, 2.95, 0.92), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.64, 0.38, 0.045), Vector3(0.35, 3.34, 0.92))
	PlaceholderPalette.box(root, &"gold", Vector3(0.67, 0.06, 0.055), Vector3(0.35, 3.13, 0.92))
	# Small pup tent on the left.
	PlaceholderPalette.prism(root, &"canvas_dark", Vector3(1.6, 1.2, 1.6), Vector3(-1.75, 0.60, 0.85), Vector3(0.0, 20.0, 0.0))
	PlaceholderPalette.box(root, &"soot", Vector3(0.50, 0.75, 0.06), Vector3(-1.68, 0.38, 1.10), Vector3(0.0, 20.0, 0.0))
	# Supply crates, barrels, sack and a log pile.
	_add_crate(root, Vector3(1.35, 0.0, 1.50), 0.82, 12.0)
	_add_crate(root, Vector3(1.38, 0.82, 1.50), 0.56, 28.0, &"wood_light")
	_add_crate(root, Vector3(2.25, 0.0, 1.20), 0.64, -16.0, &"wood_light")
	_add_barrel(root, Vector3(2.35, 0.0, 2.00), 0.29, 0.66)
	_add_barrel(root, Vector3(1.80, 0.0, 2.30), 0.25, 0.56)
	PlaceholderPalette.sphere(root, &"canvas", 0.32, 0.52, Vector3(0.65, 0.26, 2.15), Vector3(0.0, 0.0, 0.0), 6, 3)
	for index: int in range(3):
		var log_y: float = 0.17 + (0.29 if index == 2 else 0.0)
		var log_x: float = -0.55 - (index if index < 2 else 0) * 0.30
		PlaceholderPalette.cylinder(root, &"bark", 0.15, 0.15, 1.5, Vector3(log_x, log_y, 2.05), Vector3(90.0, 0.0, 0.0), 6)
		PlaceholderPalette.cylinder(root, &"log_end", 0.135, 0.135, 0.05, Vector3(log_x, log_y, 2.82), Vector3(90.0, 0.0, 0.0), 6)
	# Beauty pass: tent seams, scalloped valance, guy ropes and stakes, lanterns, shields, cart and sack stack.
	PlaceholderPalette.box(root, &"canvas_dark", Vector3(3.42, 0.16, 0.10), Vector3(0.0, 2.20, -0.80))
	for seam_x: float in [-1.08, 0.0, 1.08]:
		var seam_h: float = 2.16 * (1.0 - absf(seam_x) / 1.80)
		PlaceholderPalette.box(root, &"canvas_dark", Vector3(0.10, seam_h, 0.08), Vector3(seam_x, seam_h * 0.5 + 0.01, 0.88))
		PlaceholderPalette.box(root, &"canvas_dark", Vector3(0.08, seam_h, 0.10), Vector3(seam_x * 0.94, seam_h * 0.5 + 0.01, -2.48))
	PlaceholderPalette.box(root, &"gold", Vector3(1.24, 0.10, 0.10), Vector3(0.0, 1.50, 0.94))
	PlaceholderPalette.prism(root, &"canvas_dark", Vector3(1.16, 0.30, 0.06), Vector3(0.0, 1.34, 0.92), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.15, Vector3(0.0, 2.48, -0.80))
	# Flanking team pavise shields mounted either side of the door with gold rims.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"team_blue", 0.34, 0.34, 0.07, Vector3(side * 1.22, 1.06, 0.90), Vector3(90.0, 0.0, 0.0), 9)
		PlaceholderPalette.torus(root, &"gold", 0.27, 0.37, Vector3(side * 1.22, 1.06, 0.94), Vector3(90.0, 0.0, 0.0), 9, 4)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.085, 0.16, Vector3(side * 1.22, 1.06, 0.95), Vector3.ZERO, 6, 3)
		# Guy ropes from the ridge to timber stakes.
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.045, 2.62, 0.045), Vector3(side * 2.38, 1.38, -0.80), Vector3(0.0, 0.0, side * 48.0))
		# Pennants on short poles at the tent's front corners.
		PlaceholderPalette.cylinder(root, &"wood_light", 0.04, 0.05, 1.85, Vector3(side * 1.96, 0.92, 0.74), Vector3.ZERO, 5)
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.26, 0.045), Vector3(side * 2.18, 1.70, 0.74))
		# Warm hanging lanterns under the front eave.
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.05, 0.26, 0.05), Vector3(side * 0.80, 1.56, 0.96))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.17, 0.06, 0.17), Vector3(side * 0.80, 1.45, 0.96))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.12, 0.16, 0.12), Vector3(side * 0.80, 1.34, 0.96))
	# Extra canvas patch and pup-tent trim.
	PlaceholderPalette.box(root, &"canvas", Vector3(0.42, 0.30, 0.06), Vector3(1.24, 1.30, 0.58), Vector3(20.0, 20.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(1.66, 0.09, 0.09), Vector3(-1.75, 0.96, 0.85), Vector3(0.0, 20.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.24, 0.04), Vector3(-2.20, 0.72, 1.12), Vector3(0.0, 20.0, 0.0))
	# Handcart with spoked wheel and stacked ore sacks at the left side.
	var cart := PlaceholderPalette.group(root, "SupplyCart", Vector3(-2.55, 0.0, 1.92), Vector3(0.0, -24.0, 0.0))
	PlaceholderPalette.box(cart, &"wood", Vector3(0.92, 0.10, 1.30), Vector3(0.0, 0.52, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(cart, &"wood_dark", Vector3(0.08, 0.36, 1.30), Vector3(side * 0.46, 0.72, 0.0))
		PlaceholderPalette.cylinder(cart, &"wood_dark", 0.34, 0.34, 0.10, Vector3(side * 0.54, 0.34, 0.10), Vector3(0.0, 0.0, 90.0), 10)
		PlaceholderPalette.torus(cart, &"iron_dark", 0.27, 0.36, Vector3(side * 0.58, 0.34, 0.10), Vector3(0.0, 0.0, 90.0), 10, 4)
	PlaceholderPalette.box(cart, &"wood_dark", Vector3(0.94, 0.34, 0.08), Vector3(0.0, 0.72, -0.62))
	PlaceholderPalette.sphere(cart, &"canvas", 0.26, 0.42, Vector3(-0.16, 0.74, -0.14), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(cart, &"canvas_dark", 0.24, 0.40, Vector3(0.18, 0.72, 0.22), Vector3.ZERO, 6, 3)
	# Cook fire ring with glowing embers and a hanging stew pot near the front-left.
	for ring_i: int in range(4):
		var ring_angle: float = TAU * float(ring_i) / 4.0 + 0.3
		PlaceholderPalette.sphere(root, &"rock" if ring_i % 2 == 0 else &"stone_dark", 0.13, 0.20, Vector3(-1.36 + cos(ring_angle) * 0.42, 0.08, 2.58 + sin(ring_angle) * 0.42), Vector3.ZERO, 5, 2)
	PlaceholderPalette.cylinder(root, &"ember_red", 0.18, 0.22, 0.07, Vector3(-1.36, 0.07, 2.58), Vector3.ZERO, 7)
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.26, 0.46, 0.26), Vector3(-1.38, 0.34, 2.58))
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.15, 0.34, 0.15), Vector3(-1.35, 0.38, 2.60), Vector3(0.0, 22.0, 0.0))
	PlaceholderPalette.sphere(root, &"iron_dark", 0.16, 0.24, Vector3(-1.36, 0.58, 2.58), Vector3.ZERO, 6, 3)
	# Painted team banner medallion pinned to the tent canopy.
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.34, 0.34, 0.06), Vector3(0.0, 2.34, 0.80), Vector3(30.0, 0.0, 45.0))
	return root


static func _build_blacksmith() -> Node3D:
	var root := _new_root("BlacksmithBuildingModel")
	# Stone smithy with corner stones and slate roof.
	PlaceholderPalette.box(root, &"stone", Vector3(3.6, 2.2, 3.2), Vector3(-0.35, 1.10, -0.40))
	for x: float in [-2.02, 1.32]:
		for z: float in [-1.88, 1.08]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.38, 2.2, 0.38), Vector3(x, 1.10, z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.86, 1.42, 0.08), Vector3(-1.25, 1.10, 1.22))
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(4.35, 1.35, 3.95), Vector3(-0.35, 3.42, -0.40))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 0.15, 4.05), Vector3(-0.35, 4.09, -0.40))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.50, 0.50, 0.08), Vector3(-0.35, 3.38, 1.61), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.22, 0.09), Vector3(-0.35, 3.38, 1.62), Vector3(0.0, 0.0, 45.0))
	# Tall smoking chimney with glowing embers.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.78, 2.05, 0.78), Vector3(1.15, 3.62, -1.40))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.96, 0.20, 0.96), Vector3(1.15, 4.70, -1.40))
	PlaceholderPalette.box(root, &"flame_orange", Vector3(0.42, 0.08, 0.42), Vector3(1.15, 4.84, -1.40))
	# Open forge hearth with glowing coals and flames.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.9, 1.0, 1.25), Vector3(0.45, 0.50, 1.35))
	PlaceholderPalette.box(root, &"soot", Vector3(1.25, 0.62, 0.08), Vector3(0.45, 0.56, 1.98))
	PlaceholderPalette.box(root, &"flame_orange", Vector3(1.0, 0.10, 0.22), Vector3(0.45, 0.34, 2.04))
	PlaceholderPalette.prism(root, &"flame_red", Vector3(0.52, 0.50, 0.22), Vector3(0.45, 0.62, 2.04))
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.30, 0.46, 0.16), Vector3(0.45, 0.64, 2.06))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.08, 0.16, 1.4), Vector3(0.45, 1.05, 1.35))
	# Anvil on stump, quench barrel and coal pile.
	PlaceholderPalette.cylinder(root, &"bark", 0.27, 0.29, 0.42, Vector3(-1.95, 0.21, 1.75), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.58, 0.22, 0.28), Vector3(-1.95, 0.53, 1.75))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.13, 0.17), Vector3(-1.60, 0.57, 1.75))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.30, 0.28, 0.56, Vector3(-1.95, 0.28, 0.85), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"water_blue", 0.24, 0.24, 0.05, Vector3(-1.95, 0.56, 0.85), Vector3.ZERO, 7)
	# Beauty pass: stone relief blocks, lit windows, shingle courses, smoke puffs, weapon rack and coal.
	for block_x: float in [-1.85, -0.35, 1.15]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.62, 0.42, 0.07), Vector3(block_x, 0.52, 1.22))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.52, 0.38, 0.07), Vector3(block_x + 0.42, 1.28, 1.22))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.06, 0.46, 0.44), Vector3(-0.35 + side * 1.86, 1.42, -0.40))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.48, 0.52, 0.07), Vector3(0.82, 1.55, 1.21))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.58, 0.09, 0.10), Vector3(0.82, 1.85, 1.22))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.07, 0.58, 0.085), Vector3(0.82, 1.55, 1.24))
	for course_y: float in [2.92, 3.36]:
		var course_z: float = (4.09 - course_y) * 1.44
		PlaceholderPalette.box(root, &"stone_dark", Vector3(4.12, 0.085, 0.24), Vector3(-0.35, course_y, course_z + 0.02), Vector3(36.0, 0.0, 0.0))
	# Chimney smoke drifting up in three pale puffs.
	for puff: Vector3 in [Vector3(1.15, 5.08, -1.40), Vector3(1.38, 5.42, -1.52), Vector3(1.08, 5.78, -1.36)]:
		PlaceholderPalette.sphere(root, &"smoke", 0.28, 0.44, puff, Vector3(0.0, 24.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"smoke", 0.20, 0.32, Vector3(1.48, 6.12, -1.60), Vector3.ZERO, 6, 3)
	# Hanging trade sign with an anvil silhouette on an iron bracket.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.10, 0.10, 0.80), Vector3(-0.20, 2.50, 1.72))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.07, 0.34, 0.07), Vector3(-0.20, 2.34, 2.08))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.62, 0.46, 0.07), Vector3(-0.20, 2.02, 2.08))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.10, 0.085), Vector3(-0.20, 2.08, 2.09))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.16, 0.085), Vector3(-0.20, 1.94, 2.09))
	# Weapon rack and coal heap beside the forge.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.16, 0.10), Vector3(1.52, 0.58, 2.02))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.16, 0.10), Vector3(2.08, 0.58, 2.02))
	PlaceholderPalette.box(root, &"wood", Vector3(0.66, 0.10, 0.12), Vector3(1.80, 0.94, 2.02))
	for blade_x: float in [1.66, 1.94]:
		PlaceholderPalette.box(root, &"steel_light", Vector3(0.09, 0.82, 0.045), Vector3(blade_x, 0.92, 2.10))
		PlaceholderPalette.box(root, &"gold", Vector3(0.26, 0.07, 0.07), Vector3(blade_x, 1.34, 2.10))
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.22, 0.06), Vector3(blade_x, 1.48, 2.10))
	for coal: Vector3 in [Vector3(2.30, 0.10, 1.48), Vector3(2.48, 0.09, 1.32), Vector3(2.36, 0.22, 1.40)]:
		PlaceholderPalette.sphere(root, &"soot", 0.15, 0.24, coal, Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.56, 0.12, 0.44), Vector3(2.38, 0.06, 1.42), Vector3(0.0, 22.0, 0.0))
	# Grindstone on a timber trestle with a water bucket.
	PlaceholderPalette.cylinder(root, &"stone", 0.30, 0.30, 0.14, Vector3(-0.30, 0.56, 2.52), Vector3(0.0, 0.0, 90.0), 10)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.08, 0.08, 0.20, Vector3(-0.30, 0.56, 2.52), Vector3(0.0, 0.0, 90.0), 6)
	for trestle_x: float in [-0.48, -0.12]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 0.52, 0.36), Vector3(trestle_x, 0.26, 2.52))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.15, 0.12, 0.26, Vector3(0.36, 0.13, 2.56), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"water_blue", 0.125, 0.125, 0.04, Vector3(0.36, 0.25, 2.56), Vector3.ZERO, 7)
	return root


static func _build_healing_shrine() -> Node3D:
	var root := _new_root("HealingShrineBuildingModel")
	# Two-tier stone plinth with a glowing healing circle inlaid on top.
	PlaceholderPalette.box(root, &"stone_light", Vector3(4.0, 0.25, 4.0), Vector3(0.0, 0.125, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(3.2, 0.30, 3.2), Vector3(0.0, 0.40, 0.0))
	PlaceholderPalette.torus(root, &"heal_glow", 0.86, 0.98, Vector3(0.0, 0.57, 0.0), Vector3.ZERO, 12, 4)
	# Four pillars with bases, linked by stone beams.
	for x: float in [-1.15, 1.15]:
		for z: float in [-1.15, 1.15]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.62, 0.24, 0.62), Vector3(x, 0.67, z))
			PlaceholderPalette.cylinder(root, &"stone_light", 0.21, 0.26, 2.38, Vector3(x, 1.92, z), Vector3.ZERO, 7)
	for z: float in [-1.15, 1.15]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(2.72, 0.24, 0.38), Vector3(0.0, 3.22, z))
	for x: float in [-1.15, 1.15]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.38, 0.24, 2.72), Vector3(x, 3.22, 0.0))
		PlaceholderPalette.box(root, &"heal_green", Vector3(0.30, 0.95, 0.06), Vector3(x, 1.78, 1.41))
	# Green canopy roof with gold finial, suspended glowing orb and ring.
	PlaceholderPalette.prism(root, &"roof_green", Vector3(3.4, 1.15, 3.4), Vector3(0.0, 3.90, 0.0))
	PlaceholderPalette.sphere(root, &"gold", 0.12, 0.24, Vector3(0.0, 4.56, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"heal_glow", 0.28, 0.56, Vector3(0.0, 2.84, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.torus(root, &"gold", 0.30, 0.38, Vector3(0.0, 2.84, 0.0), Vector3(90.0, 0.0, 0.0), 10, 4)
	# Altar with gold trim and a glowing green basin.
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.2, 0.7, 0.7), Vector3(0.0, 0.90, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(1.28, 0.10, 0.78), Vector3(0.0, 1.28, 0.0))
	PlaceholderPalette.cylinder(root, &"heal_green", 0.30, 0.22, 0.16, Vector3(0.0, 1.41, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"heal_glow", 0.15, 0.30, Vector3(0.0, 1.52, 0.0), Vector3.ZERO, 6, 3)
	# Beauty pass: broad entry steps, gold capitals, climbing vines, candles and hanging lanterns.
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.6, 0.16, 0.8), Vector3(0.0, 0.08, 2.22))
	PlaceholderPalette.box(root, &"stone", Vector3(2.0, 0.16, 0.6), Vector3(0.0, 0.24, 2.02))
	PlaceholderPalette.box(root, &"stone_light", Vector3(3.7, 0.14, 3.7), Vector3(0.0, 0.07, 0.0))
	for x: float in [-1.15, 1.15]:
		for z: float in [-1.15, 1.15]:
			PlaceholderPalette.box(root, &"gold", Vector3(0.56, 0.10, 0.56), Vector3(x, 3.06, z))
			PlaceholderPalette.box(root, &"gold", Vector3(0.56, 0.08, 0.56), Vector3(x, 0.86, z))
			# Vines climbing the pillars with pale blossoms.
			PlaceholderPalette.box(root, &"leaf_dark", Vector3(0.10, 1.90, 0.10), Vector3(x - 0.20, 1.86, z + 0.20), Vector3(0.0, 0.0, 6.0))
			PlaceholderPalette.sphere(root, &"leaf_green", 0.16, 0.26, Vector3(x - 0.24, 1.32, z + 0.22))
			PlaceholderPalette.sphere(root, &"forest_light", 0.14, 0.22, Vector3(x - 0.20, 2.24, z + 0.20))
			PlaceholderPalette.sphere(root, &"cloth_white", 0.06, 0.11, Vector3(x - 0.28, 1.70, z + 0.26))
			# Glowing hanging lantern below each canopy corner.
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.06, 0.26, 0.06), Vector3(x * 0.72, 3.12, z * 0.72))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.08, 0.20), Vector3(x * 0.72, 2.96, z * 0.72))
			PlaceholderPalette.sphere(root, &"window_glow", 0.10, 0.20, Vector3(x * 0.72, 2.84, z * 0.72), Vector3.ZERO, 6, 3)
			# Offering candles and tiny glowing motes on the top plinth corners.
			PlaceholderPalette.cylinder(root, &"cloth_white", 0.05, 0.065, 0.34, Vector3(x * 0.92, 0.72, z * 0.92), Vector3.ZERO, 6)
			PlaceholderPalette.sphere(root, &"flame_yellow", 0.045, 0.11, Vector3(x * 0.92, 0.94, z * 0.92), Vector3.ZERO, 5, 2)
			PlaceholderPalette.sphere(root, &"heal_glow", 0.06, 0.13, Vector3(x * 1.34, 1.30, z * 1.28), Vector3.ZERO, 5, 2)
	# Floral beds around the outer plinth and a gold inlay ring on the floor.
	PlaceholderPalette.torus(root, &"gold", 1.24, 1.32, Vector3(0.0, 0.145, 0.0), Vector3.ZERO, 14, 4)
	PlaceholderPalette.torus(root, &"heal_glow", 0.52, 0.60, Vector3(0.0, 0.58, 0.0), Vector3.ZERO, 12, 4)
	for bed: Vector3 in [Vector3(-1.72, 0.0, 1.30), Vector3(1.72, 0.0, 1.30), Vector3(-1.78, 0.0, -0.90), Vector3(1.78, 0.0, -0.90)]:
		PlaceholderPalette.sphere(root, &"leaf_green", 0.20, 0.28, bed + Vector3(0.0, 0.14, 0.0), Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"forest_light", 0.14, 0.22, bed + Vector3(0.16, 0.10, 0.10), Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"cloth_white", 0.065, 0.12, bed + Vector3(-0.06, 0.30, 0.06), Vector3.ZERO, 5, 2)
	return root


# --- Resource nodes ---------------------------------------------------------

static func _build_wood_resource() -> Node3D:
	var root := _new_root("WoodResourceModel")
	# Pyramid stack of cut logs with visible pale ends.
	var log_layout: Array[Vector3] = [Vector3(0.0, 0.22, 0.26), Vector3(0.0, 0.22, -0.26), Vector3(0.0, 0.60, 0.0)]
	for log_pos: Vector3 in log_layout:
		PlaceholderPalette.cylinder(root, &"bark", 0.22, 0.22, 2.0, Vector3(-0.25, log_pos.y, log_pos.z), Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.185, 0.185, 2.05, Vector3(-0.25, log_pos.y, log_pos.z), Vector3(0.0, 0.0, 90.0), 7)
	# Stump with roots and an embedded axe.
	PlaceholderPalette.cylinder(root, &"bark", 0.40, 0.48, 0.70, Vector3(1.65, 0.35, 0.10), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"log_end", 0.365, 0.365, 0.08, Vector3(1.65, 0.72, 0.10), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"bark", Vector3(0.62, 0.18, 0.20), Vector3(1.65, 0.09, 0.52), Vector3(0.0, 20.0, 0.0))
	PlaceholderPalette.box(root, &"bark", Vector3(0.56, 0.18, 0.20), Vector3(2.02, 0.09, -0.12), Vector3(0.0, 68.0, 0.0))
	PlaceholderPalette.box(root, &"bark", Vector3(0.56, 0.18, 0.20), Vector3(1.26, 0.09, -0.08), Vector3(0.0, -62.0, 0.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.065, 0.72, 0.065), Vector3(1.84, 1.04, 0.12), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.36, 0.20, 0.09), Vector3(1.62, 0.80, 0.12), Vector3(0.0, 0.0, -28.0))
	# Fresh cut rounds on the ground and a low bush behind.
	PlaceholderPalette.cylinder(root, &"log_end", 0.20, 0.20, 0.14, Vector3(-1.55, 0.07, 0.70), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"log_end", 0.17, 0.17, 0.13, Vector3(-1.15, 0.065, 0.92), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(root, &"leaf_dark", 0.40, 0.62, Vector3(-1.45, 0.30, -0.55), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.30, 0.50, Vector3(-1.02, 0.24, -0.78), Vector3.ZERO, 6, 3)
	# Beauty pass: growth rings, bark seams, rope binding, split firewood, axe glint, moss and mushrooms.
	for log_z: float in [0.26, -0.26]:
		PlaceholderPalette.torus(root, &"wood_dark", 0.20, 0.24, Vector3(1.30, 0.22, log_z), Vector3(0.0, 0.0, 90.0), 10, 4)
		PlaceholderPalette.cylinder(root, &"log_end", 0.11, 0.11, 0.05, Vector3(1.80, 0.22, log_z), Vector3(0.0, 0.0, 90.0), 7)
	PlaceholderPalette.cylinder(root, &"log_end", 0.12, 0.12, 0.05, Vector3(1.80, 0.60, 0.0), Vector3(0.0, 0.0, 90.0), 7)
	for rope_x: float in [-0.66, 0.20]:
		PlaceholderPalette.torus(root, &"cloth_cream", 0.235, 0.30, Vector3(rope_x, 0.58, 0.0), Vector3(0.0, 0.0, 90.0), 8, 4)
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.08, 0.13, 0.08), Vector3(rope_x, 0.30, 0.24))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.10, 0.24, 0.11), Vector3(1.48, 0.82, 0.12), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(root, &"bark", Vector3(0.50, 0.26, 0.30), Vector3(-1.90, 0.13, -0.06), Vector3(0.0, 18.0, 0.0))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.34, 0.24, 0.28), Vector3(-1.94, 0.13, 0.36), Vector3(0.0, -26.0, 0.0))
	PlaceholderPalette.box(root, &"log_end", Vector3(0.36, 0.20, 0.28), Vector3(-1.92, 0.11, 0.76), Vector3(0.0, 40.0, 0.0))
	# Fern fronds, pale blossoms, moss and red-capped mushrooms around the stump and log pile.
	for fern: Vector3 in [Vector3(-1.72, 0.28, -0.92), Vector3(-1.20, 0.22, -1.02), Vector3(0.92, 0.20, 0.78)]:
		PlaceholderPalette.prism(root, &"leaf_green", Vector3(0.22, 0.38, 0.07), fern, Vector3(24.0, 35.0, 12.0))
		PlaceholderPalette.prism(root, &"forest_light", Vector3(0.18, 0.32, 0.07), fern + Vector3(0.14, 0.02, -0.06), Vector3(20.0, -28.0, -18.0))
		PlaceholderPalette.sphere(root, &"cloth_white", 0.055, 0.10, fern + Vector3(-0.04, 0.22, 0.16), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"moss", 0.22, 0.16, Vector3(1.42, 0.62, 0.08), Vector3.ZERO, 6, 2)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.16, 0.13, Vector3(1.64, 0.72, 0.10), Vector3.ZERO, 6, 2)
	for mushroom: Vector3 in [Vector3(1.06, 0.12, 0.64), Vector3(1.22, 0.10, 0.76), Vector3(0.90, 0.09, 0.52)]:
		PlaceholderPalette.cylinder(root, &"cloth_cream", 0.045, 0.06, 0.16, mushroom, Vector3.ZERO, 6)
		PlaceholderPalette.sphere(root, &"target_red", 0.095, 0.14, mushroom + Vector3(0.0, 0.11, 0.0), Vector3.ZERO, 6, 2)
	# Chopped wood chips and a blue forester ribbon on the stump.
	for chip: Vector3 in [Vector3(0.92, 0.03, 0.12), Vector3(1.06, 0.03, 0.34), Vector3(2.24, 0.03, 0.30), Vector3(2.12, 0.03, 0.56)]:
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.20, 0.045, 0.09), chip, Vector3(0.0, 24.0 + chip.x * 20.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.16, 0.26, 0.05), Vector3(1.65, 0.42, 0.50))
	PlaceholderPalette.box(root, &"gold", Vector3(0.18, 0.05, 0.055), Vector3(1.65, 0.33, 0.50))
	return root


static func _build_stone_resource() -> Node3D:
	var root := _new_root("StoneResourceModel")
	# Cluster of chunky faceted boulders.
	PlaceholderPalette.sphere(root, &"rock", 0.85, 1.36, Vector3(0.0, 0.58, -0.10), Vector3(0.0, 20.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.65, 1.06, Vector3(-0.98, 0.44, 0.30), Vector3(12.0, 40.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock_light", 0.60, 0.94, Vector3(0.98, 0.38, 0.25), Vector3(0.0, 70.0, 14.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.68, 1.02, Vector3(0.28, 0.42, -0.80), Vector3(0.0, 10.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock_light", 0.32, 0.48, Vector3(0.55, 0.18, 0.98), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"rock", 0.27, 0.42, Vector3(-0.50, 0.16, 1.02), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.25, 0.38, Vector3(1.58, 0.14, 0.80), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"rock", 0.31, 0.46, Vector3(-1.62, 0.18, -0.28), Vector3.ZERO, 5, 2)
	# Dressed quarry blocks ready for hauling.
	PlaceholderPalette.box(root, &"stone", Vector3(0.74, 0.50, 0.62), Vector3(-1.52, 0.25, 0.74), Vector3(0.0, 16.0, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.56, 0.42, 0.50), Vector3(-1.36, 0.60, 0.66), Vector3(0.0, -12.0, 0.0))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.0, 0.20, 0.78), Vector3(0.15, 0.10, 1.22), Vector3(0.0, 12.0, 0.0))
	# Pickaxe leaning against the right boulder.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.065, 0.92, 0.065), Vector3(1.92, 0.48, 0.86), Vector3(0.0, 0.0, 28.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.62, 0.13, 0.10), Vector3(2.13, 0.89, 0.86), Vector3(0.0, 0.0, -62.0))
	# Beauty pass: strata cracks, chisel marks, moss caps, pebbles, quarry Wedges and a work lantern.
	for crack: Vector4 in [Vector4(-0.22, 0.78, 0.84, 24.0), Vector4(0.34, 0.46, 0.76, -18.0), Vector4(-0.98, 0.52, 0.62, 12.0), Vector4(1.02, 0.40, 0.58, -14.0)]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.09, 0.46, 0.07), Vector3(crack.x, crack.y, crack.z), Vector3(0.0, 0.0, crack.w))
		PlaceholderPalette.box(root, &"soot", Vector3(0.035, 0.42, 0.08), Vector3(crack.x, crack.y, crack.z + 0.01), Vector3(0.0, 0.0, crack.w))
	for cap: Vector4 in [Vector4(0.12, 1.23, -0.16, 0.30), Vector4(-0.94, 0.94, 0.28, 0.24), Vector4(0.96, 0.82, 0.24, 0.22)]:
		PlaceholderPalette.sphere(root, &"moss", cap.w, cap.w * 1.2, Vector3(cap.x, cap.y, cap.z), Vector3(0.0, 20.0, 0.0), 6, 2)
		PlaceholderPalette.sphere(root, &"leaf_green", cap.w * 0.55, cap.w * 0.7, Vector3(cap.x + 0.16, cap.y - 0.04, cap.z + 0.12), Vector3.ZERO, 5, 2)
	for pebble: Vector4 in [Vector4(-0.24, 0.34, 0.10, 0.14), Vector4(0.86, 0.46, 0.09, 0.12), Vector4(-1.44, 1.22, 0.11, 0.15), Vector4(1.34, -0.56, 0.10, 0.13), Vector4(0.52, -1.22, 0.12, 0.16), Vector4(-1.82, 0.86, 0.11, 0.12)]:
		PlaceholderPalette.sphere(root, &"rock_light" if int(absf(pebble.x) * 10.0) % 2 == 0 else &"rock_dark", pebble.w, pebble.w * 1.5, Vector3(pebble.x, pebble.w * 0.5, pebble.y), Vector3(0.0, pebble.x * 60.0, 0.0), 5, 2)
	# Wooden mallet and iron wedges on the dressed blocks, plus a glowing quarry lantern on the pickaxe handle.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.52, 0.08), Vector3(-0.78, 0.72, 0.74), Vector3(0.0, 0.0, 34.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.28, 0.18, 0.18), Vector3(-0.92, 0.94, 0.74), Vector3(0.0, 0.0, 34.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.075, 0.09), Vector3(-0.42, 0.85, 0.72), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.10, 0.04, 0.06), Vector3(-0.31, 0.88, 0.72), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.07, 0.09), Vector3(1.90, 0.20, 0.90), Vector3(0.0, 0.0, 16.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.08, 0.62, 0.08), Vector3(1.84, 1.14, 0.86), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.05, 0.24, 0.05), Vector3(1.66, 1.36, 0.86), Vector3(0.0, 0.0, 22.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.15, 0.06, 0.15), Vector3(1.60, 1.26, 0.86))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.10, 0.15, 0.10), Vector3(1.60, 1.16, 0.86))
	# Small blue claim post with flag on the left.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.045, 1.16, Vector3(-1.96, 0.58, -0.80), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.40, 0.24, 0.045), Vector3(-1.74, 1.02, -0.80))
	PlaceholderPalette.box(root, &"gold", Vector3(0.42, 0.05, 0.055), Vector3(-1.74, 0.88, -0.80))
	return root


static func _build_gold_resource() -> Node3D:
	var root := _new_root("GoldResourceModel")
	# Darker ore boulders.
	PlaceholderPalette.sphere(root, &"rock_dark", 0.85, 1.32, Vector3(0.0, 0.56, -0.10), Vector3(0.0, 15.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.65, 1.04, Vector3(-0.98, 0.43, 0.30), Vector3(10.0, 40.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.60, 0.92, Vector3(0.98, 0.37, 0.25), Vector3(0.0, 70.0, 12.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.62, 0.96, Vector3(0.32, 0.40, -0.82), Vector3(0.0, 10.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.30, 0.45, Vector3(-0.52, 0.16, 0.98), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.27, 0.42, Vector3(0.56, 0.15, 0.98), Vector3.ZERO, 5, 2)
	# Glowing gold veins across the boulder faces.
	PlaceholderPalette.box(root, &"gold_ore", Vector3(0.16, 0.62, 0.12), Vector3(-0.10, 0.74, 0.70), Vector3(8.0, 0.0, 24.0))
	PlaceholderPalette.box(root, &"gold_ore_bright", Vector3(0.12, 0.44, 0.10), Vector3(0.36, 0.64, 0.67), Vector3(0.0, 0.0, -36.0))
	PlaceholderPalette.box(root, &"gold_ore", Vector3(0.15, 0.52, 0.12), Vector3(-0.88, 0.56, 0.68), Vector3(0.0, 12.0, -20.0))
	PlaceholderPalette.box(root, &"gold_ore_bright", Vector3(0.12, 0.42, 0.10), Vector3(0.96, 0.50, 0.64), Vector3(0.0, -14.0, 30.0))
	PlaceholderPalette.box(root, &"gold_ore", Vector3(0.13, 0.38, 0.11), Vector3(0.40, 0.48, -0.24), Vector3(0.0, 0.0, -24.0))
	# Loose nuggets and ore chunks scattered at the base.
	PlaceholderPalette.sphere(root, &"gold_ore_bright", 0.17, 0.28, Vector3(-0.28, 0.13, 0.98), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"gold_ore", 0.15, 0.26, Vector3(0.24, 0.12, 1.08), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"gold_ore_bright", 0.14, 0.24, Vector3(-1.28, 0.11, 0.88), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"gold_ore", 0.15, 0.25, Vector3(1.12, 0.12, 0.86), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"gold_ore_bright", Vector3(0.28, 0.20, 0.24), Vector3(0.02, 0.15, 1.24), Vector3(18.0, 30.0, 12.0))
	# Small blue claim flag planted beside the outcrop.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.045, 1.2, Vector3(-1.72, 0.60, 0.10), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 0.26, 0.045), Vector3(-1.49, 1.06, 0.10))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.05, 0.055), Vector3(-1.49, 0.91, 0.10))
	# Beauty pass: extra bright veins, glinting nuggets, sparkle motes, mine pick, ore crate and gold pan.
	PlaceholderPalette.box(root, &"gold_ore_bright", Vector3(0.12, 0.50, 0.11), Vector3(0.10, 0.86, -0.06), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(root, &"gold_ore", Vector3(0.13, 0.36, 0.11), Vector3(-0.56, 0.72, -0.28), Vector3(0.0, 0.0, 32.0))
	PlaceholderPalette.box(root, &"gold_ore_bright", Vector3(0.11, 0.34, 0.10), Vector3(0.72, 0.34, -0.42), Vector3(0.0, 0.0, 20.0))
	for nugget: Vector4 in [Vector4(-0.70, 1.16, 0.10, 0.10), Vector4(0.66, 1.08, 0.08, 0.09), Vector4(1.46, 0.74, 0.12, 0.12), Vector4(-1.42, 0.64, 0.10, 0.09), Vector4(0.36, 1.24, 0.07, 0.08)]:
		PlaceholderPalette.sphere(root, &"gold_ore_bright", nugget.w, nugget.w * 1.6, Vector3(nugget.x, nugget.y, nugget.z), Vector3.ZERO, 5, 2)
	# Twinkling gold motes drifting above the richest veins.
	for mote: Vector3 in [Vector3(-0.16, 1.24, 0.62), Vector3(0.50, 1.10, 0.56), Vector3(-0.92, 0.98, 0.56), Vector3(1.06, 0.90, 0.52), Vector3(0.16, 1.42, 0.20)]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.11, mote, Vector3.ZERO, 5, 2)
	# Prospector's pickaxe leaning against the right boulder.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.94, 0.07), Vector3(1.78, 0.48, 0.92), Vector3(0.0, 0.0, 26.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.62, 0.13, 0.10), Vector3(1.98, 0.90, 0.92), Vector3(0.0, 0.0, -64.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.09, 0.17, 0.11), Vector3(2.24, 0.76, 0.92), Vector3(0.0, 0.0, -64.0))
	# Reinforced ore crate brimming with glowing gold chunks and a shallow pan beside it.
	_add_crate(root, Vector3(1.62, 0.0, 0.40), 0.52, -18.0, &"wood_light")
	for ore_i: int in range(3):
		PlaceholderPalette.sphere(root, &"gold_ore_bright" if ore_i % 2 == 0 else &"gold_ore", 0.14, 0.24, Vector3(1.56 + 0.14 * float(ore_i), 0.60, 0.40 + 0.10 * float(ore_i % 2)), Vector3.ZERO, 5, 2)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.26, 0.20, 0.09, Vector3(1.36, 0.05, 0.96), Vector3.ZERO, 9)
	PlaceholderPalette.cylinder(root, &"gold_ore_bright", 0.18, 0.15, 0.05, Vector3(1.36, 0.095, 0.96), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.07, 0.40), Vector3(1.14, 0.08, 1.02), Vector3(0.0, -28.0, 0.0))
	# Small hanging lantern on the claim flag pole and a second claim pennant.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.06, 0.06), Vector3(-1.84, 1.12, 0.10))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.14, 0.18, 0.14), Vector3(-1.94, 1.02, 0.10))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.11, 0.14, 0.15), Vector3(-1.94, 1.02, 0.10))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.13, Vector3(-1.72, 1.22, 0.10), Vector3.ZERO, 6, 3)
	return root


# --- Fortifications ---------------------------------------------------------

## Low palisade wall segment: two staggered rows of sharpened stakes with crossbeams and a team plaque.
static func _build_wooden_wall() -> Node3D:
	var root := _new_root("WoodenWallBuildingModel")
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.16, 0.14, 1.86), Vector3(side * 0.80, 0.07, 0.0))
	for index: int in range(6):
		var back_x: float = -0.75 + 0.30 * float(index)
		var back_h: float = 1.36 if index % 2 == 0 else 1.26
		PlaceholderPalette.cylinder(root, &"bark" if index % 2 == 0 else &"wood", 0.145, 0.155, back_h, Vector3(back_x, back_h * 0.5, -0.22), Vector3.ZERO, 6)
		PlaceholderPalette.cylinder(root, &"log_end", 0.02, 0.15, 0.26, Vector3(back_x, back_h + 0.12, -0.22), Vector3.ZERO, 6)
	for index: int in range(5):
		var front_x: float = -0.60 + 0.30 * float(index)
		var front_h: float = 1.18 if index % 2 == 0 else 1.28
		PlaceholderPalette.cylinder(root, &"wood" if index % 2 == 0 else &"bark", 0.145, 0.155, front_h, Vector3(front_x, front_h * 0.5, 0.22), Vector3.ZERO, 6)
		PlaceholderPalette.cylinder(root, &"log_end", 0.02, 0.15, 0.26, Vector3(front_x, front_h + 0.12, 0.22), Vector3.ZERO, 6)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.92, 0.15, 0.10), Vector3(0.0, 0.52, 0.39))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.86, 0.12, 0.09), Vector3(0.0, 1.02, 0.37))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.90, 0.15, 0.10), Vector3(0.0, 0.60, -0.39))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.07, 0.19, 0.06), Vector3(0.0, 0.52, 0.44))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.07, 0.19, 0.06), Vector3(0.0, 1.02, 0.42))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.36, 0.06), Vector3(0.0, 0.74, 0.45))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.07, 0.07), Vector3(0.0, 0.94, 0.45))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.14, 0.075), Vector3(0.0, 0.74, 0.46), Vector3(0.0, 0.0, 45.0))
	# Beauty pass: rope lashings, bark knots, sharpened tip bands, hide strips and a round shield.
	for rope_y: float in [0.44, 0.68, 0.94]:
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.20, 0.05, 0.40), Vector3(-0.60, rope_y, 0.0))
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.20, 0.05, 0.40), Vector3(0.60, rope_y, 0.0))
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.10, 0.07, 0.42), Vector3(-0.30, rope_y + 0.05, 0.0), Vector3(0.0, 0.0, 18.0))
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.10, 0.07, 0.42), Vector3(0.30, rope_y - 0.04, 0.0), Vector3(0.0, 0.0, -18.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.58, 0.09, 0.06), Vector3(-0.46, 1.14, 0.50), Vector3(0.0, 0.0, 26.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.58, 0.09, 0.06), Vector3(0.48, 1.10, 0.50), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.26, 0.26, 0.07, Vector3(-0.52, 0.80, 0.50), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(root, &"gold", 0.20, 0.29, Vector3(-0.52, 0.80, 0.54), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.085, 0.15, Vector3(-0.52, 0.80, 0.55), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.10, 0.18, Vector3(0.78, 0.12, 0.56))
	PlaceholderPalette.sphere(root, &"moss", 0.12, 0.20, Vector3(0.60, 0.14, -0.52))
	return root


## Crenellated stone wall segment: dressed block relief, corner quoins and an arrow slit.
static func _build_stone_wall() -> Node3D:
	var root := _new_root("StoneWallBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.92, 0.32, 1.84), Vector3(0.0, 0.16, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(1.74, 1.04, 1.62), Vector3(0.0, 0.82, 0.0))
	for side_x: float in [-1.0, 1.0]:
		for side_z: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.34, 1.04, 0.34), Vector3(side_x * 0.74, 0.82, side_z * 0.66))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.56, 0.28, 0.07), Vector3(-0.44, 0.62, 0.82))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.56, 0.28, 0.07), Vector3(0.44, 0.62, 0.82))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.62, 0.28, 0.07), Vector3(-0.40, 1.08, 0.82))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.50, 0.28, 0.07), Vector3(0.50, 1.08, 0.82))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.86, 0.18, 1.74), Vector3(0.0, 1.42, 0.0))
	for merlon_x: float in [-0.62, 0.0, 0.62]:
		for merlon_z: float in [-0.70, 0.70]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.46, 0.24, 0.30), Vector3(merlon_x, 1.62, merlon_z))
	for side_x: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.30, 0.24, 0.46), Vector3(side_x * 0.78, 1.62, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.14, 0.46, 0.08), Vector3(0.0, 0.94, 0.83))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.34, 0.10, 0.10), Vector3(0.0, 1.20, 0.84))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.28, 0.06), Vector3(0.0, 0.56, 0.86))
	# Beauty pass: lit arrow slit, loose masonry relief, moss clumps, gold trim and team shield.
	for block: Vector4 in [Vector4(-0.52, 0.36, 0.42, 0.22), Vector4(0.50, 0.36, 0.38, 0.22), Vector4(-0.58, 0.94, 0.30, 0.18), Vector4(0.58, 0.94, 0.30, 0.18)]:
		PlaceholderPalette.box(root, &"stone" if int(block.x * 10.0) % 2 == 0 else &"stone_dark", Vector3(block.z, block.w, 0.07), Vector3(block.x, block.y, 0.83))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.09, 0.34, 0.085), Vector3(0.0, 0.94, 0.865))
	for merlon_x: float in [-0.62, 0.0, 0.62]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.05, 0.06), Vector3(merlon_x, 1.76, 0.86))
		PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.05, 0.06), Vector3(merlon_x, 1.76, -0.86))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.26, 0.07, 0.30), Vector3(0.0, 1.535, 0.70))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.27, 0.27, 0.07, Vector3(-0.30, 0.60, 0.88), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(root, &"gold", 0.21, 0.30, Vector3(-0.30, 0.60, 0.92), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.16, 0.16, 0.09), Vector3(-0.30, 0.60, 0.93), Vector3(0.0, 0.0, 45.0))
	for moss_pos: Vector3 in [Vector3(0.84, 0.34, 0.70), Vector3(-0.86, 0.30, -0.62), Vector3(0.70, 1.46, -0.80)]:
		PlaceholderPalette.sphere(root, &"moss", 0.13, 0.18, moss_pos, Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"leaf_green", 0.09, 0.14, moss_pos + Vector3(0.10, 0.04, 0.04), Vector3.ZERO, 5, 2)
	return root


## Heavy upgraded wall: stone core, iron bands and corner braces, tall merlons and twin braziers.
static func _build_reinforced_wall() -> Node3D:
	var root := _new_root("ReinforcedWallBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.94, 0.36, 1.86), Vector3(0.0, 0.18, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(1.76, 1.26, 1.58), Vector3(0.0, 0.98, 0.0))
	for side_x: float in [-1.0, 1.0]:
		for side_z: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.36, 1.32, 0.36), Vector3(side_x * 0.78, 1.00, side_z * 0.68))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.16, 1.16, 0.16), Vector3(side_x * 0.86, 0.96, side_z * 0.76))
	for band_y: float in [0.62, 1.28]:
		for side_z: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(1.90, 0.15, 0.08), Vector3(0.0, band_y, side_z * 0.81))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.92, 0.20, 1.78), Vector3(0.0, 1.70, 0.0))
	for merlon_x: float in [-0.62, 0.0, 0.62]:
		for merlon_z: float in [-0.72, 0.72]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.46, 0.26, 0.30), Vector3(merlon_x, 1.93, merlon_z))
	for side_x: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.30, 0.26, 0.46), Vector3(side_x * 0.80, 1.93, 0.0))
	for side_x: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.10, 0.10, 0.22), Vector3(side_x * 0.74, 1.22, 0.86))
		PlaceholderPalette.cylinder(root, &"iron_dark", 0.16, 0.11, 0.18, Vector3(side_x * 0.74, 1.34, 0.94), Vector3.ZERO, 6)
		PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.20, 0.30, 0.20), Vector3(side_x * 0.74, 1.57, 0.94))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.26, 0.38, 0.06), Vector3(side_x * 0.38, 0.95, 0.84))
	# Beauty pass: ember bed, brazier glow, rivets, lit arrow slit, gold shields and moss.
	PlaceholderPalette.cylinder(root, &"ember_red", 0.11, 0.11, 0.05, Vector3(-0.74, 1.44, 0.94), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(root, &"ember_red", 0.11, 0.11, 0.05, Vector3(0.74, 1.44, 0.94), Vector3.ZERO, 6)
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.10, 0.22, 0.10), Vector3(-0.74, 1.60, 0.94))
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.10, 0.22, 0.10), Vector3(0.74, 1.60, 0.94))
	for band_y: float in [0.62, 1.28]:
		for rivet_x: float in [-0.60, 0.0, 0.60]:
			PlaceholderPalette.sphere(root, &"steel_light", 0.055, 0.12, Vector3(rivet_x, band_y, 0.86), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.11, 0.36, 0.085), Vector3(0.0, 0.94, 0.875))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.17, 0.07, 0.07), Vector3(0.0, 1.15, 0.89))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.17, 0.07, 0.07), Vector3(0.0, 0.73, 0.89))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.07, 0.075), Vector3(0.0, 1.24, 0.90))
	for merlon_x: float in [-0.62, 0.0, 0.62]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.48, 0.05, 0.34), Vector3(merlon_x, 1.85, 0.72))
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.07, 0.14, 0.07), Vector3(merlon_x, 2.11, 0.72))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.25, 0.25, 0.06, Vector3(0.0, 0.80, 0.86), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(root, &"gold", 0.19, 0.28, Vector3(0.0, 0.80, 0.90), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.28, 0.09, 0.08), Vector3(0.0, 0.80, 0.91))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.09, 0.28, 0.08), Vector3(0.0, 0.80, 0.91))
	for moss_pos: Vector3 in [Vector3(-0.88, 0.38, 0.70), Vector3(0.86, 1.44, -0.72), Vector3(0.60, 0.14, 0.82)]:
		PlaceholderPalette.sphere(root, &"moss", 0.12, 0.18, moss_pos, Vector3.ZERO, 6, 2)
	return root


## Octagonal stone guard tower: corbelled battlement deck, arrow slits, timber door and small blue banner.
static func _build_guard_tower() -> Node3D:
	var root := _new_root("GuardTowerBuildingModel")
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.72, 1.86, 0.50, Vector3(0.0, 0.25, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.10, 0.16, 0.62), Vector3(0.0, 0.08, 1.96))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.86, 0.16, 0.46), Vector3(0.0, 0.24, 1.84))
	PlaceholderPalette.cylinder(root, &"stone", 1.28, 1.56, 3.30, Vector3(0.0, 2.15, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"stone_light", 1.40, 1.44, 0.24, Vector3(0.0, 1.50, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"stone_light", 1.32, 1.36, 0.24, Vector3(0.0, 3.00, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.74, 1.42, 0.32, Vector3(0.0, 3.92, 0.0), Vector3.ZERO, 8)
	for index: int in range(8):
		var angle: float = TAU * float(index) / 8.0
		var merlon_pos := Vector3(sin(angle) * 1.50, 4.34, cos(angle) * 1.50)
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.56, 0.50, 0.26), merlon_pos, Vector3(0.0, rad_to_deg(angle), 0.0))
	for slit_yaw: float in [0.0, 55.0, -55.0, 180.0]:
		var yaw_rad: float = deg_to_rad(slit_yaw)
		var slit_pos := Vector3(sin(yaw_rad) * 1.38, 2.42, cos(yaw_rad) * 1.38)
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.18, 0.64, 0.08), slit_pos, Vector3(0.0, slit_yaw, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.86, 1.34, 0.14), Vector3(0.0, 1.17, 1.47))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(0.86, 0.34, 0.14), Vector3(0.0, 1.98, 1.47))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.16, 0.18, 0.22), Vector3(0.0, 2.24, 1.46))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.14, 0.10), Vector3(0.44, 1.24, 1.55))
	_add_banner(root, Vector3(1.16, 4.08, 1.02), 0.94, Vector2(0.56, 0.36), 0.0)
	# Beauty pass: torch-lit doorway, glowing slit windows, gold lens band, shields, ivy and masonry relief.
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.20, 0.52, 0.075), Vector3(0.0, 2.42, 1.42))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.075, 0.52, 0.20), Vector3(-1.34, 2.42, 0.0))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.075, 0.52, 0.20), Vector3(1.34, 2.42, 0.0))
	for side: float in [-1.0, 1.0]:
		# Plank grooves and iron hinge straps on the timber door.
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 1.30, 0.06), Vector3(side * 0.22, 1.17, 1.55))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.36, 0.09, 0.06), Vector3(side * 0.18, 1.50, 1.56))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.36, 0.09, 0.06), Vector3(side * 0.18, 0.86, 1.56))
		# Wall torches flanking the door with glow layering.
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.08, 0.30, 0.22), Vector3(side * 0.62, 1.76, 1.44))
		PlaceholderPalette.cylinder(root, &"wood_dark", 0.06, 0.075, 0.36, Vector3(side * 0.62, 1.90, 1.56), Vector3.ZERO, 6)
		PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.18, 0.34, 0.18), Vector3(side * 0.62, 2.16, 1.56))
		PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.10, 0.24, 0.10), Vector3(side * 0.61, 2.20, 1.57), Vector3(0.0, 18.0, 0.0))
		# Round team shields hung on the tower flanks with gold bosses.
		PlaceholderPalette.cylinder(root, &"team_blue", 0.30, 0.30, 0.08, Vector3(side * 1.36, 1.18, 0.48), Vector3(0.0, 0.0, 90.0), 9)
		PlaceholderPalette.torus(root, &"gold", 0.23, 0.33, Vector3(side * 1.40, 1.18, 0.48), Vector3(0.0, 0.0, 90.0), 9, 4)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.09, 0.16, Vector3(side * 1.42, 1.18, 0.48), Vector3.ZERO, 6, 3)
		# Stone relief blocks and ivy climbing the base.
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.45, 0.30, 0.08), Vector3(side * 0.48, 1.34, 1.46), Vector3(0.0, side * 12.0, 0.0))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.40, 0.26, 0.08), Vector3(side * 0.55, 0.66, 1.54), Vector3(0.0, side * -16.0, 0.0))
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.22, 0.36, Vector3(side * 1.30, 0.62, 0.86))
		PlaceholderPalette.sphere(root, &"leaf_green", 0.17, 0.28, Vector3(side * 1.42, 0.96, 0.94))
		PlaceholderPalette.sphere(root, &"moss", 0.16, 0.24, Vector3(side * 1.18, 0.40, 1.24))
		PlaceholderPalette.sphere(root, &"forest_light", 0.12, 0.20, Vector3(side * 1.38, 0.52, 0.72))
	PlaceholderPalette.cylinder(root, &"gold", 1.33, 1.33, 0.07, Vector3(0.0, 3.74, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"gold", 0.10, 0.20, Vector3(0.0, 1.18, 1.58), Vector3.ZERO, 6, 3)
	for merlon_i: int in range(4):
		var cap_angle: float = TAU * (float(merlon_i) + 0.5) / 8.0
		PlaceholderPalette.sphere(root, &"stone_dark", 0.10, 0.20, Vector3(sin(cap_angle) * 1.50, 4.62, cos(cap_angle) * 1.50), Vector3.ZERO, 5, 2)
	return root


## Tall square siege tower: stone shaft, timber fighting deck with rails and a mounted ballista.
static func _build_ballista_tower() -> Node3D:
	var root := _new_root("BallistaTowerBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.40, 0.50, 3.40), Vector3(0.0, 0.25, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(2.52, 3.65, 2.52), Vector3(0.0, 2.325, 0.0))
	for band_y: float in [1.50, 3.10]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(2.70, 0.24, 2.70), Vector3(0.0, band_y, 0.0))
	for corner_x: float in [-1.0, 1.0]:
		for corner_z: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.42, 3.65, 0.42), Vector3(corner_x * 1.10, 2.325, corner_z * 1.10))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.92, 1.42, 0.12), Vector3(0.0, 1.21, 1.30))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.22, 0.18, 0.20), Vector3(0.0, 2.02, 1.30))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.36, 0.24, 3.36), Vector3(0.0, 4.27, 0.0))
	for corner_x: float in [-1.0, 1.0]:
		for corner_z: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.16, 0.72, 0.16), Vector3(corner_x * 1.52, 4.75, corner_z * 1.52))
	PlaceholderPalette.box(root, &"wood_light", Vector3(3.18, 0.10, 0.10), Vector3(0.0, 5.05, -1.52))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.10, 0.10, 3.18), Vector3(-1.52, 5.05, 0.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.10, 0.10, 3.18), Vector3(1.52, 5.05, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(1.10, 0.56, 0.06), Vector3(0.0, 4.02, 1.70))
	# Mounted ballista on the deck, aimed forward (+Z).
	var engine := PlaceholderPalette.group(root, "MountedBallista", Vector3(0.0, 4.39, -0.10))
	PlaceholderPalette.cylinder(engine, &"wood_dark", 0.42, 0.50, 0.14, Vector3(0.0, 0.07, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.box(engine, &"wood", Vector3(0.30, 0.34, 0.34), Vector3(0.0, 0.30, 0.0))
	PlaceholderPalette.box(engine, &"wood_light", Vector3(0.22, 0.18, 1.62), Vector3(0.0, 0.52, 0.28))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(engine, &"wood_light", Vector3(0.82, 0.12, 0.13), Vector3(side * 0.36, 0.58, 0.58), Vector3(0.0, side * 28.0, 0.0))
		PlaceholderPalette.cylinder(engine, &"leather_dark", 0.09, 0.09, 0.34, Vector3(side * 0.12, 0.58, 0.74), Vector3.ZERO, 6)
	PlaceholderPalette.box(engine, &"cloth_cream", Vector3(1.32, 0.035, 0.035), Vector3(0.0, 0.58, 0.28))
	PlaceholderPalette.cylinder(engine, &"wood_light", 0.045, 0.045, 1.65, Vector3(0.0, 0.68, 0.52), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.prism(engine, &"steel_light", Vector3(0.18, 0.36, 0.10), Vector3(0.0, 0.68, 1.47), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(engine, &"team_blue", Vector3(0.22, 0.02, 0.28), Vector3(0.0, 0.68, -0.14))
	PlaceholderPalette.box(engine, &"team_blue", Vector3(0.02, 0.22, 0.28), Vector3(0.0, 0.68, -0.14))
	_add_banner(root, Vector3(-1.46, 4.39, -1.34), 1.00, Vector2(0.62, 0.40), 0.0)
	# Beauty pass: gold winch gear, iron bolt heads, lit windows, plank door, shields, chains and ivy.
	PlaceholderPalette.torus(engine, &"gold", 0.38, 0.48, Vector3(0.0, 0.55, -0.48), Vector3(90.0, 0.0, 0.0), 10, 4)
	for spoke: int in range(4):
		var spoke_angle: float = TAU * float(spoke) / 4.0
		PlaceholderPalette.box(engine, &"wood_light", Vector3(0.07, 0.36, 0.06), Vector3(cos(spoke_angle) * 0.18, 0.55 + sin(spoke_angle) * 0.18, -0.48), Vector3(0.0, 0.0, rad_to_deg(spoke_angle)))
	PlaceholderPalette.sphere(engine, &"gold_bright", 0.09, 0.16, Vector3(0.0, 0.55, -0.52), Vector3.ZERO, 6, 3)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(engine, &"iron_dark", Vector3(0.09, 0.22, 0.12), Vector3(side * 0.36, 0.62, 0.90), Vector3(0.0, side * 28.0, 0.0))
		PlaceholderPalette.box(engine, &"gold", Vector3(0.10, 0.10, 0.10), Vector3(side * 0.30, 0.58, 0.44))
	# Stone shaft relief blocks, arrow loops and gold trim band.
	for block_y: float in [0.86, 3.72]:
		for side: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"stone_dark" if int(block_y * 10.0) % 3 == 0 else &"stone_light", Vector3(0.46, 0.32, 0.08), Vector3(side * 0.56, block_y, 1.29))
			PlaceholderPalette.box(root, &"stone_dark" if int(block_y * 10.0) % 3 == 1 else &"stone_light", Vector3(0.08, 0.32, 0.46), Vector3(side * 1.29, block_y, 0.48))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.16, 0.52, 0.075), Vector3(0.0, 2.74, 1.29))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.075, 0.52, 0.16), Vector3(-1.29, 2.74, 0.0))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.075, 0.52, 0.16), Vector3(1.29, 2.74, 0.0))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.16, 0.52, 0.075), Vector3(0.0, 2.74, -1.29))
	# Plank lines, iron straps and gold handle on the door.
	for plank_x: float in [-0.26, 0.0, 0.26]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.06, 1.34, 0.06), Vector3(plank_x, 1.21, 1.38))
	for strap_y: float in [0.72, 1.66]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.84, 0.09, 0.07), Vector3(0.0, strap_y, 1.38))
	PlaceholderPalette.torus(root, &"gold_bright", 0.07, 0.11, Vector3(0.24, 1.20, 1.40), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Team shields on the flanks and a heavy chain loop below the deck.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"team_blue", 0.34, 0.34, 0.08, Vector3(side * 1.34, 3.46, 0.0), Vector3(0.0, 0.0, 90.0), 9)
		PlaceholderPalette.torus(root, &"gold", 0.26, 0.37, Vector3(side * 1.38, 3.46, 0.0), Vector3(0.0, 0.0, 90.0), 9, 4)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.10, 0.18, Vector3(side * 1.40, 3.46, 0.0), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.60, 0.12), Vector3(side * 1.62, 4.02, 1.52), Vector3(30.0, side * -24.0, 0.0))
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.22, 0.36, Vector3(side * 1.22, 0.62, 1.02))
		PlaceholderPalette.sphere(root, &"leaf_green", 0.16, 0.28, Vector3(side * 1.38, 0.90, 1.16))
	# Spare bolt bundles leaning on the base and a low stone ammo pile.
	for bolt_i: int in range(3):
		PlaceholderPalette.cylinder(root, &"wood_light", 0.04, 0.045, 1.14, Vector3(-0.74 + 0.14 * float(bolt_i), 0.57, 1.56), Vector3(-12.0, 0.0, 4.0), 5)
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.13, 0.26, 0.07), Vector3(-0.80 + 0.14 * float(bolt_i), 1.22, 1.68), Vector3(-12.0, 0.0, 4.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.13, 0.13, 0.05), Vector3(-0.68 + 0.14 * float(bolt_i), 0.16, 1.68), Vector3(-12.0, 0.0, 4.0))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.20, 0.20, 0.26, Vector3(0.72, 0.13, 1.56), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(root, &"rock", 0.16, 0.26, Vector3(1.10, 0.12, 1.50))
	PlaceholderPalette.sphere(root, &"rock_light", 0.14, 0.24, Vector3(0.96, 0.24, 1.62))
	# Pennants on the front deck rail corners.
	for corner_x: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"wood_dark", 0.04, 0.05, 0.46, Vector3(corner_x * 1.52, 5.22, 1.52), Vector3.ZERO, 5)
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.22, 0.04), Vector3(corner_x * 1.72, 5.34, 1.52))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(corner_x * 1.52, 5.47, 1.52), Vector3.ZERO, 5, 2)
	# Deck plank seams and gold corner caps across the fighting platform.
	for plank_z: float in [-0.90, 0.90]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(3.30, 0.05, 0.07), Vector3(0.0, 4.405, plank_z))
	PlaceholderPalette.cylinder(root, &"window_glow", 0.11, 0.13, 0.24, Vector3(1.16, 4.62, -1.16), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.15, 0.15, 0.06, Vector3(1.16, 4.76, -1.16), Vector3.ZERO, 6)
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.20, 0.30, 0.20), Vector3(1.16, 4.92, -1.16))
	return root
