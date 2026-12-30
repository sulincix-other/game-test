extends "res://tests/framework/test_case.gd"
## Tests for the retained pure large-unit batching helper. The legacy unused
## SpatialPartition/PathfindingOptimizer/HierarchicalPathfinding helpers were
## removed; live routing/spacing uses RoutePlanner, SkirmishUnitSpacing and
## SkirmishAutoAttackRuntime spatial grids instead.

var batching_service: UnitBatchingService


func before_each() -> void:
	batching_service = UnitBatchingService.new()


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
