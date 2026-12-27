class_name ChatRateLimiter
extends RefCounted
## Per-peer chat throttle with an injected millisecond clock (deterministic).
##
## Enforces a sliding window (default 3 messages / 3 s), a minimum gap between
## messages (default 0.35 s) and a bounded peer table (256 peers, oldest
## tracked peer evicted first). The existing CommandRateLimiter only offers a
## per-second sliding window without retry-after or bounded keys, so chat keeps
## its own small limiter.

const DEFAULT_MAX_MESSAGES: int = 3
const DEFAULT_WINDOW_SECONDS: float = 3.0
const DEFAULT_MIN_INTERVAL_SECONDS: float = 0.35
const MAX_TRACKED_PEERS: int = 256
const MAX_MESSAGES_CEILING: int = 20
const MAX_WINDOW_SECONDS: float = 60.0
const MAX_MIN_INTERVAL_SECONDS: float = 10.0

var _max_messages: int = DEFAULT_MAX_MESSAGES
var _window_ms: int = int(DEFAULT_WINDOW_SECONDS * 1000.0)
var _min_interval_ms: int = int(DEFAULT_MIN_INTERVAL_SECONDS * 1000.0)
var _peers: Dictionary = {}       # peer_id (int) -> {stamps: Array[int], last_ms: int}
var _order: Array[int] = []       # insertion order for bounded eviction


func _init(
	max_messages: int = DEFAULT_MAX_MESSAGES,
	window_seconds: float = DEFAULT_WINDOW_SECONDS,
	min_interval_seconds: float = DEFAULT_MIN_INTERVAL_SECONDS
) -> void:
	configure(max_messages, window_seconds, min_interval_seconds)


## Reconfigures the limiter and forgets all tracked peers.
func configure(
	max_messages: int = DEFAULT_MAX_MESSAGES,
	window_seconds: float = DEFAULT_WINDOW_SECONDS,
	min_interval_seconds: float = DEFAULT_MIN_INTERVAL_SECONDS
) -> void:
	_max_messages = clampi(max_messages, 1, MAX_MESSAGES_CEILING)
	var window: float = window_seconds if is_finite(window_seconds) and window_seconds > 0.0 else DEFAULT_WINDOW_SECONDS
	window = clampf(window, 0.05, MAX_WINDOW_SECONDS)
	var gap: float = min_interval_seconds if is_finite(min_interval_seconds) and min_interval_seconds >= 0.0 else DEFAULT_MIN_INTERVAL_SECONDS
	gap = clampf(gap, 0.0, MAX_MIN_INTERVAL_SECONDS)
	_window_ms = maxi(int(round(window * 1000.0)), 1)
	_min_interval_ms = maxi(int(round(gap * 1000.0)), 0)
	_peers.clear()
	_order.clear()


## Records a chat message for [param peer_id] at [param now_ms]. Returns true
## when allowed; returns false (without recording) when either the sliding
## window or the minimum interval is exhausted.
func try_consume(peer_id: int, now_ms: int) -> bool:
	if get_retry_after_ms(peer_id, now_ms) > 0:
		return false
	var state: Dictionary = _state_for(peer_id, true)
	var stamps: Array[int] = state["stamps"] as Array[int]
	_prune(stamps, now_ms)
	stamps.append(now_ms)
	state["last_ms"] = now_ms
	return true


## Milliseconds until [param peer_id] may send again at [param now_ms]; 0 when
## a message would be accepted right now.
func get_retry_after_ms(peer_id: int, now_ms: int) -> int:
	var state: Dictionary = _state_for(peer_id, false)
	if state.is_empty():
		return 0
	var stamps: Array[int] = state["stamps"] as Array[int]
	_prune(stamps, now_ms)
	var wait_ms: int = 0
	if stamps.size() >= _max_messages:
		wait_ms = maxi(wait_ms, stamps[0] + _window_ms - now_ms)
	if _min_interval_ms > 0 and int(state["last_ms"]) >= 0:
		wait_ms = maxi(wait_ms, int(state["last_ms"]) + _min_interval_ms - now_ms)
	return maxi(wait_ms, 0)


## Forgets every tracked peer.
func reset() -> void:
	_peers.clear()
	_order.clear()


## Forgets one peer (call on disconnect).
func reset_peer(peer_id: int) -> void:
	if not _peers.has(peer_id):
		return
	_peers.erase(peer_id)
	_order.erase(peer_id)


func get_tracked_peer_count() -> int:
	return _peers.size()


func get_max_messages() -> int:
	return _max_messages


func get_window_ms() -> int:
	return _window_ms


func get_min_interval_ms() -> int:
	return _min_interval_ms


func _state_for(peer_id: int, create: bool) -> Dictionary:
	if _peers.has(peer_id):
		return _peers[peer_id] as Dictionary
	if not create:
		return {}
	while _order.size() >= MAX_TRACKED_PEERS:
		var evicted: int = _order.pop_front()
		_peers.erase(evicted)
	var stamps: Array[int] = []
	var state: Dictionary = {"stamps": stamps, "last_ms": -1}
	_peers[peer_id] = state
	_order.append(peer_id)
	return state


func _prune(stamps: Array[int], now_ms: int) -> void:
	var cutoff: int = now_ms - _window_ms
	var index: int = stamps.size() - 1
	while index >= 0:
		if stamps[index] <= cutoff:
			stamps.remove_at(index)
		index -= 1
