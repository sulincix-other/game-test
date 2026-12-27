extends "res://tests/framework/test_case.gd"
## Unit tests for AbilityDefinition and the authored data/abilities/*.tres set.

const ABILITY_DIR: String = "res://data/abilities"
const EXPECTED_IDS: Array[StringName] = [
	&"ability.healing_aura",
	&"ability.rally_cry",
	&"ability.poison_cloud",
	&"ability.incendiary_volley",
	&"ability.frost_field",
	&"ability.shield_wall",
	&"ability.campfire_warmth", &"ability.command_aura",
	&"ability.siege_sunder",
	&"ability.warhorse", &"ability.mend_allies", &"ability.call_retinue",
	&"ability.dawn_benediction", &"ability.sandstorm", &"ability.iron_oath",
	&"ability.hawkeye_volley",
]


func _load_ability(file_name: String) -> AbilityDefinition:
	return load("%s/%s.tres" % [ABILITY_DIR, file_name]) as AbilityDefinition


func test_authored_abilities_load_and_validate() -> void:
	var directory: DirAccess = DirAccess.open(ABILITY_DIR)
	assert_not_null(directory, "data/abilities must exist")
	if directory == null:
		return
	var found: Array[StringName] = []
	for file_name: String in directory.get_files():
		if not file_name.ends_with(".tres"):
			continue
		var def: AbilityDefinition = load("%s/%s" % [ABILITY_DIR, file_name]) as AbilityDefinition
		assert_not_null(def, "%s must load as AbilityDefinition" % file_name)
		if def == null:
			continue
		assert_eq(def.validate(), PackedStringArray(), "%s must validate: %s" % [file_name, str(def.validate())])
		assert_true(def.is_valid())
		assert_true(def.enabled)
		assert_true(def is ContentResource, "AbilityDefinition extends ContentResource")
		assert_true(def is BaseResource)
		assert_eq(def.get_content_kind(), &"ability")
		assert_eq(def.get_resource_id(), def.ability_id)
		assert_false(def.get_display_name().strip_edges().is_empty())
		assert_false(def.get_description().strip_edges().is_empty())
		found.append(def.ability_id)
	found.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var expected_sorted: Array[StringName] = EXPECTED_IDS.duplicate()
	expected_sorted.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	assert_eq(found, expected_sorted)


func test_healing_aura_and_command_aura_are_ticking_auras() -> void:
	var healing: AbilityDefinition = _load_ability("healing_aura")
	assert_not_null(healing)
	if healing == null:
		return
	assert_eq(healing.ability_id, &"ability.healing_aura")
	assert_true(healing.is_aura())
	assert_true(healing.is_ticking())
	assert_true(healing.is_healing())
	assert_false(healing.is_damaging())
	assert_eq(healing.target_filter, &"allies")
	assert_eq(healing.effect_id, &"heal")
	assert_almost_eq(healing.radius, 5.0)
	assert_almost_eq(healing.tick_interval, 1.0)
	assert_almost_eq(healing.heal_per_tick, 4.0)
	assert_almost_eq(healing.cooldown, 0.0)
	assert_true(healing.has_tag(&"heal"))
	assert_true(healing.has_tag(&"aura"))

	var command: AbilityDefinition = _load_ability("command_aura")
	assert_not_null(command)
	if command == null:
		return
	assert_eq(command.ability_id, &"ability.command_aura")
	assert_true(command.is_aura())
	assert_true(command.has_stat_modifiers())
	assert_almost_eq(command.radius, 6.0)
	assert_almost_eq(command.tick_interval, 0.5)
	assert_almost_eq(command.morale_per_tick, 2.0)
	assert_almost_eq(command.damage_multiplier, 1.05)
	assert_true(command.has_tag(&"command"))


func test_active_abilities_have_expected_effects() -> void:
	var rally: AbilityDefinition = _load_ability("rally_cry")
	assert_not_null(rally)
	if rally != null:
		assert_true(rally.is_active())
		assert_eq(rally.effect_id, &"morale")
		assert_eq(rally.target_filter, &"allies")
		assert_almost_eq(rally.radius, 6.0)
		assert_almost_eq(rally.cooldown, 18.0)
		assert_almost_eq(rally.duration, 6.0)
		assert_almost_eq(rally.morale_delta, 25.0)
		assert_almost_eq(rally.damage_multiplier, 1.1)
		assert_false(rally.is_ticking())
		assert_true(rally.has_stat_modifiers())

	var poison: AbilityDefinition = _load_ability("poison_cloud")
	assert_not_null(poison)
	if poison != null:
		assert_eq(poison.effect_id, &"poison")
		assert_eq(poison.target_filter, &"enemies")
		assert_eq(poison.target_type, &"ground")
		assert_eq(poison.damage_type, &"magic")
		assert_almost_eq(poison.radius, 3.5)
		assert_almost_eq(poison.cast_range, 7.0)
		assert_almost_eq(poison.cooldown, 14.0)
		assert_almost_eq(poison.duration, 5.0)
		assert_almost_eq(poison.tick_interval, 1.0)
		assert_almost_eq(poison.damage_per_tick, 5.0)
		assert_almost_eq(poison.move_speed_multiplier, 0.9)
		assert_true(poison.is_ticking())
		assert_true(poison.is_damaging())

	var fire: AbilityDefinition = _load_ability("incendiary_volley")
	assert_not_null(fire)
	if fire != null:
		assert_eq(fire.effect_id, &"burn")
		assert_eq(fire.damage_type, &"fire")
		assert_almost_eq(fire.radius, 3.0)
		assert_almost_eq(fire.cast_range, 9.0)
		assert_almost_eq(fire.cooldown, 16.0)
		assert_almost_eq(fire.duration, 4.0)
		assert_almost_eq(fire.damage_per_tick, 6.0)
		assert_true(fire.has_tag(&"fire"))

	var frost: AbilityDefinition = _load_ability("frost_field")
	assert_not_null(frost)
	if frost != null:
		assert_eq(frost.effect_id, &"slow")
		assert_almost_eq(frost.move_speed_multiplier, 0.6)
		assert_almost_eq(frost.damage_per_tick, 2.0)
		assert_almost_eq(frost.duration, 5.0)
		assert_almost_eq(frost.cast_range, 7.5)
		assert_true(frost.has_tag(&"slow"))

	var shield: AbilityDefinition = _load_ability("shield_wall")
	assert_not_null(shield)
	if shield != null:
		assert_eq(shield.effect_id, &"shield_wall")
		assert_eq(shield.target_filter, &"allies")
		assert_almost_eq(shield.damage_taken_multiplier, 0.6)
		assert_almost_eq(shield.move_speed_multiplier, 0.5)
		assert_almost_eq(shield.damage_multiplier, 0.9)
		assert_almost_eq(shield.duration, 6.0)
		assert_almost_eq(shield.cooldown, 20.0)
		assert_almost_eq(shield.radius, 4.0)
		assert_true(shield.has_stat_modifiers())

	var sunder: AbilityDefinition = _load_ability("siege_sunder")
	assert_not_null(sunder)
	if sunder != null:
		assert_eq(sunder.effect_id, &"sunder")
		assert_eq(sunder.damage_type, &"siege")
		assert_almost_eq(sunder.siege_damage, 30.0)
		assert_almost_eq(sunder.damage_per_tick, 8.0)
		assert_almost_eq(sunder.damage_taken_multiplier, 1.2)
		assert_almost_eq(sunder.cooldown, 22.0)
		assert_almost_eq(sunder.cast_range, 6.0)
		assert_true(sunder.has_tag(&"siege"))


func test_ability_validation_rejects_invalid_definitions() -> void:
	var base: AbilityDefinition = _load_ability("poison_cloud")
	assert_not_null(base)
	if base == null:
		return
	var cases: Array[Dictionary] = [
		{"ability_id": &""},
		{"display_name": "  "},
		{"kind": &"toggle"},
		{"target_type": &"point"},
		{"target_filter": &"neutrals"},
		{"effect_id": &"explode"},
		{"damage_type": &"poison"},
		{"radius": -1.0},
		{"cast_range": -1.0},
		{"cooldown": -2.0},
		{"duration": -1.0},
		{"tick_interval": -0.5},
		{"damage_per_tick": -1.0},
		{"heal_per_tick": -1.0},
		{"siege_damage": -1.0},
		{"damage_multiplier": 0.0},
		{"damage_taken_multiplier": -1.0},
		{"move_speed_multiplier": 0.0},
		{"range_bonus": -1.0},
		{"radius": 0.0},
		{"damage_per_tick": 0.0, "move_speed_multiplier": 1.0, "morale_per_tick": 0.0, "morale_delta": 0.0},
	]
	for patch: Dictionary in cases:
		var def: AbilityDefinition = base.duplicate(true) as AbilityDefinition
		for key: Variant in patch.keys():
			def.set(String(key), patch[key])
		assert_false(def.is_valid(), "patch %s must be rejected: %s" % [str(patch), str(def.validate())])

	var aura: AbilityDefinition = _load_ability("healing_aura")
	if aura != null:
		var no_tick: AbilityDefinition = aura.duplicate(true) as AbilityDefinition
		no_tick.tick_interval = 0.0
		assert_false(no_tick.is_valid(), "auras need a positive tick_interval")
		var small_aura: AbilityDefinition = aura.duplicate(true) as AbilityDefinition
		small_aura.radius = 0.0
		assert_false(small_aura.is_valid(), "auras need a positive radius")

	var active_self: AbilityDefinition = AbilityDefinition.new()
	active_self.ability_id = &"ability.test"
	active_self.display_name = "Test"
	active_self.kind = &"active"
	active_self.target_type = &"self"
	active_self.target_filter = &"self"
	active_self.effect_id = &"heal"
	active_self.heal_per_tick = 10.0
	active_self.tick_interval = 0.0
	active_self.radius = 0.0
	assert_true(active_self.is_valid(), "self-target instant heals need no radius: %s" % str(active_self.validate()))


func test_hero_skill_abilities_are_seeded_for_hero_skill_service() -> void:
	var warhorse: AbilityDefinition = _load_ability("warhorse")
	assert_not_null(warhorse)
	if warhorse != null:
		assert_eq(warhorse.effect_id, &"mount")
		assert_true(AbilityDefinition.STATE_EFFECTS.has(warhorse.effect_id))
		assert_almost_eq(warhorse.move_speed_multiplier, 1.45)
		assert_almost_eq(warhorse.cooldown, 2.0)
		assert_almost_eq(warhorse.radius, 0.0)
		assert_eq(warhorse.target_type, &"self")
		assert_true(warhorse.has_stat_modifiers())
	var mend: AbilityDefinition = _load_ability("mend_allies")
	if mend != null:
		assert_eq(mend.effect_id, &"heal")
		assert_eq(mend.target_filter, &"allies")
		assert_almost_eq(mend.radius, 6.0)
		assert_almost_eq(mend.heal_per_tick, 35.0)
		assert_almost_eq(mend.cooldown, 18.0)
		assert_false(mend.is_ticking())
	var retinue: AbilityDefinition = _load_ability("call_retinue")
	if retinue != null:
		assert_eq(retinue.effect_id, &"retinue")
		assert_true(AbilityDefinition.STATE_EFFECTS.has(retinue.effect_id))
		assert_almost_eq(retinue.radius, 10.0)
		assert_almost_eq(retinue.cooldown, 12.0)
		assert_true(retinue.is_valid(), "state effects satisfy the at-least-one-effect rule")
	var benediction: AbilityDefinition = _load_ability("dawn_benediction")
	if benediction != null:
		assert_eq(benediction.effect_id, &"benediction")
		assert_almost_eq(benediction.radius, 8.0)
		assert_almost_eq(benediction.heal_per_tick, 70.0)
		assert_almost_eq(benediction.cooldown, 30.0)
	var sandstorm: AbilityDefinition = _load_ability("sandstorm")
	if sandstorm != null:
		assert_eq(sandstorm.effect_id, &"sandstorm")
		assert_eq(sandstorm.damage_type, &"pierce")
		assert_almost_eq(sandstorm.radius, 6.0)
		assert_almost_eq(sandstorm.damage_per_tick, 40.0)
		assert_almost_eq(sandstorm.cooldown, 25.0)
	var oath: AbilityDefinition = _load_ability("iron_oath")
	if oath != null:
		assert_eq(oath.effect_id, &"iron_oath")
		assert_almost_eq(oath.radius, 6.0)
		assert_almost_eq(oath.secondary_radius, 5.0)
		assert_almost_eq(oath.heal_per_tick, 35.0)
		assert_almost_eq(oath.damage_per_tick, 25.0)
		assert_almost_eq(oath.cooldown, 28.0)
	var volley: AbilityDefinition = _load_ability("hawkeye_volley")
	if volley != null:
		assert_eq(volley.effect_id, &"hawkeye_volley")
		assert_eq(volley.target_type, &"ground")
		assert_almost_eq(volley.cast_range, 14.0)
		assert_almost_eq(volley.radius, 3.5)
		assert_almost_eq(volley.damage_per_tick, 50.0)
		assert_almost_eq(volley.cooldown, 22.0)
	var bad_secondary: AbilityDefinition = warhorse.duplicate(true) as AbilityDefinition if warhorse != null else AbilityDefinition.new()
	bad_secondary.secondary_radius = -1.0
	assert_false(bad_secondary.is_valid(), "negative secondary_radius is rejected")
	var state_only: AbilityDefinition = AbilityDefinition.new()
	state_only.ability_id = &"ability.state_fixture"
	state_only.display_name = "State Fixture"
	state_only.effect_id = &"retinue"
	assert_true(state_only.is_valid(), "retinue effect needs no numeric magnitude")
	state_only.effect_id = &"none"
	assert_false(state_only.is_valid(), "none effect still needs a magnitude")


func test_defaults_and_helpers() -> void:
	var def := AbilityDefinition.new()
	assert_eq(def.ability_id, &"")
	assert_eq(def.kind, &"active")
	assert_eq(def.damage_type, &"magic")
	assert_eq(def.effect_id, &"none")
	assert_eq(def.damage_multiplier, 1.0)
	assert_eq(def.damage_taken_multiplier, 1.0)
	assert_eq(def.move_speed_multiplier, 1.0)
	assert_false(def.is_valid())
	def.ability_id = &"ability.fixture"
	def.display_name = "Fixture"
	def.kind = &"passive"
	def.target_type = &"self"
	def.target_filter = &"self"
	def.damage_multiplier = 1.2
	assert_true(def.is_valid())
	assert_true(def.is_passive())
	assert_false(def.is_active())
	assert_true(def.has_stat_modifiers())
	assert_eq(def.get_resource_id(), &"ability.fixture")
	assert_eq(def.get_content_kind(), &"ability")
	def.kind = &"aura"
	def.radius = 4.0
	def.tick_interval = 1.0
	def.morale_per_tick = 1.0
	assert_true(def.is_valid())
	assert_true(def.is_aura())
	assert_true(def.is_ticking())
	def.duration = 3.0
	assert_true(def.has_duration())
