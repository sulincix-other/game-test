extends RefCounted
## Opt-in measurement-only profiler for AI decision phases. Attached by probes
## and tests (never by gameplay); wall-clock readings are recorded for reports
## only and never feed back into AI decisions, so outcomes stay deterministic.

## phase -> {"sum_ms": float, "max_ms": float, "count": int}
var phases: Dictionary = {}
## Per AI advance() call (one simulation tick) cost in ms.
var tick_samples_ms: Array[float] = []


func mark() -> int:
	return Time.get_ticks_usec()


## Records elapsed time since [param since_usec] under [param phase] and returns
## the new timestamp so consecutive phases can be chained cheaply.
func lap(phase: StringName, since_usec: int) -> int:
	var now: int = Time.get_ticks_usec()
	record(phase, float(now - since_usec) / 1000.0)
	return now


func record(phase: StringName, ms: float) -> void:
	var entry: Dictionary = phases.get(phase, {}) as Dictionary
	if entry.is_empty():
		entry = {"sum_ms": 0.0, "max_ms": 0.0, "count": 0}
		phases[phase] = entry
	entry["sum_ms"] = float(entry["sum_ms"]) + ms
	entry["max_ms"] = maxf(float(entry["max_ms"]), ms)
	entry["count"] = int(entry["count"]) + 1


func record_tick(ms: float) -> void:
	tick_samples_ms.append(ms)


func reset() -> void:
	phases.clear()
	tick_samples_ms.clear()


## Phases sorted by descending max ms: [{phase, max_ms, avg_ms, count, sum_ms}].
func sorted_phases() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for raw_phase: Variant in phases.keys():
		var entry: Dictionary = phases[raw_phase] as Dictionary
		var count: int = int(entry["count"])
		rows.append({
			"phase": raw_phase, "max_ms": float(entry["max_ms"]),
			"avg_ms": float(entry["sum_ms"]) / float(maxi(count, 1)),
			"count": count, "sum_ms": float(entry["sum_ms"]),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["max_ms"]) > float(b["max_ms"])
	)
	return rows
