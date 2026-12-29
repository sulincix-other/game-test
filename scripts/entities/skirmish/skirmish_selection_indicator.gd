class_name SkirmishSelectionIndicator
extends RefCounted
## Small soft-glow selection ring shared by skirmish runtime entities.
##
## Purely cosmetic: headless tests never read it and gameplay rules never
## depend on it. Entities toggle `visible` through `set_selected()`.
## Off mode keeps the single gold torus. Colorblind cue modes add a non-color
## shape: friendly selections draw a double ring, enemy selections draw a
## dashed outer ring in the enemy palette color (AccessibilityPalette).
## All rings use [code]selection_ring.gdshader[/code] (soft feathered rims and
## a gentle TIME-driven pulse) through [AccessibilityCueKit]; the public
## geometry metadata and query helpers stay unchanged.

const RING_COLOR: Color = Color("#f2cf63")
const OUTER_RING_NAME: String = "SelectionOuterRing"
const DASH_RING_NAME: String = "SelectionDashRing"
const ENEMY_OUTLINE_NAME: String = "SelectionEnemyOutline"
const ENEMY_OUTLINE_COLOR: Color = Color(0.03, 0.04, 0.055, 0.95)

const BASE_GLOW_ENERGY: float = 1.5
const ENEMY_GLOW_ENERGY: float = 1.6
const OUTER_GLOW_ENERGY: float = 1.05
const DASH_GLOW_ENERGY: float = 1.2
const OUTLINE_GLOW_ENERGY: float = 0.9
const BASE_SOFTNESS: float = 0.74
const OUTER_SOFTNESS: float = 0.8
const OUTLINE_SOFTNESS: float = 0.55
const DASH_SOFTNESS: float = 0.86
const OUTER_PULSE_PHASE: float = 1.1
const DASH_PULSE_PHASE: float = 1.7
const DASH_BAR_HALF_WIDTH: float = 0.0425
const BASE_TUBE_SCALE: float = 1.25
const BASE_TUBE_MIN: float = 0.075
const OUTER_TUBE_SCALE: float = 1.2
const OUTER_TUBE_MIN: float = 0.06

const META_RADIUS: StringName = &"selection_radius"
const META_THICKNESS: StringName = &"selection_thickness"
const META_FRIENDLY: StringName = &"selection_friendly"
const META_TEAM_ID: StringName = &"selection_team_id"
const META_COLOR: StringName = &"selection_color"
const META_BUILDING_EMPHASIS: StringName = &"selection_building_emphasis"

## Building selection emphasis: exact footprint parity plus a bright second
## footprint outline ring and four ground beacons so a selected building reads
## clearly from RTS camera height and in hero mode.
const BUILDING_RING_MARGIN: float = 0.15
const BUILDING_OUTLINE_EXTRA_RADIUS: float = 0.42
const BUILDING_BASE_TUBE_SCALE: float = 1.65
const BUILDING_BASE_TUBE_MIN: float = 0.115
const BUILDING_OUTLINE_TUBE_SCALE: float = 1.15
const BUILDING_OUTLINE_TUBE_MIN: float = 0.065
const BUILDING_BASE_GLOW_ENERGY: float = 2.2
const BUILDING_ENEMY_GLOW_ENERGY: float = 2.1
const BUILDING_OUTLINE_GLOW_ENERGY: float = 1.65
const BUILDING_BEACON_COUNT: int = 4
const BUILDING_BEACON_HEIGHT: float = 1.25
const BUILDING_BEACON_BASE_RADIUS: float = 0.095
const BUILDING_BEACON_TOP_RADIUS: float = 0.035
const BUILDING_BEACON_GLOW_ENERGY: float = 1.9
const BUILDING_OUTLINE_NAME: String = "SelectionFootprintOutline"
const BUILDING_MARKERS_NAME: String = "SelectionBuildingMarkers"
const BUILDING_BEACON_PREFIX: String = "SelectionBeacon"


static func create(
	radius: float, ring_thickness: float = 0.09, friendly: bool = true, team_id: int = 1,
	building_emphasis: bool = false
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = "SelectionIndicator"
	instance.visible = false
	instance.rotation = Vector3.ZERO
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.set_meta(META_RADIUS, radius)
	instance.set_meta(META_THICKNESS, ring_thickness)
	instance.set_meta(META_FRIENDLY, friendly)
	instance.set_meta(META_TEAM_ID, team_id)
	instance.set_meta(META_BUILDING_EMPHASIS, building_emphasis)
	apply_style(
		instance, radius, ring_thickness, friendly, team_id,
		AccessibilityPalette.get_active_mode(), building_emphasis
	)
	return instance


## Exact selection-ring radius for a building with [param footprint_radius].
static func building_ring_radius(footprint_radius: float) -> float:
	return maxf(footprint_radius, 0.1) + BUILDING_RING_MARGIN


## Friendly selections stay warm gold; enemy building selections use the
## palette enemy color (red team color in normal mode) so they read distinct.
static func building_emphasis_color(friendly: bool, mode: int = -1) -> Color:
	var resolved: int = AccessibilityPalette.normalize_mode(
		AccessibilityPalette.get_active_mode() if mode < 0 else mode
	)
	if friendly:
		return AccessibilityPalette.selection_color(true, resolved)
	if AccessibilityPalette.cues_enabled(resolved):
		return AccessibilityPalette.selection_color(false, resolved)
	return AccessibilityPalette.team_color(2, resolved)


## Pure style/geometry query for building selection emphasis (headless tests).
static func get_building_style(
	footprint_radius: float, friendly: bool = true, mode: int = -1
) -> Dictionary:
	var resolved: int = AccessibilityPalette.normalize_mode(
		AccessibilityPalette.get_active_mode() if mode < 0 else mode
	)
	var ring_radius: float = building_ring_radius(footprint_radius)
	var cues: bool = AccessibilityPalette.cues_enabled(resolved)
	var base_thickness: float = 0.12
	var thick: float = base_thickness if not (cues and not friendly) else maxf(base_thickness * 0.6, 0.045)
	return {
		"footprint_radius": footprint_radius,
		"ring_radius": ring_radius,
		"base_tube": maxf(thick * BUILDING_BASE_TUBE_SCALE, BUILDING_BASE_TUBE_MIN),
		"glow_energy": BUILDING_BASE_GLOW_ENERGY if friendly else BUILDING_ENEMY_GLOW_ENERGY,
		"outline_radius": ring_radius + BUILDING_OUTLINE_EXTRA_RADIUS,
		"outline_tube": maxf(base_thickness * BUILDING_OUTLINE_TUBE_SCALE, BUILDING_OUTLINE_TUBE_MIN),
		"outline_glow_energy": BUILDING_OUTLINE_GLOW_ENERGY,
		"marker_radius": ring_radius + BUILDING_OUTLINE_EXTRA_RADIUS,
		"marker_count": BUILDING_BEACON_COUNT,
		"marker_height": BUILDING_BEACON_HEIGHT,
		"color": building_emphasis_color(friendly, resolved),
		"pattern": AccessibilityPalette.selection_pattern(friendly, resolved),
		"cues": cues,
		"friendly": friendly,
	}


## Ground beacon offsets for a building outline of [param marker_radius].
static func get_building_marker_positions(marker_radius: float) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for index: int in range(BUILDING_BEACON_COUNT):
		var angle: float = PI * 0.25 + TAU * float(index) / float(BUILDING_BEACON_COUNT)
		positions.append(Vector3(cos(angle) * marker_radius, 0.0, sin(angle) * marker_radius))
	return positions


## Re-applies ring color/pattern for [param mode] (and team ownership). Safe to
## call repeatedly; reuses cached materials/meshes and only creates the extra
## outer/dashed ring nodes once when a cue mode needs them.
static func apply_style(
	instance: MeshInstance3D,
	radius: float,
	ring_thickness: float,
	friendly: bool = true,
	team_id: int = 1,
	mode: int = -1,
	building_emphasis: bool = false
) -> void:
	if instance == null:
		return
	var resolved: int = AccessibilityPalette.normalize_mode(AccessibilityPalette.get_active_mode() if mode < 0 else mode)
	var emphasize: bool = building_emphasis or bool(instance.get_meta(META_BUILDING_EMPHASIS, false))
	instance.set_meta(META_RADIUS, radius)
	instance.set_meta(META_THICKNESS, ring_thickness)
	instance.set_meta(META_FRIENDLY, friendly)
	instance.set_meta(META_TEAM_ID, team_id)
	instance.set_meta(META_BUILDING_EMPHASIS, emphasize)
	var cues: bool = AccessibilityPalette.cues_enabled(resolved)
	var color: Color = building_emphasis_color(friendly, resolved) if emphasize else AccessibilityPalette.selection_color(friendly, resolved)
	var pattern: String = AccessibilityPalette.selection_pattern(friendly, resolved)
	instance.set_meta(&"selection_pattern", pattern)
	instance.set_meta(META_COLOR, color)
	var thick: float = ring_thickness if not (cues and not friendly) else maxf(ring_thickness * 0.6, 0.035)
	var tube_scale: float = BUILDING_BASE_TUBE_SCALE if emphasize else BASE_TUBE_SCALE
	var tube_min: float = BUILDING_BASE_TUBE_MIN if emphasize else BASE_TUBE_MIN
	var base_tube: float = maxf(thick * tube_scale, tube_min)
	var glow_energy: float = (
		BUILDING_BASE_GLOW_ENERGY if friendly else BUILDING_ENEMY_GLOW_ENERGY
	) if emphasize else (BASE_GLOW_ENERGY if friendly else ENEMY_GLOW_ENERGY)
	instance.mesh = _make_torus(radius, base_tube)
	instance.material_override = AccessibilityCueKit.get_selection_ring_material(
		color,
		radius - base_tube * 0.5,
		base_tube * 0.5,
		base_tube * 0.5,
		0.0,
		glow_energy,
		1.0,
		BASE_SOFTNESS
	)
	instance.position = Vector3(0.0, 0.06, 0.0)

	var outer: MeshInstance3D = instance.get_node_or_null(OUTER_RING_NAME) as MeshInstance3D
	if cues and friendly:
		if outer == null:
			outer = MeshInstance3D.new()
			outer.name = OUTER_RING_NAME
			outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.add_child(outer)
		var outer_thickness: float = maxf(ring_thickness * 0.5, 0.035)
		var outer_radius: float = radius * 1.2
		var outer_tube: float = maxf(outer_thickness * OUTER_TUBE_SCALE, OUTER_TUBE_MIN)
		outer.mesh = _make_torus(outer_radius, outer_tube)
		outer.material_override = AccessibilityCueKit.get_selection_ring_material(
			color,
			outer_radius - outer_tube * 0.5,
			outer_tube * 0.5,
			outer_tube * 0.5,
			OUTER_PULSE_PHASE,
			OUTER_GLOW_ENERGY,
			0.8,
			OUTER_SOFTNESS
		)
		outer.position = Vector3(0.0, -0.004, 0.0)
		outer.rotation = Vector3.ZERO
		outer.scale = Vector3.ONE
		outer.visible = true
	elif outer != null:
		outer.visible = false

	var enemy_outline: MeshInstance3D = instance.get_node_or_null(ENEMY_OUTLINE_NAME) as MeshInstance3D
	if cues and not friendly:
		if enemy_outline == null:
			enemy_outline = MeshInstance3D.new()
			enemy_outline.name = ENEMY_OUTLINE_NAME
			enemy_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.add_child(enemy_outline)
		var outline_radius: float = radius + 0.035
		var outline_tube: float = maxf(thick * 1.55, 0.055) * 0.5
		enemy_outline.mesh = _make_torus(outline_radius, outline_tube * 2.0)
		enemy_outline.material_override = AccessibilityCueKit.get_selection_ring_material(
			ENEMY_OUTLINE_COLOR,
			outline_radius - outline_tube,
			outline_tube,
			outline_tube,
			0.0,
			OUTLINE_GLOW_ENERGY,
			1.0,
			OUTLINE_SOFTNESS
		)
		enemy_outline.position = Vector3(0.0, -0.006, 0.0)
		enemy_outline.rotation = Vector3.ZERO
		enemy_outline.scale = Vector3.ONE
		enemy_outline.visible = true
	elif enemy_outline != null:
		enemy_outline.visible = false

	var dash: MeshInstance3D = instance.get_node_or_null(DASH_RING_NAME) as MeshInstance3D
	if cues and not friendly:
		if dash == null:
			dash = MeshInstance3D.new()
			dash.name = DASH_RING_NAME
			dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.add_child(dash)
		dash.mesh = AccessibilityCueKit.get_dash_ring_mesh()
		dash.material_override = AccessibilityCueKit.get_selection_ring_material(
			color,
			1.0,
			DASH_BAR_HALF_WIDTH,
			0.5,
			DASH_PULSE_PHASE,
			DASH_GLOW_ENERGY,
			0.92,
			DASH_SOFTNESS
		)
		dash.position = Vector3(0.0, -0.003, 0.0)
		dash.rotation = Vector3.ZERO
		dash.scale = Vector3(radius * 1.04, 1.0, radius * 1.04)
		dash.visible = true
	elif dash != null:
		dash.visible = false

	_apply_building_emphasis(instance, radius, ring_thickness, friendly, cues, color, resolved)


static func _apply_building_emphasis(
	instance: MeshInstance3D,
	radius: float,
	ring_thickness: float,
	friendly: bool,
	cues: bool,
	color: Color,
	resolved: int
) -> void:
	var style: Dictionary = get_building_style(
		maxf(radius - BUILDING_RING_MARGIN, 0.1), friendly, resolved
	) if bool(instance.get_meta(META_BUILDING_EMPHASIS, false)) else {}
	var enabled: bool = not style.is_empty()
	var outline: MeshInstance3D = instance.get_node_or_null(BUILDING_OUTLINE_NAME) as MeshInstance3D
	var markers: Node3D = instance.get_node_or_null(BUILDING_MARKERS_NAME) as Node3D
	if not enabled:
		if outline != null:
			outline.visible = false
		if markers != null:
			markers.visible = false
		return
	if outline == null:
		outline = MeshInstance3D.new()
		outline.name = BUILDING_OUTLINE_NAME
		outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.add_child(outline)
	var outline_radius: float = float(style.get("outline_radius", radius + BUILDING_OUTLINE_EXTRA_RADIUS))
	var outline_tube: float = float(style.get("outline_tube", BUILDING_OUTLINE_TUBE_MIN))
	outline.mesh = _make_torus(outline_radius, outline_tube)
	outline.material_override = AccessibilityCueKit.get_selection_ring_material(
		color, outline_radius - outline_tube * 0.5, outline_tube * 0.5, outline_tube * 0.5,
		0.6, float(style.get("outline_glow_energy", BUILDING_OUTLINE_GLOW_ENERGY)), 0.9, 0.82
	)
	outline.position = Vector3(0.0, -0.002, 0.0)
	outline.rotation = Vector3.ZERO
	outline.scale = Vector3.ONE
	outline.visible = true
	if markers == null:
		markers = Node3D.new()
		markers.name = BUILDING_MARKERS_NAME
		instance.add_child(markers)
	var marker_positions: Array[Vector3] = get_building_marker_positions(
		float(style.get("marker_radius", outline_radius))
	)
	var marker_mesh: Mesh = _make_beacon_mesh(float(style.get("marker_height", BUILDING_BEACON_HEIGHT)))
	var marker_material: Material = AccessibilityCueKit.get_cue_material(color, BUILDING_BEACON_GLOW_ENERGY)
	for index: int in range(marker_positions.size()):
		var beacon: MeshInstance3D = markers.get_node_or_null("%s%d" % [BUILDING_BEACON_PREFIX, index]) as MeshInstance3D
		if beacon == null:
			beacon = MeshInstance3D.new()
			beacon.name = "%s%d" % [BUILDING_BEACON_PREFIX, index]
			beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			markers.add_child(beacon)
		beacon.mesh = marker_mesh
		beacon.material_override = marker_material
		beacon.position = marker_positions[index] + Vector3(0.0, BUILDING_BEACON_HEIGHT * 0.5, 0.0)
		beacon.rotation = Vector3.ZERO
		beacon.scale = Vector3.ONE
		beacon.visible = true
	markers.visible = true


## Active material color of the base ring.
static func get_ring_color(instance: MeshInstance3D) -> Color:
	if instance == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	if instance.has_meta(META_COLOR):
		return instance.get_meta(META_COLOR) as Color
	var shader_mat: ShaderMaterial = instance.material_override as ShaderMaterial
	if shader_mat != null:
		var shader_color: Variant = shader_mat.get_shader_parameter(&"ring_color")
		if shader_color is Color:
			return shader_color as Color
	var mat: StandardMaterial3D = instance.material_override as StandardMaterial3D
	return mat.albedo_color if mat != null else Color(0.0, 0.0, 0.0, 0.0)


## Pattern token currently applied ("solid", "double" or "dashed").
static func get_ring_pattern(instance: MeshInstance3D) -> String:
	if instance == null:
		return "solid"
	return String(instance.get_meta(&"selection_pattern", "solid"))


## True when the outer/dashed cue ring child is visible.
static func has_visible_cue_ring(instance: MeshInstance3D) -> bool:
	if instance == null:
		return false
	for child_name: String in [OUTER_RING_NAME, DASH_RING_NAME]:
		var child: MeshInstance3D = instance.get_node_or_null(child_name) as MeshInstance3D
		if child != null and child.visible:
			return true
	return false


## True when the dark outer contrast ring is active (cue mode enemy selection).
static func has_enemy_contrast_outline(instance: MeshInstance3D) -> bool:
	if instance == null:
		return false
	var outline: MeshInstance3D = instance.get_node_or_null(ENEMY_OUTLINE_NAME) as MeshInstance3D
	return outline != null and outline.visible


## True when this indicator uses the stronger building selection style.
static func has_building_emphasis(instance: MeshInstance3D) -> bool:
	if instance == null:
		return false
	return bool(instance.get_meta(META_BUILDING_EMPHASIS, false))


## True when the visible building emphasis outline + beacons are active.
static func has_visible_building_emphasis(instance: MeshInstance3D) -> bool:
	if instance == null or not instance.visible or not has_building_emphasis(instance):
		return false
	var outline: MeshInstance3D = instance.get_node_or_null(BUILDING_OUTLINE_NAME) as MeshInstance3D
	var markers: Node3D = instance.get_node_or_null(BUILDING_MARKERS_NAME) as Node3D
	if outline == null or not outline.visible or markers == null or not markers.visible:
		return false
	var visible_beacons: int = 0
	for child: Node in markers.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).visible:
			visible_beacons += 1
	return visible_beacons >= BUILDING_BEACON_COUNT


static func _make_beacon_mesh(height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = BUILDING_BEACON_TOP_RADIUS
	mesh.bottom_radius = BUILDING_BEACON_BASE_RADIUS
	mesh.height = maxf(height, 0.2)
	mesh.radial_segments = 6
	mesh.rings = 0
	return mesh


static func _make_torus(radius: float, ring_thickness: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(radius - ring_thickness, 0.05)
	mesh.outer_radius = radius
	mesh.rings = 24
	mesh.ring_segments = 6
	return mesh
