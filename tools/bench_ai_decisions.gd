extends SceneTree
## Headless AI decision-cost probe. Boots a real local skirmish (all-AI by
## default) with N players, advances the authoritative world at the fixed
## 30 Hz tick for AI_BENCH_SECONDS simulated seconds and reports per-AI-tick
## cost (max/p95/p99/avg), per-world-tick AI burst, the worst decision phases
## and a deterministic state fingerprint (same seed => same hash).
##
## Usage:
##   AI_BENCH_PLAYERS=8 AI_BENCH_SECONDS=600 godot --headless --path . \
##     --script res://tools/bench_ai_decisions.gd
## Env: AI_BENCH_PLAYERS (2..8), AI_BENCH_SECONDS, AI_BENCH_SEED,
##      AI_BENCH_MAP_TYPE (e.g. sea, island; default lobby map type),
##      AI_BENCH_HUMAN=1 (seat 1 idle human, fog on), AI_BENCH_SIZE (map size id),
##      AI_BENCH_LABEL, AI_BENCH_NO_PROFILE=1 (fingerprint-only, no timers).

const BenchLib: GDScript = preload("res://tools/bench_lib.gd")
const ProfilerScript = preload("res://scripts/ai/ai_decision_profiler.gd")
const TICK_DELTA: float = 1.0 / 30.0
const BOOT_SETTLE_FRAMES: int = 6
const SPIKE_THRESHOLD_MS: float = 8.0

var _players: int = 2
var _seconds: float = 300.0
var _seed: int = 4242
var _human: bool = false
var _size_id: StringName = &""
var _label: String = "run"
var _profile_enabled: bool = true
var _window_seconds: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _env_int(key: String, fallback: int) -> int:
	var text: String = OS.get_environment(key).strip_edges()
	return int(text) if text.is_valid_int() else fallback


func _read_env() -> void:
	_players = clampi(_env_int("AI_BENCH_PLAYERS", 2), 2, 8)
	_seconds = float(maxi(_env_int("AI_BENCH_SECONDS", 300), 5))
	_seed = _env_int("AI_BENCH_SEED", 4242)
	_human = OS.get_environment("AI_BENCH_HUMAN").strip_edges() == "1"
	_profile_enabled = OS.get_environment("AI_BENCH_NO_PROFILE").strip_edges() != "1"
	var size_text: String = OS.get_environment("AI_BENCH_SIZE").strip_edges()
	if not size_text.is_empty():
		_size_id = StringName(size_text)
	elif _players <= 2:
		_size_id = MapSizePreset.ID_DUEL
	elif _players <= 4:
		_size_id = MapSizePreset.ID_FOUR
	elif _players <= 6:
		_size_id = MapSizePreset.ID_SIX
	else:
		_size_id = MapSizePreset.ID_EIGHT
	var label_text: String = OS.get_environment("AI_BENCH_LABEL").strip_edges()
	if not label_text.is_empty():
		_label = label_text
	_window_seconds = maxi(_env_int("AI_BENCH_WINDOW_SECONDS", 0), 0)


func _prepare_plan() -> bool:
	LocalSkirmishState.clear()
	MatchSetupState.reset()
	var model := LocalLobbyModel.new()
	if not model.set_map_size(_size_id) or not model.set_player_count(_players):
		return false
	var map_type: String = OS.get_environment("AI_BENCH_MAP_TYPE").strip_edges()
	if not map_type.is_empty() and not model.set_map_type(StringName(map_type)):
		return false
	model.set_team_mode(MatchRoster.TEAM_MODE_FFA)
	var nations: Array[StringName] = NationRegistry.get_nation_ids()
	for slot: int in range(1, _players + 1):
		model.set_slot_nation(slot, nations[(slot - 1) % nations.size()])
	model.set_seed(_seed)
	if not _human:
		model.set_all_ai_mode(true)
	LocalSkirmishState.prepare(model.build_match_plan())
	return true


func _run() -> void:
	_read_env()
	EventBus.reset()
	if not _prepare_plan():
		print("AI_BENCH_FAIL reason=plan")
		quit(1)
		return
	var packed: PackedScene = load(BenchLib.MATCH_SCENE_PATH) as PackedScene
	var match_scene: Node = packed.instantiate() if packed != null else null
	if match_scene == null:
		print("AI_BENCH_FAIL reason=scene")
		quit(1)
		return
	# Boot frames must not advance the simulation: their physics tick count
	# depends on wall-clock load time and would make the fingerprint drift.
	Engine.time_scale = 0.0
	root.add_child(match_scene)
	for _index: int in range(BOOT_SETTLE_FRAMES):
		await process_frame
	var world: SkirmishWorld = match_scene.call("get_world") as SkirmishWorld
	if world == null:
		print("AI_BENCH_FAIL reason=world")
		quit(1)
		return
	world.set_physics_process(false)
	Engine.time_scale = 1.0
	# Stop presentation work: the probe only measures the authoritative tick.
	match_scene.process_mode = Node.PROCESS_MODE_DISABLED
	world.process_mode = Node.PROCESS_MODE_ALWAYS
	if not world.is_match_started():
		world.start_match()
	var mass: int = _env_int("AI_BENCH_MASS", 0)
	if mass > 0:
		_spawn_mass_clash(world, mass)
	var controllers: Dictionary = world.get_ai_controllers()
	var profilers: Dictionary = {}
	if OS.get_environment("AI_BENCH_LEGACY").strip_edges() == "1":
		for raw_id: Variant in controllers.keys():
			(controllers[raw_id] as SkirmishAiController)._order_gate().enabled = false
	if _profile_enabled:
		for raw_id: Variant in controllers.keys():
			var profiler: ProfilerScript = ProfilerScript.new()
			(controllers[raw_id] as SkirmishAiController)._profiler = profiler
			profilers[int(raw_id)] = profiler
	print("AI_BENCH_START label=%s players=%d ai=%d size=%s seed=%d human=%s seconds=%.0f" % [
		_label, _players, controllers.size(), _size_id, _seed, str(_human), _seconds,
	])
	var ticks: int = int(_seconds / TICK_DELTA)
	var window_ticks: int = int(float(_window_seconds) / TICK_DELTA) if _window_seconds > 0 else 0
	var win_world: Array[float] = []
	var win_burst: Array[float] = []
	var win_start_sim: float = 0.0
	var world_ms: Array[float] = []
	var ai_burst_ms: Array[float] = []
	var wall_start: int = Time.get_ticks_msec()
	for tick: int in range(ticks):
		var before_counts: Dictionary = _profiler_counts(profilers)
		var start: int = Time.get_ticks_usec()
		world.advance(TICK_DELTA)
		var elapsed_ms: float = float(Time.get_ticks_usec() - start) / 1000.0
		var burst_ms: float = _profiler_new_total(profilers, before_counts)
		world_ms.append(elapsed_ms)
		ai_burst_ms.append(burst_ms)
		win_world.append(elapsed_ms)
		win_burst.append(burst_ms)
		if window_ticks > 0 and ((tick + 1) % window_ticks == 0 or tick + 1 == ticks):
			_report_window(world, profilers, win_world, win_burst, win_start_sim, float(tick + 1) * TICK_DELTA)
			win_world.clear()
			win_burst.clear()
			win_start_sim = float(tick + 1) * TICK_DELTA
			for raw_prof: Variant in profilers.values():
				(raw_prof as ProfilerScript).phases.clear()
		if world.is_match_over():
			print("AI_BENCH_MATCH_OVER tick=%d" % tick)
			break
	var wall_ms: int = Time.get_ticks_msec() - wall_start
	_report(world, profilers, world_ms, ai_burst_ms, wall_ms)
	if OS.get_environment("AI_BENCH_WORLD_PROBES").strip_edges() == "1":
		_world_phase_probes(world)
	if OS.get_environment("AI_BENCH_ROUTE_PROBE").strip_edges() == "1":
		_route_probe(world)
	quit(0)


## Read-only split of a single AI-style move route cost: reachable destination
## resolution vs grid route planning, from each AI fighter to every enemy TC.
func _route_probe(world: SkirmishWorld) -> void:
	var resolve_ms: Array[float] = []
	var route_ms: Array[float] = []
	var expansions: Array[float] = []
	var astar_ms: Array[float] = []
	var pull_ms: Array[float] = []
	var line_calls: Array[float] = []
	var edge_checks: Array[float] = []
	var no_path: int = 0
	var targets: Array[Vector3] = []
	for player_id: int in world.get_active_player_ids():
		for building: BuildingEntity in world.get_buildings(player_id):
			if building.definition != null and building.definition.building_id == &"building.town_center":
				targets.append(building.global_position + Vector3(6.0, 0.0, 6.0))
	for player_id: int in world.get_active_player_ids():
		var sampled: int = 0
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if unit.is_worker() or unit.is_naval() or sampled >= 3:
				continue
			sampled += 1
			var from := Vector2(unit.global_position.x, unit.global_position.z)
			for target: Vector3 in targets:
				var t0: int = Time.get_ticks_usec()
				var resolved: Vector3 = world.resolve_reachable_destination(from, Vector2(target.x, target.z))
				var t1: int = Time.get_ticks_usec()
				var route: Dictionary = world._find_unit_route(from, Vector2(resolved.x, resolved.z))
				var t2: int = Time.get_ticks_usec()
				resolve_ms.append(float(t1 - t0) / 1000.0)
				route_ms.append(float(t2 - t1) / 1000.0)
				var route_expansions: float = float(world.get_last_route_expansions())
				expansions.append(route_expansions)
				if route_expansions > 0.0:
					var planner: RoutePlanner = world._navigation._get_route_planner(
						SkirmishWorld.UNIT_BODY_RADIUS, &"land"
					)
					astar_ms.append(float(planner.last_astar_us) / 1000.0)
					pull_ms.append(float(planner.last_pull_us) / 1000.0)
					line_calls.append(float(planner.last_line_clear_calls))
					edge_checks.append(float(planner.last_edge_checks))
				if bool(route.get("no_path", false)):
					no_path += 1
	var rs: Dictionary = BenchLib.summarize(resolve_ms)
	var ro: Dictionary = BenchLib.summarize(route_ms)
	var es: Dictionary = BenchLib.summarize(expansions)
	print("AI_BENCH_ROUTE samples=%d no_path=%d resolve_avg=%.3f resolve_max=%.3f route_avg=%.3f route_max=%.3f exp_avg=%.0f exp_max=%.0f" % [
		route_ms.size(), no_path, float(rs.get("avg_ms", 0.0)), float(rs.get("max_ms", 0.0)),
		float(ro.get("avg_ms", 0.0)), float(ro.get("max_ms", 0.0)),
		float(es.get("avg_ms", 0.0)), float(es.get("max_ms", 0.0)),
	])
	var asum: Dictionary = BenchLib.summarize(astar_ms)
	var psum: Dictionary = BenchLib.summarize(pull_ms)
	var lsum: Dictionary = BenchLib.summarize(line_calls)
	var esum: Dictionary = BenchLib.summarize(edge_checks)
	print("AI_BENCH_ROUTE_DETAIL samples=%d astar_avg=%.3f astar_max=%.3f pull_avg=%.3f pull_max=%.3f lines_avg=%.1f lines_max=%.0f edges_avg=%.1f edges_max=%.0f" % [
		astar_ms.size(), float(asum.get("avg_ms", 0.0)), float(asum.get("max_ms", 0.0)),
		float(psum.get("avg_ms", 0.0)), float(psum.get("max_ms", 0.0)),
		float(lsum.get("avg_ms", 0.0)), float(lsum.get("max_ms", 0.0)),
		float(esum.get("avg_ms", 0.0)), float(esum.get("max_ms", 0.0)),
	])


## 1000v1000-style clash: [param per_side] infantry/archers per side for the
## first two seats, mirrored around the map centre (bench_1000v1000 layout).
func _spawn_mass_clash(world: SkirmishWorld, per_side: int) -> void:
	var bounds: Rect2 = world.get_bounds()
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var cols: int = 50
	var active: Array[int] = world.get_active_player_ids()
	for slot: int in range(2):
		var side: float = -1.0 if slot == 0 else 1.0
		for index: int in range(per_side):
			var row: int = int(index / cols)
			var col: int = index % cols
			var unit_id: StringName = &"unit.archer" if row >= 12 else (
				&"unit.swordsman" if (row + col) % 2 == 0 else &"unit.spearman"
			)
			var x: float = clampf(center.x + side * (2.8 + float(row) * 0.95), bounds.position.x + 1.0, bounds.end.x - 1.0)
			var z: float = clampf(center.y + float(col) * 0.95 - 23.3, bounds.position.y + 1.0, bounds.end.y - 1.0)
			world._spawn_unit(active[slot], unit_id, Vector3(x, 0.0, z))


func _profiler_counts(profilers: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	for raw_id: Variant in profilers.keys():
		counts[raw_id] = (profilers[raw_id] as ProfilerScript).tick_samples_ms.size()
	return counts


## Sum of AI tick samples recorded since [param before_counts] (one world tick).
func _profiler_new_total(profilers: Dictionary, before_counts: Dictionary) -> float:
	var total: float = 0.0
	for raw_id: Variant in profilers.keys():
		var samples: Array[float] = (profilers[raw_id] as ProfilerScript).tick_samples_ms
		for index: int in range(int(before_counts.get(raw_id, 0)), samples.size()):
			total += samples[index]
	return total


func _report(
	world: SkirmishWorld, profilers: Dictionary, world_ms: Array[float],
	ai_burst_ms: Array[float], wall_ms: int
) -> void:
	var per_ai: Array[float] = []
	var merged: Dictionary = {}
	for raw: Variant in profilers.values():
		var profiler: ProfilerScript = raw as ProfilerScript
		for sample: float in profiler.tick_samples_ms:
			if sample > 0.05:
				per_ai.append(sample)
		for raw_phase: Variant in profiler.phases.keys():
			var entry: Dictionary = profiler.phases[raw_phase] as Dictionary
			var into: Dictionary = merged.get(raw_phase, {"sum_ms": 0.0, "max_ms": 0.0, "count": 0}) as Dictionary
			into["sum_ms"] = float(into["sum_ms"]) + float(entry["sum_ms"])
			into["max_ms"] = maxf(float(into["max_ms"]), float(entry["max_ms"]))
			into["count"] = int(into["count"]) + int(entry["count"])
			merged[raw_phase] = into
	var ai_summary: Dictionary = BenchLib.summarize(per_ai)
	var burst_summary: Dictionary = BenchLib.summarize(ai_burst_ms)
	var world_summary: Dictionary = BenchLib.summarize(world_ms)
	var spikes: int = 0
	for sample: float in ai_burst_ms:
		if sample > SPIKE_THRESHOLD_MS:
			spikes += 1
	var units: int = 0
	for player_id: int in world.get_active_player_ids():
		units += world.get_units(player_id).size()
	print("AI_BENCH_WORLD label=%s ticks=%d wall_ms=%d units=%d tick_avg=%.3f tick_p95=%.3f tick_p99=%.3f tick_max=%.3f" % [
		_label, world_ms.size(), wall_ms, units, float(world_summary.get("avg_ms", 0.0)),
		float(world_summary.get("p95_ms", 0.0)), _percentile(world_ms, 0.99), float(world_summary.get("max_ms", 0.0)),
	])
	print("AI_BENCH_DECISION label=%s active_samples=%d avg=%.3f p95=%.3f p99=%.3f max=%.3f" % [
		_label, per_ai.size(), float(ai_summary.get("avg_ms", 0.0)), float(ai_summary.get("p95_ms", 0.0)),
		_percentile(per_ai, 0.99), float(ai_summary.get("max_ms", 0.0)),
	])
	print("AI_BENCH_BURST label=%s per_world_tick_avg=%.3f p95=%.3f p99=%.3f max=%.3f ticks_over_%.0fms=%d" % [
		_label, float(burst_summary.get("avg_ms", 0.0)), float(burst_summary.get("p95_ms", 0.0)),
		_percentile(ai_burst_ms, 0.99), float(burst_summary.get("max_ms", 0.0)), SPIKE_THRESHOLD_MS, spikes,
	])
	var rows: Array[Dictionary] = []
	for raw_phase: Variant in merged.keys():
		var entry: Dictionary = merged[raw_phase] as Dictionary
		rows.append({
			"phase": raw_phase, "max_ms": float(entry["max_ms"]), "sum_ms": float(entry["sum_ms"]),
			"avg_ms": float(entry["sum_ms"]) / float(maxi(int(entry["count"]), 1)), "count": int(entry["count"]),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["max_ms"]) > float(b["max_ms"]))
	for index: int in range(mini(rows.size(), int(OS.get_environment("AI_BENCH_PHASE_ROWS")) if OS.get_environment("AI_BENCH_PHASE_ROWS").is_valid_int() else 16)):
		var row: Dictionary = rows[index]
		print("AI_BENCH_PHASE label=%s phase=%s max=%.3f avg=%.3f sum=%.1f count=%d" % [
			_label, String(row["phase"]), float(row["max_ms"]), float(row["avg_ms"]),
			float(row["sum_ms"]), int(row["count"]),
		])
	print("AI_BENCH_FINGERPRINT label=%s %s" % [_label, str(_fingerprint(world))])



func _report_window(
	world: SkirmishWorld, profilers: Dictionary, win_world: Array[float],
	win_burst: Array[float], t0: float, t1: float
) -> void:
	if win_world.is_empty():
		return
	var ws: Dictionary = BenchLib.summarize(win_world)
	var bs: Dictionary = BenchLib.summarize(win_burst)
	var units: int = 0
	var buildings: int = 0
	for player_id: int in world.get_active_player_ids():
		units += world.get_units(player_id).size()
		buildings += world.get_buildings(player_id).size()
	var over8: int = 0
	for sample: float in win_burst:
		if sample > SPIKE_THRESHOLD_MS:
			over8 += 1
	print("AI_BENCH_WIN label=%s t0=%.0f t1=%.0f units=%d buildings=%d tick_avg=%.3f tick_p95=%.3f tick_max=%.3f burst_avg=%.3f burst_p95=%.3f burst_max=%.3f over8=%d" % [
		_label, t0, t1, units, buildings,
		float(ws.get("avg_ms", 0.0)), float(ws.get("p95_ms", 0.0)), float(ws.get("max_ms", 0.0)),
		float(bs.get("avg_ms", 0.0)), float(bs.get("p95_ms", 0.0)), float(bs.get("max_ms", 0.0)), over8,
	])
	var merged: Dictionary = {}
	for raw: Variant in profilers.values():
		var profiler: ProfilerScript = raw as ProfilerScript
		for raw_phase: Variant in profiler.phases.keys():
			var entry: Dictionary = profiler.phases[raw_phase] as Dictionary
			var into: Dictionary = merged.get(raw_phase, {"sum_ms": 0.0, "max_ms": 0.0, "count": 0}) as Dictionary
			into["sum_ms"] = float(into["sum_ms"]) + float(entry["sum_ms"])
			into["max_ms"] = maxf(float(into["max_ms"]), float(entry["max_ms"]))
			into["count"] = int(into["count"]) + int(entry["count"])
			merged[raw_phase] = into
	var rows: Array[Dictionary] = []
	for raw_phase: Variant in merged.keys():
		var entry2: Dictionary = merged[raw_phase] as Dictionary
		rows.append({
			"phase": raw_phase, "sum_ms": float(entry2["sum_ms"]), "max_ms": float(entry2["max_ms"]),
			"count": int(entry2["count"]),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["sum_ms"]) > float(b["sum_ms"]))
	var sum_rows: Array[Dictionary] = rows.duplicate()
	sum_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["sum_ms"]) > float(b["sum_ms"]))
	for index: int in range(mini(sum_rows.size(), 8)):
		var row: Dictionary = sum_rows[index]
		print("AI_BENCH_WIN_PHASE label=%s t1=%.0f phase=%s sum=%.1f max=%.3f count=%d" % [
			_label, t1, String(row["phase"]), float(row["sum_ms"]), float(row["max_ms"]), int(row["count"]),
		])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["max_ms"]) > float(b["max_ms"]))
	for index: int in range(mini(rows.size(), 8)):
		var row: Dictionary = rows[index]
		print("AI_BENCH_WIN_MAX label=%s t1=%.0f phase=%s max=%.3f sum=%.1f count=%d" % [
			_label, t1, String(row["phase"]), float(row["max_ms"]), float(row["sum_ms"]), int(row["count"]),
		])


func _world_phase_probes(world: SkirmishWorld) -> void:
	var units: Array[SkirmishUnitEntity] = []
	var tasks: Dictionary = {}
	var total_buildings: int = 0
	for player_id: int in world.get_active_player_ids():
		total_buildings += world.get_buildings(player_id).size()
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			units.append(unit)
			var task_name: String = String(unit._task)
			tasks[task_name] = int(tasks.get(task_name, 0)) + 1
	var node_counts: Dictionary = {}
	for node: ResourceNodeEntity in world.get_resource_nodes():
		var kind: String = String(node.resource_kind)
		node_counts[kind] = int(node_counts.get(kind, 0)) + 1
	print("AI_BENCH_PROBE_STATE units=%d buildings=%d tasks=%s nodes=%s order_queues=%d command_orders=%d attack_routes=%d move_stall=%d" % [
		units.size(), total_buildings, str(tasks), str(node_counts),
		(world.get("_order_queues") as Dictionary).size(),
		(world.get("_command_orders") as Dictionary).size(),
		(world.get("_attack_route_targets") as Dictionary).size(),
		(world.get("_move_stall_time") as Dictionary).size(),
	])
	var delta: float = 1.0 / 30.0
	var iters: int = 5
	_time_probe("world_advance", iters, func() -> void: world.advance(delta))
	_time_probe("world_tick_units", iters, func() -> void: world.call("_tick_units", delta))
	_time_probe("world_resolve_unit_spacing", iters, func() -> void: world._resolve_unit_spacing(units))
	_time_probe("world_tick_auto_attack", iters, func() -> void: world.call("_tick_auto_attack", units))
	_time_probe("world_resolve_units_inside_buildings", iters, func() -> void: world.call("_resolve_units_inside_solid_buildings"))
	_time_probe("world_enforce_bounds", iters, func() -> void: world.enforce_world_bounds(true))
	_time_probe("world_tick_move_tasks", iters, func() -> void:
		for unit: SkirmishUnitEntity in units:
			if unit._state != null and unit._state._is_alive and unit._task == SkirmishUnitEntity.TASK_MOVE:
				world.call("_tick_move_task", unit, delta)
	)
	_time_probe("world_tick_attack_tasks", iters, func() -> void:
		for unit: SkirmishUnitEntity in units:
			if unit._state != null and unit._state._is_alive and unit._task == SkirmishUnitEntity.TASK_ATTACK:
				world.call("_tick_attack_task", unit, delta)
	)
	_time_probe("world_tick_resource_nodes", iters, func() -> void: world.call("_tick_resource_nodes", delta))
	_time_probe("world_tick_production", iters, func() -> void: world.call("_tick_production", delta))
	_time_probe("world_tick_fields", iters, func() -> void: world.call("_tick_fields", delta))
	_time_probe("world_tick_towers", iters, func() -> void: world.call("_tick_towers", delta))
	_time_probe("world_tick_income", iters, func() -> void: world.call("_tick_income", delta))
	_time_probe("world_tick_workers", iters, func() -> void:
		for unit: SkirmishUnitEntity in units:
			if unit._state == null or not unit._state._is_alive or not unit._is_worker_cached:
				continue
			if unit._task == SkirmishUnitEntity.TASK_GATHER or unit._task == SkirmishUnitEntity.TASK_DELIVER \
					or unit._task == SkirmishUnitEntity.TASK_BUILD or unit._task == SkirmishUnitEntity.TASK_REPAIR \
					or unit._task == SkirmishUnitEntity.TASK_DEMOLISH or unit._task == SkirmishUnitEntity.TASK_PLANT:
				world._worker_service.tick_worker(unit, delta)
	)
	_time_probe("world_tick_research", iters, func() -> void: world.call("_tick_research", delta))
	_time_probe("world_tick_age_advance", iters, func() -> void: world.call("_tick_age_advance", delta))
	_time_probe("world_tick_upgrades", iters, func() -> void: world.call("_tick_upgrades", delta))
	_time_probe("world_tick_gates", iters, func() -> void: world.call("_tick_gates", delta))
	_time_probe("world_tick_garrison_alarm", iters, func() -> void: world.call("_tick_garrison_alarm", delta))
	_time_probe("world_tick_combat_morale", iters, func() -> void: world.call("_tick_combat_morale", delta))
	_time_probe("world_tick_healing", iters, func() -> void: world.call("_tick_healing", delta))
	_time_probe("world_sync_carried_livestock", iters, func() -> void: world.call("_sync_carried_livestock_nodes", units))
	for service_key: String in ["_hero_ranged_service", "_hero_skill_service", "_hero_rpg_service", "_conversion_service"]:
		var svc: Variant = world.get(service_key)
		if svc != null and svc is Object and (svc as Object).has_method("tick"):
			_time_probe("world%s_tick" % service_key, iters, func() -> void: (svc as Object).call("tick", delta))
		elif svc != null and svc is Object and (svc as Object).has_method("advance"):
			_time_probe("world%s_advance" % service_key, iters, func() -> void: (svc as Object).call("advance", delta))
	var territory: Variant = world.get("_territory_service")
	if territory != null and territory is Object and (territory as Object).has_method("tick"):
		_time_probe("world_territory_tick", iters, func() -> void: (territory as Object).call("tick", delta))
	var vis: Variant = world.get("_visibility")
	if vis != null and (vis as Object).has_method("tick_cadence"):
		_time_probe("world_visibility_cadence", iters, func() -> void: (vis as Object).call("tick_cadence"))
	var nav: Variant = world.get("_navigation")
	if nav != null and nav is Object and (nav as Object).has_method("invalidate_routes"):
		_time_probe("world_route_mask_sync_after_invalidate", 3, func() -> void:
			(nav as Object).call("invalidate_routes")
			(nav as Object).call("_get_route_planner", SkirmishWorld.UNIT_BODY_RADIUS, &"land")
		)
	var ai_manager: Variant = world.get("_ai_manager")
	if ai_manager != null and ai_manager is Object and (ai_manager as Object).has_method("advance"):
		_time_probe("world_ai_manager_advance", iters, func() -> void: (ai_manager as Object).call("advance", delta))
	var queues: Variant = world.get("_order_queues")
	if queues is Dictionary and not (queues as Dictionary).is_empty():
		_time_probe("world_advance_idle_order_queues", iters, func() -> void: world.call("_advance_idle_order_queues", units))
	var orders: Variant = world.get("_command_orders")
	if orders is Dictionary and not (orders as Dictionary).is_empty():
		_time_probe("world_tick_command_orders", iters, func() -> void: world.call("_tick_command_orders", units))


func _time_probe(label: String, iterations: int, action: Callable) -> void:
	var samples: Array[float] = []
	for _index: int in range(iterations):
		var start: int = Time.get_ticks_usec()
		action.call()
		samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
	var summary: Dictionary = BenchLib.summarize(samples)
	print("AI_BENCH_WORLD_PROBE label=%s probe=%s avg=%.3f p95=%.3f max=%.3f" % [
		_label, label, float(summary.get("avg_ms", 0.0)),
		float(summary.get("p95_ms", 0.0)), float(summary.get("max_ms", 0.0)),
	])

func _percentile(samples: Array[float], fraction: float) -> float:
	if samples.is_empty():
		return 0.0
	var sorted: Array[float] = samples.duplicate()
	sorted.sort()
	return sorted[clampi(int(ceil(fraction * float(sorted.size()))) - 1, 0, sorted.size() - 1)]


func _fingerprint(world: SkirmishWorld) -> Dictionary:
	var accumulator: int = 2166136261
	var units: int = 0
	var buildings: int = 0
	for player_id: int in world.get_active_player_ids():
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			units += 1
			var pos: Vector3 = unit.position
			for value: float in [float(unit.entity_id), pos.x, pos.z, unit.get_health()]:
				accumulator = ((accumulator ^ int(round(value * 1000.0))) * 16777619) & 0x7fffffff
		for building: BuildingEntity in world.get_buildings(player_id):
			buildings += 1
			accumulator = ((accumulator ^ building.entity_id) * 16777619) & 0x7fffffff
		var resources: Dictionary = world.get_player_resources(player_id)
		for key: String in ["wood", "stone", "gold", "food"]:
			accumulator = ((accumulator ^ int(resources.get(key, 0))) * 16777619) & 0x7fffffff
	return {"units": units, "buildings": buildings, "state_hash": accumulator}
