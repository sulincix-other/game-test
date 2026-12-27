extends "res://tests/framework/test_case.gd"
## HeroRpgService tests: registration, XP events, ability unlocks, relic
## collection/equip/slots, command aura, passive mana and EventBus hooks.

const KNIGHT_PATH: String = "res://data/heroes/knight.tres"
const VANGUARD_PATH: String = "res://data/heroes/vanguard.tres"


class _AllyStub extends RefCounted:
	var global_position: Vector3 = Vector3.ZERO
	var entity_id: int = 0


var _events: Dictionary = {}


func before_each() -> void:
	EventBus.reset()
	_events = {}
	_capture(&"hero_xp_gained")
	_capture(&"hero_leveled_up")
	_capture(&"relic_acquired")


func after_each() -> void:
	EventBus.reset()


func test_configure_loads_project_relics_and_heroes() -> void:
	var service: HeroRpgService = _service()
	assert_greater(float(service.get_relic_ids().size()), 7.0)
	for relic_id: StringName in [&"relic.sunstone", &"relic.wolf_totem", &"relic.aegis_shard", &"relic.mana_crystal", &"relic.blood_chalice", &"relic.storm_feather", &"relic.iron_seal", &"relic.ancient_crown"]:
		assert_not_null(service.get_relic_definition(relic_id), "missing relic %s" % relic_id)
	assert_eq(service.get_relics_by_acquisition(RelicDefinition.ACQUISITION_MAP_COLLECTIBLE).size(), 4)
	assert_eq(service.get_relics_by_acquisition(RelicDefinition.ACQUISITION_TEMPLE).size(), 4)
	assert_not_null(service.get_hero_definition_by_id(&"hero.knight"))
	var hero_ids: Array[StringName] = service.get_hero_definition_ids()
	hero_ids.sort()
	var expected_hero_ids: Array[StringName] = [
		&"hero.aurelith_dawnmarshal", &"hero.crimson_knight", &"hero.dunescar_sandblade",
		&"hero.ironvale_warden", &"hero.knight", &"hero.thornwood_huntmaster", &"hero.vanguard",
	]
	expected_hero_ids.sort()
	assert_eq(hero_ids, expected_hero_ids)
	assert_eq(service.resolve_relic(&"relic.sunstone").relic_id, &"relic.sunstone")
	assert_eq(service.resolve_relic("res://data/relics/sunstone.tres").relic_id, &"relic.sunstone")
	assert_null(service.resolve_relic(&"relic.nope"))
	assert_null(service.resolve_relic("res://data/relics/nope.tres"))


func test_register_hero_applies_starting_relics_and_publishes_event() -> void:
	var service: HeroRpgService = _service()
	var knight: HeroDefinition = load(KNIGHT_PATH) as HeroDefinition
	var outcome: Dictionary = service.register_hero(knight, 7)
	assert_true(bool(outcome["ok"]), str(outcome))
	assert_eq(outcome["hero_id"], &"hero.knight")
	assert_eq(outcome["player_id"], 7)
	assert_eq(int(outcome["level"]), 1)
	assert_eq(outcome["starting_relics"], [&"relic.aegis_shard"] as Array[StringName])
	assert_true(service.has_hero(&"hero.knight"))
	assert_eq(service.get_player_id(&"hero.knight"), 7)
	assert_true(service.has_relic(&"hero.knight", &"relic.aegis_shard"))
	assert_eq(service.get_equipped_relic_ids(&"hero.knight"), [&"relic.aegis_shard"] as Array[StringName])
	var relics: Array = _events.get(&"relic_acquired", [])
	assert_eq(relics.size(), 1)
	var payload: Dictionary = relics[0] as Dictionary
	assert_eq(payload["hero_id"], &"hero.knight")
	assert_eq(payload["relic_id"], &"relic.aegis_shard")
	assert_eq(int(payload["player_id"]), 7)
	assert_eq(payload["source"], &"starting")
	assert_true(bool(payload["equipped"]))

	var duplicate: Dictionary = service.register_hero(knight, 7)
	assert_false(bool(duplicate["ok"]))
	assert_eq(duplicate["reason"], HeroRpgService.REASON_ALREADY_REGISTERED)
	var second: Dictionary = service.register_hero(knight, 9, &"hero.knight_east", false)
	assert_true(bool(second["ok"]))
	assert_eq(second["hero_id"], &"hero.knight_east")
	assert_false(service.has_relic(&"hero.knight_east", &"relic.aegis_shard"))
	var invalid: Dictionary = service.register_hero(HeroDefinition.new(), 1)
	assert_false(bool(invalid["ok"]))
	assert_eq(invalid["reason"], HeroRpgService.REASON_INVALID_DEFINITION)
	assert_false(service.register_hero(null, 1)["ok"])
	assert_false(service.grant_xp(&"hero.ghost", 50)["ok"])
	assert_eq(service.get_level(&"hero.ghost"), 0)
	assert_eq(service.get_command_aura(&"hero.ghost"), {})


func test_grant_xp_publishes_events_and_unlocks_abilities() -> void:
	var service: HeroRpgService = _service()
	service.register_hero(load(KNIGHT_PATH) as HeroDefinition, 3, null, false)
	var first: Dictionary = service.grant_xp(&"hero.knight", 100)
	assert_true(bool(first["ok"]), str(first))
	assert_eq(int(first["level"]), 2)
	assert_eq(int(first["total_xp"]), 100)
	assert_eq(first["unlocks"], [&"ability.shield_wall"] as Array[StringName], "knight's second ability unlocks at level 2")
	var xp_events: Array = _events.get(&"hero_xp_gained", [])
	assert_eq(xp_events.size(), 1)
	var xp_payload: Dictionary = xp_events[0] as Dictionary
	assert_eq(xp_payload["hero_id"], &"hero.knight")
	assert_eq(int(xp_payload["amount"]), 100)
	assert_eq(int(xp_payload["total_xp"]), 100)
	var level_events: Array = _events.get(&"hero_leveled_up", [])
	assert_eq(level_events.size(), 1)
	var level_payload: Dictionary = level_events[0] as Dictionary
	assert_eq(int(level_payload["level"]), 2)
	assert_eq(level_payload["unlocks"], [&"ability.shield_wall"] as Array[StringName])
	assert_almost_eq(float((level_payload["bonuses"] as Dictionary)["max_health_bonus"]), 12.0)
	assert_eq(service.get_unlocked_abilities(&"hero.knight"), [&"ability.command_aura", &"ability.shield_wall"] as Array[StringName])

	var second: Dictionary = service.grant_xp(&"hero.knight", 200)
	assert_eq(int(second["level"]), 3, "135 XP levels to 3, 65 carries into level 3")
	assert_eq(second["unlocks"], [&"ability.rally_cry"] as Array[StringName])
	assert_eq(service.get_total_xp(&"hero.knight"), 300)
	assert_eq(service.get_xp_to_next(&"hero.knight"), 182)
	assert_almost_eq(service.get_xp_progress(&"hero.knight"), 65.0 / 182.0, 0.0001)
	assert_almost_eq(float(service.get_level_bonuses(&"hero.knight")["attack_damage_bonus"]), 4.0)

	var before_events: int = _events.get(&"hero_xp_gained", []).size()
	var invalid: Dictionary = service.grant_xp(&"hero.knight", 0)
	assert_false(bool(invalid["ok"]))
	assert_eq(invalid["reason"], HeroRpgService.REASON_INVALID_AMOUNT)
	assert_eq(_events.get(&"hero_xp_gained", []).size(), before_events, "invalid grants publish nothing")

	var capped: Dictionary = service.grant_xp(&"hero.knight", 999999)
	assert_eq(int(capped["level"]), 10)
	assert_eq(capped["unlocks"], [&"ability.healing_aura"] as Array[StringName])
	var blocked: Dictionary = service.grant_xp(&"hero.knight", 10)
	assert_false(bool(blocked["ok"]))
	assert_eq(service.get_level(&"hero.knight"), 10)
	var entries: Array[Dictionary] = service.get_ability_entries(&"hero.knight")
	assert_eq(entries.size(), 4)
	for entry: Dictionary in entries:
		assert_true(bool(entry["verified"]), "%s should be verified" % entry["ability_id"])


func test_set_hero_level_publishes_crossed_unlocks() -> void:
	var service: HeroRpgService = _service()
	service.register_hero(load(VANGUARD_PATH) as HeroDefinition, 2, null, false)
	var outcome: Dictionary = service.set_hero_level(&"hero.vanguard", 5)
	assert_true(bool(outcome["ok"]))
	assert_eq(int(outcome["previous_level"]), 1)
	assert_eq(int(outcome["level"]), 5)
	assert_eq(outcome["unlocks"], [&"ability.rally_cry", &"ability.healing_aura", &"ability.shield_wall"] as Array[StringName])
	var level_events: Array = _events.get(&"hero_leveled_up", [])
	assert_eq(level_events.size(), 4, "one event per level crossed")
	assert_eq(_events.get(&"hero_xp_gained", []).size(), 0)
	assert_eq(service.set_hero_level(&"hero.vanguard", 0)["reason"], HeroRpgService.REASON_INVALID_LEVEL)
	assert_eq(service.get_level(&"hero.vanguard"), 5)


func test_relic_collection_sources_slots_and_bonuses() -> void:
	var service: HeroRpgService = _service()
	service.register_hero(load(KNIGHT_PATH) as HeroDefinition, 4, null, false)
	var sun: Dictionary = service.collect_map_relic(&"hero.knight", &"relic.sunstone")
	assert_true(bool(sun["ok"]), str(sun))
	assert_true(bool(sun["equipped"]))
	assert_eq(int(sun["slot_index"]), 0)
	var mismatch: Dictionary = service.collect_map_relic(&"hero.knight", &"relic.aegis_shard")
	assert_false(bool(mismatch["ok"]))
	assert_eq(mismatch["reason"], HeroRpgService.REASON_SOURCE_MISMATCH)
	assert_false(service.has_relic(&"hero.knight", &"relic.aegis_shard"))
	assert_true(bool(service.collect_temple_relic(&"hero.knight", &"relic.aegis_shard")["ok"]))
	assert_true(bool(service.collect_relic(&"hero.knight", &"relic.mana_crystal")["ok"]))

	var fourth: Dictionary = service.collect_temple_relic(&"hero.knight", &"relic.ancient_crown")
	assert_true(bool(fourth["ok"]))
	assert_true(bool(fourth["collected"]))
	assert_false(bool(fourth["equipped"]), "all 3 knight slots are occupied")
	assert_true(bool(fourth["ok"]))
	var duplicate: Dictionary = service.collect_relic(&"hero.knight", &"relic.sunstone")
	assert_false(bool(duplicate["ok"]))
	assert_eq(duplicate["relic_id"], &"relic.sunstone")
	assert_eq(service.get_owned_relic_ids(&"hero.knight").size(), 4)
	assert_eq(service.collect_relic(&"hero.knight", &"relic.unknown")["reason"], HeroRpgService.REASON_UNKNOWN_RELIC)
	assert_eq(_events.get(&"relic_acquired", []).size(), 4, "only successful collections publish")

	assert_false(bool(service.equip_relic(&"hero.knight", &"relic.wolf_totem")["ok"]), "unowned relic cannot be equipped")
	assert_false(bool(service.equip_relic(&"hero.knight", &"relic.ancient_crown")["ok"]), "no free slot before unequip")
	assert_true(bool(service.unequip_relic(&"hero.knight", &"relic.mana_crystal")["ok"]))
	assert_true(bool(service.equip_relic(&"hero.knight", &"relic.ancient_crown")["ok"]))
	assert_eq(service.get_equipped_relic_ids(&"hero.knight"), [&"relic.sunstone", &"relic.aegis_shard", &"relic.ancient_crown"] as Array[StringName])
	var bonuses: Dictionary = service.get_relic_bonuses(&"hero.knight")
	assert_almost_eq(float(bonuses["gold_income_multiplier"]), 0.10)
	assert_almost_eq(float(bonuses["armor_multiplier"]), 0.10)
	assert_almost_eq(float(bonuses["hero_aura_radius_multiplier"]), 0.15)
	assert_false(bonuses.has("mana_per_second"), "unequipped relic grants nothing")
	assert_almost_eq(float(service.get_relic_bonus(&"hero.knight", "gold_income_multiplier")), 0.10)
	assert_almost_eq(float(service.get_relic_income(&"hero.knight")["gold_income_multiplier"]), 1.10)


func test_command_aura_modifiers_scale_with_crown_relic() -> void:
	var service: HeroRpgService = _service()
	service.register_hero(load(KNIGHT_PATH) as HeroDefinition, 1, null, false)
	var base: Dictionary = service.get_command_aura(&"hero.knight")
	assert_eq(base["hero_class"], &"knight")
	assert_almost_eq(float(base["radius"]), 6.0)
	assert_almost_eq(float(base["morale_bonus"]), 8.0)
	assert_almost_eq(float(base["damage_multiplier"]), 1.05)
	service.collect_temple_relic(&"hero.knight", &"relic.ancient_crown")
	var boosted: Dictionary = service.get_command_aura(&"hero.knight")
	assert_almost_eq(float(boosted["radius"]), 6.9, 0.0001, "6.0 * 1.15")
	assert_almost_eq(service.get_command_aura_radius(&"hero.knight"), 6.9)
	assert_almost_eq(service.get_command_aura_morale_bonus(&"hero.knight"), 8.0)
	assert_almost_eq(service.get_command_aura_damage_multiplier(&"hero.knight"), 1.05)
	assert_true(service.is_in_command_aura(&"hero.knight", Vector3.ZERO, Vector3(4.0, 0.0, 4.0)))
	assert_false(service.is_in_command_aura(&"hero.knight", Vector3.ZERO, Vector3(7.0, 0.0, 0.0)))

	var ally_stub := _AllyStub.new()
	ally_stub.global_position = Vector3(0.0, 0.0, 5.0)
	ally_stub.entity_id = 3
	var result: Dictionary = service.apply_command_aura(&"hero.knight", Vector3.ZERO, [
		{"id": 1, "position": Vector3(3.0, 0.0, 2.0)},
		{"id": 2, "position": Vector3(7.0, 0.0, 0.0)},
		ally_stub,
	])
	assert_eq(result["affected_ids"], [1, 3] as Array)
	assert_eq(int(result["affected_count"]), 2)
	assert_almost_eq(float(result["radius"]), 6.9)
	var modifiers: Dictionary = result["modifiers"] as Dictionary
	assert_almost_eq(float((modifiers[1] as Dictionary)["morale_bonus"]), 8.0)
	assert_almost_eq(float((modifiers[3] as Dictionary)["damage_multiplier"]), 1.05)
	assert_false(modifiers.has(2))

	var vanguard_service: HeroRpgService = _service()
	vanguard_service.register_hero(load(VANGUARD_PATH) as HeroDefinition, 2, null, false)
	var vanguard_aura: Dictionary = vanguard_service.get_command_aura(&"hero.vanguard")
	assert_eq(vanguard_aura["hero_class"], &"commander")
	assert_almost_eq(float(vanguard_aura["radius"]), 7.0)
	assert_almost_eq(float(vanguard_aura["morale_bonus"]), 10.0)
	assert_almost_eq(float(vanguard_aura["damage_multiplier"]), 1.06)


func test_passive_mana_income_and_reset() -> void:
	var service: HeroRpgService = _service()
	service.register_hero(load(KNIGHT_PATH) as HeroDefinition, 5, null, false)
	assert_almost_eq(float(service.get_relic_income(&"hero.knight")["mana_per_second"]), 0.0)
	service.advance(2.0)
	assert_eq(service.get_pending_mana(&"hero.knight"), 0, "no mana relic, no income")
	service.collect_temple_relic(&"hero.knight", &"relic.mana_crystal")
	assert_almost_eq(float(service.get_relic_income(&"hero.knight")["mana_per_second"]), 1.0)
	service.advance(0.5)
	assert_eq(service.get_pending_mana(&"hero.knight"), 0)
	service.advance(0.5)
	assert_eq(service.get_pending_mana(&"hero.knight"), 1)
	service.advance(-5.0)
	service.advance(0.0)
	assert_eq(service.get_pending_mana(&"hero.knight"), 1, "non-positive delta is ignored")
	service.advance(2.4)
	assert_eq(service.get_pending_mana(&"hero.knight"), 3)
	assert_eq(service.take_pending_mana(&"hero.knight"), 3)
	assert_eq(service.take_pending_mana(&"hero.knight"), 0)
	service.advance(0.6)
	assert_eq(service.get_pending_mana(&"hero.knight"), 1, "fractional progress is preserved")

	service.unequip_relic(&"hero.knight", &"relic.mana_crystal")
	service.advance(1.4)
	assert_eq(service.get_pending_mana(&"hero.knight"), 1, "unequipped relic stops generating mana")
	service.reset()
	assert_false(service.has_hero(&"hero.knight"))
	assert_eq(service.get_pending_mana(&"hero.knight"), 0)
	assert_true(bool(service.register_hero(load(KNIGHT_PATH) as HeroDefinition, 5)["ok"]), "hero can re-register after reset")
	assert_true(service.unregister_hero(&"hero.knight"))
	assert_false(service.unregister_hero(&"hero.knight"))


func test_event_bus_hooks_grant_xp_from_combat_payloads() -> void:
	var service: HeroRpgService = _service()
	var knight: HeroDefinition = load(KNIGHT_PATH) as HeroDefinition
	service.register_hero(knight, 1, null, false)
	assert_false(service.is_event_bus_hooks_enabled())
	assert_eq(EventBus.get_listener_count(&"unit_died"), 0, "hooks are off by default")
	service.enable_event_bus_hooks(true)
	assert_true(service.is_event_bus_hooks_enabled())
	assert_eq(EventBus.get_listener_count(&"unit_died"), 1)
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 1)

	EventBus.publish(&"unit_died", {"entity_id": 11, "killer_hero_id": &"hero.knight"})
	assert_eq(service.get_total_xp(&"hero.knight"), 25)
	EventBus.publish(&"unit_died", {"entity_id": 12, "killer_hero_id": &"hero.someone_else"})
	assert_eq(service.get_total_xp(&"hero.knight"), 25, "unrelated killer is ignored")
	EventBus.publish(&"unit_died", {"entity_id": 13, "killer_hero_id": &"hero.knight", "xp_reward": 75})
	assert_eq(service.get_level(&"hero.knight"), 2)
	EventBus.publish(&"combat_hit", {"attacker_hero_id": &"hero.knight", "target_id": 9, "damage": 40.0})
	assert_eq(service.get_total_xp(&"hero.knight"), 110, "40 damage * 0.25 = 10 XP")
	EventBus.publish(&"combat_hit", {"attacker_hero_id": &"hero.knight", "damage": 10.0, "xp_reward": 5})
	assert_eq(service.get_total_xp(&"hero.knight"), 115)
	assert_eq(_events.get(&"hero_xp_gained", []).size(), 4)

	service.enable_event_bus_hooks(false)
	assert_eq(EventBus.get_listener_count(&"unit_died"), 0)
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 0)
	EventBus.publish(&"unit_died", {"killer_hero_id": &"hero.knight"})
	assert_eq(service.get_total_xp(&"hero.knight"), 115, "disabled hooks ignore events")

	# Leaving the tree must also unsubscribe so freed services never leak listeners.
	var ephemeral: HeroRpgService = _service()
	ephemeral.register_hero(load(VANGUARD_PATH) as HeroDefinition, 2, null, false)
	ephemeral.enable_event_bus_hooks(true)
	assert_eq(EventBus.get_listener_count(&"unit_died"), 1)
	ephemeral.queue_free()
	await wait_physics_frames(2)
	assert_eq(EventBus.get_listener_count(&"unit_died"), 0)
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 0)


func test_plain_callable_subscribers_receive_published_events() -> void:
	var service: HeroRpgService = _service()
	service.register_hero(load(VANGUARD_PATH) as HeroDefinition, 6, null, false)
	EventBus.subscribe(&"hero_leveled_up", func(_payload: Dictionary) -> void:
		pass
	)
	assert_eq(EventBus.get_listener_count(&"hero_leveled_up"), 2, "service does not subscribe to its own publish topics")
	service.grant_xp(&"hero.vanguard", 100)
	assert_eq(service.get_unlocked_abilities(&"hero.vanguard"), [&"ability.command_aura", &"ability.rally_cry"] as Array[StringName])
	assert_eq(EventBus.get_listener_count(&"hero_leveled_up"), 2)


func test_hero_entity_hook_applies_relic_speed_and_level_health() -> void:
	var service: HeroRpgService = _service()
	var hero := HeroEntity.new()
	hero.definition = load(KNIGHT_PATH) as HeroDefinition
	hero.owner_peer_id = 3
	assert_eq(hero.get_rpg_level(), 0)
	assert_almost_eq(hero.get_effective_move_speed(), 5.5)
	assert_false(bool(hero.grant_hero_xp(10)["ok"]), "no service attached yet")
	hero.attach_rpg_service(service)
	assert_eq(hero.get_rpg_hero_id(), &"hero.knight")
	assert_true(service.has_hero(&"hero.knight"))
	assert_eq(service.get_player_id(&"hero.knight"), 3)
	assert_almost_eq(hero.get_effective_move_speed(), 5.5)
	service.collect_map_relic(&"hero.knight", &"relic.wolf_totem")
	assert_almost_eq(hero.get_effective_move_speed(), 5.94, 0.0001, "5.5 * 1.08")
	assert_almost_eq(float(hero.get_relic_bonuses()["move_speed_multiplier"]), 0.08)
	assert_true(bool(hero.grant_hero_xp(100)["ok"]))
	assert_eq(hero.get_rpg_level(), 2)
	assert_almost_eq(hero.get_effective_max_health(), (hero.definition as HeroDefinition).max_health + 12.0, 0.001, "two levels add +12 health over the authored maximum")
	assert_almost_eq(float(hero.get_command_aura_modifiers()["radius"]), 6.0)
	hero.detach_rpg_service()
	assert_eq(hero.get_rpg_level(), 0)
	assert_almost_eq(hero.get_effective_move_speed(), 5.5)
	hero.free()


func _service() -> HeroRpgService:
	var service := HeroRpgService.new()
	add_root_node(service)
	return service


func _capture(topic: StringName) -> void:
	var bucket: Array = _events.get(topic, []) as Array
	_events[topic] = bucket
	EventBus.subscribe(topic, func(payload: Dictionary) -> void:
		var target: Array = _events.get(topic, []) as Array
		target.append(payload)
	)
