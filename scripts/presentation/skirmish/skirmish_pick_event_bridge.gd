class_name SkirmishPickEventBridge
extends RefCounted
## Invalidates the hover-pick cache on world events so a stationary cursor can
## reuse its pick result without rescanning selectables (no TTL polling). When
## the world exposes no pick-relevant signals the cache stays on its TTL.

const WORLD_SIGNALS: Array[StringName] = [
	&"entity_spawned", &"entity_removed",
	&"building_completed", &"building_upgraded", &"building_construction_canceled",
	&"unit_converted", &"unit_conversion_reverted",
	&"workers_garrisoned", &"workers_released",
]
const VISIBILITY_SIGNAL: StringName = &"visibility_updated"

var _hub: PresentationSignalHub = PresentationSignalHub.new()
var _cache: SkirmishHoverPickCache = null


## Rebinds [param world] signals to clear [param cache] on changes.
func bind(cache: SkirmishHoverPickCache, world: Object) -> void:
	_hub.disconnect_all()
	_cache = cache
	var connected: int = 0
	if world != null and is_instance_valid(world):
		connected = _hub.connect_many(world, WORLD_SIGNALS, Callable(self, "_on_world_event"))
		connected += _hub.connect_many(
			world, [VISIBILITY_SIGNAL] as Array[StringName],
			Callable(self, "_on_visibility_changed")
		)
	if _cache != null:
		_cache.clear()
		_cache.set_event_driven(connected > 0)


func dispose() -> void:
	_hub.disconnect_all()
	if _cache != null:
		_cache.set_event_driven(false)
		_cache.clear()
	_cache = null


func connection_count() -> int:
	return _hub.connection_count()


func is_event_driven() -> bool:
	return _hub.has_wired_signals()


func _on_world_event(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null, _arg4: Variant = null) -> void:
	if _cache != null:
		_cache.notify_world_changed()


func _on_visibility_changed(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null, _arg4: Variant = null) -> void:
	if _cache != null:
		_cache.notify_visibility_changed()
