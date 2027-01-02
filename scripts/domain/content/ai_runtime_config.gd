class_name AiRuntimeConfig
extends Resource
## Inspector-editable performance/difficulty knobs for every AI nation in a match.
##
## Loaded by [SkirmishWorld] as the default runtime config (data/ai_runtime/default.tres)
## and shared read-only by all [SkirmishAiController] instances. Defaults match the
## historical tuned behavior except that live decision stages are capped across
## multiple AI rivals so an 8-player match cannot run every AI's heavy stage on the
## same simulation tick.

const DEFAULT_PATH: String = "res://data/ai_runtime/default.tres"

## Stable content id used by the content validator/registry tooling.
@export var config_id: StringName = &"ai_runtime.default"

@export_group("Performance Budgets")
## Maximum number of AI decision stages executed across ALL AI controllers on one
## live simulation tick (time-sliced round-robin). 1-3 keeps 8-player bursts flat;
## a single AI controller still runs at most one stage per tick.
@export_range(1, 16, 1) var max_ai_stages_per_tick: int = 3
## Deterministic weighted stage-cost budget per tick: heavy stages
## (plan_state/workers/place/build/train=3), medium (plan/research/attack=2)
## and light stages (threat/upkeep/hero/naval=1) share this budget.
@export_range(1, 24, 1) var max_ai_stage_cost_per_tick: int = 4
## Deterministic global route-batch lanes per simulation tick, independent of
## the stage budget so queued move batches never freeze AI decision stages.
@export_range(1, 8, 1) var max_ai_route_lanes: int = 1
## Route batches one AI may plan per tick before overflow queues.
@export_range(1, 8, 1) var route_budget_per_tick: int = 1
## Maximum units per AI move chunk (group moves split into deterministic chunks).
@export_range(1, 8, 1) var max_group_chunk: int = 4
## Legacy compatibility field retained for saved resources/tests; route batches
## are scheduled by max_ai_route_lanes and no longer consume stage budget.
@export_range(1, 8, 1) var route_plan_cost_units: int = 3
## Target number of units processed per AI threat-scan slice (own and enemy
## slices). 100-150 spreads a 2,000-unit scan across multiple live ticks.
@export_range(32, 512, 1) var max_ai_units_per_frame: int = 128

@export_group("Macro Cadence")
## Seconds between full AI decisions (seeded jitter is applied on top).
@export_range(0.25, 5.0, 0.05) var decision_interval_seconds: float = 1.0
## Seconds between AI attack/defense order evaluations.
@export_range(1.0, 30.0, 0.5) var attack_interval_seconds: float = 4.0

@export_group("Difficulty Overrides")
## When true (default), each AI profile's honour-free difficulty axes apply.
## Set false to drive all seats with the override values below.
@export var use_profile_difficulty_axes: bool = true
## Threat/plan scan cadence override (seconds); used only when
## use_profile_difficulty_axes is false.
@export_range(0.5, 10.0, 0.1) var threat_scan_interval_seconds: float = 2.0
## Worker bottleneck-balance efficiency override (0..1).
@export_range(0.0, 1.0, 0.05) var worker_balance_efficiency: float = 1.0
## Hero skill trigger probability override (0..1).
@export_range(0.0, 1.0, 0.05) var hero_skill_trigger_chance: float = 1.0
## Local power-ratio retreat enabled override.
@export var retreat_enabled: bool = true
## Damaged building repair enabled override.
@export var repair_enabled: bool = true
## Minimum fighters required before a new attack wave commits. 0 = use the
## profile/progression-scaled minimum (legacy; 5+ scaling with age/failures).
@export_range(0, 200, 1) var attack_army_threshold: int = 0
## Desired worker count override. 0 = use the selected AI profile value.
@export_range(0, 30, 1) var target_workers: int = 0


func get_resource_id() -> StringName:
	return config_id


## Loads the authored default runtime config (falls back to code defaults).
static func load_default() -> AiRuntimeConfig:
	if ResourceLoader.exists(DEFAULT_PATH):
		var loaded: Resource = load(DEFAULT_PATH) as Resource
		if loaded is AiRuntimeConfig:
			return loaded as AiRuntimeConfig
	return AiRuntimeConfig.new()


## Returns a validated copy with all counters clamped to safe ranges.
func sanitized_copy() -> AiRuntimeConfig:
	var copy: AiRuntimeConfig = AiRuntimeConfig.new()
	copy.max_ai_stages_per_tick = clampi(max_ai_stages_per_tick, 1, 16)
	copy.max_ai_stage_cost_per_tick = clampi(max_ai_stage_cost_per_tick, 1, 24)
	copy.max_ai_route_lanes = clampi(max_ai_route_lanes, 1, 8)
	copy.route_budget_per_tick = clampi(route_budget_per_tick, 1, 8)
	copy.max_group_chunk = clampi(max_group_chunk, 1, 8)
	copy.route_plan_cost_units = clampi(route_plan_cost_units, 1, 8)
	copy.max_ai_units_per_frame = clampi(max_ai_units_per_frame, 32, 512)
	copy.decision_interval_seconds = clampf(
		decision_interval_seconds if is_finite(decision_interval_seconds) else 1.0, 0.25, 5.0
	)
	copy.attack_interval_seconds = clampf(
		attack_interval_seconds if is_finite(attack_interval_seconds) else 4.0, 1.0, 30.0
	)
	copy.attack_army_threshold = clampi(attack_army_threshold, 0, 200)
	copy.target_workers = clampi(target_workers, 0, 30)
	copy.use_profile_difficulty_axes = use_profile_difficulty_axes
	copy.threat_scan_interval_seconds = clampf(
		threat_scan_interval_seconds if is_finite(threat_scan_interval_seconds) else 2.0, 0.5, 10.0
	)
	copy.worker_balance_efficiency = clampf(
		worker_balance_efficiency if is_finite(worker_balance_efficiency) else 1.0, 0.0, 1.0
	)
	copy.hero_skill_trigger_chance = clampf(
		hero_skill_trigger_chance if is_finite(hero_skill_trigger_chance) else 1.0, 0.0, 1.0
	)
	copy.retreat_enabled = retreat_enabled
	copy.repair_enabled = repair_enabled
	return copy


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if max_ai_stages_per_tick < 1 or max_ai_stages_per_tick > 16:
		errors.append("max_ai_stages_per_tick must be within 1..16.")
	if max_ai_stage_cost_per_tick < 1 or max_ai_stage_cost_per_tick > 24:
		errors.append("max_ai_stage_cost_per_tick must be within 1..24.")
	if max_ai_route_lanes < 1 or max_ai_route_lanes > 8:
		errors.append("max_ai_route_lanes must be within 1..8.")
	if route_budget_per_tick < 1 or route_budget_per_tick > 8:
		errors.append("route_budget_per_tick must be within 1..8.")
	if max_group_chunk < 1 or max_group_chunk > 8:
		errors.append("max_group_chunk must be within 1..8.")
	if route_plan_cost_units < 1 or route_plan_cost_units > 8:
		errors.append("route_plan_cost_units must be within 1..8.")
	if max_ai_units_per_frame < 32 or max_ai_units_per_frame > 512:
		errors.append("max_ai_units_per_frame must be within 32..512.")
	if not is_finite(decision_interval_seconds) or decision_interval_seconds < 0.25 or decision_interval_seconds > 5.0:
		errors.append("decision_interval_seconds must be within 0.25..5.0.")
	if not is_finite(attack_interval_seconds) or attack_interval_seconds < 1.0 or attack_interval_seconds > 30.0:
		errors.append("attack_interval_seconds must be within 1.0..30.0.")
	if attack_army_threshold < 0 or attack_army_threshold > 200:
		errors.append("attack_army_threshold must be within 0..200.")
	if target_workers < 0 or target_workers > 30:
		errors.append("target_workers must be within 0..30.")
	if not is_finite(threat_scan_interval_seconds) or threat_scan_interval_seconds < 0.5 or threat_scan_interval_seconds > 10.0:
		errors.append("threat_scan_interval_seconds must be within 0.5..10.0.")
	if not is_finite(worker_balance_efficiency) or worker_balance_efficiency < 0.0 or worker_balance_efficiency > 1.0:
		errors.append("worker_balance_efficiency must be within 0..1.")
	if not is_finite(hero_skill_trigger_chance) or hero_skill_trigger_chance < 0.0 or hero_skill_trigger_chance > 1.0:
		errors.append("hero_skill_trigger_chance must be within 0..1.")
	return errors
