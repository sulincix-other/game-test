extends SceneTree
## Deterministic rendered 1000-vs-1000 (2000 mixed 3D units) clash benchmark for
## X11 (window + real renderer). Parameterized by BENCH_UNITS_PER_SIDE.
##
## Usage:
##   DISPLAY=:2 godot --path . --resolution 1280x720 \
##       --script res://tools/bench_1000v1000_x11.gd
##
## Env overrides:
##   BENCH_UNITS_PER_SIDE=<int>  units per side (default 1000; e.g. 2000 for the
##                               4000-unit diagnostic; formation auto-fits bounds)
##   BENCH_COLS=<int>            optional column override for the formation
##   BENCH_LABEL=<text>          label in metric lines / default shot name
##   BENCH_FRAMES=<int>          measured rendered frames (default 40)
##   BENCH_WARMUP=<int>          warmup rendered frames (default 10)
##   BENCH_SHOT_PATH=<path>      PNG screenshot path
##   BENCH_PROBES=a,b,c          diagnostic probes (see _apply_probes)
##   BENCH_ZOOM_STEPS=<f>        camera zoom_by() steps (default -8 = max zoom
##                               out at 60 m; 0 keeps bench_500v500 framing)
##   BENCH_CPU_PROBES=1          run synchronous CPU probes after the run
##   BENCH_PROBE_ITERS=<int>     probe iteration count (default 20)
##   BENCH_FRAME_BREAKDOWN=1     add per-frame process-phase vs render/swap probes
##
## Boots scenes/match/skirmish_match.tscn on the normal authored TestValley duel
## map, spawns two mirrored armies around the map centre via world._spawn_unit
## (default 50 rows x 20 cols per side, 0.95 m spacing: 30 melee rows with
## cavalry flanks + 10 archer rows + 10 crossbowman rows = 1000/side), focuses
## the RTS camera on the clash, advances SkirmishWorld by a fixed 1/30 s tick
## per rendered frame and measures wall-clock frame time, world advance CPU
## time, engine process CPU time, render/draw counters, a census of auto-
## processing nodes, synchronous per-step CPU probes and a screenshot. Models
## stay full 3D with limb/pose animation enabled (no probe disables animation by
## default). Mirrors tools/bench_500v500_x11.gd (which stays unchanged).
##
## Determinism: the SceneTree is paused during staged boot and world physics is
## disabled before unpausing, so real boot-frame duration cannot leak wall-clock
## 60 Hz physics ticks into SkirmishWorld. Warmup + measured frames each advance
## exactly one 1/30 s tick (elapsed_s == (warmup + frames) / 30) for identical
## inputs, and X11_BENCH_SIM state_hash reproduces across reruns.

const BenchLib: GDScript = preload("res://tools/bench_lib.gd")
const ProfilerScript: GDScript = preload("res://scripts/ai/ai_decision_profiler.gd")
const TEMP_SETTINGS_PATH: String = "/tmp/opencode/bench_1000v1000_x11_settings.cfg"
const DEFAULT_FRAMES: int = 40
const DEFAULT_WARMUP: int = 10
const DEFAULT_SHOT_PATH: String = "/tmp/opencode/bench_1000v1000_x11.png"
const DEFAULT_LABEL: String = "run"
const DEFAULT_UNITS_PER_SIDE: int = 1000
const DEFAULT_ZOOM_STEPS: float = -8.0
const DEFAULT_PROBE_ITERS: int = 20
const BOOT_SETTLE_FRAMES: int = 8
const SIDES: int = 2
const ARMY_SPACING: float = 0.95
const FRONT_GAP: float = 2.8
const EDGE_MARGIN: float = 1.5

var _frames: int = DEFAULT_FRAMES
var _warmup: int = DEFAULT_WARMUP
var _label: String = DEFAULT_LABEL
var _shot_path: String = DEFAULT_SHOT_PATH
var _zoom_steps: float = DEFAULT_ZOOM_STEPS
var _zoom_overridden: bool = false
var _probes: PackedStringArray = PackedStringArray()
var _units_per_side: int = DEFAULT_UNITS_PER_SIDE
var _cols_override: int = 0
var _probe_iters: int = DEFAULT_PROBE_ITERS
var _frame_breakdown: bool = false
var _process_start_usec: int = 0
var _process_end_usec: int = 0
var _clash_focus: Vector3 = Vector3.ZERO


## Records Time.get_ticks_usec() into the benchmark script's shared timestamp
## fields. Added twice with min/max process priority to bracket the engine's
## whole _process phase (first callback start -> last callback end).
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


func _read_env() -> void:
	var frames_text: String = OS.get_environment("BENCH_FRAMES").strip_edges()
	if frames_text.is_valid_int():
		_frames = maxi(int(frames_text), 1)
	var warmup_text: String = OS.get_environment("BENCH_WARMUP").strip_edges()
	if warmup_text.is_valid_int():
		_warmup = maxi(int(warmup_text), 0)
	var label_text: String = OS.get_environment("BENCH_LABEL").strip_edges()
	if not label_text.is_empty():
		_label = label_text
	var units_text: String = OS.get_environment("BENCH_UNITS_PER_SIDE").strip_edges()
	if units_text.is_valid_int():
		_units_per_side = maxi(int(units_text), 1)
	var cols_text: String = OS.get_environment("BENCH_COLS").strip_edges()
	if cols_text.is_valid_int():
		_cols_override = maxi(int(cols_text), 0)
	var shot_text: String = OS.get_environment("BENCH_SHOT_PATH").strip_edges()
	if not shot_text.is_empty():
		_shot_path = shot_text
	elif _label != DEFAULT_LABEL:
		_shot_path = "/tmp/opencode/bench_1000v1000_x11_%s.png" % _label
	elif _units_per_side != DEFAULT_UNITS_PER_SIDE:
		_shot_path = "/tmp/opencode/bench_%dv%d_x11.png" % [_units_per_side, _units_per_side]
	var zoom_text: String = OS.get_environment("BENCH_ZOOM_STEPS").strip_edges()
	if zoom_text.is_valid_float():
		_zoom_steps = float(zoom_text)
		_zoom_overridden = true
	var probes_text: String = OS.get_environment("BENCH_PROBES").strip_edges()
	if not probes_text.is_empty():
		_probes = probes_text.split(",", false)
	var iters_text: String = OS.get_environment("BENCH_PROBE_ITERS").strip_edges()
	if iters_text.is_valid_int():
		_probe_iters = maxi(int(iters_text), 1)
	_frame_breakdown = OS.get_environment("BENCH_FRAME_BREAKDOWN").strip_edges() == "1"


func _run() -> void:
	_read_env()
	if not _zoom_overridden and _units_per_side != DEFAULT_UNITS_PER_SIDE:
		_zoom_steps = DEFAULT_ZOOM_STEPS
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)
	GameSettings.load_settings(TEMP_SETTINGS_PATH)
	GameSettings.set_value(&"vsync_enabled", false)
	GameSettings.apply_to_engine()
	EventBus.reset()
	MatchSetupState.reset()

	var packed: PackedScene = load(BenchLib.MATCH_SCENE_PATH) as PackedScene
	if packed == null:
		print("X11_BENCH_FAIL reason=scene_load")
		quit(1)
		return
	var match_scene: Node = packed.instantiate() as Node
	if match_scene == null:
		print("X11_BENCH_FAIL reason=scene_instantiate")
		quit(1)
		return
	paused = true
	root.add_child(match_scene)
	for _index: int in range(BOOT_SETTLE_FRAMES):
		await process_frame
	var world: Node = match_scene.call("get_world") as Node
	var map: Node = match_scene.call("get_map") as Node
	var rig: Node = match_scene.call("get_camera_rig") as Node
	if world == null or map == null or rig == null:
		paused = false
		print("X11_BENCH_FAIL reason=backend_missing world=%s map=%s rig=%s" % [
			str(world != null), str(map != null), str(rig != null)
		])
		quit(1)
		return
	world.set_physics_process(false)
	paused = false
	var active: Array[int] = _read_active_players(world)
	if active.size() < SIDES:
		print("X11_BENCH_FAIL reason=players_missing active=%d need=%d" % [active.size(), SIDES])
		quit(1)
		return
	var bounds: Rect2 = map.call("get_playable_bounds") as Rect2
	var layout: Dictionary = _formation_layout(bounds, _units_per_side)
	var spawn_start: int = Time.get_ticks_msec()
	_spawn_clash_armies(world, map, active, layout)
	var spawn_ms: int = Time.get_ticks_msec() - spawn_start
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var ground_y: float = float(map.call("get_ground_height", Vector3(center.x, 0.0, center.y)))
	rig.call("configure_bounds", bounds)
	_clash_focus = Vector3(center.x, ground_y, center.y)
	rig.call("set_focus_immediate", _clash_focus)
	if not is_zero_approx(_zoom_steps):
		rig.call("zoom_by", _zoom_steps)
		var target_distance: Variant = rig.get("_distance_target")
		if target_distance is float or target_distance is int:
			rig.set("_distance_current", float(target_distance))
		rig.call("_apply_transform")
	_apply_probes(match_scene, world)

	var viewport_rid: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	var marker_start: _ProcessMarker = null
	var marker_end: _ProcessMarker = null
	if _frame_breakdown:
		marker_start = _ProcessMarker.new()
		marker_start.name = "BenchProcessStartMarker"
		marker_start.target = self
		marker_start.field = &"_process_start_usec"
		marker_start.process_priority = -32768
		root.add_child(marker_start)
		marker_end = _ProcessMarker.new()
		marker_end.name = "BenchProcessEndMarker"
		marker_end.target = self
		marker_end.field = &"_process_end_usec"
		marker_end.process_priority = 32767
		root.add_child(marker_end)
	var env_line: String = _environment_line(match_scene)
	print("X11_BENCH_START label=%s %s frames=%d warmup=%d probes=%s" % [
		_label, env_line, _frames, _warmup, ",".join(_probes)
	])
	print("X11_BENCH_CONFIG sides=%d per_side=%d rows=%d cols=%d spacing=%.2f front_gap=%.2f expected_total=%d tick_delta=%.6f tick_hz=30 zoom_steps=%.2f spawn_ms=%d unit_groups=%s" % [
		SIDES, _units_per_side, int(layout["rows"]), int(layout["cols"]),
		ARMY_SPACING, FRONT_GAP, SIDES * _units_per_side, BenchLib.TICK_DELTA,
		_zoom_steps, spawn_ms, _format_dict(_composition_counts(layout)),
	])
	var spawn_stats: Dictionary = _spawn_stats(world, active)
	var scene_stats: Dictionary = _scene_stats(match_scene, world, active)
	print("X11_BENCH_SPAWN %s" % _format_dict(spawn_stats))
	print("X11_BENCH_SCENE %s" % _format_dict(scene_stats))
	print("X11_BENCH_PROCESSING %s" % _format_dict(_processing_census(match_scene)))

	for _index: int in range(_warmup):
		world.call("advance", BenchLib.TICK_DELTA)
		await RenderingServer.frame_post_draw
	var ai_profilers: Dictionary = {}
	if OS.get_environment("BENCH_AI_PROFILE").strip_edges() == "1":
		var ai_controllers: Dictionary = world.get("_ai_controllers") as Dictionary if world.get("_ai_controllers") != null else {}
		for raw_ai_id: Variant in ai_controllers.keys():
			var ai_controller: Variant = ai_controllers[raw_ai_id]
			if ai_controller != null and (ai_controller as Object).get("_profiler") != null:
				continue
			if ai_controller != null and ai_controller is Object:
				var ai_prof: ProfilerScript = ProfilerScript.new()
				(ai_controller as Object).set("_profiler", ai_prof)
				ai_profilers[int(raw_ai_id)] = ai_prof

	var frame_ms: Array[float] = []
	var advance_ms: Array[float] = []
	var process_ms: Array[float] = []
	var render_cpu_ms: Array[float] = []
	var frame_setup_ms: Array[float] = []
	var draw_calls: Array[float] = []
	var primitives: Array[float] = []
	var objects: Array[float] = []
	var process_span_ms: Array[float] = []
	var render_wait_ms: Array[float] = []
	var pre_frame_ms: Array[float] = []
	if marker_start != null:
		marker_start.active = true
	if marker_end != null:
		marker_end.active = true
	var start_usec: int = Time.get_ticks_usec()
	for _index: int in range(_frames):
		start_usec = Time.get_ticks_usec()
		var advance_start: int = start_usec
		world.call("advance", BenchLib.TICK_DELTA)
		advance_ms.append(float(Time.get_ticks_usec() - advance_start) / 1000.0)
		var after_advance_usec: int = Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		var now_usec: int = Time.get_ticks_usec()
		if marker_start != null and marker_end != null and _process_end_usec > _process_start_usec:
			pre_frame_ms.append(float(_process_start_usec - after_advance_usec) / 1000.0)
			process_span_ms.append(float(_process_end_usec - _process_start_usec) / 1000.0)
			render_wait_ms.append(float(now_usec - _process_end_usec) / 1000.0)
		frame_ms.append(float(now_usec - start_usec) / 1000.0)
		process_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
		var rcpu: float = RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid)
		if rcpu >= 0.0:
			render_cpu_ms.append(rcpu)
		var setup_cpu: float = RenderingServer.get_frame_setup_time_cpu()
		if setup_cpu >= 0.0:
			frame_setup_ms.append(setup_cpu)
		draw_calls.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		primitives.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		objects.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
	var shot: Dictionary = _capture_screenshot()
	var end_stats: Dictionary = _scene_stats(match_scene, world, active)
	var sim_info: Dictionary = _sim_fingerprint(world, active)
	if OS.get_environment("BENCH_MANUAL_PROFILE").strip_edges() == "1":
		_run_manual_frame_profile(match_scene, world)
	if OS.get_environment("BENCH_CPU_PROBES").strip_edges() == "1":
		_run_cpu_probes(match_scene, world, active)
	var node_profile_requested: bool = OS.get_environment("BENCH_NODE_PROFILE").strip_edges() == "1"
	var fps_samples: Array[float] = []
	for value: float in frame_ms:
		fps_samples.append(1000.0 / maxf(value, 0.0001))
	var frame_summary: Dictionary = BenchLib.summarize(frame_ms)
	if node_profile_requested:
		_run_node_process_profile(match_scene, float(frame_summary["avg_ms"]) / 1000.0)
	var fps_summary: Dictionary = BenchLib.summarize(fps_samples)
	var advance_summary: Dictionary = BenchLib.summarize(advance_ms)
	print("X11_BENCH_FRAME avg_ms=%.3f p50_ms=%.3f p95_ms=%.3f p99_ms=%.3f min_ms=%.3f max_ms=%.3f avg_fps=%.3f p50_fps=%.3f p95_fps=%.3f low_fps=%.3f" % [
		float(frame_summary["avg_ms"]), float(frame_summary["p50_ms"]),
		float(frame_summary["p95_ms"]), float(frame_summary["p99_ms"]),
		float(frame_summary["min_ms"]), float(frame_summary["max_ms"]),
		float(fps_summary["avg_ms"]),
		float(fps_summary["p50_ms"]), float(fps_summary["p95_ms"]),
		1000.0 / maxf(float(frame_summary["p95_ms"]), 0.0001),
	])
	print("X11_BENCH_CPU world_advance_avg_ms=%.3f world_advance_p50_ms=%.3f world_advance_p95_ms=%.3f process_ms_avg=%.3f process_ms_p50=%.3f process_ms_p95=%.3f render_cpu_ms_avg=%.3f frame_setup_ms_avg=%.3f" % [
		float(advance_summary["avg_ms"]), float(advance_summary["p50_ms"]),
		float(advance_summary["p95_ms"]),
		float(BenchLib.summarize(process_ms)["avg_ms"]),
		float(BenchLib.summarize(process_ms)["p50_ms"]),
		float(BenchLib.summarize(process_ms)["p95_ms"]),
		float(BenchLib.summarize(render_cpu_ms)["avg_ms"]) if not render_cpu_ms.is_empty() else -1.0,
		float(BenchLib.summarize(frame_setup_ms)["avg_ms"]) if not frame_setup_ms.is_empty() else -1.0,
	])
	print("X11_BENCH_RENDER draw_calls_avg=%.1f draw_calls_max=%.0f primitives_avg=%.0f primitives_max=%.0f objects_avg=%.1f objects_max=%.0f" % [
		float(BenchLib.summarize(draw_calls)["avg_ms"]),
		float(BenchLib.summarize(draw_calls)["max_ms"]),
		float(BenchLib.summarize(primitives)["avg_ms"]),
		float(BenchLib.summarize(primitives)["max_ms"]),
		float(BenchLib.summarize(objects)["avg_ms"]),
		float(BenchLib.summarize(objects)["max_ms"]),
	])
	if not process_span_ms.is_empty():
		var ps_summary: Dictionary = BenchLib.summarize(process_span_ms)
		var rw_summary: Dictionary = BenchLib.summarize(render_wait_ms)
		var pf_summary: Dictionary = BenchLib.summarize(pre_frame_ms)
		print("X11_BENCH_BREAKDOWN process_span_avg_ms=%.3f process_span_p50_ms=%.3f process_span_p95_ms=%.3f render_wait_avg_ms=%.3f render_wait_p50_ms=%.3f render_wait_p95_ms=%.3f pre_frame_avg_ms=%.3f" % [
			float(ps_summary["avg_ms"]), float(ps_summary["p50_ms"]), float(ps_summary["p95_ms"]),
			float(rw_summary["avg_ms"]), float(rw_summary["p50_ms"]), float(rw_summary["p95_ms"]),
			float(pf_summary["avg_ms"]),
		])
	if marker_start != null:
		marker_start.active = false
		marker_end.active = false
	if not ai_profilers.is_empty():
		var merged_ai_phases: Dictionary = {}
		var ai_tick_total: float = 0.0
		for raw_pid: Variant in ai_profilers.keys():
			var prof: Variant = ai_profilers[raw_pid]
			for sample: float in (prof as Object).get("tick_samples_ms") as Array:
				ai_tick_total += sample
			for raw_phase: Variant in (prof as Object).get("phases") as Dictionary:
				var entry: Dictionary = ((prof as Object).get("phases") as Dictionary)[raw_phase] as Dictionary
				var into: Dictionary = merged_ai_phases.get(raw_phase, {"sum": 0.0, "max": 0.0, "count": 0}) as Dictionary
				into["sum"] = float(into["sum"]) + float(entry["sum_ms"])
				into["max"] = maxf(float(into["max"]), float(entry["max_ms"]))
				into["count"] = int(into["count"]) + int(entry["count"])
				merged_ai_phases[raw_phase] = into
		var ai_rows: Array = []
		for raw_phase2: Variant in merged_ai_phases.keys():
			var e2: Dictionary = merged_ai_phases[raw_phase2] as Dictionary
			ai_rows.append({"phase": raw_phase2, "sum": float(e2["sum"]), "max": float(e2["max"]), "count": int(e2["count"])})
		ai_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["max"]) > float(b["max"]))
		print("X11_BENCH_AI_PROFILE tick_sum_ms=%.1f per_frame_ms=%.2f phases=%d" % [
			ai_tick_total, ai_tick_total / float(maxi(_frames, 1)), ai_rows.size()
		])
		for ai_row: Dictionary in ai_rows:
			print("X11_BENCH_AI_PHASE phase=%s max=%.2f sum=%.1f count=%d per_frame=%.2f" % [
				String(ai_row["phase"]), float(ai_row["max"]), float(ai_row["sum"]),
				int(ai_row["count"]), float(ai_row["sum"]) / float(maxi(_frames, 1)),
			])
	print("X11_BENCH_END_STATS %s" % _format_dict(end_stats))
	print("X11_BENCH_BATCH %s" % _format_dict(_unit_batch_stats()))
	print("X11_BENCH_SIM %s" % _format_dict(sim_info))
	print("X11_BENCH_RESULT label=%s ok=%s shot_err=%d shot_nonzero=%d world_over=%s" % [
		_label, str(bool(shot.get("ok", false))), int(shot.get("err", -1)),
		int(shot.get("nonzero", 0)), str(bool(world.call("is_match_over"))),
	])
	quit(0 if bool(shot.get("ok", false)) else 1)


## Fits rows x cols inside the playable bounds. Default 1000/side -> 50 rows x
## 20 cols; 2000/side -> 50 rows x 40 cols; larger counts grow rows up to the
## bounds limit and then widen. Mirrors bench_500v500's axis convention (depth
## along X from map centre, width along Z).
func _formation_layout(bounds: Rect2, per_side: int) -> Dictionary:
	var max_rows: int = int(floor(
		(minf(bounds.size.x, bounds.size.y) * 0.5 - EDGE_MARGIN - FRONT_GAP) / ARMY_SPACING
	)) + 1
	max_rows = maxi(max_rows, 1)
	var max_cols: int = maxi(int(floor((bounds.size.y - 2.0) / ARMY_SPACING)) + 1, 1)
	var max_cols_x: int = maxi(int(floor((bounds.size.x - 2.0) / ARMY_SPACING)) + 1, 1)
	max_cols = mini(max_cols, max_cols_x)
	var cols: int = _cols_override if _cols_override > 0 else (20 if per_side <= 1400 else 40)
	cols = clampi(cols, 1, max_cols)
	var rows: int = int(ceil(float(per_side) / float(cols)))
	if rows > max_rows:
		cols = clampi(int(ceil(float(per_side) / float(max_rows))), 1, max_cols)
		rows = int(ceil(float(per_side) / float(cols)))
	return {"rows": rows, "cols": cols, "max_rows": max_rows}


func _spawn_clash_armies(world: Node, map: Node, active: Array[int], layout: Dictionary) -> void:
	var bounds: Rect2 = map.call("get_playable_bounds") as Rect2
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var rows: int = int(layout["rows"])
	var cols: int = int(layout["cols"])
	var spacing: float = ARMY_SPACING
	var half_width: float = float(cols - 1) * spacing * 0.5
	var max_depth: float = maxf(bounds.size.x * 0.5 - EDGE_MARGIN, 0.0)
	var max_z_low: float = bounds.position.y + 1.0
	var max_z_high: float = bounds.end.y - 1.0
	for slot_index: int in range(SIDES):
		var player_id: int = active[slot_index]
		var side: float = -1.0 if slot_index % 2 == 0 else 1.0
		for index: int in range(_units_per_side):
			var row: int = int(index / cols)
			var col: int = index % cols
			var unit_id: StringName = _clash_unit_id(row, col, cols, rows)
			var depth: float = minf(FRONT_GAP + float(row) * spacing, max_depth)
			var x: float = center.x + side * depth
			var z: float = center.y + (float(col) * spacing - half_width)
			var unit_pos: Vector3 = Vector3(
				clampf(x, bounds.position.x + 1.0, bounds.end.x - 1.0),
				0.0,
				clampf(z, max_z_low, max_z_high)
			)
			world.call("_spawn_unit", player_id, unit_id, unit_pos)


## Rows < 60%: melee (outer two columns per flank are cavalry, inner columns
## alternate swordsman/spearman). Next 20% rows: archers. Remaining rows:
## crossbowmen. 50x20 -> 120 cavalry, 240 swordsman, 240 spearman, 400 archer,
## 400 crossbowman per side. Both sides use the identical composition.
static func _clash_unit_id(row: int, col: int, cols: int, rows: int) -> StringName:
	var melee_rows: int = maxi(1, int(floor(float(rows) * 0.6)))
	var archer_rows: int = int(floor(float(rows) * 0.2))
	if row < melee_rows:
		if cols >= 4 and (col < 2 or col >= cols - 2):
			return &"unit.cavalry"
		return &"unit.swordsman" if (row + col) % 2 == 0 else &"unit.spearman"
	if row < melee_rows + archer_rows:
		return &"unit.archer"
	return &"unit.crossbowman"


func _composition_counts(layout: Dictionary) -> Dictionary:
	var rows: int = int(layout["rows"])
	var cols: int = int(layout["cols"])
	var counts: Dictionary = {}
	for index: int in range(_units_per_side):
		var unit_id: StringName = _clash_unit_id(int(index / cols), index % cols, cols, rows)
		var key: String = String(unit_id).get_slice(".", 1)
		counts[key] = int(counts.get(key, 0)) + 1
	return counts


func _environment_line(match_scene: Node) -> String:
	var version: Dictionary = Engine.get_version_info()
	var quality: int = GameSettings.get_graphics_quality()
	var lights: Array[Node] = match_scene.find_children("*", "DirectionalLight3D", true, false)
	var shadows: bool = false
	var shadow_distance: float = 0.0
	if not lights.is_empty():
		var sun: DirectionalLight3D = lights[0] as DirectionalLight3D
		if sun != null:
			shadows = sun.shadow_enabled
			shadow_distance = sun.directional_shadow_max_distance
	var rig: Node = match_scene.call("get_camera_rig") as Node if match_scene.has_method("get_camera_rig") else null
	var camera: Camera3D = rig.call("get_camera") as Camera3D if rig != null and rig.has_method("get_camera") else null
	var camera_distance: float = 0.0
	if camera != null and rig != null:
		camera_distance = camera.position.length()
	return "godot=%s display=%s server=%s renderer=%s api=%s adapter=%s window=%s viewport=%s quality=%d render_scale=%.2f msaa=%d shadows=%s shadow_dist=%.1f camera_dist=%.1f" % [
		String(version.get("string", "")), OS.get_environment("DISPLAY"), DisplayServer.get_name(),
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_api_version(),
		RenderingServer.get_video_adapter_name(),
		str(DisplayServer.window_get_size()), str(root.size), quality,
		root.scaling_3d_scale, int(root.msaa_3d), str(shadows), shadow_distance,
		camera_distance,
	]


## Additive presentation batching diagnostics (no effect on framing/simulation).
func _unit_batch_stats() -> Dictionary:
	var stats: Dictionary = UnitModelBatcher.get_stats()
	var mm: Dictionary = stats.get("multimesh", {}) as Dictionary
	return {
		"models": int(stats.get("models", 0)),
		"source_meshes": int(stats.get("source_meshes", 0)),
		"multimesh_buckets": int(stats.get("multimesh_buckets", 0)),
		"bindings": int(mm.get("bindings", 0)),
		"groups": int(mm.get("groups", 0)),
		"active_groups": int(mm.get("active_groups", 0)),
		"instances": int(mm.get("instances", 0)),
		"capacity": int(mm.get("capacity", 0)),
	}


func _format_dict(data: Dictionary) -> String:
	var keys: Array = data.keys()
	keys.sort()
	var parts: PackedStringArray = PackedStringArray()
	for key: Variant in keys:
		parts.append("%s=%s" % [str(key), str(data[key])])
	return " ".join(parts)


func _read_active_players(world: Node) -> Array[int]:
	var parsed: Array[int] = []
	var raw: Variant = world.call("get_active_player_ids")
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is int:
				parsed.append(entry as int)
	return parsed


func _spawn_stats(world: Node, active: Array[int]) -> Dictionary:
	var units: int = 0
	var buildings: int = 0
	var heroes: int = 0
	var workers: int = 0
	for player_id: int in active:
		var player_units: Array = world.call("get_units", player_id) as Array
		units += player_units.size()
		buildings += (world.call("get_buildings", player_id) as Array).size()
		for raw_unit: Variant in player_units:
			if not (raw_unit is Node):
				continue
			var unit: Node = raw_unit as Node
			if unit.has_meta(&"is_hero"):
				heroes += 1
			if unit.has_method("is_worker") and bool(unit.call("is_worker")):
				workers += 1
	return {
		"players": active.size(), "sides_spawned": SIDES,
		"clash_spawned": SIDES * _units_per_side,
		"units": units, "buildings": buildings, "heroes": heroes, "workers": workers,
		"resource_nodes": (world.call("get_resource_nodes") as Array).size(),
	}


func _scene_stats(match_scene: Node, world: Node, active: Array[int]) -> Dictionary:
	var counts: Dictionary = {
		"nodes": 0, "mesh_instances": 0, "mesh_visible": 0, "mesh_cast_shadow": 0,
		"multimesh_instances": 0, "multimesh_visible_total": 0, "lights": 0,
		"canvas_items": 0, "unique_meshes": 0,
		"visible_units": 0, "culled_units": 0,
		"grass_nodes": 0, "grass_visible_total": 0,
		"ground_rock_nodes": 0, "ground_rock_visible_total": 0,
	}
	var unique_mesh_ids: Dictionary = {}
	_count_node_recursive(match_scene, counts, unique_mesh_ids)
	var unit_meshes: int = 0
	for player_id: int in active:
		for raw_unit: Variant in world.call("get_units", player_id) as Array:
			if not (raw_unit is Node):
				continue
			var unit: Node = raw_unit as Node
			if unit.is_visible_in_tree():
				counts["visible_units"] = int(counts["visible_units"]) + 1
			else:
				counts["culled_units"] = int(counts["culled_units"]) + 1
			var root_node: Node3D = unit.call("get_visual_root") as Node3D if unit.has_method("get_visual_root") else null
			if root_node != null and root_node.is_visible_in_tree():
				unit_meshes += _count_visible_meshes(root_node)
	counts["unit_visible_meshes"] = unit_meshes
	counts["unique_meshes"] = unique_mesh_ids.size()
	counts["object_nodes_monitor"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	counts["object_count_monitor"] = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	counts["object_resources_monitor"] = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	counts["static_mem_mb"] = snappedf(float(OS.get_static_memory_usage()) / 1048576.0, 0.1)
	return counts


func _count_node_recursive(node: Node, counts: Dictionary, unique_mesh_ids: Dictionary) -> void:
	counts["nodes"] = int(counts["nodes"]) + 1
	if node is MeshInstance3D:
		counts["mesh_instances"] = int(counts["mesh_instances"]) + 1
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance.is_visible_in_tree():
			counts["mesh_visible"] = int(counts["mesh_visible"]) + 1
		if mesh_instance.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			counts["mesh_cast_shadow"] = int(counts["mesh_cast_shadow"]) + 1
		if mesh_instance.mesh != null:
			unique_mesh_ids[mesh_instance.mesh.get_instance_id()] = true
	elif node is MultiMeshInstance3D:
		counts["multimesh_instances"] = int(counts["multimesh_instances"]) + 1
		var mmi: MultiMeshInstance3D = node as MultiMeshInstance3D
		if mmi.is_visible_in_tree() and mmi.multimesh != null:
			var visible_count: int = mmi.multimesh.visible_instance_count
			if visible_count < 0:
				visible_count = mmi.multimesh.instance_count
			counts["multimesh_visible_total"] = int(counts["multimesh_visible_total"]) + visible_count
			if mmi.name == &"GrassTufts":
				counts["grass_nodes"] = int(counts["grass_nodes"]) + 1
				counts["grass_visible_total"] = int(counts["grass_visible_total"]) + visible_count
			elif mmi.name == &"GroundRocks":
				counts["ground_rock_nodes"] = int(counts["ground_rock_nodes"]) + 1
				counts["ground_rock_visible_total"] = int(counts["ground_rock_visible_total"]) + visible_count
	elif node is Light3D:
		counts["lights"] = int(counts["lights"]) + 1
	elif node is CanvasItem:
		counts["canvas_items"] = int(counts["canvas_items"]) + 1
	for child: Node in node.get_children():
		_count_node_recursive(child, counts, unique_mesh_ids)


func _count_visible_meshes(node: Node) -> int:
	var total: int = 0
	if node is MeshInstance3D and (node as MeshInstance3D).is_visible_in_tree():
		total += 1
	for child: Node in node.get_children():
		total += _count_visible_meshes(child)
	return total


## Census of nodes with engine-driven _process/_physics_process enabled, grouped
## by script file (or engine class). Reveals per-frame GDScript process load
## (e.g. one _process per unit entity / resource node) before CPU probing.
func _processing_census(match_scene: Node) -> Dictionary:
	var counts: Dictionary = {"total_processing": 0, "total_physics": 0}
	_walk_processing(match_scene, counts)
	return counts


func _walk_processing(node: Node, counts: Dictionary) -> void:
	if node.is_processing():
		counts["total_processing"] = int(counts["total_processing"]) + 1
		var key: String = _processing_key(node)
		counts[key] = int(counts.get(key, 0)) + 1
	if node.is_physics_processing():
		counts["total_physics"] = int(counts["total_physics"]) + 1
	for child: Node in node.get_children():
		_walk_processing(child, counts)


func _processing_key(node: Node) -> String:
	var script: Script = node.get_script() as Script
	if script != null and not script.resource_path.is_empty():
		return script.resource_path.get_file().get_basename()
	return node.get_class()


func _capture_screenshot() -> Dictionary:
	var image: Image = root.get_texture().get_image()
	if image == null:
		return {"ok": false, "err": -1, "nonzero": 0}
	var err: Error = image.save_png(_shot_path)
	var nonzero: int = 0
	for y: int in range(0, image.get_height(), 24):
		for x: int in range(0, image.get_width(), 24):
			if image.get_pixel(x, y).a > 0.01:
				nonzero += 1
	print("X11_BENCH_SHOT path=%s err=%d size=%dx%d sampled_nonzero=%d" % [
		_shot_path, err, image.get_width(), image.get_height(), nonzero
	])
	return {
		"ok": err == OK and nonzero > 0 and image.get_width() == 1280 and image.get_height() == 720,
		"err": err, "nonzero": nonzero,
	}


func _apply_probes(match_scene: Node, world: Node) -> void:
	for raw_probe: String in _probes:
		var probe: String = raw_probe.strip_edges().to_lower()
		match probe:
			"no_shadows":
				for node: Node in match_scene.find_children("*", "DirectionalLight3D", true, false):
					(node as DirectionalLight3D).shadow_enabled = false
			"no_glow", "no_fog":
				for node: Node in match_scene.find_children("*", "WorldEnvironment", true, false):
					var world_env: WorldEnvironment = node as WorldEnvironment
					if world_env != null and world_env.environment != null:
						if probe == "no_glow":
							world_env.environment.glow_enabled = false
						else:
							world_env.environment.fog_enabled = false
			"no_hud":
				var hud: Node = match_scene.call("get_hud") as Node if match_scene.has_method("get_hud") else null
				if hud is CanvasLayer:
					(hud as CanvasLayer).visible = false
				elif hud is CanvasItem:
					(hud as CanvasItem).visible = false
			"no_hud_process":
				var hud_proc: Node = match_scene.call("get_hud") as Node if match_scene.has_method("get_hud") else null
				if hud_proc != null:
					hud_proc.set_process(false)
			"no_match_process":
				match_scene.set_process(false)
			"no_anim":
				var anim: Node = match_scene.call("get_animation_controller") as Node if match_scene.has_method("get_animation_controller") else null
				if anim != null and anim.has_method("set_auto_process"):
					anim.call("set_auto_process", false)
			"no_vfx":
				var vfx: Node = match_scene.call("get_vfx_controller") as Node if match_scene.has_method("get_vfx_controller") else null
				if vfx != null and vfx.has_method("set_auto_process"):
					vfx.call("set_auto_process", false)
			"no_healthbars":
				var bars: Node = match_scene.call("get_world_health_bar_layer") as Node if match_scene.has_method("get_world_health_bar_layer") else null
				if bars != null:
					if bars.has_method("set_auto_process"):
						bars.call("set_auto_process", false)
					if bars.has_method("set_display_enabled"):
						bars.call("set_display_enabled", false)
			"no_contact_shadows":
				var field: Node = match_scene.find_child("ContactShadowField", true, false)
				if field is Node3D:
					(field as Node3D).visible = false
			"no_unit_mm", "no_units_render":
				var mm_root: Node = root.get_node_or_null("UnitMultiMeshBatchRoot") as Node
				if mm_root is Node3D:
					(mm_root as Node3D).visible = false
			"no_cull_process":
				var culler_proc: Node = match_scene.call("get_visibility_culler") as Node if match_scene.has_method("get_visibility_culler") else null
				if culler_proc != null:
					culler_proc.set_process(false)
			"no_fog_process":
				for script_key: String in ["fog_of_war_controller", "fog_visibility_presenter"]:
					for node_proc: Node in match_scene.find_children("*", "", true, false):
						var script_res: Script = node_proc.get_script() as Script
						if script_res != null and script_res.resource_path.get_file().get_basename() == script_key:
							node_proc.set_process(false)
			"no_minimap_process":
				var minimap_proc: Node = match_scene.call("get_minimap") as Node if match_scene.has_method("get_minimap") else null
				if minimap_proc != null:
					minimap_proc.set_process(false)
			"no_hud_process_all":
				for node_proc2: Node in match_scene.find_children("*", "", true, false):
					var script_res2: Script = node_proc2.get_script() as Script
					if script_res2 == null:
						continue
					var base2: String = script_res2.resource_path.get_file().get_basename()
					if base2 in [
						"skirmish_hud", "world_health_bar_layer", "skirmish_minimap",
						"territory_site_visual_layer",
						"visibility_culling_controller", "skirmish_animation_controller",
						"battlefield_vfx_controller", "contact_shadow_field",
						"match_ambient_fx_controller", "building_damage_visual",
						"skirmish_match", "rts_camera_controller", "skirmish_cursor_controller",
						"fog_of_war_controller", "fog_visibility_presenter",
					]:
						node_proc2.set_process(false)
			"no_units":
				for player_id: int in _read_active_players(world):
					for raw_unit: Variant in world.call("get_units", player_id) as Array:
						if not (raw_unit is Node):
							continue
						var unit: Node = raw_unit as Node
						var unit_root: Node3D = unit.call("get_visual_root") as Node3D if unit.has_method("get_visual_root") else null
						if unit_root != null:
							unit_root.visible = false
			"no_forests":
				var map: Node = match_scene.call("get_map") as Node if match_scene.has_method("get_map") else null
				if map != null:
					for container_name: String in ["Forests", "Dressing"]:
						var container: Node = map.get_node_or_null(container_name)
						if container is Node3D:
							(container as Node3D).visible = false
			"no_grass", "no_ground_cover":
				var map_cover: Node = match_scene.call("get_map") as Node if match_scene.has_method("get_map") else null
				if map_cover != null:
					for node: Node in map_cover.find_children("GrassTufts", "MultiMeshInstance3D", true, false):
						(node as MultiMeshInstance3D).visible = false
					if probe == "no_ground_cover":
						for node: Node in map_cover.find_children("GroundRocks", "MultiMeshInstance3D", true, false):
							(node as MultiMeshInstance3D).visible = false
			"no_canvas_layers":
				for node: Node in match_scene.find_children("*", "CanvasLayer", true, false):
					var layer: CanvasLayer = node as CanvasLayer
					if layer != null:
						layer.visible = false
			_:
				print("X11_BENCH_UNKNOWN_PROBE %s" % probe)


## Deterministic fingerprint of authoritative unit state after the run (same
## fixed 1/30 s tick per frame for identical inputs). Used to verify benchmark
## re-runs and simulation-neutral presentation optimizations.
func _sim_fingerprint(world: Node, active: Array[int]) -> Dictionary:
	var unit_count: int = 0
	var accumulator: int = 2166136261
	for player_id: int in active:
		var units: Array = world.call("get_units", player_id) as Array
		unit_count += units.size()
		for raw_unit: Variant in units:
			if not (raw_unit is Node):
				continue
			var unit: Node = raw_unit as Node
			var entity_id: int = int(unit.call("get_entity_id")) if unit.has_method("get_entity_id") else 0
			var pos: Vector3 = (unit as Node3D).position if unit is Node3D else Vector3.ZERO
			var health: float = float(unit.call("get_health")) if unit.has_method("get_health") else 0.0
			for value: float in [float(entity_id), pos.x, pos.y, pos.z, health]:
				accumulator = ((accumulator ^ int(round(value * 1000.0))) * 16777619) & 0x7fffffff
	return {
		"units": unit_count,
		"elapsed_s": snappedf(float(world.call("get_match_elapsed_seconds")), 0.001),
		"state_hash": accumulator,
	}


## Optional synchronous CPU timing of per-frame steps (BENCH_CPU_PROBES=1).
## Runs after the rendered measurement/screenshot so it never affects frame
## samples; advances presentation-only state a few ticks. Covers the remaining
## per-frame processes: input/cursor _process + picking, match _process, camera
## rig, animation advance/refresh, unit multimesh tick, per-entity unit/resource
## _process loops, health bars, VFX/ambient FX, fog, contact shadows, culling,
## HUD + HUD refresh + minimap, atmosphere, and world physics/tick.
func _run_cpu_probes(match_scene: Node, world: Node, active: Array[int]) -> void:
	var iters: int = _probe_iters
	var heavy: int = maxi(1, mini(iters, 5))
	_time_callable("world_advance", iters, func() -> void:
		world.call("advance", BenchLib.TICK_DELTA)
	)
	if OS.get_environment("BENCH_WORLD_PROBES").strip_edges() == "1":
		_run_world_phase_probes(world, heavy)
	_time_callable("physics_tick", iters, func() -> void:
		world.call("_physics_process", BenchLib.TICK_DELTA)
	)
	_time_callable("match_process", iters, func() -> void:
		match_scene.call("_process", BenchLib.TICK_DELTA)
	)
	var rig: Node = match_scene.call("get_camera_rig") as Node if match_scene.has_method("get_camera_rig") else null
	if rig != null and rig.has_method("_process"):
		_time_callable("camera_rig_process", iters, func() -> void:
			rig.call("_process", BenchLib.TICK_DELTA)
		)
	var cursor: Node = match_scene.call("get_cursor_controller") as Node if match_scene.has_method("get_cursor_controller") else null
	if cursor != null:
		if cursor.has_method("_process"):
			# 0.35 s delta guarantees the 0.04 s poll accumulator fires update_now.
			_time_callable("cursor_controller_process", iters, func() -> void:
				cursor.call("_process", 0.35)
			)
		if cursor.has_method("update_now"):
			_time_callable("cursor_update_now", iters, func() -> void:
				cursor.call("update_now")
			)
	var input_controller: Node = match_scene.call("get_input_controller") as Node if match_scene.has_method("get_input_controller") else null
	var center_screen: Vector2 = root.get_visible_rect().size * 0.5
	if input_controller != null:
		if input_controller.has_method("pick_entity"):
			_time_callable("input_pick_entity", iters, func() -> void:
				input_controller.call("pick_entity", center_screen)
			)
		if input_controller.has_method("_unhandled_input"):
			_time_callable("input_unhandled_motion", iters, func() -> void:
				var motion := InputEventMouseMotion.new()
				motion.position = center_screen
				input_controller.call("_unhandled_input", motion)
			)
	if cursor != null and input_controller != null and cursor.has_method("set_mouse_position_override") \
			and cursor.has_method("update_now"):
		var hover_cache: Variant = input_controller.get("_hover_pick_cache")
		var cursor_iters: int = maxi(iters, 20)
		if rig != null and rig.has_method("set_focus_immediate"):
			rig.call("set_focus_immediate", _clash_focus)
		if hover_cache != null and hover_cache.has_method("reset_stats"):
			hover_cache.call("reset_stats")
		var moving_index: Array[int] = [0]
		_time_callable("cursor_moving_update_now", cursor_iters, func() -> void:
			moving_index[0] += 1
			cursor.call("set_mouse_position_override", center_screen + Vector2(
				float(moving_index[0] % 13) * 11.0 - 66.0,
				float(moving_index[0] % 7) * 9.0 - 27.0
			))
			cursor.call("update_now")
		)
		if hover_cache != null and hover_cache.has_method("get_stats"):
			var moving_stats: Dictionary = hover_cache.call("get_stats") as Dictionary
			print("X11_BENCH_CURSOR_MOVING_STATS %s" % _format_dict({
				"polls": int(moving_stats.get("polls", 0)),
				"hits": int(moving_stats.get("hits", 0)),
				"hit_rate": float(moving_stats.get("hit_rate", 0.0)),
				"repicks": int(moving_stats.get("repicks", 0)),
				"broadphase_repicks": int(moving_stats.get("broadphase_repicks", 0)),
				"full_repicks": int(moving_stats.get("full_repicks", 0)),
				"avg_candidates": float(moving_stats.get("avg_candidate_count", 0.0)),
				"last_candidates": int(moving_stats.get("last_candidate_count", 0)),
				"avg_pick_ms": float(moving_stats.get("avg_pick_usec", 0)) / 1000.0,
				"max_pick_ms": float(moving_stats.get("max_pick_usec", 0)) / 1000.0,
				"avg_repick_ms": float(moving_stats.get("avg_repick_usec", 0)) / 1000.0,
				"max_repick_ms": float(moving_stats.get("max_repick_usec", 0)) / 1000.0,
			}))
		if rig != null and rig.has_method("set_focus_immediate") and rig.has_method("get_focus_point"):
			if hover_cache != null and hover_cache.has_method("reset_stats"):
				hover_cache.call("reset_stats")
			rig.call("set_focus_immediate", _clash_focus)
			cursor.call("set_mouse_position_override", center_screen)
			var focus_base: Vector3 = _clash_focus
			var pan_index: Array[int] = [0]
			_time_callable("cursor_edge_pan_update_now", cursor_iters, func() -> void:
				pan_index[0] += 1
				var direction: float = -1.0 if pan_index[0] % 2 == 0 else 1.0
				rig.call("set_focus_immediate", focus_base + Vector3(direction * float(pan_index[0]) * 0.2, 0.0, 0.0))
				cursor.call("update_now")
			)
			if hover_cache != null and hover_cache.has_method("get_stats"):
				var pan_stats: Dictionary = hover_cache.call("get_stats") as Dictionary
				print("X11_BENCH_CURSOR_EDGE_PAN_STATS %s" % _format_dict({
					"polls": int(pan_stats.get("polls", 0)),
					"hits": int(pan_stats.get("hits", 0)),
					"hit_rate": float(pan_stats.get("hit_rate", 0.0)),
					"repicks": int(pan_stats.get("repicks", 0)),
					"broadphase_repicks": int(pan_stats.get("broadphase_repicks", 0)),
					"full_repicks": int(pan_stats.get("full_repicks", 0)),
					"camera_revalidations": int(pan_stats.get("camera_revalidations", 0)),
					"suppressed_repicks": int(pan_stats.get("suppressed_repicks", 0)),
					"last_candidates": int(pan_stats.get("last_candidate_count", 0)),
					"avg_pick_ms": float(pan_stats.get("avg_pick_usec", 0)) / 1000.0,
					"max_pick_ms": float(pan_stats.get("max_pick_usec", 0)) / 1000.0,
					"avg_repick_ms": float(pan_stats.get("avg_repick_usec", 0)) / 1000.0,
					"max_repick_ms": float(pan_stats.get("max_repick_usec", 0)) / 1000.0,
				}))
	if OS.get_environment("BENCH_PICK_PARITY").strip_edges() == "1" and input_controller != null \
			and input_controller.has_method("pick_entity"):
		var hover_cache: Variant = input_controller.get("_hover_pick_cache")
		if hover_cache != null and hover_cache.has_method("clear"):
			hover_cache.call("clear")
		var checked: int = 0
		var non_null: int = 0
		var mismatches: int = 0
		var viewport_rect: Vector2 = root.get_visible_rect().size
		for row: int in range(-2, 3):
			for col: int in range(-4, 5):
				var probe_pos: Vector2 = viewport_rect * 0.5 + Vector2(
					float(col) * viewport_rect.x * 0.09,
					float(row) * viewport_rect.y * 0.11
				)
				var cached_pick: Variant = input_controller.call("pick_entity", probe_pos)
				var full_pick: Variant = input_controller.call("pick_entity", probe_pos, true)
				checked += 1
				if full_pick != null:
					non_null += 1
				if cached_pick != full_pick:
					mismatches += 1
					if mismatches <= 5:
						var cached_pos: Variant = (cached_pick as Node3D).global_position if cached_pick is Node3D else Vector3.ZERO
						var full_pos: Variant = (full_pick as Node3D).global_position if full_pick is Node3D else Vector3.ZERO
						print("X11_BENCH_PICK_PARITY_MISMATCH pos=%s cached=%s@%s full=%s@%s" % [
							str(probe_pos), str(cached_pick), str(cached_pos), str(full_pick), str(full_pos)
						])
		print("X11_BENCH_PICK_PARITY checked=%d non_null=%d mismatches=%d" % [checked, non_null, mismatches])
	var picker: Node = match_scene.call("get_world_picker") as Node if match_scene.has_method("get_world_picker") else null
	if picker != null and picker.has_method("pick_ground"):
		var pick_index: int = 0
		_time_callable("world_picker_pick_ground", iters, func() -> void:
			pick_index += 1
			# Vary screen position to defeat the 100 ms same-screen cache.
			picker.call("pick_ground", center_screen + Vector2(float(pick_index % 11) * 7.0, float(pick_index % 13) * 5.0))
		)
	var anim: Node = match_scene.call("get_animation_controller") as Node if match_scene.has_method("get_animation_controller") else null
	if anim != null and anim.has_method("advance"):
		_time_callable("animation_advance", iters, func() -> void:
			anim.call("advance", BenchLib.TICK_DELTA)
		)
		if anim.has_method("get_tracked_ids") and anim.has_method("get_animator_for"):
			var tracked_ids: Array = anim.call("get_tracked_ids") as Array
			var animators: Array = []
			for raw_id: Variant in tracked_ids:
				var tracked_animator: Variant = anim.call("get_animator_for", int(raw_id))
				if tracked_animator != null and tracked_animator is ProceduralAnimator:
					animators.append(tracked_animator)
			_time_callable("animation_animators_only", heavy, func() -> void:
				for raw_animator: Variant in animators:
					(raw_animator as ProceduralAnimator).advance(BenchLib.TICK_DELTA)
			)
			_time_callable("animation_advance_plus_multimesh", heavy, func() -> void:
				anim.call("advance", BenchLib.TICK_DELTA)
				if UnitMultiMeshBatch.enabled:
					UnitMultiMeshBatch.tick_now()
			)
			_print_animation_mode_census(animators)
			var census_camera: Camera3D = root.get_camera_3d()
			if census_camera != null:
				var lod_counts: Dictionary = {}
				var hidden_roots: int = 0
				for raw_a_lod: Variant in animators:
					var anim_lod: ProceduralAnimator = raw_a_lod as ProceduralAnimator
					var host_lod: Node3D = anim_lod.get_host() as Node3D
					if host_lod == null:
						continue
					var div_lod: int = SkirmishAnimationLod.divisor_for_positions(
						census_camera.global_position, host_lod.global_position
					)
					lod_counts[div_lod] = int(lod_counts.get(div_lod, 0)) + 1
					var root_lod: Node3D = anim_lod.get_visual_root()
					if root_lod != null and not root_lod.visible:
						hidden_roots += 1
				print("X11_BENCH_ANIM_LOD camera_pos=%s counts=%s hidden_visual_roots=%d" % [
					str(census_camera.global_position), str(lod_counts), hidden_roots
				])
			var idle_fast: Array = []
			var idle_blend: Array = []
			var move_list: Array = []
			var attack_list: Array = []
			for raw_animator2: Variant in animators:
				var aa: ProceduralAnimator = raw_animator2 as ProceduralAnimator
				if aa._mode == ProceduralAnimator.Mode.ATTACK:
					attack_list.append(aa)
				elif aa._mode == ProceduralAnimator.Mode.MOVE:
					move_list.append(aa)
				elif aa._blender._pending or aa._blender._active or not aa._idle_cache_valid:
					idle_blend.append(aa)
				else:
					idle_fast.append(aa)
			_time_callable("anim_idle_fast", heavy, func() -> void:
				for raw_a: Variant in idle_fast:
					(raw_a as ProceduralAnimator).advance(BenchLib.TICK_DELTA)
			)
			_time_callable("anim_idle_blend", heavy, func() -> void:
				for raw_a: Variant in idle_blend:
					(raw_a as ProceduralAnimator).advance(BenchLib.TICK_DELTA)
			)
			_time_callable("anim_move", heavy, func() -> void:
				for raw_a: Variant in move_list:
					(raw_a as ProceduralAnimator).advance(BenchLib.TICK_DELTA)
			)
			_time_callable("anim_attack", heavy, func() -> void:
				for raw_a: Variant in attack_list:
					(raw_a as ProceduralAnimator).advance(BenchLib.TICK_DELTA)
			)
			print("X11_BENCH_ANIM_GROUPS idle_fast=%d idle_blend=%d move=%d attack=%d" % [idle_fast.size(), idle_blend.size(), move_list.size(), attack_list.size()])
	if anim != null and anim.has_method("refresh_from_world"):
		_time_callable("animation_refresh", 4, func() -> void:
			anim.call("refresh_from_world")
		)
	if UnitMultiMeshBatch.enabled:
		_time_callable("unit_multimesh_tick", iters, func() -> void:
			UnitMultiMeshBatch.tick_now()
		)
	var unit_nodes: Array[Node] = []
	for player_id: int in active:
		for raw_unit: Variant in world.call("get_units", player_id) as Array:
			if raw_unit is Node:
				unit_nodes.append(raw_unit as Node)
	_time_callable("unit_entities_process", heavy, func() -> void:
		for unit: Node in unit_nodes:
			unit.call("_process", BenchLib.TICK_DELTA)
	)
	var resource_nodes: Array[Node] = []
	for raw_node: Variant in world.call("get_resource_nodes") as Array:
		if raw_node is Node:
			resource_nodes.append(raw_node as Node)
	if not resource_nodes.is_empty():
		_time_callable("resource_nodes_process", heavy, func() -> void:
			for node: Node in resource_nodes:
				node.call("_process", BenchLib.TICK_DELTA)
		)
	var bars: Node = match_scene.call("get_world_health_bar_layer") as Node if match_scene.has_method("get_world_health_bar_layer") else null
	if bars != null and bars.has_method("advance"):
		_time_callable("health_bars_advance", iters, func() -> void:
			bars.call("advance", BenchLib.TICK_DELTA)
		)
		if bars.has_method("_collect_candidates"):
			_time_callable("health_candidates", heavy, func() -> void:
				bars.call("_collect_candidates")
			)
		if bars.has_method("_observe_step"):
			_time_callable("health_observe_step", heavy, func() -> void:
				bars.call("_observe_step")
			)
		if bars.has_method("_rank_observations"):
			_time_callable("health_rank_only", heavy, func() -> void:
				bars.call("_rank_observations", bars.get("_pending_observations"))
			)
		var active_camera: Camera3D = root.get_camera_3d()
		if active_camera != null and bars.has_method("_rebuild_drawn_bars"):
			_time_callable("health_rebuild_bars", iters, func() -> void:
				bars.call("_rebuild_drawn_bars", active_camera)
			)
	var vfx: Node = match_scene.call("get_vfx_controller") as Node if match_scene.has_method("get_vfx_controller") else null
	if vfx != null and vfx.has_method("advance"):
		_time_callable("vfx_advance", iters, func() -> void:
			vfx.call("advance", BenchLib.TICK_DELTA)
		)
		if vfx.has_method("get_effect_count"):
			print("X11_BENCH_VFX_STATE effects=%d tracked=%s" % [
				int(vfx.call("get_effect_count")),
				str(vfx.call("get_tracked_count")) if vfx.has_method("get_tracked_count") else "?",
			])
		if vfx.has_method("_tick_tracked"):
			_time_callable("vfx_tick_tracked", heavy, func() -> void:
				vfx.call("_tick_tracked", BenchLib.TICK_DELTA)
			)
		if vfx.has_method("_tick_effects"):
			_time_callable("vfx_tick_effects", iters, func() -> void:
				vfx.call("_tick_effects", BenchLib.TICK_DELTA)
			)
	var ambient: Node = match_scene.get_node_or_null("MatchAmbientFx")
	if ambient != null and ambient.has_method("advance"):
		_time_callable("ambient_fx_advance", iters, func() -> void:
			ambient.call("advance", BenchLib.TICK_DELTA)
		)
	var fog: Node = match_scene.call("get_fog_controller") as Node if match_scene.has_method("get_fog_controller") else null
	if fog != null and fog.has_method("update_now"):
		_time_callable("fog_update_now", heavy, func() -> void:
			fog.call("update_now")
		)
	var culler: Node = match_scene.call("get_visibility_culler") as Node if match_scene.has_method("get_visibility_culler") else null
	if culler != null and culler.has_method("update_now"):
		_time_callable("culling_update", iters, func() -> void:
			culler.call("update_now")
		)
	var shadow_field: Node = match_scene.find_child("ContactShadowField", true, false)
	if shadow_field != null and shadow_field.has_method("_process"):
		_time_callable("contact_shadow_process", heavy, func() -> void:
			shadow_field.call("_process", 0.35)
		)
	var hud: Node = match_scene.call("get_hud") as Node if match_scene.has_method("get_hud") else null
	if hud != null and hud.has_method("_process"):
		_time_callable("hud_process", iters, func() -> void:
			hud.call("_process", BenchLib.TICK_DELTA)
		)
	if match_scene.has_method("_refresh_hud"):
		_time_callable("hud_refresh", heavy, func() -> void:
			match_scene.call("_refresh_hud", false)
		)
	var minimap: Node = match_scene.call("get_minimap") as Node if match_scene.has_method("get_minimap") else null
	if minimap != null and minimap.has_method("advance"):
		_time_callable("minimap_advance_due", heavy, func() -> void:
			minimap.call("advance", 1.1)
		)
	if minimap != null and minimap.has_method("refresh"):
		_time_callable("minimap_refresh", heavy, func() -> void:
			minimap.call("refresh")
		)
	if minimap != null and minimap.has_method("request_refresh"):
		_time_callable("minimap_request_refresh", 1, func() -> void:
			minimap.call("request_refresh")
		)
		_time_callable("minimap_slice_advance", 12, func() -> void:
			minimap.call("advance", 0.016)
		)
	for env_node: Node in match_scene.find_children("*", "WorldEnvironment", true, false):
		if env_node.has_method("_process"):
			_time_callable("atmosphere_process", heavy, func() -> void:
				env_node.call("_process", 0.6)
			)
			break


func _run_world_phase_probes(world: Node, iterations: int) -> void:
	var ai_controllers: Dictionary = world.get("_ai_controllers") as Dictionary if world.get("_ai_controllers") != null else {}
	print("X11_BENCH_WORLD_STATE ai_controllers=%d units=%d resource_nodes=%d" % [
		ai_controllers.size(),
		(world.call("get_units", 1) as Array).size() + (world.call("get_units", 2) as Array).size(),
		(world.call("get_resource_nodes") as Array).size(),
	])
	_time_callable("world_tick_units", iterations, func() -> void:
		world.call("_tick_units", BenchLib.TICK_DELTA)
	)
	var probe_units: Array[SkirmishUnitEntity] = []
	var raw_active: Variant = world.call("get_active_player_ids")
	if raw_active is Array:
		for player_id: Variant in raw_active as Array:
			var player_units: Array = world.call("get_units", int(player_id)) as Array
			for raw_unit: Variant in player_units:
				if raw_unit is SkirmishUnitEntity:
					probe_units.append(raw_unit as SkirmishUnitEntity)
	if not probe_units.is_empty():
		_time_callable("world_resolve_unit_spacing", iterations, func() -> void:
			world.call("_resolve_unit_spacing", probe_units)
		)
		_time_callable("world_tick_auto_attack", iterations, func() -> void:
			world.call("_tick_auto_attack", probe_units)
		)
		_time_callable("world_resolve_units_inside_buildings", iterations, func() -> void:
			world.call("_resolve_units_inside_solid_buildings")
		)
		_time_callable("world_enforce_bounds", iterations, func() -> void:
			world.call("enforce_world_bounds", true)
		)
		_time_callable("world_tick_move_tasks", iterations, func() -> void:
			for raw_unit_m: Variant in probe_units:
				var unit_m: SkirmishUnitEntity = raw_unit_m as SkirmishUnitEntity
				if unit_m._state != null and unit_m._state._is_alive \
						and unit_m._task == SkirmishUnitEntity.TASK_MOVE:
					world.call("_tick_move_task", unit_m, BenchLib.TICK_DELTA)
		)
		_time_callable("world_tick_attack_tasks", iterations, func() -> void:
			for raw_unit_a: Variant in probe_units:
				var unit_a: SkirmishUnitEntity = raw_unit_a as SkirmishUnitEntity
				if unit_a._state != null and unit_a._state._is_alive \
						and unit_a._task == SkirmishUnitEntity.TASK_ATTACK:
					world.call("_tick_attack_task", unit_a, BenchLib.TICK_DELTA)
		)
	_time_callable("world_tick_resource_nodes", iterations, func() -> void:
		world.call("_tick_resource_nodes", BenchLib.TICK_DELTA)
	)
	_time_callable("world_visibility_cadence", iterations, func() -> void:
		var vis: Variant = world.get("_visibility")
		if vis != null and (vis as Object).has_method("tick_cadence"):
			(vis as Object).call("tick_cadence")
	)
	for phase_method: String in [
		"_tick_research", "_tick_age_advance", "_tick_production", "_tick_upgrades",
		"_tick_gates", "_tick_income", "_tick_fields", "_tick_garrison_alarm",
		"_tick_combat_morale", "_tick_towers", "_tick_healing",
	]:
		_time_callable("world%s" % phase_method, iterations, func() -> void:
			world.call(phase_method, BenchLib.TICK_DELTA)
		)
	var territory: Variant = world.get("_territory_service")
	if territory != null and territory is Object and (territory as Object).has_method("tick"):
		_time_callable("world_territory_tick", iterations, func() -> void:
			(territory as Object).call("tick", BenchLib.TICK_DELTA)
		)
	for service_key: String in ["_hero_ranged_service", "_hero_skill_service", "_hero_rpg_service", "_conversion_service"]:
		var svc: Variant = world.get(service_key)
		if svc != null and svc is Object and (svc as Object).has_method("tick"):
			_time_callable("world%s_tick" % service_key, iterations, func() -> void:
				(svc as Object).call("tick", BenchLib.TICK_DELTA)
			)
		elif svc != null and svc is Object and (svc as Object).has_method("advance"):
			_time_callable("world%s_advance" % service_key, iterations, func() -> void:
				(svc as Object).call("advance", BenchLib.TICK_DELTA)
			)
	if not ai_controllers.is_empty():
		var ai_probe_iters: int = maxi(iterations, 30)
		_time_callable("world_ai_advance", ai_probe_iters, func() -> void:
			for raw_ai: Variant in ai_controllers.values():
				if raw_ai != null and (raw_ai as Object).has_method("advance"):
					(raw_ai as Object).call("advance", BenchLib.TICK_DELTA)
		)


func _print_animation_mode_census(animators: Array) -> void:
	var modes: Dictionary = {}
	var aim_l: int = 0
	var aim_r: int = 0
	var limbs_total: int = 0
	var gait_active: int = 0
	var idle_cache_valid: int = 0
	var idle_fast_hit: int = 0
	var blender_active: int = 0
	var blender_pending: int = 0
	var idle_cache_invalid: int = 0
	var idle_hit_timer: int = 0
	var idle_pop_timer: int = 0
	var idle_scale_mismatch: int = 0
	var blender_elapsed_sum: float = 0.0
	var blender_duration_sum: float = 0.0
	var idle_reason: Dictionary = {}
	var weapon_kinds: Dictionary = {}
	for raw_animator: Variant in animators:
		var a: ProceduralAnimator = raw_animator as ProceduralAnimator
		var mode_name: String = String(a.get_mode_name())
		modes[mode_name] = int(modes.get(mode_name, 0)) + 1
		if a._mode == ProceduralAnimator.Mode.IDLE:
			if a._idle_cache_valid:
				idle_cache_valid += 1
			else:
				idle_cache_invalid += 1
			if a._blender._pending:
				blender_pending += 1
			if a._blender._active:
				blender_active += 1
			if a._hit_timer > 0.0:
				idle_hit_timer += 1
			if a._pop_timer > 0.0:
				idle_pop_timer += 1
			if a._visual_root != null and a._visual_root.scale != a._root_base_scale:
				idle_scale_mismatch += 1
			var why: String = ""
			if not a._idle_cache_valid:
				why = "cache_invalid"
			elif a._blender._pending or a._blender._active:
				why = "blender"
			elif a._attack_timer > 0.0 or a._hit_timer > 0.0 or a._pop_timer > 0.0:
				why = "timer"
			elif a._gait != null and not (a._gait.speed == 0.0 and a._gait._window_time == 0.0):
				why = "gait"
			elif a._visual_root == null or a._visual_root.scale != a._root_base_scale:
				why = "scale"
			elif a._has_facing_target or a._facing_offset_y != 0.0 or a._applied_facing_offset_y != 0.0:
				why = "facing"
			if why == "":
				idle_fast_hit += 1
			else:
				idle_reason[why] = int(idle_reason.get(why, 0)) + 1
			if a._blender._active:
				blender_elapsed_sum += a._blender._elapsed
				blender_duration_sum += a._blender._duration
		if a._weapon_aim_l_requested:
			aim_l += 1
		if a._weapon_aim_r_requested:
			aim_r += 1
		limbs_total += a._limb_list.size()
		if a._gait != null and (a._gait.speed > 0.0 or a._gait._window_time > 0.0):
			gait_active += 1
		var wk: String = String(a._weapon_kind)
		weapon_kinds[wk] = int(weapon_kinds.get(wk, 0)) + 1
	var parts: PackedStringArray = PackedStringArray()
	var mode_keys: Array = modes.keys()
	mode_keys.sort()
	for key: Variant in mode_keys:
		parts.append("%s=%d" % [str(key), int(modes[key])])
	var wk_parts: PackedStringArray = PackedStringArray()
	var wk_keys: Array = weapon_kinds.keys()
	wk_keys.sort()
	for key: Variant in wk_keys:
		wk_parts.append("%s=%d" % [str(key), int(weapon_kinds[key])])
	var reason_parts: PackedStringArray = PackedStringArray()
	var reason_keys: Array = idle_reason.keys()
	reason_keys.sort()
	for key: Variant in reason_keys:
		reason_parts.append("%s=%d" % [str(key), int(idle_reason[key])])
	print("X11_BENCH_ANIM_CENSUS animators=%d modes=%s aim_l=%d aim_r=%d limbs_avg=%.2f gait_active=%d idle_cache_valid=%d idle_fast_hit=%d idle_cache_invalid=%d blender_pending=%d blender_active=%d hit_timer=%d pop_timer=%d scale_mismatch=%d idle_miss=%s weapons=%s" % [
		animators.size(), ",".join(parts), aim_l, aim_r,
		float(limbs_total) / maxf(float(animators.size()), 1.0), gait_active,
		idle_cache_valid, idle_fast_hit, idle_cache_invalid, blender_pending,
		blender_active, idle_hit_timer, idle_pop_timer, idle_scale_mismatch,
		",".join(reason_parts), ",".join(wk_parts)
	])
	if blender_active > 0:
		print("X11_BENCH_ANIM_BLENDER active=%d avg_elapsed=%.3f avg_duration=%.3f" % [
			blender_active, blender_elapsed_sum / float(blender_active),
			blender_duration_sum / float(blender_active)
		])
	var attack_keys: Dictionary = {}
	var attack_total: int = 0
	var move_keys: Dictionary = {}
	var move_total: int = 0
	for raw_animator3: Variant in animators:
		var ac: ProceduralAnimator = raw_animator3 as ProceduralAnimator
		if ac._mode == ProceduralAnimator.Mode.ATTACK:
			attack_total += 1
			var p: float = fmod(ac._mode_time, ProceduralAnimator.ATTACK_CYCLE) / ProceduralAnimator.ATTACK_CYCLE
			attack_keys["%s|%s|%s|%.4f" % [String(ac._weapon_kind), String(ac._offhand_kind), str(ac._limb_list.size()), p]] = true
		elif ac._mode == ProceduralAnimator.Mode.MOVE:
			move_total += 1
			move_keys["%s|%s|%.3f|%.2f" % [String(ac._weapon_kind), String(ac._offhand_kind), snappedf(ac._stride_phase, 0.001), snappedf(ac._gait.speed_ratio if ac._gait != null else 0.0, 0.01)]] = true
	print("X11_BENCH_ANIM_CACHE attack_total=%d attack_unique=%d move_total=%d move_unique=%d" % [
		attack_total, attack_keys.size(), move_total, move_keys.size()
	])


## Diagnostic: CPU-only per-node frame profile at target 60 FPS presentation
## delta. Pauses the tree, advances the world once per frame (as the benchmark
## does) and manually calls every processing node's `_process(1/60)` in tree
## order so cadence-gated work averages like real 60 FPS frames.
func _run_manual_frame_profile(match_scene: Node, world: Node) -> void:
	var node_frames_text: String = OS.get_environment("BENCH_MANUAL_FRAMES").strip_edges()
	var frame_count: int = int(node_frames_text) if node_frames_text.is_valid_int() else 30
	frame_count = maxi(frame_count, 1)
	var nodes: Array[Node] = []
	_collect_processing_nodes(match_scene, nodes)
	for child: Node in root.get_children():
		if child.is_processing() and not nodes.has(child) and not (child is _ProcessMarker):
			nodes.append(child)
	var filenames: Array[String] = []
	var totals: Array[float] = []
	var maxima: Array[float] = []
	for node: Node in nodes:
		var script: Script = node.get_script() as Script
		filenames.append(script.resource_path.get_file() if script != null else String(node.name))
		totals.append(0.0)
		maxima.append(0.0)
	paused = true
	var world_total_ms: float = 0.0
	var world_max_ms: float = 0.0
	var delta: float = 1.0 / 60.0
	for _frame: int in range(frame_count):
		var ws: int = Time.get_ticks_usec()
		world.call("advance", BenchLib.TICK_DELTA)
		var wms: float = float(Time.get_ticks_usec() - ws) / 1000.0
		world_total_ms += wms
		world_max_ms = maxf(world_max_ms, wms)
		for index: int in range(nodes.size()):
			var node: Node = nodes[index]
			if node == world or not node.has_method("_process"):
				continue
			var start: int = Time.get_ticks_usec()
			node.call("_process", delta)
			var ms: float = float(Time.get_ticks_usec() - start) / 1000.0
			totals[index] += ms
			maxima[index] = maxf(maxima[index], ms)
	var rows: Array[Dictionary] = []
	var sum_avg: float = 0.0
	for index: int in range(nodes.size()):
		var avg: float = totals[index] / float(frame_count)
		if avg <= 0.0:
			continue
		sum_avg += avg
		rows.append({
			"name": str(nodes[index].name), "script": filenames[index],
			"avg_ms": avg, "max_ms": maxima[index],
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["avg_ms"]) > float(b["avg_ms"])
	)
	print("X11_BENCH_MANUAL_FRAME frames=%d delta=%.5f total_nodes_avg_ms=%.3f world_advance_avg_ms=%.3f world_advance_max_ms=%.3f" % [
		frame_count, delta, sum_avg, world_total_ms / float(frame_count), world_max_ms,
	])
	for row: Dictionary in rows:
		print("X11_BENCH_MANUAL_NODE %s (%s) avg_ms=%.4f max_ms=%.4f" % [
			String(row["name"]), String(row["script"]),
			float(row["avg_ms"]), float(row["max_ms"]),
		])
	var anim_prof: Node = match_scene.call("get_animation_controller") as Node if match_scene.has_method("get_animation_controller") else null
	if anim_prof != null and anim_prof.get("_lod_buckets") != null:
		var ab: Array = anim_prof.get("_lod_buckets") as Array
		var parts: PackedStringArray = PackedStringArray()
		for div: int in range(1, ab.size()):
			var total: int = 0
			for phase_bucket: Variant in ab[div] as Array:
				total += (phase_bucket as Array).size()
			parts.append("d%d=%d" % [div, total])
		print("X11_BENCH_MANUAL_BUCKETS anim=%s mm_bindings=%d" % [",".join(parts), UnitMultiMeshBatch.get_binding_count()])
		var tracked_map: Dictionary = anim_prof.get("_tracked") as Dictionary
		var idle_record_count: int = 0
		var hidden_record_count: int = 0
		var root_only_count: int = 0
		for raw_rec: Variant in tracked_map.values():
			if raw_rec == null:
				continue
			if bool((raw_rec as Object).get("lod_idle")):
				idle_record_count += 1
			if bool((raw_rec as Object).get("was_hidden")):
				hidden_record_count += 1
			var root_only_raw: Variant = (raw_rec as Object).get("batch_root_only")
			if root_only_raw is bool and bool(root_only_raw as bool):
				root_only_count += 1
		print("X11_BENCH_MANUAL_ANIM_STATE tracked=%d idle_lod=%d hidden=%d root_only=%d" % [
			tracked_map.size(), idle_record_count, hidden_record_count, root_only_count
		])
	paused = false


## Diagnostic: times each scripted node's per-frame `_process(delta)` with the
## measured average frame delta (so cadence-gated work fires like the real
## frames did) and prints a sorted breakdown. Runs after the measurements.
func _run_node_process_profile(match_scene: Node, delta: float) -> void:
	var nodes: Array[Node] = []
	_collect_processing_nodes(match_scene, nodes)
	for child: Node in root.get_children():
		if child.is_processing() and not nodes.has(child):
			nodes.append(child)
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
		rows.append({
			"name": str(node.name),
			"script": script.resource_path.get_file(),
			"avg_ms": elapsed_ms,
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["avg_ms"]) > float(b["avg_ms"])
	)
	print("X11_BENCH_NODE_PROFILE delta=%.4f nodes=%d total_avg_ms=%.3f" % [delta, rows.size(), total])
	for row: Dictionary in rows:
		print("X11_BENCH_NODE_PROCESS %s (%s) avg_ms=%.4f" % [
			String(row["name"]), String(row["script"]), float(row["avg_ms"])
		])


func _collect_processing_nodes(node: Node, out: Array[Node]) -> void:
	if node.is_processing():
		out.append(node)
	for child: Node in node.get_children():
		_collect_processing_nodes(child, out)


func _time_callable(label: String, iterations: int, action: Callable) -> void:
	var samples: Array[float] = []
	for _index: int in range(iterations):
		var start: int = Time.get_ticks_usec()
		action.call()
		samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
	var summary: Dictionary = BenchLib.summarize(samples)
	print("X11_BENCH_CPU_PROBE %s iterations=%d avg_ms=%.4f p50_ms=%.4f p95_ms=%.4f max_ms=%.4f" % [
		label, iterations, float(summary["avg_ms"]), float(summary["p50_ms"]),
		float(summary["p95_ms"]), float(summary["max_ms"]),
	])
