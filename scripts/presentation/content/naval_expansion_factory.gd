class_name NavalExpansionFactory
extends RefCounted
## Builds the five ship-expansion naval unit models (scout skiff, merchant cog,
## ballista galley, turtle ship, bombard galleon). Hull length runs along +Z
## with the bow forward, waterline at y ~= 0 and the keel dipping slightly
## below it. Primitive-only, cached PlaceholderPalette materials, no scripts or
## physics. Each ship keeps an unmistakable silhouette and stays below the
## Flagship in height and mesh detail while honoring the naval bounds policy.


## Returns a new model for a ship-expansion key, or null for an unknown key.
static func build(key: StringName) -> Node3D:
	match key:
		&"unit.scout_skiff":
			return _build_scout_skiff()
		&"unit.merchant_cog":
			return _build_merchant_cog()
		&"unit.ballista_galley":
			return _build_ballista_galley()
		&"unit.turtle_ship":
			return _build_turtle_ship()
		&"unit.bombard_galleon":
			return _build_bombard_galleon()
		&"unit.transport_ship":
			return _build_transport_ship()
		_:
			push_warning("NavalExpansionFactory: unknown naval expansion key '%s'." % String(key))
			return null


## Pointed hull bow wedge (apex toward +Z) from a rotated prism.
static func _bow_wedge(root: Node3D, mat_id: StringName, width: float, length: float, height: float, pos: Vector3) -> void:
	PlaceholderPalette.prism(root, mat_id, Vector3(width, length, height), pos, Vector3(90.0, 0.0, 0.0))


## Thin beam between two points (rope, oar shaft, crane boom or yard).
static func _rope_run(root: Node3D, mat_id: StringName, from: Vector3, to: Vector3, thickness: float = 0.03) -> void:
	var delta: Vector3 = to - from
	var length: float = delta.length()
	if length <= 0.001:
		return
	var mid: Vector3 = (from + to) * 0.5
	var pitch_deg: float = rad_to_deg(-asin(clampf(delta.y / length, -1.0, 1.0)))
	var yaw_deg: float = rad_to_deg(atan2(delta.x, delta.z))
	PlaceholderPalette.box(root, mat_id, Vector3(thickness, thickness, length), mid, Vector3(pitch_deg, yaw_deg, 0.0), "Beam")


## Flat cloth pennant streaming toward +X from a pole top.
static func _pennant(root: Node3D, local_pos: Vector3, length: float, height: float, mat_id: StringName = &"team_blue") -> Node3D:
	var flag := PlaceholderPalette.group(root, "Pennant", local_pos)
	var half: float = length * 0.5
	PlaceholderPalette.box(flag, mat_id, Vector3(length * 0.72, height, 0.03), Vector3(half * 0.72, 0.0, 0.0))
	PlaceholderPalette.box(flag, &"team_blue_light", Vector3(length * 0.30, height * 0.42, 0.034), Vector3(half * 0.55, height * 0.10, 0.0))
	PlaceholderPalette.prism(flag, &"team_blue_dark", Vector3(length * 0.30, height, 0.03), Vector3(half * 1.22, 0.0, 0.0), Vector3(0.0, 0.0, -90.0))
	return flag


## Small barrel (body, two iron hoops and pale lid) used on cargo/gun decks.
static func _barrel(root: Node3D, pos: Vector3, radius: float = 0.11, height: float = 0.26, mat_id: StringName = &"wood") -> void:
	PlaceholderPalette.cylinder(root, mat_id, radius * 0.94, radius, height, pos, Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"iron_dark", radius * 0.82, radius * 1.12, pos + Vector3(0.0, height * 0.27, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.torus(root, &"iron_dark", radius * 0.82, radius * 1.12, pos - Vector3(0.0, height * 0.27, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(root, &"log_end", radius * 0.80, radius * 0.80, 0.03, pos + Vector3(0.0, height * 0.5 + 0.005, 0.0), Vector3.ZERO, 8)


## Loose cargo crate with a pale plank lid and optional team-blue strap.
static func _crate(root: Node3D, pos: Vector3, size: float, strapped: bool = true) -> void:
	PlaceholderPalette.box(root, &"wood", Vector3(size, size, size), pos)
	PlaceholderPalette.box(root, &"plank_light", Vector3(size + 0.03, 0.045, size + 0.03), pos + Vector3(0.0, size * 0.5, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(size + 0.02, 0.05, size + 0.02), pos - Vector3(0.0, size * 0.30, 0.0))
	if strapped:
		PlaceholderPalette.box(root, &"team_blue", Vector3(size + 0.035, 0.06, 0.055), pos + Vector3(0.0, 0.0, 0.0))


## Minimal crew figure: torso, head and team-blue cap (three primitives).
static func _crew_figure(root: Node3D, pos: Vector3, torso_mat: StringName, facing_deg: float = 0.0) -> void:
	var figure := PlaceholderPalette.group(root, "CrewFigure", pos, Vector3(0.0, facing_deg, 0.0))
	PlaceholderPalette.box(figure, torso_mat, Vector3(0.13, 0.20, 0.10), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.sphere(figure, &"skin", 0.055, 0.11, Vector3(0.0, 0.26, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(figure, &"team_blue", Vector3(0.13, 0.045, 0.12), Vector3(0.0, 0.32, 0.0))


static func _build_scout_skiff() -> Node3D:
	var root := CharacterModelFactory._new_root("ScoutSkiffUnitModel")
	# Narrow clinker skiff: pale keel, low strakes, blue trim and a slim silhouette.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 0.08, 2.06), Vector3(0.0, -0.06, -0.02))
	PlaceholderPalette.box(root, &"wood", Vector3(0.42, 0.20, 2.02), Vector3(0.0, 0.06, -0.02))
	PlaceholderPalette.box(root, &"plank", Vector3(0.60, 0.16, 1.96), Vector3(0.0, 0.22, -0.02))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.05, 0.11, 1.94), Vector3(side * 0.31, 0.22, -0.02))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.07, 2.00), Vector3(side * 0.33, 0.32, -0.02))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.068, 0.035, 1.90), Vector3(side * 0.335, 0.275, -0.02))
	_bow_wedge(root, &"wood", 0.42, 0.44, 0.20, Vector3(0.0, 0.06, 1.20))
	_bow_wedge(root, &"plank", 0.60, 0.46, 0.16, Vector3(0.0, 0.22, 1.16))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.58, 0.26, 0.09), Vector3(0.0, 0.20, -1.03))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.50, 0.07, 0.035), Vector3(0.0, 0.24, -1.08))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.52, 0.045, 1.80), Vector3(0.0, 0.31, -0.04))
	for bench_z: float in [-0.56, 0.12, 0.66]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.56, 0.045, 0.11), Vector3(0.0, 0.35, bench_z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.045, 0.30, 0.06), Vector3(0.0, 0.02, -1.10), Vector3(14.0, 0.0, 0.0))
	# Oars: two short pairs angling down to the waterline.
	var oars := PlaceholderPalette.group(root, "Oars", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		for oar_z: float in [-0.36, 0.30]:
			_rope_run(oars, &"wood_light", Vector3(side * 0.30, 0.34, oar_z), Vector3(side * 0.45, 0.07, oar_z - 0.30), 0.034)
			_rope_run(oars, &"plank_light", Vector3(side * 0.43, 0.11, oar_z - 0.26), Vector3(side * 0.46, 0.03, oar_z - 0.38), 0.07)
	# Slim mast with a lookout basket, lateen yard and a small blue pennant.
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.32, 0.10))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.03, 0.04, 1.50, Vector3(0.0, 0.75, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(mast, &"gold_bright", 0.04, 0.08, Vector3(0.0, 1.52, 0.0), Vector3.ZERO, 6, 3)
	var basket := PlaceholderPalette.group(mast, "LookoutBasket", Vector3(0.0, 1.14, 0.0))
	PlaceholderPalette.cylinder(basket, &"plank", 0.070, 0.060, 0.09, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.torus(basket, &"wood", 0.070, 0.105, Vector3(0.0, 0.055, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.box(basket, &"wood_light", Vector3(0.025, 0.10, 0.025), Vector3(0.08, 0.06, 0.0))
	_rope_run(mast, &"wood_light", Vector3(-0.52, 0.50, 0.05), Vector3(0.56, 1.24, 0.05), 0.035)
	var sail := PlaceholderPalette.group(mast, "LateenSail", Vector3(-0.03, 0.86, 0.09))
	PlaceholderPalette.prism(sail, &"canvas", Vector3(0.74, 0.94, 0.035), Vector3(-0.03, 0.06, 0.0), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.prism(sail, &"team_blue", Vector3(0.70, 0.38, 0.04), Vector3(0.05, 0.18, 0.005), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(sail, &"cloth_cream", Vector3(0.42, 0.09, 0.04), Vector3(-0.02, -0.06, 0.006), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(0.16, 0.74, 0.034), Vector3(0.09, 0.06, -0.025), Vector3(0.0, 0.0, -28.0))
	_pennant(mast, Vector3(0.0, 1.74, 0.0), 0.34, 0.12)
	# Minimal crew: helmsman aft and a lookout forward.
	var crew := PlaceholderPalette.group(root, "Crew", Vector3.ZERO)
	_crew_figure(crew, Vector3(0.09, 0.35, -0.62), &"cloth_brown", 20.0)
	_crew_figure(crew, Vector3(-0.08, 0.35, 0.58), &"cloth_red", -15.0)
	_rope_run(root, &"rope", Vector3(0.0, 1.84, 0.10), Vector3(0.0, 0.36, 1.34), 0.018)
	_rope_run(root, &"rope", Vector3(0.0, 1.84, 0.10), Vector3(0.0, 0.36, -1.00), 0.018)
	return root


static func _build_merchant_cog() -> Node3D:
	var root := CharacterModelFactory._new_root("MerchantCogUnitModel")
	# Broad, round-bellied cog: swollen ellipsoid belly under flared plank strakes.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.34, 0.12, 2.72), Vector3(0.0, -0.12, -0.04))
	PlaceholderPalette.sphere(root, &"wood", 0.42, 0.56, Vector3(0.0, 0.14, -0.06), Vector3.ZERO, 10, 5)
	PlaceholderPalette.box(root, &"plank", Vector3(0.98, 0.26, 2.54), Vector3(0.0, 0.34, -0.06))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.085, 0.11, 2.52), Vector3(side * 0.46, 0.20, -0.06))
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.06, 0.12, 2.48), Vector3(side * 0.49, 0.34, -0.06))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.07, 0.075, 2.42), Vector3(side * 0.515, 0.46, -0.06))
		PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.035, 2.44), Vector3(side * 0.52, 0.515, -0.06))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.09, 2.56), Vector3(side * 0.53, 0.44, -0.06))
	_bow_wedge(root, &"wood", 0.94, 0.60, 0.28, Vector3(0.0, 0.08, 1.48))
	_bow_wedge(root, &"plank", 0.98, 0.58, 0.26, Vector3(0.0, 0.34, 1.44))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(0.98, 0.54, 0.46), Vector3(0.0, 0.40, -1.42), Vector3(0.0, 180.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(1.00, 0.07, 0.10), Vector3(0.0, 0.65, -1.24))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.86, 0.05, 2.34), Vector3(0.0, 0.50, -0.06))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.05, 0.36, 0.08), Vector3(0.0, 0.04, -1.46), Vector3(12.0, 0.0, 0.0))
	# Stern cabin with glowing windows, door and blue gable board.
	var cabin := PlaceholderPalette.group(root, "SternCabin", Vector3(0.0, 0.50, -1.04))
	PlaceholderPalette.box(cabin, &"wood_dark", Vector3(0.82, 0.50, 0.66), Vector3(0.0, 0.25, 0.0))
	PlaceholderPalette.box(cabin, &"plank", Vector3(0.92, 0.06, 0.76), Vector3(0.0, 0.53, 0.0))
	PlaceholderPalette.box(cabin, &"gold", Vector3(0.94, 0.045, 0.07), Vector3(0.0, 0.54, 0.36))
	PlaceholderPalette.box(cabin, &"team_blue", Vector3(0.80, 0.13, 0.05), Vector3(0.0, 0.42, 0.34))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(cabin, &"window_glow", Vector3(0.11, 0.11, 0.035), Vector3(side * 0.22, 0.27, 0.335))
		PlaceholderPalette.box(cabin, &"wood_light", Vector3(0.15, 0.035, 0.045), Vector3(side * 0.22, 0.345, 0.34))
	PlaceholderPalette.box(cabin, &"wood", Vector3(0.16, 0.30, 0.04), Vector3(0.0, 0.15, 0.335))
	# Cargo deck: crates, hooped barrels and bulging cloth sacks lashed amidships.
	var cargo := PlaceholderPalette.group(root, "CargoDeck", Vector3.ZERO)
	_crate(cargo, Vector3(-0.20, 0.65, 0.26), 0.25)
	_crate(cargo, Vector3(-0.18, 0.89, 0.24), 0.17, false)
	_barrel(cargo, Vector3(0.28, 0.64, 0.42), 0.115, 0.27)
	_barrel(cargo, Vector3(-0.29, 0.64, -0.26), 0.11, 0.26)
	for sack: Vector3 in [Vector3(0.03, 0.61, -0.34), Vector3(0.18, 0.60, -0.44), Vector3(-0.16, 0.59, -0.50)]:
		PlaceholderPalette.sphere(cargo, &"cloth_brown", 0.105, 0.19, sack, Vector3.ZERO, 7, 3)
		PlaceholderPalette.box(cargo, &"rope", Vector3(0.035, 0.16, 0.14), sack + Vector3(0.0, 0.07, 0.0))
	# Loading crane on the port quarter with a rope and a hoisted crate.
	var crane := PlaceholderPalette.group(root, "LoadingCrane", Vector3(-0.26, 0.50, -0.56))
	PlaceholderPalette.cylinder(crane, &"wood_dark", 0.035, 0.05, 1.06, Vector3(0.0, 0.53, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.16, 0.08, 0.16), Vector3(0.0, 0.04, 0.0))
	_rope_run(crane, &"wood_light", Vector3(0.0, 0.96, 0.0), Vector3(-0.30, 1.12, 0.64), 0.055)
	PlaceholderPalette.torus(crane, &"iron_dark", 0.035, 0.07, Vector3(-0.30, 1.08, 0.64), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.box(crane, &"rope", Vector3(0.028, 0.42, 0.028), Vector3(-0.30, 0.86, 0.64))
	_crate(crane, Vector3(-0.30, 0.56, 0.64), 0.18)
	_rope_run(crane, &"rope", Vector3(0.0, 0.92, 0.0), Vector3(-0.16, 1.06, 0.34), 0.022)
	# Stout mast, wide square sail and a gold coin/cargo emblem on the canvas.
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.50, 0.0))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.06, 0.08, 2.30, Vector3(0.0, 1.15, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(mast, &"gold_bright", 0.07, 0.13, Vector3(0.0, 2.34, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(mast, &"wood_light", 0.042, 0.042, 1.38, Vector3(0.0, 2.06, 0.05), Vector3(0.0, 0.0, 90.0), 6)
	var sail := PlaceholderPalette.group(mast, "Sail", Vector3(0.0, 1.48, 0.12))
	PlaceholderPalette.box(sail, &"canvas", Vector3(1.22, 1.10, 0.04), Vector3.ZERO)
	PlaceholderPalette.box(sail, &"canvas_dark", Vector3(0.07, 1.02, 0.036), Vector3(-0.40, 0.0, -0.004))
	PlaceholderPalette.box(sail, &"team_blue", Vector3(1.23, 0.17, 0.048), Vector3(0.0, 0.38, 0.004))
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(1.24, 0.13, 0.05), Vector3(0.0, -0.44, 0.005))
	PlaceholderPalette.box(sail, &"gold", Vector3(1.24, 0.06, 0.05), Vector3(0.0, 0.51, 0.005))
	PlaceholderPalette.box(sail, &"rope", Vector3(1.26, 0.035, 0.055), Vector3(0.0, -0.55, 0.0))
	# Cargo emblem: gold ring, bright center and four spokes reading as a coin/wheel.
	PlaceholderPalette.torus(sail, &"gold_bright", 0.13, 0.20, Vector3(0.0, -0.04, 0.065), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.sphere(sail, &"gold_bright", 0.075, 0.13, Vector3(0.0, -0.04, 0.07), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(sail, &"gold", Vector3(0.42, 0.05, 0.05), Vector3(0.0, -0.04, 0.06))
	PlaceholderPalette.box(sail, &"gold", Vector3(0.05, 0.42, 0.05), Vector3(0.0, -0.04, 0.06))
	# Escort pennants on twin stern staffs plus a masthead streamer.
	var escorts := PlaceholderPalette.group(root, "EscortPennants", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(escorts, &"wood_dark", 0.02, 0.028, 0.86, Vector3(side * 0.40, 1.28, -1.30), Vector3.ZERO, 6)
		PlaceholderPalette.sphere(escorts, &"gold_bright", 0.035, 0.065, Vector3(side * 0.40, 1.73, -1.30), Vector3.ZERO, 5, 2)
		PlaceholderPalette.box(escorts, &"team_blue", Vector3(0.035, 0.18, 0.34), Vector3(side * 0.40, 1.62, -1.50))
		PlaceholderPalette.box(escorts, &"team_blue_light", Vector3(0.04, 0.07, 0.14), Vector3(side * 0.40, 1.64, -1.44))
		PlaceholderPalette.prism(escorts, &"team_blue_dark", Vector3(0.035, 0.18, 0.035), Vector3(side * 0.40, 1.62, -1.74), Vector3(-90.0, 0.0, 0.0))
	_pennant(mast, Vector3(0.0, 2.47, 0.0), 0.46, 0.15)
	# Standing rigging from masthead to bow, stern and both channels.
	_rope_run(root, &"rope", Vector3(0.0, 2.80, 0.0), Vector3(0.0, 0.62, 1.72), 0.024)
	_rope_run(root, &"rope", Vector3(0.0, 2.80, 0.0), Vector3(0.0, 0.92, -1.36), 0.024)
	for side: float in [-1.0, 1.0]:
		_rope_run(root, &"rope", Vector3(0.0, 2.80, 0.0), Vector3(side * 0.50, 0.56, -0.30), 0.022)
		_rope_run(root, &"rope", Vector3(0.0, 2.80, 0.0), Vector3(side * 0.44, 0.56, 0.74), 0.020)
		PlaceholderPalette.torus(root, &"rope", 0.03, 0.07, Vector3(side * 0.50, 0.56, -0.30), Vector3(0.0, 0.0, 90.0), 8, 4)
	# Steersman at the tiller and a merchant officer by the crane.
	var crew := PlaceholderPalette.group(root, "Crew", Vector3.ZERO)
	_crew_figure(crew, Vector3(0.0, 0.52, -0.62), &"cloth_brown", 180.0)
	_crew_figure(crew, Vector3(0.24, 0.52, -0.30), &"cloth_wine", -40.0)
	return root


static func _build_ballista_galley() -> Node3D:
	var root := CharacterModelFactory._new_root("BallistaGalleyUnitModel")
	# Long slim war galley hull with an outrigger oar frame and blue/gold trim.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.30, 0.14, 3.52), Vector3(0.0, -0.11, -0.06))
	PlaceholderPalette.box(root, &"wood", Vector3(0.74, 0.26, 3.42), Vector3(0.0, 0.06, -0.06))
	PlaceholderPalette.box(root, &"plank", Vector3(0.92, 0.24, 3.28), Vector3(0.0, 0.28, -0.06))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.24, 0.075, 2.76), Vector3(side * 0.57, 0.33, -0.08))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.10, 3.30), Vector3(side * 0.46, 0.45, -0.06))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.066, 0.065, 3.24), Vector3(side * 0.47, 0.365, -0.06))
		PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.035, 3.20), Vector3(side * 0.475, 0.515, -0.06))
	_bow_wedge(root, &"wood", 0.74, 0.66, 0.26, Vector3(0.0, 0.06, 1.93))
	_bow_wedge(root, &"plank", 0.92, 0.68, 0.24, Vector3(0.0, 0.28, 1.88))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(0.92, 0.58, 0.44), Vector3(0.0, 0.42, -1.88), Vector3(0.0, 180.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.94, 0.07, 0.10), Vector3(0.0, 0.66, -1.66))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.90, 0.14, 0.055), Vector3(0.0, 0.52, -1.74))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.80, 0.05, 3.14), Vector3(0.0, 0.42, -0.06))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.05, 0.36, 0.08), Vector3(0.0, 0.04, -2.02), Vector3(12.0, 0.0, 0.0))
	# Raised stern command deck with rails, ladder and a blue banner staff.
	var stern := PlaceholderPalette.group(root, "SternDeck", Vector3(0.0, 0.44, -1.54))
	PlaceholderPalette.box(stern, &"wood_dark", Vector3(0.84, 0.30, 0.58), Vector3(0.0, 0.15, 0.0))
	PlaceholderPalette.box(stern, &"plank_light", Vector3(0.92, 0.055, 0.66), Vector3(0.0, 0.33, 0.0))
	PlaceholderPalette.box(stern, &"team_blue", Vector3(0.86, 0.12, 0.05), Vector3(0.0, 0.16, 0.30))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(stern, &"wood_light", Vector3(0.06, 0.30, 0.06), Vector3(side * 0.40, 0.48, 0.26))
		PlaceholderPalette.box(stern, &"wood_light", Vector3(0.06, 0.30, 0.06), Vector3(side * 0.40, 0.48, -0.24))
		PlaceholderPalette.box(stern, &"wood_light", Vector3(0.07, 0.06, 0.58), Vector3(side * 0.40, 0.64, 0.0))
		PlaceholderPalette.box(stern, &"wood_dark", Vector3(0.045, 0.42, 0.06), Vector3(side * 0.16, 0.16, 0.32), Vector3(-14.0, 0.0, 0.0))
	PlaceholderPalette.box(stern, &"wood_light", Vector3(0.28, 0.045, 0.06), Vector3(0.0, 0.20, 0.32))
	# Low deck shields: small blue and blued-steel targes along both rails.
	var shields := PlaceholderPalette.group(root, "ShieldRow", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		for index: int in range(3):
			var shield_z: float = -0.82 + float(index) * 0.62
			var face_mat: StringName = &"team_blue" if index % 2 == 0 else &"steel_blued"
			PlaceholderPalette.cylinder(shields, face_mat, 0.155, 0.155, 0.05, Vector3(side * 0.49, 0.50, shield_z), Vector3(0.0, 0.0, 90.0), 9)
			PlaceholderPalette.sphere(shields, &"gold_bright" if index % 2 == 0 else &"steel_light", 0.045, 0.085, Vector3(side * 0.52, 0.50, shield_z), Vector3.ZERO, 5, 2)
	# Two staggered rows of oars sweeping down from the outrigger to the water.
	var oars := PlaceholderPalette.group(root, "OarRows", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		for oar_z: float in [-1.02, -0.44, 0.14, 0.72]:
			_rope_run(oars, &"wood_light", Vector3(side * 0.54, 0.40, oar_z), Vector3(side * 0.67, 0.10, oar_z - 0.36), 0.036)
			_rope_run(oars, &"plank_light", Vector3(side * 0.65, 0.14, oar_z - 0.32), Vector3(side * 0.685, 0.045, oar_z - 0.44), 0.075)
		for oar_z: float in [-0.80, -0.10]:
			_rope_run(oars, &"wood", Vector3(side * 0.42, 0.19, oar_z + 0.22), Vector3(side * 0.56, 0.01, oar_z - 0.10), 0.034)
	# Foredeck ballista: platform, braced stock, bow arms, string, loaded bolt and springs.
	var ballista := PlaceholderPalette.group(root, "ForedeckBallista", Vector3(0.0, 0.44, 0.94))
	PlaceholderPalette.box(ballista, &"wood_dark", Vector3(0.66, 0.11, 0.84), Vector3(0.0, 0.055, 0.18))
	PlaceholderPalette.box(ballista, &"team_blue", Vector3(0.68, 0.05, 0.06), Vector3(0.0, 0.09, 0.59))
	PlaceholderPalette.box(ballista, &"wood", Vector3(0.24, 0.24, 0.24), Vector3(0.0, 0.22, 0.04))
	PlaceholderPalette.box(ballista, &"wood_dark", Vector3(0.10, 0.09, 0.92), Vector3(0.0, 0.37, 0.30), Vector3(-6.0, 0.0, 0.0))
	PlaceholderPalette.box(ballista, &"steel_dark", Vector3(0.14, 0.05, 0.20), Vector3(0.0, 0.42, 0.70), Vector3(-6.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		_rope_run(ballista, &"wood_light", Vector3(0.0, 0.40, 0.50), Vector3(side * 0.36, 0.43, 0.28), 0.052)
		PlaceholderPalette.cylinder(ballista, &"iron_dark", 0.05, 0.05, 0.16, Vector3(side * 0.13, 0.40, 0.50), Vector3.ZERO, 6)
	_rope_run(ballista, &"rope", Vector3(-0.36, 0.43, 0.28), Vector3(0.36, 0.43, 0.28), 0.022)
	PlaceholderPalette.cylinder(ballista, &"wood_light", 0.022, 0.022, 0.80, Vector3(0.0, 0.45, 0.42), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.prism(ballista, &"steel_light", Vector3(0.07, 0.16, 0.07), Vector3(0.0, 0.45, 0.86), Vector3(90.0, 0.0, 0.0))
	# Winch with crank handles and ratchet wheel behind the stock.
	var winch := PlaceholderPalette.group(ballista, "Winch", Vector3(0.0, 0.30, -0.14))
	PlaceholderPalette.cylinder(winch, &"wood", 0.06, 0.06, 0.38, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 7)
	PlaceholderPalette.torus(winch, &"iron_dark", 0.06, 0.10, Vector3(0.20, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 8, 4)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(winch, &"wood_light", Vector3(0.04, 0.16, 0.045), Vector3(side * 0.22, 0.06, 0.0), Vector3(0.0, 0.0, side * 20.0))
		PlaceholderPalette.box(winch, &"wood_dark", Vector3(0.06, 0.14, 0.10), Vector3(side * 0.185, 0.0, 0.0))
	# Spare bolt rack beside the ballista platform.
	var bolts := PlaceholderPalette.group(ballista, "SpareBolts", Vector3(0.27, 0.08, -0.34))
	for bolt_x: float in [-0.05, 0.05]:
		PlaceholderPalette.cylinder(bolts, &"wood_light", 0.018, 0.018, 0.46, Vector3(bolt_x, 0.05, 0.0), Vector3(90.0, 0.0, 0.0), 5)
		PlaceholderPalette.prism(bolts, &"steel_light", Vector3(0.05, 0.10, 0.05), Vector3(bolt_x, 0.05, 0.25), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(bolts, &"wood_dark", Vector3(0.22, 0.045, 0.08), Vector3(0.0, 0.015, -0.10))
	PlaceholderPalette.box(bolts, &"wood_dark", Vector3(0.24, 0.045, 0.07), Vector3(0.0, 0.015, 0.12))
	# Short raked mast with a compact square sail and masthead banner.
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.42, -0.34))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.05, 0.065, 2.10, Vector3(0.0, 1.05, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(mast, &"gold_bright", 0.06, 0.11, Vector3(0.0, 2.13, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(mast, &"wood_light", 0.036, 0.036, 1.16, Vector3(0.0, 1.86, 0.04), Vector3(0.0, 0.0, 90.0), 6)
	var sail := PlaceholderPalette.group(mast, "Sail", Vector3(0.0, 1.36, 0.10))
	PlaceholderPalette.box(sail, &"canvas", Vector3(1.04, 0.82, 0.035), Vector3.ZERO)
	PlaceholderPalette.box(sail, &"team_blue", Vector3(1.05, 0.16, 0.04), Vector3(0.0, 0.26, 0.004))
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(1.06, 0.11, 0.042), Vector3(0.0, -0.32, 0.005))
	PlaceholderPalette.box(sail, &"gold", Vector3(1.06, 0.05, 0.042), Vector3(0.0, 0.38, 0.005))
	PlaceholderPalette.box(sail, &"rope", Vector3(1.07, 0.03, 0.05), Vector3(0.0, -0.40, 0.0))
	_pennant(mast, Vector3(0.0, 2.24, 0.0), 0.40, 0.13)
	var banner := PlaceholderPalette.group(stern, "Banner", Vector3(0.0, 0.34, -0.26))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.026, 0.034, 0.96, Vector3(0.0, 0.48, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.045, 0.085, Vector3(0.0, 0.99, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.42, 0.26, 0.035), Vector3(0.22, 0.80, 0.0))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.18, 0.09, 0.04), Vector3(0.18, 0.83, 0.0))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.42, 0.16, 0.035), Vector3(0.22, 0.58, 0.0), Vector3(0.0, 0.0, 180.0))
	_rope_run(root, &"rope", Vector3(0.0, 2.52, -0.34), Vector3(0.0, 0.46, 1.72), 0.022)
	_rope_run(root, &"rope", Vector3(0.0, 2.52, -0.34), Vector3(0.0, 1.10, -1.54), 0.022)
	for side: float in [-1.0, 1.0]:
		_rope_run(root, &"rope", Vector3(0.0, 2.52, -0.34), Vector3(side * 0.46, 0.52, -0.34), 0.02)
	_crew_figure(root, Vector3(0.0, 0.76, -1.58), &"cloth_brown", 0.0)
	return root


static func _build_turtle_ship() -> Node3D:
	var root := CharacterModelFactory._new_root("TurtleShipUnitModel")
	# Low, wide armored hull: dark keel, thick strakes and riveted iron bands.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.50, 0.14, 2.72), Vector3(0.0, -0.10, -0.02))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.00, 0.30, 2.66), Vector3(0.0, 0.06, -0.02))
	PlaceholderPalette.box(root, &"wood", Vector3(1.16, 0.22, 2.52), Vector3(0.0, 0.30, -0.02))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.075, 0.17, 2.56), Vector3(side * 0.60, 0.30, -0.02))
		PlaceholderPalette.box(root, &"steel_blued", Vector3(0.07, 0.10, 2.50), Vector3(side * 0.615, 0.14, -0.02))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.075, 0.06, 1.24), Vector3(side * 0.61, 0.415, -0.02))
		PlaceholderPalette.sphere(root, &"steel_light", 0.032, 0.06, Vector3(side * 0.64, 0.30, 0.0), Vector3.ZERO, 5, 2)
	_bow_wedge(root, &"wood_dark", 1.00, 0.52, 0.30, Vector3(0.0, 0.06, 1.58))
	_bow_wedge(root, &"wood", 1.16, 0.54, 0.24, Vector3(0.0, 0.30, 1.52))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(1.14, 0.54, 0.42), Vector3(0.0, 0.42, -1.46), Vector3(0.0, 180.0, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(1.16, 0.07, 0.10), Vector3(0.0, 0.68, -1.26))
	PlaceholderPalette.box(root, &"plank_light", Vector3(1.02, 0.05, 2.34), Vector3(0.0, 0.43, -0.02))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.05, 0.34, 0.08), Vector3(0.0, 0.02, -1.58), Vector3(12.0, 0.0, 0.0))
	# Curved turtle-shell roof: overlapping pitched iron plates with side skirts and spikes.
	var shell := PlaceholderPalette.group(root, "TurtleShell", Vector3.ZERO)
	var plate_z: Array[float] = [0.66, 0.16, -0.34, -0.84]
	var plate_pitch: Array[float] = [22.0, 8.0, -8.0, -22.0]
	var plate_y: Array[float] = [0.70, 0.77, 0.77, 0.70]
	for index: int in range(plate_z.size()):
		var z: float = plate_z[index]
		var y: float = plate_y[index]
		PlaceholderPalette.box(shell, &"steel_dark", Vector3(1.08, 0.06, 0.56), Vector3(0.0, y, z), Vector3(plate_pitch[index], 0.0, 0.0))
		PlaceholderPalette.prism(shell, &"steel_light", Vector3(0.085, 0.22, 0.085), Vector3(0.0, y + 0.19, z + 0.02))
		for side: float in [-1.0, 1.0]:
			PlaceholderPalette.box(shell, &"steel_blued", Vector3(0.07, 0.30, 0.54), Vector3(side * 0.54, y - 0.12, z), Vector3(plate_pitch[index], 0.0, side * 28.0))
			PlaceholderPalette.prism(shell, &"iron_dark", Vector3(0.07, 0.16, 0.07), Vector3(side * 0.60, y - 0.08, z + 0.02), Vector3(0.0, 0.0, side * -52.0))
	# Carved dragon-like ram prow: horned head, ember eyes and a steel ram blade.
	var prow := PlaceholderPalette.group(root, "DragonProw", Vector3(0.0, 0.36, 1.70))
	PlaceholderPalette.box(prow, &"wood_dark", Vector3(0.26, 0.44, 0.30), Vector3(0.0, 0.14, -0.04), Vector3(-10.0, 0.0, 0.0))
	PlaceholderPalette.box(prow, &"wood_dark", Vector3(0.36, 0.28, 0.44), Vector3(0.0, 0.46, 0.12))
	PlaceholderPalette.box(prow, &"wood_light", Vector3(0.24, 0.15, 0.28), Vector3(0.0, 0.40, 0.36))
	PlaceholderPalette.box(prow, &"wood", Vector3(0.20, 0.08, 0.26), Vector3(0.0, 0.28, 0.32), Vector3(14.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(prow, &"bone", Vector3(0.075, 0.28, 0.075), Vector3(side * 0.13, 0.70, 0.02), Vector3(-12.0, 0.0, side * -28.0))
		PlaceholderPalette.sphere(prow, &"ember_red", 0.038, 0.075, Vector3(side * 0.155, 0.49, 0.27), Vector3.ZERO, 5, 2)
		PlaceholderPalette.box(prow, &"bone", Vector3(0.035, 0.08, 0.035), Vector3(side * 0.06, 0.31, 0.46))
		PlaceholderPalette.box(prow, &"team_blue", Vector3(0.09, 0.16, 0.035), Vector3(side * 0.17, 0.56, -0.08), Vector3(0.0, 0.0, side * 16.0))
	PlaceholderPalette.cylinder(prow, &"steel_dark", 0.17, 0.14, 0.24, Vector3(0.0, 0.0, 0.24), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.prism(prow, &"steel_light", Vector3(0.34, 0.40, 0.24), Vector3(0.0, 0.0, 0.50), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.torus(prow, &"iron_dark", 0.12, 0.19, Vector3(0.0, 0.0, 0.30), Vector3(90.0, 0.0, 0.0), 9, 4)
	# Oar ports with stub oars poking through the armored strakes.
	var ports := PlaceholderPalette.group(root, "OarPorts", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		for index: int in range(4):
			var port_z: float = -0.96 + float(index) * 0.52
			PlaceholderPalette.box(ports, &"steel_black", Vector3(0.06, 0.11, 0.21), Vector3(side * 0.59, 0.255, port_z))
			_rope_run(ports, &"wood_light", Vector3(side * 0.60, 0.25, port_z), Vector3(side * 0.72, 0.03, port_z - 0.22), 0.045)
	# Ember lanterns glow hot at bow and stern; short mast carries the blue banner.
	var lanterns := PlaceholderPalette.group(root, "EmberLanterns", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(lanterns, &"iron_dark", 0.09, 0.06, 0.12, Vector3(side * 0.30, 0.74, -1.14), Vector3.ZERO, 7)
		PlaceholderPalette.prism(lanterns, &"ember_glow", Vector3(0.11, 0.17, 0.10), Vector3(side * 0.30, 0.86, -1.14))
		PlaceholderPalette.sphere(lanterns, &"ember_red", 0.045, 0.08, Vector3(side * 0.30, 0.79, -1.14), Vector3.ZERO, 5, 2)
	PlaceholderPalette.cylinder(lanterns, &"iron_dark", 0.08, 0.055, 0.11, Vector3(0.0, 0.56, 1.30), Vector3.ZERO, 7)
	PlaceholderPalette.prism(lanterns, &"ember_glow", Vector3(0.10, 0.15, 0.09), Vector3(0.0, 0.67, 1.30))
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.46, -0.98))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.042, 0.055, 1.86, Vector3(0.0, 0.93, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(mast, &"steel_light", 0.055, 0.10, Vector3(0.0, 1.89, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.torus(mast, &"iron_dark", 0.05, 0.09, Vector3(0.0, 1.50, 0.0), Vector3.ZERO, 8, 4)
	_pennant(mast, Vector3(0.0, 1.68, 0.0), 0.50, 0.20)
	var banner := PlaceholderPalette.group(mast, "Banner", Vector3.ZERO)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.035, 0.42, 0.56), Vector3(0.0, 1.10, -0.30))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.04, 0.14, 0.28), Vector3(0.0, 1.16, -0.20))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.035, 0.42, 0.32), Vector3(0.0, 1.10, -0.73), Vector3(-90.0, 0.0, 0.0))
	_rope_run(root, &"rope", Vector3(0.0, 2.30, -0.98), Vector3(0.0, 0.50, -1.48), 0.02)
	for side: float in [-1.0, 1.0]:
		_rope_run(root, &"rope", Vector3(0.0, 2.30, -0.98), Vector3(side * 0.44, 0.52, -0.70), 0.02)
	_crew_figure(root, Vector3(0.22, 0.46, 0.96), &"cloth_navy", 0.0)
	return root


static func _build_bombard_galleon() -> Node3D:
	var root := CharacterModelFactory._new_root("BombardGalleonUnitModel")
	# Tall war galleon hull: dark timbers, broad gold gilded strakes, blue wales.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.42, 0.16, 3.40), Vector3(0.0, -0.11, -0.04))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.02, 0.32, 3.30), Vector3(0.0, 0.08, -0.04))
	PlaceholderPalette.box(root, &"wood", Vector3(1.20, 0.28, 3.16), Vector3(0.0, 0.36, -0.04))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.085, 0.06, 3.14), Vector3(side * 0.615, 0.49, -0.04))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.08, 0.11, 3.12), Vector3(side * 0.62, 0.40, -0.04))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.11, 3.22), Vector3(side * 0.625, 0.58, -0.04))
	_bow_wedge(root, &"wood_dark", 1.02, 0.64, 0.32, Vector3(0.0, 0.08, 1.93))
	_bow_wedge(root, &"wood", 1.20, 0.64, 0.28, Vector3(0.0, 0.36, 1.89))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(1.18, 0.58, 0.46), Vector3(0.0, 0.46, -1.90), Vector3(0.0, 180.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(1.20, 0.075, 0.10), Vector3(0.0, 0.72, -1.72))
	PlaceholderPalette.box(root, &"team_blue", Vector3(1.12, 0.15, 0.06), Vector3(0.0, 0.55, -1.80))
	PlaceholderPalette.box(root, &"plank_light", Vector3(1.04, 0.06, 3.02), Vector3(0.0, 0.52, -0.04))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.05, 0.40, 0.08), Vector3(0.0, 0.04, -2.02), Vector3(12.0, 0.0, 0.0))
	# High two-tier stern castle with gilded gallery rail, blue panels and glowing windows.
	var castle := PlaceholderPalette.group(root, "SternCastle", Vector3(0.0, 0.52, -1.44))
	PlaceholderPalette.box(castle, &"wood_dark", Vector3(1.06, 0.52, 0.86), Vector3(0.0, 0.26, 0.0))
	PlaceholderPalette.box(castle, &"plank_light", Vector3(1.14, 0.06, 0.94), Vector3(0.0, 0.55, 0.0))
	PlaceholderPalette.box(castle, &"team_blue", Vector3(1.02, 0.18, 0.05), Vector3(0.0, 0.27, 0.44))
	PlaceholderPalette.box(castle, &"gold", Vector3(1.16, 0.05, 0.08), Vector3(0.0, 0.52, 0.45))
	PlaceholderPalette.box(castle, &"wood_dark", Vector3(0.90, 0.40, 0.62), Vector3(0.0, 0.76, -0.10))
	PlaceholderPalette.box(castle, &"plank_light", Vector3(0.98, 0.055, 0.70), Vector3(0.0, 0.98, -0.10))
	PlaceholderPalette.box(castle, &"gold", Vector3(1.00, 0.05, 0.07), Vector3(0.0, 0.95, 0.25))
	PlaceholderPalette.box(castle, &"team_blue", Vector3(0.86, 0.13, 0.05), Vector3(0.0, 0.78, 0.23))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(castle, &"window_glow", Vector3(0.10, 0.10, 0.035), Vector3(side * 0.20, 0.78, 0.23))
		PlaceholderPalette.box(castle, &"wood", Vector3(0.065, 0.46, 0.065), Vector3(side * 0.46, 0.80, 0.34))
		PlaceholderPalette.box(castle, &"wood_light", Vector3(0.075, 0.065, 0.84), Vector3(side * 0.46, 1.04, -0.04))
		PlaceholderPalette.sphere(castle, &"gold_bright", 0.05, 0.09, Vector3(side * 0.46, 1.10, 0.34), Vector3.ZERO, 5, 2)
		PlaceholderPalette.cylinder(castle, &"wood_dark", 0.018, 0.026, 0.80, Vector3(side * 0.40, 1.38, -0.16), Vector3.ZERO, 5)
		PlaceholderPalette.box(castle, &"team_blue", Vector3(0.035, 0.20, 0.38), Vector3(side * 0.40, 1.66, -0.36))
		PlaceholderPalette.box(castle, &"team_blue_light", Vector3(0.04, 0.07, 0.14), Vector3(side * 0.40, 1.69, -0.28))
	PlaceholderPalette.box(castle, &"window_glow", Vector3(0.14, 0.13, 0.035), Vector3(0.0, 0.30, 0.44))
	# Broadside bombard cannons in gun ports: three per side plus bow chasers.
	var guns := PlaceholderPalette.group(root, "CannonPorts", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		for gun_z: float in [-0.96, -0.34, 0.28]:
			PlaceholderPalette.box(guns, &"steel_black", Vector3(0.07, 0.16, 0.25), Vector3(side * 0.60, 0.24, gun_z))
			PlaceholderPalette.cylinder(guns, &"iron_dark", 0.062, 0.082, 0.26, Vector3(side * 0.625, 0.24, gun_z), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.cylinder(guns, &"iron_dark", 0.06, 0.08, 0.46, Vector3(-0.16, 0.62, 1.92), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.cylinder(guns, &"iron_dark", 0.06, 0.08, 0.46, Vector3(0.16, 0.62, 1.92), Vector3(90.0, 0.0, 0.0), 8)
	# Powder barrels and a shot crate beside the main mast.
	var powder := PlaceholderPalette.group(root, "PowderBarrels", Vector3.ZERO)
	_barrel(powder, Vector3(0.30, 0.70, 0.46), 0.125, 0.28, &"wood_dark")
	_barrel(powder, Vector3(0.28, 0.70, 0.16), 0.115, 0.26, &"wood_dark")
	_crate(powder, Vector3(-0.30, 0.70, 0.30), 0.24, false)
	for ball: Vector3 in [Vector3(-0.36, 0.85, 0.36), Vector3(-0.27, 0.85, 0.25)]:
		PlaceholderPalette.sphere(powder, &"steel_black", 0.058, 0.115, ball, Vector3.ZERO, 6, 3)
	# Three masts: tall main, raked fore and mizzen atop the stern castle.
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.52, -0.10))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.068, 0.09, 2.80, Vector3(0.0, 1.40, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(mast, &"gold_bright", 0.08, 0.15, Vector3(0.0, 2.84, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(mast, &"wood_light", 0.045, 0.045, 1.28, Vector3(0.0, 2.20, 0.06), Vector3(0.0, 0.0, 90.0), 6)
	var sail := PlaceholderPalette.group(mast, "Sail", Vector3(0.0, 1.64, 0.13))
	PlaceholderPalette.box(sail, &"canvas", Vector3(1.18, 0.96, 0.04), Vector3.ZERO)
	PlaceholderPalette.box(sail, &"team_blue", Vector3(1.19, 0.17, 0.048), Vector3(0.0, 0.34, 0.004))
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(1.20, 0.12, 0.05), Vector3(0.0, -0.39, 0.005))
	PlaceholderPalette.box(sail, &"gold", Vector3(1.20, 0.055, 0.05), Vector3(0.0, 0.45, 0.005))
	PlaceholderPalette.box(sail, &"canvas_dark", Vector3(0.06, 0.90, 0.036), Vector3(-0.38, 0.0, -0.004))
	PlaceholderPalette.torus(sail, &"gold_bright", 0.12, 0.19, Vector3(0.0, -0.02, 0.065), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.sphere(sail, &"gold_bright", 0.075, 0.13, Vector3(0.0, -0.02, 0.07), Vector3.ZERO, 6, 3)
	var topsail := PlaceholderPalette.group(mast, "TopSail", Vector3(0.0, 2.42, 0.09))
	PlaceholderPalette.box(topsail, &"canvas", Vector3(0.84, 0.42, 0.035), Vector3.ZERO)
	PlaceholderPalette.box(topsail, &"team_blue", Vector3(0.85, 0.11, 0.04), Vector3(0.0, 0.14, 0.004))
	_pennant(mast, Vector3(0.0, 2.99, 0.0), 0.70, 0.21)
	var foremast := PlaceholderPalette.group(root, "ForeMast", Vector3(0.0, 0.52, 1.02))
	PlaceholderPalette.cylinder(foremast, &"wood_dark", 0.052, 0.068, 2.16, Vector3(0.0, 1.08, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(foremast, &"gold_bright", 0.06, 0.11, Vector3(0.0, 2.19, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(foremast, &"wood_light", 0.036, 0.036, 0.96, Vector3(0.0, 1.70, 0.05), Vector3(0.0, 0.0, 90.0), 6)
	var foresail := PlaceholderPalette.group(foremast, "ForeSail", Vector3(0.0, 1.30, 0.10))
	PlaceholderPalette.box(foresail, &"canvas", Vector3(0.88, 0.64, 0.035), Vector3.ZERO)
	PlaceholderPalette.box(foresail, &"team_blue", Vector3(0.89, 0.13, 0.04), Vector3(0.0, 0.22, 0.004))
	PlaceholderPalette.box(foresail, &"gold", Vector3(0.90, 0.05, 0.042), Vector3(0.0, 0.29, 0.005))
	_pennant(foremast, Vector3(0.0, 2.31, 0.0), 0.42, 0.15)
	var mizzen := PlaceholderPalette.group(root, "MizzenMast", Vector3(0.0, 1.50, -1.56))
	PlaceholderPalette.cylinder(mizzen, &"wood_dark", 0.036, 0.048, 1.56, Vector3(0.0, 0.78, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(mizzen, &"gold_bright", 0.048, 0.09, Vector3(0.0, 1.59, 0.0), Vector3.ZERO, 5, 2)
	var mizzen_sail := PlaceholderPalette.group(mizzen, "MizzenSail", Vector3(0.0, 1.06, 0.09))
	PlaceholderPalette.box(mizzen_sail, &"canvas", Vector3(0.58, 0.52, 0.035), Vector3.ZERO)
	PlaceholderPalette.box(mizzen_sail, &"team_blue_dark", Vector3(0.59, 0.12, 0.04), Vector3(0.0, -0.18, 0.004))
	PlaceholderPalette.box(mizzen_sail, &"gold", Vector3(0.60, 0.045, 0.04), Vector3(0.0, 0.23, 0.004))
	# Standing rigging and shrouds.
	_rope_run(root, &"rope", Vector3(0.0, 3.30, -0.10), Vector3(0.0, 0.62, 2.16), 0.024)
	_rope_run(root, &"rope", Vector3(0.0, 3.30, -0.10), Vector3(0.0, 2.60, 1.02), 0.022)
	_rope_run(root, &"rope", Vector3(0.0, 3.30, -0.10), Vector3(0.0, 1.40, -1.50), 0.024)
	for side: float in [-1.0, 1.0]:
		_rope_run(root, &"rope", Vector3(0.0, 3.30, -0.10), Vector3(side * 0.60, 0.64, 0.10), 0.022)
		_rope_run(root, &"rope", Vector3(0.0, 2.60, 1.02), Vector3(side * 0.52, 0.60, 1.20), 0.02)
	# Gilded beast figurehead under the bowsprit.
	var prow := PlaceholderPalette.group(root, "Figurehead", Vector3(0.0, 0.52, 1.86))
	PlaceholderPalette.box(prow, &"wood_dark", Vector3(0.20, 0.52, 0.24), Vector3(0.0, 0.14, -0.02), Vector3(-16.0, 0.0, 0.0))
	PlaceholderPalette.box(prow, &"gold", Vector3(0.28, 0.22, 0.36), Vector3(0.0, 0.46, 0.12))
	PlaceholderPalette.box(prow, &"gold_bright", Vector3(0.20, 0.13, 0.22), Vector3(0.0, 0.42, 0.30))
	PlaceholderPalette.prism(prow, &"gold_bright", Vector3(0.09, 0.24, 0.09), Vector3(0.0, 0.66, 0.02), Vector3(-14.0, 0.0, 0.0))
	_crew_figure(root, Vector3(-0.14, 0.55, -0.72), &"cloth_wine", 180.0)
	return root


static func _build_transport_ship() -> Node3D:
	var root := CharacterModelFactory._new_root("TransportShipUnitModel")
	# Broad, high-sided troop carrier hull with pale strakes and team-blue rub rail.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.38, 0.14, 3.04), Vector3(0.0, -0.10, -0.05))
	PlaceholderPalette.box(root, &"wood", Vector3(0.96, 0.30, 2.92), Vector3(0.0, 0.08, -0.05))
	PlaceholderPalette.box(root, &"plank", Vector3(1.20, 0.28, 2.72), Vector3(0.0, 0.34, -0.08))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.085, 0.12, 2.72), Vector3(side * 0.61, 0.22, -0.08))
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.065, 0.11, 2.68), Vector3(side * 0.62, 0.38, -0.08))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.075, 0.075, 2.62), Vector3(side * 0.635, 0.49, -0.08))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.095, 0.09, 2.76), Vector3(side * 0.635, 0.56, -0.08))
	_bow_wedge(root, &"wood", 0.96, 0.62, 0.30, Vector3(0.0, 0.08, 1.55))
	_bow_wedge(root, &"plank", 1.20, 0.58, 0.28, Vector3(0.0, 0.34, 1.48))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(1.20, 0.54, 0.48), Vector3(0.0, 0.42, -1.46), Vector3(0.0, 180.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(1.21, 0.10, 0.06), Vector3(0.0, 0.50, -1.24))
	PlaceholderPalette.box(root, &"gold", Vector3(1.22, 0.05, 0.08), Vector3(0.0, 0.59, -1.24))
	# Open plank troop deck with benches, cargo bay and stern helm cabin.
	PlaceholderPalette.box(root, &"plank_light", Vector3(1.06, 0.06, 2.62), Vector3(0.0, 0.49, -0.06))
	var troop_deck := PlaceholderPalette.group(root, "TroopDeck", Vector3(0.0, 0.52, 0.0))
	for bench_z: float in [-0.24, 0.14, 0.52]:
		PlaceholderPalette.box(troop_deck, &"wood", Vector3(1.00, 0.06, 0.16), Vector3(0.0, 0.04, bench_z))
	PlaceholderPalette.box(troop_deck, &"wood_dark", Vector3(0.06, 0.08, 1.10), Vector3(0.0, 0.07, 0.14))
	var cargo := PlaceholderPalette.group(root, "CargoBay", Vector3.ZERO)
	_crate(cargo, Vector3(-0.26, 0.64, -0.84), 0.22)
	_crate(cargo, Vector3(-0.26, 0.85, -0.84), 0.15, false)
	_barrel(cargo, Vector3(0.26, 0.63, -0.82), 0.10, 0.24)
	# Boarding gangplanks folded over both rails for amphibious loading.
	var ramps := PlaceholderPalette.group(root, "BoardingRamps", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(ramps, &"plank_light", Vector3(0.20, 0.045, 0.64), Vector3(side * 0.60, 0.30, 0.20), Vector3(0.0, 0.0, side * -24.0))
		for strap_z: float in [-0.16, 0.16]:
			PlaceholderPalette.box(ramps, &"wood_dark", Vector3(0.22, 0.035, 0.055), Vector3(side * 0.60, 0.31, 0.20 + strap_z), Vector3(0.0, 0.0, side * -24.0))
	# Round shields along both rails alternating team blue and blued steel.
	var shields := PlaceholderPalette.group(root, "ShieldRow", Vector3.ZERO)
	var shield_z: Array[float] = [-0.52, 0.34]
	for side: float in [-1.0, 1.0]:
		for index: int in range(shield_z.size()):
			var face_mat: StringName = &"team_blue" if index % 2 == 0 else &"steel_blued"
			var boss_mat: StringName = &"gold_bright" if index % 2 == 0 else &"steel_light"
			PlaceholderPalette.cylinder(shields, face_mat, 0.185, 0.185, 0.055, Vector3(side * 0.675, 0.43, shield_z[index]), Vector3(0.0, 0.0, 90.0), 9)
			PlaceholderPalette.torus(shields, &"steel_dark", 0.135, 0.19, Vector3(side * 0.70, 0.43, shield_z[index]), Vector3(0.0, 0.0, 90.0), 9, 4)
			PlaceholderPalette.sphere(shields, boss_mat, 0.052, 0.095, Vector3(side * 0.715, 0.43, shield_z[index]), Vector3.ZERO, 5, 2)
	# Stern helm cabin with glowing windows, ladder and banner pole.
	var cabin := PlaceholderPalette.group(root, "HelmCabin", Vector3(0.0, 0.50, -1.24))
	PlaceholderPalette.box(cabin, &"wood_dark", Vector3(0.84, 0.46, 0.58), Vector3(0.0, 0.23, 0.0))
	PlaceholderPalette.box(cabin, &"plank", Vector3(0.94, 0.06, 0.68), Vector3(0.0, 0.49, 0.0))
	PlaceholderPalette.box(cabin, &"team_blue", Vector3(0.82, 0.13, 0.05), Vector3(0.0, 0.36, 0.30))
	PlaceholderPalette.box(cabin, &"gold", Vector3(0.96, 0.045, 0.07), Vector3(0.0, 0.50, 0.32))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(cabin, &"window_glow", Vector3(0.11, 0.10, 0.035), Vector3(side * 0.23, 0.25, 0.295))
		PlaceholderPalette.box(cabin, &"wood_light", Vector3(0.15, 0.035, 0.045), Vector3(side * 0.23, 0.32, 0.30))
	PlaceholderPalette.box(cabin, &"wood", Vector3(0.17, 0.28, 0.04), Vector3(0.0, 0.14, 0.295))
	for rung: float in [0.32, 0.52]:
		PlaceholderPalette.box(cabin, &"wood_light", Vector3(0.30, 0.05, 0.06), Vector3(0.0, rung, 0.57))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(cabin, &"wood", Vector3(0.06, 0.45, 0.06), Vector3(side * 0.36, 0.68, 0.0))
	PlaceholderPalette.box(cabin, &"wood_light", Vector3(0.84, 0.06, 0.06), Vector3(0.0, 0.88, 0.0))
	# Stern banner pole with a large team-blue transport pennant.
	var banner := PlaceholderPalette.group(root, "TransportBanner", Vector3(0.0, 0.50, -1.46))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.028, 0.038, 1.42, Vector3(0.0, 0.71, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.045, 0.085, Vector3(0.0, 1.44, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.035, 0.20, 0.42), Vector3(0.0, 1.28, -0.24))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.04, 0.08, 0.18), Vector3(0.0, 1.30, -0.17))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.035, 0.20, 0.18), Vector3(0.0, 1.28, -0.53), Vector3(-90.0, 0.0, 0.0))
	# Stout mainmast, wide square sail with gold-trimmed chevrons and masthead streamer.
	var mast := PlaceholderPalette.group(root, "Mast", Vector3(0.0, 0.50, 0.06))
	PlaceholderPalette.cylinder(mast, &"wood_dark", 0.062, 0.082, 1.94, Vector3(0.0, 0.97, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(mast, &"gold_bright", 0.07, 0.13, Vector3(0.0, 1.98, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(mast, &"wood_light", 0.04, 0.04, 1.34, Vector3(0.0, 1.76, 0.05), Vector3(0.0, 0.0, 90.0), 6)
	var sail := PlaceholderPalette.group(mast, "Sail", Vector3(0.0, 1.18, 0.11))
	PlaceholderPalette.box(sail, &"canvas", Vector3(1.14, 0.94, 0.04), Vector3.ZERO)
	PlaceholderPalette.box(sail, &"team_blue", Vector3(1.15, 0.16, 0.048), Vector3(0.0, 0.34, 0.004))
	PlaceholderPalette.box(sail, &"team_blue_dark", Vector3(1.16, 0.12, 0.05), Vector3(0.0, -0.38, 0.005))
	PlaceholderPalette.box(sail, &"gold", Vector3(1.16, 0.055, 0.05), Vector3(0.0, 0.44, 0.005))
	PlaceholderPalette.box(sail, &"rope", Vector3(1.18, 0.032, 0.055), Vector3(0.0, -0.48, 0.0))
	# Transport emblem: stacked team-blue/gold chevrons reading as a carried column.
	for chevron_y: float in [0.06, -0.12]:
		PlaceholderPalette.box(sail, &"team_blue", Vector3(0.44, 0.075, 0.055), Vector3(-0.12, chevron_y, 0.06), Vector3(0.0, 0.0, 32.0))
		PlaceholderPalette.box(sail, &"team_blue", Vector3(0.44, 0.075, 0.055), Vector3(0.12, chevron_y, 0.06), Vector3(0.0, 0.0, -32.0))
		PlaceholderPalette.box(sail, &"gold_bright", Vector3(0.20, 0.045, 0.06), Vector3(0.0, chevron_y + 0.09, 0.062))
	_pennant(mast, Vector3(0.0, 2.06, 0.0), 0.56, 0.17)
	_rope_run(root, &"rope", Vector3(0.0, 2.52, 0.06), Vector3(0.0, 0.62, 1.78), 0.022)
	_rope_run(root, &"rope", Vector3(0.0, 2.52, 0.06), Vector3(0.0, 1.02, -1.24), 0.022)
	for side: float in [-1.0, 1.0]:
		_rope_run(root, &"rope", Vector3(0.0, 2.52, 0.06), Vector3(side * 0.62, 0.60, -0.10), 0.02)
	# Two pairs of sweep oars and crew figures on deck.
	var oars := PlaceholderPalette.group(root, "Oars", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		for oar_z: float in [-0.10, 0.48]:
			_rope_run(oars, &"wood_light", Vector3(side * 0.56, 0.56, oar_z), Vector3(side * 0.72, 0.10, oar_z - 0.34), 0.036)
			_rope_run(oars, &"plank_light", Vector3(side * 0.71, 0.14, oar_z - 0.31), Vector3(side * 0.73, 0.05, oar_z - 0.42), 0.075)
	_crew_figure(root, Vector3(-0.18, 0.52, 0.78), &"cloth_brown", 15.0)
	_crew_figure(root, Vector3(0.22, 0.52, -0.40), &"cloth_red", -20.0)
	return root
