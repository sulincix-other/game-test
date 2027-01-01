extends RefCounted
## Event + idle scheduling bridge for [SkirmishMinimap].
##
## World/selection signals mark the minimap dirty and wake it immediately
## instead of waiting for the unit-scaled refresh cadence. When no pulsing
## markers (pings, threat markers, contested objectives) are active the minimap
## leaves per-frame processing and refreshes through a one-shot timer at the
## unit-scaled interval; hidden/paused state stops both timer and processing.

const WORLD_SIGNALS: Array[StringName] = [
	&"entity_spawned", &"entity_removed",
	&"building_completed", &"building_upgraded", &"building_construction_canceled",
	&"hero_relic_picked_up", &"hero_relic_dropped",
	&"unit_converted", &"unit_conversion_reverted", &"unit_trained",
	&"workers_garrisoned", &"workers_released",
	&"capture_site_owner_changed", &"capture_site_contested_changed",
	&"tree_felled", &"animal_killed", &"sapling_planted", &"sapling_matured",
	&"berry_bush_depleted", &"berry_bush_regrown", &"field_depleted", &"field_renewed",
]

var _layer: SkirmishMinimap = null
var _hub: PresentationSignalHub = PresentationSignalHub.new()
var _timer: Timer = null
var _visibility_connected: bool = false
var _selection: Object = null
var _selection_callback: Callable = Callable()
## Production matches disable immediate event wakes so dirty refreshes coalesce
## into the unit-scaled idle cadence instead of a full minimap rebuild per event.
var _immediate_wake: bool = true


func set_immediate_wake(enabled: bool) -> void:
	_immediate_wake = enabled


func is_immediate_wake() -> bool:
	return _immediate_wake


## Binds world/selection signals and the minimap visibility_changed signal.
func bind(layer: SkirmishMinimap, world: Node3D, selection: Variant) -> void:
	_layer = layer
	_hub.disconnect_all()
	_disconnect_selection()
	if world != null and is_instance_valid(world):
		_hub.connect_many(world, WORLD_SIGNALS, Callable(self, "_on_world_signal"))
	_bind_selection(selection)
	_ensure_timer()
	if layer != null and is_instance_valid(layer):
		if not _visibility_connected:
			if not layer.visibility_changed.is_connected(_on_visibility_changed):
				layer.visibility_changed.connect(_on_visibility_changed)
			_visibility_connected = true
		sync(layer)


func _bind_selection(selection: Variant) -> void:
	if selection == null or not (selection is Object) or not is_instance_valid(selection as Object):
		return
	var obj: Object = selection as Object
	if not obj.has_signal(&"selection_changed"):
		return
	_selection = obj
	_selection_callback = Callable(self, "_on_selection_changed")
	if not obj.is_connected(&"selection_changed", _selection_callback):
		obj.connect(&"selection_changed", _selection_callback)


func _disconnect_selection() -> void:
	if _selection != null and is_instance_valid(_selection) and _selection_callback.is_valid():
		if _selection.has_signal(&"selection_changed") and _selection.is_connected(&"selection_changed", _selection_callback):
			_selection.disconnect(&"selection_changed", _selection_callback)
	_selection = null
	_selection_callback = Callable()


## Disconnects every signal and stops the idle timer (reconfigure/teardown).
func unbind() -> void:
	_hub.disconnect_all()
	_disconnect_selection()
	_stop_timer()


## Releases the timer node, visibility hook and connections (tree exit).
func dispose() -> void:
	unbind()
	if _visibility_connected and _layer != null and is_instance_valid(_layer):
		if _layer.visibility_changed.is_connected(_on_visibility_changed):
			_layer.visibility_changed.disconnect(_on_visibility_changed)
	_visibility_connected = false
	if _timer != null and is_instance_valid(_timer):
		_timer.queue_free()
	_timer = null
	_layer = null


## Chooses per-frame processing (pulsing markers) or low-rate timed refresh,
## or disables both while hidden or paused.
func sync(layer: SkirmishMinimap) -> void:
	if layer == null or not is_instance_valid(layer):
		return
	_layer = layer
	if not layer._auto_process or not layer.is_visible_in_tree():
		_stop_timer()
		_set_layer_process(false)
		return
	var animated: bool = (
		not layer._pings.is_empty() or not layer._last_threat_markers.is_empty()
		or layer._contested_objective_active
	)
	if animated or layer.has_active_refresh_job():
		_stop_timer()
		_set_layer_process(true)
		return
	_set_layer_process(false)
	if _timer == null or not is_instance_valid(_timer):
		_ensure_timer()
	if _timer == null or not _timer.is_inside_tree():
		return
	if _timer.is_stopped():
		var interval: float = SkirmishMinimap.refresh_interval_for_unit_count(layer.get_world_unit_count())
		_timer.wait_time = interval
		_timer.start(interval)


## Event-driven wake: process the next frame immediately (dirty refresh).
func wake() -> void:
	if not _immediate_wake or _layer == null or not is_instance_valid(_layer):
		return
	if not _layer._auto_process or not _layer.is_visible_in_tree():
		return
	_stop_timer()
	_set_layer_process(true)


func is_idle_waiting() -> bool:
	return _timer != null and is_instance_valid(_timer) and not _timer.is_stopped()


func connection_count() -> int:
	var count: int = _hub.connection_count()
	if _selection != null and is_instance_valid(_selection) and _selection_callback.is_valid():
		if _selection.has_signal(&"selection_changed") and _selection.is_connected(&"selection_changed", _selection_callback):
			count += 1
	return count


func _ensure_timer() -> void:
	if _timer != null and is_instance_valid(_timer):
		return
	if _layer == null or not is_instance_valid(_layer):
		return
	_timer = Timer.new()
	_timer.name = "MinimapIdleWake"
	_timer.one_shot = true
	_timer.timeout.connect(_on_idle_timeout)
	_layer.add_child(_timer)


func _stop_timer() -> void:
	if _timer != null and is_instance_valid(_timer) and not _timer.is_stopped():
		_timer.stop()


func _set_layer_process(enabled: bool) -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	if _layer.is_processing() != enabled:
		_layer.set_process(enabled)


func _on_world_signal(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null, _arg4: Variant = null) -> void:
	if _layer != null and is_instance_valid(_layer):
		_layer._on_world_event()


func _on_selection_changed() -> void:
	if _layer != null and is_instance_valid(_layer):
		_layer._on_world_event()


func _on_visibility_changed() -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	if _layer.is_visible_in_tree() and _layer.is_node_ready():
		_layer.refresh()
	sync(_layer)


func _on_idle_timeout() -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	if not _layer._auto_process or not _layer.is_visible_in_tree():
		return
	var interval: float = refresh_interval_for_unit_count(_layer.get_world_unit_count())
	_layer.advance(interval)


static func refresh_interval_for_unit_count(unit_count: int) -> float:
	return SkirmishMinimap.refresh_interval_for_unit_count(unit_count)
