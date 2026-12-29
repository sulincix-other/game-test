extends SceneTree
## Headless performance benchmark runner (P2-06).
##
## Usage:
##   godot --headless --path <project> --script res://tools/run_perf_benchmarks.gd
## Env overrides:
##   PERF_TICK_SCALE=<float>   scales tick/frame counts (default 1.0)
##   PERF_SKIP_SCENE=1         skips the skirmish_match scene boot/frame scenario
##   PERF_FAST=1               compact tick/frame matrix (drops heavy map prewarm)
##   PERF_MAP_ONLY=1           runs only map_prewarm_4p + map_matrix (2/4/8p + highlands)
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
var _fast: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_json_path = OS.get_environment("PERF_OUT_JSON").strip_edges()
	if _json_path.is_empty():
		_json_path = DEFAULT_JSON_PATH
	var scale_text: String = OS.get_environment("PERF_TICK_SCALE").strip_edges()
	_scale = float(scale_text) if scale_text.is_valid_float() else 1.0
	var skip_scene: bool = OS.get_environment("PERF_SKIP_SCENE").strip_edges() == "1"
	_fast = OS.get_environment("PERF_FAST").strip_edges() == "1"
	if _fast:
		_scale = minf(_scale, 0.25)
	var map_only: bool = OS.get_environment("PERF_MAP_ONLY").strip_edges() == "1"
	var scenarios: Array[Dictionary] = (
		BenchLib.build_map_scenarios() if map_only
		else BenchLib.build_scenarios(_scale, skip_scene, _fast)
	)
	var result: Dictionary = _collect_environment()
	result["budgets"] = BenchLib.BUDGETS.duplicate()
	result["results"] = []
	var rows: Array = []
	for scenario: Dictionary in scenarios:
		var entry: Dictionary = {}
		var scenario_kind: String = String(scenario.get("kind", ""))
		if scenario_kind == "scene":
			entry = await _run_scene_scenario(scenario)
		elif scenario_kind == "route":
			entry = _run_route_scenario(scenario)
		elif scenario_kind == "map_prewarm":
			entry = await _run_map_prewarm_scenario(scenario)
		elif scenario_kind == "map_matrix":
			entry = await _run_map_matrix_scenario(scenario)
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
		if entry.has("net_sync"):
			var net: Dictionary = entry["net_sync"] as Dictionary
			print("PERF_NET_SYNC keyframe_ms=%.2f delta_ms=%.2f max_envelope_bytes=%d total_keyframe_bytes=%d budget_bytes=%d" % [
				float((net.get("keyframe_ms", {}) as Dictionary).get("avg_ms", 0.0)),
				float((net.get("delta_ms", {}) as Dictionary).get("avg_ms", 0.0)),
				int(net.get("max_envelope_bytes", 0)), int(net.get("total_keyframe_bytes", 0)),
				int(net.get("budget_bytes", 0)),
			])
		if entry.has("cold_ms"):
			print("PERF_MAP_PREWARM cold_ms=%.2f warm_ms=%.2f" % [
				float(entry.get("cold_ms", 0.0)), float(entry.get("warm_ms", 0.0)),
			])
		if entry.has("cases"):
			for raw_case: Variant in entry.get("cases", []) as Array:
				var map_case: Dictionary = raw_case as Dictionary
				print("PERF_MAP_CASE id=%s size=%s players=%d type=%s gen_ms=%.2f rebuild_ms=%.2f total_ms=%.2f" % [
					String(map_case.get("id", "")), String(map_case.get("size_id", "")),
					int(map_case.get("players", 0)), String(map_case.get("map_type", "")),
					float(map_case.get("map_generation_ms", 0.0)),
					float(map_case.get("map_rebuild_ms", 0.0)),
					float(map_case.get("total_ms", 0.0)),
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
		"settings": {"tick_scale": _scale, "fast": _fast},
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
	world: SkirmishWorld, map: TestValleyMap, active: Array[int], units_per_player: int,
	buildings_per_player: int, spawn_mode: String = ""
) -> Dictionary:
	if spawn_mode == "clash":
		return _spawn_clash_armies(world, map, active, units_per_player)
	var unit_cycle: Array[StringName] = BenchLib.UNIT_CYCLE
	var building_cycle: Array[StringName] = BenchLib.BUILDING_CYCLE
	var units_total: int = 0
	var buildings_total: int = 0
	for player_id: int in active:
		var base: Vector3 = map.get_spawn_position_for(player_id)
		for index: int in range(units_per_player):
			var angle: float = float(index) * 0.9
			var radius: float = 3.0 + float(index) * 0.45
			var unit_pos: Vector3 = Vector3(base.x + cos(angle) * radius, 0.0, base.z + sin(angle) * radius)
			world.call("_spawn_unit", player_id, unit_cycle[index % unit_cycle.size()], unit_pos)
			units_total += 1
		for index: int in range(buildings_per_player):
			var angle: float = TAU * float(index) / float(maxi(buildings_per_player, 1))
			var building_pos: Vector3 = Vector3(base.x + cos(angle) * 8.0, 0.0, base.z + sin(angle) * 8.0)
			world.call("_spawn_building", player_id, building_cycle[index % building_cycle.size()], building_pos, true)
			buildings_total += 1
	return {
		"units_per_player": units_per_player,
		"units_total": units_total,
		"buildings_per_player": buildings_per_player,
		"buildings_total": buildings_total,
	}


## Spawns two mirrored mixed armies facing each other around the map centre.
## 5 rows x 20 columns = 100 soldiers per player: front three rows mixed melee,
## row 3 archers, row 4 crossbowmen. Front ranks start ~5.6 m apart while rear
## rows of opposite armies are ~13.2 m apart (2 * (2.8 + 4 * 0.95)), so not
## all units are mutually visible at t=0; front lines engage first and rear
## ranks join as the armies close. X positions clamp symmetrically inside the
## playable bounds. Returns actual spawned counts for result metadata.
func _spawn_clash_armies(
	world: SkirmishWorld, map: TestValleyMap, active: Array[int], units_per_player: int
) -> Dictionary:
	var rows: int = BenchLib.CLASH_ARMY_ROWS
	var cols: int = BenchLib.CLASH_ARMY_COLS
	if units_per_player != rows * cols:
		units_per_player = rows * cols
	var bounds: Rect2 = map.get_playable_bounds()
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var spacing: float = BenchLib.CLASH_SPACING
	var half_depth: float = float(rows - 1) * spacing * 0.5
	var half_width: float = float(cols - 1) * spacing * 0.5
	var x_inset: float = half_depth + 1.0
	var x_min: float = bounds.position.x + x_inset
	var x_max: float = bounds.end.x - x_inset
	if x_max < x_min:
		var mid_x: float = bounds.position.x + bounds.size.x * 0.5
		x_min = mid_x
		x_max = mid_x
	var spawned_per_player: int = 0
	var units_total: int = 0
	for slot_index: int in range(active.size()):
		var player_id: int = active[slot_index]
		var side: float = -1.0 if slot_index % 2 == 0 else 1.0
		var spawned_this_player: int = 0
		for row: int in range(rows):
			for col: int in range(cols):
				var unit_id: StringName = _clash_unit_id(row, col)
				var x: float = center.x + side * (2.8 + float(row) * spacing)
				var z: float = center.y + (float(col) * spacing - half_width)
				var unit_pos: Vector3 = Vector3(
					clampf(x, x_min, x_max),
					0.0,
					clampf(z, bounds.position.y + 1.0, bounds.end.y - 1.0)
				)
				world.call("_spawn_unit", player_id, unit_id, unit_pos)
				spawned_this_player += 1
		spawned_per_player = spawned_this_player
		units_total += spawned_this_player
	return {
		"units_per_player": spawned_per_player,
		"units_total": units_total,
		"buildings_per_player": 0,
		"buildings_total": 0,
	}


static func _clash_unit_id(row: int, col: int) -> StringName:
	match row:
		0:
			if col % 3 == 0:
				return &"unit.cavalry"
			return &"unit.swordsman" if col % 2 == 0 else &"unit.spearman"
		1:
			return &"unit.swordsman" if col % 2 == 0 else &"unit.spearman"
		2:
			if col % 3 == 0:
				return &"unit.spearman"
			return &"unit.swordsman" if col % 2 == 0 else &"unit.cavalry"
		3:
			return &"unit.archer"
		_:
			return &"unit.crossbowman"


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
	var roster: MatchRoster = MatchRoster.create_default(players, size_id, BenchLib.BENCH_SEED, MatchRoster.TEAM_MODE_FFA)
	var map: TestValleyMap = packed.instantiate() as TestValleyMap
	var base_definition: MapDefinition = map.definition
	var generation_start: int = Time.get_ticks_usec()
	var definition: MapDefinition = MapGenerator.generate_for_match(
		BenchLib.BENCH_SEED, roster.size_id, players, base_definition
	)
	entry["map_generation_ms"] = BenchLib.round_metric(float(Time.get_ticks_usec() - generation_start) / 1000.0, 2)
	# Assign before entering the tree (same as NetworkMatchMapCache) so the scene
	# builds the generated map once instead of building the authored map first.
	map.definition = definition
	var rebuild_start: int = Time.get_ticks_usec()
	map.name = "PerfMap_%s" % String(scenario["id"])
	root.add_child(map)
	await process_frame
	entry["map_rebuild_ms"] = BenchLib.round_metric(float(Time.get_ticks_usec() - rebuild_start) / 1000.0, 2)
	var configure_start: int = Time.get_ticks_usec()
	var world := SkirmishWorld.new()
	world.name = "PerfWorld_%s" % String(scenario["id"])
	root.add_child(world)
	world.set_physics_process(false)
	# Baseline world options: fog + auto-attack on, AI on; a scenario may override
	# match_options keys or top-level ai_enabled. Both are recorded in metadata.
	var match_options: Dictionary = {"fog_of_war_enabled": true, "auto_attack_enabled": true}
	var scenario_options: Variant = scenario.get("match_options", null)
	if scenario_options is Dictionary:
		for key: Variant in (scenario_options as Dictionary).keys():
			match_options[key] = (scenario_options as Dictionary)[key]
	var ai_enabled: bool = bool(scenario.get("ai_enabled", true))
	world.configure(map, {}, match_options, roster)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	var spawn_result: Dictionary = _spawn_bench_load(
		world, map, world.get_active_player_ids(), int(scenario["units_per_player"]),
		int(scenario["buildings_per_player"]), String(scenario.get("spawn_mode", ""))
	)
	entry["spawned_units_per_player"] = int(spawn_result.get("units_per_player", 0))
	entry["spawned_units_total"] = int(spawn_result.get("units_total", 0))
	entry["spawned_buildings_per_player"] = int(spawn_result.get("buildings_per_player", 0))
	entry["spawned_buildings_total"] = int(spawn_result.get("buildings_total", 0))
	entry["world_configure_ms"] = BenchLib.round_metric(float(Time.get_ticks_usec() - configure_start) / 1000.0, 2)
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
	var recorded_options: Dictionary = match_options.duplicate(true)
	recorded_options["ai_enabled"] = ai_enabled
	entry["match_options"] = recorded_options
	entry["ai_enabled"] = ai_enabled
	if bool(scenario.get("snapshot", false)):
		entry["snapshot"] = _measure_snapshot(world, active)
	if bool(scenario.get("net_sync", false)):
		entry["net_sync"] = _measure_network_sync(world, roster, active)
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


func _measure_network_sync(world: SkirmishWorld, roster: MatchRoster, active: Array[int]) -> Dictionary:
	var slots: Array[int] = []
	for player_id: int in active:
		slots.append(player_id)
	var state_samples: Array[float] = []
	var resource_samples: Array[float] = []
	var key_ms: Array[float] = []
	var delta_ms: Array[float] = []
	var all_frame_samples: Array[float] = []
	var max_frame_bytes: int = 0
	var max_envelope_bytes: int = 0
	var total_keyframe_bytes: int = 0
	var keyframe_envelopes: int = 0
	var delta_envelopes: int = 0
	for iteration: int in range(3):
		var t: int = Time.get_ticks_usec()
		for slot: int in slots:
			SkirmishInterest.build_state(world, roster, slot)
		state_samples.append(float(Time.get_ticks_usec() - t) / 1000.0)
		t = Time.get_ticks_usec()
		for slot: int in slots:
			SkirmishInterest.collect_resource_records(world, slot)
		resource_samples.append(float(Time.get_ticks_usec() - t) / 1000.0)
		var sync := SkirmishViewSync.new()
		var elapsed: float = world.get_match_elapsed_seconds()
		t = Time.get_ticks_usec()
		var key_frames: Dictionary = sync.build_frames(
			1, 100 + iteration, elapsed, world, roster, slots, 0, 0, false
		)
		var key_ms_sample: float = float(Time.get_ticks_usec() - t) / 1000.0
		key_ms.append(key_ms_sample)
		all_frame_samples.append(key_ms_sample)
		var key_stats: Dictionary = _frame_bytes(key_frames, iteration == 0)
		max_frame_bytes = maxi(max_frame_bytes, int(key_stats["max_frame_bytes"]))
		max_envelope_bytes = maxi(max_envelope_bytes, int(key_stats["max_envelope_bytes"]))
		if iteration == 0:
			total_keyframe_bytes = int(key_stats["total_frame_bytes"])
			keyframe_envelopes = int(key_stats["envelopes"])
		for slot: int in slots:
			sync.handle_ack(slot, 1)
		world.advance(BenchLib.TICK_DELTA)
		t = Time.get_ticks_usec()
		var delta_frames: Dictionary = sync.build_frames(
			2, 101 + iteration, elapsed + BenchLib.TICK_DELTA, world, roster, slots, 0, 0, false
		)
		var delta_ms_sample: float = float(Time.get_ticks_usec() - t) / 1000.0
		delta_ms.append(delta_ms_sample)
		all_frame_samples.append(delta_ms_sample)
		var delta_stats: Dictionary = _frame_bytes(delta_frames, iteration == 0)
		max_frame_bytes = maxi(max_frame_bytes, int(delta_stats["max_frame_bytes"]))
		max_envelope_bytes = maxi(max_envelope_bytes, int(delta_stats["max_envelope_bytes"]))
		if iteration == 0:
			delta_envelopes = int(delta_stats["envelopes"])
	var all_summary: Dictionary = BenchLib.summarize(all_frame_samples)
	return {
		"viewers": slots.size(),
		"state_build_ms": _rounded_summary(BenchLib.summarize(state_samples)),
		"resource_collect_ms": _rounded_summary(BenchLib.summarize(resource_samples)),
		"keyframe_ms": _rounded_summary(BenchLib.summarize(key_ms)),
		"delta_ms": _rounded_summary(BenchLib.summarize(delta_ms)),
		"frame_build_ms": _rounded_summary(all_summary),
		"build_budget_ms": BenchLib.NET_FRAME_BUILD_BUDGET_MS,
		"build_verdict": BenchLib.evaluate_budget(all_summary, BenchLib.NET_FRAME_BUILD_BUDGET_MS),
		"keyframe_envelopes": keyframe_envelopes,
		"delta_envelopes": delta_envelopes,
		"total_keyframe_bytes": total_keyframe_bytes,
		"max_frame_bytes": max_frame_bytes,
		"max_envelope_bytes": max_envelope_bytes,
		"budget_bytes": int(BenchLib.COMPACT_FRAME_BUDGET_BYTES),
		"verdict": BenchLib.evaluate_value_budget(float(max_frame_bytes), BenchLib.COMPACT_FRAME_BUDGET_BYTES),
		"note": "compact SkirmishWire frames per viewer (keyframe + delta, 8p load); max_frame_bytes = header+chunk payload; envelope adds RPC variant overhead",
	}


func _frame_bytes(frames: Dictionary, count_totals: bool) -> Dictionary:
	var envelopes: int = 0
	var max_frame: int = 0
	var max_envelope: int = 0
	var total_frame: int = 0
	for raw_frames: Variant in frames.values():
		for raw_env: Variant in raw_frames as Array:
			var env: Dictionary = raw_env as Dictionary
			envelopes += 1
			var frame: PackedByteArray = env.get("f", PackedByteArray()) as PackedByteArray
			max_frame = maxi(max_frame, frame.size())
			if count_totals:
				total_frame += frame.size()
			max_envelope = maxi(max_envelope, var_to_bytes(env).size())
	return {
		"envelopes": envelopes, "max_frame_bytes": max_frame,
		"max_envelope_bytes": max_envelope, "total_frame_bytes": total_frame,
	}


func _run_route_scenario(scenario: Dictionary) -> Dictionary:
	var entry: Dictionary = {
		"id": String(scenario["id"]), "kind": "route", "status": "ok",
	}
	var bounds := Rect2(0.0, 0.0, 136.0, 124.0)
	var centers: Array[Vector2] = [
		Vector2(20, 20), Vector2(24, 100), Vector2(40, 64), Vector2(68, 18),
		Vector2(70, 104), Vector2(106, 24), Vector2(110, 104), Vector2(120, 62),
		Vector2(18, 60), Vector2(76, 60), Vector2(98, 72), Vector2(38, 36),
	]
	var radii: Array[float] = [4.0, 5.0, 4.5, 5.5, 4.0, 5.0, 4.5, 5.0, 4.0, 4.5, 5.5, 4.0]
	var planner := RoutePlanner.new()
	planner.configure(0.38, &"land", func(x: float, z: float) -> bool:
		# Two partial barriers with broad openings (river/ford style detours).
		if x >= 56.0 and x <= 59.0 and (z < 34.0 or z > 90.0):
			return true
		if x >= 86.0 and x <= 89.0 and (z < 28.0 or z > 82.0):
			return true
		var point := Vector2(x, z)
		for i: int in range(centers.size()):
			if point.distance_squared_to(centers[i]) <= radii[i] * radii[i]:
				return true
		return false
	)
	var grid_start: int = Time.get_ticks_usec()
	planner.ensure_grid(1, bounds, 0.3, 0.3)
	var grid_ms: float = float(Time.get_ticks_usec() - grid_start) / 1000.0
	var rng_points := RandomNumberGenerator.new()
	rng_points.seed = 424242
	var total_queries: int = int(scenario.get("queries", BenchLib.ROUTE_QUERIES))
	var warmup: int = int(scenario.get("warmup", 5))
	for _i: int in range(warmup):
		planner.find_path(_route_point(rng_points, bounds), _route_point(rng_points, bounds))
	var callbacks_before: int = planner.callback_evaluations
	var samples: Array[float] = []
	var ok_paths: int = 0
	var expansions_total: int = 0
	var waypoints_total: int = 0
	var edge_checks_total: int = 0
	for _i: int in range(total_queries):
		var from: Vector2 = _route_point(rng_points, bounds)
		var to: Vector2 = _route_point(rng_points, bounds)
		var start: int = Time.get_ticks_usec()
		var route: Dictionary = planner.find_path(from, to)
		samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
		if bool(route.get("ok", false)):
			ok_paths += 1
		expansions_total += planner.last_expansions
		edge_checks_total += planner.last_edge_checks
		waypoints_total += (route.get("waypoints", []) as Array).size()
	var summary: Dictionary = BenchLib.summarize(samples)
	var budget: float = float(scenario.get("budget_ms", BenchLib.ROUTE_QUERY_BUDGET_MS))
	entry["queries"] = total_queries
	entry["warmup"] = warmup
	entry["grid_cells"] = "%dx%d" % [planner.get_cols(), planner.get_rows()]
	entry["grid_build_ms"] = BenchLib.round_metric(grid_ms, 3)
	entry["callback_evaluations"] = planner.callback_evaluations - callbacks_before
	entry["avg_expansions"] = BenchLib.round_metric(float(expansions_total) / float(maxi(total_queries, 1)), 1)
	entry["avg_edge_checks"] = BenchLib.round_metric(float(edge_checks_total) / float(maxi(total_queries, 1)), 1)
	entry["avg_waypoints"] = BenchLib.round_metric(float(waypoints_total) / float(maxi(total_queries, 1)), 2)
	entry["ok_paths"] = ok_paths
	entry["timing"] = _rounded_summary(summary)
	entry["budget_ms"] = budget
	entry["verdict"] = BenchLib.evaluate_budget(summary, budget)
	entry["note"] = "RoutePlanner pure deterministic obstacle callable, 136x124 m, 0.3 m cells (world cell size); grid build is lazy (first route evaluates only needed cells)"
	return entry


func _route_point(rng: RandomNumberGenerator, bounds: Rect2) -> Vector2:
	return Vector2(
		rng.randf_range(bounds.position.x + 6.0, bounds.end.x - 6.0),
		rng.randf_range(bounds.position.y + 6.0, bounds.end.y - 6.0)
	)


func _run_map_prewarm_scenario(scenario: Dictionary) -> Dictionary:
	EventBus.reset()
	var entry: Dictionary = {
		"id": String(scenario["id"]), "kind": "map_prewarm", "status": "ok",
		"players": int(scenario.get("players", 4)),
		"size_id": String(scenario.get("size_id", "four")),
	}
	NetworkMatchMapCache.dispose()
	await process_frame
	var players: int = int(scenario.get("players", 4))
	var size_id: String = String(scenario.get("size_id", "four"))
	var roster: MatchRoster = MatchRoster.create_default(
		players, StringName(size_id), BenchLib.BENCH_SEED, MatchRoster.TEAM_MODE_FFA
	)
	var room_state: Dictionary = {
		"state": &"waiting", "mode": "skirmish", "roster": roster.to_dict(),
		"match_options": {"map_type_id": "mainland"},
	}
	var cold_start: int = Time.get_ticks_usec()
	var cold_map: TestValleyMap = NetworkMatchMapCache.prepare_for_room(root, room_state)
	var cold_ms: float = float(Time.get_ticks_usec() - cold_start) / 1000.0
	entry["cold_prepared"] = cold_map != null and NetworkMatchMapCache.has_prepared_for(room_state)
	var taken: TestValleyMap = NetworkMatchMapCache.take_for_room(room_state)
	if taken != null:
		taken.queue_free()
	await process_frame
	var warm_start: int = Time.get_ticks_usec()
	var warm_map: TestValleyMap = NetworkMatchMapCache.prepare_for_room(root, room_state)
	var warm_ms: float = float(Time.get_ticks_usec() - warm_start) / 1000.0
	entry["warm_prepared"] = warm_map != null and NetworkMatchMapCache.has_prepared_for(room_state)
	NetworkMatchMapCache.dispose()
	await process_frame
	var summary: Dictionary = BenchLib.summarize([cold_ms, warm_ms])
	entry["cold_ms"] = BenchLib.round_metric(cold_ms, 2)
	entry["warm_ms"] = BenchLib.round_metric(warm_ms, 2)
	entry["timing"] = _rounded_summary(summary)
	entry["budget_ms"] = 0.0
	entry["verdict"] = "unknown"
	entry["note"] = "cold = map generation + TestValleyMap rebuild; warm = cached deterministic MapDefinition + fresh presentation rebuild (definition cache in NetworkMatchMapCache)"
	return entry


func _run_map_matrix_scenario(scenario: Dictionary) -> Dictionary:
	EventBus.reset()
	var entry: Dictionary = {
		"id": String(scenario["id"]), "kind": "map_matrix", "status": "ok", "cases": [],
	}
	var totals: Array[float] = []
	var generation_total: float = 0.0
	var rebuild_total: float = 0.0
	for raw_case: Variant in scenario.get("cases", []) as Array:
		var case_info: Dictionary = raw_case as Dictionary
		var case_id: String = String(case_info.get("id", "map"))
		var players: int = int(case_info.get("players", 4))
		var size_id: String = String(case_info.get("size_id", "four"))
		var map_type: String = String(case_info.get("map_type", "mainland"))
		var roster: MatchRoster = MatchRoster.create_default(
			players, StringName(size_id), BenchLib.BENCH_SEED, MatchRoster.TEAM_MODE_FFA
		)
		var generation_start: int = Time.get_ticks_usec()
		var definition: MapDefinition = MapGenerator.generate_for_match(
			BenchLib.BENCH_SEED, roster.size_id, players, null, StringName(map_type)
		)
		var generation_ms: float = float(Time.get_ticks_usec() - generation_start) / 1000.0
		if definition == null:
			entry["cases"].append({
				"id": case_id, "size_id": size_id, "players": players,
				"map_type": map_type, "status": "unavailable",
			})
			continue
		var packed: PackedScene = load(BenchLib.MAP_SCENE_PATH) as PackedScene
		var map: TestValleyMap = packed.instantiate() as TestValleyMap
		map.definition = definition
		map.name = "PerfMapMatrix_%s" % case_id
		var rebuild_start: int = Time.get_ticks_usec()
		root.add_child(map)
		await process_frame
		var rebuild_ms: float = float(Time.get_ticks_usec() - rebuild_start) / 1000.0
		var resource_count: int = definition.forest_centers.size()
		var total_ms: float = generation_ms + rebuild_ms
		generation_total += generation_ms
		rebuild_total += rebuild_ms
		totals.append(total_ms)
		entry["cases"].append({
			"id": case_id, "status": "ok", "size_id": size_id,
			"players": players, "map_type": map_type,
			"spawns": definition.spawn_points.size(),
			"forest_zones": resource_count,
			"map_generation_ms": BenchLib.round_metric(generation_ms, 2),
			"map_rebuild_ms": BenchLib.round_metric(rebuild_ms, 2),
			"total_ms": BenchLib.round_metric(total_ms, 2),
		})
		root.remove_child(map)
		map.queue_free()
		await process_frame
	var summary: Dictionary = BenchLib.summarize(totals)
	entry["timing"] = _rounded_summary(summary)
	entry["total_generation_ms"] = BenchLib.round_metric(generation_total, 2)
	entry["total_rebuild_ms"] = BenchLib.round_metric(rebuild_total, 2)
	entry["budget_ms"] = 0.0
	entry["verdict"] = "unknown"
	entry["note"] = "per-case MapGenerator.generate_for_match + TestValleyMap._ready rebuild on clean HEAD maps; report-only (no hard map budget)"
	EventBus.reset()
	return entry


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
