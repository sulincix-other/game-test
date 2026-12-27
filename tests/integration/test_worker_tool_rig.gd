extends "res://tests/framework/test_case.gd"
## Integration tests: real SkirmishWorld + SkirmishAnimationController pick the
## job-aware worker tool (WorkerToolRig -> WorkerToolRules -> animator.set_tool_kind
## -> HandAttachmentRig) live as orders/targets/specializations change, while
## soldiers keep their B1 weapon/offhand kinds and generic tool pose.

const PLAYER: int = 1
const STEP: float = 0.1
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")


class StubFieldBuilding:
	extends Node
	var definition: BuildingDefinition = null
	var flag: bool = false

	func is_field() -> bool:
		return flag


class StubPlainBuilding:
	extends Node
	var definition: BuildingDefinition = null


class StubResourceNode:
	extends Node
	var gathered_kind: StringName = &""

	func get_gathered_kind() -> StringName:
		return gathered_kind


class StubWorker:
	extends Node3D
	var worker_flag: bool = true
	var task: StringName = &"idle"
	var target_id: int = 0
	var carried_kind: StringName = &""
	var spec_id: StringName = &""

	func is_worker() -> bool:
		return worker_flag

	func get_worker_task() -> StringName:
		return task

	func get_task_target_id() -> int:
		return target_id

	func get_carried_kind() -> StringName:
		return carried_kind

	func get_specialization() -> StringName:
		return spec_id


class StubWorld:
	extends Node3D
	var resources_by_id: Dictionary = {}
	var buildings_by_id: Dictionary = {}

	func get_resource_node_by_id(id: int) -> Node:
		return resources_by_id.get(id) as Node

	func get_building_by_id(id: int) -> Node:
		return buildings_by_id.get(id) as Node


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestWorkerToolWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _make_controller(world: SkirmishWorld) -> SkirmishAnimationController:
	var controller := SkirmishAnimationController.new()
	controller.name = "WorkerToolAnimations"
	controller.set_auto_process(false)
	add_root_node(controller)
	controller.configure(world)
	return controller


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _workers(world: SkirmishWorld) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker():
			result.append(unit)
	return result


func _soldiers(world: SkirmishWorld) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if not unit.is_worker():
			result.append(unit)
	return result


func _town_center(world: SkirmishWorld) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _find_resource(world: SkirmishWorld, kind: StringName) -> ResourceNodeEntity:
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == kind and node.is_alive() and node.get_remaining() > 0:
			return node
	return null


func _find_open_position(world: SkirmishWorld, building_id: StringName, center: Vector3) -> Vector3:
	for ring: int in range(1, 14):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 1.5 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if bool(world.can_place_building(PLAYER, building_id, candidate, false)["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _tick(world: SkirmishWorld, controller: SkirmishAnimationController, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0001:
		var slice: float = minf(STEP, remaining)
		world.advance(slice)
		controller.advance(slice)
		remaining -= slice


func _rig_root(unit: SkirmishUnitEntity) -> Node3D:
	var visual_root: Node3D = unit.get_visual_root()
	if visual_root == null:
		return null
	if HandAttachmentRig.is_applied(visual_root):
		return visual_root
	for child: Node in visual_root.get_children():
		if child is Node3D and HandAttachmentRig.is_applied(child as Node3D):
			return child as Node3D
	return null


func _attachment_node(unit: SkirmishUnitEntity, node_name: String) -> Node3D:
	var rig: Node3D = _rig_root(unit)
	if rig == null:
		return null
	for entry: Variant in HandAttachmentRig.get_rig_info(rig).get("attachments", []) as Array:
		var record: Dictionary = entry as Dictionary
		var node: Variant = record.get("node")
		if node is Node3D and is_instance_valid(node as Node3D) and String((node as Node3D).name) == node_name:
			return node as Node3D
	return null


func _right_anchor(unit: SkirmishUnitEntity) -> Node3D:
	var rig: Node3D = _rig_root(unit)
	if rig == null:
		return null
	return HandAttachmentRig.get_hand_anchor(rig, &"right")


func _job_tool(unit: SkirmishUnitEntity, kind: StringName) -> Node3D:
	var anchor: Node3D = _right_anchor(unit)
	if anchor == null:
		return null
	return anchor.get_node_or_null(NodePath("JobTool_" + String(kind))) as Node3D


func test_gather_targets_switch_worker_tool_live_in_right_hand() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var animator: ProceduralAnimator = controller.get_animator_for(worker.entity_id)
	assert_not_null(animator, "worker animator attached")
	if animator == null:
		return
	assert_eq(animator.get_weapon_kind(), &"axe", "B1 worker weapon kind kept")
	assert_eq(animator.get_offhand_kind(), &"none", "B1 worker offhand kind kept")
	# 1. Idle generic worker: axe in the right hand.
	controller.advance(STEP)
	assert_eq(animator.get_tool_kind(), &"axe", "idle generic worker holds axe")
	var job_axe: Node3D = _job_tool(worker, &"axe")
	assert_not_null(job_axe, "JobTool_axe exists after controller attach")
	if job_axe != null:
		assert_eq(job_axe.get_parent(), _right_anchor(worker), "JobTool_axe sits under HandAnchorRight")
	var felling: Node3D = _attachment_node(worker, "FellingAxe")
	assert_true(felling != null and felling.visible, "authored FellingAxe is the visible axe")
	assert_true(job_axe != null and not job_axe.visible, "hidden JobTool_axe placeholder stays hidden")
	# 2. Chop a tree -> axe.
	var tree: ResourceNodeEntity = _find_resource(world, &"tree")
	assert_not_null(tree, "test map has a standing tree")
	if tree == null:
		return
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), tree.entity_id), "gather tree accepted")
	controller.advance(STEP)
	assert_eq(animator.get_tool_kind(), &"axe", "tree gather keeps axe")
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.GATHER, "tree gather drives GATHER pose")
	var arm_before: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
	controller.advance(0.25)
	assert_true(animator.get_limb_rotation_offset(&"arm_r") != arm_before, "held axe animates with the arm")
	# 3. Reassign to stone -> pickaxe in the same right hand anchor, no re-attach.
	var stone: ResourceNodeEntity = _find_resource(world, &"stone")
	assert_not_null(stone, "test map has stone")
	if stone == null:
		return
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), stone.entity_id), "gather stone accepted")
	controller.advance(STEP)
	assert_eq(animator.get_tool_kind(), &"pickaxe", "stone gather switches animator to pickaxe")
	var pickaxe: Node3D = _job_tool(worker, &"pickaxe")
	assert_not_null(pickaxe, "JobTool_pickaxe generated on demand")
	if pickaxe != null:
		assert_eq(pickaxe.get_parent(), _right_anchor(worker), "JobTool_pickaxe under HandAnchorRight")
		assert_true(pickaxe.visible, "JobTool_pickaxe visible")
	assert_true(felling != null and not felling.visible, "authored FellingAxe hidden while mining")
	var rig_info: Dictionary = HandAttachmentRig.get_rig_info(_rig_root(worker))
	assert_eq(rig_info.get("tool_kind", &""), &"pickaxe", "rig info records pickaxe")
	assert_eq(animator.get_weapon_kind(), &"axe", "weapon kind untouched by tool switch")
	assert_eq(controller.get_animator_for(worker.entity_id), animator, "animator not re-attached")
	# 4. Berry bush -> sickle.
	var berry: ResourceNodeEntity = _find_resource(world, &"berry")
	if berry != null:
		assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), berry.entity_id), "gather berry accepted")
		controller.advance(STEP)
		assert_eq(animator.get_tool_kind(), &"sickle", "berry gather switches to sickle")
		var sickle: Node3D = _job_tool(worker, &"sickle")
		assert_true(sickle != null and sickle.visible, "JobTool_sickle visible under right anchor")
	# 5. Sheep -> knife.
	var sheep: ResourceNodeEntity = _find_resource(world, &"sheep")
	if sheep != null:
		assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), sheep.entity_id), "gather sheep accepted")
		controller.advance(STEP)
		assert_eq(animator.get_tool_kind(), &"knife", "sheep harvest switches to knife")
		var knife: Node3D = _job_tool(worker, &"knife")
		assert_true(knife != null and knife.visible, "JobTool_knife visible under right anchor")
	# 6. Stop -> back to the idle generic axe.
	assert_true(world.request_stop(PLAYER, _ids([worker.entity_id])), "stop accepted")
	controller.advance(STEP)
	assert_eq(animator.get_tool_kind(), &"axe", "stop returns generic worker to axe")
	assert_true(felling != null and felling.visible, "FellingAxe visible again after stop")


func test_build_site_shows_hammer_and_build_mode() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var camp: BuildingEntity = _town_center(world)
	assert_not_null(camp, "town center exists")
	if camp == null:
		return
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.barracks", camp.global_position)
	var position: Vector3 = _find_open_position(world, &"building.barracks", camp.global_position)
	assert_true(is_finite(position.x), "found a buildable spot")
	var result: Dictionary = world.request_build(PLAYER, _ids([worker.entity_id]), &"building.barracks", position)
	assert_true(bool(result["ok"]), "request_build accepted: %s" % str(result.get("reason", "")))
	if not bool(result["ok"]):
		return
	var site: BuildingEntity = result["building"] as BuildingEntity
	_tick(world, controller, 0.3)
	var animator: ProceduralAnimator = controller.get_animator_for(worker.entity_id)
	assert_not_null(animator, "worker animator attached")
	if animator == null:
		return
	assert_eq(worker.get_worker_task(), &"build", "worker assigned to build")
	assert_eq(animator.get_tool_kind(), &"hammer", "build order switches worker to hammer")
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.BUILD, "build order drives BUILD pose")
	var hammer: Node3D = _job_tool(worker, &"hammer")
	assert_true(hammer != null and hammer.visible, "JobTool_hammer visible under right anchor")
	if hammer != null:
		assert_eq(hammer.get_parent(), _right_anchor(worker), "JobTool_hammer parented to HandAnchorRight")
	assert_true(site != null and not site.is_constructed(), "site is still under construction")
	var felling: Node3D = _attachment_node(worker, "FellingAxe")
	assert_true(felling != null and not felling.visible, "authored axe hidden while hammering")
	# Assign to build again after a stop: hammer returns without re-attach.
	assert_true(world.request_stop(PLAYER, _ids([worker.entity_id])), "stop accepted")
	_tick(world, controller, 0.1)
	assert_eq(animator.get_tool_kind(), &"axe", "stopped builder without specialization returns axe")
	assert_true(world.request_assign_build(PLAYER, _ids([worker.entity_id]), site.entity_id), "re-assign build accepted")
	_tick(world, controller, 0.1)
	assert_eq(animator.get_tool_kind(), &"hammer", "re-assigned build uses hammer again")
	assert_eq(controller.get_animator_for(worker.entity_id), animator, "animator reused")


func test_deliver_carried_resources_switch_tool() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var camp: BuildingEntity = _town_center(world)
	var animator: ProceduralAnimator = controller.get_animator_for(worker.entity_id)
	assert_not_null(animator, "worker animator attached")
	if animator == null or camp == null:
		return
	worker.set_carried(&"stone", 5)
	worker.order_deliver(0, camp.entity_id)
	controller.advance(STEP)
	assert_eq(worker.get_worker_task(), &"deliver", "unit is delivering")
	assert_eq(worker.get_carried_kind(), &"stone", "carrying stone")
	assert_eq(animator.get_tool_kind(), &"pickaxe", "delivering stone uses pickaxe")
	var pickaxe: Node3D = _job_tool(worker, &"pickaxe")
	assert_true(pickaxe != null and pickaxe.visible, "JobTool_pickaxe visible while delivering stone")
	worker.set_carried(&"wood", 4)
	worker.order_deliver(0, camp.entity_id)
	controller.advance(STEP)
	assert_eq(animator.get_tool_kind(), &"axe", "delivering wood uses axe")
	worker.set_carried(&"food", 3)
	worker.order_deliver(0, camp.entity_id)
	controller.advance(STEP)
	assert_eq(animator.get_tool_kind(), &"sickle", "delivering food uses sickle")
	assert_true(controller.get_animator_for(worker.entity_id) == animator, "animator reused across deliveries")


func test_idle_specialists_keep_signature_tool_and_gather_overrides() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	assert_true(workers.size() >= 2, "world starts with at least two workers")
	if workers.size() < 2:
		return
	var miner: SkirmishUnitEntity = workers[0]
	var farmer: SkirmishUnitEntity = workers[1]
	assert_true(bool(world.request_specialize_worker(PLAYER, miner.entity_id, &"worker.miner")["ok"]), "miner specialization accepted")
	assert_true(bool(world.request_specialize_worker(PLAYER, farmer.entity_id, &"worker.farmer")["ok"]), "farmer specialization accepted")
	var miner_anim: ProceduralAnimator = controller.get_animator_for(miner.entity_id)
	var farmer_anim: ProceduralAnimator = controller.get_animator_for(farmer.entity_id)
	assert_not_null(miner_anim, "miner animator attached")
	assert_not_null(farmer_anim, "farmer animator attached")
	if miner_anim == null or farmer_anim == null:
		return
	controller.advance(STEP)
	assert_eq(miner_anim.get_tool_kind(), &"pickaxe", "idle miner holds pickaxe")
	var miner_tool: Node3D = _job_tool(miner, &"pickaxe")
	assert_true(miner_tool != null and miner_tool.visible, "idle miner JobTool_pickaxe visible in right hand")
	assert_eq(farmer_anim.get_tool_kind(), &"hoe", "idle farmer holds hoe")
	var farmer_tool: Node3D = _job_tool(farmer, &"hoe")
	assert_true(farmer_tool != null and farmer_tool.visible, "idle farmer JobTool_hoe visible in right hand")
	# Gathering stone keeps pickaxe for the miner; stopping returns to idle default.
	var stone: ResourceNodeEntity = _find_resource(world, &"stone")
	if stone != null:
		assert_true(world.request_gather(PLAYER, _ids([miner.entity_id]), stone.entity_id), "miner gather stone accepted")
		controller.advance(STEP)
		assert_eq(miner_anim.get_tool_kind(), &"pickaxe", "miner gathering stone uses pickaxe")
		assert_true(world.request_stop(PLAYER, _ids([miner.entity_id])), "miner stop accepted")
		controller.advance(STEP)
		assert_eq(miner_anim.get_tool_kind(), &"pickaxe", "stopped idle miner keeps pickaxe")
	# Farmer gathering berries overrides to sickle, then stop returns to hoe.
	var berry: ResourceNodeEntity = _find_resource(world, &"berry")
	if berry != null:
		assert_true(world.request_gather(PLAYER, _ids([farmer.entity_id]), berry.entity_id), "farmer gather berry accepted")
		controller.advance(STEP)
		assert_eq(farmer_anim.get_tool_kind(), &"sickle", "farmer gathering berries uses sickle")
		var sickle: Node3D = _job_tool(farmer, &"sickle")
		assert_true(sickle != null and sickle.visible, "farmer JobTool_sickle visible while picking berries")
		assert_true(world.request_stop(PLAYER, _ids([farmer.entity_id])), "farmer stop accepted")
		controller.advance(STEP)
		assert_eq(farmer_anim.get_tool_kind(), &"hoe", "stopped idle farmer returns to hoe")


func test_field_work_uses_hoe_on_real_field() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var camp: BuildingEntity = _town_center(world)
	assert_not_null(camp, "town center exists")
	if camp == null:
		return
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.field", camp.global_position)
	var position: Vector3 = _find_open_position(world, &"building.field", camp.global_position)
	var result: Dictionary = world.request_build(PLAYER, _ids([worker.entity_id]), &"building.field", position)
	assert_true(bool(result["ok"]), "request_build field accepted: %s" % str(result.get("reason", "")))
	if not bool(result["ok"]):
		return
	var field: BuildingEntity = result["building"] as BuildingEntity
	var animator: ProceduralAnimator = controller.get_animator_for(worker.entity_id)
	assert_not_null(field, "field site spawned")
	assert_not_null(animator, "worker animator attached")
	if field == null or animator == null:
		return
	controller.advance(STEP)
	assert_eq(animator.get_tool_kind(), &"hammer", "field construction site uses hammer")
	var steps: int = 0
	while not field.is_constructed() and steps < 400:
		_tick(world, controller, STEP)
		steps += 1
	assert_true(field.is_constructed(), "field completed by worker (steps=%d)" % steps)
	assert_true(bool(world.request_work_field(PLAYER, _ids([worker.entity_id]), field.entity_id)), "work field accepted")
	controller.advance(STEP)
	assert_eq(worker.get_worker_task(), &"gather", "field tending runs gather task")
	assert_eq(worker.get_task_target_id(), field.entity_id, "gather target is the field building")
	assert_eq(animator.get_tool_kind(), &"hoe", "tending a field switches the worker to hoe")
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.GATHER, "field tending drives GATHER pose")
	var hoe: Node3D = _job_tool(worker, &"hoe")
	assert_true(hoe != null and hoe.visible, "JobTool_hoe visible under right anchor")
	if hoe != null:
		assert_eq(hoe.get_parent(), _right_anchor(worker), "JobTool_hoe parented to HandAnchorRight")
	assert_true(world.request_stop(PLAYER, _ids([worker.entity_id])), "stop accepted")
	controller.advance(STEP)
	assert_eq(animator.get_tool_kind(), &"axe", "stopped generic worker returns to axe")


func test_defensive_field_resolution_stubs_and_invalid_inputs() -> void:
	var world: StubWorld = StubWorld.new()
	add_root_node(world)
	var worker: StubWorker = StubWorker.new()
	add_root_node(worker)
	# Defensive field detection: building WITHOUT is_field(), field_food_capacity > 0.
	var plain: StubPlainBuilding = StubPlainBuilding.new()
	add_root_node(plain)
	var field_def: BuildingDefinition = BuildingDefinition.new()
	field_def.field_food_capacity = 120
	plain.definition = field_def
	world.buildings_by_id[501] = plain
	worker.task = &"gather"
	worker.target_id = 501
	assert_eq(WorkerToolRig.resolve_target_kind(worker, world), &"field", "definition capacity resolves field target")
	assert_eq(WorkerToolRig.resolve_for_unit(worker, world), &"hoe", "field target without is_field() resolves hoe")
	# Building WITH is_field() returning false and non-field definition -> unknown target -> axe.
	var plain2: StubPlainBuilding = StubPlainBuilding.new()
	add_root_node(plain2)
	var house_def: BuildingDefinition = BuildingDefinition.new()
	house_def.field_food_capacity = 0
	plain2.definition = house_def
	world.buildings_by_id[502] = plain2
	worker.target_id = 502
	assert_eq(WorkerToolRig.resolve_target_kind(worker, world), &"", "non-field building yields no target kind")
	assert_eq(WorkerToolRig.resolve_for_unit(worker, world), &"axe", "gather non-field building falls back to axe")
	# Building with is_field() true and null definition still resolves field.
	var flagged: StubFieldBuilding = StubFieldBuilding.new()
	add_root_node(flagged)
	flagged.flag = true
	world.buildings_by_id[503] = flagged
	worker.target_id = 503
	assert_eq(WorkerToolRig.resolve_target_kind(worker, world), &"field", "is_field() true resolves field target")
	# Resource node target via get_gathered_kind().
	var node: StubResourceNode = StubResourceNode.new()
	add_root_node(node)
	node.gathered_kind = &"stone"
	world.resources_by_id[601] = node
	worker.target_id = 601
	assert_eq(WorkerToolRig.resolve_target_kind(worker, world), &"stone", "resource target kind from node")
	assert_eq(WorkerToolRig.resolve_for_unit(worker, world), &"pickaxe", "stub stone gather resolves pickaxe")
	node.gathered_kind = &"berry"
	assert_eq(WorkerToolRig.resolve_for_unit(worker, world), &"sickle", "stub berry gather resolves sickle")
	# Deliver uses carried kind, carried wood -> axe; build -> hammer.
	worker.task = &"deliver"
	worker.carried_kind = &"stone"
	assert_eq(WorkerToolRig.resolve_for_unit(worker, world), &"pickaxe", "stub deliver stone resolves pickaxe")
	worker.task = &"build"
	worker.target_id = 502
	assert_eq(WorkerToolRig.resolve_for_unit(worker, world), &"hammer", "stub build resolves hammer")
	# Idle specialization defaults.
	worker.task = &"idle"
	worker.spec_id = &"worker.scholar"
	assert_eq(WorkerToolRig.resolve_for_unit(worker, world), &"scroll", "stub idle scholar resolves scroll")
	# Non-workers / invalid inputs return &"".
	worker.worker_flag = false
	assert_eq(WorkerToolRig.resolve_for_unit(worker, world), &"", "non-worker returns empty")
	worker.worker_flag = true
	assert_eq(WorkerToolRig.resolve_for_unit(worker, null), &"", "null world leaves authored tool untouched")
	assert_eq(WorkerToolRig.resolve_for_unit(null, world), &"", "null unit returns empty")
	var plain_node: Node3D = Node3D.new()
	assert_eq(WorkerToolRig.resolve_for_unit(plain_node, world), &"", "node without worker API returns empty")
	plain_node.free()


func test_soldier_keeps_weapon_and_generic_tool_kind() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var soldiers: Array[SkirmishUnitEntity] = _soldiers(world)
	assert_true(soldiers.size() >= 1, "world starts with a soldier")
	if soldiers.is_empty():
		return
	var soldier: SkirmishUnitEntity = soldiers[0]
	var animator: ProceduralAnimator = controller.get_animator_for(soldier.entity_id)
	assert_not_null(animator, "soldier animator attached")
	if animator == null:
		return
	var key: StringName = soldier.definition.model_key
	var profile: Dictionary = EquipmentProfiles.get_profile(key)
	assert_false(profile.is_empty(), "soldier model has an equipment profile")
	assert_eq(animator.get_weapon_kind(), profile.get("weapon_kind", &""), "soldier weapon kind matches profile")
	assert_eq(animator.get_offhand_kind(), profile.get("offhand_kind", &"none"), "soldier offhand kind matches profile")
	_tick(world, controller, 0.5)
	assert_eq(animator.get_tool_kind(), &"generic", "non-worker keeps empty/generic tool kind (no tool pose)")
	assert_eq(animator.get_weapon_kind(), profile.get("weapon_kind", &""), "weapon kind preserved across controller ticks")
	assert_eq(animator.get_offhand_kind(), profile.get("offhand_kind", &"none"), "offhand kind preserved across controller ticks")
	var rig: Node3D = _rig_root(soldier)
	assert_not_null(rig, "soldier model is rigged")
	if rig != null:
		assert_eq(HandAttachmentRig.get_rig_info(rig).get("tool_kind", &""), &"", "soldier rig has no job tool kind")
		for child: Node in rig.find_children("JobTool_*", "Node3D", true, false):
			assert_true(false, "soldier must not gain generated job tools (%s)" % String(child.name))
