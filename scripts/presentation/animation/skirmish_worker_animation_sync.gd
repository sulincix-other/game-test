extends RefCounted
## Worker harvest/work-state sync helpers for SkirmishAnimationController.
## Pure presentation: reads worker state read-only and forwards it to the
## worker animator, exactly like the controller's former inline methods.

static func on_harvest_strike(controller: Node, node_id: int) -> void:
	controller._get_wild_tracker().notify_struck(node_id)
	for entity_id: int in controller._tracked.keys():
		var record: SkirmishAnimationController.TrackedEntity = controller._tracked.get(entity_id) as SkirmishAnimationController.TrackedEntity
		if record == null or record.kind != SkirmishAnimationController.KIND_UNIT or record.entity == null or not is_instance_valid(record.entity):
			continue
		if not record.has_work_state:
			continue
		var target_id: int = SkirmishAnimationController._read_int(record.entity, &"get_task_target_id", -1)
		if target_id == node_id:
			record.work_strike_pending = true


static func update_worker_work_state(controller: Node, record: SkirmishAnimationController.TrackedEntity) -> void:
	if controller._world == null or not is_instance_valid(controller._world):
		return
	if record.animator == null or not is_instance_valid(record.animator):
		return
	var entity: Node3D = record.entity
	if entity == null or not is_instance_valid(entity):
		return
	if not record.is_worker_unit:
		if record.last_work_state != WorkerWorkAnimator.State.NONE:
			record.has_work_state = true
			record.last_work_state = WorkerWorkAnimator.State.NONE
			record.last_work_target_id = -1
			record.work_strike_pending = false
			record.animator.set_worker_work_state(WorkerWorkAnimator.State.NONE)
			record.animator.clear_work_facing_target()
		return
	var state: int = WorkerWorkAnimator.resolve_state(entity, controller._world)
	var target_id: int = SkirmishAnimationController._read_int(entity, &"get_task_target_id", 0)
	var state_changed: bool = state != record.last_work_state or (state != WorkerWorkAnimator.State.NONE and target_id != record.last_work_target_id)
	if state_changed:
		if state == record.last_work_state:
			record.animator.restart_worker_work_cycle()
		else:
			record.animator.set_worker_work_state(state)
		record.last_work_state = state
		record.last_work_target_id = target_id
		record.work_strike_pending = false
	record.has_work_state = true
	var facing: Dictionary = WorkerWorkAnimator.resolve_work_facing(entity, controller._world, state)
	if bool(facing.get("has_target", false)):
		record.animator.set_work_facing_target(float(facing.get("yaw", 0.0)))
	else:
		record.animator.clear_work_facing_target()
	if record.work_strike_pending:
		record.work_strike_pending = false
		if WorkerWorkAnimator.is_strike_synced(state):
			record.animator.notify_worker_strike()
