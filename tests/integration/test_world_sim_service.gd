extends "res://tests/framework/test_case.gd"
## Integration tests for WorldSimService: auto-loaded data, weather/season
## transitions, terrain + weather + event stat stacking, trade, diplomacy and
## all seven EventBus topics observed while driving the service.

var _topics: Dictionary = {}
var _weather_signal_count: int = 0
var _started_signal: Array[Dictionary] = []
var _route_signals: Array[StringName] = []
var _diplomacy_signals: Array[String] = []


func before_each() -> void:
	EventBus.reset()
	_topics.clear()
	_weather_signal_count = 0
	_started_signal.clear()
	_route_signals.clear()
	_diplomacy_signals.clear()
	for topic: StringName in [
		&"weather_changed", &"season_changed", &"terrain_effect_applied",
		&"trade_route_updated", &"diplomacy_changed", &"map_event_started", &"map_event_ended",
	]:
		_topics[topic] = []
		EventBus.subscribe(topic, func(payload: Dictionary) -> void: (_topics[topic] as Array).append(payload))


func after_each() -> void:
	EventBus.reset()


func test_configure_auto_loads_data_and_builds_snapshot() -> void:
	var map: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	var service := WorldSimService.new()
	assert_false(service.is_configured())
	service.configure({"map_definition": map})
	assert_true(service.is_configured())
	assert_eq(service.get_seed(), map.terrain_seed, "seed defaults to the map seed")
	assert_eq(service.get_map_definition(), map)
	assert_eq(service.get_weather_cycle().get_season_count(), 4)
	assert_eq(service.get_weather_cycle().get_weather_ids().size(), 5)
	assert_eq(service.get_event_scheduler().get_event_ids().size(), 5)
	assert_eq(service.get_current_season(), &"season.spring")
	assert_eq(service.get_current_weather(), &"weather.clear")
	assert_almost_eq(service.get_gather_rate_multiplier(), 1.05, 0.0001, "spring gather bonus")
	assert_almost_eq(service.get_vision_multiplier(), 1.0, 0.0001)
	assert_almost_eq(service.get_ranged_range_multiplier(), 1.0, 0.0001)
	assert_almost_eq(service.get_fire_damage_multiplier(), 1.0, 0.0001)
	assert_almost_eq(service.get_move_speed_multiplier(), 1.0, 0.0001)
	assert_almost_eq(service.get_food_consumption_multiplier(), 1.0, 0.0001)
	assert_eq((_topics[&"weather_changed"] as Array).size(), 0, "configure alone publishes nothing until start()")
	var snapshot: Dictionary = service.get_state_snapshot()
	assert_eq(snapshot["seed"], map.terrain_seed)
	assert_true(snapshot.has("weather") and snapshot.has("events") and snapshot.has("diplomacy") and snapshot.has("trade_routes"))
	assert_true((snapshot["active_modifiers"] as Dictionary).has("move_speed"))


func test_weather_and_season_topics_published_on_start_and_advance() -> void:
	var service := _make_service({
		"start_season": &"season.summer", "start_weather": &"weather.clear",
		"season_duration_seconds": 20.0, "weather_duration_seconds": 5.0, "weather_seed": 2024,
		"first_event_delay_seconds": 999.0,
	})
	service.weather_changed.connect(_on_service_weather)
	service.start()
	assert_eq((_topics[&"season_changed"] as Array).size(), 1)
	assert_eq((_topics[&"weather_changed"] as Array).size(), 1)
	var first_weather: Dictionary = (_topics[&"weather_changed"] as Array)[0] as Dictionary
	assert_eq(first_weather["weather_id"], &"weather.clear")
	assert_eq(first_weather["season"], &"season.summer")
	assert_almost_eq(float((first_weather["modifiers"] as Dictionary)["ranged_range"]), 1.0, 0.0001)
	assert_eq(_weather_signal_count, 1, "service forwards weather_changed signal")
	service.advance(5.0)
	assert_eq((_topics[&"weather_changed"] as Array).size(), 2, "forced 5s weather duration rolls a new weather")
	var second_weather_id: StringName = ((_topics[&"weather_changed"] as Array)[1] as Dictionary)["weather_id"] as StringName
	assert_true(second_weather_id != &"weather.clear", "new weather differs from clear")
	assert_eq(service.get_current_weather(), second_weather_id)
	assert_eq(_weather_signal_count, 2)
	service.advance(15.0)
	assert_eq(service.get_current_season(), &"season.autumn")
	assert_eq((_topics[&"season_changed"] as Array).size(), 2)
	var second_season: Dictionary = (_topics[&"season_changed"] as Array)[1] as Dictionary
	assert_eq(second_season["index"], 2)
	assert_eq(second_season["season"], &"season.autumn")
	service.advance(-5.0)
	assert_eq((_topics[&"season_changed"] as Array).size(), 2, "negative delta ignored")
	service.advance(0.0)
	assert_eq((_topics[&"weather_changed"] as Array).size(), service.get_weather_cycle().get_weather_roll_count() + 1)


func test_rain_and_winter_modifiers_stack_in_service_modifiers() -> void:
	var service := _make_service({
		"start_season": &"season.summer", "start_weather": &"weather.clear",
		"first_event_delay_seconds": 999.0,
	})
	service.start()
	service.get_weather_cycle().set_weather(&"weather.rain")
	assert_almost_eq(service.get_ranged_range_multiplier(), 0.85, 0.0001, "rain ranged range 0.85")
	assert_almost_eq(service.get_fire_damage_multiplier(), 0.75, 0.0001, "rain fire damage 0.75")
	assert_almost_eq(service.get_move_speed_multiplier(), 0.95, 0.0001)
	service.get_weather_cycle().set_season(&"season.winter")
	assert_almost_eq(service.get_food_consumption_multiplier(), 1.25, 0.0001, "winter food consumption up")
	assert_almost_eq(service.get_move_speed_multiplier(), 0.85 * 0.95, 0.0001, "winter x rain move speed")
	assert_almost_eq(service.get_ranged_range_multiplier(), 0.85, 0.0001, "weather survives season change")
	service.get_weather_cycle().set_weather(&"weather.fog")
	assert_almost_eq(service.get_vision_multiplier(), 0.6, 0.0001, "fog cuts vision to 0.6")
	var payload: Dictionary = (_topics[&"weather_changed"] as Array)[(_topics[&"weather_changed"] as Array).size() - 1] as Dictionary
	assert_eq(payload["season"], &"season.winter")
	assert_almost_eq(float((payload["modifiers"] as Dictionary)["vision_range"]), 0.6, 0.0001)
	assert_almost_eq(float((payload["modifiers"] as Dictionary)["food_consumption"]), 1.25, 0.0001, "payload modifiers combine season x weather")


func test_active_disaster_event_multipliers_layer_onto_weather() -> void:
	var service := _make_service({
		"start_season": &"season.summer", "start_weather": &"weather.clear",
		"weather_duration_seconds": 500.0, "first_event_delay_seconds": 999.0,
	})
	service.map_event_started.connect(_on_service_event_started)
	service.start()
	var started: Dictionary = service.get_event_scheduler().force_start(&"event.storm", Vector3(2.0, 0.0, 3.0))
	assert_false(started.is_empty())
	assert_eq((_topics[&"map_event_started"] as Array).size(), 1)
	assert_eq(_started_signal.size(), 1, "service forwards map_event_started signal")
	assert_eq(_started_signal[0]["event_id"], &"event.storm")
	var started_payload: Dictionary = (_topics[&"map_event_started"] as Array)[0] as Dictionary
	assert_eq(started_payload["event_id"], &"event.storm")
	assert_eq(started_payload["kind"], &"storm")
	assert_eq(started_payload["position"], Vector3(2.0, 0.0, 3.0))
	assert_true((started_payload["payload"] as Dictionary).has("effects"))
	assert_almost_eq(service.get_vision_multiplier(), 0.85, 0.0001, "storm event cuts vision")
	assert_almost_eq(service.get_fire_damage_multiplier(), 0.6, 0.0001, "storm event cuts fire damage")
	assert_almost_eq(service.get_move_speed_multiplier(), 0.9, 0.0001)
	service.get_weather_cycle().set_weather(&"weather.rain")
	assert_almost_eq(service.get_move_speed_multiplier(), 0.95 * 0.9, 0.0001, "rain x storm stack")
	assert_almost_eq(service.get_fire_damage_multiplier(), 0.75 * 0.6, 0.0001)
	service.advance(40.0)
	assert_false(service.get_event_scheduler().has_active_event(), "storm expires after 40s")
	assert_eq((_topics[&"map_event_ended"] as Array).size(), 1)
	assert_eq(((_topics[&"map_event_ended"] as Array)[0] as Dictionary)["event_id"], &"event.storm")
	assert_almost_eq(service.get_vision_multiplier(), 0.9, 0.0001, "base vision restored after storm (rain only)")
	assert_almost_eq(service.get_fire_damage_multiplier(), 0.75, 0.0001)


func test_terrain_effect_applied_topic_and_entity_modifier_stacking() -> void:
	var service := _make_service({
		"start_season": &"season.summer", "start_weather": &"weather.clear",
		"first_event_delay_seconds": 999.0,
	})
	service.start()
	var map: MapDefinition = service.get_map_definition()
	var forest_center: Vector2 = map.forest_centers[0]
	var forest_position := Vector3(forest_center.x, 0.0, forest_center.y)
	var stats: Dictionary = {"move_speed": 4.0, "attack_range": 8.0, "attack_damage": 20.0, "vision_range": 10.0}
	var forest_result: Dictionary = service.apply_entity_modifiers(77, forest_position, stats)
	assert_eq(forest_result["zone"], &"forest")
	assert_almost_eq(float(forest_result["move_speed"]), 4.0 * 0.9, 0.0001, "forest undergrowth slow")
	assert_almost_eq(float(forest_result["stealth_factor"]), 0.5, 0.0001, "forest stealth factor")
	assert_almost_eq(float(forest_result["attack_range"]), 8.0, 0.0001, "no range bonus in forest")
	var terrain_payloads: Array = _topics[&"terrain_effect_applied"] as Array
	assert_eq(terrain_payloads.size(), 2, "forest publishes stealth + move effects")
	var effects_seen: Array[StringName] = []
	for payload: Dictionary in terrain_payloads:
		assert_eq(payload["entity_id"], 77)
		assert_eq(payload["zone"], &"forest")
		assert_eq(payload["position"], forest_position)
		assert_true((payload["tags"] as Array).has(&"concealed"))
		effects_seen.append(payload["effect"] as StringName)
	assert_true(effects_seen.has(&"forest_stealth") and effects_seen.has(&"forest_move"))
	service.get_weather_cycle().set_weather(&"weather.rain")
	var ranged_fire: Dictionary = service.apply_entity_modifiers(78, forest_position, {
		"move_speed": 4.0, "attack_range": 8.0, "attack_damage": 20.0, "vision_range": 10.0, "damage_type": &"fire",
	})
	assert_almost_eq(float(ranged_fire["attack_range"]), 8.0 * 0.85, 0.0001, "rain reduces ranged range")
	assert_almost_eq(float(ranged_fire["attack_damage"]), 20.0 * 0.75, 0.0001, "rain reduces fire damage")
	assert_almost_eq(float(ranged_fire["move_speed"]), 4.0 * 0.9 * 0.95, 0.0001, "forest x rain move speed")
	assert_almost_eq(float(ranged_fire["vision_range"]), 10.0 * 0.9, 0.0001, "rain cuts vision")
	var ford: Vector2 = map.ford_points[0]
	var ford_result: Dictionary = service.apply_entity_modifiers(79, Vector3(ford.x, 0.0, ford.y), stats)
	assert_eq(ford_result["zone"], &"ford")
	assert_almost_eq(float(ford_result["move_speed"]), 4.0 * 0.8 * 0.95, 0.0001, "ford slow x rain")
	var open_before: int = terrain_payload_count()
	var spawn: Vector3 = map.spawn_position
	var open_result: Dictionary = service.apply_terrain_effect(80, Vector3(spawn.x, 0.0, spawn.z))
	assert_eq(open_result["zone"], &"open")
	assert_eq(terrain_payload_count(), open_before, "open ground has no effects to publish")


func test_trade_route_via_service_publishes_topic() -> void:
	var service := _make_service({"first_event_delay_seconds": 999.0})
	service.trade_route_updated.connect(_on_service_route)
	var network: TradeNetwork = service.get_trade_network()
	var registered: bool = network.register_route(
		&"route.service_test",
		{"node_id": &"market_a", "kind": &"market", "position": Vector2(-3.0, 0.0)},
		{"node_id": &"dock_b", "kind": &"dock", "position": Vector2(6.0, 1.0)},
		[&"gold"],
		{"price_bonus": 1.15}
	)
	assert_true(registered)
	assert_eq((_topics[&"trade_route_updated"] as Array).size(), 1)
	assert_eq(_route_signals, [&"route.service_test"], "service forwards trade_route_updated signal")
	var payload: Dictionary = (_topics[&"trade_route_updated"] as Array)[0] as Dictionary
	assert_eq(payload["route_id"], &"route.service_test")
	assert_almost_eq(float(payload["price_multiplier"]), 1.15, 0.0001)
	assert_eq(payload["goods"], [&"gold"])
	var count_before: int = (_topics[&"trade_route_updated"] as Array).size()
	service.advance(3.0)
	assert_greater(float((_topics[&"trade_route_updated"] as Array).size() - count_before), 0.0, "advance publishes price updates")
	assert_true(network.record_trade(&"route.service_test", &"gold", 8, TradeNetwork.TRADE_BUY))
	var last: Dictionary = (_topics[&"trade_route_updated"] as Array)[(_topics[&"trade_route_updated"] as Array).size() - 1] as Dictionary
	assert_eq(last["event"], &"buy", "trade pressure publishes trade event")
	assert_true(float(last["price_multiplier"]) > 1.15, "buying raised the price above bonus baseline")


func test_diplomacy_via_service_publishes_topic_and_shares_vision() -> void:
	var service := _make_service({"first_event_delay_seconds": 999.0})
	var diplomacy: DiplomacyState = service.get_diplomacy()
	service.diplomacy_changed.connect(_on_service_diplomacy)
	assert_true(diplomacy.set_state(1, 2, DiplomacyState.STATE_ALLY))
	assert_eq((_topics[&"diplomacy_changed"] as Array).size(), 1)
	assert_eq(_diplomacy_signals, ["1-2-ally"], "service forwards diplomacy_changed signal")
	var payload: Dictionary = (_topics[&"diplomacy_changed"] as Array)[0] as Dictionary
	assert_eq(payload["player_id"], 1)
	assert_eq(payload["other_player_id"], 2)
	assert_eq(payload["state"], &"ally")
	assert_true(diplomacy.are_allied(1, 2))
	assert_eq(diplomacy.get_vision_sources(1), [1, 2], "allied vision sharing")
	var inventories: Dictionary = {1: ResourceInventory.new(0, 0, 80, 0), 2: ResourceInventory.new(0, 0, 0, 0)}
	var tribute: Dictionary = diplomacy.send_tribute(1, 2, inventories, {"gold": 30})
	assert_true(bool(tribute["ok"]))
	assert_eq((inventories[2] as ResourceInventory).get_amount(&"gold"), 30)
	assert_eq((_topics[&"diplomacy_changed"] as Array).size(), 2, "tribute publishes diplomacy_changed with event=tribute_sent")
	assert_true(diplomacy.set_state(1, 2, DiplomacyState.STATE_ENEMY))
	assert_eq((_topics[&"diplomacy_changed"] as Array).size(), 3)
	assert_false(diplomacy.are_allied(1, 2))
	assert_false(diplomacy.are_allied(2, 1))
	assert_eq(diplomacy.get_vision_sources(1), [1])
	assert_eq(diplomacy.send_tribute(1, 2, inventories, {"gold": 10})["reason"], DiplomacyState.REASON_AT_WAR)


func test_full_simulation_publishes_all_seven_topics() -> void:
	var service := _make_service({
		"start_season": &"season.summer", "start_weather": &"weather.clear",
		"season_duration_seconds": 30.0, "weather_duration_seconds": 10.0, "weather_seed": 5,
		"first_event_delay_seconds": 2.0, "min_event_interval_seconds": 5.0, "max_event_interval_seconds": 5.0,
	})
	service.start()
	var map: MapDefinition = service.get_map_definition()
	var forest_center: Vector2 = map.forest_centers[0]
	service.apply_terrain_effect(1, Vector3(forest_center.x, 0.0, forest_center.y))
	service.get_trade_network().register_route(
		&"route.full_run",
		{"node_id": &"market_x", "kind": &"market"},
		{"node_id": &"dock_y", "kind": &"dock"},
		[&"food"]
	)
	service.get_diplomacy().set_state(1, 2, DiplomacyState.STATE_ENEMY)
	for _step: int in range(150):
		service.advance(1.0)
		if service.get_event_scheduler().get_ended_count() >= 1 and service.get_weather_cycle().get_season_advance_count() >= 1:
			break
	assert_true(service.get_event_scheduler().get_started_count() >= 1, "scheduled event started")
	assert_true(service.get_event_scheduler().get_ended_count() >= 1, "scheduled event ended")
	for topic: StringName in _topics.keys():
		assert_greater(float((_topics[topic] as Array).size()), 0.0, "topic %s was published" % String(topic))
	var snapshot: Dictionary = service.get_state_snapshot()
	assert_eq((snapshot["trade_routes"] as Array), [&"route.full_run"])
	assert_true((snapshot["events"] as Dictionary).has("active"))
	assert_true(service.get_weather_cycle().get_season_advance_count() >= 1, "season advanced during the run")


func test_reconfigure_replaces_domain_objects_and_is_safe_before_configure() -> void:
	var service := WorldSimService.new()
	service.advance(5.0)
	service.start()
	service.configure({"first_event_delay_seconds": 999.0})
	var first_network: TradeNetwork = service.get_trade_network()
	first_network.register_route(&"route.old", {"node_id": &"m", "kind": &"market"}, {"node_id": &"d", "kind": &"dock"})
	service.configure({"start_season": &"season.winter", "start_weather": &"weather.snowfall", "first_event_delay_seconds": 999.0})
	assert_eq(service.get_current_season(), &"season.winter")
	assert_eq(service.get_current_weather(), &"weather.snowfall")
	assert_eq(service.get_trade_network().get_route_ids().size(), 0, "reconfigure resets trade routes")
	assert_almost_eq(service.get_move_speed_multiplier(), 0.85 * 0.8, 0.0001, "winter x snowfall")
	assert_almost_eq(service.get_food_consumption_multiplier(), 1.25 * 1.15, 0.0001, "winter x snowfall food")
	service.start()
	assert_eq((_topics[&"season_changed"] as Array).size(), 1, "only the new cycle publishes after reconfigure")


func terrain_payload_count() -> int:
	return (_topics[&"terrain_effect_applied"] as Array).size()


func _on_service_weather(_weather_id: StringName, _season_id: StringName, _modifiers: Dictionary) -> void:
	_weather_signal_count += 1


func _on_service_event_started(event_id: StringName, kind: StringName, position: Vector3, payload: Dictionary) -> void:
	_started_signal.append({"event_id": event_id, "kind": kind, "position": position, "payload": payload})


func _on_service_route(route_id: StringName, _multiplier: float, _goods: Array[StringName]) -> void:
	_route_signals.append(route_id)


func _on_service_diplomacy(player_id: int, other_player_id: int, state: StringName) -> void:
	_diplomacy_signals.append("%d-%d-%s" % [player_id, other_player_id, state])


func _make_service(extra_options: Dictionary) -> WorldSimService:
	var map: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	var options: Dictionary = {"map_definition": map, "seed": 317}
	options.merge(extra_options, true)
	var service := WorldSimService.new()
	service.configure(options)
	return service
