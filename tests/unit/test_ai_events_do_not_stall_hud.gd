extends "res://tests/framework/test_case.gd"
## AI activity must not rebuild the local player's HUD (it froze the frame the
## AI acted in); spectated matches coalesce rebuilds to one per frame.

const SIGNALS_SCRIPT: GDScript = preload("res://scripts/presentation/skirmish/match2_world_signals.gd")


class StubMatch extends Node3D:
	const LOCAL_PLAYER_ID: int = 1
	var _match_over: bool = false
	var _spectator_mode: bool = false
	var _stats_tracker: Variant = null
	var refreshes: int = 0
	var last_force: bool = true
	func _refresh_hud(force: bool) -> void:
		refreshes += 1
		last_force = force
	func _sync_garrison_aura_layer() -> void: pass
	func _is_military_tutorial_unit(_unit: Variant) -> bool: return false


class StubEntity extends Node3D:
	var owner_player_id: int = 0


func _emit_ai_events(handler: RefCounted, entity: StubEntity) -> void:
	handler.on_unit_trained(entity)
	handler.on_building_completed(entity)
	handler.on_worker_specialized(entity, &"worker.miner")
	handler.on_garrison_alarm_changed(entity.owner_player_id, [] as Array[int], true)


func test_enemy_events_skip_the_local_hud() -> void:
	var stub := StubMatch.new()
	add_root_node(stub)
	var enemy := StubEntity.new()
	enemy.owner_player_id = 2
	add_root_node(enemy)
	var handler: RefCounted = SIGNALS_SCRIPT.new()
	handler.setup(stub)
	_emit_ai_events(handler, enemy)
	await get_scene_tree().process_frame
	assert_eq(stub.refreshes, 0, "AI events never rebuild the local HUD")
	enemy.owner_player_id = 1
	handler.on_worker_specialized(enemy, &"worker.miner")
	assert_eq(stub.refreshes, 1, "own events still refresh immediately")


func test_spectator_refresh_is_coalesced() -> void:
	var stub := StubMatch.new()
	stub._spectator_mode = true
	add_root_node(stub)
	var unit := StubEntity.new()
	unit.owner_player_id = 2
	add_root_node(unit)
	var handler: RefCounted = SIGNALS_SCRIPT.new()
	handler.setup(stub)
	_emit_ai_events(handler, unit)
	assert_eq(stub.refreshes, 0, "refresh is deferred out of the simulation tick")
	await get_scene_tree().process_frame
	assert_eq(stub.refreshes, 1, "many events cause one refresh")


func test_coalesced_event_refresh_is_not_forced_full_rebuild() -> void:
	var stub := StubMatch.new()
	stub._spectator_mode = true
	add_root_node(stub)
	var unit := StubEntity.new()
	unit.owner_player_id = 2
	add_root_node(unit)
	var handler: RefCounted = SIGNALS_SCRIPT.new()
	handler.setup(stub)
	handler.on_unit_trained(unit)
	assert_eq(stub.refreshes, 0, "coalesced event does not refresh in the signal tick")
	await get_scene_tree().process_frame
	assert_eq(stub.refreshes, 1, "coalesced refresh runs once")
	assert_false(stub.last_force, "coalesced event refresh does not force minimap/all panels")
