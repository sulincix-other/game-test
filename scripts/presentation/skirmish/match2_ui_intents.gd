extends RefCounted
## HUD/selection/build/cancel/upgrade/hero/garrison/transport/order intents for
## [SkirmishMatch]. Translates presentation inputs into validated world requests
## or presenter calls; the authoritative world owns cost, ownership and state.

const ORDER_PRESENTER: GDScript = preload("res://scripts/presentation/skirmish/match_order_presenter.gd")

var _match: Node3D = null


func setup(match_node: Node3D) -> void:
	_match = match_node


func on_selection_changed() -> void:
	if bool(_match._match_over):
		return
	_match._refresh_guided_tutorial(true)
	_match._refresh_selection_card()
	_match._sync_train_panel(true)
	_match._sync_worker_panel(true)
	_match._refresh_rally_marker()
	_match._refresh_minimap()
	sync_garrison_aura_layer()
	sync_income_aura_layer()
	if (
		_match._build_placer != null and _match._build_placer.is_active()
		and _match._selection.get_owned_worker_ids(int(_match.LOCAL_PLAYER_ID)).is_empty()
	):
		_match._build_placer.cancel(false)
		_match._hud.show_feedback("Placement cancelled — no Worker selected.", true)
	_match._update_build_hint()
	_match._mark_progression_dirty()


func on_build_button_pressed(building_id: StringName) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or _match._input_controller == null:
		return
	if _match._build_placer.is_active() and _match._build_placer.get_active_building_id() == building_id:
		_match._build_placer.cancel()
		return
	var started: bool = _match._input_controller.begin_build_placement(building_id)
	if not started:
		_match._hud.set_build_mode_active(&"")
	_match._update_build_hint()


func on_placement_mode_changed(active: bool, building_id: StringName) -> void:
	_match._hud.set_build_mode_active(building_id if active else &"")
	_match._update_build_hint()


func on_wall_line_placed(result: Dictionary) -> void:
	if bool(_match._match_over):
		return
	if int(result.get("placed_count", 0)) <= 0:
		return
	_match._refresh_hud(true)


func on_placement_succeeded(building: Variant, building_id: StringName) -> void:
	if bool(_match._match_over):
		return
	var display_name: String = _match._building_display_name(building_id)
	if building != null and is_instance_valid(building):
		display_name = str(building.call("get_display_name"))
	_match._hud.show_feedback("Construction site placed: %s. Workers assigned." % display_name, false)
	_match._refresh_hud(true)


func on_train_button_pressed(unit_id: StringName) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or _match._selection == null or unit_id == &"":
		return
	# One click = one train request per selected own constructed building that
	# actually trains this unit; other selected categories are untouched.
	var buildings: Array = _match._selection.get_owned_training_buildings(
		int(_match.LOCAL_PLAYER_ID), unit_id
	)
	if buildings.is_empty():
		_match._hud.show_feedback("Select a constructed building that trains this unit.", true)
		return
	var attempted: int = 0
	var success_count: int = 0
	var first_failure_reason: StringName = &"cannot_train"
	var failure_recorded: bool = false
	for building: Variant in buildings:
		if building == null or typeof(building) != TYPE_OBJECT or not is_instance_valid(building):
			continue
		attempted += 1
		var raw: Variant = _match._world_call(
			&"request_train", [int(_match.LOCAL_PLAYER_ID), int(building.entity_id), unit_id]
		)
		var ok: bool = false
		var reason: StringName = &"cannot_train"
		if raw is Dictionary:
			var result: Dictionary = raw as Dictionary
			ok = bool(result.get("ok", false))
			reason = StringName(result.get("reason", &"ok" if ok else &"cannot_train"))
		if ok:
			success_count += 1
		elif not failure_recorded:
			failure_recorded = true
			first_failure_reason = reason
	if success_count > 0:
		var display_name: String = _match._unit_display_name(unit_id)
		if attempted <= 1:
			_match._hud.show_feedback("Training %s." % display_name, false)
		elif success_count == attempted:
			_match._hud.show_feedback("Training %s in %d buildings." % [display_name, success_count], false)
		else:
			_match._hud.show_feedback(
				"Training %s in %d of %d buildings." % [display_name, success_count, attempted], false
			)
	else:
		_match._hud.show_feedback(SkirmishHudFormat.describe_reason(first_failure_reason), true)
	_match._refresh_hud(true)


func on_drill_button_pressed(building_entity_id: int, unit_id: StringName) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or _match._selection == null:
		return
	var worker: Variant = _match._first_selected_own_worker()
	if worker == null:
		_match._hud.show_feedback("Select your own Worker first.", true)
		return
	var before_feedback: String = _match._hud.get_feedback_text()
	var raw: Variant = _match._world_call(&"request_drill_worker", [
		int(_match.LOCAL_PLAYER_ID), int(worker.get("entity_id")), building_entity_id, unit_id,
	])
	var ok: bool = false
	var reason: StringName = &"cannot_train"
	if raw is Dictionary:
		var result: Dictionary = raw as Dictionary
		ok = bool(result.get("ok", false))
		reason = StringName(result.get("reason", &"ok" if ok else &"cannot_train"))
	# The world emits its own feedback toast; only add a fallback when it did not.
	if _match._hud.get_feedback_text() == before_feedback and (ok or _match._hud.get_feedback_text().is_empty()):
		if ok:
			_match._hud.show_feedback("Drill started: %s." % _match._unit_display_name(unit_id), false)
		else:
			_match._hud.show_feedback(SkirmishHudFormat.describe_reason(reason), true)
	if ok and _match._selection != null:
		# The consumed Worker is queue_free'd by the world; drop it from the
		# selection now so the Worker panel hides on this same frame.
		_match._selection.deselect(worker)
	if _match._selection != null:
		_match._selection.prune_invalid()
	_match._refresh_hud(true)


func on_focus_button_pressed() -> void:
	_match.focus_on_selection()


func on_hud_toggle_button_pressed() -> void:
	_match.toggle_hud()


func on_specialize_button_pressed(specialization_id: StringName) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or _match._selection == null:
		return
	var worker: Variant = _match._first_selected_own_worker()
	if worker == null:
		_match._hud.show_feedback("Select your own Worker first.", true)
		return
	var before_feedback: String = _match._hud.get_feedback_text()
	var raw: Variant = _match._world_call(&"request_specialize_worker", [
		int(_match.LOCAL_PLAYER_ID), int(worker.get("entity_id")), specialization_id,
	])
	var ok: bool = false
	var reason: StringName = &"unknown_specialization"
	if raw is Dictionary:
		var result: Dictionary = raw as Dictionary
		ok = bool(result.get("ok", false))
		reason = StringName(result.get("reason", &"ok" if ok else &"unknown_specialization"))
	if _match._hud.get_feedback_text() == before_feedback and (ok or _match._hud.get_feedback_text().is_empty()):
		if ok:
			_match._hud.show_feedback(
				"Worker specialized as %s." % _match._specialization_display_name(specialization_id), false
			)
		else:
			_match._hud.show_feedback(SkirmishHudFormat.describe_reason(reason), true)
	_match._refresh_hud(true)


func on_age_advance_requested() -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over):
		return
	var result: Variant = _match._world_call(&"request_advance_age", [int(_match.LOCAL_PLAYER_ID)])
	if not (result is Dictionary):
		_match._on_feedback("Cannot advance age.", true)
	_match._refresh_hud(true)


func on_research_requested(tech_id: StringName) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or tech_id == &"":
		return
	var result: Variant = _match._world_call(&"request_research", [int(_match.LOCAL_PLAYER_ID), tech_id])
	if not (result is Dictionary):
		_match._on_feedback("Cannot research that technology.", true)
	_match._refresh_hud(true)


func on_upgrade_option_requested(building_entity_id: int, target_id: StringName = &"") -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or building_entity_id <= 0:
		return
	var args: Array = [int(_match.LOCAL_PLAYER_ID), building_entity_id]
	if target_id != &"" and world_accepts_upgrade_target():
		args.append(target_id)
	var result: Variant = _match._world_call(&"request_upgrade_building", args)
	if not (result is Dictionary):
		_match._on_feedback("Cannot upgrade that building.", true)
	_match._refresh_hud(true)


## Cancel / refund / repair lifecycle intents: the authoritative world validates
## ownership, state and costs, emits contextual feedback and updates the HUD.
func on_cancel_construction_requested(building_entity_id: int) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or building_entity_id <= 0:
		return
	_match._world_call(&"request_cancel_construction", [int(_match.LOCAL_PLAYER_ID), building_entity_id])
	if _match._selection != null:
		_match._selection.prune_invalid()
	_match._refresh_hud(true)


func on_cancel_production_requested(building_entity_id: int, index: int = -1) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or building_entity_id <= 0:
		return
	_match._world_call(&"request_cancel_production", [int(_match.LOCAL_PLAYER_ID), building_entity_id, index])
	_match._refresh_hud(true)


func on_cancel_research_requested(tech_id: StringName) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or tech_id == &"":
		return
	_match._world_call(&"request_cancel_research", [int(_match.LOCAL_PLAYER_ID), tech_id])
	_match._refresh_hud(true)


func on_cancel_upgrade_requested(building_entity_id: int) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or building_entity_id <= 0:
		return
	_match._world_call(&"request_cancel_upgrade", [int(_match.LOCAL_PLAYER_ID), building_entity_id])
	_match._refresh_hud(true)


func on_repair_requested(building_entity_id: int) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or building_entity_id <= 0 or _match._selection == null:
		return
	var worker_ids: Array[int] = []
	for raw_id: Variant in _match._selection.get_owned_worker_ids(int(_match.LOCAL_PLAYER_ID)):
		worker_ids.append(int(raw_id))
	_match._world_call(&"request_repair", [int(_match.LOCAL_PLAYER_ID), worker_ids, building_entity_id])
	_match._refresh_hud(true)


## Town Center Hero tab recall request: the server validates the fallen hero,
## completed Town Center, space and cost and deducts atomically. Success
## feedback arrives through the world `feedback` signal.
func on_hero_recall_requested() -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over):
		return
	var raw: Variant = _match._world_call(&"request_recall_hero", [int(_match.LOCAL_PLAYER_ID)])
	if not (raw is Dictionary):
		_match._hud.show_feedback(SkirmishHudFormat.describe_reason(&"town_center_required"), true)
		return
	var result: Dictionary = raw as Dictionary
	if not bool(result.get("ok", false)):
		var reason: StringName = StringName(str(result.get("reason", &"")))
		_match._hud.show_feedback(SkirmishHudFormat.describe_reason(reason), true)
	_match._refresh_hud(true)


## Garrison tab tile: forwards selected host ids to the authoritative world.
func on_garrison_alarm_requested(building_ids: Array[int]) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or _match._world == null or not is_instance_valid(_match._world):
		return
	if not _match._world.has_method("request_garrison_alarm"):
		return
	_match._world.call("request_garrison_alarm", int(_match.LOCAL_PLAYER_ID), building_ids, -1)
	_match._refresh_hud(true)
	sync_garrison_aura_layer()


## Releases all occupants from the selected garrison building.
func on_garrison_release_requested(building_entity_id: int) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or _match._world == null or not is_instance_valid(_match._world):
		return
	if not _match._world.has_method("request_release_garrison_occupants"):
		return
	_match._world.call(
		"request_release_garrison_occupants", int(_match.LOCAL_PLAYER_ID), building_entity_id
	)
	_match._refresh_hud(true)
	sync_garrison_aura_layer()


## AoE-style transport "Unload All" tile: lands all passengers at the nearest
## safe shore/dock/ford through the authoritative world.
func on_ship_unload_requested(ship_entity_id: int) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or _match._world == null or not is_instance_valid(_match._world):
		return
	if not _match._world.has_method("request_ship_unload"):
		return
	_match._world.call("request_ship_unload", int(_match.LOCAL_PLAYER_ID), ship_entity_id)
	_match._refresh_hud(true)


## Hero tab skill press: the authoritative world validates cooldown, range and
## targets and applies the effect; success feedback arrives via `feedback`.
## Zero target position/direction lets the world aim Hawkeye Volley 8 m ahead
## of the hero.
func on_hero_skill_requested(ability_id: StringName) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or ability_id == &"":
		return
	var raw: Variant = _match._world_call(&"request_hero_skill", [
		int(_match.LOCAL_PLAYER_ID), ability_id, Vector3.ZERO, Vector3.ZERO,
	])
	if not (raw is Dictionary):
		_match._hud.show_feedback(SkirmishHudFormat.describe_reason(&"unknown_skill"), true)
		_match._refresh_hud(true)
		return
	var result: Dictionary = raw as Dictionary
	if not bool(result.get("ok", false)):
		var reason: StringName = StringName(str(result.get("reason", &"")))
		_match._hud.show_feedback(SkirmishHudFormat.describe_reason(reason), true)
	_match._refresh_hud(true)


## Selection-only aura rings: hidden unless an own completed host is selected.
func sync_garrison_aura_layer() -> void:
	if _match._garrison_aura_layer == null or not is_instance_valid(_match._garrison_aura_layer):
		return
	if bool(_match._match_over) or _match._selection == null or _match._world == null:
		_match._garrison_aura_layer.clear()
		return
	_match._garrison_aura_layer.sync_from_world(
		_match._world, _match._selection.get_selected(), int(_match.LOCAL_PLAYER_ID)
	)


func sync_income_aura_layer() -> void:
	if _match._income_aura_layer == null or not is_instance_valid(_match._income_aura_layer):
		return
	if bool(_match._match_over) or _match._selection == null or _match._world == null or not is_instance_valid(_match._world):
		_match._income_aura_layer.clear()
		return
	_match._income_aura_layer.sync_from_world(
		_match._world, _match._selection.get_selected(), int(_match.LOCAL_PLAYER_ID)
	)


func refresh_relic_visuals() -> void:
	if _match._relic_visual_layer == null or not is_instance_valid(_match._relic_visual_layer):
		return
	if bool(_match._match_over) or _match._world == null or not is_instance_valid(_match._world):
		_match._relic_visual_layer.clear()
		return
	_match._relic_visual_layer.sync_from_world(_match._world, int(_match.LOCAL_PLAYER_ID))


## Legacy entry point (one-argument upgrade requests always pick the primary
## option). Kept so existing callers and tests keep working.
func on_upgrade_requested(building_entity_id: int) -> void:
	on_upgrade_option_requested(building_entity_id, &"")


## True when the world accepts the optional target_id third argument (the
## multi-option contract exposes get_upgrade_options alongside it).
func world_accepts_upgrade_target() -> bool:
	if _match._world == null or not is_instance_valid(_match._world):
		return false
	if _match._world.has_method(&"get_upgrade_options"):
		return true
	for raw_info: Variant in _match._world.get_method_list():
		if not (raw_info is Dictionary):
			continue
		var info: Dictionary = raw_info as Dictionary
		if StringName(str(info.get("name", ""))) != &"request_upgrade_building":
			continue
		var args: Variant = info.get("args", [])
		return args is Array and (args as Array).size() >= 3
	return false


func on_combat_log_toggled(_open: bool) -> void:
	_match._sync_combat_log()


func on_research_panel_toggled(_open: bool) -> void:
	_match._sync_progression()


func on_hud_order_mode_requested(mode: StringName) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or _match._input_controller == null:
		return
	_match._input_controller.begin_command_mode(mode)
	_match._refresh_hud(true)


func on_hud_formation_selected(formation: StringName) -> void:
	if bool(_match._spectator_mode):
		return
	if ORDER_PRESENTER.apply_formation(
		_match._world, _match._selection, _match._hud, bool(_match._match_over),
		int(_match.LOCAL_PLAYER_ID), formation
	):
		_match._refresh_hud(true)


func on_hud_stance_selected(stance: StringName) -> void:
	if bool(_match._spectator_mode):
		return
	if ORDER_PRESENTER.apply_stance(
		_match._world, _match._selection, _match._hud, bool(_match._match_over),
		int(_match.LOCAL_PLAYER_ID), stance
	):
		_match._refresh_hud(true)


func on_hud_order_stop_requested() -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._match_over) or _match._input_controller == null:
		return
	_match._input_controller.handle_stop()
	_match._refresh_hud(true)


func on_hud_queue_cancel_index_requested(index: int) -> void:
	cancel_or_clear_queue(false, index)


func on_hud_queue_cancel_last_requested() -> void:
	cancel_or_clear_queue(false, -1)


func on_hud_queue_clear_requested() -> void:
	cancel_or_clear_queue(true, -1)


func cancel_or_clear_queue(clear_all: bool, index: int) -> void:
	if bool(_match._spectator_mode):
		return
	if ORDER_PRESENTER.cancel_or_clear_queue(
		_match._world, _match._selection, bool(_match._match_over),
		int(_match.LOCAL_PLAYER_ID), clear_all, index
	):
		_match._refresh_hud(true)
