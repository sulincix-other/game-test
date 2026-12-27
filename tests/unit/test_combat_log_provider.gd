extends "res://tests/framework/test_case.gd"
## CombatLogProvider: EventBus subscriptions, payload formatting, ring buffer,
## filters and lifecycle.


func after_each() -> void:
	EventBus.reset()


func test_subscribes_all_catalogue_topics_and_detaches() -> void:
	var provider := CombatLogProvider.new()
	assert_true(provider.is_attached())
	for topic: StringName in CombatLogProvider.SUBSCRIBED_TOPICS:
		assert_eq(EventBus.get_listener_count(topic), 1, "subscribed to %s" % String(topic))
	provider.attach()
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 1, "attach is idempotent")
	var second := CombatLogProvider.new()
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 2)
	second.detach()
	second.detach()
	assert_false(second.is_attached())
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 1)
	provider.detach()
	for topic: StringName in CombatLogProvider.SUBSCRIBED_TOPICS:
		assert_eq(EventBus.get_listener_count(topic), 0, "detached from %s" % String(topic))
	provider.attach()
	assert_eq(EventBus.get_listener_count(&"weather_changed"), 1)
	provider.detach()


func test_combat_ability_hero_world_event_formatting() -> void:
	var provider := CombatLogProvider.new()
	EventBus.publish(&"combat_hit", {
		"attacker_id": 3, "target_id": 7, "damage": 24.5, "raw_damage": 24.5, "damage_type": &"slash",
		"armor_type": &"light", "matrix_multiplier": 1.5, "tag_multiplier": 1.0, "ability_id": &"ability.rally_cry",
	})
	EventBus.publish(&"unit_died", {"entity_id": 9, "owner_player_id": 2, "kind": &"unit.archer"})
	EventBus.publish(&"ability_cast", {"caster_id": 4, "ability_id": &"ability.fireball", "target_id": 9, "position": Vector3(1, 0, 2), "kind": &"active"})
	EventBus.publish(&"ability_effect", {"ability_id": &"ability.poison_cloud", "target_id": 5, "effect": &"poison", "amount": 12.0})
	EventBus.publish(&"hero_xp_gained", {"hero_id": 1, "amount": 25, "total_xp": 125})
	EventBus.publish(&"hero_leveled_up", {"hero_id": 1, "level": 3, "unlocks": [&"ability.rally_cry"]})
	EventBus.publish(&"relic_acquired", {"hero_id": 1, "relic_id": &"relic.sunstone", "player_id": 2})
	EventBus.publish(&"weather_changed", {"weather_id": &"weather.rain", "season": &"autumn", "modifiers": {}})
	EventBus.publish(&"season_changed", {"season": &"winter", "index": 3})
	EventBus.publish(&"map_event_started", {"event_id": &"event.bandit_raid", "kind": &"raid", "position": Vector3(4, 0, -6), "payload": {}})
	EventBus.publish(&"map_event_ended", {"event_id": &"event.bandit_raid"})
	EventBus.publish(&"unit_trained", {"player_id": 1, "unit_id": &"unit.archer", "entity_id": 12})
	EventBus.publish(&"building_completed", {"player_id": 1, "building_id": &"building.barracks", "entity_id": 13})
	EventBus.publish(&"counter_hint", {"attacker_id": &"unit.spearman", "target_id": &"unit.cavalry", "multiplier": 1.5, "text": "Spearman counters Cavalry (x1.50)"})
	EventBus.publish(&"combat_log", {"text": "Custom note", "category": &"combat", "entity_id": 21})
	var entries: Array[Dictionary] = provider.get_entries()
	assert_eq(entries.size(), 15)
	assert_eq(provider.get_sequence_count(), 15)
	var hit: Dictionary = entries[0]
	assert_eq(hit["topic"], &"combat_hit")
	assert_eq(hit["category"], CombatLogProvider.CATEGORY_COMBAT)
	assert_eq(int(hit["entity_id"]), 7)
	assert_true(String(hit["text"]).contains("24.5"), "damage is formatted: %s" % hit["text"])
	assert_true(String(hit["text"]).contains("x1.50"), "multipliers are shown: %s" % hit["text"])
	assert_true(String(hit["text"]).contains("ability.rally_cry"))
	var died: Dictionary = entries[1]
	assert_eq(died["category"], CombatLogProvider.CATEGORY_COMBAT)
	assert_eq(int(died["entity_id"]), 9)
	assert_true(String(died["text"]).contains("unit.archer"))
	assert_true(String(died["text"]).contains("player 2"))
	var cast: Dictionary = entries[2]
	assert_eq(cast["category"], CombatLogProvider.CATEGORY_ABILITY)
	assert_true(String(cast["text"]).contains("ability.fireball"))
	assert_true(String(cast["text"]).contains("entity 9"))
	assert_eq(entries[3]["category"], CombatLogProvider.CATEGORY_ABILITY)
	assert_true(String(entries[3]["text"]).contains("poison_cloud"))
	assert_eq(entries[4]["category"], CombatLogProvider.CATEGORY_HERO)
	assert_eq(int(entries[4]["entity_id"]), 1)
	assert_true(String(entries[4]["text"]).contains("25"))
	assert_true(String(entries[5]["text"]).contains("level 3"))
	assert_eq(entries[6]["category"], CombatLogProvider.CATEGORY_HERO)
	assert_true(String(entries[6]["text"]).contains("relic.sunstone"))
	assert_eq(entries[7]["category"], CombatLogProvider.CATEGORY_WORLD)
	assert_true(String(entries[7]["text"]).contains("weather.rain"))
	assert_true(String(entries[8]["text"]).contains("winter"))
	assert_eq(entries[9]["category"], CombatLogProvider.CATEGORY_EVENT)
	var event_text: String = String(entries[9]["text"])
	assert_true(event_text.contains("event.bandit_raid") and event_text.contains("(4, -6)"), event_text)
	assert_eq(entries[10]["category"], CombatLogProvider.CATEGORY_EVENT)
	assert_true(String(entries[10]["text"]).contains("ended"))
	assert_eq(entries[11]["category"], CombatLogProvider.CATEGORY_ARMY)
	assert_true(String(entries[11]["text"]).contains("unit.archer"))
	assert_eq(entries[12]["category"], CombatLogProvider.CATEGORY_ARMY)
	assert_true(String(entries[12]["text"]).contains("building.barracks"))
	assert_eq(entries[13]["category"], CombatLogProvider.CATEGORY_COMBAT)
	assert_true(String(entries[13]["text"]).contains("Spearman counters Cavalry"))
	assert_eq(entries[14]["category"], CombatLogProvider.CATEGORY_COMBAT)
	assert_eq(String(entries[14]["text"]), "Custom note")
	assert_eq(int(entries[14]["entity_id"]), 21)
	assert_eq(provider.get_last_entry().get("text", ""), "Custom note")
	assert_eq(String(provider.get_recent(1)[0]["text"]), "Custom note")


func test_ring_buffer_capacity_and_clear() -> void:
	var provider := CombatLogProvider.new(3)
	assert_eq(provider.get_capacity(), 3)
	for index: int in range(5):
		EventBus.publish(&"combat_log", {"text": "Note %d" % index, "category": &"general", "entity_id": index + 1})
	assert_eq(provider.get_count(), 3)
	var texts: Array[String] = []
	for entry: Dictionary in provider.get_entries():
		texts.append(String(entry["text"]))
	assert_eq(texts, ["Note 2", "Note 3", "Note 4"] as Array[String])
	assert_eq(provider.get_sequence_count(), 5)
	provider.set_capacity(2)
	assert_eq(provider.get_count(), 2)
	assert_eq(String(provider.get_entries()[0]["text"]), "Note 3")
	provider.set_capacity(0)
	assert_eq(provider.get_capacity(), 1)
	assert_eq(provider.get_count(), 1)
	provider.clear()
	assert_eq(provider.get_count(), 0)
	assert_eq(provider.get_sequence_count(), 5)
	assert_true(provider.get_last_entry().is_empty())
	assert_eq(provider.get_entries().size(), 0)
	var clamped := CombatLogProvider.new(100000)
	assert_eq(clamped.get_capacity(), CombatLogProvider.MAX_CAPACITY)
	clamped.detach()


func test_filters_and_recent() -> void:
	var provider := CombatLogProvider.new(32)
	EventBus.publish(&"combat_hit", {"attacker_id": 1, "target_id": 10, "damage": 5.0})
	EventBus.publish(&"combat_log", {"text": "Gate breached", "category": &"event", "entity_id": 10})
	EventBus.publish(&"hero_leveled_up", {"hero_id": 4, "level": 2})
	EventBus.publish(&"combat_log", {"text": "Second hit on gate", "category": &"combat", "entity_id": 11})
	assert_eq(provider.get_entries({"categories": [&"combat"]}).size(), 2)
	assert_eq(provider.get_entries({"categories": &"hero"}).size(), 1)
	assert_eq(provider.get_entries({"categories": [&"combat", &"hero"]}).size(), 3)
	assert_eq(provider.get_entries({"topics": [&"combat_hit"]}).size(), 1)
	assert_eq(provider.get_entries({"entity_id": 10}).size(), 2)
	assert_eq(provider.get_entries({"entity_id": 0}).size(), 4, "entity_id 0 means unfiltered")
	assert_eq(provider.get_entries({"text_contains": "gate"}).size(), 2)
	assert_eq(provider.get_entries({"text_contains": "  SECOND "}).size(), 1)
	assert_eq(provider.get_entries({"since_sequence": 2}).size(), 2)
	assert_eq(provider.get_entries({"categories": [&"combat"], "entity_id": 11, "text_contains": "second"}).size(), 1)
	var recent: Array[Dictionary] = provider.get_recent(2)
	assert_eq(recent.size(), 2)
	assert_eq(String(recent[0]["text"]), "Hero 4 reached level 2")
	assert_eq(String(recent[1]["text"]), "Second hit on gate")
	assert_eq(provider.get_recent(0).size(), 0)
	assert_eq(provider.get_recent(99).size(), 4)
	assert_eq(provider.get_recent(2, {"categories": [&"event"]}).size(), 1)
	assert_eq(String(provider.get_last_entry({"categories": &"hero"})["text"]), "Hero 4 reached level 2")
	assert_true(provider.get_last_entry({"categories": &"event", "entity_id": 99}).is_empty())


func test_manual_entries_clock_and_truncation() -> void:
	var provider := CombatLogProvider.new()
	provider.advance(1.25)
	provider.advance(-2.0)
	provider.advance(NAN)
	assert_almost_eq(provider.get_clock(), 1.25)
	var entry: Dictionary = provider.add_entry("  Rally point set  ", &"army", 5)
	assert_eq(String(entry["text"]), "Rally point set")
	assert_eq(entry["category"], CombatLogProvider.CATEGORY_ARMY)
	assert_eq(entry["topic"], &"manual")
	assert_eq(int(entry["entity_id"]), 5)
	assert_almost_eq(float(entry["time"]), 1.25)
	assert_true(provider.add_entry("   ").is_empty())
	assert_eq(provider.get_count(), 1)
	var unknown_category: Dictionary = provider.add_entry("Odd category", &"mystery")
	assert_eq(unknown_category["category"], CombatLogProvider.CATEGORY_GENERAL)
	EventBus.publish(&"combat_log", {"text": "", "category": &"combat"})
	EventBus.publish(&"combat_log", {"text": "No known category", "category": &"mystery"})
	assert_eq(provider.get_last_entry()["category"], CombatLogProvider.CATEGORY_GENERAL)
	var long_text: String = "x".repeat(400)
	var truncated: Dictionary = provider.add_entry(long_text)
	assert_eq(String(truncated["text"]).length(), CombatLogProvider.MAX_TEXT_LENGTH)
	assert_true(String(truncated["text"]).ends_with("..."))


func test_format_event_is_null_safe_for_every_topic() -> void:
	for topic: StringName in CombatLogProvider.SUBSCRIBED_TOPICS:
		var formatted: Dictionary = CombatLogProvider.format_event(topic, {})
		if topic == &"combat_log":
			assert_eq(String(formatted.get("text", "")), "")
			continue
		assert_greater(float(String(formatted.get("text", "")).length()), 0.0, "empty payload still formats for %s" % String(topic))
		assert_true(CombatLogProvider.CATEGORIES.has(formatted.get("category", &"") as StringName))
	var unknown: Dictionary = CombatLogProvider.format_event(&"mystery_topic", {})
	assert_eq(String(unknown["text"]), "mystery_topic event")
	assert_eq(unknown["category"], CombatLogProvider.CATEGORY_GENERAL)
	var cast_on_position: Dictionary = CombatLogProvider.format_event(&"ability_cast", {"caster_id": 2, "target_id": Vector3(1, 0, 2), "ability_id": &"ability.blink"})
	assert_true(String(cast_on_position["text"]).contains("at (1, 2)"), String(cast_on_position["text"]))
	var negative_multiplier: Dictionary = CombatLogProvider.format_event(&"combat_hit", {"attacker_id": 1, "target_id": 2, "damage": 10.0, "matrix_multiplier": 0.75})
	assert_true(String(negative_multiplier["text"]).contains("x0.75"), String(negative_multiplier["text"]))


func test_detach_stops_entries_until_reattached() -> void:
	var provider := CombatLogProvider.new()
	provider.detach()
	EventBus.publish(&"combat_log", {"text": "Ignored while detached", "category": &"general"})
	assert_eq(provider.get_count(), 0)
	provider.attach()
	EventBus.publish(&"combat_log", {"text": "Received", "category": &"general"})
	assert_eq(provider.get_count(), 1)
	assert_eq(String(provider.get_last_entry()["text"]), "Received")
	provider.detach()
