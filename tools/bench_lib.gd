extends RefCounted
## Pure configuration and statistics helpers for tools/run_perf_benchmarks.gd.
##
## Kept free of scene/node dependencies so tests/unit/test_perf_bench.gd can
## verify percentile/aggregation/budget math without running a full benchmark.

const SERVER_TICK_HZ: float = 30.0
## Server simulation budget for one 30 Hz tick (33.3 ms per tick).
const SERVER_TICK_BUDGET_MS: float = 33.3
## Client presentation/simulation frame budget at 60 FPS (informational on the
## headless reference host; see docs/PERFORMANCE_BASELINE.md).
const CLIENT_FRAME_BUDGET_MS: float = 1000.0 / 60.0
const TICK_DELTA: float = 1.0 / SERVER_TICK_HZ
const BENCH_SEED: int = 4242
const UNIT_CYCLE: Array[StringName] = [
	&"unit.swordsman", &"unit.archer", &"unit.cavalry", &"unit.spearman",
]
const BUILDING_CYCLE: Array[StringName] = [
	&"building.barracks", &"building.archery_range", &"building.house", &"building.farm",
]
const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"

## Scenario matrix. Counts are extra units/buildings spawned on top of the
## roster's starting forces. Ticks are kept small at 4p/8p because those scales
## already exceed the 30 Hz tick budget on the reference host.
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
		"snapshot": true,
	},
	{
		"id": "match_scene_2p", "kind": "scene", "players": 2,
		"frames": 300, "warmup_frames": 10, "delta": TICK_DELTA,
	},
]

const BUDGETS: Dictionary = {
	"server_tick_avg_ms": SERVER_TICK_BUDGET_MS,
	"server_tick_p95_ms": SERVER_TICK_BUDGET_MS,
	"client_frame_avg_ms": CLIENT_FRAME_BUDGET_MS,
	"client_frame_p95_ms": CLIENT_FRAME_BUDGET_MS,
	"snapshot_bytes": 16384.0,
}


## Returns a deep copy of [constant SCENARIOS] with tick/frame counts scaled by
## [param scale] (clamped to at least 1) and optional scene skip.
static func build_scenarios(scale: float = 1.0, skip_scene: bool = false) -> Array[Dictionary]:
	var safe_scale: float = clampf(scale, 0.05, 4.0)
	var result: Array[Dictionary] = []
	for raw_scenario: Dictionary in SCENARIOS:
		if skip_scene and String(raw_scenario.get("kind", "")) == "scene":
			continue
		var scenario: Dictionary = raw_scenario.duplicate(true)
		if scenario.has("ticks"):
			scenario["ticks"] = maxi(1, int(round(float(scenario["ticks"]) * safe_scale)))
			scenario["warmup_ticks"] = maxi(1, int(round(float(scenario.get("warmup_ticks", 5)) * safe_scale)))
		if scenario.has("frames"):
			scenario["frames"] = maxi(1, int(round(float(scenario["frames"]) * safe_scale)))
			scenario["warmup_frames"] = maxi(0, int(round(float(scenario.get("warmup_frames", 5)) * safe_scale)))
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
			"p95_ms": 0.0, "max_ms": 0.0, "total_ms": 0.0,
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
