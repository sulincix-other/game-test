class_name CommandRateLimiter
extends RefCounted
## Sliding-window command rate limiter keyed by sender (peer id / player slot).
##
## Pure data structure with an injected clock (`now_seconds`) so it can be unit
## tested without sockets or timers. At most `max_requests_per_second`
## requests are admitted for a key inside any rolling one-second window.

const DEFAULT_MAX_REQUESTS_PER_SECOND: int = 20
const DEFAULT_WINDOW_SECONDS: float = 1.0

var _max_requests: int = DEFAULT_MAX_REQUESTS_PER_SECOND
var _window_seconds: float = DEFAULT_WINDOW_SECONDS
var _timestamps: Dictionary = {}  # int key -> Array[float]


func _init(
	max_requests_per_second: int = DEFAULT_MAX_REQUESTS_PER_SECOND,
	window_seconds: float = DEFAULT_WINDOW_SECONDS
) -> void:
	_max_requests = maxi(max_requests_per_second, 1)
	if is_finite(window_seconds) and window_seconds > 0.0:
		_window_seconds = window_seconds
	else:
		_window_seconds = DEFAULT_WINDOW_SECONDS


## Returns true and records a request for [param key] when the key is still
## under its budget; returns false (without recording) when it is exhausted.
## Non-finite timestamps are always rejected.
func allow(key: int, now_seconds: float) -> bool:
	if not is_finite(now_seconds):
		return false
	var timestamps: Array = _timestamps.get(key, []) as Array
	_prune(timestamps, now_seconds)
	if timestamps.size() >= _max_requests:
		_timestamps[key] = timestamps
		return false
	timestamps.append(now_seconds)
	_timestamps[key] = timestamps
	return true


## Number of requests recorded for [param key] inside the current window.
func get_recent_count(key: int, now_seconds: float) -> int:
	if not is_finite(now_seconds):
		return 0
	var timestamps: Array = _timestamps.get(key, []) as Array
	_prune(timestamps, now_seconds)
	if timestamps.is_empty():
		_timestamps.erase(key)
		return 0
	_timestamps[key] = timestamps
	return timestamps.size()


## Forgets all recorded requests for [param key].
func reset(key: int) -> void:
	_timestamps.erase(key)


## Forgets every recorded request and key.
func clear() -> void:
	_timestamps.clear()


func get_max_requests_per_second() -> int:
	return _max_requests


func get_window_seconds() -> float:
	return _window_seconds


func _prune(timestamps: Array, now_seconds: float) -> void:
	var cutoff: float = now_seconds - _window_seconds
	var index: int = timestamps.size() - 1
	while index >= 0:
		if float(timestamps[index]) <= cutoff:
			timestamps.remove_at(index)
		index -= 1
