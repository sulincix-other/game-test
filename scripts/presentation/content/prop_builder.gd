class_name PropBuilder
extends RefCounted
## Reusable low-poly environment prop generator for building models.
##
## Props are purely cosmetic MeshInstance3D nodes built from palette primitives
## (boxes, cylinders, prisms, spheres) and then baked into one merged ArrayMesh
## per palette material. Merged meshes are cached by building key and shared by
## every instance of that building, keeping node, draw-call and memory cost
## bounded. No collision, physics, navigation or ambient-animation metadata is
## attached, and prop groups use neutral names that BuildingAmbientKit does not
## classify as animated. All props stay inside the host model's existing bounds
## so grounding slabs, thumbnails and gallery framing are unchanged.

const PROPS_ROOT_NAME: String = "Props"
const META_PROP_KEY: StringName = &"prop_builder_key"
const META_SOURCE_PRIMITIVES: StringName = &"prop_source_primitives"

const FARM_KEY: StringName = &"building.farm"
const MILL_KEY: StringName = &"building.mill"
const TOWN_CENTER_KEY: StringName = &"building.town_center"
const HOUSE_KEY: StringName = &"building.house"

## building key -> cached array of {"mat": StringName, "mesh": ArrayMesh}
static var _baked_cache: Dictionary = {}
## building key -> {"materials": int, "meshes": int, "nodes": int, "triangles": int, "primitives": int}
static var _stats_cache: Dictionary = {}
static var _cache_builds: int = 0
static var _cache_hits: int = 0


## True when PropBuilder has a prop set for [param building_key].
static func has_props(building_key: StringName) -> bool:
	return _spec_exists(building_key)


## All building keys that receive generated props.
static func get_prop_keys() -> Array[StringName]:
	return [FARM_KEY, MILL_KEY, TOWN_CENTER_KEY, HOUSE_KEY] as Array[StringName]


## Builds a fresh prop root (Node3D named "Props") for [param building_key],
## holding one merged MeshInstance3D per palette material, or null if unknown.
static func build(building_key: StringName) -> Node3D:
	if not _spec_exists(building_key):
		return null
	var root := Node3D.new()
	root.name = PROPS_ROOT_NAME
	var baked: Array = _baked_for(building_key)
	for entry_variant: Variant in baked:
		var entry: Dictionary = entry_variant as Dictionary
		var mat_id: StringName = entry["mat"] as StringName
		var instance := MeshInstance3D.new()
		instance.name = "Prop_%s" % String(mat_id)
		instance.mesh = entry["mesh"] as ArrayMesh
		instance.material_override = PlaceholderPalette.material(mat_id)
		root.add_child(instance)
	return root


## Appends generated props to [param model] when [param building_key] has a prop
## set. Idempotent and safe on null/unknown models; returns [param model].
static func decorate(model: Node3D, building_key: StringName) -> Node3D:
	if model == null or not is_instance_valid(model) or not _spec_exists(building_key):
		return model
	if model.has_meta(META_PROP_KEY):
		return model
	var props: Node3D = build(building_key)
	if props == null:
		return model
	model.add_child(props)
	model.set_meta(META_PROP_KEY, building_key)
	return model


## Deterministic cost stats for the prop set: material buckets, merged mesh
## instances, total nodes added (root + meshes), triangles and source primitives.
static func get_stats(building_key: StringName) -> Dictionary:
	if not _spec_exists(building_key):
		return {}
	_baked_for(building_key)
	return (_stats_cache.get(building_key, {}) as Dictionary).duplicate()


## Build counters for diagnostics/probes.
static func get_cache_stats() -> Dictionary:
	return {"keys": _baked_cache.size(), "builds": _cache_builds, "hits": _cache_hits}


## Drops cached merged meshes and counters (probes/tests only).
static func clear_cache() -> void:
	_baked_cache.clear()
	_stats_cache.clear()
	_cache_builds = 0
	_cache_hits = 0


static func _spec_exists(building_key: StringName) -> bool:
	return (
		building_key == FARM_KEY or building_key == MILL_KEY
		or building_key == TOWN_CENTER_KEY or building_key == HOUSE_KEY
	)


static func _baked_for(building_key: StringName) -> Array:
	var cached: Array = _baked_cache.get(building_key, []) as Array
	if not cached.is_empty():
		_cache_hits += 1
		return cached
	var scratch := Node3D.new()
	scratch.name = "PropScratch"
	match building_key:
		FARM_KEY:
			_build_farm_spec(scratch)
		MILL_KEY:
			_build_mill_spec(scratch)
		TOWN_CENTER_KEY:
			_build_town_center_spec(scratch)
		HOUSE_KEY:
			_build_house_spec(scratch)
	var baked: Array = _bake(scratch)
	var triangles: int = 0
	for entry_variant: Variant in baked:
		var entry: Dictionary = entry_variant as Dictionary
		triangles += _triangle_count(entry["mesh"] as ArrayMesh)
	var primitives: int = int(scratch.get_meta(META_SOURCE_PRIMITIVES, 0))
	scratch.free()
	_baked_cache[building_key] = baked
	_stats_cache[building_key] = {
		"materials": baked.size(),
		"meshes": baked.size(),
		"nodes": 1 + baked.size(),
		"triangles": triangles,
		"primitives": primitives,
	}
	_cache_builds += 1
	return baked


# --- Baking -----------------------------------------------------------------

## Merges every MeshInstance3D under [param scratch] into one ArrayMesh per
## palette material (local space preserved), sorted by material id for a
## deterministic child order. Scratch nodes are discarded.
static func _bake(scratch: Node3D) -> Array:
	var tools: Dictionary = {}
	var order: Array[StringName] = []
	_collect_merge(scratch, Transform3D.IDENTITY, tools, order)
	var baked: Array = []
	order.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for mat_id: StringName in order:
		var surface: SurfaceTool = tools[mat_id] as SurfaceTool
		var mesh: ArrayMesh = surface.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		mesh.resource_name = "PropBatch_%s" % String(mat_id)
		baked.append({"mat": mat_id, "mesh": mesh})
	return baked


static func _collect_merge(
	node: Node,
	parent_xf: Transform3D,
	tools: Dictionary,
	order: Array[StringName]
) -> void:
	for child: Node in node.get_children():
		if not (child is Node3D):
			continue
		var child_3d: Node3D = child as Node3D
		var child_xf: Transform3D = parent_xf * child_3d.transform
		if child_3d is MeshInstance3D:
			var instance: MeshInstance3D = child_3d as MeshInstance3D
			if instance.mesh == null or instance.mesh.get_surface_count() == 0:
				continue
			var mat_id: StringName = _material_id(instance)
			if not tools.has(mat_id):
				var surface := SurfaceTool.new()
				surface.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[mat_id] = surface
				order.append(mat_id)
			for surface_index: int in range(instance.mesh.get_surface_count()):
				(tools[mat_id] as SurfaceTool).append_from(instance.mesh, surface_index, child_xf)
			continue
		_collect_merge(child_3d, child_xf, tools, order)


static func _material_id(instance: MeshInstance3D) -> StringName:
	var mat: StandardMaterial3D = instance.material_override as StandardMaterial3D
	if mat == null:
		return &"stone"
	var mat_name: String = String(mat.resource_name)
	return StringName(mat_name.trim_prefix("placeholder_"))


static func _triangle_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var total: int = 0
	for surface_index: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface_index)
		if arrays.size() <= Mesh.ARRAY_INDEX:
			continue
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices is PackedInt32Array and not (indices as PackedInt32Array).is_empty():
			total += (indices as PackedInt32Array).size() / 3
		else:
			var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
			if verts is PackedVector3Array:
				total += (verts as PackedVector3Array).size() / 3
	return total


# --- Shared prop helpers ----------------------------------------------------

static func _count_sources(scratch: Node3D) -> void:
	scratch.set_meta(META_SOURCE_PRIMITIVES, _count_meshes(scratch))


static func _count_meshes(node: Node) -> int:
	var total: int = 0
	for child: Node in node.get_children():
		if child is MeshInstance3D:
			total += 1
		total += _count_meshes(child)
	return total


static func _box(parent: Node3D, mat_id: StringName, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	PlaceholderPalette.box(parent, mat_id, size, pos, rot_deg)


static func _prism(parent: Node3D, mat_id: StringName, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	PlaceholderPalette.prism(parent, mat_id, size, pos, rot_deg)


## Straight rail fence section between two ground points with evenly spaced
## posts and two rails (posts carry a pale chamfered cap).
static func _fence_run(
	parent: Node3D, from: Vector2, to: Vector2, post_count: int, base_y: float, post_h: float,
	rail_hi: StringName = &"wood", rail_lo: StringName = &"wood_dark"
) -> void:
	var delta: Vector2 = to - from
	var length: float = delta.length()
	if length <= 0.01 or post_count < 2:
		return
	var yaw_deg: float = rad_to_deg(atan2(delta.x, delta.y))
	var mid := Vector2((from.x + to.x) * 0.5, (from.y + to.y) * 0.5)
	for index: int in range(post_count):
		var t: float = float(index) / float(post_count - 1)
		var p: Vector2 = from.lerp(to, t)
		_box(parent, &"wood_dark", Vector3(0.085, post_h, 0.085), Vector3(p.x, base_y + post_h * 0.5, p.y), Vector3(0.0, yaw_deg, 0.0))
		_prism(parent, &"wood", Vector3(0.09, 0.085, 0.09), Vector3(p.x, base_y + post_h + 0.035, p.y), Vector3(0.0, yaw_deg, 0.0))
	_box(parent, rail_lo, Vector3(0.05, 0.06, length), Vector3(mid.x, base_y + post_h * 0.42, mid.y), Vector3(0.0, yaw_deg, 0.0))
	_box(parent, rail_hi, Vector3(0.05, 0.06, length), Vector3(mid.x, base_y + post_h * 0.76, mid.y), Vector3(0.0, yaw_deg, 0.0))


## Rectangular straw bale with twin twine bands.
static func _straw_bale(parent: Node3D, pos: Vector3, size: Vector3, yaw_deg: float, body_mat: StringName = &"hay") -> void:
	var bale := PlaceholderPalette.group(parent, "StrawBale", pos, Vector3(0.0, yaw_deg, 0.0))
	var bw: float = size.x
	var bh: float = size.y
	var bd: float = size.z
	PlaceholderPalette.box(bale, body_mat, Vector3(bw, bh, bd), Vector3(0.0, bh * 0.5, 0.0))
	PlaceholderPalette.box(bale, &"rope", Vector3(bw * 0.96, bh * 0.10, bd * 1.015), Vector3(0.0, bh * 0.90, 0.0))
	for twine: float in [-0.28, 0.28]:
		PlaceholderPalette.box(bale, &"rope", Vector3(0.03, bh * 0.98, bd + 0.012), Vector3(bw * twine, bh * 0.5, 0.0))


## Round hay bale lying on its side with spiral end caps and twine hoops.
static func _round_bale(parent: Node3D, pos: Vector3, radius: float, length: float, yaw_deg: float = 0.0) -> void:
	var bale := PlaceholderPalette.group(parent, "RoundBale", pos, Vector3(0.0, yaw_deg, 0.0))
	# Cylinder axis is Y by default; rotate 90 degrees about Z so it lies along X.
	PlaceholderPalette.cylinder(bale, &"hay", radius, radius, length, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 10)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(bale, &"rope", radius * 0.74, radius * 0.74, 0.025, Vector3(side * (length * 0.5 + 0.004), 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 10)
		PlaceholderPalette.cylinder(bale, &"hay", radius * 0.30, radius * 0.30, 0.03, Vector3(side * (length * 0.5 + 0.012), 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 8)
	for hoop_x: float in [-length * 0.26, length * 0.26]:
		PlaceholderPalette.torus(bale, &"rope", radius * 0.95, radius * 1.005, Vector3(hoop_x, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 10, 4)


## Tied flour sack: plump body resting on [param pos].y, neck, cord and fold.
static func _sack(parent: Node3D, pos: Vector3, radius: float, body_mat: StringName, accent_mat: StringName, cord_mat: StringName = &"rope") -> void:
	PlaceholderPalette.sphere(parent, body_mat, radius, radius * 2.0, pos + Vector3(0.0, radius, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(parent, body_mat, radius * 0.34, radius * 0.48, radius * 0.44, pos + Vector3(0.0, radius * 1.86, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.torus(parent, cord_mat, radius * 0.26, radius * 0.42, pos + Vector3(0.0, radius * 1.78, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.box(parent, accent_mat, Vector3(radius * 0.86, radius * 0.12, radius * 0.78), pos + Vector3(0.0, radius * 2.09, 0.0))


## Stack of cut logs lying along local Z, ends facing +Z / -Z.
static func _log_stack(parent: Node3D, base: Vector3, rows: Array, length: float, radius: float, mat_bark: StringName = &"bark", mat_end: StringName = &"log_end") -> void:
	for row_index: int in range(rows.size()):
		var xs: Array = rows[row_index] as Array
		var y: float = base.y + radius + float(row_index) * radius * 1.72
		for raw_x: Variant in xs:
			var x: float = base.x + float(raw_x)
			PlaceholderPalette.cylinder(parent, mat_bark, radius, radius, length, Vector3(x, y, base.z), Vector3(90.0, 0.0, 0.0), 7)
			PlaceholderPalette.cylinder(parent, mat_end, radius * 0.84, radius * 0.84, 0.03, Vector3(x, y, base.z + length * 0.5 + 0.006), Vector3(90.0, 0.0, 0.0), 7)
			PlaceholderPalette.cylinder(parent, mat_end, radius * 0.84, radius * 0.84, 0.03, Vector3(x, y, base.z - length * 0.5 - 0.006), Vector3(90.0, 0.0, 0.0), 7)


## Bulged stave barrel with two iron hoops, pale lid and base ring.
static func _barrel(parent: Node3D, pos: Vector3, radius: float, height: float, stave_mat: StringName, light_mat: StringName, band_mat: StringName = &"iron_dark", lid_mat: StringName = &"log_end") -> void:
	PlaceholderPalette.cylinder(parent, stave_mat, radius, radius * 0.86, height * 0.40, pos + Vector3(0.0, height * 0.20, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, light_mat, radius * 1.06, radius * 1.06, height * 0.36, pos + Vector3(0.0, height * 0.50, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, stave_mat, radius * 0.86, radius, height * 0.40, pos + Vector3(0.0, height * 0.80, 0.0), Vector3.ZERO, 8)
	for hoop_y: float in [0.28, 0.72]:
		PlaceholderPalette.cylinder(parent, band_mat, radius * 0.99, radius * 0.99, height * 0.09, pos + Vector3(0.0, height * hoop_y, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(parent, lid_mat, radius * 0.82, radius * 0.82, 0.045, pos + Vector3(0.0, height + 0.01, 0.0), Vector3.ZERO, 8)


# --- Farm -------------------------------------------------------------------

static func _build_farm_spec(root: Node3D) -> void:
	var props := PlaceholderPalette.group(root, "FarmProps")
	var yard_y: float = 0.10
	# Split-rail perimeter fence: back edge, left edge, right-rear and front-right
	# run, leaving the front path corridor (x around 0) clear.
	_fence_run(props, Vector2(-1.30, -1.26), Vector2(1.30, -1.26), 7, yard_y, 0.46)
	_fence_run(props, Vector2(-1.30, -1.26), Vector2(-1.30, 0.16), 4, yard_y, 0.46)
	_fence_run(props, Vector2(1.30, -1.26), Vector2(1.30, -0.38), 3, yard_y, 0.46)
	_fence_run(props, Vector2(0.30, 1.26), Vector2(1.28, 1.26), 3, yard_y, 0.44)
	# Yellow hay/straw bales in the front-right yard beside the existing hay bale.
	_round_bale(props, Vector3(1.00, 0.335, 0.90), 0.23, 0.42, 8.0)
	_straw_bale(props, Vector3(0.46, yard_y, 0.88), Vector3(0.40, 0.21, 0.25), 6.0, &"thatch")
	_straw_bale(props, Vector3(0.48, yard_y + 0.21, 0.90), Vector3(0.38, 0.19, 0.24), -9.0, &"thatch")
	# Flour/grain sacks between the existing barn hay bale and the round bale.
	_sack(props, Vector3(1.08, yard_y, 0.46), 0.122, &"canvas", &"cloth_cream")
	_sack(props, Vector3(0.92, yard_y, 0.52), 0.112, &"cloth_cream", &"canvas")
	_sack(props, Vector3(1.00, yard_y + 0.22, 0.48), 0.102, &"canvas", &"cloth_cream")
	_count_sources(root)


# --- Mill -------------------------------------------------------------------

static func _build_mill_spec(root: Node3D) -> void:
	var props := PlaceholderPalette.group(root, "MillProps")
	# Perimeter rail fence around the back, left flank, right-rear and a short
	# front-left run; the door approach at x = -0.22 stays open.
	_fence_run(props, Vector2(-1.26, -1.23), Vector2(0.70, -1.23), 5, 0.0, 0.44, &"plank", &"wood")
	_fence_run(props, Vector2(-1.26, -1.23), Vector2(-1.26, 0.72), 5, 0.0, 0.44, &"plank", &"wood")
	_fence_run(props, Vector2(1.22, -1.23), Vector2(1.22, -0.10), 3, 0.0, 0.44, &"plank", &"wood")
	_fence_run(props, Vector2(-1.26, 0.92), Vector2(-0.70, 0.92), 2, 0.0, 0.42, &"plank", &"wood")
	# Stacked straw bales and a round bale in the left yard.
	_straw_bale(props, Vector3(-1.04, 0.0, -0.90), Vector3(0.36, 0.21, 0.32), 10.0)
	_straw_bale(props, Vector3(-1.03, 0.21, -0.90), Vector3(0.33, 0.19, 0.29), -7.0)
	_round_bale(props, Vector3(-0.95, 0.212, 0.58), 0.20, 0.38, 4.0)
	# Flour sacks and a small barrel tucked between the plinth and right fence.
	_sack(props, Vector3(1.04, 0.0, -0.34), 0.125, &"canvas", &"cloth_cream")
	_sack(props, Vector3(1.05, 0.0, -0.60), 0.11, &"cloth_cream", &"canvas")
	_barrel(props, Vector3(1.05, 0.0, -0.86), 0.125, 0.34, &"wood", &"plank_light", &"iron_dark", &"log_end")
	_count_sources(root)


# --- Town Center ------------------------------------------------------------

static func _build_town_center_spec(root: Node3D) -> void:
	var props := PlaceholderPalette.group(root, "TownCenterProps")
	var deck_y: float = 0.38
	var rim_y: float = 0.16
	# Stone walkway slabs on the front dark plinth rim, flanking the steps.
	for side: float in [-1.0, 1.0]:
		_box(props, &"stone_light", Vector3(0.50, 0.05, 0.30), Vector3(side * 1.32, rim_y + 0.025, 2.24))
		_box(props, &"stone", Vector3(0.46, 0.045, 0.28), Vector3(side * 1.86, rim_y + 0.022, 2.24), Vector3(0.0, side * 4.0, 0.0))
		_box(props, &"stone_dark", Vector3(0.16, 0.04, 0.24), Vector3(side * 2.20, rim_y + 0.02, 2.22), Vector3(0.0, side * -12.0, 0.0))
		# Flagstone strips along the hall flanks on the upper deck.
		_box(props, &"stone_light", Vector3(0.26, 0.04, 0.34), Vector3(side * 1.97, deck_y + 0.02, 0.64))
		_box(props, &"stone", Vector3(0.24, 0.04, 0.30), Vector3(side * 1.96, deck_y + 0.02, 1.00), Vector3(0.0, side * 5.0, 0.0))
	# Barrels: pair on the left-rear flank and one beside the right-front path.
	_barrel(props, Vector3(-1.98, deck_y, -0.84), 0.135, 0.38, &"wood", &"wood_light", &"iron_dark", &"wood_light")
	_barrel(props, Vector3(-1.98, deck_y, -1.18), 0.125, 0.34, &"wood", &"wood_light", &"iron_dark", &"wood_light")
	_barrel(props, Vector3(1.98, deck_y, 1.42), 0.135, 0.38, &"wood", &"wood_light", &"iron_dark", &"wood_light")
	# Stacked firewood along the right keep wall between the buttresses.
	_log_stack(props, Vector3(2.02, deck_y, -1.25), [[-0.135, 0.0], [-0.07, 0.07]], 0.58, 0.062, &"wood_dark", &"wood_light")
	# Rear corner flag poles with hanging team banners (facing outward, -Z).
	for side: float in [-1.0, 1.0]:
		_add_banner_pole(props, Vector3(side * 2.20, rim_y, -2.20), 2.10, 180.0)
	_count_sources(root)


## Pole-mounted vertical hanging team banner (faces [param yaw_deg] about Y).
static func _add_banner_pole(parent: Node3D, base: Vector3, pole_h: float, yaw_deg: float) -> void:
	var pole := PlaceholderPalette.group(parent, "BannerPole", base, Vector3(0.0, yaw_deg, 0.0))
	PlaceholderPalette.cylinder(pole, &"stone_dark", 0.085, 0.105, 0.10, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(pole, &"wood_dark", 0.032, 0.044, pole_h, Vector3(0.0, pole_h * 0.5, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(pole, &"gold_bright", 0.06, 0.12, Vector3(0.0, pole_h + 0.04, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(pole, &"gold", Vector3(0.11, 0.18, 0.05), Vector3(0.0, pole_h + 0.16, 0.0))
	# Crossbar + hanging swallow-tail cloth; local +Z faces outward after yaw.
	var top_y: float = pole_h - 0.10
	PlaceholderPalette.box(pole, &"gold", Vector3(0.40, 0.05, 0.055), Vector3(0.0, top_y, 0.03))
	var cloth_w: float = 0.30
	var cloth_h: float = 0.62
	var cy: float = top_y - 0.04 - cloth_h * 0.5
	PlaceholderPalette.box(pole, &"team_blue", Vector3(cloth_w, cloth_h, 0.045), Vector3(0.0, cy, 0.03))
	PlaceholderPalette.box(pole, &"team_blue_dark", Vector3(cloth_w * 0.22, cloth_h * 0.96, 0.04), Vector3(-cloth_w * 0.36, cy, 0.052))
	PlaceholderPalette.box(pole, &"team_blue_light", Vector3(cloth_w * 0.92, cloth_h * 0.10, 0.05), Vector3(0.0, cy + cloth_h * 0.42, 0.03))
	PlaceholderPalette.box(pole, &"gold", Vector3(cloth_w + 0.02, 0.05, 0.055), Vector3(0.0, cy - cloth_h * 0.5, 0.03))
	PlaceholderPalette.box(pole, &"gold_bright", Vector3(cloth_w * 0.22, cloth_w * 0.22, 0.055), Vector3(0.0, cy + 0.04, 0.055), Vector3(0.0, 0.0, 45.0))
	for tail_side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(pole, &"team_blue", Vector3(cloth_w * 0.46, cloth_h * 0.24, 0.045), Vector3(tail_side * cloth_w * 0.26, cy - cloth_h * 0.5 - 0.11, 0.03), Vector3(0.0, 0.0, 180.0))


# --- House ------------------------------------------------------------------

static func _build_house_spec(root: Node3D) -> void:
	var props := PlaceholderPalette.group(root, "HouseProps")
	var pad_y: float = 0.08
	# Firewood stack along the left cottage wall (two bottom logs, one on top).
	_log_stack(props, Vector3(-1.09, pad_y, -0.56), [[-0.065, 0.065], [0.0]], 0.54, 0.06)
	# Grain sacks beside the existing water barrel at the front-left corner.
	_sack(props, Vector3(-1.13, pad_y, 0.94), 0.105, &"canvas", &"canvas", &"wood_dark")
	_sack(props, Vector3(-1.01, pad_y, 1.01), 0.092, &"canvas", &"canvas", &"wood_dark")
	_count_sources(root)
