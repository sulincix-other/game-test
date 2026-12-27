extends "res://tests/framework/test_case.gd"
## Verifies BuildingDamageVisual stages, burning, rubble spawning and polling.


class DummyBuilding extends Node3D:
	var health: float = 100.0
	var max_health: float = 100.0
	var alive: bool = true
	var constructed: bool = true
	var definition: BuildingDefinition = null
	var owner_player_id: int = 1
	var visual_root: Node3D = null

	func get_health() -> float:
		return health

	func get_max_health() -> float:
		return max_health

	func is_alive() -> bool:
		return alive

	func is_constructed() -> bool:
		return constructed

	func get_definition() -> BuildingDefinition:
		return definition

	func get_footprint_radius() -> float:
		return maxf(definition.get_footprint_radius(), 0.2) if definition != null else 0.6

	func get_visual_root() -> Node3D:
		return visual_root


func test_real_building_stages_burning_and_single_rubble() -> void:
	var world := Node3D.new()
	world.name = "World"
	add_root_node(world)
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	assert_not_null(definition, "barracks definition loads")
	if definition == null:
		return
	var building := BuildingEntity.new()
	building.setup(101, definition, TeamColors.PLAYER_ID, true)
	building.position = Vector3(4.0, 0.0, -3.0)
	world.add_child(building)
	var visual: BuildingDamageVisual = BuildingDamageVisual.attach(building)
	assert_not_null(visual, "attach returns visual")
	assert_eq(visual.name, "BuildingDamageVisual")
	assert_eq(visual.get_building(), building)
	assert_eq(BuildingDamageVisual.attach(building), visual, "attach is idempotent")
	assert_eq(_count_children_named(building, "BuildingDamageVisual"), 1, "only one visual child")
	visual.set_auto_process(false)
	var max_hp: float = building.get_max_health()
	var state: UnitState = building.get_state()
	visual.advance(0.05)
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_INTACT)
	assert_almost_eq(visual.get_health_ratio(), 1.0, 0.001)
	assert_false(visual.is_burning(), "full health does not burn")
	assert_null(visual.get_burning_effect(), "no burning effect before critical")
	assert_null(visual.get_damage_decor(), "no decor at full health")
	assert_eq(visual.get_decor_piece_count(), 0)
	state.apply_damage(max_hp * 0.5)
	visual.advance(0.05)
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_DAMAGED, "ratio 0.5 is damaged")
	assert_almost_eq(visual.get_health_ratio(), 0.5, 0.01)
	assert_false(visual.is_burning(), "damaged stage does not burn")
	assert_null(visual.get_burning_effect())
	var decor: Node3D = visual.get_damage_decor()
	assert_not_null(decor, "damaged stage shows decor")
	if decor != null:
		assert_eq(decor.name, "DamageDecor")
		assert_eq(decor.get_parent(), building, "decor is child of building node")
		assert_true(decor.get_parent() != building.get_visual_root(), "decor is not under VisualRoot")
	assert_true(visual.get_decor_piece_count() >= 3 and visual.get_decor_piece_count() <= 5, "damaged decor pieces 3..5")
	assert_false(visual.has_spawned_rubble())
	state.apply_damage(max_hp * 0.3)
	visual.advance(0.05)
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_CRITICAL, "ratio 0.2 is critical")
	assert_almost_eq(visual.get_health_ratio(), 0.2, 0.01)
	assert_true(visual.is_burning(), "critical stage burns")
	var burning: BurningEffect = visual.get_burning_effect()
	assert_not_null(burning, "burning effect created at critical")
	if burning != null:
		assert_true(burning.is_active(), "burning effect active")
		assert_true(burning.visible, "burning effect visible")
		assert_true(burning.get_intensity() >= 1.0 and burning.get_intensity() <= 1.8, "intensity ramps 1.0..1.8")
		var phase_before: float = burning.get_phase()
		visual.advance(0.2)
		assert_greater(burning.get_phase(), phase_before, "visual advance drives burning deterministically")
	assert_true(visual.get_decor_piece_count() >= 4 and visual.get_decor_piece_count() <= 6, "critical decor pieces 4..6")
	assert_eq(visual.get_damage_decor().get_parent(), building, "critical decor stays on building")
	var hp_before: float = building.get_health()
	var pos_before: Vector3 = building.global_position
	for _i: int in range(5):
		visual.advance(0.1)
	assert_almost_eq(building.get_health(), hp_before, 0.0001, "visual never mutates health")
	assert_eq(building.global_position, pos_before, "visual never mutates position")
	assert_eq(building.owner_player_id, TeamColors.PLAYER_ID, "visual never mutates ownership")
	assert_eq(building.get_definition(), definition, "visual never mutates definition")
	state.apply_damage(max_hp * 5.0)
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_DESTROYED, "lethal damage kills via signal path")
	assert_true(visual.has_spawned_rubble(), "rubble spawned on death without manual advance")
	var rubble: RubbleVisual = visual.get_spawned_rubble()
	assert_not_null(rubble, "spawned rubble exposed")
	if rubble != null:
		assert_eq(rubble.get_parent(), world, "rubble parented under building parent")
		assert_almost_eq(rubble.global_position.x, pos_before.x, 0.001, "rubble at building x")
		assert_almost_eq(rubble.global_position.z, pos_before.z, 0.001, "rubble at building z")
		assert_eq(rubble.get_source_definition_id(), &"building.barracks")
		assert_eq(rubble.get_style(), &"building")
	assert_false(visual.is_burning(), "burning stops on death")
	assert_null(visual.get_damage_decor(), "decor removed on death")
	assert_eq(visual.get_decor_piece_count(), 0)
	assert_eq(_count_rubble(world), 1, "exactly one rubble under world")
	visual.advance(0.1)
	visual.advance(0.1)
	assert_eq(_count_rubble(world), 1, "second advance does not spawn another rubble")
	assert_eq(visual.get_spawned_rubble(), rubble, "rubble instance unchanged")
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_DESTROYED)


func test_under_construction_building_is_intact_without_fire() -> void:
	var world := Node3D.new()
	add_root_node(world)
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.watchtower")
	assert_not_null(definition, "watchtower definition loads")
	if definition == null:
		return
	var building := BuildingEntity.new()
	building.setup(202, definition, TeamColors.ENEMY_ID, false)
	world.add_child(building)
	var visual: BuildingDamageVisual = BuildingDamageVisual.attach(building)
	visual.set_auto_process(false)
	building.get_state().apply_damage(building.get_max_health() * 0.8)
	visual.advance(0.05)
	assert_false(building.is_constructed(), "site is still under construction")
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_INTACT, "unfinished building shows intact")
	assert_false(visual.is_burning(), "unfinished building never burns")
	assert_null(visual.get_burning_effect(), "no burning effect while under construction")
	assert_null(visual.get_damage_decor(), "no decor while under construction")
	assert_false(visual.has_spawned_rubble())
	building.advance_construction(1.0)
	visual.advance(0.05)
	assert_true(building.is_constructed(), "construction completed")
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_CRITICAL, "completed damaged building turns critical")
	assert_true(visual.is_burning(), "completed low-health building burns")
	assert_not_null(visual.get_burning_effect())
	assert_true(visual.get_decor_piece_count() >= 4, "critical decor appears once constructed")
	visual.advance(0.1)
	assert_false(visual.has_spawned_rubble(), "alive building spawns no rubble")


func test_polling_refresh_for_definition_and_free_without_death() -> void:
	var world := Node3D.new()
	add_root_node(world)
	var small_def := BuildingDefinition.new()
	small_def.building_id = &"building.dummy_small"
	small_def.display_name = "Dummy Small"
	small_def.model_key = &"building.dummy_small"
	small_def.footprint = Vector2(1.6, 1.6)
	var large_def := BuildingDefinition.new()
	large_def.building_id = &"building.dummy_large"
	large_def.display_name = "Dummy Large"
	large_def.model_key = &"building.dummy_large"
	large_def.footprint = Vector2(3.6, 3.6)
	var dummy := DummyBuilding.new()
	dummy.definition = small_def
	dummy.owner_player_id = TeamColors.PLAYER_ID
	dummy.name = "DummyBuilding"
	dummy.position = Vector3(-2.0, 0.0, 5.0)
	world.add_child(dummy)
	var visual: BuildingDamageVisual = BuildingDamageVisual.attach(dummy)
	assert_eq(visual.get_building(), dummy)
	visual.advance(0.05)
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_INTACT)
	dummy.health = 50.0
	visual.advance(0.05)
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_DAMAGED, "polling detects damage")
	var damaged_decor: Node3D = visual.get_damage_decor()
	assert_not_null(damaged_decor)
	dummy.constructed = false
	visual.advance(0.05)
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_INTACT, "polling detects construction")
	assert_null(visual.get_damage_decor(), "decor removed while unfinished")
	dummy.constructed = true
	dummy.health = 16.0
	visual.advance(0.05)
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_CRITICAL, "polling detects critical")
	var burning: BurningEffect = visual.get_burning_effect()
	assert_not_null(burning)
	if burning == null:
		return
	var small_reach: float = _max_flame_reach(burning)
	var decor_before: Node3D = visual.get_damage_decor()
	var ground_scorch: MeshInstance3D = (decor_before.get_node_or_null("GroundScorch") as MeshInstance3D) if decor_before != null else null
	assert_not_null(ground_scorch, "critical decor has ground scorch")
	var small_scorch_x: float = (ground_scorch.mesh as BoxMesh).size.x if ground_scorch != null else 0.0
	dummy.definition = large_def
	visual.refresh_for_definition()
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_CRITICAL, "refresh keeps critical stage")
	var decor_after: Node3D = visual.get_damage_decor()
	assert_not_null(decor_after, "refresh rebuilds decor")
	assert_true(decor_after != decor_before, "refresh rebuilds decor pieces")
	var large_scorch: MeshInstance3D = (decor_after.get_node_or_null("GroundScorch") as MeshInstance3D) if decor_after != null else null
	assert_not_null(large_scorch)
	if large_scorch != null:
		assert_greater((large_scorch.mesh as BoxMesh).size.x, small_scorch_x, "decor scales with larger footprint")
	assert_greater(_max_flame_reach(burning), small_reach, "burning fire scales with larger footprint")
	assert_true(burning.is_active(), "fire stays active after refresh")
	var rubble_before: int = _count_rubble(world)
	assert_eq(rubble_before, 0, "no rubble while alive")
	dummy.get_parent().remove_child(dummy)
	dummy.free()
	await get_scene_tree().process_frame
	assert_eq(_count_rubble(world), 0, "freeing without dying spawns no rubble")


func test_freeing_real_building_without_death_spawns_no_rubble() -> void:
	var world := Node3D.new()
	add_root_node(world)
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.campfire")
	assert_not_null(definition, "campfire definition loads")
	if definition == null:
		return
	var building := BuildingEntity.new()
	building.setup(303, definition, TeamColors.PLAYER_ID, true)
	world.add_child(building)
	var visual: BuildingDamageVisual = BuildingDamageVisual.attach(building)
	visual.set_auto_process(false)
	visual.advance(0.05)
	assert_eq(visual.get_stage(), BuildingDamageVisual.STAGE_INTACT)
	building.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(_count_rubble(world), 0, "match restart freeing alive building leaves no rubble")


func _count_children_named(parent: Node, target_name: String) -> int:
	var total: int = 0
	for child: Node in parent.get_children():
		if String(child.name) == target_name:
			total += 1
	return total


func _count_rubble(parent: Node) -> int:
	var total: int = 0
	for child: Node in parent.get_children():
		if child is RubbleVisual:
			total += 1
	return total


func _max_flame_reach(effect: BurningEffect) -> float:
	var root: Node = effect.get_node_or_null("Flames")
	if root == null:
		return 0.0
	var reach: float = 0.0
	for child: Node in root.get_children():
		if child is MeshInstance3D:
			var pos: Vector3 = (child as MeshInstance3D).position
			reach = maxf(reach, absf(pos.x) + absf(pos.z))
	return reach
