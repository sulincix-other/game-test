class_name NetworkEntityView
extends Node3D
## Presentation-only 3D view for one mirrored skirmish entity or resource node.
##
## Built from factories/placeholder models + [TeamColorApplier]; shows a
## selection ring, a billboard health/construction bar and construction scale.
## It never simulates gameplay: the presenter feeds it mirrored snapshot fields
## and an interpolated position.

const UNIT_RADIUS: float = 0.45
const HERO_RADIUS: float = 0.6
const BUILDING_MIN_RADIUS: float = 0.7
const BAR_WIDTH_UNIT: float = 0.9
const BAR_WIDTH_HERO: float = 1.1
const BAR_WIDTH_BUILDING: float = 2.2
const BAR_HEIGHT_UNIT: float = 0.11
const BAR_HEIGHT_BUILDING: float = 0.16
## Gap added by _ensure_bar above _model_height(); building _model_height()
## accounts for it so the final anchor matches HealthBarRules (top + 0.9).
const BAR_GAP_UNIT: float = 0.35
const BAR_GAP_BUILDING: float = 0.45
## Highest measured unit/ship top used for a billboard bar (scaled flagship
## mast is ~4.44 m; keeps a safety margin below 5 m without clipping).
const UNIT_BAR_TOP_MAX: float = 4.8
const BAR_BG_COLOR: Color = Color(0.05, 0.06, 0.08, 0.82)
const BAR_ALLY_COLOR: Color = Color(0.42, 0.82, 0.46, 0.95)
const BAR_ENEMY_COLOR: Color = Color(0.88, 0.33, 0.28, 0.95)
const BAR_OWN_COLOR: Color = Color(0.45, 0.86, 0.52, 0.95)
const BAR_CONSTRUCTION_COLOR: Color = Color(0.92, 0.74, 0.36, 0.95)
const CONSTRUCTION_MIN_SCALE: float = 0.32
const RESOURCE_MODEL_KEYS: Dictionary = {
	&"tree": &"resource.tree_pine", &"sapling": &"resource.sapling_pine",
	&"wood": &"resource.wood", &"logs": &"resource.wood",
	&"stone": &"resource.stone", &"gold": &"resource.gold", &"berry": &"resource.berry",
	&"sheep": &"resource.sheep", &"deer": &"resource.deer", &"boar": &"resource.boar",
	&"fish": &"resource.fish",
}

var entity_id: int = 0
var view_kind: StringName = &"unit"
var def_id: StringName = &""
var owner_player_id: int = 0
var resource_kind: StringName = &""
var team_color: Color = Color(0.54, 0.58, 0.62, 1.0)
var pick_radius_px: float = 30.0

var _visual_root: Node3D = null
var _model: Node3D = null
var _selection_ring: MeshInstance3D = null
var _bar_root: Node3D = null
var _bar_fill: MeshInstance3D = null
var _bar_fill_material: StandardMaterial3D = null
var _bar_width: float = BAR_WIDTH_UNIT
var _radius: float = UNIT_RADIUS
var _selected: bool = false
var _built_model_key: StringName = &""
var _yaw: float = 0.0
var _has_facing: bool = false
var _natural_feature: bool = false
var _ditch_water_filled: bool = false


## Builds a view for a mirrored unit/building snapshot entry.
static func create_for_entity(entry: Dictionary, p_team_color: Color, allied: bool, own: bool) -> NetworkEntityView:
	var view := NetworkEntityView.new()
	view._setup_entity(entry, p_team_color, allied, own)
	return view


## Builds a view for a mirrored resource node record.
static func create_for_resource(node: Dictionary, p_owner_color: Color, owned: bool) -> NetworkEntityView:
	var view := NetworkEntityView.new()
	view._setup_resource(node, p_owner_color, owned)
	return view


## True when the entity entry still matches the built model (def id + owner).
func needs_rebuild(entry: Dictionary) -> bool:
	return (
		StringName(String(entry.get("def_id", &""))) != def_id
		or int(entry.get("owner", 0)) != owner_player_id
		or model_key_for_entry(entry) != _built_model_key
	)


## Model key used for an entity entry (heroes resolve through their definition).
static func model_key_for_entry(entry: Dictionary) -> StringName:
	var kind: StringName = StringName(String(entry.get("kind", &"unit")))
	var entry_def_id: StringName = StringName(String(entry.get("def_id", &"")))
	if kind == &"building":
		var building: BuildingDefinition = SkirmishContentRegistry.get_building_definition(entry_def_id)
		if building != null and not String(building.model_key).is_empty():
			return building.model_key
		return entry_def_id
	var unit: UnitDefinition = SkirmishContentRegistry.get_unit_definition(entry_def_id)
	if unit != null and not String(unit.model_key).is_empty():
		return unit.model_key
	var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(entry_def_id)
	if hero != null:
		return SkirmishHeroRules.get_model_key(hero)
	return entry_def_id


## Rebuilds model, tint and bar after an upgrade/conversion changed identity.
func rebuild_for_entity(entry: Dictionary, p_team_color: Color, allied: bool, own: bool) -> void:
	_clear_model()
	_setup_entity_visuals(entry, p_team_color, own)
	_bar_width = BAR_WIDTH_BUILDING if view_kind == &"building" else (
		BAR_WIDTH_HERO if def_id.begins_with("hero.") else BAR_WIDTH_UNIT
	)
	_ensure_bar(allied, own)


## Applies latest mirrored health/construction/state fields.
func apply_visual_state(
	entry: Dictionary, allied: bool, own: bool, ditch_water_filled: bool = false
) -> void:
	_natural_feature = _is_natural_feature_entry(entry)
	_apply_ditch_water_state(entry, ditch_water_filled)
	var construction: float = clampf(float(entry.get("construction", 1.0)), 0.0, 1.0)
	var under_construction: bool = view_kind == &"building" and construction < 0.999
	if _visual_root != null:
		var y_scale: float = 1.0
		if under_construction:
			y_scale = lerpf(CONSTRUCTION_MIN_SCALE, 1.0, construction)
		_visual_root.scale = Vector3(1.0, y_scale, 1.0)
	if _bar_root == null:
		return
	var ratio: float = construction if under_construction else _health_ratio(entry)
	_apply_bar(ratio, allied, own, under_construction)
	_bar_root.visible = (
		not _natural_feature and (under_construction or ratio < 0.999 or _selected)
	)


func set_selected(selected: bool) -> void:
	_selected = false if _natural_feature else selected
	if _selection_ring != null:
		_selection_ring.visible = _selected


func is_selected() -> bool:
	return _selected


## Turns the visual toward a movement heading (smoothed unless [param snap]).
func face_yaw(target_yaw: float, delta: float, snap: bool = false) -> void:
	if _visual_root == null:
		return
	if not _has_facing or snap:
		_yaw = target_yaw
		_has_facing = true
	else:
		var weight: float = 1.0 - exp(-12.0 * maxf(delta, 0.0))
		_yaw = lerp_angle(_yaw, target_yaw, weight)
	_visual_root.rotation.y = _yaw


func has_facing() -> bool:
	return _has_facing


func get_selection_radius() -> float:
	return _radius


func get_model() -> Node3D:
	return _model


## Visual root used by occupancy/behind-building marker measurement.
func get_visual_root() -> Node3D:
	return _visual_root


# --- Setup ---------------------------------------------------------------------

static func _is_natural_feature_entry(entry: Dictionary) -> bool:
	if StringName(String(entry.get("kind", &""))) != &"building":
		return false
	var def_id: StringName = StringName(String(entry.get("def_id", &"")))
	if def_id != &"building.wooden_bridge" and def_id != &"building.ditch":
		return false
	return int(entry.get("owner", 0)) == 0 and float(entry.get("construction", 1.0)) >= 0.999


## Backward-compatible alias (now covers completed neutral ditches too).
static func _is_natural_bridge_entry(entry: Dictionary) -> bool:
	return _is_natural_feature_entry(entry)


func _setup_entity(entry: Dictionary, p_team_color: Color, allied: bool, own: bool) -> void:
	_natural_feature = _is_natural_feature_entry(entry)
	entity_id = int(entry.get("id", 0))
	view_kind = StringName(String(entry.get("kind", &"unit")))
	owner_player_id = int(entry.get("owner", 0))
	team_color = p_team_color
	name = "Entity_%d" % entity_id
	_setup_entity_visuals(entry, p_team_color, own)
	_bar_width = BAR_WIDTH_BUILDING if view_kind == &"building" else (
		BAR_WIDTH_HERO if def_id.begins_with("hero.") else BAR_WIDTH_UNIT
	)
	_ensure_bar(allied, own)
	apply_visual_state(entry, allied, own)


func _setup_entity_visuals(entry: Dictionary, p_team_color: Color, own: bool = true) -> void:
	_natural_feature = _is_natural_feature_entry(entry)
	view_kind = StringName(String(entry.get("kind", &"unit")))
	def_id = StringName(String(entry.get("def_id", &"")))
	owner_player_id = int(entry.get("owner", 0))
	var model_key: StringName = model_key_for_entry(entry)
	_built_model_key = model_key
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)
	_model = _build_model(model_key, view_kind)
	if _model != null:
		if view_kind == &"building":
			StaticModelBatcher.merge_model(
				_model, "network_building|%s|%s" % [String(def_id), String(model_key)]
			)
		_visual_root.add_child(_model)
	var definition: Resource = NetworkMatchMirror.definition_for_entity(entry)
	var is_hero: bool = def_id.begins_with("hero.")
	var building_footprint_radius: float = 0.0
	if view_kind == &"building":
		var footprint := Vector2(2.2, 2.2)
		if definition is BuildingDefinition:
			footprint = (definition as BuildingDefinition).footprint
		building_footprint_radius = maxf(footprint.x, footprint.y) * 0.5
		_radius = maxf(building_footprint_radius, BUILDING_MIN_RADIUS)
	else:
		var unit_role: StringName = &""
		var is_naval: bool = ModelScalePolicy.is_naval_key(model_key)
		if definition is UnitDefinition:
			var unit_definition: UnitDefinition = definition as UnitDefinition
			unit_role = unit_definition.role
			is_naval = unit_definition.is_naval()
		_radius = UnitSelectionRadiusRules.selection_radius_for(
			model_key, unit_role, is_naval, is_hero
		)
	if not _natural_feature:
		TeamColorApplier.apply_to_model(
			_visual_root, p_team_color, _radius + (0.22 if view_kind == &"building" else 0.1),
			view_kind == &"building", 2.8
		)
		if view_kind == &"building":
			_selection_ring = SkirmishSelectionIndicator.create(
				SkirmishSelectionIndicator.building_ring_radius(building_footprint_radius),
				0.12, own, 1, true
			)
		else:
			_selection_ring = SkirmishSelectionIndicator.create(_radius + 0.15, 0.07, own, 1, false)
		add_child(_selection_ring)
		_selection_ring.visible = _selected
	pick_radius_px = 46.0 if view_kind == &"building" else UnitSelectionRadiusRules.mirror_pick_radius_px(
		_radius, 34.0 if is_hero else 28.0
	)


func _apply_ditch_water_state(entry: Dictionary, water_filled: bool) -> void:
	_ditch_water_filled = water_filled if StringName(String(entry.get("def_id", &""))) == &"building.ditch" else false
	if StringName(String(entry.get("def_id", &""))) == &"building.ditch" and _model != null:
		DitchModel.apply_water_state(_model, _ditch_water_filled)


func _setup_resource(node: Dictionary, p_owner_color: Color, owned: bool) -> void:
	view_kind = &"resource"
	resource_kind = StringName(String(node.get("kind", &"")))
	entity_id = int(node.get("id", 0))
	owner_player_id = int(node.get("owner", 0))
	team_color = p_owner_color
	name = "Resource_%d" % entity_id
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)
	var key: StringName = RESOURCE_MODEL_KEYS.get(resource_kind, &"") as StringName
	_model = null
	if key != &"" and PlaceholderModelFactory.is_known_key(key):
		_model = PlaceholderModelFactory.build_model(key)
	if _model == null:
		_model = ResourceNodeFallbackModel.build(resource_kind, &"alive")
	_visual_root.add_child(_model)
	if resource_kind == &"fish":
		_visual_root.position = FishShoalModel.get_submerge_offset()
	# Deterministic yaw/scale/tone parity with local skirmish resource nodes
	# (position-only, quantized to the 0.05 m wire position quantum).
	var resource_stage: StringName = &"standing" if resource_kind == &"tree" else &"intact"
	MapForestVisuals.apply_resource_variation(
		_visual_root, resource_kind, resource_stage,
		Vector3(float(node.get("x", 0.0)), 0.0, float(node.get("z", 0.0)))
	)
	_radius = 0.55
	pick_radius_px = 22.0
	if owned and owner_player_id > 0:
		TeamColorApplier.apply_to_model(_visual_root, p_owner_color, 0.5, false)


func _build_model(model_key: StringName, kind: StringName) -> Node3D:
	if model_key == &"building.wooden_bridge":
		return WoodenBridgeModel.build()
	if PlaceholderModelFactory.is_known_key(model_key):
		var built: Node3D = PlaceholderModelFactory.build_model(model_key)
		if built != null:
			return built
	var fallback := MeshInstance3D.new()
	fallback.name = "FallbackVisual"
	if kind == &"building":
		var box := BoxMesh.new()
		box.size = Vector3(1.8, 2.0, 1.8)
		fallback.mesh = box
		fallback.position = Vector3(0.0, 1.0, 0.0)
	else:
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.32
		capsule.height = 1.3
		fallback.mesh = capsule
		fallback.position = Vector3(0.0, 0.65, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#7d8794")
	fallback.material_override = material
	return fallback


func _clear_model() -> void:
	if _bar_root != null and is_instance_valid(_bar_root):
		_bar_root.queue_free()
	_bar_root = null
	_bar_fill = null
	_bar_fill_material = null
	if _selection_ring != null and is_instance_valid(_selection_ring):
		_selection_ring.queue_free()
	_selection_ring = null
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = null
	_model = null


# --- Health / construction bar -------------------------------------------------

func _ensure_bar(allied: bool, own: bool) -> void:
	if _visual_root == null or _natural_feature:
		return
	var top: float = _model_height(_visual_root)
	_bar_root = Node3D.new()
	_bar_root.name = "HealthBar"
	var bar_gap: float = BAR_GAP_BUILDING if view_kind == &"building" else BAR_GAP_UNIT
	_bar_root.position = Vector3(0.0, top + bar_gap, 0.0)
	add_child(_bar_root)
	var bar_height: float = BAR_HEIGHT_BUILDING if view_kind == &"building" else BAR_HEIGHT_UNIT
	var bg: MeshInstance3D = _make_billboard_quad(Vector2(_bar_width + 0.08, bar_height + 0.07), BAR_BG_COLOR)
	bg.name = "Background"
	_bar_root.add_child(bg)
	_bar_fill_material = _make_bar_material(_fill_color(allied, own, false))
	_bar_fill = _make_billboard_quad(Vector2(_bar_width, bar_height), BAR_BG_COLOR, _bar_fill_material)
	_bar_fill.name = "Fill"
	_bar_root.add_child(_bar_fill)
	_bar_root.visible = false


func _apply_bar(ratio: float, allied: bool, own: bool, under_construction: bool) -> void:
	if _bar_fill == null or _bar_fill_material == null:
		return
	var clamped: float = clampf(ratio, 0.0, 1.0)
	_bar_fill.scale.x = maxf(clamped, 0.001)
	_bar_fill.position.x = -_bar_width * 0.5 * (1.0 - clamped)
	_bar_fill_material.albedo_color = _fill_color(allied, own, under_construction)


func _fill_color(allied: bool, own: bool, under_construction: bool) -> Color:
	if under_construction:
		return BAR_CONSTRUCTION_COLOR
	if own:
		return BAR_OWN_COLOR
	if allied:
		return BAR_ALLY_COLOR
	return BAR_ENEMY_COLOR


func _health_ratio(entry: Dictionary) -> float:
	var max_health: float = float(entry.get("max_health", 0.0))
	if max_health <= 0.0:
		return 0.0
	return clampf(float(entry.get("health", 0.0)) / max_health, 0.0, 1.0)


func _make_bar_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.no_depth_test = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func _make_billboard_quad(size: Vector2, color: Color, material: StandardMaterial3D = null) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = quad
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if material == null:
		var bg_material := _make_bar_material(color)
		bg_material.no_depth_test = false
		instance.material_override = bg_material
	else:
		instance.material_override = material
	return instance


func _model_height(root: Node3D) -> float:
	# Measure only the entity model, not TeamColorApplier decorations
	# (TeamBaseDisc / TeamBanner flagpole) that would otherwise inflate bars
	# on small buildings like the campfire.
	var measure_root: Node3D = (
		_model if _model != null and is_instance_valid(_model) else root
	)
	var boxes: Array[AABB] = []
	_collect_bounds(measure_root, Transform3D.IDENTITY, boxes)
	var top: float = 0.0
	for box: AABB in boxes:
		top = maxf(top, box.end.y)
	if view_kind == &"building":
		# Match WorldHealthBarLayer: measured top + BUILDING_VISUAL_MARGIN,
		# clamped [BUILDING_MIN_ANCHOR_HEIGHT, BUILDING_MAX_ANCHOR_HEIGHT].
		# _ensure_bar adds BAR_GAP_BUILDING afterwards, so subtract it here.
		var extra_margin: float = maxf(
			HealthBarRules.BUILDING_VISUAL_MARGIN - BAR_GAP_BUILDING, 0.0
		)
		return clampf(
			top + extra_margin,
			HealthBarRules.BUILDING_MIN_ANCHOR_HEIGHT - BAR_GAP_BUILDING,
			HealthBarRules.BUILDING_MAX_ANCHOR_HEIGHT - BAR_GAP_BUILDING
		)
	if top <= 0.0:
		return 1.1
	# Units/ships: measured scaled AABB top; raised cap follows capital masts
	# (flagship ~4.44 m) instead of the old 3.2 m ceiling.
	return clampf(top, 1.1, UNIT_BAR_TOP_MAX)


func _collect_bounds(node: Node, parent_xform: Transform3D, boxes: Array[AABB]) -> void:
	if node is Node3D and node != self:
		var node_3d: Node3D = node as Node3D
		var xform: Transform3D = parent_xform
		if node_3d != _visual_root:
			xform = parent_xform * node_3d.transform
		if node_3d is MeshInstance3D:
			var instance: MeshInstance3D = node_3d as MeshInstance3D
			if instance.mesh != null:
				boxes.append(xform * instance.mesh.get_aabb())
		for child: Node in node_3d.get_children():
			_collect_bounds(child, xform, boxes)
		return
	for child: Node in node.get_children():
		_collect_bounds(child, parent_xform, boxes)
