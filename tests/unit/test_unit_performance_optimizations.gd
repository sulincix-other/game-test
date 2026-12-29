extends "res://tests/framework/test_case.gd"
## Tests for pure large-unit helper utilities.

var pathfinding_optimizer: PathfindingOptimizer
var spatial_partition: SpatialPartition
var batching_service: UnitBatchingService


func before_each() -> void:
	pathfinding_optimizer = PathfindingOptimizer.new(4)
	spatial_partition = SpatialPartition.new(20.0)
	batching_service = UnitBatchingService.new()


func test_pathfinding_stagger_distribution_covers_all_units() -> void:
	var nodes: Array[Node3D] = []
	for i in range(100):
		var node := Node3D.new()
		nodes.append(node)
		pathfinding_optimizer.register_unit(node)
	var total: int = 0
	for frame: int in range(4):
		var batch: Array[Node3D] = pathfinding_optimizer.get_units_for_pathfinding_update()
		assert_eq(batch.size(), 25, "quarter batch per frame %d" % frame)
		total += batch.size()
	assert_eq(total, 100, "all units visited over interval")
	for node: Node3D in nodes:
		node.free()


func test_pathfinding_stagger_empty_and_unregister() -> void:
	assert_eq(
		pathfinding_optimizer.get_units_for_pathfinding_update().size(), 0,
		"empty optimizer returns empty batch without modulo error"
	)
	var unit := Node3D.new()
	pathfinding_optimizer.register_unit(unit)
	pathfinding_optimizer.register_unit(unit)
	assert_eq(pathfinding_optimizer.units_to_update.size(), 1, "duplicate registration ignored")
	pathfinding_optimizer.unregister_unit(unit)
	assert_eq(pathfinding_optimizer.get_units_for_pathfinding_update().size(), 0, "unregister works")
	unit.free()


func test_spatial_partition_radius_filter_and_remove() -> void:
	var pos1 := Vector3(10.0, 0.0, 10.0)
	var pos2 := Vector3(15.0, 0.0, 15.0)
	var pos3 := Vector3(35.0, 0.0, 15.0)
	spatial_partition.add_entity(1, pos1)
	spatial_partition.add_entity(2, pos2)
	spatial_partition.add_entity(3, pos3)
	var nearby: Array[int] = spatial_partition.get_nearby_entities(pos1, 10.0)
	assert_true(1 in nearby, "same point included")
	assert_true(2 in nearby, "in-range nearby cell included")
	assert_false(3 in nearby, "same-cell-but-outside-radius excluded")
	spatial_partition.remove_entity(2)
	assert_false(2 in spatial_partition.get_nearby_entities(pos1, 10.0), "removed entity gone")
	spatial_partition.add_entity(3, pos1)
	var moved: Array[int] = spatial_partition.get_nearby_entities(pos1, 10.0)
	assert_true(3 in moved, "entity moved into range")
	assert_false(
		spatial_partition.cells.has(Vector2i(1, 0)),
		"empty old cells are pruned after moving"
	)


func test_spatial_partition_clear_cache_and_scaling() -> void:
	for i in range(500):
		spatial_partition.add_entity(
			i, Vector3((i % 25) * 20.0, 0.0, int(i / 25) * 20.0)
		)
	var nearby: Array[int] = spatial_partition.get_nearby_entities(Vector3(10, 0, 10), 50.0)
	assert_greater(nearby.size(), 0, "query returns nearby units")
	assert_less_equal(nearby.size(), 500, "query bounded")
	spatial_partition.clear_cache()
	assert_true(spatial_partition.get_nearby_entities(Vector3.ZERO, 100.0).is_empty(), "cache cleared")


func test_batching_service_max_batch_size_and_lookup() -> void:
	batching_service.max_batch_size = 10
	for i in range(25):
		var transform := Transform3D()
		transform.origin = Vector3(i * 2, 0, 0)
		batching_service.add_unit_to_batch(i, &"soldier", transform)
	assert_eq(batching_service.get_batch_count(&"soldier"), 3, "25 units / max 10 = 3 batches")
	var moved := Transform3D()
	moved.origin = Vector3(99, 0, 0)
	batching_service.update_unit_transform(17, &"soldier", moved)
	assert_true(
		batching_service.get_unit_transform(17, &"soldier").origin.is_equal_approx(Vector3(99, 0, 0)),
		"update lookup finds unit across batches"
	)


func test_batching_multiple_unit_types() -> void:
	for i in range(10):
		batching_service.add_unit_to_batch(i, &"soldier", Transform3D())
		batching_service.add_unit_to_batch(i + 100, &"cavalry", Transform3D())
	assert_eq(batching_service.get_batch_count(&"soldier"), 1, "soldier batch")
	assert_eq(batching_service.get_batch_count(&"cavalry"), 1, "cavalry batch")
	assert_false(batching_service.update_unit_transform(999, &"soldier", Transform3D()), "unknown unit update false")
