extends "res://tests/framework/test_case.gd"
## Headless integration tests for fog-of-war presentation on the real
## SkirmishWorld + TestValley map + SkirmishMatch wiring.
##
## Covers: overlay bounds/water coverage, presenter scenery hiding, enemy
## building last-seen ghosts (freeze, re-scout, destroyed unseen), culler fog
## filters for enemy units / neutral resources, map rebuild + ocean archetype
## water coverage, fog-disabled control, and match scene wiring.

const PLAYER: int = 1
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const FOG_OPTIONS: Dictionary = {
	"fog_of_war_enabled": true,
	"fog_start_explored": false,
	"auto_attack_enabled": false,
	"heroes_enabled": true,
}

var _world_serial: int = 0


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _make_map() -> TestValleyMap:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _create_world(map: TestValleyMap, options: Dictionary) -> SkirmishWorld:
	var world := SkirmishWorld.new()
	_world_serial += 1
	world.name = "FogVisWorld_%d" % _world_serial
	add_root_node(world)
	world.configure(map, {}, options)
	world.set_ai_enabled(false)
	world.set_physics_process(false)
	world.start_match()
	return world


func _make_presenter(world: SkirmishWorld, map: TestValleyMap, player_id: int = PLAYER) -> FogVisibilityPresenter:
	var presenter := FogVisibilityPresenter.new()
	presenter.name = "FogVisibility"
	add_root_node(presenter)
	presenter.configure(world, map, player_id)
	presenter.set_auto_process(false)
	presenter.update_now()
	return presenter


func _make_controller(world: SkirmishWorld, map: TestValleyMap, player_id: int = PLAYER) -> FogOfWarController:
	var controller := FogOfWarController.new()
	controller.name = "FogOfWar"
	add_root_node(controller)
	controller.configure(world, map, player_id)
	controller.set_auto_process(false)
	controller.update_now()
	return controller


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _first_unit(world: SkirmishWorld, player_id: int, unit_id: StringName) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.definition != null and unit.definition.unit_id == unit_id:
			return unit
	return null


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _fog_service(world: SkirmishWorld) -> VisibilityService:
	return world.get_visibility_service()


func _reveal_manual(world: SkirmishWorld, point: Vector3, radius: float) -> void:
	var service: VisibilityService = _fog_service(world)
	service.begin_update()
	service.add_vision_source(PLAYER, point, radius)
	service.commit_update()


func _make_overhead_camera(focus: Vector3) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.near = 0.2
	camera.far = 400.0
	add_root_node(camera)
	camera.position = focus + Vector3(0.0, 80.0, 0.5)
	camera.look_at(focus, Vector3.FORWARD)
	camera.current = true
	return camera


func _make_filtered_culler(world: SkirmishWorld, map: TestValleyMap) -> VisibilityCullingController:
	var camera: Camera3D = _make_overhead_camera(Vector3(0.0, 0.0, 0.0))
	var culler := VisibilityCullingController.new()
	culler.name = "VisibilityCulling"
	add_root_node(culler)
	culler.set_auto_process(false)
	culler.configure(camera, world, map)
	var viewer_id: int = PLAYER
	culler.set_visibility_filter(
		func(entity: Node3D) -> bool:
			if not world.is_fog_enabled():
				return true
			return not FogVisibilityPresenter.is_entity_hidden_by_fog_rule(world, viewer_id, entity),
		func(position: Vector3) -> bool:
			if not world.is_fog_enabled():
				return true
			return bool(world.call("is_position_visible_to", viewer_id, position))
	)
	culler.update_now()
	return culler


func _overlay_arrays(controller: FogOfWarController) -> Dictionary:
	var overlay: MeshInstance3D = controller.get_overlay_mesh_instance()
	var arrays: Array = (overlay.mesh as ArrayMesh).surface_get_arrays(0)
	return {
		"vertices": arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array,
		"uvs": arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array,
	}


func test_overlay_and_presenter_on_world_start() -> void:
	var map: TestValleyMap = await _make_map()
	var world: SkirmishWorld = _create_world(map, FOG_OPTIONS)
	var controller: FogOfWarController = _make_controller(world, map)
	var presenter: FogVisibilityPresenter = _make_presenter(world, map)
	assert_true(controller.is_active(), "fog active")
	assert_true(controller.is_enabled(), "overlay visible at match start")
	assert_true(controller.get_overlay_mesh_instance().visible, "overlay mesh shown")
	assert_true(controller.get_fog_texture() != null, "fog texture generated")
	assert_eq(controller.get_uv_bounds(), map.get_playable_bounds(), "UVs span grid/playable bounds")
	assert_eq(controller.get_overlay_bounds(), map.get_playable_bounds().grow(FogOfWarController.OVERLAY_MARGIN), "overlay covers playable bounds + margin")
	# Overlay heights never dip below the water surface on a water map.
	assert_true(map.has_water(), "test valley has water")
	var water_y: float = map.get_water_surface_y()
	var arrays: Dictionary = _overlay_arrays(controller)
	var vertices: PackedVector3Array = arrays["vertices"] as PackedVector3Array
	var water_covered: bool = false
	for index: int in range(0, vertices.size(), 7):
		var vertex: Vector3 = vertices[index]
		if vertex.y < water_y + FogOfWarController.OVERLAY_HEIGHT_OFFSET - 0.001:
			fail("overlay vertex dips below water surface at %s" % str(vertex))
			break
		var ground_y: float = map.get_ground_height(Vector3(vertex.x, 0.0, vertex.z))
		if ground_y < water_y - 0.2:
			water_covered = true
	assert_true(water_covered, "overlay spans submerged ground")
	# Presenter hides unexplored scenery incl. forest trees and water props.
	assert_true(presenter.is_active(), "presenter active")
	assert_greater(float(presenter.get_scenery_group_count()), 40.0, "scenery groups tracked")
	assert_greater(float(presenter.get_hidden_scenery_group_count()), 20.0, "unexplored scenery hidden")
	var pine: Node3D = map.get_node("NavigationRegion3D/Pine_01") as Node3D
	var pine_mesh: MeshInstance3D = pine.get_child(0) as MeshInstance3D
	assert_false(pine_mesh.visible, "unexplored map pine hidden")
	var terrain_mesh: Node = map.get_node("NavigationRegion3D/TerrainBody/TerrainMesh")
	assert_true((terrain_mesh as MeshInstance3D).visible, "terrain mesh never hidden")
	var lake_water: MeshInstance3D = map.get_node_or_null("WaterPolish/LakeWater") as MeshInstance3D
	if lake_water != null:
		assert_true(lake_water.visible, "merged lake surface never hidden")
	# Own entities visible; enemy town center fog-hidden and never seen yet.
	var own_tc: BuildingEntity = _town_center(world, PLAYER)
	var enemy_tc: BuildingEntity = _town_center(world, ENEMY)
	assert_false(presenter.is_entity_hidden_by_fog(own_tc), "own building always visible")
	assert_true(presenter.is_entity_hidden_by_fog(enemy_tc), "enemy building hidden at start")
	assert_false(presenter.has_ghost(enemy_tc.entity_id), "no ghost before ever seen")
	assert_false(presenter.has_snapshot(enemy_tc.entity_id), "no snapshot before ever seen")
	assert_false(presenter.has_snapshot(own_tc.entity_id), "own buildings never snapshotted")
	# Fog disabled: overlay hides, scenery restores, no ghosts.
	world.set_match_options({"fog_of_war_enabled": false})
	controller.update_now()
	presenter.update_now()
	assert_false(controller.is_enabled(), "overlay hidden when fog off")
	assert_false(presenter.is_active(), "presenter inactive when fog off")
	assert_true(pine_mesh.visible, "fog off restores scenery")
	assert_eq(presenter.get_hidden_scenery_group_count(), 0, "fog off clears hidden scenery")
	assert_eq(presenter.get_hidden_multimesh_instance_count(), 0, "fog off restores multimesh instances")


func test_enemy_building_ghost_lifecycle_in_world() -> void:
	var map: TestValleyMap = await _make_map()
	var world: SkirmishWorld = _create_world(map, FOG_OPTIONS)
	var presenter: FogVisibilityPresenter = _make_presenter(world, map)
	var enemy_tc: BuildingEntity = _town_center(world, ENEMY)
	var enemy_id: int = enemy_tc.entity_id
	var enemy_pos: Vector3 = enemy_tc.global_position
	var max_health: float = enemy_tc.get_max_health()
	assert_false(presenter.has_ghost(enemy_id), "enemy town center not seen yet")
	# Scout the enemy town center via the authoritative grid.
	_reveal_manual(world, enemy_pos, 16.0)
	presenter.update_now()
	assert_eq(world.get_fog_state_at(PLAYER, enemy_pos), FogGrid.STATE_VISIBLE, "scouted cell visible")
	assert_true(world.is_entity_visible_to(PLAYER, enemy_tc), "enemy building visible when scouted")
	assert_true(presenter.has_snapshot(enemy_id), "last-seen snapshot captured")
	assert_false(presenter.has_ghost(enemy_id), "no ghost while visible")
	# Real visibility tick drops the manual sight: cell dims to explored.
	_advance(world, 0.2)
	assert_eq(world.get_fog_state_at(PLAYER, enemy_pos), FogGrid.STATE_EXPLORED, "abandoned cell explored")
	presenter.update_now()
	assert_false(world.is_entity_visible_to(PLAYER, enemy_tc), "enemy building out of vision")
	assert_true(presenter.has_ghost(enemy_id), "ghost shown in explored area")
	var ghost: FogBuildingGhost = presenter.get_ghost(enemy_id)
	assert_not_null(ghost, "ghost node exists")
	assert_eq(ghost.definition, enemy_tc.definition, "ghost keeps building definition")
	assert_eq(ghost.owner_player_id, ENEMY, "ghost keeps owner/team color")
	assert_true(ghost.is_constructed(), "ghost keeps constructed state")
	assert_almost_eq(ghost.get_construction_progress(), 1.0, 0.001, "ghost keeps progress")
	assert_almost_eq(ghost.get_health(), max_health, 0.001, "ghost keeps last-seen health")
	assert_true(ghost.global_position.is_equal_approx(enemy_pos), "ghost placed at last-seen position")
	assert_true(ghost.get_visual_root() != null, "ghost visual built")
	# Damage while unseen must not alter the frozen ghost.
	enemy_tc.get_state().apply_damage(max_health * 0.5)
	presenter.update_now()
	assert_almost_eq(ghost.get_health(), max_health, 0.001, "ghost health frozen while unseen")
	assert_almost_eq(enemy_tc.get_health(), max_health * 0.5, 0.001, "live building took damage")
	# Re-scouting swaps ghost for live building and refreshes the snapshot.
	_reveal_manual(world, enemy_pos, 16.0)
	presenter.update_now()
	assert_false(presenter.has_ghost(enemy_id), "ghost removed when re-scouted")
	assert_true(presenter.has_snapshot(enemy_id), "snapshot kept after re-scout")
	# Hide again: ghost now reflects the damaged state seen last time.
	_advance(world, 0.2)
	presenter.update_now()
	var damaged_ghost: FogBuildingGhost = presenter.get_ghost(enemy_id)
	assert_not_null(damaged_ghost, "damaged ghost shown")
	assert_almost_eq(damaged_ghost.get_health(), max_health * 0.5, 0.001, "ghost updated to last-seen damage")
	assert_true(damaged_ghost.get_damage_visual() != null, "ghost carries damage visual")
	# Destruction while unseen: ghost persists until the cell is re-scouted.
	assert_eq(world.get_fog_state_at(PLAYER, enemy_pos), FogGrid.STATE_EXPLORED, "cell explored before destruction")
	enemy_tc.get_state().apply_damage(max_health * 2.0)
	presenter.update_now()
	var state_after_death: int = world.get_fog_state_at(PLAYER, enemy_pos)
	if state_after_death != FogGrid.STATE_VISIBLE:
		assert_true(presenter.has_ghost(enemy_id), "destroyed-unseen ghost persists")
		assert_true(presenter.is_snapshot_destroyed_unseen(enemy_id), "destroyed unseen flag set")
		presenter.update_now()
		assert_true(presenter.has_ghost(enemy_id), "ghost persists across updates")
		_reveal_manual(world, enemy_pos, 16.0)
		presenter.update_now()
		assert_false(presenter.has_ghost(enemy_id), "ghost cleared on re-scout of ruins")
		assert_false(presenter.has_snapshot(enemy_id), "destroyed snapshot cleared")
	else:
		fail("enemy town center destruction unexpectedly kept the cell visible")


func test_culler_filters_hide_enemy_units_and_neutral_resources() -> void:
	var map: TestValleyMap = await _make_map()
	var world: SkirmishWorld = _create_world(map, FOG_OPTIONS)
	var culler: VisibilityCullingController = _make_filtered_culler(world, map)
	var own_tc: BuildingEntity = _town_center(world, PLAYER)
	var enemy_tc: BuildingEntity = _town_center(world, ENEMY)
	assert_false(culler.is_entity_culled(own_tc.entity_id), "own building not fog-culled")
	assert_true(culler.is_entity_culled(enemy_tc.entity_id), "unexplored enemy building fog-culled")
	assert_false(enemy_tc.get_visual_root().visible, "enemy building visuals hidden")
	# Enemy units: one beside the own camp (inside TC vision, visible), one at
	# the enemy camp far in unexplored fog.
	var own_tc_pos: Vector3 = own_tc.global_position
	var enemy_tc_pos: Vector3 = enemy_tc.global_position
	var visible_enemy: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.militia", own_tc_pos + Vector3(4.0, 0.0, 4.0)
	) as SkirmishUnitEntity
	var hidden_enemy: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.militia", enemy_tc_pos + Vector3(5.0, 0.0, 0.0)
	) as SkirmishUnitEntity
	culler.update_now()
	assert_false(culler.is_entity_culled(visible_enemy.entity_id), "visible enemy unit rendered")
	assert_true(visible_enemy.get_visual_root().visible, "visible enemy visuals on")
	assert_true(culler.is_entity_culled(hidden_enemy.entity_id), "fogged enemy unit culled")
	assert_false(hidden_enemy.get_visual_root().visible, "fogged enemy visuals off")
	# Neutral static resource nodes: shown while VISIBLE or EXPLORED, hidden only
	# while UNEXPLORED. Live animals follow unit visibility (hidden in explored).
	var visible_resource: ResourceNodeEntity = null
	var hidden_resource: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_live_animal():
			continue
		if world.is_position_visible_to(PLAYER, node.global_position):
			if visible_resource == null:
				visible_resource = node
		elif hidden_resource == null:
			# Prefer an unexplored resource far from every own vision source so
			# the manual scout is the only thing that reveals it.
			if node.global_position.distance_to(own_tc_pos) > 35.0:
				hidden_resource = node
	assert_not_null(visible_resource, "visible static resource node near camp")
	assert_not_null(hidden_resource, "unexplored static resource node in fog")
	assert_false(world.is_position_explored_to(PLAYER, hidden_resource.global_position), "hidden resource starts unexplored")
	culler.update_now()
	assert_false(culler.is_entity_culled(visible_resource.entity_id), "visible neutral rendered")
	assert_true(culler.is_entity_culled(hidden_resource.entity_id), "unexplored neutral culled")
	assert_false(hidden_resource.get_visual_root().visible, "unexplored neutral visuals off")
	# Scout the far resource's cell, then drop vision: now EXPLORED -> stays drawn.
	_reveal_manual(world, hidden_resource.global_position, 6.0)
	_advance(world, 0.2)
	assert_eq(world.get_fog_state_at(PLAYER, hidden_resource.global_position), FogGrid.STATE_EXPLORED, "far resource cell explored")
	culler.update_now()
	assert_false(culler.is_entity_culled(hidden_resource.entity_id), "explored static resource stays rendered")
	assert_true(hidden_resource.get_visual_root().visible, "explored static resource visuals on")
	# A live animal placed in the same explored-not-visible cell stays hidden.
	var explored_animal: ResourceNodeEntity = world._spawn_resource_node(
		&"sheep", 1, Vector2(hidden_resource.global_position.x + 1.5, hidden_resource.global_position.z + 1.5)
	) as ResourceNodeEntity
	assert_not_null(explored_animal, "sheep spawned in explored cell")
	assert_true(explored_animal.is_live_animal(), "spawned sheep is a live animal")
	assert_true(world.is_position_explored_to(PLAYER, explored_animal.global_position), "sheep cell explored")
	assert_false(world.is_position_visible_to(PLAYER, explored_animal.global_position), "sheep cell not currently visible")
	# An enemy unit placed in the explored cell is hidden too.
	var explored_enemy: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.militia", Vector3(hidden_resource.global_position.x - 1.5, 0.0, hidden_resource.global_position.z - 1.5)
	) as SkirmishUnitEntity
	culler.update_now()
	assert_true(culler.is_entity_culled(explored_animal.entity_id), "explored live animal fog-culled")
	assert_false(explored_animal.get_visual_root().visible, "explored live animal visuals off")
	assert_true(culler.is_entity_culled(explored_enemy.entity_id), "enemy unit in explored fog culled")
	assert_false(explored_enemy.get_visual_root().visible, "enemy unit in explored fog visuals off")
	# Re-scout the cell: both the animal and the enemy become visible again.
	_reveal_manual(world, hidden_resource.global_position, 8.0)
	culler.update_now()
	assert_false(culler.is_entity_culled(explored_animal.entity_id), "re-scouted animal rendered")
	assert_false(culler.is_entity_culled(explored_enemy.entity_id), "re-scouted enemy rendered")
	_advance(world, 0.2)
	# Position filter rejects fogged ground and accepts lit ground.
	assert_true(culler.is_position_visible(own_tc.global_position), "lit ground passes filter")
	assert_false(culler.is_position_visible(hidden_enemy.global_position), "fogged ground rejected")
	# Footprint of the culler keeps own entities rendered.
	assert_true(_first_unit(world, PLAYER, &"unit.militia").get_visual_root().visible, "own unit visible")
	# Fog off: filters pass everything and restore all visuals.
	world.set_match_options({"fog_of_war_enabled": false})
	culler.update_now()
	assert_false(culler.is_entity_culled(enemy_tc.entity_id), "fog off: enemy building restored")
	assert_true(enemy_tc.get_visual_root().visible, "fog off: enemy building visuals on")
	assert_true(hidden_enemy.get_visual_root().visible, "fog off: enemy unit visuals on")
	assert_true(hidden_resource.get_visual_root().visible, "fog off: resource visuals on")
	assert_true(culler.is_position_visible(hidden_enemy.global_position), "fog off: position filter passes")


func test_map_rebuild_ocean_archetype_water_and_fog_off_restart() -> void:
	var map: TestValleyMap = await _make_map()
	var world: SkirmishWorld = _create_world(map, FOG_OPTIONS)
	var controller: FogOfWarController = _make_controller(world, map)
	var presenter: FogVisibilityPresenter = _make_presenter(world, map)
	_reveal_manual(world, _town_center(world, ENEMY).global_position, 16.0)
	presenter.update_now()
	assert_true(presenter.get_seen_count() > 0, "snapshot captured before rebuild")
	# Rebuild the map with the sea/ocean archetype (water everywhere but islands).
	var archetype: MapArchetype = MapArchetypeRegistry.get_archetype(&"sea")
	var sea_definition: MapDefinition = MapArchetypeBuilder.generate(
		archetype, 4242, MapSizePreset.ID_DUEL, 2, map.definition
	)
	assert_not_null(sea_definition, "sea archetype generated")
	assert_true(sea_definition.has_water(), "sea map has water")
	map.rebuild_for_definition(sea_definition)
	await get_scene_tree().process_frame
	presenter.update_now()
	controller.update_now()
	assert_true(controller.is_active(), "controller still active after map rebuild")
	assert_true(controller.is_enabled(), "overlay visible after map rebuild")
	assert_eq(controller.get_uv_bounds(), map.get_playable_bounds(), "overlay re-aligned to rebuilt bounds")
	assert_greater(float(presenter.get_scenery_group_count()), 20.0, "scenery re-collected after rebuild")
	assert_greater(float(presenter.get_hidden_scenery_group_count()), 10.0, "rebuilt scenery fog-hidden")
	assert_true(map.has_water(), "rebuilt map exposes water surface")
	var ocean_water: MeshInstance3D = map.get_node_or_null("WaterPolish/OceanWater") as MeshInstance3D
	if ocean_water != null:
		assert_true(ocean_water.visible, "ocean surface never hidden by fog")
	var ocean_foam: MeshInstance3D = map.get_node_or_null("WaterPolish/OceanFoam") as MeshInstance3D
	if ocean_foam != null:
		assert_true(ocean_foam.visible, "ocean foam never hidden by fog")
	var water_y: float = map.get_water_surface_y()
	var arrays: Dictionary = _overlay_arrays(controller)
	var vertices: PackedVector3Array = arrays["vertices"] as PackedVector3Array
	for index: int in range(0, vertices.size(), 11):
		var vertex: Vector3 = vertices[index]
		if vertex.y < water_y + FogOfWarController.OVERLAY_HEIGHT_OFFSET - 0.001:
			fail("ocean overlay vertex below water at %s" % str(vertex))
			break
	# Reconfigure (simulates restart/refresh): hidden scenery restores cleanly
	# and stale snapshots/ghosts are cleared for the new match binding. A real
	# visibility tick first drops the manual scouting vision so the rebuilt
	# world grid is back to its authoritative own-vision state.
	_advance(world, 0.2)
	presenter.configure(world, map, PLAYER)
	presenter.set_auto_process(false)
	presenter.update_now()
	assert_eq(presenter.get_ghost_count(), 0, "reconfigure clears ghosts")
	assert_eq(presenter.get_seen_count(), 0, "reconfigure clears snapshots")
	assert_greater(float(presenter.get_hidden_scenery_group_count()), 0.0, "fog hides rebuilt scenery after reconfigure")
	# Fog disabled world: overlay hidden and nothing hidden by the presenter.
	var off_map: TestValleyMap = await _make_map()
	var off_options: Dictionary = FOG_OPTIONS.duplicate()
	off_options["fog_of_war_enabled"] = false
	var off_world: SkirmishWorld = _create_world(off_map, off_options)
	var off_controller: FogOfWarController = _make_controller(off_world, off_map)
	var off_presenter: FogVisibilityPresenter = _make_presenter(off_world, off_map)
	assert_false(off_controller.is_active(), "fog off: controller inactive")
	assert_false(off_controller.is_enabled(), "fog off: overlay hidden")
	assert_false(off_controller.get_overlay_mesh_instance().visible, "fog off: overlay mesh hidden")
	assert_false(off_presenter.is_active(), "fog off: presenter inactive")
	assert_eq(off_presenter.get_hidden_scenery_group_count(), 0, "fog off: no scenery hidden")
	assert_eq(off_presenter.get_hidden_multimesh_instance_count(), 0, "fog off: no multimesh hidden")
	assert_eq(off_presenter.get_ghost_count(), 0, "fog off: no ghosts")
	var off_enemy: BuildingEntity = _town_center(off_world, ENEMY)
	assert_false(off_presenter.is_entity_hidden_by_fog(off_enemy), "fog off: enemy building not fog-hidden")


func test_match_wiring_fog_on_and_disabled_control() -> void:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	var controller: FogOfWarController = match_scene.get_fog_controller()
	var presenter: FogVisibilityPresenter = match_scene.get_fog_presenter()
	var culler: VisibilityCullingController = match_scene.get_visibility_culler()
	assert_not_null(controller, "match has fog controller")
	assert_not_null(presenter, "match has fog presenter")
	assert_not_null(culler, "match has culling controller")
	assert_true(controller.is_active(), "match defaults to fog enabled")
	assert_true(controller.is_enabled(), "match fog overlay shown")
	assert_true(presenter.is_active(), "match presenter active")
	assert_greater(float(presenter.get_scenery_group_count()), 20.0, "match presenter collected map scenery")
	assert_greater(float(presenter.get_hidden_scenery_group_count()), 0.0, "match fog hides unexplored scenery")
	assert_true(culler.get_entity_filter().is_valid(), "match culler has fog entity filter")
	assert_true(culler.get_position_filter().is_valid(), "match culler has fog position filter")
	var enemy_tc: Variant = null
	for building: Variant in (world.call("get_buildings", ENEMY) as Array):
		if building.get("definition") != null and building.get("definition").get("building_id") == &"building.town_center":
			enemy_tc = building
			break
	if enemy_tc != null:
		var filtered: Variant = culler.get_entity_filter().call(enemy_tc)
		assert_true(filtered is bool and not bool(filtered), "match culler hides unexplored enemy building")
		var position_filtered: Variant = culler.get_position_filter().call(enemy_tc.global_position)
		assert_true(position_filtered is bool and not bool(position_filtered), "match position filter rejects fogged position")
	# Fog disabled control match: no overlay, no fog culling.
	MatchSetupState.reset()
	MatchSetupState.configure(&"", &"", 0, &"duel", {
		"fog_of_war_enabled": false,
		"fog_start_explored": false,
		"auto_attack_enabled": false,
		"heroes_enabled": true,
	}, &"mainland")
	var off_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(off_scene)
	var off_world: Variant = off_scene.get_world()
	if off_world != null and off_world.has_method("set_ai_enabled"):
		off_world.call("set_ai_enabled", false)
	if off_world != null and off_world.has_method("set_physics_process"):
		off_world.call("set_physics_process", false)
	await wait_physics_frames(4)
	var off_controller: FogOfWarController = off_scene.get_fog_controller()
	var off_presenter: FogVisibilityPresenter = off_scene.get_fog_presenter()
	assert_false(off_controller.is_active(), "fog-off match controller inactive")
	assert_false(off_controller.is_enabled(), "fog-off match overlay hidden")
	assert_false(off_presenter.is_active(), "fog-off match presenter inactive")
	assert_eq(off_presenter.get_hidden_scenery_group_count(), 0, "fog-off match hides no scenery")
	assert_eq(off_presenter.get_ghost_count(), 0, "fog-off match has no ghosts")
	MatchSetupState.reset()
