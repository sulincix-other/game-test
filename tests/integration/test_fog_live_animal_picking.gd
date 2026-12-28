extends "res://tests/framework/test_case.gd"
## Fog-of-war input semantics ("AoE2 fog"): explored-but-invisible live animals
## (sheep/deer/boar) are NOT pickable, selectable, hover targets or gatherable/
## carry-able by right-click; explored neutral STATIC resources (tree/stone/
## gold/berry/wood/fish) stay clickable/gatherable; hidden enemies stay hidden;
## right-clicking an explored hidden animal falls through to a ground move.
## When a cell becomes VISIBLE again the same animals/enemies are pickable.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const FOG_ON: Dictionary = {
	"fog_of_war_enabled": true,
	"fog_start_explored": false,
	"auto_attack_enabled": false,
	"heroes_enabled": false,
}
const R := preload("res://scripts/presentation/skirmish/skirmish_cursor_rules.gd")

var _last_map: TestValleyMap = null


class PickingFixture:
	extends RefCounted
	var world: SkirmishWorld = null
	var arena: Vector3 = Vector3.INF
	var selection: SkirmishSelection = null
	var controller: SkirmishInputController = null
	var cursor: SkirmishCursorController = null
	var camera: Camera3D = null
	var worker: SkirmishUnitEntity = null
	var feed: Array = []
	var animals: Dictionary = {}
	var statics: Dictionary = {}
	var enemy: SkirmishUnitEntity = null



func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	_last_map = map
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "FogLiveAnimalPickingWorld"
	add_root_node(world)
	world.configure(map, {}, FOG_ON)
	world.set_ai_enabled(false)
	world.set_physics_process(false)
	world.start_match()
	return world


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _advance(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		world.advance(minf(STEP, remaining))
		remaining -= STEP


func _reveal_manual(world: SkirmishWorld, point: Vector3, radius: float) -> void:
	var service: VisibilityService = world.get_visibility_service()
	service.begin_update()
	service.add_vision_source(PLAYER, point, radius)
	service.commit_update()


func _find_remote_arena(world: SkirmishWorld, half: float = 7.0) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var best := Vector3.INF
	var best_distance: float = -1.0
	var z: float = bounds.position.y + half + 1.0
	while z <= bounds.end.y - half - 1.0:
		var x: float = bounds.position.x + half + 1.0
		while x <= bounds.end.x - half - 1.0:
			if _arena_is_clear(world, x, z, half):
				var min_distance: float = _nearest_own_distance(world, Vector3(x, 0.0, z))
				if min_distance > best_distance:
					best_distance = min_distance
					best = Vector3(x, world._ground_height_at(x, z), z)
			x += 1.0
		z += 1.0
	if best_distance < 20.0:
		return Vector3.INF
	return best


func _nearest_own_distance(world: SkirmishWorld, point: Vector3) -> float:
	var nearest: float = INF
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_alive():
			nearest = minf(nearest, _planar(unit.global_position, point))
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.is_alive():
			nearest = minf(nearest, _planar(building.global_position, point))
	return nearest


func _arena_is_clear(world: SkirmishWorld, cx: float, cz: float, half: float) -> bool:
	var dx: float = -half
	while dx <= half:
		var dz: float = -half
		while dz <= half:
			if world.is_position_blocked_for_unit(cx + dx, cz + dz, 0.5, &"land"):
				return false
			dz += 1.0
		dx += 1.0
	for player_id: int in [PLAYER, ENEMY]:
		for building: BuildingEntity in world.get_buildings(player_id):
			if _planar(building.global_position, Vector3(cx, 0.0, cz)) < half + 7.0:
				return false
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if unit.is_alive() and _planar(unit.global_position, Vector3(cx, 0.0, cz)) < half + 2.0:
				return false
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_alive() and _planar(node.global_position, Vector3(cx, 0.0, cz)) < half + 2.0:
			return false
	return true


func _make_camera(focus: Vector3) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.near = 0.2
	camera.far = 400.0
	add_root_node(camera)
	camera.position = focus + Vector3(0.0, 34.0, 0.5)
	camera.look_at(focus, Vector3.FORWARD)
	camera.current = true
	return camera


func _worker(world: SkirmishWorld) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker() and unit.is_alive():
			return unit
	return null


func _ids(unit: SkirmishUnitEntity) -> Array[int]:
	return [unit.entity_id] as Array[int]


func _screen(camera: Camera3D, entity: Variant) -> Vector2:
	return SkirmishPicking.entity_screen_point(camera, entity)




func _build_fixture() -> PickingFixture:
	var fixture := PickingFixture.new()
	fixture.world = await _create_world()
	fixture.arena = _find_remote_arena(fixture.world)
	assert_true(is_finite(fixture.arena.x), "remote open arena found")
	if not is_finite(fixture.arena.x):
		return fixture
	_reveal_manual(fixture.world, fixture.arena, 13.0)
	_advance(fixture.world, 0.3)
	assert_eq(
		fixture.world.get_fog_state_at(PLAYER, fixture.arena), FogGrid.STATE_EXPLORED,
		"arena is explored and out of sight after manual vision ends"
	)
	var c: Vector3 = fixture.arena
	fixture.animals[&"sheep"] = fixture.world._spawn_resource_node(&"sheep", 110, Vector2(c.x, c.z))
	fixture.animals[&"deer"] = fixture.world._spawn_resource_node(&"deer", 150, Vector2(c.x + 2.6, c.z))
	fixture.animals[&"boar"] = fixture.world._spawn_resource_node(&"boar", 200, Vector2(c.x, c.z + 2.6))
	fixture.statics[&"tree"] = fixture.world._spawn_resource_node(&"tree", 180, Vector2(c.x + 2.6, c.z + 2.6), &"oak")
	fixture.statics[&"stone"] = fixture.world._spawn_resource_node(&"stone", 200, Vector2(c.x - 2.6, c.z))
	fixture.statics[&"gold"] = fixture.world._spawn_resource_node(&"gold", 200, Vector2(c.x, c.z - 2.6))
	fixture.statics[&"berry"] = fixture.world._spawn_resource_node(&"berry", 120, Vector2(c.x - 2.6, c.z + 2.6))
	fixture.statics[&"wood"] = fixture.world._spawn_resource_node(&"wood", 150, Vector2(c.x + 2.6, c.z - 2.6))
	fixture.statics[&"fish"] = fixture.world._spawn_resource_node(&"fish", 300, Vector2(c.x - 2.6, c.z - 2.6))
	fixture.enemy = fixture.world._spawn_unit(ENEMY, &"unit.militia", c + Vector3(-1.0, 0.0, -4.6))
	fixture.camera = _make_camera(fixture.arena)
	fixture.selection = SkirmishSelection.new()
	add_root_node(fixture.selection)
	fixture.controller = SkirmishInputController.new()
	add_root_node(fixture.controller)
	fixture.controller.configure(
		fixture.world, fixture.camera, null, _last_map as Node3D,
		fixture.selection, null, PLAYER
	)
	fixture.controller.feedback.connect(func(message: String, is_error: bool) -> void:
		fixture.feed.append([message, is_error]))
	fixture.cursor = SkirmishCursorController.new()
	add_root_node(fixture.cursor)
	fixture.cursor.configure(fixture.world, fixture.selection, fixture.controller, PLAYER, null, fixture.camera)
	fixture.cursor.set_enabled(true)
	fixture.worker = _worker(fixture.world)
	assert_not_null(fixture.worker, "own worker exists")
	return fixture


func _assert_map_explored_hidden(fixture: PickingFixture) -> void:
	for kind: StringName in fixture.animals.keys():
		var animal: ResourceNodeEntity = fixture.animals[kind] as ResourceNodeEntity
		assert_true(animal.is_live_animal(), "%s is a live animal" % String(kind))
		assert_true(
			fixture.world.is_position_explored_to(PLAYER, animal.global_position),
			"%s cell is explored" % String(kind)
		)
		assert_false(
			fixture.world.is_entity_visible_to(PLAYER, animal),
			"%s is not currently visible" % String(kind)
		)
	for kind: StringName in fixture.statics.keys():
		var node: ResourceNodeEntity = fixture.statics[kind] as ResourceNodeEntity
		assert_false(node.is_live_animal(), "%s is a static resource" % String(kind))
		assert_true(
			fixture.world.is_position_explored_to(PLAYER, node.global_position),
			"%s cell is explored" % String(kind)
		)
		assert_false(
			fixture.world.is_entity_visible_to(PLAYER, node),
			"%s is not currently visible" % String(kind)
		)
	assert_true(fixture.world.is_position_explored_to(PLAYER, fixture.enemy.global_position), "enemy cell explored")
	assert_false(fixture.world.is_entity_visible_to(PLAYER, fixture.enemy), "enemy hidden in explored fog")


func test_fog_classification_keeps_static_resources_and_hides_live_animals() -> void:
	var fixture: PickingFixture = await _build_fixture()
	if fixture.world == null or fixture.worker == null:
		return
	_assert_map_explored_hidden(fixture)
	assert_true(FogVisibilityPresenter.is_live_animal_entity(fixture.animals[&"sheep"]), "sheep classified live animal")
	assert_true(FogVisibilityPresenter.is_live_animal_entity(fixture.animals[&"deer"]), "deer classified live animal")
	assert_true(FogVisibilityPresenter.is_live_animal_entity(fixture.animals[&"boar"]), "boar classified live animal")
	for kind: StringName in fixture.animals.keys():
		var animal: ResourceNodeEntity = fixture.animals[kind] as ResourceNodeEntity
		assert_false(
			FogVisibilityPresenter.is_neutral_static_resource(animal),
			"%s must not count as an explored static resource" % String(kind)
		)
		assert_false(
			SkirmishLivestockInput.is_target_visible(fixture.world, PLAYER, animal),
			"explored hidden %s is not targetable" % String(kind)
		)
	for kind: StringName in fixture.statics.keys():
		var node: ResourceNodeEntity = fixture.statics[kind] as ResourceNodeEntity
		assert_true(
			FogVisibilityPresenter.is_neutral_static_resource(node),
			"%s counts as an explored neutral static resource" % String(kind)
		)
		assert_true(
			SkirmishLivestockInput.is_target_visible(fixture.world, PLAYER, node),
			"explored %s stays clickable" % String(kind)
		)
	assert_true(SkirmishLivestockInput.is_target_visible(fixture.world, PLAYER, fixture.worker), "own unit targetable")
	assert_false(SkirmishLivestockInput.is_target_visible(fixture.world, PLAYER, fixture.enemy), "explored hidden enemy not targetable")
	# VISIBLE cells restore every entity (presenter culling rule agrees).
	_reveal_manual(fixture.world, fixture.arena, 14.0)
	for kind: StringName in fixture.animals.keys():
		var animal: ResourceNodeEntity = fixture.animals[kind] as ResourceNodeEntity
		assert_true(fixture.world.is_entity_visible_to(PLAYER, animal), "%s visible inside vision" % String(kind))
		assert_true(SkirmishLivestockInput.is_target_visible(fixture.world, PLAYER, animal), "visible %s targetable" % String(kind))
	assert_true(SkirmishLivestockInput.is_target_visible(fixture.world, PLAYER, fixture.enemy), "visible enemy targetable")


func test_explored_hidden_animals_are_not_pickable_selectable_or_cursor_targets() -> void:
	var fixture: PickingFixture = await _build_fixture()
	if fixture.world == null or fixture.worker == null:
		return
	_assert_map_explored_hidden(fixture)
	var selection: SkirmishSelection = fixture.selection
	var controller: SkirmishInputController = fixture.controller
	var cursor: SkirmishCursorController = fixture.cursor
	selection.select_only(fixture.worker)
	assert_eq(selection.get_selected(), [fixture.worker], "own worker selected")
	# Explored hidden animals: pick null, selection rejected, no gather/carry cursor.
	for kind: StringName in fixture.animals.keys():
		var animal: ResourceNodeEntity = fixture.animals[kind] as ResourceNodeEntity
		var screen: Vector2 = _screen(fixture.camera, animal)
		assert_null(controller.pick_entity(screen), "explored hidden %s is not pickable" % String(kind))
		selection.select_many([animal], false)
		assert_true(selection.get_selected().is_empty(), "explored hidden %s cannot be selected" % String(kind))
		selection.select_only(fixture.worker)
		cursor.set_mouse_position_override(screen)
		assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "no gather/carry cursor over explored hidden %s" % String(kind))
	# Hidden explorer enemy: not pickable, rejected by selection, default cursor.
	var enemy_screen: Vector2 = _screen(fixture.camera, fixture.enemy)
	assert_null(controller.pick_entity(enemy_screen), "explored hidden enemy is not pickable")
	selection.select_many([fixture.enemy], false)
	assert_true(selection.get_selected().is_empty(), "explored hidden enemy cannot be selected")
	selection.select_only(fixture.worker)
	cursor.set_mouse_position_override(enemy_screen)
	assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "hidden enemy gives default cursor, never sword")
	# Explored neutral STATIC resources stay pickable and selectable.
	for kind: StringName in fixture.statics.keys():
		var node: ResourceNodeEntity = fixture.statics[kind] as ResourceNodeEntity
		var screen: Vector2 = _screen(fixture.camera, node)
		assert_true(controller.pick_entity(screen) == node, "explored %s is pickable" % String(kind))
		selection.select_only(node)
		assert_eq(selection.get_selected(), [node], "explored %s is selectable" % String(kind))
	selection.select_only(fixture.worker)
	var tree: ResourceNodeEntity = fixture.statics[&"tree"] as ResourceNodeEntity
	cursor.set_mouse_position_override(_screen(fixture.camera, tree))
	assert_eq(cursor.update_now(), R.CURSOR_GATHER_WOOD, "explored tree still shows gather_wood cursor")
	# When VISIBLE again, animals/enemy become pickable, selectable and cursored.
	_reveal_manual(fixture.world, fixture.arena, 14.0)
	for kind: StringName in fixture.animals.keys():
		var animal: ResourceNodeEntity = fixture.animals[kind] as ResourceNodeEntity
		assert_true(
			controller.pick_entity(_screen(fixture.camera, animal)) == animal,
			"visible %s is pickable" % String(kind)
		)
	var sheep: ResourceNodeEntity = fixture.animals[&"sheep"] as ResourceNodeEntity
	selection.select_only(sheep)
	assert_eq(selection.get_selected(), [sheep], "visible sheep is selectable")
	selection.select_only(fixture.worker)
	cursor.set_mouse_position_override(_screen(fixture.camera, sheep))
	assert_eq(cursor.update_now(), R.CURSOR_CARRY, "visible sheep shows carry cursor")
	assert_true(controller.pick_entity(enemy_screen) == fixture.enemy, "visible enemy is pickable")
	cursor.set_mouse_position_override(enemy_screen)
	assert_eq(cursor.update_now(), R.CURSOR_ATTACK, "visible enemy shows attack cursor")
	# Leaving vision prunes an animal that was selected while visible.
	selection.select_only(sheep)
	_advance(fixture.world, 0.3)
	assert_eq(
		fixture.world.get_fog_state_at(PLAYER, sheep.global_position), FogGrid.STATE_EXPLORED,
		"arena drops back to explored"
	)
	assert_true(selection.flush_hidden(), "hidden animal pruned from selection")
	assert_true(selection.get_selected().is_empty(), "selection is empty after fog hides the sheep")


func test_right_click_hidden_animal_falls_through_to_ground_move_and_static_gathers() -> void:
	var fixture: PickingFixture = await _build_fixture()
	if fixture.world == null or fixture.worker == null:
		return
	_assert_map_explored_hidden(fixture)
	var selection: SkirmishSelection = fixture.selection
	var controller: SkirmishInputController = fixture.controller
	var worker: SkirmishUnitEntity = fixture.worker
	selection.select_only(worker)
	var sheep: ResourceNodeEntity = fixture.animals[&"sheep"] as ResourceNodeEntity
	var deer: ResourceNodeEntity = fixture.animals[&"deer"] as ResourceNodeEntity
	var sheep_screen: Vector2 = _screen(fixture.camera, sheep)
	# Plain right-click on explored hidden sheep -> ground move, never gather.
	fixture.feed.clear()
	controller.handle_command(sheep_screen)
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_MOVE, "hidden sheep right-click issues ground move")
	assert_true(fixture.feed.has(["Moving.", false]), "move feedback shown")
	assert_false(fixture.feed.has(["Workers sent to gather Sheep.", false]), "no gather feedback for hidden sheep")
	fixture.world.request_stop(PLAYER, _ids(worker))
	# Carry modifier + right-click hidden sheep -> still ground move, never carry.
	fixture.feed.clear()
	Input.action_press("carry_sheep")
	controller.handle_command(sheep_screen)
	Input.action_release("carry_sheep")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_MOVE, "carry modifier does not target hidden sheep")
	assert_false(worker.get_worker_task() == SkirmishUnitEntity.TASK_CARRY, "hidden sheep is never carried")
	assert_false(fixture.feed.has(["Workers sent to carry the sheep.", false]), "no carry feedback for hidden sheep")
	fixture.world.request_stop(PLAYER, _ids(worker))
	# Right-click hidden deer -> ground move; hidden enemy -> ground move, no attack.
	fixture.feed.clear()
	controller.handle_command(_screen(fixture.camera, deer))
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_MOVE, "hidden deer right-click issues ground move")
	fixture.world.request_stop(PLAYER, _ids(worker))
	controller.handle_command(_screen(fixture.camera, fixture.enemy))
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_MOVE, "hidden enemy right-click falls through to ground move")
	fixture.world.request_stop(PLAYER, _ids(worker))
	# Direct gather request on a hidden explored animal is rejected with feedback.
	fixture.feed.clear()
	controller._request_gather(_ids(worker), sheep)
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "hidden animal direct gather rejected")
	assert_true(fixture.feed.has(["Target is hidden by fog of war.", true]), "hidden gather feedback")
	# Explored static resources still route gather orders with real feedback.
	var tree: ResourceNodeEntity = fixture.statics[&"tree"] as ResourceNodeEntity
	fixture.feed.clear()
	controller.handle_command(_screen(fixture.camera, tree))
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_GATHER, "explored tree right-click issues gather")
	assert_true(worker.get_task_target_id() == tree.entity_id, "gather targets the explored tree")
	var saw_tree_feedback: bool = false
	for entry: Variant in fixture.feed:
		var parts: Array = entry as Array
		if not bool(parts[1]) and String(parts[0]).begins_with("Workers sent to gather"):
			saw_tree_feedback = true
	assert_true(saw_tree_feedback, "explored tree gather feedback shown")
	fixture.world.request_stop(PLAYER, _ids(worker))
	var berry: ResourceNodeEntity = fixture.statics[&"berry"] as ResourceNodeEntity
	fixture.feed.clear()
	controller.handle_command(_screen(fixture.camera, berry))
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_GATHER, "explored berry right-click issues gather")
	assert_true(worker.get_task_target_id() == berry.entity_id, "gather targets the explored berry bush")

func test_minimap_hides_explored_hidden_animals_but_keeps_static_resource_blips() -> void:
	var fixture: PickingFixture = await _build_fixture()
	if fixture.world == null or fixture.worker == null:
		return
	_assert_map_explored_hidden(fixture)
	var minimap := SkirmishMinimap.new()
	add_root_node(minimap)
	minimap.configure(fixture.world, null, fixture.selection, fixture.controller)
	minimap.refresh()
	for kind: StringName in fixture.animals.keys():
		var animal: ResourceNodeEntity = fixture.animals[kind] as ResourceNodeEntity
		var found_hidden: bool = false
		for blip: Dictionary in minimap.get_last_blips():
			if (blip.get("world_position", Vector3.ZERO) as Vector3).distance_to(animal.global_position) < 0.01:
				found_hidden = true
		assert_false(found_hidden, "explored hidden %s has no minimap blip" % String(kind))
	for kind: StringName in fixture.statics.keys():
		var node: ResourceNodeEntity = fixture.statics[kind] as ResourceNodeEntity
		var found_static: bool = false
		for blip: Dictionary in minimap.get_last_blips():
			if (blip.get("world_position", Vector3.ZERO) as Vector3).distance_to(node.global_position) < 0.01:
				found_static = true
		assert_true(found_static, "explored static %s keeps minimap blip" % String(kind))
	_reveal_manual(fixture.world, fixture.arena, 14.0)
	minimap.refresh()
	for kind: StringName in fixture.animals.keys():
		var animal: ResourceNodeEntity = fixture.animals[kind] as ResourceNodeEntity
		var found_visible: bool = false
		for blip: Dictionary in minimap.get_last_blips():
			if (blip.get("world_position", Vector3.ZERO) as Vector3).distance_to(animal.global_position) < 0.01:
				found_visible = true
		assert_true(found_visible, "visible %s appears on minimap" % String(kind))
