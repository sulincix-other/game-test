extends SceneTree
## Headless performance benchmark runner (P2-06).
##
## Usage:
##   godot --headless --path <project> --script res://tools/run_perf_benchmarks.gd
## Env overrides:
##   PERF_TICK_SCALE=<float>   scales tick/frame counts (default 1.0)
##   PERF_SKIP_SCENE=1         skips the skirmish_match scene boot/frame scenario
##   PERF_OUT_JSON=<path>      JSON artifact path (default docs/performance/bench_latest.json)
##
## Measures simulation tick cost (SkirmishWorld.advance), SkirmishMatch scene
## boot + simulated frame cost with AI, optional SkirmishSnapshot build size and
## static memory monitors. Writes JSON and prints a markdown table; budgets are
## evaluated honestly as pass / fail / unknown.

const BenchLib: GDScript = preload("res://tools/bench_lib.gd")
const DEFAULT_JSON_PATH: String = "res://docs/performance/bench_latest.json"

var _json_path: String = DEFAULT_JSON_PATH
var _scale: float = 1.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_json_path = OS.get_environment("PERF_OUT_JSON").strip_edges()
	if _json_path.is_empty():
		_json_path = DEFAULT_JSON_PATH
	var scale_text: String = OS.get_environment("PERF_TICK_SCALE").strip_edges()
	_scale = float(scale_text) if scale_text.is_valid_float() else 1.0
	var skip_scene: bool = OS.get_environment("PERF_SKIP_SCENE").strip_edges() == "1"
	var scenarios: Array[Dictionary] = BenchLib.build_scenarios(_scale, skip_scene)
	var result: Dictionary = _collect_environment()
	result["budgets"] = BenchLib.BUDGETS.duplicate()
	result["results"] = []
	var rows: Array = []
	for scenario: Dictionary in scenarios:
		var entry: Dictionary = {}
		if String(scenario.get("kind", "")) == "scene":
			entry = await _run_scene_scenario(scenario)
		else:
			entry = await _run_world_scenario(scenario)
		(result["results"] as Array).append(entry)
		rows.append(_row_from_entry(entry))
		var snapshot_note: String = ""
		if entry.has("snapshot"):
			var snap: Dictionary = entry["snapshot"] as Dictionary
			snapshot_note = " snapshot_wire_bytes=%d(%s) snapshot_json_bytes=%d(%s) snapshot_build_avg_ms=%.3f" % [
				int(snap.get("wire_bytes", 0)), String(snap.get("verdict", "unknown")),
				int(snap.get("json_bytes", 0)), String(snap.get("json_verdict", "unknown")),
				float((snap.get("build_ms", {}) as Dictionary).get("avg_ms", 0.0)),
			]
		print("PERF_RESULT %s status=%s verdict=%s%s" % [
			String(entry.get("id", "")), String(entry.get("status", "")), String(entry.get("verdict", "unknown")), snapshot_note,
		])
	result["rows"] = rows
	result["markdown_table"] = BenchLib.build_markdown_table(rows)
	var wrote: bool = _write_json(result)
	print(result["markdown_table"])
	print("PERF_DONE json=%s written=%s" % [_json_path, str(wrote)])
	await process_frame
	await process_frame
	quit(0 if wrote else 1)


func _collect_environment() -> Dictionary:
	var version: Dictionary = Engine.get_version_info()
	return {
		"timestamp": Time.get_datetime_string_from_system(true),
		"engine": {
			"version": String(version.get("string", "")),
			"hash": String(version.get("hash", "")),
		},
		"hardware": {
			"cpu_model": _read_cpu_model(),
			"cpu_count": OS.get_processor_count(),
			"os": OS.get_name(),
			"display_driver": DisplayServer.get_name(),
		},
		"settings": {"tick_scale": _scale},
		"baseline": _memory_snapshot(),
	}


func _read_cpu_model() -> String:
	var file: FileAccess = FileAccess.open("/proc/cpuinfo", FileAccess.READ)
	if file != null:
		while not file.eof_reached():
			var line: String = file.get_line()
			if line.begins_with("model name"):
				var parts: PackedStringArray = line.split(":", true, 1)
				if parts.size() == 2 and not parts[1].strip_edges().is_empty():
					file.close()
					return parts[1].strip_edges()
		file.close()
	return OS.get_processor_name()


func _memory_snapshot() -> Dictionary:
	return {
		"static_memory_mb": BenchLib.round_metric(OS.get_static_memory_usage() / 1048576.0, 2),
		"static_memory_peak_mb": BenchLib.round_metric(OS.get_static_memory_peak_usage() / 1048576.0, 2),
		"monitor_memory_static_mb": BenchLib.round_metric(
			float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0, 2
		),
		"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"object_count": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
	}


func _row_from_entry(entry: Dictionary) -> Dictionary:
	var timing: Dictionary = entry.get("timing", {}) as Dictionary
	return {
		"scenario": String(entry.get("id", "")),
		"status": String(entry.get("status", "")),
		"samples": int(timing.get("count", 0)),
		"avg_ms": float(timing.get("avg_ms", 0.0)),
		"p50_ms": float(timing.get("p50_ms", 0.0)),
		"p95_ms": float(timing.get("p95_ms", 0.0)),
		"max_ms": float(timing.get("max_ms", 0.0)),
		"budget_ms": float(entry.get("budget_ms", 0.0)),
		"verdict": String(entry.get("verdict", "unknown")),
	}


func _write_json(result: Dictionary) -> bool:
	var global_path: String = ProjectSettings.globalize_path(_json_path)
	var directory_path: String = global_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(directory_path):
		DirAccess.make_dir_recursive_absolute(directory_path)
	var file: FileAccess = FileAccess.open(global_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(result, "  "))
	file.close()
	return true


func _rounded_summary(summary: Dictionary) -> Dictionary:
	var rounded: Dictionary = {"count": int(summary.get("count", 0))}
	for key: String in ["avg_ms", "min_ms", "p50_ms", "p95_ms", "max_ms", "total_ms"]:
		rounded[key] = BenchLib.round_metric(float(summary.get(key, 0.0)), 3)
	return rounded


func _spawn_bench_load(
	world: SkirmishWorld, map: TestValleyMap, active: Array[int], units_per_player: int, buildings_per_player: int
) -> void:
	var unit_cycle: Array[StringName] = BenchLib.UNIT_CYCLE
	var building_cycle: Array[StringName] = BenchLib.BUILDING_CYCLE
	for player_id: int in active:
		var base: Vector3 = map.get_spawn_position_for(player_id)
		for index: int in range(units_per_player):
			var angle: float = float(index) * 0.9
			var radius: float = 3.0 + float(index) * 0.45
			var unit_pos: Vector3 = Vector3(base.x + cos(angle) * radius, 0.0, base.z + sin(angle) * radius)
			world.call("_spawn_unit", player_id, unit_cycle[index % unit_cycle.size()], unit_pos)
		for index: int in range(buildings_per_player):
			var angle: float = TAU * float(index) / float(maxi(buildings_per_player, 1))
			var building_pos: Vector3 = Vector3(base.x + cos(angle) * 8.0, 0.0, base.z + sin(angle) * 8.0)
			world.call("_spawn_building", player_id, building_cycle[index % building_cycle.size()], building_pos, true)


func _count_world_entities(world: Object, active: Array) -> Dictionary:
	var units: int = 0
	var buildings: int = 0
	for raw_id: Variant in active:
		units += (world.call("get_units", int(raw_id)) as Array).size()
		buildings += (world.call("get_buildings", int(raw_id)) as Array).size()
	var nodes: int = (world.call("get_resource_nodes") as Array).size()
	return {"units": units, "buildings": buildings, "resource_nodes": nodes, "total": units + buildings + nodes}


func _run_world_scenario(scenario: Dictionary) -> Dictionary:
	EventBus.reset()
	var players: int = int(scenario["players"])
	var size_id: StringName = StringName(String(scenario["size_id"]))
	var entry: Dictionary = {
		"id": String(scenario["id"]), "kind": "world", "status": "ok",
		"players": players, "size_id": String(size_id),
		"spawned_units_per_player": int(scenario["units_per_player"]),
		"spawned_buildings_per_player": int(scenario["buildings_per_player"]),
	}
	var baseline_mem: Dictionary = _memory_snapshot()
	var setup_start: int = Time.get_ticks_usec()
	var packed: PackedScene = load(BenchLib.MAP_SCENE_PATH) as PackedScene
	if packed == null:
		entry["status"] = "unavailable"
		entry["verdict"] = "unknown"
		entry["note"] = "map scene failed to load"
		return entry
	var map: TestValleyMap = packed.instantiate() as TestValleyMap
	root.add_child(map)
	await process_frame
	var roster: MatchRoster = MatchRoster.create_default(players, size_id, BenchLib.BENCH_SEED, MatchRoster.TEAM_MODE_FFA)
	var definition: MapDefinition = MapGenerator.generate_for_match(BenchLib.BENCH_SEED, roster.size_id, players)
	map.rebuild_for_definition(definition)
	await process_frame
	var world := SkirmishWorld.new()
	world.name = "PerfWorld_%s" % String(scenario["id"])
	root.add_child(world)
	world.set_physics_process(false)
	world.configure(map, {}, {"fog_of_war_enabled": true, "auto_attack_enabled": true}, roster)
	world.set_ai_enabled(true)
	world.start_match()
	_spawn_bench_load(world, map, world.get_active_player_ids(), int(scenario["units_per_player"]), int(scenario["buildings_per_player"]))
	entry["setup_ms"] = BenchLib.round_metric(float(Time.get_ticks_usec() - setup_start) / 1000.0, 2)
	var active: Array[int] = world.get_active_player_ids()
	entry["entities"] = _count_world_entities(world, active)
	var warmup: int = int(scenario.get("warmup_ticks", 5))
	var delta: float = BenchLib.TICK_DELTA
	for _index: int in range(warmup):
		world.advance(delta)
	var samples: Array[float] = []
	var ticks: int = int(scenario["ticks"])
	for _index: int in range(ticks):
		var start: int = Time.get_ticks_usec()
		world.advance(delta)
		samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
	var summary: Dictionary = BenchLib.summarize(samples)
	entry["ticks"] = ticks
	entry["warmup_ticks"] = warmup
	entry["delta_seconds"] = delta
	entry["timing"] = _rounded_summary(summary)
	entry["budget_ms"] = BenchLib.SERVER_TICK_BUDGET_MS
	entry["verdict"] = BenchLib.evaluate_budget(summary, BenchLib.SERVER_TICK_BUDGET_MS)
	entry["match_over_during_run"] = world.is_match_over()
	entry["match_options"] = {"fog_of_war_enabled": true, "auto_attack_enabled": true, "ai_enabled": true}
	if bool(scenario.get("snapshot", false)):
		entry["snapshot"] = _measure_snapshot(world, active)
	var memory: Dictionary = _memory_snapshot()
	memory["delta_static_memory_mb"] = BenchLib.round_metric(
		float(memory["static_memory_mb"]) - float(baseline_mem["static_memory_mb"]), 2
	)
	entry["memory"] = memory
	world.queue_free()
	map.queue_free()
	await process_frame
	await process_frame
	EventBus.reset()
	return entry


func _measure_snapshot(world: SkirmishWorld, active: Array[int]) -> Dictionary:
	var players: Dictionary = {}
	for player_id: int in active:
		var resources: Dictionary = world.get_player_resources(player_id)
		players[player_id] = {
			"wood": int(resources.get("wood", 0)), "stone": int(resources.get("stone", 0)),
			"gold": int(resources.get("gold", 0)), "food": int(resources.get("food", 0)),
			"age": world.get_current_age(player_id), "score": 0, "eliminated": false,
		}
	var entities: Array = []
	for player_id: int in active:
		for raw_unit: Variant in world.get_units(player_id):
			var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
			if unit == null or unit.definition == null:
				continue
			entities.append({
				"id": unit.entity_id, "kind": "unit", "owner": player_id, "def_id": unit.definition.unit_id,
				"x": unit.position.x, "y": unit.position.y, "z": unit.position.z,
				"health": unit.get_health(), "max_health": unit.get_max_health(),
				"state": "active", "construction": 1.0,
			})
		for raw_building: Variant in world.get_buildings(player_id):
			var building: BuildingEntity = raw_building as BuildingEntity
			if building == null or building.definition == null:
				continue
			entities.append({
				"id": building.entity_id, "kind": "building", "owner": player_id, "def_id": building.definition.building_id,
				"x": building.position.x, "y": building.position.y, "z": building.position.z,
				"health": building.get_health(), "max_health": building.get_max_health(),
				"state": "constructed", "construction": building.get_construction_progress(),
			})
	var samples: Array[float] = []
	var snapshot: Dictionary = {}
	var iterations: int = 20
	for index: int in range(iterations):
		var start: int = Time.get_ticks_usec()
		snapshot = SkirmishSnapshot.build(index + 1, index, world.get_match_elapsed_seconds(), players, entities)
		samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
	var summary: Dictionary = BenchLib.summarize(samples)
	var json_text: String = JSON.stringify(snapshot)
	var json_bytes: int = json_text.to_utf8_buffer().size()
	var wire_bytes: int = var_to_bytes(snapshot).size()
	var budget: float = float(BenchLib.BUDGETS["snapshot_bytes"])
	return {
		"input_entities": entities.size(),
		"encoded_entities": (snapshot.get("entities", []) as Array).size(),
		"players": players.size(),
		"build_ms": _rounded_summary(summary),
		"wire_bytes": wire_bytes,
		"json_bytes": json_bytes,
		"budget_bytes": int(budget),
		"verdict": BenchLib.evaluate_value_budget(float(wire_bytes), budget),
		"json_verdict": BenchLib.evaluate_value_budget(float(json_bytes), budget),
		"note": "SkirmishSnapshot.build (caps at MAX_ENTITIES=512); wire_bytes = var_to_bytes(snapshot) RPC variant encoding estimate, json_bytes = JSON.stringify diagnostic; ENet/transport framing excluded",
	}


func _run_scene_scenario(scenario: Dictionary) -> Dictionary:
	EventBus.reset()
	MatchSetupState.reset()
	var entry: Dictionary = {"id": String(scenario["id"]), "kind": "scene", "status": "ok", "players": 2}
	var baseline_mem: Dictionary = _memory_snapshot()
	var boot_start: int = Time.get_ticks_usec()
	var packed: PackedScene = load(BenchLib.MATCH_SCENE_PATH) as PackedScene
	if packed == null:
		entry["status"] = "unavailable"
		entry["verdict"] = "unknown"
		entry["note"] = "skirmish_match scene failed to load"
		return entry
	var match_scene: Node = packed.instantiate() as Node
	root.add_child(match_scene)
	await process_frame
	await process_frame
	entry["boot_ms"] = BenchLib.round_metric(float(Time.get_ticks_usec() - boot_start) / 1000.0, 2)
	var world: Variant = match_scene.call("get_world") if match_scene.has_method("get_world") else null
	if world == null or not (world is Object) or not (world as Object).has_method("advance"):
		entry["status"] = "unavailable"
		entry["verdict"] = "unknown"
		entry["note"] = "SkirmishMatch backend did not wire SkirmishWorld (scene failed during boot)"
		match_scene.queue_free()
		await process_frame
		return entry
	var world_obj: Object = world as Object
	world_obj.call("set_physics_process", false)
	world_obj.call("set_ai_enabled", true)
	var delta: float = float(scenario.get("delta", BenchLib.TICK_DELTA))
	var warmup: int = int(scenario.get("warmup_frames", 5))
	for _index: int in range(warmup):
		world_obj.call("advance", delta)
		match_scene.call("_process", delta)
	var samples: Array[float] = []
	var frames: int = int(scenario["frames"])
	for _index: int in range(frames):
		var start: int = Time.get_ticks_usec()
		world_obj.call("advance", delta)
		match_scene.call("_process", delta)
		samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
	var summary: Dictionary = BenchLib.summarize(samples)
	entry["frames"] = frames
	entry["warmup_frames"] = warmup
	entry["delta_seconds"] = delta
	entry["timing"] = _rounded_summary(summary)
	entry["budget_ms"] = BenchLib.CLIENT_FRAME_BUDGET_MS
	entry["verdict"] = BenchLib.evaluate_budget(summary, BenchLib.CLIENT_FRAME_BUDGET_MS)
	var active: Array = world_obj.call("get_active_player_ids") if world_obj.has_method("get_active_player_ids") else [1, 2]
	entry["entities"] = _count_world_entities(world_obj, active)
	entry["tree_nodes"] = _count_tree_nodes(root)
	var memory: Dictionary = _memory_snapshot()
	memory["delta_static_memory_mb"] = BenchLib.round_metric(
		float(memory["static_memory_mb"]) - float(baseline_mem["static_memory_mb"]), 2
	)
	entry["memory"] = memory
	entry["note"] = "frame = SkirmishWorld.advance(1/30) + SkirmishMatch._process(delta); render/raster excluded (headless); boot_ms includes instantiate + 2 frames"
	match_scene.queue_free()
	await process_frame
	await process_frame
	MatchSetupState.reset()
	EventBus.reset()
	return entry


func _count_tree_nodes(node: Node) -> int:
	var total: int = 1
	for child: Node in node.get_children():
		total += _count_tree_nodes(child)
	return total
