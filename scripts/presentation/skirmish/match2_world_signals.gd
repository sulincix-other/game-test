extends RefCounted
## Authoritative world signal handlers for [SkirmishMatch].
## Projects world events into HUD state, feedback, territory/relic views,
## stats tracking and match-over presentation. Gameplay authority remains in
## SkirmishWorld; handlers only react to emitted results.

const ORDER_PRESENTER: GDScript = preload("res://scripts/presentation/skirmish/match_order_presenter.gd")
const QUERIES: GDScript = preload("res://scripts/presentation/skirmish/match_presentation_queries.gd")

var _match: Node3D = null
var _hud_refresh_queued: bool = false
var _territory_refresh_queued: bool = false


func setup(match_node: Node3D) -> void:
	_match = match_node


## Spectated AI matches emit many events per frame: rebuild the HUD at most once
## per frame, after the simulation tick that caused them.
func _request_coalesced_hud_refresh() -> void:
	if _hud_refresh_queued:
		return
	_hud_refresh_queued = true
	_run_coalesced_hud_refresh.call_deferred()


func _run_coalesced_hud_refresh() -> void:
	_hud_refresh_queued = false
	if _match != null and is_instance_valid(_match) and _match.is_inside_tree():
		_match._refresh_hud(false)


func _mark_progression_dirty() -> void:
	if _match != null and is_instance_valid(_match) and _match.has_method("_mark_progression_dirty"):
		_match._mark_progression_dirty()


## AI-only / spectator views have no human HUD or minimap: skip all HUD-bound
## projections and feedback while keeping world/3D visuals and results.
func _hud_active() -> bool:
	if _match == null or not is_instance_valid(_match):
		return false
	if _match.has_method("has_local_human_viewer"):
		return bool(_match.call("has_local_human_viewer"))
	return not bool(_match.get("_spectator_mode"))


func on_resources_changed(player_id: int, wood: int, stone: int, gold: int) -> void:
	if not _hud_active():
		return
	if player_id != int(_match.LOCAL_PLAYER_ID):
		return
	var resources: Dictionary = {
		"wood": wood, "stone": stone, "gold": gold,
		"food": int(_match._resources.get("food", 0)),
	}
	_match._resources = resources
	_match._hud.update_resources(wood, stone, gold, int(resources["food"]))
	_match._update_build_hint()
	_mark_progression_dirty()


func on_food_changed(player_id: int, food: int) -> void:
	if not _hud_active():
		return
	if player_id != int(_match.LOCAL_PLAYER_ID):
		return
	_match._resources["food"] = food
	_match._hud.update_food(food)
	_match._update_build_hint()
	_mark_progression_dirty()


func on_population_changed(player_id: int, used: int, cap: int) -> void:
	if not _hud_active():
		return
	if player_id != int(_match.LOCAL_PLAYER_ID):
		return
	_match._population = {"used": used, "cap": cap}
	_match._hud.update_population(used, cap)
	_mark_progression_dirty()


func on_rally_point_changed(_building_entity_id: int, _rally_point: Vector3) -> void:
	if not _hud_active():
		return
	_match._refresh_rally_marker()


func on_world_feedback(player_id: int, message: String, is_error: bool) -> void:
	if not _hud_active():
		return
	if player_id != int(_match.LOCAL_PLAYER_ID) and player_id != 0:
		return
	if bool(_match._match_over):
		return
	_match._hud.show_feedback(message, is_error)
	log_feedback_message(message)


func on_feedback(message: String, is_error: bool) -> void:
	if not _hud_active():
		return
	if bool(_match._match_over) and is_error:
		return
	_match._hud.show_feedback(message, is_error)
	log_feedback_message(message)


func log_feedback_message(message: String) -> void:
	if _match._combat_log_provider == null:
		return
	var clean: String = message.strip_edges()
	if clean.is_empty() or clean == String(_match._last_logged_feedback):
		return
	_match._last_logged_feedback = clean
	_match._combat_log_provider.add_entry(clean, CombatLogProvider.CATEGORY_GENERAL)
	sync_combat_log()


func sync_combat_log() -> void:
	if _match._hud == null or _match._combat_log_provider == null:
		return
	var recent: Array[Dictionary] = _match._combat_log_provider.get_recent(
		int(_match.HUD_MAX_COMBAT_LOG_ENTRIES)
	)
	_match._hud.update_combat_log(recent)


func on_entity_spawned(entity: Variant) -> void:
	if not _hud_active():
		return
	if _match._stats_tracker != null:
		_match._stats_tracker.record_entity_spawned(entity)
	if entity_owner_player_id(entity) == int(_match.LOCAL_PLAYER_ID):
		_match._update_build_hint()


func on_entity_removed(entity_id: int) -> void:
	if not _hud_active():
		return
	if _match._stats_tracker != null:
		_match._stats_tracker.record_entity_removed(entity_id)
	var had_selection: int = (
		int(_match._selection.get_count()) if _match._selection != null else 0
	)
	if _match._selection != null:
		_match._selection.prune_invalid()
	_match._sync_garrison_aura_layer()
	# Mass-battle deaths must not force a full train/menu HUD rebuild per unit:
	# only refresh immediately when the selection actually changed (selected
	# entity died); population changes arrive through population_changed and
	# the periodic HUD refresh covers the rest.
	var has_selection: int = (
		int(_match._selection.get_count()) if _match._selection != null else 0
	)
	if has_selection != had_selection:
		_request_coalesced_hud_refresh()


func on_site_owner_changed(
	_site_id: StringName, _owner_team: int, _capturing_team: int
) -> void:
	_request_coalesced_territory_refresh()


func on_site_contested_changed(_site_id: StringName, _contested: bool) -> void:
	_request_coalesced_territory_refresh()


func _request_coalesced_territory_refresh() -> void:
	if _territory_refresh_queued:
		return
	_territory_refresh_queued = true
	_run_coalesced_territory_refresh.call_deferred()


func _run_coalesced_territory_refresh() -> void:
	_territory_refresh_queued = false
	if _match != null and is_instance_valid(_match) and _match.is_inside_tree():
		refresh_territory_views()


func on_score_changed(_team_id: int, _score: float) -> void:
	# Integer score ticks happen every second per team: the territory HUD panel
	# refreshes itself from match_score_changed, while terrain markers and the
	# minimap only depend on site ownership/capture state. Skip rebuilding the
	# 3D landmark layer and minimap blips just to bump a score label.
	pass


func refresh_territory_views() -> void:
	_match._configure_territory_visuals()
	if not _hud_active():
		return
	if _match._hud != null:
		_match._hud.refresh_territory_hud()
	_match._refresh_minimap()


func entity_owner_player_id(entity: Variant) -> int:
	return QUERIES.entity_owner_player_id(entity)


func resolve_entity_owner_player_id(entity_id: int) -> int:
	if entity_id <= 0 or _match._world == null or not is_instance_valid(_match._world):
		return -1
	var raw_entity: Variant = _match._world_call(&"get_entity_by_id", [entity_id])
	return entity_owner_player_id(raw_entity)


func on_building_completed(building: Variant) -> void:
	if not _hud_active():
		return
	if _match._stats_tracker != null:
		_match._stats_tracker.record_building_completed(building)
	if bool(_match._match_over):
		return
	# Only the local player's own completions toast, enter the log and rebuild
	# the HUD: AI activity must never stall the local player's frame.
	if entity_owner_player_id(building) != int(_match.LOCAL_PLAYER_ID):
		return
	var display_name: String = "Building"
	if building != null and is_instance_valid(building):
		display_name = str(building.call("get_display_name"))
	_match._hud.show_feedback("%s completed." % display_name, false)
	log_feedback_message("%s completed." % display_name)
	_mark_progression_dirty()
	_request_coalesced_hud_refresh()


func on_unit_trained(unit: Variant) -> void:
	if not _hud_active():
		return
	if _match._stats_tracker != null:
		_match._stats_tracker.record_unit_trained(unit)
	if entity_owner_player_id(unit) == int(_match.LOCAL_PLAYER_ID) and _match._is_military_tutorial_unit(unit):
		_match._tutorial_military_trained = int(_match._tutorial_military_trained) + 1
	if bool(_match._match_over):
		return
	# Enemy/AI training never toasts, logs or rebuilds the local player's HUD.
	if entity_owner_player_id(unit) != int(_match.LOCAL_PLAYER_ID):
		return
	var display_name: String = "Unit"
	if unit != null and is_instance_valid(unit):
		display_name = str(unit.call("get_display_name"))
	_match._hud.show_feedback("%s trained." % display_name, false)
	log_feedback_message("%s trained." % display_name)
	_request_coalesced_hud_refresh()


func on_unit_converted(unit: Variant, _from_player_id: int, _to_player_id: int, _duration_seconds: float) -> void:
	if not _hud_active():
		return
	if _match._stats_tracker != null:
		_match._stats_tracker.record_unit_owner_changed(unit, entity_owner_player_id(unit))
	handle_unit_owner_changed(unit)


func on_unit_conversion_reverted(unit: Variant, _to_player_id: int) -> void:
	if not _hud_active():
		return
	if _match._stats_tracker != null:
		_match._stats_tracker.record_unit_owner_changed(unit, entity_owner_player_id(unit))
	handle_unit_owner_changed(unit)


## Drops selected units the local player no longer owns and refreshes panels.
## Team-color visuals are re-tinted by SkirmishUnitEntity.set_owner_player_id.
func handle_unit_owner_changed(_unit: Variant) -> void:
	if not _hud_active():
		return
	if bool(_match._match_over) or _match._selection == null:
		return
	for selected: Variant in _match._selection.get_selected():
		if selected == null or not is_instance_valid(selected):
			continue
		if StringName(str(selected.call("get_entity_kind"))) != &"unit":
			continue
		if int(selected.get("owner_player_id")) != int(_match.LOCAL_PLAYER_ID):
			_match._selection.deselect(selected)
	_match._selection.prune_invalid()
	_match._refresh_selection_card()
	_match._sync_train_panel(true)
	_match._sync_worker_panel(true)
	_match._refresh_minimap()


func on_match_ended(winner_player_id: int) -> void:
	if bool(_match._match_over):
		return
	_match._match_over = true
	_match._winner_player_id = winner_player_id
	if bool(_match._spectator_mode) and _match._spectator_banner != null and is_instance_valid(_match._spectator_banner):
		_match._spectator_banner.visible = false
	if _match._input_controller != null:
		_match._input_controller.set_commands_enabled(false)
	if _match._hero_controller != null and _match._hero_controller.is_hero_mode_active():
		_match._hero_controller.exit_hero_mode(&"match_over")
	if _match._build_placer != null:
		_match._build_placer.cancel(false)
	if _match._selection != null:
		_match._selection.clear()
	if _match._rally_marker != null:
		_match._rally_marker.hide_marker()
	if _match._carry_indicators != null:
		_match._carry_indicators.clear_all()
	if _match._world_health_bars != null and is_instance_valid(_match._world_health_bars):
		_match._world_health_bars.set_auto_process(false)
		_match._world_health_bars.set_display_enabled(false)
		_match._world_health_bars.clear_all()
	if _match._garrison_aura_layer != null and is_instance_valid(_match._garrison_aura_layer):
		_match._garrison_aura_layer.clear()
	if _match._income_aura_layer != null and is_instance_valid(_match._income_aura_layer):
		_match._income_aura_layer.clear()
	if _match._relic_visual_layer != null and is_instance_valid(_match._relic_visual_layer):
		_match._relic_visual_layer.clear()
	_match._train_panel_signature = "0"
	_match._selected_building_for_train = null
	_match._worker_panel_presenter.reset_signature()
	var hud: SkirmishHud = _match._hud as SkirmishHud
	hud.set_build_mode_active(&"")
	hud.set_build_menu_available(false)
	hud.set_build_hint("Skirmish complete — press Enter to skirmish again.")
	hud.show_feedback("", false)
	hud.clear_selection_summary()
	hud.set_selection_chips([], 0)
	hud.show_train_options(null)
	hud.show_worker_actions([], [])
	hud.close_research_panel()
	hud.set_combat_log_open(false)
	if hud.has_method("set_ai_only_view"):
		hud.set_ai_only_view(false)
	hud.set_hud_visible(true)
	if _match._pause_menu != null:
		_match._pause_menu.set_surrender_available(false)
	hud.show_match_result(build_match_result_snapshot())
	_match._refresh_guided_tutorial(true)


## Builds the rich result snapshot from authoritative world result state plus
## tracked presentation stats. Safe against legacy/stub worlds missing getters.
func build_match_result_snapshot() -> Dictionary:
	var map: TestValleyMap = _match._map as TestValleyMap
	var map_definition: MapDefinition = map.definition if map != null else null
	var snapshot: Dictionary = SkirmishMatchResultAdapter.build_snapshot(
		_match._world,
		_match._stats_tracker,
		map_definition,
		_match._nation_display_name(_match._player_nation_id),
		int(_match._winner_player_id),
		int(_match.LOCAL_PLAYER_ID)
	)
	if bool(_match._spectator_mode):
		var winner_id: int = int(snapshot.get("winner_player_id", _match._winner_player_id))
		var display_name: String = ""
		if (
			winner_id > 0 and _match._world != null and is_instance_valid(_match._world)
			and _match._world.has_method("get_player_display_name")
		):
			display_name = str(_match._world_call(&"get_player_display_name", [winner_id])).strip_edges()
		if winner_id > 0 and display_name.is_empty():
			display_name = "AI %d" % winner_id
		snapshot["spectator"] = true
		snapshot["winner_name"] = display_name
		snapshot["local_player_id"] = 0
		snapshot["local_team"] = 0
		snapshot["tracked_stats"] = {}
		snapshot["nation"] = "AI vs AI"
		snapshot["hero"] = ""
	return snapshot


func local_team_id() -> int:
	return SkirmishMatchResultAdapter.local_team_id(_match._world, int(_match.LOCAL_PLAYER_ID))


func player_team_id(player_id: int) -> int:
	return SkirmishMatchResultAdapter.player_team_id(_match._world, player_id)


func on_hero_relic_changed(_player_id: int, _relic_id: StringName, _position: Vector3) -> void:
	_match._refresh_relic_visuals()
	if _hud_active():
		_match._refresh_minimap()


## 15 s dropped-relic location ping for every player's minimap.
func on_relic_drop_ping(_player_id: int, _relic_id: StringName, position: Vector3) -> void:
	if not _hud_active() or not position.is_finite() or bool(_match._match_over):
		return
	var minimap: SkirmishMinimap = _match.get_minimap()
	if minimap != null:
		minimap.add_ping(
			position, SkirmishMinimap.COLOR_PING_RELIC,
			SkirmishMinimap.PING_RELIC_DURATION, &"relic"
		)


func on_hero_died(player_id: int, _hero_id: StringName) -> void:
	if not _hud_active():
		return
	if player_id != int(_match.LOCAL_PLAYER_ID) or bool(_match._match_over):
		return
	_request_coalesced_hud_refresh()


func on_hero_spawned(player_id: int, _hero: Variant) -> void:
	if not _hud_active():
		return
	if _match._stats_tracker != null:
		_match._stats_tracker.record_hero_spawned(player_id)
	if player_id != int(_match.LOCAL_PLAYER_ID) or bool(_match._match_over):
		return
	_request_coalesced_hud_refresh()


func on_hero_skill_used(payload: Dictionary) -> void:
	if not _hud_active():
		return
	var player_id: int = int(payload.get("player_id", _match.LOCAL_PLAYER_ID))
	if player_id == int(_match.LOCAL_PLAYER_ID):
		_match._tutorial_hero_skill_used = true
	if bool(_match._match_over):
		return
	if player_id != int(_match.LOCAL_PLAYER_ID):
		return
	_request_coalesced_hud_refresh()


func on_hero_mount_changed(player_id: int, _mounted: bool) -> void:
	if not _hud_active():
		return
	if player_id == int(_match.LOCAL_PLAYER_ID):
		_match._tutorial_hero_skill_used = true
	if player_id != int(_match.LOCAL_PLAYER_ID) or bool(_match._match_over):
		return
	_request_coalesced_hud_refresh()


func on_worker_specialized(worker: Variant, _specialization_id: StringName) -> void:
	if not _hud_active() or bool(_match._match_over):
		return
	if entity_owner_player_id(worker) != int(_match.LOCAL_PLAYER_ID):
		return
	_match._refresh_hud(true)


func on_research_started(player_id: int, _tech_id: StringName) -> void:
	if not _hud_active():
		return
	if player_id != int(_match.LOCAL_PLAYER_ID) or bool(_match._match_over):
		return
	_mark_progression_dirty()
	_request_coalesced_hud_refresh()


func on_research_completed(player_id: int, _tech_id: StringName) -> void:
	if not _hud_active():
		return
	if player_id != int(_match.LOCAL_PLAYER_ID) or bool(_match._match_over):
		return
	_match._selection_presenter.invalidate_counter_cache()
	_mark_progression_dirty()
	_request_coalesced_hud_refresh()


func on_age_advance_started(player_id: int, _target_age_id: StringName) -> void:
	if not _hud_active():
		return
	if player_id != int(_match.LOCAL_PLAYER_ID) or bool(_match._match_over):
		return
	_mark_progression_dirty()
	_request_coalesced_hud_refresh()


func on_age_advanced(player_id: int, _previous_age_id: StringName, _new_age_id: StringName) -> void:
	if not _hud_active():
		return
	if player_id != int(_match.LOCAL_PLAYER_ID) or bool(_match._match_over):
		return
	_match._selection_presenter.invalidate_counter_cache()
	_mark_progression_dirty()
	_request_coalesced_hud_refresh()


func on_building_upgraded(building: Variant, _previous_id: StringName, _new_id: StringName) -> void:
	if not _hud_active() or bool(_match._match_over):
		return
	if building != null and typeof(building) == TYPE_OBJECT and is_instance_valid(building):
		if int(building.get("owner_player_id")) != int(_match.LOCAL_PLAYER_ID):
			return
	_mark_progression_dirty()
	_request_coalesced_hud_refresh()


func on_garrison_alarm_changed(player_id: int, _host_ids: Array[int], _active: bool) -> void:
	if not _hud_active():
		return
	if bool(_match._spectator_mode):
		_request_coalesced_hud_refresh()
	elif player_id == int(_match.LOCAL_PLAYER_ID):
		_request_coalesced_hud_refresh()
	_match._sync_garrison_aura_layer()


func on_under_attack_alert(
	player_id: int, entity_id: int, position: Vector3, severity: StringName
) -> void:
	if not _hud_active():
		return
	ORDER_PRESENTER.show_under_attack_alert(
		_match._world, _match._hud, bool(_match._match_over), int(_match.LOCAL_PLAYER_ID),
		player_id, entity_id, position, severity
	)


## Own-unit morale transitions surface as feedback toasts (rout/recovery only).
func on_unit_morale_changed(payload: Dictionary) -> void:
	if not _hud_active():
		return
	if int(payload.get("owner_player_id", 0)) != int(_match.LOCAL_PLAYER_ID):
		return
	var became_routed: bool = bool(payload.get("became_routed", false))
	var recovered: bool = bool(payload.get("recovered", false))
	if not became_routed and not recovered:
		return
	var unit_id: int = int(payload.get("entity_id", payload.get("unit_id", 0)))
	var unit: Variant = _match._world_call(&"get_unit_by_id", [unit_id])
	var label: String = "Unit"
	if unit != null and unit is Object and is_instance_valid(unit as Object) and (unit as Object).has_method("get_display_name"):
		label = str((unit as Object).call("get_display_name")).strip_edges()
	if became_routed:
		_match._hud.show_feedback("%s routed — falling back to recover!" % label, true)
	elif recovered:
		_match._hud.show_feedback("%s recovered from rout." % label, false)
	_request_coalesced_hud_refresh()
