extends "res://tests/framework/test_case.gd"
## Environment / presentation render-optimization guardrails:
## ground detail removal, biome dressing batching, cloud merge, static resource
## MultiMesh batching and the burning-effect dynamic light budget.


class FakeWorld extends Node3D:
	signal entity_spawned(entity: Node)
	signal entity_removed(entity_id: int)
	var resource_nodes: Array = []

	func get_resource_nodes() -> Array:
		return resource_nodes

	func spawn_resource(node: Node3D) -> void:
		resource_nodes.append(node)
		add_child(node)
		entity_spawned.emit(node)

	func remove_resource(node: Node3D) -> void:
		var entity_id: int = int(node.get("entity_id"))
		resource_nodes.erase(node)
		remove_child(node)
		node.queue_free()
		entity_removed.emit(entity_id)


var map_def: MapDefinition = null


func before_each() -> void:
	map_def = load("res://data/maps/test_valley.tres") as MapDefinition


func test_procedural_ground_cover_builds_no_detail_meshes() -> void:
	var cover := ProceduralGroundCover.new()
	add_root_node(cover)
	cover.build(null, map_def)
	assert_eq(cover.get_child_count(), 0, "no grass/pebble MultiMesh children")
	assert_eq(int(cover.get_meta(&"grass_count", -1)), 0, "grass count zero")
	assert_eq(int(cover.get_meta(&"rock_count", -1)), 0, "rock count zero")
	var diag: Dictionary = cover.get_diagnostics()
	assert_eq(int(diag["grass_total"]), 0, "diagnostics grass_total")
	assert_eq(int(diag["rock_total"]), 0, "diagnostics rock_total")
	assert_true(bool(diag["built"]), "cover still marks built")


func test_biome_dressing_batches_props_and_drops_clutter() -> void:
	for biome: StringName in [&"meadow", &"forest", &"desert", &"swamp"]:
		var map := Node3D.new()
		add_root_node(map)
		var root: Node3D = ValleyBiomeDressing.rebuild(map, map_def, biome)
		assert_not_null(root, "biome root built for %s" % String(biome))
		var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
		assert_eq(meshes.size(), 1, "%s: individual prop meshes merged into one node" % String(biome))
		if meshes.size() == 1:
			var merged: MeshInstance3D = meshes[0] as MeshInstance3D
			assert_true(merged.mesh != null and merged.mesh.get_surface_count() > 0, "%s: merged mesh has surfaces" % String(biome))
			assert_eq(merged.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: merged props cast no shadows" % String(biome))
		for forbidden: String in [
			"Wildflower", "CloverPatch", "SoilPatch", "PebbleMultiMesh",
			"Mushroom", "FernMultiMesh", "LeafLitter", "FlowerBMultiMesh",
			"Bone_", "MossClump", "RootMultiMesh",
		]:
			var matches: Array[Node] = root.find_children("*%s*" % forbidden, "", true, false)
			assert_eq(matches.size(), 0, "%s: removed clutter %s" % [String(biome), forbidden])


func test_backdrop_clouds_are_one_merged_mesh() -> void:
	var map := Node3D.new()
	add_root_node(map)
	var backdrop: Node3D = ValleyBackdrop.build(map_def, map, false)
	var clouds: Node3D = backdrop.get_node_or_null("BackdropClouds") as Node3D
	assert_not_null(clouds, "cloud node exists")
	var puffs: Array[Node] = clouds.find_children("*", "MeshInstance3D", true, false)
	assert_eq(puffs.size(), 1, "all cloud puffs merged into one mesh")
	if puffs.size() == 1:
		var cloud_mesh: MeshInstance3D = puffs[0] as MeshInstance3D
		assert_true(cloud_mesh.mesh != null and cloud_mesh.mesh.get_surface_count() == 1, "single cloud surface")
		assert_eq(cloud_mesh.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "clouds cast no shadows")


func test_resource_batcher_collapses_static_models_and_preserves_entities() -> void:
	var world := FakeWorld.new()
	add_root_node(world)
	var tree := ResourceNodeEntity.new()
	tree.setup(1, &"tree", 100, &"pine")
	tree.position = Vector3(12.0, 3.0, -7.0)
	world.spawn_resource(tree)
	var visual_root: Node3D = tree.call("get_visual_root") as Node3D
	assert_not_null(visual_root, "tree visual root exists")
	var before_meshes: int = visual_root.find_children("*", "MeshInstance3D", true, false).size()
	assert_true(before_meshes > 10, "tree model starts with many parts")
	var batcher := EnvironmentResourceBatcher.new()
	batcher.name = "ResourceVisualBatches"
	add_root_node(batcher)
	batcher.sync(world)
	assert_eq(batcher.get_batched_entity_count(), 1, "tree entity batched")
	assert_greater(float(batcher.get_source_meshes_removed()), 10.0, "source mesh parts removed")
	assert_eq(visual_root.find_children("*", "MeshInstance3D", true, false).size(), 0, "model parts live in MultiMesh")
	assert_eq(tree.position, Vector3(12.0, 3.0, -7.0), "entity position untouched")
	assert_eq(tree.get_remaining(), 100, "gameplay state untouched")
	assert_false(tree.is_queued_for_deletion(), "entity stays alive")
	var diag: Dictionary = batcher.get_diagnostics()
	assert_eq(int(diag["groups"]), 1, "one spatial/model group")
	assert_true(int(diag["draw_surfaces"]) > 0, "merged mesh has surfaces")
	var batch_root: Node = batcher
	var mmi: MultiMeshInstance3D = null
	for child: Node in batch_root.get_children():
		if child is MultiMeshInstance3D:
			mmi = child as MultiMeshInstance3D
			break
	assert_not_null(mmi, "MultiMeshInstance3D created")
	assert_eq(mmi.multimesh.visible_instance_count, 1, "one visible batch slot")
	assert_eq(mmi.multimesh.mesh.get_surface_count(), 1, "tree materials collapse into one vertex-colored surface")
	var color_arrays: Variant = mmi.multimesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_true(color_arrays is PackedColorArray, "baked palette albedo stored as vertex colors")
	# Visibility toggle (fog / frustum culling) hides the batched slot state.
	visual_root.visible = false
	await get_scene_tree().process_frame
	assert_true(batcher.is_entity_slot_hidden(1), "hidden VisualRoot hides slot")
	visual_root.visible = true
	await get_scene_tree().process_frame
	assert_false(batcher.is_entity_slot_hidden(1), "visible VisualRoot restores slot")
	# Model rebuild (stage change) is immediately re-batched via signal.
	ResourceNodeVisualSync.rebuild_model(tree)
	await get_scene_tree().process_frame
	assert_eq(visual_root.find_children("*", "MeshInstance3D", true, false).size(), 0, "rebuilt model re-batched")
	assert_eq(batcher.get_batched_entity_count(), 1, "still one batched tree")
	# Entity removal releases the slot immediately.
	world.remove_resource(tree)
	assert_eq(batcher.get_batched_entity_count(), 0, "removed entity unbatched")
	await get_scene_tree().process_frame
	var active_groups: int = int((batcher.get_diagnostics() as Dictionary).get("active_groups", 0))
	assert_eq(active_groups, 0, "empty batch group inactive")


func test_animated_resource_batch_preserves_pivots_and_accessibility_watcher() -> void:
	var world := FakeWorld.new()
	add_root_node(world)
	var sheep := ResourceNodeEntity.new()
	sheep.setup(7, &"sheep", 10)
	sheep.position = Vector3(4.0, 0.0, 2.0)
	world.spawn_resource(sheep)
	await get_scene_tree().process_frame
	var visual_root: Node3D = sheep.call("get_visual_root") as Node3D
	assert_not_null(visual_root, "sheep visual root exists")
	# Animation pivots survive full-geometry batching for SheepAnimator.
	for pivot_name: String in ["Ewe", "EweBody", "NeckPivot", "TailPivot", "LegFL", "LegFR", "LegBL", "LegBR"]:
		assert_not_null(visual_root.find_child(pivot_name, true, false), "sheep pivot %s preserved" % pivot_name)
	assert_eq(visual_root.find_children("*", "MeshInstance3D", true, false).size(), 0, "sheep mesh parts batched out of the node tree")
	var animator := SheepAnimator.new()
	assert_true(animator.bind(visual_root, 7), "SheepAnimator still binds to batched model")
	animator.advance(0.1, &"graze", false, 0.0)
	animator.unbind()
	# Per-entity accessibility polling is disabled; a shared watcher owns updates.
	assert_false(sheep.is_processing(), "resource node no longer polls accessibility per frame")
	assert_true(
		AccessibilityModeWatcher.is_watching(Callable(sheep, "refresh_accessibility_visuals")),
		"resource node registered with shared accessibility watcher"
	)

func test_burning_effect_caps_active_dynamic_lights() -> void:
	var parent := Node3D.new()
	add_root_node(parent)
	var effects: Array[BurningEffect] = []
	var total: int = BurningEffect.MAX_ACTIVE_FIRE_LIGHTS + 2
	for i: int in range(total):
		var effect := BurningEffect.new()
		effect.set_auto_process(false)
		parent.add_child(effect)
		effect.configure(1.4, 1.0, 1.0)
		effect.set_active(true)
		effect.advance(0.05)
		effects.append(effect)
	assert_eq(BurningEffect.get_active_fire_light_count(), BurningEffect.MAX_ACTIVE_FIRE_LIGHTS, "fire lights capped")
	var visible_lights: int = 0
	for effect: BurningEffect in effects:
		assert_not_null(effect.get_light(), "light node still exists")
		assert_eq(effect.get_flame_count(), 6, "flames preserved")
		assert_eq(effect.get_smoke_count(), 4, "smoke preserved")
		if effect.get_light().visible:
			visible_lights += 1
			assert_greater(effect.get_light_energy(), 0.0, "lit fire has energy")
		else:
			assert_almost_eq(effect.get_light_energy(), 0.0, 0.001, "unlit fire has zero energy")
	assert_eq(visible_lights, BurningEffect.MAX_ACTIVE_FIRE_LIGHTS, "only budgeted lights visible")
	effects[0].set_active(false)
	effects[total - 1].advance(0.05)
	assert_eq(BurningEffect.get_active_fire_light_count(), BurningEffect.MAX_ACTIVE_FIRE_LIGHTS, "released slot reclaimed")
	assert_true(effects[total - 1].get_light().visible, "waiting burning building receives freed slot")
