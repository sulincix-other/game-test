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
const SCENE_SETUP: GDScript = preload("res://scripts/presentation/skirmish/match2_scene_setup.gd")
const PRESENTATION_BINDINGS: GDScript = preload("res://scripts/presentation/skirmish/match2_presentation_bindings.gd")
const MENU_FLOW: GDScript = preload("res://scripts/presentation/skirmish/match2_menu_flow.gd")
const TUTORIAL: GDScript = preload("res://scripts/presentation/skirmish/match2_tutorial.gd")
const WORLD_SIGNALS: GDScript = preload("res://scripts/presentation/skirmish/match2_world_signals.gd")
const UI_INTENTS: GDScript = preload("res://scripts/presentation/skirmish/match2_ui_intents.gd")
const HUD_SYNC: GDScript = preload("res://scripts/presentation/skirmish/match2_hud_sync.gd")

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
var _scene_setup: SCENE_SETUP = SCENE_SETUP.new()
var _presentation_bindings: PRESENTATION_BINDINGS = PRESENTATION_BINDINGS.new()
var _menu_flow: MENU_FLOW = MENU_FLOW.new()
var _tutorial: TUTORIAL = TUTORIAL.new()
var _world_signals: WORLD_SIGNALS = WORLD_SIGNALS.new()
var _ui_intents: UI_INTENTS = UI_INTENTS.new()
var _hud_sync: HUD_SYNC = HUD_SYNC.new()


var _needs_generated_map: bool = false
var _generated_map_seed: int = 0
var _generated_map_size_id: StringName = &"duel"
var _generated_map_type_id: StringName = &"mainland"


func _enter_tree() -> void:
	_scene_setup.setup(self)
	_presentation_bindings.setup(self)
	_menu_flow.setup(self)
	_tutorial.setup(self)
	_world_signals.setup(self)
	_ui_intents.setup(self)
	_hud_sync.setup(self)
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
	return _scene_setup.stage_init_core()


func _stage_resolve_setup() -> void:
	_scene_setup.resolve_setup()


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
	_menu_flow.unhandled_input(event)


## Clean rematch: clears presentation-side match state (result view, selection,
## stats tracker) before delegating to [method request_restart], which reloads
## the scene with the same MatchSetupState options/seed (or emits
## restart_requested for embedded hosts).
func request_rematch() -> void:
	_menu_flow.request_rematch()


## True only while the authoritative world exposes a resign/forfeit intent.
func can_surrender() -> bool:
	return _menu_flow.can_surrender()


## Forwards a surrender request to the authoritative world. Returns false and
## never fakes a result when the world lacks the API or rejects the request.
func request_surrender() -> bool:
	return _menu_flow.request_surrender()


func _on_surrender_requested() -> void:
	_menu_flow.on_surrender_requested()


func get_match_stats_tracker() -> MatchStatsTracker:
	return _stats_tracker


## Requests a fresh skirmish. Reloads the current scene when this match is the
## current scene; embedded/test instances emit [signal restart_requested].
func request_restart() -> void:
	_menu_flow.request_restart()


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
	_presentation_bindings.configure_map_edge_void()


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
	return _tutorial.collapse()


## Expands the collapsed chip again. Returns false unless collapsed.
func expand_guided_tutorial() -> bool:
	return _tutorial.expand()


## Stops tutorial tracking for this match, records the skip and keeps a small
## "Tutorial" launcher chip that reopens it on demand.
func skip_guided_tutorial() -> bool:
	return _tutorial.skip()


## Reopens the panel from its launcher chip (resuming tracking and clearing the
## persisted skip) or shows the completed card again. Returns true when active.
func open_guided_tutorial() -> bool:
	return _tutorial.open()


## Forces an immediate snapshot/panel refresh (events, tests, diagnostics).
func refresh_guided_tutorial() -> void:
	_tutorial.refresh()


## Plain snapshot fed to the tutorial model (exposed for tests/diagnostics).
func get_guided_tutorial_snapshot() -> Dictionary:
	return _tutorial.snapshot()


func get_tree_fx() -> TreeFellingFxController:
	return _tree_fx


func get_hero_ranged_fx() -> HeroRangedProjectileFx:
	return _hero_ranged_fx


func get_hero_mount_presenter() -> HeroMountPresenter:
	return _hero_mount_presenter


func get_hero_skill_vfx() -> HeroSkillVfx:
	return _hero_skill_vfx


func _exit_tree() -> void:
	_presentation_bindings.detach_on_exit()


# --- Pause menu + shared settings overlay ------------------------------------

func get_pause_menu() -> PauseMenu:
	return _pause_menu


func get_settings_overlay() -> SettingsOverlay:
	return _settings_overlay


func open_pause_menu() -> void:
	_menu_flow.open_pause_menu()


func close_pause_menu() -> void:
	_menu_flow.close_pause_menu()


func open_settings(tab: StringName = &"game") -> void:
	_menu_flow.open_settings(tab)


func is_pause_menu_open() -> bool:
	return _pause_menu != null and _pause_menu.is_open()


func is_settings_open() -> bool:
	return _settings_overlay != null and _settings_overlay.is_open()


func is_menu_paused() -> bool:
	return _menu_paused


## Returns to the main menu: swaps scenes when this match is the active scene,
## otherwise (embedded/tests) only emits [signal main_menu_requested].
func return_to_main_menu() -> void:
	_menu_flow.return_to_main_menu()


func _setup_menus() -> void:
	_menu_flow.setup_menus()


func _on_pause_restart_requested() -> void:
	_menu_flow.on_pause_restart_requested()


func _on_result_rematch_requested() -> void:
	_menu_flow.on_result_rematch_requested()


func _on_settings_closed() -> void:
	_menu_flow.on_settings_closed()


func _on_setting_changed(_key: StringName, _value: Variant) -> void:
	_menu_flow.on_setting_changed(_key, _value)


func _apply_live_settings() -> void:
	_menu_flow.apply_live_settings()


func _set_menu_paused(paused: bool) -> void:
	_menu_flow.set_menu_paused(paused)


func _on_hero_mode_changed(active: bool) -> void:
	_menu_flow.on_hero_mode_changed(active)


## Active world camera for health bar projection: third-person hero camera while
## hero mode is on, otherwise the RTS rig camera.
func _get_active_world_camera() -> Camera3D:
	return _menu_flow.get_active_world_camera()


# --- Wiring internals --------------------------------------------------------

func _resolve_world() -> Node3D:
	return _scene_setup.resolve_world()


## Binds procedural animations to the started world. Called after start_match()
## so every starting unit/building is already registered; the controller also
## listens for later entity_spawned/entity_removed signals. Safe if the world is
## missing or was freed/replaced (refresh re-reads world selectables).
func _configure_animations() -> void:
	_presentation_bindings.configure_animations()


## Binds the presentation-only VFX controller to the started world. Mirrors
## [method _configure_animations]; safe if the world is missing/freed.
func _configure_vfx() -> void:
	_presentation_bindings.configure_vfx()


## Binds the presentation-only tree-felling FX controller (falling ghost, chips,
## stump) to the started world. Reconfigures on world replacement.
func _configure_tree_fx() -> void:
	_presentation_bindings.configure_tree_fx()


## Binds the pooled hero ranged projectile FX to the started world (idempotent
## per world so a HUD refresh never clears in-flight shots).
func _configure_hero_ranged_fx() -> void:
	_presentation_bindings.configure_hero_ranged_fx()


## Binds the mount presenter and pooled hero skill VFX to the live world
## (idempotent per world so a HUD refresh never resets active effects).
func _configure_hero_skills_fx() -> void:
	_presentation_bindings.configure_hero_skills_fx()


## Binds the presentation-only culling controller to the live camera, world and
## map (auto-registers forest zones and scenery MultiMesh ranges) and hands its
## frustum predicate to the animation/VFX hooks. Called after the world starts
## and again on refresh so replaced worlds re-register cleanly.
func _configure_visibility_culling() -> void:
	_presentation_bindings.configure_visibility_culling()


## Binds the presentation-only fog shroud and visibility presenter to the live
## world/map for the local viewer, and subscribes to the world's visibility
## revision signal. Idempotent; safe with fog disabled (nothing overlaid).
func _configure_fog_of_war() -> void:
	_presentation_bindings.configure_fog_of_war()


func _on_world_visibility_updated(player_id: int) -> void:
	_presentation_bindings.on_world_visibility_updated(player_id)


func _setup_providers() -> void:
	_presentation_bindings.setup_providers()


func _configure_minimap() -> void:
	_presentation_bindings.configure_minimap()


func _refresh_minimap() -> void:
	_presentation_bindings.refresh_minimap()


func _connect_world_signals() -> void:
	_scene_setup.connect_world_signals()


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
	_world_signals.on_resources_changed(player_id, wood, stone, gold)


func _on_world_food_changed(player_id: int, food: int) -> void:
	_world_signals.on_food_changed(player_id, food)


func _on_world_population_changed(player_id: int, used: int, cap: int) -> void:
	_world_signals.on_population_changed(player_id, used, cap)


func _on_world_rally_point_changed(_building_entity_id: int, _rally_point: Vector3) -> void:
	_world_signals.on_rally_point_changed(_building_entity_id, _rally_point)


func _on_world_feedback(player_id: int, message: String, is_error: bool) -> void:
	_world_signals.on_world_feedback(player_id, message, is_error)


func _on_feedback(message: String, is_error: bool) -> void:
	_world_signals.on_feedback(message, is_error)


func _log_feedback_message(message: String) -> void:
	_world_signals.log_feedback_message(message)


func _sync_combat_log() -> void:
	_world_signals.sync_combat_log()


func _on_world_entity_spawned(entity: Variant) -> void:
	_world_signals.on_entity_spawned(entity)


func _on_world_entity_removed(entity_id: int) -> void:
	_world_signals.on_entity_removed(entity_id)


func _on_world_site_owner_changed(
	_site_id: StringName, _owner_team: int, _capturing_team: int
) -> void:
	_world_signals.on_site_owner_changed(_site_id, _owner_team, _capturing_team)


func _on_world_site_contested_changed(_site_id: StringName, _contested: bool) -> void:
	_world_signals.on_site_contested_changed(_site_id, _contested)


func _on_world_score_changed(_team_id: int, _score: float) -> void:
	_world_signals.on_score_changed(_team_id, _score)


func _refresh_territory_views() -> void:
	_world_signals.refresh_territory_views()


## Creates (once) and re-syncs the capture-site landmark layer from the world.
func _configure_territory_visuals() -> void:
	_presentation_bindings.configure_territory_visuals()


## Best-effort owner id for world signal payloads; null/freed/missing -> -1.
func _entity_owner_player_id(entity: Variant) -> int:
	return _world_signals.entity_owner_player_id(entity)


## Combat-log entity-owner resolver: resolves entity ids at event time via the
## authoritative world; freed/missing/ownerless entities return -1 (unknown).
func _resolve_entity_owner_player_id(entity_id: int) -> int:
	return _world_signals.resolve_entity_owner_player_id(entity_id)


func _on_world_building_completed(building: Variant) -> void:
	_world_signals.on_building_completed(building)


func _on_world_unit_trained(unit: Variant) -> void:
	_world_signals.on_unit_trained(unit)


func _on_world_unit_converted(unit: Variant, _from_player_id: int, _to_player_id: int, _duration_seconds: float) -> void:
	_world_signals.on_unit_converted(unit, _from_player_id, _to_player_id, _duration_seconds)


func _on_world_unit_conversion_reverted(unit: Variant, _to_player_id: int) -> void:
	_world_signals.on_unit_conversion_reverted(unit, _to_player_id)


## Drops selected units the local player no longer owns and refreshes panels.
## Team-color visuals are re-tinted by SkirmishUnitEntity.set_owner_player_id.
func _handle_unit_owner_changed(_unit: Variant) -> void:
	_world_signals.handle_unit_owner_changed(_unit)


func _on_world_match_ended(winner_player_id: int) -> void:
	_world_signals.on_match_ended(winner_player_id)


## Builds the rich result snapshot from authoritative world result state plus
## tracked presentation stats. Safe against legacy/stub worlds missing getters.
func build_match_result_snapshot() -> Dictionary:
	return _world_signals.build_match_result_snapshot()


func _local_team_id() -> int:
	return _world_signals.local_team_id()


func _player_team_id(player_id: int) -> int:
	return _world_signals.player_team_id(player_id)


# --- UI intent handlers ------------------------------------------------------

func _on_selection_changed() -> void:
	_ui_intents.on_selection_changed()


func _on_build_button_pressed(building_id: StringName) -> void:
	_ui_intents.on_build_button_pressed(building_id)


func _on_placement_mode_changed(active: bool, building_id: StringName) -> void:
	_ui_intents.on_placement_mode_changed(active, building_id)


func _on_wall_line_placed(result: Dictionary) -> void:
	_ui_intents.on_wall_line_placed(result)


func _on_placement_succeeded(building: Variant, building_id: StringName) -> void:
	_ui_intents.on_placement_succeeded(building, building_id)


func _on_train_button_pressed(unit_id: StringName) -> void:
	_ui_intents.on_train_button_pressed(unit_id)


func _on_drill_button_pressed(building_entity_id: int, unit_id: StringName) -> void:
	_ui_intents.on_drill_button_pressed(building_entity_id, unit_id)


func _on_focus_button_pressed() -> void:
	_ui_intents.on_focus_button_pressed()


func _on_hud_toggle_button_pressed() -> void:
	_ui_intents.on_hud_toggle_button_pressed()


func _on_specialize_button_pressed(specialization_id: StringName) -> void:
	_ui_intents.on_specialize_button_pressed(specialization_id)


func _on_age_advance_requested() -> void:
	_ui_intents.on_age_advance_requested()


func _on_research_requested(tech_id: StringName) -> void:
	_ui_intents.on_research_requested(tech_id)


func _on_upgrade_option_requested(building_entity_id: int, target_id: StringName = &"") -> void:
	_ui_intents.on_upgrade_option_requested(building_entity_id, target_id)


## Cancel / refund / repair lifecycle intents: the authoritative world validates
## ownership, state and costs, emits contextual feedback and updates the HUD.
func _on_cancel_construction_requested(building_entity_id: int) -> void:
	_ui_intents.on_cancel_construction_requested(building_entity_id)


func _on_cancel_production_requested(building_entity_id: int, index: int = -1) -> void:
	_ui_intents.on_cancel_production_requested(building_entity_id, index)


func _on_cancel_research_requested(tech_id: StringName) -> void:
	_ui_intents.on_cancel_research_requested(tech_id)


func _on_cancel_upgrade_requested(building_entity_id: int) -> void:
	_ui_intents.on_cancel_upgrade_requested(building_entity_id)


func _on_repair_requested(building_entity_id: int) -> void:
	_ui_intents.on_repair_requested(building_entity_id)


## Town Center Hero tab recall request: the server validates the fallen hero,
## completed Town Center, space and cost and deducts atomically. Success
## feedback arrives through the world `feedback` signal.
func _on_hero_recall_requested() -> void:
	_ui_intents.on_hero_recall_requested()


func _on_world_garrison_alarm_changed(_player_id: int, _host_ids: Array[int], _active: bool) -> void:
	_world_signals.on_garrison_alarm_changed(_player_id, _host_ids, _active)


## Garrison tab tile: forwards selected host ids to the authoritative world.
func _on_garrison_alarm_requested(building_ids: Array[int]) -> void:
	_ui_intents.on_garrison_alarm_requested(building_ids)


## Releases all occupants from the selected garrison building.
func _on_garrison_release_requested(building_entity_id: int) -> void:
	_ui_intents.on_garrison_release_requested(building_entity_id)


## AoE-style transport "Unload All" tile: lands all passengers at the nearest
## safe shore/dock/ford through the authoritative world.
func _on_ship_unload_requested(ship_entity_id: int) -> void:
	_ui_intents.on_ship_unload_requested(ship_entity_id)


## Selection-only aura rings: hidden unless an own completed host is selected.
func _sync_garrison_aura_layer() -> void:
	_ui_intents.sync_garrison_aura_layer()


func get_garrison_aura_layer() -> GarrisonAuraVisualLayer:
	return _garrison_aura_layer


## Selection-only 8 m Field aura rings + counted Field highlights (Farm/Mill).
func get_income_aura_layer() -> IncomeAuraVisualLayer:
	return _income_aura_layer


## Presentation-only world beacons for neutral relic pickups.
func get_relic_visual_layer() -> RelicPickupVisualLayer:
	return _relic_visual_layer


func _sync_income_aura_layer() -> void:
	_ui_intents.sync_income_aura_layer()


func _refresh_relic_visuals() -> void:
	_ui_intents.refresh_relic_visuals()


func _on_world_relic_changed(_player_id: int, _relic_id: StringName, _position: Vector3) -> void:
	_world_signals.on_hero_relic_changed(_player_id, _relic_id, _position)


func _on_world_hero_died(player_id: int, _hero_id: StringName) -> void:
	_world_signals.on_hero_died(player_id, _hero_id)


func _on_world_hero_spawned(player_id: int, _hero: Variant) -> void:
	_world_signals.on_hero_spawned(player_id, _hero)


## Hero tab skill press: the authoritative world validates cooldown, range and
## targets and applies the effect; success feedback arrives via `feedback`.
## Zero target position/direction lets the world aim Hawkeye Volley 8 m ahead
## of the hero.
func _on_hero_skill_requested(ability_id: StringName) -> void:
	_ui_intents.on_hero_skill_requested(ability_id)


func _on_world_hero_skill_used(payload: Dictionary) -> void:
	_world_signals.on_hero_skill_used(payload)


func _on_world_hero_mount_changed(player_id: int, _mounted: bool) -> void:
	_world_signals.on_hero_mount_changed(player_id, _mounted)


## Legacy entry point (one-argument upgrade requests always pick the primary
## option). Kept so existing callers and tests keep working.
func _on_upgrade_requested(building_entity_id: int) -> void:
	_ui_intents.on_upgrade_requested(building_entity_id)


## True when the world accepts the optional target_id third argument (the
## multi-option contract exposes get_upgrade_options alongside it).
func _world_accepts_upgrade_target() -> bool:
	return _ui_intents.world_accepts_upgrade_target()


func _on_combat_log_toggled(_open: bool) -> void:
	_ui_intents.on_combat_log_toggled(_open)


func _on_research_panel_toggled(_open: bool) -> void:
	_ui_intents.on_research_panel_toggled(_open)


func _on_world_worker_specialized(_worker: Variant, _specialization_id: StringName) -> void:
	_world_signals.on_worker_specialized(_worker, _specialization_id)


func _on_world_research_started(player_id: int, _tech_id: StringName) -> void:
	_world_signals.on_research_started(player_id, _tech_id)


func _on_world_research_completed(player_id: int, _tech_id: StringName) -> void:
	_world_signals.on_research_completed(player_id, _tech_id)


func _on_world_age_advance_started(player_id: int, _target_age_id: StringName) -> void:
	_world_signals.on_age_advance_started(player_id, _target_age_id)


func _on_world_age_advanced(player_id: int, _previous_age_id: StringName, _new_age_id: StringName) -> void:
	_world_signals.on_age_advanced(player_id, _previous_age_id, _new_age_id)


func _on_world_building_upgraded(building: Variant, _previous_id: StringName, _new_id: StringName) -> void:
	_world_signals.on_building_upgraded(building, _previous_id, _new_id)


# --- HUD state projection ----------------------------------------------------

func _sync_initial_state() -> void:
	_hud_sync.sync_initial_state()


func _refresh_hud(force_train_panel: bool) -> void:
	_hud_sync.refresh_hud(force_train_panel)


# --- RTS command layer wiring (HUD intents + under-attack alerts) -----------

func _selected_own_unit_ids() -> Array[int]:
	return _hud_sync.selected_own_unit_ids()


## Pushes the first non-empty pending order queue among the selected own units
## to the HUD strip and highlights the current group formation.
func _refresh_order_queue_strip() -> void:
	_hud_sync.refresh_order_queue_strip()


func _on_hud_order_mode_requested(mode: StringName) -> void:
	_ui_intents.on_hud_order_mode_requested(mode)


func _on_hud_formation_selected(formation: StringName) -> void:
	_ui_intents.on_hud_formation_selected(formation)


func _on_hud_stance_selected(stance: StringName) -> void:
	_ui_intents.on_hud_stance_selected(stance)


func _on_hud_order_stop_requested() -> void:
	_ui_intents.on_hud_order_stop_requested()


func _on_hud_queue_cancel_index_requested(index: int) -> void:
	_ui_intents.on_hud_queue_cancel_index_requested(index)


func _on_hud_queue_cancel_last_requested() -> void:
	_ui_intents.on_hud_queue_cancel_last_requested()


func _on_hud_queue_clear_requested() -> void:
	_ui_intents.on_hud_queue_clear_requested()


func _cancel_or_clear_queue(clear_all: bool, index: int) -> void:
	_ui_intents.cancel_or_clear_queue(clear_all, index)


func _on_world_under_attack_alert(
	player_id: int, entity_id: int, position: Vector3, severity: StringName
) -> void:
	_world_signals.on_under_attack_alert(player_id, entity_id, position, severity)


func _refresh_rally_marker() -> void:
	_hud_sync.refresh_rally_marker()


func _sync_progression(force: bool = false) -> void:
	_hud_sync.sync_progression(force)


func _read_world_state() -> void:
	_hud_sync.read_world_state()


func _refresh_selection_card() -> void:
	_hud_sync.refresh_selection_card()


## Own-unit morale transitions surface as feedback toasts (rout/recovery only).
func _on_world_unit_morale_changed(payload: Dictionary) -> void:
	_world_signals.on_unit_morale_changed(payload)


func _sync_train_panel(force: bool) -> void:
	_hud_sync.sync_train_panel(force)


func _update_build_hint() -> void:
	_hud_sync.update_build_hint()


func _unit_display_name(unit_id: StringName) -> String:
	return _hud_sync.unit_display_name(unit_id)


func _building_display_name(building_id: StringName) -> String:
	return _hud_sync.building_display_name(building_id)


# --- Worker specialize + drill projection ------------------------------------

func _first_selected_own_worker() -> Variant:
	return _hud_sync.first_selected_own_worker()


func _worker_specialization(worker: Variant) -> StringName:
	return _hud_sync.worker_specialization(worker)


func _specialization_display_name(spec_id: StringName) -> String:
	return _hud_sync.specialization_display_name(spec_id)


func _worker_specialization_tradeoff_text(entity: Variant) -> String:
	return _hud_sync.worker_specialization_tradeoff_text(entity)


func _sync_worker_panel(force: bool) -> void:
	_hud_sync.sync_worker_panel(force)


func _worker_rates_text(entity: Variant) -> String:
	return _hud_sync.worker_rates_text(entity)


# --- Guided tutorial adapter (local Skirmish only) ----------------------------

func _setup_guided_tutorial() -> void:
	_tutorial.setup_guided_tutorial()


func _tutorial_options() -> Dictionary:
	return _tutorial.tutorial_options()


func _is_military_tutorial_unit(unit: Variant) -> bool:
	return _tutorial.is_military_tutorial_unit(unit)


func _entity_alive(entity: Variant) -> bool:
	return _tutorial.entity_alive(entity)


func _is_local_tutorial_worker(entity: Variant) -> bool:
	return _tutorial.is_local_tutorial_worker(entity)


func _local_match_won() -> bool:
	return _tutorial.local_match_won()


func _tutorial_snapshot() -> Dictionary:
	return _tutorial.tutorial_snapshot()


func _refresh_guided_tutorial(force: bool) -> void:
	_tutorial.refresh_guided_tutorial(force)


func _tutorial_view(snapshot: Dictionary) -> Dictionary:
	return _tutorial.tutorial_view(snapshot)


func _apply_tutorial_panel_view() -> void:
	_tutorial.apply_tutorial_panel_view()


func _apply_tutorial_view(view: Dictionary) -> void:
	_tutorial.apply_tutorial_view(view)


func _tutorial_should_show() -> bool:
	return _tutorial.tutorial_should_show()


func _sync_tutorial_visibility() -> void:
	_tutorial.sync_tutorial_visibility()


func _advance_tutorial_timer(delta: float) -> void:
	_tutorial.advance_timer(delta)


func _on_guided_tutorial_completed() -> void:
	_tutorial.on_guided_tutorial_completed()


func _dismiss_completed_tutorial() -> void:
	_tutorial.dismiss_completed_tutorial()


func _on_tutorial_hide_requested() -> void:
	_tutorial.on_tutorial_hide_requested()


func _on_tutorial_skip_requested() -> void:
	_tutorial.on_tutorial_skip_requested()


func _on_tutorial_chip_requested() -> void:
	_tutorial.on_tutorial_chip_requested()


func _on_hud_overlay_state_changed(_flag: bool) -> void:
	_tutorial.on_hud_overlay_state_changed(_flag)
