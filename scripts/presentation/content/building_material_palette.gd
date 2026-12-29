class_name BuildingMaterialPalette
extends RefCounted
## Building-only, muted medieval material remap layered over [PlaceholderPalette].
##
## Building factories keep authoring shared placeholder palette ids. After a
## building model is assembled, [method apply_to_model] swaps every palette
## material override for a cached building material with weathered earth-tone
## colors, matte roughness and restrained metal sheen. Team accents
## (`placeholder_team_blue*`) are returned untouched so [TeamColorApplier] keeps
## owning team color identity. Resource, character and world models never pass
## through this remap.
##
## Presentation-only: no gameplay logic, no textures, no per-frame work. All
## remapped materials are shared cached [StandardMaterial3D] resources keyed by
## palette id, so StaticModelBatcher / thumbnails / ghosts keep material merging.

const PLACEHOLDER_PREFIX: String = "placeholder_"
const BUILDING_PREFIX: String = "building_"
const TEAM_ID_PREFIX: String = "team_"
const META_APPLIED: StringName = &"building_materials_applied"
const META_EXCLUDE: StringName = &"model_exclude"
const MATTE_SPECULAR: float = 0.26
const METAL_SPECULAR: float = 0.42
const EMISSION_WARM: Color = Color("#ffe2b0")

## Palette id -> [albedo, metallic, roughness, emission_energy, emission_color?].
## Weathered wood/timber, limewash plaster, pale limestone, grey slate, clay
## tiles, thatch, moss, aged brass/bronze, faded cloth and candle-warm glows.
const SPECS: Dictionary = {
	# --- Timber, plank, rope and leather -----------------------------------
	&"wood": [Color("#69513b"), 0.0, 0.94, 0.0],
	&"wood_dark": [Color("#473528"), 0.0, 0.95, 0.0],
	&"wood_light": [Color("#8c7056"), 0.0, 0.92, 0.0],
	&"plank": [Color("#786048"), 0.0, 0.93, 0.0],
	&"plank_light": [Color("#957c60"), 0.0, 0.9, 0.0],
	&"bark": [Color("#5c4735"), 0.0, 0.96, 0.0],
	&"log_end": [Color("#b59c78"), 0.0, 0.9, 0.0],
	&"rope": [Color("#a59271"), 0.0, 0.95, 0.0],
	&"leather": [Color("#6d533c"), 0.0, 0.9, 0.0],
	&"leather_dark": [Color("#403227"), 0.0, 0.92, 0.0],
	&"cloth_brown": [Color("#78624b"), 0.0, 0.95, 0.0],
	# --- Thatch, hemp canvas, limewash plaster and undyed linen -------------
	&"thatch": [Color("#99845a"), 0.0, 0.96, 0.0],
	&"hay": [Color("#b39a60"), 0.0, 0.95, 0.0],
	&"canvas": [Color("#b9a886"), 0.0, 0.96, 0.0],
	&"canvas_dark": [Color("#93846a"), 0.0, 0.96, 0.0],
	&"plaster": [Color("#c6b594"), 0.0, 0.95, 0.0],
	&"plaster_dark": [Color("#a3937a"), 0.0, 0.95, 0.0],
	&"ivory": [Color("#d4c8ae"), 0.0, 0.92, 0.0],
	&"cloth_cream": [Color("#c9bda3"), 0.0, 0.96, 0.0],
	&"cloth_white": [Color("#cfc8b8"), 0.0, 0.96, 0.0],
	&"bone": [Color("#bdb29c"), 0.0, 0.9, 0.0],
	&"target_cream": [Color("#cbbd9f"), 0.0, 0.95, 0.0],
	&"sand": [Color("#b5a381"), 0.0, 0.96, 0.0],
	&"sand_dark": [Color("#948266"), 0.0, 0.96, 0.0],
	# --- Stone, rock, soot, smoke and basin water ---------------------------
	&"stone": [Color("#807b73"), 0.0, 0.96, 0.0],
	&"stone_light": [Color("#a39b8c"), 0.0, 0.96, 0.0],
	&"stone_dark": [Color("#524e48"), 0.0, 0.96, 0.0],
	&"rock": [Color("#75726c"), 0.0, 0.96, 0.0],
	&"rock_dark": [Color("#53504c"), 0.0, 0.96, 0.0],
	&"rock_light": [Color("#8e8b83"), 0.0, 0.96, 0.0],
	&"soot": [Color("#35322e"), 0.0, 0.97, 0.0],
	&"smoke": [Color("#a4a5a1"), 0.0, 1.0, 0.0],
	&"water_blue": [Color("#4e7684"), 0.0, 0.45, 0.0],
	&"water_light": [Color("#86a7ad"), 0.0, 0.45, 0.0],
	&"water_foam": [Color("#c6d0cb"), 0.0, 0.6, 0.05, Color("#d9dfd8")],
	# --- Weathered roofs (clay, slate, moss, plum, verdigris) ---------------
	&"roof_red": [Color("#7b4a3e"), 0.0, 0.92, 0.0],
	&"roof_slate": [Color("#474b4e"), 0.0, 0.92, 0.0],
	&"roof_green": [Color("#495644"), 0.0, 0.93, 0.0],
	&"roof_rust": [Color("#725342"), 0.0, 0.92, 0.0],
	&"roof_plum": [Color("#55444a"), 0.0, 0.9, 0.0],
	&"roof_teal": [Color("#465750"), 0.0, 0.92, 0.0],
	# --- Faded cloth, banners, stained glass and painted accents ------------
	&"crimson": [Color("#773a38"), 0.0, 0.9, 0.0],
	&"cloth_red": [Color("#7f463d"), 0.0, 0.9, 0.0],
	&"cloth_wine": [Color("#5e363b"), 0.0, 0.9, 0.0],
	&"cloth_navy": [Color("#34404d"), 0.0, 0.94, 0.0],
	&"royal_purple": [Color("#58465f"), 0.0, 0.88, 0.0],
	&"teal": [Color("#3f5a57"), 0.0, 0.9, 0.0],
	&"deep_teal": [Color("#2d4543"), 0.0, 0.92, 0.0],
	&"target_red": [Color("#8e463f"), 0.0, 0.9, 0.0],
	&"berry_red": [Color("#8e3c44"), 0.0, 0.72, 0.03, Color("#a25058")],
	&"leaf_cloak": [Color("#5b6d46"), 0.0, 0.94, 0.0],
	&"heal_green": [Color("#678a6a"), 0.0, 0.86, 0.0],
	# --- Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron -
	&"gold": [Color("#a98c55"), 0.4, 0.56, 0.0],
	&"gold_dark": [Color("#876f42"), 0.38, 0.6, 0.0],
	&"gold_bright": [Color("#bb9d62"), 0.42, 0.5, 0.0],
	&"bronze": [Color("#92754d"), 0.42, 0.58, 0.0],
	&"amber": [Color("#a88248"), 0.22, 0.6, 0.0],
	&"steel": [Color("#8b8e88"), 0.48, 0.48, 0.0],
	&"steel_light": [Color("#a8aaa3"), 0.48, 0.47, 0.0],
	&"steel_dark": [Color("#62645f"), 0.42, 0.56, 0.0],
	&"steel_blued": [Color("#58636c"), 0.48, 0.52, 0.0],
	&"steel_black": [Color("#34373a"), 0.38, 0.58, 0.0],
	&"iron_dark": [Color("#3b3a38"), 0.28, 0.68, 0.0],
	&"iron_light": [Color("#828480"), 0.4, 0.56, 0.0],
	&"gold_ore": [Color("#af9453"), 0.38, 0.58, 0.0],
	&"gold_ore_bright": [Color("#c1a767"), 0.42, 0.52, 0.06, Color("#ecd094")],
	# --- Candle-warm windows, embers and hearth flames (readable, not neon) --
	&"window_glow": [Color("#e0ac60"), 0.0, 0.62, 0.92, Color("#ffc77e")],
	&"window_glow_soft": [Color("#cf9c5e"), 0.0, 0.72, 0.5, Color("#edbc78")],
	&"ember_red": [Color("#bc583b"), 0.0, 0.62, 0.78, Color("#dc7446")],
	&"ember_glow": [Color("#d27645"), 0.0, 0.58, 0.88, Color("#ea8550")],
	&"flame_red": [Color("#c2633f"), 0.0, 0.7, 0.78, Color("#dc7446")],
	&"flame_orange": [Color("#d98c50"), 0.0, 0.7, 1.0, Color("#ee994f")],
	&"flame_yellow": [Color("#e3b873"), 0.0, 0.7, 1.25, Color("#f7cc84")],
	&"holy_glow": [Color("#dfc793"), 0.08, 0.42, 0.75, Color("#f6d398")],
	&"heal_glow": [Color("#bccb9f"), 0.0, 0.62, 0.68, Color("#d9dca2")],
	&"sun_orange": [Color("#c98c52"), 0.0, 0.62, 0.7, Color("#e8aa62")],
	&"rune_glow": [Color("#dabf87"), 0.0, 0.55, 0.75, Color("#eed092")],
	# --- Foliage, moss and diorama animals/pond fish ------------------------
	&"leaf_green": [Color("#4c6544"), 0.0, 0.95, 0.0],
	&"leaf_dark": [Color("#384c37"), 0.0, 0.95, 0.0],
	&"forest_green": [Color("#4b6340"), 0.0, 0.92, 0.0],
	&"forest_dark": [Color("#364a33"), 0.0, 0.94, 0.0],
	&"forest_light": [Color("#647c4e"), 0.0, 0.92, 0.0],
	&"moss": [Color("#586a47"), 0.0, 0.96, 0.0],
	&"fish_blue": [Color("#557786"), 0.3, 0.42, 0.0],
	&"deer_coat": [Color("#8c6e56"), 0.0, 0.92, 0.0],
	&"boar_dark": [Color("#443a32"), 0.0, 0.96, 0.0],
	&"horse_bay": [Color("#75563d"), 0.0, 0.92, 0.0],
	&"horse_dark": [Color("#46372c"), 0.0, 0.92, 0.0],
	&"fur": [Color("#7d6a58"), 0.0, 0.95, 0.0],
	&"fur_dark": [Color("#54483d"), 0.0, 0.95, 0.0],
	&"hair_dark": [Color("#352f2c"), 0.0, 0.9, 0.0],
	# --- Town Center signature palette (targeted, never shared with other ids) ---
	# Warm terracotta roof, honey/umber timber, weathered sandstone-earth walls and
	# dark warm slate/iron details. All large-surface values stay well below the
	# pale-plaster range so warm sunlight cannot wash them toward near-white.
	&"tc_plaster_sand": [Color("#94714c"), 0.0, 0.95, 0.0],
	&"tc_gable_earth": [Color("#785a3e"), 0.0, 0.95, 0.0],
	&"tc_stone_wall": [Color("#7a6752"), 0.0, 0.96, 0.0],
	&"tc_stone_trim": [Color("#7d6950"), 0.0, 0.96, 0.0],
	&"tc_stone_dark": [Color("#493f36"), 0.0, 0.96, 0.0],
	&"tc_roof_terracotta": [Color("#9a502e"), 0.0, 0.92, 0.0],
	&"tc_roof_tile_dark": [Color("#733a25"), 0.0, 0.93, 0.0],
	&"tc_roof_slate": [Color("#3d4347"), 0.0, 0.92, 0.0],
	&"tc_timber_umber": [Color("#52361f"), 0.0, 0.95, 0.0],
	&"tc_timber_warm": [Color("#744d27"), 0.0, 0.92, 0.0],
	&"tc_timber_light": [Color("#8a6034"), 0.0, 0.90, 0.0],
	# --- Resource Camp signature palette (targeted, never shared with other ids) ---
	# Weathered olive/dark timber, earthy olive-brown canvas tents, brown leather
	# flaps, muted moss/rust cloth and restrained copper accents.
	&"rc_canvas": [Color("#85885c"), 0.0, 0.96, 0.0],
	&"rc_canvas_dark": [Color("#616445"), 0.0, 0.96, 0.0],
	&"rc_moss_canvas": [Color("#6e7a4f"), 0.0, 0.96, 0.0],
	&"rc_linen": [Color("#8c7a58"), 0.0, 0.96, 0.0],
	&"rc_wood": [Color("#54452f"), 0.0, 0.95, 0.0],
	&"rc_wood_light": [Color("#6d5638"), 0.0, 0.93, 0.0],
	&"rc_leather": [Color("#5a4230"), 0.0, 0.92, 0.0],
	&"rc_leather_dark": [Color("#3d2c20"), 0.0, 0.93, 0.0],
	&"rc_copper": [Color("#8f5a32"), 0.34, 0.58, 0.0],
	&"rc_rust_cloth": [Color("#7e4631"), 0.0, 0.9, 0.0],
}

static var _materials: Dictionary = {}
static var _source_materials: Dictionary = {}
static var _remapped_meshes: int = 0


## Replaces palette material overrides under [param root] with cached building
## materials. Idempotent (guarded by [constant META_APPLIED]); returns the
## number of mesh overrides remapped on this call.
static func apply_to_model(root: Node) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	if root.has_meta(META_APPLIED):
		return 0
	root.set_meta(META_APPLIED, true)
	var remapped: int = _remap_subtree(root)
	_remapped_meshes += remapped
	return remapped


## Returns the building material for [param material] (cached, shared).
## Non-palette materials, team accents and unknown ids pass through unchanged.
static func remap_material(material: Material) -> Material:
	if material == null:
		return null
	var standard: StandardMaterial3D = material as StandardMaterial3D
	if standard == null:
		return material
	var id: StringName = palette_id_for_name(standard.resource_name)
	if id == &"" or not SPECS.has(id):
		return material
	return building_material(id)


## Cached building material for palette [param id]; falls back to the shared
## [PlaceholderPalette] material for team accents and ids without a remap.
static func building_material(id: StringName) -> StandardMaterial3D:
	if not SPECS.has(id) or String(id).begins_with(TEAM_ID_PREFIX):
		return PlaceholderPalette.material(id)
	var cached: StandardMaterial3D = _materials.get(id) as StandardMaterial3D
	if cached != null:
		return cached
	var created: StandardMaterial3D = _create_material(id)
	_materials[id] = created
	return created


## Extracts the palette id from a `placeholder_<id>` resource name (empty when
## the name is not a shared placeholder palette material).
static func palette_id_for_name(resource_name: String) -> StringName:
	if not resource_name.begins_with(PLACEHOLDER_PREFIX):
		return &""
	var id: String = resource_name.trim_prefix(PLACEHOLDER_PREFIX)
	if id.is_empty() or id.begins_with(TEAM_ID_PREFIX):
		return &""
	return StringName(id)


## True when [param id] has a building-only material remap.
static func has_remap(id: StringName) -> bool:
	return SPECS.has(id) and not String(id).begins_with(TEAM_ID_PREFIX)


## True when [param material] is a building remap material.
static func is_building_material(material: Material) -> bool:
	var standard: StandardMaterial3D = material as StandardMaterial3D
	if standard == null:
		return false
	return standard.resource_name.begins_with(BUILDING_PREFIX)


## Number of cached building materials created so far.
static func cached_material_count() -> int:
	return _materials.size()


## Number of mesh overrides remapped since process start (diagnostics/probes).
static func remapped_mesh_count() -> int:
	return _remapped_meshes


## Pre-remap palette material for a building-only SPECS id (used by signature
## builders before [method apply_to_model] runs). Named `placeholder_<id>` with
## the same authored albedo/PBR values as the final building material, so a
## direct builder call and a factory-remapped model agree visually and the
## remap swaps it for the cached shared `building_<id>` material.
static func source_material(id: StringName) -> StandardMaterial3D:
	if not SPECS.has(id) or String(id).begins_with(TEAM_ID_PREFIX):
		return PlaceholderPalette.material(id)
	var cached: StandardMaterial3D = _source_materials.get(id) as StandardMaterial3D
	if cached != null:
		return cached
	var created := StandardMaterial3D.new()
	_configure_material(created, "placeholder_%s" % String(id), id)
	_source_materials[id] = created
	return created


## Swaps placeholder palette materials under [param root] using an
## `existing palette id -> signature palette id` map (both must exist in
## [constant SPECS]). Used by the Town Center / Resource Camp builders so
## helper-generated props, roofs and shields share the signature palette without
## mutating any shared placeholder material. Returns the number of meshes swapped.
static func retint_model(root: Node, id_map: Dictionary) -> int:
	if root == null or not is_instance_valid(root) or id_map.is_empty():
		return 0
	return _retint_subtree(root, id_map)


static func _retint_subtree(node: Node, id_map: Dictionary) -> int:
	var count: int = 0
	for child: Node in node.get_children():
		if child.has_meta(META_EXCLUDE):
			continue
		if child is MeshInstance3D:
			var instance: MeshInstance3D = child as MeshInstance3D
			var current: StandardMaterial3D = instance.material_override as StandardMaterial3D
			if current != null:
				var id: StringName = palette_id_for_name(current.resource_name)
				if id != &"" and id_map.has(id):
					var target_id: StringName = id_map[id] as StringName
					instance.material_override = source_material(target_id)
					count += 1
			continue
		count += _retint_subtree(child, id_map)
	return count


## Drops cached building materials (tests/probes/teardown only).
static func clear_cache() -> void:
	_materials.clear()
	_source_materials.clear()
	_remapped_meshes = 0


static func _remap_subtree(node: Node) -> int:
	var count: int = 0
	for child: Node in node.get_children():
		if child.has_meta(META_EXCLUDE):
			continue
		if child is MeshInstance3D:
			var mesh_instance: MeshInstance3D = child as MeshInstance3D
			var current: Material = mesh_instance.material_override
			var next: Material = remap_material(current)
			if next != current:
				mesh_instance.material_override = next
				count += 1
			continue
		count += _remap_subtree(child)
	return count


static func _create_material(id: StringName) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	_configure_material(mat, "%s%s" % [BUILDING_PREFIX, String(id)], id)
	return mat


static func _configure_material(mat: StandardMaterial3D, material_name: String, id: StringName) -> void:
	var spec: Array = SPECS[id] as Array
	var albedo: Color = spec[0] as Color
	var metallic: float = float(spec[1])
	var roughness: float = float(spec[2])
	var emission_energy: float = float(spec[3])
	mat.resource_name = material_name
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	mat.metallic_specular = METAL_SPECULAR if metallic >= 0.2 else MATTE_SPECULAR
	if emission_energy > 0.0:
		var emission: Color = EMISSION_WARM
		if spec.size() > 4:
			emission = spec[4] as Color
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
