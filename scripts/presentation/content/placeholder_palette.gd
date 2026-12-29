class_name PlaceholderPalette
extends RefCounted
## Shared colors, cached StandardMaterial3D palette, and primitive mesh helpers
## for project-owned low-poly placeholder models.
##
## Everything here is presentation-only: no gameplay logic, no collision shapes,
## no scripts are attached to generated nodes, and no external assets are used.

const TEAM_BLUE := Color("#3f7fbf")
const TEAM_BLUE_DARK := Color("#2b5a8a")
const TEAM_BLUE_LIGHT := Color("#6fa6d6")
const TEAM_GOLD := Color("#d8b45a")
const TEAM_GOLD_DARK := Color("#a9852f")

const STEEL := Color("#9aa5ad")
const STEEL_LIGHT := Color("#c6ced4")
const STEEL_DARK := Color("#69747c")
const IRON_DARK := Color("#3a4046")

const LEATHER := Color("#7a5436")
const LEATHER_DARK := Color("#463122")
const LEATHER_LIGHT := Color("#a67c52")

const CLOTH_CREAM := Color("#e6dcc3")
const CLOTH_WHITE := Color("#efeae0")
const CLOTH_BROWN := Color("#8a6a48")
const CLOTH_OLIVE := Color("#757a4a")
const CLOTH_RED := Color("#a8453c")

const SKIN := Color("#d9a57e")
const HAIR_BROWN := Color("#5d3f2a")
const HAIR_DARK := Color("#2f2a2e")

const FOREST_GREEN := Color("#4f7a3e")
const FOREST_DARK := Color("#33592c")
const FOREST_LIGHT := Color("#6f9a4a")
const HEAL_GREEN := Color("#58a865")
const HEAL_GLOW := Color("#8ff0a0")

const ROGUE_DARK := Color("#2d2a35")
const ROGUE_MID := Color("#4a4256")
const ROGUE_PLUM := Color("#6b4a7a")

const WOOD := Color("#7a5636")
const WOOD_DARK := Color("#523621")
const WOOD_LIGHT := Color("#a67e52")
const PLANK := Color("#8d6a45")
const BARK := Color("#6b4a30")
const LOG_END := Color("#d4b27c")

const STONE := Color("#8d8a82")
const STONE_LIGHT := Color("#b3afa2")
const STONE_DARK := Color("#5e5b55")
const ROCK := Color("#7d7c77")
const ROCK_DARK := Color("#5a5a57")
const ROCK_LIGHT := Color("#9c9a91")

const THATCH := Color("#c2a052")
const HAY := Color("#dfbe68")
const CANVAS := Color("#d8c9a3")
const CANVAS_DARK := Color("#a89872")
const ROOF_RED := Color("#9c4a3c")
const ROOF_SLATE := Color("#4f5d6b")
const ROOF_GREEN := Color("#4c6b4a")
const TARGET_RED := Color("#b8403a")
const TARGET_CREAM := Color("#efe2c4")
const SOOT := Color("#2b2b2e")

const FLAME_RED := Color("#e2502a")
const FLAME_ORANGE := Color("#ff8a2a")
const FLAME_YELLOW := Color("#ffd35a")
const GOLD_ORE := Color("#e8b93f")
const GOLD_ORE_BRIGHT := Color("#ffe07a")
const WATER_BLUE := Color("#4f8fa8")
const LEAF_GREEN := Color("#4d7a45")
const LEAF_DARK := Color("#355a36")

# --- Beauty-pass additions (richer secondary/tertiary tones) ----------------
const BRONZE := Color("#b5793a")
const GOLD_BRIGHT := Color("#f0cb62")
const STEEL_BLUED := Color("#5c7089")
const STEEL_BLACK := Color("#30363d")
const IRON_LIGHT := Color("#8c959c")
const PLASTER := Color("#ddd0b4")
const PLASTER_DARK := Color("#b9aa8b")
const PLANK_LIGHT := Color("#b38a5a")
const FUR := Color("#8b745b")
const FUR_DARK := Color("#5e5043")
const HORSE_BAY := Color("#8a5732")
const HORSE_DARK := Color("#4f3828")
const HORSE_WHITE := Color("#d2c8b2")
const ROOF_PLUM := Color("#654153")
const ROOF_TEAL := Color("#3a636b")
const ROOF_RUST := Color("#90583a")
const CRIMSON := Color("#9e3038")
const CLOTH_NAVY := Color("#2d3d59")
const CLOTH_WINE := Color("#74303f")
const ROYAL_PURPLE := Color("#60417f")
const TEAL := Color("#2f7377")
const MOSS := Color("#5f7c45")
const WINDOW_GLOW := Color("#ffc656")
const WINDOW_GLOW_SOFT := Color("#e8a24a")
const RUNE_GLOW := Color("#6fe2ff")
const SMOKE := Color("#b9b9bd")
const SAND := Color("#d0bd92")
const BONE := Color("#e4dcc4")

# --- Frontier-pass additions (naval, food, arcane and imperial accents) -----
const ROPE := Color("#c2a878")
const WATER_LIGHT := Color("#8fc7d8")
const WATER_FOAM := Color("#e2f2f6")
const BERRY_RED := Color("#b3263c")
const TOXIC_GLOW := Color("#9be85a")
const FISH_BLUE := Color("#5d8fa8")
const DEER_COAT := Color("#a9764a")
const BOAR_DARK := Color("#4c3d32")
const HORSE_GREY := Color("#9a948c")
const HOLY_GLOW := Color("#ffe9a0")

# --- Forest / wave-2 additions (tree species, autumn foliage, plumes) ------
const PINE_LEAF := Color("#2f5c3b")
const PINE_LEAF_DARK := Color("#224530")
const PINE_LEAF_LIGHT := Color("#477a4f")
const OAK_LEAF := Color("#4c7a38")
const OAK_LEAF_DARK := Color("#375c2b")
const OAK_LEAF_LIGHT := Color("#6e9c48")
const BIRCH_LEAF := Color("#93b356")
const BIRCH_LEAF_LIGHT := Color("#b7cf72")
const MAPLE_ORANGE := Color("#d46a2b")
const MAPLE_RED := Color("#b33a2d")
const MAPLE_GOLD := Color("#e2a83b")
const BIRCH_BARK := Color("#e4dfd2")
const BIRCH_BARK_DARK := Color("#3b3630")
const CUT_WOOD := Color("#e8cf9c")
const RING_WOOD := Color("#c9a468")
const PLUME_RED := Color("#c0392f")
const HORSE_ROAN := Color("#96563a")

# --- Nation-unique additions (ivory dawn, amber grove, desert sun, forge) ---
const IVORY := Color("#f3ead4")
const AMBER := Color("#d9922f")
const DEEP_TEAL := Color("#1f4f58")
const SAND_DARK := Color("#a68e5e")
const SUN_ORANGE := Color("#f39a2c")
const STAG_BROWN := Color("#7b5738")
const LEAF_CLOAK := Color("#5d7f3d")
const EMBER_GLOW := Color("#ff6a2a")

## id -> [albedo, metallic, roughness, emission_energy]
const MATERIAL_SPECS: Dictionary = {
	&"team_blue": [TEAM_BLUE, 0.0, 0.8, 0.0],
	&"team_blue_dark": [TEAM_BLUE_DARK, 0.0, 0.85, 0.0],
	&"team_blue_light": [TEAM_BLUE_LIGHT, 0.0, 0.8, 0.0],
	&"gold": [TEAM_GOLD, 0.55, 0.4, 0.0],
	&"gold_dark": [TEAM_GOLD_DARK, 0.5, 0.45, 0.0],
	&"steel": [STEEL, 0.6, 0.4, 0.0],
	&"steel_light": [STEEL_LIGHT, 0.65, 0.32, 0.0],
	&"steel_dark": [STEEL_DARK, 0.55, 0.45, 0.0],
	&"iron_dark": [IRON_DARK, 0.45, 0.5, 0.0],
	&"leather": [LEATHER, 0.0, 0.9, 0.0],
	&"leather_dark": [LEATHER_DARK, 0.0, 0.9, 0.0],
	&"leather_light": [LEATHER_LIGHT, 0.0, 0.9, 0.0],
	&"cloth_cream": [CLOTH_CREAM, 0.0, 0.95, 0.0],
	&"cloth_white": [CLOTH_WHITE, 0.0, 0.95, 0.0],
	&"cloth_brown": [CLOTH_BROWN, 0.0, 0.95, 0.0],
	&"cloth_olive": [CLOTH_OLIVE, 0.0, 0.95, 0.0],
	&"cloth_red": [CLOTH_RED, 0.0, 0.9, 0.0],
	&"skin": [SKIN, 0.0, 0.9, 0.0],
	&"hair_brown": [HAIR_BROWN, 0.0, 0.9, 0.0],
	&"hair_dark": [HAIR_DARK, 0.0, 0.9, 0.0],
	&"forest_green": [FOREST_GREEN, 0.0, 0.9, 0.0],
	&"forest_dark": [FOREST_DARK, 0.0, 0.9, 0.0],
	&"forest_light": [FOREST_LIGHT, 0.0, 0.9, 0.0],
	&"heal_green": [HEAL_GREEN, 0.0, 0.85, 0.0],
	&"heal_glow": [HEAL_GLOW, 0.0, 0.6, 1.6],
	&"rogue_dark": [ROGUE_DARK, 0.0, 0.85, 0.0],
	&"rogue_mid": [ROGUE_MID, 0.0, 0.85, 0.0],
	&"rogue_plum": [ROGUE_PLUM, 0.0, 0.85, 0.0],
	&"wood": [WOOD, 0.0, 0.95, 0.0],
	&"wood_dark": [WOOD_DARK, 0.0, 0.95, 0.0],
	&"wood_light": [WOOD_LIGHT, 0.0, 0.95, 0.0],
	&"plank": [PLANK, 0.0, 0.95, 0.0],
	&"bark": [BARK, 0.0, 0.95, 0.0],
	&"log_end": [LOG_END, 0.0, 0.9, 0.0],
	&"stone": [STONE, 0.0, 0.95, 0.0],
	&"stone_light": [STONE_LIGHT, 0.0, 0.95, 0.0],
	&"stone_dark": [STONE_DARK, 0.0, 0.95, 0.0],
	&"rock": [ROCK, 0.0, 0.95, 0.0],
	&"rock_dark": [ROCK_DARK, 0.0, 0.95, 0.0],
	&"rock_light": [ROCK_LIGHT, 0.0, 0.95, 0.0],
	&"thatch": [THATCH, 0.0, 0.95, 0.0],
	&"hay": [HAY, 0.0, 0.95, 0.0],
	&"canvas": [CANVAS, 0.0, 0.95, 0.0],
	&"canvas_dark": [CANVAS_DARK, 0.0, 0.95, 0.0],
	&"roof_red": [ROOF_RED, 0.0, 0.9, 0.0],
	&"roof_slate": [ROOF_SLATE, 0.0, 0.9, 0.0],
	&"roof_green": [ROOF_GREEN, 0.0, 0.9, 0.0],
	&"target_red": [TARGET_RED, 0.0, 0.9, 0.0],
	&"target_cream": [TARGET_CREAM, 0.0, 0.9, 0.0],
	&"soot": [SOOT, 0.0, 0.95, 0.0],
	&"flame_red": [FLAME_RED, 0.0, 0.7, 1.3],
	&"flame_orange": [FLAME_ORANGE, 0.0, 0.7, 1.8],
	&"flame_yellow": [FLAME_YELLOW, 0.0, 0.7, 2.4],
	&"gold_ore": [GOLD_ORE, 0.45, 0.45, 0.25],
	&"gold_ore_bright": [GOLD_ORE_BRIGHT, 0.5, 0.35, 0.6],
	&"water_blue": [WATER_BLUE, 0.0, 0.35, 0.0],
	&"leaf_green": [LEAF_GREEN, 0.0, 0.95, 0.0],
	&"leaf_dark": [LEAF_DARK, 0.0, 0.95, 0.0],
	&"bronze": [BRONZE, 0.55, 0.42, 0.0],
	&"gold_bright": [GOLD_BRIGHT, 0.6, 0.3, 0.12],
	&"steel_blued": [STEEL_BLUED, 0.65, 0.35, 0.0],
	&"steel_black": [STEEL_BLACK, 0.5, 0.45, 0.0],
	&"iron_light": [IRON_LIGHT, 0.55, 0.4, 0.0],
	&"plaster": [PLASTER, 0.0, 0.95, 0.0],
	&"plaster_dark": [PLASTER_DARK, 0.0, 0.95, 0.0],
	&"plank_light": [PLANK_LIGHT, 0.0, 0.9, 0.0],
	&"fur": [FUR, 0.0, 0.95, 0.0],
	&"fur_dark": [FUR_DARK, 0.0, 0.95, 0.0],
	&"horse_bay": [HORSE_BAY, 0.0, 0.9, 0.0],
	&"horse_dark": [HORSE_DARK, 0.0, 0.9, 0.0],
	&"horse_white": [HORSE_WHITE, 0.0, 0.9, 0.0],
	&"roof_plum": [ROOF_PLUM, 0.0, 0.85, 0.0],
	&"roof_teal": [ROOF_TEAL, 0.0, 0.85, 0.0],
	&"roof_rust": [ROOF_RUST, 0.0, 0.85, 0.0],
	&"crimson": [CRIMSON, 0.0, 0.88, 0.0],
	&"cloth_navy": [CLOTH_NAVY, 0.0, 0.9, 0.0],
	&"cloth_wine": [CLOTH_WINE, 0.0, 0.88, 0.0],
	&"royal_purple": [ROYAL_PURPLE, 0.0, 0.85, 0.0],
	&"teal": [TEAL, 0.0, 0.85, 0.0],
	&"moss": [MOSS, 0.0, 0.95, 0.0],
	&"window_glow": [WINDOW_GLOW, 0.0, 0.6, 1.5],
	&"window_glow_soft": [WINDOW_GLOW_SOFT, 0.0, 0.7, 0.8],
	&"ember_red": [Color("#e0502e"), 0.0, 0.6, 1.4],
	&"rune_glow": [RUNE_GLOW, 0.0, 0.5, 1.4],
	&"smoke": [SMOKE, 0.0, 1.0, 0.0],
	&"sand": [SAND, 0.0, 0.95, 0.0],
	&"bone": [BONE, 0.0, 0.85, 0.0],
	&"rope": [ROPE, 0.0, 0.95, 0.0],
	&"water_light": [WATER_LIGHT, 0.0, 0.35, 0.0],
	&"water_foam": [WATER_FOAM, 0.0, 0.5, 0.15],
	&"berry_red": [BERRY_RED, 0.0, 0.6, 0.05],
	&"toxic_glow": [TOXIC_GLOW, 0.0, 0.5, 1.4],
	&"fish_blue": [FISH_BLUE, 0.35, 0.35, 0.0],
	&"deer_coat": [DEER_COAT, 0.0, 0.9, 0.0],
	&"boar_dark": [BOAR_DARK, 0.0, 0.95, 0.0],
	&"horse_grey": [HORSE_GREY, 0.0, 0.9, 0.0],
	&"holy_glow": [HOLY_GLOW, 0.2, 0.35, 1.5],
	&"pine_leaf": [PINE_LEAF, 0.0, 0.95, 0.0],
	&"pine_leaf_dark": [PINE_LEAF_DARK, 0.0, 0.95, 0.0],
	&"pine_leaf_light": [PINE_LEAF_LIGHT, 0.0, 0.95, 0.0],
	&"oak_leaf": [OAK_LEAF, 0.0, 0.95, 0.0],
	&"oak_leaf_dark": [OAK_LEAF_DARK, 0.0, 0.95, 0.0],
	&"oak_leaf_light": [OAK_LEAF_LIGHT, 0.0, 0.95, 0.0],
	&"birch_leaf": [BIRCH_LEAF, 0.0, 0.95, 0.0],
	&"birch_leaf_light": [BIRCH_LEAF_LIGHT, 0.0, 0.95, 0.0],
	&"maple_orange": [MAPLE_ORANGE, 0.0, 0.95, 0.0],
	&"maple_red": [MAPLE_RED, 0.0, 0.95, 0.0],
	&"maple_gold": [MAPLE_GOLD, 0.0, 0.95, 0.0],
	&"birch_bark": [BIRCH_BARK, 0.0, 0.9, 0.0],
	&"birch_bark_dark": [BIRCH_BARK_DARK, 0.0, 0.95, 0.0],
	&"cut_wood": [CUT_WOOD, 0.0, 0.9, 0.0],
	&"ring_wood": [RING_WOOD, 0.0, 0.9, 0.0],
	&"plume_red": [PLUME_RED, 0.0, 0.9, 0.0],
	&"horse_roan": [HORSE_ROAN, 0.0, 0.9, 0.0],
	&"ivory": [IVORY, 0.0, 0.9, 0.0],
	&"amber": [AMBER, 0.3, 0.55, 0.0],
	&"deep_teal": [DEEP_TEAL, 0.0, 0.88, 0.0],
	&"sand_dark": [SAND_DARK, 0.0, 0.95, 0.0],
	&"sun_orange": [SUN_ORANGE, 0.0, 0.6, 1.3],
	&"stag_brown": [STAG_BROWN, 0.0, 0.92, 0.0],
	&"leaf_cloak": [LEAF_CLOAK, 0.0, 0.92, 0.0],
	&"ember_glow": [EMBER_GLOW, 0.0, 0.55, 1.7],
}

static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}
static var _mesh_cache_hits: int = 0
static var _mesh_cache_creates: int = 0


## Number of distinct cached primitive mesh resources (diagnostics/tests).
static func cached_mesh_count() -> int:
	return _meshes.size()


static func get_mesh_cache_stats() -> Dictionary:
	return {"entries": _meshes.size(), "hits": _mesh_cache_hits, "creates": _mesh_cache_creates}


static func _cached_box_mesh(size: Vector3) -> BoxMesh:
	var key: String = "box|%.4f|%.4f|%.4f" % [size.x, size.y, size.z]
	var cached: BoxMesh = _meshes.get(key) as BoxMesh
	if cached != null:
		_mesh_cache_hits += 1
		return cached
	var mesh := BoxMesh.new()
	mesh.size = size
	_meshes[key] = mesh
	_mesh_cache_creates += 1
	return mesh


static func _cached_cylinder_mesh(
	top_radius: float, bottom_radius: float, height: float, segments: int
) -> CylinderMesh:
	var key: String = "cyl|%.4f|%.4f|%.4f|%d" % [top_radius, bottom_radius, height, segments]
	var cached: CylinderMesh = _meshes.get(key) as CylinderMesh
	if cached != null:
		_mesh_cache_hits += 1
		return cached
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = maxi(segments, 3)
	mesh.rings = 0
	_meshes[key] = mesh
	_mesh_cache_creates += 1
	return mesh


static func _cached_prism_mesh(size: Vector3, left_to_right: float) -> PrismMesh:
	var key: String = "prism|%.4f|%.4f|%.4f|%.4f" % [size.x, size.y, size.z, left_to_right]
	var cached: PrismMesh = _meshes.get(key) as PrismMesh
	if cached != null:
		_mesh_cache_hits += 1
		return cached
	var mesh := PrismMesh.new()
	mesh.size = size
	mesh.left_to_right = left_to_right
	_meshes[key] = mesh
	_mesh_cache_creates += 1
	return mesh


static func _cached_sphere_mesh(
	radius: float, height: float, segments: int, rings: int
) -> SphereMesh:
	var key: String = "sphere|%.4f|%.4f|%d|%d" % [radius, height, segments, rings]
	var cached: SphereMesh = _meshes.get(key) as SphereMesh
	if cached != null:
		_mesh_cache_hits += 1
		return cached
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = maxf(height, radius * 2.0)
	mesh.radial_segments = maxi(segments, 3)
	mesh.rings = maxi(rings, 2)
	_meshes[key] = mesh
	_mesh_cache_creates += 1
	return mesh


static func _cached_torus_mesh(
	inner_radius: float, outer_radius: float, rings: int, ring_segments: int
) -> TorusMesh:
	var key: String = "torus|%.4f|%.4f|%d|%d" % [inner_radius, outer_radius, rings, ring_segments]
	var cached: TorusMesh = _meshes.get(key) as TorusMesh
	if cached != null:
		_mesh_cache_hits += 1
		return cached
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner_radius
	mesh.outer_radius = outer_radius
	mesh.rings = maxi(rings, 3)
	mesh.ring_segments = maxi(ring_segments, 3)
	_meshes[key] = mesh
	_mesh_cache_creates += 1
	return mesh


static func _cached_capsule_mesh(
	radius: float, height: float, segments: int
) -> CapsuleMesh:
	var key: String = "capsule|%.4f|%.4f|%d" % [radius, height, segments]
	var cached: CapsuleMesh = _meshes.get(key) as CapsuleMesh
	if cached != null:
		_mesh_cache_hits += 1
		return cached
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = maxi(segments, 3)
	mesh.rings = 2
	_meshes[key] = mesh
	_mesh_cache_creates += 1
	return mesh


## Returns a cached shared material for the given palette id.
static func material(id: StringName) -> StandardMaterial3D:
	var cached: StandardMaterial3D = _materials.get(id)
	if cached != null:
		return cached
	var created: StandardMaterial3D = _create_material(id)
	_materials[id] = created
	return created


static func has_material(id: StringName) -> bool:
	return MATERIAL_SPECS.has(id)


## Number of distinct materials created so far (diagnostics/tests).
static func cached_material_count() -> int:
	return _materials.size()


static func _create_material(id: StringName) -> StandardMaterial3D:
	var spec_id: StringName = id
	if not MATERIAL_SPECS.has(spec_id):
		push_warning("PlaceholderPalette: unknown material '%s'; using stone." % String(id))
		spec_id = &"stone"
	var spec: Array = MATERIAL_SPECS[spec_id]
	var mat := StandardMaterial3D.new()
	mat.resource_name = "placeholder_%s" % String(spec_id)
	mat.albedo_color = spec[0]
	mat.metallic = spec[1]
	mat.roughness = spec[2]
	mat.metallic_specular = 0.35
	var emission_energy: float = spec[3]
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = (spec[0] as Color).lerp(Color.WHITE, 0.25)
		mat.emission_energy_multiplier = emission_energy
	return mat


## Creates an empty Node3D pivot used to compose rotated sub-assemblies.
static func group(parent: Node3D, node_name: String, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	node.position = pos
	node.rotation_degrees = rot_deg
	parent.add_child(node)
	return node


## Attaches a prebuilt primitive mesh with a palette material.
static func attach(parent: Node3D, mesh: Mesh, mat_id: StringName, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, node_name: String = "Mesh") -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material(mat_id)
	instance.position = pos
	instance.rotation_degrees = rot_deg
	parent.add_child(instance)
	return instance


static func box(parent: Node3D, mat_id: StringName, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, node_name: String = "Box") -> MeshInstance3D:
	return attach(parent, _cached_box_mesh(size), mat_id, pos, rot_deg, node_name)


static func cylinder(parent: Node3D, mat_id: StringName, top_radius: float, bottom_radius: float, height: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, segments: int = 6, node_name: String = "Cylinder") -> MeshInstance3D:
	return attach(
		parent, _cached_cylinder_mesh(top_radius, bottom_radius, height, segments),
		mat_id, pos, rot_deg, node_name
	)


static func prism(parent: Node3D, mat_id: StringName, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, left_to_right: float = 0.5, node_name: String = "Prism") -> MeshInstance3D:
	return attach(parent, _cached_prism_mesh(size, left_to_right), mat_id, pos, rot_deg, node_name)


static func sphere(parent: Node3D, mat_id: StringName, radius: float, height: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, segments: int = 6, rings: int = 3, node_name: String = "Sphere") -> MeshInstance3D:
	return attach(
		parent, _cached_sphere_mesh(radius, height, segments, rings), mat_id, pos, rot_deg, node_name
	)


static func torus(parent: Node3D, mat_id: StringName, inner_radius: float, outer_radius: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, rings: int = 8, ring_segments: int = 5, node_name: String = "Torus") -> MeshInstance3D:
	return attach(
		parent, _cached_torus_mesh(inner_radius, outer_radius, rings, ring_segments),
		mat_id, pos, rot_deg, node_name
	)


static func capsule(parent: Node3D, mat_id: StringName, radius: float, height: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, segments: int = 6, node_name: String = "Capsule") -> MeshInstance3D:
	return attach(parent, _cached_capsule_mesh(radius, height, segments), mat_id, pos, rot_deg, node_name)


## Counts MeshInstance3D descendants (including the root when applicable, excluding
## nodes inside subtrees marked with meta "model_exclude").
static func count_meshes(root: Node) -> int:
	var total: int = 0
	if root is MeshInstance3D:
		total += 1
	for child: Node in root.get_children():
		if child.has_meta("model_exclude"):
			continue
		total += count_meshes(child)
	return total
