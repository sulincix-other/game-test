class_name AmbienceContextRules
extends RefCounted
## Context-aware ambience selection rules for Wars of Zurna.
##
## Provides structured logic for selecting ambience beds based on:
## - Current biome/map archetype
## - Time-of-day (day, twilight, night simulation)
## - Weather state (clear, rain, storm)
## - Settlement activity level (quiet, moderate, intense)
##
## Data-driven and deterministic for consistency across network multiplayer.

## Biome archetype -> primary ambience bed mapping.
const BIOME_AMBIENCE: Dictionary = {
	# Base archetypes map to primary beds; can be overridden by time/weather
	&"mainland": &"wind_birds",      # Open terrain, grasslands
	&"island": &"water",             # Coastal/ocean context
	&"highlands": &"wind_birds",     # Mountain wind (future: mountain variant)
	&"marshlands": &"water",         # Wetland/swamp water sounds
	&"badlands": &"wind_birds",      # Desert wind (future: desert variant)
	&"oasis": &"water",              # Water-focused
	&"ponds": &"water",              # Inland lakes/ponds
	&"riverlands": &"water",         # River/stream ambience
	&"sea": &"water",                # Ocean environment
	&"twin_lakes": &"water",         # Lake-focused
	&"test_valley": &"wind_birds",   # Default test environment
}

## Time-of-day modifier (future expansion for day/night simulation).
const TIME_MODIFIERS: Dictionary = {
	# 0 = night, 1 = day, 0.5 = twilight/dawn
	# Used to crossfade ambience intensity or select night-specific beds
	&"night_intensity": 0.6,         # Reduce ambience volume at night
	&"day_intensity": 1.0,           # Full ambience during day
	&"twilight_intensity": 0.8,      # Transition level
}

## Weather-based ambience layer (future expansion).
const WEATHER_AMBIENCE: Dictionary = {
	&"clear": &"",                   # No weather bed, use biome primary
	&"rain": &"rain_ambience",       # Future: rain bed
	&"storm": &"thunder_ambience",   # Future: storm bed
	&"snow": &"wind_birds",          # Reuse wind for snow chill
}

## Settlement activity level affects ambience intensity and campfire presence.
const SETTLEMENT_ACTIVITY: Dictionary = {
	&"quiet": {
		&"campfire_enabled": false,
		&"ambience_volume": -6.0,    # dB relative to base
	},
	&"moderate": {
		&"campfire_enabled": true,
		&"ambience_volume": 0.0,     # Base level
	},
	&"intense": {
		&"campfire_enabled": true,
		&"ambience_volume": 3.0,     # Boost during activity
	},
}

## Get the primary ambience bed for a biome.
static func get_biome_ambience(biome_id: StringName) -> StringName:
	return BIOME_AMBIENCE.get(biome_id, &"wind_birds")

## Get the full ambience context for a match state.
static func resolve_ambience_context(
	biome_id: StringName,
	has_weather: bool = false,
	weather_id: StringName = &"clear",
	activity_level: StringName = &"moderate"
) -> Dictionary:
	var primary_bed: StringName = get_biome_ambience(biome_id)
	var weather_bed: StringName = WEATHER_AMBIENCE.get(weather_id, &"")
	var activity_config: Dictionary = SETTLEMENT_ACTIVITY.get(activity_level, {})

	return {
		&"primary_bed": primary_bed,
		&"weather_bed": weather_bed,
		&"activity_level": activity_level,
		&"campfire_enabled": activity_config.get(&"campfire_enabled", false),
		&"volume_offset_db": activity_config.get(&"ambience_volume", 0.0),
		&"has_weather": has_weather,
	}

## Get a human-readable ambience description for diagnostics/logging.
static func describe_context(context: Dictionary) -> String:
	var parts: PackedStringArray = []
	parts.append("Primary: %s" % [context.get(&"primary_bed", &"<none>")])
	if context.get(&"weather_bed", &""):
		parts.append("Weather: %s" % [context.get(&"weather_bed")])
	parts.append("Activity: %s" % [context.get(&"activity_level", &"<none>")])
	if context.get(&"campfire_enabled", false):
		parts.append("Campfire: ON")
	var vol: float = context.get(&"volume_offset_db", 0.0)
	if vol != 0.0:
		parts.append("Volume offset: %+.1f dB" % [vol])
	return " | ".join(parts)

## Validate that a context dictionary is complete and valid.
static func is_valid_context(context: Dictionary) -> bool:
	if context == null or context.is_empty():
		return false
	var required_keys: Array[StringName] = [&"primary_bed", &"activity_level"]
	for key: StringName in required_keys:
		if not context.has(key):
			return false
	return true
