extends RefCounted
## Event + idle scheduling for [WorldHealthBarLayer].
##
## Subscribes to world damage/spawn/visibility signals and selection changes so
## observations refresh immediately instead of waiting for the periodic poll.
## While no bar is needed/fading/visible the layer leaves per-frame processing
## and wakes through a low-rate one-shot timer (observations keep their cadence
## without paying 60 Hz projection work); any signal or a newly needed bar
## switches back to per-frame processing immediately. Pause/display-off stops
## both the timer and processing until restored.

const ROSTER_SIGNALS: Array[StringName] = [
	&"entity_spawned", &"entity_removed", &"building_completed", &"building_upgraded",
]
const ACTIVITY_SIGNALS: Array[StringName] = [
	&"combat_hit_resolved", &"under_attack_alert", &"visibility_updated",
	&"hero_mount_changed",
]
const MASS_CANDIDATE_REFRESH_FLOOR: float = 0.75

var _layer: WorldHealthBarLayer = null
var _hub: PresentationSignalHub = PresentationSignalHub.new()
var _timer: Timer = null
var _idle_interval: float = 0.15
var _auto_process: bool = true
var _display_enabled: bool = true
var _wake_requested: bool = false
var _selection: Object = null
var _selection_callback: Callable = Callable()


## Binds world/selection event sources and creates the idle wake timer.
func bind(layer: WorldHealthBarLayer, world: Node3D, selection: Variant) -> void:
	_layer = layer
	_hub.disconnect_all()
	_selection = null
	_selection_callback = Callable()
	if world != null and is_instance_valid(world):
		_hub.connect_many(world, ROSTER_SIGNALS, Callable(self, "_on_roster_signal"))
		_hub.connect_many(world, ACTIVITY_SIGNALS, Callable(self, "_on_activity_signal"))
	_ensure_timer()
	bind_selection(selection)


func bind_selection(selection: Variant) -> void:
	if _selection != null and is_instance_valid(_selection) and _selection_callback.is_valid():
		if _selection.has_signal(&"selection_changed") and _selection.is_connected(&"selection_changed", _selection_callback):
			_selection.disconnect(&"selection_changed", _selection_callback)
	_selection = null
	_selection_callback = Callable()
	if selection == null or not (selection is Object) or not is_instance_valid(selection as Object):
		return
	var obj: Object = selection as Object
	if not obj.has_signal(&"selection_changed"):
		return
	_selection = obj
	_selection_callback = Callable(self, "_on_selection_changed")
	if not obj.is_connected(&"selection_changed", _selection_callback):
		obj.connect(&"selection_changed", _selection_callback)


## Disconnects world/selection signals and stops the idle timer.
func unbind() -> void:
	_hub.disconnect_all()
	bind_selection(null)
	_stop_timer()
	_wake_requested = false


## Releases the timer node and all connections (tree exit / layer disposal).
func dispose() -> void:
	unbind()
	if _timer != null and is_instance_valid(_timer):
		_timer.queue_free()
	_timer = null
	_layer = null


## Switches between per-frame processing (bars visible/fading), idle timer
## (nothing visible) and fully paused/disabled (no timer, no processing).
func sync(auto_enabled: bool, display_enabled: bool, needs_frame: bool, can_idle: bool) -> void:
	_auto_process = auto_enabled
	_display_enabled = display_enabled
	if _layer == null or not is_instance_valid(_layer):
		return
	if not auto_enabled or not display_enabled:
		_wake_requested = false
		_stop_timer()
		_set_layer_process(false)
		return
	# A pending wake is consumed by the advance() pass that called sync().
	_wake_requested = false
	if needs_frame:
		_stop_timer()
		_set_layer_process(true)
		return
	if not can_idle:
		_stop_timer()
		_set_layer_process(false)
		return
	_set_layer_process(false)
	if _timer == null or not is_instance_valid(_timer):
		_ensure_timer()
	if _timer == null or not _timer.is_inside_tree():
		return
	if _timer.is_stopped():
		_timer.start(_idle_interval)


## Computes layer frame needs (needed/fading/drawn bars) and syncs scheduling.
func update(layer: WorldHealthBarLayer) -> void:
	if layer == null or not is_instance_valid(layer):
		return
	_layer = layer
	var needs_frame: bool = (
		not layer._needed_entries.is_empty() or not layer._fading_entries.is_empty()
		or not layer._drawn_bars.is_empty()
	)
	sync(layer._auto_process, layer._display_enabled, needs_frame, layer._world != null)


## Event-driven wake: next frame processes immediately even while idling.
func wake() -> void:
	_wake_requested = true
	if _layer == null or not is_instance_valid(_layer):
		return
	if _auto_process and _display_enabled and _layer.is_inside_tree():
		_stop_timer()
		_set_layer_process(true)


## Number of active world + selection event connections.
func connection_count() -> int:
	var count: int = _hub.connection_count()
	if _selection != null and is_instance_valid(_selection) and _selection_callback.is_valid():
		if _selection.has_signal(&"selection_changed") and _selection.is_connected(&"selection_changed", _selection_callback):
			count += 1
	return count


## True while waiting for the next idle observation wake.
func is_idle_waiting() -> bool:
	return _timer != null and is_instance_valid(_timer) and not _timer.is_stopped()


func idle_interval() -> float:
	return _idle_interval


func timer_node() -> Timer:
	return _timer


func _ensure_timer() -> void:
	if _timer != null and is_instance_valid(_timer):
		return
	if _layer == null or not is_instance_valid(_layer):
		return
	_timer = Timer.new()
	_timer.name = "HealthBarIdleWake"
	_timer.one_shot = true
	_timer.wait_time = _idle_interval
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


## Roster changes refresh candidates immediately in small battles and at a
## throttled sub-cadence in mass battles; combat/visibility activity in mass
## battles must not force an observation phase + candidate scan every frame.
func _on_roster_signal(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null, _arg4: Variant = null) -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	if _layer._candidate_cache.size() <= 64:
		_layer._candidate_elapsed = 999.0
		_layer._observe_elapsed = WorldHealthBarLayer.OBSERVE_INTERVAL
	else:
		_layer._candidate_elapsed = maxf(_layer._candidate_elapsed, MASS_CANDIDATE_REFRESH_FLOOR)
	wake()


func _on_activity_signal(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null, _arg4: Variant = null) -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	if _layer._candidate_cache.size() <= 64:
		_layer._observe_elapsed = WorldHealthBarLayer.OBSERVE_INTERVAL
	wake()


func _on_selection_changed() -> void:
	if _layer != null and is_instance_valid(_layer):
		_layer._observe_elapsed = WorldHealthBarLayer.OBSERVE_INTERVAL
		wake()


func _on_idle_timeout() -> void:
	_wake_requested = false
	if _layer == null or not is_instance_valid(_layer):
		return
	if not _auto_process or not _display_enabled:
		return
	_layer.advance(_idle_interval)
