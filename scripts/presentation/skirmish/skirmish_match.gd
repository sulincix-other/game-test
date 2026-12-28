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
var _worker_panel_signature: String = ""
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
var _counter_hint_cache_key: String = ""
var _counter_hint_cache_text: String = ""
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
var _research_snapshot_signature: String = ""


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
	if _map != null and _map.definition != null:
		var display_name: String = _map.definition.display_name.strip_edges()
		if not display_name.is_empty():
			return display_name
	return "Test Valley"


func _map_title_with_seed() -> String:
	var base: String = _map_name()
	if _map != null and _map.definition != null and _map.definition.terrain_seed > 0:
		return "%s #%d" % [base, _map.definition.terrain_seed]
	return base


func _world_call(method_name: StringName, args: Array = []) -> Variant:
	if _world == null or not is_instance_valid(_world) or not _world.has_method(method_name):
		return null
	return _world.callv(method_name, args)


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
	if entity == null or not (entity is Object) or not is_instance_valid(entity as Object):
		return -1
	var raw_owner: Variant = (entity as Object).get("owner_player_id")
	if (raw_owner is int or raw_owner is float) and not (raw_owner is bool):
		return int(raw_owner)
	return -1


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
	_worker_panel_signature = "0"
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
	var raw_result: Variant = _world_call(&"get_match_result", [])
	var result: Dictionary = raw_result as Dictionary if raw_result is Dictionary else {}
	var winner_id: int = int(result.get("winner_player_id", _winner_player_id))
	var local_team: int = _local_team_id()
	var winner_team: int = int(result.get("winner_team_id", 0))
	if winner_team <= 0 and winner_id > 0:
		winner_team = _player_team_id(winner_id)
	var territory: Dictionary = TerritoryHudModel.collect_snapshot(_world, LOCAL_PLAYER_ID)
	var teams: Array[int] = []
	var raw_teams: Variant = territory.get("teams", [])
	if raw_teams is Array:
		for value: Variant in raw_teams as Array:
			teams.append(int(value))
	var team_scores: Dictionary = {}
	var raw_scores: Variant = result.get("team_scores", territory.get("team_scores", {}))
	if raw_scores is Dictionary:
		for key: Variant in (raw_scores as Dictionary).keys():
			team_scores[int(key)] = float((raw_scores as Dictionary)[key])
	var sites: Array[Dictionary] = []
	var raw_sites: Variant = _world_call(&"get_capture_sites", [])
	if raw_sites is Array:
		for raw_site: Variant in raw_sites as Array:
			if raw_site is Dictionary:
				sites.append(TerritoryHudModel.snapshot_site(raw_site as Dictionary))
	var elapsed: float = maxf(float(result.get("elapsed_seconds", 0.0)), 0.0)
	if elapsed <= 0.0:
		var raw_elapsed: Variant = _world_call(&"get_match_elapsed_seconds", [])
		if raw_elapsed is int or raw_elapsed is float:
			elapsed = maxf(float(raw_elapsed), 0.0)
	var hero_name: String = ""
	var raw_hero_def: Variant = _world_call(&"get_player_hero_definition", [LOCAL_PLAYER_ID])
	if raw_hero_def != null and raw_hero_def is Object and is_instance_valid(raw_hero_def as Object):
		hero_name = str((raw_hero_def as Object).get("display_name")).strip_edges()
	var winner_name: String = ""
	if winner_id > 0 and winner_id != LOCAL_PLAYER_ID and _world != null and is_instance_valid(_world):
		if _world.has_method("get_player_display_name"):
			winner_name = str(_world_call(&"get_player_display_name", [winner_id])).strip_edges()
	var heroes_enabled: bool = false
	if _world != null and is_instance_valid(_world) and _world.has_method("is_heroes_enabled"):
		heroes_enabled = bool(_world_call(&"is_heroes_enabled", []))
	var tracked: Dictionary = (
		_stats_tracker.get_stats_for(LOCAL_PLAYER_ID, heroes_enabled)
		if _stats_tracker != null else {}
	)
	tracked["resources_gathered"] = null
	if _world != null and is_instance_valid(_world) and _world.has_method("get_match_resources_gathered"):
		tracked["resources_gathered"] = _world_call(&"get_match_resources_gathered", [LOCAL_PLAYER_ID])
	var seed_value: int = 0
	if _map != null and _map.definition != null:
		seed_value = int(_map.definition.terrain_seed)
	return {
		"winner_player_id": winner_id,
		"winner_team_id": winner_team,
		"reason": result.get("reason", &""),
		"elapsed_seconds": elapsed,
		"sudden_death": bool(result.get("sudden_death", false)),
		"local_player_id": LOCAL_PLAYER_ID,
		"local_team": local_team,
		"teams": teams,
		"team_scores": team_scores,
		"sites": sites,
		"winner_name": winner_name,
		"map_name": _map_name(),
		"seed": seed_value,
		"nation": _nation_display_name(_player_nation_id),
		"hero": hero_name,
		"tracked_stats": tracked,
	}


func _local_team_id() -> int:
	var raw: Variant = _world_call(&"get_player_team", [LOCAL_PLAYER_ID])
	if raw is int or raw is float:
		return int(raw)
	return LOCAL_PLAYER_ID


func _player_team_id(player_id: int) -> int:
	var raw: Variant = _world_call(&"get_player_team", [player_id])
	if raw is int or raw is float:
		return int(raw)
	return 0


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
	_counter_hint_cache_key = ""
	_refresh_hud(true)


func _on_world_age_advance_started(player_id: int, _target_age_id: StringName) -> void:
	if player_id != LOCAL_PLAYER_ID or _match_over:
		return
	_refresh_hud(true)


func _on_world_age_advanced(player_id: int, _previous_age_id: StringName, _new_age_id: StringName) -> void:
	if player_id != LOCAL_PLAYER_ID or _match_over:
		return
	_counter_hint_cache_key = ""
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


## Shows the 3D rally flag on the first selected own completed production
## building that has a stored server rally point; hidden otherwise (no
## selection, match over, destroyed building, unset rally point).
# --- RTS command layer wiring (HUD intents + under-attack alerts) -----------

func _selected_own_unit_ids() -> Array[int]:
	var ids: Array[int] = []
	if _selection == null:
		return ids
	for value: Variant in _selection.get_owned_unit_ids(LOCAL_PLAYER_ID):
		ids.append(int(value))
	ids.sort()
	return ids


## Pushes the first non-empty pending order queue among the selected own units
## to the HUD strip and highlights the current group formation.
func _refresh_order_queue_strip() -> void:
	if _hud == null or _world == null or not is_instance_valid(_world):
		return
	if _match_over or _selection == null:
		_hud.set_order_queue_entries([], "")
		return
	var ids: Array[int] = _selected_own_unit_ids()
	if ids.is_empty():
		_hud.set_order_queue_entries([], "")
		return
	if _world.has_method("get_formation_for_units"):
		var formation_raw: Variant = _world.call("get_formation_for_units", ids)
		if formation_raw is StringName or formation_raw is String:
			_hud.set_current_formation(StringName(str(formation_raw)))
	if not _world.has_method("get_order_queue"):
		_hud.set_order_queue_entries([], "")
		return
	for unit_id: int in ids:
		var raw_entries: Variant = _world.call("get_order_queue", unit_id)
		if not (raw_entries is Array) or (raw_entries as Array).is_empty():
			continue
		var enriched: Array[Dictionary] = []
		for raw_entry: Variant in raw_entries as Array:
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = (raw_entry as Dictionary).duplicate(true)
			if StringName(str(entry.get("type", &""))) == &"attack":
				var target_id: int = int(entry.get("target_id", 0))
				var target: Variant = _world.call("get_entity_by_id", target_id) if _world.has_method("get_entity_by_id") else null
				if target != null and is_instance_valid(target) and target.has_method("get_display_name"):
					entry["target_label"] = str(target.call("get_display_name"))
			enriched.append(entry)
		var unit_label: String = ""
		var unit: Variant = _world.call("get_unit_by_id", unit_id) if _world.has_method("get_unit_by_id") else null
		if unit != null and is_instance_valid(unit) and unit.has_method("get_display_name"):
			unit_label = str(unit.call("get_display_name"))
		_hud.set_order_queue_entries(enriched, unit_label)
		return
	_hud.set_order_queue_entries([], "")


func _on_hud_order_mode_requested(mode: StringName) -> void:
	if _match_over or _input_controller == null:
		return
	_input_controller.begin_command_mode(mode)
	_refresh_hud(true)


func _on_hud_formation_selected(formation: StringName) -> void:
	if _match_over or _world == null or not is_instance_valid(_world):
		return
	if not _world.has_method("set_formation_preference"):
		return
	var ids: Array[int] = _selected_own_unit_ids()
	if ids.is_empty():
		_hud.show_feedback("Select your own units first.", true)
		return
	if bool(_world.call("set_formation_preference", LOCAL_PLAYER_ID, ids, formation)):
		_hud.set_current_formation(formation)
	_refresh_hud(true)


func _on_hud_stance_selected(stance: StringName) -> void:
	if _match_over or _world == null or not is_instance_valid(_world):
		return
	if not CombatStance.is_valid(stance):
		return
	if not _world.has_method("request_set_stance"):
		_hud.show_feedback("Stances are not available in this match.", true)
		return
	var ids: Array[int] = _selected_own_unit_ids()
	if ids.is_empty():
		_hud.show_feedback("Select your own units first.", true)
		return
	var ok: bool = bool(_world.call("request_set_stance", LOCAL_PLAYER_ID, ids, stance))
	if ok:
		_hud.show_feedback("Stance: %s." % CombatStance.get_display_name(stance), false)
	else:
		_hud.show_feedback("Stance could not be changed.", true)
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
	if _match_over or _world == null or not is_instance_valid(_world):
		return
	var ids: Array[int] = _selected_own_unit_ids()
	if ids.is_empty():
		return
	if clear_all:
		if _world.has_method("clear_order_queue"):
			_world.call("clear_order_queue", LOCAL_PLAYER_ID, ids)
	elif _world.has_method("cancel_queued_order"):
		_world.call("cancel_queued_order", LOCAL_PLAYER_ID, ids, index)
	_refresh_hud(true)


func _on_world_under_attack_alert(
	player_id: int, entity_id: int, position: Vector3, severity: StringName
) -> void:
	if player_id != LOCAL_PLAYER_ID or _match_over or _hud == null:
		return
	var entity_name: String = ""
	var entity: Variant = _world.call("get_entity_by_id", entity_id) if _world != null and _world.has_method("get_entity_by_id") else null
	if entity != null and is_instance_valid(entity) and entity.has_method("get_display_name"):
		entity_name = str(entity.call("get_display_name"))
	_hud.show_under_attack_alert(position, severity, entity_name)
	var minimap: SkirmishMinimap = _hud.get_minimap()
	if minimap != null:
		var color: Color = (
			SkirmishMinimap.COLOR_PING_BUILDING if severity == &"building"
			else SkirmishMinimap.COLOR_PING_UNIT
		)
		minimap.add_ping(position, color, SkirmishMinimap.PING_DEFAULT_DURATION, severity)


func _refresh_rally_marker() -> void:
	if _rally_marker == null:
		return
	if _match_over or _selection == null or _world == null or not is_instance_valid(_world):
		_rally_marker.hide_marker()
		return
	if not _world.has_method("has_rally_point") or not _world.has_method("get_rally_point"):
		_rally_marker.hide_marker()
		return
	var team_color: Color = TeamColors.get_team_color(LOCAL_PLAYER_ID)
	for building: Variant in _selection.get_owned_buildings(LOCAL_PLAYER_ID):
		if building == null or typeof(building) != TYPE_OBJECT or not is_instance_valid(building):
			continue
		if not bool(building.call("is_alive")) or not bool(building.call("is_constructed")):
			continue
		if not SkirmishOrderRouter.is_production_building(building):
			continue
		var entity_id: int = int(building.get("entity_id"))
		if not bool(_world.call("has_rally_point", entity_id)):
			continue
		var raw: Variant = _world.call("get_rally_point", entity_id)
		if raw is Vector3 and (raw as Vector3).is_finite():
			_rally_marker.show_at(raw as Vector3, team_color, entity_id)
			return
	_rally_marker.hide_marker()


func _sync_progression(force: bool = false) -> void:
	if _hud == null:
		return
	var current_age: Variant = _world_call(&"get_current_age_definition", [LOCAL_PLAYER_ID])
	var next_age: Variant = _world_call(&"get_next_age_definition", [LOCAL_PLAYER_ID])
	var current_age_id: StringName = &"age.outpost"
	var current_age_name: String = "Outpost Age"
	if current_age != null:
		current_age_id = StringName(str(current_age.get("age_id")))
		var parsed_name: String = str(current_age.get("display_name")).strip_edges()
		if not parsed_name.is_empty():
			current_age_name = parsed_name
	var next_age_name: String = ""
	var next_age_id: StringName = &""
	if next_age != null:
		next_age_name = str(next_age.get("display_name")).strip_edges()
		next_age_id = StringName(str(next_age.get("age_id")))
	var advancing_raw: Variant = _world_call(&"is_advancing_age", [LOCAL_PLAYER_ID])
	var age_advancing: bool = advancing_raw is bool and bool(advancing_raw)
	var progress_raw: Variant = _world_call(&"get_age_advance_progress", [LOCAL_PLAYER_ID])
	var age_progress: float = 0.0
	if progress_raw is float or progress_raw is int:
		age_progress = clampf(float(progress_raw), 0.0, 1.0)
	var remaining_raw: Variant = _world_call(&"get_age_advance_remaining", [LOCAL_PLAYER_ID])
	var age_remaining: float = 0.0
	if remaining_raw is float or remaining_raw is int:
		age_remaining = maxf(float(remaining_raw), 0.0)
	var cost_raw: Variant = _world_call(&"get_age_advance_cost", [LOCAL_PLAYER_ID])
	var age_cost: Dictionary = cost_raw as Dictionary if cost_raw is Dictionary else {}
	var cost_text: String = ""
	if next_age != null:
		cost_text = SkirmishHudFormat.format_cost(age_cost)
	var can_raw: Variant = _world_call(&"can_advance_age", [LOCAL_PLAYER_ID])
	var can_advance: bool = can_raw is Dictionary and bool((can_raw as Dictionary).get("ok", false))
	var reason: StringName = &"ok"
	if can_raw is Dictionary:
		reason = StringName(str((can_raw as Dictionary).get("reason", &"ok")))
	var block_text: String = ""
	if not can_advance and next_age != null:
		block_text = _age_block_text(reason, next_age as Variant)
	var age_host_raw: Variant = _world_call(&"get_age_host_building_id", [LOCAL_PLAYER_ID])
	_hud.update_age_status({
		"current_age_id": current_age_id,
		"current_age_name": current_age_name,
		"next_age_id": next_age_id,
		"next_age_name": next_age_name,
		"advancing": age_advancing,
		"progress": age_progress,
		"remaining": age_remaining,
		"cost": age_cost,
		"cost_text": cost_text,
		"can_advance": can_advance,
		"block_reason_text": block_text,
		"advance_visible": next_age != null,
		"host_building_id": StringName(str(age_host_raw)) if age_host_raw != null else &"",
	})
	_sync_research_snapshot(current_age_name, next_age_name, age_advancing, age_progress, age_remaining, cost_text, can_advance, block_text, force)


func _age_block_text(reason: StringName, next_age: Variant) -> String:
	match reason:
		&"not_enough_resources":
			return "Not enough resources"
		&"missing_building":
			if next_age != null:
				var required_raw: Variant = next_age.get("required_buildings")
				if required_raw is Array and not (required_raw as Array).is_empty():
					var names: Array[String] = []
					for building_id: Variant in required_raw as Array:
						names.append(_building_display_name(StringName(str(building_id))))
					return "Requires %s" % ", ".join(names)
				var min_buildings: int = int(next_age.get("min_buildings"))
				if min_buildings > 0:
					return "Requires %d completed buildings" % min_buildings
			return SkirmishHudFormat.describe_reason(reason).trim_suffix(".")
	return SkirmishHudFormat.describe_reason(reason).trim_suffix(".")


func _research_block_text(reason: StringName, tech_id: StringName, definition: Variant) -> String:
	match reason:
		&"missing_building":
			if definition != null:
				var required_raw: Variant = definition.get("required_building")
				var required_id: StringName = StringName(str(required_raw)) if required_raw != null else &""
				if required_id != &"":
					return "Requires %s" % _building_display_name(required_id)
			return "Required building missing"
		&"missing_prerequisite":
			if definition != null:
				var prerequisites: Variant = definition.get("prerequisite_techs")
				if prerequisites is Array and not (prerequisites as Array).is_empty():
					var names: Array[String] = []
					for prereq: Variant in prerequisites as Array:
						var prereq_id: StringName = StringName(str(prereq))
						var prereq_def: Variant = _world_call(&"get_technology_definition", [prereq_id])
						if prereq_def != null:
							var prereq_name: String = str(prereq_def.get("display_name")).strip_edges()
							names.append(prereq_name if not prereq_name.is_empty() else String(prereq_id))
						else:
							names.append(String(prereq_id))
					return "Requires %s" % ", ".join(names)
			return "Prerequisites not met"
		&"age_locked":
			var unlocking_age: Variant = _world_call(&"get_unlocking_age_definition", [tech_id])
			if unlocking_age != null:
				var age_name: String = str(unlocking_age.get("display_name")).strip_edges()
				if not age_name.is_empty():
					return "Requires %s" % age_name
			return "Requires a later age"
	return SkirmishHudFormat.describe_reason(reason).trim_suffix(".")


func _sync_research_snapshot(
	current_age_name: String,
	next_age_name: String,
	age_advancing: bool,
	age_progress: float,
	age_remaining: float,
	cost_text: String,
	can_advance: bool,
	age_block_text: String,
	force: bool = false
) -> void:
	var age_status: String = "Current age: %s" % current_age_name
	if age_advancing:
		age_status += "  ·  Advancing to %s — %d%% (%ds left)" % [
			next_age_name if not next_age_name.is_empty() else "next age",
			int(round(age_progress * 100.0)), int(ceil(age_remaining)),
		]
	elif next_age_name.is_empty():
		age_status += "  ·  Highest age reached."
	else:
		age_status += "  ·  Next: %s (%s)" % [next_age_name, cost_text if not cost_text.is_empty() else "free"]
		if not can_advance and not age_block_text.is_empty():
			age_status += "  ·  %s" % age_block_text
	var tech_ids_raw: Variant = _world_call(&"get_technology_ids", [])
	var tech_ids: Array = tech_ids_raw as Array if tech_ids_raw is Array else []
	var researched_raw: Variant = _world_call(&"get_researched_technologies", [LOCAL_PLAYER_ID])
	var researched: Array = researched_raw as Array if researched_raw is Array else []
	var active_raw: Variant = _world_call(&"get_active_research", [LOCAL_PLAYER_ID])
	var active_id: StringName = StringName(str(active_raw)) if active_raw != null else &""
	var active_progress_raw: Variant = _world_call(&"get_research_progress", [LOCAL_PLAYER_ID])
	var active_progress: float = clampf(float(active_progress_raw), 0.0, 1.0) if (active_progress_raw is float or active_progress_raw is int) else 0.0
	var active_remaining_raw: Variant = _world_call(&"get_research_remaining", [LOCAL_PLAYER_ID])
	var active_remaining: float = maxf(float(active_remaining_raw), 0.0) if (active_remaining_raw is float or active_remaining_raw is int) else 0.0
	var building_sig_parts: Array[String] = []
	var buildings_raw: Variant = _world_call(&"get_buildings", [LOCAL_PLAYER_ID])
	if buildings_raw is Array:
		for raw_b: Variant in buildings_raw as Array:
			if raw_b != null and (raw_b is Object) and is_instance_valid(raw_b as Object):
				var b_obj: Object = raw_b as Object
				var b_status: String = ""
				if b_obj.has_method("is_constructed"):
					b_status = "1" if bool(b_obj.call("is_constructed")) else "0"
				var b_def: Variant = b_obj.get("definition")
				var b_id: String = str(b_def.get("building_id")) if b_def != null and (b_def is Object) else "?"
				building_sig_parts.append("%d:%s:%s" % [int(b_obj.get("entity_id")), b_id, b_status])
	var research_sig: String = "%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		age_status, str(tech_ids), str(researched), str(active_id),
		"%.3f" % active_progress, "%.1f" % active_remaining,
		str(_resources), str(_population), ",".join(building_sig_parts),
	]
	if not force and research_sig == _research_snapshot_signature:
		return
	_research_snapshot_signature = research_sig
	var active_name: String = ""
	var entries: Array[Dictionary] = []
	for raw_tech_id: Variant in tech_ids:
		var tech_id: StringName = StringName(str(raw_tech_id))
		var definition: Variant = _world_call(&"get_technology_definition", [tech_id])
		if definition == null:
			continue
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if display_name.is_empty():
			display_name = String(tech_id)
		var description: String = str(definition.get("description")).strip_edges()
		var age_def: Variant = _world_call(&"get_unlocking_age_definition", [tech_id])
		var entry_age_name: String = "Other"
		var age_order: int = 99
		if age_def != null:
			var parsed_age_name: String = str(age_def.get("display_name")).strip_edges()
			if not parsed_age_name.is_empty():
				entry_age_name = parsed_age_name
			age_order = int(age_def.get("order"))
		var cost_raw: Variant = definition.call("get_cost") if definition.has_method("get_cost") else {}
		var cost_dict: Dictionary = cost_raw as Dictionary if cost_raw is Dictionary else {}
		var cost_label: String = SkirmishHudFormat.format_compact_cost(cost_dict)
		var status: StringName = &"locked"
		var status_text: String = ""
		if researched.has(raw_tech_id) or researched.has(tech_id) or researched.has(String(tech_id)):
			status = &"researched"
			status_text = "Researched"
		elif tech_id == active_id:
			status = &"active"
			status_text = "Researching — %d%% (%ds left)" % [
				int(round(active_progress * 100.0)), int(ceil(active_remaining)),
			]
			active_name = display_name
		else:
			var can_raw: Variant = _world_call(&"can_research", [LOCAL_PLAYER_ID, tech_id])
			var can_research: bool = can_raw is Dictionary and bool((can_raw as Dictionary).get("ok", false))
			if can_research:
				status = &"available"
				status_text = "Available — click to research"
			else:
				status = &"locked"
				var reason: StringName = &"locked"
				if can_raw is Dictionary:
					reason = StringName(str((can_raw as Dictionary).get("reason", &"locked")))
				status_text = _research_block_text(reason, tech_id, definition)
		var host_raw: Variant = _world_call(&"get_technology_host_building_id", [tech_id])
		var host_building_id: StringName = StringName(str(host_raw)) if host_raw != null else &""
		if host_building_id == &"":
			var required_raw: Variant = definition.get("required_building")
			host_building_id = StringName(str(required_raw)) if required_raw != null else &""
		entries.append({
			"tech_id": tech_id,
			"display_name": display_name,
			"description": description,
			"cost": cost_dict.duplicate(),
			"cost_text": cost_label,
			"status": status,
			"status_text": status_text,
			"host_building_id": host_building_id,
			"age_name": entry_age_name,
			"age_order": age_order,
			"tier": int(definition.get("tier")),
			"icon_key": tech_id,
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ah: String = str(a.get("host_building_id", &""))
		var bh: String = str(b.get("host_building_id", &""))
		if ah != bh:
			return ah < bh
		var aa: int = int(a.get("age_order", 99))
		var ba: int = int(b.get("age_order", 99))
		if aa != ba:
			return aa < ba
		var at: int = int(a.get("tier", 1))
		var bt: int = int(b.get("tier", 1))
		if at != bt:
			return at < bt
		return String(a.get("tech_id", &"")) < String(b.get("tech_id", &""))
	)
	_hud.update_research_snapshot({
		"age_status_text": age_status,
		"active_id": active_id,
		"active_name": active_name,
		"active_progress": active_progress,
		"active_remaining": active_remaining,
		"entries": entries,
	})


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
	if _selection == null:
		_hud.set_selection_context({"empty": true})
		_hud.set_selection_chips([], 0)
		_hud.hide_upgrade_option()
		return
	var selected: Array = _selection.get_selected()
	if selected.is_empty():
		_hud.set_selection_context({"empty": true})
		_hud.set_selection_chips([], 0)
		_hud.hide_upgrade_option()
		return
	var own_units: Array = _selection.get_owned_units(LOCAL_PLAYER_ID)
	var own_worker_ids: Array = _selection.get_owned_worker_ids(LOCAL_PLAYER_ID)
	var has_own_worker: bool = not own_worker_ids.is_empty()
	if own_units.size() > 1:
		_hud.hide_upgrade_option()
		_apply_multi_selection_card(own_units, has_own_worker)
		return
	var primary: Variant = selected[0]
	_hud.set_selection_chips([], 0)
	var status: String = _selection_status_text(primary)
	var counter_hint: String = _enemy_counter_hint(primary)
	if not counter_hint.is_empty():
		status = counter_hint if status.is_empty() else "%s\n%s" % [status, counter_hint]
	_hud.set_selection_context(_build_selection_context(primary, selected.size(), has_own_worker, status))
	_sync_upgrade_option(primary)


## Rich selection snapshot for the integrated CommandMenu. `context_key`
## changes only when the selected entity/group changes, so the menu keeps its
## active tab/page across affordability refreshes.
func _build_selection_context(
	primary: Variant,
	selected_count: int,
	has_own_worker: bool,
	status: String
) -> Dictionary:
	var kind: StringName = StringName(str(primary.call("get_entity_kind")))
	var kind_text: String = String(kind)
	var display_name: String = str(primary.call("get_display_name")).strip_edges()
	var owner_id: int = int(primary.get("owner_player_id"))
	var owner_key: String = "neutral"
	if owner_id == LOCAL_PLAYER_ID:
		owner_key = "own"
	elif owner_id == ENEMY_PLAYER_ID:
		owner_key = "enemy"
	var entity_id: int = int(primary.get("entity_id"))
	var definition: Variant = _entity_definition(primary)
	var icon_key: StringName = &""
	var kicker: String = "Selection"
	match kind:
		&"building":
			if definition != null:
				icon_key = StringName(str(definition.get("building_id")))
			kicker = "Your Building" if owner_key == "own" else ("Enemy Building" if owner_key == "enemy" else "Building")
		&"unit":
			if definition != null:
				icon_key = StringName(str(definition.get("unit_id")))
			if owner_key == "own" and primary.has_method("is_worker") and bool(primary.call("is_worker")):
				kicker = "Your Worker"
			elif owner_key == "own":
				kicker = "Your Unit"
			else:
				kicker = "Enemy Unit" if owner_key == "enemy" else "Unit"
		&"resource_node":
			var resource_kind: StringName = StringName(str(primary.get("resource_kind")))
			icon_key = StringName("resource.%s" % String(resource_kind))
			kicker = "Resource Node"
	if display_name.is_empty():
		display_name = "Selection"
	if icon_key == &"":
		icon_key = &"action.focus"
	var hp_current: float = 0.0
	var hp_max: float = 0.0
	if kind == &"unit" or kind == &"building":
		hp_current = float(primary.call("get_health"))
		hp_max = float(primary.call("get_max_health"))
	var health_text: String = _selection_health_text(primary)
	var context: Dictionary = {
		"empty": false,
		"kind": kind_text,
		"owner": owner_key,
		"context_key": "%s:%d:%d" % [kind_text, entity_id, selected_count],
		"entity_id": entity_id,
		"icon_key": icon_key,
		"kicker": kicker,
		"title": display_name if selected_count <= 1 else "%s ×%d" % [display_name, selected_count],
		"hp_current": hp_current,
		"hp_max": hp_max,
		"health_text": health_text,
		"status": status,
		"status_tooltip": status,
		"has_own_worker": has_own_worker,
		"building_id": &"",
		"building_entity_id": 0,
		"constructed": false,
		"build_progress": 0.0,
		"show_focus": true,
	}
	if kind == &"building":
		var constructed: bool = bool(primary.call("is_constructed"))
		context["building_id"] = icon_key
		context["building_entity_id"] = entity_id
		context["constructed"] = constructed
		context["build_progress"] = clampf(float(primary.call("get_construction_progress")), 0.0, 1.0)
	elif kind == &"unit" and _is_hero_entity(primary):
		var progression: Dictionary = _hero_rpg_progression_for_player(owner_id)
		context.merge(SkirmishHudFormat.build_hero_rpg_context(progression), true)
	if (
		kind == &"unit" and owner_key == "own" and not bool(primary.call("is_worker"))
		and _world_supports_stances()
	):
		context["stance_supported"] = true
		context["unit_stance"] = _unit_stance(primary)
		context["stance_mixed"] = false
	return context


func _sync_upgrade_option(primary: Variant) -> void:
	# Compute first, then show/hide once: toggling visibility every HUD refresh
	# would drop hover/press state on the Upgrade button mid-click.
	if _match_over or primary == null or typeof(primary) != TYPE_OBJECT or not is_instance_valid(primary):
		_hud.hide_upgrade_option()
		return
	if StringName(str(primary.call("get_entity_kind"))) != &"building":
		_hud.hide_upgrade_option()
		return
	if int(primary.get("owner_player_id")) != LOCAL_PLAYER_ID:
		_hud.hide_upgrade_option()
		return
	var entity_id: int = int(primary.get("entity_id"))
	var upgrading: bool = primary.has_method("is_upgrading") and bool(primary.call("is_upgrading"))
	var upgrade_progress: float = 0.0
	if primary.has_method("get_upgrade_progress"):
		upgrade_progress = float(primary.call("get_upgrade_progress"))
	if _world != null and is_instance_valid(_world) and _world.has_method(&"get_upgrade_options"):
		var options_raw: Variant = _world_call(&"get_upgrade_options", [entity_id, LOCAL_PLAYER_ID])
		if options_raw is Array and not (options_raw as Array).is_empty():
			var active_target_id: StringName = &""
			if primary.has_method("get_upgrade_target_id"):
				active_target_id = StringName(str(primary.call("get_upgrade_target_id")))
			_hud.show_upgrade_options(
				entity_id, options_raw as Array, upgrading, upgrade_progress, active_target_id
			)
			return
	var target: Variant = _world_call(&"get_upgrade_target_definition", [entity_id])
	if target == null:
		_hud.hide_upgrade_option()
		return
	var target_name: String = str(target.get("display_name")).strip_edges()
	if target_name.is_empty():
		target_name = "Upgrade"
	var target_id: StringName = StringName(str(target.get("building_id")))
	var cost_raw: Variant = _world_call(&"get_upgrade_cost", [entity_id])
	var cost: Dictionary = cost_raw as Dictionary if cost_raw is Dictionary else {}
	if cost.is_empty() and target.has_method("get_cost"):
		var target_cost: Variant = target.call("get_cost")
		if target_cost is Dictionary:
			cost = target_cost as Dictionary
	var upgrade_time: float = -1.0
	var time_raw: Variant = _world_call(&"get_upgrade_time", [entity_id])
	if time_raw is float or time_raw is int:
		upgrade_time = maxf(float(time_raw), 0.0)
	var reason_text: String = ""
	if not upgrading:
		var validation_raw: Variant = _world_call(&"can_upgrade_building", [LOCAL_PLAYER_ID, entity_id])
		if validation_raw is Dictionary and not bool((validation_raw as Dictionary).get("ok", false)):
			var reason: StringName = StringName(str((validation_raw as Dictionary).get("reason", &"")))
			reason_text = SkirmishHudFormat.describe_reason(reason)
	_hud.show_upgrade_option(
		entity_id, target_name, cost, upgrading, upgrade_progress, reason_text, target_id, upgrade_time
	)


## True when the authoritative world exposes the stance request/read pair.
func _world_supports_stances() -> bool:
	return SkirmishStanceUi.world_supports_stances(_world)


## Current stance of [param entity] via the world read API (&"" when absent).
func _unit_stance(entity: Variant) -> StringName:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return &""
	if not _world_supports_stances():
		return &""
	var raw: Variant = _world_call(&"get_unit_stance", [int(entity.get("entity_id"))])
	if raw is StringName or raw is String:
		var stance: StringName = StringName(str(raw))
		if CombatStance.is_valid(stance):
			return stance
	return &""


## Morale status line for [param entity] ("" when morale is disabled/untracked).
func _morale_status_text(entity: Variant) -> String:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return ""
	if _world == null or not is_instance_valid(_world):
		return ""
	if not _world.has_method("is_combat_morale_enabled") or not bool(_world.call("is_combat_morale_enabled")):
		return ""
	if not _world.has_method("get_combat_resolver"):
		return ""
	var resolver: Variant = _world.call("get_combat_resolver")
	if resolver == null or typeof(resolver) != TYPE_OBJECT or not is_instance_valid(resolver):
		return ""
	var unit_id: int = int(entity.get("entity_id"))
	if resolver.has_method("has_unit") and not bool(resolver.call("has_unit", unit_id)):
		return ""
	var morale: float = MoraleRules.DEFAULT_MORALE
	if resolver.has_method("get_morale"):
		morale = float(resolver.call("get_morale", unit_id))
	var state: StringName = MoraleRules.STATE_STEADY
	if resolver.has_method("get_morale_state"):
		state = StringName(str(resolver.call("get_morale_state", unit_id)))
	return SkirmishHudFormat.format_morale_line(morale, state)


## Morale state token for [param entity] ("" when morale is disabled/untracked).
func _unit_morale_state(entity: Variant) -> StringName:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return &""
	if _world == null or not is_instance_valid(_world):
		return &""
	if not _world.has_method("is_combat_morale_enabled") or not bool(_world.call("is_combat_morale_enabled")):
		return &""
	if not _world.has_method("get_combat_resolver"):
		return &""
	var resolver: Variant = _world.call("get_combat_resolver")
	if resolver == null or typeof(resolver) != TYPE_OBJECT or not is_instance_valid(resolver):
		return &""
	var unit_id: int = int(entity.get("entity_id"))
	if resolver.has_method("has_unit") and not bool(resolver.call("has_unit", unit_id)):
		return &""
	if resolver.has_method("get_morale_state"):
		return StringName(str(resolver.call("get_morale_state", unit_id)))
	return &""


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


func _enemy_counter_hint(entity: Variant) -> String:
	if _counter_hints == null or entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return ""
	if int(entity.get("owner_player_id")) != ENEMY_PLAYER_ID:
		return ""
	var kind: StringName = StringName(str(entity.call("get_entity_kind")))
	if kind != &"unit" and kind != &"building":
		return ""
	var definition: Variant = _entity_definition(entity)
	if definition == null:
		return ""
	var unlocked_raw: Variant = _world_call(&"get_unlocked_unit_ids", [LOCAL_PLAYER_ID])
	var unlocked: Array[StringName] = []
	var unlocked_key_parts: Array[String] = []
	if unlocked_raw is Array:
		for raw_id: Variant in unlocked_raw as Array:
			var unit_id: StringName = StringName(str(raw_id))
			if unit_id != &"":
				unlocked.append(unit_id)
				unlocked_key_parts.append(String(unit_id))
	if unlocked.is_empty():
		return ""
	var definition_id: String = ""
	if kind == &"unit":
		definition_id = str(definition.get("unit_id"))
	else:
		definition_id = str(definition.get("building_id"))
	var cache_key: String = "%d|%s|%s" % [int(entity.get("entity_id")), definition_id, ",".join(unlocked_key_parts)]
	if cache_key == _counter_hint_cache_key:
		return _counter_hint_cache_text
	var counters: Array[Dictionary] = _counter_hints.get_counter_units(definition, unlocked)
	var names: Array[String] = []
	for counter: Dictionary in counters:
		var display_name: String = str(counter.get("display_name", "")).strip_edges()
		if display_name.is_empty() or names.has(display_name):
			continue
		names.append(display_name)
		if names.size() >= 3:
			break
	var text: String = "" if names.is_empty() else "Counter with: %s" % ", ".join(names)
	_counter_hint_cache_key = cache_key
	_counter_hint_cache_text = text
	return text


func _apply_multi_selection_card(units: Array, has_own_worker: bool = false) -> void:
	var names: Array = []
	var roles: Array = []
	var chips: Array = []
	var chip_index_by_key: Dictionary = {}
	var ids: Array[String] = []
	var total_current: float = 0.0
	var total_max: float = 0.0
	var cargo: Dictionary = {}
	var ship_count: int = 0
	var land_count: int = 0
	var loaded_ship_count: int = 0
	var ship_passengers: int = 0
	var ship_capacity: int = 0
	for unit: Variant in units:
		if unit == null or typeof(unit) != TYPE_OBJECT or not is_instance_valid(unit):
			continue
		var display_name: String = str(unit.call("get_display_name")).strip_edges()
		if display_name.is_empty():
			display_name = "Unit"
		names.append(display_name)
		var definition: Variant = _entity_definition(unit)
		var unit_id: StringName = &""
		var role: StringName = &""
		if definition != null:
			unit_id = StringName(str(definition.get("unit_id")))
			role = StringName(str(definition.get("role")))
		if SkirmishTransportInput.is_naval_unit(unit):
			ship_count += 1
			if _world != null and is_instance_valid(_world) and _world.has_method("get_ship_transport_capacity"):
				var ship_entity_id: int = int(unit.get("entity_id"))
				var capacity: int = int(_world_call(&"get_ship_transport_capacity", [ship_entity_id]))
				var passengers: int = int(_world_call(&"get_ship_passenger_count", [ship_entity_id]))
				if capacity > 0:
					ship_capacity += capacity
					ship_passengers += passengers
				if passengers > 0:
					loaded_ship_count += 1
		else:
			land_count += 1
		if bool(unit.call("is_worker")):
			role = &"worker"
			var carried_kind: StringName = StringName(str(unit.call("get_carried_kind")))
			var carried_amount: int = int(unit.call("get_carried_amount"))
			if carried_amount > 0 and carried_kind != &"":
				cargo[carried_kind] = int(cargo.get(carried_kind, 0)) + carried_amount
		roles.append(String(role).capitalize() if role != &"" else "Unit")
		ids.append(str(int(unit.get("entity_id"))))
		var icon_key: StringName = unit_id
		if icon_key == &"":
			icon_key = StringName(display_name.to_lower().replace(" ", "_"))
		if chip_index_by_key.has(icon_key):
			var existing_index: int = int(chip_index_by_key[icon_key])
			var existing: Dictionary = chips[existing_index] as Dictionary
			existing["count"] = int(existing.get("count", 1)) + 1
		else:
			chip_index_by_key[icon_key] = chips.size()
			chips.append({"unit_id": icon_key, "icon_key": icon_key, "label": display_name, "count": 1})
		total_current += float(unit.call("get_health"))
		total_max += float(unit.call("get_max_health"))
	ids.sort()
	var title: String = SkirmishHudFormat.format_multi_selection_title(names)
	var health: String = "HP %s" % SkirmishHudFormat.format_health(total_current, total_max)
	var role_mix: String = SkirmishHudFormat.format_role_mix(roles)
	var move_hint: String = "Right-click ground to move all"
	var transport_line: String = ""
	if ship_count > 0:
		transport_line = SkirmishHudFormat.format_group_transport_line(
			ship_count, land_count, loaded_ship_count, ship_passengers, ship_capacity
		)
		if land_count > 0:
			move_hint = "Right-click water for ships, ground for land"
		else:
			move_hint = "Right-click water to move ships"
	var status: String = ""
	if not transport_line.is_empty():
		# Keep cargo + embark/land guidance on the visible status line
		# (the card renders only the first status line; roles stay in tooltip).
		status = "%s\n%s\n%s  ·  Space — Focus selection" % [
			transport_line, role_mix, move_hint,
		]
	else:
		status = "%s\n%s  ·  Space — Focus selection" % [role_mix, move_hint]
	var cargo_text: String = SkirmishOrderRouter.format_cargo_summary(cargo)
	if not cargo_text.is_empty():
		status = "%s\nCarrying: %s" % [status, cargo_text]
	var morale_states: Array[StringName] = []
	var military_units: Array = []
	for unit: Variant in units:
		if unit == null or typeof(unit) != TYPE_OBJECT or not is_instance_valid(unit):
			continue
		var morale_state: StringName = _unit_morale_state(unit)
		if morale_state != &"":
			morale_states.append(morale_state)
		if not bool(unit.call("is_worker")):
			military_units.append(unit)
	var morale_summary: String = SkirmishHudFormat.format_morale_summary(morale_states)
	if not morale_summary.is_empty():
		status = "%s\n%s" % [status, morale_summary]
	var stance_supported: bool = _world_supports_stances() and not military_units.is_empty()
	var stance_value: StringName = &""
	var stance_mixed: bool = false
	if stance_supported:
		for unit: Variant in military_units:
			var unit_stance: StringName = _unit_stance(unit)
			if stance_value == &"" and not stance_mixed:
				stance_value = unit_stance
			elif unit_stance != stance_value:
				stance_mixed = true
		if stance_mixed:
			stance_value = &""
		if not stance_mixed and not SkirmishHudFormat.format_stance_line(stance_value, true).is_empty():
			status = "%s\n%s" % [status, SkirmishHudFormat.format_stance_line(stance_value, true)]
	var overflow: int = maxi(units.size() - 16, 0)
	var header_icon: StringName = &"action.focus"
	if chips.size() == 1:
		header_icon = StringName(str((chips[0] as Dictionary).get("icon_key", &"action.focus")))
	var all_workers: bool = not units.is_empty()
	for unit: Variant in units:
		if not (unit != null and is_instance_valid(unit) and bool(unit.call("is_worker"))):
			all_workers = false
			break
	_hud.set_selection_chips(chips, overflow)
	_hud.set_selection_context({
		"empty": false,
		"kind": "multi",
		"owner": "own",
		"context_key": "multi:%s" % ",".join(ids),
		"icon_key": header_icon,
		"kicker": "Your Workers" if all_workers else "Your Units",
		"title": title,
		"hp_current": total_current,
		"hp_max": total_max,
		"health_text": health,
		"status": status,
		"status_tooltip": status,
		"has_own_worker": has_own_worker,
		"show_focus": true,
		"chips_overflow": overflow,
		"stance_supported": stance_supported,
		"unit_stance": stance_value,
		"stance_mixed": stance_mixed,
	})


func _selection_title(entity: Variant) -> String:
	var display_name: String = str(entity.call("get_display_name"))
	var kind: StringName = StringName(str(entity.call("get_entity_kind")))
	if kind == &"resource_node":
		return "%s  ·  Resource" % display_name
	var owner_id: int = int(entity.get("owner_player_id"))
	if owner_id == LOCAL_PLAYER_ID:
		if kind == &"unit" and entity.has_method("is_worker") and bool(entity.call("is_worker")):
			if not _worker_specialization(entity).is_empty():
				return "Worker  ·  %s" % display_name
		return display_name
	if owner_id == ENEMY_PLAYER_ID:
		return "%s  ·  Enemy" % display_name
	return "%s  ·  Neutral" % display_name


func _selection_health_text(entity: Variant) -> String:
	var kind: StringName = StringName(str(entity.call("get_entity_kind")))
	if kind != &"unit" and kind != &"building":
		return ""
	var current: float = float(entity.call("get_health"))
	var maximum: float = float(entity.call("get_max_health"))
	return "HP %s" % SkirmishHudFormat.format_health(current, maximum)


func _selection_status_text(entity: Variant) -> String:
	var kind: StringName = StringName(str(entity.call("get_entity_kind")))
	if kind == &"building":
		return _building_status_text(entity)
	if kind == &"unit":
		return _unit_status_text(entity)
	if kind == &"resource_node":
		var resource_kind: StringName = StringName(str(entity.get("resource_kind")))
		if resource_kind == &"sapling":
			if entity.has_method("get_growth_remaining_seconds"):
				var grow_left: float = float(entity.call("get_growth_remaining_seconds"))
				if grow_left > 0.0:
					return TreePlantingRules.format_sapling_status(grow_left)
			return "Sapling  ·  growing into a tree"
		var remaining: int = int(entity.call("get_remaining"))
		var maximum: int = int(entity.call("get_max_amount"))
		return SkirmishHudFormat.format_resource_node_status(resource_kind, remaining, maximum)
	return ""


func _building_status_text(entity: Variant) -> String:
	var constructed: bool = bool(entity.call("is_constructed"))
	var progress: float = float(entity.call("get_construction_progress"))
	var status: String = SkirmishHudFormat.format_building_status(constructed, progress)
	var definition: Variant = _entity_definition(entity)
	if definition == null:
		return status
	var extras: Array[String] = []
	var repair_prefix: String = ""
	if constructed:
		var field_line: String = _field_status_line(entity, definition)
		if not field_line.is_empty():
			extras.append(field_line)
		var trains: Variant = definition.get("trains")
		if trains != null and not (trains as Array).is_empty():
			var names: Array[String] = []
			for unit_id: Variant in trains as Array:
				names.append(_unit_display_name(StringName(str(unit_id))))
			extras.append("Trains: %s" % ", ".join(names))
			if _selection_has_rally_point(entity):
				extras.append("Rally point set — right-click ground to move it")
		var attack_damage: float = float(definition.get("attack_damage"))
		if attack_damage > 0.0:
			extras.append("Defense %d dmg" % int(round(attack_damage)))
		var heal: float = float(definition.get("heal_per_second"))
		if heal > 0.0:
			extras.append("Heals %d/s" % int(round(heal)))
		if int(entity.get("owner_player_id")) == LOCAL_PLAYER_ID:
			var host_building_id: StringName = StringName(str(definition.get("building_id")))
			if GarrisonCatalog.is_host(host_building_id):
				var host_entity_id: int = int(entity.get("entity_id"))
				var garrison_raw: Variant = _world_call(&"get_garrison_state", [host_entity_id])
				if garrison_raw is Dictionary:
					var garrison_line: String = GarrisonAlarmRules.format_hud_status(garrison_raw as Dictionary)
					if not garrison_line.is_empty():
						extras.append(garrison_line)
				if _world != null and is_instance_valid(_world) and _world.has_method("get_garrison_occupants"):
					var occupants_raw: Variant = _world.call("get_garrison_occupants", host_entity_id)
					if occupants_raw is Array and not (occupants_raw as Array).is_empty():
						var occ_counts: Dictionary = {}
						var occ_order: Array[String] = []
						for raw_occ: Variant in occupants_raw as Array:
							if not (raw_occ is Dictionary):
								continue
							var occ_name: String = str((raw_occ as Dictionary).get("display_name", "Unit"))
							if not occ_counts.has(occ_name):
								occ_counts[occ_name] = 0
								occ_order.append(occ_name)
							occ_counts[occ_name] = int(occ_counts[occ_name]) + 1
						var occ_parts: Array[String] = []
						for occ_name: String in occ_order:
							occ_parts.append("%d × %s" % [int(occ_counts[occ_name]), occ_name])
						if not occ_parts.is_empty():
							extras.append("Inside: %s" % ", ".join(occ_parts))
			var passive_line: String = _building_passive_rate_text(entity, definition)
			if not passive_line.is_empty():
				extras.append(passive_line)
			var building_health: float = float(entity.call("get_health"))
			var building_max_health: float = float(entity.call("get_max_health"))
			if RepairRules.is_damaged(building_health, building_max_health):
				var remaining_raw: Variant = _world_call(
					&"get_repair_remaining_hp", [int(entity.get("entity_id"))]
				)
				var is_repairing: bool = (
					(float(remaining_raw) > 0.0)
					if (remaining_raw is float or remaining_raw is int) else false
				)
				if is_repairing:
					repair_prefix = "Repairing — %d HP left" % int(ceilf(float(remaining_raw)))
				else:
					repair_prefix = "Damaged — select Workers to repair"
	else:
		extras.append("Right-click with Workers to help build")
	if not repair_prefix.is_empty():
		var body: String = status
		if not extras.is_empty():
			body = "%s  ·  %s" % [status, "  ·  ".join(extras)]
		return "%s\n%s" % [repair_prefix, body]
	if extras.is_empty():
		return status
	return "%s\n%s" % [status, "  ·  ".join(extras)]


## Compact worker-tended Field status line ("Field: 120/150 food  ·  ..."),
## or "" for every other building definition.
func _field_status_line(entity: Variant, definition: Variant) -> String:
	if definition == null or not definition.has_method("is_field"):
		return ""
	if not bool(definition.call("is_field")):
		return ""
	var capacity: int = int(definition.get("field_food_capacity"))
	var replenish_wood: int = int(definition.get("field_renew_wood_cost"))
	var remaining: int = capacity
	var state: Dictionary = {}
	var raw: Variant = _world_call(&"get_field_state", [int(entity.get("entity_id"))])
	if raw is Dictionary:
		state = raw as Dictionary
	remaining = int(state.get("remaining", capacity))
	capacity = int(state.get("capacity", capacity))
	replenish_wood = int(state.get("renew_wood_cost", replenish_wood))
	var field_state: StringName = StringName(str(state.get("state", &"ready")))
	if field_state == &"renewing":
		var seconds_left: int = int(ceilf(float(state.get("renew_seconds_left", 0.0))))
		return "Field: replanting %ds (−%d wood)  ·  %d/%d food" % [seconds_left, replenish_wood, remaining, capacity]
	if field_state == &"depleted":
		return "Field: exhausted — needs %d wood to replant  ·  %d/%d food" % [replenish_wood, remaining, capacity]
	return "Field: %d/%d food  ·  Right-click with Workers to tend" % [remaining, capacity]


## True when [param entity] is an own completed production building with a
## stored server rally point.
func _selection_has_rally_point(entity: Variant) -> bool:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return false
	if int(entity.get("owner_player_id")) != LOCAL_PLAYER_ID:
		return false
	if not SkirmishOrderRouter.is_production_building(entity):
		return false
	if _world == null or not is_instance_valid(_world) or not _world.has_method("has_rally_point"):
		return false
	return bool(_world.call("has_rally_point", int(entity.get("entity_id"))))


func _unit_status_text(entity: Variant) -> String:
	if bool(entity.call("is_worker")):
		var task: StringName = StringName(str(entity.call("get_worker_task")))
		var carried_kind: StringName = StringName(str(entity.call("get_carried_kind")))
		var carried_amount: int = int(entity.call("get_carried_amount"))
		var worker_status: String = SkirmishHudFormat.format_worker_status(task, carried_kind, carried_amount)
		var carrying_line: String = SkirmishOrderRouter.format_carrying_line(carried_kind, carried_amount)
		if not carrying_line.is_empty():
			worker_status = "%s\n%s" % [carrying_line, worker_status]
		if _worker_specialization(entity).is_empty():
			return worker_status
		var tradeoff: String = _worker_specialization_tradeoff_text(entity)
		if tradeoff.is_empty():
			return "%s\n%s" % [_worker_rates_text(entity), worker_status]
		return "%s\n%s\n%s" % [_worker_rates_text(entity), tradeoff, worker_status]
	var definition: Variant = _entity_definition(entity)
	var role: StringName = &""
	if definition != null:
		role = StringName(str(definition.get("role")))
	var task_name: StringName = StringName(str(entity.call("get_worker_task")))
	var status: String = SkirmishHudFormat.format_role_status(role, task_name == &"attack")
	if definition != null and bool(definition.get("can_convert")):
		return "%s\n%s" % [status, _priest_conversion_status_text(entity)]
	var converted_status: String = _converted_unit_status_text(entity)
	if not converted_status.is_empty():
		return "%s\n%s" % [status, converted_status]
	if _is_hero_entity(entity):
		var hero_lines: Array[String] = _hero_rpg_lines_for_player(int(entity.get("owner_player_id")))
		if not hero_lines.is_empty():
			status = "%s\n%s" % [status, "\n".join(hero_lines)]
	if int(entity.get("owner_player_id")) == LOCAL_PLAYER_ID and not bool(entity.call("is_worker")):
		var stance_line: String = SkirmishHudFormat.format_stance_line(
			_unit_stance(entity), _world_supports_stances()
		)
		if not stance_line.is_empty():
			status = "%s\n%s" % [status, stance_line]
	var morale_line: String = _morale_status_text(entity)
	if not morale_line.is_empty():
		status = "%s\n%s" % [status, morale_line]
	var cargo_line: String = _ship_cargo_status_text(entity, definition)
	if not cargo_line.is_empty():
		status = "%s\n%s" % [status, cargo_line]
		var manifest: String = _ship_manifest_text(int(entity.get("entity_id")))
		if not manifest.is_empty():
			status = "%s\n%s" % [status, manifest]
	return status


func _ship_manifest_text(ship_entity_id: int) -> String:
	if ship_entity_id <= 0 or _world == null or not is_instance_valid(_world):
		return ""
	if not _world.has_method("get_ship_cargo"):
		return ""
	var raw: Variant = _world.call("get_ship_cargo", ship_entity_id)
	if not (raw is Array):
		return ""
	var counts: Dictionary = {}
	var order: Array[StringName] = []
	for entry: Variant in raw as Array:
		if not (entry is Dictionary):
			continue
		var unit_id: StringName = StringName(str((entry as Dictionary).get("unit_id", &"")))
		if unit_id == &"":
			continue
		if not counts.has(unit_id):
			counts[unit_id] = 0
			order.append(unit_id)
		counts[unit_id] = int(counts[unit_id]) + 1
	if order.is_empty():
		return ""
	var parts: Array[String] = []
	for unit_id: StringName in order:
		parts.append("%d × %s" % [int(counts[unit_id]), _unit_display_name(unit_id)])
	return "Inside: %s" % ", ".join(parts)


## Live passive production line for buildings with authored passive income
## (Farm/Mill food aura, Market/Bazaar trade gold, etc.).
func _building_passive_rate_text(entity: Variant, definition: Variant) -> String:
	if definition == null or not definition.has_method("has_passive_income"):
		return ""
	if not bool(definition.call("has_passive_income")):
		return ""
	var building_id: StringName = StringName(str(definition.get("building_id")))
	var resource_kind: StringName = PassiveIncomeRules.RESOURCE_FOOD
	if float(definition.get("income_food_per_second")) <= 0.0:
		resource_kind = PassiveIncomeRules.RESOURCE_GOLD
	var entity_id: int = int(entity.get("entity_id"))
	var row: Dictionary = {}
	if _world != null and is_instance_valid(_world) and _world.has_method("get_passive_income_breakdown"):
		var raw: Variant = _world.call("get_passive_income_breakdown", int(entity.get("owner_player_id")))
		if raw is Dictionary:
			var rows: Array = (raw as Dictionary).get("rows", []) as Array
			row = PassiveIncomeRules.find_breakdown_row(
				rows, PassiveIncomeRules.SOURCE_KIND_BUILDING, building_id, resource_kind, entity_id
			)
	if row.is_empty():
		row = {
			"resource_kind": resource_kind,
			"effective_rate": 0.0,
			"active": false,
			"reason": PassiveIncomeRules.REASON_UNKNOWN_CONDITION,
			"message": "Under construction",
			"condition_text": "",
		}
	return "Production: %s" % PassiveIncomeRules.format_rate_line(resource_kind, row)


## "Cargo 3 / 8" (live dynamic capacity incl. researched tech bonus) for ships;
## "" for non-ships, unknown ships and worlds without transport capacity APIs.
func _ship_cargo_status_text(entity: Variant, definition: Variant) -> String:
	if definition == null or StringName(str(definition.get("movement_domain"))) != &"naval":
		return ""
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_ship_transport_capacity"):
		return ""
	var ship_id: int = int(entity.get("entity_id"))
	var capacity: int = int(_world_call(&"get_ship_transport_capacity", [ship_id]))
	if capacity <= 0:
		return ""
	var passengers: int = int(_world_call(&"get_ship_passenger_count", [ship_id]))
	var line: String = SkirmishHudFormat.format_ship_cargo_line(passengers, capacity)
	if int(definition.get("transport_capacity")) > 0:
		line = "Troop transport  ·  %s" % line
	if int(entity.get("owner_player_id")) == LOCAL_PLAYER_ID:
		var instruction: String = SkirmishHudFormat.format_ship_transport_instruction(passengers)
		if not instruction.is_empty():
			line = "%s\n%s" % [line, instruction]
	return line


func _is_hero_entity(entity: Variant) -> bool:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return false
	if StringName(str(entity.call("get_entity_kind"))) != &"unit":
		return false
	if entity.has_method("has_meta") and bool(entity.call("has_meta", &"is_hero")):
		return true
	var definition: Variant = _entity_definition(entity)
	if definition == null:
		return false
	var unit_id: StringName = StringName(str(definition.get("unit_id")))
	return NationHeroCatalog.get_hero_definition(unit_id) != null


func _hero_rpg_progression_for_player(player_id: int) -> Dictionary:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_progression"):
		return {}
	var raw: Variant = _world_call(&"get_hero_progression", [player_id])
	return raw as Dictionary if raw is Dictionary else {}


func _hero_rpg_lines_for_player(player_id: int) -> Array[String]:
	return SkirmishHudFormat.format_hero_progression_lines(
		_hero_rpg_progression_for_player(player_id)
	)


## HUD line for an own selected Priest: "Convert — Ready" / "Convert — 7.4s" /
## "Converting Archers 45%".
func _priest_conversion_status_text(entity: Variant) -> String:
	var entity_id: int = int(entity.get("entity_id"))
	if _world == null or not is_instance_valid(_world):
		return "Convert — Ready"
	if _world.has_method("is_priest_channeling") and bool(_world.call("is_priest_channeling", entity_id)):
		var progress: float = 0.0
		if _world.has_method("get_priest_conversion_progress"):
			progress = clampf(float(_world.call("get_priest_conversion_progress", entity_id)), 0.0, 1.0)
		var target_name: String = "target"
		var service: Variant = null
		if _world.has_method("get_conversion_service"):
			service = _world.call("get_conversion_service")
		if service != null and service.has_method("get_channel_target"):
			var target_id: int = int(service.call("get_channel_target", entity_id))
			var target: Variant = _world.call("get_entity_by_id", target_id)
			if target != null and is_instance_valid(target) and target.has_method("get_display_name"):
				target_name = str(target.call("get_display_name"))
		return "Converting %s %d%%" % [target_name, int(floorf(progress * 100.0))]
	var cooldown: float = 0.0
	if _world.has_method("get_priest_cooldown_remaining"):
		cooldown = float(_world.call("get_priest_cooldown_remaining", entity_id))
	if cooldown > 0.0:
		return "Convert — %.1fs" % cooldown
	return "Convert — Ready"


## HUD line for a unit converted to the local player: "Converted — returns in 18s".
func _converted_unit_status_text(entity: Variant) -> String:
	if _world == null or not is_instance_valid(_world):
		return ""
	if not _world.has_method("get_unit_conversion_status"):
		return ""
	if int(entity.get("owner_player_id")) != LOCAL_PLAYER_ID:
		return ""
	var status: Dictionary = _world.call("get_unit_conversion_status", int(entity.get("entity_id"))) as Dictionary
	if status.is_empty():
		return ""
	return "Converted — returns in %ds" % int(ceilf(float(status.get("remaining_seconds", 0.0))))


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


func _entity_definition(entity: Variant) -> Variant:
	if entity != null and typeof(entity) == TYPE_OBJECT and is_instance_valid(entity) and entity.has_method("get_definition"):
		return entity.call("get_definition")
	return null


func _unit_display_name(unit_id: StringName) -> String:
	var definition: Variant = _world_call(&"get_unit_definition", [unit_id])
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	return String(unit_id).replace("unit.", "").capitalize()


func _building_display_name(building_id: StringName) -> String:
	var definition: Variant = _world_call(&"get_building_definition", [building_id])
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	return String(SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id)))


# --- Worker specialize + drill projection ------------------------------------

func _first_selected_own_worker() -> Variant:
	if _selection == null:
		return null
	var workers: Array = _selection.get_owned_workers(LOCAL_PLAYER_ID)
	return workers[0] if not workers.is_empty() else null


func _worker_specialization(worker: Variant) -> StringName:
	if worker == null or typeof(worker) != TYPE_OBJECT or not is_instance_valid(worker):
		return &""
	if worker.has_method("get_specialization"):
		return StringName(str(worker.call("get_specialization")))
	return &""


func _specialization_display_name(spec_id: StringName) -> String:
	var definition: Variant = _world_call(&"get_worker_specialization_definition", [spec_id])
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	return String(spec_id).replace("worker.", "").capitalize()


func _specialization_bonus_summary(definition: Variant) -> String:
	if definition != null and definition.has_method("get_bonus_summary"):
		var authored: String = str(definition.call("get_bonus_summary")).strip_edges()
		if not authored.is_empty():
			return authored
	var bonus_resources: Array = []
	var gather_multiplier: float = 1.0
	var build_multiplier: float = 1.0
	if definition != null:
		var raw_resources: Variant = definition.get("bonus_resources")
		if raw_resources is Array:
			bonus_resources = raw_resources as Array
		gather_multiplier = float(definition.get("gather_rate_multiplier"))
		build_multiplier = float(definition.get("build_speed_multiplier"))
	return SkirmishHudFormat.format_specialization_bonus(bonus_resources, gather_multiplier, build_multiplier)


func _worker_specialization_definition(worker: Variant) -> Variant:
	var spec_id: StringName = _worker_specialization(worker)
	if spec_id.is_empty():
		return null
	return _world_call(&"get_worker_specialization_definition", [spec_id])


func _specialization_drawback_summary(definition: Variant) -> String:
	if definition != null and definition.has_method("get_drawback_summary"):
		var authored: String = str(definition.call("get_drawback_summary")).strip_edges()
		if not authored.is_empty():
			return authored
	if definition != null:
		return SkirmishHudFormat.format_specialization_drawback(
			float(definition.get("off_role_multiplier")),
			float(definition.get("build_speed_multiplier"))
		)
	return "No drawback"


func _worker_specialization_tradeoff_text(entity: Variant) -> String:
	var definition: Variant = _worker_specialization_definition(entity)
	if definition == null:
		return ""
	return SkirmishHudFormat.format_specialization_terms(
		_specialization_bonus_summary(definition),
		_specialization_drawback_summary(definition)
	)


func _collect_specialize_options(worker: Variant) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if worker == null or not _worker_specialization(worker).is_empty():
		return options
	var ids_raw: Variant = _world_call(&"get_worker_specialization_ids", [])
	if not (ids_raw is Array):
		return options
	for entry: Variant in ids_raw as Array:
		var spec_id: StringName = StringName(str(entry))
		var definition: Variant = _world_call(&"get_worker_specialization_definition", [spec_id])
		if definition == null:
			continue
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if display_name.is_empty():
			continue
		var spec_cost: Dictionary = {}
		if definition.has_method("get_cost"):
			var raw_cost: Variant = definition.call("get_cost")
			if raw_cost is Dictionary:
				spec_cost = (raw_cost as Dictionary).duplicate()
		options.append({
			"spec_id": spec_id,
			"display_name": display_name,
			"description": str(definition.get("description")),
			"bonus_summary": _specialization_bonus_summary(definition),
			"drawback_summary": _specialization_drawback_summary(definition),
			"cost": spec_cost,
		})
	return options


func _collect_drill_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var buildings_raw: Variant = _world_call(&"get_buildings", [LOCAL_PLAYER_ID])
	if not (buildings_raw is Array):
		return options
	for building: Variant in buildings_raw as Array:
		if building == null or typeof(building) != TYPE_OBJECT or not is_instance_valid(building):
			continue
		if not bool(building.call("is_alive")) or not bool(building.call("is_constructed")):
			continue
		var definition: Variant = _entity_definition(building)
		if definition == null:
			continue
		var building_entity_id: int = int(building.get("entity_id"))
		var building_id: StringName = StringName(str(definition.get("building_id")))
		var building_name: String = str(definition.get("display_name")).strip_edges()
		if building_name.is_empty():
			building_name = String(SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id)))
		var trains_raw: Variant = definition.get("trains")
		if not (trains_raw is Array):
			continue
		for unit_entry: Variant in trains_raw as Array:
			var unit_id: StringName = StringName(str(unit_entry))
			var unit_def: Variant = _world_call(&"get_unit_definition", [unit_id])
			# Worker drill conversions may only target distinct land worker
			# types — never soldiers, ships or the generic Worker itself.
			if unit_def == null or not _is_worker_unit_def(unit_def, unit_id):
				continue
			if unit_id == &"unit.worker":
				continue
			if unit_def.has_method("is_naval") and bool(unit_def.call("is_naval")):
				continue
			if StringName(str(unit_def.get("movement_domain"))) == &"naval":
				continue
			var unit_name: String = str(unit_def.get("display_name")).strip_edges()
			if unit_name.is_empty():
				unit_name = SkirmishHudFormat.humanize_unit_id(unit_id)
			options.append({
				"building_entity_id": building_entity_id,
				"building_id": building_id,
				"building_name": building_name,
				"unit_id": unit_id,
				"unit_name": unit_name,
				"cost": _drill_cost_for(unit_def, unit_id),
				"time": _drill_time_for(unit_def, unit_id),
			})
	return options


func _is_worker_unit_def(unit_def: Variant, unit_id: StringName) -> bool:
	if unit_id == &"unit.worker":
		return true
	if unit_def.has_method("is_worker") and bool(unit_def.call("is_worker")):
		return true
	var role: Variant = unit_def.get("role")
	return role != null and StringName(str(role)) == &"worker"


func _drill_cost_for(unit_def: Variant, unit_id: StringName) -> Dictionary:
	var raw: Variant = _world_call(&"get_drill_cost", [unit_id])
	if raw is Dictionary:
		return raw as Dictionary
	var cost: Dictionary = {}
	if unit_def.has_method("get_cost"):
		var def_cost: Variant = unit_def.call("get_cost")
		if def_cost is Dictionary:
			cost = def_cost as Dictionary
	var drill_cost: Dictionary = {"wood": 0, "stone": 0, "gold": 0}
	for kind: StringName in [&"wood", &"stone", &"gold"]:
		var amount: int = int(cost.get(kind, cost.get(String(kind), 0)))
		drill_cost[kind] = ceili(float(amount) * 0.6)
	return drill_cost


func _drill_time_for(unit_def: Variant, unit_id: StringName) -> float:
	var raw: Variant = _world_call(&"get_drill_time", [unit_id])
	if raw is float or raw is int:
		return float(raw)
	return float(unit_def.get("train_time_seconds")) * 0.7


func _sync_worker_panel(force: bool) -> void:
	var worker: Variant = null
	if _selection != null and not _match_over:
		worker = _first_selected_own_worker()
	if worker == null:
		if force or _worker_panel_signature != "0":
			_worker_panel_signature = "0"
			_hud.show_worker_actions([], [])
		return
	var spec_options: Array[Dictionary] = _collect_specialize_options(worker)
	var drill_options: Array[Dictionary] = _collect_drill_options()
	var parts: Array[String] = ["w%d" % int(worker.get("entity_id"))]
	parts.append("spec:%s" % String(_worker_specialization(worker)))
	for option: Dictionary in spec_options:
		parts.append("s:%s" % str(option.get("spec_id", &"")))
	for option: Dictionary in drill_options:
		parts.append("d:%d:%s" % [int(option.get("building_entity_id", 0)), str(option.get("unit_id", &""))])
	var signature: String = "|".join(parts)
	if force or signature != _worker_panel_signature:
		_worker_panel_signature = signature
		_hud.show_worker_actions(spec_options, drill_options)


func _worker_rates_text(entity: Variant) -> String:
	var definition: Variant = _entity_definition(entity)
	var base_gather: float = 0.8
	var base_build: float = 1.0
	if definition != null:
		base_gather = float(definition.get("gather_rate"))
		base_build = float(definition.get("build_power"))
	var rates: Array[float] = []
	for kind: StringName in [&"wood", &"stone", &"gold"]:
		var rate: float = base_gather
		if entity.has_method("get_effective_gather_rate"):
			rate = float(entity.call("get_effective_gather_rate", kind))
		rates.append(rate)
	var build_power: float = base_build
	if entity.has_method("get_effective_build_power"):
		build_power = float(entity.call("get_effective_build_power"))
	return SkirmishHudFormat.format_effective_rates(rates[0], rates[1], rates[2], build_power)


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
	var options: Dictionary = {"heroes_enabled": true, "territory_enabled": false}
	if _world == null or not is_instance_valid(_world):
		return options
	if _world.has_method("is_heroes_enabled"):
		options["heroes_enabled"] = bool(_world.call("is_heroes_enabled"))
	elif _match_options.has("heroes_enabled"):
		options["heroes_enabled"] = bool(_match_options.get("heroes_enabled", true))
	if _world.has_method("is_territory_enabled"):
		options["territory_enabled"] = bool(_world.call("is_territory_enabled"))
	return options


func _is_military_tutorial_unit(unit: Variant) -> bool:
	if not _entity_alive(unit):
		return false
	var object: Object = unit as Object
	if object.has_method("is_worker") and bool(object.call("is_worker")):
		return false
	if _world != null and is_instance_valid(_world) and _world.has_method("is_hero_unit"):
		var hero_raw: Variant = _world.call("is_hero_unit", unit)
		if hero_raw is bool and bool(hero_raw):
			return false
	var kind_raw: Variant = object.call("get_entity_kind") if object.has_method("get_entity_kind") else &""
	return StringName(str(kind_raw)) == &"unit"


func _entity_alive(entity: Variant) -> bool:
	if entity == null or not (entity is Object) or not is_instance_valid(entity as Object):
		return false
	var object: Object = entity as Object
	if object.has_method("is_alive"):
		return bool(object.call("is_alive"))
	return true


func _is_local_tutorial_worker(entity: Variant) -> bool:
	if _entity_owner_player_id(entity) != LOCAL_PLAYER_ID or not _entity_alive(entity):
		return false
	var object: Object = entity as Object
	if not object.has_method("is_worker") or not bool(object.call("is_worker")):
		return false
	var kind_raw: Variant = object.call("get_entity_kind") if object.has_method("get_entity_kind") else &"unit"
	return StringName(str(kind_raw)) == &"unit"


func _local_match_won() -> bool:
	if _world != null and is_instance_valid(_world):
		var raw: Variant = _world_call(&"get_match_result", [])
		if raw is Dictionary:
			var result: Dictionary = raw as Dictionary
			if int(result.get("winner_player_id", 0)) == LOCAL_PLAYER_ID:
				return true
			var winner_team: int = int(result.get("winner_team_id", 0))
			if winner_team > 0 and winner_team == _local_team_id():
				return true
			return false
	return _match_over and _winner_player_id == LOCAL_PLAYER_ID


func _tutorial_snapshot() -> Dictionary:
	var snapshot: Dictionary = {
		"selected_worker_count": 0,
		"wood_gathered": 0,
		"wood_carried": 0,
		"completed_buildings": [] as Array[String],
		"current_age_id": "age.outpost",
		"food": int(_resources.get("food", 0)),
		"barracks_tier": 0,
		"military_trained": _tutorial_military_trained,
		"hero_skill_used": _tutorial_hero_skill_used,
		"hero_mounted": false,
		"sites_owned": 0,
		"site_capture_progress": 0.0,
		"match_won": false,
	}
	if _world == null or not is_instance_valid(_world):
		return snapshot
	if _selection != null:
		for entity: Variant in _selection.get_selected():
			if _is_local_tutorial_worker(entity):
				snapshot["selected_worker_count"] = int(snapshot["selected_worker_count"]) + 1
	var carried_wood: int = 0
	var units_raw: Variant = _world_call(&"get_units", [LOCAL_PLAYER_ID])
	if units_raw is Array:
		for unit: Variant in units_raw as Array:
			if not _entity_alive(unit):
				continue
			var unit_object: Object = unit as Object
			if not unit_object.has_method("is_worker") or not bool(unit_object.call("is_worker")):
				continue
			if not unit_object.has_method("get_carried_kind") or not unit_object.has_method("get_carried_amount"):
				continue
			if StringName(str(unit_object.call("get_carried_kind"))) == &"wood":
				carried_wood += maxi(int(unit_object.call("get_carried_amount")), 0)
	snapshot["wood_carried"] = carried_wood
	var gathered_raw: Variant = _world_call(&"get_match_resources_gathered", [LOCAL_PLAYER_ID])
	if gathered_raw is Dictionary:
		var gathered: Dictionary = gathered_raw as Dictionary
		snapshot["wood_gathered"] = maxi(int(gathered.get("wood", 0)), 0)
	var completed_buildings: Array[String] = []
	var barracks_tier: int = 0
	var buildings_raw: Variant = _world_call(&"get_buildings", [LOCAL_PLAYER_ID])
	if buildings_raw is Array:
		for building: Variant in buildings_raw as Array:
			if building == null or not (building is Object) or not is_instance_valid(building as Object):
				continue
			var building_object: Object = building as Object
			if not building_object.has_method("is_alive") or not building_object.has_method("is_constructed"):
				continue
			if not bool(building_object.call("is_alive")) or not bool(building_object.call("is_constructed")):
				continue
			var definition: Variant = building_object.get("definition")
			if definition == null or not (definition is Object) or not is_instance_valid(definition as Object):
				continue
			var building_id: String = str((definition as Object).get("building_id"))
			if not completed_buildings.has(building_id):
				completed_buildings.append(building_id)
			if building_id.begins_with("building.barracks"):
				var tier_raw: Variant = (definition as Object).get("tier_level")
				if tier_raw is int or tier_raw is float:
					barracks_tier = maxi(barracks_tier, int(tier_raw))
	snapshot["completed_buildings"] = completed_buildings
	snapshot["barracks_tier"] = barracks_tier
	var age_raw: Variant = _world_call(&"get_current_age", [LOCAL_PLAYER_ID])
	if age_raw != null:
		snapshot["current_age_id"] = str(age_raw)
	else:
		var age_definition: Variant = _world_call(&"get_current_age_definition", [LOCAL_PLAYER_ID])
		if age_definition != null and age_definition is Object and is_instance_valid(age_definition as Object):
			snapshot["current_age_id"] = str((age_definition as Object).get("age_id"))
	var mounted_raw: Variant = _world_call(&"is_hero_mounted", [LOCAL_PLAYER_ID])
	snapshot["hero_mounted"] = mounted_raw is bool and bool(mounted_raw)
	var local_team: int = _local_team_id()
	var sites_owned: int = 0
	var site_progress: float = 0.0
	var sites_raw: Variant = _world_call(&"get_capture_sites", [])
	if sites_raw is Array:
		for raw_site: Variant in sites_raw as Array:
			if not (raw_site is Dictionary):
				continue
			var site: Dictionary = raw_site as Dictionary
			if local_team > 0 and int(site.get("owner_team", 0)) == local_team:
				sites_owned += 1
				continue
			if local_team > 0 and int(site.get("capturing_team", 0)) == local_team:
				var raw_progress: Variant = site.get("progress", 0.0)
				if raw_progress is float or raw_progress is int:
					site_progress = maxf(site_progress, clampf(float(raw_progress), 0.0, 1.0))
	snapshot["sites_owned"] = sites_owned
	snapshot["site_capture_progress"] = site_progress if sites_owned == 0 else 1.0
	snapshot["match_won"] = _local_match_won()
	return snapshot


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
	var total: int = _tutorial_model.get_step_count()
	var completed: bool = _tutorial_model.is_completed()
	var view: Dictionary = {"mode": _tutorial_mode, "completed": completed, "chip_text": "Tutorial"}
	if completed:
		view["mode"] = &"completed"
		view["kicker"] = "GUIDED TUTORIAL  ·  COMPLETE"
		view["title"] = "Tutorial complete!"
		view["instruction"] = "You finished every guided step. Well fought!"
		view["hint"] = "Press %s for the full Help Codex at any time." % HelpContentBuilder.get_action_keys_text(&"toggle_help", "F1")
		view["progress_visible"] = true
		view["progress_caption"] = "STEPS COMPLETE"
		view["progress_ratio"] = 1.0
		view["progress_text"] = "%d / %d steps" % [total, total]
		view["chip_text"] = "Tutorial done"
		return view
	var step_view: Dictionary = _tutorial_model.get_step_view(snapshot)
	var safe_total: int = maxi(total, 1)
	var number: int = int(step_view.get("number", _tutorial_model.get_completed_count() + 1))
	view["chip_text"] = "Tutorial %d / %d" % [mini(number, safe_total), safe_total]
	if _tutorial_mode == &"launcher":
		view["chip_text"] = "Tutorial"
		return view
	if _tutorial_mode == &"collapsed":
		return view
	if step_view.is_empty():
		view["mode"] = &"inactive"
		return view
	var progress: Dictionary = step_view.get("progress", {}) as Dictionary
	view["kicker"] = "GUIDED TUTORIAL  ·  %d / %d" % [number, safe_total]
	view["title"] = str(step_view.get("title", ""))
	view["instruction"] = str(step_view.get("instruction", ""))
	view["hint"] = str(step_view.get("hint", ""))
	view["progress_visible"] = bool(progress.get("visible", false))
	var progress_label: String = str(step_view.get("progress_label", ""))
	view["progress_caption"] = progress_label if not progress_label.is_empty() else "STEP PROGRESS"
	view["progress_ratio"] = float(progress.get("ratio", 0.0))
	view["progress_text"] = str(progress.get("text", ""))
	return view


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
