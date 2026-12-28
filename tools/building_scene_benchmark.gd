extends SceneTree
## Dense building-filled scene benchmark / mesh counter.
##
## Builds a grid containing every building definition for both teams (46 x 2 =
## 92 completed buildings, with team visuals, foundations and auras) on a simple
## lit ground plane. Prints total MeshInstance3D counts, visible mesh counts,
## triangles and optional live render stats/frame times. Set BATCH=0 to disable
## StaticModelBatcher (A/B baseline), SHOT_PATH=<png> for a screenshot.

const GRID_SPACING: float = 6.2
const GRID_COLUMNS: int = 12
const PLAYER_A: int = 1
const PLAYER_B: int = 2
const WARMUP_SECONDS: float = 1.0
const BENCH_SECONDS: float = 5.0

var _entities: Array[BuildingEntity] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var batched: bool = OS.get_environment("BATCH") != "0"
	StaticModelBatcher.enabled = batched
	StaticModelBatcher.clear_cache()
	var defs: Dictionary = SkirmishContentRegistry.get_building_definitions()
	var ids: Array = defs.keys()
	ids.sort()
	var world_root := Node3D.new()
	world_root.name = "DenseBuildingScene"
	root.add_child(world_root)
	_add_ground_and_lighting(world_root)
	var start_usec: int = Time.get_ticks_usec()
	var index: int = 0
	var total_defs: int = ids.size()
	for team_idx: int in range(2):
		var player_id: int = PLAYER_A if team_idx == 0 else PLAYER_B
		for raw_id: Variant in ids:
			var building_id: StringName = raw_id as StringName
			var definition: BuildingDefinition = defs[building_id] as BuildingDefinition
			if definition == null:
				continue
			var col: int = index % GRID_COLUMNS
			var row: int = index / GRID_COLUMNS
			var pos := Vector3(
				(float(col) - float(GRID_COLUMNS - 1) * 0.5) * GRID_SPACING,
				0.0,
				(float(row) - float(total_defs / GRID_COLUMNS) * 0.5) * GRID_SPACING * 0.85
			)
			var building := BuildingEntity.new()
			building.setup(9000 + index, definition, player_id, true)
			building.position = pos
			world_root.add_child(building)
			# Mirror the runtime presentation path (decorate + ambient motion,
			# then static mesh batching) without needing a full skirmish world.
			var model_root: Node3D = building.get_primary_model()
			if model_root != null:
				BuildingAmbientKit.decorate(model_root, definition.building_id, definition.model_key)
				StaticModelBatcher.merge_model(
					model_root,
					"building|%s|%s" % [String(definition.building_id), String(definition.model_key)]
				)
			_entities.append(building)
			index += 1
	var build_ms: float = float(Time.get_ticks_usec() - start_usec) / 1000.0
	var counts: Dictionary = _count_scene(world_root)
	print("DENSE_BUILDINGS batch=%s buildings=%d build_ms=%.1f meshes_total=%d meshes_visible=%d triangles=%d surfaces=%d nodes=%d cache=%s" % [
		str(batched), _entities.size(), build_ms,
		int(counts["meshes_total"]), int(counts["meshes_visible"]),
		int(counts["triangles"]), int(counts["surfaces"]), int(counts["nodes"]),
		str(StaticModelBatcher.cache_stats()),
	])
	if not DisplayServer.get_name() == "headless":
		await _run_render_benchmark(world_root)
	quit(0)


func _add_ground_and_lighting(parent: Node3D) -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#8fb4c9")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c8d4dc")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = environment
	parent.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	parent.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(180.0, 140.0)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#6f8f5a")
	mat.roughness = 0.95
	ground.material_override = mat
	parent.add_child(ground)


func _count_scene(root_node: Node) -> Dictionary:
	var meshes_total: int = 0
	var meshes_visible: int = 0
	var triangles: int = 0
	var surfaces: int = 0
	var nodes: int = 0
	var stack: Array = [[root_node, true]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0] as Node
		var parent_visible: bool = bool(item[1])
		nodes += 1
		var node_visible: bool = parent_visible
		if node is Node3D:
			node_visible = parent_visible and (node as Node3D).visible
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			meshes_total += 1
			if node_visible and mi.mesh != null:
				meshes_visible += 1
				surfaces += mi.mesh.get_surface_count()
				triangles += StaticModelBatcher.mesh_triangle_count(mi.mesh)
		for child: Node in node.get_children():
			stack.append([child, node_visible])
	return {
		"meshes_total": meshes_total,
		"meshes_visible": meshes_visible,
		"triangles": triangles,
		"surfaces": surfaces,
		"nodes": nodes,
	}


func _run_render_benchmark(world_root: Node3D) -> void:
	var camera := Camera3D.new()
	camera.fov = 55.0
	camera.position = Vector3(0.0, 18.0, 27.0)
	camera.look_at_from_position(Vector3(0.0, 18.0, 27.0), Vector3(0.0, 1.2, 0.0), Vector3.UP)
	root.add_child(camera)
	var shot_path: String = OS.get_environment("SHOT_PATH")
	var draws_accum: float = 0.0
	var draws_peak: float = 0.0
	var prims_accum: float = 0.0
	var frame_samples: Array[float] = []
	var last_usec: int = 0
	var elapsed: float = 0.0
	var warmup: float = 1.0
	var frames_measured: int = 0
	while elapsed < WARMUP_SECONDS + BENCH_SECONDS:
		await process_frame
		var now: int = Time.get_ticks_usec()
		if last_usec > 0:
			var dt_ms: float = float(now - last_usec) / 1000.0
			elapsed += dt_ms / 1000.0
			if elapsed >= warmup:
				frame_samples.append(dt_ms)
				frames_measured += 1
				var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
				draws_accum += draws
				draws_peak = maxf(draws_peak, draws)
				prims_accum += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		last_usec = now
		if shot_path != "" and elapsed >= warmup and frames_measured == 2:
			await RenderingServer.frame_post_draw
			var image: Image = root.get_texture().get_image()
			image.save_png(shot_path)
			print("DENSE_SHOT ", shot_path, " ", image.get_width(), "x", image.get_height())
	frame_samples.sort()
	var avg: float = 0.0
	for v: float in frame_samples:
		avg += v
	avg /= float(maxi(frame_samples.size(), 1))
	var p50: float = frame_samples[int(float(frame_samples.size() - 1) * 0.5)] if not frame_samples.is_empty() else 0.0
	var p95: float = frame_samples[int(float(frame_samples.size() - 1) * 0.95)] if not frame_samples.is_empty() else 0.0
	print("DENSE_RENDER batch=%s frames=%d frame_avg_ms=%.2f p50=%.2f p95=%.2f draws_avg=%.0f draws_peak=%.0f prims_avg=%.0f nodes=%d" % [
		str(StaticModelBatcher.enabled), frames_measured, avg, p50, p95,
		draws_accum / float(maxi(frames_measured, 1)), draws_peak,
		prims_accum / float(maxi(frames_measured, 1)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
	])
