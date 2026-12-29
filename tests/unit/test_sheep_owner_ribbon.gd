extends "res://tests/framework/test_case.gd"
## Owned-sheep ownership visuals: no ground TeamBaseDisc ring, neutral sheep
## show neither ribbon nor ring, and owned sheep carry a live 3D player-colored
## neck ribbon (torus band + knot + tails) under NeckPivot that survives
## animated-resource batching and tracks carried / owner-change updates.

const SHEEP_PIVOTS: Array[String] = [
	"Ewe", "EweBody", "NeckPivot", "TailPivot", "LegFL", "LegFR", "LegBL", "LegBR",
]


func _spawn_sheep(entity_id: int) -> ResourceNodeEntity:
	var sheep := ResourceNodeEntity.new()
	sheep.setup_with_home(entity_id, &"sheep", 100, Vector3.ZERO)
	add_root_node(sheep)
	return sheep


func _color_close(first: Color, second: Color, tolerance: float = 0.002) -> bool:
	return (
		absf(first.r - second.r) <= tolerance
		and absf(first.g - second.g) <= tolerance
		and absf(first.b - second.b) <= tolerance
	)


func test_owned_sheep_has_neck_ribbon_and_no_ground_ring() -> void:
	var sheep: ResourceNodeEntity = _spawn_sheep(8701)
	sheep.set_owner_player_id(TeamColors.PLAYER_ID)
	await get_scene_tree().process_frame
	var visual_root: Node3D = sheep.get_visual_root()
	assert_not_null(visual_root, "sheep visual root exists")
	assert_null(TeamColorApplier.get_base_marker(visual_root), "owned sheep has no team ground disc")
	assert_null(
		visual_root.find_child(TeamColorApplier.MARKER_NAME, true, false),
		"no TeamBaseDisc node under owned sheep"
	)
	assert_null(
		TeamColorApplier.get_shape_emblem(visual_root),
		"owned sheep has no ground shape emblem"
	)
	var ribbon: Node3D = SheepModelBuilder.get_owner_ribbon(visual_root)
	assert_not_null(ribbon, "owned sheep has an owner neck ribbon")
	if ribbon == null:
		return
	assert_eq(String(ribbon.get_parent().name), SheepModelBuilder.NECK_PIVOT_NAME, "ribbon wraps the neck pivot")
	assert_true(ribbon.visible, "ribbon visible on owned sheep")
	var band: MeshInstance3D = ribbon.find_child(
		SheepModelBuilder.RIBBON_BAND_NAME, true, false
	) as MeshInstance3D
	assert_not_null(band, "ribbon has a torus band mesh")
	if band != null:
		assert_true(band.mesh is TorusMesh, "ribbon band is a real 3D torus")
	assert_not_null(
		ribbon.find_child(SheepModelBuilder.RIBBON_KNOT_NAME, true, false),
		"ribbon has a knot mesh"
	)
	assert_not_null(
		ribbon.find_child(SheepModelBuilder.RIBBON_TAIL_LEFT_NAME, true, false),
		"ribbon has a left tail mesh"
	)
	assert_not_null(
		ribbon.find_child(SheepModelBuilder.RIBBON_TAIL_RIGHT_NAME, true, false),
		"ribbon has a right tail mesh"
	)
	var team_color: Color = TeamColors.get_team_color(TeamColors.PLAYER_ID)
	assert_true(
		_color_close(SheepModelBuilder.get_ribbon_band_color(ribbon), team_color),
		"ribbon band uses owner team color"
	)
	assert_almost_eq(
		ribbon.position.z, SheepModelBuilder.RIBBON_LOCAL_POSITION.z, 0.001,
		"ribbon sits at the neck base"
	)
	for pivot_name: String in SHEEP_PIVOTS:
		assert_not_null(
			visual_root.find_child(pivot_name, true, false),
			"sheep pivot %s preserved with ribbon" % pivot_name
		)
	assert_eq(
		visual_root.find_children("*", "MeshInstance3D", true, false).size(), 4,
		"only live ribbon meshes stay unbatched"
	)
	var animator := SheepAnimator.new()
	assert_true(animator.bind(visual_root, 8701), "SheepAnimator binds with ribbon present")
	animator.advance(0.1, &"graze", false, 0.0)
	animator.unbind()


func test_neutral_sheep_has_no_ribbon_or_ring() -> void:
	var sheep: ResourceNodeEntity = _spawn_sheep(8702)
	var visual_root: Node3D = sheep.get_visual_root()
	assert_not_null(visual_root, "neutral visual root exists")
	assert_null(TeamColorApplier.get_base_marker(visual_root), "neutral sheep has no ground disc")
	assert_null(
		visual_root.find_child(TeamColorApplier.MARKER_NAME, true, false),
		"neutral sheep has no TeamBaseDisc node"
	)
	assert_null(
		visual_root.find_child(SheepModelBuilder.OWNER_RIBBON_NAME, true, false),
		"neutral sheep has no owner ribbon"
	)
	var base_model: Node3D = SheepModelBuilder.build_sheep()
	assert_null(SheepModelBuilder.get_owner_ribbon(base_model), "base sheep model has no ribbon")
	for node: Node in base_model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance == null:
			continue
		var mat: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
		if mat != null:
			assert_false(
				mat.resource_name == "placeholder_team_blue",
				"neutral base sheep has no baked team-blue collar ribbon"
			)
	base_model.free()


func test_owner_change_updates_ribbon_color_and_release_removes_it() -> void:
	var sheep: ResourceNodeEntity = _spawn_sheep(8703)
	sheep.set_owner_player_id(TeamColors.PLAYER_ID)
	var visual_root: Node3D = sheep.get_visual_root()
	var ribbon: Node3D = SheepModelBuilder.get_owner_ribbon(visual_root)
	assert_not_null(ribbon, "claimed sheep gains ribbon")
	assert_true(
		_color_close(
			SheepModelBuilder.get_ribbon_band_color(ribbon),
			TeamColors.get_team_color(TeamColors.PLAYER_ID)
		),
		"player 1 ribbon color"
	)
	sheep.set_owner_player_id(TeamColors.ENEMY_ID)
	ribbon = SheepModelBuilder.get_owner_ribbon(visual_root)
	assert_not_null(ribbon, "ownership transfer keeps ribbon")
	assert_true(ribbon.visible, "transferred ribbon stays visible")
	assert_true(
		_color_close(
			SheepModelBuilder.get_ribbon_band_color(ribbon),
			TeamColors.get_team_color(TeamColors.ENEMY_ID)
		),
		"ownership transfer recolors ribbon to new owner"
	)
	assert_null(TeamColorApplier.get_base_marker(visual_root), "owner change adds no ground ring")
	sheep.set_owner_color(Color("#33dd55"))
	ribbon = SheepModelBuilder.get_owner_ribbon(visual_root)
	assert_true(
		_color_close(SheepModelBuilder.get_ribbon_band_color(ribbon), Color("#33dd55")),
		"explicit owner color updates ribbon"
	)
	sheep.set_owner_player_id(0)
	assert_null(SheepModelBuilder.get_owner_ribbon(visual_root), "released sheep loses ribbon")
	assert_null(TeamColorApplier.get_base_marker(visual_root), "released sheep stays ring-free")
	sheep.set_owner_player_id(TeamColors.PLAYER_ID)
	ribbon = SheepModelBuilder.get_owner_ribbon(visual_root)
	assert_not_null(ribbon, "re-claimed sheep gains ribbon again")
	if ribbon != null:
		assert_true(ribbon.visible, "re-claimed ribbon visible")
		assert_true(
			_color_close(
				SheepModelBuilder.get_ribbon_band_color(ribbon),
				TeamColors.get_team_color(TeamColors.PLAYER_ID)
			),
			"re-claimed ribbon restores team color"
		)


func test_carried_owned_sheep_hides_ribbon_and_restores_on_drop() -> void:
	var sheep: ResourceNodeEntity = _spawn_sheep(8704)
	sheep.set_owner_player_id(TeamColors.PLAYER_ID)
	var carrier := Node3D.new()
	carrier.name = "SheepCarrier"
	add_root_node(carrier)
	var visual_root: Node3D = sheep.get_visual_root()
	var ribbon: Node3D = SheepModelBuilder.get_owner_ribbon(visual_root)
	assert_not_null(ribbon, "owned sheep starts with ribbon")
	assert_true(ribbon.visible, "ribbon visible before pickup")
	sheep.set_carried_by(carrier)
	ribbon = SheepModelBuilder.get_owner_ribbon(visual_root)
	assert_not_null(ribbon, "ribbon node remains attached while carried")
	if ribbon != null:
		assert_false(ribbon.visible, "carried sheep hides ribbon")
	assert_null(TeamColorApplier.get_base_marker(visual_root), "carried sheep has no ground ring")
	assert_eq(
		visual_root.position, LivestockRules.get_carry_visual_offset(),
		"carried visual root uses carry offset"
	)
	sheep.clear_carried_by()
	ribbon = SheepModelBuilder.get_owner_ribbon(visual_root)
	assert_not_null(ribbon, "ribbon node persists after drop")
	if ribbon != null:
		assert_true(ribbon.visible, "dropped sheep restores ribbon")
	assert_eq(visual_root.position, Vector3.ZERO, "dropped visual root returns to rest offset")


func test_batched_sheep_ribbon_survives_batch_and_changes_color() -> void:
	var visual_root := Node3D.new()
	visual_root.name = "BatchVisualRoot"
	add_root_node(visual_root)
	var model: Node3D = SheepModelBuilder.build_sheep()
	visual_root.add_child(model)
	var pre_ribbon: Node3D = SheepModelBuilder.apply_owner_ribbon(
		model, TeamColors.get_team_color(TeamColors.PLAYER_ID), true
	)
	assert_not_null(pre_ribbon, "ribbon can be attached before batching")
	var stats: Dictionary = AnimatedResourceBatcher.batch_model(model, &"sheep")
	assert_true(bool(stats.get("applied", false)), "sheep model batches with live ribbon")
	assert_true(model.has_meta(AnimatedResourceBatcher.META_APPLIED), "batch flag set")
	var ribbon: Node3D = SheepModelBuilder.get_owner_ribbon(visual_root)
	assert_not_null(ribbon, "ribbon survives animated resource batching")
	if ribbon == null:
		return
	assert_eq(String(ribbon.get_parent().name), SheepModelBuilder.NECK_PIVOT_NAME, "ribbon stays under neck pivot")
	assert_true(ribbon.visible, "ribbon remains visible after batching")
	assert_eq(
		visual_root.find_children("*", "MeshInstance3D", true, false).size(), 4,
		"ribbon meshes are excluded from MultiMesh merge"
	)
	for pivot_name: String in SHEEP_PIVOTS:
		assert_not_null(
			visual_root.find_child(pivot_name, true, false),
			"batched sheep pivot %s preserved" % pivot_name
		)
	var neck: Node3D = visual_root.find_child("NeckPivot", true, false) as Node3D
	var animator := SheepAnimator.new()
	assert_true(animator.bind(visual_root, 8705), "SheepAnimator still binds after batching")
	var neck_before: Vector3 = neck.rotation
	animator.advance(0.6, &"graze", false, 0.0)
	assert_true(neck.rotation != neck_before, "neck pivot animates with ribbon attached")
	TeamColorApplier.apply_to_model(
		visual_root, TeamColors.get_team_color(TeamColors.ENEMY_ID), 0.9, false, 1.9,
		TeamColors.ENEMY_ID
	)
	assert_null(TeamColorApplier.get_base_marker(visual_root), "batched owned sheep has no ground ring")
	ribbon = SheepModelBuilder.get_owner_ribbon(visual_root)
	assert_true(
		_color_close(
			SheepModelBuilder.get_ribbon_band_color(ribbon),
			TeamColors.get_team_color(TeamColors.ENEMY_ID)
		),
		"batched sheep ribbon recolors for new owner"
	)
	animator.unbind()
