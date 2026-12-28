class_name CommandRateLimiter
extends RefCounted
## Sliding-window command rate limiter keyed by sender (peer id / player slot)
## and optional category (lobby, match, ack, ...).
##
## Pure data structure with an injected clock (`now_seconds`) so it can be unit
## tested without sockets or timers. At most `max_requests_per_second`
## requests are admitted for a key inside any rolling one-second window. Each
## category has independent per-key budgets and a bounded trusted-key table
## (oldest key evicted first) so untrusted peer/slot churn cannot grow memory
## without bound. The default [method allow] API uses [constant DEFAULT_CATEGORY]
## and stays wire-compatible with existing callers.

const DEFAULT_MAX_REQUESTS_PER_SECOND: int = 20
const DEFAULT_WINDOW_SECONDS: float = 1.0
const DEFAULT_CATEGORY: StringName = &"default"
const MAX_TRACKED_KEYS: int = 256

var _max_requests: int = DEFAULT_MAX_REQUESTS_PER_SECOND
var _window_seconds: float = DEFAULT_WINDOW_SECONDS
var _buckets: Dictionary = {}  # StringName category -> {timestamps: Dictionary, order: Array[int]}


func _init(
	max_requests_per_second: int = DEFAULT_MAX_REQUESTS_PER_SECOND,
	window_seconds: float = DEFAULT_WINDOW_SECONDS
) -> void:
	_max_requests = maxi(max_requests_per_second, 1)
	if is_finite(window_seconds) and window_seconds > 0.0:
		_window_seconds = window_seconds
	else:
		_window_seconds = DEFAULT_WINDOW_SECONDS


## Returns true and records a request for [param key] in [constant
## DEFAULT_CATEGORY] when the key is still under its budget; returns false
## (without recording) when it is exhausted. Non-finite timestamps are always
## rejected.
func allow(key: int, now_seconds: float) -> bool:
	return allow_in_category(key, DEFAULT_CATEGORY, now_seconds)


## Category-scoped variant of [method allow]. Categories never share budgets:
## a peer flooding one category cannot starve another category's budget, and
## another peer cannot consume this peer's budget.
func allow_in_category(key: int, category: StringName, now_seconds: float) -> bool:
	if not is_finite(now_seconds):
		return false
	var bucket: Dictionary = _get_bucket(_resolve_category(category), true)
	var timestamps: Dictionary = bucket["timestamps"] as Dictionary
	var order: Array = bucket["order"] as Array
	var key_timestamps: Array = timestamps.get(key, []) as Array
	_prune(key_timestamps, now_seconds)
	if key_timestamps.size() >= _max_requests:
		timestamps[key] = key_timestamps
		return false
	if not timestamps.has(key):
		_evict_oldest_if_full(timestamps, order)
		order.append(key)
	key_timestamps.append(now_seconds)
	timestamps[key] = key_timestamps
	return true


## Number of requests recorded for [param key] in [constant DEFAULT_CATEGORY]
## inside the current window.
func get_recent_count(key: int, now_seconds: float) -> int:
	return get_recent_count_in_category(key, DEFAULT_CATEGORY, now_seconds)


## Category-scoped variant of [method get_recent_count].
func get_recent_count_in_category(key: int, category: StringName, now_seconds: float) -> int:
	if not is_finite(now_seconds):
		return 0
	var resolved: StringName = _resolve_category(category)
	if not _buckets.has(resolved):
		return 0
	var bucket: Dictionary = _buckets[resolved] as Dictionary
	var timestamps: Dictionary = bucket["timestamps"] as Dictionary
	if not timestamps.has(key):
		return 0
	var key_timestamps: Array = timestamps.get(key, []) as Array
	_prune(key_timestamps, now_seconds)
	if key_timestamps.is_empty():
		_remove_key(bucket, key)
		return 0
	timestamps[key] = key_timestamps
	return key_timestamps.size()


## Forgets all recorded requests for [param key] across every category.
func reset(key: int) -> void:
	for raw_category: Variant in _buckets.keys():
		_remove_key(_buckets[raw_category] as Dictionary, key)


## Forgets [param key]'s recorded requests in one category only.
func reset_category(key: int, category: StringName) -> void:
	var resolved: StringName = _resolve_category(category)
	if _buckets.has(resolved):
		_remove_key(_buckets[resolved] as Dictionary, key)


## Forgets every recorded request, category and key.
func clear() -> void:
	_buckets.clear()


## Forgets every key tracked in one category.
func clear_category(category: StringName) -> void:
	_buckets.erase(_resolve_category(category))


func get_max_requests_per_second() -> int:
	return _max_requests


func get_window_seconds() -> float:
	return _window_seconds


## Number of keys currently tracked in [param category] (bounded by
## [constant MAX_TRACKED_KEYS]).
func get_tracked_key_count(category: StringName = DEFAULT_CATEGORY) -> int:
	var resolved: StringName = _resolve_category(category)
	if not _buckets.has(resolved):
		return 0
	var bucket: Dictionary = _buckets[resolved] as Dictionary
	return ((bucket["timestamps"] as Dictionary).size())


func _resolve_category(category: StringName) -> StringName:
	return category if category != &"" else DEFAULT_CATEGORY


func _get_bucket(category: StringName, create: bool) -> Dictionary:
	if _buckets.has(category):
		return _buckets[category] as Dictionary
	if not create:
		return {}
	var timestamps: Dictionary = {}
	var order: Array[int] = []
	var bucket: Dictionary = {"timestamps": timestamps, "order": order}
	_buckets[category] = bucket
	return bucket


func _evict_oldest_if_full(timestamps: Dictionary, order: Array) -> void:
	while order.size() >= MAX_TRACKED_KEYS:
		var evicted: int = int(order.pop_front())
		timestamps.erase(evicted)


func _remove_key(bucket: Dictionary, key: int) -> void:
	var timestamps: Dictionary = bucket["timestamps"] as Dictionary
	if not timestamps.has(key):
		return
	timestamps.erase(key)
	var order: Array = bucket["order"] as Array
	var index: int = order.find(key)
	if index >= 0:
		order.remove_at(index)


func _prune(timestamps: Array, now_seconds: float) -> void:
	var cutoff: float = now_seconds - _window_seconds
	var index: int = timestamps.size() - 1
	while index >= 0:
		if float(timestamps[index]) <= cutoff:
			timestamps.remove_at(index)
		index -= 1
