extends "res://tests/framework/test_case.gd"
## Verifies staged construction models: stage 0/1/2 geometry changes with
## completion progress, unfinished sites render full-size at every progress
## (VisualRoot is never growth-squashed), the finished model returns on
## completion and stage geometry is cheap.

const BARRACKS_ID: StringName = &"building.barracks"


func _make_definition(building_id: StringName, model_key: StringName) -> BuildingDefinition:
	var definition := BuildingDefinition.new()
	definition.building_id = building_id
	definition.display_name = "Stage Test Building"
	definition.model_key = model_key
	definition.max_health = 400.0
	definition.footprint = Vector2(2.4, 2.4)
	definition.build_time_seconds = 10.0
	definition.role_summary = "Synthetic definition for construction stage tests."
	return definition


func _make_building(entity_id: int, definition: BuildingDefinition, constructed: bool) -> BuildingEntity:
	var building := BuildingEntity.new()
	building.setup(entity_id, definition, TeamColors.PLAYER_ID, constructed)
	return building


func _load_barracks_def() -> BuildingDefinition:
	return SkirmishContentRegistry.get_building_definition(BARRACKS_ID)


func _count_named(root: Node, target_name: String) -> int:
	var total: int = 0
	if String(root.name) == target_name:
		total += 1
	for child: Node in root.get_children():
		total += _count_named(child, target_name)
	return total


## Counts MeshInstance3D descendants whose mesh is (or extends) [param kind].
## Duplicate sibling node names are auto-renamed by Godot, so stages are
## verified by geometry/material rather than by node names.
func _count_mesh_kind(root: Node, kind: String) -> int:
	var total: int = 0
	if root is MeshInstance3D and (root as MeshInstance3D).mesh != null:
		var mesh: Mesh = (root as MeshInstance3D).mesh
		if mesh.is_class(kind):
			total += 1
	for child: Node in root.get_children():
		total += _count_mesh_kind(child, kind)
	return total


func _count_mesh_material(root: Node, mat_id: StringName) -> int:
	var total: int = 0
	if root is MeshInstance3D:
		var material: Material = (root as MeshInstance3D).material_override
		if material != null and material == PlaceholderPalette.material(mat_id):
			total += 1
	for child: Node in root.get_children():
		total += _count_mesh_material(child, mat_id)
	return total


func _visible_mesh_count(root: Node) -> int:
	var total: int = 0
	if root is Node3D and not (root as Node3D).visible:
		return 0
	if root is MeshInstance3D:
		total += 1
	for child: Node in root.get_children():
		total += _visible_mesh_count(child)
	return total


func _visible_bounds(node: Node3D) -> AABB:
	return BuildingGrounding.model_bounds(node)


func test_stage_for_progress_thresholds_and_ids() -> void:
	assert_eq(BuildingConstructionVisual.STAGE_COUNT, 3, "three construction stages before completion")
	assert_eq(BuildingConstructionVisual.stage_for_progress(0.0, false), 0, "0% is stage 0")
	assert_eq(BuildingConstructionVisual.stage_for_progress(0.329, false), 0, "32.9% is stage 0")
	assert_eq(BuildingConstructionVisual.stage_for_progress(0.33, false), 1, "33% starts stage 1")
	assert_eq(BuildingConstructionVisual.stage_for_progress(0.659, false), 1, "65.9% is stage 1")
	assert_eq(BuildingConstructionVisual.stage_for_progress(0.66, false), 2, "66% starts stage 2")
	assert_eq(BuildingConstructionVisual.stage_for_progress(0.999, false), 2, "99.9% is stage 2")
	assert_eq(BuildingConstructionVisual.stage_for_progress(1.0, false), 2, "unfinished 100% flag still shows stage 2")
	assert_eq(BuildingConstructionVisual.stage_for_progress(0.0, true), 3, "constructed forces complete")
	assert_eq(BuildingConstructionVisual.stage_for_progress(1.0, true), 3, "constructed 100% is complete")
	assert_eq(BuildingConstructionVisual.stage_for_progress(NAN, false), 0, "non-finite progress falls back to stage 0")
	assert_eq(BuildingConstructionVisual.stage_for_progress(-5.0, false), 0, "negative progress clamps to stage 0")


func test_construction_stages_change_with_progress_and_finished_model_returns_full_height() -> void:
	var definition: BuildingDefinition = _load_barracks_def()
	assert_not_null(definition, "barracks definition loads")
	if definition == null:
		return
	var building: BuildingEntity = _make_building(2101, definition, false)
	add_root_node(building)
	var visual_root: Node3D = building.get_visual_root()
	var model: Node3D = building.get_primary_model()
	var cv: BuildingConstructionVisual = building.get_construction_visual()
	assert_not_null(model, "finished model node exists")
	assert_not_null(cv, "construction visual exists")
	if model == null or cv == null:
		return
	assert_true(cv.get_parent() == visual_root, "construction visual lives under VisualRoot")
	assert_eq(String(visual_root.get_child(0).name), "Foundation", "Foundation stays the first VisualRoot child")
	var model_bounds: AABB = BuildingGrounding.model_bounds(model)
	var model_height: float = model_bounds.end.y
	assert_greater(model_height, 2.0, "barracks model has real height")
	# --- Stage 0 (0%) -------------------------------------------------------
	assert_eq(cv.get_stage_index(), 0, "fresh site shows stage 0")
	assert_true(cv.visible, "construction visual visible while unfinished")
	assert_false(model.visible, "finished model hidden while unfinished")
	assert_false(cv.is_showing_finished_model(), "construction visual reports finished model hidden")
	var stage0: Node3D = cv.get_active_stage_node()
	assert_not_null(stage0, "stage 0 node exists")
	if stage0 == null:
		return
	assert_eq(String(stage0.name), "Stage0_PadScaffold", "stage 0 node name")
	assert_true(stage0.visible, "stage 0 visible")
	assert_eq(_count_named(cv, "Stage1_WallsScaffold"), 1, "stage 1 node exists but hidden")
	assert_eq(_count_named(cv, "Stage2_ShellScaffold"), 1, "stage 2 node exists but hidden")
	assert_true(cv.get_stage_node(1) != null and not cv.get_stage_node(1).visible, "stage 1 hidden at 0%")
	assert_true(cv.get_stage_node(2) != null and not cv.get_stage_node(2).visible, "stage 2 hidden at 0%")
	assert_greater(float(_count_mesh_kind(stage0, "BoxMesh")), 0.0, "stage 0 has foundation pad boxes")
	assert_greater(float(_count_mesh_kind(stage0, "CylinderMesh")), 3.0, "stage 0 has 4 scaffold posts (cylinders)")
	assert_greater(float(_count_mesh_kind(stage0, "BoxMesh")), 5.0, "stage 0 has pad + scaffold rail boxes")
	assert_greater(float(_count_mesh_material(stage0, &"wood_light")), 1.0, "stage 0 has a leaning ladder (wood_light rails)")
	assert_eq(_count_mesh_material(stage0, &"plaster"), 0, "stage 0 has no plaster walls yet")
	var bounds0: AABB = _visible_bounds(stage0)
	assert_greater(bounds0.end.y, 1.2, "stage 0 scaffold has readable height")
	assert_true(stage0.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE), "stage 0 renders at full size")
	assert_true(visual_root.scale.is_equal_approx(Vector3.ONE), "unfinished VisualRoot scale stays ONE at 0%")
	# --- 20% stays Stage 0 --------------------------------------------------
	assert_false(building.advance_construction(0.20), "20% unfinished")
	assert_eq(cv.get_stage_index(), 0, "20% still stage 0")
	assert_true(cv.get_active_stage_node() == stage0, "stage 0 node stays stable between updates")
	# --- Stage 1 (45%) ------------------------------------------------------
	assert_false(building.advance_construction(0.25), "45% unfinished")
	assert_eq(cv.get_stage_index(), 1, "45% shows stage 1")
	var stage1: Node3D = cv.get_active_stage_node()
	assert_not_null(stage1, "stage 1 node exists")
	if stage1 == null:
		return
	assert_eq(String(stage1.name), "Stage1_WallsScaffold", "stage 1 node name")
	assert_false(stage0.visible, "stage 0 hidden at 45%")
	assert_true(stage1.visible, "stage 1 visible at 45%")
	assert_eq(cv.get_stage_node(2).visible, false, "stage 2 hidden at 45%")
	assert_greater(float(_count_mesh_material(stage1, &"plaster")), 4.0, "stage 1 shows partial plaster walls")
	assert_greater(float(_count_mesh_kind(stage1, "CylinderMesh")), 3.0, "stage 1 keeps the scaffold posts")
	assert_greater(float(_count_mesh_material(stage1, &"wood_dark")), 1.0, "stage 1 includes timber doorway/brace pieces")
	assert_false(model.visible, "finished model still hidden at 45%")
	var bounds1: AABB = _visible_bounds(stage1)
	assert_greater(bounds1.end.y, bounds0.end.y, "stage 1 rises higher than stage 0")
	assert_greater(bounds1.end.y, BuildingConstructionVisual.PAD_TOP_Y + 0.5, "stage 1 walls have real height")
	assert_true(stage1.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE), "stage 1 renders at full size")
	# --- Stage 2 (70%) ------------------------------------------------------
	assert_false(building.advance_construction(0.25), "70% unfinished")
	assert_eq(cv.get_stage_index(), 2, "70% shows stage 2")
	var stage2: Node3D = cv.get_active_stage_node()
	assert_not_null(stage2, "stage 2 node exists")
	if stage2 == null:
		return
	assert_eq(String(stage2.name), "Stage2_ShellScaffold", "stage 2 node name")
	assert_false(stage0.visible and stage1.visible, "earlier stages hidden at 70%")
	assert_true(stage2.visible, "stage 2 visible at 70%")
	assert_eq(_count_named(stage2, "PartialModel"), 1, "stage 2 embeds a partial finished model")
	assert_greater(float(_count_mesh_kind(stage2, "CylinderMesh")), 3.0, "stage 2 has top scaffold posts")
	assert_greater(float(_count_mesh_material(stage2, &"plank")), 1.0, "stage 2 has plank rails/rafters")
	assert_false(model.visible, "finished model still hidden at 70%")
	var partial: Node3D = stage2.find_child("PartialModel", true, false) as Node3D
	assert_not_null(partial, "partial model node found")
	if partial != null:
		assert_true(partial.visible, "partial model itself visible")
		assert_greater(float(_visible_mesh_count(partial)), 4.0, "partial model keeps the lower built shell")
		assert_true(_visible_mesh_count(partial) < PlaceholderPalette.count_meshes(partial), "partial model hides upper roof/spire meshes")
	var bounds2: AABB = _visible_bounds(stage2)
	assert_greater(bounds2.end.y, model_height, "stage 2 scaffold reaches above the shell")
	assert_true(stage2.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE), "stage 2 renders at full size")
	# --- 95% stays Stage 2 --------------------------------------------------
	assert_false(building.advance_construction(0.25), "95% unfinished")
	assert_eq(cv.get_stage_index(), 2, "95% still shows stage 2")
	# --- 100% completion ----------------------------------------------------
	var health_before: float = building.get_health()
	assert_true(building.advance_construction(0.05), "construction completes")
	assert_true(building.is_constructed(), "building is constructed")
	assert_almost_eq(building.get_construction_progress(), 1.0, 0.0001, "progress clamps to 1.0")
	assert_almost_eq(building.get_health(), health_before, 0.001, "construction visuals never alter health")
	assert_eq(cv.get_stage_index(), BuildingConstructionVisual.STAGE_COMPLETE, "100% shows complete stage")
	assert_false(cv.visible, "construction visual hides at 100%")
	assert_false(cv.has_built_geometry(), "stage geometry is released on completion")
	assert_eq(cv.get_stage_mesh_count(), 0, "no stage meshes remain after completion")
	assert_null(cv.get_active_stage_node(), "no active stage node after completion")
	assert_true(model.visible, "finished model visible at 100%")
	assert_true(cv.is_showing_finished_model(), "finished model reported visible")
	assert_true(visual_root.scale.is_equal_approx(Vector3.ONE), "completed VisualRoot scale is full height")
	assert_almost_eq(visual_root.scale.y, 1.0, 0.0001, "completed VisualRoot height is not squashed")
	assert_true(model.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE), "finished model renders at full height")
	assert_almost_eq(BuildingGrounding.model_bounds(model).end.y, model_height, 0.001, "finished model keeps its full height")
	assert_false(building.advance_construction(0.5), "advance_construction ignores calls once complete")
	assert_almost_eq(building.get_construction_progress(), 1.0, 0.0001, "progress stays clamped at 1.0")
	assert_false(building.advance_construction(-1.0), "negative progress is rejected")
	assert_false(building.advance_construction(NAN), "non-finite progress is rejected")


func test_full_scale_construction_never_grows_and_stages_render_at_full_size() -> void:
	var definition: BuildingDefinition = _load_barracks_def()
	if definition == null:
		fail("barracks definition missing")
		return
	var building: BuildingEntity = _make_building(2201, definition, false)
	add_root_node(building)
	var visual_root: Node3D = building.get_visual_root()
	var cv: BuildingConstructionVisual = building.get_construction_visual()
	var model: Node3D = building.get_primary_model()
	var foundation: Node3D = visual_root.get_node_or_null("Foundation") as Node3D
	if cv == null or model == null or foundation == null:
		fail("construction visual, model or foundation missing")
		return
	# Full-scale contract: base/rest scales are always ONE and the root never grows.
	var samples: Array[Dictionary] = [
		{"delta": 0.0, "label": "0%", "stage": BuildingConstructionVisual.STAGE_PAD_SCAFFOLD},
		{"delta": 0.1, "label": "10%", "stage": BuildingConstructionVisual.STAGE_PAD_SCAFFOLD},
		{"delta": 0.3, "label": "40%", "stage": BuildingConstructionVisual.STAGE_WALLS_SCAFFOLD},
		{"delta": 0.35, "label": "75%", "stage": BuildingConstructionVisual.STAGE_SHELL_SCAFFOLD},
		{"delta": 0.24, "label": "99%", "stage": BuildingConstructionVisual.STAGE_SHELL_SCAFFOLD},
	]
	for sample: Dictionary in samples:
		var delta: float = float(sample["delta"])
		if delta > 0.0:
			assert_false(building.advance_construction(delta), "%s unfinished" % String(sample["label"]))
		assert_almost_eq(building.get_construction_progress(), float(sample["label"].trim_suffix("%").to_float()) / 100.0, 0.0001, "%s progress" % String(sample["label"]))
		assert_eq(visual_root.scale, Vector3.ONE, "VisualRoot scale is exactly ONE at %s" % String(sample["label"]))
		assert_eq(building.get_visual_rest_scale(), Vector3.ONE, "rest scale is ONE at %s" % String(sample["label"]))
		assert_eq(building.get_visual_base_scale(), Vector3.ONE, "base scale is ONE at %s" % String(sample["label"]))
		assert_eq(cv.scale, Vector3.ONE, "construction visual root scale stays ONE at %s" % String(sample["label"]))
		assert_eq(foundation.scale, Vector3.ONE, "foundation scale stays ONE at %s" % String(sample["label"]))
		assert_eq(model.scale, Vector3.ONE, "finished model scale stays ONE at %s" % String(sample["label"]))
		# The only per-frame process is the accessibility palette watcher; it
		# never counter-scales construction geometry.
		building._process(0.016)
		assert_eq(visual_root.scale, Vector3.ONE, "palette watcher never scales VisualRoot at %s" % String(sample["label"]))
		assert_eq(cv.get_stage_index(), int(sample["stage"]), "%s shows expected stage" % String(sample["label"]))
		var stage_node: Node3D = cv.get_active_stage_node()
		assert_not_null(stage_node, "%s has an active stage node" % String(sample["label"]))
		if stage_node != null:
			assert_true(stage_node.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE), "%s stage renders full size" % String(sample["label"]))
		assert_false(model.visible, "%s finished model hidden" % String(sample["label"]))
		assert_true(cv.visible, "%s construction visual visible" % String(sample["label"]))
	# Completion: clean swap to the finished model, still full scale, no pop.
	assert_true(building.advance_construction(0.01), "construction completes")
	assert_true(building.is_constructed(), "building constructed")
	assert_eq(visual_root.scale, Vector3.ONE, "VisualRoot scale stays exactly ONE at completion")
	assert_eq(building.get_visual_rest_scale(), Vector3.ONE, "rest scale stays ONE at completion")
	assert_eq(building.get_visual_base_scale(), Vector3.ONE, "base scale stays ONE at completion")
	assert_eq(cv.scale, Vector3.ONE, "construction visual scale stays ONE at completion")
	assert_eq(foundation.scale, Vector3.ONE, "foundation scale stays ONE at completion")
	assert_eq(model.scale, Vector3.ONE, "finished model scale is ONE at completion (no pop)")
	assert_false(cv.visible, "construction visual hides at completion")
	assert_true(model.visible, "finished model visible at completion")
	building._process(0.016)
	assert_eq(visual_root.scale, Vector3.ONE, "completed building keeps full scale through its palette watcher tick")


func test_constructed_buildings_build_no_stage_geometry_and_upgrade_rebuilds_cleanly() -> void:
	var building_ids: Array[StringName] = [
		&"building.healing_shrine", &"building.watchtower", &"building.wooden_wall", &"building.field", &"building.campfire",
	]
	for index: int in range(building_ids.size()):
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_ids[index])
		if definition == null:
			fail("%s definition missing" % String(building_ids[index]))
			continue
		var building: BuildingEntity = _make_building(2300 + index, definition, true)
		add_root_node(building)
		var cv: BuildingConstructionVisual = building.get_construction_visual()
		assert_not_null(cv, "%s has a construction visual node" % String(building_ids[index]))
		if cv == null:
			continue
		assert_eq(cv.get_stage_index(), BuildingConstructionVisual.STAGE_COMPLETE, "%s constructed starts complete" % String(building_ids[index]))
		assert_false(cv.visible, "%s construction visual hidden" % String(building_ids[index]))
		assert_false(cv.has_built_geometry(), "%s allocates no stage geometry" % String(building_ids[index]))
		assert_eq(cv.get_stage_mesh_count(), 0, "%s has zero stage meshes" % String(building_ids[index]))
		var model: Node3D = building.get_primary_model()
		assert_not_null(model, "%s finished model present" % String(building_ids[index]))
		if model != null:
			assert_true(model.visible, "%s finished model visible" % String(building_ids[index]))
			assert_eq(String(model.name).begins_with("Fallback"), false, "%s uses its factory model" % String(building_ids[index]))
		assert_true(building.get_visual_root().scale.is_equal_approx(Vector3.ONE), "%s finished scale is ONE" % String(building_ids[index]))
	var watchtower_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.watchtower")
	var guard_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.guard_tower")
	if watchtower_def == null or guard_def == null:
		fail("tower definitions missing")
		return
	var tower: BuildingEntity = _make_building(2350, watchtower_def, true)
	add_root_node(tower)
	var old_cv: BuildingConstructionVisual = tower.get_construction_visual()
	assert_true(tower.begin_upgrade(guard_def), "tower upgrade begins")
	assert_true(tower.advance_upgrade(1.0), "tower upgrade work completes")
	assert_true(tower.complete_upgrade(), "tower upgrade swaps definition")
	await wait_physics_frames(1)
	var new_cv: BuildingConstructionVisual = tower.get_construction_visual()
	assert_not_null(new_cv, "upgraded tower has a construction visual")
	if new_cv != null:
		assert_true(new_cv != old_cv, "construction visual rebuilt for the new tier")
		assert_eq(_count_named(tower.get_visual_root(), BuildingConstructionVisual.NODE_NAME), 1, "exactly one construction visual after upgrade")
		assert_eq(new_cv.get_stage_index(), BuildingConstructionVisual.STAGE_COMPLETE, "upgraded tower is complete")
		assert_false(new_cv.has_built_geometry(), "upgraded tower builds no stage geometry")
	assert_eq(String(tower.get_visual_root().get_child(0).name), "Foundation", "foundation stays first after upgrade rebuild")
	var tower_model: Node3D = tower.get_primary_model()
	assert_not_null(tower_model, "upgraded model present")
	if tower_model != null:
		assert_true(tower_model.visible, "upgraded finished model visible")
		assert_true(tower_model.scale.is_equal_approx(Vector3.ONE), "upgraded finished model scale is ONE")


func test_stage_geometry_is_cheap_for_all_representative_buildings_and_fallback_model() -> void:
	var building_ids: Array[StringName] = [
		&"building.barracks", &"building.watchtower", &"building.grand_bastion", &"building.dawnspire_sanctum", &"building.campfire", &"building.field",
	]
	for index: int in range(building_ids.size()):
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_ids[index])
		if definition == null:
			fail("%s definition missing" % String(building_ids[index]))
			continue
		var building: BuildingEntity = _make_building(2400 + index, definition, false)
		add_root_node(building)
		var cv: BuildingConstructionVisual = building.get_construction_visual()
		if cv == null:
			fail("%s construction visual missing" % String(building_ids[index]))
			continue
		var stage2: Node3D = cv.get_stage_node(2)
		assert_not_null(stage2, "%s has a stage 2 node" % String(building_ids[index]))
		assert_true(cv.get_stage_mesh_count() > 20, "%s stages contain readable geometry" % String(building_ids[index]))
		assert_true(cv.get_stage_mesh_count() <= 260, "%s stage geometry stays within budget (got %d)" % [String(building_ids[index]), cv.get_stage_mesh_count()])
		assert_eq(cv.find_children("*", "CollisionObject3D", true, false).size(), 0, "%s stages add no physics bodies" % String(building_ids[index]))
		building.advance_construction(0.7)
		var partial: Node3D = cv.get_active_stage_node()
		assert_true(partial != null and String(partial.name) == "Stage2_ShellScaffold", "%s reaches stage 2 at 70%%" % String(building_ids[index]))
		building.advance_construction(0.3)
		assert_true(building.is_constructed(), "%s completes" % String(building_ids[index]))
		assert_false(cv.has_built_geometry(), "%s releases stage geometry on completion" % String(building_ids[index]))
		var visual_root: Node3D = building.get_visual_root()
		assert_true(visual_root.scale.is_equal_approx(Vector3.ONE), "%s finishes at full scale" % String(building_ids[index]))
	# Synthetic definition without a factory model uses the fallback primitive.
	var fallback_def: BuildingDefinition = _make_definition(&"building.test_stage_fallback", &"")
	var fallback_building: BuildingEntity = _make_building(2450, fallback_def, false)
	add_root_node(fallback_building)
	var fallback_cv: BuildingConstructionVisual = fallback_building.get_construction_visual()
	var fallback_model: Node3D = fallback_building.get_primary_model()
	assert_not_null(fallback_cv, "fallback building has construction visual")
	assert_not_null(fallback_model, "fallback building has a primary model")
	if fallback_cv == null or fallback_model == null:
		return
	assert_eq(String(fallback_model.name), "FallbackVisual", "unknown model key uses the fallback box")
	assert_false(fallback_model.visible, "fallback model hidden while building")
	assert_eq(fallback_cv.get_stage_index(), 0, "fallback building starts at stage 0")
	fallback_building.advance_construction(0.7)
	assert_eq(fallback_cv.get_stage_index(), 2, "fallback building reaches stage 2")
	assert_true(fallback_cv.get_active_stage_node() != null, "fallback stage 2 renders")
	assert_true(fallback_cv.has_built_geometry(), "fallback stages built")
	assert_true(fallback_building.advance_construction(0.3), "fallback building completes")
	assert_true(fallback_model.visible, "fallback model visible after completion")
	assert_true(fallback_cv.is_showing_finished_model(), "fallback finished model reported visible")
	assert_false(fallback_cv.has_built_geometry(), "fallback stage geometry released")
	assert_true(fallback_building.get_visual_root().scale.is_equal_approx(Vector3.ONE), "fallback finishes at full height")
