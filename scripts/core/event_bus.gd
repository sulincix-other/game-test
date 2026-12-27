class_name EventBus
extends RefCounted
## Global, loosely coupled publish/subscribe hub for presentation and
## application feedback. Gameplay rules never depend on subscribers.
##
## Topic names are `snake_case` StringNames (for example `combat_log`,
## `weather_changed`, `tech_tree_refreshed`). Payloads are plain Dictionaries
## so new systems can publish without touching this file. Subscribers must
## unsubscribe (or call EventBus.reset() in tests) to avoid leaks.

static var _listeners: Dictionary = {}
static var _published_count: int = 0


## Registers [param callback] for [param event_name]. Duplicate registrations
## are ignored so a system can never receive the same event twice.
static func subscribe(event_name: StringName, callback: Callable) -> bool:
	if event_name == &"" or not callback.is_valid():
		return false
	var bucket: Array = _listeners.get(event_name, []) as Array
	for existing: Variant in bucket:
		if existing is Callable and (existing as Callable) == callback:
			return false
	bucket.append(callback)
	_listeners[event_name] = bucket
	return true


## Removes a previously registered [param callback]. Returns true when removed.
static func unsubscribe(event_name: StringName, callback: Callable) -> bool:
	var bucket: Array = _listeners.get(event_name, []) as Array
	for index: int in range(bucket.size() - 1, -1, -1):
		var existing: Variant = bucket[index]
		if existing is Callable and (existing as Callable) == callback:
			bucket.remove_at(index)
			if bucket.is_empty():
				_listeners.erase(event_name)
			else:
				_listeners[event_name] = bucket
			return true
	return false


## Publishes [param payload] to every live subscriber of [param event_name].
## Invalid (freed-object) callbacks are pruned. Returns the number of
## subscribers notified.
static func publish(event_name: StringName, payload: Dictionary = {}) -> int:
	if event_name == &"":
		return 0
	_published_count += 1
	var bucket: Array = _listeners.get(event_name, []) as Array
	if bucket.is_empty():
		return 0
	var delivered: int = 0
	var snapshot: Array = bucket.duplicate()
	for callback: Variant in snapshot:
		if not (callback is Callable):
			bucket.erase(callback)
			continue
		var callable: Callable = callback as Callable
		if not callable.is_valid():
			bucket.erase(callable)
			continue
		callable.call(payload)
		delivered += 1
	if bucket.is_empty():
		_listeners.erase(event_name)
	else:
		_listeners[event_name] = bucket
	return delivered


## Clears listeners for [param event_name], or every topic when empty.
static func clear(event_name: StringName = &"") -> void:
	if event_name == &"":
		_listeners.clear()
	else:
		_listeners.erase(event_name)


## Full reset used between tests: clears listeners and counters.
static func reset() -> void:
	_listeners.clear()
	_published_count = 0


static func get_listener_count(event_name: StringName) -> int:
	var bucket: Array = _listeners.get(event_name, []) as Array
	return bucket.size()


static func get_topics() -> Array[StringName]:
	var topics: Array[StringName] = []
	for key: Variant in _listeners.keys():
		topics.append(StringName(key))
	topics.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b)
	)
	return topics


static func get_published_count() -> int:
	return _published_count


## True when at least one live subscriber is registered for [param event_name].
static func has_listeners(event_name: StringName) -> bool:
	var bucket: Array = _listeners.get(event_name, []) as Array
	for existing: Variant in bucket:
		if existing is Callable and (existing as Callable).is_valid():
			return true
	return false


## Removes [param callback] from every topic it is registered on. Returns the
## number of topic registrations removed (useful for provider detach()).
static func unsubscribe_all(callback: Callable) -> int:
	if not callback.is_valid():
		return 0
	var removed: int = 0
	for event_name: Variant in _listeners.keys():
		var topic: StringName = StringName(event_name)
		var bucket: Array = _listeners.get(topic, []) as Array
		for index: int in range(bucket.size() - 1, -1, -1):
			var existing: Variant = bucket[index]
			if existing is Callable and (existing as Callable) == callback:
				bucket.remove_at(index)
				removed += 1
		if bucket.is_empty():
			_listeners.erase(topic)
		else:
			_listeners[topic] = bucket
	return removed
