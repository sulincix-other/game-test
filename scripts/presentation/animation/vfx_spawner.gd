class_name VfxSpawner
extends RefCounted
## Deterministic battlefield VFX primitive builders/spawners.
##
## Creates effect records, effect root nodes and mesh parts under a shared
## presentation container. Registration/eviction stays in the controller.

var _cache: VfxMeshMaterialCache = VfxMeshMaterialCache.new()
var _host: Node = null
var _container: Node3D = null
var _serial: int = 0
## Hidden node pools reused by pooled effects: spawning in a mass battle no
## longer creates/frees hundreds of MeshInstance3D nodes per second.
var _root_pool: Array[Node3D] = []
var _part_pool: Dictionary = {}   # shape StringName -> Array[MeshInstance3D]


func bind_host(host: Node) -> void:
	_host = host


func reset_serial() -> void:
	_serial = 0


func _next_serial() -> int:
	_serial += 1
	return _serial


func ensure_container() -> Node3D:
	if _container == null or not is_instance_valid(_container):
		_container = Node3D.new()
		_container.name = "VfxEffects"
		_container.top_level = true
		if _host != null and is_instance_valid(_host):
			_host.add_child(_container)
	return _container


func _new_effect_root(kind: StringName) -> Node3D:
	var container: Node3D = ensure_container()
	var root: Node3D = null
	while not _root_pool.is_empty():
		var candidate: Node3D = _root_pool.pop_back()
		if candidate != null and is_instance_valid(candidate):
			root = candidate
			break
	if root == null:
		root = Node3D.new()
		container.add_child(root)
	elif root.get_parent() != container:
		if root.get_parent() != null:
			root.get_parent().remove_child(root)
		container.add_child(root)
	if root.get_meta(&"vfx_kind", &"") != kind:
		root.name = "Vfx_%s" % String(kind)
		root.set_meta(&"vfx_kind", kind)
	root.visible = true
	return root


## Returns an expired effect's root/parts to the hidden pools for reuse.
func release_effect(effect: VfxRecords.EffectRecord) -> void:
	if effect == null:
		return
	var root: Node3D = effect.root
	if root != null and is_instance_valid(root):
		root.visible = false
		_root_pool.append(root)
	effect.root = null
	for part: VfxRecords.PartRecord in effect.parts:
		if part == null:
			continue
		var node: MeshInstance3D = part.node
		if node != null and is_instance_valid(node):
			node.visible = false
			var bucket: Array = _part_pool.get(part.shape, []) as Array
			if not _part_pool.has(part.shape):
				_part_pool[part.shape] = bucket
			bucket.append(node)
	effect.parts.clear()


func _begin_effect(kind: StringName, behavior: StringName, duration: float) -> VfxRecords.EffectRecord:
	var effect: VfxRecords.EffectRecord = VfxRecords.EffectRecord.new()
	effect.kind = kind
	effect.behavior = behavior
	effect.duration = duration
	effect.root = _new_effect_root(kind)
	return effect


func _add_part(
	effect: VfxRecords.EffectRecord, shape: StringName, color: Color, pos: Vector3, part_scale: float
) -> VfxRecords.PartRecord:
	var container: Node3D = ensure_container()
	var node: MeshInstance3D = null
	var bucket: Array = _part_pool.get(shape, []) as Array
	while not bucket.is_empty():
		var candidate: MeshInstance3D = bucket.pop_back() as MeshInstance3D
		if candidate != null and is_instance_valid(candidate):
			node = candidate
			break
	if node == null:
		node = MeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(node)
	elif node.get_parent() != container:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		container.add_child(node)
	node.mesh = _cache.get_mesh(shape)
	node.material_override = _cache.get_material(color, VfxMeshMaterialCache.is_billboard_shape(shape), shape)
	node.position = pos
	node.rotation = Vector3.ZERO
	node.scale = Vector3.ONE * part_scale
	node.transparency = 0.0
	node.visible = true
	var part: VfxRecords.PartRecord = VfxRecords.PartRecord.new()
	part.node = node
	part.shape = shape
	part.origin = pos
	part.base_scale = part_scale
	effect.parts.append(part)
	return part


func spawn_projectile(
	from_pos: Vector3, to_pos: Vector3, seed_id: int, profile: StringName = &"arrow"
) -> VfxRecords.EffectRecord:
	var spec: Dictionary = VfxConstants.get_projectile_profile(profile)
	return spawn_flight(
		VfxConstants.KIND_PROJECTILE,
		spec.get("shape", &"arrow") as StringName,
		spec.get("color", VfxConstants.COLOR_ARROW) as Color,
		spec.get("impact_color", VfxConstants.COLOR_ARROW) as Color,
		from_pos, to_pos, seed_id,
		float(spec.get("min_duration", VfxConstants.ARROW_MIN_DURATION)),
		float(spec.get("max_duration", VfxConstants.ARROW_MAX_DURATION)),
		float(spec.get("speed", 0.006)),
		float(spec.get("arc_height", 0.0))
	)


func spawn_tower_shot(from_pos: Vector3, to_pos: Vector3, seed_id: int) -> VfxRecords.EffectRecord:
	return spawn_flight(
		VfxConstants.KIND_TOWER_SHOT, &"bolt", VfxConstants.COLOR_BOLT, VfxConstants.COLOR_BOLT_SPARK,
		from_pos, to_pos, seed_id
	)


func spawn_flight(
	kind: StringName, shape: StringName, color: Color, impact_color: Color,
	from_pos: Vector3, to_pos: Vector3, _seed_id: int,
	min_duration: float = VfxConstants.ARROW_MIN_DURATION,
	max_duration: float = VfxConstants.ARROW_MAX_DURATION,
	speed: float = 0.006,
	arc_height: float = 0.0
) -> VfxRecords.EffectRecord:
	var distance: float = from_pos.distance_to(to_pos)
	var duration: float = clampf(
		min_duration + distance * speed, min_duration, max_duration
	)
	var effect: VfxRecords.EffectRecord = _begin_effect(kind, &"flight", duration)
	effect.from = from_pos
	effect.to = to_pos
	effect.spawn_impact = true
	effect.impact_color = impact_color
	effect.arc_height = arc_height
	var direction: Vector3 = to_pos - from_pos
	if direction.length_squared() < 0.000001:
		direction = Vector3(0.0, 0.0, 1.0)
	else:
		direction = direction.normalized()
	var part: VfxRecords.PartRecord = _add_part(effect, shape, color, from_pos, 1.0)
	var node: MeshInstance3D = part.node
	node.transform = Transform3D(VfxMath.basis_along(direction), from_pos)
	return effect


func spawn_hit_spark_at(pos: Vector3, color: Color, scale_mul: float) -> VfxRecords.EffectRecord:
	var serial: int = _next_serial()
	var duration: float = VfxConstants.HIT_SPARK_DURATION * (0.9 + 0.2 * VfxMath.hash01(serial, 3))
	var effect: VfxRecords.EffectRecord = _begin_effect(VfxConstants.KIND_HIT_SPARK, &"burst", duration)
	var count: int = 3 if _host != null and _host.get("_tracked") != null \
		and (_host.get("_tracked") as Dictionary).size() > 512 else 5
	var base_angle: float = VfxMath.hash01(serial, 7) * TAU
	for index: int in range(count):
		var angle: float = base_angle + TAU * float(index) / float(count) + (VfxMath.hash01(serial, 11 + index) - 0.5) * 0.5
		var speed: float = (1.9 + 1.4 * VfxMath.hash01(serial, 21 + index)) * scale_mul
		var dir: Vector3 = Vector3(cos(angle), 0.35 + 0.5 * VfxMath.hash01(serial, 31 + index), sin(angle)).normalized()
		var part_scale: float = (0.8 + 0.5 * VfxMath.hash01(serial, 41 + index)) * scale_mul
		var part: VfxRecords.PartRecord = _add_part(effect, &"spark", color, pos, part_scale)
		part.velocity = dir * speed
	return effect


func spawn_death_puff(pos: Vector3, seed_id: int) -> VfxRecords.EffectRecord:
	var serial: int = _next_serial()
	var effect: VfxRecords.EffectRecord = _begin_effect(
		VfxConstants.KIND_DEATH_PUFF, &"puff", VfxConstants.DEATH_PUFF_DURATION
	)
	var count: int = 4
	for index: int in range(count):
		var h: int = serial * 131 + seed_id * 17 + index
		var angle: float = TAU * float(index) / float(count) + VfxMath.hash01(h, 1) * 1.2
		var radius: float = 0.15 + 0.35 * VfxMath.hash01(h, 2)
		var origin: Vector3 = pos + Vector3(cos(angle) * radius, 0.25 + 0.35 * VfxMath.hash01(h, 3), sin(angle) * radius)
		var velocity: Vector3 = Vector3(cos(angle) * 0.45, 0.55 + 0.35 * VfxMath.hash01(h, 4), sin(angle) * 0.45)
		var part_scale: float = 0.85 + 0.45 * VfxMath.hash01(h, 5)
		var part: VfxRecords.PartRecord = _add_part(effect, &"puff", VfxConstants.COLOR_DUST, origin, part_scale)
		part.velocity = velocity
	return effect


func spawn_gather_chips(worker_pos: Vector3, node: Node3D, seed_id: int) -> VfxRecords.EffectRecord:
	var node_pos: Vector3 = VfxEntityReaders.entity_position(node)
	var resource_kind: StringName = VfxEntityReaders.read_resource_kind(node)
	var color: Color = VfxConstants.COLOR_WOOD
	if resource_kind == &"stone":
		color = VfxConstants.COLOR_STONE
	elif resource_kind == &"gold":
		color = VfxConstants.COLOR_GOLD
	var toward: Vector3 = node_pos - worker_pos
	toward.y = 0.0
	if toward.length_squared() > 0.0001:
		toward = toward.normalized()
	else:
		toward = Vector3(0.0, 0.0, 1.0)
	var base: Vector3 = worker_pos + toward * 0.5 + Vector3(0.0, 0.75, 0.0)
	var serial: int = _next_serial()
	var effect: VfxRecords.EffectRecord = _begin_effect(
		VfxConstants.KIND_GATHER_CHIP, &"chip", VfxConstants.GATHER_CHIP_DURATION
	)
	var count: int = 3
	for index: int in range(count):
		var h: int = serial * 149 + seed_id * 23 + index
		var angle: float = TAU * float(index) / float(count) + VfxMath.hash01(h, 1) * 1.4
		var origin: Vector3 = base + Vector3(cos(angle) * 0.12, 0.0, sin(angle) * 0.12)
		var velocity: Vector3 = Vector3(cos(angle) * 0.55, 1.5 + 1.0 * VfxMath.hash01(h, 2), sin(angle) * 0.55)
		var part_scale: float = 0.8 + 0.45 * VfxMath.hash01(h, 3)
		var part: VfxRecords.PartRecord = _add_part(effect, &"chip", color, origin, part_scale)
		part.velocity = velocity
		part.spin = 5.0 + 4.0 * VfxMath.hash01(h, 4)
	return effect


func spawn_heal_glow(pos: Vector3, seed_id: int) -> VfxRecords.EffectRecord:
	var serial: int = _next_serial()
	var effect: VfxRecords.EffectRecord = _begin_effect(
		VfxConstants.KIND_HEAL_GLOW, &"mote", VfxConstants.HEAL_MOTE_DURATION
	)
	var count: int = 3
	for index: int in range(count):
		var h: int = serial * 157 + seed_id * 29 + index
		var angle: float = TAU * float(index) / float(count) + VfxMath.hash01(h, 1) * 1.5
		var radius: float = 0.12 + 0.25 * VfxMath.hash01(h, 2)
		var origin: Vector3 = pos + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var velocity: Vector3 = Vector3(0.0, 0.7 + 0.4 * VfxMath.hash01(h, 3), 0.0)
		var part_scale: float = 0.9 + 0.4 * VfxMath.hash01(h, 4)
		var part: VfxRecords.PartRecord = _add_part(effect, &"mote", VfxConstants.COLOR_HEAL, origin, part_scale)
		part.velocity = velocity
		part.phase = VfxMath.hash01(h, 5) * TAU
		part.sway = 0.05 + 0.07 * VfxMath.hash01(h, 6)
		part.alpha_mul = 0.85
	return effect


func spawn_campfire_ember(pos: Vector3, seed_id: int) -> VfxRecords.EffectRecord:
	var serial: int = _next_serial()
	var effect: VfxRecords.EffectRecord = _begin_effect(
		VfxConstants.KIND_CAMPFIRE_EMBER, &"mote", VfxConstants.EMBER_DURATION
	)
	for index: int in range(2):
		var h: int = serial * 163 + seed_id * 31 + index
		var angle: float = VfxMath.hash01(h, 1) * TAU
		var origin: Vector3 = pos + Vector3(cos(angle) * 0.16, 0.0, sin(angle) * 0.16)
		var velocity: Vector3 = Vector3(0.0, 0.85 + 0.45 * VfxMath.hash01(h, 2), 0.0)
		var part_scale: float = 0.85 + 0.45 * VfxMath.hash01(h, 3)
		var part: VfxRecords.PartRecord = _add_part(effect, &"mote", VfxConstants.COLOR_EMBER, origin, part_scale)
		part.velocity = velocity
		part.phase = VfxMath.hash01(h, 4) * TAU
		part.sway = 0.05 + 0.06 * VfxMath.hash01(h, 5)
		part.alpha_mul = 0.95
	var smoke_h: int = serial * 167 + seed_id * 37
	var smoke_angle: float = VfxMath.hash01(smoke_h, 1) * TAU
	var smoke_origin: Vector3 = pos + Vector3(cos(smoke_angle) * 0.1, 0.1, sin(smoke_angle) * 0.1)
	var smoke_part: VfxRecords.PartRecord = _add_part(effect, &"smoke", VfxConstants.COLOR_SMOKE, smoke_origin, 0.8)
	smoke_part.velocity = Vector3(0.12 * cos(smoke_angle), 0.55, 0.12 * sin(smoke_angle))
	smoke_part.phase = VfxMath.hash01(smoke_h, 2) * TAU
	smoke_part.sway = 0.09
	smoke_part.alpha_mul = 0.45
	return effect
