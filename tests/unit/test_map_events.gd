extends "res://tests/framework/test_case.gd"
## Tests for MapEventDefinition data + deterministic seeded MapEventScheduler.

const EXPECTED_EVENT_IDS: Array[StringName] = [
	&"event.bandit_raid", &"event.drought", &"event.flood", &"event.storm", &"event.trade_caravan",
]

var _started_payloads: Array[Dictionary] = []
var _ended_payloads: Array[Dictionary] = []


func before_each() -> void:
	EventBus.reset()
	_started_payloads.clear()
	_ended_payloads.clear()
	EventBus.subscribe(&"map_event_started", func(payload: Dictionary) -> void: _started_payloads.append(payload))
	EventBus.subscribe(&"map_event_ended", func(payload: Dictionary) -> void: _ended_payloads.append(payload))


func after_each() -> void:
	EventBus.reset()


func test_event_definitions_load_validate_and_cover_charter_kinds() -> void:
	var definitions: Array[MapEventDefinition] = WorldSimService.load_event_definitions()
	assert_eq(definitions.size(), 5, "bandit raid, caravan + drought/flood/storm")
	var ids: Array[StringName] = []
	var kinds: Array[StringName] = []
	for definition: MapEventDefinition in definitions:
		assert_not_null(definition)
		if definition == null:
			continue
		assert_eq(definition.validate().size(), 0, "%s validates: %s" % [String(definition.event_id), str(definition.validate())])
		assert_true(definition.is_valid())
		assert_true(definition is ContentResource, "extends ContentResource")
		assert_true(definition is BaseResource)
		assert_true(definition.enabled)
		assert_eq(definition.get_resource_id(), definition.event_id)
		assert_eq(definition.get_content_kind(), &"event")
		assert_eq(definition.get_event_kind(), definition.event_kind)
		assert_false(definition.display_name.strip_edges().is_empty())
		assert_greater(definition.weight, 0.0)
		assert_greater(definition.duration_seconds, 0.0)
		assert_false(definition.effects.is_empty(), "effects declared")
		assert_true(definition.description.strip_edges().length() > 0)
		ids.append(definition.event_id)
		if not kinds.has(definition.event_kind):
			kinds.append(definition.event_kind)
	_sort_names(ids)
	assert_eq(ids, [&"event.bandit_raid", &"event.drought", &"event.flood", &"event.storm", &"event.trade_caravan"])
	_sort_names(kinds)
	assert_eq(kinds, [&"bandit_raid", &"drought", &"flood", &"storm", &"trade_caravan"])
	var bandit: MapEventDefinition = load("res://data/events/event_bandit_raid.tres") as MapEventDefinition
	assert_false(bandit.is_disaster(), "bandit raid is not a natural disaster")
	assert_eq(bandit.get_event_kind(), MapEventDefinition.KIND_BANDIT_RAID)
	assert_true(bandit.effects.has("unit_count") and bandit.effects.has("reward_gold"))
	var caravan: MapEventDefinition = load("res://data/events/event_trade_caravan.tres") as MapEventDefinition
	assert_false(caravan.is_disaster())
	assert_true(caravan.get_effects().has("price_bonus_multiplier"))
	for disaster_id: String in ["event_drought", "event_flood", "event_storm"]:
		var disaster: MapEventDefinition = load("res://data/events/%s.tres" % disaster_id) as MapEventDefinition
		assert_not_null(disaster)
		if disaster != null:
			assert_true(disaster.is_disaster(), "%s is a natural disaster" % disaster_id)
			assert_true(disaster.has_tag(&"disaster"))
	var drought: MapEventDefinition = load("res://data/events/event_drought.tres") as MapEventDefinition
	assert_true(drought.effects.has("food_consumption_multiplier"))
	var flood: MapEventDefinition = load("res://data/events/event_flood.tres") as MapEventDefinition
	assert_true(flood.effects.has("move_speed_multiplier") and flood.effects.has("ford_speed_multiplier"))
	var storm: MapEventDefinition = load("res://data/events/event_storm.tres") as MapEventDefinition
	assert_true(storm.effects.has("vision_range_multiplier") and storm.effects.has("fire_damage_multiplier"))


func test_event_definition_validation_rejects_bad_input() -> void:
	var definition := MapEventDefinition.new()
	assert_true(definition.validate().size() > 0, "empty definition invalid")
	definition.event_id = &"event.test"
	definition.display_name = "Test"
	definition.event_kind = MapEventDefinition.KIND_BANDIT_RAID
	definition.effects = {"unit_count": 1}
	assert_true(definition.is_valid(), "minimal event valid: %s" % str(definition.validate()))
	definition.event_id = &"raid.test"
	assert_false(definition.is_valid(), "event id prefix required")
	definition.event_id = &"event.test"
	definition.event_kind = &"meteor"
	assert_false(definition.is_valid(), "unknown kind rejected")
	definition.event_kind = MapEventDefinition.KIND_FLOOD
	definition.duration_seconds = 0.0
	assert_false(definition.is_valid(), "zero duration rejected")
	definition.duration_seconds = 10.0
	definition.cooldown_seconds = -1.0
	assert_false(definition.is_valid(), "negative cooldown rejected")
	definition.cooldown_seconds = 0.0
	definition.min_start_seconds = -1.0
	assert_false(definition.is_valid(), "negative min start rejected")
	definition.min_start_seconds = 0.0
	definition.spawn_radius = -1.0
	assert_false(definition.is_valid(), "negative spawn radius rejected")
	definition.spawn_radius = 1.0
	definition.effects = {}
	assert_false(definition.is_valid(), "empty effects rejected")
	definition.effects = {"move_speed_multiplier": -0.5}
	assert_false(definition.is_valid(), "negative effect rejected")
	definition.effects = {"move_speed_multiplier": 0.9}
	definition.weight = -1.0
	assert_false(definition.is_valid(), "negative weight rejected")


func test_scheduler_starts_and_ends_events_with_bus_topics() -> void:
	var scheduler := MapEventScheduler.new()
	var options: Dictionary = _options(303)
	options["first_delay_seconds"] = 25.0
	options["min_interval_seconds"] = 10.0
	options["max_interval_seconds"] = 10.0
	scheduler.configure(WorldSimService.load_event_definitions(), options)
	assert_true(scheduler.is_configured())
	assert_false(scheduler.has_active_event())
	assert_eq(scheduler.get_time_until_next_event(), 25.0)
	scheduler.advance(24.0)
	assert_false(scheduler.has_active_event(), "no event before first delay")
	assert_eq(_started_payloads.size(), 0)
	scheduler.advance(1.0)
	assert_true(scheduler.has_active_event(), "event starts at first delay")
	assert_eq(scheduler.get_started_count(), 1)
	assert_eq(_started_payloads.size(), 1, "map_event_started published once")
	var started: Dictionary = _started_payloads[0]
	var active_id: StringName = StringName(started["event_id"])
	assert_true(EXPECTED_EVENT_IDS.has(active_id))
	assert_eq(scheduler.get_active_event_id(), active_id)
	assert_eq(started["kind"], scheduler.get_active_kind())
	assert_true(started["position"] is Vector3)
	var bounds: Rect2 = options["bounds"] as Rect2
	var position: Vector3 = started["position"] as Vector3
	assert_true(bounds.has_point(Vector2(position.x, position.z)), "event position stays inside bounds")
	var payload: Dictionary = started["payload"] as Dictionary
	assert_true(payload.has("effects") and payload.has("disaster") and payload.has("anchor") and payload.has("display_name"))
	assert_false((payload["effects"] as Dictionary).is_empty(), "started payload carries the event effects")
	assert_almost_eq(scheduler.get_active_remaining() + scheduler.get_active_elapsed(), _definition_duration(scheduler, active_id), 0.0001)
	assert_greater(scheduler.get_active_remaining(), 0.0)
	scheduler.advance(scheduler.get_active_remaining() - 0.5)
	assert_true(scheduler.has_active_event(), "still active before expiry")
	assert_eq(_ended_payloads.size(), 0)
	scheduler.advance(0.5)
	assert_false(scheduler.has_active_event(), "event ended at expiry")
	assert_eq(scheduler.get_ended_count(), 1)
	assert_eq(_ended_payloads.size(), 1, "map_event_ended published once")
	assert_eq(_ended_payloads[0]["event_id"], active_id)
	assert_eq(_ended_payloads[0]["reason"], &"expired")
	assert_greater(scheduler.get_cooldown(active_id), 0.0, "cooldown starts after the event ends")
	scheduler.advance(10.0)
	assert_true(scheduler.has_active_event(), "next event starts after interval")
	assert_eq(_started_payloads.size(), 2)
	assert_eq(scheduler.get_started_count(), 2)


func test_scheduler_is_deterministic_for_same_seed() -> void:
	var first: Array[Dictionary] = _simulate(4242, 400.0)
	var second: Array[Dictionary] = _simulate(4242, 400.0)
	assert_eq(first.size(), second.size())
	assert_greater(float(first.size()), 1.0, "multiple events occur over 400s")
	for index: int in range(first.size()):
		assert_eq(first[index]["event_id"], second[index]["event_id"], "same event id at step %d" % index)
		assert_eq(first[index]["position"], second[index]["position"], "same position at step %d" % index)
	var other: Array[Dictionary] = _simulate(9999, 400.0)
	var differs: bool = other.size() != first.size()
	if not differs:
		for index: int in range(first.size()):
			if first[index]["event_id"] != other[index]["event_id"] or first[index]["position"] != other[index]["position"]:
				differs = true
	assert_true(differs, "a different seed changes the sequence")


func test_scheduler_honours_min_start_cooldown_and_non_repeatable() -> void:
	var late := MapEventDefinition.new()
	late.event_id = &"event.late"
	late.display_name = "Late"
	late.event_kind = MapEventDefinition.KIND_STORM
	late.effects = {"vision_range_multiplier": 0.85}
	late.min_start_seconds = 30.0
	late.duration_seconds = 10.0
	late.cooldown_seconds = 40.0
	var once := MapEventDefinition.new()
	once.event_id = &"event.once"
	once.display_name = "Once"
	once.event_kind = MapEventDefinition.KIND_TRADE_CARAVAN
	once.effects = {"price_bonus_multiplier": 1.1}
	once.min_start_seconds = 0.0
	once.duration_seconds = 10.0
	once.cooldown_seconds = 0.0
	once.repeatable = false
	var zero_weight := MapEventDefinition.new()
	zero_weight.event_id = &"event.zero"
	zero_weight.display_name = "Zero"
	zero_weight.event_kind = MapEventDefinition.KIND_BANDIT_RAID
	zero_weight.effects = {"unit_count": 1}
	zero_weight.weight = 0.0
	var scheduler := MapEventScheduler.new()
	var options: Dictionary = _options(7)
	options["first_delay_seconds"] = 1.0
	options["min_interval_seconds"] = 1.0
	options["max_interval_seconds"] = 1.0
	options["retry_delay_seconds"] = 1.0
	scheduler.configure([late, once, zero_weight], options)
	scheduler.advance(1.0)
	assert_true(scheduler.has_active_event(), "eligible event starts at first delay; zero weight excluded")
	assert_eq(scheduler.get_active_event_id(), &"event.once", "only the min_start=0 event is eligible at t=1")
	scheduler.advance(10.0)
	assert_false(scheduler.has_active_event(), "event expires after its duration")
	assert_eq(scheduler.get_cooldown(&"event.once"), 0.0, "zero cooldown clears")
	scheduler.advance(18.0)
	assert_false(scheduler.has_active_event(), "no eligible event before late.min_start (t=29)")
	assert_almost_eq(scheduler.get_time_until_next_event(), 1.0, 0.0001, "retry delay scheduled")
	scheduler.advance(1.0)
	assert_true(scheduler.has_active_event(), "late event eligible at t=30")
	assert_eq(scheduler.get_active_event_id(), &"event.late")
	scheduler.advance(10.0)
	assert_false(scheduler.has_active_event())
	assert_almost_eq(scheduler.get_cooldown(&"event.late"), 40.0, 0.0001, "cooldown recorded")
	scheduler.advance(1.0)
	assert_false(scheduler.has_active_event(), "no eligible event during cooldown")
	assert_almost_eq(scheduler.get_cooldown(&"event.late"), 39.0, 0.0001)
	scheduler.advance(10.0)
	assert_almost_eq(scheduler.get_cooldown(&"event.late"), 29.0, 0.0001, "cooldown ticks with advance")
	for _step: int in range(40):
		scheduler.advance(1.0)
		if scheduler.has_active_event():
			break
	assert_true(scheduler.has_active_event(), "events resume after cooldown")
	assert_eq(scheduler.get_active_event_id(), &"event.late", "non-repeatable event never returns")
	assert_eq(scheduler.get_started_count(), 3, "once + late + late after cooldown")


func test_force_start_force_end_effect_multipliers_and_snapshot() -> void:
	var scheduler := MapEventScheduler.new()
	var options: Dictionary = _options(55)
	options["first_delay_seconds"] = 999.0
	scheduler.configure(WorldSimService.load_event_definitions(), options)
	assert_eq(scheduler.force_start(&"event.missing").size(), 0, "unknown event rejected")
	var started: Dictionary = scheduler.force_start(&"event.drought", Vector3(1.0, 0.0, 2.0))
	assert_false(started.is_empty(), "forced event starts immediately")
	assert_eq(started["event_id"], &"event.drought")
	assert_eq(started["kind"], &"drought")
	assert_eq(started["position"], Vector3(1.0, 0.0, 2.0), "position override honoured")
	assert_eq(_started_payloads.size(), 1)
	assert_eq(scheduler.force_start(&"event.flood").size(), 0, "only one active event at a time")
	assert_true(scheduler.has_active_event())
	var multipliers: Dictionary = scheduler.get_active_effect_multipliers()
	assert_almost_eq(float(multipliers.get("food_consumption", 1.0)), 1.2, 0.0001, "drought food consumption x1.2")
	assert_almost_eq(float(multipliers.get("gather_rate", 1.0)), 0.9, 0.0001)
	assert_eq(multipliers.has("move_speed"), false, "only declared effects are mapped")
	assert_true(scheduler.force_end_active(&"cleared"))
	assert_false(scheduler.has_active_event())
	assert_false(scheduler.force_end_active(), "nothing left to end")
	assert_eq(_ended_payloads.size(), 1)
	assert_eq(_ended_payloads[0]["reason"], &"cleared")
	assert_eq(scheduler.get_active_effect_multipliers().size(), 0)
	assert_greater(scheduler.get_cooldown(&"event.drought"), 0.0, "early end still applies cooldown")
	var storm: Dictionary = scheduler.force_start(&"event.storm", Vector3.ZERO)
	assert_false(storm.is_empty())
	var storm_multipliers: Dictionary = scheduler.get_active_effect_multipliers()
	assert_almost_eq(float(storm_multipliers.get("vision_range", 1.0)), 0.85, 0.0001)
	assert_almost_eq(float(storm_multipliers.get("ranged_range", 1.0)), 0.85, 0.0001)
	assert_almost_eq(float(storm_multipliers.get("fire_damage", 1.0)), 0.6, 0.0001)
	assert_almost_eq(float(storm_multipliers.get("move_speed", 1.0)), 0.9, 0.0001)
	var snapshot: Dictionary = scheduler.get_state_snapshot()
	assert_eq(snapshot["seed"], 55)
	assert_eq((snapshot["active"] as Dictionary)["event_id"], &"event.storm")
	assert_almost_eq(float(snapshot["elapsed"]), 0.0, 0.0001)
	assert_eq(scheduler.get_seed(), 55)
	assert_eq(scheduler.get_active_remaining(), 40.0)
	scheduler.advance(0.0)
	scheduler.advance(-1.0)
	assert_almost_eq(scheduler.get_active_remaining(), 40.0, 0.0001, "non-positive delta ignored")


func test_unconfigured_scheduler_is_safe() -> void:
	var scheduler := MapEventScheduler.new()
	assert_false(scheduler.is_configured())
	scheduler.advance(100.0)
	assert_false(scheduler.has_active_event())
	assert_eq(scheduler.get_event_ids().size(), 0)
	assert_eq(scheduler.force_start(&"event.storm").size(), 0)
	assert_eq(scheduler.get_active_event().size(), 0)
	assert_eq(scheduler.get_active_effect_multipliers().size(), 0)
	assert_eq(scheduler.get_time_until_next_event(), MapEventScheduler.DEFAULT_FIRST_DELAY_SECONDS)


func _options(seed_value: int) -> Dictionary:
	return {
		"seed": seed_value,
		"bounds": Rect2(-16.0, -14.0, 32.0, 28.0),
		"first_delay_seconds": 5.0,
		"min_interval_seconds": 10.0,
		"max_interval_seconds": 20.0,
	}


func _simulate(seed_value: int, total_seconds: float) -> Array[Dictionary]:
	var scheduler := MapEventScheduler.new()
	scheduler.configure(WorldSimService.load_event_definitions(), _options(seed_value))
	var events: Array[Dictionary] = []
	var previous_id: StringName = &""
	var steps: int = int(total_seconds / 0.5)
	for _step: int in range(steps):
		scheduler.advance(0.5)
		if scheduler.has_active_event() and scheduler.get_active_event_id() != previous_id:
			events.append({
				"event_id": scheduler.get_active_event_id(),
				"kind": scheduler.get_active_kind(),
				"position": scheduler.get_active_event()["position"],
			})
		previous_id = scheduler.get_active_event_id() if scheduler.has_active_event() else &""
	return events


func _sort_names(names: Array[StringName]) -> void:
	names.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b)
	)


func _definition_duration(_scheduler: MapEventScheduler, event_id: StringName) -> float:
	for definition: MapEventDefinition in WorldSimService.load_event_definitions():
		if definition.event_id == event_id:
			return definition.duration_seconds
	return 0.0
