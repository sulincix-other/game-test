extends RefCounted
## Scene lifecycle, staged bootstrap and per-frame presentation tick for [SkirmishMatch].
## Delegates all authoritative setup to SkirmishWorld/scene nodes in the exact
## legacy order; presentation-only glue, no gameplay rules live here.

const PREWARMER: GDScript = preload("res://scripts/presentation/performance/content_template_prewarmer.gd")
const BUILDING_HYDRATION: GDScript = preload("res://scripts/presentation/buildings/building_visual_hydration.gd")

var _match: Node3D = null
var _prewarmer: PREWARMER = PREWARMER.new()


func enter_tree(match_node: Node3D) -> void:
	_match = match_node
	_match._scene_setup.setup(_match)
	_match._presentation_bindings.setup(_match)
	_match._menu_flow.setup(_match)
	_match._tutorial.setup(_match)
	_match._world_signals.setup(_match)
	_match._ui_intents.setup(_match)
	_match._hud_sync.setup(_match)
	_match._presentation_proxies.setup(_match)
	# When the match plan replaces the authored TestValley layout, skip the
	# throwaway authored build in TestValleyMap._ready; the staged loader
	# rebuilds once directly from the generated definition.
	var map_node: TestValleyMap = _match.get_node_or_null(^"TestValley") as TestValleyMap
	if map_node == null:
		return
	var pending_setup: bool = (
		LocalSkirmishState.has_pending() or MatchSetupState.has_pending or MatchSetupState.has_resolution()
	)
	if (
		pending_setup
		or MatchSetupState.get_map_size_id() != &"duel"
		or MatchSetupState.get_map_type_id() != MapArchetypeRegistry.DEFAULT_ID
	):
		map_node.defer_initial_build = true


func bootstrap_sync() -> void:
	if not bool(_match._stage_init_core()):
		return
	_match._stage_resolve_setup()
	_match._stage_build_map_sync()
	_match._stage_hud_and_world()
	_prewarmer.prewarm_all_sync()
	_match._stage_presentation_ready()
	LoadingScreen.finish_loading()


func bootstrap_staged() -> void:
	if not bool(_match._stage_init_core()):
		LoadingScreen.finish_loading()
		return
	LoadingScreen.set_stage("Reading the war council's orders…", 0.08)
	await _match.get_tree().process_frame
	_match._stage_resolve_setup()
	LoadingScreen.set_stage("Shaping the land…", 0.16)
	await _match.get_tree().process_frame
	await stage_build_map_staged()
	LoadingScreen.set_stage("Mustering armies…", 0.72)
	await _match.get_tree().process_frame
	await stage_hud_and_world_staged()
	await stage_presentation_group("Summoning the chroniclers…", 0.78, [Callable(_match, "_setup_providers")])
	await stage_presentation_group("Waking the world…", 0.80, [Callable(_match, "_configure_animations")])
	await stage_presentation_group("Kindling battlefield effects…", 0.82, [Callable(_match, "_configure_vfx")])
	await stage_presentation_group(
		"Binding timber and steel…", 0.84,
		[
			Callable(_match, "_configure_tree_fx"), Callable(_match, "_configure_hero_ranged_fx"),
			Callable(_match, "_configure_hero_skills_fx"),
		]
	)
	await stage_presentation_group("Charting lines of sight…", 0.86, [Callable(_match, "_configure_visibility_culling")])
	await stage_presentation_group("Raising the fog of war…", 0.90, [Callable(_match, "_configure_fog_of_war")])
	await stage_presentation_group("Lighting the beacons…", 0.94, [Callable(_match, "_configure_minimap")])
	await stage_content_prewarm()
	await stage_presentation_group("Finalising the field…", 0.97, [Callable(_match, "_sync_initial_state"), Callable(_match, "_navigation_force_update")])
	LoadingScreen.finish_loading()


func stage_content_prewarm() -> void:
	LoadingScreen.set_stage("Tempering steel and banners…", 0.945)
	await _match.get_tree().process_frame
	while not _prewarmer.prewarm_slice(12000):
		if not is_instance_valid(_match) or not _match.is_inside_tree():
			return
		LoadingScreen.set_stage(
			"Tempering steel and banners…", lerpf(0.945, 0.965, _prewarmer.get_progress())
		)
		await _match.get_tree().process_frame


func stage_presentation_group(label: String, progress: float, steps: Array[Callable]) -> void:
	LoadingScreen.set_stage(label, progress)
	await _match.get_tree().process_frame
	for step: Callable in steps:
		if step.is_valid():
			step.call()


func _active_player_count_for_map() -> int:
	var roster: MatchRoster = _match._match_roster as MatchRoster
	if roster != null:
		return maxi(roster.get_player_count(), MatchRoster.MIN_PLAYERS)
	return maxi(int(_match._active_player_count), MatchRoster.MIN_PLAYERS)


func _map_size_id_for_generation() -> StringName:
	var roster: MatchRoster = _match._match_roster as MatchRoster
	if roster != null:
		return roster.size_id
	return MapSizePreset.normalize(StringName(String(_match._generated_map_size_id)))


func stage_build_map_sync() -> void:
	if not bool(_match._needs_generated_map):
		return
	var map: TestValleyMap = _match._map as TestValleyMap
	var camera_rig: RtsCameraController = _match._camera_rig as RtsCameraController
	var match_definition: MapDefinition = MapGenerator.generate_for_match(
		int(_match._generated_map_seed),
		_map_size_id_for_generation(),
		_active_player_count_for_map(),
		map.definition,
		StringName(_match._generated_map_type_id)
	)
	map.rebuild_for_definition(match_definition)
	camera_rig.configure_bounds(map.get_playable_bounds())
	camera_rig.set_focus_immediate(map.get_spawn_position())


func stage_build_map_staged() -> void:
	if not bool(_match._needs_generated_map):
		return
	var map: TestValleyMap = _match._map as TestValleyMap
	var camera_rig: RtsCameraController = _match._camera_rig as RtsCameraController
	var seed_value: int = int(_match._generated_map_seed)
	var size_id: StringName = _map_size_id_for_generation()
	var player_count: int = _active_player_count_for_map()
	var base_definition: MapDefinition = map.definition
	var map_type_id: StringName = StringName(_match._generated_map_type_id)
	LoadingScreen.set_stage("Shaping the land…", 0.18)
	# Pure deterministic map generation runs off the main thread so the loading
	# overlay keeps animating instead of freezing for seconds on heavy 4p maps.
	var job: AsyncJob = AsyncJob.new()
	var started: bool = job.start(
		func() -> Variant:
			return MapGenerator.generate_for_match(
				seed_value, size_id, player_count, base_definition, map_type_id
			),
		"match_map_generation"
	)
	var match_definition: MapDefinition = null
	if started:
		while not job.poll():
			if not is_instance_valid(_match) or not _match.is_inside_tree():
				job.cancel()
				return
			await _match.get_tree().process_frame
		match_definition = job.get_result() as MapDefinition
	if match_definition == null:
		# Thread failure/fallback keeps match startup reliable and deterministic.
		match_definition = MapGenerator.generate_for_match(
			seed_value, size_id, player_count, base_definition, map_type_id
		)
	await map.rebuild_for_definition_stepped(match_definition, Callable(_match, "_on_map_build_progress"))
	camera_rig.configure_bounds(map.get_playable_bounds())
	camera_rig.set_focus_immediate(map.get_spawn_position())


func on_map_build_progress(fraction: float, label: String) -> void:
	LoadingScreen.set_stage(label, lerpf(0.22, 0.68, clampf(fraction, 0.0, 1.0)))


func _prepare_hud_and_world() -> Node3D:
	var hud: SkirmishHud = _match._hud as SkirmishHud
	hud.set_map_name(_hud_map_name())
	hud.set_ai_only_view(not bool(_match.has_local_human_viewer()))
	var world: Node3D = _match._world as Node3D
	hud.configure(world)
	hud.set_controls_visible(bool(GameSettings.get_value(&"show_controls_in_match")))
	hud.set_hud_visible(bool(GameSettings.get_value(&"start_hud_visible")))
	_match._setup_menus()
	_match._backend_ready = world != null and world.has_method("configure") and world.has_method("start_match")
	if bool(_match._backend_ready):
		_match._connect_world_signals()
		if world.has_method("set_match_options"):
			# Hero mode stays on; configure() below merges _match_options on top.
			world.call("set_match_options", {"heroes_enabled": true})
		world.call(
			"configure",
			_match._map,
			_match._nations_by_player.duplicate(true),
			_match._match_options,
			_match._match_roster,
			_match._ai_profile_id
		)
	else:
		push_warning("SkirmishMatch: SkirmishWorld backend is unavailable; running in presentation-only mode.")
		hud.show_feedback("Skirmish backend is unavailable.", true)
	return world


func _finish_hud_and_world_setup() -> void:
	if bool(_match._spectator_mode):
		_match._apply_spectator_mode()
		_match._tutorial_mode = &"inactive"
	else:
		_match._setup_guided_tutorial()
	# Attached after map generation/rebuild and world configure so the void
	# always matches the active playable bounds for any map size/seed.
	_match._configure_map_edge_void()


func stage_hud_and_world() -> void:
	var world: Node3D = _prepare_hud_and_world()
	if bool(_match._backend_ready):
		world.call("start_match")
	_finish_hud_and_world_setup()


func stage_hud_and_world_staged() -> void:
	var world: Node3D = _prepare_hud_and_world()
	if bool(_match._backend_ready):
		LoadingScreen.set_stage("Raising resource nodes…", 0.72)
		await _match.get_tree().process_frame
		var skirmish_world: SkirmishWorld = world as SkirmishWorld
		if skirmish_world != null:
			await skirmish_world.start_match_staged(Callable(self, "_on_world_start_progress"))
		else:
			world.call("start_match")
		if not is_instance_valid(_match) or not _match.is_inside_tree():
			return
	_finish_hud_and_world_setup()


func _on_world_start_progress(fraction: float) -> void:
	LoadingScreen.set_stage("Raising resource nodes…", lerpf(0.72, 0.78, clampf(fraction, 0.0, 1.0)))


func _hud_map_name() -> String:
	var title: String = str(_match._map_title_with_seed())
	if bool(_match._spectator_mode):
		return "%s | AI vs AI — Spectating" % title
	var roster: MatchRoster = _match._match_roster as MatchRoster
	if roster != null and roster.get_player_count() > 2:
		return "%s | %d Players | Local Skirmish" % [title, roster.get_player_count()]
	return "%s | %s vs %s | Skirmish" % [
		title,
		str(_match._nation_display_name(StringName(_match._player_nation_id))),
		str(_match._nation_display_name(StringName(_match._enemy_nation_id))),
	]


func stage_presentation_ready() -> void:
	_match._setup_providers()
	_match._configure_animations()
	_match._configure_vfx()
	_match._configure_tree_fx()
	_match._configure_hero_ranged_fx()
	_match._configure_hero_skills_fx()
	_match._configure_visibility_culling()
	_match._configure_fog_of_war()
	_match._configure_minimap()
	_match._sync_initial_state()
	_match._navigation_force_update()


func refresh_hud() -> void:
	_match._configure_vfx()
	_match._configure_tree_fx()
	_match._configure_hero_ranged_fx()
	_match._configure_hero_skills_fx()
	_match._configure_visibility_culling()
	_match._configure_fog_of_war()
	_match._sync_initial_state()


func process(delta: float) -> void:
	if not bool(_match._backend_ready) or bool(_match._menu_paused):
		return
	BUILDING_HYDRATION.process_budget(1200, 1)
	var human_view: bool = true
	if _match.has_method("has_local_human_viewer"):
		human_view = bool(_match.call("has_local_human_viewer"))
	if human_view:
		_match._tutorial_refresh_accumulator = float(_match._tutorial_refresh_accumulator) + maxf(delta, 0.0)
		_match._advance_tutorial_timer(delta)
		var threat_provider: MinimapThreatProvider = _match._threat_provider as MinimapThreatProvider
		if threat_provider != null:
			threat_provider.advance(delta)
		var combat_log_provider: CombatLogProvider = _match._combat_log_provider as CombatLogProvider
		if combat_log_provider != null:
			combat_log_provider.advance(delta)
	var territory: TerritorySiteVisualLayer = _match._territory_visuals as TerritorySiteVisualLayer
	if territory != null and is_instance_valid(territory):
		territory.advance(delta)
	_match._territory_sync_accumulator = float(_match._territory_sync_accumulator) + maxf(delta, 0.0)
	if human_view:
		_match._carry_refresh_accumulator = float(_match._carry_refresh_accumulator) + delta
		if float(_match._carry_refresh_accumulator) >= 0.25:
			_match._carry_refresh_accumulator = fmod(float(_match._carry_refresh_accumulator), 0.25)
			if _match._carry_indicators != null:
				_match._carry_indicators.refresh()
	_match._refresh_accumulator = float(_match._refresh_accumulator) + delta
	var refresh_interval: float = float(_match.HUD_REFRESH_INTERVAL)
	if float(_match._refresh_accumulator) < refresh_interval:
		return
	_match._refresh_accumulator = fmod(float(_match._refresh_accumulator), refresh_interval)
	if _match._selection != null:
		_match._selection.prune_invalid()
	var cursor_controller: SkirmishCursorController = _match._cursor_controller as SkirmishCursorController
	if cursor_controller != null and not cursor_controller.is_processing():
		cursor_controller.update_now()
	var sync_interval: float = float(_match.TERRITORY_VISUAL_SYNC_INTERVAL)
	if (
		territory != null and is_instance_valid(territory) and _match._world != null
		and float(_match._territory_sync_accumulator) >= sync_interval
	):
		_match._territory_sync_accumulator = fmod(float(_match._territory_sync_accumulator), sync_interval)
		territory.sync_from_world(_match._world as Node3D)
	if not human_view:
		return
	# Event-driven HUD: only selected-entity dynamic panels tick at 10 Hz.
	# Idle/no-selection HUD does no polling; world signals/UI intents refresh on
	# demand, progression only while dirty/advancing, minimap keeps its own cadence.
	if _match._selection != null and _match._selection.get_count() > 0:
		_match._hud_sync.refresh_selected_entity()
	var tutorial_mode: StringName = StringName(_match._tutorial_mode)
	if tutorial_mode != &"inactive" and tutorial_mode != &"launcher" and tutorial_mode != &"completed":
		_match._refresh_guided_tutorial(false)
	_match._hud_sync.refresh_progression_if_due()


func navigation_force_update() -> void:
	if not _match.is_inside_tree():
		return
	var world_3d: World3D = _match.get_world_3d()
	if world_3d != null:
		NavigationServer3D.map_force_update(world_3d.navigation_map)
