class_name LODSystem
extends RefCounted
## Level of Detail system for 1000+ units.
## Reduces rendering detail for distant units.

class LODLevel:
	var distance: float
	var animation_enabled: bool
	var particle_enabled: bool
	var material_quality: int  # 0=minimal, 1=medium, 2=full
	var scale: float
	
	func _init(d: float, anim: bool, particle: bool, mat: int, s: float = 1.0) -> void:
		distance = d
		animation_enabled = anim
		particle_enabled = particle
		material_quality = mat
		scale = s

var lod_levels: Array[LODLevel] = []
var camera_position: Vector3 = Vector3.ZERO
var entity_lod_cache: Dictionary = {}  # entity_id -> current_lod_level

func _init() -> void:
	# Configure LOD levels
	# LOD 2: Near (0-20m) - Full detail
	lod_levels.append(LODLevel.new(20.0, true, true, 2, 1.0))
	
	# LOD 1: Mid (20-50m) - Medium detail
	lod_levels.append(LODLevel.new(50.0, false, false, 1, 0.9))
	
	# LOD 0: Far (50m+) - Minimal detail
	lod_levels.append(LODLevel.new(10000.0, false, false, 0, 0.7))

func get_lod_level_for_distance(distance: float) -> int:
	for i in range(lod_levels.size()):
		if distance < lod_levels[i].distance:
			return i
	return lod_levels.size() - 1

func update_entity_lod(entity_id: int, position: Vector3, mesh_instance: MeshInstance3D) -> int:
	var distance = camera_position.distance_to(position)
	var lod_level = get_lod_level_for_distance(distance)
	
	# Cache current LOD for this entity
	if entity_lod_cache.has(entity_id):
		if entity_lod_cache[entity_id] == lod_level:
			return lod_level  # No change, skip update
	
	entity_lod_cache[entity_id] = lod_level
	var lod_config = lod_levels[lod_level]
	
	# Apply LOD settings to mesh instance
	if mesh_instance:
		# Scale based on LOD
		mesh_instance.scale = Vector3.ONE * lod_config.scale
		
		# Material quality: use simplified materials for far units
		if lod_config.material_quality == 0:
			# Minimal: single-color material
			var simple_material = StandardMaterial3D.new()
			simple_material.albedo_color = Color.GRAY
			mesh_instance.set_surface_override_material(0, simple_material)
		elif lod_config.material_quality == 1:
			# Medium: texture only, no details
			mesh_instance.material_override = null  # Use default
		# else: full detail (LOD 2)
		
		# Animation: disable for far units
		if lod_config.animation_enabled == false:
			# Freeze animation to random frame
			var anim_player = mesh_instance.get_parent().find_child("AnimationPlayer")
			if anim_player:
				anim_player.pause()
	
	return lod_level

func update_all_entities(entities: Dictionary, camera_pos: Vector3) -> void:
	camera_position = camera_pos
	
	for entity_id: int in entities.keys():
		var entity = entities[entity_id]
		if entity is MeshInstance3D:
			update_entity_lod(entity_id, entity.global_position, entity)

func get_lod_stats() -> Dictionary:
	var stats = {
		"total_cached": entity_lod_cache.size(),
		"lod_distribution": {0: 0, 1: 0, 2: 0}
	}
	
	for lod_level: int in entity_lod_cache.values():
		if stats["lod_distribution"].has(lod_level):
			stats["lod_distribution"][lod_level] += 1
	
	return stats

func clear_cache() -> void:
	entity_lod_cache.clear()
