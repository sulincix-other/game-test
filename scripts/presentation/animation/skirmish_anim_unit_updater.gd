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


## Controller steady-idle fast path (moved from [SkirmishAnimationController] to
## keep that script under the size budget). Inlines the idle pose evaluation
## so each due idle unit avoids two extra method hops per LOD cadence.
static func try_advance_steady_idle(
	record: SkirmishAnimRecord, step: float, defer_pose: bool = false
) -> bool:
	var unit: SkirmishUnitEntity = record.unit_entity
	if unit == null or record.kind != &"unit" or record.is_worker_unit or not record.lod_idle:
		return false
	var ustate: UnitState = unit._state
	if ustate == null or not ustate._is_alive:
		return false
	if unit._task != SkirmishUnitEntity.TASK_IDLE or unit._is_moving:
		return false
	var animator: ProceduralAnimator = record.animator
	if (
		animator._mode != ProceduralAnimator.Mode.IDLE or not animator._idle_off_valid
		or animator._attack_timer > 0.0 or animator._hit_timer > 0.0 or animator._pop_timer > 0.0
		or animator._ship_mode
	):
		return false
	var health_now: float = ustate._current_health
	if health_now < record.last_health - SkirmishAnimationController.HEALTH_DROP_EPSILON and health_now > 0.0:
		return false
	if record.seen_hit_count != animator._hit_pulse_count:
		return false
	if defer_pose:
		record.lod_deferred_step += step
		record.last_health = health_now
		record.last_task = unit._task
		record.last_cooldown = unit._attack_cooldown
		return true
	var total_step: float = step + record.lod_deferred_step
	record.lod_deferred_step = 0.0
	if animator._sync_hook.is_valid() or animator._blender._pending:
		return false
	var vroot: Node3D = animator._visual_root
	if vroot == null or vroot.scale != animator._root_base_scale:
		return false
	if animator._has_facing_target or animator._facing_offset_y != 0.0 \
			or animator._applied_facing_offset_y != 0.0:
		return false
	if animator._scale_factor != 1.0:
		return false
	var gait: UnitGaitRules.Tracker = animator._gait
	if gait != null and (gait.speed != 0.0 or gait._window_time != 0.0):
		return false
	var blender: ProceduralPoseBlender = animator._blender
	if not blender._active and not animator._idle_cache_valid:
		return false
	animator._mode_time += total_step
	var breathe: float = sin(
		animator._mode_time * ProceduralAnimator.BREATH_RATE + animator._phase_offset
	) - animator._phase_sin
	animator._root_pos_offset = animator._idle_pos_base + animator._idle_pos_amp * breathe
	animator._root_rot_offset = animator._idle_rot_base + animator._idle_rot_amp * breathe
	if blender._active:
		var off: Array[Vector3] = animator._off
		for slot_index: int in range(ProceduralAnimator.SLOT_COUNT):
			off[slot_index] = animator._idle_off_cache[slot_index]
		blender.advance(total_step)
		blender.apply(animator)
		animator._idle_cache_valid = not blender._active and not blender._pending
		animator._apply_transforms()
	else:
		ProceduralPoseWriter.apply_idle_root(
			vroot, animator._root_base_pos, animator._root_base_rot,
			animator._root_pos_offset, animator._root_rot_offset
		)
	var root_only_now: bool = not animator._blender._active
	if record.batch_root_only != root_only_now:
		record.batch_root_only = root_only_now
		UnitMultiMeshBatch.set_binding_root_only(record.visual_root, root_only_now)
	record.last_health = health_now
	record.last_task = unit._task
	record.last_cooldown = unit._attack_cooldown
	return true
