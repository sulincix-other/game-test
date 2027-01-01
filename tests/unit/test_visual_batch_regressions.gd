extends "res://tests/framework/test_case.gd"
## Regression coverage for presentation batching/construction visuals:
## - repeated construction sites instantiate non-empty stage templates
## - local_fast batching always composes the entity/VisualRoot transform
## - nested animated pivots compose from their animated ancestor's local chain
## - transformed/non-Node3D parents fall back to exact global transforms
## - idle units keep limb domains attached when the entity moves/rotates

const DT: float = 1.0 / 60.0


func after_each() -> void:
	UnitMultiMeshBatch.clear_all()


func _count_meshes(node: Node) -> int:
	var total: int = 0
	if node is MeshInstance3D:
		total += 1
	for child: Node in node.get_children():
		total += _count_meshes(child)
	return total


func test_construction_stage_templates_repeat_site_has_meshes() -> void:
	BuildingConstructionVisual._stage_template_cache.clear()
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.house")
	assert_not_null(definition, "house definition exists")
	if definition == null:
		return
	var first := BuildingEntity.new()
	first.setup(9101, definition, 1, false)
	add_root_node(first)
	var second := BuildingEntity.new()
	second.setup(9102, definition, 1, false)
	add_root_node(second)
	await get_scene_tree().process_frame
	for stage: int in [BuildingConstructionVisual.STAGE_PAD_SCAFFOLD, BuildingConstructionVisual.STAGE_WALLS_SCAFFOLD, BuildingConstructionVisual.STAGE_SHELL_SCAFFOLD]:
		var progress: float = 0.0 if stage == 0 else (0.4 if stage == 1 else 0.7)
		var first_visual: BuildingConstructionVisual = first.get_construction_visual()
		var second_visual: BuildingConstructionVisual = second.get_construction_visual()
		assert_not_null(first_visual, "first site construction visual exists")
		assert_not_null(second_visual, "second site construction visual exists")
		if first_visual == null or second_visual == null:
			return
		first_visual.update_state(progress, false)
		second_visual.update_state(progress, false)
		var first_stage: Node3D = first_visual.get_stage_node(stage)
		var second_stage: Node3D = second_visual.get_stage_node(stage)
		assert_not_null(first_stage, "first site stage %d node exists" % stage)
		assert_not_null(second_stage, "second site stage %d node exists" % stage)
		if first_stage == null or second_stage == null:
			continue
		assert_greater(float(_count_meshes(first_stage)), 0.0, "first site stage %d has meshes" % stage)
		assert_eq(
			_count_meshes(second_stage), _count_meshes(first_stage),
			"second site stage %d matches first site mesh count" % stage
		)


func test_carcass_local_fast_batch_follows_sheep_position() -> void:
	var sheep := ResourceNodeEntity.new()
	sheep.setup_with_home(9201, &"sheep", 100, Vector3(7.0, 0.0, -4.0))
	sheep.position = Vector3(7.0, 0.0, -4.0)
	add_root_node(sheep)
	await get_scene_tree().process_frame
	sheep._enter_carcass()
	var visual_root: Node3D = sheep.get_visual_root()
	assert_not_null(visual_root, "sheep visual root exists")
	if visual_root == null:
		return
	var model: Node3D = visual_root.get_child(visual_root.get_child_count() - 1) as Node3D
	assert_not_null(model, "carcass model exists")
	if model == null:
		return
	assert_true(model.has_meta(UnitMultiMeshBatch.META_BINDING), "carcass model has a MultiMesh binding")
	if not model.has_meta(UnitMultiMeshBatch.META_BINDING):
		return
	var binding: Variant = model.get_meta(UnitMultiMeshBatch.META_BINDING)
	assert_true(bool(binding.local_fast), "carcass root domain uses local_fast path")
	UnitMultiMeshBatch._tick()
	var domain: Variant = binding.domains[0]
	assert_true(bool(domain.has_last), "carcass domain transform was written")
	var expected: Vector3 = (domain.domain_root as Node3D).global_transform.origin
	assert_almost_eq(
		(domain.last_inst as Transform3D).origin.distance_to(expected), 0.0, 0.01,
		"carcass MultiMesh instance stays at the model world position"
	)
	assert_greater((domain.last_inst as Transform3D).origin.distance_to(Vector3.ZERO), 1.0,
		"carcass instance is not stranded at world origin")


func test_nested_animated_pivot_domain_tracks_global_transform() -> void:
	var visual_root := Node3D.new()
	visual_root.position = Vector3(4.0, 0.0, 2.0)
	add_root_node(visual_root)
	var model: Node3D = SheepModelBuilder.build_sheep()
	visual_root.add_child(model)
	var stats: Dictionary = AnimatedResourceBatcher.batch_model(model, &"sheep")
	assert_true(bool(stats.get("applied", false)), "sheep model batches")
	assert_true(model.has_meta(UnitMultiMeshBatch.META_BINDING), "sheep binding registered")
	if not model.has_meta(UnitMultiMeshBatch.META_BINDING):
		return
	var binding: Variant = model.get_meta(UnitMultiMeshBatch.META_BINDING)
	assert_false(bool(binding.local_fast), "non-Node3D parent uses exact global fallback")
	var animator := SheepAnimator.new()
	assert_true(animator.bind(visual_root, 9301), "sheep animator binds to batched model")
	animator.advance(0.8, &"graze", false, 0.0)
	UnitMultiMeshBatch._tick()
	var neck: Node3D = visual_root.find_child("NeckPivot", true, false) as Node3D
	assert_not_null(neck, "NeckPivot preserved")
	var found_neck: bool = false
	for raw_domain: Variant in binding.domains:
		var domain: Variant = raw_domain
		var root: Node3D = domain.domain_root as Node3D
		assert_true(bool(domain.has_last), "domain %s written" % root.name)
		var expected: Transform3D = root.global_transform
		assert_almost_eq(
			(domain.last_inst as Transform3D).origin.distance_to(expected.origin), 0.0, 0.01,
			"domain %s follows animated parent" % root.name
		)
		if root == neck:
			found_neck = true
	assert_true(found_neck, "NeckPivot has its own batch domain")
	animator.unbind()


func test_nested_animated_pivot_uses_local_fast_chain() -> void:
	var entity := Node3D.new()
	entity.position = Vector3(5.0, 0.0, -3.0)
	entity.rotation.y = 0.7
	add_root_node(entity)
	var visual_root := Node3D.new()
	visual_root.position = Vector3(0.0, 0.15, 0.0)
	entity.add_child(visual_root)
	var model: Node3D = SheepModelBuilder.build_sheep()
	visual_root.add_child(model)
	var stats: Dictionary = AnimatedResourceBatcher.batch_model(model, &"sheep")
	assert_true(bool(stats.get("applied", false)), "sheep model batches")
	assert_true(model.has_meta(UnitMultiMeshBatch.META_BINDING), "sheep binding registered")
	if not model.has_meta(UnitMultiMeshBatch.META_BINDING):
		return
	var binding: Variant = model.get_meta(UnitMultiMeshBatch.META_BINDING)
	assert_true(bool(binding.local_fast), "nested animated pivots use local_fast chain")
	var animator := SheepAnimator.new()
	assert_true(animator.bind(visual_root, 9311), "sheep animator binds")
	animator.advance(0.8, &"graze", false, 0.0)
	UnitMultiMeshBatch._tick()
	var neck: Node3D = visual_root.find_child("NeckPivot", true, false) as Node3D
	assert_not_null(neck, "NeckPivot preserved")
	var found_neck: bool = false
	for raw_domain: Variant in binding.domains:
		var domain: Variant = raw_domain
		var root: Node3D = domain.domain_root as Node3D
		assert_true(bool(domain.has_last), "domain %s written" % root.name)
		var actual: Transform3D = domain.last_inst as Transform3D
		var expected: Transform3D = root.global_transform
		assert_almost_eq(
			actual.origin.distance_to(expected.origin), 0.0, 0.01,
			"domain %s origin matches global transform" % root.name
		)
		assert_almost_eq(
			actual.basis.x.distance_to(expected.basis.x)
				+ actual.basis.y.distance_to(expected.basis.y)
				+ actual.basis.z.distance_to(expected.basis.z),
			0.0, 0.01, "domain %s basis matches global transform" % root.name
		)
		if root == neck:
			found_neck = true
	assert_true(found_neck, "NeckPivot has its own batch domain")
	animator.unbind()


func test_transformed_ancestor_uses_global_fallback() -> void:
	var parent := Node3D.new()
	parent.position = Vector3(2.0, 0.0, 1.0)
	add_root_node(parent)
	var entity := Node3D.new()
	parent.add_child(entity)
	var visual_root := Node3D.new()
	entity.add_child(visual_root)
	var model: Node3D = SheepModelBuilder.build_sheep()
	visual_root.add_child(model)
	var stats: Dictionary = AnimatedResourceBatcher.batch_model(model, &"sheep")
	assert_true(bool(stats.get("applied", false)), "sheep model batches")
	if not model.has_meta(UnitMultiMeshBatch.META_BINDING):
		return
	var binding: Variant = model.get_meta(UnitMultiMeshBatch.META_BINDING)
	assert_false(bool(binding.local_fast), "transformed ancestor disables local_fast")
	UnitMultiMeshBatch._tick()
	for raw_domain: Variant in binding.domains:
		var domain: Variant = raw_domain
		var root: Node3D = domain.domain_root as Node3D
		var actual: Transform3D = domain.last_inst as Transform3D
		var expected: Transform3D = root.global_transform
		assert_almost_eq(
			actual.origin.distance_to(expected.origin), 0.0, 0.01,
			"fallback domain %s follows transformed ancestor" % root.name
		)


func _is_descendant_of(node: Node, root: Node) -> bool:
	var current: Node = node.get_parent()
	while current != null:
		if current == root:
			return true
		current = current.get_parent()
	return false


func test_cached_unit_template_rebinds_rig_info_per_instance() -> void:
	var first: Node3D = UnitModelBatcher.build_unit_visual(&"unit.worker", "rig_rebind_test")
	var second: Node3D = UnitModelBatcher.build_unit_visual(&"unit.worker", "rig_rebind_test")
	assert_not_null(first, "first worker template model exists")
	assert_not_null(second, "second worker template model exists")
	if first == null or second == null:
		return
	var info_first: Dictionary = HandAttachmentRig.get_rig_info(first)
	var info_second: Dictionary = HandAttachmentRig.get_rig_info(second)
	assert_true(bool(info_first.get("applied", false)), "first worker rig applied")
	assert_true(bool(info_second.get("applied", false)), "second worker rig applied")
	var anchors_first: Dictionary = info_first.get("anchors", {}) as Dictionary
	var anchors_second: Dictionary = info_second.get("anchors", {}) as Dictionary
	var anchor_first: Variant = anchors_first.get(&"right")
	var anchor_second: Variant = anchors_second.get(&"right")
	assert_true(is_instance_valid(anchor_first) and anchor_first is Node3D, "first anchor is a live node")
	assert_true(is_instance_valid(anchor_second) and anchor_second is Node3D, "second anchor is a live node")
	if is_instance_valid(anchor_first) and anchor_first is Node3D and is_instance_valid(anchor_second) and anchor_second is Node3D:
		assert_true(_is_descendant_of(anchor_first as Node, first), "first anchor belongs to first model")
		assert_true(_is_descendant_of(anchor_second as Node, second), "second anchor belongs to second model")
		assert_true(anchor_first != anchor_second, "template instances do not share anchors")
	var attachments_second: Array = info_second.get("attachments", []) as Array
	assert_greater(float(attachments_second.size()), 0.0, "second worker has attachment records")
	for entry: Variant in attachments_second:
		if not (entry is Dictionary):
			continue
		var node: Variant = (entry as Dictionary).get("node")
		assert_true(is_instance_valid(node) and node is Node3D, "second attachment node is live")
		if is_instance_valid(node) and node is Node3D:
			assert_true(_is_descendant_of(node as Node, second), "second attachment belongs to second model")


func test_idle_unit_limbs_stay_attached_after_entity_move() -> void:
	var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.militia")
	assert_not_null(definition, "militia definition exists")
	if definition == null:
		return
	var unit := SkirmishUnitEntity.new()
	unit.setup(9401, definition, 1)
	unit.position = Vector3(3.0, 0.0, 4.0)
	add_root_node(unit)
	await get_scene_tree().process_frame
	var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_unit(unit, false)
	assert_not_null(animator, "militia animator attaches")
	if animator == null:
		return
	animator.clear_sync_hook()
	for _i: int in range(40):
		animator.advance(DT)
	var record := SkirmishAnimRecord.new()
	record.entity = unit
	record.entity_id = unit.entity_id
	record.kind = &"unit"
	record.animator = animator
	record.unit_entity = unit
	record.visual_root = unit.get_visual_root()
	record.lod_idle = true
	record.last_health = unit._state._current_health
	record.last_task = &"idle"
	record.last_cooldown = unit._attack_cooldown
	var advanced: bool = SkirmishAnimUnitUpdater.try_advance_steady_idle(record, 0.05)
	assert_true(advanced, "steady-idle fast path advances the unit")
	unit.position = Vector3(9.0, 0.0, -2.0)
	unit.rotation.y = 1.2
	UnitMultiMeshBatch._tick()
	var visual_root: Node3D = unit.get_visual_root()
	var model: Node3D = visual_root.get_child(0) as Node3D
	assert_true(model.has_meta(UnitMultiMeshBatch.META_BINDING), "unit model has a MultiMesh binding")
	if not model.has_meta(UnitMultiMeshBatch.META_BINDING):
		return
	var binding: Variant = model.get_meta(UnitMultiMeshBatch.META_BINDING)
	var found_arm: bool = false
	for raw_domain: Variant in binding.domains:
		var domain: Variant = raw_domain
		var root: Node3D = domain.domain_root as Node3D
		var expected: Transform3D = root.global_transform
		assert_almost_eq(
			(domain.last_inst as Transform3D).origin.distance_to(expected.origin), 0.0, 0.01,
			"limb/root domain %s follows moved entity" % root.name
		)
		if String(root.name) == "ArmLeft":
			found_arm = true
			assert_greater(
				(domain.last_inst as Transform3D).origin.distance_to(model.global_transform.origin),
				0.05, "ArmLeft stays offset at the shoulder instead of detaching"
			)
	assert_true(found_arm, "ArmLeft has its own batch domain")
