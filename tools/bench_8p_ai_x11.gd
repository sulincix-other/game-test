extends SceneTree
## Rendered 8-player all-AI skirmish frame benchmark (X11 + real renderer).
## Boots a real all-AI match via the lobby plan, simulates BENCH_SECONDS
## headlessly to reach an early/mid-match state, then measures real rendered
## frames with the normal match presentation (camera, HUD, animations, effects).
##
## Usage:
##   DISPLAY=:2 godot --path . --windowed --resolution 1280x720 \
##       --script res://tools/bench_8p_ai_x11.gd
## Env: BENCH_SECONDS (sim warmup, default 240), BENCH_FRAMES (default 120),
##   BENCH_SETTLE (default 8), BENCH_PLAYERS (default 8), BENCH_SIZE (eight),
##   BENCH_MAP_TYPE (mainland), BENCH_SEED (4242), BENCH_LABEL,
##   BENCH_AI_PROFILE, BENCH_SHOT_PATH, BENCH_FRAME_BREAKDOWN=1,
##   BENCH_FOCUS=home|center (camera focus, default keep match camera).

const BenchLib: GDScript = preload("res://tools/bench_lib.gd")
const ProfilerScript = preload("res://scripts/ai/ai_decision_profiler.gd")
const TICK_DELTA: float = 1.0 / 30.0
const TEMP_SETTINGS_PATH: String = "/tmp/opencode/bench_8p_ai_x11_settings.cfg"
const BOOT_SETTLE_FRAMES: int = 8

var _seconds: float = 240.0
var _frames: int = 120
var _settle: int = 8
var _players: int = 8
var _size_id: StringName = MapSizePreset.ID_EIGHT
var _map_type: StringName = &"mainland"
var _seed: int = 4242
var _label: String = "run"
var _profile_id: StringName = &""
var _shot_path: String = ""
var _frame_breakdown: bool = false
var _focus: String = ""
var _frame_wait_mode: String = ""
var _process_start_usec: int = 0
var _process_end_usec: int = 0


class _ProcessMarker:
	extends Node
	var target: Object = null
	var field: StringName = &""
	var active: bool = false
	func _process(_delta: float) -> void:
		if active and target != null:
			target.set(field, Time.get_ticks_usec())


func _initialize() -> void:
	call_deferred("_run")


func _env_int(key: String, fallback: int) -> int:
	var text: String = OS.get_environment(key).strip_edges()
	return int(text) if text.is_valid_int() else fallback


func _read_env() -> void:
	_seconds = float(maxi(_env_int("BENCH_SECONDS", 240), 0))
	_frames = maxi(_env_int("BENCH_FRAMES", 120), 1)
	_settle = maxi(_env_int("BENCH_SETTLE", 8), 0)
	_players = clampi(_env_int("BENCH_PLAYERS", 8), 2, 8)
	_seed = _env_int("BENCH_SEED", 4242)
	var size_text: String = OS.get_environment("BENCH_SIZE").strip_edges()
	if not size_text.is_empty():
		_size_id = StringName(size_text)
	var map_text: String = OS.get_environment("BENCH_MAP_TYPE").strip_edges()
	if not map_text.is_empty():
		_map_type = StringName(map_text)
	var label_text: String = OS.get_environment("BENCH_LABEL").strip_edges()
	if not label_text.is_empty():
		_label = label_text
	var profile_text: String = OS.get_environment("BENCH_AI_PROFILE").strip_edges()
	if not profile_text.is_empty():
		_profile_id = StringName(profile_text)
	_shot_path = OS.get_environment("BENCH_SHOT_PATH").strip_edges()
	if _shot_path.is_empty():
		_shot_path = "/tmp/opencode/bench_8p_ai_%s.png" % _label
	_frame_breakdown = OS.get_environment("BENCH_FRAME_BREAKDOWN").strip_edges() == "1"
	_focus = OS.get_environment("BENCH_FOCUS").strip_edges().to_lower()
	_frame_wait_mode = OS.get_environment("BENCH_FRAME_WAIT").strip_edges().to_lower()
	if _frame_wait_mode.is_empty() and DisplayServer.get_name() == "headless":
		_frame_wait_mode = "process"


func _prepare_plan() -> bool:
	LocalSkirmishState.clear()
	MatchSetupState.reset()
	var model := LocalLobbyModel.new()
	if not model.set_map_size(_size_id) or not model.set_player_count(_players):
		return false
	if not model.set_map_type(_map_type):
		return false
	model.set_team_mode(MatchRoster.TEAM_MODE_FFA)
	if not String(_profile_id).is_empty():
		model.set_ai_profile(_profile_id)
	var nations: Array[StringName] = NationRegistry.get_nation_ids()
	for slot: int in range(1, _players + 1):
		model.set_slot_nation(slot, nations[(slot - 1) % nations.size()])
	model.set_seed(_seed)
	model.set_all_ai_mode(true)
	LocalSkirmishState.prepare(model.build_match_plan())
	return true


func _active_players(world: Node) -> Array[int]:
	var raw: Variant = world.call("get_active_player_ids")
	var result: Array[int] = []
	if raw is Array:
		for value: Variant in raw as Array:
			result.append(int(value))
	result.sort()
	return result


func _run() -> void:
	_read_env()
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)
	GameSettings.load_settings(TEMP_SETTINGS_PATH)
	GameSettings.set_value(&"vsync_enabled", false)
	GameSettings.apply_to_engine()
	EventBus.reset()
	if not _prepare_plan():
		print("X8_BENCH_FAIL reason=plan")
		quit(1)
		return
	var packed: PackedScene = load(BenchLib.MATCH_SCENE_PATH) as PackedScene
	var match_scene: Node = packed.instantiate() as Node if packed != null else null
	if match_scene == null:
		print("X8_BENCH_FAIL reason=scene")
		quit(1)
		return
	paused = true
	root.add_child(match_scene)
	for _index: int in range(BOOT_SETTLE_FRAMES):
		await process_frame
	var world: SkirmishWorld = match_scene.call("get_world") as SkirmishWorld
	var rig: Node = match_scene.call("get_camera_rig") as Node
	if world == null:
		paused = false
		print("X8_BENCH_FAIL reason=world")
		quit(1)
		return
	world.set_physics_process(false)
	paused = false
	if not world.is_match_started():
		world.start_match()
	var active: Array[int] = _active_players(world)
	print("X8_BENCH_START label=%s players=%d size=%s map=%s seed=%d seconds=%d frames=%d display=%s renderer=%s" % [
		_label, active.size(), _size_id, _map_type, _seed, int(_seconds), _frames,
		DisplayServer.get_name(), str(Engine.get_version_info().get("string", "")),
	])
	if _focus == "home" and rig != null:
		var camp: BuildingEntity = null
		for building: BuildingEntity in world.get_buildings(1):
			if building.definition != null and building.definition.building_id == &"building.town_center":
				camp = building
				break
		if camp != null and rig.has_method("set_focus_immediate") and rig.has_method("configure_bounds"):
			rig.call("configure_bounds", world.get_bounds())
			rig.call("set_focus_immediate", camp.global_position)
	elif _focus == "center" and rig != null:
		var bounds: Rect2 = world.get_bounds()
		var center: Vector2 = bounds.get_center()
		if rig.has_method("set_focus_immediate") and rig.has_method("configure_bounds"):
			rig.call("configure_bounds", bounds)
			rig.call("set_focus_immediate", Vector3(center.x, 0.0, center.y))
	# Headless warmup: advance the authoritative match quickly to the target time.
	match_scene.process_mode = Node.PROCESS_MODE_DISABLED
	world.process_mode = Node.PROCESS_MODE_ALWAYS
	var warm_start: int = Time.get_ticks_msec()
	var warmup_ticks: int = int(_seconds / TICK_DELTA)
	var warm_tick_ms: Array[float] = []
	var warm_tick_sim: Array[float] = []
	for _tick: int in range(warmup_ticks):
		var tick_start: int = Time.get_ticks_usec()
		world.advance(TICK_DELTA)
		var tick_ms: float = float(Time.get_ticks_usec() - tick_start) / 1000.0
		warm_tick_ms.append(tick_ms)
		warm_tick_sim.append(world._world_sim_time)
		if world.is_match_over():
			break
	if not warm_tick_ms.is_empty():
		var warm_summary: Dictionary = BenchLib.summarize(warm_tick_ms)
		var warm_max_index: int = warm_tick_ms.find(float(warm_summary["max_ms"]))
		var warm_over16: int = 0
		var warm_over33: int = 0
		var warm_over50: int = 0
		for value: float in warm_tick_ms:
			if value > 16.667: warm_over16 += 1
			if value > 33.333: warm_over33 += 1
			if value > 50.0: warm_over50 += 1
		print("X8_BENCH_WARM_TICKS label=%s ticks=%d avg_ms=%.3f p50_ms=%.3f p95_ms=%.3f p99_ms=%.3f max_ms=%.3f max_sim_s=%.1f over16=%d over33=%d over50=%d" % [
			_label, warm_tick_ms.size(), float(warm_summary["avg_ms"]), float(warm_summary["p50_ms"]),
			float(warm_summary["p95_ms"]), float(warm_summary["p99_ms"]), float(warm_summary["max_ms"]),
			warm_tick_sim[warm_max_index] if warm_max_index >= 0 else -1.0,
			warm_over16, warm_over33, warm_over50,
		])
	match_scene.process_mode = Node.PROCESS_MODE_INHERIT
	var warm_ms: int = Time.get_ticks_msec() - warm_start
	for _index: int in range(_settle):
		await process_frame
	var controllers: Dictionary = world.get_ai_controllers()
	var profilers: Dictionary = {}
	for raw_id: Variant in controllers.keys():
		var profiler: ProfilerScript = ProfilerScript.new()
		(controllers[raw_id] as SkirmishAiController)._profiler = profiler
		profilers[int(raw_id)] = profiler
	var census: Dictionary = _unit_census(world, active)
	print("X8_BENCH_STATE label=%s sim_s=%.1f warmup_ms=%d units=%d buildings=%d resources=%d over=%s processing=%s" % [
		_label, world._world_sim_time, warm_ms, int(census["units"]), int(census["buildings"]),
		int(census["resources"]), str(world.is_match_over()), str(_processing_counts(match_scene)),
	])
	if rig != null:
		print("X8_BENCH_CAMERA label=%s distance=%.1f focus=%s" % [
			_label, float(rig.get("_distance_current")) if rig.get("_distance_current") != null else -1.0, _focus,
		])
	var viewport_rid: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	var marker_start: _ProcessMarker = null
	var marker_end: _ProcessMarker = null
	if _frame_breakdown:
		marker_start = _ProcessMarker.new()
		marker_start.target = self
		marker_start.field = &"_process_start_usec"
		marker_start.process_priority = -32768
		root.add_child(marker_start)
		marker_end = _ProcessMarker.new()
		marker_end.target = self
		marker_end.field = &"_process_end_usec"
		marker_end.process_priority = 32767
		root.add_child(marker_end)
		marker_start.active = true
		marker_end.active = true
	var event_trace: bool = OS.get_environment("BENCH_EVENT_TRACE").strip_edges() == "1"
	if event_trace:
		_trace_frame = -1
		_connect_event_trace(world, &"entity_spawned", 1)
		_connect_event_trace(world, &"entity_removed", 1)
		_connect_event_trace(world, &"building_completed", 1)
		_connect_event_trace(world, &"unit_trained", 1)
		_connect_event_trace(world, &"building_construction_canceled", 1)
		_connect_event_trace(world, &"tree_felled", 3)
		_connect_event_trace(world, &"building_upgraded", 3)
	var frame_ms: Array[float] = []
	var advance_ms: Array[float] = []
	var process_ms: Array[float] = []
	var render_cpu_ms: Array[float] = []
	var process_span_ms: Array[float] = []
	var render_wait_ms: Array[float] = []
	var pre_frame_ms: Array[float] = []
	var draw_calls: Array[float] = []
	var primitives: Array[float] = []
	var frame_details: Array[Dictionary] = []
	for _index: int in range(_frames):
		_trace_frame = _index
		var start_usec: int = Time.get_ticks_usec()
		world.advance(TICK_DELTA)
		var after_advance_usec: int = Time.get_ticks_usec()
		var advance_frame_ms: float = float(after_advance_usec - start_usec) / 1000.0
		advance_ms.append(advance_frame_ms)
		if _frame_wait_mode == "process":
			await process_frame
		else:
			await RenderingServer.frame_post_draw
		var now_usec: int = Time.get_ticks_usec()
		var pre_frame_value: float = -1.0
		var process_span_value: float = -1.0
		var render_wait_value: float = -1.0
		if marker_start != null and marker_end != null and _process_end_usec > _process_start_usec:
			pre_frame_value = float(_process_start_usec - after_advance_usec) / 1000.0
			process_span_value = float(_process_end_usec - _process_start_usec) / 1000.0
			render_wait_value = float(now_usec - _process_end_usec) / 1000.0
			pre_frame_ms.append(pre_frame_value)
			process_span_ms.append(process_span_value)
			render_wait_ms.append(render_wait_value)
		var frame_value: float = float(now_usec - start_usec) / 1000.0
		frame_ms.append(frame_value)
		var dc: float = float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prim: float = float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		frame_details.append({
			"index": _index, "total_ms": frame_value, "advance_ms": advance_frame_ms,
			"pre_frame_ms": pre_frame_value, "process_span_ms": process_span_value,
			"render_wait_ms": render_wait_value, "draw_calls": dc, "primitives": prim,
		})
		process_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
		var rcpu: float = RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid)
		if rcpu >= 0.0:
			render_cpu_ms.append(rcpu)
		draw_calls.append(dc)
		primitives.append(prim)
	var shot_err: int = -1
	if DisplayServer.get_name() != "headless":
		var image: Image = root.get_texture().get_image()
		shot_err = image.save_png(_shot_path) if image != null else -1
	var end_census: Dictionary = _unit_census(world, active)
	var frame_summary: Dictionary = BenchLib.summarize(frame_ms)
	var advance_summary: Dictionary = BenchLib.summarize(advance_ms)
	var fps_samples: Array[float] = []
	for value: float in frame_ms:
		fps_samples.append(1000.0 / maxf(value, 0.0001))
	var fps_summary: Dictionary = BenchLib.summarize(fps_samples)
	var drops_33: int = 0
	var drops_50: int = 0
	var drops_100: int = 0
	for value: float in frame_ms:
		if value > 33.333:
			drops_33 += 1
		if value > 50.0:
			drops_50 += 1
		if value > 100.0:
			drops_100 += 1
	print("X8_BENCH_FRAME label=%s avg_ms=%.2f p50_ms=%.2f p95_ms=%.2f p99_ms=%.2f max_ms=%.2f avg_fps=%.2f low_fps=%.2f drops33=%d drops50=%d drops100=%d" % [
		_label, float(frame_summary["avg_ms"]), float(frame_summary["p50_ms"]),
		float(frame_summary["p95_ms"]), float(frame_summary["p99_ms"]), float(frame_summary["max_ms"]),
		float(fps_summary["avg_ms"]), 1000.0 / maxf(float(frame_summary["p95_ms"]), 0.0001),
		drops_33, drops_50, drops_100,
	])
	print("X8_BENCH_CPU label=%s advance_avg=%.2f adv_p50=%.2f adv_p95=%.2f adv_max=%.2f process_avg=%.2f process_p95=%.2f render_cpu_avg=%.2f" % [
		_label, float(advance_summary["avg_ms"]), float(advance_summary["p50_ms"]),
		float(advance_summary["p95_ms"]), float(advance_summary["max_ms"]),
		float(BenchLib.summarize(process_ms)["avg_ms"]),
		float(BenchLib.summarize(process_ms)["p95_ms"]),
		float(BenchLib.summarize(render_cpu_ms)["avg_ms"]) if not render_cpu_ms.is_empty() else -1.0,
	])
	if not process_span_ms.is_empty():
		print("X8_BENCH_BREAK label=%s pre_frame_avg=%.2f pre_frame_max=%.2f process_span_avg=%.2f process_span_p95=%.2f process_span_max=%.2f render_wait_avg=%.2f render_wait_p95=%.2f render_wait_max=%.2f" % [
			_label, float(BenchLib.summarize(pre_frame_ms)["avg_ms"]),
			float(BenchLib.summarize(pre_frame_ms)["max_ms"]),
			float(BenchLib.summarize(process_span_ms)["avg_ms"]),
			float(BenchLib.summarize(process_span_ms)["p95_ms"]),
			float(BenchLib.summarize(process_span_ms)["max_ms"]),
			float(BenchLib.summarize(render_wait_ms)["avg_ms"]),
			float(BenchLib.summarize(render_wait_ms)["p95_ms"]),
			float(BenchLib.summarize(render_wait_ms)["max_ms"]),
		])
	var worst_frames: Array[Dictionary] = frame_details.duplicate()
	worst_frames.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["total_ms"]) > float(b["total_ms"])
	)
	for row_index: int in range(mini(worst_frames.size(), 5)):
		var row: Dictionary = worst_frames[row_index] as Dictionary
		print("X8_BENCH_WORST_FRAME label=%s rank=%d index=%d total_ms=%.2f advance_ms=%.2f pre_frame_ms=%.2f process_span_ms=%.2f render_wait_ms=%.2f draw_calls=%.0f primitives=%.0f" % [
			_label, row_index + 1, int(row["index"]), float(row["total_ms"]), float(row["advance_ms"]),
			float(row["pre_frame_ms"]), float(row["process_span_ms"]), float(row["render_wait_ms"]),
			float(row["draw_calls"]), float(row["primitives"]),
		])
	print("X8_BENCH_RENDER label=%s draw_calls_avg=%.1f max=%.0f primitives_avg=%.0f max=%.0f" % [
		_label, float(BenchLib.summarize(draw_calls)["avg_ms"]),
		float(BenchLib.summarize(draw_calls)["max_ms"]),
		float(BenchLib.summarize(primitives)["avg_ms"]),
		float(BenchLib.summarize(primitives)["max_ms"]),
	])
	var ai_total_ms: Array[float] = []
	var merged_phases: Dictionary = {}
	for raw_id: Variant in profilers.keys():
		var profiler: ProfilerScript = profilers[raw_id] as ProfilerScript
		var ai_sum: float = 0.0
		for sample: float in profiler.tick_samples_ms:
			ai_sum += sample
		ai_total_ms.append(ai_sum)
		for raw_phase: Variant in profiler.phases.keys():
			var entry: Dictionary = profiler.phases[raw_phase] as Dictionary
			var into: Dictionary = merged_phases.get(raw_phase, {"sum": 0.0, "max": 0.0, "count": 0}) as Dictionary
			into["sum"] = float(into["sum"]) + float(entry["sum_ms"])
			into["max"] = maxf(float(into["max"]), float(entry["max_ms"]))
			into["count"] = int(into["count"]) + int(entry["count"])
			merged_phases[raw_phase] = into
	var ai_total_all: float = 0.0
	for value: float in ai_total_ms:
		ai_total_all += value
	print("X8_BENCH_AI label=%s controllers=%d ai_advance_sum_ms=%.1f per_frame_ai_ms=%.2f non_ai_world_ms=%.2f" % [
		_label, controllers.size(), ai_total_all, ai_total_all / float(maxi(_frames, 1)),
		float(advance_summary["avg_ms"]) - ai_total_all / float(maxi(_frames, 1)),
	])
	var rows: Array[Dictionary] = []
	for raw_phase: Variant in merged_phases.keys():
		var entry: Dictionary = merged_phases[raw_phase] as Dictionary
		rows.append({"phase": raw_phase, "max": float(entry["max"]), "sum": float(entry["sum"]), "count": int(entry["count"])})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["max"]) > float(b["max"]))
	var row_limit: int = _env_int("BENCH_PHASE_ROWS", 14)
	for index: int in range(mini(rows.size(), row_limit)):
		var row: Dictionary = rows[index]
		print("X8_BENCH_PHASE label=%s phase=%s max=%.2f sum=%.1f count=%d per_frame=%.2f" % [
			_label, String(row["phase"]), float(row["max"]), float(row["sum"]), int(row["count"]),
			float(row["sum"]) / float(maxi(_frames, 1)),
		])
	var per_player: Array[String] = []
	for player_id: int in active:
		var count: int = end_census["by_player"].get(player_id, 0) as int if end_census["by_player"].get(player_id, 0) is int else 0
		per_player.append("p%d=%d" % [player_id, count])
	print("X8_BENCH_END label=%s end_sim_s=%.1f units=%d buildings=%d resources=%d per_player=%s shot=%s err=%d" % [
		_label, world._world_sim_time, int(end_census["units"]), int(end_census["buildings"]),
		int(end_census["resources"]), ",".join(per_player), _shot_path, shot_err,
	])
	if OS.get_environment("BENCH_MICRO").strip_edges() == "1":
		_run_micro_probes(match_scene, world)
	if OS.get_environment("BENCH_NODE_PROFILE").strip_edges() == "1":
		_run_node_process_profile(match_scene, TICK_DELTA)
	quit(0)


var _trace_frame: int = -1
var _trace_world: SkirmishWorld = null


func _connect_event_trace(world: SkirmishWorld, signal_name: StringName, arg_count: int) -> void:
	if not world.has_signal(signal_name):
		return
	_trace_world = world
	if arg_count == 1:
		world.connect(signal_name, Callable(self, "_on_trace_one").bind(signal_name))
	elif arg_count == 3:
		world.connect(signal_name, Callable(self, "_on_trace_three").bind(signal_name))


func _trace_print(signal_name: StringName) -> void:
	if _trace_frame >= 0:
		print("X8_EVENT frame=%d sim=%.2f signal=%s" % [
			_trace_frame, _trace_world._world_sim_time if _trace_world != null else -1.0,
			String(signal_name),
		])


func _on_trace_one(_arg1: Variant, signal_name: StringName) -> void:
	_trace_print(signal_name)


func _on_trace_three(_arg1: Variant, _arg2: Variant, _arg3: Variant, signal_name: StringName) -> void:
	_trace_print(signal_name)


func _run_micro_probes(match_scene: Node, world: SkirmishWorld) -> void:
	for node: Node in match_scene.find_children("*", "Node", true, false):
		var script: Script = node.get_script() as Script
		if script == null:
			continue
		var file: String = script.resource_path.get_file()
		var start: int = Time.get_ticks_usec()
		var label: String = file
		match file:
			"visibility_culling_controller.gd":
				node.call("update_now")
				var cull_ms: float = float(Time.get_ticks_usec() - start) / 1000.0
				print("X8_MICRO culling_update_now_ms=%.2f visible=%s culled=%s records=%s updates=%s last_ms=%.2f" % [
					cull_ms, str(node.get("_visible_count")), str(node.get("_culled_count")),
					str(node.get("_entity_records").size() if node.get("_entity_records") != null else -1),
					str(node.get("_update_count")), float(node.get("_last_update_msec")),
				])
				continue
			"skirmish_animation_controller.gd":
				node.call("advance", TICK_DELTA)
			"skirmish_minimap.gd":
				node.call("refresh")
			"world_health_bar_layer.gd":
				node.call("advance", TICK_DELTA)
			_:
				continue
		print("X8_MICRO %s ms=%.2f" % [label, float(Time.get_ticks_usec() - start) / 1000.0])
	_run_world_micro_probes(world)


func _probe_callable(label: String, action: Callable, iterations: int = 5) -> void:
	var samples: Array[float] = []
	for _index: int in range(iterations):
		var start: int = Time.get_ticks_usec()
		action.call()
		samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
	var summary: Dictionary = BenchLib.summarize(samples)
	print("X8_WORLD_PROBE %s avg_ms=%.3f max_ms=%.3f" % [
		label, float(summary["avg_ms"]), float(summary["max_ms"]),
	])


func _run_world_micro_probes(world: SkirmishWorld) -> void:
	_probe_callable("world_advance", func() -> void: world.advance(TICK_DELTA), 10)
	_probe_callable("world_tick_units", func() -> void: world.call("_tick_units", TICK_DELTA))
	var units: Array = world.get("_unit_entities") as Array
	if units.size() > 0:
		_probe_callable("world_tick_pending_embarks", func() -> void: world.call("_tick_pending_embarks"))
		_probe_callable("world_tick_command_orders", func() -> void: world.call("_tick_command_orders", units))
		_probe_callable("world_advance_idle_order_queues", func() -> void: world.call("_advance_idle_order_queues", units))
		_probe_callable("world_resolve_unit_spacing", func() -> void: world.call("_resolve_unit_spacing", units))
		_probe_callable("world_resolve_units_inside_buildings", func() -> void: world.call("_resolve_units_inside_solid_buildings"))
		_probe_callable("world_enforce_bounds", func() -> void: world.call("enforce_world_bounds", true))
		_probe_callable("world_sync_carried_livestock", func() -> void: world.call("_sync_carried_livestock_nodes", units))
		_probe_callable("world_tick_auto_attack", func() -> void: world.call("_tick_auto_attack", units))
		var worker_service: Variant = world.get("_worker_service")
		if worker_service != null and worker_service is Object:
			_probe_callable("world_worker_service_ticks", func() -> void:
				for raw_unit: Variant in units:
					if raw_unit is SkirmishUnitEntity:
						var unit_entity: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
						if unit_entity.is_alive() and unit_entity.is_worker() \
								and unit_entity.get_task() != SkirmishUnitEntity.TASK_IDLE:
							(worker_service as Object).call("tick_worker", unit_entity, TICK_DELTA)
			)
	_probe_callable("world_tick_resource_nodes", func() -> void: world.call("_tick_resource_nodes", TICK_DELTA))
	_probe_callable("world_tick_production", func() -> void: world.call("_tick_production", TICK_DELTA))
	_probe_callable("world_tick_income", func() -> void: world.call("_tick_income", TICK_DELTA))
	_probe_callable("world_tick_fields", func() -> void: world.call("_tick_fields", TICK_DELTA))
	_probe_callable("world_tick_morale", func() -> void: world.call("_tick_combat_morale", TICK_DELTA))
	_probe_callable("world_tick_towers", func() -> void: world.call("_tick_towers", TICK_DELTA))
	var territory: Variant = world.get("_territory_service")
	if territory != null and territory is Object and (territory as Object).has_method("tick"):
		_probe_callable("world_territory_tick", func() -> void: (territory as Object).call("tick", TICK_DELTA))
	var vis: Variant = world.get("_visibility")
	if vis != null and vis is Object and (vis as Object).has_method("tick_cadence"):
		_probe_callable("fog_tick_cadence", func() -> void: (vis as Object).call("tick_cadence"))
		if (vis as Object).has_method("update_visibility"):
			_probe_callable("fog_full_all_viewers", func() -> void: (vis as Object).call("update_visibility"), 2)
	var ai_manager: Variant = world.get("_ai_manager")
	if ai_manager != null and ai_manager is Object and (ai_manager as Object).has_method("advance"):
		_probe_callable("ai_manager_advance", func() -> void: (ai_manager as Object).call("advance", TICK_DELTA), 10)
	var nav: Variant = world.get("_navigation")
	if nav != null and nav is Object and (nav as Object).has_method("find_move_route_cached") and units.size() >= 2:
		var from_unit: SkirmishUnitEntity = null
		var to_unit: SkirmishUnitEntity = null
		for raw_unit: Variant in units:
			if raw_unit is SkirmishUnitEntity and (raw_unit as SkirmishUnitEntity).is_alive():
				if from_unit == null:
					from_unit = raw_unit as SkirmishUnitEntity
				elif from_unit.global_position.distance_squared_to((raw_unit as SkirmishUnitEntity).global_position) > 100.0:
					to_unit = raw_unit as SkirmishUnitEntity
					break
		if from_unit != null and to_unit != null:
			var nav_start := Vector2(from_unit.global_position.x, from_unit.global_position.z)
			var nav_goal := Vector2(to_unit.global_position.x, to_unit.global_position.z)
			_probe_callable("route_planner_uncached", func() -> void:
				(nav as Object).call("find_unit_route", nav_start, nav_goal), 5)
			_probe_callable("route_planner_cached", func() -> void:
				(nav as Object).call("find_move_route_cached", nav_start, nav_goal), 5)


func _run_node_process_profile(match_scene: Node, delta: float) -> void:
	var nodes: Array[Node] = []
	_collect_processing_nodes(match_scene, nodes)
	var rows: Array = []
	var total: float = 0.0
	for node: Node in nodes:
		var script: Script = node.get_script() as Script
		if script == null or not node.has_method("_process"):
			continue
		var start: int = Time.get_ticks_usec()
		node.call("_process", delta)
		var elapsed_ms: float = float(Time.get_ticks_usec() - start) / 1000.0
		total += elapsed_ms
		var group: String = script.resource_path.get_file()
		rows.append({"name": str(node.name), "script": group, "ms": elapsed_ms, "script_obj": script})
	var merged: Dictionary = {}
	for row: Dictionary in rows:
		var key: String = String(row["script"])
		merged[key] = float(merged.get(key, 0.0)) + float(row["ms"])
	var merged_rows: Array = []
	for key: Variant in merged.keys():
		merged_rows.append({"script": key, "ms": float(merged[key])})
	merged_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["ms"]) > float(b["ms"]))
	print("X8_BENCH_PROCESS_PROFILE nodes=%d total_ms=%.2f" % [rows.size(), total])
	for index: int in range(mini(merged_rows.size(), 18)):
		var row: Dictionary = merged_rows[index]
		print("X8_BENCH_PROCESS_SCRIPT %s ms=%.3f" % [String(row["script"]), float(row["ms"])])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["ms"]) > float(b["ms"]))
	for index: int in range(mini(rows.size(), 14)):
		var row: Dictionary = rows[index]
		print("X8_BENCH_PROCESS_NODE %s (%s) ms=%.3f" % [String(row["name"]), String(row["script"]), float(row["ms"])])


func _collect_processing_nodes(node: Node, out: Array[Node]) -> void:
	if node.is_processing():
		out.append(node)
	for child: Node in node.get_children():
		_collect_processing_nodes(child, out)


func _unit_census(world: SkirmishWorld, active: Array[int]) -> Dictionary:
	var by_player: Dictionary = {}
	var total_units: int = 0
	var total_buildings: int = 0
	for player_id: int in active:
		var count: int = world.get_units(player_id).size()
		by_player[player_id] = count
		total_units += count
		total_buildings += world.get_buildings(player_id).size()
	return {
		"units": total_units, "buildings": total_buildings,
		"resources": world.get_resource_nodes().size(), "by_player": by_player,
	}


func _processing_counts(match_scene: Node) -> Dictionary:
	var counts: Dictionary = {"total": 0}
	_walk_processing(match_scene, counts)
	return counts


func _walk_processing(node: Node, counts: Dictionary) -> void:
	if node.is_processing():
		counts["total"] = int(counts["total"]) + 1
		var key: String = ""
		var script: Script = node.get_script() as Script
		if script != null and not script.resource_path.is_empty():
			key = script.resource_path.get_file().get_basename()
		else:
			key = node.get_class()
		counts[key] = int(counts.get(key, 0)) + 1
	for child: Node in node.get_children():
		_walk_processing(child, counts)
