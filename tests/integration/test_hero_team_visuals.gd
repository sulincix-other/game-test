extends "res://tests/framework/test_case.gd"
## Integration checks for hero team color markers on the kept hero scenes.
##
## The local/LAN duel composition roots were removed with the player-facing duel
## mode; this test keeps TeamColorApplier.apply_to_hero coverage by spawning the
## Knight and Crimson Knight scenes directly and styling them the way the
## dedicated duel client does.

const KNIGHT_SCENE_PATH: String = "res://scenes/entities/heroes/knight.tscn"
const CRIMSON_SCENE_PATH: String = "res://scenes/entities/heroes/crimson_knight.tscn"


func _spawn_hero(scene_path: String, label: String) -> HeroEntity:
	var scene: PackedScene = load(scene_path) as PackedScene
	assert_not_null(scene, "%s scene loads" % label)
	if scene == null:
		return null
	var hero: HeroEntity = scene.instantiate() as HeroEntity
	assert_not_null(hero, "%s instantiates" % label)
	if hero == null:
		return null
	add_root_node(hero)
	await get_scene_tree().process_frame
	return hero


func test_hero_scenes_keep_blue_and_red_team_markers_and_animators() -> void:
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE_PATH, "Knight")
	var crimson: HeroEntity = await _spawn_hero(CRIMSON_SCENE_PATH, "CrimsonKnight")
	if knight == null or crimson == null:
		return
	await _wait_physics(2)
	assert_eq(knight.owner_peer_id, 1, "Knight owns slot 1")
	assert_eq(crimson.owner_peer_id, 2, "CrimsonKnight owns slot 2")
	var knight_root: Node3D = knight.get_node_or_null(HeroEntity.VISUAL_ROOT_PATH) as Node3D
	var crimson_root: Node3D = crimson.get_node_or_null(HeroEntity.VISUAL_ROOT_PATH) as Node3D
	assert_not_null(knight_root, "Knight VisualRoot exists")
	assert_not_null(crimson_root, "CrimsonKnight VisualRoot exists")
	if knight_root == null or crimson_root == null:
		return

	var knight_anim: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(knight)
	var crimson_anim: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(crimson)
	assert_not_null(knight_anim, "Knight animator attached")
	assert_not_null(crimson_anim, "CrimsonKnight animator attached")
	if knight_anim != null:
		knight_anim.set_auto_process(false)
	if crimson_anim != null:
		crimson_anim.set_auto_process(false)

	TeamColorApplier.apply_to_hero(knight_root, TeamColors.PLAYER_COLOR)
	TeamColorApplier.apply_to_hero(crimson_root, TeamColors.ENEMY_COLOR)
	_assert_marker(knight_root, TeamColors.PLAYER_COLOR, 0.85, "slot 1 Knight")
	_assert_marker(crimson_root, TeamColors.ENEMY_COLOR, 0.85, "slot 2 CrimsonKnight")
	var knight_color: Color = TeamColorApplier.get_mesh_color(TeamColorApplier.get_base_marker(knight_root))
	var crimson_color: Color = TeamColorApplier.get_mesh_color(TeamColorApplier.get_base_marker(crimson_root))
	assert_true(knight_color != crimson_color, "slot 1 and slot 2 markers differ in color")
	assert_eq(_count_markers(knight_root), 1, "Knight has one marker")
	assert_eq(_count_markers(crimson_root), 1, "CrimsonKnight has one marker")

	# Animators and the gold selection ring must stay intact next to the disc.
	assert_not_null(ProceduralAnimationBinder.get_animator(knight), "Knight animator still attached")
	assert_not_null(ProceduralAnimationBinder.get_animator(crimson), "CrimsonKnight animator still attached")
	assert_true(ProceduralAnimationBinder.attach_to_hero(knight) == knight_anim, "attach is idempotent")
	assert_not_null(knight_root.get_node_or_null("TeamBaseDisc"), "hero marker lives under VisualRoot")
	var selection: Node3D = knight.get_node_or_null(HeroEntity.SELECTION_INDICATOR_PATH) as Node3D
	assert_not_null(selection, "selection indicator still exists")
	if selection is MeshInstance3D:
		var ring: MeshInstance3D = selection as MeshInstance3D
		assert_true(ring.mesh is TorusMesh, "selection indicator stays its own torus ring")
		assert_null(ring.material_override, "team coloring never overwrites the selection ring material")
		assert_true(ring.position.y < 0.04, "selection ring keeps its own placement below the marker center")
	knight.set_selected(true)
	await get_scene_tree().process_frame
	var marker: MeshInstance3D = TeamColorApplier.get_base_marker(knight_root)
	assert_not_null(marker, "marker still exists when selected")
	if marker != null:
		assert_true(marker.visible, "team marker stays visible while selected")
	knight.set_selected(false)
	if selection != null:
		await get_scene_tree().process_frame
		assert_false(selection.visible, "selection ring hides after deselect")

	# Re-applying is idempotent and never mutates gameplay state.
	var position_before: Vector3 = knight.global_position
	var health_before: float = knight.get_hero_state().get_current_health()
	var owner_before: int = knight.owner_peer_id
	var child_count_before: int = knight_root.get_child_count()
	var visual_count_before: int = knight.get_child_count()
	TeamColorApplier.apply_to_hero(knight_root, TeamColors.PLAYER_COLOR)
	TeamColorApplier.apply_to_hero(knight_root, TeamColors.PLAYER_COLOR)
	assert_eq(_count_markers(knight_root), 1, "re-apply keeps exactly one marker")
	assert_eq(knight_root.get_child_count(), child_count_before, "re-apply adds no VisualRoot children")
	assert_eq(knight.get_child_count(), visual_count_before, "re-apply adds no hero children")
	assert_eq(knight.global_position, position_before, "team color never moves the hero")
	assert_almost_eq(knight.get_hero_state().get_current_health(), health_before, 0.0001, "team color never changes health")
	assert_eq(knight.owner_peer_id, owner_before, "team color never changes ownership")
	_assert_marker(knight_root, TeamColors.PLAYER_COLOR, 0.85, "slot 1 Knight after re-apply")

	knight.queue_free()
	crimson.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(knight), "Knight freed cleanly")
	assert_false(is_instance_valid(crimson), "CrimsonKnight freed cleanly")


func _wait_physics(count: int) -> void:
	var tree: SceneTree = get_scene_tree()
	for _index: int in range(maxi(count, 0)):
		await tree.physics_frame
		await tree.process_frame


func _assert_marker(visual_root: Node3D, expected_color: Color, expected_radius: float, label: String) -> void:
	var marker: MeshInstance3D = TeamColorApplier.get_base_marker(visual_root)
	assert_not_null(marker, "%s has a TeamBaseDisc marker" % label)
	if marker == null:
		return
	assert_eq(marker.name, "TeamBaseDisc", "%s marker name" % label)
	assert_eq(marker.get_parent(), visual_root, "%s marker is child of VisualRoot" % label)
	assert_true(marker.visible, "%s marker is visible" % label)
	assert_eq(marker.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s marker casts no shadow" % label)
	assert_true(marker.mesh is CylinderMesh, "%s marker uses CylinderMesh" % label)
	if marker.mesh is CylinderMesh:
		var disc: CylinderMesh = marker.mesh as CylinderMesh
		assert_almost_eq(disc.top_radius, expected_radius, 0.02, "%s marker radius" % label)
		assert_almost_eq(disc.height, 0.05, 0.005, "%s marker height" % label)
	assert_almost_eq(marker.position.y, 0.04, 0.01, "%s marker sits near ground" % label)
	var color: Color = TeamColorApplier.get_mesh_color(marker)
	assert_almost_eq(color.r, expected_color.r, 0.01, "%s marker red" % label)
	assert_almost_eq(color.g, expected_color.g, 0.01, "%s marker green" % label)
	assert_almost_eq(color.b, expected_color.b, 0.01, "%s marker blue" % label)
	assert_almost_eq(color.a, 0.8, 0.05, "%s marker alpha" % label)
	var mat: StandardMaterial3D = marker.material_override as StandardMaterial3D
	assert_not_null(mat, "%s marker material" % label)
	if mat != null:
		assert_eq(mat.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "%s marker unshaded" % label)


func _count_markers(root: Node) -> int:
	var total: int = 0
	for child: Node in root.get_children():
		if child.name == "TeamBaseDisc":
			total += 1
		total += _count_markers(child)
	return total
