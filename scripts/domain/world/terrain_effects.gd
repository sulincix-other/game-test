class_name TerrainEffects
extends RefCounted
## Pure terrain gameplay modifiers evaluated from a [MapDefinition] + X/Z.
##
## Zones and their effects:
## - `hilltop`: elevated ground grants +10% attack range and +10% damage.
## - `forest`: concealment (enemy detection radius x0.5) and light undergrowth slow (x0.9).
## - `swamp`: heavy slow (move speed x0.65). Swamps are supplied through the
##   optional context `swamp_zones` (`[{center: Vector2|Vector3, radius: float}]`)
##   because [MapDefinition] carries no swamp fields.
## - `ford`: shallow river crossing (move speed x0.8).
## - `water`: impassable fallback (move speed x0.5).
## - `open`: no modifiers.
## The optional context may also override `forest_zones` and `hilltop_threshold`.

const ZONE_OPEN: StringName = &"open"
const ZONE_HILLTOP: StringName = &"hilltop"
const ZONE_FOREST: StringName = &"forest"
const ZONE_SWAMP: StringName = &"swamp"
const ZONE_FORD: StringName = &"ford"
const ZONE_WATER: StringName = &"water"

const EFFECT_HILLTOP_RANGE: StringName = &"hilltop_range"
const EFFECT_HILLTOP_DAMAGE: StringName = &"hilltop_damage"
const EFFECT_FOREST_STEALTH: StringName = &"forest_stealth"
const EFFECT_FOREST_MOVE: StringName = &"forest_move"
const EFFECT_SWAMP_SLOW: StringName = &"swamp_slow"
const EFFECT_FORD_CROSSING: StringName = &"ford_crossing"
const EFFECT_WATER_SLOW: StringName = &"water_slow"

const HILLTOP_RANGE_MULTIPLIER: float = 1.10
const HILLTOP_DAMAGE_MULTIPLIER: float = 1.10
const HILLTOP_THRESHOLD_FACTOR: float = 0.45
const HILLTOP_THRESHOLD_MIN: float = 0.35
const HILLTOP_THRESHOLD_MAX: float = 1.2
const FOREST_STEALTH_FACTOR: float = 0.5
const FOREST_MOVE_SPEED_MULTIPLIER: float = 0.9
const FOREST_DEFAULT_RADIUS: float = 5.0
const SWAMP_MOVE_SPEED_MULTIPLIER: float = 0.65
const FORD_SPEED_MULTIPLIER: float = 0.8
const WATER_SPEED_MULTIPLIER: float = 0.5

const TAG_OPEN: StringName = &"open"
const TAG_HIGH_GROUND: StringName = &"high_ground"
const TAG_FOREST: StringName = &"forest"
const TAG_CONCEALED: StringName = &"concealed"
const TAG_SWAMP: StringName = &"swamp"
const TAG_SLOW: StringName = &"slow"
const TAG_FORD: StringName = &"ford"
const TAG_CROSSING: StringName = &"crossing"
const TAG_WATER: StringName = &"water"


## Full terrain evaluation at (x, z). See class docs for the returned keys.
static func evaluate(definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> Dictionary:
	var zone: StringName = get_zone(definition, x, z, context)
	var move_multiplier: float = 1.0
	var range_multiplier: float = 1.0
	var damage_multiplier: float = 1.0
	var vision_multiplier: float = 1.0
	var stealth_factor: float = 1.0
	var tags: Array[StringName] = []
	var effects: Array[Dictionary] = []
	match zone:
		ZONE_HILLTOP:
			range_multiplier = HILLTOP_RANGE_MULTIPLIER
			damage_multiplier = HILLTOP_DAMAGE_MULTIPLIER
			tags = [TAG_HIGH_GROUND]
			effects = [
				{"effect": EFFECT_HILLTOP_RANGE, "multiplier": HILLTOP_RANGE_MULTIPLIER},
				{"effect": EFFECT_HILLTOP_DAMAGE, "multiplier": HILLTOP_DAMAGE_MULTIPLIER},
			]
		ZONE_FOREST:
			move_multiplier = FOREST_MOVE_SPEED_MULTIPLIER
			stealth_factor = FOREST_STEALTH_FACTOR
			tags = [TAG_FOREST, TAG_CONCEALED]
			effects = [
				{"effect": EFFECT_FOREST_STEALTH, "multiplier": FOREST_STEALTH_FACTOR},
				{"effect": EFFECT_FOREST_MOVE, "multiplier": FOREST_MOVE_SPEED_MULTIPLIER},
			]
		ZONE_SWAMP:
			move_multiplier = SWAMP_MOVE_SPEED_MULTIPLIER
			tags = [TAG_SWAMP, TAG_SLOW]
			effects = [{"effect": EFFECT_SWAMP_SLOW, "multiplier": SWAMP_MOVE_SPEED_MULTIPLIER}]
		ZONE_FORD:
			move_multiplier = FORD_SPEED_MULTIPLIER
			tags = [TAG_FORD, TAG_CROSSING]
			effects = [{"effect": EFFECT_FORD_CROSSING, "multiplier": FORD_SPEED_MULTIPLIER}]
		ZONE_WATER:
			move_multiplier = WATER_SPEED_MULTIPLIER
			tags = [TAG_WATER]
			effects = [{"effect": EFFECT_WATER_SLOW, "multiplier": WATER_SPEED_MULTIPLIER}]
		_:
			tags = [TAG_OPEN]
	return {
		"zone": zone,
		"tags": tags,
		"move_speed_multiplier": move_multiplier,
		"range_multiplier": range_multiplier,
		"damage_multiplier": damage_multiplier,
		"vision_multiplier": vision_multiplier,
		"stealth_factor": stealth_factor,
		"effects": effects,
	}


static func get_zone(definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> StringName:
	if definition != null:
		if TerrainShape.is_ford(definition, x, z):
			return ZONE_FORD
		if TerrainShape.is_water(definition, x, z):
			return ZONE_WATER
	if is_swamp(definition, x, z, context):
		return ZONE_SWAMP
	if is_forest(definition, x, z, context):
		return ZONE_FOREST
	if is_hilltop(definition, x, z, context):
		return ZONE_HILLTOP
	return ZONE_OPEN


static func get_terrain_tags(definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> Array[StringName]:
	return evaluate(definition, x, z, context)["tags"] as Array[StringName]


static func get_move_speed_multiplier(definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> float:
	return float(evaluate(definition, x, z, context)["move_speed_multiplier"])


static func get_range_multiplier(definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> float:
	return float(evaluate(definition, x, z, context)["range_multiplier"])


static func get_damage_multiplier(definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> float:
	return float(evaluate(definition, x, z, context)["damage_multiplier"])


static func get_vision_multiplier(definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> float:
	return float(evaluate(definition, x, z, context)["vision_multiplier"])


## Multiplier applied to an enemy's detection/vision radius against an entity
## standing at (x, z). 0.5 in forest, 1.0 elsewhere.
static func get_stealth_factor(definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> float:
	return float(evaluate(definition, x, z, context)["stealth_factor"])


static func hilltop_threshold(definition: MapDefinition, context: Dictionary = {}) -> float:
	if context.has("hilltop_threshold"):
		return float(context.get("hilltop_threshold"))
	if definition == null:
		return HILLTOP_THRESHOLD_MIN
	return clampf(
		definition.terrain_hill_height * HILLTOP_THRESHOLD_FACTOR,
		HILLTOP_THRESHOLD_MIN,
		HILLTOP_THRESHOLD_MAX
	)


static func is_hilltop(definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> bool:
	if definition == null:
		return false
	if TerrainShape.is_water(definition, x, z) and not TerrainShape.is_ford(definition, x, z):
		return false
	var height: float = TerrainShape.height_at(definition, x, z)
	if height < hilltop_threshold(definition, context):
		return false
	# Require local prominence so the slope shoulder around a hill is not a hilltop.
	var sample: float = 1.5
	var neighbors: float = (
		TerrainShape.height_at(definition, x + sample, z)
		+ TerrainShape.height_at(definition, x - sample, z)
		+ TerrainShape.height_at(definition, x, z + sample)
		+ TerrainShape.height_at(definition, x, z - sample)
	) * 0.25
	return height >= neighbors - 0.02


static func is_forest(definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> bool:
	if context.has("forest_zones"):
		return _zones_contain(context.get("forest_zones"), x, z)
	if definition == null:
		return false
	var zones: Array[Dictionary] = []
	for index: int in range(definition.forest_centers.size()):
		var radius: float = FOREST_DEFAULT_RADIUS
		if index < definition.forest_radii.size():
			radius = definition.forest_radii[index]
		zones.append({"center": definition.forest_centers[index], "radius": radius})
	return _zones_contain(zones, x, z)


static func is_swamp(_definition: MapDefinition, x: float, z: float, context: Dictionary = {}) -> bool:
	return _zones_contain(context.get("swamp_zones"), x, z)


static func is_ford(definition: MapDefinition, x: float, z: float) -> bool:
	return definition != null and TerrainShape.is_ford(definition, x, z)


static func is_water(definition: MapDefinition, x: float, z: float) -> bool:
	return definition != null and TerrainShape.is_water(definition, x, z) and not TerrainShape.is_ford(definition, x, z)


static func get_hilltop_bonuses() -> Dictionary:
	return {
		"range_multiplier": HILLTOP_RANGE_MULTIPLIER,
		"damage_multiplier": HILLTOP_DAMAGE_MULTIPLIER,
	}


static func _zones_contain(raw_zones: Variant, x: float, z: float) -> bool:
	if not (raw_zones is Array):
		return false
	var point := Vector2(x, z)
	for entry: Variant in raw_zones as Array:
		if not (entry is Dictionary):
			continue
		var zone: Dictionary = entry as Dictionary
		var radius: float = float(zone.get("radius", 0.0))
		if radius <= 0.0:
			continue
		var center_variant: Variant = zone.get("center", null)
		var center: Vector2
		if center_variant is Vector2:
			center = center_variant as Vector2
		elif center_variant is Vector3:
			var c3: Vector3 = center_variant as Vector3
			center = Vector2(c3.x, c3.z)
		else:
			continue
		if point.distance_to(center) <= radius:
			return true
	return false
