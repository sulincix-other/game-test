extends "res://tests/framework/test_case.gd"
## Integration tests for AbilityService: auras, active buffs/debuffs, DoTs,
## shield wall, siege sunder, cooldowns and EventBus topics.

const ABILITY_IDS: Array[StringName] = [
	&"ability.healing_aura", &"ability.rally_cry", &"ability.poison_cloud", &"ability.incendiary_volley",
	&"ability.frost_field", &"ability.shield_wall", &"ability.command_aura", &"ability.siege_sunder",
]

var _service: AbilityService = null
var _records: Array = []
var _events: Array[Dictionary] = []
var _handler_payloads: Array[Dictionary] = []


func before_each() -> void:
	EventBus.reset()
	_events.clear()
	_handler_payloads.clear()
	_service = AbilityService.new()
	var definitions: Dictionary = {}
	for ability_id: StringName in ABILITY_IDS:
		var def: AbilityDefinition = load("res://data/abilities/%s.tres" % String(ability_id).trim_prefix("ability.")) as AbilityDefinition
		assert_not_null(def, "ability %s must load" % ability_id)
		definitions[ability_id] = def
	_service.configure(definitions)
	_records = [
		_make_record(1, 1, Vector3.ZERO, 100.0, 120.0, &"light", 70.0),
		_make_record(2, 1, Vector3(2.0, 0.0, 0.0), 50.0, 100.0, &"medium", 70.0),
		_make_record(3, 1, Vector3(20.0, 0.0, 0.0), 100.0, 100.0, &"light", 70.0),
		_make_record(4, 2, Vector3(3.0, 0.0, 0.0), 80.0, 80.0, &"heavy", 70.0),
		_make_record(5, 2, Vector3(25.0, 0.0, 0.0), 60.0, 60.0, &"light", 70.0),
		_make_record(6, 2, Vector3(4.0, 0.0, 0.0), 480.0, 480.0, &"fortified", 70.0, true),
	]
	_service.set_target_provider(Callable(self, "_provide_targets"))
	for topic: StringName in [&"ability_cast", &"ability_effect", &"combat_hit", &"morale_changed", &"unit_routed", &"unit_died"]:
		var bound_topic: StringName = topic
		EventBus.subscribe(bound_topic, func(payload: Dictionary) -> void:
			_events.append({"topic": bound_topic, "payload": payload.duplicate(true)})
		)


func after_each() -> void:
	EventBus.reset()
	_events.clear()
	_handler_payloads.clear()
	_service = null
	_records.clear()


func _make_record(
	unit_id: int, player_id: int, position: Vector3, health: float, max_health: float,
	armor_type: StringName, morale: float, is_building: bool = false
) -> Dictionary:
	return {
		"unit_id": unit_id,
		"player_id": player_id,
		"position": position,
		"health": health,
		"max_health": max_health,
		"alive": true,
		"armor_type": armor_type,
		"morale": morale,
		"is_building": is_building,
		"tags": [],
	}


func _provide_targets() -> Array:
	return _records


func _rec(unit_id: int) -> Dictionary:
	for record: Dictionary in _records:
		if int(record.get("unit_id", 0)) == unit_id:
			return record
	return {}


func _events_of(topic: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: Dictionary in _events:
		if StringName(event.get("topic", &"")) == topic:
			result.append(event.get("payload", {}) as Dictionary)
	return result


func test_configure_and_can_cast_rejections() -> void:
	assert_eq(_service.get_definition_count(), 8)
	assert_eq(_service.get_ability_ids().size(), 8)
	assert_not_null(_service.get_definition(&"ability.rally_cry"))
	assert_null(_service.get_definition(&"ability.missing"))
	var unknown: Dictionary = _service.cast_ability(1, 1, &"ability.missing")
	assert_false(bool(unknown["ok"]))
	assert_eq(unknown["reason"], &"unknown_ability")
	var passive := AbilityDefinition.new()
	passive.ability_id = &"ability.passive_test"
	passive.display_name = "Passive"
	passive.kind = &"passive"
	passive.effect_id = &"heal"
	passive.target_type = &"self"
	passive.target_filter = &"self"
	passive.heal_per_tick = 1.0
	var defs: Dictionary = {passive.ability_id: passive}
	_service.configure(defs)
	assert_eq(_service.get_definition_count(), 1)
	var not_active: Dictionary = _service.cast_ability(1, 1, &"ability.passive_test")
	assert_false(bool(not_active["ok"]))
	assert_eq(not_active["reason"], &"not_active")
	passive.enabled = false
	passive.kind = &"active"
	assert_eq(_service.can_cast(1, &"ability.passive_test")["reason"], &"disabled")


func test_healing_aura_ticks_heals_allies_in_radius() -> void:
	var cast: Dictionary = _service.cast_ability(1, 1, &"ability.healing_aura")
	assert_true(bool(cast["ok"]))
	assert_eq(cast["kind"], &"aura")
	assert_eq(cast["position"], Vector3.ZERO)
	var casts: Array[Dictionary] = _events_of(&"ability_cast")
	assert_eq(casts.size(), 1)
	assert_eq(int(casts[0]["caster_id"]), 1)
	assert_eq(casts[0]["ability_id"], &"ability.healing_aura")
	assert_eq(int(casts[0]["target_id"]), 0)
	assert_eq(casts[0]["position"], Vector3.ZERO)
	assert_eq(casts[0]["kind"], &"aura")
	assert_eq(_service.get_active_auras().size(), 1)
	var refreshed: Dictionary = _service.cast_ability(1, 1, &"ability.healing_aura")
	assert_true(bool(refreshed["ok"]))
	assert_eq(_service.get_active_auras().size(), 1, "re-casting an aura refreshes instead of duplicating")
	assert_eq(_events_of(&"ability_cast").size(), 1)

	_service.advance(0.5)
	assert_almost_eq(float(_rec(1)["health"]), 100.0, 0.0001, "no tick before the 1.0s interval")
	_service.advance(0.5)
	assert_almost_eq(float(_rec(1)["health"]), 104.0, 0.0001, "caster is healed too")
	assert_almost_eq(float(_rec(2)["health"]), 54.0, 0.0001, "wounded ally in radius is healed")
	assert_almost_eq(float(_rec(3)["health"]), 100.0, 0.0001, "far ally is out of radius")
	assert_almost_eq(float(_rec(4)["health"]), 80.0, 0.0001, "enemies are never healed")
	var effects: Array[Dictionary] = _events_of(&"ability_effect")
	assert_eq(effects.size(), 2, "one heal effect per affected ally")
	for payload: Dictionary in effects:
		assert_eq(payload["ability_id"], &"ability.healing_aura")
		assert_eq(payload["effect"], &"heal")
		assert_almost_eq(float(payload["amount"]), 4.0)
	assert_eq(_service.get_total_effects_applied(), 2)
	_service.advance(1.0)
	assert_almost_eq(float(_rec(1)["health"]), 108.0, 0.0001)
	assert_almost_eq(float(_rec(2)["health"]), 58.0, 0.0001)
	(_rec(2) as Dictionary)["position"] = Vector3(30.0, 0.0, 0.0)
	_service.advance(1.0)
	assert_almost_eq(float(_rec(2)["health"]), 58.0, 0.0001, "leaving the aura stops healing")
	assert_almost_eq(float(_rec(1)["health"]), 112.0, 0.0001)
	assert_true(_service.deactivate_aura(1, &"ability.healing_aura"))
	assert_eq(_service.get_active_auras().size(), 0)
	_service.advance(2.0)
	assert_almost_eq(float(_rec(1)["health"]), 112.0, 0.0001, "deactivated aura no longer heals")


func test_command_aura_ticks_morale_and_damage_buff() -> void:
	var cast: Dictionary = _service.cast_ability(1, 1, &"ability.command_aura")
	assert_true(bool(cast["ok"]))
	assert_eq(_service.get_unit_modifiers(1)["damage_multiplier"], 1.0, "aura buff begins on first tick")
	_service.advance(0.5)
	assert_almost_eq(float(_rec(1)["morale"]), 72.0, 0.0001)
	assert_almost_eq(float(_rec(2)["morale"]), 72.0, 0.0001)
	assert_almost_eq(float(_rec(3)["morale"]), 70.0, 0.0001, "far ally is outside the aura")
	assert_almost_eq(float(_rec(4)["morale"]), 70.0, 0.0001, "enemy is unaffected")
	var mods: Dictionary = _service.get_unit_modifiers(1)
	assert_almost_eq(float(mods["damage_multiplier"]), 1.05)
	assert_true((mods["effects"] as Array).has(&"command"))
	assert_almost_eq(float(_service.get_unit_modifiers(2)["damage_multiplier"]), 1.05)
	assert_almost_eq(float(_service.get_unit_modifiers(4)["damage_multiplier"]), 1.0)
	var morale_events: Array[Dictionary] = _events_of(&"morale_changed")
	assert_eq(morale_events.size(), 2)
	for payload: Dictionary in morale_events:
		assert_eq(payload["state"], &"steady")
		assert_eq(int(payload["owner_player_id"]), 1)
		assert_true(payload.has("unit_id") and payload.has("morale"))

	_service.advance(0.5)
	assert_almost_eq(float(_rec(1)["morale"]), 74.0, 0.0001)
	assert_almost_eq(float(_rec(2)["morale"]), 74.0, 0.0001)
	assert_eq(_events_of(&"ability_effect").filter(func(p: Dictionary) -> bool: return StringName(p.get("effect", &"")) == &"morale").size(), 4)

	(_rec(2) as Dictionary)["position"] = Vector3(30.0, 0.0, 0.0)
	_service.advance(0.7)
	assert_almost_eq(float(_rec(2)["morale"]), 74.0, 0.0001, "ally left the aura before the next tick")
	assert_almost_eq(float(_service.get_unit_modifiers(2)["damage_multiplier"]), 1.0, 0.0001, "status linger expired for the ally")
	assert_almost_eq(float(_rec(1)["morale"]), 76.0, 0.0001, "caster still inside keeps ticking at 1.5s")
	assert_almost_eq(float(_service.get_unit_modifiers(1)["damage_multiplier"]), 1.05)
	assert_almost_eq(float(_service.get_unit_modifiers(2)["move_speed_multiplier"]), 1.0)
	(_rec(1) as Dictionary)["position"] = Vector3(20.0, 0.0, 0.0)
	_service.advance(0.5)
	assert_almost_eq(float(_rec(1)["morale"]), 78.0, 0.0001, "aura follows the caster on the next tick")
	assert_almost_eq(float(_rec(3)["morale"]), 72.0, 0.0001, "ally near the caster's new position joins the aura")
	assert_almost_eq(float(_rec(2)["morale"]), 74.0, 0.0001)
	assert_true(_service.deactivate_aura(1))
	_service.advance(2.0)
	assert_almost_eq(float(_rec(1)["morale"]), 78.0, 0.0001, "deactivated aura stops ticking")
	assert_almost_eq(float(_rec(3)["morale"]), 72.0, 0.0001)


func test_rally_cry_morale_buff_and_cooldown() -> void:
	var cast: Dictionary = _service.cast_ability(1, 1, &"ability.rally_cry")
	assert_true(bool(cast["ok"]))
	assert_eq(cast["targets"], [1, 2])
	assert_almost_eq(float(_rec(1)["morale"]), 95.0, 0.0001)
	assert_almost_eq(float(_rec(2)["morale"]), 95.0, 0.0001)
	assert_almost_eq(float(_rec(3)["morale"]), 70.0, 0.0001, "out of radius")
	assert_almost_eq(float(_rec(4)["morale"]), 70.0, 0.0001, "enemy excluded")
	assert_almost_eq(float(_service.get_unit_modifiers(1)["damage_multiplier"]), 1.1)
	assert_almost_eq(float(_service.get_unit_modifiers(2)["damage_multiplier"]), 1.1)
	assert_almost_eq(float(_service.get_unit_modifiers(4)["damage_multiplier"]), 1.0)
	var morale_events: Array[Dictionary] = _events_of(&"morale_changed")
	assert_eq(morale_events.size(), 2)
	assert_almost_eq(float(morale_events[0]["delta"]), 25.0)
	var effects: Array[Dictionary] = _events_of(&"ability_effect")
	assert_eq(effects.size(), 4, "two morale swings + two status applications")
	var morale_effects: Array = effects.filter(func(p: Dictionary) -> bool: return StringName(p.get("kind", &"")) == &"morale")
	var status_effects: Array = effects.filter(func(p: Dictionary) -> bool: return StringName(p.get("kind", &"")) == &"status")
	assert_eq(morale_effects.size(), 2)
	assert_eq(status_effects.size(), 2)
	assert_eq((morale_effects[0] as Dictionary)["effect"], &"morale")
	assert_almost_eq(float((morale_effects[0] as Dictionary)["amount"]), 25.0)

	var on_cooldown: Dictionary = _service.can_cast(1, &"ability.rally_cry")
	assert_false(bool(on_cooldown["ok"]))
	assert_eq(on_cooldown["reason"], &"on_cooldown")
	assert_almost_eq(float(on_cooldown["remaining"]), 18.0)
	var blocked: Dictionary = _service.cast_ability(1, 1, &"ability.rally_cry")
	assert_false(bool(blocked["ok"]))
	assert_eq(blocked["reason"], &"on_cooldown")
	assert_eq(_events_of(&"ability_cast").size(), 1, "rejected casts publish nothing")
	_service.advance(6.0)
	assert_almost_eq(float(_service.get_unit_modifiers(1)["damage_multiplier"]), 1.0, 0.0001, "buff lasts 6s")
	assert_almost_eq(_service.get_cooldown_remaining(1, &"ability.rally_cry"), 12.0)
	_service.advance(12.0)
	assert_almost_eq(_service.get_cooldown_remaining(1, &"ability.rally_cry"), 0.0, 0.0001)
	assert_true(bool(_service.can_cast(1, &"ability.rally_cry")["ok"]))
	(_rec(2) as Dictionary)["morale"] = 90.0
	assert_true(bool(_service.cast_ability(1, 1, &"ability.rally_cry")["ok"]))
	assert_almost_eq(float(_rec(2)["morale"]), 100.0, 0.0001, "morale clamps at 100")
	_service.advance(18.0)
	assert_true(bool(_service.cast_ability(1, 1, &"ability.rally_cry")["ok"]))


func test_poison_cloud_dot_slow_morale_and_rout_events() -> void:
	(_rec(4) as Dictionary)["morale"] = 22.0
	var cast: Dictionary = _service.cast_ability(1, 1, &"ability.poison_cloud", Vector3(3.0, 0.0, 0.0))
	assert_true(bool(cast["ok"]))
	var cast_position: Vector3 = cast["position"] as Vector3
	assert_almost_eq(cast_position.x, 3.0)
	assert_almost_eq(_service.get_cooldown_remaining(1, &"ability.poison_cloud"), 14.0)
	assert_eq(_service.get_active_casts().size(), 1)
	_service.advance(1.0)
	assert_almost_eq(float(_rec(4)["health"]), 75.0, 0.0001, "5 magic × heavy 1.0")
	assert_almost_eq(float(_rec(6)["health"]), 476.0, 0.0001, "5 magic × fortified 0.8 on the wall")
	assert_almost_eq(float(_rec(5)["health"]), 60.0, 0.0001, "far enemy untouched")
	assert_almost_eq(float(_rec(2)["health"]), 50.0, 0.0001, "allies untouched")
	assert_almost_eq(float(_rec(4)["morale"]), 21.0, 0.0001, "morale_per_tick -1")
	var hits: Array[Dictionary] = _events_of(&"combat_hit")
	assert_eq(hits.size(), 2)
	var enemy_hit: Dictionary = hits[0]
	assert_eq(int(enemy_hit["attacker_id"]), 1)
	assert_eq(int(enemy_hit["target_id"]), 4)
	assert_almost_eq(float(enemy_hit["damage"]), 5.0)
	assert_almost_eq(float(enemy_hit["raw_damage"]), 5.0)
	assert_eq(enemy_hit["damage_type"], &"magic")
	assert_eq(enemy_hit["armor_type"], &"heavy")
	assert_almost_eq(float(enemy_hit["matrix_multiplier"]), 1.0)
	assert_almost_eq(float(enemy_hit["tag_multiplier"]), 1.0)
	assert_eq(enemy_hit["ability_id"], &"ability.poison_cloud")
	var effects: Array[Dictionary] = _events_of(&"ability_effect")
	var poison_effects: Array = effects.filter(func(p: Dictionary) -> bool: return StringName(p.get("effect", &"")) == &"poison" and StringName(p.get("kind", &"")) == &"damage")
	assert_eq(poison_effects.size(), 2, "one poison damage effect per target per tick")
	assert_almost_eq(float((poison_effects[0] as Dictionary)["amount"]), 5.0)
	assert_eq((poison_effects[0] as Dictionary)["ability_id"], &"ability.poison_cloud")
	var poison_status: Array = effects.filter(func(p: Dictionary) -> bool: return StringName(p.get("effect", &"")) == &"poison" and StringName(p.get("kind", &"")) == &"status")
	assert_eq(poison_status.size(), 2, "poison status is published once per target")
	var mods: Dictionary = _service.get_unit_modifiers(4)
	assert_almost_eq(float(mods["move_speed_multiplier"]), 0.9)
	assert_true((mods["effects"] as Array).has(&"poison"))
	assert_eq(_events_of(&"unit_routed").size(), 0, "morale 21 is not routed yet")

	_service.advance(1.0)
	assert_almost_eq(float(_rec(4)["health"]), 70.0, 0.0001)
	assert_almost_eq(float(_rec(4)["morale"]), 20.0, 0.0001)
	var routed_events: Array[Dictionary] = _events_of(&"unit_routed")
	assert_eq(routed_events.size(), 1, "crossing 20 morale triggers a single rout")
	assert_eq(int(routed_events[0]["unit_id"]), 4)
	assert_eq(int(routed_events[0]["owner_player_id"]), 2)
	assert_eq(routed_events[0]["state"], &"routed")
	assert_eq(routed_events[0]["ability_id"], &"ability.poison_cloud")

	_service.advance(3.0)
	assert_almost_eq(float(_rec(4)["health"]), 55.0, 0.0001, "5 ticks total × 5 damage")
	assert_almost_eq(float(_rec(6)["health"]), 460.0, 0.0001, "5 ticks × 4 damage")
	assert_almost_eq(float(_rec(4)["morale"]), 17.0, 0.0001)
	assert_eq(_events_of(&"unit_routed").size(), 1, "staying routed does not re-emit")
	assert_eq(_service.get_active_casts().size(), 0, "cast expires after 5 ticks")
	_service.advance(0.5)
	assert_almost_eq(float(_service.get_unit_modifiers(4)["move_speed_multiplier"]), 0.9, 0.0001, "slow lingers briefly")
	_service.advance(1.0)
	assert_almost_eq(float(_service.get_unit_modifiers(4)["move_speed_multiplier"]), 1.0, 0.0001, "slow expires after the field ends")
	_service.advance(0.0)
	_service.advance(-2.0)
	assert_almost_eq(float(_rec(4)["health"]), 55.0, 0.0001, "zero/negative ticks do nothing")

	var out_of_range: Dictionary = _service.cast_ability(2, 1, &"ability.poison_cloud", Vector3(30.0, 0.0, 0.0))
	assert_false(bool(out_of_range["ok"]))
	assert_eq(out_of_range["reason"], &"out_of_range")
	assert_almost_eq(_service.get_cooldown_remaining(2, &"ability.poison_cloud"), 0.0, 0.0001, "rejected cast spends no cooldown")
	var bad_position: Dictionary = _service.cast_ability(2, 1, &"ability.poison_cloud", Vector3(NAN, 0.0, 0.0))
	assert_false(bool(bad_position["ok"]))
	assert_eq(bad_position["reason"], &"invalid_position")


func test_incendiary_volley_burns_with_fire_matrix() -> void:
	var cast: Dictionary = _service.cast_ability(1, 1, &"ability.incendiary_volley", Vector3(3.0, 0.0, 0.0))
	assert_true(bool(cast["ok"]))
	_service.advance(4.0)
	assert_almost_eq(float(_rec(4)["health"]), 80.0 - 4.0 * 6.0 * 0.9, 0.0001, "6 fire × heavy 0.9 × 4 ticks")
	assert_almost_eq(float(_rec(6)["health"]), 480.0 - 4.0 * 6.0 * 0.8, 0.0001, "6 fire × fortified 0.8 × 4 ticks")
	var hits: Array[Dictionary] = _events_of(&"combat_hit")
	assert_eq(hits.size(), 8, "2 targets × 4 ticks")
	assert_eq(hits[0]["damage_type"], &"fire")
	assert_almost_eq(float(hits[0]["matrix_multiplier"]), 0.9)
	assert_almost_eq(float(hits[0]["damage"]), 5.4)
	assert_eq(hits[0]["ability_id"], &"ability.incendiary_volley")
	var burn_effects: Array = _events_of(&"ability_effect").filter(func(p: Dictionary) -> bool: return StringName(p.get("effect", &"")) == &"burn")
	assert_eq(burn_effects.size(), 8)
	assert_eq(_service.get_active_casts().size(), 0)
	_service.advance(0.5)
	assert_almost_eq(float(_rec(4)["health"]), 58.4, 0.0001, "no ticks after the duration expires")


func test_frost_field_slows_and_chills() -> void:
	var cast: Dictionary = _service.cast_ability(1, 1, &"ability.frost_field", Vector3(3.0, 0.0, 0.0))
	assert_true(bool(cast["ok"]))
	_service.advance(1.0)
	assert_almost_eq(float(_rec(4)["health"]), 78.0, 0.0001, "2 magic × heavy 1.0")
	var mods: Dictionary = _service.get_unit_modifiers(4)
	assert_almost_eq(float(mods["move_speed_multiplier"]), 0.6, 0.0001, "frost slow is 0.6x speed")
	assert_true((mods["effects"] as Array).has(&"slow"))
	assert_almost_eq(float(_service.get_unit_modifiers(5)["move_speed_multiplier"]), 1.0, 0.0001)
	var hits: Array[Dictionary] = _events_of(&"combat_hit")
	assert_eq(hits[0]["damage_type"], &"magic")
	assert_almost_eq(float(hits[0]["damage"]), 2.0)
	var slow_events: Array = _events_of(&"ability_effect").filter(func(p: Dictionary) -> bool: return StringName(p.get("effect", &"")) == &"slow" and StringName(p.get("kind", &"")) == &"status")
	assert_true(slow_events.size() >= 1, "slow status is published once per target")
	_service.advance(4.0)
	assert_almost_eq(float(_rec(4)["health"]), 70.0, 0.0001, "5 ticks × 2 damage")
	assert_eq(_service.get_active_casts().size(), 0)
	_service.advance(0.5)
	assert_almost_eq(float(_service.get_unit_modifiers(4)["move_speed_multiplier"]), 0.6, 0.0001)
	_service.advance(1.0)
	assert_almost_eq(float(_service.get_unit_modifiers(4)["move_speed_multiplier"]), 1.0, 0.0001)


func test_shield_wall_applies_damage_taken_and_speed_modifiers() -> void:
	var cast: Dictionary = _service.cast_ability(1, 1, &"ability.shield_wall")
	assert_true(bool(cast["ok"]))
	assert_eq(cast["targets"], [1, 2])
	var mods: Dictionary = _service.get_unit_modifiers(1)
	assert_almost_eq(float(mods["damage_taken_multiplier"]), 0.6)
	assert_almost_eq(float(mods["move_speed_multiplier"]), 0.5)
	assert_almost_eq(float(mods["damage_multiplier"]), 0.9)
	assert_true((mods["effects"] as Array).has(&"shield_wall"))
	assert_almost_eq(float(_service.get_unit_modifiers(2)["damage_taken_multiplier"]), 0.6)
	assert_almost_eq(float(_service.get_unit_modifiers(4)["damage_taken_multiplier"]), 1.0, 0.0001, "enemies get no shield wall")
	assert_almost_eq(float(_rec(1)["health"]), 100.0, 0.0001, "shield wall does not heal")
	assert_eq(_events_of(&"ability_effect").size(), 2, "status emitted once per affected ally")
	for payload: Dictionary in _events_of(&"ability_effect"):
		assert_eq(payload["kind"], &"status")
		assert_eq(payload["effect"], &"shield_wall")
		assert_almost_eq(float(payload["damage_taken_multiplier"]), 0.6)
	assert_eq(_events_of(&"morale_changed").size(), 0)
	_service.advance(5.9)
	assert_almost_eq(float(_service.get_unit_modifiers(1)["damage_taken_multiplier"]), 0.6, 0.0001)
	_service.advance(0.2)
	assert_almost_eq(float(_service.get_unit_modifiers(1)["damage_taken_multiplier"]), 1.0, 0.0001, "shield wall expires after 6s")
	assert_almost_eq(float(_service.get_unit_modifiers(2)["move_speed_multiplier"]), 1.0, 0.0001)
	assert_eq(_service.get_unit_effects(1).size(), 0)
	assert_almost_eq(_service.get_cooldown_remaining(1, &"ability.shield_wall"), 13.9, 0.0001)


func test_siege_sunder_damages_fortifications_and_exposes_enemies() -> void:
	var cast: Dictionary = _service.cast_ability(1, 1, &"ability.siege_sunder", Vector3(4.0, 0.0, 0.0))
	assert_true(bool(cast["ok"]))
	assert_eq(cast["targets"], [6], "the on-cast siege rider only lands on fortifications")
	assert_almost_eq(float(_rec(6)["health"]), 480.0 - 56.25, 0.0001, "30 siege × fortified 1.5 × sunder 1.25 on cast")
	assert_almost_eq(float(_rec(4)["health"]), 80.0, 0.0001, "units are not hit by the on-cast siege rider")
	var hits: Array[Dictionary] = _events_of(&"combat_hit")
	assert_eq(hits.size(), 1)
	assert_eq(int(hits[0]["target_id"]), 6)
	assert_eq(hits[0]["damage_type"], &"siege")
	assert_almost_eq(float(hits[0]["matrix_multiplier"]), 1.5)
	assert_almost_eq(float(hits[0]["damage"]), 56.25)
	assert_eq(hits[0]["ability_id"], &"ability.siege_sunder")
	var siege_effects: Array = _events_of(&"ability_effect").filter(func(p: Dictionary) -> bool: return StringName(p.get("effect", &"")) == &"siege")
	assert_eq(siege_effects.size(), 1)
	assert_almost_eq(float((siege_effects[0] as Dictionary)["amount"]), 56.25)
	assert_eq(int((siege_effects[0] as Dictionary)["target_id"]), 6)

	_service.advance(1.0)
	assert_almost_eq(float(_rec(4)["health"]), 72.0, 0.0001, "8 siege × heavy 1.0 per tick")
	assert_almost_eq(float(_rec(6)["health"]), 423.75 - 12.0, 0.0001, "8 siege × fortified 1.5 per tick")
	var exposed: Dictionary = _service.get_unit_modifiers(4)
	assert_almost_eq(float(exposed["damage_taken_multiplier"]), 1.2, 0.0001, "sunder exposes enemies")
	assert_true((exposed["effects"] as Array).has(&"sunder"))
	_service.advance(5.0)
	assert_almost_eq(float(_rec(4)["health"]), 32.0, 0.0001, "6 ticks × 8 damage")
	assert_almost_eq(float(_rec(6)["health"]), 480.0 - 56.25 - 6.0 * 12.0, 0.0001)
	assert_eq(_service.get_active_casts().size(), 0)
	assert_almost_eq(float(_service.get_unit_modifiers(4)["damage_taken_multiplier"]), 1.2, 0.0001)
	_service.advance(1.5)
	assert_almost_eq(float(_service.get_unit_modifiers(4)["damage_taken_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(float(_rec(4)["health"]), 32.0, 0.0001)


func test_ability_kill_publishes_unit_died_once_and_handler_receives_effects() -> void:
	_records.append(_make_record(7, 2, Vector3(3.5, 0.0, 0.0), 4.0, 40.0, &"light", 70.0))
	_service.set_effect_handler(func(payload: Dictionary) -> void:
		_handler_payloads.append(payload.duplicate(true))
	)
	var cast: Dictionary = _service.cast_ability(1, 1, &"ability.poison_cloud", Vector3(3.0, 0.0, 0.0))
	assert_true(bool(cast["ok"]))
	_service.advance(1.0)
	assert_almost_eq(float(_rec(7)["health"]), 0.0, 0.0001, "5 magic × light 1.1 = 5.5 kills a 4 HP unit")
	assert_false(bool(_rec(7)["alive"]))
	var deaths: Array[Dictionary] = _events_of(&"unit_died")
	assert_eq(deaths.size(), 1, "unit_died is published once per kill")
	assert_eq(int(deaths[0]["entity_id"]), 7)
	assert_eq(int(deaths[0]["owner_player_id"]), 2)
	assert_eq(deaths[0]["kind"], &"unit")
	_service.advance(1.0)
	assert_eq(_events_of(&"unit_died").size(), 1, "dead targets are skipped on later ticks")
	assert_almost_eq(float(_rec(4)["health"]), 70.0, 0.0001)
	var handler_effects: Array = _handler_payloads.filter(func(p: Dictionary) -> bool: return int(p.get("target_id", 0)) == 7)
	assert_true(handler_effects.size() >= 1, "effect handler receives applied ability effects")
	assert_almost_eq(float((handler_effects[0] as Dictionary)["amount"]), 5.5)
	assert_eq(_service.get_total_effects_applied(), _handler_payloads.size())

	_service.clear_effect_handler()
	var handler_count: int = _handler_payloads.size()
	_service.clear_target_provider()
	var removed: int = _service.remove_caster(1)
	assert_true(removed >= 2, "active cast and cooldown are cleared for the caster")
	assert_eq(_service.get_active_casts().size(), 0)
	assert_almost_eq(_service.get_cooldown_remaining(1, &"ability.poison_cloud"), 0.0)
	_service.advance(5.0)
	assert_eq(_handler_payloads.size(), handler_count, "cleared handler is never called again")
	assert_almost_eq(float(_rec(4)["health"]), 70.0, 0.0001, "removed cast stops ticking")
	_service.activate_aura(1, 1, &"ability.healing_aura", Vector3.ZERO)
	assert_eq(_service.get_active_auras().size(), 1)
	(_rec(1) as Dictionary)["health"] = 50.0
	_service.set_target_provider(Callable(self, "_provide_targets"))
	_service.advance(1.0)
	assert_almost_eq(float(_rec(1)["health"]), 54.0, 0.0001)
	(_rec(1) as Dictionary)["alive"] = false
	_service.advance(0.1)
	assert_eq(_service.get_active_auras().size(), 0, "dead casters lose their auras")
