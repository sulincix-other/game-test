class_name MapEventScheduler
extends RefCounted
## Deterministic seeded random map-event scheduler (bandit raids, trade
## caravans, droughts, floods, storms). One event is active at a time; after it
## expires the scheduler waits a seeded interval, honours per-event cooldowns /
## `min_start_seconds` / `repeatable`, and picks the next weighted event.
## Publishes `map_event_started` / `map_event_ended` on [EventBus].

signal map_event_started(event_id: StringName, kind: StringName, position: Vector3, payload: Dictionary)
signal map_event_ended(event_id: StringName, kind: StringName, position: Vector3, payload: Dictionary)

const DEFAULT_SEED: int = 1
const DEFAULT_FIRST_DELAY_SECONDS: float = 30.0
const DEFAULT_MIN_INTERVAL_SECONDS: float = 25.0
const DEFAULT_MAX_INTERVAL_SECONDS: float = 55.0
const DEFAULT_RETRY_DELAY_SECONDS: float = 5.0
const DEFAULT_BOUNDS: Rect2 = Rect2(-16.0, -14.0, 32.0, 28.0)
const EFFECT_TO_MODIFIER: Dictionary = {
	"move_speed_multiplier": "move_speed",
	"vision_range_multiplier": "vision_range",
	"ranged_range_multiplier": "ranged_range",
	"fire_damage_multiplier": "fire_damage",
	"food_consumption_multiplier": "food_consumption",
	"gather_rate_multiplier": "gather_rate",
}

var _definitions: Array[MapEventDefinition] = []
var _seed: int = DEFAULT_SEED
var _bounds: Rect2 = DEFAULT_BOUNDS
var _min_interval: float = DEFAULT_MIN_INTERVAL_SECONDS
var _max_interval: float = DEFAULT_MAX_INTERVAL_SECONDS
var _retry_delay: float = DEFAULT_RETRY_DELAY_SECONDS
var _publish_to_bus: bool = true
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _elapsed: float = 0.0
var _next_event_in: float = DEFAULT_FIRST_DELAY_SECONDS
var _active: Dictionary = {}
var _cooldowns: Dictionary = {}
var _completed_once: Dictionary = {}
var _started_count: int = 0
var _ended_count: int = 0


## [param definitions] is a Dictionary or Array of [MapEventDefinition].
## Options: seed, bounds (Rect2), first_delay_seconds, min_interval_seconds,
## max_interval_seconds, retry_delay_seconds, publish_to_event_bus.
func configure(definitions: Variant, options: Dictionary = {}) -> void:
	_definitions = _collect_definitions(definitions)
	_seed = int(options.get("seed", DEFAULT_SEED))
	var raw_bounds: Variant = options.get("bounds", DEFAULT_BOUNDS)
	_bounds = raw_bounds as Rect2 if raw_bounds is Rect2 else DEFAULT_BOUNDS
	if _bounds.size.x <= 0.0 or _bounds.size.y <= 0.0:
		_bounds = DEFAULT_BOUNDS
	_min_interval = maxf(float(options.get("min_interval_seconds", DEFAULT_MIN_INTERVAL_SECONDS)), 0.0)
	_max_interval = maxf(float(options.get("max_interval_seconds", DEFAULT_MAX_INTERVAL_SECONDS)), _min_interval)
	_retry_delay = maxf(float(options.get("retry_delay_seconds", DEFAULT_RETRY_DELAY_SECONDS)), 0.05)
	_publish_to_bus = bool(options.get("publish_to_event_bus", true))
	_rng = RandomNumberGenerator.new()
	_rng.seed = _seed
	_elapsed = 0.0
	_next_event_in = maxf(float(options.get("first_delay_seconds", DEFAULT_FIRST_DELAY_SECONDS)), 0.0)
	_active = {}
	_cooldowns.clear()
	_completed_once.clear()
	_started_count = 0
	_ended_count = 0


func is_configured() -> bool:
	return not _definitions.is_empty()


func get_event_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for definition: MapEventDefinition in _definitions:
		ids.append(definition.event_id)
	return ids


## Advances match time, the active event lifetime and the next-event timer.
func advance(delta: float) -> void:
	if delta <= 0.0 or not is_configured():
		return
	_elapsed += delta
	for event_id: StringName in _cooldowns.keys():
		var left: float = maxf(float(_cooldowns[event_id]) - delta, 0.0)
		if left <= 0.0:
			_cooldowns.erase(event_id)
		else:
			_cooldowns[event_id] = left
	if has_active_event():
		_active["remaining"] = float(_active["remaining"]) - delta
		if float(_active["remaining"]) <= 0.0:
			_end_active(&"expired")
		return
	_next_event_in -= delta
	if _next_event_in > 0.0:
		return
	var started: Dictionary = _try_start_event(Vector3.INF)
	if started.is_empty():
		_next_event_in = _retry_delay


## Immediately starts [param event_id] when nothing is active. Returns the
## started event snapshot ({} when unknown or another event is active).
func force_start(event_id: StringName, position_override: Vector3 = Vector3.INF) -> Dictionary:
	if has_active_event():
		return {}
	var definition: MapEventDefinition = _find_definition(event_id)
	if definition == null:
		return {}
	return _start_event(definition, position_override)


## Ends the active event early. Returns false when no event is active.
func force_end_active(reason: StringName = &"forced") -> bool:
	if not has_active_event():
		return false
	_end_active(reason)
	return true


func has_active_event() -> bool:
	return not _active.is_empty()


func get_active_event() -> Dictionary:
	return _active.duplicate(true)


func get_active_event_id() -> StringName:
	return StringName(_active.get("event_id", &""))


func get_active_kind() -> StringName:
	return StringName(_active.get("kind", &""))


func get_active_remaining() -> float:
	return maxf(float(_active.get("remaining", 0.0)), 0.0)


func get_active_elapsed() -> float:
	if _active.is_empty():
		return 0.0
	return maxf(float(_active.get("duration_seconds", 0.0)) - float(_active.get("remaining", 0.0)), 0.0)


func get_time_until_next_event() -> float:
	if has_active_event():
		return maxf(float(_active.get("remaining", 0.0)), 0.0) + _next_event_in
	return maxf(_next_event_in, 0.0)


func get_cooldown(event_id: StringName) -> float:
	return maxf(float(_cooldowns.get(event_id, 0.0)), 0.0)


func get_elapsed() -> float:
	return _elapsed


func get_seed() -> int:
	return _seed


func get_started_count() -> int:
	return _started_count


func get_ended_count() -> int:
	return _ended_count


## Multipliers from the active event's effects mapped onto WeatherDefinition
## modifier keys (only keys present in the event effects are returned).
func get_active_effect_multipliers() -> Dictionary:
	var multipliers: Dictionary = {}
	if _active.is_empty():
		return multipliers
	var effects: Dictionary = (_active.get("payload", {}) as Dictionary).get("effects", {}) as Dictionary
	for effect_key: String in EFFECT_TO_MODIFIER.keys():
		if effects.has(effect_key):
			multipliers[EFFECT_TO_MODIFIER[effect_key]] = float(effects[effect_key])
	return multipliers


func get_state_snapshot() -> Dictionary:
	var cooldowns: Dictionary = {}
	for event_id: Variant in _cooldowns.keys():
		cooldowns[String(event_id)] = float(_cooldowns[event_id])
	return {
		"elapsed": _elapsed,
		"next_event_in": _next_event_in,
		"active": get_active_event(),
		"cooldowns": cooldowns,
		"started": _started_count,
		"ended": _ended_count,
		"seed": _seed,
	}


func _collect_definitions(source: Variant) -> Array[MapEventDefinition]:
	var values: Array = []
	if source is Dictionary:
		values = (source as Dictionary).values()
	elif source is Array:
		values = source as Array
	var collected: Array[MapEventDefinition] = []
	for entry: Variant in values:
		if entry is MapEventDefinition and not collected.has(entry):
			collected.append(entry as MapEventDefinition)
	collected.sort_custom(func(a: MapEventDefinition, b: MapEventDefinition) -> bool:
		return String(a.event_id) < String(b.event_id)
	)
	return collected


func _find_definition(event_id: StringName) -> MapEventDefinition:
	for definition: MapEventDefinition in _definitions:
		if definition.event_id == event_id:
			return definition
	return null


func _try_start_event(position_override: Vector3) -> Dictionary:
	var candidates: Array[MapEventDefinition] = []
	var total_weight: float = 0.0
	for definition: MapEventDefinition in _definitions:
		if definition.weight <= 0.0:
			continue
		if _elapsed < definition.min_start_seconds:
			continue
		if _cooldowns.has(definition.event_id):
			continue
		if not definition.repeatable and _completed_once.has(definition.event_id):
			continue
		candidates.append(definition)
		total_weight += definition.weight
	if candidates.is_empty():
		return {}
	var picked: MapEventDefinition = candidates[candidates.size() - 1]
	if total_weight > 0.0:
		var roll: float = _rng.randf() * total_weight
		var cumulative: float = 0.0
		for definition: MapEventDefinition in candidates:
			cumulative += definition.weight
			if roll <= cumulative:
				picked = definition
				break
	return _start_event(picked, position_override)


func _start_event(definition: MapEventDefinition, position_override: Vector3) -> Dictionary:
	var margin: float = minf(definition.spawn_radius, minf(_bounds.size.x, _bounds.size.y) * 0.25)
	var anchor := Vector2(
		_rng.randf_range(_bounds.position.x + margin, _bounds.end.x - margin),
		_rng.randf_range(_bounds.position.y + margin, _bounds.end.y - margin)
	)
	var scatter_angle: float = _rng.randf_range(0.0, TAU)
	var scatter_distance: float = definition.spawn_radius * sqrt(_rng.randf())
	var scatter_point := Vector2(
		clampf(anchor.x + cos(scatter_angle) * scatter_distance, _bounds.position.x, _bounds.end.x),
		clampf(anchor.y + sin(scatter_angle) * scatter_distance, _bounds.position.y, _bounds.end.y)
	)
	var position: Vector3 = Vector3(scatter_point.x, 0.0, scatter_point.y)
	if position_override != Vector3.INF:
		position = position_override
		scatter_point = Vector2(position.x, position.z)
	var payload: Dictionary = {
		"effects": definition.get_effects(),
		"disaster": definition.is_disaster(),
		"anchor": anchor,
		"scatter": scatter_point,
		"spawn_radius": definition.spawn_radius,
		"description": definition.description,
		"display_name": definition.display_name,
	}
	_active = {
		"event_id": definition.event_id,
		"kind": definition.event_kind,
		"position": position,
		"payload": payload,
		"remaining": maxf(definition.duration_seconds, 0.01),
		"duration_seconds": maxf(definition.duration_seconds, 0.01),
		"definition": definition,
	}
	_started_count += 1
	map_event_started.emit(definition.event_id, definition.event_kind, position, payload)
	if _publish_to_bus:
		EventBus.publish(&"map_event_started", {
			"event_id": definition.event_id,
			"kind": definition.event_kind,
			"position": position,
			"payload": payload.duplicate(true),
			"elapsed": _elapsed,
		})
	return get_active_event()


func _end_active(reason: StringName) -> void:
	if _active.is_empty():
		return
	var definition: MapEventDefinition = _active["definition"] as MapEventDefinition
	var event_id: StringName = StringName(_active["event_id"])
	var kind: StringName = StringName(_active["kind"])
	var position: Vector3 = _active["position"] as Vector3
	var payload: Dictionary = (_active["payload"] as Dictionary).duplicate(true)
	_active = {}
	_ended_count += 1
	if definition != null:
		if definition.cooldown_seconds > 0.0:
			_cooldowns[event_id] = definition.cooldown_seconds
		_completed_once[event_id] = true
	_next_event_in = _rng.randf_range(_min_interval, _max_interval)
	map_event_ended.emit(event_id, kind, position, payload)
	if _publish_to_bus:
		EventBus.publish(&"map_event_ended", {
			"event_id": event_id,
			"kind": kind,
			"position": position,
			"payload": payload,
			"elapsed": _elapsed,
			"reason": reason,
		})
