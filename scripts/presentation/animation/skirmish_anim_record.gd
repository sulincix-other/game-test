class_name SkirmishAnimRecord
extends RefCounted
## Per-entity animation record for [SkirmishAnimationController].
##
## Holds cached entity readers, presentation visibility/LOD state and
## due-frame bucket metadata (divisor/phase) for mass-battle iteration.

var entity: Node3D = null
var entity_id: int = 0
var animator: ProceduralAnimator = null
var kind: StringName = &""
var last_health: float = -1.0
var last_task: StringName = &""
var last_cooldown: float = 0.0
var has_health: bool = false
var has_cooldown: bool = false
var dead: bool = false
var seen_hit_count: int = 0
var has_tool_kind: bool = false
var last_tool_kind: StringName = &""
var has_work_state: bool = false
var last_work_state: int = WorkerWorkAnimator.State.NONE
var last_work_target_id: int = -1
var work_strike_pending: bool = false
var is_worker_unit: bool = false
## Direct typed reference for skirmish unit entities so hot per-tick reads
## use fields instead of dynamic Callable dispatch.
var unit_entity: SkirmishUnitEntity = null
var alive_callable: Callable = Callable()
var health_callable: Callable = Callable()
var cooldown_callable: Callable = Callable()
var task_callable: Callable = Callable()
var moving_callable: Callable = Callable()
var target_id_callable: Callable = Callable()
var attack_range_callable: Callable = Callable()
var visible_cached: bool = true
var visibility_checked: bool = false
var next_visibility_check: float = 0.0
var next_hidden_baseline: float = 0.0
var was_hidden: bool = false
var visual_root: Node3D = null
var lod_idle: bool = false
var batch_root_only: bool = false
var lod_deferred_step: float = 0.0
var lod_divisor: int = 1
var lod_binding_divisor: int = 1
var lod_phase: int = 0
var lod_checked: bool = false
var lod_next_check: float = 0.0
var attack_target_id: int = -1
var attack_target: Node3D = null
var attack_target_radius: float = -1.0
var attack_range: float = 0.0
var attack_reach_sq: float = 0.0
## Due-frame bucket metadata (divisor 1..4, phase, index within bucket).
var bucket_div: int = 1
var bucket_phase: int = 0
var bucket_index: int = -1
