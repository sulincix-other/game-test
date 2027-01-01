extends RefCounted
## Incremental world reconciliation job for [SkirmishAnimationController].
##
## Snapshots the world selectables once and processes at most [param budget]
## candidates per frame so the 10 s mass-battle reconcile no longer spikes the
## main thread. Entries that existed at job start and were not seen are retired
## on completion; entities spawned while the job runs are left untouched.

var _controller: SkirmishAnimationController = null
var _selectables: Array = []
var _pre_ids: PackedInt32Array = PackedInt32Array()
var _seen: Dictionary = {}
var _cursor: int = 0
var active: bool = true


func _init(controller: SkirmishAnimationController, selectables: Array) -> void:
	_controller = controller
	_selectables = selectables
	for raw_id: Variant in controller._tracked.keys():
		_pre_ids.append(int(raw_id))


## Processes up to [param budget] selectables (<= 0 = all remaining). Returns
## null while work remains, or the processed selectables array on completion.
func step(budget: int) -> Variant:
	if not active:
		return _selectables
	var total: int = _selectables.size()
	var end: int = total if budget <= 0 else mini(total, _cursor + budget)
	while _cursor < end:
		var candidate: Variant = _selectables[_cursor]
		_cursor += 1
		if not (candidate is Node3D) or not is_instance_valid(candidate as Node3D):
			continue
		var entity: Node3D = candidate as Node3D
		var entity_id: int = SkirmishAnimationReaders._read_entity_id(entity)
		if entity_id == 0:
			continue
		_seen[entity_id] = true
		_controller._ensure_tracked(entity)
	if _cursor < total:
		return null
	for entity_id: int in _pre_ids:
		if not _seen.has(entity_id) and _controller._tracked.has(entity_id):
			_controller._retire(entity_id)
	var result: Array = _selectables
	cancel()
	return result


func cancel() -> void:
	active = false
	_selectables = []
	_pre_ids = PackedInt32Array()
	_seen.clear()
	_cursor = 0
