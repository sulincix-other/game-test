class_name ContentGallery
extends Node3D
## Standalone low-poly showroom that showcases every placeholder model built by
## PlaceholderModelFactory (131 exhibits in 5 sections across 10 rows).
## Presentation only: no gameplay logic, no collision, no external assets. Run:
##   godot --path . res://scenes/bootstrap/content_gallery.tscn
##
## Layout is computed at startup from real model bounds and font metrics:
## rows auto-space in depth so each row sits clear of the label band in front
## of it, section headings get their own reserved band above the first row of
## each section, and labels scale with depth to keep a fixed apparent NDC
## height. The whole 131-model poster stays readable and overlap-free at 1600x900.

const SECTION_HEROES := "HEROES"
const SECTION_UNITS := "UNITS"
const SECTION_SHIPS := "SHIPS"
const SECTION_BUILDINGS := "BUILDINGS"
const SECTION_RESOURCES := "RESOURCES"
const SECTION_HEADINGS: Array[String] = [
	SECTION_HEROES, SECTION_UNITS, SECTION_SHIPS, SECTION_BUILDINGS, SECTION_RESOURCES,
]
const SECTION_FRONT := "FRONT"

const HERO_ORDER: Array[StringName] = [
	&"hero.knight", &"hero.ranger", &"hero.rogue", &"hero.commander",
]
const UNIT_ORDER: Array[StringName] = [
	&"unit.worker", &"unit.militia", &"unit.swordsman", &"unit.spearman",
	&"unit.man_at_arms", &"unit.halberdier", &"unit.berserker",
	&"unit.archer", &"unit.crossbowman", &"unit.skirmisher", &"unit.longbowman",
	&"unit.healer", &"unit.banner_bearer",
	&"unit.cavalry", &"unit.scout", &"unit.lancer", &"unit.war_hound",
	&"unit.catapult", &"unit.ballista",
	&"unit.rogue", &"unit.mercenary", &"unit.slinger", &"unit.horse_archer",
	&"unit.pikeman", &"unit.marksman", &"unit.knight", &"unit.royal_guard",
	&"unit.battle_mage", &"unit.alchemist", &"unit.trebuchet",
	&"unit.battering_ram", &"unit.fire_thrower", &"unit.paladin", &"unit.champion",
	&"unit.hunter", &"unit.axeman", &"unit.outrider", &"unit.foot_knight",
	&"unit.templar", &"unit.cataphract", &"unit.monk", &"unit.war_priest",
	&"unit.scorpion", &"unit.bombard", &"unit.assassin", &"unit.archmage",
	&"unit.dragoon", &"unit.legionnaire", &"unit.warlord",
	&"unit.dawnblade", &"unit.luminarch", &"unit.ironbreaker", &"unit.runebreaker",
	&"unit.thornstalker", &"unit.stagrider", &"unit.dune_lancer", &"unit.sandcaller",
	&"unit.priest",
]
const SHIP_ORDER: Array[StringName] = [
	&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship",
	&"unit.fire_ship", &"unit.flagship",
	&"unit.scout_skiff", &"unit.merchant_cog", &"unit.ballista_galley",
	&"unit.turtle_ship", &"unit.bombard_galleon", &"unit.transport_ship",
]
const BUILDING_ORDER: Array[StringName] = [
	&"building.town_center", &"building.resource_camp", &"building.campfire", &"building.house", &"building.healing_shrine", &"building.blacksmith",
	&"building.barracks", &"building.archery_range", &"building.workshop", &"building.stable",
	&"building.watchtower", &"building.guard_tower", &"building.ballista_tower",
	&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall",
	&"building.wooden_gate", &"building.stone_gate", &"building.reinforced_gate", &"building.great_gate",
	&"building.market", &"building.tavern", &"building.siege_foundry", &"building.command_post",
	&"building.university", &"building.grand_bastion", &"building.dock",
	&"building.farm", &"building.field", &"building.mill", &"building.hunting_lodge", &"building.grand_armory",
	&"building.monastery", &"building.bazaar", &"building.great_wall", &"building.shipyard",
	&"building.dawnspire_sanctum", &"building.forgehold", &"building.wardengrove_lodge",
	&"building.caravanserai",
]
const RESOURCE_ORDER: Array[StringName] = [
	&"resource.wood", &"resource.stone", &"resource.gold",
	&"resource.berry", &"resource.sheep", &"resource.deer", &"resource.boar", &"resource.fish",
	&"resource.tree_pine", &"resource.tree_oak", &"resource.tree_birch", &"resource.tree_maple",
	&"resource.stump",
	&"resource.sapling", &"resource.sapling_pine", &"resource.sapling_oak",
	&"resource.sapling_birch", &"resource.sapling_maple",
]
## All 131 exhibit keys in gallery order (heroes, units, ships, buildings, resources).
const GALLERY_ORDER: Array[StringName] = HERO_ORDER + UNIT_ORDER + SHIP_ORDER + BUILDING_ORDER + RESOURCE_ORDER

# Explicit model rows, back to front. Rows are height-banded so tall models sit
# at the back; each row is solved to clear the label band of the row behind it.
const ROW_BUILDINGS_1: Array[StringName] = [
	&"building.grand_bastion", &"building.town_center", &"building.dawnspire_sanctum", &"building.blacksmith", &"building.university",
	&"building.ballista_tower", &"building.command_post", &"building.guard_tower", &"building.monastery", &"building.grand_armory",
]
const ROW_BUILDINGS_2: Array[StringName] = [
	&"building.siege_foundry", &"building.forgehold", &"building.healing_shrine", &"building.watchtower", &"building.workshop",
	&"building.mill", &"building.barracks", &"building.tavern",
]
const ROW_BUILDINGS_3: Array[StringName] = [
	&"building.shipyard", &"building.caravanserai", &"building.stable", &"building.archery_range", &"building.resource_camp",
	&"building.hunting_lodge", &"building.house", &"building.bazaar", &"building.dock",
]
const ROW_BUILDINGS_4: Array[StringName] = [
	&"building.farm", &"building.field", &"building.market", &"building.great_wall", &"building.reinforced_wall",
	&"building.stone_wall", &"building.wardengrove_lodge", &"building.campfire", &"building.wooden_wall",
	&"building.wooden_gate", &"building.stone_gate", &"building.reinforced_gate", &"building.great_gate",
]
const ROW_UNITS_1: Array[StringName] = [
	&"unit.pikeman", &"unit.lancer", &"unit.dune_lancer", &"unit.cataphract", &"unit.paladin", &"unit.knight",
	&"unit.trebuchet", &"unit.banner_bearer", &"unit.warlord", &"unit.dragoon",
	&"unit.battering_ram", &"unit.catapult", &"unit.cavalry", &"unit.spearman",
	&"unit.outrider", &"unit.halberdier", &"unit.archmage", &"unit.stagrider", &"unit.templar",
	&"unit.priest",
]
const ROW_UNITS_2: Array[StringName] = [
	&"unit.horse_archer", &"unit.bombard", &"unit.ballista", &"unit.sandcaller", &"unit.runebreaker",
	&"unit.battle_mage", &"unit.champion", &"unit.scout", &"unit.foot_knight", &"unit.scorpion",
	&"unit.militia", &"unit.man_at_arms", &"unit.luminarch", &"unit.royal_guard", &"unit.mercenary",
	&"unit.axeman", &"unit.healer", &"unit.marksman", &"unit.legionnaire",
]
const ROW_UNITS_3: Array[StringName] = [
	&"unit.dawnblade", &"unit.war_priest", &"unit.ironbreaker", &"unit.berserker", &"unit.longbowman",
	&"unit.thornstalker", &"unit.swordsman", &"unit.crossbowman", &"unit.monk", &"unit.archer",
	&"unit.assassin", &"unit.hunter", &"unit.rogue", &"unit.fire_thrower", &"unit.skirmisher",
	&"unit.alchemist", &"unit.worker", &"unit.slinger", &"unit.war_hound",
]
const ROW_SHIPS_BY_HEIGHT: Array[StringName] = [
	&"unit.fishing_boat", &"unit.fire_ship", &"unit.ram_ship", &"unit.war_galley", &"unit.flagship",
]
## Ship expansion row (second ships row, height-sorted): five new hulls.
const ROW_SHIPS_EXPANSION: Array[StringName] = [
	&"unit.scout_skiff", &"unit.transport_ship", &"unit.turtle_ship", &"unit.ballista_galley", &"unit.merchant_cog", &"unit.bombard_galleon",
]
const ROW_FRONT: Array[StringName] = HERO_ORDER + RESOURCE_ORDER

const ALL_ROWS: Array = [
	[ROW_BUILDINGS_1, SECTION_BUILDINGS, 0.78],
	[ROW_BUILDINGS_2, SECTION_BUILDINGS, 0.76],
	[ROW_BUILDINGS_3, SECTION_BUILDINGS, 0.74],
	[ROW_BUILDINGS_4, SECTION_BUILDINGS, 0.72],
	[ROW_UNITS_1, SECTION_UNITS, 0.88],
	[ROW_UNITS_2, SECTION_UNITS, 0.88],
	[ROW_UNITS_3, SECTION_UNITS, 0.88],
	[ROW_SHIPS_BY_HEIGHT, SECTION_SHIPS, 0.64],
	[ROW_SHIPS_EXPANSION, SECTION_SHIPS, 0.64],
	[ROW_FRONT, SECTION_FRONT, 0.88, 0.027],
]
## Headings are rendered in a reserved band directly above the first row of
## each section, centred over their own model group (row index -> [section, start, end]).
const ROW_HEADINGS: Dictionary = {
	0: [[SECTION_BUILDINGS, 0, 10]],
	4: [[SECTION_UNITS, 0, 19]],
	7: [[SECTION_SHIPS, 0, 5]],
	9: [[SECTION_HEROES, 0, 4], [SECTION_RESOURCES, 4, 22]],
}
const ROW_BACK_Z := -16.0
const MODEL_BASE_Y := 0.06
const LABEL_Y := 0.15
const NAME_LABEL_NDC_H := 0.035
const HEADING_NDC_H := 0.044
const HEADING_BAND_GAP := 0.016
const LABEL_FONT_SIZE := 64
const HEADING_FONT_SIZE := 96
const LABEL_FRONT_GAP := 0.75
const LABEL_COL_GAP_NDC := 0.030
const MODEL_X_GAP := 0.55
const ROW_NDC_MARGIN := 0.012
const ROW_NDC_TOP_LIMIT := 0.750
const HEADING_EDGE_NDC := 0.930
## Front-row floor for the auto-fit pass. When tall/large models push the
## nearest row past the bottom of the frame, the vertical FOV widens (layout
## re-solves against the new NDC scale) until the front labels clear this line.
const FRONT_NDC_SAFE_BOTTOM := -0.930
const FIT_ITERATIONS := 12
const FIT_MAX_HALF_TAN := 0.95

const CAMERA_PITCH_DEG := 58.0
const CAMERA_DISTANCE := 110.0
const CAMERA_TARGET := Vector3(0.0, 38.0, 61.0)
const CAMERA_FOV := 44.0
const ASPECT := 16.0 / 9.0

const LABEL_COLOR := Color("#f5ecd6")
const HEADING_COLOR := Color("#ffd77a")
const LABEL_OUTLINE_COLOR := Color("#10161d")

const FLOOR_COLORS: Dictionary = {
	&"floor": Color("#2f3a45"),
	&"floor_dark": Color("#232c35"),
	&"mat_buildings": Color("#44515e"),
	&"mat_units": Color("#3d4a55"),
	&"mat_ships": Color("#33546a"),
	&"mat_heroes": Color("#43566b"),
	&"mat_resources": Color("#3f5350"),
	&"trim_gold": Color("#d8b45a"),
}

var _models: Dictionary = {}
var _exhibits: Dictionary = {}
var _name_labels: Dictionary = {}
var _headings: Dictionary = {}
var _heading_specs: Dictionary = {}
var _floor_materials: Dictionary = {}
var _stage: Node3D
var _layout_rows: Array = []
var _bounds: Dictionary = {}
var _cam_sin: float = 0.0
var _cam_cos: float = 1.0
var _half_tan: float = 0.4
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_cam_sin = sin(deg_to_rad(CAMERA_PITCH_DEG))
	_cam_cos = cos(deg_to_rad(CAMERA_PITCH_DEG))
	_half_tan = tan(deg_to_rad(CAMERA_FOV * 0.5))
	_configure_environment_and_lights()
	_stage = get_node_or_null("Stage") as Node3D
	if _stage == null:
		_stage = Node3D.new()
		_stage.name = "Stage"
		add_child(_stage)
	_build_models()
	_fit_layout_to_frame()
	_configure_camera()
	_build_floor()
	_build_exhibits()


## Returns the generated model root for a key, or null when unknown.
func get_model(key: StringName) -> Node3D:
	return _models.get(key) as Node3D


## Returns the wrapper Node3D for a key (holds the model, its label and metadata).
func get_exhibit(key: StringName) -> Node3D:
	return _exhibits.get(key) as Node3D


## Returns the Label3D name tag for a key, or null when unknown.
func get_name_label(key: StringName) -> Label3D:
	return _name_labels.get(key) as Label3D


## Returns the Label3D section heading for "HEROES", "UNITS", "SHIPS", "BUILDINGS" or "RESOURCES".
func get_heading(section: String) -> Label3D:
	return _headings.get(section) as Label3D


func get_exhibit_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for key: StringName in _exhibits.keys():
		keys.append(key)
	return keys


## Returns the computed layout rows (diagnostics only).
func get_layout_rows() -> Array:
	return _layout_rows


# --- Environment, lighting, camera -----------------------------------------

func _configure_environment_and_lights() -> void:
	var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env == null:
		world_env = WorldEnvironment.new()
		world_env.name = "WorldEnvironment"
		add_child(world_env)
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#22344c")
	sky_material.sky_horizon_color = Color("#8fa8bd")
	sky_material.sky_curve = 0.12
	sky_material.ground_bottom_color = Color("#1b232c")
	sky_material.ground_horizon_color = Color("#6c8498")
	sky_material.sun_angle_max = 10.0
	sky_material.sun_curve = 0.1
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_color = Color("#aebccb")
	environment.ambient_light_sky_contribution = 0.8
	environment.ambient_light_energy = 0.95
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	world_env.environment = environment

	var key_light: DirectionalLight3D = get_node_or_null("KeyLight") as DirectionalLight3D
	if key_light == null:
		key_light = DirectionalLight3D.new()
		key_light.name = "KeyLight"
		add_child(key_light)
	key_light.rotation_degrees = Vector3(-52.0, -30.0, 0.0)
	key_light.light_color = Color("#fff1dc")
	key_light.light_energy = 1.35
	key_light.shadow_enabled = true
	key_light.shadow_bias = 0.04
	key_light.directional_shadow_max_distance = 130.0

	var fill_light: DirectionalLight3D = get_node_or_null("FillLight") as DirectionalLight3D
	if fill_light == null:
		fill_light = DirectionalLight3D.new()
		fill_light.name = "FillLight"
		add_child(fill_light)
	fill_light.rotation_degrees = Vector3(-34.0, 42.0, 0.0)
	fill_light.light_color = Color("#bcd2ea")
	fill_light.light_energy = 0.42
	fill_light.shadow_enabled = false


func _configure_camera() -> void:
	var camera: Camera3D = get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		add_child(camera)
	camera.fov = rad_to_deg(atan(_half_tan) * 2.0)
	camera.near = 0.2
	camera.far = 200.0
	var cam_pos: Vector3 = CAMERA_TARGET + Vector3(0.0, _cam_sin, _cam_cos) * CAMERA_DISTANCE
	camera.look_at_from_position(cam_pos, CAMERA_TARGET, Vector3.UP)
	camera.current = true


# --- Camera math (content gallery projection) -------------------------------

func _depth_at(y: float, z: float) -> float:
	return CAMERA_DISTANCE - (y - CAMERA_TARGET.y) * _cam_sin - (z - CAMERA_TARGET.z) * _cam_cos


func _ndc_at(pos: Vector3) -> Vector2:
	var depth: float = _depth_at(pos.y, pos.z)
	var local_y: float = (pos.y - CAMERA_TARGET.y) * _cam_cos - (pos.z - CAMERA_TARGET.z) * _cam_sin
	return Vector2(pos.x / (depth * _half_tan * ASPECT), local_y / (depth * _half_tan))


func _world_per_ndc(y: float, z: float) -> float:
	return _depth_at(y, z) * _half_tan * ASPECT


## Exact inverse of [_ndc_at]().y for world height at depth [param z]. The old
## fixed-point walk stalled on far rows (z near the horizon plane) and dropped
## section headings into the models in front of them.
func _world_y_for_ndc(ndc_y: float, z: float) -> float:
	var n: float = ndc_y * _half_tan
	var b: float = z - CAMERA_TARGET.z
	var numerator: float = n * CAMERA_DISTANCE - n * b * _cam_cos + b * _cam_sin
	var denominator: float = _cam_cos + n * _cam_sin
	if absf(denominator) < 0.0001:
		return CAMERA_TARGET.y
	return CAMERA_TARGET.y + numerator / denominator


func _text_px(text: String, font_size: int) -> Vector2:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)


# --- Model bounds & auto layout ---------------------------------------------

func _build_models() -> void:
	for key: StringName in GALLERY_ORDER:
		var model: Node3D = PlaceholderModelFactory.build_model(key)
		if model == null:
			continue
		_models[key] = model
		_bounds[key] = _local_aabb(model)


func _local_aabb(root: Node3D) -> AABB:
	var boxes: Array[AABB] = []
	_collect_boxes(root, Transform3D.IDENTITY, boxes)
	var result := AABB()
	for index: int in range(boxes.size()):
		result = boxes[index] if index == 0 else result.merge(boxes[index])
	return result


func _collect_boxes(node: Node3D, parent_xform: Transform3D, boxes: Array[AABB]) -> void:
	var current: Transform3D = parent_xform * node.transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		boxes.append(current * (node as MeshInstance3D).mesh.get_aabb())
	for child: Node in node.get_children():
		if child is Node3D:
			_collect_boxes(child as Node3D, current, boxes)


func _row_corner_ndc_min_max(keys: Array, model_z: float, x: float = 0.0) -> Vector2:
	var min_y: float = 99.0
	var max_y: float = -99.0
	for key: StringName in keys:
		var b: AABB = _bounds[key]
		for corner_index: int in range(8):
			var corner: Vector3 = b.get_endpoint(corner_index) + Vector3(x, MODEL_BASE_Y, model_z)
			var ndc_y: float = _ndc_at(corner).y
			min_y = minf(min_y, ndc_y)
			max_y = maxf(max_y, ndc_y)
	return Vector2(min_y, max_y)


## Re-solves the row ladder at widening vertical FOV until the nearest row
## (models + its label band) stays above [constant FRONT_NDC_SAFE_BOTTOM].
## Model proportions change over time (e.g. taller AoE2-scale trees), so the
## poster zooms out instead of clipping the front row off the 1600x900 frame.
func _fit_layout_to_frame() -> void:
	for _iteration: int in range(FIT_ITERATIONS):
		_layout_rows.clear()
		_heading_specs.clear()
		_layout_all()
		var bottom: float = _layout_bottom_ndc()
		if bottom >= FRONT_NDC_SAFE_BOTTOM:
			return
		var top: float = _layout_top_ndc()
		var span: float = maxf(top - bottom, 0.01)
		var available: float = maxf(top - FRONT_NDC_SAFE_BOTTOM, 0.01)
		var factor: float = clampf(span / available, 1.01, 1.3)
		_half_tan = minf(_half_tan * factor, FIT_MAX_HALF_TAN)


func _layout_bottom_ndc() -> float:
	var bottom: float = 99.0
	for row: Dictionary in _layout_rows:
		var keys: Array = row["keys"] as Array
		var model_bottom: float = _row_corner_ndc_min_max(keys, float(row["z"])).x
		var label_center: float = _ndc_at(Vector3(0.0, LABEL_Y, float(row["label_z"]))).y
		var row_label_h: float = float(row.get("ndc_h", NAME_LABEL_NDC_H))
		bottom = minf(bottom, minf(model_bottom, label_center - row_label_h * 0.5))
	return bottom


func _layout_top_ndc() -> float:
	var top: float = -99.0
	for row: Dictionary in _layout_rows:
		var keys: Array = row["keys"] as Array
		top = maxf(top, _row_corner_ndc_min_max(keys, float(row["z"])).y)
	for heading: Dictionary in _heading_specs.values():
		var center: Vector2 = _ndc_at(heading["pos"] as Vector3)
		top = maxf(top, center.y + HEADING_NDC_H * 0.5)
	return top


func _layout_all() -> void:
	var prev_label_bottom: float = 99.0
	var has_prev: bool = false
	var z_cursor: float = ROW_BACK_Z
	for row_index: int in range(ALL_ROWS.size()):
		var row_def: Array = ALL_ROWS[row_index]
		var keys: Array = row_def[0]
		var target_half_ndc: float = float(row_def[2])
		var row_label_h: float = float(row_def[3]) if row_def.size() > 3 else NAME_LABEL_NDC_H
		var heading_specs: Array = ROW_HEADINGS.get(row_index, [])
		var heading_reserve: float = 0.0
		if not heading_specs.is_empty():
			heading_reserve = HEADING_NDC_H + HEADING_BAND_GAP
		var allowed_top: float = ROW_NDC_TOP_LIMIT - heading_reserve
		if has_prev:
			allowed_top = minf(allowed_top, prev_label_bottom - ROW_NDC_MARGIN - heading_reserve)
		var row_z: float = _solve_row_z(keys, allowed_top, z_cursor)
		var label_z: float = _solve_label_z(keys, row_z, row_label_h)
		var xs: Array = _layout_row_xs(keys, label_z, row_label_h, target_half_ndc)
		var extents: Array = _row_world_extents(keys, xs, row_z)
		var row := {
			"keys": keys, "section": String(row_def[1]), "z": row_z,
			"label_z": label_z, "ndc_h": row_label_h, "xs": xs,
			"min_x": float(extents[0]), "max_x": float(extents[1]),
			"min_z": float(extents[2]), "max_z": float(extents[3]),
		}
		_layout_rows.append(row)
		if not heading_specs.is_empty():
			_place_row_headings(row, heading_specs)
		var label_ndc: Vector2 = _ndc_at(Vector3(0.0, LABEL_Y, label_z))
		prev_label_bottom = label_ndc.y - row_label_h * 0.5
		has_prev = true
		z_cursor = row_z + 2.0


func _solve_row_z(keys: Array, allowed_top: float, start_z: float) -> float:
	var z: float = start_z
	for _step: int in range(600):
		if _row_corner_ndc_min_max(keys, z).y <= allowed_top:
			return z
		z += 0.1
	return z


func _place_row_headings(row: Dictionary, heading_specs: Array) -> void:
	var keys: Array = row["keys"]
	var xs: Array = row["xs"]
	var label_z: float = float(row["label_z"])
	var top_ndc: float = _row_corner_ndc_min_max(keys, float(row["z"])).y
	var heading_center_ndc_y: float = top_ndc + HEADING_BAND_GAP + HEADING_NDC_H * 0.5
	var heading_y: float = _world_y_for_ndc(heading_center_ndc_y, label_z)
	var world_scale: float = _world_per_ndc(heading_y, label_z)
	for spec: Array in heading_specs:
		var section: String = String(spec[0])
		var start_i: int = int(spec[1])
		var end_i: int = int(spec[2])
		var px: Vector2 = _text_px(section, HEADING_FONT_SIZE)
		var half_w_ndc: float = HEADING_NDC_H * px.x / (px.y * ASPECT) * 0.5
		var min_x: float = 99.0
		var max_x: float = -99.0
		for index: int in range(start_i, end_i):
			var b: AABB = _bounds[keys[index]]
			var x: float = float(xs[index])
			min_x = minf(min_x, x + b.position.x)
			max_x = maxf(max_x, x + b.end.x)
		var center_world_x: float = (min_x + max_x) * 0.5
		var center_ndc_x: float = center_world_x / maxf(world_scale, 0.1)
		var limit: float = HEADING_EDGE_NDC - half_w_ndc
		center_ndc_x = clampf(center_ndc_x, -limit, limit)
		var pixel_size: float = HEADING_NDC_H * _depth_at(heading_y, label_z) * _half_tan / px.y
		_heading_specs[section] = {
			"pos": Vector3(center_ndc_x * world_scale, heading_y, label_z),
			"pixel_size": pixel_size,
		}


func _solve_label_z(keys: Array, model_z: float, label_ndc_h: float = NAME_LABEL_NDC_H) -> float:
	var min_model_ndc_y: float = _row_corner_ndc_min_max(keys, model_z).x
	var z: float = model_z + 0.2
	for _step: int in range(240):
		var top_ndc: float = _ndc_at(Vector3(0.0, LABEL_Y, z)).y + label_ndc_h * 0.5
		if top_ndc <= min_model_ndc_y - ROW_NDC_MARGIN:
			var max_front: float = -99.0
			for key: StringName in keys:
				var key_bounds: AABB = _bounds[key]
				max_front = maxf(max_front, key_bounds.end.z)
			if z >= model_z + max_front + LABEL_FRONT_GAP:
				return z
		z += 0.1
	return z


func _layout_row_xs(keys: Array, label_z: float, ndc_h: float, target_half_ndc: float) -> Array:
	var world_per_ndc: float = _world_per_ndc(LABEL_Y, label_z)
	var xs: Array = []
	var ndc_ws: Array = []
	for key: StringName in keys:
		var px: Vector2 = _text_px(PlaceholderModelFactory.get_display_name(key), LABEL_FONT_SIZE)
		ndc_ws.append(ndc_h * px.x / (px.y * ASPECT))
	var cursor_x: float = 0.0
	for index: int in range(keys.size()):
		if index == 0:
			xs.append(0.0)
			continue
		var prev_key: StringName = keys[index - 1]
		var key: StringName = keys[index]
		var prev_b: AABB = _bounds[prev_key]
		var b: AABB = _bounds[key]
		var label_need: float = (float(ndc_ws[index - 1]) + float(ndc_ws[index])) * 0.5 * world_per_ndc + LABEL_COL_GAP_NDC * world_per_ndc
		var model_need: float = prev_b.end.x - b.position.x + MODEL_X_GAP
		cursor_x += maxf(label_need, model_need)
		xs.append(cursor_x)
	var min_extent: float = 0.0
	var max_extent: float = 0.0
	var first: bool = true
	for index: int in range(keys.size()):
		var key: StringName = keys[index]
		var b: AABB = _bounds[key]
		var x: float = float(xs[index])
		var label_half: float = float(ndc_ws[index]) * 0.5 * world_per_ndc
		var lo: float = minf(x + b.position.x, x - label_half)
		var hi: float = maxf(x + b.end.x, x + label_half)
		if first:
			min_extent = lo
			max_extent = hi
			first = false
		else:
			min_extent = minf(min_extent, lo)
			max_extent = maxf(max_extent, hi)
	var half_extent: float = (max_extent - min_extent) * 0.5
	var stretch: float = clampf(target_half_ndc * world_per_ndc / maxf(half_extent, 0.1), 1.0, 4.0)
	var shift: float = -(min_extent + max_extent) * 0.5
	for index: int in range(xs.size()):
		xs[index] = (float(xs[index]) + shift) * stretch
	return xs


func _row_world_extents(keys: Array, xs: Array, model_z: float) -> Array:
	var min_x: float = 99.0
	var max_x: float = -99.0
	var min_z: float = 99.0
	var max_z: float = -99.0
	for index: int in range(keys.size()):
		var b: AABB = _bounds[keys[index]]
		var x: float = float(xs[index])
		min_x = minf(min_x, x + b.position.x)
		max_x = maxf(max_x, x + b.end.x)
		min_z = minf(min_z, model_z + b.position.z)
		max_z = maxf(max_z, model_z + b.end.z)
	return [min_x, max_x, min_z, max_z]


# --- Showroom floor ---------------------------------------------------------

func _floor_material(id: StringName) -> StandardMaterial3D:
	var cached: StandardMaterial3D = _floor_materials.get(id)
	if cached != null:
		return cached
	var mat := StandardMaterial3D.new()
	mat.resource_name = "gallery_%s" % String(id)
	mat.albedo_color = FLOOR_COLORS.get(id, Color("#3a4652"))
	mat.roughness = 0.9
	mat.metallic = 0.0
	if id == &"trim_gold":
		mat.metallic = 0.45
		mat.roughness = 0.45
	_floor_materials[id] = mat
	return mat


func _floor_box(id: StringName, size: Vector3, pos: Vector3, node_name: String) -> MeshInstance3D:
	var instance := PlaceholderPalette.box(_stage, &"stone", size, pos, Vector3.ZERO, node_name)
	instance.material_override = _floor_material(id)
	return instance


func _build_floor() -> void:
	var x_min: float = 0.0
	var x_max: float = 0.0
	var z_min: float = 0.0
	var z_max: float = 0.0
	var first: bool = true
	for row: Dictionary in _layout_rows:
		var label_z: float = float(row["label_z"])
		var lo_x: float = minf(float(row["min_x"]), -_row_label_half_ndc(row) * _world_per_ndc(LABEL_Y, label_z))
		var hi_x: float = maxf(float(row["max_x"]), _row_label_half_ndc(row) * _world_per_ndc(LABEL_Y, label_z))
		if first:
			x_min = lo_x
			x_max = hi_x
			z_min = float(row["min_z"])
			z_max = label_z
			first = false
		else:
			x_min = minf(x_min, lo_x)
			x_max = maxf(x_max, hi_x)
			z_min = minf(z_min, float(row["min_z"]))
			z_max = maxf(z_max, label_z)
	var half_w: float = maxf(-x_min, x_max) + 3.2
	var back_z: float = minf(z_min, float(_layout_rows[0]["min_z"])) - 2.2
	var front_z: float = z_max + 2.0
	var depth: float = front_z - back_z
	var center_z: float = (front_z + back_z) * 0.5
	_floor_box(&"floor", Vector3(half_w * 2.0, 0.3, depth), Vector3(0.0, -0.15, center_z), "Floor")
	_floor_box(&"floor_dark", Vector3(half_w * 2.0 + 0.2, 0.72, 0.5), Vector3(0.0, 0.36, back_z + 0.25), "BackSkirting")
	_floor_box(&"trim_gold", Vector3(half_w * 2.0 + 0.2, 0.07, 0.58), Vector3(0.0, 0.75, back_z + 0.25), "BackSkirtingTrim")
	for row_index: int in range(_layout_rows.size()):
		var row: Dictionary = _layout_rows[row_index]
		var suffix: String = "%s%d" % [String(row["section"]).capitalize(), row_index + 1]
		if int(row_index) == _layout_rows.size() - 1:
			_add_sub_slabs(row, [
				[0, 4, &"mat_heroes", "Heroes", "HeroesRow"],
				[4, 22, &"mat_resources", "Resources", "ResourcesRow"],
			])
		else:
			var mat_id: StringName = &"mat_ships" if String(row["section"]) == SECTION_SHIPS else (&"mat_buildings" if String(row["section"]) == SECTION_BUILDINGS else &"mat_units")
			_add_sub_slabs(row, [[0, (row["keys"] as Array).size(), mat_id, suffix, "Platform%s" % suffix]])


func _add_sub_slabs(row: Dictionary, groups: Array) -> void:
	var keys: Array = row["keys"]
	var xs: Array = row["xs"]
	var z: float = float(row["z"])
	for group: Array in groups:
		var start_i: int = int(group[0])
		var end_i: int = int(group[1])
		var slab_min_x: float = 99.0
		var slab_max_x: float = -99.0
		var slab_min_z: float = 99.0
		var slab_max_z: float = -99.0
		for index: int in range(start_i, end_i):
			var b: AABB = _bounds[keys[index]]
			var x: float = float(xs[index])
			slab_min_x = minf(slab_min_x, x + b.position.x)
			slab_max_x = maxf(slab_max_x, x + b.end.x)
			slab_min_z = minf(slab_min_z, z + b.position.z)
			slab_max_z = maxf(slab_max_z, z + b.end.z)
		var pad: float = 0.65
		var width: float = slab_max_x - slab_min_x + pad * 2.0
		var depth: float = slab_max_z - slab_min_z + pad * 2.0
		var cx: float = (slab_min_x + slab_max_x) * 0.5
		var cz: float = (slab_min_z + slab_max_z) * 0.5
		_floor_box(group[2] as StringName, Vector3(width, 0.12, depth), Vector3(cx, MODEL_BASE_Y - 0.06, cz), String(group[4]))
		var front_edge: float = cz + depth * 0.5 - 0.06
		_floor_box(&"trim_gold", Vector3(width - 0.2, 0.045, 0.12), Vector3(cx, MODEL_BASE_Y + 0.012, front_edge), "Trim%s" % String(group[3]))


func _row_label_half_ndc(row: Dictionary) -> float:
	var keys: Array = row["keys"]
	var ndc_h: float = float(row["ndc_h"])
	var total: float = 0.0
	var gap_ndc: float = LABEL_COL_GAP_NDC
	for index: int in range(keys.size()):
		var px: Vector2 = _text_px(PlaceholderModelFactory.get_display_name(keys[index]), LABEL_FONT_SIZE)
		total += ndc_h * px.x / (px.y * ASPECT)
		if index > 0:
			total += gap_ndc
	return total * 0.5


# --- Exhibits ---------------------------------------------------------------

func _build_exhibits() -> void:
	var section_roots: Dictionary = {}
	for section: String in SECTION_HEADINGS:
		section_roots[section] = _make_section_root("Section%s" % section.capitalize(), section)
	for row: Dictionary in _layout_rows:
		var keys: Array = row["keys"]
		var xs: Array = row["xs"]
		var z: float = float(row["z"])
		var label_z: float = float(row["label_z"])
		var depth: float = _depth_at(LABEL_Y, label_z)
		for index: int in range(keys.size()):
			var key: StringName = keys[index]
			if not _models.has(key):
				continue
			var key_text: String = PlaceholderModelFactory.get_display_name(key)
			var px: Vector2 = _text_px(key_text, LABEL_FONT_SIZE)
			var pixel_size: float = float(row["ndc_h"]) * depth * _half_tan / px.y
			_add_exhibit(section_roots[_section_for(key)], key, Vector3(float(xs[index]), MODEL_BASE_Y, z), label_z, pixel_size)
	for section: String in SECTION_HEADINGS:
		_add_heading(section)


func _section_for(key: StringName) -> String:
	if SHIP_ORDER.has(key):
		return SECTION_SHIPS
	if HERO_ORDER.has(key):
		return SECTION_HEROES
	if UNIT_ORDER.has(key):
		return SECTION_UNITS
	if BUILDING_ORDER.has(key):
		return SECTION_BUILDINGS
	return SECTION_RESOURCES


func _make_section_root(node_name: String, section: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	root.set_meta("section", section)
	_stage.add_child(root)
	return root


func _add_exhibit(section_root: Node3D, key: StringName, model_pos: Vector3, label_z: float, label_pixel_size: float) -> void:
	var model: Node3D = _models.get(key) as Node3D
	if model == null:
		return
	var section: String = _section_for(key)
	var slug: String = String(key).replace(".", "_")
	var exhibit := Node3D.new()
	exhibit.name = "Exhibit_%s" % slug
	exhibit.position = model_pos
	exhibit.set_meta("model_key", key)
	exhibit.set_meta("section", section)
	exhibit.set_meta("category", "character" if PlaceholderModelFactory.CHARACTER_KEYS.has(key) else "structure")
	section_root.add_child(exhibit)
	exhibit.add_child(model)
	_exhibits[key] = exhibit
	var label := _make_label(
		exhibit,
		"NameLabel",
		PlaceholderModelFactory.get_display_name(key),
		Vector3(0.0, LABEL_Y - MODEL_BASE_Y, label_z - model_pos.z),
		LABEL_FONT_SIZE,
		label_pixel_size,
		LABEL_COLOR,
		12
	)
	_name_labels[key] = label


func _add_heading(section: String) -> void:
	var spec: Dictionary = _heading_specs.get(section, {})
	if spec.is_empty():
		return
	var label := _make_label(
		_stage,
		"Heading_%s" % section.capitalize(),
		section,
		spec["pos"] as Vector3,
		HEADING_FONT_SIZE,
		float(spec["pixel_size"]),
		HEADING_COLOR,
		16
	)
	_headings[section] = label


func _make_label(parent: Node3D, node_name: String, text: String, local_pos: Vector3, font_size: int, pixel_size: float, color: Color, outline: int) -> Label3D:
	var label := Label3D.new()
	label.name = node_name
	label.text = text
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.modulate = color
	label.outline_modulate = LABEL_OUTLINE_COLOR
	label.outline_size = outline
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.position = local_pos
	parent.add_child(label)
	return label
