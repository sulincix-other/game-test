class_name CastleModelFactory
extends RefCounted
## Primitive-only low-poly medieval castle model shared by Castle (and the
## Grand Castle tier through the same model key). Authored inside a 4.4 m
## footprint envelope (half-extent 2.2 m), grounded at y = 0, gate facing +Z.
##
## Parts: raised stone plinth and courtyard, crenellated curtain walls, four
## round corner towers (taller front pair), gatehouse with twin terracotta
## turrets, dark portcullis gate, tall central keep with an upper belfry tier,
## slate hip roof, gold finial and team pennant, hanging team banners, arrow
## slits, lit windows, braziers, a chimney and yard props. Uses only existing
## [BuildingMaterialPalette] ids so the muted building remap applies while
## `team_blue*` stays on the team color channel.

const WALL_TOP: float = 2.43
const PLINTH_TOP: float = 0.28


static func build() -> Node3D:
	var root := BuildingVisualKit.root("CastleBuildingModel")
	_build_plinth(root)
	_build_curtain_walls(root)
	_build_corner_towers(root)
	_build_gatehouse(root)
	_build_keep(root)
	_build_props(root)
	return root


static func _build_plinth(root: Node3D) -> void:
	# Raised stone plinth, paved inner yard and front approach step.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(4.30, 0.28, 4.30), Vector3(0.0, 0.14, 0.0), Vector3.ZERO, "CastlePlinth")
	PlaceholderPalette.box(root, &"stone", Vector3(3.86, 0.06, 3.86), Vector3(0.0, 0.31, 0.0), Vector3.ZERO, "CourtyardPaving")
	PlaceholderPalette.box(root, &"stone", Vector3(1.10, 0.12, 0.34), Vector3(0.0, 0.06, 1.96), Vector3.ZERO, "GateStep")
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.16, 0.07, 0.10), Vector3(0.0, 0.29, 2.04), Vector3.ZERO, "GateStepLip")


static func _build_curtain_walls(root: Node3D) -> void:
	var wall_cy: float = 0.28 + 1.075
	var trim_y: float = WALL_TOP + 0.04
	var merlon_y: float = WALL_TOP + 0.25
	# Back, side and front (split around the gatehouse) curtain walls.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.60, 2.15, 0.32), Vector3(0.0, wall_cy, -1.78), Vector3.ZERO, "BackWall")
	PlaceholderPalette.box(root, &"stone", Vector3(3.68, 0.08, 0.40), Vector3(0.0, trim_y, -1.78), Vector3.ZERO, "BackWallTrim")
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.32, 2.15, 3.44), Vector3(side * 1.90, wall_cy, 0.0), Vector3.ZERO, "SideWall")
		PlaceholderPalette.box(root, &"stone", Vector3(0.40, 0.08, 3.50), Vector3(side * 1.90, trim_y, 0.0), Vector3.ZERO, "SideWallTrim")
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.90, 2.15, 0.32), Vector3(side * 1.28, wall_cy, 1.78), Vector3.ZERO, "FrontWall")
		PlaceholderPalette.box(root, &"stone", Vector3(0.96, 0.08, 0.40), Vector3(side * 1.28, trim_y, 1.78), Vector3.ZERO, "FrontWallTrim")
		# Arrow slits on front and side curtain walls.
		PlaceholderPalette.box(root, &"soot", Vector3(0.08, 0.46, 0.06), Vector3(side * 1.28, 1.42, 1.95), Vector3.ZERO, "WallSlit")
		PlaceholderPalette.box(root, &"stone", Vector3(0.16, 0.52, 0.04), Vector3(side * 1.28, 1.42, 1.935), Vector3.ZERO, "WallSlitFrame")
		for slit_z: float in [-0.70, 0.70]:
			PlaceholderPalette.box(root, &"soot", Vector3(0.06, 0.46, 0.08), Vector3(side * 2.07, 1.42, slit_z), Vector3.ZERO, "WallSlit")
			PlaceholderPalette.box(root, &"stone", Vector3(0.04, 0.52, 0.16), Vector3(side * 2.045, 1.42, slit_z), Vector3.ZERO, "WallSlitFrame")
	# Crenellation merlons along the wall walks.
	for merlon_x: float in [-1.48, -1.08, 1.08, 1.48]:
		PlaceholderPalette.box(root, &"stone", Vector3(0.24, 0.28, 0.26), Vector3(merlon_x, merlon_y, 1.78), Vector3.ZERO, "FrontMerlon")
	for merlon_x: float in [-1.35, -0.81, -0.27, 0.27, 0.81, 1.35]:
		PlaceholderPalette.box(root, &"stone", Vector3(0.24, 0.28, 0.26), Vector3(merlon_x, merlon_y, -1.78), Vector3.ZERO, "BackMerlon")
	for side: float in [-1.0, 1.0]:
		for merlon_z: float in [-1.15, -0.40, 0.35, 1.10]:
			PlaceholderPalette.box(root, &"stone", Vector3(0.26, 0.28, 0.24), Vector3(side * 1.90, merlon_y, merlon_z), Vector3.ZERO, "SideMerlon")


static func _build_corner_towers(root: Node3D) -> void:
	for side_x: float in [-1.0, 1.0]:
		for side_z: float in [-1.0, 1.0]:
			var front: bool = side_z > 0.0
			var x: float = side_x * 1.64
			var z: float = side_z * 1.64
			var top: float = 4.30 if front else 3.80
			var body_h: float = top - PLINTH_TOP
			var body_cy: float = PLINTH_TOP + body_h * 0.5
			var tower_name: String = "CornerTower"
			PlaceholderPalette.cylinder(root, &"stone", 0.44, 0.47, body_h, Vector3(x, body_cy, z), Vector3.ZERO, 10, tower_name)
			PlaceholderPalette.cylinder(root, &"stone_dark", 0.49, 0.50, 0.52, Vector3(x, PLINTH_TOP + 0.26, z), Vector3.ZERO, 10, "TowerBase")
			PlaceholderPalette.cylinder(root, &"stone", 0.50, 0.47, 0.14, Vector3(x, top + 0.02, z), Vector3.ZERO, 10, "TowerBand")
			PlaceholderPalette.cylinder(root, &"stone_light", 0.48, 0.48, 0.10, Vector3(x, PLINTH_TOP + 1.55, z), Vector3.ZERO, 10, "TowerCourse")
			# Tower slit facing front and outward.
			PlaceholderPalette.box(root, &"soot", Vector3(0.08, 0.42, 0.06), Vector3(x, top - 1.3, z + 0.45), Vector3.ZERO, "TowerSlit")
			PlaceholderPalette.box(root, &"soot", Vector3(0.06, 0.42, 0.08), Vector3(x + side_x * 0.46, top - 1.3, z), Vector3.ZERO, "TowerSlit")
			# Crenel blocks around the tower crown.
			for index: int in range(6):
				var angle: float = TAU * float(index) / 6.0
				PlaceholderPalette.box(
					root, &"stone", Vector3(0.18, 0.22, 0.16),
					Vector3(x + sin(angle) * 0.43, top + 0.19, z + cos(angle) * 0.43),
					Vector3(0.0, rad_to_deg(angle), 0.0), "TowerMerlon"
				)
			# Conical slate roof, gold finial and team pennant.
			var roof_base_y: float = top + 0.10
			PlaceholderPalette.cylinder(root, &"roof_slate", 0.04, 0.50, 1.0, Vector3(x, roof_base_y + 0.50, z), Vector3.ZERO, 8, "TowerRoof")
			PlaceholderPalette.torus(root, &"gold", 0.05, 0.09, Vector3(x, roof_base_y + 1.02, z), Vector3.ZERO, 8, 4, "TowerRing")
			PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(x, roof_base_y + 1.10, z), Vector3.ZERO, 6, 3, "TowerFinial")
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.018, 0.026, 0.46, Vector3(x, roof_base_y + 1.38, z), Vector3.ZERO, 6, "TowerPole")
			BuildingVisualKit.pennant(
				root, "TowerPennant", Vector3(x, roof_base_y + 1.48, z), 0.34, 0.16, side_x
			)


static func _build_gatehouse(root: Node3D) -> void:
	# Central gatehouse block with dark arched portal and iron portcullis.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.38, 2.70, 0.58), Vector3(0.0, PLINTH_TOP + 1.35, 1.76), Vector3.ZERO, "Gatehouse")
	PlaceholderPalette.box(root, &"stone", Vector3(1.48, 0.14, 0.66), Vector3(0.0, PLINTH_TOP + 2.72, 1.76), Vector3.ZERO, "GatehouseCornice")
	PlaceholderPalette.box(root, &"stone", Vector3(1.04, 0.22, 0.14), Vector3(0.0, 2.90, 2.04), Vector3.ZERO, "GateLintel")
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone", Vector3(0.16, 1.78, 0.16), Vector3(side * 0.42, 1.17, 2.04), Vector3.ZERO, "GateJamb")
	PlaceholderPalette.cylinder(root, &"stone", 0.44, 0.44, 0.15, Vector3(0.0, 2.06, 2.00), Vector3(90.0, 0.0, 0.0), 10, "GateArch")
	PlaceholderPalette.box(root, &"soot", Vector3(0.64, 1.58, 0.10), Vector3(0.0, 0.99, 2.06), Vector3.ZERO, "GateRecess")
	PlaceholderPalette.cylinder(root, &"soot", 0.32, 0.32, 0.10, Vector3(0.0, 1.78, 2.06), Vector3(90.0, 0.0, 0.0), 10, "GateArchRecess")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.58, 1.46, 0.07), Vector3(0.0, 0.99, 2.11), Vector3.ZERO, "GateDoors")
	for bar_x: float in [-0.19, 0.0, 0.19]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.055, 1.50, 0.05), Vector3(bar_x, 1.01, 2.15), Vector3.ZERO, "PortcullisBar")
		PlaceholderPalette.prism(root, &"iron_dark", Vector3(0.085, 0.13, 0.05), Vector3(bar_x, 0.22, 2.15), Vector3(0.0, 0.0, 180.0), 0.5, "PortcullisTooth")
	for bar_y: float in [0.72, 1.22]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.66, 0.055, 0.05), Vector3(0.0, bar_y, 2.155), Vector3.ZERO, "PortcullisCross")
	PlaceholderPalette.box(root, &"gold", Vector3(0.68, 0.06, 0.055), Vector3(0.0, 1.54, 2.16), Vector3.ZERO, "GateBand")
	# Team shield crest above the gate.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.34, 0.06), Vector3(0.0, 2.48, 2.09), Vector3.ZERO, "GateCrest")
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.12, 0.12, 0.065), Vector3(0.0, 2.48, 2.10), Vector3(0.0, 0.0, 45.0), "GateCrestGem")
	# Flanking round gate turrets with terracotta cones and finials.
	for side: float in [-1.0, 1.0]:
		var tx: float = side * 0.86
		var tz: float = 1.72
		var top: float = 4.16
		PlaceholderPalette.cylinder(root, &"stone", 0.28, 0.31, top - PLINTH_TOP, Vector3(tx, PLINTH_TOP + (top - PLINTH_TOP) * 0.5, tz), Vector3.ZERO, 10, "GateTurret")
		PlaceholderPalette.cylinder(root, &"stone_dark", 0.33, 0.34, 0.44, Vector3(tx, PLINTH_TOP + 0.22, tz), Vector3.ZERO, 10, "GateTurretBase")
		PlaceholderPalette.cylinder(root, &"stone", 0.34, 0.30, 0.12, Vector3(tx, top + 0.02, tz), Vector3.ZERO, 10, "GateTurretBand")
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.07, 0.28, 0.05), Vector3(tx, top - 1.25, tz + 0.30), Vector3.ZERO, "GateTurretSlit")
		PlaceholderPalette.cylinder(root, &"roof_red", 0.035, 0.36, 0.72, Vector3(tx, top + 0.44, tz), Vector3.ZERO, 8, "GateTurretRoof")
		PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.09, Vector3(tx, top + 0.84, tz), Vector3.ZERO, 6, 2, "GateTurretFinial")
	# Two iron braziers flank the approach on the plinth edge.
	BuildingVisualKit.brazier(root, Vector3(-1.28, PLINTH_TOP, 2.03), 0.45)
	BuildingVisualKit.brazier(root, Vector3(1.28, PLINTH_TOP, 2.03), 0.45)


static func _build_keep(root: Node3D) -> void:
	var keep_top: float = 4.78
	var keep_z: float = -0.42
	var keep_front: float = keep_z + 0.875
	# Central square keep with battered plinth, string course and corner buttresses.
	PlaceholderPalette.box(root, &"stone", Vector3(1.95, 4.50, 1.75), Vector3(0.0, PLINTH_TOP + 2.25, keep_z), Vector3.ZERO, "Keep")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.07, 0.58, 1.87), Vector3(0.0, PLINTH_TOP + 0.29, keep_z), Vector3.ZERO, "KeepBase")
	PlaceholderPalette.box(root, &"stone", Vector3(2.02, 0.11, 1.82), Vector3(0.0, 2.70, keep_z), Vector3.ZERO, "KeepStringCourse")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.98, 0.30, 1.78), Vector3(0.0, 1.26, keep_z), Vector3.ZERO, "KeepBatter")
	for side: float in [-1.0, 1.0]:
		for corner_z: float in [keep_z - 0.76, keep_z + 0.76]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.26, 4.46, 0.26), Vector3(side * 0.86, PLINTH_TOP + 2.23, corner_z), Vector3.ZERO, "KeepButtress")
		PlaceholderPalette.box(root, &"soot", Vector3(0.09, 0.52, 0.06), Vector3(side * 0.56, 3.45, keep_front + 0.005), Vector3.ZERO, "KeepSlit")
		BuildingVisualKit.window(root, Vector3(side * 0.985, 3.62, keep_z), 0.30, 0.62, side * 90.0, true, &"stone_light", "KeepSideWindow")
	# Hanging team banner on the keep front above the gatehouse.
	BuildingVisualKit.banner(root, "KeepBanner", Vector3(0.0, 3.92, keep_front + 0.06), 0.58, 1.28, &"cross")
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.028, 0.034, 0.36, Vector3(0.0, 4.66, keep_front + 0.08), Vector3(0.0, 0.0, 90.0), 6, "KeepBannerRod")
	# Keep parapet merlons along the roof-walk edge.
	for merlon_x: float in [-0.72, -0.24, 0.24, 0.72]:
		PlaceholderPalette.box(root, &"stone", Vector3(0.24, 0.28, 0.20), Vector3(merlon_x, keep_top + 0.14, keep_z + 0.78), Vector3.ZERO, "KeepMerlon")
		PlaceholderPalette.box(root, &"stone", Vector3(0.24, 0.28, 0.20), Vector3(merlon_x, keep_top + 0.14, keep_z - 0.78), Vector3.ZERO, "KeepMerlon")
	for side: float in [-1.0, 1.0]:
		for merlon_z: float in [keep_z - 0.36, keep_z + 0.36]:
			PlaceholderPalette.box(root, &"stone", Vector3(0.20, 0.28, 0.24), Vector3(side * 0.90, keep_top + 0.14, merlon_z), Vector3.ZERO, "KeepMerlon")
	# Upper belfry tier with glowing arched windows on all four faces.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.50, 0.16, 1.36), Vector3(0.0, keep_top + 0.08, keep_z), Vector3.ZERO, "BelfryBase")
	PlaceholderPalette.box(root, &"stone", Vector3(1.42, 1.50, 1.28), Vector3(0.0, keep_top + 0.83, keep_z), Vector3.ZERO, "Belfry")
	PlaceholderPalette.box(root, &"stone", Vector3(1.52, 0.12, 1.38), Vector3(0.0, keep_top + 1.60, keep_z), Vector3.ZERO, "BelfryCornice")
	_arched_window(root, Vector3(0.0, keep_top + 0.85, keep_z + 0.66), 0.30, 0.66, 0.0)
	_arched_window(root, Vector3(0.73, keep_top + 0.85, keep_z), 0.24, 0.50, 90.0)
	_arched_window(root, Vector3(-0.73, keep_top + 0.85, keep_z), 0.24, 0.50, -90.0)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone", Vector3(0.18, 0.96, 0.18), Vector3(side * 0.60, keep_top + 0.83, keep_z + 0.52), Vector3.ZERO, "BelfryPilaster")
		PlaceholderPalette.box(root, &"stone", Vector3(0.18, 0.96, 0.18), Vector3(side * 0.60, keep_top + 0.83, keep_z - 0.52), Vector3.ZERO, "BelfryPilaster")
	for merlon_x: float in [-0.52, 0.0, 0.52]:
		PlaceholderPalette.box(root, &"stone", Vector3(0.22, 0.24, 0.18), Vector3(merlon_x, keep_top + 1.76, keep_z + 0.56), Vector3.ZERO, "BelfryMerlon")
		PlaceholderPalette.box(root, &"stone", Vector3(0.22, 0.24, 0.18), Vector3(merlon_x, keep_top + 1.76, keep_z - 0.56), Vector3.ZERO, "BelfryMerlon")
	# Slate hip roof, gold finial, pole and team pennant crowning the keep.
	var roof_base: float = keep_top + 1.66
	PlaceholderPalette.cylinder(root, &"roof_slate", 0.04, 0.94, 0.96, Vector3(0.0, roof_base + 0.48, keep_z), Vector3(0.0, 45.0, 0.0), 4, "KeepRoof")
	PlaceholderPalette.box(root, &"roof_red", Vector3(0.20, 0.08, 1.30), Vector3(0.0, roof_base + 0.10, keep_z), Vector3(0.0, 45.0, 0.0), "RoofRib")
	PlaceholderPalette.torus(root, &"gold", 0.07, 0.12, Vector3(0.0, roof_base + 0.98, keep_z), Vector3.ZERO, 8, 4, "KeepRing")
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.14, Vector3(0.0, roof_base + 1.07, keep_z), Vector3.ZERO, 7, 3, "KeepFinial")
	PlaceholderPalette.cylinder(root, &"gold", 0.018, 0.026, 0.58, Vector3(0.0, roof_base + 1.37, keep_z), Vector3.ZERO, 6, "KeepPole")
	BuildingVisualKit.pennant(root, "KeepPennant", Vector3(0.0, roof_base + 1.55, keep_z), 0.46, 0.22, 1.0)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.035, 0.06, Vector3(0.0, roof_base + 1.68, keep_z), Vector3.ZERO, 5, 2, "KeepPoleCap")
	# Stone chimney with drifting smoke on the rear roof slope.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.28, 1.44, 0.28), Vector3(-0.46, 5.52, keep_z - 0.52), Vector3.ZERO, "KeepChimney")
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.34, 0.10, 0.34), Vector3(-0.46, 6.26, keep_z - 0.52), Vector3.ZERO, "KeepChimneyCap")
	PlaceholderPalette.sphere(root, &"smoke", 0.12, 0.20, Vector3(-0.50, 6.46, keep_z - 0.54), Vector3.ZERO, 6, 3, "ChimneySmoke")
	PlaceholderPalette.sphere(root, &"smoke", 0.085, 0.14, Vector3(-0.38, 6.62, keep_z - 0.48), Vector3.ZERO, 5, 2, "ChimneySmoke")


static func _arched_window(root: Node3D, pos: Vector3, width: float, height: float, rot_y: float) -> void:
	var win: Node3D = PlaceholderPalette.group(root, "CastleArchWindow", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(win, &"stone_light", Vector3(width + 0.12, height, 0.08), Vector3.ZERO, Vector3.ZERO, "ArchTrim")
	PlaceholderPalette.cylinder(win, &"stone_light", width * 0.5 + 0.06, width * 0.5 + 0.06, 0.08, Vector3(0.0, height * 0.5, 0.0), Vector3(90.0, 0.0, 0.0), 10, "ArchHead")
	PlaceholderPalette.box(win, &"window_glow", Vector3(width, height - 0.04, 0.10), Vector3(0.0, 0.0, 0.015), Vector3.ZERO, "ArchGlow")
	PlaceholderPalette.cylinder(win, &"window_glow", width * 0.5, width * 0.5, 0.10, Vector3(0.0, height * 0.5, 0.015), Vector3(90.0, 0.0, 0.0), 10, "ArchGlowHead")
	PlaceholderPalette.box(win, &"iron_dark", Vector3(0.045, height, 0.12), Vector3(0.0, 0.0, 0.03), Vector3.ZERO, "ArchMullion")
	PlaceholderPalette.box(win, &"iron_dark", Vector3(width, 0.045, 0.12), Vector3(0.0, 0.06, 0.03), Vector3.ZERO, "ArchMullion")
	PlaceholderPalette.box(win, &"stone_light", Vector3(width + 0.22, 0.08, 0.16), Vector3(0.0, -height * 0.5 - 0.05, 0.04), Vector3.ZERO, "ArchSill")


static func _build_props(root: Node3D) -> void:
	# Yard supplies in the visible rear corners between keep and curtain wall.
	BuildingVisualKit.crate(root, Vector3(1.34, PLINTH_TOP, -1.30), 0.34, 12.0)
	BuildingVisualKit.crate(root, Vector3(1.36, PLINTH_TOP + 0.34, -1.30), 0.25, -18.0)
	BuildingVisualKit.barrel(root, Vector3(-1.36, PLINTH_TOP, -1.24), 0.17, 0.48)
	BuildingVisualKit.sack(root, Vector3(-1.36, PLINTH_TOP, -0.86), 0.17)
	# Side lean-to timber awning against the keep's right flank.
	PlaceholderPalette.box(root, &"roof_red", Vector3(0.38, 0.07, 1.10), Vector3(1.16, 1.72, -0.42), Vector3(0.0, 0.0, -22.0), "SideAwning")
	for post_z: float in [-0.88, 0.04]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 1.36, 0.09), Vector3(1.32, PLINTH_TOP + 0.68, post_z), Vector3.ZERO, "AwningPost")
