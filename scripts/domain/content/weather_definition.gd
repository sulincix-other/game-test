class_name WeatherDefinition
extends ContentResource
## Authored definition for a season (`season.spring`) or a weather state
## (`weather.rain`). Definitions are immutable during a match; [WeatherCycle]
## composes the active season and weather multipliers.

const CATEGORY_SEASON: StringName = &"season"
const CATEGORY_WEATHER: StringName = &"weather"
const VALID_CATEGORIES: Array[StringName] = [&"season", &"weather"]
const MODIFIER_KEYS: Array[String] = [
	"move_speed", "vision_range", "ranged_range", "fire_damage", "food_consumption", "gather_rate",
]
const MULTIPLIER_MIN: float = 0.05
const MULTIPLIER_MAX: float = 5.0
const SEASON_PREFIX: String = "season."
const WEATHER_PREFIX: String = "weather."

@export var weather_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var category: StringName = &"weather"
## Order inside the seasonal cycle (0 = first season); ignored for weathers.
@export_range(0, 11, 1) var season_order: int = 0
## Lifetime of a weather state in seconds before [WeatherCycle] rolls the next.
@export_range(1.0, 600.0, 1.0) var duration_seconds: float = 45.0
## Relative chance to be rolled as the next weather (0 disables random rolls).
@export_range(0.0, 10.0, 0.05) var weight: float = 1.0
@export_range(0.05, 5.0, 0.01) var move_speed_multiplier: float = 1.0
@export_range(0.05, 5.0, 0.01) var vision_range_multiplier: float = 1.0
@export_range(0.05, 5.0, 0.01) var ranged_range_multiplier: float = 1.0
@export_range(0.05, 5.0, 0.01) var fire_damage_multiplier: float = 1.0
@export_range(0.05, 5.0, 0.01) var food_consumption_multiplier: float = 1.0
@export_range(0.05, 5.0, 0.01) var gather_rate_multiplier: float = 1.0


func get_resource_id() -> StringName:
	return weather_id


func get_content_kind() -> StringName:
	return category


func is_season() -> bool:
	return category == CATEGORY_SEASON


func is_weather() -> bool:
	return category == CATEGORY_WEATHER


## Multipliers keyed by [constant MODIFIER_KEYS] (String keys, 1.0 = default).
func get_modifiers() -> Dictionary:
	return {
		"move_speed": move_speed_multiplier,
		"vision_range": vision_range_multiplier,
		"ranged_range": ranged_range_multiplier,
		"fire_damage": fire_damage_multiplier,
		"food_consumption": food_consumption_multiplier,
		"gather_rate": gather_rate_multiplier,
	}


func get_modifier(key: String) -> float:
	return float(get_modifiers().get(key, 1.0))


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(weather_id).strip_edges().is_empty():
		errors.append("weather_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if not VALID_CATEGORIES.has(category):
		errors.append("category must be 'season' or 'weather'.")
	else:
		var prefix: String = SEASON_PREFIX if category == CATEGORY_SEASON else WEATHER_PREFIX
		if not String(weather_id).is_empty() and not String(weather_id).begins_with(prefix):
			errors.append("weather_id must start with '%s' for category '%s'." % [prefix, category])
	if season_order < 0:
		errors.append("season_order must not be negative.")
	if not is_finite(duration_seconds) or duration_seconds < 0.0:
		errors.append("duration_seconds must not be negative.")
	elif category == CATEGORY_WEATHER and duration_seconds <= 0.0:
		errors.append("weather duration_seconds must be positive.")
	if weight < 0.0 or not is_finite(weight):
		errors.append("weight must not be negative.")
	for key: String in MODIFIER_KEYS:
		var value: float = float(get_modifiers()[key])
		if not is_finite(value) or value < MULTIPLIER_MIN or value > MULTIPLIER_MAX:
			errors.append("%s multiplier must be within %.2f..%.2f." % [key, MULTIPLIER_MIN, MULTIPLIER_MAX])
	return errors
