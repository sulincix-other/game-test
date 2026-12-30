extends "res://tests/framework/test_case.gd"
## Event-driven presentation polling guardrails: signal wakes, idle process
## suspension, pause/visibility gating, timer fallback and leak-free disconnect.


class FakeHealthSelection extends RefCounted:
	signal selection_changed()

	func is_empty() -> bool:
		return false

	func has_entity(_entity: Variant) -> bool:
		return false


class FakeHealthUnit extends Node3D:
	var entity_id: int = 1
	var owner_player_id: int = 1
	var health: float = 100.0
	var max_health: float = 100.0
	var selected: bool = false

	func get_entity_kind() -> StringName: return &"unit"
	func is_alive() -> bool: return true
	func get_health() -> float: return health
	func get_max_health() -> float: return max_health
	func get_task() -> StringName: return &"idle"
	func is_selected() -> bool: return selected
	func get_attack_cooldown() -> float: return 0.0
	func is_worker() -> bool: return false
	func is_naval() -> bool: return false
	func is_natural_feature() -> bool: return false
	func get_selection_radius() -> float: return 0.5


class FakeHealthWorld extends Node3D:
	signal entity_spawned(entity)
	signal entity_removed(entity_id)
	signal combat_hit_resolved(payload)
	signal building_completed(building)
	signal building_upgraded(building, previous_id, new_id)
	signal under_attack_alert(player_id, entity_id, position, severity)
	signal visibility_updated(player_id)
	signal hero_mount_changed(player_id, mounted)

	var selectables: Array = []

	func get_selectables() -> Array:
		return selectables

	func is_entity_visible_to(_player_id: int, _entity: Variant) -> bool:
		return true

	func is_hostile(_a: int, _b: int) -> bool:
		return true


class FakeMinimapWorld extends Node3D:
	signal entity_spawned(entity)
	signal entity_removed(entity_id)
	signal visibility_updated(player_id)
	signal capture_site_owner_changed(site_id, owner_team, capturing_team)

	var selectable_queries: int = 0
	var selectables: Array = []

	func get_bounds() -> Rect2:
		return Rect2(-20.0, -20.0, 40.0, 40.0)

	func get_selectables() -> Array:
		selectable_queries += 1
		return selectables

	func is_fog_enabled() -> bool:
		return false


class FakeTerritoryWorld extends Node3D:
	signal capture_site_owner_changed(site_id, owner_team, capturing_team)
	signal match_score_changed(team_id, score)
	signal match_ended(winner_player_id)
	signal entity_spawned(entity)
	signal entity_removed(entity_id)

	var elapsed: float = 0.0
	var score: float = 0.0

	func is_territory_enabled() -> bool: return true
	func get_match_elapsed_seconds() -> float: return elapsed
	func get_active_player_ids() -> Array: return [1, 2]
	func get_player_team(player_id: int) -> int: return player_id
	func get_team_score(team_id: int) -> float: return score if team_id == 1 else 0.0
	func get_capture_sites() -> Array: return []


class FakeFogWorld extends Node3D:
	signal visibility_updated(player_id)
	signal entity_spawned(entity)
	signal entity_removed(entity_id)

	var grid: FogGrid = null

	func is_fog_enabled() -> bool: return true
	func get_visibility_service() -> Object: return self
	func get_grid(_player_id: int) -> FogGrid: return grid
	func is_position_visible_to(_player_id: int, pos: Vector3) -> bool:
		return grid != null and grid.is_visible_at(pos)
	func is_position_explored_to(_player_id: int, pos: Vector3) -> bool:
		return grid != null and grid.is_explored_at(pos)


class FakeMap extends Node3D:
	var definition: MapDefinition = null

	func get_playable_bounds() -> Rect2: return Rect2(0.0, 0.0, 20.0, 20.0)
	func get_ground_height(_pos: Vector3) -> float: return 0.0
	func has_water() -> bool: return false


class FakeTreeWorld extends Node3D:
	signal tree_felled(node_id, world_position, variant)
	signal entity_spawned(entity)
	signal entity_removed(entity_id)


class FakeShadowUnit extends Node3D:
	func get_visual_root() -> Node3D: return self


class FakeShadowWorld extends Node3D:
	signal entity_spawned(entity)
	signal entity_removed(entity_id)
	signal unit_trained(unit)
	signal building_completed(building)
	signal building_upgraded(building, previous_id, new_id)
	signal building_construction_canceled(building_entity_id, refund)
	signal tree_felled(node_id, world_position, variant)
	signal sapling_planted(node_id, world_position, variant)
	signal sapling_matured(node_id, world_position, variant)

	var units: Array = []
	var buildings: Array = []
	var trees: Array = []

	func get_active_player_ids() -> Array: return [1]
	func get_units(_player_id: int) -> Array: return units
	func get_buildings(_player_id: int) -> Array: return buildings
	func get_tree_nodes() -> Array: return trees


class FakeAmbientWorker extends Node3D:
	var entity_id: int = 50

	func get_entity_kind() -> StringName: return &"unit"
	func is_worker() -> bool: return true
	func is_alive() -> bool: return true
	func get_worker_task() -> StringName: return &"idle"


class FakeAmbientWorld extends Node3D:
	signal building_completed(building)
	signal building_upgraded(building, previous_id, new_id)
	signal entity_removed(entity_id)
	signal entity_spawned(entity)

	var selectables: Array = []

	func get_selectables() -> Array: return selectables
	func is_position_visible_to(_player_id: int, _pos: Vector3) -> bool: return true


class FakeMatchNode extends Node:
	var _world: Node3D = null
	var _menu_paused: bool = false


class FakePickWorld extends Node3D:
	signal entity_spawned(entity)
	signal entity_removed(entity_id)
	signal visibility_updated(player_id)

	var selectables: Array = []
	var selectable_queries: int = 0

	func get_selectables() -> Array:
		selectable_queries += 1
		return selectables

	func is_entity_visible_to(_player_id: int, entity: Variant) -> bool:
		return is_instance_valid(entity) and entity.has_method("is_alive") and bool(entity.call("is_alive"))


class FakePickUnit extends Node3D:
	var owner_player_id: int = 1
	var alive: bool = true

	func is_selectable() -> bool: return alive
	func is_alive() -> bool: return alive
	func is_attack_targetable() -> bool: return alive
	func is_natural_feature() -> bool: return false
	func get_selection_radius() -> float: return 0.6
	func get_entity_kind() -> StringName: return &"unit"


class FakeHudWorld extends Node3D:
	signal unit_trained(unit)
	signal worker_specialized(worker, specialization_id)
	signal resources_changed(player_id, wood, stone, gold)


func _signal_connections(target: Object, signal_name: StringName) -> int:
	return target.get_signal_connection_list(signal_name).size()


func test_health_bar_event_wake_idle_timer_and_pause() -> void:
	var world := FakeHealthWorld.new()
	add_root_node(world)
	var unit := FakeHealthUnit.new()
	unit.entity_id = 7
	unit.position = Vector3.ZERO
	world.add_child(unit)
	world.selectables = [unit]
	var selection := FakeHealthSelection.new()
	var layer := WorldHealthBarLayer.new()
	add_root_node(layer)
	layer.configure(world, Callable(), 1, selection)
	assert_eq(layer.get_event_connection_count(), 9, "world + selection signals wired")
	assert_false(layer.is_processing(), "idle layer leaves per-frame processing")
	assert_true(layer.is_idle_waiting(), "idle layer uses low-rate wake timer")
	layer.advance(0.15)
	assert_true(layer.get_tracked_entity_count() <= 1, "calm unit observation stays bounded")
	assert_false(layer.is_bar_needed(7), "calm full-health unit needs no bar")
	assert_false(layer.is_processing(), "still idle after calm observation")
	assert_true(layer.is_idle_waiting(), "idle timer rearmed after observation")
	# Damage event wakes immediately instead of waiting for the 150 ms poll.
	unit.health = 40.0
	world.combat_hit_resolved.emit({"entity_id": 7})
	assert_true(layer.is_processing(), "combat event wakes per-frame processing")
	assert_false(layer.is_idle_waiting(), "idle timer stopped while awake")
	layer.advance(0.0)
	assert_true(layer.is_bar_needed(7), "damaged unit observed on event wake")
	assert_true(layer.is_processing(), "visible/needed bars keep frame processing")
	# Pause/display-off freeze both process and timer.
	layer.set_auto_process(false)
	assert_false(layer.is_processing(), "auto process off disables process")
	assert_false(layer.is_idle_waiting(), "auto process off stops idle timer")
	layer.set_auto_process(true)
	assert_true(layer.is_processing(), "resume restores frame processing for needed bar")
	layer.set_display_enabled(false)
	assert_false(layer.is_processing(), "display off disables process")
	assert_false(layer.is_idle_waiting(), "display off disables idle timer")
	layer.set_display_enabled(true)
	layer.clear_all()
	assert_false(layer.is_processing(), "empty cleared layer idles")
	assert_true(layer.is_idle_waiting(), "cleared layer arms idle timer")
	layer.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(_signal_connections(world, &"entity_spawned"), 0, "world signals disconnected on exit")
	assert_eq(_signal_connections(selection, &"selection_changed"), 0, "selection signal disconnected on exit")


func test_minimap_signal_refresh_idle_visibility_and_pings() -> void:
	var world := FakeMinimapWorld.new()
	add_root_node(world)
	var minimap := SkirmishMinimap.new()
	add_root_node(minimap)
	minimap.configure(world, null, null, null)
	assert_true(minimap.get_event_connection_count() >= 3, "minimap world events wired")
	assert_false(minimap.is_processing(), "idle minimap leaves per-frame processing")
	assert_true(minimap.is_idle_waiting(), "idle minimap uses timed refresh")
	var queries_after_refresh: int = world.selectable_queries
	# Event wakes and dirty flag refreshes below the 300 ms cadence.
	minimap.advance(0.01)
	assert_eq(world.selectable_queries, queries_after_refresh, "no refresh before cadence")
	world.entity_spawned.emit(null)
	assert_true(minimap.is_processing(), "world event wakes minimap")
	minimap.advance(0.01)
	assert_eq(world.selectable_queries, queries_after_refresh + 1, "event dirty refreshes immediately")
	assert_false(minimap.is_processing(), "minimap returns to timed idle")
	assert_true(minimap.is_idle_waiting(), "minimap timer rearmed")
	# Hidden minimap suspends timer/process, showing resumes.
	minimap.visible = false
	assert_false(minimap.is_processing(), "hidden minimap not processing")
	assert_false(minimap.is_idle_waiting(), "hidden minimap timer stopped")
	minimap.visible = true
	assert_true(minimap.is_idle_waiting(), "visible minimap timer resumes")
	assert_false(minimap.is_processing(), "visible idle minimap stays timed")
	# Pulsing pings switch back to per-frame processing until cleared.
	minimap.add_ping(Vector3.ZERO, SkirmishMinimap.COLOR_PING_UNIT, 1.0)
	minimap.advance(0.02)
	assert_true(minimap.is_processing(), "active ping animates per frame")
	assert_false(minimap.is_idle_waiting(), "ping animation stops idle timer")
	minimap.clear_pings()
	minimap.advance(0.02)
	assert_false(minimap.is_processing(), "cleared pings return to idle")
	assert_true(minimap.is_idle_waiting(), "idle timer rearmed after pings")
	minimap.set_auto_process(false)
	assert_false(minimap.is_processing(), "paused minimap disables process")
	assert_false(minimap.is_idle_waiting(), "paused minimap stops timer")
	minimap.set_auto_process(true)
	assert_true(minimap.is_idle_waiting(), "resumed minimap re-arms timer")
	minimap.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(_signal_connections(world, &"entity_spawned"), 0, "minimap signals cleaned up")


func test_territory_panel_signal_refresh_and_timer_pause() -> void:
	var world := FakeTerritoryWorld.new()
	add_root_node(world)
	var panel := TerritoryHudPanel.new()
	add_root_node(panel)
	await get_scene_tree().process_frame
	panel.configure(world, 1)
	assert_true(panel.get_event_connection_count() >= 4, "territory world signals wired")
	assert_true(panel.is_active(), "territory view active")
	assert_true(panel.is_timer_waiting(), "active panel uses refresh timer")
	assert_false(panel.is_processing(), "territory panel has no per-frame process")
	var before: int = panel.get_refresh_count()
	world.elapsed = 2.0
	world.score = 12.0
	world.match_score_changed.emit(1, 12.0)
	assert_eq(panel.get_refresh_count(), before + 1, "score event refreshes immediately")
	assert_eq(panel.get_clock_primary_text(), "Elapsed 00:02", "event refresh reads fresh snapshot")
	assert_true(panel.get_site_row_count() == 0, "empty site list stays valid")
	panel.set_auto_process(false)
	assert_false(panel.is_timer_waiting(), "paused territory panel stops timer")
	var paused_count: int = panel.get_refresh_count()
	world.capture_site_owner_changed.emit(&"site.a", 1, 0)
	assert_eq(panel.get_refresh_count(), paused_count, "paused panel ignores world events")
	panel.set_auto_process(true)
	assert_true(panel.is_timer_waiting(), "resume re-arms timer")
	panel.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(_signal_connections(world, &"match_score_changed"), 0, "territory signals cleaned up")


func test_fog_controllers_event_driven_with_fallback_and_pause() -> void:
	var grid := FogGrid.new()
	grid.configure(Rect2(0.0, 0.0, 20.0, 20.0), 2.0, true)
	var world := FakeFogWorld.new()
	world.grid = grid
	add_root_node(world)
	var map := FakeMap.new()
	add_root_node(map)
	var controller := FogOfWarController.new()
	add_root_node(controller)
	controller.configure(world, map, 1)
	assert_true(controller.is_signal_driven(), "fog overlay detected visibility signal")
	var controller_refreshes: int = controller.get_refresh_count()
	assert_eq(controller_refreshes, 1, "configure refreshes once")
	controller._process(0.25)
	controller._process(0.25)
	controller._process(0.25)
	assert_eq(controller.get_refresh_count(), controller_refreshes, "event-driven overlay skips 0.1 s poll")
	world.visibility_updated.emit(2)
	assert_eq(controller.get_refresh_count(), controller_refreshes, "other viewer ignored")
	world.visibility_updated.emit(1)
	assert_eq(controller.get_refresh_count(), controller_refreshes + 1, "viewer event refreshes immediately")
	controller.set_auto_process(false)
	world.visibility_updated.emit(1)
	assert_eq(controller.get_refresh_count(), controller_refreshes + 1, "paused overlay ignores events")
	controller.set_auto_process(true)
	controller._process(1.0)
	assert_eq(controller.get_refresh_count(), controller_refreshes + 2, "fallback safety poll runs at 1 s")
	controller.queue_free()
	var presenter := FogVisibilityPresenter.new()
	add_root_node(presenter)
	presenter.configure(world, map, 1)
	assert_true(presenter.is_signal_driven(), "fog presenter detected visibility signal")
	var presenter_updates: int = presenter.get_update_count()
	presenter._process(0.25)
	presenter._process(0.25)
	assert_eq(presenter.get_update_count(), presenter_updates, "presenter skips 0.2 s poll")
	world.visibility_updated.emit(1)
	assert_eq(presenter.get_update_count(), presenter_updates + 1, "presenter event refresh immediate")
	presenter.set_auto_process(false)
	world.visibility_updated.emit(1)
	assert_eq(presenter.get_update_count(), presenter_updates + 1, "paused presenter freezes")
	presenter.set_auto_process(true)
	presenter._process(1.0)
	assert_eq(presenter.get_update_count(), presenter_updates + 2, "presenter fallback poll runs")
	presenter.queue_free()
	controller.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(_signal_connections(world, &"visibility_updated"), 0, "fog signals cleaned up")


func test_burning_effect_gates_process_on_active_state() -> void:
	var effect := BurningEffect.new()
	add_root_node(effect)
	effect.configure(1.4, 1.0, 1.0)
	assert_false(effect.is_processing(), "inactive burning effect does not process")
	effect.set_active(true)
	assert_true(effect.is_processing(), "active burning effect processes")
	var phase_before: float = effect.get_phase()
	effect.advance(0.1)
	assert_greater(effect.get_phase(), phase_before, "manual advance works")
	effect.set_active(false)
	assert_false(effect.is_processing(), "deactivated effect stops processing")
	effect.set_active(true)
	effect.set_auto_process(false)
	assert_false(effect.is_processing(), "auto process off disables effect process")
	effect.set_auto_process(true)
	assert_true(effect.is_processing(), "auto process on resumes active effect")
	effect.queue_free()
	await get_scene_tree().process_frame


func test_tree_felling_fx_processes_only_with_active_ghosts() -> void:
	var world := FakeTreeWorld.new()
	add_root_node(world)
	var controller := TreeFellingFxController.new()
	add_root_node(controller)
	controller.set_auto_process(false)
	controller.configure(world)
	assert_false(controller.is_processing(), "idle tree fx disabled")
	world.tree_felled.emit(1, Vector3(2.0, 0.0, 1.0), &"pine")
	assert_true(controller.get_active_ghost_count() == 1, "tree felled spawns ghost")
	assert_false(controller.is_processing(), "paused tree fx stays disabled")
	controller.set_auto_process(true)
	assert_true(controller.is_processing(), "active ghost enables processing on resume")
	controller.advance(100.0)
	assert_eq(controller.get_active_ghost_count(), 0, "ghost expired")
	assert_false(controller.is_processing(), "empty tree fx disables processing again")
	controller.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func test_contact_shadow_timer_and_signal_wake() -> void:
	var world := FakeShadowWorld.new()
	add_root_node(world)
	var map := FakeMap.new()
	add_root_node(map)
	var unit := FakeShadowUnit.new()
	world.add_child(unit)
	world.units = [unit]
	var field := ContactShadowField.new()
	add_root_node(field)
	field.configure(world, map)
	assert_true(field.get_event_connection_count() >= 5, "shadow world events wired")
	assert_false(field.is_processing(), "contact shadows leave per-frame process")
	assert_true(field.is_idle_waiting(), "contact shadows use timer cadence")
	var ticks: int = field.get_tick_count()
	world.entity_spawned.emit(unit)
	assert_true(field.is_processing(), "entity event wakes shadow pass")
	await get_scene_tree().process_frame
	assert_true(field.get_tick_count() > ticks, "woken frame rebuilds shadows")
	assert_false(field.is_processing(), "shadow pass returns to timer")
	assert_true(field.is_idle_waiting(), "shadow timer rearmed")
	field.set_auto_process(false)
	assert_false(field.is_idle_waiting(), "paused shadows stop timer")
	assert_false(field.is_processing(), "paused shadows stop process")
	world.entity_spawned.emit(unit)
	assert_false(field.is_processing(), "paused shadows ignore wake events")
	field.set_auto_process(true)
	assert_true(field.is_idle_waiting(), "resumed shadow timer restarts")
	field.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(_signal_connections(world, &"entity_spawned"), 0, "shadow signals cleaned up")


func test_ambient_fx_worker_cache_event_driven() -> void:
	var world := FakeAmbientWorld.new()
	add_root_node(world)
	var worker_a := FakeAmbientWorker.new()
	worker_a.entity_id = 11
	world.add_child(worker_a)
	var worker_b := FakeAmbientWorker.new()
	worker_b.entity_id = 12
	world.add_child(worker_b)
	world.selectables = [worker_a]
	var match_node := FakeMatchNode.new()
	match_node._world = world
	add_root_node(match_node)
	var controller := MatchAmbientFxController.new()
	add_root_node(controller)
	assert_false(controller.is_processing(), "ambient fx idle before match setup")
	controller.setup(match_node)
	assert_true(controller.is_processing(), "setup enables ambient fx process")
	controller.set_auto_process(false)
	controller.advance(0.4)
	assert_true(controller.is_worker_cache_event_driven(), "worker cache uses world events")
	assert_eq(controller.get_worker_cache_rebuild_count(), 1, "initial worker cache rebuild")
	assert_eq(controller.get_worker_cache_size(), 1, "worker cached")
	controller.advance(0.25)
	controller.advance(0.25)
	controller.advance(0.25)
	assert_eq(controller.get_worker_cache_rebuild_count(), 1, "no periodic selectable rescan per dust tick")
	world.selectables = [worker_a, worker_b]
	world.entity_spawned.emit(worker_b)
	controller.advance(0.25)
	assert_eq(controller.get_worker_cache_rebuild_count(), 2, "spawn event dirties worker cache")
	assert_eq(controller.get_worker_cache_size(), 2, "new worker picked up on event")
	controller.set_auto_process(true)
	controller.detach()
	controller.queue_free()
	await get_scene_tree().process_frame


func test_hover_cache_event_invalidation_and_input_bridge() -> void:
	var world := FakePickWorld.new()
	add_root_node(world)
	var target := FakePickUnit.new()
	target.position = Vector3.ZERO
	world.add_child(target)
	world.selectables = [target]
	var rig := RtsCameraController.new()
	add_root_node(rig)
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	rig.set_focus_immediate(Vector3.ZERO)
	await get_scene_tree().process_frame
	var screen: Vector2 = SkirmishPicking.entity_screen_point(camera, target)
	var controller := SkirmishInputController.new()
	add_root_node(controller)
	controller.configure(world, camera, null, null, null, null, 1)
	assert_true(controller.is_hover_pick_event_driven(), "world signals enable event-driven hover cache")
	assert_eq(controller.get_pick_event_connection_count(), 3, "pick bridge listens to pick-relevant signals")
	world.selectable_queries = 0
	assert_eq(controller.pick_entity(screen), target, "first hover picks")
	assert_eq(world.selectable_queries, 1, "first pick scans selectables")
	# Simulate stale age: event-driven cache has no TTL expiry.
	var cache: SkirmishHoverPickCache = controller._hover_pick_cache
	cache.set("_msec", Time.get_ticks_msec() - 5000)
	assert_eq(controller.pick_entity(screen), target, "stationary hover reuses pick past old TTL")
	assert_eq(world.selectable_queries, 1, "no rescan while cursor/camera unchanged")
	world.entity_spawned.emit(null)
	assert_eq(controller.pick_entity(screen), target, "spawn event keeps valid cached target")
	assert_eq(world.selectable_queries, 1, "unrelated spawn event does not rescan selectables")
	var connections_before: int = _signal_connections(world, &"entity_spawned")
	assert_true(connections_before >= 1, "controller connected to world events")
	controller.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(_signal_connections(world, &"entity_spawned"), 0, "pick bridge signals cleaned up")


func test_hud_resource_event_bridge_forces_refresh() -> void:
	var world := FakeHudWorld.new()
	add_root_node(world)
	var insights := HudResourceInsights.new()
	var bridge := HudResourceEventBridge.new()
	bridge.bind(world, Callable(insights, "request_refresh"))
	assert_true(bridge.connection_count() >= 2, "hud insights events wired")
	assert_false(insights.advance(0.0, 0.5), "insights not due initially")
	world.unit_trained.emit(null)
	assert_true(insights.advance(0.0, 0.5), "unit trained event forces next refresh")
	assert_false(insights.advance(0.0, 0.5), "accumulator reset after forced refresh")
	world.worker_specialized.emit(null, &"miner")
	assert_true(insights.advance(0.0, 0.5), "worker event forces next refresh")
	bridge.dispose()
	assert_eq(bridge.connection_count(), 0, "hud insights bridge disposes cleanly")
	world.unit_trained.emit(null)
	assert_false(insights.advance(0.0, 0.5), "disposed bridge no longer wakes insights")


func test_behind_building_marker_display_gate_and_signals() -> void:
	var world := FakeMinimapWorld.new()
	add_root_node(world)
	var layer := BehindBuildingMarkerLayer.new()
	add_root_node(layer)
	layer.configure(world, Callable(), 1)
	assert_eq(layer.get_event_connection_count(), 3, "marker layer tracks spawn/remove/visibility")
	assert_true(layer.is_processing(), "marker layer processes while displayed")
	layer.set_display_enabled(false)
	assert_false(layer.is_processing(), "hidden markers disable process")
	layer.set_auto_process(false)
	layer.set_display_enabled(true)
	assert_false(layer.is_processing(), "paused markers stay disabled")
	layer.set_auto_process(true)
	assert_true(layer.is_processing(), "resumed markers re-enable process")
	layer.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(_signal_connections(world, &"entity_spawned"), 0, "marker signals cleaned up")


func test_relic_layer_clear_disables_process() -> void:
	var layer := RelicPickupVisualLayer.new()
	add_root_node(layer)
	layer.set_auto_process(true)
	layer.clear()
	assert_false(layer.is_processing(), "cleared relic layer stops processing")
	layer.queue_free()
	await get_scene_tree().process_frame
