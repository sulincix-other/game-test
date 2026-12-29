extends "res://tests/framework/test_case.gd"
## Tests for large-unit performance optimizations (500+ units).

var rendering_optimizer: UnitRenderingOptimizer
var pathfinding_optimizer: PathfindingOptimizer
var spatial_partition: SpatialPartition
var batching_service: UnitBatchingService

func before_each() -> void:
	rendering_optimizer = UnitRenderingOptimizer.new()
	pathfinding_optimizer = PathfindingOptimizer.new(4)
	spatial_partition = SpatialPartition.new(20.0)
	batching_service = UnitBatchingService.new()

func test_rendering_optimizer_lod_calculation() -> void:
	assert_eq(rendering_optimizer.lod_distance_near, 20.0)
	assert_eq(rendering_optimizer.lod_distance_far, 50.0)

func test_pathfinding_stagger_distribution() -> void:
	for i in range(100):
		var mock_unit = Node3D.new()
		pathfinding_optimizer.register_unit(mock_unit)
	
	var units_frame1 = pathfinding_optimizer.get_units_for_pathfinding_update()
	var units_frame2 = pathfinding_optimizer.get_units_for_pathfinding_update()
	var units_frame3 = pathfinding_optimizer.get_units_for_pathfinding_update()
	var units_frame4 = pathfinding_optimizer.get_units_for_pathfinding_update()
	
	assert_greater(units_frame1.size(), 0)
	var total_updated = units_frame1.size() + units_frame2.size() + units_frame3.size() + units_frame4.size()
	assert_eq(total_updated, 100)

func test_spatial_partition_add_remove() -> void:
	var pos1 = Vector3(10.0, 0.0, 10.0)
	var pos2 = Vector3(15.0, 0.0, 15.0)
	var pos3 = Vector3(100.0, 0.0, 100.0)
	
	spatial_partition.add_entity(1, pos1)
	spatial_partition.add_entity(2, pos2)
	spatial_partition.add_entity(3, pos3)
	
	var nearby = spatial_partition.get_nearby_entities(pos1, 20.0)
	assert_true(1 in nearby)
	assert_true(2 in nearby)
	assert_false(3 in nearby)

func test_batching_service_max_batch_size() -> void:
	batching_service.max_batch_size = 10
	
	for i in range(25):
		var transform = Transform3D()
		transform.origin = Vector3(i * 2, 0, 0)
		batching_service.add_unit_to_batch(i, &"soldier", transform)
	
	var batch_count = batching_service.get_batch_count(&"soldier")
	assert_eq(batch_count, 3)

func test_batching_multiple_unit_types() -> void:
	for i in range(10):
		var transform = Transform3D()
		batching_service.add_unit_to_batch(i, &"soldier", transform)
		batching_service.add_unit_to_batch(i + 100, &"cavalry", transform)
	
	assert_eq(batching_service.get_batch_count(&"soldier"), 1)
	assert_eq(batching_service.get_batch_count(&"cavalry"), 1)

func test_spatial_partition_scales_to_500_units() -> void:
	for i in range(500):
		var x = (i % 25) * 20.0
		var z = int(i / 25) * 20.0
		spatial_partition.add_entity(i, Vector3(x, 0, z))
	
	var nearby = spatial_partition.get_nearby_entities(Vector3(10.0, 0.0, 10.0), 50.0)
	assert_greater(nearby.size(), 0)
	assert_less_equal(nearby.size(), 500)
