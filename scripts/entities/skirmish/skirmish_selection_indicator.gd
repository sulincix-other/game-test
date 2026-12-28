class_name SkirmishSelectionIndicator
extends RefCounted
## Small primitive selection ring shared by skirmish runtime entities.
##
## Purely cosmetic: headless tests never read it and gameplay rules never
## depend on it. Entities toggle `visible` through `set_selected()`.
## Off mode keeps the original single gold torus. Colorblind cue modes add a
## non-color shape: friendly selections draw a double ring, enemy selections
## draw a dashed outer ring in the enemy palette color (AccessibilityPalette).

const RING_COLOR: Color = Color("#f2cf63")
const OUTER_RING_NAME: String = "SelectionOuterRing"
const DASH_RING_NAME: String = "SelectionDashRing"
const ENEMY_OUTLINE_NAME: String = "SelectionEnemyOutline"
const ENEMY_OUTLINE_COLOR: Color = Color(0.03, 0.04, 0.055, 0.95)

const META_RADIUS: StringName = &"selection_radius"
const META_THICKNESS: StringName = &"selection_thickness"
const META_FRIENDLY: StringName = &"selection_friendly"
const META_TEAM_ID: StringName = &"selection_team_id"


static func create(
	radius: float, ring_thickness: float = 0.09, friendly: bool = true, team_id: int = 1
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = "SelectionIndicator"
	instance.rotation = Vector3.ZERO
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.set_meta(META_RADIUS, radius)
	instance.set_meta(META_THICKNESS, ring_thickness)
	instance.set_meta(META_FRIENDLY, friendly)
	instance.set_meta(META_TEAM_ID, team_id)
	apply_style(instance, radius, ring_thickness, friendly, team_id, AccessibilityPalette.get_active_mode())
	return instance


## Re-applies ring color/pattern for [param mode] (and team ownership). Safe to
## call repeatedly; reuses cached materials/meshes and only creates the extra
## outer/dashed ring nodes once when a cue mode needs them.
static func apply_style(
	instance: MeshInstance3D,
	radius: float,
	ring_thickness: float,
	friendly: bool = true,
	team_id: int = 1,
	mode: int = -1
) -> void:
	if instance == null:
		return
	var resolved: int = AccessibilityPalette.normalize_mode(AccessibilityPalette.get_active_mode() if mode < 0 else mode)
	instance.set_meta(META_RADIUS, radius)
	instance.set_meta(META_THICKNESS, ring_thickness)
	instance.set_meta(META_FRIENDLY, friendly)
	instance.set_meta(META_TEAM_ID, team_id)
	var cues: bool = AccessibilityPalette.cues_enabled(resolved)
	var color: Color = AccessibilityPalette.selection_color(friendly, resolved)
	var pattern: String = AccessibilityPalette.selection_pattern(friendly, resolved)
	instance.set_meta(&"selection_pattern", pattern)
	var thick: float = ring_thickness if not (cues and not friendly) else maxf(ring_thickness * 0.6, 0.035)
	instance.mesh = _make_torus(radius, thick)
	instance.material_override = AccessibilityCueKit.get_cue_material(color, 0.35)
	instance.position = Vector3(0.0, 0.06, 0.0)

	var outer: MeshInstance3D = instance.get_node_or_null(OUTER_RING_NAME) as MeshInstance3D
	if cues and friendly:
		if outer == null:
			outer = MeshInstance3D.new()
			outer.name = OUTER_RING_NAME
			outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.add_child(outer)
		var outer_thickness: float = maxf(ring_thickness * 0.5, 0.035)
		outer.mesh = _make_torus(radius * 1.2, outer_thickness)
		outer.material_override = AccessibilityCueKit.get_cue_material(color, 0.25)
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
		enemy_outline.mesh = _make_torus(radius + 0.035, maxf(thick * 1.55, 0.055))
		enemy_outline.material_override = AccessibilityCueKit.get_cue_material(ENEMY_OUTLINE_COLOR, 0.0)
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
		dash.material_override = AccessibilityCueKit.get_cue_material(color, 0.3)
		dash.position = Vector3(0.0, -0.003, 0.0)
		dash.rotation = Vector3.ZERO
		dash.scale = Vector3(radius * 1.04, 1.0, radius * 1.04)
		dash.visible = true
	elif dash != null:
		dash.visible = false


## Active material color of the base ring.
static func get_ring_color(instance: MeshInstance3D) -> Color:
	if instance == null:
		return Color(0.0, 0.0, 0.0, 0.0)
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


static func _make_torus(radius: float, ring_thickness: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(radius - ring_thickness, 0.05)
	mesh.outer_radius = radius
	mesh.rings = 24
	mesh.ring_segments = 6
	return mesh
