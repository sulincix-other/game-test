class_name MinimapBlipCollector
extends RefCounted
## Typed selectable-to-blip collector entry point for [SkirmishMinimap].
##
## Delegates to [MinimapBlipJob] which owns the typed fast path (direct
## unit/building/resource field reads, cached palette lookups) and the generic
## duck-typed fallback for tests and networked wrappers. The job can also be
## stepped incrementally across frames by the minimap's periodic refresh.

const MINIMAP_BLIP_JOB: Script = preload("res://scripts/presentation/skirmish/minimap_blip_job.gd")


static func begin_job(minimap: SkirmishMinimap) -> Variant:
	return MINIMAP_BLIP_JOB.new(minimap)


static func collect_blips(minimap: SkirmishMinimap) -> Array[Dictionary]:
	var job: Variant = begin_job(minimap)
	while not bool(job.call("step", 0)):
		pass
	minimap._world_unit_count = int(job.get("unit_count"))
	var result: Array[Dictionary] = []
	result.assign(job.get("blips") as Array)
	return result
