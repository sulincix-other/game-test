extends "res://tests/framework/test_case.gd"
## Data + cycle tests for WeatherDefinition (seasons + weathers) and WeatherCycle.

const SEASON_IDS: Array[StringName] = [
	&"season.spring", &"season.summer", &"season.autumn", &"season.winter",
]
const WEATHER_IDS: Array[StringName] = [
	&"weather.clear", &"weather.rain", &"weather.fog", &"weather.storm", &"weather.snowfall",
]

var _events: Array[Dictionary] = []


func before_each() -> void:
	EventBus.reset()
	_events.clear()


func after_each() -> void:
	EventBus.reset()


func test_all_weather_and_season_resources_load_and_validate() -> void:
	var definitions: Array[WeatherDefinition] = WorldSimService.load_weather_definitions()
	assert_eq(definitions.size(), 9, "4 seasons + 5 weathers in data/weather")
	var seen_seasons: Array[StringName] = []
	var seen_weathers: Array[StringName] = []
	for definition: WeatherDefinition in definitions:
		assert_not_null(definition, "definition should load")
		assert_true(definition != null, "definition non-null")
		if definition == null:
			continue
		assert_eq(definition.validate().size(), 0, "%s should validate: %s" % [String(definition.weather_id), str(definition.validate())])
		assert_true(definition.is_valid(), "is_valid for %s" % String(definition.weather_id))
		assert_true(definition is ContentResource, "extends ContentResource")
		assert_true(definition is BaseResource, "extends BaseResource")
		assert_true(definition.enabled, "enabled by default")
		assert_eq(definition.get_resource_id(), definition.weather_id)
		assert_eq(definition.get_content_kind(), definition.category)
		assert_false(definition.display_name.strip_edges().is_empty())
		if definition.is_season():
			seen_seasons.append(definition.weather_id)
		else:
			seen_weathers.append(definition.weather_id)
	seen_seasons.sort()
	seen_weathers.sort()
	var expected_seasons: Array[StringName] = SEASON_IDS.duplicate()
	expected_seasons.sort()
	var expected_weathers: Array[StringName] = WEATHER_IDS.duplicate()
	expected_weathers.sort()
	assert_eq(seen_seasons, expected_seasons)
	assert_eq(seen_weathers, expected_weathers)


func test_rain_reduces_arrow_range_and_fire_damage() -> void:
	var rain: WeatherDefinition = load("res://data/weather/weather_rain.tres") as WeatherDefinition
	assert_not_null(rain)
	if rain == null:
		return
	assert_almost_eq(rain.ranged_range_multiplier, 0.85, 0.0001, "rain ranged range 0.85")
	assert_almost_eq(rain.fire_damage_multiplier, 0.75, 0.0001, "rain fire damage 0.75")
	assert_almost_eq(rain.get_modifier("ranged_range"), 0.85, 0.0001)
	assert_almost_eq(rain.get_modifier("fire_damage"), 0.75, 0.0001)
	var clear: WeatherDefinition = load("res://data/weather/weather_clear.tres") as WeatherDefinition
	assert_not_null(clear)
	if clear != null:
		for key: String in WeatherDefinition.MODIFIER_KEYS:
			assert_almost_eq(clear.get_modifier(key), 1.0, 0.0001, "clear %s default" % key)


func test_fog_cuts_vision_and_winter_raises_food_lowers_move() -> void:
	var fog: WeatherDefinition = load("res://data/weather/weather_fog.tres") as WeatherDefinition
	assert_not_null(fog)
	if fog != null:
		assert_almost_eq(fog.vision_range_multiplier, 0.6, 0.0001, "fog vision cut to 0.6")
		assert_true(fog.get_modifier("vision_range") < 1.0)
	var winter: WeatherDefinition = load("res://data/weather/season_winter.tres") as WeatherDefinition
	assert_not_null(winter)
	if winter != null:
		assert_greater(winter.food_consumption_multiplier, 1.0, "winter food consumption up")
		assert_almost_eq(winter.food_consumption_multiplier, 1.25, 0.0001)
		assert_true(winter.move_speed_multiplier < 1.0, "winter move speed down")
		assert_almost_eq(winter.move_speed_multiplier, 0.85, 0.0001)
	var summer: WeatherDefinition = load("res://data/weather/season_summer.tres") as WeatherDefinition
	assert_not_null(summer)
	if summer != null:
		for key: String in WeatherDefinition.MODIFIER_KEYS:
			assert_almost_eq(summer.get_modifier(key), 1.0, 0.0001, "summer %s default" % key)
	var snowfall: WeatherDefinition = load("res://data/weather/weather_snowfall.tres") as WeatherDefinition
	assert_not_null(snowfall)
	if snowfall != null:
		assert_true(snowfall.move_speed_multiplier < 1.0)
		assert_greater(snowfall.food_consumption_multiplier, 1.0)
	var storm: WeatherDefinition = load("res://data/weather/weather_storm.tres") as WeatherDefinition
	assert_not_null(storm)
	if storm != null:
		assert_true(storm.vision_range_multiplier < 1.0)
		assert_true(storm.ranged_range_multiplier < 1.0)
		assert_true(storm.fire_damage_multiplier < 1.0)


func test_definition_validation_rejects_bad_input() -> void:
	var definition := WeatherDefinition.new()
	assert_true(definition.validate().size() > 0, "empty definition is invalid")
	definition.weather_id = &"season.bad"
	definition.display_name = "Bad"
	definition.category = &"weather"
	assert_false(definition.is_valid(), "prefix/category mismatch rejected")
	definition.weather_id = &"weather.bad"
	definition.category = &"weather"
	assert_true(definition.is_valid(), "minimal weather is valid: %s" % str(definition.validate()))
	definition.category = &"climate"
	assert_false(definition.is_valid(), "unknown category rejected")
	definition.category = &"weather"
	definition.ranged_range_multiplier = 0.0
	assert_false(definition.is_valid(), "zero multiplier rejected")
	definition.ranged_range_multiplier = 1.0
	definition.duration_seconds = 0.0
	assert_false(definition.is_valid(), "zero duration rejected")
	definition.duration_seconds = 30.0
	definition.weight = -1.0
	assert_false(definition.is_valid(), "negative weight rejected")


func test_cycle_configures_and_combines_season_and_weather() -> void:
	var cycle: WeatherCycle = _make_cycle({"start_weather": &"weather.rain"})
	assert_true(cycle.is_configured())
	assert_eq(cycle.get_season_ids(), [&"season.spring", &"season.summer", &"season.autumn", &"season.winter"])
	assert_eq(cycle.get_season_count(), 4)
	assert_eq(cycle.get_current_season_id(), &"season.spring")
	assert_eq(cycle.get_current_weather_id(), &"weather.rain")
	assert_almost_eq(cycle.get_modifier("ranged_range"), 0.85, 0.0001)
	assert_almost_eq(cycle.get_modifier("fire_damage"), 0.75, 0.0001)
	assert_almost_eq(cycle.get_modifier("gather_rate"), 1.05 * 1.0, 0.0001, "spring gather x rain")
	assert_almost_eq(cycle.get_modifier("move_speed"), 1.0 * 0.95, 0.0001)
	cycle.set_season(&"season.winter", false)
	assert_almost_eq(cycle.get_modifier("food_consumption"), 1.25, 0.0001, "winter food x rain(1.0)")
	assert_true(cycle.get_modifier("move_speed") < 0.85, "winter x rain slows further")
	assert_false(cycle.set_season(&"season.missing"))
	assert_false(cycle.set_weather(&"weather.missing"))


func test_cycle_advances_seasons_in_order_and_wraps() -> void:
	var cycle: WeatherCycle = _make_cycle({"season_duration_seconds": 10.0, "weather_duration_seconds": 100.0})
	cycle.start()
	var seasons: Array[StringName] = [cycle.get_current_season_id()]
	for _index: int in range(4):
		cycle.advance(10.0)
		seasons.append(cycle.get_current_season_id())
	assert_eq(seasons, [&"season.spring", &"season.summer", &"season.autumn", &"season.winter", &"season.spring"])
	assert_eq(cycle.get_season_advance_count(), 4)
	cycle.advance(4.5)
	assert_eq(cycle.get_current_season_id(), &"season.spring")
	assert_almost_eq(cycle.get_season_progress(), 0.45, 0.0001)
	assert_almost_eq(cycle.get_season_remaining(), 5.5, 0.0001)


func test_cycle_weather_rolls_are_deterministic_from_seed() -> void:
	var first: WeatherCycle = _make_cycle({"seed": 4242, "weather_duration_seconds": 5.0}, &"season.summer")
	var second: WeatherCycle = _make_cycle({"seed": 4242, "weather_duration_seconds": 5.0}, &"season.summer")
	var first_sequence: Array[StringName] = [first.get_current_weather_id()]
	var second_sequence: Array[StringName] = [second.get_current_weather_id()]
	for _step: int in range(12):
		first.advance(5.0)
		second.advance(5.0)
		first_sequence.append(first.get_current_weather_id())
		second_sequence.append(second.get_current_weather_id())
	assert_eq(first_sequence, second_sequence, "same seed yields identical weather sequence")
	assert_eq(first.get_weather_roll_count(), 12)
	var seen_non_clear: bool = false
	for weather_id: StringName in first_sequence:
		if weather_id != &"weather.clear":
			seen_non_clear = true
		if first_sequence.size() > 1:
			for index: int in range(1, first_sequence.size()):
				assert_true(first_sequence[index] != first_sequence[index - 1], "no immediate repeat when >1 weathers")
	assert_true(seen_non_clear, "random rolls leave clear weather")
	var different: WeatherCycle = _make_cycle({"seed": 99, "weather_duration_seconds": 5.0}, &"season.summer")
	var diff_sequence: Array[StringName] = []
	for _step: int in range(12):
		different.advance(5.0)
		diff_sequence.append(different.get_current_weather_id())
	assert_true(diff_sequence != first_sequence.slice(1), "different seed yields a different sequence")


func test_cycle_publishes_season_and_weather_topics() -> void:
	var season_payloads: Array[Dictionary] = []
	var weather_payloads: Array[Dictionary] = []
	EventBus.subscribe(&"season_changed", func(payload: Dictionary) -> void: season_payloads.append(payload))
	EventBus.subscribe(&"weather_changed", func(payload: Dictionary) -> void: weather_payloads.append(payload))
	var cycle: WeatherCycle = _make_cycle({"season_duration_seconds": 10.0, "weather_duration_seconds": 20.0})
	cycle.start()
	assert_eq(season_payloads.size(), 1)
	assert_eq(weather_payloads.size(), 1)
	assert_eq(season_payloads[0]["season"], &"season.spring")
	assert_eq(season_payloads[0]["index"], 0)
	assert_eq(weather_payloads[0]["weather_id"], &"weather.clear")
	assert_eq(weather_payloads[0]["season"], &"season.spring")
	assert_true(weather_payloads[0].has("modifiers"))
	assert_almost_eq(float((weather_payloads[0]["modifiers"] as Dictionary)["gather_rate"]), 1.05, 0.0001)
	cycle.set_weather(&"weather.fog")
	assert_eq(weather_payloads.size(), 2)
	assert_eq(weather_payloads[1]["weather_id"], &"weather.fog")
	assert_almost_eq(float((weather_payloads[1]["modifiers"] as Dictionary)["vision_range"]), 0.6, 0.0001)
	cycle.advance(10.0)
	assert_eq(season_payloads.size(), 2)
	assert_eq(season_payloads[1]["season"], &"season.summer")
	assert_eq(season_payloads[1]["index"], 1)
	cycle.advance(10.0)
	assert_true(weather_payloads.size() >= 3, "weather boundary publishes weather_changed")


func test_cycle_ignores_invalid_input_and_large_steps_are_safe() -> void:
	var cycle: WeatherCycle = WeatherCycle.new()
	cycle.advance(5.0)
	cycle.start()
	assert_false(cycle.is_configured())
	var configured: WeatherCycle = _make_cycle({"season_duration_seconds": 10.0, "weather_duration_seconds": 5.0})
	configured.advance(0.0)
	configured.advance(-3.0)
	assert_almost_eq(configured.get_season_progress(), 0.0, 0.0001)
	configured.advance(1.0)
	assert_almost_eq(configured.get_season_progress(), 0.1, 0.0001)
	configured.advance(10.0)
	assert_true(configured.get_current_season_id() != &"")
	var snapshot: Dictionary = configured.get_state_snapshot()
	assert_eq(snapshot["season"], configured.get_current_season_id())
	assert_eq(snapshot["weather_id"], configured.get_current_weather_id())


func _make_cycle(options: Dictionary, start_season: StringName = &"season.spring") -> WeatherCycle:
	var definitions: Array[WeatherDefinition] = WorldSimService.load_weather_definitions()
	var seasons: Array[WeatherDefinition] = []
	var weathers: Array[WeatherDefinition] = []
	for definition: WeatherDefinition in definitions:
		if definition.is_season():
			seasons.append(definition)
		else:
			weathers.append(definition)
	var merged: Dictionary = options.duplicate()
	if not merged.has("start_season"):
		merged["start_season"] = start_season
	var cycle := WeatherCycle.new()
	cycle.configure(seasons, weathers, merged)
	return cycle
