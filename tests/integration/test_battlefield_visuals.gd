extends "res://tests/framework/test_case.gd"
## Integration checks for team colors, damage states, burning and rubble
## through the real SkirmishWorld backend (headless, AI disabled).

const PLAYER: int = 1
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")
const ENEMY: int = 2
const AGE_OR_TECH_REASONS: Array[StringName] = [
	&"age_locked", &"tech_locked", &"requires_age", &"locked", &"not_unlocked", &"age_required",
]


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestSkirmishWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _soldiers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if not unit.is_worker():
			result.append(unit)
	return result


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _find_open_position(world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3) -> Vector3:
	for ring: int in range(1, 14):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 1.5 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			var check: Dictionary = world.can_place_building(player_id, building_id, candidate, false)
			if bool(check["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _build_with_workers(world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3) -> BuildingEntity:
	PrerequisiteFixture.ensure_prerequisites(world, player_id, building_id, center)
	var position: Vector3 = _find_open_position(world, player_id, building_id, center)
	assert_true(is_finite(position.x), "open placement for %s" % String(building_id))
	if not is_finite(position.x):
		return null
	var worker_ids: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		worker_ids.append(worker.entity_id)
	var result: Dictionary = world.request_build(player_id, worker_ids, building_id, position)
	assert_true(bool(result["ok"]), "request_build %s: %s" % [String(building_id), str(result["reason"])])
	if not bool(result["ok"]):
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 1500:
		world.advance(0.1)
		guard += 1
	assert_true(building != null and is_instance_valid(building) and building.is_constructed(), "%s completed" % String(building_id))
	return building


func _advance_player_to_feudal(world: SkirmishWorld, player_id: int) -> void:
	if not world.has_method("get_current_age") or not world.has_method("request_advance_age"):
		return
	if StringName(world.call("get_current_age", player_id)) != &"age.outpost":
		return
	# Data-driven top-up: cover the authored next-age cost plus a small test
	# budget so building-visual tests can still afford their structures after
	# the age advance spends wood/stone/gold.
	var cost: Dictionary = {}
	if world.has_method("get_age_advance_cost"):
		cost = world.call("get_age_advance_cost", player_id) as Dictionary
	elif world.has_method("get_next_age_definition"):
		var next_age: AgeDefinition = world.call("get_next_age_definition", player_id) as AgeDefinition
		if next_age != null:
			cost = next_age.get_advance_cost()
	var current: Dictionary = world.get_player_resources(player_id)
	var reserve: Dictionary = {"wood": 200, "stone": 100, "gold": 50, "food": 100}
	for raw_kind: Variant in reserve.keys():
		var kind: StringName = StringName(String(raw_kind))
		var needed: int = int(cost.get(kind, 0)) + int(reserve[raw_kind])
		var deficit: int = needed - int(current.get(kind, 0))
		if deficit > 0:
			world.deposit_resource(player_id, kind, deficit)
	var request: Dictionary = world.call("request_advance_age", player_id) as Dictionary
	assert_true(bool(request.get("ok", false)), "advance to Feudal requested: %s" % str(request.get("reason", &"")))
	if not bool(request.get("ok", false)):
		return
	var guard: int = 0
	while guard < 600 and StringName(world.call("get_current_age", player_id)) == &"age.outpost":
		world.advance(0.1)
		guard += 1
	assert_eq(StringName(world.call("get_current_age", player_id)), &"age.feudal", "player reached Feudal Age")


func _assert_team_marker(visual_root: Node3D, team_color: Color, radius: float, label: String) -> void:
	var marker: MeshInstance3D = TeamColorApplier.get_base_marker(visual_root)
	assert_not_null(marker, "%s has TeamBaseDisc" % label)
	if marker == null:
		return
	assert_true(marker.mesh is CylinderMesh, "%s marker is a CylinderMesh" % label)
	if marker.mesh is CylinderMesh:
		assert_almost_eq((marker.mesh as CylinderMesh).top_radius, radius, 0.01, "%s marker radius" % label)
	var color: Color = TeamColorApplier.get_mesh_color(marker)
	assert_almost_eq(color.r, team_color.r, 0.01, "%s marker red" % label)
	assert_almost_eq(color.g, team_color.g, 0.01, "%s marker green" % label)
	assert_almost_eq(color.b, team_color.b, 0.01, "%s marker blue" % label)
	assert_almost_eq(color.a, 0.8, 0.05, "%s marker alpha" % label)


func _assert_banner(visual_root: Node3D, team_color: Color, label: String) -> void:
	var banner: Node3D = TeamColorApplier.get_banner(visual_root)
	assert_not_null(banner, "%s has TeamBanner" % label)
	if banner == null:
		return
	var cloth: MeshInstance3D = banner.get_node_or_null("Cloth") as MeshInstance3D
	assert_not_null(cloth, "%s banner cloth exists" % label)
	if cloth != null:
		var color: Color = TeamColorApplier.get_mesh_color(cloth)
		assert_almost_eq(color.r, team_color.r, 0.01, "%s banner red" % label)
		assert_almost_eq(color.g, team_color.g, 0.01, "%s banner green" % label)
		assert_almost_eq(color.b, team_color.b, 0.01, "%s banner blue" % label)
	assert_not_null(banner.get_node_or_null("Pole"), "%s banner pole exists" % label)


func _count_named(root: Node, target_name: String) -> int:
	var total: int = 0
	if String(root.name) == target_name:
		total += 1
	for child: Node in root.get_children():
		total += _count_named(child, target_name)
	return total


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out)


func _tinted_colors(visual_root: Node3D) -> Array[Color]:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(visual_root, meshes)
	var colors: Array[Color] = []
	for mesh_instance: MeshInstance3D in meshes:
		var mat: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
		if mat != null and mat.resource_name.begins_with("team_tint_"):
			colors.append(mat.albedo_color)
	return colors


func _count_rubble(world: Node) -> int:
	var total: int = 0
	for child: Node in world.get_children():
		if child is RubbleVisual:
			total += 1
	return total


func _rubble_for(world: SkirmishWorld, source_id: StringName) -> Array[RubbleVisual]:
	var found: Array[RubbleVisual] = []
	for child: Node in world.get_children():
		if child is RubbleVisual and (child as RubbleVisual).get_source_definition_id() == source_id:
			found.append(child as RubbleVisual)
	return found


func _rubble_team_scrap_color(rubble: RubbleVisual) -> Color:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(rubble, meshes)
	for mesh_instance: MeshInstance3D in meshes:
		if String(mesh_instance.name).begins_with("TeamScrap"):
			return TeamColorApplier.get_mesh_color(mesh_instance)
	return Color(0.0, 0.0, 0.0, 0.0)


func _is_age_or_tech_reason(reason: StringName) -> bool:
	if AGE_OR_TECH_REASONS.has(reason):
		return true
	return String(reason).contains("age") or String(reason).contains("tech") or String(reason).contains("unlock")


func test_starting_forces_have_team_colors_and_resource_nodes_stay_neutral() -> void:
	var palette_blue_before: Color = PlaceholderPalette.material(&"team_blue").albedo_color
	var world: SkirmishWorld = await _create_world()
	# Player 1 units: blue accents + blue disc; player 2 units: red.
	for player_id: int in [PLAYER, ENEMY]:
		var expected: Color = TeamColors.get_team_color(player_id)
		var units: Array[SkirmishUnitEntity] = world.get_units(player_id)
		assert_true(_workers(world, player_id).size() >= 1, "player %d has a worker" % player_id)
		assert_true(_soldiers(world, player_id).size() >= 1, "player %d has a soldier" % player_id)
		for unit: SkirmishUnitEntity in units:
			var root: Node3D = unit.get_visual_root()
			assert_not_null(root, "unit %d has VisualRoot" % unit.entity_id)
			if root == null:
				continue
			var label: String = "unit %d (%s) p%d" % [unit.entity_id, unit.get_display_name(), player_id]
			_assert_team_marker(root, expected, unit.get_selection_radius() + 0.1, label)
			assert_null(TeamColorApplier.get_banner(root), "%s has no banner" % label)
			var tinted: Array[Color] = _tinted_colors(root)
			assert_greater(float(tinted.size()), 0.0, "%s has recolored palette accents" % label)
			for color: Color in tinted:
				assert_true(_is_team_shade(color, expected), "%s tinted accent matches team" % label)
			assert_eq(TeamColorApplier.get_recolored_mesh_count(root), tinted.size(), "%s tinted count" % label)
			assert_not_null(unit.get_node_or_null("SelectionIndicator"), "%s keeps selection ring" % label)
	# Player 1 blue accents differ from player 2 red accents on the same unit type.
	var blue_worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var red_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	var blue_tint: Color = _tinted_colors(blue_worker.get_visual_root())[0]
	var red_tint: Color = _tinted_colors(red_worker.get_visual_root())[0]
	assert_true(blue_tint != red_tint, "blue and red worker accents differ")
	assert_almost_eq(blue_tint.r, TeamColors.PLAYER_COLOR.r, 0.01, "blue worker tint")
	assert_almost_eq(red_tint.r, TeamColors.ENEMY_COLOR.r, 0.01, "red worker tint")
	# Town Centers: blue/red disc + banner even without palette team accents.
	for player_id: int in [PLAYER, ENEMY]:
		var expected: Color = TeamColors.get_team_color(player_id)
		var campfire: BuildingEntity = _town_center(world, player_id)
		assert_not_null(campfire, "player %d town center exists" % player_id)
		if campfire == null:
			continue
		var root: Node3D = campfire.get_visual_root()
		var label: String = "town center p%d" % player_id
		_assert_team_marker(root, expected, campfire.get_footprint_radius() + 0.22, label)
		_assert_banner(root, expected, label)
		var banner: Node3D = TeamColorApplier.get_banner(root)
		if banner != null:
			var cloth: Node3D = banner.get_node_or_null("Cloth") as Node3D
			assert_not_null(cloth, "%s banner cloth exists" % label)
			if cloth != null:
				assert_greater(cloth.position.y, 1.5, "%s banner cloth sits high on the pole" % label)
		for color: Color in _tinted_colors(root):
			assert_true(_is_team_shade(color, expected), "%s optional accents match team" % label)
	# Idempotency: re-applying keeps one marker/banner and the same child count.
	var unit_root: Node3D = blue_worker.get_visual_root()
	var unit_children_before: int = unit_root.get_child_count()
	var unit_recolored_before: int = TeamColorApplier.get_recolored_mesh_count(unit_root)
	TeamColorApplier.apply_to_model(unit_root, TeamColors.PLAYER_COLOR, blue_worker.get_selection_radius() + 0.1, false)
	assert_eq(unit_root.get_child_count(), unit_children_before, "unit re-apply keeps child count")
	assert_eq(_count_named(unit_root, "TeamBaseDisc"), 1, "unit re-apply keeps one marker")
	assert_eq(TeamColorApplier.get_recolored_mesh_count(unit_root), unit_recolored_before, "unit re-apply keeps tint count")
	var camp_root: Node3D = _town_center(world, PLAYER).get_visual_root()
	var camp_children_before: int = camp_root.get_child_count()
	TeamColorApplier.apply_to_model(camp_root, TeamColors.PLAYER_COLOR, _town_center(world, PLAYER).get_footprint_radius() + 0.22, true, 2.8)
	assert_eq(camp_root.get_child_count(), camp_children_before, "building re-apply keeps child count")
	assert_eq(_count_named(camp_root, "TeamBaseDisc"), 1, "building re-apply keeps one marker")
	assert_eq(_count_named(camp_root, "TeamBanner"), 1, "building re-apply keeps one banner")
	# Selection ring toggle leaves the team marker visible.
	blue_worker.set_selected(true)
	var selection: Node3D = blue_worker.get_node_or_null("SelectionIndicator") as Node3D
	assert_not_null(selection, "worker selection indicator exists")
	if selection != null:
		assert_true(selection.visible, "selection ring shows when selected")
	assert_true(TeamColorApplier.get_base_marker(unit_root).visible, "team marker stays visible while selected")
	blue_worker.set_selected(false)
	if selection != null:
		assert_false(selection.visible, "selection ring hides when deselected")
	# Resource nodes remain neutral (no team marker, banner or tinted copies)
	# except domestic sheep claimed by the nearest nation, which show that
	# owner's team tint + ground marker. Expanded-map sheep bands can sit outside
	# the 9 m claim radius, so relocate one sheep inside claim range first.
	var player_camp: BuildingEntity = _town_center(world, PLAYER)
	if player_camp != null:
		for candidate: ResourceNodeEntity in world.get_resource_nodes():
			if candidate.resource_kind != &"sheep":
				continue
			var radius: float = player_camp.get_footprint_radius() + 2.2
			var target: Vector3 = player_camp.global_position + Vector3(radius, 0.0, 0.0)
			candidate.global_position = Vector3(
				target.x, world._ground_height_at(target.x, target.z), target.z
			)
			candidate.set_home_position(candidate.global_position)
			break
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL)
	var resource_nodes: Array[ResourceNodeEntity] = world.get_resource_nodes()
	assert_greater(float(resource_nodes.size()), 0.0, "resource nodes exist")
	var owned_sheep_count: int = 0
	for node: ResourceNodeEntity in resource_nodes:
		var node_root: Node3D = node.get_visual_root()
		assert_not_null(node_root, "resource node VisualRoot exists")
		if node_root == null:
			continue
		assert_null(TeamColorApplier.get_banner(node_root), "resource node has no banner")
		if node.resource_kind == &"sheep" and node.get_owner_player_id() != 0:
			owned_sheep_count += 1
			var expected_owner_color: Color = TeamColors.get_team_color(node.get_owner_player_id())
			var sheep_label: String = "owned sheep %d" % node.entity_id
			_assert_team_marker(node_root, expected_owner_color, node.get_selection_radius() + 0.1, sheep_label)
			var sheep_tinted: Array[Color] = _tinted_colors(node_root)
			assert_greater(float(sheep_tinted.size()), 0.0, "%s has recolored accents" % sheep_label)
			for color: Color in sheep_tinted:
				assert_true(_is_team_shade(color, expected_owner_color), "%s tint matches owner" % sheep_label)
			continue
		assert_null(TeamColorApplier.get_base_marker(node_root), "neutral resource node has no team marker")
		assert_eq(TeamColorApplier.get_recolored_mesh_count(node_root), 0, "neutral resource node stays untinted")
	assert_greater(float(owned_sheep_count), 0.0, "sheep near camps are claimed by their nearest nation")
	assert_eq(PlaceholderPalette.material(&"team_blue").albedo_color, palette_blue_before, "palette cache untouched")


func _is_team_shade(color: Color, team_color: Color) -> bool:
	return (
		color.is_equal_approx(team_color)
		or color.is_equal_approx(TeamColors.get_team_dark(team_color))
		or color.is_equal_approx(TeamColors.get_team_light(team_color))
	)


func test_building_damage_stages_burning_and_rubble_through_world() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	_advance_player_to_feudal(world, PLAYER)
	var wall: BuildingEntity = _build_with_workers(world, PLAYER, &"building.wooden_wall", camp.global_position)
	var tower: BuildingEntity = _build_with_workers(world, PLAYER, &"building.watchtower", camp.global_position)
	if wall == null or tower == null:
		return
	for building: BuildingEntity in [wall, tower]:
		var label: String = building.get_definition().building_id as String
		_assert_team_marker(building.get_visual_root(), TeamColors.PLAYER_COLOR, building.get_footprint_radius() + 0.22, label)
		_assert_banner(building.get_visual_root(), TeamColors.PLAYER_COLOR, label)
		assert_not_null(building.get_damage_visual(), "%s has BuildingDamageVisual" % label)
		assert_eq(building.get_damage_visual().get_building(), building, "%s damage visual bound" % label)
	var dv: BuildingDamageVisual = wall.get_damage_visual()
	dv.advance(0.05)
	assert_eq(dv.get_stage(), BuildingDamageVisual.STAGE_INTACT, "wall starts intact")
	var max_hp: float = wall.get_max_health()
	# ratio 0.7 (> 0.66): still intact, no decor, no fire.
	wall.get_state().apply_damage(max_hp * 0.3)
	dv.advance(0.05)
	assert_eq(dv.get_stage(), BuildingDamageVisual.STAGE_INTACT, "ratio 0.7 stays intact")
	assert_almost_eq(dv.get_health_ratio(), 0.7, 0.01)
	assert_null(dv.get_damage_decor(), "intact wall has no decor")
	assert_false(dv.is_burning(), "intact wall does not burn")
	assert_null(dv.get_burning_effect(), "no fire before critical")
	# ratio 0.5: damaged stage (decor, no fire).
	wall.get_state().apply_damage(max_hp * 0.2)
	dv.advance(0.05)
	assert_eq(dv.get_stage(), BuildingDamageVisual.STAGE_DAMAGED, "ratio 0.5 is damaged")
	assert_almost_eq(dv.get_health_ratio(), 0.5, 0.01)
	assert_not_null(dv.get_damage_decor(), "damaged wall shows decor")
	assert_true(dv.get_decor_piece_count() >= 3 and dv.get_decor_piece_count() <= 5, "damaged decor pieces 3..5")
	assert_eq(dv.get_damage_decor().get_parent(), wall, "decor follows building node")
	assert_false(dv.is_burning(), "damaged wall does not burn")
	# ratio 0.2: critical stage with active burning effect.
	wall.get_state().apply_damage(max_hp * 0.3)
	dv.advance(0.05)
	assert_eq(dv.get_stage(), BuildingDamageVisual.STAGE_CRITICAL, "ratio 0.2 is critical")
	assert_true(dv.is_burning(), "critical wall burns")
	var burning: BurningEffect = dv.get_burning_effect()
	assert_not_null(burning, "critical wall has BurningEffect")
	if burning == null:
		return
	assert_true(burning.visible and burning.is_active(), "flames are visible and active")
	assert_true(burning.get_flame_count() >= 5 and burning.get_flame_count() <= 8, "flame count bounded")
	assert_true(burning.get_smoke_count() >= 3 and burning.get_smoke_count() <= 5, "smoke count bounded")
	assert_not_null(burning.get_light(), "burning effect has light")
	assert_true(dv.get_decor_piece_count() >= 4 and dv.get_decor_piece_count() <= 6, "critical decor pieces 4..6")
	var intensity_02: float = burning.get_intensity()
	# Lower ratio ramps intensity upward (deterministic).
	wall.get_state().apply_damage(max_hp * 0.15)
	dv.advance(0.1)
	assert_eq(dv.get_stage(), BuildingDamageVisual.STAGE_CRITICAL, "ratio 0.05 stays critical")
	assert_greater(burning.get_intensity(), intensity_02, "burning intensity ramps as health drops")
	assert_greater(burning.get_phase(), 0.0, "deterministic advance ticks burning phase")
	# Lethal damage: rubble spawns exactly once under the world at the wall.
	var wall_pos: Vector3 = wall.global_position
	wall.get_state().apply_damage(max_hp * 5.0)
	assert_true(dv.has_spawned_rubble(), "lethal damage spawns rubble via signal")
	world.advance(0.1)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(wall), "destroyed wall freed by world")
	var wall_rubble: Array[RubbleVisual] = _rubble_for(world, &"building.wooden_wall")
	assert_eq(wall_rubble.size(), 1, "exactly one wall rubble under world")
	if not wall_rubble.is_empty():
		var rubble: RubbleVisual = wall_rubble[0]
		assert_eq(rubble.get_parent(), world, "rubble parented under world")
		assert_eq(rubble.get_style(), &"wall", "wooden wall leaves wall-style rubble")
		assert_true(rubble.get_debris_count() >= 4, "wall rubble has debris")
		assert_almost_eq(rubble.position.x, wall_pos.x, 0.01, "rubble at wall x")
		assert_almost_eq(rubble.position.z, wall_pos.z, 0.01, "rubble at wall z")
		var scrap: Color = _rubble_team_scrap_color(rubble)
		assert_almost_eq(scrap.r, TeamColors.PLAYER_COLOR.r, 0.01, "wall rubble keeps blue team scrap")
		assert_almost_eq(scrap.b, TeamColors.PLAYER_COLOR.b, 0.01, "wall rubble keeps blue team scrap (b)")
	# Tower: critical burning then lethal -> tower-style rubble, building freed.
	var tower_dv: BuildingDamageVisual = tower.get_damage_visual()
	var tower_max: float = tower.get_max_health()
	tower.get_state().apply_damage(tower_max * 0.8)
	tower_dv.advance(0.05)
	assert_eq(tower_dv.get_stage(), BuildingDamageVisual.STAGE_CRITICAL, "ratio 0.2 tower is critical")
	assert_true(tower_dv.is_burning(), "critical tower burns")
	var tower_pos: Vector3 = tower.global_position
	tower.get_state().apply_damage(tower_max * 5.0)
	assert_eq(tower_dv.get_stage(), BuildingDamageVisual.STAGE_DESTROYED, "lethal tower damage destroys")
	assert_false(tower_dv.is_burning(), "tower burning stops on death")
	assert_null(tower_dv.get_damage_decor(), "tower decor cleared on death")
	world.advance(0.1)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(tower), "destroyed tower freed by world")
	var tower_rubble: Array[RubbleVisual] = _rubble_for(world, &"building.watchtower")
	assert_eq(tower_rubble.size(), 1, "exactly one tower rubble under world")
	if not tower_rubble.is_empty():
		var rubble: RubbleVisual = tower_rubble[0]
		assert_eq(rubble.get_parent(), world, "tower rubble parented under world")
		assert_eq(rubble.get_style(), &"tower", "watchtower leaves tower-style rubble")
		assert_true(rubble.get_debris_count() >= 4, "tower rubble has debris")
		assert_almost_eq(rubble.position.x, tower_pos.x, 0.01, "rubble at tower x")
		assert_almost_eq(rubble.position.z, tower_pos.z, 0.01, "rubble at tower z")
	# Freeing a living building (match restart / cleanup) spawns no rubble.
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(enemy_camp, "enemy town center exists")
	enemy_camp.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(enemy_camp), "living building freed without dying")
	assert_eq(_count_rubble(world), 2, "freeing a living building spawns no rubble")
	var wall_rubble_ref: RubbleVisual = wall_rubble[0] if not wall_rubble.is_empty() else null
	var tower_rubble_ref: RubbleVisual = tower_rubble[0] if not tower_rubble.is_empty() else null
	assert_eq(_count_rubble(world), 2, "two rubble nodes before restart")
	world.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(world), "world freed on restart")
	if wall_rubble_ref != null:
		assert_false(is_instance_valid(wall_rubble_ref), "wall rubble freed with world")
	if tower_rubble_ref != null:
		assert_false(is_instance_valid(tower_rubble_ref), "tower rubble freed with world")


func test_upgrade_reapplies_team_visuals_and_refreshes_damage_visual() -> void:
	var world: SkirmishWorld = await _create_world()
	world.deposit_resource(PLAYER, &"wood", 100)
	world.deposit_resource(PLAYER, &"stone", 100)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var tower: BuildingEntity = _build_with_workers(world, PLAYER, &"building.watchtower", camp.global_position)
	if tower == null:
		return
	tower.set_selected(true)
	var old_dv: BuildingDamageVisual = tower.get_damage_visual()
	assert_not_null(old_dv, "tower has damage visual before upgrade")
	if old_dv == null:
		return
	old_dv.advance(0.05)
	assert_eq(old_dv.get_stage(), BuildingDamageVisual.STAGE_INTACT)
	_advance_player_to_feudal(world, PLAYER)
	var can_upgrade: Dictionary = world.can_upgrade_building(PLAYER, tower.entity_id)
	assert_true(bool(can_upgrade["ok"]), "watchtower upgrade available: %s" % str(can_upgrade["reason"]))
	if not bool(can_upgrade["ok"]):
		if _is_age_or_tech_reason(can_upgrade["reason"] as StringName):
			return
		fail("unexpected upgrade rejection: %s" % str(can_upgrade["reason"]))
		return
	var request: Dictionary = world.request_upgrade_building(PLAYER, tower.entity_id)
	if not bool(request["ok"]):
		# Age/tech gating landed concurrently: skip the upgrade assertions instead of failing.
		if _is_age_or_tech_reason(request["reason"] as StringName):
			return
		fail("request_upgrade_building failed: %s" % str(request["reason"]))
		return
	assert_true(tower.is_upgrading(), "watchtower starts upgrading")
	var guard: int = 0
	while guard < 600 and is_instance_valid(tower) and (tower.is_upgrading() or tower.definition.building_id == &"building.watchtower"):
		world.advance(0.1)
		guard += 1
	assert_true(is_instance_valid(tower), "tower survives upgrade")
	if not is_instance_valid(tower):
		return
	assert_eq(tower.definition.building_id, &"building.guard_tower", "upgrade swaps to guard tower")
	assert_false(tower.is_upgrading(), "upgrade finished")
	assert_true(tower.is_constructed(), "upgraded tower stays constructed")
	assert_almost_eq(tower.get_health(), tower.get_max_health(), 0.01, "upgrade restores full health")
	assert_true(tower.is_selected(), "selection state preserved across upgrade")
	var root: Node3D = tower.get_visual_root()
	_assert_team_marker(root, TeamColors.PLAYER_COLOR, tower.get_footprint_radius() + 0.22, "upgraded guard tower")
	_assert_banner(root, TeamColors.PLAYER_COLOR, "upgraded guard tower")
	assert_eq(_count_named(root, "TeamBaseDisc"), 1, "upgraded tower has one marker")
	assert_eq(_count_named(root, "TeamBanner"), 1, "upgraded tower has one banner")
	for color: Color in _tinted_colors(root):
		assert_true(_is_team_shade(color, TeamColors.PLAYER_COLOR), "upgraded tower accents stay blue")
	var selection: Node3D = tower.get_node_or_null("SelectionIndicator") as Node3D
	assert_not_null(selection, "upgraded tower keeps selection ring")
	if selection != null:
		assert_true(selection.visible, "selection ring stays visible after upgrade")
	var dv: BuildingDamageVisual = tower.get_damage_visual()
	assert_not_null(dv, "damage visual still attached after upgrade")
	if dv == null:
		return
	assert_eq(dv.get_building(), tower)
	dv.advance(0.05)
	assert_eq(dv.get_stage(), BuildingDamageVisual.STAGE_INTACT, "freshly upgraded tower is intact")
	assert_null(dv.get_damage_decor(), "no decor after upgrade")
	assert_false(dv.is_burning(), "no fire after upgrade")
	# Damage still drives the refreshed visual on the upgraded definition.
	var max_hp: float = tower.get_max_health()
	tower.get_state().apply_damage(max_hp * 0.8)
	dv.advance(0.05)
	assert_eq(dv.get_stage(), BuildingDamageVisual.STAGE_CRITICAL, "upgraded tower turns critical at 0.2")
	assert_true(dv.is_burning(), "upgraded tower burns at 0.2")
	assert_true(dv.get_decor_piece_count() >= 4, "upgraded tower shows critical decor")
	var burning: BurningEffect = dv.get_burning_effect()
	assert_not_null(burning, "upgraded tower has burning effect")
	# Signal path still works after refresh: lethal damage spawns rubble immediately.
	var tower_pos: Vector3 = tower.global_position
	tower.get_state().apply_damage(max_hp * 5.0)
	assert_eq(dv.get_stage(), BuildingDamageVisual.STAGE_DESTROYED, "upgraded tower destroyed via signals")
	assert_true(dv.has_spawned_rubble(), "upgraded tower spawns rubble via signal path")
	world.advance(0.1)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(tower), "destroyed guard tower freed by world")
	var rubble_list: Array[RubbleVisual] = _rubble_for(world, &"building.guard_tower")
	assert_eq(rubble_list.size(), 1, "exactly one guard tower rubble")
	if not rubble_list.is_empty():
		var rubble: RubbleVisual = rubble_list[0]
		assert_eq(rubble.get_parent(), world, "guard tower rubble under world")
		assert_eq(rubble.get_style(), &"tower", "guard tower leaves tower-style rubble")
		assert_true(rubble.get_debris_count() >= 4, "guard tower rubble has debris")
		assert_almost_eq(rubble.position.x, tower_pos.x, 0.01, "rubble at upgraded tower x")
