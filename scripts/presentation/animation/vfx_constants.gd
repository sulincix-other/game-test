class_name VfxConstants
extends RefCounted
## Shared deterministic tuning and palette for battlefield VFX modules.

const MAX_ACTIVE_EFFECTS: int = 96
const PARTICLE_SHADER_PATH: String = "res://scripts/presentation/effects/vfx_particle.gdshader"
const KIND_PROJECTILE: StringName = &"projectile"
const KIND_TOWER_SHOT: StringName = &"tower_shot"
const KIND_HIT_SPARK: StringName = &"hit_spark"
const KIND_DEATH_PUFF: StringName = &"death_puff"
const KIND_GATHER_CHIP: StringName = &"gather_chip"
const KIND_HEAL_GLOW: StringName = &"heal_glow"
const KIND_CAMPFIRE_EMBER: StringName = &"campfire_ember"

const GATHER_PERIOD: float = 0.45
const AMBIENT_PERIOD: float = 1.2
const ARROW_MIN_DURATION: float = 0.12
const ARROW_MAX_DURATION: float = 0.18
const HIT_SPARK_DURATION: float = 0.24
const DEATH_PUFF_DURATION: float = 0.4
const GATHER_CHIP_DURATION: float = 0.35
const HEAL_MOTE_DURATION: float = 1.0
const EMBER_DURATION: float = 1.1
const COOLDOWN_JUMP_EPSILON: float = 0.0001
const HEALTH_DROP_EPSILON: float = 0.0001
const TOWER_TOP_HEIGHT: float = 3.8
const TOWER_RANGE_TOLERANCE: float = 0.05

## Any damaging unit with attack range >= 4.0 m fires a visible projectile.
const RANGED_MIN_ATTACK_RANGE: float = 4.0

## Explicit projectile shooters whose role is siege/naval/cavalry/support
## instead of ranged (archers/mages are covered by role/range fallbacks).
const RANGED_UNIT_IDS: Array[StringName] = [
	&"unit.archer", &"unit.crossbowman", &"unit.skirmisher",
	&"unit.longbowman", &"unit.ballista",
	&"unit.catapult", &"unit.trebuchet", &"unit.bombard", &"unit.scorpion",
	&"unit.fire_thrower", &"unit.ballista_galley", &"unit.bombard_galleon",
	&"unit.war_galley", &"unit.fire_ship", &"unit.flagship", &"unit.scout_skiff",
	&"unit.merchant_cog", &"unit.horse_archer", &"unit.dragoon", &"unit.outrider",
	&"unit.priest",
]

## Unit id -> projectile visual profile for special artillery/firearm units.
const UNIT_PROJECTILE_PROFILES: Dictionary = {
	&"unit.bombard": &"cannonball",
	&"unit.bombard_galleon": &"cannonball",
	&"unit.catapult": &"stone",
	&"unit.trebuchet": &"stone",
	&"unit.ballista": &"bolt",
	&"unit.scorpion": &"bolt",
	&"unit.ballista_galley": &"bolt",
	&"unit.dragoon": &"bolt",
	&"unit.flagship": &"bolt",
	&"unit.fire_thrower": &"fireball",
	&"unit.fire_ship": &"fireball",
	&"unit.sandcaller": &"fireball",
	&"unit.alchemist": &"fireball",
	&"unit.battle_mage": &"magic",
	&"unit.archmage": &"magic",
	&"unit.luminarch": &"magic",
	&"unit.priest": &"magic",
}

const COLOR_ARROW: Color = Color(1.0, 0.88, 0.6, 1.0)
const COLOR_BOLT: Color = Color(0.72, 0.9, 1.0, 1.0)
const COLOR_CANNONBALL: Color = Color(0.16, 0.17, 0.19, 1.0)
const COLOR_STONE_SHOT: Color = Color(0.86, 0.82, 0.74, 1.0)
const COLOR_FIREBALL: Color = Color(1.0, 0.55, 0.18, 1.0)
const COLOR_MAGIC: Color = Color(0.62, 0.84, 1.0, 1.0)
const COLOR_SPARK: Color = Color(1.0, 0.8, 0.42, 1.0)
const COLOR_BOLT_SPARK: Color = Color(0.78, 0.93, 1.0, 1.0)
const COLOR_DUST: Color = Color(0.78, 0.73, 0.64, 1.0)
const COLOR_WOOD: Color = Color(0.72, 0.48, 0.24, 1.0)
const COLOR_STONE: Color = Color(0.68, 0.72, 0.76, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.82, 0.3, 1.0)
const COLOR_HEAL: Color = Color(0.55, 1.0, 0.68, 1.0)
const COLOR_EMBER: Color = Color(1.0, 0.55, 0.2, 1.0)
const COLOR_SMOKE: Color = Color(0.58, 0.55, 0.5, 1.0)

## Projectile profiles: mesh shape, flight palette/timing, lobbed arc height and
## spawn height above the unit origin (near the muzzle / launcher).
const PROJECTILE_PROFILES: Dictionary = {
	&"arrow": {
		"shape": &"arrow", "color": COLOR_ARROW, "impact_color": COLOR_ARROW,
		"min_duration": 0.12, "max_duration": 0.18, "speed": 0.006,
		"arc_height": 0.0, "muzzle_height": 1.0,
	},
	&"bolt": {
		"shape": &"bolt", "color": COLOR_BOLT, "impact_color": COLOR_BOLT_SPARK,
		"min_duration": 0.14, "max_duration": 0.26, "speed": 0.008,
		"arc_height": 0.08, "muzzle_height": 1.15,
	},
	&"cannonball": {
		"shape": &"cannonball", "color": COLOR_CANNONBALL, "impact_color": COLOR_SPARK,
		"min_duration": 0.26, "max_duration": 0.56, "speed": 0.022,
		"arc_height": 0.32, "muzzle_height": 1.3,
	},
	&"stone": {
		"shape": &"stone", "color": COLOR_STONE_SHOT, "impact_color": COLOR_STONE,
		"min_duration": 0.34, "max_duration": 0.72, "speed": 0.028,
		"arc_height": 0.9, "muzzle_height": 1.5,
	},
	&"fireball": {
		"shape": &"fireball", "color": COLOR_FIREBALL, "impact_color": COLOR_EMBER,
		"min_duration": 0.2, "max_duration": 0.44, "speed": 0.016,
		"arc_height": 0.24, "muzzle_height": 1.12,
	},
	&"magic": {
		"shape": &"orb", "color": COLOR_MAGIC, "impact_color": COLOR_MAGIC,
		"min_duration": 0.16, "max_duration": 0.36, "speed": 0.014,
		"arc_height": 0.0, "muzzle_height": 1.18,
	},
}


## Returns the projectile profile dictionary for [param profile], falling back
## to the arrow profile for unknown values.
static func get_projectile_profile(profile: StringName) -> Dictionary:
	if PROJECTILE_PROFILES.has(profile):
		return PROJECTILE_PROFILES[profile] as Dictionary
	return PROJECTILE_PROFILES[&"arrow"] as Dictionary


## Muzzle/launcher height above the entity origin for [param profile].
static func projectile_muzzle_height(profile: StringName) -> float:
	return float(get_projectile_profile(profile).get("muzzle_height", 1.0))
