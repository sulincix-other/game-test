class_name NavalModelFactory
extends RefCounted
## Builds the five naval unit models (ships). Hull length runs along +Z with the
## bow forward, waterline at y ~= 0 and the keel dipping slightly below it.
## Primitive-only, cached PlaceholderPalette materials, no scripts or physics.


static func build(key: StringName) -> Node3D:
	match key:
		&"unit.fishing_boat":
			return _build_fishing_boat()
		&"unit.war_galley":
			return _build_war_galley()
		&"unit.ram_ship":
			return _build_ram_ship()
		&"unit.fire_ship":
			return _build_fire_ship()
		&"unit.flagship":
			return _build_flagship()
		_:
			push_warning("NavalModelFactory: unknown naval key '%s'." % String(key))
			return null


## Small helper: pointed hull bow wedge (apex toward +Z) from a rotated prism.
static func _bow_wedge(root: Node3D, mat_id: StringName, width: float, length: float, height: float, pos: Vector3) -> void:
	PlaceholderPalette.prism(root, mat_id, Vector3(width, length, height), pos, Vector3(90.0, 0.0, 0.0))


## Small helper: curved quarter-arc of rope/wood from boxes arranged like rigging.
static func _rope_run(root: Node3D, mat_id: StringName, from: Vector3, to: Vector3, thickness: float = 0.03) -> void:
	var delta: Vector3 = to - from
	var length: float = delta.length()
	if length <= 0.001:
		return
	var mid: Vector3 = (from + to) * 0.5
	var pitch_deg: float = rad_to_deg(-asin(clampf(delta.y / length, -1.0, 1.0)))
	var yaw_deg: float = rad_to_deg(atan2(delta.x, delta.z))
	PlaceholderPalette.box(root, mat_id, Vector3(thickness, thickness, length), mid, Vector3(pitch_deg, yaw_deg, 0.0), "Rigging")


static func _build_fishing_boat() -> Node3D:
	var root := CharacterModelFactory._new_root("FishingBoatUnitModel")
	# Clinker-built hull: keel, lower strakes, flared upper strakes and rails.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.26, 0.12, 1.95), Vector3(0.0, -0.05, -0.05))
	PlaceholderPalette.box(root, &"wood", Vector3(0.62, 0.26, 1.86), Vector3(0.0, 0.06, -0.06))
	PlaceholderPalette.box(root, &"plank", Vector3(0.84, 0.24, 1.72), Vector3(0.0, 0.29, -0.09))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.22, 1.74), Vector3(side * 0.40, 0.29, -0.09))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.11, 1.84), Vector3(side * 0.44, 0.47, -0.09))
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.055, 0.07, 1.60), Vector3(side * 0.43, 0.16, -0.09))
		PlaceholderPalette.torus(root, &"rope", 0.06, 0.10, Vector3(side * 0.475, 0.37, 0.50), Vector3(0.0, 0.0, 90.0), 8, 4)
	_bow_wedge(root, &"wood", 0.62, 0.48, 0.26, Vector3(0.0, 0.06, 1.11))
	_bow_wedge(root, &"plank", 0.84, 0.56, 0.24, Vector3(0.0, 0.29, 1.06))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.56, 0.11), Vector3(0.0, 0.30, 1.27), Vector3(-10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.80, 0.30, 0.11), Vector3(0.0, 0.24, -1.02))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.70, 0.06, 1.56), Vector3(0.0, 0.40, -0.10))
	# Thwart benches, bow locker and blue accent rail.
	for bench_z: float in [-0.62, 0.10, 0.68]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.80, 0.06, 0.16), Vector3(0.0, 0.47, bench_z))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.62, 0.14, 0.28), Vector3(0.0, 0.48, 0.86))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.64, 0.04, 0.06), Vector3(0.0, 0.48, 0.71))
	# Single mast, yard, patched cream sail and blue pennant.
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.40, 0.10))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.035, 0.05, 1.26, Vector3(0.0, 0.63, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(mast, &"gold_bright", 0.05, 0.09, Vector3(0.0, 1.28, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(mast, &"wood_light", 0.028, 0.028, 0.90, Vector3(0.0, 1.16, 0.02), Vector3(0.0, 0.0, 90.0), 6)
	var sail := PlaceholderPalette.group(mast, "Sail", Vector3(0.0, 0.84, 0.05))
	PlaceholderPalette.box(sail, &"canvas", Vector3(0.76, 0.62, 0.035), Vector3.ZERO)
	PlaceholderPalette.box(sail, &"canvas_dark", Vector3(0.22, 0.18, 0.03), Vector3(-0.17, 0.14, 0.018))
	PlaceholderPalette.box(sail, &"canvas_dark", Vector3(0.16, 0.24, 0.03), Vector3(0.20, -0.16, 0.018), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.box(sail, &"team_blue_light", Vector3(0.15, 0.13, 0.032), Vector3(-0.10, -0.17, 0.02))
	PlaceholderPalette.box(sail, &"rope", Vector3(0.78, 0.035, 0.045), Vector3(0.0, 0.31, 0.0))
	PlaceholderPalette.box(sail, &"rope", Vector3(0.78, 0.035, 0.045), Vector3(0.0, -0.31, 0.0))
	var pennant := PlaceholderPalette.group(mast, "Banner", Vector3(0.0, 1.27, 0.0))
	PlaceholderPalette.box(pennant, &"gold", Vector3(0.05, 0.20, 0.045), Vector3.ZERO)
	PlaceholderPalette.box(pennant, &"team_blue", Vector3(0.32, 0.15, 0.035), Vector3(0.18, 0.0, 0.0))
	PlaceholderPalette.box(pennant, &"team_blue_light", Vector3(0.13, 0.06, 0.04), Vector3(0.15, 0.02, 0.0))
	PlaceholderPalette.prism(pennant, &"team_blue_dark", Vector3(0.14, 0.15, 0.035), Vector3(0.41, 0.0, 0.0), Vector3(0.0, 0.0, -90.0))
	_rope_run(root, &"rope", Vector3(0.0, 1.68, 0.10), Vector3(0.0, 0.52, 1.27), 0.022)
	_rope_run(root, &"rope", Vector3(0.0, 1.68, 0.10), Vector3(0.0, 0.50, -1.00), 0.022)
	# Fishing gear: draped net with floats, creel basket, fish crate.
	var nets := PlaceholderPalette.group(root, "Nets", Vector3(-0.40, 0.44, -0.62))
	PlaceholderPalette.box(nets, &"rope", Vector3(0.045, 0.30, 0.50), Vector3(-0.06, 0.0, 0.0))
	for net_bar: float in [-0.16, 0.02, 0.20]:
		PlaceholderPalette.box(nets, &"rope", Vector3(0.05, 0.28, 0.035), Vector3(-0.06, -0.01, net_bar))
	for float_z: float in [-0.20, 0.02, 0.22]:
		PlaceholderPalette.sphere(nets, &"wood_light", 0.055, 0.10, Vector3(-0.09, 0.17, float_z), Vector3.ZERO, 5, 2)
	PlaceholderPalette.torus(nets, &"rope", 0.05, 0.085, Vector3(-0.09, -0.15, 0.02), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.cylinder(root, &"thatch", 0.15, 0.18, 0.32, Vector3(0.16, 0.58, -0.78), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"wood_dark", 0.13, 0.17, Vector3(0.16, 0.70, -0.78), Vector3.ZERO, 8, 4)
	PlaceholderPalette.box(root, &"fish_blue", Vector3(0.05, 0.12, 0.03), Vector3(0.12, 0.80, -0.78), Vector3(0.0, 0.0, 18.0))
	PlaceholderPalette.box(root, &"fish_blue", Vector3(0.045, 0.10, 0.03), Vector3(0.20, 0.79, -0.80), Vector3(0.0, 0.0, -12.0))
	PlaceholderPalette.box(root, &"wood", Vector3(0.28, 0.24, 0.28), Vector3(0.10, 0.52, 0.38))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.30, 0.05, 0.30), Vector3(0.10, 0.60, 0.38))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.12, 0.06, 0.03), Vector3(0.10, 0.52, 0.53))
	# Two pairs of oars resting along the rails down to the water.
	for side: float in [-1.0, 1.0]:
		for oar_z: float in [-0.34, 0.02]:
			_rope_run(root, &"wood_light", Vector3(side * 0.42, 0.53, oar_z), Vector3(side * 0.62, 0.06, oar_z - 0.30), 0.042)
			_rope_run(root, &"plank_light", Vector3(side * 0.60, 0.11, oar_z - 0.27), Vector3(side * 0.63, 0.02, oar_z - 0.40), 0.085)
	return root


static func _build_war_galley() -> Node3D:
	var root := CharacterModelFactory._new_root("WarGalleyUnitModel")
	# Long clinker hull: keel, strakes, rails with pale trim and bow/stern wedges.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.34, 0.16, 3.05), Vector3(0.0, -0.12, -0.08))
	PlaceholderPalette.box(root, &"wood", Vector3(0.86, 0.30, 2.90), Vector3(0.0, 0.08, -0.10))
	PlaceholderPalette.box(root, &"plank", Vector3(1.08, 0.28, 2.70), Vector3(0.0, 0.34, -0.12))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.06, 0.12, 2.66), Vector3(side * 0.55, 0.36, -0.12))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 0.16, 2.72), Vector3(side * 0.56, 0.55, -0.12))
		PlaceholderPalette.box(root, &"gold", Vector3(0.095, 0.05, 2.68), Vector3(side * 0.565, 0.62, -0.12))
	_bow_wedge(root, &"wood", 0.86, 0.70, 0.30, Vector3(0.0, 0.08, 1.65))
	_bow_wedge(root, &"plank", 1.08, 0.72, 0.28, Vector3(0.0, 0.34, 1.60))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(1.06, 0.60, 0.46), Vector3(0.0, 0.42, -1.58), Vector3(0.0, 180.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(1.08, 0.07, 0.10), Vector3(0.0, 0.63, -1.42))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.90, 0.06, 2.52), Vector3(0.0, 0.47, -0.12))
	# Round shields along both rails, alternating team blue and blued steel.
	var shield_row := PlaceholderPalette.group(root, "ShieldRow", Vector3.ZERO)
	var shield_z: Array[float] = [-0.95, -0.32, 0.31, 0.94]
	for side: float in [-1.0, 1.0]:
		for index: int in range(shield_z.size()):
			var face_mat: StringName = &"team_blue" if index % 2 == 0 else &"steel_blued"
			var boss_mat: StringName = &"gold_bright" if index % 2 == 0 else &"steel_light"
			PlaceholderPalette.cylinder(shield_row, face_mat, 0.205, 0.205, 0.06, Vector3(side * 0.615, 0.43, shield_z[index]), Vector3(0.0, 0.0, 90.0), 9)
			PlaceholderPalette.torus(shield_row, &"steel_dark", 0.15, 0.21, Vector3(side * 0.645, 0.43, shield_z[index]), Vector3(0.0, 0.0, 90.0), 9, 4)
			PlaceholderPalette.sphere(shield_row, boss_mat, 0.06, 0.11, Vector3(side * 0.665, 0.43, shield_z[index]), Vector3.ZERO, 5, 2)
	# Carved beast-head prow rising from the bow.
	var prow := PlaceholderPalette.group(root, "BeastProw", Vector3(0.0, 0.70, 1.72))
	PlaceholderPalette.box(prow, &"wood_dark", Vector3(0.20, 0.64, 0.26), Vector3(0.0, 0.18, 0.0), Vector3(-16.0, 0.0, 0.0))
	PlaceholderPalette.box(prow, &"wood_dark", Vector3(0.30, 0.28, 0.44), Vector3(0.0, 0.56, 0.14))
	PlaceholderPalette.box(prow, &"wood_light", Vector3(0.21, 0.15, 0.26), Vector3(0.0, 0.50, 0.34))
	PlaceholderPalette.box(prow, &"wood", Vector3(0.18, 0.08, 0.24), Vector3(0.0, 0.37, 0.31), Vector3(12.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(prow, &"bone", Vector3(0.08, 0.26, 0.08), Vector3(side * 0.12, 0.78, 0.04), Vector3(0.0, 0.0, side * -26.0))
		PlaceholderPalette.sphere(prow, &"gold_bright", 0.038, 0.07, Vector3(side * 0.145, 0.62, 0.24), Vector3.ZERO, 5, 2)
		PlaceholderPalette.box(prow, &"bone", Vector3(0.035, 0.09, 0.035), Vector3(side * 0.06, 0.42, 0.43))
	PlaceholderPalette.box(prow, &"team_blue", Vector3(0.26, 0.07, 0.09), Vector3(0.0, 0.43, 0.06))
	# Raised stern archer platform with rails, shields and ladder.
	var deck := PlaceholderPalette.group(root, "ArcherPlatform", Vector3(0.0, 0.50, -1.34))
	PlaceholderPalette.box(deck, &"wood_dark", Vector3(0.86, 0.38, 0.74), Vector3(0.0, 0.19, 0.0))
	PlaceholderPalette.box(deck, &"plank_light", Vector3(0.94, 0.06, 0.84), Vector3(0.0, 0.41, 0.0))
	PlaceholderPalette.box(deck, &"team_blue", Vector3(0.88, 0.16, 0.05), Vector3(0.0, 0.20, 0.38))
	for side: float in [-1.0, 1.0]:
		for post_z: float in [-0.34, 0.30]:
			PlaceholderPalette.box(deck, &"wood", Vector3(0.07, 0.36, 0.07), Vector3(side * 0.40, 0.60, post_z))
		PlaceholderPalette.box(deck, &"wood_light", Vector3(0.08, 0.07, 0.76), Vector3(side * 0.40, 0.80, 0.0))
	PlaceholderPalette.box(deck, &"wood_light", Vector3(0.86, 0.07, 0.08), Vector3(0.0, 0.80, 0.35))
	for rung: float in [0.36, 0.58]:
		PlaceholderPalette.box(deck, &"wood_light", Vector3(0.32, 0.05, 0.06), Vector3(0.0, rung, 0.40))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(deck, &"wood_dark", Vector3(0.05, 0.52, 0.06), Vector3(side * 0.17, 0.26, 0.42), Vector3(-14.0, 0.0, 0.0))
	# Mast, yard, striped square sail, pennant and rigging.
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.47, 0.06))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.06, 0.075, 2.14, Vector3(0.0, 1.07, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(mast, &"gold_bright", 0.07, 0.13, Vector3(0.0, 2.18, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(mast, &"wood_light", 0.04, 0.04, 1.44, Vector3(0.0, 1.92, 0.03), Vector3(0.0, 0.0, 90.0), 6)
	var sail := PlaceholderPalette.group(mast, "Sail", Vector3(0.0, 1.34, 0.09))
	PlaceholderPalette.box(sail, &"canvas", Vector3(1.26, 1.18, 0.04), Vector3.ZERO)
	for stripe_y: float in [0.40, 0.0, -0.40]:
		PlaceholderPalette.box(sail, &"team_blue", Vector3(1.27, 0.19, 0.048), Vector3(0.0, stripe_y, 0.005))
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(1.28, 0.10, 0.05), Vector3(0.0, -0.56, 0.006))
	PlaceholderPalette.box(sail, &"gold", Vector3(1.28, 0.06, 0.05), Vector3(0.0, 0.57, 0.006))
	PlaceholderPalette.box(sail, &"team_blue_light", Vector3(0.86, 0.10, 0.05), Vector3(0.0, 0.20, 0.007))
	var pennant := PlaceholderPalette.group(mast, "Banner", Vector3(0.0, 2.12, 0.0))
	PlaceholderPalette.box(pennant, &"team_blue", Vector3(0.50, 0.18, 0.035), Vector3(0.27, 0.0, 0.0))
	PlaceholderPalette.box(pennant, &"team_blue_light", Vector3(0.20, 0.07, 0.04), Vector3(0.22, 0.03, 0.0))
	PlaceholderPalette.prism(pennant, &"team_blue_dark", Vector3(0.20, 0.18, 0.035), Vector3(0.62, 0.0, 0.0), Vector3(0.0, 0.0, -90.0))
	_rope_run(root, &"rope", Vector3(0.0, 2.60, 0.06), Vector3(0.0, 0.66, 1.80), 0.025)
	_rope_run(root, &"rope", Vector3(0.0, 2.60, 0.06), Vector3(0.0, 1.32, -1.34), 0.025)
	for side: float in [-1.0, 1.0]:
		_rope_run(root, &"rope", Vector3(0.0, 2.60, 0.06), Vector3(side * 0.56, 0.62, -0.20), 0.022)
	# Three oars per side resting along the hull down to the waterline.
	for side: float in [-1.0, 1.0]:
		for oar_z: float in [-0.70, -0.08, 0.54]:
			_rope_run(root, &"wood_light", Vector3(side * 0.48, 0.56, oar_z), Vector3(side * 0.64, 0.10, oar_z - 0.62), 0.04)
			_rope_run(root, &"plank_light", Vector3(side * 0.63, 0.14, oar_z - 0.58), Vector3(side * 0.65, 0.05, oar_z - 0.74), 0.08)
	return root


static func _build_ram_ship() -> Node3D:
	var root := CharacterModelFactory._new_root("RamShipUnitModel")
	# Reinforced hull: dark timbers wrapped in iron bands and strakes.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.32, 0.16, 2.36), Vector3(0.0, -0.12, -0.10))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.82, 0.30, 2.24), Vector3(0.0, 0.08, -0.10))
	PlaceholderPalette.box(root, &"wood", Vector3(1.04, 0.28, 2.10), Vector3(0.0, 0.34, -0.11))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_blued", Vector3(0.075, 0.20, 2.08), Vector3(side * 0.53, 0.34, -0.11))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 0.14, 2.16), Vector3(side * 0.54, 0.55, -0.11))
		for band_z: float in [-0.86, -0.10, 0.64]:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.10, 0.42, 0.15), Vector3(side * 0.55, 0.34, band_z))
	for band_z: float in [-0.86, -0.10, 0.64]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(1.15, 0.085, 0.15), Vector3(0.0, 0.34, band_z))
		PlaceholderPalette.box(root, &"gold", Vector3(0.18, 0.085, 0.16), Vector3(0.0, 0.34, band_z))
	_bow_wedge(root, &"wood_dark", 0.82, 0.56, 0.30, Vector3(0.0, 0.08, 1.36))
	_bow_wedge(root, &"wood", 1.04, 0.58, 0.28, Vector3(0.0, 0.34, 1.33))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.96, 0.44, 0.12), Vector3(0.0, 0.30, -1.20))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.96, 0.11, 0.05), Vector3(0.0, 0.40, -1.255))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.86, 0.06, 2.04), Vector3(0.0, 0.47, -0.11))
	# Heavy iron ram head bolted over the bow.
	var ram := PlaceholderPalette.group(root, "RamHead", Vector3(0.0, 0.36, 1.50))
	PlaceholderPalette.cylinder(ram, &"iron_dark", 0.25, 0.19, 0.34, Vector3(0.0, 0.0, 0.10), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.torus(ram, &"gold", 0.17, 0.26, Vector3(0.0, 0.0, 0.27), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.box(ram, &"steel", Vector3(0.46, 0.42, 0.24), Vector3(0.0, 0.0, 0.33))
	PlaceholderPalette.prism(ram, &"steel_light", Vector3(0.44, 0.44, 0.26), Vector3(0.0, 0.0, 0.50), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(ram, &"steel_light", Vector3(0.50, 0.10, 0.16), Vector3(0.0, 0.20, 0.36))
	PlaceholderPalette.box(ram, &"iron_dark", Vector3(0.50, 0.09, 0.18), Vector3(0.0, 0.0, 0.36))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.torus(ram, &"bronze", 0.045, 0.105, Vector3(side * 0.26, 0.14, 0.30), Vector3(0.0, 0.0, 90.0), 8, 4)
		PlaceholderPalette.sphere(ram, &"gold_bright", 0.045, 0.08, Vector3(side * 0.15, 0.20, 0.42), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(ram, &"team_blue", Vector3(0.30, 0.10, 0.05), Vector3(0.0, -0.02, 0.46))
	# Blue shields along the gunwales.
	var shields := PlaceholderPalette.group(root, "ShieldRow", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		for shield_z: float in [-0.62, 0.14]:
			PlaceholderPalette.cylinder(shields, &"team_blue", 0.20, 0.20, 0.06, Vector3(side * 0.60, 0.44, shield_z), Vector3(0.0, 0.0, 90.0), 9)
			PlaceholderPalette.torus(shields, &"iron_dark", 0.145, 0.205, Vector3(side * 0.63, 0.44, shield_z), Vector3(0.0, 0.0, 90.0), 9, 4)
			PlaceholderPalette.sphere(shields, &"steel_light", 0.06, 0.11, Vector3(side * 0.65, 0.44, shield_z), Vector3.ZERO, 5, 2)
	# Stout mast, short sail, iron boom and rigging.
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.47, -0.04))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.07, 0.085, 1.64, Vector3(0.0, 0.82, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(mast, &"iron_dark", 0.065, 0.12, Vector3(0.0, 1.68, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(mast, &"wood_light", 0.042, 0.042, 1.20, Vector3(0.0, 1.40, 0.04), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.torus(mast, &"iron_dark", 0.065, 0.12, Vector3(0.0, 1.00, 0.0), Vector3.ZERO, 8, 4)
	var sail := PlaceholderPalette.group(mast, "Sail", Vector3(0.0, 0.98, 0.10))
	PlaceholderPalette.box(sail, &"canvas", Vector3(1.04, 0.82, 0.04), Vector3.ZERO)
	PlaceholderPalette.box(sail, &"team_blue", Vector3(1.05, 0.20, 0.048), Vector3(0.0, 0.26, 0.004))
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(1.06, 0.16, 0.05), Vector3(0.0, -0.32, 0.005))
	PlaceholderPalette.box(sail, &"gold", Vector3(1.06, 0.06, 0.05), Vector3(0.0, 0.40, 0.005))
	PlaceholderPalette.box(sail, &"team_blue_light", Vector3(0.26, 0.10, 0.05), Vector3(0.0, 0.06, 0.006))
	_rope_run(root, &"rope", Vector3(0.0, 2.06, -0.04), Vector3(0.0, 0.56, 1.56), 0.026)
	_rope_run(root, &"rope", Vector3(0.0, 2.06, -0.04), Vector3(0.0, 0.56, -1.18), 0.026)
	# Boarding grapnels and coiled ropes on the bow deck.
	var hooks := PlaceholderPalette.group(root, "BoardingHooks", Vector3(0.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(hooks, &"rope", 0.028, 0.028, 0.28, Vector3(side * 0.32, 0.62, 1.10), Vector3(18.0, 0.0, side * -14.0), 5)
		PlaceholderPalette.torus(hooks, &"iron_dark", 0.07, 0.12, Vector3(side * 0.36, 0.50, 1.18), Vector3(0.0, 90.0, 0.0), 8, 4)
		PlaceholderPalette.prism(hooks, &"steel_light", Vector3(0.08, 0.16, 0.07), Vector3(side * 0.40, 0.44, 1.22), Vector3(0.0, 0.0, side * -70.0))
		PlaceholderPalette.torus(hooks, &"rope", 0.09, 0.15, Vector3(side * 0.27, 0.52, 0.46), Vector3(0.0, 0.0, 90.0), 9, 4)
	# Blue banner on a stern staff.
	var banner := PlaceholderPalette.group(root, "Banner", Vector3(0.0, 0.50, -1.10))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.035, 0.045, 1.18, Vector3(0.0, 0.59, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.065, 0.12, Vector3(0.0, 1.20, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.52, 0.34, 0.04), Vector3(0.28, 0.96, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.54, 0.06, 0.05), Vector3(0.28, 1.13, 0.0))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.24, 0.12, 0.045), Vector3(0.22, 0.98, 0.006))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.52, 0.20, 0.04), Vector3(0.28, 0.69, 0.0), Vector3(0.0, 0.0, 180.0))
	return root


static func _build_fire_ship() -> Node3D:
	var root := CharacterModelFactory._new_root("FireShipUnitModel")
	# Low sleek hull with blue trim strakes and a pointed bow and stern.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.30, 0.12, 2.16), Vector3(0.0, -0.08, -0.05))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.76, 0.26, 2.14), Vector3(0.0, 0.06, -0.04))
	PlaceholderPalette.box(root, &"wood", Vector3(0.96, 0.20, 2.02), Vector3(0.0, 0.28, -0.06))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.07, 0.095, 2.02), Vector3(side * 0.49, 0.31, -0.06))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.085, 0.09, 2.08), Vector3(side * 0.50, 0.43, -0.06))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.075, 0.04, 1.96), Vector3(side * 0.50, 0.37, -0.06))
	_bow_wedge(root, &"wood_dark", 0.76, 0.52, 0.26, Vector3(0.0, 0.06, 1.23))
	_bow_wedge(root, &"wood", 0.96, 0.54, 0.20, Vector3(0.0, 0.28, 1.20))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(0.94, 0.44, 0.32), Vector3(0.0, 0.26, -1.33), Vector3(0.0, 180.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.95, 0.07, 0.06), Vector3(0.0, 0.40, -1.08))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.78, 0.05, 1.86), Vector3(0.0, 0.38, -0.06))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.06, 0.46, 0.26), Vector3(0.0, 0.14, -1.36), Vector3(12.0, 0.0, 0.0))
	# Pitch braziers and fire pots clustered on the bow, burning with warm emissive flames.
	var fire := PlaceholderPalette.group(root, "Braziers", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(fire, &"iron_dark", 0.15, 0.10, 0.16, Vector3(side * 0.20, 0.49, 0.88), Vector3.ZERO, 8)
		PlaceholderPalette.cylinder(fire, &"ember_red", 0.13, 0.13, 0.05, Vector3(side * 0.20, 0.585, 0.88), Vector3.ZERO, 8)
		PlaceholderPalette.prism(fire, &"flame_orange", Vector3(0.20, 0.32, 0.18), Vector3(side * 0.20, 0.74, 0.88))
		PlaceholderPalette.prism(fire, &"flame_yellow", Vector3(0.11, 0.20, 0.10), Vector3(side * 0.21, 0.80, 0.89), Vector3(0.0, 24.0, 0.0))
		PlaceholderPalette.box(fire, &"team_blue", Vector3(0.32, 0.05, 0.12), Vector3(side * 0.20, 0.42, 0.88))
	PlaceholderPalette.cylinder(fire, &"wood_dark", 0.19, 0.15, 0.24, Vector3(0.0, 0.56, 1.26), Vector3.ZERO, 8)
	PlaceholderPalette.torus(fire, &"iron_dark", 0.15, 0.20, Vector3(0.0, 0.64, 1.26), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(fire, &"ember_red", 0.155, 0.155, 0.05, Vector3(0.0, 0.69, 1.26), Vector3.ZERO, 8)
	PlaceholderPalette.prism(fire, &"flame_orange", Vector3(0.24, 0.40, 0.20), Vector3(0.0, 0.88, 1.26))
	PlaceholderPalette.prism(fire, &"flame_yellow", Vector3(0.13, 0.24, 0.11), Vector3(0.02, 0.94, 1.26), Vector3(0.0, -20.0, 0.0))
	PlaceholderPalette.cylinder(fire, &"iron_dark", 0.04, 0.05, 0.38, Vector3(0.24, 0.50, 1.10), Vector3(0.0, 0.0, -22.0), 5)
	# Small lateen sail on a short mast with blue pennant.
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.38, -0.04))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.05, 0.065, 1.62, Vector3(0.0, 0.81, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(mast, &"gold_bright", 0.055, 0.10, Vector3(0.0, 1.65, 0.0), Vector3.ZERO, 6, 3)
	_rope_run(mast, &"wood_light", Vector3(-0.62, 0.66, 0.08), Vector3(0.64, 1.32, 0.08), 0.065)
	var sail := PlaceholderPalette.group(mast, "LateenSail", Vector3(-0.04, 0.84, 0.11))
	PlaceholderPalette.prism(sail, &"canvas", Vector3(0.84, 1.04, 0.04), Vector3(-0.04, 0.06, 0.0), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.prism(sail, &"team_blue", Vector3(0.83, 0.46, 0.046), Vector3(0.06, 0.22, 0.005), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(sail, &"cloth_cream", Vector3(0.50, 0.11, 0.046), Vector3(-0.02, -0.06, 0.006), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(sail, &"gold", Vector3(0.62, 0.05, 0.05), Vector3(-0.17, -0.32, 0.006), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(0.18, 0.8, 0.04), Vector3(0.10, 0.08, -0.03), Vector3(0.0, 0.0, -28.0))
	_rope_run(root, &"rope", Vector3(0.0, 1.98, -0.04), Vector3(0.0, 0.48, -1.02), 0.022)
	_rope_run(root, &"rope", Vector3(0.0, 1.98, -0.04), Vector3(0.0, 0.46, 0.92), 0.022)
	# Oil casks lashed amidships and blue stern shields.
	var casks := PlaceholderPalette.group(root, "OilCasks", Vector3.ZERO)
	for cask: Vector3 in [Vector3(-0.20, 0.53, -0.32), Vector3(0.17, 0.53, -0.42), Vector3(0.0, 0.53, -0.72)]:
		PlaceholderPalette.cylinder(casks, &"wood", 0.13, 0.135, 0.30, cask, Vector3.ZERO, 8)
		PlaceholderPalette.torus(casks, &"iron_dark", 0.105, 0.155, cask + Vector3(0.0, 0.08, 0.0), Vector3.ZERO, 8, 4)
		PlaceholderPalette.torus(casks, &"iron_dark", 0.105, 0.155, cask + Vector3(0.0, -0.08, 0.0), Vector3.ZERO, 8, 4)
		PlaceholderPalette.cylinder(casks, &"log_end", 0.11, 0.11, 0.03, cask + Vector3(0.0, 0.165, 0.0), Vector3.ZERO, 8)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"team_blue", 0.175, 0.175, 0.055, Vector3(side * 0.565, 0.36, -0.60), Vector3(0.0, 0.0, 90.0), 9)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(side * 0.60, 0.36, -0.60), Vector3.ZERO, 5, 2)
	return root


static func _build_flagship() -> Node3D:
	var root := CharacterModelFactory._new_root("FlagshipUnitModel")
	# Great longship hull with gilded trim, blue strakes, bow and stern wedges.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.40, 0.16, 3.34), Vector3(0.0, -0.09, -0.10))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.98, 0.32, 3.24), Vector3(0.0, 0.08, -0.10))
	PlaceholderPalette.box(root, &"wood", Vector3(1.24, 0.30, 3.10), Vector3(0.0, 0.36, -0.10))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.07, 0.11, 3.06), Vector3(side * 0.635, 0.42, -0.10))
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.06, 0.10, 3.06), Vector3(side * 0.64, 0.54, -0.10))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.095, 0.15, 3.12), Vector3(side * 0.645, 0.64, -0.10))
		PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.055, 3.08), Vector3(side * 0.65, 0.72, -0.10))
	_bow_wedge(root, &"wood_dark", 0.98, 0.68, 0.32, Vector3(0.0, 0.08, 1.82))
	_bow_wedge(root, &"wood", 1.24, 0.68, 0.30, Vector3(0.0, 0.36, 1.82))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(1.22, 0.56, 0.50), Vector3(0.0, 0.44, -1.94), Vector3(0.0, 180.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(1.24, 0.075, 0.10), Vector3(0.0, 0.69, -1.72))
	PlaceholderPalette.box(root, &"team_blue", Vector3(1.20, 0.16, 0.06), Vector3(0.0, 0.50, -1.80))
	PlaceholderPalette.box(root, &"plank_light", Vector3(1.04, 0.06, 2.96), Vector3(0.0, 0.50, -0.10))
	# Prow to stern shield row in blue and blued steel with rims and bosses.
	var shields := PlaceholderPalette.group(root, "ShieldRow", Vector3.ZERO)
	var shield_z: Array[float] = [-1.02, -0.36, 0.30, 0.96]
	for side: float in [-1.0, 1.0]:
		for index: int in range(shield_z.size()):
			var face_mat: StringName = &"team_blue" if index % 2 == 0 else &"steel_blued"
			var boss_mat: StringName = &"gold_bright" if index % 2 == 0 else &"steel_light"
			PlaceholderPalette.cylinder(shields, face_mat, 0.20, 0.20, 0.06, Vector3(side * 0.665, 0.45, shield_z[index]), Vector3(0.0, 0.0, 90.0), 9)
			PlaceholderPalette.torus(shields, &"steel_dark", 0.145, 0.205, Vector3(side * 0.69, 0.45, shield_z[index]), Vector3(0.0, 0.0, 90.0), 9, 4)
			PlaceholderPalette.sphere(shields, boss_mat, 0.048, 0.09, Vector3(side * 0.70, 0.45, shield_z[index]), Vector3.ZERO, 5, 2)
	# Raised stern castle with rails, gilded finials, ladder and braziers.
	var castle := PlaceholderPalette.group(root, "SternCastle", Vector3(0.0, 0.50, -1.34))
	PlaceholderPalette.box(castle, &"wood_dark", Vector3(0.98, 0.46, 0.78), Vector3(0.0, 0.23, 0.0))
	PlaceholderPalette.box(castle, &"plank_light", Vector3(1.08, 0.06, 0.88), Vector3(0.0, 0.49, 0.0))
	PlaceholderPalette.box(castle, &"gold", Vector3(1.10, 0.05, 0.08), Vector3(0.0, 0.46, 0.42))
	PlaceholderPalette.box(castle, &"team_blue", Vector3(0.94, 0.20, 0.05), Vector3(0.0, 0.22, 0.40))
	for side: float in [-1.0, 1.0]:
		for post_z: float in [-0.36, 0.32]:
			PlaceholderPalette.box(castle, &"wood", Vector3(0.075, 0.46, 0.075), Vector3(side * 0.46, 0.74, post_z))
		PlaceholderPalette.box(castle, &"wood_light", Vector3(0.085, 0.075, 0.80), Vector3(side * 0.46, 0.95, 0.0))
		PlaceholderPalette.sphere(castle, &"gold_bright", 0.06, 0.11, Vector3(side * 0.46, 1.02, 0.34), Vector3.ZERO, 6, 3)
		PlaceholderPalette.cylinder(castle, &"iron_dark", 0.11, 0.075, 0.14, Vector3(side * 0.34, 0.59, 0.10), Vector3.ZERO, 7)
		PlaceholderPalette.prism(castle, &"flame_orange", Vector3(0.15, 0.26, 0.14), Vector3(side * 0.34, 0.77, 0.10))
		PlaceholderPalette.prism(castle, &"flame_yellow", Vector3(0.085, 0.16, 0.08), Vector3(side * 0.34, 0.81, 0.10))
	PlaceholderPalette.box(castle, &"wood_light", Vector3(0.94, 0.075, 0.085), Vector3(0.0, 0.95, 0.38))
	for rung: float in [0.16, 0.34, 0.50]:
		PlaceholderPalette.box(castle, &"wood_light", Vector3(0.32, 0.052, 0.065), Vector3(0.0, rung, 0.44))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(castle, &"wood_dark", Vector3(0.05, 0.60, 0.065), Vector3(side * 0.17, 0.30, 0.47), Vector3(-13.0, 0.0, 0.0))
	# Tall mast with great blue sail, gold sun emblem and gilded yard ends.
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.50, 0.0))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.075, 0.095, 3.20, Vector3(0.0, 1.60, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(mast, &"gold_bright", 0.085, 0.16, Vector3(0.0, 3.24, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(mast, &"wood_light", 0.05, 0.05, 1.30, Vector3(0.0, 2.84, 0.06), Vector3(0.0, 0.0, 90.0), 6)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(mast, &"gold_bright", 0.055, 0.10, Vector3(side * 0.66, 2.84, 0.06), Vector3.ZERO, 6, 3)
	var sail := PlaceholderPalette.group(mast, "Sail", Vector3(0.0, 2.02, 0.13))
	PlaceholderPalette.box(sail, &"team_blue", Vector3(1.42, 1.46, 0.05), Vector3.ZERO)
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(1.43, 0.16, 0.056), Vector3(0.0, -0.66, 0.004))
	PlaceholderPalette.box(sail, &"gold", Vector3(1.44, 0.08, 0.058), Vector3(0.0, 0.70, 0.004))
	PlaceholderPalette.box(sail, &"team_blue_light", Vector3(1.08, 0.14, 0.056), Vector3(0.0, 0.36, 0.006))
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(0.14, 1.40, 0.054), Vector3(-0.36, 0.0, 0.005))
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(0.14, 1.40, 0.054), Vector3(0.36, 0.0, 0.005))
	PlaceholderPalette.torus(sail, &"gold_bright", 0.17, 0.26, Vector3(0.0, -0.04, 0.075), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.sphere(sail, &"gold_bright", 0.10, 0.18, Vector3(0.0, -0.04, 0.085), Vector3.ZERO, 6, 3)
	for ray: Vector2 in [Vector2(0.0, 0.24), Vector2(0.0, -0.24), Vector2(0.24, 0.0), Vector2(-0.24, 0.0)]:
		if absf(ray.x) > 0.0:
			PlaceholderPalette.box(sail, &"gold_bright", Vector3(0.26, 0.055, 0.06), Vector3(ray.x * 1.35, -0.04 + ray.y, 0.08))
		else:
			PlaceholderPalette.box(sail, &"gold_bright", Vector3(0.055, 0.26, 0.06), Vector3(0.0, -0.04 + ray.y * 1.35, 0.08))
	# Twin stern flag poles with blue pennants and rigging.
	var flags := PlaceholderPalette.group(root, "FlagPoles", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(flags, &"wood_dark", 0.028, 0.038, 0.92, Vector3(side * 0.44, 1.92, -1.20), Vector3.ZERO, 6)
		PlaceholderPalette.sphere(flags, &"gold_bright", 0.05, 0.09, Vector3(side * 0.44, 2.41, -1.20), Vector3.ZERO, 5, 2)
		PlaceholderPalette.box(flags, &"team_blue", Vector3(0.035, 0.22, 0.40), Vector3(side * 0.44, 2.28, -1.42))
		PlaceholderPalette.box(flags, &"team_blue_light", Vector3(0.04, 0.08, 0.16), Vector3(side * 0.44, 2.30, -1.36))
		PlaceholderPalette.prism(flags, &"team_blue_dark", Vector3(0.04, 0.20, 0.035), Vector3(side * 0.44, 2.28, -1.70), Vector3(-90.0, 0.0, 0.0))
	_rope_run(root, &"rope", Vector3(0.0, 3.80, 0.0), Vector3(0.0, 0.78, 2.10), 0.028)
	_rope_run(root, &"rope", Vector3(0.0, 3.80, 0.0), Vector3(0.0, 1.44, -1.34), 0.028)
	for side: float in [-1.0, 1.0]:
		_rope_run(root, &"rope", Vector3(0.0, 3.80, 0.0), Vector3(side * 0.64, 0.74, -0.30), 0.024)
		_rope_run(root, &"rope", Vector3(0.0, 3.80, 0.0), Vector3(side * 0.48, 0.72, 1.20), 0.024)
	# Carved gilded dragon figurehead curling up from the prow.
	var prow := PlaceholderPalette.group(root, "Figurehead", Vector3(0.0, 0.70, 1.74))
	PlaceholderPalette.box(prow, &"wood_dark", Vector3(0.22, 0.76, 0.28), Vector3(0.0, 0.26, -0.02), Vector3(-14.0, 0.0, 0.0))
	PlaceholderPalette.box(prow, &"wood_dark", Vector3(0.32, 0.30, 0.44), Vector3(0.0, 0.68, 0.14))
	PlaceholderPalette.box(prow, &"gold", Vector3(0.24, 0.17, 0.24), Vector3(0.0, 0.62, 0.38))
	PlaceholderPalette.box(prow, &"wood", Vector3(0.20, 0.09, 0.24), Vector3(0.0, 0.48, 0.34), Vector3(12.0, 0.0, 0.0))
	PlaceholderPalette.prism(prow, &"gold_bright", Vector3(0.10, 0.30, 0.10), Vector3(0.0, 0.94, 0.02), Vector3(-16.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(prow, &"gold", Vector3(0.09, 0.30, 0.09), Vector3(side * 0.13, 0.90, 0.02), Vector3(0.0, 0.0, side * -28.0))
		PlaceholderPalette.sphere(prow, &"team_blue_light", 0.04, 0.07, Vector3(side * 0.155, 0.74, 0.24), Vector3.ZERO, 5, 2)
		PlaceholderPalette.box(prow, &"bone", Vector3(0.038, 0.10, 0.038), Vector3(side * 0.065, 0.53, 0.45))
		PlaceholderPalette.prism(prow, &"team_blue", Vector3(0.07, 0.24, 0.26), Vector3(side * 0.17, 0.68, -0.10), Vector3(-14.0, 0.0, side * 22.0))
	PlaceholderPalette.box(prow, &"gold_bright", Vector3(0.30, 0.07, 0.10), Vector3(0.0, 0.83, 0.10))
	return root
