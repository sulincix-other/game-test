extends "res://tests/framework/test_case.gd"
## Headless tests for fog-of-war presentation: overlaid terrain mesh + texture,
## culling filters, minimap fog blips, selection and input guards.

const PLAYABLE: Rect2 = Rect2(0.0, 0.0, 20.0, 20.0)


class StubMap extends Node3D:
	func get_playable_bounds() -> Rect2:
		return PLAYABLE

	func get_ground_height(world_position: Vector3) -> float:
		return world_position.x * 0.1 + world_position.z * 0.05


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

	func is_entity_visible_to(player_id: int, entity_or_id: Variant) -> bool:
		if not fog_enabled:
			return true
		if entity_or_id is Node3D:
			var node: Node3D = entity_or_id as Node3D
			var owner_raw: Variant = node.get("owner_player_id")
			var owner_id: int = int(owner_raw) if owner_raw != null else 0
			return service.is_entity_visible(player_id, owner_id, node.global_position)
		return service.is_position_visible(player_id, Vector3(0.0, 0.0, 0.0))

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

	func request_attack(player_id: int, unit_ids: Array[int], target_id: int) -> bool:
		attack_calls.append({"player_id": player_id, "unit_ids": unit_ids, "target_id": target_id})
		return true

	func request_move(player_id: int, unit_ids: Array[int], destination: Vector3) -> bool:
		move_calls.append({"player_id": player_id, "unit_ids": unit_ids, "destination": destination})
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
	var selectable: bool = true
	var visual_root: Node3D = null
	var indicator: Node3D = null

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

	func get_display_name() -> String:
		return "Stub"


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
		var expected_y: float = map.get_ground_height(Vector3(vertex.x, 0.0, vertex.z)) + FogOfWarController.OVERLAY_HEIGHT_OFFSET
		assert_almost_eq(vertex.y, expected_y, 0.001, "vertex follows terrain + offset")
		assert_almost_eq(normals[probe].y, 1.0, 0.001, "up-facing normal")
		assert_almost_eq(normals[probe].x, 0.0, 0.001)
		assert_almost_eq(normals[probe].z, 0.0, 0.001)
		assert_true(uvs[probe].x >= 0.0 and uvs[probe].x <= 1.0 and uvs[probe].y >= 0.0 and uvs[probe].y <= 1.0, "uv normalized")
	assert_true(expected_bounds.has_point(Vector2(vertices[0].x, vertices[0].z)), "first vertex inside overlay bounds")
	assert_true(overlay.material_override is ShaderMaterial, "shader material applied")
	var material: ShaderMaterial = overlay.material_override as ShaderMaterial
	assert_not_null(material.shader, "overlay shader loaded")
	assert_eq(material.render_priority, 1, "drawn above ground")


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
