class_name NationSanctumVisuals
extends RefCounted
## Dawnspire Sanctum (Aurelith): white-and-gold octagonal sanctum tower with a
## rose window, corner pinnacles, sunburst finial, twin banners and braziers.
## Primitives only, grounded on y = 0, front +Z, centred on x/z = 0.


static func build() -> Node3D:
	var root: Node3D = CharacterModelFactory._new_root("DawnspireSanctumBuildingModel")
	# Three stepped plinth rings: pale stone, dark band, cream sanctuary floor.
	PlaceholderPalette.cylinder(root, &"stone", 1.38, 1.38, 0.12, Vector3(0.0, 0.06, 0.0), Vector3.ZERO, 16)
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.22, 1.22, 0.12, Vector3(0.0, 0.18, 0.0), Vector3.ZERO, 16)
	PlaceholderPalette.cylinder(root, &"plaster", 1.05, 1.05, 0.12, Vector3(0.0, 0.30, 0.0), Vector3.ZERO, 16)
	# Octagonal cream hall with gold string courses and cornice.
	PlaceholderPalette.cylinder(root, &"plaster", 0.86, 0.94, 1.86, Vector3(0.0, 1.29, 0.0), Vector3(0.0, 22.5, 0.0), 8)
	PlaceholderPalette.torus(root, &"gold", 0.90, 0.99, Vector3(0.0, 0.45, 0.0), Vector3.ZERO, 16, 4)
	PlaceholderPalette.torus(root, &"gold_dark", 0.79, 0.86, Vector3(0.0, 1.20, 0.0), Vector3.ZERO, 16, 4)
	PlaceholderPalette.cylinder(root, &"stone", 1.00, 0.94, 0.14, Vector3(0.0, 2.29, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"gold", 0.94, 1.03, Vector3(0.0, 2.24, 0.0), Vector3.ZERO, 16, 4)
	# Arched gabled portal with ivory leaves, team-blue inlay and sun ring.
	var door: Node3D = PlaceholderPalette.group(root, "SanctumDoor", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(door, &"ivory", Vector3(0.14, 0.82, 0.16), Vector3(side * 0.40, 0.77, 0.88))
		PlaceholderPalette.box(door, &"gold", Vector3(0.20, 0.10, 0.20), Vector3(side * 0.40, 1.19, 0.88))
		PlaceholderPalette.box(door, &"gold", Vector3(0.20, 0.08, 0.20), Vector3(side * 0.40, 0.40, 0.88))
	PlaceholderPalette.box(door, &"gold_dark", Vector3(0.96, 0.11, 0.18), Vector3(0.0, 1.235, 0.88))
	PlaceholderPalette.prism(door, &"gold", Vector3(0.96, 0.30, 0.16), Vector3(0.0, 1.44, 0.88))
	PlaceholderPalette.sphere(door, &"gold_bright", 0.055, 0.09, Vector3(0.0, 1.63, 0.90), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(door, &"gold_dark", Vector3(0.64, 0.80, 0.08), Vector3(0.0, 0.78, 0.885))
	PlaceholderPalette.box(door, &"ivory", Vector3(0.50, 0.70, 0.05), Vector3(0.0, 0.76, 0.92))
	PlaceholderPalette.box(door, &"team_blue", Vector3(0.20, 0.52, 0.045), Vector3(0.0, 0.78, 0.945))
	PlaceholderPalette.box(door, &"team_blue_light", Vector3(0.06, 0.44, 0.05), Vector3(0.0, 0.78, 0.95))
	PlaceholderPalette.torus(door, &"gold_bright", 0.055, 0.095, Vector3(0.0, 0.86, 0.965), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.sphere(door, &"gold_bright", 0.035, 0.06, Vector3(0.0, 0.86, 0.97), Vector3.ZERO, 6, 2)
	# Solemn front step and a team-blue runner carpet across the sanctuary floor.
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.10, 0.11, 0.34), Vector3(0.0, 0.055, 1.22))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.035, 0.62), Vector3(0.0, 0.378, 0.72))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.12, 0.04, 0.56), Vector3(0.0, 0.38, 0.72))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.035, 0.055), Vector3(0.0, 0.38, 1.02))
	# Glowing rose window above the portal with gold tracery.
	PlaceholderPalette.torus(root, &"gold", 0.20, 0.28, Vector3(0.0, 1.95, 0.855), Vector3(90.0, 0.0, 0.0), 14, 4)
	PlaceholderPalette.cylinder(root, &"window_glow", 0.21, 0.21, 0.05, Vector3(0.0, 1.95, 0.84), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.box(root, &"gold_dark", Vector3(0.04, 0.42, 0.05), Vector3(0.0, 1.95, 0.875))
	PlaceholderPalette.box(root, &"gold_dark", Vector3(0.42, 0.04, 0.05), Vector3(0.0, 1.95, 0.875))
	PlaceholderPalette.torus(root, &"gold", 0.075, 0.115, Vector3(0.0, 1.95, 0.895), Vector3(90.0, 0.0, 0.0), 10, 4)
	# Glowing lancet windows around the upper drum.
	PlaceholderPalette.cylinder(root, &"plaster", 0.58, 0.66, 0.72, Vector3(0.0, 2.72, 0.0), Vector3(0.0, 22.5, 0.0), 8)
	PlaceholderPalette.torus(root, &"gold", 0.61, 0.70, Vector3(0.0, 2.42, 0.0), Vector3.ZERO, 16, 4)
	PlaceholderPalette.torus(root, &"gold", 0.55, 0.63, Vector3(0.0, 3.05, 0.0), Vector3.ZERO, 16, 4)
	for win_deg: float in [-90.0, -45.0, 0.0, 45.0, 90.0]:
		var wdir := Vector3(sin(deg_to_rad(win_deg)), 0.0, cos(deg_to_rad(win_deg)))
		PlaceholderPalette.box(root, &"gold_dark", Vector3(0.21, 0.50, 0.05), wdir * 0.61 + Vector3(0.0, 2.74, 0.0), Vector3(0.0, win_deg, 0.0))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.12, 0.38, 0.05), wdir * 0.63 + Vector3(0.0, 2.74, 0.0), Vector3(0.0, win_deg, 0.0))
	# Tall glowing lancet windows on the side and rear hall faces.
	for side_deg: float in [90.0, 180.0, 270.0]:
		var ldir := Vector3(sin(deg_to_rad(side_deg)), 0.0, cos(deg_to_rad(side_deg)))
		PlaceholderPalette.box(root, &"gold_dark", Vector3(0.30, 0.92, 0.06), ldir * 0.845 + Vector3(0.0, 1.44, 0.0), Vector3(0.0, side_deg, 0.0))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.18, 0.72, 0.05), ldir * 0.865 + Vector3(0.0, 1.42, 0.0), Vector3(0.0, side_deg, 0.0))
		PlaceholderPalette.prism(root, &"window_glow", Vector3(0.18, 0.24, 0.05), ldir * 0.865 + Vector3(0.0, 1.90, 0.0), Vector3(0.0, side_deg, 0.0))
		PlaceholderPalette.box(root, &"ivory", Vector3(0.34, 0.09, 0.12), ldir * 0.865 + Vector3(0.0, 0.95, 0.0), Vector3(0.0, side_deg, 0.0))
	# Four diagonal buttresses rising into slender gold-capped pinnacles.
	for diag: float in [45.0, 135.0, 225.0, 315.0]:
		var bdir := Vector3(sin(deg_to_rad(diag)), 0.0, cos(deg_to_rad(diag)))
		PlaceholderPalette.box(root, &"ivory", Vector3(0.26, 2.04, 0.26), bdir * 0.97 + Vector3(0.0, 1.26, 0.0), Vector3(0.0, diag, 0.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.31, 0.12, 0.31), bdir * 0.97 + Vector3(0.0, 2.28, 0.0), Vector3(0.0, diag, 0.0))
		PlaceholderPalette.cylinder(root, &"ivory", 0.025, 0.13, 0.80, bdir * 0.97 + Vector3(0.0, 2.74, 0.0), Vector3.ZERO, 8)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.085, bdir * 0.97 + Vector3(0.0, 3.18, 0.0), Vector3.ZERO, 6, 3)
	# Tapered ivory spire with gold rings and crockets.
	PlaceholderPalette.cylinder(root, &"ivory", 0.03, 0.64, 2.10, Vector3(0.0, 4.13, 0.0), Vector3.ZERO, 12)
	for ring: Array in [[3.52, 0.51], [3.96, 0.38], [4.40, 0.26], [4.80, 0.14]]:
		PlaceholderPalette.torus(root, &"gold", float(ring[1]) - 0.035, float(ring[1]) + 0.045, Vector3(0.0, float(ring[0]), 0.0), Vector3.ZERO, 14, 4)
	for crock_deg: float in [0.0, 90.0, 180.0, 270.0]:
		var cdir := Vector3(sin(deg_to_rad(crock_deg)), 0.0, cos(deg_to_rad(crock_deg)))
		PlaceholderPalette.prism(root, &"gold", Vector3(0.15, 0.34, 0.12), cdir * 0.44 + Vector3(0.0, 3.66, 0.0), Vector3(0.0, crock_deg, 0.0))
	# Sunburst finial: gold stem, orb, radiant halo and flame-shaped apex.
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.035, 0.075, 0.44, Vector3(0.0, 5.16, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.10, 0.17, Vector3(0.0, 5.31, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.torus(root, &"gold_bright", 0.17, 0.25, Vector3(0.0, 5.52, 0.0), Vector3(90.0, 0.0, 0.0), 14, 4)
	PlaceholderPalette.sphere(root, &"holy_glow", 0.13, 0.26, Vector3(0.0, 5.52, 0.0), Vector3.ZERO, 8, 4)
	for ray_i: int in range(8):
		var ray_a: float = 45.0 * float(ray_i)
		var rdir := Vector3(sin(deg_to_rad(ray_a)), 0.0, cos(deg_to_rad(ray_a)))
		PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.075, 0.24, 0.06), rdir * 0.31 + Vector3(0.0, 5.52, 0.0), Vector3(0.0, ray_a, 0.0))
	PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.10, 0.20, 0.07), Vector3(0.0, 5.82, 0.0))
	PlaceholderPalette.sphere(root, &"holy_glow", 0.05, 0.10, Vector3(0.0, 5.98, 0.0), Vector3.ZERO, 6, 2)
	# Twin gold pedestal braziers with layered flames on the front steps.
	var brazier: Node3D = PlaceholderPalette.group(root, "SanctumBrazier", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		var bx: float = side * 0.94
		var bz: float = 1.00
		PlaceholderPalette.cylinder(brazier, &"gold_dark", 0.07, 0.15, 0.56, Vector3(bx, 0.40, bz), Vector3.ZERO, 8)
		PlaceholderPalette.cylinder(brazier, &"gold", 0.25, 0.10, 0.18, Vector3(bx, 0.77, bz), Vector3.ZERO, 10)
		PlaceholderPalette.torus(brazier, &"gold", 0.21, 0.28, Vector3(bx, 0.86, bz), Vector3.ZERO, 10, 4)
		PlaceholderPalette.sphere(brazier, &"sun_orange", 0.14, 0.22, Vector3(bx, 0.92, bz), Vector3.ZERO, 8, 3)
		PlaceholderPalette.prism(brazier, &"flame_orange", Vector3(0.19, 0.42, 0.19), Vector3(bx, 1.10, bz))
		PlaceholderPalette.prism(brazier, &"flame_red", Vector3(0.12, 0.30, 0.12), Vector3(bx + side * 0.055, 1.05, bz + 0.04), Vector3(0.0, 0.0, side * -14.0))
		PlaceholderPalette.prism(brazier, &"flame_yellow", Vector3(0.09, 0.28, 0.09), Vector3(bx - side * 0.03, 1.04, bz + 0.075))
		PlaceholderPalette.sphere(brazier, &"holy_glow", 0.045, 0.10, Vector3(bx, 1.07, bz + 0.095), Vector3.ZERO, 6, 2)
	# Twin team-blue banners with gold rods and sun emblems on the angled faces.
	var banners: Node3D = PlaceholderPalette.group(root, "SanctumBanners", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		var face_rot: float = side * 45.0
		var holder: Node3D = PlaceholderPalette.group(banners, "BannerSide", Vector3(side * 0.775, 0.0, 0.775), Vector3(0.0, face_rot, 0.0))
		PlaceholderPalette.cylinder(holder, &"gold", 0.03, 0.03, 0.50, Vector3(0.0, 2.14, 0.10), Vector3(0.0, 0.0, 90.0), 6)
		PlaceholderPalette.sphere(holder, &"gold_bright", 0.06, 0.10, Vector3(-0.26, 2.14, 0.10), Vector3.ZERO, 6, 3)
		PlaceholderPalette.sphere(holder, &"gold_bright", 0.06, 0.10, Vector3(0.26, 2.14, 0.10), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(holder, &"team_blue", Vector3(0.34, 0.84, 0.035), Vector3(0.0, 1.68, 0.085))
		PlaceholderPalette.box(holder, &"team_blue_light", Vector3(0.11, 0.70, 0.04), Vector3(0.0, 1.68, 0.09))
		PlaceholderPalette.torus(holder, &"gold_bright", 0.065, 0.11, Vector3(0.0, 1.86, 0.11), Vector3(90.0, 0.0, 0.0), 10, 4)
		PlaceholderPalette.box(holder, &"gold", Vector3(0.36, 0.06, 0.045), Vector3(0.0, 1.24, 0.085))
		PlaceholderPalette.prism(holder, &"team_blue_dark", Vector3(0.34, 0.20, 0.035), Vector3(0.0, 1.13, 0.085), Vector3(0.0, 0.0, 180.0))
	return root
