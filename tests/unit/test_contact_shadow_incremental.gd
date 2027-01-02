extends "res://tests/framework/test_case.gd"
## Contact-shadow incremental static rebuilds: unit spawns must not rescan the
## ~1,700 world tree list, tree removal/addition must only touch the tree
## section (building section shifted) without rebuilding unrelated unit data.


class FakeShadowWorld extends Node3D:
	signal entity_spawned(entity)
	signal entity_removed(entity_id)
	signal unit_trained(unit)
	signal building_completed(building)
	signal building_upgraded(building, previous_id, new_id)
	signal building_construction_canceled(building_entity_id, refund)
	signal tree_felled(node_id, world_position, variant)
	signal sapling_planted(node_id, world_position, variant)
	signal sapling_matured(node_id, world_position, variant)

	var units: Array = []
	var buildings: Array = []
	var trees: Array = []
	var tree_queries: int = 0
	var building_queries: int = 0

	func get_active_player_ids() -> Array: return [1]
	func get_units(_player_id: int) -> Array: return units
	func get_buildings(_player_id: int) -> Array:
		building_queries += 1
		return buildings
	func get_tree_nodes() -> Array:
		tree_queries += 1
		return trees


class FakeShadowUnit extends Node3D:
	func get_visual_root() -> Node3D:
		return self


class FakeShadowMap extends Node3D:
	var definition: MapDefinition = null


func test_contact_shadow_incremental_tree_and_unit_refresh() -> void:
	var world := FakeShadowWorld.new()
	add_root_node(world)
	var map := FakeShadowMap.new()
	add_root_node(map)
	var unit_a := FakeShadowUnit.new()
	world.add_child(unit_a)
	world.units = [unit_a]
	var tree_a := ResourceNodeEntity.new()
	tree_a.setup_with_home(9101, &"tree", 100, Vector3(2.0, 0.0, 1.0), &"pine")
	world.add_child(tree_a)
	world.trees = [tree_a]
	var building := Node3D.new()
	building.set("entity_id", 9201)
	building.position = Vector3(-4.0, 0.0, 3.0)
	world.add_child(building)
	world.buildings = [building]
	var field := ContactShadowField.new()
	add_root_node(field)
	field.configure(world, map)
	assert_eq(field.get_visible_shadow_count(), 3, "one tree + one building + one unit")
	# Unit-only spawn must not rescan trees/buildings.
	var trees_before: int = world.tree_queries
	var buildings_before: int = world.building_queries
	var unit_b := FakeShadowUnit.new()
	world.add_child(unit_b)
	world.units.append(unit_b)
	world.entity_spawned.emit(unit_b)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(world.tree_queries, trees_before, "unit spawn does not query trees")
	assert_eq(world.building_queries, buildings_before, "unit spawn does not query buildings")
	assert_eq(field.get_visible_shadow_count(), 4, "unit shadow added")
	# Tree removal is incremental (swap-remove) and never rescans the tree set.
	world.trees.remove_at(0)
	world.entity_removed.emit(9101)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(world.tree_queries, trees_before, "tree removal does not rescan trees")
	assert_eq(world.building_queries, buildings_before, "tree removal reuses building items")
	assert_eq(field.get_visible_shadow_count(), 3, "tree + unit + building counts after removal")
	# New tree is added to the tree section without a full rescan.
	var tree_b := ResourceNodeEntity.new()
	tree_b.setup_with_home(9102, &"tree", 100, Vector3(5.0, 0.0, -2.0), &"oak")
	world.add_child(tree_b)
	world.trees.append(tree_b)
	world.entity_spawned.emit(tree_b)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(world.tree_queries, trees_before, "new tree is added incrementally")
	assert_eq(field.get_visible_shadow_count(), 4, "new tree shadow added")
	# Tree felled signal precedes entity_removed; removal owns the slot cleanup.
	world.trees.remove_at(0)
	world.tree_felled.emit(9102, Vector3(5.0, 0.0, -2.0), &"oak")
	world.entity_removed.emit(9102)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(world.tree_queries, trees_before, "felled tree handled without rescan")
	assert_eq(field.get_visible_shadow_count(), 3, "felled tree shadow removed")
	field.set_auto_process(false)
	field.set_auto_process(true)
	field.queue_free()
	await get_scene_tree().process_frame
