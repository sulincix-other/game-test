class_name SkirmishAnimUnitUpdater
extends RefCounted
## Typed fast path for non-worker unit animation updates in
## [SkirmishAnimationController] (the dominant 2,000-unit battle case).
## Mirrors the generic controller update: mode mapping, hit/attack pulses,
## pose advance and idle/far MultiMesh binding LOD.

static func update(controller: SkirmishAnimationController, record: SkirmishAnimRecord, step: float) -> void:
	var entity: Node3D = record.entity
	var animator: ProceduralAnimator = record.animator
	var unit: SkirmishUnitEntity = record.unit_entity
	var ustate: UnitState = unit._state
	if ustate == null or not ustate._is_alive:
		animator.trigger_death()
		record.dead = true
		controller._clear_record_lod(record)
		animator.advance(step)
		return
	var task: StringName = unit._task
	var desired: int = ProceduralAnimator.Mode.IDLE
	if task == &"attack":
		desired = ProceduralAnimator.Mode.ATTACK if controller._is_attack_target_in_reach(record) else ProceduralAnimator.Mode.MOVE
	elif task == &"move":
		desired = ProceduralAnimator.Mode.MOVE
	elif unit._is_moving:
		desired = ProceduralAnimator.Mode.MOVE
	if animator._mode != desired:
		animator.set_mode(desired, false)
	if record.has_health:
		var health_now: float = ustate._current_health
		if health_now < record.last_health - 0.0001 and health_now > 0.0:
			if animator._hit_pulse_count == record.seen_hit_count and animator.is_hit_recoil_enabled():
				animator.trigger_hit(false)
			record.seen_hit_count = animator._hit_pulse_count
		elif record.seen_hit_count != animator._hit_pulse_count:
			record.seen_hit_count = animator._hit_pulse_count
		record.last_health = health_now
	if record.has_cooldown:
		var cooldown_now: float = unit._attack_cooldown
		if task == &"attack" and cooldown_now > record.last_cooldown + 0.0001:
			animator.trigger_attack(false)
		record.last_cooldown = cooldown_now
		record.last_task = task
	animator.advance(step)
	var mass_battle: bool = controller._tracked.size() > 64
	var idle_lod_now: bool
	if mass_battle:
		idle_lod_now = animator._mode == ProceduralAnimator.Mode.IDLE \
			and animator._idle_off_valid and animator._attack_timer <= 0.0 \
			and animator._hit_timer <= 0.0 and animator._pop_timer <= 0.0 \
			and not animator._ship_mode
	else:
		idle_lod_now = animator._mode == ProceduralAnimator.Mode.IDLE \
			and animator._idle_cache_valid and animator._attack_timer <= 0.0 \
			and animator._hit_timer <= 0.0 and animator._pop_timer <= 0.0 \
			and not animator._blender._pending and not animator._blender._active \
			and not animator._ship_mode
	if idle_lod_now != record.lod_idle:
		record.lod_idle = idle_lod_now
	var target_lod_divisor: int = (
		(UnitMultiMeshBatch.IDLE_FAR_PHASES if record.lod_divisor >= 3 else UnitMultiMeshBatch.LOD_PHASES)
		if idle_lod_now else (record.lod_divisor if record.lod_divisor > 1 else 1)
	)
	if target_lod_divisor != record.lod_binding_divisor:
		record.lod_binding_divisor = target_lod_divisor
		UnitMultiMeshBatch.set_binding_lod(record.visual_root, target_lod_divisor, record.entity_id)
