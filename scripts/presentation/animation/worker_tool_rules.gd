class_name WorkerToolRules
extends RefCounted
## Pure presentation rules mapping a worker's current job, target, carried
## resource and specialization to the held tool kind understood by
## [HandAttachmentRig] / [ProceduralAnimator].
##
## Every function is static and side-effect free; invalid or empty input never
## crashes and falls back to the generic worker tool (&"axe").

const DEFAULT_TOOL: StringName = &"axe"
const JOB_GATHER: StringName = &"gather"
const JOB_HARVEST: StringName = &"harvest"
const JOB_DELIVER: StringName = &"deliver"
const JOB_BUILD: StringName = &"build"
const JOB_REPAIR: StringName = &"repair"
const JOB_DEMOLISH: StringName = &"demolish"
const JOB_IDLE: StringName = &"idle"

const SPEC_LUMBERJACK: StringName = &"worker.lumberjack"
const SPEC_MINER: StringName = &"worker.miner"
const SPEC_BUILDER: StringName = &"worker.builder"
const SPEC_FARMER: StringName = &"worker.farmer"
const SPEC_FISHERMAN: StringName = &"worker.fisherman"
const SPEC_SCHOLAR: StringName = &"worker.scholar"
const SPEC_TRADER: StringName = &"worker.trader"

## Gather/build target kinds (resource node gathered kinds, &"field", etc.).
const GATHER_TARGET_TOOLS: Dictionary = {
	&"tree": &"axe",
	&"logs": &"axe",
	&"wood": &"axe",
	&"stone": &"pickaxe",
	&"gold": &"pickaxe",
	&"iron": &"pickaxe",
	&"berry": &"sickle",
	&"sheep": &"knife",
	&"deer": &"knife",
	&"boar": &"knife",
	&"field": &"hoe",
	&"fish": &"rod",
}

## Carried resource kinds shown while walking to a drop-off.
const CARRIED_KIND_TOOLS: Dictionary = {
	&"wood": &"axe",
	&"logs": &"axe",
	&"stone": &"pickaxe",
	&"gold": &"pickaxe",
	&"iron": &"pickaxe",
	&"food": &"sickle",
}

## Idle specialists keep their signature tool.
const SPECIALIZATION_TOOLS: Dictionary = {
	SPEC_LUMBERJACK: &"axe",
	SPEC_MINER: &"pickaxe",
	SPEC_BUILDER: &"hammer",
	SPEC_FARMER: &"hoe",
	SPEC_FISHERMAN: &"rod",
	SPEC_SCHOLAR: &"scroll",
	SPEC_TRADER: &"ledger",
}


## Resolves the tool kind for the worker's current job.
## [param job_kind] is the worker task (gather/deliver/build/repair/idle);
## [param target_kind] is the gather target kind (resource gathered kind or
## &"field"); [param carried_kind] is the carried resource; [param specialization_id]
## is e.g. &"worker.miner". Unknown/empty jobs fall back to the specialization's
## idle tool, and generic workers always fall back to &"axe".
static func resolve_tool_kind(
	job_kind: StringName,
	target_kind: StringName,
	carried_kind: StringName,
	specialization_id: StringName
) -> StringName:
	var job: StringName = _clean(job_kind)
	if job == JOB_GATHER or job == JOB_HARVEST:
		return tool_for_gather_target(target_kind)
	if job == JOB_BUILD or job == JOB_REPAIR or job == JOB_DEMOLISH:
		return &"hammer"
	if job == JOB_DELIVER:
		var carried_tool: StringName = tool_for_carried_kind(carried_kind)
		if not carried_tool.is_empty():
			return carried_tool
		return default_tool_for_specialization(specialization_id)
	return default_tool_for_specialization(specialization_id)


## Tool used while gathering/harvesting [param target_kind]; unknown/empty
## targets fall back to &"axe".
static func tool_for_gather_target(target_kind: StringName) -> StringName:
	var key: StringName = _clean(target_kind)
	var tool: StringName = GATHER_TARGET_TOOLS.get(key, DEFAULT_TOOL) as StringName
	return tool if is_tool_kind(tool) else DEFAULT_TOOL


## Tool used while delivering [param carried_kind]; returns &"" when the carried
## kind has no dedicated tool (caller keeps the specialization default).
static func tool_for_carried_kind(carried_kind: StringName) -> StringName:
	var key: StringName = _clean(carried_kind)
	var tool: StringName = CARRIED_KIND_TOOLS.get(key, &"") as StringName
	return tool if is_tool_kind(tool) else &""


## Signature tool for an idle [param specialization_id]; unspecialized or
## unknown workers hold the generic &"axe".
static func default_tool_for_specialization(specialization_id: StringName) -> StringName:
	var key: StringName = _clean(specialization_id)
	var tool: StringName = SPECIALIZATION_TOOLS.get(key, DEFAULT_TOOL) as StringName
	return tool if is_tool_kind(tool) else DEFAULT_TOOL


## True when [param tool_kind] is a valid rig/animator tool kind.
static func is_tool_kind(tool_kind: StringName) -> bool:
	return not tool_kind.is_empty() and EquipmentProfiles.is_tool_kind(_clean(tool_kind))


## True when [param specialization_id] has a dedicated signature tool.
static func has_specialization_tool(specialization_id: StringName) -> bool:
	return SPECIALIZATION_TOOLS.has(_clean(specialization_id))


## All specialization ids with a dedicated signature tool.
static func get_specialization_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key: Variant in SPECIALIZATION_TOOLS.keys():
		ids.append(key as StringName)
	ids.sort()
	return ids


static func _clean(value: StringName) -> StringName:
	return StringName(String(value).strip_edges().to_lower())
