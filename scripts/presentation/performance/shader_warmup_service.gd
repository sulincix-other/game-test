class_name ShaderWarmupService
extends Node
## Presentation-only loading-phase shader/material warmup.
##
## WebGL (Compatibility renderer) compiles shader programs synchronously on the
## first draw of each unique material. This service scans the loading scene for
## spatial materials and renders them on small hidden quads inside an isolated
## 8x8 SubViewport in tiny time-sliced batches across frames, so pipelines are
## compiled while the loading overlay still covers the screen instead of on the
## first battlefield frame. It never touches gameplay state, physics, scene
## visuals, or the main viewport; the warmup viewport is freed on finish().

const VIEWPORT_SIZE: Vector2i = Vector2i(8, 8)
const MAX_NORMAL_QUADS: int = 4
const MAX_MATERIALS_PER_FRAME: int = 4
const FRAME_BUDGET_USEC: int = 2500
const MAX_QUEUE_ITEMS: int = 320
const QUAD_SIZE: float = 1.5
const QUAD_SPACING: float = 2.0
## Shared project shaders whose first-use happens mid-match (VFX/contact/water/fog).
const KNOWN_SHADER_PATHS: Array[String] = [
	"res://scripts/presentation/effects/vfx_particle.gdshader",
	"res://scripts/presentation/effects/contact_shadow.gdshader",
	"res://scripts/presentation/environment/puddle_water.gdshader",
	"res://scripts/presentation/fog/fog_of_war_overlay.gdshader",
]


class WarmEntry:
	extends RefCounted
	var material: Material = null
	var instanced: bool = false


var _viewport: SubViewport = null
var _quads: Array[MeshInstance3D] = []
var _multimesh_node: MultiMeshInstance3D = null
var _queue: Array[WarmEntry] = []
var _queued_keys: Dictionary = {}
var _seen_nodes: Dictionary = {}
var _active: bool = false
var _warmed_materials: int = 0
var _batches: int = 0
var _scanned_nodes: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## True when the current platform can render shaders (not a headless server).
func is_supported() -> bool:
	return not GraphicsSettingsApplier.is_headless()


## Begins a warmup pass for the next loading sequence.
func start() -> void:
	if not is_supported():
		return
	_queue.clear()
	_queued_keys.clear()
	_seen_nodes.clear()
	_warmed_materials = 0
	_batches = 0
	_scanned_nodes = 0
	_ensure_viewport()
	_active = true
	_enqueue_catalog_materials()
	set_process(true)


## Stops warmup and releases the hidden viewport.
func finish() -> void:
	_active = false
	_queue.clear()
	_queued_keys.clear()
	_seen_nodes.clear()
	set_process(false)
	_release_viewport()


## Incrementally collects unseen mesh materials below [param scene].
## Returns the number of new materials queued (capped by MAX_QUEUE_ITEMS).
func scan_scene(scene: Node) -> int:
	if not _active or scene == null or not is_instance_valid(scene):
		return 0
	var added: int = 0
	var stack: Array[Node] = [scene]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == null or not is_instance_valid(node):
			continue
		var node_id: int = int(node.get_instance_id())
		if not _seen_nodes.has(node_id):
			_seen_nodes[node_id] = true
			_scanned_nodes += 1
			if node is MeshInstance3D:
				added += _collect_mesh_instance(node as MeshInstance3D)
			elif node is MultiMeshInstance3D:
				added += _collect_multimesh_instance(node as MultiMeshInstance3D)
		for child: Node in node.get_children():
			stack.append(child)
	if added > 0 and _active and not is_processing():
		set_process(true)
	return added


## Queues shared custom shaders used by mid-match spawns (VFX particles,
## contact shadows, puddles, fog shroud, water) plus representative opaque and
## emissive palette material variants before scene materials.
func _enqueue_catalog_materials() -> void:
	for path: String in KNOWN_SHADER_PATHS:
		var shader: Shader = load(path) as Shader
		if shader == null:
			continue
		var material := ShaderMaterial.new()
		material.shader = shader
		_enqueue_material(material, false)
	_enqueue_material(WaterMaterial.water_material(), false)
	_enqueue_material(PlaceholderPalette.material(&"stone"), false)
	_enqueue_material(PlaceholderPalette.material(&"heal_glow"), false)


## Warmup statistics for diagnostics/debug probes.
func get_stats() -> Dictionary:
	return {
		"active": _active,
		"queued": _queue.size(),
		"warmed_materials": _warmed_materials,
		"batches": _batches,
		"scanned_nodes": _scanned_nodes,
		"viewport_active": _viewport != null and is_instance_valid(_viewport),
	}


## Pending queue size (tests/diagnostics).
func pending_count() -> int:
	return _queue.size()


## Processes at most one small batch per frame; UPDATE_ONCE renders the batch at
## the end of this frame and the next frame's process() replaces the materials.
func _process(_delta: float) -> void:
	if not _active:
		set_process(false)
		return
	if _queue.is_empty():
		if _viewport != null and is_instance_valid(_viewport):
			_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		set_process(false)
		return
	if _viewport == null or not is_instance_valid(_viewport):
		return
	_clear_slots()
	var normal_slot: int = 0
	var used_instanced: bool = false
	var processed: int = 0
	var start_usec: int = Time.get_ticks_usec()
	while not _queue.is_empty() and processed < MAX_MATERIALS_PER_FRAME:
		var entry: WarmEntry = _queue[0]
		if entry.instanced:
			if used_instanced:
				break
			_queue.pop_front()
			used_instanced = true
			_multimesh_node.material_override = entry.material
			_multimesh_node.visible = true
		else:
			if normal_slot >= _quads.size():
				break
			_queue.pop_front()
			var quad: MeshInstance3D = _quads[normal_slot]
			quad.material_override = entry.material
			quad.visible = true
			normal_slot += 1
		processed += 1
		_warmed_materials += 1
		if processed >= 1 and Time.get_ticks_usec() - start_usec >= FRAME_BUDGET_USEC:
			break
	if processed == 0:
		set_process(false)
		return
	_batches += 1
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _collect_mesh_instance(instance: MeshInstance3D) -> int:
	var added: int = 0
	if instance.material_override != null:
		added += _enqueue_material(instance.material_override, false)
	var mesh: Mesh = instance.mesh
	if mesh == null:
		return added
	for surface: int in range(mesh.get_surface_count()):
		var override_material: Material = instance.get_surface_override_material(surface)
		if override_material != null:
			added += _enqueue_material(override_material, false)
			continue
		var surface_material: Material = mesh.surface_get_material(surface)
		if surface_material != null:
			added += _enqueue_material(surface_material, false)
	return added


func _collect_multimesh_instance(instance: MultiMeshInstance3D) -> int:
	var added: int = 0
	if instance.material_override != null:
		added += _enqueue_material(instance.material_override, true)
	var multimesh: MultiMesh = instance.multimesh
	if multimesh == null or multimesh.mesh == null:
		return added
	var mesh: Mesh = multimesh.mesh
	for surface: int in range(mesh.get_surface_count()):
		var surface_material: Material = mesh.surface_get_material(surface)
		if surface_material != null:
			added += _enqueue_material(surface_material, true)
	return added


func _enqueue_material(material: Material, instanced: bool) -> int:
	if material == null or not is_instance_valid(material):
		return 0
	if material is CanvasItemMaterial:
		return 0
	if _queue.size() >= MAX_QUEUE_ITEMS:
		return 0
	var key: String = "%s:%s" % [_material_signature(material), "i" if instanced else "m"]
	if _queued_keys.has(key):
		return 0
	_queued_keys[key] = true
	var entry := WarmEntry.new()
	entry.material = material
	entry.instanced = instanced
	_queue.append(entry)
	return 1


## Collapses materials that share a compiled shader variant so warmup only
## draws one representative per distinct program/state combination.
func _material_signature(material: Material) -> String:
	if material is ShaderMaterial:
		var shader_material: ShaderMaterial = material as ShaderMaterial
		var shader_id: int = int(shader_material.shader.get_instance_id()) if shader_material.shader != null else 0
		return "shader:%d" % shader_id
	if material is BaseMaterial3D:
		var base: BaseMaterial3D = material as BaseMaterial3D
		return "base:%d:%d:%d:%d:%d:%d" % [
			int(base.shading_mode),
			int(base.transparency),
			1 if base.emission_enabled else 0,
			int(base.billboard_mode),
			1 if base.vertex_color_use_as_albedo else 0,
			int(base.cull_mode),
		]
	return "material:%d" % int(material.get_instance_id())


func _ensure_viewport() -> void:
	if _viewport != null and is_instance_valid(_viewport):
		return
	_viewport = SubViewport.new()
	_viewport.name = "ShaderWarmupViewport"
	_viewport.size = VIEWPORT_SIZE
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.disable_3d = false
	_viewport.gui_disable_input = true
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	var world_env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.05, 0.05, 0.06, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(1.0, 1.0, 1.0, 1.0)
	environment.ambient_light_energy = 1.0
	world_env.environment = environment
	_viewport.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-45.0, 30.0, 0.0)
	_viewport.add_child(sun)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 8.0
	camera.near = 0.1
	camera.far = 20.0
	camera.position = Vector3(0.0, 0.0, 6.0)
	camera.current = true
	_viewport.add_child(camera)

	var quad_mesh := QuadMesh.new()
	quad_mesh.size = Vector2(QUAD_SIZE, QUAD_SIZE)
	_quads.clear()
	var start_x: float = -float(MAX_NORMAL_QUADS - 1) * QUAD_SPACING * 0.5
	for index: int in range(MAX_NORMAL_QUADS):
		var quad := MeshInstance3D.new()
		quad.name = "WarmQuad%d" % index
		quad.mesh = quad_mesh
		quad.position = Vector3(start_x + float(index) * QUAD_SPACING, 0.0, 0.0)
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		quad.visible = false
		_viewport.add_child(quad)
		_quads.append(quad)

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = quad_mesh
	multimesh.instance_count = 1
	multimesh.visible_instance_count = 1
	multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	_multimesh_node = MultiMeshInstance3D.new()
	_multimesh_node.name = "WarmMultiQuad"
	_multimesh_node.multimesh = multimesh
	_multimesh_node.position = Vector3(0.0, -2.2, 0.0)
	_multimesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_multimesh_node.visible = false
	_viewport.add_child(_multimesh_node)


func _clear_slots() -> void:
	for quad: MeshInstance3D in _quads:
		if quad != null and is_instance_valid(quad):
			quad.visible = false
			quad.material_override = null
	if _multimesh_node != null and is_instance_valid(_multimesh_node):
		_multimesh_node.visible = false
		_multimesh_node.material_override = null


func _release_viewport() -> void:
	_quads.clear()
	_multimesh_node = null
	if _viewport != null and is_instance_valid(_viewport):
		_viewport.queue_free()
	_viewport = null
