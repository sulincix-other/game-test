extends "res://tests/framework/test_case.gd"
## Pure gather telemetry across every authored Worker specialization and
## resource kind: rate, carry capacity, seconds per load and trip-adjusted
## deliveries/minute must match the unit/specialization data.

const RESOURCE_KINDS: Array[StringName] = [
	&"wood", &"stone", &"gold", &"food", &"berry", &"fish", &"sheep", &"farm",
]


func test_telemetry_matches_definition_and_specialization_multipliers() -> void:
	var worker_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.worker")
	assert_not_null(worker_def, "base worker definition exists")
	if worker_def == null:
		return
	var spec_ids: Array[StringName] = SkirmishContentRegistry.get_worker_specialization_ids()
	assert_true(spec_ids.size() >= 5, "authored specializations exist")
	for spec_id: StringName in spec_ids:
		var spec: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(spec_id)
		assert_not_null(spec, "specialization %s loads" % String(spec_id))
		if spec == null:
			continue
		var unit := SkirmishUnitEntity.new()
		unit.setup(1, worker_def, 1)
		add_root_node(unit)
		assert_true(unit.apply_specialization(spec), "%s applies to a worker" % String(spec_id))
		for kind: StringName in RESOURCE_KINDS:
			var expected_rate: float = worker_def.gather_rate * spec.get_gather_multiplier_for(kind)
			var snapshot: Dictionary = WorkerGatherTelemetry.snapshot(unit, kind, 1.0, 4.0)
			assert_almost_eq(float(snapshot.get("effective_rate", 0.0)), expected_rate, 0.0001,
				"%s %s rate" % [String(spec_id), String(kind)])
			assert_eq(int(snapshot.get("carry_capacity", 0)), worker_def.carry_capacity,
				"carry capacity preserved for %s" % String(spec_id))
			assert_almost_eq(float(snapshot.get("harvest_work_multiplier", 0.0)),
				maxf(expected_rate / worker_def.gather_rate, 0.1), 0.0001,
				"harvest work multiplier mirrors effective rate")
			var expected_load: float = float(worker_def.carry_capacity) / expected_rate
			assert_almost_eq(float(snapshot.get("seconds_per_load", 0.0)), expected_load, 0.0001,
				"seconds per load")
			var expected_dpm: float = 60.0 / (expected_load + 4.0)
			assert_almost_eq(float(snapshot.get("deliveries_per_minute", 0.0)), expected_dpm, 0.0001,
				"deliveries per minute includes trip time")
			assert_almost_eq(float(snapshot.get("resources_per_minute", 0.0)),
				expected_dpm * float(worker_def.carry_capacity), 0.0001,
				"resources per minute = deliveries x carry")
			assert_true(WorkerGatherTelemetry.is_productive(snapshot), "productive snapshot")
		unit.queue_free()


func test_telemetry_clamps_invalid_inputs_and_handles_trip_defaults() -> void:
	var worker_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.worker")
	assert_not_null(worker_def)
	if worker_def == null:
		return
	var unit := SkirmishUnitEntity.new()
	unit.setup(2, worker_def, 1)
	add_root_node(unit)
	var base: Dictionary = WorkerGatherTelemetry.snapshot(unit, &"wood", 1.0, 0.0)
	var no_trip: Dictionary = WorkerGatherTelemetry.snapshot(unit, &"wood", 1.0, -5.0)
	assert_almost_eq(float(base.get("seconds_per_load", 0.0)), float(no_trip.get("seconds_per_load", 0.0)), 0.0001)
	assert_almost_eq(float(base.get("deliveries_per_minute", 0.0)), 60.0 / float(base.get("seconds_per_load", 1.0)), 0.0001,
		"non-positive trip time adds no travel overhead")
	var doubled: Dictionary = WorkerGatherTelemetry.snapshot(unit, &"wood", 2.0, 0.0)
	assert_almost_eq(float(doubled.get("effective_rate", 0.0)), float(base.get("effective_rate", 0.0)) * 2.0, 0.0001,
		"nation multiplier scales rate")
	var sanitized: Dictionary = WorkerGatherTelemetry.snapshot(unit, &"wood", -3.0, -1.0)
	assert_almost_eq(float(sanitized.get("effective_rate", 0.0)), float(base.get("effective_rate", 0.0)), 0.0001,
		"invalid nation multiplier falls back to 1.0")
	var missing: Dictionary = WorkerGatherTelemetry.snapshot(null, &"wood")
	assert_almost_eq(float(missing.get("effective_rate", 0.0)), 0.0, 0.0001)
	assert_false(WorkerGatherTelemetry.is_productive(missing), "null unit is not productive")
	unit.queue_free()
