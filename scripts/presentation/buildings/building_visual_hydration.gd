extends RefCounted
## Presentation-only budgeted hydration queue for heavy building visuals.
##
## Construction shell-stage model creation and in-place upgrade visual rebuilds
## instantiate/team-tint/re-batch full 3D models; doing that inside the
## simulation tick produced advance spikes during simultaneous AI construction.
## Buildings enqueue themselves instead, and the presentation frame processes a
## small time budget. Tests or presentation getters that need the model
## synchronously flush the single pending building on demand.

static var _queue: Array = []


static func enqueue(building: Object) -> void:
	if building == null or not is_instance_valid(building):
		return
	if bool(building.get("_visual_hydration_queued")):
		return
	building.set("_visual_hydration_queued", true)
	_queue.append(building)


## Processes queued buildings until [param budget_usec] elapsed or the queue is
## empty. Stale/freed entries are discarded safely.
static func process_budget(budget_usec: int = 1500, max_buildings: int = 1) -> int:
	if _queue.is_empty():
		return 0
	var start: int = Time.get_ticks_usec()
	var processed: int = 0
	var limit: int = max_buildings if max_buildings > 0 else 1
	while not _queue.is_empty() and processed < limit:
		var entry: Variant = _queue.pop_front()
		if entry == null or not is_instance_valid(entry):
			continue
		var building: Object = entry as Object
		if building == null or not bool(building.get("_visual_hydration_queued")):
			continue
		if building.has_method("_hydrate_pending_visual"):
			building.call("_hydrate_pending_visual")
			processed += 1
		if Time.get_ticks_usec() - start >= budget_usec:
			break
	return processed


static func flush_all() -> void:
	var guard: int = 0
	while not _queue.is_empty() and guard < 4096:
		guard += 1
		process_budget(1000000, 1)


static func clear() -> void:
	_queue.clear()


static func pending_count() -> int:
	var count: int = 0
	for entry: Variant in _queue:
		if entry == null or not is_instance_valid(entry):
			continue
		if bool((entry as Object).get("_visual_hydration_queued")):
			count += 1
	return count
