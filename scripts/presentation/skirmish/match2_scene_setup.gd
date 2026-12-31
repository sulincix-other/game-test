extends RefCounted
## Core scene-node construction and world wiring for [SkirmishMatch].
## Creates the presentation nodes in the existing order, resolves the
## duck-typed SkirmishWorld backend, applies match setup and connects
## authoritative world signals. Presentation-only: no gameplay rules live here.

var _match: Node3D = null


func setup(match_node: Node3D) -> void:
	_match = match_node


func stage_init_core() -> bool:
	var map: TestValleyMap = _match._map as TestValleyMap
	var camera_rig: RtsCameraController = _match._camera_rig as RtsCameraController
	var world_picker: WorldPicker = _match._world_picker as WorldPicker
	var hud: SkirmishHud = _match._hud as SkirmishHud
	if map == null or camera_rig == null or world_picker == null or hud == null:
		push_error("SkirmishMatch: required scene nodes are missing from skirmish_match.tscn.")
		return false
	var camera: Camera3D = camera_rig.get_camera()
	if camera == null:
		push_error("SkirmishMatch: camera rig has no Camera3D child.")
		return false
	camera_rig.configure_bounds(map.get_playable_bounds())
	camera_rig.set_focus_immediate(map.get_spawn_position())
	world_picker.set_camera(camera)
	var local_player_id: int = int(_match.LOCAL_PLAYER_ID)

	_match._world = resolve_world()
	_match._selection = SkirmishSelection.new()
	_match._selection.name = "Selection"
	_match.add_child(_match._selection)
	_match._build_placer = SkirmishBuildPlacer.new()
	_match._build_placer.name = "BuildPlacer"
	_match.add_child(_match._build_placer)
	_match._input_controller = SkirmishInputController.new()
	_match._input_controller.name = "SkirmishInput"
	_match.add_child(_match._input_controller)
	_match._build_placer.configure(_match._world, map, world_picker, camera, local_player_id)
	_match._input_controller.configure(
		_match._world, camera, world_picker, map, _match._selection, _match._build_placer, local_player_id
	)
	_match._input_controller.set_camera_rig(camera_rig)
	hud.set_local_player_id(local_player_id)
	hud.set_input_controller(_match._input_controller)
	_match._cursor_controller = SkirmishCursorController.new()
	_match._cursor_controller.name = "SkirmishCursor"
	_match.add_child(_match._cursor_controller)
	_match._cursor_controller.configure(
		_match._world, _match._selection, _match._input_controller, local_player_id, world_picker, camera
	)
	_match._touch_controls = SkirmishTouchControls.new()
	_match._touch_controls.name = "SkirmishTouch"
	_match.add_child(_match._touch_controls)
	_match._touch_controls.configure(
		_match._input_controller, camera_rig, Callable(_match, "_is_touch_world_interactive")
	)
	_match._hero_controller = HeroThirdPersonController.new()
	_match._hero_controller.name = "HeroController"
	_match.add_child(_match._hero_controller)
	_match._hero_controller.configure(_match._world, map, camera_rig, local_player_id)
	_match._hero_controller.hero_mode_changed.connect(Callable(_match, "_on_hero_mode_changed"))
	_match._cursor_controller.set_hero_controller(_match._hero_controller)
	_match._hero_overlay = HeroModeOverlay.new()
	_match._hero_overlay.name = "HeroOverlay"
	_match.add_child(_match._hero_overlay)
	_match._hero_overlay.configure(_match._world, _match._hero_controller, local_player_id)
	_match._animations = SkirmishAnimationController.new()
	_match._animations.name = "SkirmishAnimations"
	_match.add_child(_match._animations)
	_match._vfx = BattlefieldVfxController.new()
	_match._vfx.name = "BattlefieldVfx"
	_match.add_child(_match._vfx)
	_match._tree_fx = TreeFellingFxController.new()
	_match._tree_fx.name = "TreeFellingFx"
	_match.add_child(_match._tree_fx)
	_match._hero_ranged_fx = HeroRangedProjectileFx.new()
	_match._hero_ranged_fx.name = "HeroRangedProjectileFx"
	_match.add_child(_match._hero_ranged_fx)
	_match._hero_mount_presenter = HeroMountPresenter.new()
	_match._hero_mount_presenter.name = "HeroMountPresenter"
	_match.add_child(_match._hero_mount_presenter)
	_match._hero_skill_vfx = HeroSkillVfx.new()
	_match._hero_skill_vfx.name = "HeroSkillVfx"
	_match.add_child(_match._hero_skill_vfx)
	_match._visibility_culler = VisibilityCullingController.new()
	_match._visibility_culler.name = "VisibilityCulling"
	_match.add_child(_match._visibility_culler)
	_match._fog_presenter = FogVisibilityPresenter.new()
	_match._fog_presenter.name = "FogVisibility"
	_match.add_child(_match._fog_presenter)
	_match._fog_controller = FogOfWarController.new()
	_match._fog_controller.name = "FogOfWar"
	_match.add_child(_match._fog_controller)
	_match._rally_marker = SkirmishRallyMarker.new()
	_match._rally_marker.name = "RallyMarker"
	_match.add_child(_match._rally_marker)
	_match._carry_indicators = SkirmishCarryIndicators.new()
	_match._carry_indicators.name = "CarryIndicators"
	_match.add_child(_match._carry_indicators)
	_match._carry_indicators.configure(_match._world, local_player_id)
	_match._world_health_bars = WorldHealthBarLayer.new()
	_match._world_health_bars.name = "WorldHealthBars"
	_match.add_child(_match._world_health_bars)
	_match._world_health_bars.configure(
		_match._world, Callable(_match, "_get_active_world_camera"), local_player_id, _match._selection
	)
	_match._behind_building_markers = BehindBuildingMarkerLayer.new()
	_match._behind_building_markers.name = "BehindBuildingMarkers"
	_match.add_child(_match._behind_building_markers)
	_match._behind_building_markers.configure(
		_match._world, Callable(_match, "_get_active_world_camera"), local_player_id
	)
	_match._garrison_aura_layer = GarrisonAuraVisualLayer.new()
	_match.add_child(_match._garrison_aura_layer)
	_match._income_aura_layer = IncomeAuraVisualLayer.new()
	_match.add_child(_match._income_aura_layer)
	_match._relic_visual_layer = RelicPickupVisualLayer.new()
	_match.add_child(_match._relic_visual_layer)
	# Presentation-only pooled ambient VFX (chimney smoke + worker dust). It
	# discovers the match world lazily through the match node, so no other
	# bindings/signals change.
	var ambient_fx := MatchAmbientFxController.new()
	ambient_fx.name = "MatchAmbientFx"
	_match.add_child(ambient_fx)
	ambient_fx.setup(_match)

	_match._selection.selection_changed.connect(Callable(_match, "_on_selection_changed"))
	_match._build_placer.placement_mode_changed.connect(Callable(_match, "_on_placement_mode_changed"))
	_match._build_placer.placement_succeeded.connect(Callable(_match, "_on_placement_succeeded"))
	_match._build_placer.wall_line_placed.connect(Callable(_match, "_on_wall_line_placed"))
	_match._build_placer.feedback.connect(Callable(_match, "_on_feedback"))
	_match._input_controller.feedback.connect(Callable(_match, "_on_feedback"))
	wire_hud_signals(hud)
	return true


func wire_hud_signals(hud: SkirmishHud) -> void:
	hud.build_button_pressed.connect(Callable(_match, "_on_build_button_pressed"))
	hud.train_button_pressed.connect(Callable(_match, "_on_train_button_pressed"))
	hud.drill_button_pressed.connect(Callable(_match, "_on_drill_button_pressed"))
	hud.specialize_button_pressed.connect(Callable(_match, "_on_specialize_button_pressed"))
	hud.focus_button_pressed.connect(Callable(_match, "_on_focus_button_pressed"))
	hud.order_mode_requested.connect(Callable(_match, "_on_hud_order_mode_requested"))
	hud.formation_selected.connect(Callable(_match, "_on_hud_formation_selected"))
	hud.stance_selected.connect(Callable(_match, "_on_hud_stance_selected"))
	hud.order_stop_requested.connect(Callable(_match, "_on_hud_order_stop_requested"))
	hud.queue_cancel_index_requested.connect(Callable(_match, "_on_hud_queue_cancel_index_requested"))
	hud.queue_cancel_last_requested.connect(Callable(_match, "_on_hud_queue_cancel_last_requested"))
	hud.queue_clear_requested.connect(Callable(_match, "_on_hud_queue_clear_requested"))
	hud.hud_toggle_button_pressed.connect(Callable(_match, "_on_hud_toggle_button_pressed"))
	hud.research_requested.connect(Callable(_match, "_on_research_requested"))
	hud.age_advance_requested.connect(Callable(_match, "_on_age_advance_requested"))
	hud.upgrade_option_requested.connect(Callable(_match, "_on_upgrade_option_requested"))
	hud.cancel_construction_requested.connect(Callable(_match, "_on_cancel_construction_requested"))
	hud.cancel_production_requested.connect(Callable(_match, "_on_cancel_production_requested"))
	hud.cancel_research_requested.connect(Callable(_match, "_on_cancel_research_requested"))
	hud.cancel_upgrade_requested.connect(Callable(_match, "_on_cancel_upgrade_requested"))
	hud.repair_requested.connect(Callable(_match, "_on_repair_requested"))
	hud.hero_recall_requested.connect(Callable(_match, "_on_hero_recall_requested"))
	hud.garrison_alarm_requested.connect(Callable(_match, "_on_garrison_alarm_requested"))
	hud.garrison_release_requested.connect(Callable(_match, "_on_garrison_release_requested"))
	hud.ship_unload_requested.connect(Callable(_match, "_on_ship_unload_requested"))
	hud.hero_skill_requested.connect(Callable(_match, "_on_hero_skill_requested"))
	hud.result_rematch_requested.connect(Callable(_match, "_on_result_rematch_requested"))
	hud.result_menu_requested.connect(Callable(_match, "return_to_main_menu"))
	hud.combat_log_toggled.connect(Callable(_match, "_on_combat_log_toggled"))
	hud.research_panel_toggled.connect(Callable(_match, "_on_research_panel_toggled"))
	hud.hud_visibility_changed.connect(Callable(_match, "_on_hud_overlay_state_changed"))
	hud.help_toggled.connect(Callable(_match, "_on_hud_overlay_state_changed"))
	hud.inspect_toggled.connect(Callable(_match, "_on_hud_overlay_state_changed"))


func resolve_setup() -> void:
	var local_plan: Dictionary = LocalSkirmishState.consume()
	if not local_plan.is_empty():
		_apply_local_lobby_plan(local_plan)
		return
	_resolve_legacy_setup()


## Applies a plan produced by [LocalLobbyModel.build_match_plan]: full roster
## (including all-AI spectator mode), resolved nations, map plan/rules and the
## chosen AI profile. Always rebuilds the map from the plan so roster.size_id
## and active player count drive generation.
func _apply_local_lobby_plan(plan: Dictionary) -> void:
	var raw_roster: Variant = plan.get("roster", {})
	var roster: MatchRoster = MatchRoster.from_dict(raw_roster as Dictionary if raw_roster is Dictionary else {})
	if roster.get_player_count() < MatchRoster.MIN_PLAYERS:
		roster = MatchRoster.create_default(MatchRoster.MIN_PLAYERS, roster.size_id, int(plan.get("seed", 0)), MatchRoster.TEAM_MODE_FFA)
	_match._local_lobby_plan = plan.duplicate(true)
	_match._match_roster = roster
	_match._spectator_mode = bool(plan.get("spectator", false)) or roster.all_ai_mode
	_match._active_player_count = maxi(roster.get_player_count(), MatchRoster.MIN_PLAYERS)
	_match._ai_profile_id = MatchSetupState.sanitize_ai_profile(plan.get("ai_profile_id", &""))
	var raw_plan: Dictionary = MatchSetupState.resolve_match_plan(
		roster.size_id,
		int(plan.get("seed", roster.seed)),
		plan.get("options", {}) as Dictionary,
		StringName(String(plan.get("map_type_id", &"")))
	)
	_match._match_options = (raw_plan["options"] as Dictionary).duplicate(true)
	var source_options: Dictionary = plan.get("options", {}) as Dictionary
	var territory_defaults: Dictionary = GameSettings.get_territory_match_options()
	for key: Variant in territory_defaults.keys():
		if not _match._match_options.has(key):
			_match._match_options[key] = territory_defaults[key]
	if source_options.has("territory_enabled"):
		_match._match_options["territory_enabled"] = bool(source_options["territory_enabled"])
	if source_options.has("score_target"):
		_match._match_options["score_target"] = int(source_options["score_target"])
	if _match._spectator_mode:
		# Spectator view always reveals the whole battlefield.
		_match._match_options["fog_of_war_enabled"] = false
		_match._match_options["fog_start_explored"] = false
	_match._generated_map_size_id = roster.size_id
	_match._generated_map_type_id = StringName(String(raw_plan["map_type_id"]))
	_match._generated_map_seed = int(raw_plan["seed"])
	roster.set_seed(_match._generated_map_seed)
	_match._match_roster = roster
	_match._nations_by_player = _nations_from_plan(plan, roster)
	_match._player_nation_id = _match._nations_by_player.get(1, NationRegistry.get_default_player_nation_id()) as StringName
	_match._enemy_nation_id = _match._nations_by_player.get(2, NationRegistry.get_default_enemy_nation_id()) as StringName
	_match._needs_generated_map = true


func _nations_from_plan(plan: Dictionary, roster: MatchRoster) -> Dictionary:
	var result: Dictionary = {}
	var raw_nations: Variant = plan.get("nations", {})
	var source: Dictionary = raw_nations as Dictionary if raw_nations is Dictionary else {}
	for player_id: int in roster.get_active_player_ids():
		var raw_value: Variant = source.get(player_id, source.get(str(player_id), null))
		var nation_id: StringName = &""
		if raw_value is String or raw_value is StringName:
			nation_id = NationRegistry.normalize_choice(raw_value)
		if (nation_id == &"" or nation_id == NationRegistry.RANDOM_CHOICE):
			nation_id = roster.get_slot_nation(player_id)
		if nation_id == &"" or nation_id == NationRegistry.RANDOM_CHOICE:
			nation_id = NationRegistry.get_default_player_nation_id() if player_id == 1 else NationRegistry.get_default_enemy_nation_id()
		if NationRegistry.get_nation_definition(nation_id) == null:
			nation_id = NationRegistry.get_default_player_nation_id()
		result[player_id] = nation_id
		roster.set_slot_nation(player_id, nation_id)
	return result


## Legacy flow (nation select / Game Setup / CLI `--skirmish` / direct scene):
## keeps MatchSetupState untouched but still wraps the 2 players in a
## MatchRoster so SkirmishWorld.configure always receives a full roster.
func _resolve_legacy_setup() -> void:
	# Nation outcomes come from MatchSetupState (nation select / CLI flags).
	# consume() clears pending choices but keeps resolved ids readable so a
	# restart reload keeps the same nations; never reset() here.
	var nation_setup: Dictionary = MatchSetupState.consume()
	_match._local_lobby_plan = {}
	_match._spectator_mode = false
	_match._player_nation_id = nation_setup.get(
		"player_nation_id", NationRegistry.get_default_player_nation_id()
	) as StringName
	_match._enemy_nation_id = nation_setup.get(
		"enemy_nation_id", NationRegistry.get_default_enemy_nation_id()
	) as StringName
	var match_plan: Dictionary = MatchSetupState.resolve_match_plan(
		nation_setup.get("map_size_id", &"duel") as StringName,
		int(nation_setup.get("seed", 0)),
		nation_setup.get("options", {}) as Dictionary,
		 nation_setup.get("map_type_id", &"") as StringName
	)
	_match._match_options = (match_plan["options"] as Dictionary).duplicate(true)
	# Territory defaults are non-persisted and merged locally so the normal
	# skirmish launch activates the territory objective loop while the
	# MatchSetupState snapshot keeps its legacy keys unchanged.
	var territory_defaults: Dictionary = GameSettings.get_territory_match_options()
	for key: Variant in territory_defaults.keys():
		if not _match._match_options.has(key):
			_match._match_options[key] = territory_defaults[key]
	_match._generated_map_size_id = match_plan["size_id"] as StringName
	_match._generated_map_type_id = match_plan["map_type_id"] as StringName
	_match._generated_map_seed = int(match_plan["seed"])
	var roster: MatchRoster = MatchRoster.create_default(
		2, _match._generated_map_size_id, _match._generated_map_seed, MatchRoster.TEAM_MODE_FFA
	)
	roster.set_slot_nation(1, _match._player_nation_id)
	roster.set_slot_nation(2, _match._enemy_nation_id)
	_match._match_roster = roster
	_match._nations_by_player = {1: _match._player_nation_id, 2: _match._enemy_nation_id}
	_match._active_player_count = 2
	_match._ai_profile_id = MatchSetupState.sanitize_ai_profile(
		nation_setup.get("ai_profile_id", MatchSetupState.get_ai_profile_id())
	)
	# Standalone / direct scene loads (no menu setup) keep the authored
	# TestValley layout; menu-started matches, non-duel sizes or a non-default
	# map type rebuild the map from the plan.
	_match._needs_generated_map = (
		bool(nation_setup.get("had_setup", false))
		or _match._generated_map_size_id != &"duel"
		or _match._generated_map_type_id != MapArchetypeRegistry.DEFAULT_ID
	)


## Locks the live match into Watch AI vs AI spectator mode after world startup:
## no RTS selection/order/build/hero input, HUD command intents blocked by the
## UI-intents guard, an always-visible spectator banner, camera/pause/result kept.
func apply_spectator_mode() -> void:
	if not bool(_match._spectator_mode):
		return
	if _match._input_controller != null:
		_match._input_controller.set_commands_enabled(false)
	if _match._build_placer != null and _match._build_placer.is_active():
		_match._build_placer.cancel(false)
	if _match._selection != null:
		_match._selection.clear()
	if _match._hero_controller != null:
		_match._hero_controller.set_controls_enabled(false)
	var hud: SkirmishHud = _match._hud as SkirmishHud
	if hud != null:
		hud.set_build_menu_available(false)
		hud.set_build_mode_active(&"")
		hud.set_build_hint("Spectating AI vs AI — camera pan/zoom/rotate and pause only.")
		hud.set_input_blocked(false)
		var objective_label: Label = hud.get_objective_label()
		if objective_label != null:
			objective_label.text = "Spectating AI vs AI"
	_install_spectator_banner()


func _install_spectator_banner() -> void:
	if _match._spectator_banner != null and is_instance_valid(_match._spectator_banner):
		return
	var layer := CanvasLayer.new()
	layer.name = "SpectatorBannerLayer"
	layer.layer = 21
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_match.add_child(layer)
	var panel := PanelContainer.new()
	panel.name = "SpectatorBanner"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -230.0
	panel.offset_right = 230.0
	panel.offset_top = 84.0
	panel.offset_bottom = 138.0
	var style: StyleBoxFlat = WarsOfZurnaTheme.panel_box(
		Color(0.055, 0.078, 0.118, 0.92), Color(0.69, 0.78, 0.95, 0.78), 9, 2, 12, 3.0
	)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 1)
	panel.add_child(column)
	var label := Label.new()
	label.name = "SpectatorBannerLabel"
	label.text = "SPECTATING  ·  AI vs AI"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(label, 16)
	label.add_theme_color_override("font_color", Color(0.82, 0.89, 1.0, 1.0))
	column.add_child(label)
	var hint := Label.new()
	hint.name = "SpectatorHintLabel"
	hint.text = "Camera: pan / zoom / rotate  ·  Esc: pause  ·  local commands disabled"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(hint, 11)
	hint.add_theme_color_override("font_color", Color(0.78, 0.84, 0.94, 0.92))
	column.add_child(hint)
	_match._spectator_banner = panel


func resolve_world() -> Node3D:
	var existing: Node3D = _match.get_node_or_null(^"SkirmishWorld") as Node3D
	if existing != null and existing.get_script() != null:
		return existing
	var world_script_path: String = str(_match.WORLD_SCRIPT_PATH)
	if not ResourceLoader.exists(world_script_path):
		return existing
	var world_script: Script = load(world_script_path) as Script
	if world_script == null:
		return existing
	var instance: Variant = world_script.new()
	if not (instance is Node3D):
		return existing
	var created: Node3D = instance as Node3D
	if existing != null:
		# Scene stub without its script yet: swap in the real backend node.
		var index: int = existing.get_index()
		if existing.get_parent() == _match:
			_match.remove_child(existing)
			existing.queue_free()
		created.name = "SkirmishWorld"
		_match.add_child(created)
		_match.move_child(created, index)
		return created
	created.name = "SkirmishWorld"
	_match.add_child(created)
	return created


func connect_world_signals() -> void:
	var world: Node3D = _match._world as Node3D
	if world == null:
		return
	var bindings: Array[Array]
	if bool(_match.has_local_human_viewer()):
		bindings = [
			[&"resources_changed", "_on_world_resources_changed"],
			[&"food_changed", "_on_world_food_changed"],
			[&"population_changed", "_on_world_population_changed"],
			[&"match_ended", "_on_world_match_ended"],
			[&"feedback", "_on_world_feedback"],
			[&"entity_spawned", "_on_world_entity_spawned"],
			[&"entity_removed", "_on_world_entity_removed"],
			[&"building_completed", "_on_world_building_completed"],
			[&"unit_trained", "_on_world_unit_trained"],
			[&"worker_specialized", "_on_world_worker_specialized"],
			[&"research_started", "_on_world_research_started"],
			[&"research_completed", "_on_world_research_completed"],
			[&"age_advance_started", "_on_world_age_advance_started"],
			[&"age_advanced", "_on_world_age_advanced"],
			[&"building_upgraded", "_on_world_building_upgraded"],
			[&"garrison_alarm_changed", "_on_world_garrison_alarm_changed"],
			[&"rally_point_changed", "_on_world_rally_point_changed"],
			[&"unit_converted", "_on_world_unit_converted"],
			[&"unit_conversion_reverted", "_on_world_unit_conversion_reverted"],
			[&"hero_died", "_on_world_hero_died"],
			[&"hero_spawned", "_on_world_hero_spawned"],
			[&"hero_relic_picked_up", "_on_world_relic_changed"],
			[&"hero_relic_dropped", "_on_world_relic_changed"],
			[&"hero_skill_used", "_on_world_hero_skill_used"],
			[&"hero_mount_changed", "_on_world_hero_mount_changed"],
			[&"capture_site_owner_changed", "_on_world_site_owner_changed"],
			[&"capture_site_contested_changed", "_on_world_site_contested_changed"],
			[&"match_score_changed", "_on_world_score_changed"],
			[&"under_attack_alert", "_on_world_under_attack_alert"],
			[&"unit_morale_changed", "_on_world_unit_morale_changed"],
		]
	else:
		# AI-only spectator: only result flow and 3D world visuals need signals;
		# HUD/minimap/stats/feedback signals are not connected at all.
		bindings = [
			[&"match_ended", "_on_world_match_ended"],
			[&"hero_relic_picked_up", "_on_world_relic_changed"],
			[&"hero_relic_dropped", "_on_world_relic_changed"],
			[&"capture_site_owner_changed", "_on_world_site_owner_changed"],
			[&"capture_site_contested_changed", "_on_world_site_contested_changed"],
		]
	for binding: Array in bindings:
		var signal_name: StringName = binding[0]
		var callback: Callable = Callable(_match, StringName(binding[1]))
		if world.has_signal(signal_name) and not world.is_connected(signal_name, callback):
			world.connect(signal_name, callback)
