class_name CastleAutoFireRules
extends RefCounted
## Pure, renderer-free castle and tower auto-attack defense rules.
##
## Defines defensive structure attack parameters and tower aura behavior.
## Towers and castles automatically engage enemies within their attack range.

## Tower/castle attack parameters: damage, range (meters), interval (seconds).
const TOWER_ATTACK_PROFILES: Dictionary = {
	&"building.watchtower": {
		"attack_damage": 24.0,
		"attack_range": 10.0,
		"attack_interval": 1.1,
		"description": "Light defensive tower: basic coverage",
	},
	&"building.guard_tower": {
		"attack_damage": 28.0,
		"attack_range": 11.0,
		"attack_interval": 1.0,
		"description": "Medium defensive tower: moderate firepower",
	},
	&"building.ballista_tower": {
		"attack_damage": 32.0,
		"attack_range": 11.5,
		"attack_interval": 1.2,
		"description": "Heavy defensive tower: high damage, slow reload",
	},
	&"building.grand_bastion": {
		"attack_damage": 38.0,
		"attack_range": 12.0,
		"attack_interval": 1.0,
		"description": "Superior tower: strong defensive position",
	},
	&"building.castle": {
		"attack_damage": 32.0,
		"attack_range": 11.5,
		"attack_interval": 1.0,
		"description": "Castle: offensive/defensive stronghold",
	},
	&"building.grand_castle": {
		"attack_damage": 46.0,
		"attack_range": 13.0,
		"attack_interval": 0.85,
		"description": "Grand Castle: upgraded fortress with enhanced firepower",
	},
}

## Garrison/shelter auras: radius and capacity.
const GARRISON_AURA_PROFILES: Dictionary = {
	&"building.town_center": {
		"aura_radius": 12.0,
		"capacity": 10,
		"description": "Town Center: worker shelter and production hub",
	},
	&"building.watchtower": {
		"aura_radius": 7.0,
		"capacity": 4,
		"description": "Light tower: limited shelter",
	},
	&"building.guard_tower": {
		"aura_radius": 8.0,
		"capacity": 6,
		"description": "Medium tower: moderate shelter",
	},
	&"building.ballista_tower": {
		"aura_radius": 8.0,
		"capacity": 6,
		"description": "Heavy tower: standard shelter",
	},
	&"building.grand_bastion": {
		"aura_radius": 9.0,
		"capacity": 8,
		"description": "Superior tower: large garrison capacity",
	},
}

## Vision range for defensive structures.
const VISION_RANGES: Dictionary = {
	&"building.watchtower": 15.0,
	&"building.guard_tower": 16.0,
	&"building.ballista_tower": 16.5,
	&"building.grand_bastion": 18.0,
	&"building.castle": 18.0,
	&"building.grand_castle": 20.0,
}


## Returns the attack profile (damage, range, interval) for a tower or castle.
static func get_attack_profile(building_id: StringName) -> Dictionary:
	var profile: Variant = TOWER_ATTACK_PROFILES.get(building_id, {})
	return profile as Dictionary if profile is Dictionary else {}


## Returns the base attack damage for a defensive structure.
static func get_attack_damage(building_id: StringName) -> float:
	var profile: Dictionary = get_attack_profile(building_id)
	var value: Variant = profile.get("attack_damage", 0.0)
	return float(value) if value is float or value is int else 0.0


## Returns the attack range (meters) for a defensive structure.
static func get_attack_range(building_id: StringName) -> float:
	var profile: Dictionary = get_attack_profile(building_id)
	var value: Variant = profile.get("attack_range", 0.0)
	return float(value) if value is float or value is int else 0.0


## Returns the attack interval (seconds) for a defensive structure.
static func get_attack_interval(building_id: StringName) -> float:
	var profile: Dictionary = get_attack_profile(building_id)
	var value: Variant = profile.get("attack_interval", 1.0)
	return float(value) if value is float or value is int else 1.0


## Returns true if the building has an auto-fire attack capability.
static func has_auto_attack(building_id: StringName) -> bool:
	var damage: float = get_attack_damage(building_id)
	var attack_range: float = get_attack_range(building_id)
	return damage > 0.0 and attack_range > 0.0


## Returns the garrison/shelter aura radius for a building.
static func get_garrison_aura_radius(building_id: StringName) -> float:
	var profile: Variant = GARRISON_AURA_PROFILES.get(building_id, {})
	if not (profile is Dictionary):
		return 0.0
	var value: Variant = (profile as Dictionary).get("aura_radius", 0.0)
	return float(value) if value is float or value is int else 0.0


## Returns the shelter capacity for a building.
static func get_garrison_capacity(building_id: StringName) -> int:
	var profile: Variant = GARRISON_AURA_PROFILES.get(building_id, {})
	if not (profile is Dictionary):
		return 0
	var value: Variant = (profile as Dictionary).get("capacity", 0)
	return int(value) if value is int else 0


## Returns true if the building has a garrison aura for sheltering units.
static func has_garrison_aura(building_id: StringName) -> bool:
	var radius: float = get_garrison_aura_radius(building_id)
	var capacity: int = get_garrison_capacity(building_id)
	return radius > 0.0 and capacity > 0


## Returns the vision range for a defensive structure.
static func get_vision_range(building_id: StringName) -> float:
	var value: Variant = VISION_RANGES.get(building_id, 15.0)
	return float(value) if value is float or value is int else 15.0


## Returns true if two defensive structures can share aura benefits (linked towers).
## Currently all towers can link their auras.
static func can_link_auras(building_id_a: StringName, building_id_b: StringName) -> bool:
	# Both must be defensive structures with auras
	return has_garrison_aura(building_id_a) and has_garrison_aura(building_id_b)


## Returns combined garrison capacity when two towers are within aura link range.
static func get_linked_garrison_capacity(building_id_a: StringName, building_id_b: StringName) -> int:
	if not can_link_auras(building_id_a, building_id_b):
		return 0
	var cap_a: int = get_garrison_capacity(building_id_a)
	var cap_b: int = get_garrison_capacity(building_id_b)
	return cap_a + cap_b


## Returns true if the building should trigger auto-attack against nearby enemies.
static func should_auto_attack(building_id: StringName, is_enemy_in_range: bool) -> bool:
	return has_auto_attack(building_id) and is_enemy_in_range


## Returns a human-readable description of a building's combat role.
static func get_role_description(building_id: StringName) -> String:
	var profile: Dictionary = get_attack_profile(building_id)
	var description: Variant = profile.get("description", "")
	return String(description) if description is String else ""


## Returns all buildings that have auto-attack capability.
static func get_attack_buildings() -> Array[StringName]:
	var result: Array[StringName] = []
	for building_id: StringName in TOWER_ATTACK_PROFILES.keys():
		if has_auto_attack(building_id):
			result.append(building_id)
	return result


## Returns all buildings that have garrison aura capability.
static func get_garrison_buildings() -> Array[StringName]:
	var result: Array[StringName] = []
	for building_id: StringName in GARRISON_AURA_PROFILES.keys():
		if has_garrison_aura(building_id):
			result.append(building_id)
	return result
