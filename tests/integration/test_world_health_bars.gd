extends "res://tests/framework/test_case.gd"
## Headless integration tests for the presentation-only world health bar layer
## in the real SkirmishMatch scene: construction/completion/damage/upgrade
## building bars, soldier combat/selection/linger bars, fog filtering, hero
## mode camera + own-hero hiding, pause/match-over hiding, bar cap determinism
## and projection above the entities on screen.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


func before_each() -> void:
	EventBus.reset()
	MatchSetupState.reset()


func after_each() -> void:
	EventBus.reset()
	MatchSetupState.reset()


func _spawn_match(options: Dictionary = {}) -> SkirmishMatch:
	var merged: Dictionary = {
		"auto_attack_enabled": false,
		"fog_of_war_enabled": false,
		"fog_start_explored": false,
		"heroes_enabled": true,
	}
	merged.merge(options, true)
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 4242, &"duel", merged)
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	world.call("set_ai_enabled", false)
	world.set_physics_process(false)
	await wait_physics_frames(4)
	var layer: WorldHealthBarLayer = match_scene.get_world_health_bar_layer()
	assert_not_null(layer, "match creates the world health bar layer")
	if layer != null:
		layer.set_auto_process(false)
	return match_scene


func _step(world: Object, layer: WorldHealthBarLayer, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.00001:
		var slice: float = minf(step, remaining)
		world.call("advance", slice)
		layer.advance(slice)
		remaining -= slice


func _town_center(world: Object, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.call("get_buildings", player_id) as Array:
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _home(world: Object, player_id: int) -> BuildingEntity:
	var buildings: Array = world.call("get_buildings", player_id) as Array
	return buildings[0] as BuildingEntity if not buildings.is_empty() else null


func _focus_camera(match_scene: SkirmishMatch, point: Vector3, distance: float = 32.0) -> void:
	var rig: RtsCameraController = match_scene.get_camera_rig()
	rig.edge_pan_enabled = false
	rig.set_focus_immediate(point)
	rig._distance_current = distance
	rig._distance_target = distance
	rig._apply_transform()


func _spawn_unit(world: Object, player_id: int, unit_id: StringName, position: Vector3) -> SkirmishUnitEntity:
	var unit: SkirmishUnitEntity = world.call("_spawn_unit", player_id, unit_id, position) as SkirmishUnitEntity
	assert_not_null(unit, "spawn %s" % String(unit_id))
	return unit


func _spawn_building(
	world: Object,
	player_id: int,
	building_id: StringName,
	position: Vector3,
	constructed: bool
) -> BuildingEntity:
	var building: BuildingEntity = world.call(
		"_spawn_building", player_id, building_id, position, constructed
	) as BuildingEntity
	assert_not_null(building, "spawn %s" % String(building_id))
	return building


func _assert_bar_geometry(layer: WorldHealthBarLayer, entity: Node3D, entity_id: int, label: String) -> void:
	var rect: Rect2 = layer.get_bar_rect(entity_id)
	var anchor: Vector2 = layer.get_bar_screen_anchor(entity_id)
	var viewport: Vector2 = layer.get_viewport().get_visible_rect().size
	assert_true(rect.size.x > 0.0 and rect.size.y > 0.0, "%s bar has a size" % label)
	assert_true(rect.position.x >= -1.0 and rect.position.y >= -1.0, "%s bar inside viewport (min)" % label)
	assert_true(rect.end.x <= viewport.x + 1.0 and rect.end.y <= viewport.y + 1.0, "%s bar inside viewport (max)" % label)
	assert_true(rect.end.y <= anchor.y + 0.001, "%s bar sits above its projected anchor" % label)
	var camera: Camera3D = layer.get_active_camera()
	if camera != null:
		var ground_screen: Vector2 = camera.unproject_position(entity.global_position)
		assert_true(anchor.y < ground_screen.y, "%s anchor projects above the entity ground point" % label)


func test_layer_setup_layer_order_and_input_passthrough() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var layer: WorldHealthBarLayer = match_scene.get_world_health_bar_layer()
	assert_not_null(layer, "layer exists")
	if layer == null:
		return
	assert_eq(layer.get_layer_index(), WorldHealthBarLayer.LAYER_INDEX, "bars use their own canvas layer")
	assert_true(layer.get_layer_index() < match_scene.get_hud().layer, "bars draw below the HUD")
	var canvas: Control = layer.get_paint_canvas()
	assert_not_null(canvas, "paint canvas exists")
	assert_eq(canvas.mouse_filter, Control.MOUSE_FILTER_IGNORE, "bars never capture mouse input")
	assert_eq(canvas.focus_mode, Control.FOCUS_NONE, "bars never take keyboard focus")
	assert_false(layer.is_processing() and layer.is_auto_process_enabled(), "test disables auto-process")
	assert_true(layer.is_canvas_visible(), "canvas visible while match is live")
	assert_eq(layer.get_visible_bar_count(), 0, "no bars before first tick")


# --- Buildings ------------------------------------------------------------------

func test_building_construction_completion_damage_and_upgrade_bars() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var layer: WorldHealthBarLayer = match_scene.get_world_health_bar_layer()
	var base: Vector3 = _home(world, PLAYER).global_position
	_focus_camera(match_scene, base + Vector3(0.0, 0.0, 2.0))
	_step(world, layer, 0.2)
	var home: BuildingEntity = _home(world, PLAYER)
	assert_false(layer.has_bar(home.entity_id), "full-health finished home building shows no bar")
	assert_false(layer.is_bar_needed(home.entity_id), "home building not tracked as needing a bar")

	# Construction site shows the gold progress strip from the first tick.
	var site: BuildingEntity = _spawn_building(
		world, PLAYER, &"building.barracks", base + Vector3(7.0, 0.0, 1.0), false
	)
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(site.entity_id), "fresh construction site shows a bar")
	assert_true(layer.is_bar_needed(site.entity_id))
	assert_eq(layer.get_bar_secondary_kind(site.entity_id), &"construction", "gold construction strip")
	assert_almost_eq(layer.get_bar_secondary_progress(site.entity_id), 0.0, 0.001)
	assert_almost_eq(layer.get_bar_fill_ratio(site.entity_id), 1.0, 0.001, "fresh site health full")
	assert_eq(layer.get_bar_fill_color(site.entity_id), WorldHealthBarLayer.COLOR_OWN, "own building blue fill")
	_assert_bar_geometry(layer, site, site.entity_id, "construction site")
	assert_false(site.advance_construction(0.5), "site is half built, not complete")
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(site.entity_id), "half-built site keeps its bar")
	assert_almost_eq(layer.get_bar_secondary_progress(site.entity_id), 0.5, 0.001, "progress mirrors site")

	# Completion lingers 2.5 s at full health, then fades and hides.
	_step(world, layer, 0.1)
	assert_true(site.advance_construction(0.5), "site completes")
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(site.entity_id), "just-completed building bar lingers")
	assert_eq(layer.get_bar_secondary_kind(site.entity_id), &"", "progress strip gone after completion")
	assert_almost_eq(layer.get_bar_fill_ratio(site.entity_id), 1.0, 0.001)
	_step(world, layer, 2.2)
	assert_true(layer.has_bar(site.entity_id), "still lingering at ~2.4 s after completion")
	_step(world, layer, 0.6)
	assert_false(layer.has_bar(site.entity_id), "hidden after completion linger + fade")
	assert_false(layer.is_bar_needed(site.entity_id))

	# Damage shows, heal lingers 3.0 s, then hides.
	var damaged: BuildingEntity = _spawn_building(
		world, PLAYER, &"building.barracks", base + Vector3(-7.0, 0.0, -1.0), true
	)
	_step(world, layer, 0.2)
	assert_false(layer.has_bar(damaged.entity_id), "pre-built full-health barracks hidden")
	var max_health: float = damaged.get_max_health()
	damaged.get_state().apply_damage(max_health * 0.4)
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(damaged.entity_id), "damaged building shows a bar")
	assert_almost_eq(layer.get_bar_fill_ratio(damaged.entity_id), 0.6, 0.001, "fill mirrors lost health")
	assert_eq(layer.get_bar_secondary_kind(damaged.entity_id), &"")
	_assert_bar_geometry(layer, damaged, damaged.entity_id, "damaged building")
	damaged.get_state().heal(max_health)
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(damaged.entity_id), "healed building lingers after the damage")
	assert_almost_eq(layer.get_bar_fill_ratio(damaged.entity_id), 1.0, 0.001)
	_step(world, layer, 2.5)
	assert_true(layer.has_bar(damaged.entity_id), "still lingering inside the 3.0 s window")
	_step(world, layer, 0.7)
	assert_false(layer.has_bar(damaged.entity_id), "damage linger expires and bar hides")

	# In-place upgrade shows a teal secondary strip; completion heals and hides.
	var upgrading: BuildingEntity = _spawn_building(
		world, PLAYER, &"building.barracks", base + Vector3(-7.0, 0.0, -8.0), true
	)
	var target_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.guard_tower")
	assert_true(upgrading.begin_upgrade(target_def), "upgrade starts")
	assert_false(upgrading.advance_upgrade(0.4), "upgrade not finished yet")
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(upgrading.entity_id), "upgrading building shows a bar")
	assert_eq(layer.get_bar_secondary_kind(upgrading.entity_id), &"upgrade", "teal upgrade strip")
	var live_progress: float = upgrading.get_upgrade_progress()
	assert_true(live_progress >= 0.4 and live_progress < 0.7, "world ticks the upgrade slowly")
	assert_almost_eq(
		layer.get_bar_secondary_progress(upgrading.entity_id), live_progress, 0.001,
		"upgrade strip mirrors live upgrade progress"
	)
	assert_true(upgrading.advance_upgrade(1.0), "upgrade reaches 100%")
	assert_true(upgrading.complete_upgrade(), "upgrade completes")
	_step(world, layer, 0.2)
	assert_false(layer.is_bar_needed(upgrading.entity_id), "finished upgrade no longer needed")
	_step(world, layer, 0.4)
	assert_false(layer.has_bar(upgrading.entity_id), "upgrade bar faded out")


# --- Soldiers -------------------------------------------------------------------

func test_soldier_combat_selection_linger_colors_and_hero_mode() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var layer: WorldHealthBarLayer = match_scene.get_world_health_bar_layer()
	var selection: SkirmishSelection = match_scene.get_selection()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	# Fight in the open, 13 m south of the Town Center (outside its 7.5 m arrow
	# range), so the town center defense does not damage the test soldiers.
	var arena: Vector3 = _home(world, PLAYER).global_position + Vector3(0.0, 0.0, 13.0)
	_focus_camera(match_scene, arena)
	_step(world, layer, 0.2)
	var own: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", arena + Vector3(-2.5, 0.0, 0.0))
	var enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", arena + Vector3(1.2, 0.0, 0.0))
	_step(world, layer, 0.2)
	assert_false(layer.has_bar(own.entity_id), "idle full-health soldier has no bar")
	assert_false(layer.has_bar(enemy.entity_id), "idle full-health enemy has no bar")

	# Selection alone shows a soldier bar; deselecting hides it again.
	selection.select_only(own)
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(own.entity_id), "selected soldier shows a bar")
	assert_eq(layer.get_bar_fill_color(own.entity_id), WorldHealthBarLayer.COLOR_OWN, "own bar is blue")
	_assert_bar_geometry(layer, own, own.entity_id, "selected soldier")
	selection.clear()
	_step(world, layer, 0.4)
	assert_false(layer.has_bar(own.entity_id), "deselected calm soldier bar fades out")

	# Damage shows the enemy bar in red; healing lingers 4.0 s.
	enemy.get_state().apply_damage(15.0)
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(enemy.entity_id), "damaged enemy soldier shows a bar")
	assert_eq(layer.get_bar_fill_color(enemy.entity_id), WorldHealthBarLayer.COLOR_ENEMY, "enemy bar is red")
	assert_almost_eq(layer.get_bar_fill_ratio(enemy.entity_id), 0.75, 0.001)
	assert_true(
		layer.get_bar_fill_color(own.entity_id) != WorldHealthBarLayer.COLOR_ENEMY
		or not layer.has_bar(own.entity_id),
		"own and enemy fills differ"
	)
	_assert_bar_geometry(layer, enemy, enemy.entity_id, "damaged enemy soldier")
	enemy.get_state().heal(1000.0)
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(enemy.entity_id), "healed soldier lingers after damage")
	assert_almost_eq(layer.get_bar_fill_ratio(enemy.entity_id), 1.0, 0.001)
	_step(world, layer, 3.6)
	assert_true(layer.has_bar(enemy.entity_id), "still lingering inside the 4.0 s window")
	_step(world, layer, 0.9)
	assert_false(layer.has_bar(enemy.entity_id), "damage linger expired and bar faded")

	# Mutual attack orders: both combatants show bars; stopping + healing hides.
	assert_true(world.call("request_attack", PLAYER, [own.entity_id] as Array[int], enemy.entity_id))
	assert_true(world.call("request_attack", ENEMY, [enemy.entity_id] as Array[int], own.entity_id))
	_step(world, layer, 0.5)
	assert_eq(own.get_task(), SkirmishUnitEntity.TASK_ATTACK, "own militia is attacking")
	assert_true(layer.has_bar(own.entity_id), "attacking own soldier shows a bar")
	assert_true(layer.has_bar(enemy.entity_id), "attacking enemy soldier shows a bar")
	assert_eq(layer.get_bar_fill_color(own.entity_id), WorldHealthBarLayer.COLOR_OWN)
	assert_eq(layer.get_bar_fill_color(enemy.entity_id), WorldHealthBarLayer.COLOR_ENEMY)
	world.call("request_stop", PLAYER, [own.entity_id] as Array[int])
	world.call("request_stop", ENEMY, [enemy.entity_id] as Array[int])
	own.get_state().heal(1000.0)
	enemy.get_state().heal(1000.0)
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(own.entity_id), "post-fight linger keeps the bar")
	assert_true(layer.has_bar(enemy.entity_id), "post-fight linger keeps the enemy bar")
	_step(world, layer, 2.0)
	assert_true(layer.has_bar(own.entity_id), "combat linger still active")
	_step(world, layer, 3.6)
	assert_false(layer.has_bar(own.entity_id), "combat linger expired and bar faded")
	assert_false(layer.has_bar(enemy.entity_id), "enemy bar faded after linger")

	# Workers never get bars even when damaged and selected.
	var worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", arena + Vector3(-4.5, 0.0, 0.5))
	worker.get_state().apply_damage(10.0)
	selection.select_only(worker)
	_step(world, layer, 0.3)
	assert_false(layer.has_bar(worker.entity_id), "workers are excluded from world bars")
	selection.clear()

	# Own hero: selected bar in RTS mode, hidden in hero mode (overlay card), back on exit.
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero, "player hero exists")
	if hero == null:
		return
	_focus_camera(match_scene, hero.global_position + Vector3(0.0, 0.0, 2.0))
	selection.select_only(hero)
	_step(world, layer, 0.3)
	assert_true(layer.has_bar(hero.entity_id), "selected own hero shows a bar in RTS mode")
	assert_true(controller.toggle_hero_mode(), "enter hero mode")
	_step(world, layer, 0.4)
	assert_true(controller.is_hero_mode_active(), "hero mode active")
	assert_eq(layer.get_active_camera(), controller.get_camera(), "projection follows the hero camera")
	assert_false(layer.has_bar(hero.entity_id), "own hero bar hidden in hero mode")
	controller.exit_hero_mode(&"test")
	_step(world, layer, 0.4)
	assert_eq(layer.get_active_camera(), match_scene.get_camera_rig().get_camera(), "projection returns to RTS camera")
	assert_true(layer.has_bar(hero.entity_id), "own hero bar returns in RTS mode")


# --- Fog of war -----------------------------------------------------------------

func test_fog_hides_enemy_bars_until_visible_then_drops_immediately() -> void:
	var match_scene: SkirmishMatch = await _spawn_match({"fog_of_war_enabled": true})
	var world: Variant = match_scene.get_world()
	var layer: WorldHealthBarLayer = match_scene.get_world_health_bar_layer()
	assert_true(bool(world.call("is_fog_enabled")), "fog enabled for this scenario")
	var enemy_base: Vector3 = _home(world, ENEMY).global_position
	_focus_camera(match_scene, enemy_base + Vector3(0.0, 0.0, 2.0))
	var enemy_unit: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", enemy_base + Vector3(0.0, 0.0, 5.0))
	var enemy_site: BuildingEntity = _spawn_building(
		world, ENEMY, &"building.barracks", enemy_base + Vector3(5.0, 0.0, 5.0), false
	)
	enemy_unit.order_attack(_home(world, PLAYER).entity_id)
	enemy_unit.get_state().apply_damage(20.0)
	_step(world, layer, 0.3)
	assert_false(bool(world.call("is_entity_visible_to", PLAYER, enemy_unit)), "enemy in fog is unseen")
	assert_false(bool(world.call("is_entity_visible_to", PLAYER, enemy_site)), "enemy site in fog is unseen")
	assert_false(layer.has_bar(enemy_unit.entity_id), "fog-hidden fighting enemy unit leaks no bar")
	assert_false(layer.has_bar(enemy_site.entity_id), "fog-hidden enemy construction site leaks no bar")
	assert_false(layer.is_bar_needed(enemy_unit.entity_id), "hidden unit not tracked")
	assert_false(layer.is_bar_needed(enemy_site.entity_id), "hidden site not tracked")
	# Own damaged building still needs a bar under fog (own entities are visible).
	var own_home: BuildingEntity = _home(world, PLAYER)
	var own_home_position: Vector3 = own_home.global_position
	own_home.get_state().apply_damage(50.0)
	_step(world, layer, 0.2)
	assert_true(layer.is_bar_needed(own_home.entity_id), "own damaged building still needs a bar under fog")

	# A scout next to the enemy reveals both the unit and the site -> bars appear.
	var scout: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.scout", enemy_unit.global_position + Vector3(2.0, 0.0, 0.0))
	_step(world, layer, 0.4)
	assert_true(bool(world.call("is_entity_visible_to", PLAYER, enemy_unit)), "enemy unit revealed by scout")
	assert_true(bool(world.call("is_entity_visible_to", PLAYER, enemy_site)), "enemy site revealed by scout")
	assert_true(layer.has_bar(enemy_unit.entity_id), "revealed fighting enemy shows red bar")
	assert_eq(layer.get_bar_fill_color(enemy_unit.entity_id), WorldHealthBarLayer.COLOR_ENEMY)
	assert_true(layer.has_bar(enemy_site.entity_id), "revealed enemy construction site shows bar")
	assert_eq(layer.get_bar_secondary_kind(enemy_site.entity_id), &"construction")
	assert_eq(layer.get_bar_fill_color(enemy_site.entity_id), WorldHealthBarLayer.COLOR_ENEMY)
	_assert_bar_geometry(layer, enemy_unit, enemy_unit.entity_id, "revealed enemy soldier")
	# Losing the scout drops both bars in the same tick without a ghost fade.
	scout.get_state().apply_damage(100000.0)
	_step(world, layer, 0.1)
	assert_false(bool(world.call("is_entity_visible_to", PLAYER, enemy_unit)), "enemy hidden again")
	assert_false(layer.has_bar(enemy_unit.entity_id), "bar vanishes immediately when fog returns")
	assert_false(layer.has_bar(enemy_site.entity_id), "site bar vanishes immediately when fog returns")
	assert_false(layer.is_bar_needed(enemy_unit.entity_id))

	# Own damaged building shows when the camera looks at it, even under fog.
	_focus_camera(match_scene, own_home_position + Vector3(0.0, 0.0, 2.0))
	_step(world, layer, 0.3)
	assert_true(layer.has_bar(own_home.entity_id), "own damaged building bar drawn under fog")
	assert_eq(layer.get_bar_fill_color(own_home.entity_id), WorldHealthBarLayer.COLOR_OWN)
	# Needed bars that are off-screen (camera back at the enemy base) are skipped.
	_focus_camera(match_scene, enemy_base + Vector3(0.0, 0.0, 2.0))
	_step(world, layer, 0.3)
	assert_true(layer.is_bar_needed(own_home.entity_id), "own bar still needed")
	assert_false(layer.has_bar(own_home.entity_id), "off-screen needed bar is skipped")


# --- Pause, match over, cap + performance ---------------------------------------

func test_pause_match_over_bar_cap_and_many_unit_cost() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var layer: WorldHealthBarLayer = match_scene.get_world_health_bar_layer()
	var base: Vector3 = _home(world, PLAYER).global_position
	_focus_camera(match_scene, base)
	var hurt: BuildingEntity = _spawn_building(world, PLAYER, &"building.barracks", base + Vector3(0.0, 0.0, 7.0), true)
	hurt.get_state().apply_damage(80.0)
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(hurt.entity_id), "damaged building bar present before pause")

	# Pause hides the canvas and clears drawn bars; resume restores them.
	match_scene.open_pause_menu()
	assert_true(match_scene.is_menu_paused(), "pause menu paused the match")
	assert_false(layer.is_canvas_visible(), "bar canvas hidden while paused")
	assert_eq(layer.get_visible_bar_count(), 0, "frozen bars do not sit under the pause menu")
	assert_false(layer.is_auto_process_enabled(), "layer stops processing while paused")
	match_scene.close_pause_menu()
	assert_false(match_scene.is_menu_paused(), "resume unpauses")
	assert_true(layer.is_canvas_visible(), "bar canvas visible after resume")
	layer.set_auto_process(false)
	_step(world, layer, 0.2)
	assert_true(layer.has_bar(hurt.entity_id), "bar returns after resume")

	# Many soldiers: cap stays at MAX_VISIBLE_BARS, ordering is deterministic, cost is bounded.
	var rig: RtsCameraController = match_scene.get_camera_rig()
	_focus_camera(match_scene, base + Vector3(0.0, 0.0, 3.0), 55.0)
	var spawned_ids: Array[int] = []
	for row: int in range(8):
		for col: int in range(9):
			var offset: Vector3 = Vector3(-6.4 + float(col) * 1.6, 0.0, -2.0 + float(row) * 1.5)
			var team: int = PLAYER if (row + col) % 2 == 0 else ENEMY
			var soldier: SkirmishUnitEntity = _spawn_unit(world, team, &"unit.militia", base + offset)
			soldier.get_state().apply_damage(10.0 + float((row * 9 + col) % 4) * 5.0)
			spawned_ids.append(soldier.entity_id)
	world.call("advance", 0.2)
	layer.advance(0.2)
	var first_ids: Array[int] = layer.get_bar_ids()
	assert_true(layer.get_visible_bar_count() > 0, "many-unit battle draws bars")
	assert_less_equal(float(layer.get_visible_bar_count()), float(HealthBarRules.MAX_VISIBLE_BARS), "bar cap respected")
	assert_less_equal(float(first_ids.size()), float(HealthBarRules.MAX_VISIBLE_BARS))
	for id: int in first_ids:
		assert_true(
			id == hurt.entity_id or spawned_ids.has(id),
			"drawn bars belong to live spawned soldiers or the damaged building"
		)
	var started_usec: int = Time.get_ticks_usec()
	for _i: int in range(10):
		layer.advance(0.05)
	var average_ms: float = float(Time.get_ticks_usec() - started_usec) / 10000.0
	assert_less_equal(average_ms, 40.0, "bar layer tick stays cheap with ~72 soldiers (avg %.2f ms)" % average_ms)
	var second_ids: Array[int] = layer.get_bar_ids()
	assert_eq(first_ids, second_ids, "bar selection is deterministic across ticks")
	assert_true(rig != null, "camera rig alive")

	# Match over: destroying the enemy Town Center ends the match and clears the layer.
	var enemy_tc: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(enemy_tc, "enemy town center exists")
	if enemy_tc == null:
		return
	enemy_tc.get_state().apply_damage(1000000.0)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(match_scene.is_match_over(), "match ends when enemy Town Center falls")
	assert_false(layer.is_canvas_visible(), "bar canvas hidden on match over")
	assert_eq(layer.get_visible_bar_count(), 0, "no bars remain after match over")
	assert_eq(layer.get_tracked_entity_count(), 0, "tracking state cleared on match over")
	assert_false(layer.is_auto_process_enabled(), "layer stops processing after match over")
