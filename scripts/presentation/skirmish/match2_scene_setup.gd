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
	# Nation outcomes come from MatchSetupState (nation select / CLI flags).
	# consume() clears pending choices but keeps resolved ids readable so a
	# restart reload keeps the same nations; never reset() here.
	var nation_setup: Dictionary = MatchSetupState.consume()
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
	# Standalone / direct scene loads (no menu setup) keep the authored
	# TestValley layout; menu-started matches, non-duel sizes or a non-default
	# map type rebuild the map from the plan.
	_match._needs_generated_map = (
		bool(nation_setup.get("had_setup", false))
		or _match._generated_map_size_id != &"duel"
		or _match._generated_map_type_id != MapArchetypeRegistry.DEFAULT_ID
	)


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
	var bindings: Array[Array] = [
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
	for binding: Array in bindings:
		var signal_name: StringName = binding[0]
		var callback: Callable = Callable(_match, StringName(binding[1]))
		if world.has_signal(signal_name) and not world.is_connected(signal_name, callback):
			world.connect(signal_name, callback)
