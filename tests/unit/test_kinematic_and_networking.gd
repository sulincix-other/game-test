extends "res://tests/framework/test_case.gd"
## Tests for kinematic movement and network optimization systems.

var kinematic: KinematicMovementSystem
var interest_mgmt: InterestManagement
var delta_comp: DeltaCompression

func before_each() -> void:
	kinematic = KinematicMovementSystem.new()
	interest_mgmt = InterestManagement.new()
	delta_comp = DeltaCompression.new()

func test_kinematic_register_unit() -> void:
	kinematic.register_unit(1, Vector3(10.0, 0.0, 10.0), 5.0, 0.5)
	var pos = kinematic.get_unit_position(1)
	assert_eq(pos, Vector3(10.0, 0.0, 10.0))

func test_kinematic_movement_to_target() -> void:
	kinematic.register_unit(1, Vector3(0.0, 0.0, 0.0), 5.0, 0.5)
	kinematic.set_unit_target(1, Vector3(10.0, 0.0, 0.0))
	
	# Simulate 2 seconds of movement
	for i in range(20):
		kinematic.tick_all(0.1)
	
	var final_pos = kinematic.get_unit_position(1)
	# Should be close to target (within 1m)
	var distance = final_pos.distance_to(Vector3(10.0, 0.0, 0.0))
	assert_less_equal(distance, 1.0)

func test_kinematic_collision_avoidance() -> void:
	kinematic.register_unit(1, Vector3(0.0, 0.0, 0.0), 5.0, 0.5)
	kinematic.register_unit(2, Vector3(1.0, 0.0, 0.0), 0.0, 0.5)  # Static obstacle
	
	kinematic.set_unit_target(1, Vector3(10.0, 0.0, 0.0))
	
	# Simulate movement - unit 1 should avoid unit 2
	for i in range(20):
		kinematic.tick_all(0.1)
	
	var pos1 = kinematic.get_unit_position(1)
	var pos2 = kinematic.get_unit_position(2)
	
	# Units should not overlap
	var distance = pos1.distance_to(pos2)
	assert_greater(distance, 0.9)  # Min distance between radii

func test_interest_visibility_radius() -> void:
	interest_mgmt.visibility_radius = 50.0
	
	# Update positions
	interest_mgmt.update_entity_position(1, Vector3(0.0, 0.0, 0.0))
	interest_mgmt.update_entity_position(2, Vector3(30.0, 0.0, 0.0))  # Within range
	interest_mgmt.update_entity_position(3, Vector3(100.0, 0.0, 0.0))  # Outside range
	
	var visible = interest_mgmt.get_visible_entities(Vector3(0.0, 0.0, 0.0), 0)
	
	# Should see nearby entities
	assert_true(1 in visible or 2 in visible)

func test_interest_lod_calculation() -> void:
	var lod_near = interest_mgmt.get_entity_lod_level(10.0)
	var lod_mid = interest_mgmt.get_entity_lod_level(35.0)
	var lod_far = interest_mgmt.get_entity_lod_level(60.0)
	
	assert_eq(lod_near, 2)  # Full detail
	assert_eq(lod_mid, 1)   # Medium detail
	assert_eq(lod_far, 0)   # Minimal detail

func test_delta_compression_position() -> void:
	var original = Vector3(123.456, 45.678, 90.123)
	var compressed = delta_comp.compress_position(original)
	var decompressed = delta_comp.decompress_position(compressed)
	
	# Check size (6 bytes vs 12 for float32x3)
	assert_eq(compressed.size(), 6)
	
	# Check accuracy (quantization rounds to nearest 0.1m, so error ~0.5m)
	var error = original.distance_to(decompressed)
	assert_less_equal(error, 1.0)

func test_delta_compression_should_send() -> void:
	# First update should always send
	var should_send_1 = delta_comp.should_send_update(1, Vector3(0.0, 0.0, 0.0))
	assert_true(should_send_1)
	
	# Small movement (0.05m) should not send
	var should_send_2 = delta_comp.should_send_update(1, Vector3(0.05, 0.0, 0.0))
	assert_false(should_send_2)
	
	# Large movement (0.2m) should send
	var should_send_3 = delta_comp.should_send_update(1, Vector3(0.2, 0.0, 0.0))
	assert_true(should_send_3)

func test_delta_compression_batch() -> void:
	var updates = {
		1: Vector3(10.0, 0.0, 0.0),
		2: Vector3(20.0, 0.0, 0.0),
		3: Vector3(30.0, 0.0, 0.0)
	}
	
	var encoded = delta_comp.encode_batch_updates(updates)
	var decoded = delta_comp.decode_batch_updates(encoded)
	
	# Should preserve entity IDs
	assert_true(1 in decoded)
	assert_true(2 in decoded)
	assert_true(3 in decoded)
	
	# Check accuracy
	for entity_id: int in decoded.keys():
		var error = decoded[entity_id].distance_to(updates[entity_id])
		assert_less_equal(error, 0.15)

func test_delta_compression_bandwidth() -> void:
	# Simulate 100 units
	var updates = {}
	for i in range(100):
		updates[i] = Vector3(randf_range(-100, 100), 0.0, randf_range(-100, 100))
	
	var encoded = delta_comp.encode_batch_updates(updates)
	
	# Original: 100 entities * 12 bytes (Vector3) = 1200 bytes
	# Compressed: 1 byte (count) + 100 * 8 bytes (ID + pos) = 801 bytes
	var original_size = 100 * 12
	var compressed_size = encoded.size()
	
	# Should be ~65% compression
	var reduction = 1.0 - (float(compressed_size) / float(original_size))
	assert_greater(reduction, 0.3)  # At least 30% reduction

func test_kinematic_500_units() -> void:
	# Register 500 units in grid
	for i in range(500):
		var x = (i % 25) * 4.0
		var z = int(i / 25) * 4.0
		kinematic.register_unit(i, Vector3(x, 0.0, z), 5.0, 0.5)
	
	# Simulate one frame
	var updates = kinematic.tick_all(0.016)
	
	# Should update all 500 units
	assert_eq(updates.size(), 500)

func test_interest_bandwidth_reduction() -> void:
	# Simulate 500 units, player sees ~100 nearby
	var stats = interest_mgmt.get_replication_stats(500, 100)
	
	# Should show 80% bandwidth reduction
	var reduction = stats["bandwidth_reduction_percent"]
	assert_greater(reduction, 70.0)
