extends "res://tests/framework/test_case.gd"
## Headless tests for fog-of-war presentation: overlaid terrain mesh + texture,
## culling filters, minimap fog blips, selection and input guards.

const PLAYABLE: Rect2 = Rect2(0.0, 0.0, 20.0, 20.0)


class StubMap extends Node3D:
	var water_enabled: bool = false
	var water_surface_y: float = 0.0

	func get_playable_bounds() -> Rect2:
		return PLAYABLE

	func get_ground_height(world_position: Vector3) -> float:
		return world_position.x * 0.1 + world_position.z * 0.05

	func has_water() -> bool:
		return water_enabled

	func get_water_surface_y() -> float:
		return water_surface_y


class FogStubWorld extends Node3D:
	signal entity_spawned(entity: Node3D)
	signal entity_removed(entity_id: int)
	var fog_enabled: bool = true
	var service: VisibilityService = null
	var selectables: Array[Node3D] = []
	var bounds: Rect2 = PLAYABLE
	var explored_positions: Array[Vector3] = []

	func _init() -> void:
		service = VisibilityService.new()
		service.configure(PLAYABLE, true, false, 2.0)

	func is_fog_enabled() -> bool:
		return fog_enabled

	func get_visibility_service() -> VisibilityService:
		return service

	func get_bounds() -> Rect2:
		return bounds

	func get_selectables() -> Array[Node3D]:
		return selectables.duplicate()

	var allied_ids: Array[int] = []

	func is_entity_visible_to(player_id: int, entity_or_id: Variant) -> bool:
		if not fog_enabled:
			return true
		if entity_or_id is Node3D:
			var node: Node3D = entity_or_id as Node3D
			var owner_raw: Variant = node.get("owner_player_id")
			var owner_id: int = int(owner_raw) if owner_raw != null else 0
			if owner_id > 0 and owner_id != player_id and allied_ids.has(owner_id):
				return true
			return service.is_entity_visible(player_id, owner_id, node.global_position)
		return service.is_position_visible(player_id, Vector3(0.0, 0.0, 0.0))

	func get_allied_player_ids(player_id: int) -> Array[int]:
		return allied_ids.duplicate()

	func is_position_visible_to(player_id: int, world_position: Vector3) -> bool:
		return service.is_position_visible(player_id, world_position)

	func is_position_explored_to(player_id: int, world_position: Vector3) -> bool:
		if service.is_position_explored(player_id, world_position):
			return true
		for point: Vector3 in explored_positions:
			if point.distance_to(world_position) < 0.5:
				return true
		return false

	func reveal(viewer_id: int, point: Vector3, radius: float) -> void:
		service.begin_update()
		service.add_vision_source(viewer_id, point, radius)
		service.commit_update()

	var attack_calls: Array[Dictionary] = []
	var move_calls: Array[Dictionary] = []

	func request_attack(player_id: int, unit_ids: Array[int], target_id: int, queued: bool = false) -> bool:
		attack_calls.append({"player_id": player_id, "unit_ids": unit_ids, "target_id": target_id, "queued": queued})
		return true

	func request_move(player_id: int, unit_ids: Array[int], destination: Vector3, formation: StringName = &"", queued: bool = false) -> bool:
		move_calls.append({"player_id": player_id, "unit_ids": unit_ids, "destination": destination, "formation": formation, "queued": queued})
		return true


class LegacyWorld extends Node3D:
	var selectables: Array[Node3D] = []
	var bounds: Rect2 = PLAYABLE

	func get_bounds() -> Rect2:
		return bounds

	func get_selectables() -> Array[Node3D]:
		return selectables.duplicate()


class StubEntity extends Node3D:
	var entity_id: int = 0
	var owner_player_id: int = 0
	var entity_kind: StringName = &"unit"
	var selected: bool = false
	var resource_kind: StringName = &""
	var live_animal: bool = false
	var selectable: bool = true
	var visual_root: Node3D = null
	var indicator: Node3D = null
	var definition: BuildingDefinition = null
	var constructed: bool = true
	var construction_progress: float = 1.0
	var health: float = 100.0
	var max_health: float = 100.0

	func _init() -> void:
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)
		indicator = Node3D.new()
		indicator.name = "SelectionIndicator"
		indicator.visible = false
		add_child(indicator)

	func get_entity_id() -> int:
		return entity_id

	func get_entity_kind() -> StringName:
		return entity_kind

	func is_alive() -> bool:
		return true

	func is_selectable() -> bool:
		return selectable

	func is_selected() -> bool:
		return selected

	func set_selected(value: bool) -> void:
		selected = value
		if indicator != null:
			indicator.visible = value

	func get_visual_root() -> Node3D:
		return visual_root

	func get_selection_radius() -> float:
		return 0.6

	func is_worker() -> bool:
		return false

	func is_live_animal() -> bool:
		return live_animal

	func get_display_name() -> String:
		return "Stub"

	func get_definition() -> BuildingDefinition:
		return definition

	func is_constructed() -> bool:
		return constructed

	func get_construction_progress() -> float:
		return construction_progress

	func get_health() -> float:
		return health

	func get_max_health() -> float:
		return max_health

	func get_footprint_radius() -> float:
		return definition.get_footprint_radius() if definition != null else 1.0


func _make_controller(world: FogStubWorld, map: StubMap) -> FogOfWarController:
	var controller := FogOfWarController.new()
	controller.name = "FogOfWar"
	add_root_node(controller)
	controller.set_auto_process(false)
	controller.configure(world, map, 1)
	return controller


func _add_entity(world: FogStubWorld, id: int, owner_id: int, pos: Vector3, kind: StringName = &"unit") -> StubEntity:
	var entity := StubEntity.new()
	entity.entity_id = id
	entity.owner_player_id = owner_id
	entity.entity_kind = kind
	entity.position = pos
	world.add_child(entity)
	world.selectables.append(entity)
	return entity


func test_overlay_mesh_follows_terrain_bounds_and_material() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	var map := StubMap.new()
	map.water_enabled = true
	map.water_surface_y = 1.2
	add_root_node(map)
	var controller: FogOfWarController = _make_controller(world, map)
	assert_true(controller.is_active(), "fog enabled by world")
	assert_true(controller.is_enabled(), "overlay visible when active")
	var overlay: MeshInstance3D = controller.get_overlay_mesh_instance()
	assert_not_null(overlay, "overlay mesh instance exists")
	assert_true(overlay.visible, "overlay visible")
	assert_eq(overlay.get_child_count(), 0, "no collision/input children")
	assert_eq(overlay.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var expected_bounds: Rect2 = PLAYABLE.grow(FogOfWarController.OVERLAY_MARGIN)
	assert_eq(controller.get_overlay_bounds(), expected_bounds, "playable bounds + margin")
	assert_true(overlay.mesh is ArrayMesh, "ground-following ArrayMesh")
	var arrays: Array = (overlay.mesh as ArrayMesh).surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var cols: int = controller.get_overlay_cols()
	var rows: int = controller.get_overlay_rows()
	assert_eq(vertices.size(), (cols + 1) * (rows + 1), "grid vertex count")
	assert_eq(uvs.size(), vertices.size())
	assert_eq(indices.size(), cols * rows * 6, "two triangles per quad")
	for probe: int in [0, cols / 2, cols, (cols + 1) * rows + 3, vertices.size() - 1]:
		var vertex: Vector3 = vertices[probe]
		var ground_y: float = map.get_ground_height(Vector3(vertex.x, 0.0, vertex.z))
		var expected_y: float = maxf(ground_y, map.get_water_surface_y()) + FogOfWarController.OVERLAY_HEIGHT_OFFSET
		assert_almost_eq(vertex.y, expected_y, 0.001, "vertex follows terrain/water + offset")
		assert_almost_eq(normals[probe].y, 1.0, 0.001, "up-facing normal")
		assert_almost_eq(normals[probe].x, 0.0, 0.001)
		assert_almost_eq(normals[probe].z, 0.0, 0.001)
		# UVs span the FogGrid bounds (playable), not the grown overlay margin.
		var expected_uv := Vector2(
			(vertex.x - PLAYABLE.position.x) / PLAYABLE.size.x,
			(vertex.z - PLAYABLE.position.y) / PLAYABLE.size.y
		)
		assert_almost_eq(uvs[probe].x, expected_uv.x, 0.001, "uv aligns with grid bounds x")
		assert_almost_eq(uvs[probe].y, expected_uv.y, 0.001, "uv aligns with grid bounds z")
	assert_true(expected_bounds.has_point(Vector2(vertices[0].x, vertices[0].z)), "first vertex inside overlay bounds")
	assert_eq(controller.get_uv_bounds(), PLAYABLE, "uv bounds equal grid bounds")
	var water_raised: bool = false
	for vertex: Vector3 in vertices:
		var ground_y: float = map.get_ground_height(Vector3(vertex.x, 0.0, vertex.z))
		if ground_y < map.get_water_surface_y() and is_equal_approx(vertex.y, map.get_water_surface_y() + FogOfWarController.OVERLAY_HEIGHT_OFFSET):
			water_raised = true
			break
	assert_true(water_raised, "low terrain over water is raised to water surface")
	assert_true(overlay.material_override is ShaderMaterial, "shader material applied")
	var material: ShaderMaterial = overlay.material_override as ShaderMaterial
	assert_not_null(material.shader, "overlay shader loaded")
	assert_greater(material.render_priority, 2.0, "drawn after transparent water/aura layers")
	assert_true((material.shader as Shader).code.contains("fog_disabled"), "shader ignores scene fog haze")
	var unexplored: Color = material.get_shader_parameter("unexplored_color") as Color
	var explored: Color = material.get_shader_parameter("explored_color") as Color
	assert_almost_eq(unexplored.r, 0.0, 0.001, "unexplored pure black R")
	assert_almost_eq(unexplored.g, 0.0, 0.001, "unexplored pure black G")
	assert_almost_eq(unexplored.b, 0.0, 0.001, "unexplored pure black B")
	assert_almost_eq(unexplored.a, 1.0, 0.001, "unexplored fully opaque")
	assert_true(explored.a > 0.0 and explored.a < 1.0, "explored veil translucent")
	assert_true(explored.r + explored.g + explored.b < 0.6, "explored veil dark but readable")
	assert_true(explored.get_luminance() > 0.05, "explored veil distinct from pure black")


func test_texture_maps_visible_explored_unexplored_and_caches_revision() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	var map := StubMap.new()
	add_root_node(map)
	world.reveal(1, Vector3(10.0, 0.0, 10.0), 3.0)
	var controller: FogOfWarController = _make_controller(world, map)
	var image: Image = controller.get_fog_image()
	assert_not_null(image, "fog image created")
	assert_eq(image.get_width(), 10, "grid cols")
	assert_eq(image.get_height(), 10, "grid rows")
	var grid: FogGrid = world.service.get_grid(1)
	var visible_count: int = 0
	var explored_count: int = 0
	var unexplored_count: int = 0
	for cz: int in range(grid.get_rows()):
		for cx: int in range(grid.get_cols()):
			var pixel: Color = image.get_pixel(cx, cz)
			match grid.get_cell_state(cx, cz):
				FogGrid.STATE_VISIBLE:
					visible_count += 1
					assert_eq(pixel.r, 1.0, "visible -> R=1")
					assert_eq(pixel.g, 1.0, "visible -> G=1")
				FogGrid.STATE_EXPLORED:
					explored_count += 1
					assert_eq(pixel.r, 0.0, "explored -> R=0")
					assert_eq(pixel.g, 1.0, "explored -> G=1")
				_:
					unexplored_count += 1
					assert_eq(pixel.r, 0.0, "unexplored -> R=0")
					assert_eq(pixel.g, 0.0, "unexplored -> G=0")
	assert_greater(float(visible_count), 0.0, "some visible cells")
	assert_greater(float(unexplored_count), 0.0, "most cells unexplored")
	assert_eq(explored_count, 0)
	assert_not_null(controller.get_fog_texture(), "ImageTexture built")
	var rebuilds_before: int = controller.get_texture_rebuild_count()
	var refresh_before: int = controller.get_refresh_count()
	controller.update_now()
	controller.update_now()
	assert_eq(controller.get_refresh_count(), refresh_before + 2, "refresh count advances")
	assert_eq(controller.get_texture_rebuild_count(), rebuilds_before, "texture reused when revision unchanged")
	# Moving vision dims old cells to EXPLORED and rebuilds the texture once.
	world.reveal(1, Vector3(2.0, 0.0, 2.0), 2.0)
	controller.update_now()
	assert_eq(controller.get_texture_rebuild_count(), rebuilds_before + 1, "revision change rebuilds texture")
	var image_after: Image = controller.get_fog_image()
	assert_eq(image_after.get_pixel(5, 5).r, 0.0, "old cell no longer visible (R=0)")
	assert_eq(image_after.get_pixel(5, 5).g, 1.0, "old cell remembered (G=1)")
	assert_eq(image_after.get_pixel(1, 1).r, 1.0, "new cell visible")


func test_hidden_when_fog_off_and_pause_aware_refresh() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	var map := StubMap.new()
	add_root_node(map)
	world.fog_enabled = false
	var controller: FogOfWarController = _make_controller(world, map)
	assert_false(controller.is_active(), "world fog off -> inactive")
	assert_false(controller.is_enabled(), "overlay hidden when fog off")
	var overlay: MeshInstance3D = controller.get_overlay_mesh_instance()
	assert_not_null(overlay)
	assert_false(overlay.visible, "overlay mesh hidden")
	assert_null(controller.get_fog_image(), "no texture generated while hidden")
	# Turning fog on shows it; turning it off again hides it.
	world.fog_enabled = true
	controller.update_now()
	assert_true(controller.is_active())
	assert_true(controller.is_enabled())
	assert_true(overlay.visible)
	assert_not_null(controller.get_fog_image())
	world.fog_enabled = false
	controller.update_now()
	assert_false(controller.is_enabled(), "overlay hides again when fog disabled")
	assert_false(overlay.visible)
	# Auto-process flag / refresh interval clamping and frame stepping.
	assert_false(controller.is_auto_processing(), "disabled in helper")
	controller.set_refresh_interval(0.25)
	assert_almost_eq(controller.get_refresh_interval(), 0.25)
	controller.set_refresh_interval(-5.0)
	assert_almost_eq(controller.get_refresh_interval(), FogOfWarController.MIN_REFRESH_INTERVAL)
	controller.set_refresh_interval(NAN)
	assert_almost_eq(controller.get_refresh_interval(), FogOfWarController.DEFAULT_REFRESH_INTERVAL)
	controller.set_refresh_interval(0.2)
	world.fog_enabled = true
	var refresh_before: int = controller.get_refresh_count()
	controller._process(1.0)
	assert_eq(controller.get_refresh_count(), refresh_before, "auto-process off ignores _process")
	controller.set_auto_process(true)
	assert_true(controller.is_auto_processing())
	controller._process(0.1)
	assert_eq(controller.get_refresh_count(), refresh_before, "before interval no refresh")
	controller._process(0.15)
	assert_eq(controller.get_refresh_count(), refresh_before + 1, "interval reached -> refresh")
	controller.set_auto_process(false)
	controller._process(1.0)
	assert_eq(controller.get_refresh_count(), refresh_before + 1, "paused again -> no refresh")


func test_is_entity_hidden_by_fog_and_culling_filter_hide_restore() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	var map := StubMap.new()
	add_root_node(map)
	world.reveal(1, Vector3(2.0, 0.0, 2.0), 4.0)
	var controller: FogOfWarController = _make_controller(world, map)
	var own: StubEntity = _add_entity(world, 101, 1, Vector3(1.0, 0.0, 1.0))
	var visible_enemy: StubEntity = _add_entity(world, 102, 2, Vector3(2.0, 0.0, 2.0), &"building")
	var hidden_enemy: StubEntity = _add_entity(world, 103, 2, Vector3(18.0, 0.0, 18.0))
	assert_false(controller.is_entity_hidden_by_fog(own), "own entity never hidden")
	assert_false(controller.is_entity_hidden_by_fog(visible_enemy), "enemy in vision visible")
	assert_true(controller.is_entity_hidden_by_fog(hidden_enemy), "enemy outside vision hidden")
	world.fog_enabled = false
	assert_false(controller.is_entity_hidden_by_fog(hidden_enemy), "fog off -> nothing hidden")
	world.fog_enabled = true
	# Culling controller with fog filters: hidden entity is culled, restored later.
	var camera := Camera3D.new()
	add_root_node(camera)
	camera.fov = 60.0
	camera.near = 0.2
	camera.far = 300.0
	camera.position = Vector3(10.0, 60.0, 10.0)
	camera.look_at(Vector3(10.0, 0.0, 10.0), Vector3.FORWARD)
	camera.current = true
	var culler := VisibilityCullingController.new()
	add_root_node(culler)
	culler.set_auto_process(false)
	culler.configure(camera, world, null)
	culler.set_visibility_filter(
		func(entity: Node3D) -> bool: return not controller.is_entity_hidden_by_fog(entity),
		func(position: Vector3) -> bool: return world.is_position_visible_to(1, position)
	)
	culler.update_now()
	assert_false(culler.is_entity_culled(own.entity_id), "own entity visible")
	assert_false(culler.is_entity_culled(visible_enemy.entity_id), "visible enemy stays rendered")
	assert_true(culler.is_entity_culled(hidden_enemy.entity_id), "fog-hidden enemy culled")
	assert_false(hidden_enemy.visual_root.visible, "hidden enemy visuals toggled off")
	assert_false(culler.is_position_visible(Vector3(18.0, 0.0, 18.0)), "position filter rejects hidden ground")
	assert_true(culler.is_position_visible(Vector3(2.0, 0.0, 2.0)), "position filter accepts lit ground")
	# Revealing the enemy's area restores its visuals on the next pass.
	world.reveal(1, Vector3(18.0, 0.0, 18.0), 4.0)
	culler.update_now()
	assert_false(culler.is_entity_culled(hidden_enemy.entity_id), "restored once visible")
	assert_true(hidden_enemy.visual_root.visible, "visuals restored")
	# Clearing the filter restores default frustum-only behavior.
	culler.set_visibility_filter()
	culler.update_now()
	assert_false(culler.is_entity_culled(hidden_enemy.entity_id))
	assert_true(culler.is_position_visible(Vector3(18.0, 0.0, 18.0)), "no position filter -> default")
	assert_false(culler.get_entity_filter().is_valid())
	assert_false(culler.get_position_filter().is_valid())


func test_minimap_draws_fog_and_filters_blips_duck_typed() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	world.reveal(1, Vector3(5.0, 0.0, 5.0), 3.0)
	world.explored_positions.append(Vector3(10.0, 0.0, 10.0))
	var own_unit: StubEntity = _add_entity(world, 1, 1, Vector3(2.0, 0.0, 2.0))
	var visible_enemy: StubEntity = _add_entity(world, 2, 2, Vector3(5.0, 0.0, 5.0))
	var hidden_enemy: StubEntity = _add_entity(world, 3, 2, Vector3(18.0, 0.0, 18.0))
	var visible_stone: StubEntity = _add_entity(world, 4, 0, Vector3(5.0, 0.0, 5.0), &"resource_node")
	visible_stone.resource_kind = &"stone"
	var hidden_wood: StubEntity = _add_entity(world, 5, 0, Vector3(18.0, 0.0, 18.0), &"resource_node")
	hidden_wood.resource_kind = &"wood"
	var explored_gold: StubEntity = _add_entity(world, 6, 0, Vector3(10.0, 0.0, 10.0), &"resource_node")
	explored_gold.resource_kind = &"gold"
	var minimap := SkirmishMinimap.new()
	add_root_node(minimap)
	minimap.size = SkirmishMinimap.PANEL_SIZE
	minimap.configure(world, null, null, _local_controller())
	minimap.refresh()
	assert_true(minimap.has_fog_rendering(), "fog active when world exposes fog API")
	assert_not_null(minimap.get_fog_texture(), "fog texture cached")
	assert_not_null(minimap.get_fog_grid(), "grid cached")
	assert_eq(minimap.get_last_blips().size(), 4, "own + visible enemy + visible stone + explored gold")
	assert_eq(
		minimap.get_blip_counts(),
		{"own_units": 1, "own_buildings": 0, "enemy_units": 1, "enemy_buildings": 0, "resources": 2},
		"hidden enemy and unexplored resource filtered from counts"
	)
	for blip: Dictionary in minimap.get_last_blips():
		var pos: Vector3 = blip.get("world_position") as Vector3
		assert_false(pos.is_equal_approx(Vector3(18.0, 0.0, 18.0)), "nothing at hidden position")
	# Revealing the corner adds the previously hidden enemy and resource.
	var revision_before: int = minimap.get_fog_grid().get_revision()
	world.reveal(1, Vector3(18.0, 0.0, 18.0), 4.0)
	assert_greater(float(minimap.get_fog_grid().get_revision()), float(revision_before), "grid revision moved")
	minimap.refresh()
	assert_eq(minimap.get_last_blips().size(), 5, "corner enemy appears; old enemy dims to explored")
	assert_eq(int(minimap.get_blip_counts().get("enemy_units", 0)), 1)
	assert_eq(int(minimap.get_blip_counts().get("resources", 0)), 3, "all explored/visible resources shown")
	# Fog disabled -> no fog layer, every blip shown regardless of visibility API.
	world.fog_enabled = false
	world.service.configure(PLAYABLE, false, false, 2.0)
	minimap.refresh()
	assert_false(minimap.has_fog_rendering(), "fog layer skipped when fog off")
	assert_eq(minimap.get_last_blips().size(), 6, "all blips visible with fog off")
	# Duck-typed legacy world (no fog API): no crash, no fog layer, blips intact.
	var legacy := LegacyWorld.new()
	add_root_node(legacy)
	var legacy_own: StubEntity = StubEntity.new()
	legacy_own.entity_id = 21
	legacy_own.owner_player_id = 1
	legacy.add_child(legacy_own)
	legacy.selectables = [legacy_own]
	minimap.configure(legacy, null, null, _local_controller())
	minimap.refresh()
	assert_false(minimap.has_fog_rendering())
	assert_null(minimap.get_fog_grid(), "legacy world has no fog grid")
	assert_eq(minimap.get_last_blips().size(), 1, "legacy world blips unchanged")


func _local_controller() -> Object:
	return LocalControllerStub.new()


class LocalControllerStub extends RefCounted:
	func get_local_owner_id() -> int:
		return 1


func _make_selection(world: Node3D) -> SkirmishSelection:
	var selection := SkirmishSelection.new()
	selection.name = "Selection"
	add_root_node(selection)
	selection.set_visibility_context(world, 1)
	return selection


func test_selection_guard_blocks_hidden_and_flushes_on_fog() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	world.reveal(1, Vector3(2.0, 0.0, 2.0), 4.0)
	world.explored_positions.append(Vector3(10.0, 0.0, 10.0))
	var own: StubEntity = _add_entity(world, 101, 1, Vector3(1.0, 0.0, 1.0))
	var visible_enemy: StubEntity = _add_entity(world, 102, 2, Vector3(2.0, 0.0, 2.0))
	var hidden_enemy: StubEntity = _add_entity(world, 103, 2, Vector3(18.0, 0.0, 18.0))
	var visible_stone: StubEntity = _add_entity(world, 104, 0, Vector3(2.0, 0.0, 2.0), &"resource_node")
	var hidden_wood: StubEntity = _add_entity(world, 105, 0, Vector3(18.0, 0.0, 18.0), &"resource_node")
	var explored_gold: StubEntity = _add_entity(world, 106, 0, Vector3(10.0, 0.0, 10.0), &"resource_node")
	var selection: SkirmishSelection = _make_selection(world)
	selection.select_only(hidden_enemy)
	assert_eq(selection.get_count(), 0, "hidden enemy cannot be selected")
	selection.select_only(hidden_wood)
	assert_eq(selection.get_count(), 0, "unexplored neutral cannot be selected")
	selection.select_only(own)
	assert_eq(selection.get_count(), 1, "own entity always selectable")
	selection.select_only(visible_enemy)
	assert_eq(selection.get_primary(), visible_enemy, "visible enemy inspectable")
	selection.select_only(visible_stone)
	assert_eq(selection.get_primary(), visible_stone, "visible neutral selectable")
	selection.select_only(explored_gold)
	assert_eq(selection.get_primary(), explored_gold, "explored neutral stays selectable")
	selection.select_many([own, hidden_enemy, visible_enemy, hidden_wood, visible_stone], false)
	assert_eq(selection.get_count(), 3, "box select drops hidden entries")
	selection.toggle(hidden_enemy)
	assert_eq(selection.get_count(), 3, "toggle cannot add hidden entity")
	# Selected enemy becomes hidden -> pruned and highlight cleared.
	selection.select_only(visible_enemy)
	assert_true(visible_enemy.selected)
	var changed_count: Array[int] = [0]
	selection.selection_changed.connect(func() -> void: changed_count[0] += 1)
	visible_enemy.position = Vector3(18.0, 0.0, 18.0)
	assert_true(selection.flush_hidden(), "flush reports change")
	assert_eq(selection.get_count(), 0, "hidden enemy dropped from selection")
	assert_false(visible_enemy.selected, "highlight cleared")
	assert_false(visible_enemy.indicator.visible)
	assert_greater(float(changed_count[0]), 0.0, "selection_changed emitted")
	# Legacy world without visibility API: no guard, everything selectable.
	var legacy := LegacyWorld.new()
	add_root_node(legacy)
	var legacy_selection: SkirmishSelection = _make_selection(legacy)
	legacy_selection.select_only(hidden_enemy)
	assert_eq(legacy_selection.get_primary(), hidden_enemy, "legacy world unaffected")


func test_input_controller_pick_and_attack_guard_hidden_enemies() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	var camera := Camera3D.new()
	add_root_node(camera)
	camera.fov = 45.0
	camera.position = Vector3(0.0, 12.0, 16.0)
	camera.rotation_degrees = Vector3(-55.0, 0.0, 0.0)
	camera.current = true
	var own: StubEntity = _add_entity(world, 201, 1, Vector3(-8.0, 0.0, 0.0))
	var enemy: StubEntity = _add_entity(world, 202, 2, Vector3(0.0, 0.0, 0.0))
	world.reveal(1, Vector3(-8.0, 0.0, 0.0), 3.0)
	var selection: SkirmishSelection = _make_selection(world)
	var controller := SkirmishInputController.new()
	add_root_node(controller)
	controller.configure(world, camera, null, null, selection, null, 1)
	var feedback_log: Array[Dictionary] = []
	controller.feedback.connect(func(message: String, is_error: bool) -> void:
		feedback_log.append({"message": message, "is_error": is_error})
	)
	var enemy_screen: Vector2 = controller.get_entity_screen_point(enemy)
	assert_true(enemy_screen.x > 0.0 and enemy_screen.y > 0.0, "enemy projects on screen")
	assert_null(controller.pick_entity(enemy_screen), "hidden enemy cannot be hovered/picked")
	controller.handle_select(enemy_screen)
	assert_eq(selection.get_count(), 0, "hidden enemy cannot be clicked into selection")
	selection.select_only(own)
	controller.handle_command(enemy_screen)
	assert_eq(world.attack_calls.size(), 0, "right-click on hidden enemy issues no attack")
	controller._request_attack([201], enemy)
	assert_eq(world.attack_calls.size(), 0, "attack request guard rejects hidden target")
	assert_true(not feedback_log.is_empty(), "guard emits feedback")
	assert_eq(str(feedback_log[-1].get("message", "")), "Target is hidden by fog of war.")
	assert_true(bool(feedback_log[-1].get("is_error", false)))
	# Reveal the enemy -> pickable, selectable and attackable.
	world.reveal(1, Vector3(0.0, 0.0, 0.0), 4.0)
	assert_eq(controller.pick_entity(enemy_screen), enemy, "visible enemy pickable")
	controller.handle_select(enemy_screen)
	assert_eq(selection.get_primary(), enemy, "visible enemy selectable")
	selection.select_only(own)
	controller._request_attack([201], enemy)
	assert_eq(world.attack_calls.size(), 1, "visible target passes to world.request_attack")
	assert_eq(int(world.attack_calls[0].get("target_id", 0)), 202)
	# Box select never picks hidden enemies (own units only + guard).
	var rect := Rect2(Vector2(-2000.0, -2000.0), Vector2(4000.0, 4000.0))
	var boxed: Array = controller._collect_units_in_screen_rect(rect)
	assert_true(boxed.has(own), "own unit box-selectable")


func _building_definition() -> BuildingDefinition:
	var definition := BuildingDefinition.new()
	definition.building_id = &"building.barracks"
	definition.model_key = &"building.barracks"
	definition.footprint = Vector2(3.0, 3.0)
	definition.max_health = 800.0
	return definition


func _scenery_mesh(node_name: String, local_position: Vector3, size: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.position = local_position
	return mesh_instance


func _make_scenery_map() -> StubMap:
	var map := StubMap.new()
	add_root_node(map)
	var dressing := Node3D.new()
	dressing.name = "Dressing"
	map.add_child(dressing)
	var broadleaf := Node3D.new()
	broadleaf.name = "Broadleaf_01"
	broadleaf.position = Vector3(15.0, 0.0, 15.0)
	dressing.add_child(broadleaf)
	broadleaf.add_child(_scenery_mesh("Canopy", Vector3(0.0, 2.0, 0.0), Vector3(2.0, 3.0, 2.0)))
	# MultiMesh: one visible-cell, one mid-map (becomes explored), one far corner
	# instance that stays unexplored while the mid-map disc is scouted.
	var mm_instance := MultiMeshInstance3D.new()
	mm_instance.name = "GrassMultiMesh"
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = 3
	multimesh.set_instance_transform(0, Transform3D(Basis.IDENTITY, Vector3(2.0, 0.0, 2.0)))
	multimesh.set_instance_transform(1, Transform3D(Basis.IDENTITY, Vector3(15.0, 0.0, 15.0)))
	multimesh.set_instance_transform(2, Transform3D(Basis.IDENTITY, Vector3(18.0, 0.0, 18.0)))
	mm_instance.multimesh = multimesh
	dressing.add_child(mm_instance)
	# NavigationRegion3D: TerrainBody must never hide; Pine_01 is scenery.
	var nav := NavigationRegion3D.new()
	nav.name = "NavigationRegion3D"
	map.add_child(nav)
	var terrain_body := StaticBody3D.new()
	terrain_body.name = "TerrainBody"
	nav.add_child(terrain_body)
	terrain_body.add_child(_scenery_mesh("TerrainMesh", Vector3.ZERO, Vector3(20.0, 0.1, 20.0)))
	var pine := StaticBody3D.new()
	pine.name = "Pine_01"
	pine.position = Vector3(16.0, 0.0, 16.0)
	nav.add_child(pine)
	pine.add_child(_scenery_mesh("Trunk", Vector3(0.0, 1.0, 0.0), Vector3(0.4, 2.0, 0.4)))
	# WaterPolish: flat water surface stays, prop cluster hides.
	var water := Node3D.new()
	water.name = "WaterPolish"
	map.add_child(water)
	var lake_water := _scenery_mesh("LakeWater", Vector3.ZERO, Vector3(18.0, 0.01, 18.0))
	water.add_child(lake_water)
	var lake_rocks := _scenery_mesh("LakeRocks", Vector3(15.0, 0.0, 15.0), Vector3(1.0, 1.0, 1.0))
	water.add_child(lake_rocks)
	var backdrop := _scenery_mesh("Backdrop", Vector3.ZERO, Vector3(60.0, 10.0, 60.0))
	map.add_child(backdrop)
	return map


func test_presenter_ghosts_last_seen_building_and_destroyed_unseen() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	var map := StubMap.new()
	add_root_node(map)
	world.reveal(1, Vector3(3.0, 0.0, 3.0), 4.0)
	var definition: BuildingDefinition = _building_definition()
	var building: StubEntity = _add_entity(world, 201, 2, Vector3(3.0, 0.0, 3.0), &"building")
	building.definition = definition
	building.constructed = false
	building.construction_progress = 0.5
	building.max_health = 800.0
	building.health = 400.0
	var presenter := FogVisibilityPresenter.new()
	assert_true(presenter.is_auto_processing(), "auto-process default on")
	add_root_node(presenter)
	presenter.configure(world, map, 1)
	presenter.set_auto_process(false)
	presenter.update_now()
	assert_true(presenter.is_active())
	assert_true(presenter.has_snapshot(201), "visible hostile building captured")
	assert_false(presenter.has_ghost(201), "no ghost while currently visible")
	assert_false(presenter.is_entity_hidden_by_fog(building), "visible building not fog-hidden")
	# Leaving vision turns the live building into a frozen last-seen ghost.
	world.reveal(1, Vector3(18.0, 0.0, 18.0), 1.0)
	presenter.update_now()
	assert_true(presenter.is_entity_hidden_by_fog(building), "out-of-sight building fog-hidden")
	assert_true(presenter.has_ghost(201), "ghost shown while explored-not-visible")
	var ghost: FogBuildingGhost = presenter.get_ghost(201)
	assert_not_null(ghost)
	assert_true(ghost.is_built(), "ghost visual built")
	assert_eq(ghost.owner_player_id, 2, "ghost keeps owner")
	assert_eq(ghost.definition, definition, "ghost keeps definition")
	assert_almost_eq(ghost.get_construction_progress(), 0.5, 0.001, "ghost keeps progress")
	assert_false(ghost.is_constructed(), "ghost keeps under-construction state")
	assert_almost_eq(ghost.get_health(), 400.0, 0.001, "ghost keeps health")
	assert_true(ghost.global_position.is_equal_approx(Vector3(3.0, 0.0, 3.0)), "ghost at last-seen position")
	assert_false(ghost.is_processing(), "ghost does not tick")
	# Live building changes while unseen must not update the frozen ghost.
	building.constructed = true
	building.construction_progress = 1.0
	building.health = 800.0
	building.rotation.y = 0.75
	presenter.update_now()
	assert_almost_eq(ghost.get_construction_progress(), 0.5, 0.001, "ghost frozen progress")
	assert_false(ghost.is_constructed(), "ghost frozen construction state")
	assert_almost_eq(ghost.get_health(), 400.0, 0.001, "ghost frozen health")
	# Re-scouting removes the ghost and refreshes the snapshot from live state.
	world.reveal(1, Vector3(3.0, 0.0, 3.0), 4.0)
	presenter.update_now()
	assert_false(presenter.has_ghost(201), "ghost removed once re-scouted")
	assert_true(presenter.has_snapshot(201), "snapshot refreshed")
	# Hide again -> new ghost shows the updated last-seen state.
	world.reveal(1, Vector3(18.0, 0.0, 18.0), 1.0)
	presenter.update_now()
	var ghost_updated: FogBuildingGhost = presenter.get_ghost(201)
	assert_not_null(ghost_updated, "updated ghost shown")
	assert_true(ghost_updated.is_constructed(), "updated ghost constructed")
	assert_almost_eq(ghost_updated.get_health(), 800.0, 0.001, "updated ghost health")
	assert_almost_eq(ghost_updated.rotation.y, 0.75, 0.001, "updated ghost rotation")
	# Destroyed while unseen: ghost persists until the cell is re-scouted.
	world.selectables.erase(building)
	world.entity_removed.emit(201)
	assert_true(presenter.has_ghost(201), "destroyed-unseen ghost persists")
	assert_true(presenter.is_snapshot_destroyed_unseen(201), "snapshot flagged destroyed unseen")
	presenter.update_now()
	assert_true(presenter.has_ghost(201), "ghost still persists without vision")
	world.reveal(1, Vector3(3.0, 0.0, 3.0), 4.0)
	presenter.update_now()
	assert_false(presenter.has_ghost(201), "ghost cleared on re-scout")
	assert_false(presenter.has_snapshot(201), "destroyed snapshot cleared on re-scout")
	# Destroyed while visible: no ghost is kept.
	var visible_building: StubEntity = _add_entity(world, 202, 2, Vector3(3.0, 0.0, 3.0), &"building")
	visible_building.definition = definition
	visible_building.health = 800.0
	visible_building.max_health = 800.0
	presenter.update_now()
	assert_true(presenter.has_snapshot(202), "second building seen")
	world.selectables.erase(visible_building)
	world.entity_removed.emit(202)
	presenter.update_now()
	assert_false(presenter.has_ghost(202), "witnessed destruction leaves no ghost")
	assert_false(presenter.has_snapshot(202), "witnessed destruction clears snapshot")
	# Fog disabled clears everything and ignores hostile buildings.
	var hidden_building: StubEntity = _add_entity(world, 203, 2, Vector3(18.0, 0.0, 18.0), &"building")
	hidden_building.definition = definition
	presenter.update_now()
	world.fog_enabled = false
	presenter.update_now()
	assert_false(presenter.is_active(), "fog off -> presenter inactive")
	assert_eq(presenter.get_ghost_count(), 0, "fog off removes ghosts")
	assert_eq(presenter.get_seen_count(), 0, "fog off clears snapshots")
	assert_false(presenter.is_entity_hidden_by_fog(hidden_building), "fog off hides nothing")


func test_presenter_ignores_own_and_allied_buildings() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	world.allied_ids = [3]
	var map := StubMap.new()
	add_root_node(map)
	world.reveal(1, Vector3(2.0, 0.0, 2.0), 3.0)
	var definition: BuildingDefinition = _building_definition()
	var own: StubEntity = _add_entity(world, 301, 1, Vector3(18.0, 0.0, 18.0), &"building")
	own.definition = definition
	var ally: StubEntity = _add_entity(world, 302, 3, Vector3(18.0, 0.0, 18.0), &"building")
	ally.definition = definition
	var presenter := FogVisibilityPresenter.new()
	add_root_node(presenter)
	presenter.configure(world, map, 1)
	presenter.set_auto_process(false)
	presenter.update_now()
	assert_eq(presenter.get_ghost_count(), 0, "no ghost for own/allied buildings")
	assert_false(presenter.has_snapshot(301), "own building not snapshotted")
	assert_false(presenter.has_snapshot(302), "allied building not snapshotted")


func test_presenter_hides_static_scenery_and_multimesh_instances() -> void:
	# AoE2-like fog scenery rule: hidden only while UNEXPLORED; once a cell is
	# EXPLORED scenery stays drawn under the translucent veil; VISIBLE is fully lit.
	var world := FogStubWorld.new()
	add_root_node(world)
	var map: StubMap = _make_scenery_map()
	world.reveal(1, Vector3(3.0, 0.0, 3.0), 4.0)
	var presenter := FogVisibilityPresenter.new()
	add_root_node(presenter)
	presenter.configure(world, map, 1)
	presenter.set_auto_process(false)
	presenter.update_now()
	var canopy: MeshInstance3D = map.get_node("Dressing/Broadleaf_01/Canopy") as MeshInstance3D
	var trunk: MeshInstance3D = map.get_node("NavigationRegion3D/Pine_01/Trunk") as MeshInstance3D
	var terrain: MeshInstance3D = map.get_node("NavigationRegion3D/TerrainBody/TerrainMesh") as MeshInstance3D
	var lake_water: MeshInstance3D = map.get_node("WaterPolish/LakeWater") as MeshInstance3D
	var lake_rocks: MeshInstance3D = map.get_node("WaterPolish/LakeRocks") as MeshInstance3D
	var backdrop: MeshInstance3D = map.get_node("Backdrop") as MeshInstance3D
	var mm: MultiMeshInstance3D = map.get_node("Dressing/GrassMultiMesh") as MultiMeshInstance3D
	assert_true(terrain.visible, "terrain mesh never hidden")
	assert_true(lake_water.visible, "merged lake surface never hidden")
	assert_true(backdrop.visible, "backdrop untouched")
	# Unexplored cells: scenery hidden behind the pure black shroud.
	assert_false(canopy.visible, "unexplored tree hidden")
	assert_false(trunk.visible, "unexplored pine hidden")
	assert_false(lake_rocks.visible, "unexplored water prop cluster hidden")
	assert_greater(float(presenter.get_hidden_scenery_group_count()), 0.0, "unexplored scenery groups hidden")
	assert_eq(presenter.get_shown_scenery_group_count(), presenter.get_scenery_group_count() - presenter.get_hidden_scenery_group_count(), "shown = total - hidden")
	assert_eq(presenter.get_multimesh_track_count(), 1, "decoration multimesh tracked")
	assert_eq(presenter.get_total_multimesh_instance_count(), 3, "three multimesh instances tracked")
	# Headless MultiMesh reads identity transforms, so per-instance anchor
	# partitioning is verified by rendered shots; here bookkeeping must add up.
	assert_eq(
		presenter.get_hidden_multimesh_instance_count() + presenter.get_shown_multimesh_instance_count(),
		presenter.get_total_multimesh_instance_count(),
		"hidden + shown multimesh instances = total"
	)
	assert_true(mm.multimesh != null, "multimesh node kept")
	# Scout the mid-map anchors: they become VISIBLE and draw.
	world.service.begin_update()
	world.service.add_vision_source(1, Vector3(15.0, 0.0, 15.0), 2.2)
	world.service.add_vision_source(1, Vector3(16.0, 0.0, 16.0), 2.2)
	world.service.commit_update()
	presenter.update_now()
	assert_true(canopy.visible, "visible tree restored")
	assert_true(trunk.visible, "visible pine restored")
	assert_true(lake_rocks.visible, "visible water props restored")
	# Drop the mid-map vision: those cells dim to EXPLORED, scenery STAYS drawn
	# under the veil (only the still-unexplored corner instance stays hidden).
	world.reveal(1, Vector3(3.0, 0.0, 3.0), 4.0)
	presenter.update_now()
	assert_eq(world.service.get_state_at(1, Vector3(15.0, 0.0, 15.0)), FogGrid.STATE_EXPLORED, "mid-map cell explored")
	assert_true(canopy.visible, "explored tree stays visible under veil")
	assert_true(trunk.visible, "explored pine stays visible under veil")
	assert_true(lake_rocks.visible, "explored water props stay visible under veil")
	assert_eq(presenter.get_hidden_scenery_group_count(), 0, "no explored scenery hidden")
	assert_eq(presenter.get_shown_scenery_group_count(), presenter.get_scenery_group_count(), "all explored/visible scenery drawn")
	assert_eq(
		presenter.get_hidden_multimesh_instance_count() + presenter.get_shown_multimesh_instance_count(),
		presenter.get_total_multimesh_instance_count(),
		"multimesh bookkeeping stays consistent in explored/visible cells"
	)
	# Reveal the remaining corner: every multimesh instance ends up drawn.
	world.reveal(1, Vector3(18.5, 0.0, 18.5), 2.0)
	presenter.update_now()
	assert_eq(presenter.get_hidden_multimesh_instance_count(), 0, "all multimesh instances drawn once explored")
	assert_eq(presenter.get_shown_multimesh_instance_count(), 3, "every explored/visible instance drawn")
	# Leaving an explored area keeps its scenery drawn (explored state persists).
	world.reveal(1, Vector3(3.0, 0.0, 3.0), 4.0)
	presenter.update_now()
	assert_true(canopy.visible, "tree still drawn after leaving (explored)")
	assert_true(trunk.visible, "pine still drawn after leaving (explored)")
	assert_eq(presenter.get_hidden_multimesh_instance_count(), 0, "no multimesh instance hidden once explored")
	# Fog off restores everything untouched.
	world.fog_enabled = false
	presenter.update_now()
	assert_true(canopy.visible, "fog off keeps tree visible")
	assert_true(trunk.visible, "fog off keeps pine visible")
	assert_true(lake_rocks.visible, "fog off keeps water props visible")
	assert_eq(presenter.get_hidden_scenery_group_count(), 0, "fog off unhides all scenery")
	assert_eq(presenter.get_hidden_multimesh_instance_count(), 0, "fog off restores all multimesh instances")


func test_presenter_never_hides_ocean_and_pond_water_surfaces_but_hides_props() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	var map := StubMap.new()
	add_root_node(map)
	world.reveal(1, Vector3(3.0, 0.0, 3.0), 4.0)
	var water := Node3D.new()
	water.name = "WaterPolish"
	map.add_child(water)
	var surface_names: Array[String] = [
		"LakeWater", "LakeFoam", "RiverWater", "RiverFoam",
		"PondWater", "PondFoam", "OceanWater", "OceanFoam",
	]
	var surfaces: Array[MeshInstance3D] = []
	for surface_name: String in surface_names:
		var surface: MeshInstance3D = _scenery_mesh(surface_name, Vector3(18.0, 0.0, 18.0), Vector3(6.0, 0.01, 6.0))
		water.add_child(surface)
		surfaces.append(surface)
	var prop_names: Array[String] = ["LakeReeds", "LakeLilies", "PondReeds", "PondLilies"]
	var props: Array[MeshInstance3D] = []
	for prop_name: String in prop_names:
		var prop: MeshInstance3D = _scenery_mesh(prop_name, Vector3(18.0, 0.0, 18.0), Vector3(0.6, 1.0, 0.6))
		water.add_child(prop)
		props.append(prop)
	var presenter := FogVisibilityPresenter.new()
	add_root_node(presenter)
	presenter.configure(world, map, 1)
	presenter.set_auto_process(false)
	presenter.update_now()
	for index: int in range(surfaces.size()):
		assert_true(surfaces[index].visible, "%s stays visible in unexplored fog" % surface_names[index])
	for index: int in range(props.size()):
		assert_false(props[index].visible, "%s is hidden in unexplored fog" % prop_names[index])
	assert_eq(presenter.get_scenery_group_count(), props.size(), "only water props are tracked as fog scenery")
	# Fog disabled restores the tracked props; surfaces stay untouched.
	world.fog_enabled = false
	presenter.update_now()
	for index: int in range(props.size()):
		assert_true(props[index].visible, "%s restored with fog off" % prop_names[index])
	for index: int in range(surfaces.size()):
		assert_true(surfaces[index].visible, "%s untouched with fog off" % surface_names[index])


func test_presenter_entity_fog_rules_explored_static_resources_vs_enemies_and_animals() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	var map := StubMap.new()
	add_root_node(map)
	# (2,2) VISIBLE, (10,10) EXPLORED (scouted then left), (18,18) UNEXPLORED.
	world.reveal(1, Vector3(10.0, 0.0, 10.0), 2.5)
	world.reveal(1, Vector3(2.0, 0.0, 2.0), 4.0)
	var presenter := FogVisibilityPresenter.new()
	add_root_node(presenter)
	presenter.configure(world, map, 1)
	presenter.set_auto_process(false)
	presenter.update_now()
	var controller: FogOfWarController = _make_controller(world, map)
	var own: StubEntity = _add_entity(world, 401, 1, Vector3(18.0, 0.0, 18.0))
	var explored_enemy: StubEntity = _add_entity(world, 402, 2, Vector3(10.0, 0.0, 10.0))
	var unexplored_enemy: StubEntity = _add_entity(world, 403, 2, Vector3(18.0, 0.0, 18.0))
	var visible_enemy: StubEntity = _add_entity(world, 404, 2, Vector3(2.0, 0.0, 2.0))
	var visible_gold: StubEntity = _add_entity(world, 405, 0, Vector3(2.0, 0.0, 2.0), &"resource_node")
	visible_gold.resource_kind = &"gold"
	var explored_stone: StubEntity = _add_entity(world, 406, 0, Vector3(10.0, 0.0, 10.0), &"resource_node")
	explored_stone.resource_kind = &"stone"
	var unexplored_tree: StubEntity = _add_entity(world, 407, 0, Vector3(18.0, 0.0, 18.0), &"resource_node")
	unexplored_tree.resource_kind = &"tree"
	var explored_sheep: StubEntity = _add_entity(world, 408, 0, Vector3(10.0, 0.0, 10.0), &"resource_node")
	explored_sheep.resource_kind = &"sheep"
	explored_sheep.live_animal = true
	var visible_sheep: StubEntity = _add_entity(world, 409, 0, Vector3(2.0, 0.0, 2.0), &"resource_node")
	visible_sheep.resource_kind = &"sheep"
	visible_sheep.live_animal = true
	var explored_carcass: StubEntity = _add_entity(world, 410, 0, Vector3(10.0, 0.0, 10.0), &"resource_node")
	explored_carcass.resource_kind = &"deer"
	explored_carcass.live_animal = false
	assert_eq(world.service.get_state_at(1, Vector3(10.0, 0.0, 10.0)), FogGrid.STATE_EXPLORED, "precondition: mid cell explored")
	assert_eq(world.service.get_state_at(1, Vector3(18.0, 0.0, 18.0)), FogGrid.STATE_UNEXPLORED, "precondition: corner cell unexplored")
	assert_false(presenter.is_entity_hidden_by_fog(own), "own entity never hidden even in unexplored fog")
	assert_false(presenter.is_entity_hidden_by_fog(visible_enemy), "visible enemy shown")
	assert_true(presenter.is_entity_hidden_by_fog(explored_enemy), "enemy in explored fog hidden (not visible)")
	assert_true(presenter.is_entity_hidden_by_fog(unexplored_enemy), "enemy in unexplored fog hidden")
	assert_false(presenter.is_entity_hidden_by_fog(visible_gold), "visible static resource shown")
	assert_false(presenter.is_entity_hidden_by_fog(explored_stone), "explored static resource stays visible")
	assert_false(presenter.is_entity_hidden_by_fog(explored_carcass), "explored carcass counts as static resource")
	assert_true(presenter.is_entity_hidden_by_fog(unexplored_tree), "unexplored static resource hidden")
	assert_true(presenter.is_entity_hidden_by_fog(explored_sheep), "live animal in explored fog hidden")
	assert_false(presenter.is_entity_hidden_by_fog(visible_sheep), "live animal in vision shown")
	assert_false(controller.is_entity_hidden_by_fog(explored_stone), "controller rule: explored static resource visible")
	assert_true(controller.is_entity_hidden_by_fog(explored_enemy), "controller rule: enemy hidden in explored")
	assert_true(controller.is_entity_hidden_by_fog(explored_sheep), "controller rule: live animal hidden in explored")
	assert_true(FogVisibilityPresenter.is_entity_hidden_by_fog_rule(world, 1, explored_enemy), "static rule matches explored enemy")
	assert_false(FogVisibilityPresenter.is_entity_hidden_by_fog_rule(world, 1, explored_stone), "static rule matches explored static resource")
	assert_true(FogVisibilityPresenter.is_neutral_static_resource(explored_stone), "stone is a neutral static resource")
	assert_false(FogVisibilityPresenter.is_neutral_static_resource(explored_sheep), "live animal is not a static resource")
	assert_true(FogVisibilityPresenter.is_live_animal_entity(explored_sheep), "live animal detected")
	# Fog off: nothing is hidden regardless of cell state.
	world.fog_enabled = false
	presenter.update_now()
	assert_false(presenter.is_entity_hidden_by_fog(explored_enemy), "fog off shows hidden enemy")
	assert_false(presenter.is_entity_hidden_by_fog(unexplored_tree), "fog off shows unexplored tree")
	assert_false(presenter.is_entity_hidden_by_fog(explored_sheep), "fog off shows animal")
	assert_false(controller.is_entity_hidden_by_fog(explored_enemy), "fog off controller hides nothing")


func _overhead_camera(focus: Vector3) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.near = 0.2
	camera.far = 300.0
	add_root_node(camera)
	camera.position = focus + Vector3(0.0, 80.0, 0.5)
	camera.look_at(focus, Vector3.FORWARD)
	camera.current = true
	return camera


func test_culler_keeps_explored_static_resources_and_hides_explored_enemies_and_animals() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	world.reveal(1, Vector3(10.0, 0.0, 10.0), 2.5)
	world.reveal(1, Vector3(2.0, 0.0, 2.0), 4.0)
	var controller: FogOfWarController = _make_controller(world, StubMap.new())
	var camera: Camera3D = _overhead_camera(Vector3(10.0, 0.0, 10.0))
	var culler := VisibilityCullingController.new()
	add_root_node(culler)
	culler.set_auto_process(false)
	culler.configure(camera, world, null)
	culler.set_visibility_filter(
		func(entity: Node3D) -> bool: return not controller.is_entity_hidden_by_fog(entity),
		func(position: Vector3) -> bool: return world.is_position_visible_to(1, position)
	)
	var explored_stone: StubEntity = _add_entity(world, 501, 0, Vector3(10.0, 0.0, 10.0), &"resource_node")
	explored_stone.resource_kind = &"stone"
	var explored_enemy: StubEntity = _add_entity(world, 502, 2, Vector3(10.5, 0.0, 10.0))
	var explored_sheep: StubEntity = _add_entity(world, 503, 0, Vector3(9.5, 0.0, 10.0), &"resource_node")
	explored_sheep.resource_kind = &"sheep"
	explored_sheep.live_animal = true
	var unexplored_tree: StubEntity = _add_entity(world, 504, 0, Vector3(18.0, 0.0, 18.0), &"resource_node")
	unexplored_tree.resource_kind = &"tree"
	var visible_gold: StubEntity = _add_entity(world, 505, 0, Vector3(2.0, 0.0, 2.0), &"resource_node")
	visible_gold.resource_kind = &"gold"
	culler.update_now()
	assert_false(culler.is_entity_culled(explored_stone.entity_id), "explored static resource not fog-culled")
	assert_true(explored_stone.visual_root.visible, "explored static resource visuals drawn")
	assert_true(culler.is_entity_culled(explored_enemy.entity_id), "explored enemy unit fog-culled")
	assert_false(explored_enemy.visual_root.visible, "explored enemy visuals hidden")
	assert_true(culler.is_entity_culled(explored_sheep.entity_id), "explored live animal fog-culled")
	assert_false(explored_sheep.visual_root.visible, "explored live animal visuals hidden")
	assert_true(culler.is_entity_culled(unexplored_tree.entity_id), "unexplored static resource fog-culled")
	assert_false(unexplored_tree.visual_root.visible, "unexplored resource visuals hidden")
	assert_false(culler.is_entity_culled(visible_gold.entity_id), "visible static resource drawn")
	assert_false(culler.is_position_visible(explored_stone.global_position), "position filter stays visible-only for VFX safety")
	# Re-scouting restores the hidden enemy/animal.
	world.reveal(1, Vector3(10.0, 0.0, 10.0), 2.5)
	culler.update_now()
	assert_false(culler.is_entity_culled(explored_enemy.entity_id), "re-scouted enemy restored")
	assert_false(culler.is_entity_culled(explored_sheep.entity_id), "re-scouted animal restored")
	assert_true(explored_enemy.visual_root.visible, "re-scouted enemy visuals on")


func test_input_unexplored_ground_right_click_moves_even_with_hidden_entities_under_cursor() -> void:
	var world := FogStubWorld.new()
	add_root_node(world)
	var camera := Camera3D.new()
	add_root_node(camera)
	camera.fov = 45.0
	camera.position = Vector3(0.0, 12.0, 16.0)
	camera.rotation_degrees = Vector3(-55.0, 0.0, 0.0)
	camera.current = true
	var worker: StubEntity = _add_entity(world, 601, 1, Vector3(-8.0, 0.0, 0.0))
	# Hidden neutral static resource + hidden enemy sit on the unexplored target.
	var hidden_stone: StubEntity = _add_entity(world, 602, 0, Vector3(0.0, 0.0, 0.0), &"resource_node")
	hidden_stone.resource_kind = &"stone"
	var hidden_enemy: StubEntity = _add_entity(world, 603, 2, Vector3(0.2, 0.0, 0.0))
	world.reveal(1, Vector3(-8.0, 0.0, 0.0), 3.0)
	var selection: SkirmishSelection = _make_selection(world)
	var controller := SkirmishInputController.new()
	add_root_node(controller)
	controller.configure(world, camera, null, null, selection, null, 1)
	var feedback_log: Array[Dictionary] = []
	controller.feedback.connect(func(message: String, is_error: bool) -> void:
		feedback_log.append({"message": message, "is_error": is_error})
	)
	selection.select_only(worker)
	var origin_screen: Vector2 = camera.unproject_position(Vector3(0.0, 0.0, 0.0))
	assert_null(controller.pick_entity(origin_screen), "hidden resource/enemy under cursor not pickable")
	controller.handle_command(origin_screen)
	assert_eq(world.move_calls.size(), 1, "unexplored ground right-click issues a move order")
	assert_eq(world.attack_calls.size(), 0, "no attack order for hidden enemy")
	var destination: Vector3 = world.move_calls[0].get("destination", Vector3.INF) as Vector3
	assert_true(destination.distance_to(Vector3(0.0, 0.0, 0.0)) < 0.25, "move destination is the clicked ground point")
	for entry: Dictionary in feedback_log:
		assert_false(str(entry.get("message", "")).contains("hidden by fog of war"), "no fog rejection for unexplored ground move")
	# Explored-not-visible: static resource stays targetable, hidden enemy is ignored
	# so right-clicking its ground spot still issues a move order.
	var explored_enemy: StubEntity = _add_entity(world, 604, 2, Vector3(4.0, 0.0, 0.0))
	world.reveal(1, Vector3(4.0, 0.0, 0.0), 2.0)
	world.reveal(1, Vector3(0.0, 0.0, 0.0), 2.0)
	world.reveal(1, Vector3(-8.0, 0.0, 0.0), 3.0)
	assert_eq(world.service.get_state_at(1, Vector3(4.0, 0.0, 0.0)), FogGrid.STATE_EXPLORED, "enemy cell explored")
	assert_eq(world.service.get_state_at(1, Vector3(0.0, 0.0, 0.0)), FogGrid.STATE_EXPLORED, "resource cell explored")
	var enemy_screen: Vector2 = camera.unproject_position(Vector3(4.0, 0.0, 0.0))
	assert_null(controller.pick_entity(enemy_screen), "explored-fog enemy not pickable")
	world.move_calls.clear()
	feedback_log.clear()
	controller.handle_command(enemy_screen)
	assert_eq(world.move_calls.size(), 1, "right-click over explored-fog enemy falls through to ground move")
	assert_true((world.move_calls[0].get("destination", Vector3.INF) as Vector3).distance_to(Vector3(4.0, 0.0, 0.0)) < 0.25, "moved toward clicked ground under hidden enemy")
	for entry: Dictionary in feedback_log:
		assert_false(str(entry.get("message", "")).contains("hidden by fog of war"), "no fog rejection for explored ground move")
	assert_eq(controller.pick_entity(origin_screen), hidden_stone, "explored static resource remains hoverable/inspectable")
