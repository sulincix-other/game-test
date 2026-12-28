extends "res://tests/framework/test_case.gd"
## Pure rules and services for the cancel/refund/repair lifecycle:
## RepairRules math (cost fraction, rounding cap, speed), production queue paid
## cost snapshots/cancellation, technology research cancellation and the
## lifecycle additions to the network codec/intents.

const AGRICULTURE: StringName = &"tech.agriculture"


func _make_tech_service() -> TechnologyService:
	var service := TechnologyService.new()
	service.configure(TechnologyTree.new(SkirmishContentRegistry.get_technology_definitions()))
	service.set_auto_process(false)
	service.configure_player(1)
	service.configure_player(2)
	return service


func _free_service(service: TechnologyService) -> void:
	if service != null and is_instance_valid(service):
		service.free()


func test_repair_rules_cost_formula_rounding_cap_and_speed() -> void:
	var base: Dictionary = {"wood": 100, "stone": 50, "gold": 20}
	var half: Dictionary = RepairRules.repair_cost(base, 50.0, 100.0)
	assert_eq(int(half.get("wood", 0)), 25, "50% missing -> 25% of original cost (half of missing share)")
	assert_eq(int(half.get("stone", 0)), 13, "12.5 rounds up to 13")
	assert_eq(int(half.get("gold", 0)), 5, "5 cost exact")
	var full: Dictionary = RepairRules.repair_cost(base, 0.0, 100.0)
	assert_eq(int(full.get("wood", 0)), 50, "full repair costs 50% of original wood")
	assert_eq(int(full.get("stone", 0)), 25)
	assert_eq(int(full.get("gold", 0)), 10)
	for kind: String in ["wood", "stone", "gold"]:
		assert_less_equal(float(full.get(kind, 0)), float(base.get(kind, 0)), "repair cost never exceeds rebuild cost")
	assert_true(RepairRules.repair_cost(base, 100.0, 100.0).is_empty(), "full health costs nothing")
	assert_true(RepairRules.repair_cost({}, 50.0, 100.0).is_empty(), "free building stays free")
	assert_true(RepairRules.repair_cost(base, NAN, 100.0).is_empty(), "non-finite health rejected")
	var chip: Dictionary = RepairRules.repair_cost({"wood": 100}, 99.9, 100.0)
	assert_eq(int(chip.get("wood", 0)), 1, "any positive damage costs at least 1 of a priced kind")
	assert_false(RepairRules.is_damaged(100.0, 100.0), "full health is not damaged")
	assert_true(RepairRules.is_damaged(99.0, 100.0), "missing health is damaged")
	assert_false(RepairRules.is_damaged(100.0, 0.0), "invalid max health is not damaged")
	assert_almost_eq(RepairRules.missing_health(30.0, 100.0), 70.0)
	assert_almost_eq(RepairRules.missing_health(120.0, 100.0), 0.0, 0.001, "overheal clamps to 0 missing")
	assert_almost_eq(RepairRules.base_rate_per_second(1000.0, 20.0), 25.0, 0.001, "half the construction rate")
	assert_almost_eq(RepairRules.rate_per_second(1000.0, 20.0, 2.0), 50.0, 0.001, "crew build power stacks")
	assert_almost_eq(RepairRules.heal_for_delta(1000.0, 20.0, 2.0, 0.5), 25.0, 0.001)
	assert_almost_eq(RepairRules.estimate_seconds(1000.0, 20.0, 250.0, 1.0), 10.0, 0.001)
	assert_almost_eq(RepairRules.rate_per_second(1000.0, 0.0, 1.0), 0.0, 0.001, "invalid build time yields no healing")


func test_production_service_cancel_refund_snapshot_and_progression() -> void:
	var service := SkirmishProductionService.new()
	service.configure(SkirmishContentRegistry.get_unit_definitions())
	service.enqueue(77, &"unit.militia", 5.0, false, {"wood": 60})
	service.enqueue(77, &"unit.swordsman", 5.0, false, {"wood": 40, "gold": 20})
	assert_eq(service.get_entries(77)[0], {"unit_id": &"unit.militia", "is_drill": false}, "get_entries keeps its two-key contract")
	assert_eq(service.get_entries(77)[1], {"unit_id": &"unit.swordsman", "is_drill": false})
	assert_eq(service.get_entry_cost(77, -1), {"wood": 40, "gold": 20}, "last entry paid cost snapshot")
	assert_eq(service.get_entry_cost(77, 0), {"wood": 60}, "front entry paid cost snapshot")
	assert_eq(service.get_entry_cost(77, 5), {}, "invalid index returns empty cost")
	assert_eq(service.resolve_index(77, -1), 1, "negative index resolves to last")
	assert_eq(service.resolve_index(77, 9), -1, "out-of-range resolves to -1")
	assert_eq(service.advance(77, 2.5), &"", "front entry half done")
	assert_almost_eq(service.get_progress(77), 0.5, 0.001)
	var canceled_back: Dictionary = service.cancel_entry(77, 1)
	assert_true(bool(canceled_back.get("ok", false)), "later entry cancels")
	assert_eq(canceled_back.get("unit_id"), &"unit.swordsman")
	assert_eq(canceled_back.get("cost"), {"wood": 40, "gold": 20}, "returns stored paid cost")
	assert_false(bool(canceled_back.get("was_front", true)), "later entry is not the front")
	assert_eq(int(canceled_back.get("queue_length", -1)), 1)
	assert_almost_eq(service.get_progress(77), 0.5, 0.001, "canceling a later entry keeps active progress")
	var invalid: Dictionary = service.cancel_entry(77, 4)
	assert_false(bool(invalid.get("ok", true)), "invalid index rejected")
	assert_eq(invalid.get("reason"), &"invalid_index")
	assert_eq(service.get_queue_length(77), 1, "rejected cancel leaves the queue intact")
	# Active cancel resets progress and never spawns the canceled unit.
	service.enqueue(77, &"unit.archer", 5.0, false, {"wood": 30, "gold": 10})
	assert_eq(service.advance(77, 0.0), &"", "zero delta is ignored")
	var canceled_front: Dictionary = service.cancel_entry(77, 0)
	assert_true(bool(canceled_front.get("ok", false)), "front entry cancels")
	assert_true(bool(canceled_front.get("was_front", false)))
	assert_eq(canceled_front.get("unit_id"), &"unit.militia")
	assert_eq(canceled_front.get("cost"), {"wood": 60})
	assert_almost_eq(service.get_progress(77), 0.0, 0.001, "front cancel resets progress for the next entry")
	assert_eq(service.get_queue(77), [&"unit.archer"] as Array[StringName], "next entry becomes front")
	assert_eq(service.advance(77, 5.0), &"unit.archer", "next entry completes; canceled unit never spawns")
	var empty: Dictionary = service.cancel_entry(77, -1)
	assert_false(bool(empty.get("ok", true)), "empty queue rejects cancel")
	assert_eq(empty.get("reason"), &"empty_queue")
	# Drill entries refund their discounted paid snapshot.
	service.enqueue(88, &"unit.swordsman", 3.0, true, {"wood": 24, "gold": 12})
	assert_eq(service.get_entry_cost(88, 0), {"wood": 24, "gold": 12}, "drill paid cost stored separately")
	assert_eq(service.get_progress(88), 0.0, "empty/invalid progress reports 0")


func test_technology_service_cancel_research_refundable_restartable_state() -> void:
	var service: TechnologyService = _make_tech_service()
	var completed: Array[StringName] = [&"building.resource_camp"]
	var started: Dictionary = service.start_research(1, AGRICULTURE, completed)
	assert_true(bool(started.get("ok", false)), "agriculture starts")
	service.advance(4.0)
	assert_almost_eq(service.get_active_progress(1), 0.25, 0.001, "progress at 4/16 s")
	assert_eq(service.get_effect_multiplier(1, "gather_rate_multiplier"), 1.0, "no effect before completion")
	assert_eq(service.cancel_research(1, &"tech.masonry"), {"ok": false, "reason": &"not_in_progress"}, "wrong tech rejected")
	assert_eq(service.cancel_research(1, &"tech.unknown"), {"ok": false, "reason": &"unknown_tech"}, "unknown tech rejected")
	var canceled: Dictionary = service.cancel_research(1, AGRICULTURE)
	assert_true(bool(canceled.get("ok", false)), "active tech cancels")
	assert_eq(service.get_active_research(1), &"", "active research cleared")
	assert_almost_eq(service.get_active_progress(1), 0.0, 0.001, "progress reset")
	assert_almost_eq(service.get_active_remaining(1), 0.0, 0.001, "remaining cleared")
	assert_false(service.is_researched(1, AGRICULTURE), "canceled tech stays unresearched")
	assert_eq(service.get_effect_multiplier(1, "gather_rate_multiplier"), 1.0, "canceled research applies no effects")
	assert_eq(service.cancel_research(1, AGRICULTURE), {"ok": false, "reason": &"not_in_progress"}, "repeat cancel rejected")
	assert_eq(service.cancel_research(2, AGRICULTURE), {"ok": false, "reason": &"not_in_progress"}, "idle player rejected")
	var restarted: Dictionary = service.start_research(1, AGRICULTURE, completed)
	assert_true(bool(restarted.get("ok", false)), "canceled tech can restart immediately")
	service.advance(8.0)
	assert_almost_eq(service.get_active_progress(1), 0.5, 0.001, "restart begins from zero progress")
	service.advance(8.0 + 0.01)
	assert_true(service.is_researched(1, AGRICULTURE), "restarted research completes")
	assert_eq(service.cancel_research(1, AGRICULTURE), {"ok": false, "reason": &"already_researched"}, "completed tech cannot cancel")
	assert_almost_eq(service.get_effect_multiplier(1, "gather_rate_multiplier"), 1.15, 0.001, "completed research applies its effect")
	assert_false(service.is_researched(2, AGRICULTURE), "other player unaffected")
	_free_service(service)


func test_codec_and_intents_lifecycle_actions_strict_validation() -> void:
	var actions: Array = SkirmishCommandCodec.action_names()
	assert_eq(actions.size(), 38, "38-action allowlist")
	var canonical_cases: Array[Dictionary] = [
		{"request_id": 1, "action": &"cancel_construction", "building_entity_id": 12},
		{"request_id": 2, "action": &"cancel_production", "building_entity_id": 12, "index": 1},
		{"request_id": 3, "action": &"cancel_production", "building_entity_id": 12, "index": -1},
		{"request_id": 4, "action": &"cancel_research", "tech_id": &"tech.agriculture"},
		{"request_id": 5, "action": &"cancel_upgrade", "building_entity_id": 12},
		{"request_id": 6, "action": &"repair", "worker_ids": [3, 4] as Array[int], "building_entity_id": 12},
	]
	for raw: Dictionary in canonical_cases:
		var sanitized: Dictionary = SkirmishCommandCodec.sanitize(raw)
		assert_false(sanitized.is_empty(), "valid lifecycle request sanitizes: %s" % str(raw))
		assert_eq(SkirmishCommandCodec.sanitize(sanitized), sanitized, "canonical request re-sanitizes to itself")
	var defaulted: Dictionary = SkirmishCommandCodec.sanitize({
		"request_id": 9, "action": "cancel_production", "building_entity_id": 5,
	})
	assert_eq(int(defaulted.get("index", 99)), -1, "omitted production index defaults to -1 (last)")
	var invalid_cases: Array[Dictionary] = [
		{"action": &"cancel_construction"},
		{"action": &"cancel_construction", "building_entity_id": 0},
		{"action": &"cancel_construction", "building_entity_id": 5, "refund": {"wood": 50}},
		{"action": &"cancel_construction", "building_entity_id": 5, "player_id": 1},
		{"action": &"cancel_production", "building_entity_id": 5, "index": -2},
		{"action": &"cancel_production", "building_entity_id": 5, "index": 32},
		{"action": &"cancel_production", "building_entity_id": 5, "index": 1.5},
		{"action": &"cancel_production", "building_entity_id": 5, "unit_id": &"unit.worker"},
		{"action": &"cancel_research"},
		{"action": &"cancel_research", "tech_id": "bad id!"},
		{"action": &"cancel_research", "tech_id": &"tech.agriculture", "cost": {}},
		{"action": &"cancel_upgrade", "building_entity_id": -3},
		{"action": &"cancel_upgrade", "building_entity_id": 5, "target_id": &"building.x"},
		{"action": &"repair", "building_entity_id": 5},
		{"action": &"repair", "worker_ids": []},
		{"action": &"repair", "worker_ids": [1], "building_entity_id": 0},
		{"action": &"repair", "worker_ids": [1], "building_entity_id": 5, "owner": 1},
	]
	for fields: Dictionary in invalid_cases:
		var request: Dictionary = fields.duplicate(true)
		request["request_id"] = 10
		assert_true(SkirmishCommandCodec.sanitize(request).is_empty(), "invalid lifecycle payload rejected: %s" % str(fields))
	var intents: Array[Dictionary] = [
		NetworkMatchIntents.build_cancel_construction(12),
		NetworkMatchIntents.build_cancel_production(12),
		NetworkMatchIntents.build_cancel_production(12, 2),
		NetworkMatchIntents.build_cancel_research(&"tech.agriculture"),
		NetworkMatchIntents.build_cancel_upgrade(12),
		NetworkMatchIntents.build_repair([3, 4], 12),
	]
	for intent: Dictionary in intents:
		var request: Dictionary = NetworkMatchIntents.to_request(intent, 21)
		assert_false(request.is_empty(), "intent builder passes codec: %s" % str(intent))
		assert_eq(request.get("action"), intent.get("action"))
		assert_eq(SkirmishCommandCodec.sanitize(request), request)
