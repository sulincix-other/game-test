class_name HeroDefinition
extends ContentResource
## Authored, immutable-during-match definition of a hero class.

const VALID_HERO_CLASSES: Array[StringName] = [&"knight", &"ranger", &"rogue", &"commander"]

@export var hero_id: StringName = &""
@export var display_name: String = ""
@export_range(1.0, 10000.0, 1.0) var max_health: float = 100.0
@export_range(0.1, 30.0, 0.1) var move_speed: float = 5.0
@export_range(0.05, 5.0, 0.05) var arrival_distance: float = 0.35
@export_range(0.0, 1000.0, 1.0) var attack_damage: float = 10.0
@export_range(0.1, 20.0, 0.1) var attack_range: float = 1.8
@export_range(0.1, 10.0, 0.05) var attack_interval: float = 1.0
## Hero archetype: knight, ranger, rogue or commander.
@export var hero_class: StringName = &"knight"
## Active/aura ability ids granted by this hero class.
@export var ability_ids: Array[StringName] = []
@export_range(1, 100, 1) var max_level: int = 10
@export_range(1, 100000, 1) var base_xp_to_level: int = 100
@export_range(1.0, 10.0, 0.01) var xp_growth_multiplier: float = 1.35
@export_range(0.0, 50.0, 0.25) var command_aura_radius: float = 6.0
@export_range(0.0, 100.0, 0.5) var command_aura_morale_bonus: float = 8.0
@export_range(1.0, 5.0, 0.01) var command_aura_damage_multiplier: float = 1.05
@export_range(0, 12, 1) var relic_slots: int = 3
@export var starting_relic_ids: Array[StringName] = []
@export var damage_type: StringName = &"slash"
@export var armor_type: StringName = &"heavy"
## Optional character model key (hero.knight/ranger/rogue/commander); empty
## falls back to [member hero_class].
@export var model_key: StringName = &""
## Vision radius in metres when this hero fights as a skirmish hero unit.
@export_range(0.0, 60.0, 0.1) var vision_range: float = 12.0
## Aimed ranged attack (hero mode). 0 damage disables the ranged attack while
## leaving the hero's melee stats untouched.
@export_range(0.0, 500.0, 0.5) var ranged_damage: float = 0.0
## Maximum horizontal travel distance of one aimed shot in metres.
@export_range(0.0, 80.0, 0.5) var ranged_range: float = 0.0
## Seconds between aimed shots (weapon cooldown).
@export_range(0.05, 10.0, 0.05) var ranged_interval: float = 1.0
## Projectile travel speed in metres per second (drives travel time and FX).
@export_range(1.0, 120.0, 0.5) var ranged_projectile_speed: float = 30.0
## Full aim-cone width in degrees used for target acquisition.
@export_range(1.0, 180.0, 0.5) var ranged_aim_cone_degrees: float = 14.0
## Combat damage type dealt by ranged shots (one of UnitDefinition.VALID_DAMAGE_TYPES).
@export var ranged_damage_type: StringName = &"pierce"
## Presentation projectile kind: arrow, bolt, dagger or javelin.
@export var ranged_projectile_kind: StringName = &"arrow"
## Gold paid at a completed Town Center to recall the fallen hero.
@export_range(0, 10000, 1) var recall_cost_gold: int = 150
## Food paid at a completed Town Center to recall the fallen hero.
@export_range(0, 10000, 1) var recall_cost_food: int = 100


func get_resource_id() -> StringName:
	return hero_id


func get_content_kind() -> StringName:
	return &"hero"


## Returns human-readable validation errors. Empty means the definition is safe to use.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(hero_id).is_empty():
		errors.append("hero_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if max_health <= 0.0:
		errors.append("max_health must be greater than zero.")
	if move_speed <= 0.0:
		errors.append("move_speed must be greater than zero.")
	if arrival_distance <= 0.0:
		errors.append("arrival_distance must be greater than zero.")
	if attack_damage <= 0.0:
		errors.append("attack_damage must be greater than zero.")
	if attack_range <= 0.0:
		errors.append("attack_range must be greater than zero.")
	if attack_interval <= 0.0:
		errors.append("attack_interval must be greater than zero.")
	if not VALID_HERO_CLASSES.has(hero_class):
		errors.append("hero_class must be one of %s." % str(VALID_HERO_CLASSES))
	if not UnitDefinition.VALID_DAMAGE_TYPES.has(damage_type):
		errors.append("damage_type must be one of %s." % str(UnitDefinition.VALID_DAMAGE_TYPES))
	if not UnitDefinition.VALID_ARMOR_TYPES.has(armor_type):
		errors.append("armor_type must be one of %s." % str(UnitDefinition.VALID_ARMOR_TYPES))
	if max_level < 1:
		errors.append("max_level must be at least 1.")
	if base_xp_to_level < 1:
		errors.append("base_xp_to_level must be at least 1.")
	if not is_finite(xp_growth_multiplier) or xp_growth_multiplier < 1.0:
		errors.append("xp_growth_multiplier must be finite and at least 1.0.")
	if not is_finite(command_aura_radius) or command_aura_radius < 0.0:
		errors.append("command_aura_radius must be finite and not negative.")
	if not is_finite(command_aura_morale_bonus) or command_aura_morale_bonus < 0.0:
		errors.append("command_aura_morale_bonus must be finite and not negative.")
	if not is_finite(command_aura_damage_multiplier) or command_aura_damage_multiplier < 1.0:
		errors.append("command_aura_damage_multiplier must be finite and at least 1.0.")
	if relic_slots < 0:
		errors.append("relic_slots must not be negative.")
	if not is_finite(vision_range) or vision_range <= 0.0:
		errors.append("vision_range must be greater than zero.")
	var model_text: String = String(model_key).strip_edges()
	if not model_text.is_empty() and not model_text.begins_with("hero."):
		errors.append("model_key must be empty or start with 'hero.'.")
	if recall_cost_gold < 0:
		errors.append("recall_cost_gold must not be negative.")
	if recall_cost_food < 0:
		errors.append("recall_cost_food must not be negative.")
	_validate_ranged_profile(errors)
	_validate_id_list("ability_ids", ability_ids, errors)
	_validate_id_list("starting_relic_ids", starting_relic_ids, errors)
	return errors


func is_valid() -> bool:
	return validate().is_empty()


func has_command_aura() -> bool:
	return command_aura_radius > 0.0


## True when the aimed ranged attack is enabled (positive ranged damage).
func has_ranged_attack() -> bool:
	return is_finite(ranged_damage) and ranged_damage > 0.0


## Town Center recall price, positive amounts only (gold first, then food).
func get_recall_cost() -> Dictionary:
	var cost: Dictionary = {}
	if recall_cost_gold > 0:
		cost["gold"] = recall_cost_gold
	if recall_cost_food > 0:
		cost["food"] = recall_cost_food
	return cost


func _validate_ranged_profile(errors: PackedStringArray) -> void:
	if not is_finite(ranged_damage) or ranged_damage < 0.0:
		errors.append("ranged_damage must be finite and not negative.")
	# The aimed attack is opt-in: the remaining profile is only required when
	# ranged_damage actually enables it, so melee-only definitions stay valid.
	if not has_ranged_attack():
		return
	if not is_finite(ranged_range) or ranged_range <= 0.0:
		errors.append("ranged_range must be greater than zero when ranged_damage is enabled.")
	if not is_finite(ranged_interval) or ranged_interval <= 0.0:
		errors.append("ranged_interval must be greater than zero when ranged_damage is enabled.")
	if not is_finite(ranged_projectile_speed) or ranged_projectile_speed <= 0.0:
		errors.append("ranged_projectile_speed must be greater than zero when ranged_damage is enabled.")
	if not is_finite(ranged_aim_cone_degrees) or ranged_aim_cone_degrees <= 0.0 or ranged_aim_cone_degrees > 180.0:
		errors.append("ranged_aim_cone_degrees must be in (0, 180] when ranged_damage is enabled.")
	if not UnitDefinition.VALID_DAMAGE_TYPES.has(ranged_damage_type):
		errors.append("ranged_damage_type must be one of %s." % str(UnitDefinition.VALID_DAMAGE_TYPES))
	if not SkirmishHeroRangedRules.VALID_PROJECTILE_KINDS.has(ranged_projectile_kind):
		errors.append(
			"ranged_projectile_kind must be one of %s." % str(SkirmishHeroRangedRules.VALID_PROJECTILE_KINDS)
		)


func _validate_id_list(label: String, ids: Array[StringName], errors: PackedStringArray) -> void:
	var seen: Dictionary = {}
	for raw_id: StringName in ids:
		if String(raw_id).strip_edges().is_empty():
			errors.append("%s must not contain empty ids." % label)
			continue
		if seen.has(raw_id):
			errors.append("%s contains duplicate id '%s'." % [label, String(raw_id)])
		seen[raw_id] = true
