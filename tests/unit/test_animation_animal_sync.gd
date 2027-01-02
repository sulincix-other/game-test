extends "res://tests/framework/test_case.gd"
## Regression coverage for 8p AI vs AI resource-spawn hitches:
## static resource spawns (trees/log piles/saplings) must not schedule a full
## animation reconcile or an animal-tracker full rescan, while sheep/deer/boar/
## fish spawns are tracked incrementally through the single-entity path.

const ANIMAL_SYNC: GDScript = preload("res://scripts/presentation/animation/animation_animal_sync.gd")


class FakeAnimalWorld extends Node3D:
	signal entity_spawned(entity)
	signal entity_removed(entity_id)

	var selectables: Array = []

	func get_selectables() -> Array:
		return selectables.duplicate()

	func get_entity_by_id(_id: int) -> Node3D:
		return null

	func get_resource_nodes() -> Array:
		return selectables


func test_tracked_resource_classification() -> void:
	for kind: StringName in [&"sheep", &"deer", &"boar", &"fish"]:
		var entity := ResourceNodeEntity.new()
		entity.setup(9000 + kind.hash() % 1000, kind, 10, &"pine")
		assert_true(ANIMAL_SYNC.is_tracked_resource(entity), "%s tracked" % kind)
		entity.free()
	for kind: StringName in [&"tree", &"sapling", &"logs", &"stone", &"gold", &"wood", &"berry"]:
		var entity := ResourceNodeEntity.new()
		entity.setup(9500 + kind.hash() % 1000, kind, 10, &"pine")
		assert_false(ANIMAL_SYNC.is_tracked_resource(entity), "%s not animal-tracked" % kind)
		entity.free()


func test_static_resource_spawn_does_not_trigger_reconcile_and_animals_track_incremental() -> void:
	var world := FakeAnimalWorld.new()
	add_root_node(world)
	var controller := SkirmishAnimationController.new()
	add_root_node(controller)
	controller.set_auto_process(false)
	controller.configure(world)
	controller.set("_reconcile_elapsed", 0.0)
	var tree := ResourceNodeEntity.new()
	tree.setup(7001, &"tree", 100, &"pine")
	world.add_child(tree)
	world.selectables.append(tree)
	world.entity_spawned.emit(tree)
	controller.advance(0.0)
	assert_false(
		controller.has_active_reconcile_job(),
		"static tree spawn does not start a full selectable reconcile job"
	)
	assert_almost_eq(float(controller.get("_reconcile_elapsed")), 0.0, 0.0001,
		"static resource spawn leaves reconcile timer untouched")
	var sheep := ResourceNodeEntity.new()
	sheep.setup_with_home(7002, &"sheep", 100, Vector3(4.0, 0.0, 2.0))
	world.add_child(sheep)
	world.selectables.append(sheep)
	world.entity_spawned.emit(sheep)
	assert_greater(float(controller.get_tracked_animal_count()), 0.0,
		"sheep spawn tracked incrementally")
	assert_false(controller.has_active_reconcile_job(),
		"animal spawn does not start a full selectable reconcile job")
	controller.detach_all()
	controller.queue_free()
	await get_scene_tree().process_frame
