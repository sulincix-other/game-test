class_name AbilityDefinition
extends ContentResource
## Authored, immutable-during-match definition of a combat/tactics ability.
## Abilities are data-driven: kind (active/passive/aura), targeting, area,
## cooldown, duration and tick effects (heal, damage-over-time, morale, slow,
## buffs and shield wall) are all resolved by AbilityService from these fields.

const VALID_KINDS: Array[StringName] = [&"active", &"passive", &"aura"]
const VALID_TARGET_TYPES: Array[StringName] = [&"self", &"ally", &"enemy", &"ground", &"area"]
const VALID_TARGET_FILTERS: Array[StringName] = [&"allies", &"enemies", &"self", &"all"]
const VALID_EFFECTS: Array[StringName] = [
	&"none", &"heal", &"poison", &"burn", &"slow", &"shield_wall", &"morale", &"command", &"sunder",
	&"mount", &"retinue", &"benediction", &"sandstorm", &"iron_oath", &"hawkeye_volley",
]
## Effects fully described by `effect_id` alone (hero skill toggles/musters that
## carry no numeric magnitude): they satisfy the "at least one effect" rule.
const STATE_EFFECTS: Array[StringName] = [&"mount", &"retinue"]
const DEFAULT_DAMAGE_TYPE: StringName = &"magic"

@export var ability_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
## &"active" (cast on request), &"passive" (always-on static rule) or &"aura" (ticked while active).
@export var kind: StringName = &"active"
## &"self", &"ally", &"enemy", &"ground" (point cast) or &"area".
@export var target_type: StringName = &"self"
## Who the effect lands on: &"allies", &"enemies", &"self" or &"all".
@export var target_filter: StringName = &"allies"
## Stable effect key published in `ability_effect` payloads (heal, poison, burn, slow, ...).
@export var effect_id: StringName = &"none"
@export_range(0.0, 40.0, 0.1) var radius: float = 0.0
## Optional second area (e.g. Iron Oath: ally heal radius vs enemy damage radius).
@export_range(0.0, 40.0, 0.1) var secondary_radius: float = 0.0
@export_range(0.0, 40.0, 0.1) var cast_range: float = 0.0
@export_range(0.0, 600.0, 0.1) var cooldown: float = 0.0
@export_range(0.0, 120.0, 0.1) var duration: float = 0.0
@export_range(0.0, 10.0, 0.05) var tick_interval: float = 0.0
@export var damage_type: StringName = DEFAULT_DAMAGE_TYPE
## Damage applied once per tick (DoTs / damaging auras) to affected targets.
@export_range(0.0, 1000.0, 0.5) var damage_per_tick: float = 0.0
## Extra damage applied once on cast against buildings / fortified targets.
@export_range(0.0, 5000.0, 1.0) var siege_damage: float = 0.0
## Healing applied once per tick (HoT / healing aura) or once on cast.
@export_range(0.0, 1000.0, 0.5) var heal_per_tick: float = 0.0
## Immediate morale swing applied on cast.
@export_range(-100.0, 100.0, 0.5) var morale_delta: float = 0.0
## Morale applied per tick for auras / lingering effects.
@export_range(-100.0, 100.0, 0.5) var morale_per_tick: float = 0.0
## Outgoing damage multiplier granted to affected units (1.0 = neutral).
@export_range(0.1, 5.0, 0.01) var damage_multiplier: float = 1.0
## Incoming damage multiplier applied to affected units (< 1.0 = tougher, > 1.0 = exposed).
@export_range(0.1, 5.0, 0.01) var damage_taken_multiplier: float = 1.0
## Move speed multiplier applied to affected units (< 1.0 = slow, shield wall penalty).
@export_range(0.1, 5.0, 0.01) var move_speed_multiplier: float = 1.0
## Flat attack range bonus applied to affected units.
@export_range(0.0, 20.0, 0.1) var range_bonus: float = 0.0


func get_resource_id() -> StringName:
	return ability_id


func get_content_kind() -> StringName:
	return &"ability"


func is_active() -> bool:
	return kind == &"active"


func is_passive() -> bool:
	return kind == &"passive"


func is_aura() -> bool:
	return kind == &"aura"


## True when this ability applies repeating ticks (aura or lingering timed effect).
func is_ticking() -> bool:
	return tick_interval > 0.0 and (is_aura() or duration > 0.0)


## True when the ability deals damage-over-time or damaging ticks.
func is_damaging() -> bool:
	return damage_per_tick > 0.0


## True when the ability heals over time or on cast.
func is_healing() -> bool:
	return heal_per_tick > 0.0


## True when the definition has a timed lingering effect.
func has_duration() -> bool:
	return duration > 0.0


## True when the ability alters unit stats (buff/debuff/shield wall).
func has_stat_modifiers() -> bool:
	return (
		not is_equal_approx(damage_multiplier, 1.0)
		or not is_equal_approx(damage_taken_multiplier, 1.0)
		or not is_equal_approx(move_speed_multiplier, 1.0)
		or range_bonus > 0.0
	)


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(ability_id).strip_edges().is_empty():
		errors.append("ability_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if not VALID_KINDS.has(kind):
		errors.append("kind must be one of %s." % str(VALID_KINDS))
	if not VALID_TARGET_TYPES.has(target_type):
		errors.append("target_type must be one of %s." % str(VALID_TARGET_TYPES))
	if not VALID_TARGET_FILTERS.has(target_filter):
		errors.append("target_filter must be one of %s." % str(VALID_TARGET_FILTERS))
	if not VALID_EFFECTS.has(effect_id):
		errors.append("effect_id must be one of %s." % str(VALID_EFFECTS))
	if not DamageMatrix.is_valid_damage_type(damage_type):
		errors.append("damage_type must be one of %s." % str(DamageMatrix.DAMAGE_TYPES))
	if radius < 0.0 or not is_finite(radius):
		errors.append("radius must be non-negative.")
	if secondary_radius < 0.0 or not is_finite(secondary_radius):
		errors.append("secondary_radius must be non-negative.")
	if cast_range < 0.0 or not is_finite(cast_range):
		errors.append("cast_range must be non-negative.")
	if cooldown < 0.0 or not is_finite(cooldown):
		errors.append("cooldown must be non-negative.")
	if duration < 0.0 or not is_finite(duration):
		errors.append("duration must be non-negative.")
	if tick_interval < 0.0 or not is_finite(tick_interval):
		errors.append("tick_interval must be non-negative.")
	if damage_per_tick < 0.0 or not is_finite(damage_per_tick):
		errors.append("damage_per_tick must be non-negative.")
	if siege_damage < 0.0 or not is_finite(siege_damage):
		errors.append("siege_damage must be non-negative.")
	if heal_per_tick < 0.0 or not is_finite(heal_per_tick):
		errors.append("heal_per_tick must be non-negative.")
	if damage_multiplier <= 0.0 or not is_finite(damage_multiplier):
		errors.append("damage_multiplier must be greater than zero.")
	if damage_taken_multiplier <= 0.0 or not is_finite(damage_taken_multiplier):
		errors.append("damage_taken_multiplier must be greater than zero.")
	if move_speed_multiplier <= 0.0 or not is_finite(move_speed_multiplier):
		errors.append("move_speed_multiplier must be greater than zero.")
	if range_bonus < 0.0 or not is_finite(range_bonus):
		errors.append("range_bonus must be non-negative.")
	if kind == &"active" and radius <= 0.0 and target_type != &"self":
		errors.append("area abilities need a positive radius.")
	if kind == &"aura" and radius <= 0.0:
		errors.append("aura abilities need a positive radius.")
	if kind == &"aura" and tick_interval <= 0.0:
		errors.append("aura abilities need a positive tick_interval.")
	if not _has_any_effect():
		errors.append("ability must define at least one effect.")
	return errors


func is_valid() -> bool:
	return validate().is_empty()


func _has_any_effect() -> bool:
	return (
		STATE_EFFECTS.has(effect_id)
		or heal_per_tick > 0.0
		or damage_per_tick > 0.0
		or siege_damage > 0.0
		or not is_zero_approx(morale_delta)
		or not is_zero_approx(morale_per_tick)
		or has_stat_modifiers()
	)
