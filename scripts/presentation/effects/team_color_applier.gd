class_name TeamColorApplier
extends RefCounted
## Presentation-only team coloring for primitive placeholder models.
##
## Palette team-blue materials (`placeholder_team_blue*`) are swapped for cached
## per-(color, variant) tinted copies; the shared [PlaceholderPalette] cache is
## never mutated. A ground [code]TeamBaseDisc[/code] (and optional
## [code]TeamBanner[/code] for buildings) guarantees a readable team footprint.
## All operations are idempotent and safe to call again after a visual rebuild.

const PALETTE_TEAM_VARIANTS: Dictionary = {
	"placeholder_team_blue": &"team_blue",
	"placeholder_team_blue_dark": &"team_blue_dark",
	"placeholder_team_blue_light": &"team_blue_light",
}

const TINT_PREFIX: String = "team_tint_"
const MARKER_NAME: String = "TeamBaseDisc"
const SHAPE_EMBLEM_NAME: String = "TeamShapeEmblem"
const ENEMY_MARKER_OUTLINE_NAME: String = "EnemyMarkerOutline"
const BANNER_NAME: String = "TeamBanner"
const GATE_MARKER_NAME: String = "GateMarker"
const TIER_BAND_PREFIX: String = "TierBand_"
const TIER_BAND_MAX: int = 2
const ENEMY_OUTLINE_COLOR: Color = Color(0.03, 0.04, 0.055, 0.95)
const MARKER_HEIGHT: float = 0.05
const MARKER_Y: float = 0.035
const HERO_MARKER_RADIUS: float = 0.85
const HERO_MARKER_Y: float = 0.04
const MARKER_ALPHA: float = 0.8
const MARKER_FILL_ALPHA: float = 0.12
const MARKER_RIM_START: float = 0.8
const BANNER_GOLD: Color = Color("#e2c06a")
const BANNER_WOOD: Color = Color("#5a3c26")

static var _tint_cache: Dictionary = {}
static var _widget_cache: Dictionary = {}


## Applies team color to [param visual_root]: recolors palette team meshes,
## adds/updates the ground disc and optionally a building banner.
## Returns the number of meshes recolored.
static func apply_to_model(
	visual_root: Node3D,
	team_color: Color,
	marker_radius: float = 0.6,
	add_banner: bool = false,
	banner_height: float = 1.9,
	team_id: int = 0,
	tier_level: int = 1,
	add_base_marker: bool = true
) -> int:
	if visual_root == null:
		return 0
	var radius: float = maxf(marker_radius, 0.05) if is_finite(marker_radius) else 0.6
	var recolored: int = _recolor_team_meshes(visual_root, team_color)
	recolored += UnitMultiMeshBatch.apply_team_color(visual_root, team_color)
	var sheep_model: bool = SheepModelBuilder.is_sheep_model(visual_root)
	if add_base_marker and not sheep_model:
		_upsert_base_marker(visual_root, team_color, radius, MARKER_Y, team_id)
		_upsert_shape_emblem(visual_root, team_color, radius, team_id)
	else:
		remove_base_marker(visual_root)
	if add_banner and not sheep_model:
		var height: float = maxf(banner_height, 0.6) if is_finite(banner_height) else 1.9
		_upsert_banner(visual_root, team_color, radius, height, team_id, tier_level)
	else:
		remove_banner(visual_root)
	if sheep_model:
		# Owned sheep show ownership through the neck ribbon, never a ground ring.
		SheepModelBuilder.apply_owner_ribbon(visual_root, team_color, true)
	return recolored


## Hero helper: recolors any palette team-blue meshes; heroes no longer get a
## ground ring (only selected entities show the selection ring). Returns the
## number of meshes recolored.
static func apply_to_hero(visual_root: Node3D, team_color: Color, team_id: int = 0) -> int:
	if visual_root == null:
		return 0
	var recolored: int = _recolor_team_meshes(visual_root, team_color)
	recolored += UnitMultiMeshBatch.apply_team_color(visual_root, team_color)
	remove_base_marker(visual_root)
	return recolored


## Removes any ground team ring / shape emblem from [param visual_root].
static func remove_base_marker(visual_root: Node3D) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	var marker: MeshInstance3D = get_base_marker(visual_root)
	if marker != null:
		marker.visible = false
		var parent: Node = marker.get_parent()
		if parent != null:
			parent.remove_child(marker)
		marker.queue_free()
	var emblem: MeshInstance3D = get_shape_emblem(visual_root)
	if emblem != null and not emblem.is_queued_for_deletion():
		emblem.visible = false
		var emblem_parent: Node = emblem.get_parent()
		if emblem_parent != null:
			emblem_parent.remove_child(emblem)
		emblem.queue_free()


static func get_base_marker(visual_root: Node) -> MeshInstance3D:
	if visual_root == null:
		return null
	return visual_root.find_child(MARKER_NAME, true, false) as MeshInstance3D


## Non-color team shape emblem attached to the base marker (null when cues are
## off or no team id was supplied). Shape tokens come from AccessibilityPalette.
static func get_shape_emblem(visual_root: Node) -> MeshInstance3D:
	if visual_root == null:
		return null
	return visual_root.find_child(SHAPE_EMBLEM_NAME, true, false) as MeshInstance3D


static func get_banner(visual_root: Node) -> Node3D:
	if visual_root == null:
		return null
	return visual_root.find_child(BANNER_NAME, true, false) as Node3D


## Removes the generic team banner (wall/gate tiles never carry one).
static func remove_banner(visual_root: Node3D) -> void:
	if visual_root == null:
		return
	var banner: Node3D = get_banner(visual_root)
	if banner == null:
		return
	if banner.get_parent() != null:
		banner.get_parent().remove_child(banner)
	banner.queue_free()


## Number of visible gold tier rank bands above the base tier (0/1/2 for tier
## I/II/III): reads the banner's `TierBand_*` children.
static func get_banner_tier_mark_count(visual_root: Node) -> int:
	var banner: Node3D = get_banner(visual_root)
	if banner == null:
		return 0
	var count: int = 0
	for child: Node in banner.get_children():
		if String(child.name).begins_with(TIER_BAND_PREFIX) and child is Node3D:
			if (child as Node3D).visible:
				count += 1
	return count


## Tier level recorded on the building banner (0 when no banner exists).
static func get_banner_tier_level(visual_root: Node) -> int:
	var banner: Node3D = get_banner(visual_root)
	if banner == null:
		return 0
	return int(banner.get_meta(&"tier_level", 1))


## Unique gate marker node (null for walls/ordinary buildings).
static func get_gate_marker(visual_root: Node) -> Node3D:
	if visual_root == null:
		return null
	return visual_root.find_child(GATE_MARKER_NAME, true, false) as Node3D


## Dark outer contrast ring around an enemy base marker (cue modes only).
static func get_enemy_marker_outline(visual_root: Node) -> MeshInstance3D:
	if visual_root == null:
		return null
	return visual_root.find_child(ENEMY_MARKER_OUTLINE_NAME, true, false) as MeshInstance3D


## Removes the gate marker node when a building is not a gate.
static func remove_gate_marker(visual_root: Node3D) -> void:
	if visual_root == null:
		return
	var marker: Node3D = get_gate_marker(visual_root)
	if marker == null:
		return
	if marker.get_parent() != null:
		marker.get_parent().remove_child(marker)
	marker.queue_free()


## Distinct gate silhouette marker: taller twin sentinel posts with gold caps
## framing an arch lintel, a single team pennant and a gold threshold diamond.
## Walls get no banner/marker so tile lines read as palisades, while gates stay
## unmistakable at RTS zoom. Idempotent; presentation only.
static func apply_gate_marker(
	visual_root: Node3D, team_color: Color, _team_id: int = 0
) -> Node3D:
	if visual_root == null:
		return null
	var marker: Node3D = get_gate_marker(visual_root)
	if marker == null:
		marker = Node3D.new()
		marker.name = GATE_MARKER_NAME
		visual_root.add_child(marker)
	marker.position = Vector3.ZERO
	var wood: StandardMaterial3D = _get_pole_material()
	var gold: StandardMaterial3D = _get_gold_material()
	var post_half: float = 0.43
	var post_height: float = 2.28
	for side: float in [-1.0, 1.0]:
		var post_name: String = "PostL" if side < 0.0 else "PostR"
		var post: MeshInstance3D = _ensure_banner_mesh(marker, post_name, "cylinder")
		_update_cylinder(post, 0.045, 0.07, post_height, 6)
		post.position = Vector3(side * post_half, post_height * 0.5, 0.0)
		post.material_override = wood
		var cap: MeshInstance3D = _ensure_banner_mesh(marker, "Cap%s" % ("L" if side < 0.0 else "R"), "sphere")
		var cap_mesh: SphereMesh = cap.mesh as SphereMesh
		cap_mesh.radius = 0.095
		cap_mesh.height = 0.22
		cap_mesh.radial_segments = 6
		cap_mesh.rings = 3
		cap.position = Vector3(side * post_half, post_height + 0.06, 0.0)
		cap.material_override = gold
		var collar: MeshInstance3D = _ensure_banner_mesh(marker, "Collar%s" % ("L" if side < 0.0 else "R"), "cylinder")
		_update_cylinder(collar, 0.065, 0.085, 0.10, 6)
		collar.position = Vector3(side * post_half, 1.96, 0.0)
		collar.material_override = gold
	var arch: MeshInstance3D = _ensure_banner_mesh(marker, "ArchBeam", "box")
	var arch_mesh: BoxMesh = arch.mesh as BoxMesh
	arch_mesh.size = Vector3(1.04, 0.11, 0.16)
	arch.position = Vector3(0.0, 2.16, 0.0)
	arch.rotation = Vector3.ZERO
	arch.material_override = gold
	var pennant_pole: MeshInstance3D = _ensure_banner_mesh(marker, "PennantPole", "cylinder")
	_update_cylinder(pennant_pole, 0.02, 0.03, 0.90, 6)
	pennant_pole.position = Vector3(0.0, 2.60, 0.0)
	pennant_pole.material_override = wood
	var pennant: MeshInstance3D = _ensure_banner_mesh(marker, "Pennant", "box")
	var pennant_mesh: BoxMesh = pennant.mesh as BoxMesh
	pennant_mesh.size = Vector3(0.42, 0.24, 0.035)
	pennant.position = Vector3(0.20, 2.82, 0.0)
	pennant.rotation = Vector3(0.0, 0.0, deg_to_rad(-6.0))
	pennant.material_override = _get_widget_material("banner", team_color)
	var finial: MeshInstance3D = _ensure_banner_mesh(marker, "PennantFinial", "sphere")
	var fin_mesh: SphereMesh = finial.mesh as SphereMesh
	fin_mesh.radius = 0.07
	fin_mesh.height = 0.16
	fin_mesh.radial_segments = 6
	fin_mesh.rings = 3
	finial.position = Vector3(0.0, 3.07, 0.0)
	finial.material_override = gold
	var threshold: MeshInstance3D = _ensure_banner_mesh(marker, "ThresholdDiamond", "box")
	var threshold_mesh: BoxMesh = threshold.mesh as BoxMesh
	threshold_mesh.size = Vector3(0.26, 0.035, 0.26)
	threshold.position = Vector3(0.0, 0.08, 0.72)
	threshold.rotation = Vector3(0.0, deg_to_rad(45.0), 0.0)
	threshold.material_override = gold
	return marker


## Returns the albedo color of the mesh's material override (transparent black
## when there is none).
static func get_mesh_color(mesh_instance: MeshInstance3D) -> Color:
	if mesh_instance == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	var mat: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
	if mat == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	return mat.albedo_color


## Counts meshes currently using a cached team tint material.
static func get_recolored_mesh_count(visual_root: Node) -> int:
	if visual_root == null:
		return 0
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(visual_root, meshes)
	var total: int = 0
	for mesh_instance: MeshInstance3D in meshes:
		var mat: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
		if mat != null and mat.resource_name.begins_with(TINT_PREFIX):
			total += 1
	total += UnitMultiMeshBatch.get_recolored_bucket_count(visual_root)
	return total


## Clears cached tinted/widget materials (tests and teardown only).
static func clear_cached_tint_materials() -> void:
	_tint_cache.clear()
	_widget_cache.clear()


static func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out)


static func _team_variant_for_material_name(res_name: String) -> StringName:
	if PALETTE_TEAM_VARIANTS.has(res_name):
		return PALETTE_TEAM_VARIANTS[res_name] as StringName
	if res_name.begins_with(TINT_PREFIX):
		var restored: String = "placeholder_" + res_name.trim_prefix(TINT_PREFIX)
		for palette_name: String in ["placeholder_team_blue_dark", "placeholder_team_blue_light", "placeholder_team_blue"]:
			if restored.begins_with(palette_name):
				return PALETTE_TEAM_VARIANTS[palette_name] as StringName
	return &""


static func _recolor_team_meshes(root: Node, team_color: Color) -> int:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	var recolored: int = 0
	for mesh_instance: MeshInstance3D in meshes:
		var mat: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
		if mat == null:
			continue
		var variant: StringName = _team_variant_for_material_name(mat.resource_name)
		if variant == &"":
			continue
		mesh_instance.material_override = _get_tinted_material(team_color, variant)
		recolored += 1
	return recolored


## Public accessor for the cached team-tinted palette material (used by
## [UnitMultiMeshBatch] to compute exact per-instance albedo factors).
static func get_tinted_material(team_color: Color, variant: StringName) -> StandardMaterial3D:
	return _get_tinted_material(team_color, variant)


static func _get_tinted_material(team_color: Color, variant: StringName) -> StandardMaterial3D:
	var key: String = "%s|%s" % [team_color.to_html(true), String(variant)]
	var cached: StandardMaterial3D = _tint_cache.get(key) as StandardMaterial3D
	if cached != null:
		return cached
	var tinted: StandardMaterial3D = PlaceholderPalette.material(variant).duplicate() as StandardMaterial3D
	tinted.resource_name = "%s%s_%s" % [TINT_PREFIX, String(variant), team_color.to_html(true)]
	match variant:
		&"team_blue_dark":
			tinted.albedo_color = TeamColors.get_team_dark(team_color)
		&"team_blue_light":
			tinted.albedo_color = TeamColors.get_team_light(team_color)
		_:
			tinted.albedo_color = team_color
	_tint_cache[key] = tinted
	return tinted


static func _upsert_base_marker(
	visual_root: Node3D, team_color: Color, radius: float, y: float, team_id: int = 0
) -> void:
	var marker: MeshInstance3D = get_base_marker(visual_root)
	if marker == null:
		marker = MeshInstance3D.new()
		marker.name = MARKER_NAME
		visual_root.add_child(marker)
	var disc: CylinderMesh = marker.mesh as CylinderMesh
	if disc == null:
		disc = CylinderMesh.new()
		marker.mesh = disc
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = MARKER_HEIGHT
	disc.radial_segments = 32
	disc.rings = 0
	marker.position = Vector3(0.0, y, 0.0)
	marker.rotation = Vector3.ZERO
	marker.scale = Vector3.ONE
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.material_override = _get_widget_material("marker", team_color)
	_upsert_enemy_marker_outline(marker, radius, team_id)


## Cue modes: enemy markers get a dark outer contrast ring so bright enemy
## palette colours stay legible on bright terrain. Off/friendly -> hidden.
static func _upsert_enemy_marker_outline(marker: MeshInstance3D, radius: float, team_id: int) -> void:
	var outline: MeshInstance3D = marker.get_node_or_null(ENEMY_MARKER_OUTLINE_NAME) as MeshInstance3D
	var cues: bool = AccessibilityPalette.cues_enabled(AccessibilityPalette.get_active_mode())
	var enemy: bool = team_id > 0 and team_id != 1
	if not (cues and enemy):
		if outline != null:
			outline.visible = false
		return
	if outline == null:
		outline = MeshInstance3D.new()
		outline.name = ENEMY_MARKER_OUTLINE_NAME
		outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(outline)
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(radius - 0.10, 0.05)
	torus.outer_radius = radius + 0.04
	torus.rings = 32
	torus.ring_segments = 6
	outline.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.resource_name = "enemy_marker_outline"
	mat.albedo_color = ENEMY_OUTLINE_COLOR
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outline.material_override = mat
	outline.position = Vector3(0.0, 0.1, 0.0)
	outline.rotation = Vector3.ZERO
	outline.scale = Vector3.ONE
	outline.visible = true


## Adds/updates the flat team shape emblem (circle/triangle/square/diamond)
## beside the base marker when a colorblind cue mode is active; removes it in
## Off mode so normal visuals stay identical to the legacy disc-only marker.
static func _upsert_shape_emblem(visual_root: Node3D, team_color: Color, radius: float, team_id: int) -> void:
	var existing: MeshInstance3D = get_shape_emblem(visual_root)
	var shape: String = AccessibilityPalette.marker_shape(team_id) if team_id > 0 else ""
	if shape.is_empty():
		if existing != null:
			existing.get_parent().remove_child(existing)
			existing.queue_free()
		return
	var marker: MeshInstance3D = get_base_marker(visual_root)
	if marker == null:
		return
	var emblem: MeshInstance3D = existing
	if emblem == null:
		emblem = MeshInstance3D.new()
		emblem.name = SHAPE_EMBLEM_NAME
		marker.add_child(emblem)
	emblem.mesh = AccessibilityCueKit.get_team_shape_mesh(shape)
	var emblem_size: float = clampf(radius * 0.44, 0.16, 0.4)
	emblem.scale = Vector3.ONE * emblem_size
	emblem.position = Vector3(0.0, 0.32, radius * 0.72)
	emblem.rotation = Vector3(0.0, PI * 0.25 if shape == "diamond" else 0.0, 0.0)
	emblem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var contrast: Color = AccessibilityPalette.readable_on(
		team_color,
		Color(0.04, 0.05, 0.07, 0.95),
		Color(1.0, 1.0, 1.0, 0.95)
	)
	emblem.material_override = AccessibilityCueKit.get_cue_material(contrast, 0.25)
	emblem.visible = true


static func _upsert_banner(
	visual_root: Node3D, team_color: Color, marker_radius: float, banner_height: float,
	team_id: int = 0, tier_level: int = 1
) -> void:
	var banner: Node3D = get_banner(visual_root)
	if banner == null:
		banner = Node3D.new()
		banner.name = BANNER_NAME
		visual_root.add_child(banner)
	var safe_tier: int = clampi(tier_level, 1, 3)
	banner.set_meta(&"tier_level", safe_tier)
	# Front-right facade corner (models face +Z): readable at the default RTS
	# camera instead of being swallowed by the roof from behind.
	banner.position = Vector3(marker_radius * 1.08, 0.0, marker_radius * 1.0)
	banner.rotation = Vector3(0.0, 0.0, deg_to_rad(-2.5))
	var width_scale: float = 1.0 + 0.18 * float(safe_tier - 1)
	banner.scale = Vector3(width_scale, 1.0, width_scale)
	var wood: StandardMaterial3D = _get_pole_material()
	var gold: StandardMaterial3D = _get_gold_material()
	var pole: MeshInstance3D = _ensure_banner_mesh(banner, "Pole", "cylinder")
	_update_cylinder(pole, 0.028, 0.05, banner_height, 6)
	pole.position = Vector3(0.0, banner_height * 0.5, 0.0)
	pole.material_override = wood
	var finial: MeshInstance3D = _ensure_banner_mesh(banner, "Finial", "sphere")
	var fin_mesh: SphereMesh = finial.mesh as SphereMesh
	fin_mesh.radius = 0.075
	fin_mesh.height = 0.17
	fin_mesh.radial_segments = 6
	fin_mesh.rings = 3
	finial.position = Vector3(0.0, banner_height + 0.03, 0.0)
	finial.material_override = gold
	var crossbar: MeshInstance3D = _ensure_banner_mesh(banner, "Crossbar", "cylinder")
	_update_cylinder(crossbar, 0.022, 0.022, 0.76, 6)
	crossbar.position = Vector3(0.33, banner_height - 0.11, 0.01)
	crossbar.rotation = Vector3(0.0, 0.0, PI * 0.5)
	crossbar.material_override = wood
	var cloth: MeshInstance3D = _ensure_banner_mesh(banner, "Cloth", "cloth")
	cloth.position = Vector3(0.0, banner_height - 0.74, 0.0)
	cloth.scale = Vector3.ONE
	cloth.material_override = _get_widget_material("banner", team_color)
	_upsert_tier_bands(banner, banner_height, safe_tier, gold)
	var fringe: MeshInstance3D = _ensure_banner_mesh(banner, "Fringe", "box")
	var fringe_mesh: BoxMesh = fringe.mesh as BoxMesh
	fringe_mesh.size = Vector3(0.64, 0.045, 0.04)
	fringe.position = Vector3(0.40, banner_height - 0.695, 0.035)
	fringe.rotation = Vector3(0.0, 0.0, deg_to_rad(2.5))
	fringe.material_override = gold
	var emblem: MeshInstance3D = _ensure_banner_mesh(banner, "Emblem", "box")
	emblem.position = Vector3(0.34, banner_height - 0.44, 0.11)
	var shape: String = AccessibilityPalette.marker_shape(team_id) if team_id > 0 else ""
	if shape.is_empty():
		var emblem_mesh: BoxMesh = _widget_cache.get("banner_emblem_box") as BoxMesh
		if emblem_mesh == null:
			emblem_mesh = BoxMesh.new()
			emblem_mesh.size = Vector3(0.15, 0.15, 0.03)
			_widget_cache["banner_emblem_box"] = emblem_mesh
		emblem.mesh = emblem_mesh
		emblem.scale = Vector3.ONE
		emblem.rotation = Vector3(0.0, 0.0, deg_to_rad(45.0))
		emblem.material_override = gold
	else:
		emblem.mesh = AccessibilityCueKit.get_team_shape_mesh(shape)
		emblem.scale = Vector3.ONE * 0.26
		emblem.rotation = Vector3(PI * 0.5, 0.0, PI * 0.25 if shape == "diamond" else 0.0)
		var contrast: Color = AccessibilityPalette.readable_on(
			team_color,
			Color(0.05, 0.04, 0.02, 1.0),
			Color(1.0, 0.97, 0.88, 1.0)
		)
		emblem.material_override = AccessibilityCueKit.get_cue_material(contrast, 0.2)


## Tier rank bands on the banner cloth: tier I = 0, tier II = 1, tier III = 2
## gold bands below/above the emblem so upgraded buildings read at a glance.
static func _upsert_tier_bands(
	banner: Node3D, banner_height: float, tier_level: int, gold: StandardMaterial3D
) -> void:
	var wanted: int = clampi(tier_level - 1, 0, TIER_BAND_MAX)
	var band_ys: Array[float] = [banner_height - 0.64, banner_height - 0.21]
	for index: int in range(TIER_BAND_MAX):
		var band_name: String = "%s%d" % [TIER_BAND_PREFIX, index]
		var band: MeshInstance3D = banner.get_node_or_null(band_name) as MeshInstance3D
		if index >= wanted:
			if band != null:
				band.visible = false
			continue
		band = _ensure_banner_mesh(banner, band_name, "box")
		var band_mesh: BoxMesh = band.mesh as BoxMesh
		# Bold gold rank chevron sitting proud of the cloth wave so it reads at
		# RTS zoom; tier II shows 1 band, tier III shows 2.
		band_mesh.size = Vector3(0.72, 0.16, 0.09)
		band.position = Vector3(0.40, band_ys[index], 0.16)
		band.rotation = Vector3.ZERO
		band.visible = true
		band.material_override = gold


static func _get_widget_material(kind: String, team_color: Color) -> StandardMaterial3D:
	var key: String = "%s|%s" % [kind, team_color.to_html(true)]
	var cached: StandardMaterial3D = _widget_cache.get(key) as StandardMaterial3D
	if cached != null:
		return cached
	var mat := StandardMaterial3D.new()
	mat.resource_name = "team_%s_%s" % [kind, team_color.to_html(true)]
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if kind == "marker":
		# Soft translucent fill + crisp rim from a radial gradient: the top cap
		# UVs of CylinderMesh map the unit disc onto [0,0.5]x[0.5,1] (centre
		# 0.25/0.75, radius 0.25) at any mesh radius, so one mesh covers both.
		mat.albedo_color = Color(team_color.r, team_color.g, team_color.b, MARKER_ALPHA)
		mat.albedo_texture = get_marker_texture()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	else:
		mat.albedo_color = Color(team_color.r, team_color.g, team_color.b, 0.96)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.emission_enabled = true
		mat.emission = team_color
		mat.emission_energy_multiplier = 0.35
	_widget_cache[key] = mat
	return mat


## Radial alpha ramp shared by every team base marker: faint fill in the middle,
## crisp team-coloured annulus near the rim, soft outer edge.
static func get_marker_texture() -> GradientTexture2D:
	var cached: GradientTexture2D = _widget_cache.get("marker_texture") as GradientTexture2D
	if cached != null:
		return cached
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.42, 0.70, MARKER_RIM_START, 0.87, 0.95, 1.0])
	gradient.colors = PackedColorArray([
		Color(1, 1, 1, MARKER_FILL_ALPHA),
		Color(1, 1, 1, MARKER_FILL_ALPHA + 0.07),
		Color(1, 1, 1, MARKER_FILL_ALPHA * 0.45),
		Color(1, 1, 1, 0.82),
		Color(1, 1, 1, 1.0),
		Color(1, 1, 1, 0.92),
		Color(1, 1, 1, 0.22),
	])
	var texture := GradientTexture2D.new()
	texture.width = 128
	texture.height = 128
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.25, 0.75)
	texture.fill_to = Vector2(0.5, 0.75)
	texture.repeat = GradientTexture2D.REPEAT_NONE
	_widget_cache["marker_texture"] = texture
	return texture


static func _ensure_banner_mesh(banner: Node3D, node_name: String, kind: String) -> MeshInstance3D:
	var instance: MeshInstance3D = banner.get_node_or_null(node_name) as MeshInstance3D
	if instance == null:
		instance = MeshInstance3D.new()
		instance.name = node_name
		banner.add_child(instance)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match kind:
		"cylinder":
			if not (instance.mesh is CylinderMesh):
				instance.mesh = CylinderMesh.new()
				(instance.mesh as CylinderMesh).rings = 0
		"sphere":
			if not (instance.mesh is SphereMesh):
				instance.mesh = SphereMesh.new()
		"box":
			if not (instance.mesh is BoxMesh):
				instance.mesh = BoxMesh.new()
		"cloth":
			if not (instance.mesh is ArrayMesh):
				instance.mesh = _build_cloth_mesh()
	return instance


static func _update_cylinder(instance: MeshInstance3D, top: float, bottom: float, height: float, segments: int) -> void:
	var mesh: CylinderMesh = instance.mesh as CylinderMesh
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 0


## Swallowtail pennant with a gentle wave fold. Vertex colours shade the folds
## while the material albedo stays the pure team colour.
static func _build_cloth_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: float = 0.64
	var bottom: float = 0.02
	var cols: Array = [
		[Vector3(0.04, top, 0.0), Vector3(0.05, 0.34, 0.03), Vector3(0.04, bottom, 0.0), 0.84],
		[Vector3(0.39, top + 0.01, -0.055), Vector3(0.37, 0.35, -0.03), Vector3(0.39, bottom + 0.01, -0.055), 1.0],
		[Vector3(0.78, top - 0.02, 0.03), Vector3(0.55, 0.34, 0.10), Vector3(0.74, bottom + 0.02, 0.03), 0.88],
	]
	for c: int in range(2):
		var a: Array = cols[c]
		var b: Array = cols[c + 1]
		for tri: Array in [
			[a[0], a[1], b[1], a[3], (a[3] + b[3]) * 0.5, b[3]],
			[a[0], b[1], b[0], a[3], (a[3] + b[3]) * 0.5, b[3]],
			[a[1], a[2], b[2], (a[3] + b[3]) * 0.5, a[3] * 0.82, (a[3] + b[3]) * 0.42],
			[a[1], b[2], b[1], (a[3] + b[3]) * 0.5, (a[3] + b[3]) * 0.42, b[3] * 0.82],
		]:
			for i: int in range(3):
				var shade: float = float(tri[3 + i])
				surface.set_color(Color(shade, shade, shade, 1.0))
				surface.add_vertex(tri[i] as Vector3)
	return surface.commit()


static func _get_pole_material() -> StandardMaterial3D:
	var cached: StandardMaterial3D = _widget_cache.get("pole") as StandardMaterial3D
	if cached != null:
		return cached
	var mat := StandardMaterial3D.new()
	mat.resource_name = "team_banner_pole"
	mat.albedo_color = BANNER_WOOD
	mat.roughness = 0.85
	mat.metallic = 0.0
	_widget_cache["pole"] = mat
	return mat


static func _get_gold_material() -> StandardMaterial3D:
	var cached: StandardMaterial3D = _widget_cache.get("banner_gold") as StandardMaterial3D
	if cached != null:
		return cached
	var mat := StandardMaterial3D.new()
	mat.resource_name = "team_banner_gold"
	mat.albedo_color = BANNER_GOLD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = BANNER_GOLD
	mat.emission_energy_multiplier = 0.25
	_widget_cache["banner_gold"] = mat
	return mat
