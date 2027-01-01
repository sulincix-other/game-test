extends "res://tests/framework/test_case.gd"
## Periodic animation-controller world reconciliation above the mass-battle
## threshold is sliced across frames instead of scanning every selectable in a
## single 6+ ms spike; late spawns survive the in-flight snapshot.

const DT: float = 1.0 / 60.0


class FakeReconcileWorld extends Node3D:
	signal entity_spawned(entity)
	signal entity_removed(entity_id)

	var selectables: Array = []
	var queries: int = 0

	func get_selectables() -> Array:
		queries += 1
		return selectables.duplicate()

	func get_entity_by_id(_id: int) -> Node3D:
		return null


class FakeReconcileUnit extends Node3D:
	var entity_id: int = 0
	var visual_root: Node3D = null

	func _init(id: int = 0) -> void:
		entity_id = id
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)

	func get_entity_kind() -> StringName:
		return &"unit"

	func get_model_key() -> StringName:
		return &"unit.militia"

	func get_visual_root() -> Node3D:
		return visual_root

	func is_alive() -> bool:
		return true

	func is_moving() -> bool:
		return false

	func get_worker_task() -> StringName:
		return &"idle"


func test_large_periodic_reconcile_slices_and_preserves_late_spawns() -> void:
	var world := FakeReconcileWorld.new()
	add_root_node(world)
	var units: Array = []
	for index: int in range(160):
		var unit := FakeReconcileUnit.new(5000 + index)
		world.add_child(unit)
		units.append(unit)
		world.selectables.append(unit)
	var controller := SkirmishAnimationController.new()
	add_root_node(controller)
	controller.set_auto_process(false)
	controller.configure(world)
	assert_eq(controller.get_tracked_count(), 160, "configure tracks all seed units")
	var queries_after_configure: int = world.queries
	var removed: FakeReconcileUnit = units[0] as FakeReconcileUnit
	var removed_id: int = removed.entity_id
	world.selectables.erase(removed)
	controller.set("_reconcile_elapsed", 10.0)
	controller.advance(0.0)
	assert_true(controller.has_active_reconcile_job(), "periodic reconcile starts sliced job")
	assert_eq(
		world.queries, queries_after_configure + 1,
		"job snapshots selectables once at start"
	)
	var late := FakeReconcileUnit.new(9999)
	world.add_child(late)
	world.selectables.append(late)
	world.entity_spawned.emit(late)
	assert_not_null(controller.get_animator_for(9999), "late spawn tracked immediately")
	var steps: int = 0
	while controller.has_active_reconcile_job() and steps < 10:
		controller.advance(DT)
		steps += 1
	assert_false(controller.has_active_reconcile_job(), "sliced reconcile finishes")
	assert_eq(steps, 2, "160 entities finish in two slices")
	assert_eq(
		world.queries, queries_after_configure + 1,
		"slices reuse the selectable snapshot"
	)
	assert_eq(controller.get_animator_for(removed_id), null, "vanished entry retired on completion")
	assert_not_null(controller.get_animator_for(9999), "late spawn survives reconciliation")
	assert_eq(controller.get_tracked_count(), 160, "159 scanned entries + 1 late spawn remain")
	controller.detach_all()
	controller.queue_free()
	await get_scene_tree().process_frame
