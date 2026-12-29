class_name SkirmishMatch
extends Node3D
## Composition root for the local Skirmish vs AI mode on Test Valley.
##
## Wires the map, RTS camera, geometric picker, SkirmishWorld gameplay facade,
## selection/build-placement/input presentation nodes and the SkirmishHud.
## Backend objects are accessed dynamically against the Skirmish contract so the
## scene still loads and presents itself if a backend piece is missing.

signal restart_requested()
signal pause_menu_toggled(paused: bool)
signal main_menu_requested()

const LOCAL_PLAYER_ID: int = 1
const ENEMY_PLAYER_ID: int = 2
const HUD_REFRESH_INTERVAL: float = 0.1
const HUD_MAX_COMBAT_LOG_ENTRIES: int = 8
const TUTORIAL_REFRESH_INTERVAL: float = 0.25
const TUTORIAL_COMPLETE_HOLD_SECONDS: float = 4.0
const TERRITORY_VISUAL_SYNC_INTERVAL: float = 0.2
const WORLD_SCRIPT_PATH: String = "res://scripts/application/services/skirmish_world.gd"
const PAUSE_MENU_SCENE_PATH: String = "res://scenes/ui/pause_menu.tscn"
const SETTINGS_OVERLAY_SCENE_PATH: String = "res://scenes/ui/settings_overlay.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/menus/main_menu.tscn"
const QUERIES: GDScript = preload("res://scripts/presentation/skirmish/match_presentation_queries.gd")
const PROGRESSION_PRESENTER: GDScript = preload("res://scripts/presentation/skirmish/match_progression_presenter.gd")
const WORKER_PANEL_PRESENTER: GDScript = preload("res://scripts/presentation/skirmish/match_worker_panel_presenter.gd")
const SELECTION_PRESENTER: GDScript = preload("res://scripts/presentation/skirmish/match_selection_presenter.gd")
const ORDER_PRESENTER: GDScript = preload("res://scripts/presentation/skirmish/match_order_presenter.gd")

@onready var _map: TestValleyMap = $TestValley as TestValleyMap
@onready var _camera_rig: RtsCameraController = $CameraRig as RtsCameraController
@onready var _world_picker: WorldPicker = $WorldPicker as WorldPicker
@onready var _hud: SkirmishHud = $SkirmishHud as SkirmishHud

var _world: Node3D = null
var _selection: SkirmishSelection = null
var _build_placer: SkirmishBuildPlacer = null
var _input_controller: SkirmishInputController = null
var _hero_controller: HeroThirdPersonController = null
var _hero_overlay: HeroModeOverlay = null
var _animations: SkirmishAnimationController = null
var _vfx: BattlefieldVfxController = null
var _tree_fx: TreeFellingFxController = null
var _hero_ranged_fx: HeroRangedProjectileFx = null
var _hero_mount_presenter: HeroMountPresenter = null
var _hero_skill_vfx: HeroSkillVfx = null
var _visibility_culler: VisibilityCullingController = null
var _fog_controller: FogOfWarController = null
var _fog_presenter: FogVisibilityPresenter = null
var _fog_bound_world: Node3D = null
var _fog_bound_map: Node3D = null
var _fog_bound_player_id: int = -1
var _rally_marker: SkirmishRallyMarker = null
var _carry_indicators: SkirmishCarryIndicators = null
var _world_health_bars: WorldHealthBarLayer = null
var _behind_building_markers: BehindBuildingMarkerLayer = null
var _garrison_aura_layer: GarrisonAuraVisualLayer = null
var _income_aura_layer: IncomeAuraVisualLayer = null
var _relic_visual_layer: RelicPickupVisualLayer = null
var _territory_visuals: TerritorySiteVisualLayer = null
var _cursor_controller: SkirmishCursorController = null
var _touch_controls: SkirmishTouchControls = null
var _map_edge_void: MapEdgeVoid = null
var _backend_ready: bool = false
var _match_over: bool = false
var _winner_player_id: int = 0
var _resources: Dictionary = {"wood": 0, "stone": 0, "gold": 0, "food": 0}
var _population: Dictionary = {"used": 0, "cap": 0}
var _refresh_accumulator: float = 0.0
var _train_panel_signature: String = ""
var _selected_building_for_train: Variant = null
var _pause_menu: PauseMenu = null
var _settings_overlay: SettingsOverlay = null
var _menu_paused: bool = false
var _world_was_physics_processing: bool = false
var _world_was_processing: bool = false
var _combat_log_provider: CombatLogProvider = null
var _threat_provider: MinimapThreatProvider = null
var _counter_hints: CounterHintProvider = null
var _audio_cues: AudioCueService = null
var _last_logged_feedback: String = ""
var _player_nation_id: StringName = &"nation.aurelith"
var _enemy_nation_id: StringName = &"nation.ironvale"
var _match_options: Dictionary = {}
var _stats_tracker: MatchStatsTracker = MatchStatsTracker.new()
var _tutorial_model: GuidedTutorialModel = null
var _tutorial_panel: GuidedTutorialPanel = null
var _tutorial_mode: StringName = &"inactive"
var _tutorial_refresh_accumulator: float = 0.0
var _tutorial_complete_timer: float = 0.0
var _tutorial_military_trained: int = 0
var _tutorial_hero_skill_used: bool = false
var _tutorial_view_signature: String = ""
var _tutorial_visibility_initialized: bool = false
var _tutorial_visible_applied: bool = false
var _territory_sync_accumulator: float = 0.0
var _progression_presenter: PROGRESSION_PRESENTER = PROGRESSION_PRESENTER.new()
var _worker_panel_presenter: WORKER_PANEL_PRESENTER = WORKER_PANEL_PRESENTER.new()
var _selection_presenter: SELECTION_PRESENTER = SELECTION_PRESENTER.new()


var _needs_generated_map: bool = false
var _generated_map_seed: int = 0
var _generated_map_size_id: StringName = &"duel"
var _generated_map_type_id: StringName = &"mainland"


func _enter_tree() -> void:
	# When the match plan replaces the authored TestValley layout, skip the
	# throwaway authored build in TestValleyMap._ready; the staged loader
	# rebuilds once directly from the generated definition.
	var map_node: TestValleyMap = get_node_or_null(^"TestValley") as TestValleyMap
	if map_node == null:
		return
	var pending_setup: bool = MatchSetupState.has_pending or MatchSetupState.has_resolution()
	if (
		pending_setup
		or MatchSetupState.get_map_size_id() != &"duel"
		or MatchSetupState.get_map_type_id() != MapArchetypeRegistry.DEFAULT_ID
	):
		map_node.defer_initial_build = true


func _ready() -> void:
	if LoadingScreen.is_loading():
		_bootstrap_staged()
		return
	_bootstrap_sync()


func _bootstrap_sync() -> void:
	if not _stage_init_core():
		return
	_stage_resolve_setup()
	_stage_build_map_sync()
	_stage_hud_and_world()
	_stage_presentation_ready()
	LoadingScreen.finish_loading()


func _bootstrap_staged() -> void:
	if not _stage_init_core():
		LoadingScreen.finish_loading()
		return
	LoadingScreen.set_stage("Reading the war council's orders…", 0.08)
	await get_tree().process_frame
	_stage_resolve_setup()
	LoadingScreen.set_stage("Shaping the land…", 0.16)
	await get_tree().process_frame
	await _stage_build_map_staged()
	LoadingScreen.set_stage("Mustering armies…", 0.72)
	await get_tree().process_frame
	_stage_hud_and_world()
	await _stage_presentation_group("Summoning the chroniclers…", 0.78, [Callable(self, "_setup_providers")])
	await _stage_presentation_group("Waking the world…", 0.80, [Callable(self, "_configure_animations")])
	await _stage_presentation_group("Kindling battlefield effects…", 0.82, [Callable(self, "_configure_vfx")])
	await _stage_presentation_group(
		"Binding timber and steel…", 0.84,
		[
			Callable(self, "_configure_tree_fx"), Callable(self, "_configure_hero_ranged_fx"),
			Callable(self, "_configure_hero_skills_fx"),
		]
	)
	await _stage_presentation_group("Charting lines of sight…", 0.86, [Callable(self, "_configure_visibility_culling")])
	await _stage_presentation_group("Raising the fog of war…", 0.90, [Callable(self, "_configure_fog_of_war")])
	await _stage_presentation_group("Lighting the beacons…", 0.94, [Callable(self, "_configure_minimap")])
	await _stage_presentation_group("Finalising the field…", 0.97, [Callable(self, "_sync_initial_state"), Callable(self, "_navigation_force_update")])
	LoadingScreen.finish_loading()


func _stage_presentation_group(label: String, progress: float, steps: Array[Callable]) -> void:
	LoadingScreen.set_stage(label, progress)
	await get_tree().process_frame
	for step: Callable in steps:
		if step.is_valid():
			step.call()


func _stage_init_core() -> bool:
	if _map == null or _camera_rig == null or _world_picker == null or _hud == null:
		push_error("SkirmishMatch: required scene nodes are missing from skirmish_match.tscn.")
		return false
	var camera: Camera3D = _camera_rig.get_camera()
	if camera == null:
		push_error("SkirmishMatch: camera rig has no Camera3D child.")
		return false
	_camera_rig.configure_bounds(_map.get_playable_bounds())
	_camera_rig.set_focus_immediate(_map.get_spawn_position())
	_world_picker.set_camera(camera)

	_world = _resolve_world()
	_selection = SkirmishSelection.new()
	_selection.name = "Selection"
	add_child(_selection)
	_build_placer = SkirmishBuildPlacer.new()
	_build_placer.name = "BuildPlacer"
	add_child(_build_placer)
	_input_controller = SkirmishInputController.new()
	_input_controller.name = "SkirmishInput"
	add_child(_input_controller)
	_build_placer.configure(_world, _map, _world_picker, camera, LOCAL_PLAYER_ID)
	_input_controller.configure(_world, camera, _world_picker, _map, _selection, _build_placer, LOCAL_PLAYER_ID)
	_input_controller.set_camera_rig(_camera_rig)
	_hud.set_local_player_id(LOCAL_PLAYER_ID)
	_hud.set_input_controller(_input_controller)
	_cursor_controller = SkirmishCursorController.new()
	_cursor_controller.name = "SkirmishCursor"
	add_child(_cursor_controller)
	_cursor_controller.configure(_world, _selection, _input_controller, LOCAL_PLAYER_ID, _world_picker, camera)
	_touch_controls = SkirmishTouchControls.new()
	_touch_controls.name = "SkirmishTouch"
	add_child(_touch_controls)
	_touch_controls.configure(_input_controller, _camera_rig, Callable(self, "_is_touch_world_interactive"))
	_hero_controller = HeroThirdPersonController.new()
	_hero_controller.name = "HeroController"
	add_child(_hero_controller)
	_hero_controller.configure(_world, _map, _camera_rig, LOCAL_PLAYER_ID)
	_hero_controller.hero_mode_changed.connect(_on_hero_mode_changed)
	_cursor_controller.set_hero_controller(_hero_controller)
	_hero_overlay = HeroModeOverlay.new()
	_hero_overlay.name = "HeroOverlay"
	add_child(_hero_overlay)
	_hero_overlay.configure(_world, _hero_controller, LOCAL_PLAYER_ID)
	_animations = SkirmishAnimationController.new()
	_animations.name = "SkirmishAnimations"
	add_child(_animations)
	_vfx = BattlefieldVfxController.new()
	_vfx.name = "BattlefieldVfx"
	add_child(_vfx)
	_tree_fx = TreeFellingFxController.new()
	_tree_fx.name = "TreeFellingFx"
	add_child(_tree_fx)
	_hero_ranged_fx = HeroRangedProjectileFx.new()
	_hero_ranged_fx.name = "HeroRangedProjectileFx"
	add_child(_hero_ranged_fx)
	_hero_mount_presenter = HeroMountPresenter.new()
	_hero_mount_presenter.name = "HeroMountPresenter"
	add_child(_hero_mount_presenter)
	_hero_skill_vfx = HeroSkillVfx.new()
	_hero_skill_vfx.name = "HeroSkillVfx"
	add_child(_hero_skill_vfx)
	_visibility_culler = VisibilityCullingController.new()
	_visibility_culler.name = "VisibilityCulling"
	add_child(_visibility_culler)
	_fog_presenter = FogVisibilityPresenter.new()
	_fog_presenter.name = "FogVisibility"
	add_child(_fog_presenter)
	_fog_controller = FogOfWarController.new()
	_fog_controller.name = "FogOfWar"
	add_child(_fog_controller)
	_rally_marker = SkirmishRallyMarker.new()
	_rally_marker.name = "RallyMarker"
	add_child(_rally_marker)
	_carry_indicators = SkirmishCarryIndicators.new()
	_carry_indicators.name = "CarryIndicators"
	add_child(_carry_indicators)
	_carry_indicators.configure(_world, LOCAL_PLAYER_ID)
	_world_health_bars = WorldHealthBarLayer.new()
	_world_health_bars.name = "WorldHealthBars"
	add_child(_world_health_bars)
	_world_health_bars.configure(
		_world, Callable(self, "_get_active_world_camera"), LOCAL_PLAYER_ID, _selection
	)
	_behind_building_markers = BehindBuildingMarkerLayer.new()
	_behind_building_markers.name = "BehindBuildingMarkers"
	add_child(_behind_building_markers)
	_behind_building_markers.configure(
		_world, Callable(self, "_get_active_world_camera"), LOCAL_PLAYER_ID
	)
	_garrison_aura_layer = GarrisonAuraVisualLayer.new()
	add_child(_garrison_aura_layer)
	_income_aura_layer = IncomeAuraVisualLayer.new()
	add_child(_income_aura_layer)
	_relic_visual_layer = RelicPickupVisualLayer.new()
	add_child(_relic_visual_layer)

	_selection.selection_changed.connect(_on_selection_changed)
	_build_placer.placement_mode_changed.connect(_on_placement_mode_changed)
	_build_placer.placement_succeeded.connect(_on_placement_succeeded)
	_build_placer.wall_line_placed.connect(_on_wall_line_placed)
	_build_placer.feedback.connect(_on_feedback)
	_input_controller.feedback.connect(_on_feedback)
	_hud.build_button_pressed.connect(_on_build_button_pressed)
	_hud.train_button_pressed.connect(_on_train_button_pressed)
	_hud.drill_button_pressed.connect(_on_drill_button_pressed)
	_hud.specialize_button_pressed.connect(_on_specialize_button_pressed)
	_hud.focus_button_pressed.connect(_on_focus_button_pressed)
	_hud.order_mode_requested.connect(_on_hud_order_mode_requested)
	_hud.formation_selected.connect(_on_hud_formation_selected)
	_hud.stance_selected.connect(_on_hud_stance_selected)
	_hud.order_stop_requested.connect(_on_hud_order_stop_requested)
	_hud.queue_cancel_index_requested.connect(_on_hud_queue_cancel_index_requested)
	_hud.queue_cancel_last_requested.connect(_on_hud_queue_cancel_last_requested)
	_hud.queue_clear_requested.connect(_on_hud_queue_clear_requested)
	_hud.hud_toggle_button_pressed.connect(_on_hud_toggle_button_pressed)
	_hud.research_requested.connect(_on_research_requested)
	_hud.age_advance_requested.connect(_on_age_advance_requested)
	_hud.upgrade_option_requested.connect(_on_upgrade_option_requested)
	_hud.cancel_construction_requested.connect(_on_cancel_construction_requested)
	_hud.cancel_production_requested.connect(_on_cancel_production_requested)
	_hud.cancel_research_requested.connect(_on_cancel_research_requested)
	_hud.cancel_upgrade_requested.connect(_on_cancel_upgrade_requested)
	_hud.repair_requested.connect(_on_repair_requested)
	_hud.hero_recall_requested.connect(_on_hero_recall_requested)
	_hud.garrison_alarm_requested.connect(_on_garrison_alarm_requested)
	_hud.garrison_release_requested.connect(_on_garrison_release_requested)
	_hud.ship_unload_requested.connect(_on_ship_unload_requested)
	_hud.hero_skill_requested.connect(_on_hero_skill_requested)
	_hud.result_rematch_requested.connect(_on_result_rematch_requested)
	_hud.result_menu_requested.connect(return_to_main_menu)
	_hud.combat_log_toggled.connect(_on_combat_log_toggled)
	_hud.research_panel_toggled.connect(_on_research_panel_toggled)
	_hud.hud_visibility_changed.connect(_on_hud_overlay_state_changed)
	_hud.help_toggled.connect(_on_hud_overlay_state_changed)
	_hud.inspect_toggled.connect(_on_hud_overlay_state_changed)
	return true


func _stage_resolve_setup() -> void:
	# Nation outcomes come from MatchSetupState (nation select / CLI flags).
	# consume() clears pending choices but keeps resolved ids readable so a
	# restart reload keeps the same nations; never reset() here.
	var nation_setup: Dictionary = MatchSetupState.consume()
	_player_nation_id = nation_setup.get("player_nation_id", NationRegistry.get_default_player_nation_id()) as StringName
	_enemy_nation_id = nation_setup.get("enemy_nation_id", NationRegistry.get_default_enemy_nation_id()) as StringName
	var match_plan: Dictionary = MatchSetupState.resolve_match_plan(
		nation_setup.get("map_size_id", &"duel") as StringName,
		int(nation_setup.get("seed", 0)),
		nation_setup.get("options", {}) as Dictionary,
		nation_setup.get("map_type_id", &"") as StringName
	)
	_match_options = (match_plan["options"] as Dictionary).duplicate(true)
	# Territory defaults are non-persisted and merged locally so the normal
	# skirmish launch activates the territory objective loop while the
	# MatchSetupState snapshot keeps its legacy keys unchanged.
	var territory_defaults: Dictionary = GameSettings.get_territory_match_options()
	for key: Variant in territory_defaults.keys():
		if not _match_options.has(key):
			_match_options[key] = territory_defaults[key]
	_generated_map_size_id = match_plan["size_id"] as StringName
	_generated_map_type_id = match_plan["map_type_id"] as StringName
	_generated_map_seed = int(match_plan["seed"])
	# Standalone / direct scene loads (no menu setup) keep the authored
	# TestValley layout; menu-started matches, non-duel sizes or a non-default
	# map type rebuild the map from the plan.
	_needs_generated_map = (
		bool(nation_setup.get("had_setup", false))
		or _generated_map_size_id != &"duel"
		or _generated_map_type_id != MapArchetypeRegistry.DEFAULT_ID
	)


func _stage_build_map_sync() -> void:
	if not _needs_generated_map:
		return
	var match_definition: MapDefinition = MapGenerator.generate_for_match(
		_generated_map_seed, _generated_map_size_id, 2, _map.definition, _generated_map_type_id
	)
	_map.rebuild_for_definition(match_definition)
	_camera_rig.configure_bounds(_map.get_playable_bounds())
	_camera_rig.set_focus_immediate(_map.get_spawn_position())


func _stage_build_map_staged() -> void:
	if not _needs_generated_map:
		return
	var match_definition: MapDefinition = MapGenerator.generate_for_match(
		_generated_map_seed, _generated_map_size_id, 2, _map.definition, _generated_map_type_id
	)
	await _map.rebuild_for_definition_stepped(match_definition, Callable(self, "_on_map_build_progress"))
	_camera_rig.configure_bounds(_map.get_playable_bounds())
	_camera_rig.set_focus_immediate(_map.get_spawn_position())


func _on_map_build_progress(fraction: float, label: String) -> void:
	LoadingScreen.set_stage(label, lerpf(0.22, 0.68, clampf(fraction, 0.0, 1.0)))


func _stage_hud_and_world() -> void:
	_hud.set_map_name("%s | %s vs %s | Skirmish" % [
		_map_title_with_seed(),
		_nation_display_name(_player_nation_id),
		_nation_display_name(_enemy_nation_id),
	])
	_hud.configure(_world)
	_hud.set_controls_visible(bool(GameSettings.get_value(&"show_controls_in_match")))
	_hud.set_hud_visible(bool(GameSettings.get_value(&"start_hud_visible")))
	_setup_menus()
	_backend_ready = _world != null and _world.has_method("configure") and _world.has_method("start_match")
	if _backend_ready:
		_connect_world_signals()
		if _world.has_method("set_match_options"):
			# Hero mode stays on; configure() below merges _match_options on top.
			_world.call("set_match_options", {"heroes_enabled": true})
		_world.call("configure", _map, {1: _player_nation_id, 2: _enemy_nation_id}, _match_options)
		_world.call("start_match")
	else:
		push_warning("SkirmishMatch: SkirmishWorld backend is unavailable; running in presentation-only mode.")
		_hud.show_feedback("Skirmish backend is unavailable.", true)
	_setup_guided_tutorial()
	# Attached after map generation/rebuild and world configure so the void
	# always matches the active playable bounds for any map size/seed.
	_configure_map_edge_void()


func _stage_presentation_ready() -> void:
	_setup_providers()
	_configure_animations()
	_configure_vfx()
	_configure_tree_fx()
	_configure_hero_ranged_fx()
	_configure_hero_skills_fx()
	_configure_visibility_culling()
	_configure_fog_of_war()
	_configure_minimap()
	_sync_initial_state()
	_navigation_force_update()


func _process(delta: float) -> void:
	if not _backend_ready or _menu_paused:
		return
	_tutorial_refresh_accumulator += maxf(delta, 0.0)
	_advance_tutorial_timer(delta)
	if _threat_provider != null:
		_threat_provider.advance(delta)
	if _combat_log_provider != null:
		_combat_log_provider.advance(delta)
	if _territory_visuals != null and is_instance_valid(_territory_visuals):
		_territory_visuals.advance(delta)
	_territory_sync_accumulator += maxf(delta, 0.0)
	_refresh_accumulator += delta
	if _refresh_accumulator < HUD_REFRESH_INTERVAL:
		return
	_refresh_accumulator = fmod(_refresh_accumulator, HUD_REFRESH_INTERVAL)
	_selection.prune_invalid()
	if _cursor_controller != null:
		_cursor_controller.update_now()
	if (
		_territory_visuals != null and is_instance_valid(_territory_visuals) and _world != null
		and _territory_sync_accumulator >= TERRITORY_VISUAL_SYNC_INTERVAL
	):
		_territory_sync_accumulator = fmod(_territory_sync_accumulator, TERRITORY_VISUAL_SYNC_INTERVAL)
		_territory_visuals.sync_from_world(_world)
	_refresh_hud(false)


func _unhandled_input(event: InputEvent) -> void:
	if TextFocusGuard.has_text_focus(self):
		return
	if _hero_controller != null and _hero_controller.is_hero_mode_active():
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_action"):
			_hero_controller.exit_hero_mode(&"cancel")
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_hud"):
		get_viewport().set_input_as_handled()
		toggle_hud()
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_action"):
		if _build_placer != null and _build_placer.is_active():
			# Existing placement-cancel path stays in SkirmishInputController.
			return
		get_viewport().set_input_as_handled()
		if _settings_overlay != null and _settings_overlay.is_open():
			_settings_overlay.close()
		elif _pause_menu != null and _pause_menu.is_surrender_confirm_open():
			_pause_menu.close_surrender_confirm()
		elif _pause_menu != null and _pause_menu.is_open():
			close_pause_menu()
		elif _hud != null and _hud.close_secondary_panel():
			pass
		else:
			open_pause_menu()
		return
	if not _match_over:
		if event.is_action_pressed("focus_selection"):
			if _input_controller == null or _input_controller.are_commands_enabled():
				if focus_on_selection():
					get_viewport().set_input_as_handled()
		return
	var is_restart: bool = event.is_action_pressed("restart_match")
	if not is_restart and event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		is_restart = key_event.pressed and not key_event.echo and (
			key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER
		)
	if is_restart:
		get_viewport().set_input_as_handled()
		request_rematch()


## Clean rematch: clears presentation-side match state (result view, selection,
## stats tracker) before delegating to [method request_restart], which reloads
## the scene with the same MatchSetupState options/seed (or emits
## restart_requested for embedded hosts).
func request_rematch() -> void:
	if _stats_tracker != null:
		_stats_tracker.reset()
	if _hud != null:
		_hud.hide_result()
	if _selection != null:
		_selection.clear()
	if _hud != null:
		_hud.refresh_territory_hud()
	_refresh_minimap()
	request_restart()


## True only while the authoritative world exposes a resign/forfeit intent.
func can_surrender() -> bool:
	if _match_over or _world == null or not is_instance_valid(_world):
		return false
	return _world.has_method("request_resign") or _world.has_method("request_forfeit")


## Forwards a surrender request to the authoritative world. Returns false and
## never fakes a result when the world lacks the API or rejects the request.
func request_surrender() -> bool:
	if not can_surrender():
		return false
	var method_name: StringName = (
		&"request_resign" if _world.has_method("request_resign") else &"request_forfeit"
	)
	close_pause_menu()
	var raw: Variant = _world_call(method_name, [LOCAL_PLAYER_ID])
	if raw is bool:
		return bool(raw)
	if raw is Dictionary:
		return bool((raw as Dictionary).get("ok", true))
	return true


func _on_surrender_requested() -> void:
	request_surrender()


func get_match_stats_tracker() -> MatchStatsTracker:
	return _stats_tracker


## Requests a fresh skirmish. Reloads the current scene when this match is the
## current scene; embedded/test instances emit [signal restart_requested].
func request_restart() -> void:
	if _settings_overlay != null:
		_settings_overlay.close()
	if _pause_menu != null:
		_pause_menu.close()
	_set_menu_paused(false)
	if _hud != null:
		_hud.set_hud_visible(bool(GameSettings.get_value(&"start_hud_visible")))
	var tree: SceneTree = get_tree()
	if tree != null and tree.current_scene == self:
		LoadingScreen.reload_current_scene(
			"Preparing the Battlefield",
			LoadingScreen.loading_subtitle_for_scene("res://scenes/match/skirmish_match.tscn")
		)
		return
	restart_requested.emit()


# --- Public getters ----------------------------------------------------------

func get_world() -> Node3D:
	return _world


func get_hud() -> SkirmishHud:
	return _hud


func get_input_controller() -> SkirmishInputController:
	return _input_controller


## Presentation-only context mouse cursor controller (default/axe/pickaxe/...).
func get_cursor_controller() -> SkirmishCursorController:
	return _cursor_controller


## Touch-first RTS gesture layer (long-press/two-finger command, pinch, pan).
func get_touch_controls() -> SkirmishTouchControls:
	return _touch_controls


## Extra gate for world touch gestures: pause, match-over and the modal Help
## overlay own input; commands-disabled already covers pause/hero/match-over.
func _is_touch_world_interactive() -> bool:
	if _menu_paused or _match_over:
		return false
	if _hud != null and _hud.is_help_open():
		return false
	return true


func get_camera_rig() -> RtsCameraController:
	return _camera_rig


func get_hero_controller() -> HeroThirdPersonController:
	return _hero_controller


func get_hero_overlay() -> HeroModeOverlay:
	return _hero_overlay


func get_world_picker() -> WorldPicker:
	return _world_picker


func get_selection() -> SkirmishSelection:
	return _selection


func get_build_placer() -> SkirmishBuildPlacer:
	return _build_placer


func get_map() -> TestValleyMap:
	return _map


## Presentation-only black void surrounding the playable bounds.
func get_map_edge_void() -> MapEdgeVoid:
	return _map_edge_void


## Builds (or rebinds) the map edge void from the current map definition.
func _configure_map_edge_void() -> void:
	if _map == null or not is_instance_valid(_map):
		return
	var definition: MapDefinition = _map.definition
	if _map_edge_void != null and is_instance_valid(_map_edge_void):
		_map_edge_void.bind(_map, definition)
		return
	_map_edge_void = MapEdgeVoid.attach(self, _map, definition)


## Presentation-only procedural animation controller for skirmish units/buildings.
func get_animation_controller() -> SkirmishAnimationController:
	return _animations


## Presentation-only deterministic battlefield VFX controller (projectiles,
## hit sparks, death puffs, gather chips, heal glow, campfire embers).
func get_vfx_controller() -> BattlefieldVfxController:
	return _vfx


## Presentation-only off-screen culling controller. Hides entity visuals,
## selection rings, forest zone containers and distant scenery outside the
## camera frustum while the authoritative world keeps simulating.
func get_visibility_culler() -> VisibilityCullingController:
	if _visibility_culler != null and is_instance_valid(_visibility_culler):
		return _visibility_culler
	return null


## Presentation-only fog-of-war terrain shroud/by-id overlay controller.
func get_fog_controller() -> FogOfWarController:
	if _fog_controller != null and is_instance_valid(_fog_controller):
		return _fog_controller
	return null


## Presentation-only fog visibility presenter (last-seen ghosts + scenery).
func get_fog_presenter() -> FogVisibilityPresenter:
	if _fog_presenter != null and is_instance_valid(_fog_presenter):
		return _fog_presenter
	return null


## 3D rally flag shown for the selected own production building (presentation only).
func get_rally_marker() -> SkirmishRallyMarker:
	return _rally_marker


## World-space carried-resource badges above own Workers (presentation only).
func get_carry_indicators() -> SkirmishCarryIndicators:
	return _carry_indicators


## Presentation-only contextual world health bar layer (buildings + soldiers).
func get_world_health_bar_layer() -> WorldHealthBarLayer:
	return _world_health_bars


func get_behind_building_marker_layer() -> BehindBuildingMarkerLayer:
	return _behind_building_markers


## Presentation-only capture-site landmark/ring/progress layer (territory).
func get_territory_visuals() -> TerritorySiteVisualLayer:
	return _territory_visuals


func get_minimap() -> SkirmishMinimap:
	return _hud.get_minimap() if _hud != null else null


func get_player_nation_id() -> StringName:
	return _player_nation_id


func get_enemy_nation_id() -> StringName:
	return _enemy_nation_id


func _nation_display_name(nation_id: StringName) -> String:
	var definition: NationDefinition = NationRegistry.get_nation_definition(nation_id)
	if definition != null:
		return definition.display_name
	return String(nation_id)


## Shows/hides the whole HUD (including minimap and result overlay). The toggle
## stays available through the `toggle_hud` action (H / F10) while hidden.
func set_hud_visible(visible_now: bool) -> void:
	if _hud != null:
		_hud.set_hud_visible(visible_now)


func toggle_hud() -> bool:
	if _hud == null:
		return false
	return _hud.toggle_hud()


func is_hud_visible() -> bool:
	return _hud != null and _hud.is_hud_visible()


## Moves the camera to the centroid of the selection (own units first, else any
## selected entity). Returns false when nothing is selected or commands are off.
func focus_on_selection() -> bool:
	if _input_controller == null:
		return false
	return _input_controller.focus_selection()


func is_match_over() -> bool:
	return _match_over


func get_winner_player_id() -> int:
	return _winner_player_id


func is_backend_ready() -> bool:
	return _backend_ready


## Forces an immediate HUD/selection refresh from authoritative state.
func refresh_hud() -> void:
	_configure_vfx()
	_configure_tree_fx()
	_configure_hero_ranged_fx()
	_configure_hero_skills_fx()
	_configure_visibility_culling()
	_configure_fog_of_war()
	_sync_initial_state()


# --- Guided first-match tutorial (presentation only) --------------------------

func get_guided_tutorial_model() -> GuidedTutorialModel:
	return _tutorial_model


func get_guided_tutorial_panel() -> GuidedTutorialPanel:
	return _tutorial_panel


## "inactive" (off, completed and dismissed, or headless default), "expanded",
## "collapsed" (chip "Tutorial n / N"), "launcher" (skipped chip) or
## "completed" (celebration card).
func get_guided_tutorial_mode() -> StringName:
	return _tutorial_mode


func is_guided_tutorial_active() -> bool:
	return _tutorial_mode != &"inactive" and _tutorial_model != null


func is_guided_tutorial_visible() -> bool:
	return _tutorial_panel != null and _tutorial_panel.visible


func is_guided_tutorial_card_visible() -> bool:
	return (
		_tutorial_panel != null
		and _tutorial_panel.visible
		and _tutorial_panel.is_card_visible()
	)


func get_guided_tutorial_complete_timer() -> float:
	return _tutorial_complete_timer


## Hides the card into a compact "Tutorial n / N" chip for this match only.
## On the completed card it closes the celebration immediately.
func collapse_guided_tutorial() -> bool:
	if _tutorial_model == null or _tutorial_panel == null:
		return false
	if _tutorial_mode == &"completed":
		_dismiss_completed_tutorial()
		return true
	if _tutorial_mode != &"expanded":
		return false
	_tutorial_mode = &"collapsed"
	_apply_tutorial_panel_view()
	_sync_tutorial_visibility()
	return true


## Expands the collapsed chip again. Returns false unless collapsed.
func expand_guided_tutorial() -> bool:
	if _tutorial_model == null or _tutorial_panel == null:
		return false
	if _tutorial_mode != &"collapsed":
		return false
	_tutorial_mode = &"expanded"
	_refresh_guided_tutorial(true)
	return true


## Stops tutorial tracking for this match, records the skip and keeps a small
## "Tutorial" launcher chip that reopens it on demand.
func skip_guided_tutorial() -> bool:
	if _tutorial_model == null or _tutorial_panel == null:
		return false
	if _tutorial_model.is_completed() or _tutorial_mode == &"launcher" or _tutorial_mode == &"inactive":
		return false
	if not _tutorial_model.skip():
		return false
	GuidedTutorialState.mark_skipped()
	_tutorial_complete_timer = 0.0
	_tutorial_mode = &"launcher"
	_apply_tutorial_panel_view()
	_sync_tutorial_visibility()
	return true


## Reopens the panel from its launcher chip (resuming tracking and clearing the
## persisted skip) or shows the completed card again. Returns true when active.
func open_guided_tutorial() -> bool:
	if _tutorial_model == null or _tutorial_panel == null:
		return false
	if not _backend_ready:
		return false
	if _tutorial_model.is_completed():
		_tutorial_mode = &"completed"
		_tutorial_complete_timer = 0.0
		_apply_tutorial_panel_view()
		_sync_tutorial_visibility()
		return true
	if GuidedTutorialState.is_skipped() or _tutorial_model.is_skipped():
		GuidedTutorialState.clear_skipped()
		_tutorial_model.resume()
	_tutorial_mode = &"expanded"
	_refresh_guided_tutorial(true)
	return true


## Forces an immediate snapshot/panel refresh (events, tests, diagnostics).
func refresh_guided_tutorial() -> void:
	_refresh_guided_tutorial(true)


## Plain snapshot fed to the tutorial model (exposed for tests/diagnostics).
func get_guided_tutorial_snapshot() -> Dictionary:
	return _tutorial_snapshot()


func get_tree_fx() -> TreeFellingFxController:
	return _tree_fx


func get_hero_ranged_fx() -> HeroRangedProjectileFx:
	return _hero_ranged_fx


func get_hero_mount_presenter() -> HeroMountPresenter:
	return _hero_mount_presenter


func get_hero_skill_vfx() -> HeroSkillVfx:
	return _hero_skill_vfx


func _exit_tree() -> void:
	if _tree_fx != null and is_instance_valid(_tree_fx):
		_tree_fx.detach()
	if _hero_mount_presenter != null and is_instance_valid(_hero_mount_presenter):
		_hero_mount_presenter.detach()
	if _hero_skill_vfx != null and is_instance_valid(_hero_skill_vfx):
		_hero_skill_vfx.detach()
	if _combat_log_provider != null:
		_combat_log_provider.detach()
	if _threat_provider != null:
		_threat_provider.detach()
	if _audio_cues != null and is_instance_valid(_audio_cues):
		_audio_cues.detach()
	if _cursor_controller != null and is_instance_valid(_cursor_controller):
		_cursor_controller.restore_default_cursor()


# --- Pause menu + shared settings overlay ------------------------------------

func get_pause_menu() -> PauseMenu:
	return _pause_menu


func get_settings_overlay() -> SettingsOverlay:
	return _settings_overlay


func open_pause_menu() -> void:
	if _pause_menu == null:
		return
	if _pause_menu.is_open():
		return
	if _hud != null:
		_hud.close_research_panel()
	_pause_menu.set_surrender_available(can_surrender())
	_pause_menu.open()
	_set_menu_paused(true)
	pause_menu_toggled.emit(true)


func close_pause_menu() -> void:
	if _settings_overlay != null and _settings_overlay.is_open():
		_settings_overlay.close()
	if _pause_menu != null:
		_pause_menu.set_input_blocked(false)
		_pause_menu.close()
	if _menu_paused:
		_set_menu_paused(false)
		pause_menu_toggled.emit(false)


func open_settings(tab: StringName = &"game") -> void:
	if _pause_menu != null and not _pause_menu.is_open():
		_pause_menu.open()
		_set_menu_paused(true)
		pause_menu_toggled.emit(true)
	if _settings_overlay != null:
		_settings_overlay.open(tab)
		if _pause_menu != null and _pause_menu.is_open():
			_pause_menu.set_input_blocked(true)


func is_pause_menu_open() -> bool:
	return _pause_menu != null and _pause_menu.is_open()


func is_settings_open() -> bool:
	return _settings_overlay != null and _settings_overlay.is_open()


func is_menu_paused() -> bool:
	return _menu_paused


## Returns to the main menu: swaps scenes when this match is the active scene,
## otherwise (embedded/tests) only emits [signal main_menu_requested].
func return_to_main_menu() -> void:
	if _settings_overlay != null:
		_settings_overlay.close()
	if _pause_menu != null:
		_pause_menu.close()
	_set_menu_paused(false)
	main_menu_requested.emit()
	var tree: SceneTree = get_tree()
	if tree != null and tree.current_scene == self:
		LoadingScreen.finish_loading()
		var error: Error = LoadingScreen.go_to_scene(MAIN_MENU_SCENE_PATH)
		if error != OK:
			push_warning("SkirmishMatch: failed to open main menu (error %d)." % int(error))


func _setup_menus() -> void:
	var pause_scene: PackedScene = load(PAUSE_MENU_SCENE_PATH) as PackedScene
	if pause_scene != null:
		_pause_menu = pause_scene.instantiate() as PauseMenu
		if _pause_menu != null:
			_pause_menu.name = "PauseMenu"
			add_child(_pause_menu)
			_pause_menu.set_subtitle("%s — Skirmish vs AI" % _map_title_with_seed())
			_pause_menu.resumed.connect(close_pause_menu)
			_pause_menu.settings_requested.connect(open_settings)
			_pause_menu.restart_requested.connect(_on_pause_restart_requested)
			_pause_menu.surrender_requested.connect(_on_surrender_requested)
			_pause_menu.main_menu_requested.connect(return_to_main_menu)
			_pause_menu.set_surrender_available(can_surrender())
	var overlay_scene: PackedScene = load(SETTINGS_OVERLAY_SCENE_PATH) as PackedScene
	if overlay_scene != null:
		_settings_overlay = overlay_scene.instantiate() as SettingsOverlay
		if _settings_overlay != null:
			_settings_overlay.name = "SettingsOverlay"
			add_child(_settings_overlay)
			_settings_overlay.handle_cancel_input = false
			_settings_overlay.closed.connect(_on_settings_closed)
			_settings_overlay.setting_changed.connect(_on_setting_changed)


func _on_pause_restart_requested() -> void:
	close_pause_menu()
	request_rematch()


func _on_result_rematch_requested() -> void:
	request_rematch()


func _on_settings_closed() -> void:
	# The pause menu stays open underneath so closing settings returns to it.
	if _pause_menu != null and _pause_menu.is_open():
		_pause_menu.set_input_blocked(false)
		var resume_button: Button = _pause_menu.get_resume_button()
		if resume_button != null and is_instance_valid(resume_button):
			resume_button.grab_focus()
	else:
		close_pause_menu()


func _on_setting_changed(_key: StringName, _value: Variant) -> void:
	_apply_live_settings()


func _apply_live_settings() -> void:
	if _hud != null:
		_hud.set_controls_visible(bool(GameSettings.get_value(&"show_controls_in_match")))


func _set_menu_paused(paused: bool) -> void:
	if _menu_paused == paused:
		return
	_menu_paused = paused
	if _world != null and is_instance_valid(_world):
		if paused:
			_world_was_physics_processing = _world.is_physics_processing()
			_world_was_processing = _world.is_processing()
			if _world.has_method("set_auto_process"):
				_world.call("set_auto_process", false)
			_world.set_physics_process(false)
			_world.set_process(false)
		else:
			if _world.has_method("set_auto_process"):
				_world.call("set_auto_process", _world_was_physics_processing)
			_world.set_physics_process(_world_was_physics_processing)
			_world.set_process(_world_was_processing)
	if _animations != null and is_instance_valid(_animations):
		_animations.set_auto_process(not paused)
	if _vfx != null and is_instance_valid(_vfx):
		_vfx.set_auto_process(not paused)
	if _tree_fx != null and is_instance_valid(_tree_fx):
		_tree_fx.set_auto_process(not paused)
	if _hero_ranged_fx != null and is_instance_valid(_hero_ranged_fx):
		_hero_ranged_fx.set_auto_process(not paused)
	if _hero_skill_vfx != null and is_instance_valid(_hero_skill_vfx):
		_hero_skill_vfx.set_auto_process(not paused)
	if _hero_mount_presenter != null and is_instance_valid(_hero_mount_presenter):
		_hero_mount_presenter.set_auto_process(not paused)
	if _visibility_culler != null and is_instance_valid(_visibility_culler):
		_visibility_culler.set_auto_process(not paused)
	if _fog_controller != null and is_instance_valid(_fog_controller):
		_fog_controller.set_auto_process(not paused)
		if not paused and _backend_ready:
			_fog_controller.update_now()
	if _fog_presenter != null and is_instance_valid(_fog_presenter):
		_fog_presenter.set_auto_process(not paused)
		if not paused and _backend_ready:
			_fog_presenter.update_now()
	if _audio_cues != null and is_instance_valid(_audio_cues):
		_audio_cues.set_auto_process(not paused)
	if _world_health_bars != null and is_instance_valid(_world_health_bars):
		_world_health_bars.set_auto_process(not paused)
		_world_health_bars.set_display_enabled(not paused)
	if _behind_building_markers != null and is_instance_valid(_behind_building_markers):
		_behind_building_markers.set_auto_process(not paused)
		_behind_building_markers.set_display_enabled(not paused)
	if _hud != null:
		var minimap: SkirmishMinimap = _hud.get_minimap()
		if minimap != null and is_instance_valid(minimap):
			minimap.set_auto_process(not paused)
	if _input_controller != null:
		_input_controller.set_commands_enabled(not paused and not _match_over)
	if _hero_controller != null:
		_hero_controller.set_controls_enabled(not paused and not _match_over)
	if paused and _build_placer != null and _build_placer.is_active():
		_build_placer.cancel(false)
		_hud.set_build_mode_active(&"")
		_update_build_hint()
	if _hud != null:
		_hud.set_input_blocked(paused)
		_hud.set_territory_auto_process(not paused)
	_sync_tutorial_visibility()


func _on_hero_mode_changed(active: bool) -> void:
	if _input_controller != null:
		_input_controller.set_commands_enabled(not active and not _menu_paused and not _match_over)
	if active and _build_placer != null and _build_placer.is_active():
		_build_placer.cancel(false)
		_hud.set_build_mode_active(&"")
		_update_build_hint()
	if _world_health_bars != null and is_instance_valid(_world_health_bars):
		_world_health_bars.set_hero_mode_active(active)
	_configure_visibility_culling()
	_configure_fog_of_war()


## Active world camera for health bar projection: third-person hero camera while
## hero mode is on, otherwise the RTS rig camera.
func _get_active_world_camera() -> Camera3D:
	if (
		_hero_controller != null and is_instance_valid(_hero_controller)
		and _hero_controller.is_hero_mode_active()
	):
		return _hero_controller.get_camera()
	if _camera_rig != null and is_instance_valid(_camera_rig):
		return _camera_rig.get_camera()
	return null


# --- Wiring internals --------------------------------------------------------

func _resolve_world() -> Node3D:
	var existing: Node3D = get_node_or_null(^"SkirmishWorld") as Node3D
	if existing != null and existing.get_script() != null:
		return existing
	if not ResourceLoader.exists(WORLD_SCRIPT_PATH):
		return existing
	var world_script: Script = load(WORLD_SCRIPT_PATH) as Script
	if world_script == null:
		return existing
	var instance: Variant = world_script.new()
	if not (instance is Node3D):
		return existing
	var created: Node3D = instance as Node3D
	if existing != null:
		# Scene stub without its script yet: swap in the real backend node.
		var index: int = existing.get_index()
		if existing.get_parent() == self:
			remove_child(existing)
			existing.queue_free()
		created.name = "SkirmishWorld"
		add_child(created)
		move_child(created, index)
		return created
	created.name = "SkirmishWorld"
	add_child(created)
	return created


## Binds procedural animations to the started world. Called after start_match()
## so every starting unit/building is already registered; the controller also
## listens for later entity_spawned/entity_removed signals. Safe if the world is
## missing or was freed/replaced (refresh re-reads world selectables).
func _configure_animations() -> void:
	if _animations == null or not is_instance_valid(_animations):
		return
	if _world == null or not is_instance_valid(_world):
		_animations.configure(null)
		return
	_animations.configure(_world)
	_animations.refresh_from_world()


## Binds the presentation-only VFX controller to the started world. Mirrors
## [method _configure_animations]; safe if the world is missing/freed.
func _configure_vfx() -> void:
	if _vfx == null or not is_instance_valid(_vfx):
		return
	if _world == null or not is_instance_valid(_world):
		_vfx.detach()
		return
	if _vfx.get_world() == _world:
		return
	_vfx.configure(_world)


## Binds the presentation-only tree-felling FX controller (falling ghost, chips,
## stump) to the started world. Reconfigures on world replacement.
func _configure_tree_fx() -> void:
	if _tree_fx == null or not is_instance_valid(_tree_fx):
		return
	if _world == null or not is_instance_valid(_world):
		_tree_fx.detach()
		return
	if _tree_fx.get_world() == _world:
		return
	_tree_fx.configure(_world)


## Binds the pooled hero ranged projectile FX to the started world (idempotent
## per world so a HUD refresh never clears in-flight shots).
func _configure_hero_ranged_fx() -> void:
	if _hero_ranged_fx == null or not is_instance_valid(_hero_ranged_fx):
		return
	var has_bound: bool = _hero_ranged_fx.has_meta(&"bound_world")
	var bound_world: Variant = _hero_ranged_fx.get_meta(&"bound_world") if has_bound else null
	if _world == null or not is_instance_valid(_world):
		if has_bound:
			_hero_ranged_fx.remove_meta(&"bound_world")
			_hero_ranged_fx.configure(null)
		return
	if has_bound and bound_world == _world:
		return
	_hero_ranged_fx.set_meta(&"bound_world", _world)
	_hero_ranged_fx.configure(_world)


## Binds the mount presenter and pooled hero skill VFX to the live world
## (idempotent per world so a HUD refresh never resets active effects).
func _configure_hero_skills_fx() -> void:
	for fx_node: Node in [_hero_mount_presenter, _hero_skill_vfx]:
		if fx_node == null or not is_instance_valid(fx_node):
			continue
		var has_bound: bool = fx_node.has_meta(&"bound_world")
		var bound_world: Variant = fx_node.get_meta(&"bound_world") if has_bound else null
		if _world == null or not is_instance_valid(_world):
			if has_bound:
				fx_node.remove_meta(&"bound_world")
				fx_node.call("configure", null)
			continue
		if has_bound and bound_world == _world:
			continue
		fx_node.set_meta(&"bound_world", _world)
		fx_node.call("configure", _world)


## Binds the presentation-only culling controller to the live camera, world and
## map (auto-registers forest zones and scenery MultiMesh ranges) and hands its
## frustum predicate to the animation/VFX hooks. Called after the world starts
## and again on refresh so replaced worlds re-register cleanly.
func _configure_visibility_culling() -> void:
	if _visibility_culler == null or not is_instance_valid(_visibility_culler):
		return
	var hero_camera_active: bool = _hero_controller != null and _hero_controller.is_hero_mode_active()
	var camera: Camera3D = (
		_hero_controller.get_camera() if hero_camera_active
		else (_camera_rig.get_camera() if _camera_rig != null else null)
	)
	var world: Node3D = _world if _world != null and is_instance_valid(_world) else null
	_visibility_culler.configure(camera, world, _map)
	if world != null and world.has_method("is_entity_visible_to") and world.has_method("is_position_visible_to"):
		var viewer_id: int = LOCAL_PLAYER_ID
		_visibility_culler.set_visibility_filter(
			func(entity: Node3D) -> bool:
				if world.has_method("is_fog_enabled") and not bool(world.call("is_fog_enabled")):
					return true
				# Fog entity rule (AoE2-like): own/allied/visible entities show;
				# hostile units & live animals need current vision; neutral static
				# resources stay drawn once EXPLORED (hidden only while UNEXPLORED).
				if _fog_presenter != null and is_instance_valid(_fog_presenter) and _fog_presenter.is_active():
					return not _fog_presenter.is_entity_hidden_by_fog(entity)
				return not FogVisibilityPresenter.is_entity_hidden_by_fog_rule(
					world, viewer_id, entity
				),
			func(position: Vector3) -> bool:
				if world.has_method("is_fog_enabled") and not bool(world.call("is_fog_enabled")):
					return true
				# Position filter stays "currently VISIBLE": animations and VFX
				# anchored in explored cells must not leak unseen enemy activity.
				return bool(world.call("is_position_visible_to", viewer_id, position))
		)
	else:
		_visibility_culler.set_visibility_filter()
	if camera != null:
		if _animations != null and is_instance_valid(_animations):
			_animations.set_visibility_provider(_visibility_culler.is_position_visible)
		if _vfx != null and is_instance_valid(_vfx):
			_vfx.set_visibility_provider(_visibility_culler.is_position_visible)
		if _tree_fx != null and is_instance_valid(_tree_fx):
			_tree_fx.set_visibility_provider(_visibility_culler.is_position_visible)
	else:
		if _animations != null and is_instance_valid(_animations):
			_animations.clear_visibility_provider()
		if _vfx != null and is_instance_valid(_vfx):
			_vfx.clear_visibility_provider()
		if _tree_fx != null and is_instance_valid(_tree_fx):
			_tree_fx.clear_visibility_provider()
	_visibility_culler.update_now()


## Binds the presentation-only fog shroud and visibility presenter to the live
## world/map for the local viewer, and subscribes to the world's visibility
## revision signal. Idempotent; safe with fog disabled (nothing overlaid).
func _configure_fog_of_war() -> void:
	# Reconfigure only when the binding changes: a full configure clears
	# last-seen snapshots/ghosts and rescans map scenery, so HUD refreshes and
	# hero-mode toggles must reuse the live binding. In-place map rebuilds are
	# picked up through the map's `map_ready` signal and `update_now()`.
	var same_binding: bool = (
		_fog_bound_world == _world
		and _fog_bound_map == _map
		and _fog_bound_player_id == LOCAL_PLAYER_ID
		and _fog_controller != null and is_instance_valid(_fog_controller)
		and _fog_presenter != null and is_instance_valid(_fog_presenter)
	)
	if not same_binding:
		if _fog_controller != null and is_instance_valid(_fog_controller):
			_fog_controller.configure(_world, _map, LOCAL_PLAYER_ID)
		if _fog_presenter != null and is_instance_valid(_fog_presenter):
			_fog_presenter.configure(_world, _map, LOCAL_PLAYER_ID)
		_fog_bound_world = _world
		_fog_bound_map = _map
		_fog_bound_player_id = LOCAL_PLAYER_ID
		# The presenter is now bound: re-run the culler so its fog entity filter
		# reflects the initial explored/visible state immediately.
		if _visibility_culler != null and is_instance_valid(_visibility_culler):
			_visibility_culler.update_now()
	if _fog_controller != null and is_instance_valid(_fog_controller):
		_fog_controller.set_auto_process(not _menu_paused)
		_fog_controller.update_now()
	if _fog_presenter != null and is_instance_valid(_fog_presenter):
		_fog_presenter.set_auto_process(not _menu_paused)
		_fog_presenter.update_now()
	if _world != null and is_instance_valid(_world) and _world.has_signal(&"visibility_updated"):
		var vis_sig: Signal = Signal(_world, &"visibility_updated")
		if not vis_sig.is_connected(_on_world_visibility_updated):
			vis_sig.connect(_on_world_visibility_updated)


func _on_world_visibility_updated(player_id: int) -> void:
	if _menu_paused or player_id != LOCAL_PLAYER_ID:
		return
	if _fog_controller != null and is_instance_valid(_fog_controller):
		_fog_controller.update_now()
	if _visibility_culler != null and is_instance_valid(_visibility_culler):
		_visibility_culler.update_now()
	if _selection != null:
		_selection.flush_hidden()
	_refresh_minimap()


func _setup_providers() -> void:
	_combat_log_provider = CombatLogProvider.new(64)
	# Enemy actions must never reach the local combat log: only events that
	# concern LOCAL_PLAYER_ID (owner fields or resolved entity owners) and
	# global world topics are stored. Resolved lazily at event time.
	_combat_log_provider.set_local_player_id(LOCAL_PLAYER_ID)
	_combat_log_provider.set_entity_owner_resolver(_resolve_entity_owner_player_id)
	var bounds := Rect2(-22.0, -19.0, 44.0, 38.0)
	var bounds_raw: Variant = _world_call(&"get_bounds", [])
	if bounds_raw is Rect2 and (bounds_raw as Rect2).size.x > 0.0 and (bounds_raw as Rect2).size.y > 0.0:
		bounds = bounds_raw as Rect2
	_threat_provider = MinimapThreatProvider.new(bounds, 32)
	_counter_hints = CounterHintProvider.new()
	_audio_cues = AudioCueService.new()
	_audio_cues.name = "AudioCueService"
	add_child(_audio_cues)
	_audio_cues.set_auto_process(not _menu_paused)


func _configure_minimap() -> void:
	var minimap: SkirmishMinimap = _hud.get_minimap()
	if minimap == null:
		return
	minimap.set_map_name(_map_title_with_seed())
	if _map != null and _map.definition != null:
		minimap.set_map_definition(_map.definition)
	minimap.set_threat_provider(_threat_provider)
	minimap.set_auto_process(not _menu_paused)
	minimap.configure(_world, _camera_rig, _selection, _input_controller)
	if not minimap.feedback.is_connected(_on_feedback):
		minimap.feedback.connect(_on_feedback)
	minimap.refresh()


func _refresh_minimap() -> void:
	var minimap: SkirmishMinimap = _hud.get_minimap()
	if minimap != null and is_instance_valid(minimap):
		minimap.refresh()


func _connect_world_signals() -> void:
	if _world == null:
		return
	var bindings: Array[Array] = [
		[&"resources_changed", _on_world_resources_changed],
		[&"food_changed", _on_world_food_changed],
		[&"population_changed", _on_world_population_changed],
		[&"match_ended", _on_world_match_ended],
		[&"feedback", _on_world_feedback],
		[&"entity_spawned", _on_world_entity_spawned],
		[&"entity_removed", _on_world_entity_removed],
		[&"building_completed", _on_world_building_completed],
		[&"unit_trained", _on_world_unit_trained],
		[&"worker_specialized", _on_world_worker_specialized],
		[&"research_started", _on_world_research_started],
		[&"research_completed", _on_world_research_completed],
		[&"age_advance_started", _on_world_age_advance_started],
		[&"age_advanced", _on_world_age_advanced],
		[&"building_upgraded", _on_world_building_upgraded],
		[&"garrison_alarm_changed", _on_world_garrison_alarm_changed],
		[&"rally_point_changed", _on_world_rally_point_changed],
		[&"unit_converted", _on_world_unit_converted],
		[&"unit_conversion_reverted", _on_world_unit_conversion_reverted],
		[&"hero_died", _on_world_hero_died],
		[&"hero_spawned", _on_world_hero_spawned],
		[&"hero_relic_picked_up", _on_world_relic_changed],
		[&"hero_relic_dropped", _on_world_relic_changed],
		[&"hero_skill_used", _on_world_hero_skill_used],
		[&"hero_mount_changed", _on_world_hero_mount_changed],
		[&"capture_site_owner_changed", _on_world_site_owner_changed],
		[&"capture_site_contested_changed", _on_world_site_contested_changed],
		[&"match_score_changed", _on_world_score_changed],
		[&"under_attack_alert", _on_world_under_attack_alert],
		[&"unit_morale_changed", _on_world_unit_morale_changed],
	]
	for binding: Array in bindings:
		var signal_name: StringName = binding[0]
		var callback: Callable = binding[1]
		if _world.has_signal(signal_name) and not _world.is_connected(signal_name, callback):
			_world.connect(signal_name, callback)


func _navigation_force_update() -> void:
	if not is_inside_tree():
		return
	var world_3d: World3D = get_world_3d()
	if world_3d != null:
		NavigationServer3D.map_force_update(world_3d.navigation_map)


func _map_name() -> String:
	var map_definition: MapDefinition = _map.definition if _map != null else null
	return SkirmishMatchResultAdapter.map_name(map_definition)


func _map_title_with_seed() -> String:
	var base: String = _map_name()
	if _map != null and _map.definition != null and _map.definition.terrain_seed > 0:
		return "%s #%d" % [base, _map.definition.terrain_seed]
	return base


func _world_call(method_name: StringName, args: Array = []) -> Variant:
	return QUERIES.world_call(_world, method_name, args)


# --- World signal handlers ---------------------------------------------------

func _on_world_resources_changed(player_id: int, wood: int, stone: int, gold: int) -> void:
	if player_id != LOCAL_PLAYER_ID:
		return
	_resources = {
		"wood": wood, "stone": stone, "gold": gold,
		"food": int(_resources.get("food", 0)),
	}
	_hud.update_resources(wood, stone, gold, int(_resources.food))
	_update_build_hint()


func _on_world_food_changed(player_id: int, food: int) -> void:
	if player_id != LOCAL_PLAYER_ID:
		return
	_resources["food"] = food
	_hud.update_food(food)
	_update_build_hint()


func _on_world_population_changed(player_id: int, used: int, cap: int) -> void:
	if player_id != LOCAL_PLAYER_ID:
		return
	_population = {"used": used, "cap": cap}
	_hud.update_population(used, cap)


func _on_world_rally_point_changed(_building_entity_id: int, _rally_point: Vector3) -> void:
	_refresh_rally_marker()


func _on_world_feedback(player_id: int, message: String, is_error: bool) -> void:
	if player_id != LOCAL_PLAYER_ID and player_id != 0:
		return
	if _match_over:
		return
	_hud.show_feedback(message, is_error)
	_log_feedback_message(message)


func _on_feedback(message: String, is_error: bool) -> void:
	if _match_over and is_error:
		return
	_hud.show_feedback(message, is_error)
	_log_feedback_message(message)


func _log_feedback_message(message: String) -> void:
	if _combat_log_provider == null:
		return
	var clean: String = message.strip_edges()
	if clean.is_empty() or clean == _last_logged_feedback:
		return
	_last_logged_feedback = clean
	_combat_log_provider.add_entry(clean, CombatLogProvider.CATEGORY_GENERAL)
	_sync_combat_log()


func _sync_combat_log() -> void:
	if _hud == null or _combat_log_provider == null:
		return
	var recent: Array[Dictionary] = _combat_log_provider.get_recent(HUD_MAX_COMBAT_LOG_ENTRIES)
	_hud.update_combat_log(recent)


func _on_world_entity_spawned(entity: Variant) -> void:
	if _stats_tracker != null:
		_stats_tracker.record_entity_spawned(entity)
	_update_build_hint()


func _on_world_entity_removed(entity_id: int) -> void:
	if _stats_tracker != null:
		_stats_tracker.record_entity_removed(entity_id)
	if _selection != null:
		_selection.prune_invalid()
	_sync_garrison_aura_layer()
	_refresh_hud(true)


func _on_world_site_owner_changed(
	_site_id: StringName, _owner_team: int, _capturing_team: int
) -> void:
	_refresh_territory_views()


func _on_world_site_contested_changed(_site_id: StringName, _contested: bool) -> void:
	_refresh_territory_views()


func _on_world_score_changed(_team_id: int, _score: float) -> void:
	_refresh_territory_views()


func _refresh_territory_views() -> void:
	_configure_territory_visuals()
	if _hud != null:
		_hud.refresh_territory_hud()
	_refresh_minimap()


## Creates (once) and re-syncs the capture-site landmark layer from the world.
func _configure_territory_visuals() -> void:
	if _territory_visuals == null or not is_instance_valid(_territory_visuals):
		_territory_visuals = TerritorySiteVisualLayer.new()
		_territory_visuals.name = "TerritorySiteVisuals"
		add_child(_territory_visuals)
	_territory_visuals.sync_from_world(_world)
	_territory_sync_accumulator = 0.0


## Best-effort owner id for world signal payloads; null/freed/missing -> -1.
func _entity_owner_player_id(entity: Variant) -> int:
	return QUERIES.entity_owner_player_id(entity)


## Combat-log entity-owner resolver: resolves entity ids at event time via the
## authoritative world; freed/missing/ownerless entities return -1 (unknown).
func _resolve_entity_owner_player_id(entity_id: int) -> int:
	if entity_id <= 0 or _world == null or not is_instance_valid(_world):
		return -1
	var raw_entity: Variant = _world_call(&"get_entity_by_id", [entity_id])
	return _entity_owner_player_id(raw_entity)


func _on_world_building_completed(building: Variant) -> void:
	if _stats_tracker != null:
		_stats_tracker.record_building_completed(building)
	if _match_over:
		return
	# Only the local player's own completions toast and enter the log; enemy
	# and AI construction stays silent while the HUD still refreshes.
	if _entity_owner_player_id(building) != LOCAL_PLAYER_ID:
		_refresh_hud(true)
		return
	var display_name: String = "Building"
	if building != null and is_instance_valid(building):
		display_name = str(building.call("get_display_name"))
	_hud.show_feedback("%s completed." % display_name, false)
	_log_feedback_message("%s completed." % display_name)
	_refresh_hud(true)


func _on_world_unit_trained(unit: Variant) -> void:
	if _stats_tracker != null:
		_stats_tracker.record_unit_trained(unit)
	if _entity_owner_player_id(unit) == LOCAL_PLAYER_ID and _is_military_tutorial_unit(unit):
		_tutorial_military_trained += 1
	if _match_over:
		return
	# Enemy/AI training never shows a toast or log entry for the local player.
	if _entity_owner_player_id(unit) != LOCAL_PLAYER_ID:
		_refresh_hud(true)
		return
	var display_name: String = "Unit"
	if unit != null and is_instance_valid(unit):
		display_name = str(unit.call("get_display_name"))
	_hud.show_feedback("%s trained." % display_name, false)
	_log_feedback_message("%s trained." % display_name)
	_refresh_hud(true)


func _on_world_unit_converted(unit: Variant, _from_player_id: int, _to_player_id: int, _duration_seconds: float) -> void:
	if _stats_tracker != null:
		_stats_tracker.record_unit_owner_changed(unit, _entity_owner_player_id(unit))
	_handle_unit_owner_changed(unit)


func _on_world_unit_conversion_reverted(unit: Variant, _to_player_id: int) -> void:
	if _stats_tracker != null:
		_stats_tracker.record_unit_owner_changed(unit, _entity_owner_player_id(unit))
	_handle_unit_owner_changed(unit)


## Drops selected units the local player no longer owns and refreshes panels.
## Team-color visuals are re-tinted by SkirmishUnitEntity.set_owner_player_id.
func _handle_unit_owner_changed(_unit: Variant) -> void:
	if _match_over or _selection == null:
		return
	for selected: Variant in _selection.get_selected():
		if selected == null or not is_instance_valid(selected):
			continue
		if StringName(str(selected.call("get_entity_kind"))) != &"unit":
			continue
		if int(selected.get("owner_player_id")) != LOCAL_PLAYER_ID:
			_selection.deselect(selected)
	_selection.prune_invalid()
	_refresh_selection_card()
	_sync_train_panel(true)
	_sync_worker_panel(true)
	_refresh_minimap()


func _on_world_match_ended(winner_player_id: int) -> void:
	if _match_over:
		return
	_match_over = true
	_winner_player_id = winner_player_id
	if _input_controller != null:
		_input_controller.set_commands_enabled(false)
	if _hero_controller != null and _hero_controller.is_hero_mode_active():
		_hero_controller.exit_hero_mode(&"match_over")
	if _build_placer != null:
		_build_placer.cancel(false)
	if _selection != null:
		_selection.clear()
	if _rally_marker != null:
		_rally_marker.hide_marker()
	if _carry_indicators != null:
		_carry_indicators.clear_all()
	if _world_health_bars != null and is_instance_valid(_world_health_bars):
		_world_health_bars.set_auto_process(false)
		_world_health_bars.set_display_enabled(false)
		_world_health_bars.clear_all()
	if _behind_building_markers != null and is_instance_valid(_behind_building_markers):
		_behind_building_markers.set_auto_process(false)
		_behind_building_markers.set_display_enabled(false)
		_behind_building_markers.clear_all()
	if _garrison_aura_layer != null and is_instance_valid(_garrison_aura_layer):
		_garrison_aura_layer.clear()
	if _income_aura_layer != null and is_instance_valid(_income_aura_layer):
		_income_aura_layer.clear()
	if _relic_visual_layer != null and is_instance_valid(_relic_visual_layer):
		_relic_visual_layer.clear()
	_train_panel_signature = "0"
	_selected_building_for_train = null
	_worker_panel_presenter.reset_signature()
	_hud.set_build_mode_active(&"")
	_hud.set_build_menu_available(false)
	_hud.set_build_hint("Skirmish complete — press Enter to skirmish again.")
	_hud.show_feedback("", false)
	_hud.clear_selection_summary()
	_hud.set_selection_chips([], 0)
	_hud.show_train_options(null)
	_hud.show_worker_actions([], [])
	_hud.close_research_panel()
	_hud.set_combat_log_open(false)
	_hud.set_hud_visible(true)
	if _pause_menu != null:
		_pause_menu.set_surrender_available(false)
	_hud.show_match_result(build_match_result_snapshot())
	_refresh_guided_tutorial(true)


## Builds the rich result snapshot from authoritative world result state plus
## tracked presentation stats. Safe against legacy/stub worlds missing getters.
func build_match_result_snapshot() -> Dictionary:
	var map_definition: MapDefinition = _map.definition if _map != null else null
	return SkirmishMatchResultAdapter.build_snapshot(
		_world,
		_stats_tracker,
		map_definition,
		_nation_display_name(_player_nation_id),
		_winner_player_id,
		LOCAL_PLAYER_ID
	)


func _local_team_id() -> int:
	return SkirmishMatchResultAdapter.local_team_id(_world, LOCAL_PLAYER_ID)


func _player_team_id(player_id: int) -> int:
	return SkirmishMatchResultAdapter.player_team_id(_world, player_id)


# --- UI intent handlers ------------------------------------------------------

func _on_selection_changed() -> void:
	if _match_over:
		return
	_refresh_guided_tutorial(true)
	_refresh_selection_card()
	_sync_train_panel(true)
	_sync_worker_panel(true)
	_refresh_rally_marker()
	_refresh_minimap()
	_sync_garrison_aura_layer()
	_sync_income_aura_layer()
	if (
		_build_placer != null and _build_placer.is_active()
		and _selection.get_owned_worker_ids(LOCAL_PLAYER_ID).is_empty()
	):
		_build_placer.cancel(false)
		_hud.show_feedback("Placement cancelled — no Worker selected.", true)
	_update_build_hint()


func _on_build_button_pressed(building_id: StringName) -> void:
	if _match_over or _input_controller == null:
		return
	if _build_placer.is_active() and _build_placer.get_active_building_id() == building_id:
		_build_placer.cancel()
		return
	var started: bool = _input_controller.begin_build_placement(building_id)
	if not started:
		_hud.set_build_mode_active(&"")
	_update_build_hint()


func _on_placement_mode_changed(active: bool, building_id: StringName) -> void:
	_hud.set_build_mode_active(building_id if active else &"")
	_update_build_hint()


func _on_wall_line_placed(result: Dictionary) -> void:
	if _match_over:
		return
	if int(result.get("placed_count", 0)) <= 0:
		return
	_refresh_hud(true)


func _on_placement_succeeded(building: Variant, building_id: StringName) -> void:
	if _match_over:
		return
	var display_name: String = _building_display_name(building_id)
	if building != null and is_instance_valid(building):
		display_name = str(building.call("get_display_name"))
	_hud.show_feedback("Construction site placed: %s. Workers assigned." % display_name, false)
	_refresh_hud(true)


func _on_train_button_pressed(unit_id: StringName) -> void:
	if _match_over or _selection == null:
		return
	var building: Variant = _selection.find_owned_constructed_building(LOCAL_PLAYER_ID, unit_id)
	if building == null:
		_hud.show_feedback("Select a constructed building that trains this unit.", true)
		return
	var raw: Variant = _world_call(&"request_train", [LOCAL_PLAYER_ID, int(building.entity_id), unit_id])
	var ok: bool = false
	var reason: StringName = &"cannot_train"
	if raw is Dictionary:
		var result: Dictionary = raw as Dictionary
		ok = bool(result.get("ok", false))
		reason = StringName(result.get("reason", &"ok" if ok else &"cannot_train"))
	if ok:
		_hud.show_feedback("Training %s." % _unit_display_name(unit_id), false)
	else:
		_hud.show_feedback(SkirmishHudFormat.describe_reason(reason), true)
	_refresh_hud(true)


func _on_drill_button_pressed(building_entity_id: int, unit_id: StringName) -> void:
	if _match_over or _selection == null:
		return
	var worker: Variant = _first_selected_own_worker()
	if worker == null:
		_hud.show_feedback("Select your own Worker first.", true)
		return
	var before_feedback: String = _hud.get_feedback_text()
	var raw: Variant = _world_call(&"request_drill_worker", [
		LOCAL_PLAYER_ID, int(worker.get("entity_id")), building_entity_id, unit_id,
	])
	var ok: bool = false
	var reason: StringName = &"cannot_train"
	if raw is Dictionary:
		var result: Dictionary = raw as Dictionary
		ok = bool(result.get("ok", false))
		reason = StringName(result.get("reason", &"ok" if ok else &"cannot_train"))
	# The world emits its own feedback toast; only add a fallback when it did not.
	if _hud.get_feedback_text() == before_feedback and (ok or _hud.get_feedback_text().is_empty()):
		if ok:
			_hud.show_feedback("Drill started: %s." % _unit_display_name(unit_id), false)
		else:
			_hud.show_feedback(SkirmishHudFormat.describe_reason(reason), true)
	if ok and _selection != null:
		# The consumed Worker is queue_free'd by the world; drop it from the
		# selection now so the Worker panel hides on this same frame.
		_selection.deselect(worker)
	if _selection != null:
		_selection.prune_invalid()
	_refresh_hud(true)


func _on_focus_button_pressed() -> void:
	focus_on_selection()


func _on_hud_toggle_button_pressed() -> void:
	toggle_hud()


func _on_specialize_button_pressed(specialization_id: StringName) -> void:
	if _match_over or _selection == null:
		return
	var worker: Variant = _first_selected_own_worker()
	if worker == null:
		_hud.show_feedback("Select your own Worker first.", true)
		return
	var before_feedback: String = _hud.get_feedback_text()
	var raw: Variant = _world_call(&"request_specialize_worker", [
		LOCAL_PLAYER_ID, int(worker.get("entity_id")), specialization_id,
	])
	var ok: bool = false
	var reason: StringName = &"unknown_specialization"
	if raw is Dictionary:
		var result: Dictionary = raw as Dictionary
		ok = bool(result.get("ok", false))
		reason = StringName(result.get("reason", &"ok" if ok else &"unknown_specialization"))
	if _hud.get_feedback_text() == before_feedback and (ok or _hud.get_feedback_text().is_empty()):
		if ok:
			_hud.show_feedback("Worker specialized as %s." % _specialization_display_name(specialization_id), false)
		else:
			_hud.show_feedback(SkirmishHudFormat.describe_reason(reason), true)
	_refresh_hud(true)


func _on_age_advance_requested() -> void:
	if _match_over:
		return
	var result: Variant = _world_call(&"request_advance_age", [LOCAL_PLAYER_ID])
	if not (result is Dictionary):
		_on_feedback("Cannot advance age.", true)
	_refresh_hud(true)


func _on_research_requested(tech_id: StringName) -> void:
	if _match_over or tech_id == &"":
		return
	var result: Variant = _world_call(&"request_research", [LOCAL_PLAYER_ID, tech_id])
	if not (result is Dictionary):
		_on_feedback("Cannot research that technology.", true)
	_refresh_hud(true)


func _on_upgrade_option_requested(building_entity_id: int, target_id: StringName = &"") -> void:
	if _match_over or building_entity_id <= 0:
		return
	var args: Array = [LOCAL_PLAYER_ID, building_entity_id]
	if target_id != &"" and _world_accepts_upgrade_target():
		args.append(target_id)
	var result: Variant = _world_call(&"request_upgrade_building", args)
	if not (result is Dictionary):
		_on_feedback("Cannot upgrade that building.", true)
	_refresh_hud(true)


## Cancel / refund / repair lifecycle intents: the authoritative world validates
## ownership, state and costs, emits contextual feedback and updates the HUD.
func _on_cancel_construction_requested(building_entity_id: int) -> void:
	if _match_over or building_entity_id <= 0:
		return
	_world_call(&"request_cancel_construction", [LOCAL_PLAYER_ID, building_entity_id])
	if _selection != null:
		_selection.prune_invalid()
	_refresh_hud(true)


func _on_cancel_production_requested(building_entity_id: int, index: int = -1) -> void:
	if _match_over or building_entity_id <= 0:
		return
	_world_call(&"request_cancel_production", [LOCAL_PLAYER_ID, building_entity_id, index])
	_refresh_hud(true)


func _on_cancel_research_requested(tech_id: StringName) -> void:
	if _match_over or tech_id == &"":
		return
	_world_call(&"request_cancel_research", [LOCAL_PLAYER_ID, tech_id])
	_refresh_hud(true)


func _on_cancel_upgrade_requested(building_entity_id: int) -> void:
	if _match_over or building_entity_id <= 0:
		return
	_world_call(&"request_cancel_upgrade", [LOCAL_PLAYER_ID, building_entity_id])
	_refresh_hud(true)


func _on_repair_requested(building_entity_id: int) -> void:
	if _match_over or building_entity_id <= 0 or _selection == null:
		return
	var worker_ids: Array[int] = []
	for raw_id: Variant in _selection.get_owned_worker_ids(LOCAL_PLAYER_ID):
		worker_ids.append(int(raw_id))
	_world_call(&"request_repair", [LOCAL_PLAYER_ID, worker_ids, building_entity_id])
	_refresh_hud(true)


## Town Center Hero tab recall request: the server validates the fallen hero,
## completed Town Center, space and cost and deducts atomically. Success
## feedback arrives through the world `feedback` signal.
func _on_hero_recall_requested() -> void:
	if _match_over:
		return
	var raw: Variant = _world_call(&"request_recall_hero", [LOCAL_PLAYER_ID])
	if not (raw is Dictionary):
		_hud.show_feedback(SkirmishHudFormat.describe_reason(&"town_center_required"), true)
		return
	var result: Dictionary = raw as Dictionary
	if not bool(result.get("ok", false)):
		var reason: StringName = StringName(str(result.get("reason", &"")))
		_hud.show_feedback(SkirmishHudFormat.describe_reason(reason), true)
	_refresh_hud(true)


func _on_world_garrison_alarm_changed(_player_id: int, _host_ids: Array[int], _active: bool) -> void:
	_refresh_hud(true)
	_sync_garrison_aura_layer()


## Garrison tab tile: forwards selected host ids to the authoritative world.
func _on_garrison_alarm_requested(building_ids: Array[int]) -> void:
	if _match_over or _world == null or not is_instance_valid(_world):
		return
	if not _world.has_method("request_garrison_alarm"):
		return
	_world.call("request_garrison_alarm", LOCAL_PLAYER_ID, building_ids, -1)
	_refresh_hud(true)
	_sync_garrison_aura_layer()


## Releases all occupants from the selected garrison building.
func _on_garrison_release_requested(building_entity_id: int) -> void:
	if _match_over or _world == null or not is_instance_valid(_world):
		return
	if not _world.has_method("request_release_garrison_occupants"):
		return
	_world.call("request_release_garrison_occupants", LOCAL_PLAYER_ID, building_entity_id)
	_refresh_hud(true)
	_sync_garrison_aura_layer()


## AoE-style transport "Unload All" tile: lands all passengers at the nearest
## safe shore/dock/ford through the authoritative world.
func _on_ship_unload_requested(ship_entity_id: int) -> void:
	if _match_over or _world == null or not is_instance_valid(_world):
		return
	if not _world.has_method("request_ship_unload"):
		return
	_world.call("request_ship_unload", LOCAL_PLAYER_ID, ship_entity_id)
	_refresh_hud(true)


## Selection-only aura rings: hidden unless an own completed host is selected.
func _sync_garrison_aura_layer() -> void:
	if _garrison_aura_layer == null or not is_instance_valid(_garrison_aura_layer):
		return
	if _match_over or _selection == null or _world == null:
		_garrison_aura_layer.clear()
		return
	_garrison_aura_layer.sync_from_world(_world, _selection.get_selected(), LOCAL_PLAYER_ID)


func get_garrison_aura_layer() -> GarrisonAuraVisualLayer:
	return _garrison_aura_layer


## Selection-only 8 m Field aura rings + counted Field highlights (Farm/Mill).
func get_income_aura_layer() -> IncomeAuraVisualLayer:
	return _income_aura_layer


## Presentation-only world beacons for neutral relic pickups.
func get_relic_visual_layer() -> RelicPickupVisualLayer:
	return _relic_visual_layer


func _sync_income_aura_layer() -> void:
	if _income_aura_layer == null or not is_instance_valid(_income_aura_layer):
		return
	if _match_over or _selection == null or _world == null or not is_instance_valid(_world):
		_income_aura_layer.clear()
		return
	_income_aura_layer.sync_from_world(_world, _selection.get_selected(), LOCAL_PLAYER_ID)


func _refresh_relic_visuals() -> void:
	if _relic_visual_layer == null or not is_instance_valid(_relic_visual_layer):
		return
	if _match_over or _world == null or not is_instance_valid(_world):
		_relic_visual_layer.clear()
		return
	_relic_visual_layer.sync_from_world(_world, LOCAL_PLAYER_ID)


func _on_world_relic_changed(_player_id: int, _relic_id: StringName, _position: Vector3) -> void:
	_refresh_relic_visuals()
	_refresh_minimap()


func _on_world_hero_died(player_id: int, _hero_id: StringName) -> void:
	if player_id != LOCAL_PLAYER_ID or _match_over:
		return
	_refresh_hud(true)


func _on_world_hero_spawned(player_id: int, _hero: Variant) -> void:
	if _stats_tracker != null:
		_stats_tracker.record_hero_spawned(player_id)
	if player_id != LOCAL_PLAYER_ID or _match_over:
		return
	_refresh_hud(true)


## Hero tab skill press: the authoritative world validates cooldown, range and
## targets and applies the effect; success feedback arrives via `feedback`.
## Zero target position/direction lets the world aim Hawkeye Volley 8 m ahead
## of the hero.
func _on_hero_skill_requested(ability_id: StringName) -> void:
	if _match_over or ability_id == &"":
		return
	var raw: Variant = _world_call(&"request_hero_skill", [
		LOCAL_PLAYER_ID, ability_id, Vector3.ZERO, Vector3.ZERO,
	])
	if not (raw is Dictionary):
		_hud.show_feedback(SkirmishHudFormat.describe_reason(&"unknown_skill"), true)
		_refresh_hud(true)
		return
	var result: Dictionary = raw as Dictionary
	if not bool(result.get("ok", false)):
		var reason: StringName = StringName(str(result.get("reason", &"")))
		_hud.show_feedback(SkirmishHudFormat.describe_reason(reason), true)
	_refresh_hud(true)


func _on_world_hero_skill_used(payload: Dictionary) -> void:
	var player_id: int = int(payload.get("player_id", LOCAL_PLAYER_ID))
	if player_id == LOCAL_PLAYER_ID:
		_tutorial_hero_skill_used = true
	if _match_over:
		return
	if player_id != LOCAL_PLAYER_ID:
		return
	_refresh_hud(true)


func _on_world_hero_mount_changed(player_id: int, _mounted: bool) -> void:
	if player_id == LOCAL_PLAYER_ID:
		_tutorial_hero_skill_used = true
	if player_id != LOCAL_PLAYER_ID or _match_over:
		return
	_refresh_hud(true)


## Legacy entry point (one-argument upgrade requests always pick the primary
## option). Kept so existing callers and tests keep working.
func _on_upgrade_requested(building_entity_id: int) -> void:
	_on_upgrade_option_requested(building_entity_id, &"")


## True when the world accepts the optional target_id third argument (the
## multi-option contract exposes get_upgrade_options alongside it).
func _world_accepts_upgrade_target() -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method(&"get_upgrade_options"):
		return true
	for raw_info: Variant in _world.get_method_list():
		if not (raw_info is Dictionary):
			continue
		var info: Dictionary = raw_info as Dictionary
		if StringName(str(info.get("name", ""))) != &"request_upgrade_building":
			continue
		var args: Variant = info.get("args", [])
		return args is Array and (args as Array).size() >= 3
	return false


func _on_combat_log_toggled(_open: bool) -> void:
	_sync_combat_log()


func _on_research_panel_toggled(_open: bool) -> void:
	_sync_progression()


func _on_world_worker_specialized(_worker: Variant, _specialization_id: StringName) -> void:
	if _match_over:
		return
	_refresh_hud(true)


func _on_world_research_started(player_id: int, _tech_id: StringName) -> void:
	if player_id != LOCAL_PLAYER_ID or _match_over:
		return
	_refresh_hud(true)


func _on_world_research_completed(player_id: int, _tech_id: StringName) -> void:
	if player_id != LOCAL_PLAYER_ID or _match_over:
		return
	_selection_presenter.invalidate_counter_cache()
	_refresh_hud(true)


func _on_world_age_advance_started(player_id: int, _target_age_id: StringName) -> void:
	if player_id != LOCAL_PLAYER_ID or _match_over:
		return
	_refresh_hud(true)


func _on_world_age_advanced(player_id: int, _previous_age_id: StringName, _new_age_id: StringName) -> void:
	if player_id != LOCAL_PLAYER_ID or _match_over:
		return
	_selection_presenter.invalidate_counter_cache()
	_refresh_hud(true)


func _on_world_building_upgraded(building: Variant, _previous_id: StringName, _new_id: StringName) -> void:
	if _match_over:
		return
	if building != null and typeof(building) == TYPE_OBJECT and is_instance_valid(building):
		if int(building.get("owner_player_id")) != LOCAL_PLAYER_ID:
			return
	_refresh_hud(true)


# --- HUD state projection ----------------------------------------------------

func _sync_initial_state() -> void:
	_hud.begin_menu_batch()
	_read_world_state()
	_resources["food"] = int(_resources.get("food", 0))
	_hud.update_resources(
		int(_resources.wood), int(_resources.stone), int(_resources.gold), int(_resources.food)
	)
	_hud.update_population(int(_population.used), int(_population.cap))
	_refresh_selection_card()
	_sync_train_panel(true)
	_sync_worker_panel(true)
	_update_build_hint()
	_sync_progression(true)
	_sync_combat_log()
	_refresh_rally_marker()
	if _carry_indicators != null:
		_carry_indicators.refresh()
	_hud.end_menu_batch()
	_configure_territory_visuals()
	_refresh_minimap()
	_refresh_relic_visuals()
	_refresh_guided_tutorial(true)


func _refresh_hud(force_train_panel: bool) -> void:
	var previous_used: int = int(_population.get("used", 0))
	var previous_cap: int = int(_population.get("cap", 0))
	_hud.begin_menu_batch()
	_read_world_state()
	_hud.update_resources(
		int(_resources.wood), int(_resources.stone), int(_resources.gold), int(_resources.food)
	)
	if (
		force_train_panel
		or int(_population.used) != previous_used
		or int(_population.cap) != previous_cap
	):
		_hud.update_population(int(_population.used), int(_population.cap))
	_refresh_selection_card()
	_refresh_order_queue_strip()
	_sync_train_panel(force_train_panel)
	_sync_worker_panel(force_train_panel)
	_update_build_hint()
	_sync_progression(false)
	_sync_combat_log()
	_refresh_rally_marker()
	if _carry_indicators != null:
		_carry_indicators.refresh()
	_hud.end_menu_batch()
	_hud.refresh_territory_hud()
	if force_train_panel:
		_refresh_minimap()
	_refresh_relic_visuals()
	_sync_income_aura_layer()
	_refresh_guided_tutorial(force_train_panel)


# --- RTS command layer wiring (HUD intents + under-attack alerts) -----------

func _selected_own_unit_ids() -> Array[int]:
	return ORDER_PRESENTER.selected_own_unit_ids(_selection, LOCAL_PLAYER_ID)


## Pushes the first non-empty pending order queue among the selected own units
## to the HUD strip and highlights the current group formation.
func _refresh_order_queue_strip() -> void:
	ORDER_PRESENTER.refresh_order_queue_strip(
		_hud, _world, _selection, _match_over, LOCAL_PLAYER_ID
	)


func _on_hud_order_mode_requested(mode: StringName) -> void:
	if _match_over or _input_controller == null:
		return
	_input_controller.begin_command_mode(mode)
	_refresh_hud(true)


func _on_hud_formation_selected(formation: StringName) -> void:
	if ORDER_PRESENTER.apply_formation(
		_world, _selection, _hud, _match_over, LOCAL_PLAYER_ID, formation
	):
		_refresh_hud(true)


func _on_hud_stance_selected(stance: StringName) -> void:
	if ORDER_PRESENTER.apply_stance(
		_world, _selection, _hud, _match_over, LOCAL_PLAYER_ID, stance
	):
		_refresh_hud(true)


func _on_hud_order_stop_requested() -> void:
	if _match_over or _input_controller == null:
		return
	_input_controller.handle_stop()
	_refresh_hud(true)


func _on_hud_queue_cancel_index_requested(index: int) -> void:
	_cancel_or_clear_queue(false, index)


func _on_hud_queue_cancel_last_requested() -> void:
	_cancel_or_clear_queue(false, -1)


func _on_hud_queue_clear_requested() -> void:
	_cancel_or_clear_queue(true, -1)


func _cancel_or_clear_queue(clear_all: bool, index: int) -> void:
	if ORDER_PRESENTER.cancel_or_clear_queue(
		_world, _selection, _match_over, LOCAL_PLAYER_ID, clear_all, index
	):
		_refresh_hud(true)


func _on_world_under_attack_alert(
	player_id: int, entity_id: int, position: Vector3, severity: StringName
) -> void:
	ORDER_PRESENTER.show_under_attack_alert(
		_world, _hud, _match_over, LOCAL_PLAYER_ID,
		player_id, entity_id, position, severity
	)


func _refresh_rally_marker() -> void:
	ORDER_PRESENTER.refresh_rally_marker(
		_rally_marker, _world, _selection, _match_over, LOCAL_PLAYER_ID
	)


func _sync_progression(force: bool = false) -> void:
	_progression_presenter.sync(
		_hud, _world, LOCAL_PLAYER_ID, _resources, _population, force
	)


func _read_world_state() -> void:
	var resources_raw: Variant = _world_call(&"get_player_resources", [LOCAL_PLAYER_ID])
	if resources_raw is Dictionary:
		var res: Dictionary = resources_raw as Dictionary
		_resources = {
			"wood": int(res.get("wood", res.get(&"wood", 0))),
			"stone": int(res.get("stone", res.get(&"stone", 0))),
			"gold": int(res.get("gold", res.get(&"gold", 0))),
			"food": int(res.get("food", res.get(&"food", 0))),
		}
	var population_raw: Variant = _world_call(&"get_population", [LOCAL_PLAYER_ID])
	if population_raw is Dictionary:
		var pop: Dictionary = population_raw as Dictionary
		_population = {
			"used": int(pop.get("used", pop.get(&"used", 0))),
			"cap": int(pop.get("cap", pop.get(&"cap", 0))),
		}


func _refresh_selection_card() -> void:
	_selection_presenter.refresh_selection_card(
		_hud, _world, _selection, _match_over, _counter_hints,
		LOCAL_PLAYER_ID, ENEMY_PLAYER_ID
	)


## Own-unit morale transitions surface as feedback toasts (rout/recovery only).
func _on_world_unit_morale_changed(payload: Dictionary) -> void:
	if int(payload.get("owner_player_id", 0)) != LOCAL_PLAYER_ID:
		return
	var became_routed: bool = bool(payload.get("became_routed", false))
	var recovered: bool = bool(payload.get("recovered", false))
	if not became_routed and not recovered:
		return
	var unit_id: int = int(payload.get("entity_id", payload.get("unit_id", 0)))
	var unit: Variant = _world_call(&"get_unit_by_id", [unit_id])
	var label: String = "Unit"
	if unit != null and unit is Object and is_instance_valid(unit as Object) and (unit as Object).has_method("get_display_name"):
		label = str((unit as Object).call("get_display_name")).strip_edges()
	if became_routed:
		_hud.show_feedback("%s routed — falling back to recover!" % label, true)
	elif recovered:
		_hud.show_feedback("%s recovered from rout." % label, false)
	_refresh_hud(true)


func _sync_train_panel(force: bool) -> void:
	var building: Variant = null
	if _selection != null and not _match_over and _selection.get_count() == 1:
		building = _selection.find_owned_constructed_building(LOCAL_PLAYER_ID)
	if building != null and StringName(building.call("get_entity_kind")) != &"building":
		building = null
	var signature: String = "0"
	if building != null:
		signature = "%d:%s" % [int(building.get("entity_id")), str(building.call("is_constructed"))]
	if force or signature != _train_panel_signature or building != _selected_building_for_train:
		_train_panel_signature = signature
		_selected_building_for_train = building
		_hud.show_train_options(building)
	if building == null:
		return
	var building_entity_id: int = int(building.get("entity_id"))
	var queue_raw: Variant = _world_call(&"get_production_queue_entries", [building_entity_id])
	if not (queue_raw is Array):
		queue_raw = _world_call(&"get_production_queue", [building_entity_id])
	var queue: Array = queue_raw as Array if queue_raw is Array else []
	var progress_raw: Variant = _world_call(&"get_production_progress", [building_entity_id])
	var progress: float = 0.0
	if progress_raw is float or progress_raw is int:
		progress = float(progress_raw)
	_hud.update_training_queue(queue, progress)


func _update_build_hint() -> void:
	var worker_count: int = 0
	if _selection != null and not _match_over:
		worker_count = _selection.get_owned_worker_ids(LOCAL_PLAYER_ID).size()
	# Contextual BuildBar: visible only while at least one own Worker is selected.
	_hud.set_build_menu_available(not _match_over and worker_count > 0)
	if _match_over:
		_hud.set_context_hint("")
		_hud.set_build_hint("Skirmish complete — press Enter to skirmish again.")
		return
	if _build_placer != null and _build_placer.is_active():
		_hud.set_context_hint("")
		var building_id: StringName = _build_placer.get_active_building_id()
		var definition: Variant = _build_placer.get_active_definition()
		var display_name: String = _building_display_name(building_id)
		var cost_text: String = "Free"
		if definition != null and definition.has_method("get_cost"):
			var cost: Variant = definition.call("get_cost")
			if cost is Dictionary:
				cost_text = SkirmishHudFormat.format_cost(cost as Dictionary)
		var reason_text: String = ""
		if _build_placer.has_preview() and not _build_placer.is_preview_valid():
			reason_text = "  ·  %s" % SkirmishHudFormat.describe_reason(_build_placer.get_last_reason())
		var instruction: String = "left-click valid ground, right-click / Esc cancels"
		if _build_placer.is_wall_placement():
			instruction = "left-click one wall or drag a line, right-click / Esc cancels"
			var chain_positions: Array[Vector3] = _build_placer.get_chain_positions()
			if not chain_positions.is_empty():
				var valid_count: int = 0
				for flag: bool in _build_placer.get_chain_valid_flags():
					if flag:
						valid_count += 1
				var unit_wood: int = 0
				if definition != null and definition.has_method("get_cost"):
					var cost_now: Variant = definition.call("get_cost")
					if cost_now is Dictionary:
						unit_wood = int((cost_now as Dictionary).get("wood", 0))
				instruction = "drag a line: %d tiles (%d valid · %d wood) · LMB place · RMB/Esc cancels" % [
					chain_positions.size(), valid_count, unit_wood * valid_count,
				]
		_hud.set_build_hint("Placing %s (%s) — %s%s  ·  Workers ready: %d" % [
			display_name, cost_text, instruction, reason_text, worker_count,
		])
		return
	var cursor_hint: String = ""
	if _cursor_controller != null and is_instance_valid(_cursor_controller):
		cursor_hint = _cursor_controller.get_context_hint().strip_edges()
	_hud.set_context_hint(cursor_hint)
	if not cursor_hint.is_empty():
		_hud.set_build_hint(cursor_hint)
		return
	if worker_count > 0:
		_hud.set_build_hint("Workers ready: %d — pick a building to place it." % worker_count)
	else:
		_hud.set_build_hint("Select a Worker, then choose a building to place.")


func _unit_display_name(unit_id: StringName) -> String:
	return QUERIES.unit_display_name(_world, unit_id)


func _building_display_name(building_id: StringName) -> String:
	return QUERIES.building_display_name(_world, building_id)


# --- Worker specialize + drill projection ------------------------------------

func _first_selected_own_worker() -> Variant:
	return WORKER_PANEL_PRESENTER.first_selected_own_worker(_selection, LOCAL_PLAYER_ID)


func _worker_specialization(worker: Variant) -> StringName:
	return WORKER_PANEL_PRESENTER.worker_specialization(worker)


func _specialization_display_name(spec_id: StringName) -> String:
	return WORKER_PANEL_PRESENTER.specialization_display_name(_world, spec_id)


func _worker_specialization_tradeoff_text(entity: Variant) -> String:
	return WORKER_PANEL_PRESENTER.worker_specialization_tradeoff_text(_world, entity)


func _sync_worker_panel(force: bool) -> void:
	_worker_panel_presenter.sync(
		_hud, _world, _selection, _match_over, LOCAL_PLAYER_ID, force
	)


func _worker_rates_text(entity: Variant) -> String:
	return WORKER_PANEL_PRESENTER.worker_rates_text(_world, entity)


# --- Guided tutorial adapter (local Skirmish only) ----------------------------

func _setup_guided_tutorial() -> void:
	if not _backend_ready or _world == null or not is_instance_valid(_world):
		return
	_tutorial_model = GuidedTutorialModel.new(_tutorial_options())
	_tutorial_view_signature = ""
	_tutorial_visibility_initialized = false
	_tutorial_panel = GuidedTutorialPanel.new()
	_tutorial_panel.name = "GuidedTutorialPanel"
	add_child(_tutorial_panel)
	_tutorial_panel.hide_requested.connect(_on_tutorial_hide_requested)
	_tutorial_panel.skip_requested.connect(_on_tutorial_skip_requested)
	_tutorial_panel.chip_requested.connect(_on_tutorial_chip_requested)
	if GuidedTutorialState.has_completed():
		_tutorial_model.complete_all()
	if GuidedTutorialState.should_skip_for_environment() or GuidedTutorialState.has_completed():
		_tutorial_mode = &"inactive"
	elif GuidedTutorialState.is_skipped():
		_tutorial_mode = &"launcher"
	else:
		_tutorial_mode = &"expanded"
	_refresh_guided_tutorial(true)


func _tutorial_options() -> Dictionary:
	return SkirmishTutorialAdapter.build_options(_world, _match_options)


func _is_military_tutorial_unit(unit: Variant) -> bool:
	return SkirmishTutorialAdapter.is_military_unit(_world, unit)


func _entity_alive(entity: Variant) -> bool:
	return SkirmishTutorialAdapter.entity_alive(entity)


func _is_local_tutorial_worker(entity: Variant) -> bool:
	return SkirmishTutorialAdapter.is_local_worker(_world, entity, LOCAL_PLAYER_ID)


func _local_match_won() -> bool:
	return SkirmishTutorialAdapter.local_match_won(
		_world, _match_over, _winner_player_id, LOCAL_PLAYER_ID
	)


func _tutorial_snapshot() -> Dictionary:
	var selected_entities: Array = []
	if _world != null and is_instance_valid(_world) and _selection != null:
		selected_entities = _selection.get_selected()
	return SkirmishTutorialAdapter.build_snapshot(
		_world,
		LOCAL_PLAYER_ID,
		selected_entities,
		int(_resources.get("food", 0)),
		_tutorial_military_trained,
		_tutorial_hero_skill_used,
		_match_over,
		_winner_player_id
	)


func _refresh_guided_tutorial(force: bool) -> void:
	if _tutorial_model == null or _tutorial_panel == null:
		return
	if _tutorial_mode == &"inactive" or _tutorial_mode == &"launcher" or _tutorial_mode == &"completed":
		_apply_tutorial_panel_view()
		_sync_tutorial_visibility()
		return
	if not force and _tutorial_refresh_accumulator < TUTORIAL_REFRESH_INTERVAL:
		_sync_tutorial_visibility()
		return
	_tutorial_refresh_accumulator = 0.0
	var snapshot: Dictionary = _tutorial_snapshot()
	var result: Dictionary = _tutorial_model.apply_snapshot(snapshot)
	if bool(result.get("newly_finished", false)):
		_on_guided_tutorial_completed()
		return
	_apply_tutorial_view(_tutorial_view(snapshot))
	_sync_tutorial_visibility()


func _tutorial_view(snapshot: Dictionary) -> Dictionary:
	return SkirmishTutorialAdapter.build_view(_tutorial_model, _tutorial_mode, snapshot)


func _apply_tutorial_panel_view() -> void:
	if _tutorial_panel == null or _tutorial_model == null:
		return
	var snapshot: Dictionary = {}
	if _tutorial_mode == &"expanded":
		snapshot = _tutorial_snapshot()
	_apply_tutorial_view(_tutorial_view(snapshot))


func _apply_tutorial_view(view: Dictionary) -> void:
	if _tutorial_panel == null or not is_instance_valid(_tutorial_panel):
		return
	if not _tutorial_panel.is_node_ready():
		_tutorial_panel.apply_view(view)
		return
	var signature: String = "%s|%s" % [
		"1" if ControllerHintBar.is_gamepad_last_input() else "0",
		str(view),
	]
	if signature == _tutorial_view_signature:
		return
	_tutorial_panel.apply_view(view)
	_tutorial_view_signature = signature


func _tutorial_should_show() -> bool:
	if _tutorial_panel == null or _tutorial_mode == &"inactive" or not _backend_ready:
		return false
	if _hud != null:
		if not _hud.is_hud_visible():
			return false
		if _hud.is_help_open() or _hud.is_inspect_open():
			return false
	if _menu_paused:
		return false
	if _match_over or (_hud != null and _hud.is_result_visible()):
		# Only the completed card may sit above the result overlay; the hold
		# timer dismisses it by switching the mode to inactive.
		return _tutorial_mode == &"completed"
	return true


func _sync_tutorial_visibility() -> void:
	if _tutorial_panel == null or not is_instance_valid(_tutorial_panel):
		return
	var should_show: bool = _tutorial_should_show()
	if _tutorial_visibility_initialized and _tutorial_visible_applied == should_show:
		return
	_tutorial_visibility_initialized = true
	_tutorial_visible_applied = should_show
	_tutorial_panel.visible = should_show


func _advance_tutorial_timer(delta: float) -> void:
	if _tutorial_mode != &"completed" or _tutorial_complete_timer <= 0.0:
		return
	_tutorial_complete_timer = maxf(_tutorial_complete_timer - maxf(delta, 0.0), 0.0)
	if _tutorial_complete_timer <= 0.0:
		_dismiss_completed_tutorial()


func _on_guided_tutorial_completed() -> void:
	if _tutorial_model == null or not _tutorial_model.is_completed():
		return
	GuidedTutorialState.mark_completed()
	_tutorial_mode = &"completed"
	_tutorial_complete_timer = TUTORIAL_COMPLETE_HOLD_SECONDS
	_apply_tutorial_panel_view()
	_sync_tutorial_visibility()


func _dismiss_completed_tutorial() -> void:
	_tutorial_complete_timer = 0.0
	if _tutorial_mode == &"completed":
		_tutorial_mode = &"inactive"
	_apply_tutorial_panel_view()
	_sync_tutorial_visibility()


func _on_tutorial_hide_requested() -> void:
	if _tutorial_mode == &"completed":
		_dismiss_completed_tutorial()
		return
	collapse_guided_tutorial()


func _on_tutorial_skip_requested() -> void:
	skip_guided_tutorial()


func _on_tutorial_chip_requested() -> void:
	if _tutorial_mode == &"collapsed":
		expand_guided_tutorial()
	elif _tutorial_mode == &"launcher":
		open_guided_tutorial()


func _on_hud_overlay_state_changed(_flag: bool) -> void:
	_sync_tutorial_visibility()
