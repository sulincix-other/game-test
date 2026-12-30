class_name VisibilityCullingMassPass
extends RefCounted
## Time-sliced frustum culling pass for mass battles.
##
## [VisibilityCullingController.update_now] keeps a synchronous full pass for
## tests/probes, while auto-processed mass battles spread the 2,500+ entity
## scan across 16 deterministic slices per ~16 frames (~0.27 s cover) instead
## of one 8-15 ms frame spike every 0.25 s. Only presentation visibility
## changes.

const SLICE_COUNT: int = 16
const RECONCILE_INTERVAL_USEC_SIGNALLED: int = 5000000
const RECONCILE_INTERVAL_USEC_FALLBACK: int = 500000


static func is_eligible(controller: VisibilityCullingController) -> bool:
	return (
		controller._enabled
		and controller._entity_records.size() > VisibilityCullingController.MASS_BATTLE_CULL_THRESHOLD
		and controller._view_mode == VisibilityCullingController.VIEW_MODE_RTS
		and not controller._visibility_provider.is_valid()
	)


static func step(controller: VisibilityCullingController) -> void:
	var now_usec: int = Time.get_ticks_usec()
	var reconcile_window: int = (
		RECONCILE_INTERVAL_USEC_SIGNALLED if controller._world_has_entity_signals
		else RECONCILE_INTERVAL_USEC_FALLBACK
	)
	if controller._last_reconcile_usec < 0 \
			or now_usec - controller._last_reconcile_usec >= reconcile_window:
		controller._last_reconcile_usec = now_usec
		controller._reconcile_entities()
	if controller._has_valid_camera():
		controller._refresh_frustum_if_needed()
	if controller._planes_valid and controller._frustum_planes.size() == 6:
		var total: int = controller._entity_records.size()
		var chunk: int = controller._mass_slice & (SLICE_COUNT - 1)
		var start: int = (total * chunk) / SLICE_COUNT
		var end: int = (total * (chunk + 1)) / SLICE_COUNT
		apply_range(controller, start, end)
		if chunk == 0:
			controller._apply_volume_visibility()
		controller._refresh_counts()
		controller._mass_slice = (chunk + 1) & (SLICE_COUNT - 1)
		controller.culling_updated.emit(controller._visible_count, controller._culled_count)
		return
	controller._restore_entity_hidden()
	controller._restore_volume_hidden()
	controller._culled_ids.clear()
	controller._refresh_counts()


static func apply_range(controller: VisibilityCullingController, start: int, end: int) -> void:
	var planes: Array[Plane] = controller._frustum_planes
	if planes.size() != 6:
		apply_generic_range(controller, start, end)
		return
	var p0: Plane = planes[0]; var p1: Plane = planes[1]
	var p2: Plane = planes[2]; var p3: Plane = planes[3]
	var p4: Plane = planes[4]; var p5: Plane = planes[5]
	var n0: Vector3 = p0.normal; var n1: Vector3 = p1.normal; var n2: Vector3 = p2.normal
	var n3: Vector3 = p3.normal; var n4: Vector3 = p4.normal; var n5: Vector3 = p5.normal
	var d0: float = p0.d; var d1: float = p1.d; var d2: float = p2.d
	var d3: float = p3.d; var d4: float = p4.d; var d5: float = p5.d
	var offset: Vector3 = VisibilityCullingController.ENTITY_CENTER_OFFSET
	var refresh_phase: int = controller._update_count & 15
	var has_filter: bool = controller._entity_filter.is_valid()
	var entity_filter: Callable = controller._entity_filter
	var version: int = controller._frustum_version
	var records: Array = controller._entity_records
	var last_index: int = mini(end, records.size()) - 1
	var index: int = last_index
	while index >= start:
		if index >= records.size():
			index = records.size() - 1
			continue
		var record: VisibilityCullingController.EntityRecord = records[index] as VisibilityCullingController.EntityRecord
		index -= 1
		var entity: Node3D = record.entity
		if entity == null or not is_instance_valid(entity):
			controller._drop_entity(record.entity_id)
			continue
		if record.visual_root == null or ((record.entity_id & 15) == refresh_phase \
				and (not is_instance_valid(record.visual_root) \
					or record.visual_root.get_parent() != entity)):
			controller._refresh_entity_nodes(record)
		var position: Vector3 = entity.global_position
		if not has_filter and record.visual_root != null \
				and record.last_frustum_version == version \
				and record.last_position == position:
			if record.culled:
				controller._enforce_culled(record)
			continue
		record.last_position = position
		record.last_frustum_version = version
		var c: Vector3 = position + offset
		var cx: float = c.x
		var cy: float = c.y
		var cz: float = c.z
		var r: float = record.radius
		var visible_now: bool = not (
			n0.x * cx + n0.y * cy + n0.z * cz - d0 > r
			or n1.x * cx + n1.y * cy + n1.z * cz - d1 > r
			or n2.x * cx + n2.y * cy + n2.z * cz - d2 > r
			or n3.x * cx + n3.y * cy + n3.z * cz - d3 > r
			or n4.x * cx + n4.y * cy + n4.z * cz - d4 > r
			or n5.x * cx + n5.y * cy + n5.z * cz - d5 > r
		)
		if visible_now and has_filter:
			var filtered: Variant = entity_filter.call(entity)
			if filtered is bool and not bool(filtered):
				visible_now = false
		if not visible_now:
			if not record.culled:
				controller._enter_culled(record)
			else:
				controller._enforce_culled(record)
		elif record.culled:
			controller._restore_entity_record(record)


static func apply_generic_range(
	controller: VisibilityCullingController, start: int, end: int
) -> void:
	var records: Array = controller._entity_records
	var index: int = mini(end, records.size()) - 1
	while index >= start:
		if index >= records.size():
			index = records.size() - 1
			continue
		var record: VisibilityCullingController.EntityRecord = records[index] as VisibilityCullingController.EntityRecord
		index -= 1
		if record.entity == null or not is_instance_valid(record.entity):
			controller._drop_entity(record.entity_id)
			continue
		controller._update_entity_visibility(record)
