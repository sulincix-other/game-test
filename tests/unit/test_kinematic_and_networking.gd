extends "res://tests/framework/test_case.gd"
## Tests for kinematic movement helper and delta position encoding.

var kinematic: KinematicMovementSystem
var delta_comp: DeltaCompression


func before_each() -> void:
	kinematic = KinematicMovementSystem.new()
	delta_comp = DeltaCompression.new()


func test_kinematic_register_unit() -> void:
	kinematic.register_unit(1, Vector3(10.0, 0.0, 10.0), 5.0, 0.5)
	assert_eq(kinematic.get_unit_position(1), Vector3(10.0, 0.0, 10.0), "registered position")


func test_kinematic_movement_to_target() -> void:
	kinematic.register_unit(1, Vector3(0.0, 0.0, 0.0), 5.0, 0.5)
	kinematic.set_unit_target(1, Vector3(10.0, 0.0, 0.0))
	for i in range(20):
		kinematic.tick_all(0.1)
	var final_pos: Vector3 = kinematic.get_unit_position(1)
	assert_less_equal(final_pos.distance_to(Vector3(10.0, 0.0, 0.0)), 0.1, "unit reaches target")


func test_kinematic_collision_avoidance() -> void:
	kinematic.register_unit(1, Vector3(0.0, 0.0, 0.0), 5.0, 0.5)
	kinematic.register_unit(2, Vector3(1.0, 0.0, 0.0), 0.0, 0.5)
	kinematic.set_unit_target(1, Vector3(10.0, 0.0, 0.0))
	for i in range(20):
		kinematic.tick_all(0.1)
	var distance: float = kinematic.get_unit_position(1).distance_to(kinematic.get_unit_position(2))
	assert_greater(distance, 0.9, "units keep separation")


func test_kinematic_500_units() -> void:
	for i in range(500):
		kinematic.register_unit(
			i, Vector3((i % 25) * 4.0, 0.0, int(i / 25) * 4.0), 5.0, 0.5
		)
	var updates: Dictionary = kinematic.tick_all(0.016)
	assert_eq(updates.size(), 500, "all 500 units update")


func test_delta_compression_positive_roundtrip() -> void:
	var original := Vector3(123.456, 45.678, 90.123)
	var compressed: PackedByteArray = delta_comp.compress_position(original)
	assert_eq(compressed.size(), 6, "6 bytes per position")
	var decompressed: Vector3 = delta_comp.decompress_position(compressed)
	assert_less_equal(original.distance_to(decompressed), 0.09, "0.1 m quantization error")


func test_delta_compression_negative_roundtrip() -> void:
	var original := Vector3(-123.456, -0.25, -90.123)
	var decompressed: Vector3 = delta_comp.decompress_position(
		delta_comp.compress_position(original)
	)
	assert_less_equal(original.distance_to(decompressed), 0.09, "signed coordinates roundtrip")
	assert_true(decompressed.x < 0.0, "negative x preserved")
	assert_true(decompressed.z < 0.0, "negative z preserved")


func test_delta_compression_should_send() -> void:
	assert_true(delta_comp.should_send_update(1, Vector3.ZERO), "first update sends")
	assert_false(
		delta_comp.should_send_update(1, Vector3(0.05, 0.0, 0.0)),
		"sub-threshold movement skipped"
	)
	assert_true(
		delta_comp.should_send_update(1, Vector3(0.2, 0.0, 0.0)),
		"movement over threshold sends"
	)


func test_delta_compression_batch_roundtrip_and_limit() -> void:
	var updates: Dictionary = {
		1: Vector3(10.0, 0.0, 0.0),
		2: Vector3(-20.0, 0.0, 5.0),
		3: Vector3(30.0, 0.0, -7.0),
	}
	var decoded: Dictionary = delta_comp.decode_batch_updates(
		delta_comp.encode_batch_updates(updates)
	)
	assert_eq(decoded.size(), 3, "all entities decoded")
	for entity_id: int in decoded.keys():
		assert_less_equal(decoded[entity_id].distance_to(updates[entity_id]), 0.09, "batch accuracy")
	var many: Dictionary = {}
	for i in range(300):
		many[i] = Vector3(float(i), 0.0, float(-i))
	var encoded: PackedByteArray = delta_comp.encode_batch_updates(many)
	var decoded_many: Dictionary = delta_comp.decode_batch_updates(encoded)
	assert_eq(decoded_many.size(), 255, "batch capped at 255 entries")


func test_delta_compression_stats_guard() -> void:
	var stats: Dictionary = delta_comp.get_compression_stats(0, 0)
	assert_eq(float(stats["reduction_percent"]), 0.0, "invalid original size handled")


func test_delta_compression_bandwidth() -> void:
	var updates: Dictionary = {}
	for i in range(100):
		updates[i] = Vector3(randf_range(-100.0, 100.0), 0.0, randf_range(-100.0, 100.0))
	var encoded: PackedByteArray = delta_comp.encode_batch_updates(updates)
	var reduction: float = 1.0 - float(encoded.size()) / float(100 * 12)
	assert_greater(reduction, 0.3, "at least 30% reduction")
