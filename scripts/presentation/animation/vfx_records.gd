class_name VfxRecords
extends RefCounted
## Lightweight data records shared by the battlefield VFX controller and helpers.


class PartRecord:
	extends RefCounted
	var node: MeshInstance3D = null
	var shape: StringName = &""
	var origin: Vector3 = Vector3.ZERO
	var velocity: Vector3 = Vector3.ZERO
	var phase: float = 0.0
	var sway: float = 0.0
	var spin: float = 0.0
	var base_scale: float = 1.0
	var alpha_mul: float = 1.0


class EffectRecord:
	extends RefCounted
	var active: bool = true
	var kind: StringName = &""
	var behavior: StringName = &"burst"
	var root: Node3D = null
	var parts: Array[PartRecord] = []
	var age: float = 0.0
	var duration: float = 0.2
	var from: Vector3 = Vector3.ZERO
	var to: Vector3 = Vector3.ZERO
	var spawn_impact: bool = false
	var impact_color: Color = Color.WHITE
	## Lobbed-arc peak height above the straight from->to line (0 = direct).
	var arc_height: float = 0.0


class TowerInfo:
	extends RefCounted
	var pos: Vector3 = Vector3.ZERO
	var owner: int = 0
	var range: float = 0.0


class TrackedEntity:
	extends RefCounted
	var entity: Node3D = null
	## Typed unit handle for direct field reads in the per-tick hot loop.
	var unit_entity: SkirmishUnitEntity = null
	var entity_id: int = 0
	var kind: StringName = &""          # "unit" or "building"
	var last_health: float = -1.0
	var has_health: bool = false
	var last_cooldown: float = 0.0
	var has_cooldown: bool = false
	var dead: bool = false
	var death_puffed: bool = false
	var last_pos: Vector3 = Vector3.ZERO
	var gather_timer: float = 0.0
	var ambient_timer: float = 0.0
	# Cached immutable content traits (definitions do not change during a match).
	var is_worker: bool = false
	var is_ranged: bool = false
	## Projectile visual profile (arrow/bolt/cannonball/stone/fireball/magic).
	var projectile_profile: StringName = &""
	var is_healer: bool = false
	var is_campfire: bool = false
	var is_healing_building: bool = false
	var is_tower: bool = false
	var tower_range: float = 0.0
	# Cached duck-typed callables and throttled visibility state (hot tick).
	var alive_callable: Callable = Callable()
	var health_callable: Callable = Callable()
	var cooldown_callable: Callable = Callable()
	var task_callable: Callable = Callable()
	var visible_cached: bool = true
	var visibility_checked: bool = false
	var next_visibility_check: float = 0.0
	var was_hidden: bool = false
