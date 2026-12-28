class_name TerritorySiteModelFactory
extends RefCounted
## Primitive-only low-poly landmark marking a capture area ("Claim Spire"):
## stepped octagonal stone plinth, four-cornered obelisk spire with a glowing
## gem finial, four brazier pillars with flames and hanging team-colored
## banners. Grounded at y = 0, centred, facing +Z, ~3.5 m tall and ~1.45 m
## footprint radius so it fits inside a capture ring. No physics bodies or
## collision shapes are created; the building is decorative and never blocks
## unit access to the capture area.
##
## Team ownership is expressed by tinting the shared banner material and the
## emissive glow (braziers + spire gem). Neutral sites use warm bronze/gold.
## The factory also builds the ground capture ring and the capture-progress
## arc (flat annulus sector) used by [TerritorySiteVisual].

const MODEL_HEIGHT: float = 3.5
const MODEL_RADIUS: float = 1.45
const NEUTRAL_COLOR: Color = Color(0.86, 0.72, 0.42, 1.0)
const NEUTRAL_GLOW: Color = Color(1.0, 0.78, 0.38, 1.0)
const CONTESTED_COLOR: Color = Color(1.0, 0.5, 0.2, 1.0)
const RING_THICKNESS: float = 0.20
const PROGRESS_THICKNESS: float = 0.16
const RING_SEGMENTS: int = 48
const BRAZIER_RADIUS: float = 1.18
const PLINTH_LOWER_RADIUS: float = 1.42
const PLINTH_UPPER_RADIUS: float = 1.06
const SPIRE_BASE_Y: float = 0.46
const SPIRE_HEIGHT: float = 2.5


## Team color for a territory team id (0 / negative = neutral bronze-gold).
static func team_color(team_id: int) -> Color:
	if team_id <= 0:
		return NEUTRAL_COLOR
	return AccessibilityPalette.team_color(team_id)


## Emissive glow paired with [method team_color].
static func team_glow(team_id: int) -> Color:
	if team_id <= 0:
		return NEUTRAL_GLOW
	return AccessibilityPalette.team_color(team_id).lightened(0.35)


## Builds the neutral Claim Spire landmark (Node3D + MeshInstance3D only).
static func build_landmark() -> Node3D:
	var root := Node3D.new()
	root.name = "SiteLandmark"
	var team_material: StandardMaterial3D = _make_dynamic_material(
		"site_team_material", NEUTRAL_COLOR, NEUTRAL_GLOW, 0.85, 0.3
	)
	var glow_material: StandardMaterial3D = _make_dynamic_material(
		"site_glow_material", NEUTRAL_GLOW, NEUTRAL_GLOW, 0.35, 1.8
	)
	root.set_meta("team_material", team_material)
	root.set_meta("glow_material", glow_material)
	root.set_meta("team_color", NEUTRAL_COLOR)
	root.set_meta("glow_color", NEUTRAL_GLOW)
	_add_plinth(root)
	_add_spire(root)
	_add_buttresses(root)
	_add_banner(root, team_material)
	_add_braziers(root, glow_material)
	return root


static func _make_dynamic_material(
	material_name: String, albedo: Color, glow: Color, roughness: float, glow_energy: float
) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = material_name
	material.albedo_color = albedo
	material.roughness = roughness
	material.metallic = 0.05
	material.emission_enabled = true
	material.emission = glow
	material.emission_energy_multiplier = glow_energy
	return material


static func _add_plinth(root: Node3D) -> void:
	var plinth := PlaceholderPalette.group(root, "Plinth")
	PlaceholderPalette.cylinder(
		plinth, &"stone_dark", PLINTH_LOWER_RADIUS, PLINTH_LOWER_RADIUS + 0.06, 0.22,
		Vector3(0.0, 0.11, 0.0), Vector3.ZERO, 8, "PlinthLower"
	)
	PlaceholderPalette.cylinder(
		plinth, &"stone", PLINTH_UPPER_RADIUS, PLINTH_UPPER_RADIUS + 0.08, 0.24,
		Vector3(0.0, 0.34, 0.0), Vector3.ZERO, 8, "PlinthUpper"
	)
	PlaceholderPalette.cylinder(
		plinth, &"stone_light", 0.72, 0.78, 0.07,
		Vector3(0.0, 0.445, 0.0), Vector3.ZERO, 8, "PlinthStep"
	)
	PlaceholderPalette.box(
		plinth, &"gold_dark", Vector3(0.92, 0.05, 0.24),
		Vector3(0.0, 0.05, PLINTH_LOWER_RADIUS - 0.04), Vector3.ZERO, "PlinthInlay"
	)


static func _add_spire(root: Node3D) -> void:
	var spire := PlaceholderPalette.group(root, "Spire")
	PlaceholderPalette.cylinder(
		spire, &"stone_light", 0.16, 0.5, SPIRE_HEIGHT,
		Vector3(0.0, SPIRE_BASE_Y + SPIRE_HEIGHT * 0.5, 0.0), Vector3.ZERO, 4, "SpireShaft"
	)
	PlaceholderPalette.cylinder(
		spire, &"stone", 0.46, 0.52, 0.22,
		Vector3(0.0, SPIRE_BASE_Y + 0.11, 0.0), Vector3.ZERO, 4, "SpireBase"
	)
	PlaceholderPalette.cylinder(
		spire, &"gold_dark", 0.3, 0.36, 0.14,
		Vector3(0.0, SPIRE_BASE_Y + SPIRE_HEIGHT * 0.62, 0.0), Vector3.ZERO, 4, "SpireCollar"
	)
	var gem_mesh := SphereMesh.new()
	gem_mesh.radius = 0.24
	gem_mesh.height = 0.52
	gem_mesh.radial_segments = 4
	gem_mesh.rings = 2
	var gem := MeshInstance3D.new()
	gem.name = "SpireGem"
	gem.mesh = gem_mesh
	gem.material_override = root.get_meta("glow_material") as Material
	gem.position = Vector3(0.0, SPIRE_BASE_Y + SPIRE_HEIGHT + 0.26, 0.0)
	spire.add_child(gem)
	PlaceholderPalette.cylinder(
		spire, &"gold_bright", 0.1, 0.2, 0.12,
		Vector3(0.0, SPIRE_BASE_Y + SPIRE_HEIGHT + 0.02, 0.0), Vector3.ZERO, 4, "SpireFinial"
	)


static func _add_buttresses(root: Node3D) -> void:
	var buttresses := PlaceholderPalette.group(root, "Buttresses")
	for index: int in range(4):
		var angle: float = PI * 0.25 + float(index) * PI * 0.5
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * 0.62
		PlaceholderPalette.box(
			buttresses, &"stone", Vector3(0.22, 0.82, 0.5),
			Vector3(offset.x, SPIRE_BASE_Y + 0.41, offset.z),
			Vector3(0.0, -rad_to_deg(angle) + 90.0, 0.0), "Buttress"
		)


static func _add_banner(root: Node3D, team_material: StandardMaterial3D) -> void:
	var banner := PlaceholderPalette.group(root, "BannerMount")
	PlaceholderPalette.box(
		banner, &"wood_dark", Vector3(1.12, 0.08, 0.08),
		Vector3(0.0, 2.42, 0.46), Vector3.ZERO, "BannerBar"
	)
	PlaceholderPalette.sphere(
		banner, &"gold_bright", 0.08, 0.16,
		Vector3(0.0, 2.42, 0.5), Vector3.ZERO, 5, 2, "BannerBarCap"
	)
	var cloth_mesh := BoxMesh.new()
	cloth_mesh.size = Vector3(0.74, 1.0, 0.05)
	var cloth := MeshInstance3D.new()
	cloth.name = "Banner"
	cloth.mesh = cloth_mesh
	cloth.material_override = team_material
	cloth.position = Vector3(0.0, 1.88, 0.46)
	banner.add_child(cloth)
	var trim_mesh := BoxMesh.new()
	trim_mesh.size = Vector3(0.78, 0.09, 0.065)
	var trim := MeshInstance3D.new()
	trim.name = "BannerTrim"
	trim.mesh = trim_mesh
	trim.material_override = team_material
	trim.position = Vector3(0.0, 2.34, 0.46)
	banner.add_child(trim)
	# Round shield emblem on the front cloth.
	var emblem := PlaceholderPalette.cylinder(
		banner, &"gold_bright", 0.17, 0.17, 0.06,
		Vector3(0.0, 1.9, 0.5), Vector3(90.0, 0.0, 0.0), 8, "BannerEmblem"
	)
	emblem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side: int in range(2):
		var sign_x: float = -1.0 if side == 0 else 1.0
		var node_name: String = "BannerSideLeft" if side == 0 else "BannerSideRight"
		PlaceholderPalette.box(
			banner, &"wood_dark", Vector3(0.06, 0.06, 0.7),
			Vector3(sign_x * 0.5, 1.78, 0.0), Vector3.ZERO, "SideBar"
		)
		var side_mesh := BoxMesh.new()
		side_mesh.size = Vector3(0.04, 0.72, 0.52)
		var side_cloth := MeshInstance3D.new()
		side_cloth.name = node_name
		side_cloth.mesh = side_mesh
		side_cloth.material_override = team_material
		side_cloth.position = Vector3(sign_x * 0.53, 1.38, 0.0)
		banner.add_child(side_cloth)


static func _add_braziers(root: Node3D, glow_material: StandardMaterial3D) -> void:
	var braziers := PlaceholderPalette.group(root, "Braziers")
	for index: int in range(4):
		var angle: float = float(index) * PI * 0.5
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * BRAZIER_RADIUS
		PlaceholderPalette.cylinder(
			braziers, &"stone_light", 0.09, 0.14, 0.86,
			Vector3(offset.x, SPIRE_BASE_Y + 0.43, offset.z), Vector3.ZERO, 6, "BrazierPillar_%d" % index
		)
		PlaceholderPalette.cylinder(
			braziers, &"iron_dark", 0.2, 0.13, 0.14,
			Vector3(offset.x, SPIRE_BASE_Y + 0.93, offset.z), Vector3.ZERO, 6, "BrazierBowl_%d" % index
		)
		var flame_mesh := SphereMesh.new()
		flame_mesh.radius = 0.16
		flame_mesh.height = 0.4
		flame_mesh.radial_segments = 5
		flame_mesh.rings = 2
		var flame := MeshInstance3D.new()
		flame.name = "BrazierFlame_%d" % index
		flame.mesh = flame_mesh
		flame.material_override = glow_material
		flame.position = Vector3(offset.x, SPIRE_BASE_Y + 1.13, offset.z)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		braziers.add_child(flame)


## Tints banners and emissive parts of [param landmark] for a team color/glow.
static func apply_team_tint(landmark: Node3D, color: Color, glow: Color) -> void:
	if landmark == null or not is_instance_valid(landmark):
		return
	var team_material: StandardMaterial3D = landmark.get_meta("team_material", null) as StandardMaterial3D
	if team_material != null:
		team_material.albedo_color = color
		team_material.emission = glow.lerp(color, 0.4)
		team_material.emission_energy_multiplier = 0.32
	var glow_material: StandardMaterial3D = landmark.get_meta("glow_material", null) as StandardMaterial3D
	if glow_material != null:
		glow_material.albedo_color = glow
		glow_material.emission = glow
		glow_material.emission_energy_multiplier = 1.8
	landmark.set_meta("team_color", color)
	landmark.set_meta("glow_color", glow)


## Builds the thin ground ring marking the capture radius.
static func build_capture_ring(radius: float) -> MeshInstance3D:
	var safe_radius: float = maxf(radius, 0.8)
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(safe_radius - RING_THICKNESS, 0.2)
	torus.outer_radius = safe_radius
	torus.rings = RING_SEGMENTS
	torus.ring_segments = 5
	var material := StandardMaterial3D.new()
	material.resource_name = "site_ring_material"
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(NEUTRAL_COLOR.r, NEUTRAL_COLOR.g, NEUTRAL_COLOR.b, 0.9)
	material.emission_enabled = true
	material.emission = NEUTRAL_GLOW
	var ring := MeshInstance3D.new()
	ring.name = "CaptureRing"
	ring.mesh = torus
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.set_meta("ring_material", material)
	return ring


## Applies a team/neutral tint to [param ring] built by [method build_capture_ring].
static func set_ring_color(ring: MeshInstance3D, color: Color, alpha: float = 0.9) -> void:
	if ring == null or not is_instance_valid(ring):
		return
	var material: StandardMaterial3D = ring.get_meta("ring_material", null) as StandardMaterial3D
	if material == null:
		material = ring.material_override as StandardMaterial3D
	if material == null:
		return
	material.albedo_color = Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))
	material.emission = color.lightened(0.25)
	ring.set_meta("ring_color", color)


## Builds the flat capture-progress arc mesh (ImmediateMesh, starts empty).
static func build_progress_ring(radius: float) -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.resource_name = "site_progress_material"
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = NEUTRAL_GLOW
	material.emission_enabled = true
	material.emission = NEUTRAL_GLOW
	var ring := MeshInstance3D.new()
	ring.name = "ProgressRing"
	ring.mesh = mesh
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.set_meta("progress_material", material)
	ring.set_meta("progress_radius", maxf(radius, 0.8))
	ring.set_meta("progress_value", -1.0)
	return ring


## Rebuilds the progress arc to [param progress] (0..1) tinted [param color].
static func update_progress_ring(
	ring: MeshInstance3D, radius: float, progress: float, color: Color
) -> void:
	if ring == null or not is_instance_valid(ring) or not (ring.mesh is ImmediateMesh):
		return
	var clamped: float = clampf(progress, 0.0, 1.0)
	var mesh: ImmediateMesh = ring.mesh as ImmediateMesh
	if absf(clamped - float(ring.get_meta("progress_value", -1.0))) < 0.002:
		return
	ring.set_meta("progress_value", clamped)
	var material: StandardMaterial3D = ring.get_meta("progress_material", null) as StandardMaterial3D
	if material != null:
		material.albedo_color = Color(color.r, color.g, color.b, 0.96)
		material.emission = color
	mesh.clear_surfaces()
	if clamped <= 0.002:
		return
	var safe_radius: float = maxf(radius, 0.8)
	var inner: float = maxf(safe_radius - PROGRESS_THICKNESS, 0.15)
	var outer: float = safe_radius + PROGRESS_THICKNESS * 0.45
	var arc: float = TAU * clamped
	var steps: int = maxi(2, int(ceil(float(RING_SEGMENTS) * clamped)))
	var y: float = 0.045
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
	for step: int in range(steps + 1):
		var angle: float = -PI * 0.5 + arc * float(step) / float(steps)
		var direction := Vector2(cos(angle), sin(angle))
		mesh.surface_add_vertex(Vector3(direction.x * inner, y, direction.y * inner))
		mesh.surface_add_vertex(Vector3(direction.x * outer, y, direction.y * outer))
	mesh.surface_end()
