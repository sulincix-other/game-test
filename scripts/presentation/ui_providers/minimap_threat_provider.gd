class_name MinimapThreatProvider
extends RefCounted
## Aggregates minimap marker data (threats, map events, combat flashes) from
## EventBus topics. Positions are normalized to [0, 1] over the world bounds
## so HUD minimaps only need `map_rect.position + Vector2(x, y) * map_rect.size`.
##
## Markers decay linearly over their lifetime, are capped (lowest severity and
## oldest dropped first) and combat hits in the same cell merge into one
## refreshed marker so the minimap stays readable.

const TOPIC_THREAT: StringName = &"threat_updated"
const TOPIC_MAP_EVENT_STARTED: StringName = &"map_event_started"
const TOPIC_MAP_EVENT_ENDED: StringName = &"map_event_ended"
const TOPIC_COMBAT_HIT: StringName = &"combat_hit"
const SUBSCRIBED_TOPICS: Array[StringName] = [
	TOPIC_THREAT, TOPIC_MAP_EVENT_STARTED, TOPIC_MAP_EVENT_ENDED, TOPIC_COMBAT_HIT,
]
const KIND_THREAT: StringName = &"threat"
const KIND_EVENT: StringName = &"event"
const KIND_COMBAT: StringName = &"combat"
const DEFAULT_BOUNDS: Rect2 = Rect2(-22.0, -19.0, 44.0, 38.0)
const DEFAULT_MAX_MARKERS: int = 32
const MAX_MAX_MARKERS: int = 128
const DEFAULT_TTL_THREAT: float = 4.0
const DEFAULT_TTL_COMBAT: float = 2.5
const DEFAULT_TTL_EVENT: float = 15.0
const COMBAT_DAMAGE_SEVERITY_SCALE: float = 60.0
const MIN_COMBAT_SEVERITY: float = 0.15
const MIN_SEVERITY: float = 0.05
const MERGE_CELLS: int = 32
const MIN_EVENT_TTL: float = 1.0
const MAX_EVENT_TTL: float = 120.0
const DURATION_KEYS: Array[String] = ["duration", "ttl", "lifetime"]
const POSITION_KEYS: Array[String] = ["position", "world_position", "target_position", "pos", "location"]

var _bounds: Rect2 = DEFAULT_BOUNDS
var _max_markers: int = DEFAULT_MAX_MARKERS
var _markers: Array[Dictionary] = []
var _ttls: Dictionary = {
	KIND_THREAT: DEFAULT_TTL_THREAT, KIND_COMBAT: DEFAULT_TTL_COMBAT, KIND_EVENT: DEFAULT_TTL_EVENT,
}
var _subscriptions: Array[Dictionary] = []
var _attached: bool = false
var _next_id: int = 0
var _threat_levels: Dictionary = {}
var _processed_count: int = 0
var _dropped_count: int = 0
var _ignored_count: int = 0


func _init(bounds: Rect2 = DEFAULT_BOUNDS, max_markers: int = DEFAULT_MAX_MARKERS) -> void:
	configure_bounds(bounds)
	set_max_markers(max_markers)
	attach()


## Re-subscribes to the EventBus topics (idempotent).
func attach() -> void:
	if _attached:
		return
	for topic: StringName in SUBSCRIBED_TOPICS:
		var callback: Callable = Callable(self, "_on_topic_event").bind(topic)
		if EventBus.subscribe(topic, callback):
			_subscriptions.append({"topic": topic, "callback": callback})
	_attached = true


## Unsubscribes from every topic. Safe to call multiple times.
func detach() -> void:
	for entry: Dictionary in _subscriptions:
		EventBus.unsubscribe(entry["topic"] as StringName, entry["callback"] as Callable)
	_subscriptions.clear()
	_attached = false


func is_attached() -> bool:
	return _attached


## World-space rectangle mapped onto the minimap (x/z plane).
func configure_bounds(bounds: Rect2) -> void:
	if bounds.size.x > 0.0 and bounds.size.y > 0.0 and is_finite(bounds.size.x) and is_finite(bounds.size.y):
		_bounds = bounds
	else:
		_bounds = DEFAULT_BOUNDS


func get_bounds() -> Rect2:
	return _bounds


func set_max_markers(count: int) -> void:
	_max_markers = clampi(count, 1, MAX_MAX_MARKERS)
	_enforce_cap()


func get_max_markers() -> int:
	return _max_markers


## Overrides the decay lifetime (seconds) for a marker kind.
func set_ttl(kind: StringName, seconds: float) -> void:
	if not _ttls.has(kind):
		return
	var clamped: float = clampf(seconds, 0.05, MAX_EVENT_TTL)
	_ttls[kind] = clamped
	for marker: Dictionary in _markers:
		if marker["kind"] == kind:
			marker["ttl"] = clamped
			marker["remaining"] = minf(float(marker["remaining"]), clamped)


func get_ttl(kind: StringName) -> float:
	return float(_ttls.get(kind, DEFAULT_TTL_THREAT))


## Normalizes a world position to minimap space ([0, 1] on both axes).
func normalize_position(world_position: Vector3) -> Vector2:
	if world_position == null:
		return Vector2.ZERO
	if is_nan(world_position.x) or is_nan(world_position.z) or is_inf(world_position.x) or is_inf(world_position.z):
		return Vector2.ZERO
	var nx: float = (world_position.x - _bounds.position.x) / _bounds.size.x
	var nz: float = (world_position.z - _bounds.position.y) / _bounds.size.y
	return Vector2(clampf(nx, 0.0, 1.0), clampf(nz, 0.0, 1.0))


## Decays marker lifetimes by [param delta] and removes expired markers.
func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	for index: int in range(_markers.size() - 1, -1, -1):
		var marker: Dictionary = _markers[index]
		var remaining: float = float(marker["remaining"]) - delta
		if remaining <= 0.0:
			_markers.remove_at(index)
			continue
		marker["remaining"] = remaining
		var ttl: float = maxf(float(marker["ttl"]), 0.001)
		marker["severity"] = float(marker["base_severity"]) * clampf(remaining / ttl, 0.0, 1.0)


## Live markers, highest severity first (ties broken by older marker id).
func get_markers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for marker: Dictionary in _markers:
		result.append(marker.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var aseverity: float = float(a["severity"])
		var bseverity: float = float(b["severity"])
		if not is_equal_approx(aseverity, bseverity):
			return aseverity > bseverity
		return int(a["id"]) < int(b["id"])
	)
	return result


## Highest-severity [param count] markers (all markers when count <= 0).
func get_top_markers(count: int = 0) -> Array[Dictionary]:
	var markers: Array[Dictionary] = get_markers()
	if count <= 0 or markers.size() <= count:
		return markers
	var top: Array[Dictionary] = []
	for index: int in range(count):
		top.append(markers[index])
	return top


func get_marker_count() -> int:
	return _markers.size()


## Latest reported threat level per player (0.0 when never reported).
func get_last_threat_level(player_id: int = -1) -> float:
	if player_id < 0:
		return get_max_threat_level()
	return clampf(float(_threat_levels.get(player_id, 0.0)), 0.0, 1.0)


func get_max_threat_level() -> float:
	var highest: float = 0.0
	for key: Variant in _threat_levels.keys():
		highest = maxf(highest, float(_threat_levels[key]))
	return highest


func get_processed_count() -> int:
	return _processed_count


func get_dropped_count() -> int:
	return _dropped_count


func get_ignored_count() -> int:
	return _ignored_count


## Removes every marker and resets threat levels (subscriptions stay active).
func clear() -> void:
	_markers.clear()
	_threat_levels.clear()


# --- Event handling ---

func _on_topic_event(payload: Dictionary, topic: StringName) -> void:
	var data: Dictionary = payload if payload != null else {}
	match topic:
		TOPIC_THREAT:
			_handle_threat(data)
		TOPIC_MAP_EVENT_STARTED:
			_handle_map_event_started(data)
		TOPIC_MAP_EVENT_ENDED:
			_handle_map_event_ended(data)
		TOPIC_COMBAT_HIT:
			_handle_combat_hit(data)


func _handle_threat(data: Dictionary) -> void:
	_processed_count += 1
	var player_id: int = _int_value(data.get("player_id", 0), 0)
	var level: float = clampf(_float_value(data.get("threat_level", 0.0), 0.0), 0.0, 1.0)
	_threat_levels[player_id] = level
	if level <= 0.0:
		_remove_where(func(marker: Dictionary) -> bool:
			return marker["kind"] == KIND_THREAT and int(marker["owner_player_id"]) == player_id
		)
		return
	var raw_threats: Variant = data.get("threats", [])
	var placed: int = 0
	if raw_threats is Array:
		for entry: Variant in (raw_threats as Array):
			if not (entry is Dictionary):
				continue
			var threat: Dictionary = entry as Dictionary
			var position: Variant = _extract_position(threat)
			if position == null:
				continue
			var severity: float = _first_float(threat, ["severity", "threat_level", "threat", "value", "strength"], level)
			severity = clampf(severity, MIN_SEVERITY, 1.0)
			var label: String = String(threat.get("label", threat.get("kind", "Threat")))
			_add_marker(KIND_THREAT, position, severity, label, get_ttl(KIND_THREAT), {
				"owner_player_id": player_id, "source_topic": TOPIC_THREAT, "event_id": &"",
			})
			placed += 1
	if placed == 0:
		var single_position: Variant = _extract_position(data)
		if single_position != null:
			_add_marker(KIND_THREAT, single_position, clampf(level, MIN_SEVERITY, 1.0), "Threat", get_ttl(KIND_THREAT), {
				"owner_player_id": player_id, "source_topic": TOPIC_THREAT, "event_id": &"",
			})
		else:
			_ignored_count += 1


func _handle_map_event_started(data: Dictionary) -> void:
	var position: Variant = _extract_position(data)
	if position == null:
		_ignored_count += 1
		return
	_processed_count += 1
	var event_id: StringName = StringName(data.get("event_id", &""))
	var kind_text: String = String(data.get("kind", "event")).strip_edges()
	var nested: Dictionary = {}
	var raw_nested: Variant = data.get("payload", null)
	if raw_nested is Dictionary:
		nested = raw_nested as Dictionary
	var severity: float = clampf(_first_float(data, ["severity", "threat", "intensity"], _first_float(nested, ["severity", "threat", "intensity"], 0.85)), MIN_SEVERITY, 1.0)
	var ttl: float = clampf(_first_float(data, DURATION_KEYS, _first_float(nested, DURATION_KEYS, get_ttl(KIND_EVENT))), MIN_EVENT_TTL, MAX_EVENT_TTL)
	var label: String = String(data.get("label", "")).strip_edges()
	if label.is_empty():
		label = String(event_id) if event_id != &"" else (kind_text if not kind_text.is_empty() else "Event")
	_add_marker(KIND_EVENT, position, severity, label, ttl, {
		"owner_player_id": 0, "source_topic": TOPIC_MAP_EVENT_STARTED, "event_id": event_id, "event_kind": kind_text,
	})


func _handle_map_event_ended(data: Dictionary) -> void:
	var event_id: StringName = StringName(data.get("event_id", &""))
	if event_id == &"":
		return
	_processed_count += 1
	_remove_where(func(marker: Dictionary) -> bool:
		return marker["kind"] == KIND_EVENT and (marker["event_id"] as StringName) == event_id
	)


func _handle_combat_hit(data: Dictionary) -> void:
	var position: Variant = _extract_position(data)
	if position == null:
		_ignored_count += 1
		return
	_processed_count += 1
	var damage: float = maxf(_float_value(data.get("damage", 0.0), 0.0), 0.0)
	var severity: float = clampf(damage / COMBAT_DAMAGE_SEVERITY_SCALE, MIN_COMBAT_SEVERITY, 1.0)
	if data.get("severity", null) is float or data.get("severity", null) is int:
		severity = clampf(_float_value(data["severity"], severity), MIN_COMBAT_SEVERITY, 1.0)
	var normalized: Vector2 = normalize_position(position as Vector3)
	var cell_x: int = int(round(normalized.x * float(MERGE_CELLS)))
	var cell_y: int = int(round(normalized.y * float(MERGE_CELLS)))
	for marker: Dictionary in _markers:
		if marker["kind"] != KIND_COMBAT:
			continue
		if int(marker["cell_x"]) == cell_x and int(marker["cell_y"]) == cell_y:
			var ttl: float = get_ttl(KIND_COMBAT)
			marker["base_severity"] = maxf(float(marker["base_severity"]), severity)
			marker["severity"] = float(marker["base_severity"])
			marker["remaining"] = ttl
			marker["ttl"] = ttl
			marker["hits"] = int(marker["hits"]) + 1
			marker["label"] = "Combat"
			return
	_add_marker(KIND_COMBAT, position as Vector3, severity, "Combat", get_ttl(KIND_COMBAT), {
		"owner_player_id": 0, "source_topic": TOPIC_COMBAT_HIT, "event_id": &"", "cell_x": cell_x, "cell_y": cell_y,
	})


# --- Marker storage ---

func _add_marker(kind: StringName, world_position: Vector3, severity: float, label: String, ttl: float, extra: Dictionary) -> Dictionary:
	_next_id += 1
	var normalized: Vector2 = normalize_position(world_position)
	var marker: Dictionary = {
		"id": _next_id, "kind": kind, "x": normalized.x, "y": normalized.y,
		"world_x": world_position.x, "world_z": world_position.z,
		"severity": clampf(severity, MIN_SEVERITY, 1.0), "base_severity": clampf(severity, MIN_SEVERITY, 1.0),
		"label": label.substr(0, 40), "ttl": maxf(ttl, 0.05), "remaining": maxf(ttl, 0.05),
		"hits": 1, "cell_x": -1, "cell_y": -1, "event_id": &"", "event_kind": "",
		"owner_player_id": 0, "source_topic": &"",
	}
	for key: Variant in extra.keys():
		marker[key] = extra[key]
	_markers.append(marker)
	_enforce_cap()
	return marker


func _enforce_cap() -> void:
	while _markers.size() > _max_markers:
		var worst_index: int = 0
		for index: int in range(1, _markers.size()):
			var candidate: Dictionary = _markers[index]
			var worst: Dictionary = _markers[worst_index]
			var candidate_severity: float = float(candidate["severity"])
			var worst_severity: float = float(worst["severity"])
			if candidate_severity < worst_severity - 0.0001:
				worst_index = index
			elif is_equal_approx(candidate_severity, worst_severity) and int(candidate["id"]) < int(worst["id"]):
				worst_index = index
		_markers.remove_at(worst_index)
		_dropped_count += 1


func _remove_where(predicate: Callable) -> int:
	var removed: int = 0
	for index: int in range(_markers.size() - 1, -1, -1):
		if bool(predicate.call(_markers[index])):
			_markers.remove_at(index)
			removed += 1
	return removed


# --- Payload helpers ---

func _extract_position(data: Dictionary) -> Variant:
	for key: String in POSITION_KEYS:
		var value: Variant = data.get(key, null)
		var parsed: Variant = _parse_position(value)
		if parsed != null:
			return parsed
	return null


static func _parse_position(value: Variant) -> Variant:
	if value is Vector3:
		var vec3: Vector3 = value as Vector3
		if is_nan(vec3.x) or is_nan(vec3.z) or is_inf(vec3.x) or is_inf(vec3.z):
			return null
		return vec3
	if value is Vector2:
		var vec2: Vector2 = value as Vector2
		if is_nan(vec2.x) or is_nan(vec2.y) or is_inf(vec2.x) or is_inf(vec2.y):
			return null
		return Vector3(vec2.x, 0.0, vec2.y)
	if value is Array:
		var items: Array = value as Array
		if items.size() >= 2:
			var x: Variant = items[0]
			var z: Variant = items[2] if items.size() >= 3 else items[1]
			if (x is int or x is float) and (z is int or z is float):
				return Vector3(float(x), 0.0, float(z))
		return null
	if value is Dictionary:
		var map: Dictionary = value as Dictionary
		var x_value: Variant = map.get("x", null)
		var z_value: Variant = map.get("z", map.get("y", null))
		if (x_value is int or x_value is float) and (z_value is int or z_value is float):
			return Vector3(float(x_value), 0.0, float(z_value))
	return null


static func _first_float(data: Dictionary, keys: Array[String], fallback: float) -> float:
	for key: String in keys:
		var value: Variant = data.get(key, null)
		if (value is int or value is float) and not (value is bool):
			return float(value)
	return fallback


static func _int_value(value: Variant, fallback: int) -> int:
	if (value is int or value is float) and not (value is bool):
		return int(value)
	return fallback


static func _float_value(value: Variant, fallback: float) -> float:
	if (value is int or value is float) and not (value is bool):
		var numeric: float = float(value)
		return numeric if is_finite(numeric) else fallback
	return fallback
