class_name PresentationSignalHub
extends RefCounted
## Leak-free event wiring for presentation layers: subscribes only to signals
## the target actually exposes and disconnects every connection on reconfigure,
## teardown or tree exit. Duck-typed for local and networked world contracts.


var _entries: Array[Dictionary] = []


## Connects [param callback] to [param signal_name] on [param target] when the
## signal exists (idempotent). Returns true when the connection is present.
func connect_if_present(target: Object, signal_name: StringName, callback: Callable) -> bool:
	if target == null or not is_instance_valid(target) or not target.has_signal(signal_name):
		return false
	if not callback.is_valid():
		return false
	for entry: Dictionary in _entries:
		if entry.get("target") == target and entry.get("signal") == signal_name and entry.get("callback") == callback:
			return true
	if not target.is_connected(signal_name, callback):
		if target.connect(signal_name, callback) != OK:
			return false
	_entries.append({"target": target, "signal": signal_name, "callback": callback})
	return true


## Convenience: connects every available signal in [param signal_names] to the
## same [param callback]. Returns how many distinct signals are now wired.
func connect_many(target: Object, signal_names: Array[StringName], callback: Callable) -> int:
	var count: int = 0
	for signal_name: StringName in signal_names:
		if connect_if_present(target, signal_name, callback):
			count += 1
	return count


## Disconnects all connections created through this hub (safe on freed targets).
func disconnect_all() -> void:
	for entry: Dictionary in _entries:
		var target: Object = entry.get("target") as Object
		if target == null or not is_instance_valid(target):
			continue
		var signal_name: StringName = entry.get("signal") as StringName
		var callback: Callable = entry.get("callback") as Callable
		if callback.is_valid() and target.is_connected(signal_name, callback):
			target.disconnect(signal_name, callback)
	_entries.clear()


## Number of signal connections currently owned by this hub.
func connection_count() -> int:
	return _entries.size()


## True when at least one signal connection is active.
func has_wired_signals() -> bool:
	return not _entries.is_empty()
