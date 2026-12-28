class_name WorkerGatherTelemetry
extends RefCounted
## Pure, read-only gather telemetry helper shared by UI probes and tests.
##
## Computes effective rate, carry capacity, harvest-work speed, seconds per
## full load and trip-adjusted deliveries/minute for a Worker and resource
## kind. Never mutates world or unit state; non-positive inputs are clamped.

static func snapshot(
	unit: Variant, resource_kind: StringName, nation_multiplier: float = 1.0,
	trip_seconds: float = -1.0
) -> Dictionary:
	var base_rate: float = 0.0
	if unit != null and typeof(unit) == TYPE_OBJECT and is_instance_valid(unit):
		if unit.has_method("get_effective_gather_rate"):
			base_rate = float(unit.call("get_effective_gather_rate", resource_kind))
	var mult: float = nation_multiplier if is_finite(nation_multiplier) and nation_multiplier > 0.0 else 1.0
	var effective_rate: float = maxf(base_rate * mult, 0.0)
	var carry_capacity: int = 0
	var work_multiplier: float = 1.0
	if unit != null and typeof(unit) == TYPE_OBJECT and is_instance_valid(unit):
		var definition: Variant = unit.get("definition")
		if definition != null and typeof(definition) == TYPE_OBJECT:
			var raw_capacity: Variant = definition.get("carry_capacity")
			if raw_capacity is int or raw_capacity is float:
				carry_capacity = maxi(int(raw_capacity), 0)
		if unit.has_method("get_harvest_work_multiplier"):
			work_multiplier = maxf(float(unit.call("get_harvest_work_multiplier", resource_kind)), 0.0)
	var seconds_per_load: float = -1.0
	var deliveries_per_minute: float = 0.0
	var resources_per_minute: float = 0.0
	if effective_rate > 0.0 and carry_capacity > 0:
		seconds_per_load = float(carry_capacity) / effective_rate
		var trip: float = trip_seconds if is_finite(trip_seconds) and trip_seconds > 0.0 else 0.0
		deliveries_per_minute = 60.0 / (seconds_per_load + trip)
		resources_per_minute = deliveries_per_minute * float(carry_capacity)
	return {
		"resource_kind": resource_kind,
		"effective_rate": effective_rate,
		"carry_capacity": carry_capacity,
		"harvest_work_multiplier": work_multiplier,
		"seconds_per_load": seconds_per_load,
		"deliveries_per_minute": deliveries_per_minute,
		"resources_per_minute": resources_per_minute,
	}


## True when [param snapshot] represents a valid, positive gather rate.
static func is_productive(snapshot: Dictionary) -> bool:
	return float(snapshot.get("effective_rate", 0.0)) > 0.0 and int(
		snapshot.get("carry_capacity", 0)
	) > 0
