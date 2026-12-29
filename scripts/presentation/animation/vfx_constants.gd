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

const RANGED_UNIT_IDS: Array[StringName] = [
	&"unit.archer", &"unit.crossbowman", &"unit.skirmisher",
	&"unit.longbowman", &"unit.ballista",
]

const COLOR_ARROW: Color = Color(1.0, 0.88, 0.6, 1.0)
const COLOR_BOLT: Color = Color(0.72, 0.9, 1.0, 1.0)
const COLOR_SPARK: Color = Color(1.0, 0.8, 0.42, 1.0)
const COLOR_BOLT_SPARK: Color = Color(0.78, 0.93, 1.0, 1.0)
const COLOR_DUST: Color = Color(0.78, 0.73, 0.64, 1.0)
const COLOR_WOOD: Color = Color(0.72, 0.48, 0.24, 1.0)
const COLOR_STONE: Color = Color(0.68, 0.72, 0.76, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.82, 0.3, 1.0)
const COLOR_HEAL: Color = Color(0.55, 1.0, 0.68, 1.0)
const COLOR_EMBER: Color = Color(1.0, 0.55, 0.2, 1.0)
const COLOR_SMOKE: Color = Color(0.58, 0.55, 0.5, 1.0)
