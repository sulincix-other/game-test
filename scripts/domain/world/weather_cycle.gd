class_name WeatherCycle
extends RefCounted
## Deterministic season + weather cycle driven by [method advance].
##
## Seasons advance in [member WeatherDefinition.season_order] and wrap around;
## weather rolls are weighted and reproducible from the configured seed.
## Active modifiers are the product of the current season and current weather.
## Emits signals and (unless disabled) publishes `season_changed` /
## `weather_changed` on [EventBus].

signal season_changed(season_id: StringName, season_index: int)
signal weather_changed(weather_id: StringName, season_id: StringName, modifiers: Dictionary)

const DEFAULT_SEASON_DURATION: float = 120.0
const DEFAULT_CLEAR_WEATHER_ID: StringName = &"weather.clear"
const BOUNDARY_EPSILON: float = 0.000001
const MAX_STEPS_PER_ADVANCE: int = 256
const MODIFIER_KEYS: Array[String] = WeatherDefinition.MODIFIER_KEYS

var _seasons: Array[WeatherDefinition] = []
var _weathers: Array[WeatherDefinition] = []
var _season_duration: float = DEFAULT_SEASON_DURATION
var _weather_duration_override: float = 0.0
var _clear_weather_id: StringName = DEFAULT_CLEAR_WEATHER_ID
var _season_index: int = 0
var _weather: WeatherDefinition = null
var _season_elapsed: float = 0.0
var _weather_elapsed: float = 0.0
var _seed: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _publish_to_bus: bool = true
var _weather_roll_count: int = 0
var _season_advance_count: int = 0


## Accepts Dictionaries of id -> WeatherDefinition (or Arrays of definitions).
## Options: season_duration_seconds, weather_duration_seconds, seed,
## start_season, start_season_index, start_weather, clear_weather_id,
## publish_to_event_bus.
func configure(seasons: Variant, weathers: Variant, options: Dictionary = {}) -> void:
	_seasons = _collect_definitions(seasons, WeatherDefinition.CATEGORY_SEASON)
	_weathers = _collect_definitions(weathers, WeatherDefinition.CATEGORY_WEATHER)
	_seasons.sort_custom(func(a: WeatherDefinition, b: WeatherDefinition) -> bool:
		if a.season_order != b.season_order:
			return a.season_order < b.season_order
		return String(a.weather_id) < String(b.weather_id)
	)
	_weathers.sort_custom(func(a: WeatherDefinition, b: WeatherDefinition) -> bool:
		return String(a.weather_id) < String(b.weather_id)
	)
	_season_duration = maxf(float(options.get("season_duration_seconds", DEFAULT_SEASON_DURATION)), 0.01)
	_weather_duration_override = maxf(float(options.get("weather_duration_seconds", 0.0)), 0.0)
	_clear_weather_id = StringName(options.get("clear_weather_id", DEFAULT_CLEAR_WEATHER_ID))
	_publish_to_bus = bool(options.get("publish_to_event_bus", true))
	_seed = int(options.get("seed", 0))
	_rng = RandomNumberGenerator.new()
	_rng.seed = _seed
	_season_index = 0
	var start_season: StringName = StringName(options.get("start_season", &""))
	if options.has("start_season_index"):
		_season_index = clampi(int(options.get("start_season_index", 0)), 0, maxi(_seasons.size() - 1, 0))
	elif start_season != &"":
		for index: int in range(_seasons.size()):
			if _seasons[index].weather_id == start_season:
				_season_index = index
				break
	_weather = _find_weather(StringName(options.get("start_weather", _clear_weather_id)))
	if _weather == null and not _weathers.is_empty():
		_weather = _weathers[0]
	_season_elapsed = 0.0
	_weather_elapsed = 0.0
	_weather_roll_count = 0
	_season_advance_count = 0


## Emits the initial season/weather state. Call once after [method configure].
func start() -> void:
	if not is_configured():
		return
	_emit_season_changed()
	_emit_weather_changed()


func is_configured() -> bool:
	return not _seasons.is_empty() and _weathers.size() > 0 and _weather != null


## Advances timers, rolling weathers and seasons that reach their boundary.
func advance(delta: float) -> void:
	if delta <= 0.0 or not is_configured():
		return
	var remaining: float = delta
	var guard: int = 0
	while remaining > BOUNDARY_EPSILON and guard < MAX_STEPS_PER_ADVANCE:
		guard += 1
		var weather_duration: float = get_weather_duration()
		var season_left: float = maxf(_season_duration - _season_elapsed, 0.0)
		var weather_left: float = maxf(weather_duration - _weather_elapsed, 0.0)
		var step: float = minf(remaining, minf(season_left, weather_left))
		_season_elapsed += step
		_weather_elapsed += step
		remaining -= step
		if _weather_elapsed >= weather_duration - BOUNDARY_EPSILON:
			_weather_elapsed = maxf(_weather_elapsed - weather_duration, 0.0)
			_roll_next_weather()
		if _season_elapsed >= _season_duration - BOUNDARY_EPSILON:
			_season_elapsed = maxf(_season_elapsed - _season_duration, 0.0)
			_advance_season()


## Forces the current season (emits/publishes when it differs).
func set_season(season_id: StringName, reset_timer: bool = true) -> bool:
	for index: int in range(_seasons.size()):
		if _seasons[index].weather_id == season_id:
			if reset_timer:
				_season_elapsed = 0.0
			if index != _season_index or reset_timer:
				_season_index = index
				_season_advance_count += 1
				_emit_season_changed()
			return true
	return false


## Forces the current weather (emits/publishes when it differs).
func set_weather(weather_id: StringName, reset_timer: bool = true) -> bool:
	var definition: WeatherDefinition = _find_weather(weather_id)
	if definition == null:
		return false
	if definition != _weather or reset_timer:
		_weather = definition
		if reset_timer:
			_weather_elapsed = 0.0
		_weather_roll_count += 1
		_emit_weather_changed()
	return true


func set_season_duration(seconds: float) -> void:
	_season_duration = maxf(seconds, 0.01)


func set_weather_duration_override(seconds: float) -> void:
	_weather_duration_override = maxf(seconds, 0.0)


func get_season_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for definition: WeatherDefinition in _seasons:
		ids.append(definition.weather_id)
	return ids


func get_weather_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for definition: WeatherDefinition in _weathers:
		ids.append(definition.weather_id)
	return ids


func get_current_season() -> WeatherDefinition:
	if _season_index < 0 or _season_index >= _seasons.size():
		return null
	return _seasons[_season_index]


func get_current_season_id() -> StringName:
	var definition: WeatherDefinition = get_current_season()
	return definition.weather_id if definition != null else &""


func get_current_weather() -> WeatherDefinition:
	return _weather


func get_current_weather_id() -> StringName:
	return _weather.weather_id if _weather != null else &""


func get_season_index() -> int:
	return _season_index


func get_season_count() -> int:
	return _seasons.size()


func get_season_duration() -> float:
	return _season_duration


func get_weather_duration() -> float:
	if _weather_duration_override > 0.0:
		return _weather_duration_override
	if _weather == null:
		return 0.0
	return maxf(_weather.duration_seconds, 0.01)


func get_season_progress() -> float:
	return clampf(_season_elapsed / _season_duration, 0.0, 1.0)


func get_weather_progress() -> float:
	var duration: float = get_weather_duration()
	return 0.0 if duration <= 0.0 else clampf(_weather_elapsed / duration, 0.0, 1.0)


func get_season_remaining() -> float:
	return maxf(_season_duration - _season_elapsed, 0.0)


func get_weather_remaining() -> float:
	return maxf(get_weather_duration() - _weather_elapsed, 0.0)


func get_seed() -> int:
	return _seed


func get_weather_roll_count() -> int:
	return _weather_roll_count


func get_season_advance_count() -> int:
	return _season_advance_count


func get_weather_modifiers() -> Dictionary:
	if _weather == null:
		return default_modifiers()
	return _weather.get_modifiers()


func get_season_modifiers() -> Dictionary:
	var season: WeatherDefinition = get_current_season()
	if season == null:
		return default_modifiers()
	return season.get_modifiers()


## Product of the active season and weather multipliers.
func get_active_modifiers() -> Dictionary:
	return combine_modifiers(get_season_modifiers(), get_weather_modifiers())


func get_modifier(key: String, default_value: float = 1.0) -> float:
	return float(get_active_modifiers().get(key, default_value))


func get_state_snapshot() -> Dictionary:
	return {
		"season": get_current_season_id(),
		"season_index": _season_index,
		"weather_id": get_current_weather_id(),
		"season_elapsed": _season_elapsed,
		"weather_elapsed": _weather_elapsed,
		"modifiers": get_active_modifiers(),
		"weather_rolls": _weather_roll_count,
		"season_advances": _season_advance_count,
	}


## Multiplies two modifier dictionaries key-by-key (1.0 defaults).
static func combine_modifiers(first: Dictionary, second: Dictionary) -> Dictionary:
	var combined: Dictionary = {}
	for key: String in MODIFIER_KEYS:
		combined[key] = float(first.get(key, 1.0)) * float(second.get(key, 1.0))
	return combined


static func default_modifiers() -> Dictionary:
	var modifiers: Dictionary = {}
	for key: String in MODIFIER_KEYS:
		modifiers[key] = 1.0
	return modifiers


func _collect_definitions(source: Variant, category: StringName) -> Array[WeatherDefinition]:
	var collected: Array[WeatherDefinition] = []
	var values: Array = []
	if source is Dictionary:
		values = (source as Dictionary).values()
	elif source is Array:
		values = source as Array
	for entry: Variant in values:
		if entry is WeatherDefinition:
			var definition: WeatherDefinition = entry as WeatherDefinition
			if definition.category == category and not collected.has(definition):
				collected.append(definition)
	return collected


func _find_weather(weather_id: StringName) -> WeatherDefinition:
	for definition: WeatherDefinition in _weathers:
		if definition.weather_id == weather_id:
			return definition
	return null


func _roll_next_weather() -> void:
	if _weathers.is_empty():
		return
	var candidates: Array[WeatherDefinition] = []
	var total_weight: float = 0.0
	for definition: WeatherDefinition in _weathers:
		if definition.weight <= 0.0:
			continue
		if _weathers.size() > 1 and definition == _weather:
			continue
		candidates.append(definition)
		total_weight += definition.weight
	if candidates.is_empty():
		return
	var picked: WeatherDefinition = candidates[candidates.size() - 1]
	if total_weight > 0.0:
		var roll: float = _rng.randf() * total_weight
		var cumulative: float = 0.0
		for definition: WeatherDefinition in candidates:
			cumulative += definition.weight
			if roll <= cumulative:
				picked = definition
				break
	_weather = picked
	_weather_roll_count += 1
	_emit_weather_changed()


func _advance_season() -> void:
	if _seasons.is_empty():
		return
	_season_index = (_season_index + 1) % _seasons.size()
	_season_advance_count += 1
	_emit_season_changed()


func _emit_season_changed() -> void:
	var season_id: StringName = get_current_season_id()
	season_changed.emit(season_id, _season_index)
	if _publish_to_bus:
		EventBus.publish(&"season_changed", {
			"season": season_id,
			"index": _season_index,
			"season_name": get_current_season().display_name if get_current_season() != null else "",
			"modifiers": get_season_modifiers(),
		})


func _emit_weather_changed() -> void:
	var season_id: StringName = get_current_season_id()
	var modifiers: Dictionary = get_active_modifiers()
	weather_changed.emit(get_current_weather_id(), season_id, modifiers)
	if _publish_to_bus:
		EventBus.publish(&"weather_changed", {
			"weather_id": get_current_weather_id(),
			"season": season_id,
			"season_index": _season_index,
			"modifiers": modifiers,
			"weather_modifiers": get_weather_modifiers(),
			"season_modifiers": get_season_modifiers(),
		})
