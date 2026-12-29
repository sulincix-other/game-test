class_name BuildingAmbientSpecs
extends RefCounted
## Curated per-building ambient animation specs for all 36 Wars of Zurna buildings.
##
## Pure data interpreted by [BuildingAmbientKit]. Each entry is keyed by the
## building id and may carry "nodes" (exact group-name motion overrides),
## "positions" (unnamed twin groups matched by root-relative local position),
## "mesh_positions" (loose MeshInstance3D parts matched by local position) and
## "decor" (additive primitive props built by the kit). Motion dictionaries use
## "motion" (StringName), "speed" (rad/s or cycle rate), "amplitude" (radians
## for sway, metres for bob_y, scale fraction for pulse) and optional "phase".

const SPECS: Dictionary = {
	&"building.caravanserai": {
		"nodes": {
			"StripedAwning": {"motion": &"sway_x", "speed": 1.4, "amplitude": 0.04},
			"InnBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.13},
			"CourtyardLanterns": {"motion": &"pulse", "speed": 4.6, "amplitude": 0.035},
		},
	},
	&"building.wardengrove_lodge": {
		"nodes": {"LodgeBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.15}},
	},
	&"building.forgehold": {
		"nodes": {
			"ForgeMouth": {"motion": &"pulse", "speed": 5.0, "amplitude": 0.025},
			"ForgeBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12},
		},
		"decor": [
			{"kind": &"flame", "pos": Vector3(0.50, 0.34, 0.90), "scale": 0.85},
			{"kind": &"smoke", "pos": Vector3(0.80, 5.42, -0.72), "scale": 1.15},
		],
	},
	&"building.dawnspire_sanctum": {
		"nodes": {"BannerSide": {"motion": &"sway_z", "speed": 1.8, "amplitude": 0.075}},
		"positions": [
			{"pos": Vector3(0.77, 0.0, 0.77), "tol": 0.05, "motion": &"sway_z", "speed": 1.8, "amplitude": 0.075, "phase": 0.8},
		],
		"decor": [{"kind": &"crystal", "pos": Vector3(0.0, 6.20, 0.0), "scale": 1.0}],
	},
	&"building.shipyard": {
		"nodes": {
			"ShipFrame": {"motion": &"bob_y", "speed": 1.1, "amplitude": 0.035},
			"ShipyardPennant": {"motion": &"sway_z", "speed": 2.2, "amplitude": 0.16},
			"YardPennant": {"motion": &"sway_z", "speed": 2.2, "amplitude": 0.14, "phase": 1.1},
		},
	},
	&"building.great_wall": {
		"nodes": {
			"WallBannerLeft": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12},
			"WallBannerRight": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12, "phase": 1.3},
		},
	},
	&"building.bazaar": {
		"nodes": {
			"HangingRugA": {"motion": &"sway_x", "speed": 1.5, "amplitude": 0.05},
			"HangingRugB": {"motion": &"sway_x", "speed": 1.5, "amplitude": 0.05, "phase": 1.1},
			"BazaarPennant": {"motion": &"sway_z", "speed": 2.2, "amplitude": 0.14},
			"AwningLeft": {"motion": &"sway_x", "speed": 1.5, "amplitude": 0.035},
			"AwningRight": {"motion": &"sway_x", "speed": 1.5, "amplitude": 0.035, "phase": 0.9},
			"PavilionLampLeft": {"motion": &"pulse", "speed": 4.8, "amplitude": 0.10},
			"PavilionLampRight": {"motion": &"pulse", "speed": 5.2, "amplitude": 0.10, "phase": 1.4},
			"LeftBayLamp": {"motion": &"pulse", "speed": 4.5, "amplitude": 0.10, "phase": 0.5},
			"RightBayLamp": {"motion": &"pulse", "speed": 5.0, "amplitude": 0.10, "phase": 2.0},
		},
	},
	&"building.monastery": {
		"nodes": {
			"PurpleBannerLeft": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.11},
			"PurpleBannerRight": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.11, "phase": 1.2},
			"PathLantern": {"motion": &"pulse", "speed": 4.6, "amplitude": 0.11},
			"PathLanternRight": {"motion": &"pulse", "speed": 5.1, "amplitude": 0.11, "phase": 1.7},
		},
		"decor": [{"kind": &"bell", "pos": Vector3(0.0, 4.58, 0.56), "scale": 1.05}],
	},
	&"building.grand_armory": {
		"nodes": {
			"ArmoryPennant": {"motion": &"sway_z", "speed": 2.2, "amplitude": 0.15},
			"ArmoryGateBanner": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.10},
			"TrainingDummy": {"motion": &"sway_z", "speed": 1.4, "amplitude": 0.03},
		},
	},
	&"building.hunting_lodge": {
		"nodes": {
			"LodgeBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.13},
			"Pelt": {"motion": &"sway_z", "speed": 1.8, "amplitude": 0.04},
		},
		"positions": [
			{"pos": Vector3(1.13, 0.96, -0.39), "tol": 0.05, "motion": &"sway_z", "speed": 1.8, "amplitude": 0.04, "phase": 0.9},
			{"pos": Vector3(1.36, 1.02, -0.45), "tol": 0.05, "motion": &"sway_z", "speed": 1.8, "amplitude": 0.04, "phase": 1.8},
		],
	},
	&"building.mill": {
		"nodes": {
			"Sail0": {"motion": &"spin_z", "speed": 0.55},
			"Sail1": {"motion": &"spin_z", "speed": 0.55},
			"Sail2": {"motion": &"spin_z", "speed": 0.55},
			"Sail3": {"motion": &"spin_z", "speed": 0.55},
			"CapPennant": {"motion": &"sway_z", "speed": 2.2, "amplitude": 0.15},
		},
	},
	&"building.field": {
		"nodes": {
			"FieldCrops": {"motion": &"sway_x", "speed": 1.5, "amplitude": 0.03},
			"GateBanner": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.045},
			"Scarecrow": {"motion": &"sway_z", "speed": 1.6, "amplitude": 0.035},
		},
	},
	&"building.farm": {
		"nodes": {
			"BarnPennant": {"motion": &"sway_z", "speed": 2.1, "amplitude": 0.14},
			"Scarecrow": {"motion": &"sway_z", "speed": 1.6, "amplitude": 0.035},
		},
	},
	&"building.dock": {
		"nodes": {
			"Banner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.14},
			"PierBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.14, "phase": 1.2},
			"Nets": {"motion": &"sway_x", "speed": 1.4, "amplitude": 0.03},
		},
	},
	&"building.grand_bastion": {
		"nodes": {
			"BrassBallistaLeft": {"motion": &"spin_y", "speed": 0.22},
			"BrassBallistaRight": {"motion": &"spin_y", "speed": 0.22, "phase": 2.0},
			"BannerLeft": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12},
			"BannerRight": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12, "phase": 1.3},
			"CrownPennant": {"motion": &"sway_z", "speed": 2.2, "amplitude": 0.15},
		},
	},
	&"building.university": {
		"nodes": {
			"PedimentStar": {"motion": &"pulse", "speed": 2.2, "amplitude": 0.07},
			"GableStar": {"motion": &"pulse", "speed": 2.0, "amplitude": 0.08, "phase": 1.5},
			"Astrolabe": {"motion": &"spin_z", "speed": 0.6},
		},
	},
	&"building.command_post": {
		"nodes": {
			"TurretFlag": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.06},
			"BannerLeft": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12},
			"BannerRight": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12, "phase": 1.3},
			"Brazier": {"motion": &"pulse", "speed": 6.0, "amplitude": 0.09},
		},
		"positions": [
			{"pos": Vector3(0.78, 0.42, 1.04), "tol": 0.05, "motion": &"pulse", "speed": 6.0, "amplitude": 0.09, "phase": 1.5},
		],
	},
	&"building.siege_foundry": {
		"nodes": {
			"FurnaceGlow": {"motion": &"pulse", "speed": 6.5, "amplitude": 0.08},
			"SiegeWheel": {"motion": &"spin_x", "speed": 1.1},
			"Pennant": {"motion": &"sway_z", "speed": 2.2, "amplitude": 0.15},
		},
	},
	&"building.tavern": {
		"nodes": {
			"Banner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.13},
			"MugSign": {"motion": &"sway_x", "speed": 2.0, "amplitude": 0.085},
		},
	},
	&"building.market": {
		"nodes": {
			"Awning": {"motion": &"sway_x", "speed": 1.5, "amplitude": 0.03},
			"Scale": {"motion": &"sway_x", "speed": 1.8, "amplitude": 0.06},
			"Banner": {"motion": &"sway_z", "speed": 2.2, "amplitude": 0.15},
		},
	},
	&"building.ballista_tower": {
		"nodes": {
			"MountedBallista": {"motion": &"spin_y", "speed": 0.24},
			"Banner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.13},
			"Torch": {"motion": &"pulse", "speed": 7.0, "amplitude": 0.10},
		},
		"positions": [
			{"pos": Vector3(-0.70, 1.58, 1.08), "tol": 0.05, "motion": &"pulse", "speed": 7.0, "amplitude": 0.10, "phase": 1.9},
		],
	},
	&"building.guard_tower": {
		"nodes": {
			"Banner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.13},
			"FireBowl": {"motion": &"pulse", "speed": 6.0, "amplitude": 0.09},
			"Torch": {"motion": &"pulse", "speed": 7.0, "amplitude": 0.10},
		},
		"positions": [
			{"pos": Vector3(-0.72, 1.50, 1.00), "tol": 0.05, "motion": &"pulse", "speed": 7.0, "amplitude": 0.10, "phase": 1.9},
		],
	},
	&"building.reinforced_wall": {
		"nodes": {"FireBowl": {"motion": &"pulse", "speed": 6.0, "amplitude": 0.09}},
		"positions": [
			{"pos": Vector3(0.68, 0.00, 0.96), "tol": 0.05, "motion": &"pulse", "speed": 6.0, "amplitude": 0.09, "phase": 1.8},
		],
	},
	&"building.stone_wall": {
		"decor": [
			{"kind": &"pennant", "pos": Vector3(0.0, 1.78, 0.10), "height": 0.95, "cloth": Vector2(0.62, 0.40)},
			{"kind": &"flame", "pos": Vector3(-0.62, 1.78, 0.30), "scale": 0.6},
		],
	},
	&"building.wooden_wall": {
		"nodes": {"HangingBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.13}},
	},
	&"building.healing_shrine": {
		"nodes": {"HangingBanner": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.11}},
		"positions": [
			{"pos": Vector3(0.86, 2.12, 0.83), "tol": 0.05, "motion": &"sway_z", "speed": 1.9, "amplitude": 0.11, "phase": 1.4},
		],
		"decor": [
			{"kind": &"lantern", "pos": Vector3(0.0, 3.10, 1.02), "drop": 0.20, "glow_mat": &"heal_glow", "scale": 1.05},
		],
	},
	&"building.blacksmith": {
		"nodes": {
			"Flag": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.06},
			"HangingBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12},
		},
		"decor": [{"kind": &"smoke", "pos": Vector3(-0.45, 3.06, -0.40), "scale": 1.0}],
	},
	&"building.watchtower": {
		"nodes": {
			"Torch": {"motion": &"pulse", "speed": 7.0, "amplitude": 0.10},
			"FireBowl": {"motion": &"pulse", "speed": 6.0, "amplitude": 0.09},
		},
	},
	&"building.workshop": {
		"nodes": {
			"Cogwheel": {"motion": &"spin_z", "speed": 0.8},
			"HangingBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12},
		},
	},
	&"building.stable": {
		"nodes": {
			"HangingBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12},
			"Horse": {"motion": &"bob_y", "speed": 1.6, "amplitude": 0.012},
		},
	},
	&"building.archery_range": {
		"nodes": {"HangingBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.13}},
	},
	&"building.barracks": {
		"nodes": {
			"Torch": {"motion": &"pulse", "speed": 7.0, "amplitude": 0.10},
			"FireBowl": {"motion": &"pulse", "speed": 6.0, "amplitude": 0.09},
			"HangingBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.12},
		},
		"positions": [
			{"pos": Vector3(0.86, 1.40, 1.11), "tol": 0.05, "motion": &"pulse", "speed": 7.0, "amplitude": 0.10, "phase": 1.9},
		],
	},
	&"building.resource_camp": {
		"nodes": {"Flag": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.06}},
		"decor": [{"kind": &"flame", "pos": Vector3(0.05, 0.10, 1.04), "scale": 0.7}],
	},
	&"building.house": {
		"nodes": {"HousePennant": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.11}},
		"decor": [
			{"kind": &"smoke", "pos": Vector3(-0.12, 2.96, -0.12), "scale": 1.0},
			{"kind": &"lantern", "pos": Vector3(-0.52, 1.60, 0.93), "drop": 0.16, "glow_mat": &"window_glow", "scale": 1.0},
		],
	},
	&"building.campfire": {
		"nodes": {"Flag": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.06}},
		"mesh_positions": [
			{"pos": Vector3(0.21, 0.54, 0.12), "tol": 0.02, "motion": &"pulse", "speed": 8.5, "amplitude": 0.10},
			{"pos": Vector3(-0.20, 0.52, -0.10), "tol": 0.02, "motion": &"pulse", "speed": 9.5, "amplitude": 0.09, "phase": 1.1},
			{"pos": Vector3(0.00, 0.62, 0.04), "tol": 0.02, "motion": &"pulse", "speed": 7.5, "amplitude": 0.11, "phase": 2.0},
			{"pos": Vector3(-0.02, 0.66, 0.00), "tol": 0.02, "motion": &"pulse", "speed": 10.0, "amplitude": 0.09, "phase": 0.6},
			{"pos": Vector3(0.12, 0.92, 0.08), "tol": 0.02, "motion": &"bob_y", "speed": 2.2, "amplitude": 0.05},
			{"pos": Vector3(-0.08, 1.00, 0.03), "tol": 0.02, "motion": &"bob_y", "speed": 1.8, "amplitude": 0.06, "phase": 1.0},
			{"pos": Vector3(0.03, 1.09, -0.04), "tol": 0.02, "motion": &"bob_y", "speed": 2.5, "amplitude": 0.045, "phase": 2.1},
		],
	},
	&"building.town_center": {
		"nodes": {
			"Flag": {"motion": &"sway_z", "speed": 1.9, "amplitude": 0.055},
			"HangingBanner": {"motion": &"sway_z", "speed": 2.0, "amplitude": 0.13},
		},
		"positions": [
			{"pos": Vector3(0.74, 2.34, 2.03), "tol": 0.05, "motion": &"sway_z", "speed": 2.0, "amplitude": 0.13, "phase": 1.2},
			{"pos": Vector3(2.02, 0.36, 1.92), "tol": 0.05, "motion": &"sway_z", "speed": 1.9, "amplitude": 0.055, "phase": 2.4},
		],
		"decor": [{"kind": &"beacon", "pos": Vector3(0.0, 7.36, 0.45), "scale": 1.15}],
	},
}


## Chimney-top anchors (model-root local space) for the pooled GPUParticles3D
## smoke emitters owned by [MatchAmbientFxController]. Each entry: "pos"
## (Vector3 at the chimney mouth), "scale" (plume size multiplier) and "phase"
## (deterministic pulse/seed offset). Kept apart from SPECS so the ambient
## animator contract (motion nodes/decor) stays untouched.
const CHIMNEYS: Dictionary = {
	&"building.town_center": [
		{"pos": Vector3(-1.18, 3.64, 0.43), "scale": 1.25, "phase": 0.0},
		{"pos": Vector3(1.18, 3.64, 0.43), "scale": 1.25, "phase": 1.7},
	],
	&"building.house": [
		{"pos": Vector3(0.44, 3.72, -0.42), "scale": 0.95, "phase": 0.6},
	],
	&"building.blacksmith": [
		{"pos": Vector3(-0.78, 3.94, -0.84), "scale": 1.05, "phase": 1.2},
	],
	&"building.forgehold": [
		{"pos": Vector3(0.74, 4.68, -0.72), "scale": 1.2, "phase": 0.9},
	],
	&"building.barracks": [
		{"pos": Vector3(1.02, 4.08, -0.80), "scale": 1.0, "phase": 2.1},
	],
	&"building.workshop": [
		{"pos": Vector3(-0.96, 3.84, -0.86), "scale": 0.95, "phase": 1.4},
	],
}


## Spec dictionary for [param building_id] (empty when none is authored).
static func get_spec(building_id: StringName) -> Dictionary:
	if SPECS.has(building_id):
		return SPECS[building_id] as Dictionary
	return {}


## Chimney-top anchors for [param building_id] (empty array when the building
## has no smoking chimney). Entries are model-root local {"pos", "scale", "phase"}.
static func get_chimneys(building_id: StringName) -> Array:
	return CHIMNEYS.get(building_id, []) as Array


## True when [param building_id] has at least one authored chimney anchor.
static func has_chimney(building_id: StringName) -> bool:
	return CHIMNEYS.has(building_id)


## Sorted list of every building id with authored chimney smoke anchors.
static func get_chimney_building_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key: Variant in CHIMNEYS.keys():
		ids.append(key as StringName)
	ids.sort()
	return ids


## True when a curated spec exists for [param building_id].
static func has_spec(building_id: StringName) -> bool:
	return SPECS.has(building_id)


## Sorted list of every building id covered by the curated spec table.
static func get_building_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key: Variant in SPECS.keys():
		ids.append(key as StringName)
	ids.sort()
	return ids
