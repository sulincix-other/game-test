class_name HudResourceEventBridge
extends RefCounted
## Event-driven wake-ups for the HUD resource insights (idle-worker button,
## tooltips, hero skill tiles). Low-frequency worker/economy signals request a
## refresh on the next HUD tick instead of waiting for the periodic scan interval.

const WORLD_SIGNALS: Array[StringName] = [
	&"unit_trained", &"worker_specialized", &"workers_garrisoned", &"workers_released",
	&"unit_converted", &"unit_conversion_reverted",
	&"building_completed", &"building_construction_canceled",
	&"hero_spawned", &"hero_died", &"hero_xp_changed", &"hero_leveled_up",
	&"research_completed", &"age_advanced",
]

var _hub: PresentationSignalHub = PresentationSignalHub.new()
var _callback: Callable = Callable()


## Binds [param world] signals to [param on_event] (invoked with no args).
func bind(world: Object, on_event: Callable) -> void:
	_hub.disconnect_all()
	_callback = on_event
	if world != null and is_instance_valid(world) and _callback.is_valid():
		_hub.connect_many(world, WORLD_SIGNALS, Callable(self, "_on_world_event"))


func dispose() -> void:
	_hub.disconnect_all()
	_callback = Callable()


func connection_count() -> int:
	return _hub.connection_count()


func _on_world_event(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null, _arg4: Variant = null) -> void:
	if _callback.is_valid():
		_callback.call()
