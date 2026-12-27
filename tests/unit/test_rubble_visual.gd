extends "res://tests/framework/test_case.gd"
## Verifies primitive-only rubble wreckage styles, placement and cap eviction.


func test_wall_tower_and_generic_styles_follow_definition() -> void:
	var wall_def := BuildingDefinition.new()
	wall_def.building_id = &"building.test_wall"
	wall_def.display_name = "Test Wall"
	wall_def.model_key = &"building.test_wall"
	wall_def.footprint = Vector2(2.0, 1.6)
	wall_def.blocks_movement = true
	var wall: RubbleVisual = RubbleVisual.create(wall_def, TeamColors.PLAYER_COLOR, Vector3(3.0, 0.0, -2.0))
	assert_not_null(wall, "wall rubble created without parent")
	if wall != null:
		assert_eq(wall.get_style(), &"wall", "blocks_movement definition yields wall style")
		assert_eq(wall.get_debris_count() >= 4, true, "wall rubble has at least 4 debris pieces")
		assert_eq(wall.get_footprint(), Vector2(2.0, 1.6), "wall footprint kept")
		assert_eq(wall.get_source_definition_id(), &"building.test_wall", "wall source id kept")
		assert_eq(wall.position, Vector3(3.0, 0.0, -2.0), "wall rubble placed at world position")
		assert_true(_max_debris_height(wall) <= 0.501, "wall debris stays low (<= 0.5 m)")
		_assert_common_rubble(wall, TeamColors.PLAYER_COLOR)
		wall.free()
	var tower_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.watchtower")
	if tower_def != null:
		var tower: RubbleVisual = RubbleVisual.create(tower_def, TeamColors.ENEMY_COLOR, Vector3(-1.0, 0.0, 4.0))
		assert_eq(tower.get_style(), &"tower", "watchtower yields tower style")
		assert_eq(tower.get_source_definition_id(), &"building.watchtower")
		assert_eq(tower.get_footprint(), tower_def.footprint, "tower footprint from definition")
		assert_true(tower.get_debris_count() >= 4, "tower rubble has at least 4 pieces")
		_assert_common_rubble(tower, TeamColors.ENEMY_COLOR)
		tower.free()
	else:
		fail("building.watchtower definition missing")
	for generic_id: StringName in [&"building.barracks", &"building.campfire"]:
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(generic_id)
		if definition == null:
			fail("missing definition %s" % String(generic_id))
			continue
		var rubble: RubbleVisual = RubbleVisual.create(definition, TeamColors.PLAYER_COLOR, Vector3.ZERO)
		assert_eq(rubble.get_style(), &"building", "%s yields generic building style" % String(generic_id))
		assert_eq(rubble.get_source_definition_id(), generic_id)
		assert_eq(rubble.get_footprint(), definition.footprint, "%s footprint" % String(generic_id))
		assert_true(rubble.get_debris_count() >= 4, "%s rubble has at least 4 pieces" % String(generic_id))
		_assert_common_rubble(rubble, TeamColors.PLAYER_COLOR)
		rubble.free()


func test_parent_placement_and_cap_eviction() -> void:
	var holder := Node3D.new()
	holder.name = "Battlefield"
	holder.position = Vector3(5.0, 0.0, 5.0)
	add_root_node(holder)
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	assert_not_null(definition, "barracks definition loads")
	if definition == null:
		return
	var spawned: Array[RubbleVisual] = []
	for index: int in range(5):
		var rubble: RubbleVisual = RubbleVisual.create(
			definition, TeamColors.PLAYER_COLOR, Vector3(6.0 + float(index), 0.0, 4.0), holder, 3
		)
		spawned.append(rubble)
		assert_eq(rubble.get_parent(), holder, "rubble parented under battlefield")
		assert_almost_eq(rubble.global_position.x, 6.0 + float(index), 0.001, "rubble at world x")
		assert_almost_eq(rubble.global_position.z, 4.0, 0.001, "rubble at world z")
	assert_eq(_count_rubble_children(holder), 3, "cap keeps only 3 rubble children")
	assert_true(spawned[0].get_parent() == null and spawned[0].is_queued_for_deletion(), "oldest rubble evicted first")
	assert_true(spawned[1].get_parent() == null and spawned[1].is_queued_for_deletion(), "second oldest evicted")
	assert_eq(spawned[2].get_parent(), holder, "newest three remain (2)")
	assert_eq(spawned[3].get_parent(), holder, "newest three remain (3)")
	assert_eq(spawned[4].get_parent(), holder, "newest three remain (4)")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(spawned[0]), "evicted rubble freed cleanly")
	assert_false(is_instance_valid(spawned[1]), "evicted rubble freed cleanly (2)")
	holder.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(holder), "battlefield frees rubble children cleanly")


func test_null_definition_and_null_parent_are_safe() -> void:
	var rubble: RubbleVisual = RubbleVisual.create(null, TeamColors.NEUTRAL_COLOR, Vector3(1.0, 0.0, 2.0), null)
	assert_not_null(rubble, "null definition still builds generic wreckage")
	assert_eq(rubble.get_parent(), null, "null parent leaves rubble unattached")
	assert_eq(rubble.get_style(), &"building", "null definition uses generic style")
	assert_eq(rubble.get_source_definition_id(), &"", "null definition has empty source id")
	assert_true(rubble.get_debris_count() >= 4, "null definition rubble has debris")
	assert_eq(rubble.name, "RubbleVisual")
	assert_eq(rubble.get_meta("source_definition_id"), &"", "meta source id exposed")
	assert_eq(rubble.get_meta("footprint"), Vector2(2.4, 2.4), "fallback footprint meta")
	rubble.free()
	assert_false(is_instance_valid(rubble), "unattached rubble frees cleanly")


func _assert_common_rubble(rubble: RubbleVisual, team_color: Color) -> void:
	assert_eq(rubble.name, "RubbleVisual")
	assert_eq(rubble.get_meta("source_definition_id"), rubble.get_source_definition_id(), "source id meta matches getter")
	assert_not_null(rubble.get_node_or_null("Debris"), "Debris container exists")
	assert_not_null(rubble.get_node_or_null("SmokeWisp"), "SmokeWisp exists")
	var nodes: Array[Node] = []
	_collect(rubble, nodes)
	var scrap_found: bool = false
	for node: Node in nodes:
		assert_false(node is CollisionObject3D, "rubble has no collision objects")
		if node != rubble and node.get_script() != null:
			fail("rubble children carry no scripts (%s)" % node.name)
		if node is MeshInstance3D and node.name.begins_with("TeamScrap"):
			scrap_found = true
			var mat: StandardMaterial3D = (node as MeshInstance3D).material_override as StandardMaterial3D
			assert_not_null(mat, "team scrap has a material")
			if mat != null:
				assert_true(mat.albedo_color.is_equal_approx(team_color), "team scrap keeps team color")
	assert_true(scrap_found, "rubble keeps a team color scrap")


func _count_rubble_children(parent: Node) -> int:
	var total: int = 0
	for child: Node in parent.get_children():
		if child is RubbleVisual and not child.is_queued_for_deletion():
			total += 1
	return total


func _max_debris_height(rubble: RubbleVisual) -> float:
	var debris: Node3D = rubble.get_node_or_null("Debris") as Node3D
	if debris == null:
		return 0.0
	var highest: float = 0.0
	for child: Node in debris.get_children():
		if child is MeshInstance3D:
			var mesh_instance: MeshInstance3D = child as MeshInstance3D
			var box: AABB = mesh_instance.transform * mesh_instance.get_aabb()
			highest = maxf(highest, box.end.y)
	return highest


func _collect(node: Node, out: Array[Node]) -> void:
	out.append(node)
	for child: Node in node.get_children():
		_collect(child, out)
