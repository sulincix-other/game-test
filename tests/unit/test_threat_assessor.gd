extends "res://tests/framework/test_case.gd"
## ThreatAssessor unit tests: threat 0..1, hotspots, clustering, decay,
## EventBus `threat_updated`, determinism and world duck-typing.

const THREAT_TOPIC: StringName = &"threat_updated"


class FakeEntity:
	var entity_id: int = 0
	var global_position: Vector3 = Vector3.ZERO
	var definition: Variant = null
	var worker: bool = false

	func is_worker() -> bool:
		return worker

	func get_definition() -> Variant:
		return definition


class FakeWorld:
	var units: Dictionary = {}
	var buildings: Dictionary = {}

	func get_units(player_id: int) -> Array:
		return units.get(player_id, []) as Array

	func get_buildings(player_id: int) -> Array:
		return buildings.get(player_id, []) as Array


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _assessor(options: Dictionary = {}, player_id: int = 2) -> ThreatAssessor:
	var assessor := ThreatAssessor.new()
	var merged: Dictionary = {"smoothing": 1.0}
	for key: Variant in options.keys():
		merged[key] = options[key]
	assessor.configure(player_id, merged)
	return assessor


func _snapshot(enemy_units: Array, own_entities: Array = [], base_position: Variant = null) -> Dictionary:
	var snapshot: Dictionary = {
		"own_entities": own_entities if not own_entities.is_empty() else [
			{"id": 1, "position": Vector3.ZERO, "kind": &"building"}
		],
		"enemy_units": enemy_units,
	}
	if base_position is Vector3:
		snapshot["own_base_position"] = base_position
	return snapshot


func test_empty_snapshot_yields_zero_threat() -> void:
	var assessor: ThreatAssessor = _assessor()
	var result: Dictionary = assessor.evaluate({"own_entities": [], "enemy_units": []})
	assert_eq(float(result["threat_level"]), 0.0)
	assert_eq(float(result["raw_threat_level"]), 0.0)
	assert_eq(int(result["hotspot_count"]), 0)
	assert_eq(assessor.get_threat_level(), 0.0)
	assert_false(assessor.is_under_threat(0.01))
	assert_eq(assessor.get_highest_threat_hotspot(), {})
	assert_eq(assessor.get_evaluation_count(), 1)


func test_enemy_near_base_produces_clamped_threat_and_hotspot() -> void:
	var assessor: ThreatAssessor = _assessor()
	var result: Dictionary = assessor.evaluate(_snapshot([
		{"id": 10, "unit_id": &"unit.cavalry", "role": &"cavalry", "position": Vector3(6.0, 0.0, 0.0), "value": 50.0, "tags": [&"fast"]},
	]))
	var threat: float = float(result["threat_level"])
	assert_greater(threat, 0.0)
	assert_less_equal(threat, 1.0)
	assert_eq(int(result["hotspot_count"]), 1)
	var hotspot: Dictionary = (result["hotspots"] as Array)[0] as Dictionary
	assert_eq(int(hotspot["enemy_count"]), 1)
	assert_almost_eq(float(hotspot["enemy_value"]), 50.0, 0.001)
	assert_eq(int(hotspot["target_entity_id"]), 1)
	assert_eq(hotspot["enemy_ids"], [10])
	assert_eq(hotspot["unit_ids"], {&"unit.cavalry": 1})
	assert_true((hotspot["roles"] as Dictionary).has(&"cavalry"))
	assert_true((hotspot["tags"] as Dictionary).has(&"fast"))
	assert_almost_eq(float(hotspot["nearest_distance"]), 6.0, 0.001)
	assert_true((hotspot["position"] as Vector3).is_equal_approx(Vector3(6.0, 0.0, 0.0)))


func test_more_and_closer_enemies_increase_threat() -> void:
	var assessor: ThreatAssessor = _assessor()
	var own: Array = [{"id": 5, "position": Vector3.ZERO, "kind": &"unit", "value": 30.0}]
	var far: Dictionary = assessor.evaluate(_snapshot([
		{"id": 1, "unit_id": &"unit.militia", "position": Vector3(20.0, 0.0, 0.0), "value": 40.0},
	], own))
	var close: Dictionary = assessor.evaluate(_snapshot([
		{"id": 1, "unit_id": &"unit.militia", "position": Vector3(3.0, 0.0, 0.0), "value": 40.0},
	], own))
	assert_greater(float(close["threat_level"]), float(far["threat_level"]), "closer enemy is more threatening")
	assert_greater(float(far["threat_level"]), 0.0)
	var few: Dictionary = assessor.evaluate(_snapshot([
		{"id": 1, "unit_id": &"unit.militia", "position": Vector3(5.0, 0.0, 0.0), "value": 30.0},
	], own))
	var many: Dictionary = assessor.evaluate(_snapshot([
		{"id": 1, "unit_id": &"unit.militia", "position": Vector3(5.0, 0.0, 0.0), "value": 30.0},
		{"id": 2, "unit_id": &"unit.militia", "position": Vector3(5.5, 0.0, 0.0), "value": 30.0},
		{"id": 3, "unit_id": &"unit.militia", "position": Vector3(5.0, 0.0, 0.5), "value": 30.0},
		{"id": 4, "unit_id": &"unit.militia", "position": Vector3(5.5, 0.0, 0.5), "value": 30.0},
	], own))
	assert_greater(float(many["threat_level"]), float(few["threat_level"]), "more enemies is more threatening")
	assert_less_equal(float(many["threat_level"]), 1.0)
	var huge: Dictionary = assessor.evaluate(_snapshot([
		{"id": 1, "unit_id": &"unit.paladin", "position": Vector3(1.0, 0.0, 0.0), "value": 5000.0},
	], own))
	assert_almost_eq(float(huge["threat_level"]), 1.0, 0.001, "threat clamps to 1.0")


func test_clustering_groups_nearby_enemies_and_ignores_far_ones() -> void:
	var assessor: ThreatAssessor = _assessor()
	var result: Dictionary = assessor.evaluate(_snapshot([
		{"id": 12, "unit_id": &"unit.archer", "position": Vector3(18.0, 0.0, 15.0), "value": 30.0},
		{"id": 11, "unit_id": &"unit.archer", "position": Vector3(6.0, 0.0, 1.0), "value": 30.0},
		{"id": 10, "unit_id": &"unit.archer", "position": Vector3(5.0, 0.0, 0.0), "value": 30.0},
		{"id": 99, "unit_id": &"unit.archer", "position": Vector3(60.0, 0.0, 0.0), "value": 500.0},
	]))
	assert_eq(int(result["hotspot_count"]), 2, "two clusters within radius, far enemy ignored")
	assert_almost_eq(float(result["enemy_value_near"]), 90.0, 0.001)
	assert_almost_eq(float(result["enemy_value_total"]), 590.0, 0.001)
	var hotspots: Array = result["hotspots"] as Array
	var grouped: Dictionary = {}
	for raw: Variant in hotspots:
		var hotspot: Dictionary = raw as Dictionary
		if int(hotspot["enemy_count"]) == 2:
			grouped = hotspot
	assert_false(grouped.is_empty(), "nearby pair forms one hotspot")
	assert_eq(grouped["enemy_ids"], [10, 11], "enemy ids sorted ascending")
	assert_eq(grouped["unit_ids"], {&"unit.archer": 2})


func test_hotspots_sorted_by_threat_and_capped() -> void:
	var assessor: ThreatAssessor = _assessor({"hotspot_radius": 3.0, "max_hotspots": 2})
	var own: Array = [{"id": 1, "position": Vector3.ZERO, "kind": &"building", "value": 20.0}]
	var result: Dictionary = assessor.evaluate(_snapshot([
		{"id": 1, "unit_id": &"unit.militia", "position": Vector3(8.0, 0.0, 0.0), "value": 40.0},
		{"id": 2, "unit_id": &"unit.militia", "position": Vector3(-8.0, 0.0, 0.0), "value": 80.0},
		{"id": 3, "unit_id": &"unit.militia", "position": Vector3(0.0, 0.0, 9.0), "value": 140.0},
	], own))
	assert_eq(int(result["hotspot_count"]), 2, "capped at max_hotspots")
	var hotspots: Array = result["hotspots"] as Array
	assert_almost_eq(float((hotspots[0] as Dictionary)["enemy_value"]), 140.0, 0.001)
	assert_greater(float((hotspots[0] as Dictionary)["threat"]), float((hotspots[1] as Dictionary)["threat"]))
	assert_greater(float((hotspots[1] as Dictionary)["threat"]), float((hotspots[0] as Dictionary)["threat"]) - 10.0)


func test_smoothing_and_advance_decay() -> void:
	var assessor: ThreatAssessor = _assessor({"smoothing": 0.5, "decay_rate": 0.4}, 3)
	var snapshot: Dictionary = _snapshot([
		{"id": 1, "unit_id": &"unit.cavalry", "position": Vector3(2.0, 0.0, 0.0), "value": 100.0},
	])
	var first: Dictionary = assessor.evaluate(snapshot)
	var raw: float = float(first["raw_threat_level"])
	assert_greater(raw, 0.0)
	assert_almost_eq(float(first["threat_level"]), raw * 0.5, 0.0001, "first evaluation is half-way")
	var second: Dictionary = assessor.evaluate(snapshot)
	assert_almost_eq(float(second["threat_level"]), raw * 0.75, 0.0001, "second evaluation converges")
	assert_almost_eq(float(second["raw_threat_level"]), raw, 0.0001)
	var decayed: float = assessor.advance(0.5)
	assert_almost_eq(decayed, raw * 0.75 - 0.2, 0.0005)
	for _index: int in range(8):
		assessor.advance(1.0)
	assert_eq(assessor.get_threat_level(), 0.0)
	assert_eq(assessor.get_hotspots().size(), 0)
	assert_eq(assessor.advance(1.0), 0.0)
	assert_eq(assessor.advance(-1.0), 0.0, "negative delta ignored")


func test_publishes_threat_updated_on_event_bus() -> void:
	var payloads: Array = []
	var callback: Callable = func(payload: Dictionary) -> void: payloads.append(payload)
	assert_true(EventBus.subscribe(THREAT_TOPIC, callback))
	var assessor: ThreatAssessor = _assessor({}, 7)
	var result: Dictionary = assessor.evaluate(_snapshot([
		{"id": 4, "unit_id": &"unit.spearman", "position": Vector3(4.0, 0.0, 0.0), "value": 60.0},
	]))
	assert_eq(payloads.size(), 1)
	var payload: Dictionary = payloads[0] as Dictionary
	assert_eq(int(payload["player_id"]), 7)
	assert_almost_eq(float(payload["threat_level"]), float(result["threat_level"]), 0.0001)
	assert_true(payload["threats"] is Array)
	assert_eq((payload["threats"] as Array).size(), int(result["hotspot_count"]))
	assert_true((payload["threats"] as Array)[0] is Dictionary)
	assert_true(((payload["threats"] as Array)[0] as Dictionary).has("threat"))
	assert_eq(int(payload["hotspot_count"]), int(result["hotspot_count"]))
	assessor.evaluate(_snapshot([]))
	assert_eq(payloads.size(), 2)
	assert_eq(EventBus.unsubscribe(THREAT_TOPIC, callback), true)
	assessor.evaluate(_snapshot([]))
	assert_eq(payloads.size(), 2, "unsubscribed callback not called")


func test_publish_controls_and_query_helpers() -> void:
	var payloads: Array = []
	var callback: Callable = func(payload: Dictionary) -> void: payloads.append(payload)
	EventBus.subscribe(THREAT_TOPIC, callback)
	var quiet: ThreatAssessor = _assessor({"publish_enabled": false})
	quiet.evaluate(_snapshot([{"id": 1, "unit_id": &"unit.militia", "position": Vector3(3.0, 0.0, 0.0)}]))
	assert_eq(payloads.size(), 0, "publish disabled publishes nothing")
	quiet.set_publish_enabled(true)
	assert_true(quiet.is_publish_enabled())
	var only_change: ThreatAssessor = _assessor({"publish_only_on_change": true})
	var snapshot: Dictionary = _snapshot([{"id": 1, "unit_id": &"unit.militia", "position": Vector3(3.0, 0.0, 0.0), "value": 60.0}])
	only_change.evaluate(snapshot)
	only_change.evaluate(snapshot)
	assert_eq(payloads.size(), 1, "unchanged threat with publish_only_on_change publishes once")
	only_change.evaluate(_snapshot([{"id": 1, "unit_id": &"unit.militia", "position": Vector3(3.0, 0.0, 0.0), "value": 180.0}]))
	assert_eq(payloads.size(), 2, "changed threat publishes again")
	# Query helpers.
	var assessor: ThreatAssessor = _assessor()
	var result: Dictionary = assessor.evaluate(snapshot)
	var level: float = float(result["threat_level"])
	assert_true(assessor.is_under_threat(level))
	assert_false(assessor.is_under_threat(minf(level + 0.01, 1.0)) if level < 1.0 else false)
	var top: Dictionary = assessor.get_highest_threat_hotspot()
	assert_almost_eq(assessor.get_threat_at(top["position"] as Vector3), level, 0.001)
	assert_eq(assessor.get_threat_at(Vector3(200.0, 0.0, 200.0)), 0.0)
	assert_greater(float(assessor.get_player_id()), -1.0)
	assert_eq(assessor.get_player_id(), 2)
	assessor.reset()
	assert_eq(assessor.get_threat_level(), 0.0)
	assert_eq(assessor.get_hotspots().size(), 0)
	assert_eq(assessor.get_evaluation_count(), 0)


func test_deterministic_results_for_identical_snapshots() -> void:
	var first: ThreatAssessor = _assessor({"hotspot_radius": 5.0})
	var second: ThreatAssessor = _assessor({"hotspot_radius": 5.0})
	var snapshot: Dictionary = _snapshot([
		{"id": 30, "unit_id": &"unit.archer", "position": Vector3(9.0, 0.0, 2.0), "value": 30.0},
		{"id": 10, "unit_id": &"unit.cavalry", "position": Vector3(5.0, 0.0, 0.0), "value": 70.0},
		{"id": 20, "unit_id": &"unit.cavalry", "position": Vector3(6.0, 0.0, 1.0), "value": 70.0},
	])
	var a: Dictionary = first.evaluate(snapshot)
	var b: Dictionary = second.evaluate(snapshot)
	assert_almost_eq(float(a["threat_level"]), float(b["threat_level"]), 0.000001)
	assert_eq(a["hotspots"], b["hotspots"], "identical snapshots produce identical hotspots")


func test_estimate_unit_value_from_explicit_cost_and_definition() -> void:
	assert_almost_eq(ThreatAssessor.estimate_unit_value({"value": 42.0}), 42.0, 0.0001)
	var from_cost: float = ThreatAssessor.estimate_unit_value({"cost": {"wood": 40, "gold": 10}})
	assert_almost_eq(from_cost, 45.0, 0.001, "15 + (40*1 + 10*2)*0.5")
	assert_almost_eq(ThreatAssessor.estimate_unit_value({}), 15.0, 0.001, "minimum value floor")
	var definition: Resource = load("res://data/units/militia.tres") as Resource
	assert_not_null(definition)
	if definition != null:
		var from_definition: float = ThreatAssessor.estimate_unit_value({"definition": definition})
		assert_greater(from_definition, 15.0)
	var worker_value: float = ThreatAssessor.estimate_unit_value({"is_worker": true, "definition": definition})
	assert_greater(worker_value, 15.0)


func test_evaluate_world_duck_typed_adapter() -> void:
	var world := FakeWorld.new()
	var own_unit := FakeEntity.new()
	own_unit.entity_id = 100
	own_unit.global_position = Vector3(0.0, 0.0, 0.0)
	own_unit.definition = load("res://data/units/militia.tres")
	var campfire := FakeEntity.new()
	campfire.entity_id = 101
	campfire.global_position = Vector3(1.0, 0.0, 0.0)
	campfire.definition = load("res://data/buildings/campfire.tres")
	var enemy_unit := FakeEntity.new()
	enemy_unit.entity_id = 200
	enemy_unit.global_position = Vector3(5.0, 0.0, 0.0)
	enemy_unit.definition = load("res://data/units/cavalry.tres")
	world.units = {2: [own_unit], 1: [enemy_unit]}
	world.buildings = {2: [campfire], 1: []}
	var assessor: ThreatAssessor = _assessor({}, 2)
	var result: Dictionary = assessor.evaluate_world(world, [1, 2])
	assert_greater(float(result["threat_level"]), 0.0)
	assert_eq(int(result["hotspot_count"]), 1)
	var hotspot: Dictionary = (result["hotspots"] as Array)[0] as Dictionary
	assert_eq(hotspot["unit_ids"], {&"unit.cavalry": 1}, "enemy definitions resolved to unit ids")
	assert_true(int(hotspot["target_entity_id"]) == 100 or int(hotspot["target_entity_id"]) == 101)
	assert_eq(assessor.evaluate_world(world, []).get("hotspot_count"), 0, "no enemy ids yields zero threat")
	assert_eq(assessor.evaluate_world(null, [1]).get("threat_level"), 0.0, "null world is safe")
