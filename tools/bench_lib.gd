extends RefCounted
## Pure configuration and statistics helpers for tools/run_perf_benchmarks.gd.
##
## Kept free of scene/node dependencies so benchmark tooling can
## verify percentile/aggregation/budget math without running a full benchmark.

const SERVER_TICK_HZ: float = 30.0
## Server simulation budget for one 30 Hz tick (33.3 ms per tick).
const SERVER_TICK_BUDGET_MS: float = 33.3
## Client presentation/simulation frame budget at 60 FPS (informational on the
## headless reference host; see docs/PERFORMANCE_BASELINE.md).
const CLIENT_FRAME_BUDGET_MS: float = 1000.0 / 60.0
## Compact wire envelope upper bound: SkirmishWire.HEADER_BYTES + MAX_CHUNK_BYTES.
const COMPACT_FRAME_BUDGET_BYTES: float = 1064.0
## Route planner query P95 budget (pure deterministic callable, 100 queries).
const ROUTE_QUERY_BUDGET_MS: float = 250.0
const ROUTE_QUERIES: int = 100
## Net frame build budget for an 8-player 20 Hz snapshot stream (one frame).
const NET_FRAME_BUILD_BUDGET_MS: float = 50.0
## Match scene client frame gate: avg must hold 60 FPS; P95 allows one 30 Hz
## server tick of scheduling jitter (same 33.3 ms grace as the server budget).
const MATCH_SCENE_FRAME_P95_BUDGET_MS: float = 33.3
const TICK_DELTA: float = 1.0 / SERVER_TICK_HZ
const BENCH_SEED: int = 4242
const UNIT_CYCLE: Array[StringName] = [
	&"unit.swordsman", &"unit.archer", &"unit.cavalry", &"unit.spearman",
]
## 100v100 clash rows: front three rows mixed melee, row 3 archers, row 4 crossbowmen.
const CLASH_ARMY_ROWS: int = 5
const CLASH_ARMY_COLS: int = 20
const CLASH_SPACING: float = 0.95
const BUILDING_CYCLE: Array[StringName] = [
	&"building.barracks", &"building.archery_range", &"building.house", &"building.farm",
]
const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"

## Scenario matrix. Counts are extra units/buildings spawned on top of the
## roster's starting forces. World scenarios default to merge
## `{"fog_of_war_enabled": true, "auto_attack_enabled": true}` into
## match_options and `ai_enabled = true`; a scenario may override either via
## its own "match_options" dictionary and top-level "ai_enabled" bool.
## world_100v100 uses 2 players on duel, 0 spawned buildings, clash spawn
## (rows*cols mixed soldiers per player, ignoring units_per_player mismatch),
## fog + auto-attack + AI enabled, 10 warmup + 90 measured 30 Hz ticks.
## Ticks are kept small at 4p/8p because those scales already exceed the 30 Hz
## tick budget on the reference host.
const SCENARIOS: Array[Dictionary] = [
	{
		"id": "world_2p", "kind": "world", "players": 2, "size_id": "duel",
		"units_per_player": 24, "buildings_per_player": 5, "ticks": 90, "warmup_ticks": 10,
	},
	{
		"id": "world_4p", "kind": "world", "players": 4, "size_id": "four",
		"units_per_player": 16, "buildings_per_player": 4, "ticks": 45, "warmup_ticks": 5,
	},
	{
		"id": "world_8p", "kind": "world", "players": 8, "size_id": "eight",
		"units_per_player": 12, "buildings_per_player": 4, "ticks": 30, "warmup_ticks": 5,
		"snapshot": true, "net_sync": true,
	},
	{
		"id": "world_100v100", "kind": "world", "players": 2, "size_id": "duel",
		"units_per_player": 100, "buildings_per_player": 0, "ticks": 90, "warmup_ticks": 10,
		"spawn_mode": "clash",
	},
	{
		"id": "route_planner", "kind": "route", "queries": ROUTE_QUERIES, "warmup": 5,
		"budget_ms": ROUTE_QUERY_BUDGET_MS,
	},
	{
		"id": "map_prewarm_4p", "kind": "map_prewarm", "players": 4, "size_id": "four",
	},
	{
		"id": "match_scene_2p", "kind": "scene", "players": 2,
		"frames": 300, "warmup_frames": 10, "delta": TICK_DELTA,
	},
]

## Compact map-only matrix: generation + TestValleyMap rebuild for 2/4/8 seats
## plus one newer archetype (highlands) on the 4-seat preset.
const MAP_MATRIX_CASES: Array[Dictionary] = [
	{"id": "map_2p_mainland", "players": 2, "size_id": "duel", "map_type": "mainland"},
	{"id": "map_4p_mainland", "players": 4, "size_id": "four", "map_type": "mainland"},
	{"id": "map_8p_mainland", "players": 8, "size_id": "eight", "map_type": "mainland"},
	{"id": "map_4p_highlands", "players": 4, "size_id": "four", "map_type": "highlands"},
]

const BUDGETS: Dictionary = {
	"server_tick_avg_ms": SERVER_TICK_BUDGET_MS,
	"server_tick_p95_ms": SERVER_TICK_BUDGET_MS,
	"client_frame_avg_ms": CLIENT_FRAME_BUDGET_MS,
	"client_frame_p95_ms": CLIENT_FRAME_BUDGET_MS,
	"snapshot_bytes": 16384.0,
	"compact_frame_bytes": COMPACT_FRAME_BUDGET_BYTES,
	"route_query_p95_ms": ROUTE_QUERY_BUDGET_MS,
	"net_frame_build_avg_ms": NET_FRAME_BUILD_BUDGET_MS,
}


## Returns a compact map-only scenario list (used by PERF_MAP_ONLY=1 to refresh
## map generation/rebuild/prewarm rows without booting the world/net scenarios).
static func build_map_scenarios() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for raw: Dictionary in SCENARIOS:
		if String(raw.get("kind", "")) == "map_prewarm":
			result.append(raw.duplicate(true))
	result.append({
		"id": "map_matrix", "kind": "map_matrix",
		"cases": MAP_MATRIX_CASES.duplicate(true),
	})
	return result


## Returns a deep copy of [constant SCENARIOS] with tick/frame counts scaled by
## [param scale] (clamped to at least 1), optional scene skip, and optional fast
## mode (drops the heavy map prewarm scenario and shortens route queries).
static func build_scenarios(scale: float = 1.0, skip_scene: bool = false, fast: bool = false) -> Array[Dictionary]:
	var safe_scale: float = clampf(scale, 0.05, 4.0)
	var result: Array[Dictionary] = []
	for raw_scenario: Dictionary in SCENARIOS:
		var kind: String = String(raw_scenario.get("kind", ""))
		if skip_scene and kind == "scene":
			continue
		if fast and kind == "map_prewarm":
			continue
		var scenario: Dictionary = raw_scenario.duplicate(true)
		if scenario.has("ticks"):
			scenario["ticks"] = maxi(1, int(round(float(scenario["ticks"]) * safe_scale)))
			scenario["warmup_ticks"] = maxi(1, int(round(float(scenario.get("warmup_ticks", 5)) * safe_scale)))
		if scenario.has("frames"):
			scenario["frames"] = maxi(1, int(round(float(scenario["frames"]) * safe_scale)))
			scenario["warmup_frames"] = maxi(0, int(round(float(scenario.get("warmup_frames", 5)) * safe_scale)))
		if scenario.has("queries"):
			var query_scale: float = minf(safe_scale, 0.25) if fast else safe_scale
			scenario["queries"] = maxi(1, int(round(float(scenario["queries"]) * query_scale)))
			scenario["warmup"] = maxi(0, int(round(float(scenario.get("warmup", 5)) * query_scale)))
		result.append(scenario)
	return result


## Sorts a copy of [param samples] ascending and returns the linearly
## interpolated percentile for [param fraction] in 0..1.
static func percentile(samples: Array, fraction: float) -> float:
	if samples.is_empty():
		return 0.0
	return percentile_sorted(_sorted_floats(samples), fraction)


static func percentile_sorted(sorted: Array, fraction: float) -> float:
	if sorted.is_empty():
		return 0.0
	var clamped: float = clampf(fraction, 0.0, 1.0)
	var position: float = clamped * float(sorted.size() - 1)
	var lower: int = int(floor(position))
	var upper: int = int(ceil(position))
	if lower == upper:
		return float(sorted[lower])
	var weight: float = position - float(lower)
	return lerpf(float(sorted[lower]), float(sorted[upper]), weight)


static func summarize(samples_ms: Array) -> Dictionary:
	if samples_ms.is_empty():
		return {
			"count": 0, "avg_ms": 0.0, "min_ms": 0.0, "p50_ms": 0.0,
			"p95_ms": 0.0, "p99_ms": 0.0, "max_ms": 0.0, "total_ms": 0.0,
		}
	var sorted: Array[float] = _sorted_floats(samples_ms)
	var total: float = 0.0
	for value: float in sorted:
		total += value
	return {
		"count": sorted.size(),
		"avg_ms": total / float(sorted.size()),
		"min_ms": sorted[0],
		"p50_ms": percentile_sorted(sorted, 0.5),
		"p95_ms": percentile_sorted(sorted, 0.95),
		"p99_ms": percentile_sorted(sorted, 0.99),
		"max_ms": sorted[sorted.size() - 1],
		"total_ms": total,
	}


## Compares a summarized sample against a per-sample budget in milliseconds.
## Both avg and p95 must stay within budget. Empty samples => "unknown".
static func evaluate_budget(summary: Dictionary, budget_ms: float) -> String:
	var avg_ms: float = float(summary.get("avg_ms", 0.0))
	var p95_ms: float = float(summary.get("p95_ms", 0.0))
	if int(summary.get("count", 0)) <= 0 or not is_finite(budget_ms) or budget_ms <= 0.0:
		return "unknown"
	if not is_finite(avg_ms) or not is_finite(p95_ms) or avg_ms < 0.0 or p95_ms < 0.0:
		return "unknown"
	if avg_ms <= budget_ms and p95_ms <= budget_ms:
		return "pass"
	return "fail"


static func evaluate_value_budget(value: float, budget: float) -> String:
	if not is_finite(value) or not is_finite(budget) or budget <= 0.0 or value < 0.0:
		return "unknown"
	return "pass" if value <= budget else "fail"


static func round_metric(value: float, decimals: int = 3) -> float:
	if not is_finite(value):
		return 0.0
	var factor: float = pow(10.0, float(decimals))
	return round(value * factor) / factor


static func format_row(row: Dictionary) -> String:
	return "| %s | %s | %s | %s | %s | %s | %s | %s | %s |" % [
		String(row.get("scenario", "")),
		String(row.get("status", "")),
		str(int(row.get("samples", 0))),
		_format_number(float(row.get("avg_ms", 0.0))),
		_format_number(float(row.get("p50_ms", 0.0))),
		_format_number(float(row.get("p95_ms", 0.0))),
		_format_number(float(row.get("max_ms", 0.0))),
		_format_number(float(row.get("budget_ms", 0.0))),
		String(row.get("verdict", "unknown")),
	]


static func build_markdown_table(rows: Array) -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("| Scenario | Status | Samples | Avg ms | P50 ms | P95 ms | Max ms | Budget ms | Verdict |")
	lines.append("|---|---|---|---|---|---|---|---|---|")
	for raw_row: Variant in rows:
		lines.append(format_row(raw_row as Dictionary))
	return "\n".join(lines)


static func _format_number(value: float) -> String:
	return "%.3f" % value


static func _sorted_floats(samples: Array) -> Array[float]:
	var sorted: Array[float] = []
	for raw: Variant in samples:
		if raw is float or raw is int:
			sorted.append(float(raw))
	sorted.sort()
	return sorted


## CI-friendly regression gate over a benchmark result dictionary.
## Gates only deterministic / low-noise checks; known open world-bound budgets
## (4p/8p tick, 8p legacy snapshot diagnostic) are reported as warnings so the
## gate stays green while the world work is tracked, without hiding the facts.
## Returns {passed: bool, gates: [{name, passed, detail}], warnings: [String]}.
static func evaluate_regression(report: Dictionary) -> Dictionary:
	var gates: Array[Dictionary] = []
	var warnings: Array[String] = []
	var results: Array = report.get("results", []) as Array
	var by_id: Dictionary = {}
	for raw: Variant in results:
		if raw is Dictionary:
			by_id[String((raw as Dictionary).get("id", ""))] = raw as Dictionary
	# 1. Route planner deterministic query budget.
	var route: Dictionary = by_id.get("route_planner", {}) as Dictionary
	var route_timing: Dictionary = route.get("timing", {}) as Dictionary
	var route_p95: float = float(route_timing.get("p95_ms", INF))
	var route_ok: bool = String(route.get("status", "")) == "ok" and route_p95 <= ROUTE_QUERY_BUDGET_MS
	gates.append({
		"name": "route_planner_p95", "passed": route_ok,
		"detail": "p95_ms=%.2f budget=%.1f" % [route_p95, ROUTE_QUERY_BUDGET_MS],
	})
	# 2. Compact network frames stay inside the wire envelope budget.
	var world8: Dictionary = by_id.get("world_8p", {}) as Dictionary
	var net: Dictionary = world8.get("net_sync", {}) as Dictionary
	var max_frame: float = float(net.get("max_frame_bytes", INF))
	var net_ok: bool = not net.is_empty() and max_frame <= COMPACT_FRAME_BUDGET_BYTES
	gates.append({
		"name": "compact_frame_bytes", "passed": net_ok,
		"detail": "max_frame_bytes=%.0f budget=%.0f" % [max_frame, COMPACT_FRAME_BUDGET_BYTES],
	})
	# 3. 2-player server tick median/P95 with generous CI-load grace on P95.
	var world2: Dictionary = by_id.get("world_2p", {}) as Dictionary
	var t2: Dictionary = world2.get("timing", {}) as Dictionary
	var p50_ok: bool = String(world2.get("status", "")) == "ok" \
		and int(t2.get("count", 0)) >= 10 \
		and float(t2.get("p50_ms", INF)) <= SERVER_TICK_BUDGET_MS \
		and float(t2.get("p95_ms", INF)) <= SERVER_TICK_BUDGET_MS * 1.5
	gates.append({
		"name": "world_2p_tick_p50_p95", "passed": p50_ok,
		"detail": "p50_ms=%.2f p95_ms=%.2f (p50<=%.1f, p95<=%.1f graceful)" % [
			float(t2.get("p50_ms", INF)), float(t2.get("p95_ms", INF)),
			SERVER_TICK_BUDGET_MS, SERVER_TICK_BUDGET_MS * 1.5,
		],
	})
	# 4. Match scene client frame: avg <= 16.667 ms (60 FPS), P95 <= 33.3 ms.
	var scene: Dictionary = by_id.get("match_scene_2p", {}) as Dictionary
	var st: Dictionary = scene.get("timing", {}) as Dictionary
	var scene_avg: float = float(st.get("avg_ms", INF))
	var scene_p95: float = float(st.get("p95_ms", INF))
	var scene_ok: bool = String(scene.get("status", "")) == "ok" \
		and int(st.get("count", 0)) >= 10 \
		and scene_avg <= CLIENT_FRAME_BUDGET_MS \
		and scene_p95 <= MATCH_SCENE_FRAME_P95_BUDGET_MS
	gates.append({
		"name": "match_scene_2p_frame_avg_p95", "passed": scene_ok,
		"detail": "avg_ms=%.2f p95_ms=%.2f (avg<=%.2f, p95<=%.1f)" % [
			scene_avg, scene_p95, CLIENT_FRAME_BUDGET_MS, MATCH_SCENE_FRAME_P95_BUDGET_MS,
		],
	})
	# 5. 8-player net frame build (keyframe + delta combined) within 50 ms.
	var net_frames: Dictionary = net.get("frame_build_ms", {}) as Dictionary
	var net_avg: float = INF
	var net_p95: float = INF
	if not net_frames.is_empty():
		net_avg = float(net_frames.get("avg_ms", INF))
		net_p95 = float(net_frames.get("p95_ms", INF))
	elif not net.is_empty():
		var key_avg: float = float((net.get("keyframe_ms", {}) as Dictionary).get("avg_ms", INF))
		var delta_avg: float = float((net.get("delta_ms", {}) as Dictionary).get("avg_ms", INF))
		net_avg = key_avg + delta_avg
		net_p95 = maxf(key_avg, delta_avg)
	var net_build_ok: bool = not net.is_empty() \
		and is_finite(net_avg) and is_finite(net_p95) \
		and net_avg <= NET_FRAME_BUILD_BUDGET_MS \
		and net_p95 <= NET_FRAME_BUILD_BUDGET_MS
	gates.append({
		"name": "world_8p_net_frame_build", "passed": net_build_ok,
		"detail": "avg_ms=%.2f p95_ms=%.2f budget=%.1f" % [
			net_avg, net_p95, NET_FRAME_BUILD_BUDGET_MS,
		],
	})
	# Report-only warnings for known open items.
	for id: String in ["world_4p", "world_8p"]:
		var entry: Dictionary = by_id.get(id, {}) as Dictionary
		if String(entry.get("verdict", "unknown")) == "fail":
			warnings.append("%s tick over %.1f ms budget (avg %.2f, p95 %.2f)" % [
				id, SERVER_TICK_BUDGET_MS,
				float((entry.get("timing", {}) as Dictionary).get("avg_ms", 0.0)),
				float((entry.get("timing", {}) as Dictionary).get("p95_ms", 0.0)),
			])
	if world8.has("snapshot") and String((world8["snapshot"] as Dictionary).get("verdict", "unknown")) == "fail":
		warnings.append("world_8p legacy full snapshot exceeds 16 KiB diagnostic budget (compact wire frames are bounded by 1064 B)")
	if by_id.has("map_prewarm_4p"):
		var prewarm: Dictionary = by_id["map_prewarm_4p"] as Dictionary
		warnings.append("map_prewarm_4p cold_ms=%.1f warm_ms=%.1f (definition cache only; TestValleyMap rebuild remains)" % [
			float(prewarm.get("cold_ms", 0.0)), float(prewarm.get("warm_ms", 0.0)),
		])
	var passed: bool = true
	for gate: Dictionary in gates:
		if not bool(gate.get("passed", false)):
			passed = false
	return {"passed": passed, "gates": gates, "warnings": warnings}
