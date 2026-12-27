class_name WorldSimService
extends RefCounted
## Application facade for the world simulation: weather/seasons, terrain
## effects, dynamic trade routes, diplomacy and random map events.
##
## Composes [WeatherCycle], [TerrainEffects], [TradeNetwork], [DiplomacyState]
## and [MapEventScheduler]. EventBus topics published while driving this
## service: `weather_changed`, `season_changed` (by the cycle on
## start/transitions), `terrain_effect_applied` (by [method apply_entity_modifiers]),
## `trade_route_updated`, `diplomacy_changed`, `map_event_started`,
## `map_event_ended`. Each topic is published exactly once per change.

signal weather_changed(weather_id: StringName, season_id: StringName, modifiers: Dictionary)
signal season_changed(season_id: StringName, season_index: int)
signal terrain_effect_applied(entity_id: int, effect: StringName, multiplier: float, zone: StringName)
signal trade_route_updated(route_id: StringName, price_multiplier: float, goods: Array[StringName])
signal diplomacy_changed(player_id: int, other_player_id: int, state: StringName)
signal map_event_started(event_id: StringName, kind: StringName, position: Vector3, payload: Dictionary)
signal map_event_ended(event_id: StringName, kind: StringName, position: Vector3, payload: Dictionary)

const WEATHER_DIR: String = "res://data/weather"
const EVENT_DIR: String = "res://data/events"
const DATA_EXTENSION: String = ".tres"

var _weather_cycle: WeatherCycle = WeatherCycle.new()
var _trade_network: TradeNetwork = TradeNetwork.new()
var _diplomacy: DiplomacyState = DiplomacyState.new()
var _event_scheduler: MapEventScheduler = MapEventScheduler.new()
var _map_definition: MapDefinition = null
var _seed: int = 1
var _configured: bool = false


## Options: map_definition (MapDefinition), seed (int), seasons / weathers /
## events (definition arrays or dictionaries; auto-loaded from data when
## omitted), start_season, start_weather, season_duration_seconds,
## weather_duration_seconds, first_event_delay_seconds, min_event_interval_seconds,
## max_event_interval_seconds, bounds (Rect2), trade (Dictionary), auto_start (bool).
func configure(options: Dictionary = {}) -> void:
	_disconnect_domain_signals()
	_map_definition = options.get("map_definition", null) as MapDefinition
	_seed = int(options.get("seed", _map_definition.terrain_seed if _map_definition != null else 1))
	var seasons: Array[WeatherDefinition] = _resolve_weather_definitions(options.get("seasons", null), true)
	var weathers: Array[WeatherDefinition] = _resolve_weather_definitions(options.get("weathers", null), false)
	var events: Array[MapEventDefinition] = _resolve_event_definitions(options.get("events", null))
	_weather_cycle = WeatherCycle.new()
	_weather_cycle.configure(seasons, weathers, {
		"seed": int(options.get("weather_seed", _seed)),
		"season_duration_seconds": float(options.get("season_duration_seconds", WeatherCycle.DEFAULT_SEASON_DURATION)),
		"weather_duration_seconds": float(options.get("weather_duration_seconds", 0.0)),
		"start_season": StringName(options.get("start_season", &"")),
		"start_weather": StringName(options.get("start_weather", WeatherCycle.DEFAULT_CLEAR_WEATHER_ID)),
	})
	_trade_network = TradeNetwork.new()
	var trade_options: Dictionary = (options.get("trade", {}) as Dictionary).duplicate()
	if not trade_options.has("seed"):
		trade_options["seed"] = _seed
	_trade_network.configure(trade_options)
	_diplomacy = DiplomacyState.new()
	_diplomacy.configure({})
	var bounds: Rect2 = _map_definition.playable_bounds if _map_definition != null else MapEventScheduler.DEFAULT_BOUNDS
	if options.has("bounds"):
		bounds = options.get("bounds") as Rect2
	_event_scheduler = MapEventScheduler.new()
	_event_scheduler.configure(events, {
		"seed": _seed,
		"bounds": bounds,
		"first_delay_seconds": float(options.get("first_event_delay_seconds", MapEventScheduler.DEFAULT_FIRST_DELAY_SECONDS)),
		"min_interval_seconds": float(options.get("min_event_interval_seconds", MapEventScheduler.DEFAULT_MIN_INTERVAL_SECONDS)),
		"max_interval_seconds": float(options.get("max_event_interval_seconds", MapEventScheduler.DEFAULT_MAX_INTERVAL_SECONDS)),
	})
	_connect_domain_signals()
	_configured = true
	if bool(options.get("auto_start", false)):
		start()


## Publishes the initial season/weather state on [EventBus].
func start() -> void:
	if _weather_cycle.is_configured():
		_weather_cycle.start()


func is_configured() -> bool:
	return _configured


## Advances weather, map events and trade prices by [param delta] seconds.
func advance(delta: float) -> void:
	if delta <= 0.0 or not _configured:
		return
	_weather_cycle.advance(delta)
	_event_scheduler.advance(delta)
	_trade_network.advance(delta)


func get_weather_cycle() -> WeatherCycle:
	return _weather_cycle


func get_trade_network() -> TradeNetwork:
	return _trade_network


func get_diplomacy() -> DiplomacyState:
	return _diplomacy


func get_event_scheduler() -> MapEventScheduler:
	return _event_scheduler


func get_map_definition() -> MapDefinition:
	return _map_definition


func get_seed() -> int:
	return _seed


func get_current_season() -> StringName:
	return _weather_cycle.get_current_season_id()


func get_current_weather() -> StringName:
	return _weather_cycle.get_current_weather_id()


## Season x weather x active map-event multipliers (WeatherDefinition keys).
func get_active_modifiers() -> Dictionary:
	return WeatherCycle.combine_modifiers(
		_weather_cycle.get_active_modifiers(),
		_event_scheduler.get_active_effect_multipliers()
	)


func get_modifier(key: String, default_value: float = 1.0) -> float:
	return float(get_active_modifiers().get(key, default_value))


func get_vision_multiplier() -> float:
	return get_modifier("vision_range")


func get_ranged_range_multiplier() -> float:
	return get_modifier("ranged_range")


func get_fire_damage_multiplier() -> float:
	return get_modifier("fire_damage")


func get_move_speed_multiplier() -> float:
	return get_modifier("move_speed")


func get_food_consumption_multiplier() -> float:
	return get_modifier("food_consumption")


func get_gather_rate_multiplier() -> float:
	return get_modifier("gather_rate")


## Pure terrain evaluation for [param position] (see [TerrainEffects.evaluate]).
func evaluate_terrain(position: Vector3, context: Dictionary = {}) -> Dictionary:
	return TerrainEffects.evaluate(_map_definition, position.x, position.z, context)


## Evaluates terrain at [param position], publishes `terrain_effect_applied`
## for each effect and returns the evaluation (see [TerrainEffects.evaluate]).
func apply_terrain_effect(entity_id: int, position: Vector3, context: Dictionary = {}) -> Dictionary:
	var evaluation: Dictionary = evaluate_terrain(position, context)
	var zone: StringName = evaluation["zone"] as StringName
	for entry: Variant in evaluation["effects"] as Array:
		var effect_entry: Dictionary = entry as Dictionary
		var effect: StringName = effect_entry["effect"] as StringName
		var multiplier: float = float(effect_entry["multiplier"])
		terrain_effect_applied.emit(entity_id, effect, multiplier, zone)
		EventBus.publish(&"terrain_effect_applied", {
			"entity_id": entity_id,
			"effect": effect,
			"multiplier": multiplier,
			"zone": zone,
			"tags": evaluation["tags"],
			"position": position,
		})
	return evaluation


## Applies terrain + weather/event modifiers to a stat bundle. [param stats] keys:
## move_speed, attack_range, attack_damage, vision_range, damage_type (optional,
## `&"fire"` uses the fire damage multiplier). Publishes `terrain_effect_applied`
## for the entity's terrain effects and returns the adjusted values plus
## `terrain`, `modifiers` and `zone`.
func apply_entity_modifiers(entity_id: int, position: Vector3, stats: Dictionary, context: Dictionary = {}) -> Dictionary:
	var terrain: Dictionary = apply_terrain_effect(entity_id, position, context)
	var modifiers: Dictionary = get_active_modifiers()
	var damage_type: StringName = StringName(stats.get("damage_type", &""))
	var fire_multiplier: float = float(modifiers.get("fire_damage", 1.0)) if damage_type == &"fire" else 1.0
	var result: Dictionary = terrain.duplicate(true)
	result["modifiers"] = modifiers
	result["zone"] = terrain["zone"]
	result["move_speed"] = float(stats.get("move_speed", 0.0)) * float(terrain["move_speed_multiplier"]) * float(modifiers.get("move_speed", 1.0))
	result["attack_range"] = float(stats.get("attack_range", 0.0)) * float(terrain["range_multiplier"]) * float(modifiers.get("ranged_range", 1.0))
	result["attack_damage"] = float(stats.get("attack_damage", 0.0)) * float(terrain["damage_multiplier"]) * fire_multiplier
	result["vision_range"] = float(stats.get("vision_range", 0.0)) * float(terrain["vision_multiplier"]) * float(modifiers.get("vision_range", 1.0))
	result["stealth_factor"] = terrain["stealth_factor"]
	return result


func get_state_snapshot() -> Dictionary:
	return {
		"seed": _seed,
		"weather": _weather_cycle.get_state_snapshot(),
		"events": _event_scheduler.get_state_snapshot(),
		"diplomacy": _diplomacy.get_snapshot(),
		"trade_routes": _trade_network.get_route_ids(),
		"active_modifiers": get_active_modifiers(),
	}


## Loads every WeatherDefinition under `res://data/weather`.
static func load_weather_definitions() -> Array[WeatherDefinition]:
	var definitions: Array[WeatherDefinition] = []
	for path: String in _list_tres_files(WEATHER_DIR):
		var resource: Resource = load(path) as Resource
		if resource is WeatherDefinition:
			definitions.append(resource as WeatherDefinition)
	return definitions


## Loads every MapEventDefinition under `res://data/events`.
static func load_event_definitions() -> Array[MapEventDefinition]:
	var definitions: Array[MapEventDefinition] = []
	for path: String in _list_tres_files(EVENT_DIR):
		var resource: Resource = load(path) as Resource
		if resource is MapEventDefinition:
			definitions.append(resource as MapEventDefinition)
	return definitions


static func _list_tres_files(directory_path: String) -> Array[String]:
	var paths: Array[String] = []
	var directory: DirAccess = DirAccess.open(directory_path)
	if directory == null:
		return paths
	for file_name: String in directory.get_files():
		if file_name.ends_with(DATA_EXTENSION):
			paths.append(directory_path.path_join(file_name))
	paths.sort()
	return paths


func _resolve_weather_definitions(source: Variant, want_seasons: bool) -> Array[WeatherDefinition]:
	var pool: Array[WeatherDefinition] = []
	if source == null:
		pool = load_weather_definitions()
	elif source is Dictionary:
		for entry: Variant in (source as Dictionary).values():
			if entry is WeatherDefinition:
				pool.append(entry as WeatherDefinition)
	elif source is Array:
		for entry: Variant in source as Array:
			if entry is WeatherDefinition:
				pool.append(entry as WeatherDefinition)
	var filtered: Array[WeatherDefinition] = []
	for definition: WeatherDefinition in pool:
		if definition.is_season() == want_seasons:
			filtered.append(definition)
	return filtered


func _resolve_event_definitions(source: Variant) -> Array[MapEventDefinition]:
	var pool: Array[MapEventDefinition] = []
	if source == null:
		return load_event_definitions()
	if source is Dictionary:
		for entry: Variant in (source as Dictionary).values():
			if entry is MapEventDefinition:
				pool.append(entry as MapEventDefinition)
	elif source is Array:
		for entry: Variant in source as Array:
			if entry is MapEventDefinition:
				pool.append(entry as MapEventDefinition)
	return pool


func _connect_domain_signals() -> void:
	_weather_cycle.season_changed.connect(_on_season_changed)
	_weather_cycle.weather_changed.connect(_on_weather_changed)
	_trade_network.route_updated.connect(_on_route_updated)
	_diplomacy.diplomacy_changed.connect(_on_diplomacy_changed)
	_event_scheduler.map_event_started.connect(_on_map_event_started)
	_event_scheduler.map_event_ended.connect(_on_map_event_ended)


func _disconnect_domain_signals() -> void:
	if _weather_cycle.season_changed.is_connected(_on_season_changed):
		_weather_cycle.season_changed.disconnect(_on_season_changed)
	if _weather_cycle.weather_changed.is_connected(_on_weather_changed):
		_weather_cycle.weather_changed.disconnect(_on_weather_changed)
	if _trade_network.route_updated.is_connected(_on_route_updated):
		_trade_network.route_updated.disconnect(_on_route_updated)
	if _diplomacy.diplomacy_changed.is_connected(_on_diplomacy_changed):
		_diplomacy.diplomacy_changed.disconnect(_on_diplomacy_changed)
	if _event_scheduler.map_event_started.is_connected(_on_map_event_started):
		_event_scheduler.map_event_started.disconnect(_on_map_event_started)
	if _event_scheduler.map_event_ended.is_connected(_on_map_event_ended):
		_event_scheduler.map_event_ended.disconnect(_on_map_event_ended)


func _on_season_changed(season_id: StringName, season_index: int) -> void:
	season_changed.emit(season_id, season_index)


func _on_weather_changed(weather_id: StringName, season_id: StringName, _modifiers: Dictionary) -> void:
	weather_changed.emit(weather_id, season_id, get_active_modifiers())


func _on_route_updated(route_id: StringName, price_multiplier: float, goods: Array[StringName]) -> void:
	trade_route_updated.emit(route_id, price_multiplier, goods)


func _on_diplomacy_changed(player_id: int, other_player_id: int, state: StringName) -> void:
	diplomacy_changed.emit(player_id, other_player_id, state)


func _on_map_event_started(event_id: StringName, kind: StringName, position: Vector3, payload: Dictionary) -> void:
	map_event_started.emit(event_id, kind, position, payload)


func _on_map_event_ended(event_id: StringName, kind: StringName, position: Vector3, payload: Dictionary) -> void:
	map_event_ended.emit(event_id, kind, position, payload)
