extends "res://tests/framework/test_case.gd"
## Resource age gating (Iron -> Feudal, Mana -> Castle) and 12 m depleted-node
## auto-retarget selection with age-lock filtering.


class StubWorld:
	extends RefCounted
	var order: int = 1
	var nodes: Array[ResourceNodeEntity] = []

	func get_current_age_definition(_player_id: int) -> Dictionary:
		return {"order": order}

	func get_resource_nodes() -> Array[ResourceNodeEntity]:
		return nodes

	func collect_resource_nodes_in_rect(
		rect: Rect2, out: Array[ResourceNodeEntity], _include_hidden: bool = true
	) -> void:
		out.clear()
		for node: ResourceNodeEntity in nodes:
			if node != null and is_instance_valid(node) and rect.has_point(
				Vector2(node.global_position.x, node.global_position.z)
			):
				out.append(node)

	func is_entity_visible_to(_player_id: int, _node: Variant) -> bool:
		return true

	func get_player_team(player_id: int) -> int:
		return player_id

	func is_tree_work_occupied(_node_id: int, _worker_id: int) -> bool:
		return false


func _worker(player_id: int = 1) -> SkirmishUnitEntity:
	var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.worker")
	var unit := SkirmishUnitEntity.new()
	unit.setup(9800 + player_id, definition, player_id)
	unit.position = Vector3(0.0, 0.0, 0.0)
	add_root_node(unit)
	return unit


func _node(entity_id: int, kind: StringName, amount: int, pos: Vector3) -> ResourceNodeEntity:
	var node := ResourceNodeEntity.new()
	node.setup_with_home(entity_id, kind, amount, pos)
	node.position = pos
	add_root_node(node)
	return node


func test_age_gates_iron_feudal_and_mana_castle() -> void:
	var world := StubWorld.new()
	world.order = 1
	assert_false(ResourceAgeRules.is_unlocked(world, 1, &"iron"), "iron locked in Outpost")
	assert_false(ResourceAgeRules.is_unlocked(world, 1, &"mana"), "mana locked in Outpost")
	assert_true(ResourceAgeRules.is_unlocked(world, 1, &"wood"), "wood always unlocked")
	assert_eq(ResourceAgeRules.locked_feedback(&"iron"), "Iron requires the Feudal Age.")
	assert_eq(ResourceAgeRules.locked_feedback(&"mana"), "Mana requires the Castle Age.")
	world.order = 2
	assert_true(ResourceAgeRules.is_unlocked(world, 1, &"iron"), "iron unlocked in Feudal")
	assert_false(ResourceAgeRules.is_unlocked(world, 1, &"mana"), "mana still locked in Feudal")
	world.order = 3
	assert_true(ResourceAgeRules.is_unlocked(world, 1, &"mana"), "mana unlocked in Castle")
	assert_true(ResourceAgeRules.is_unlocked(null, 1, &"iron"), "world-less call defaults unlocked")


func test_retarget_respects_12m_radius_and_deterministic_tiebreak() -> void:
	var world := StubWorld.new()
	world.order = 3
	var worker: SkirmishUnitEntity = _worker(1)
	var near_a: ResourceNodeEntity = _node(9901, &"stone", 300, Vector3(5.0, 0.0, 0.0))
	var near_b: ResourceNodeEntity = _node(9902, &"stone", 300, Vector3(-5.0, 0.0, 0.0))
	var far: ResourceNodeEntity = _node(9903, &"stone", 300, Vector3(20.0, 0.0, 0.0))
	world.nodes = [far, near_b, near_a] as Array[ResourceNodeEntity]
	var picked: ResourceNodeEntity = WorkerRetargetRules.find_nearest(
		world, worker, &"stone", [] as Array[int]
	)
	assert_eq(picked, near_a, "equal 5 m ties break by lowest entity id")
	world.nodes = [far] as Array[ResourceNodeEntity]
	var none: ResourceNodeEntity = WorkerRetargetRules.find_nearest(
		world, worker, &"stone", [] as Array[int]
	)
	assert_null(none, "nodes beyond 12 m are not auto-retargeted")


func test_retarget_skips_age_locked_nodes_and_depleted_exclude() -> void:
	var world := StubWorld.new()
	world.order = 2
	var worker: SkirmishUnitEntity = _worker(1)
	var iron: ResourceNodeEntity = _node(9910, &"iron", 300, Vector3(3.0, 0.0, 0.0))
	var mana: ResourceNodeEntity = _node(9911, &"mana", 300, Vector3(2.0, 0.0, 0.0))
	var stone: ResourceNodeEntity = _node(9912, &"stone", 300, Vector3(4.0, 0.0, 0.0))
	world.nodes = [mana, iron, stone] as Array[ResourceNodeEntity]
	var picked_iron: ResourceNodeEntity = WorkerRetargetRules.find_nearest(
		world, worker, &"iron", [] as Array[int]
	)
	assert_eq(picked_iron, iron, "iron unlocked in Feudal")
	var picked_mana: ResourceNodeEntity = WorkerRetargetRules.find_nearest(
		world, worker, &"mana", [] as Array[int]
	)
	assert_null(picked_mana, "mana skipped while locked in Feudal")
	var excluded: Array[int] = [9912]
	assert_null(
		WorkerRetargetRules.find_nearest(world, worker, &"stone", excluded),
		"excluded depleted node skipped"
	)
	var iron_worker: SkirmishUnitEntity = _worker(2)
	world.order = 1
	picked_iron = WorkerRetargetRules.find_nearest(world, iron_worker, &"iron", [] as Array[int])
	assert_null(picked_iron, "iron skipped in Outpost")
