extends RefCounted
## Pause/settings/menu glue and input cancel flow for [SkirmishMatch].
## Handles rematch/surrender/restart/menu transitions, pauses presentation and
## world processing while overlay menus are open, and translates menu/input
## intents without changing authoritative match state.

var _match: Node3D = null


func setup(match_node: Node3D) -> void:
	_match = match_node


func unhandled_input(event: InputEvent) -> void:
	if TextFocusGuard.has_text_focus(_match):
		return
	var hero_controller: HeroThirdPersonController = _match._hero_controller as HeroThirdPersonController
	if hero_controller != null and hero_controller.is_hero_mode_active():
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_action"):
			hero_controller.exit_hero_mode(&"cancel")
			_match.get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_hud"):
		_match.get_viewport().set_input_as_handled()
		_match.toggle_hud()
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_action"):
		var build_placer: SkirmishBuildPlacer = _match._build_placer as SkirmishBuildPlacer
		if build_placer != null and build_placer.is_active():
			# Existing placement-cancel path stays in SkirmishInputController.
			return
		_match.get_viewport().set_input_as_handled()
		var settings_overlay: SettingsOverlay = _match._settings_overlay as SettingsOverlay
		var pause_menu: PauseMenu = _match._pause_menu as PauseMenu
		var hud: SkirmishHud = _match._hud as SkirmishHud
		if settings_overlay != null and settings_overlay.is_open():
			settings_overlay.close()
		elif pause_menu != null and pause_menu.is_surrender_confirm_open():
			pause_menu.close_surrender_confirm()
		elif pause_menu != null and pause_menu.is_open():
			_match.close_pause_menu()
		elif hud != null and hud.close_secondary_panel():
			pass
		else:
			_match.open_pause_menu()
		return
	if not bool(_match._match_over):
		if event.is_action_pressed("focus_selection"):
			var input_controller: SkirmishInputController = _match._input_controller as SkirmishInputController
			if input_controller == null or input_controller.are_commands_enabled():
				if bool(_match.focus_on_selection()):
					_match.get_viewport().set_input_as_handled()
		return
	var is_restart: bool = event.is_action_pressed("restart_match")
	if not is_restart and event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		is_restart = key_event.pressed and not key_event.echo and (
			key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER
		)
	if is_restart:
		_match.get_viewport().set_input_as_handled()
		_match.request_rematch()


## Clean rematch: clears presentation-side match state (result view, selection,
## stats tracker) before delegating to [method request_restart], which reloads
## the scene with the same MatchSetupState options/seed (or emits
## restart_requested for embedded hosts).
func request_rematch() -> void:
	if _match._stats_tracker != null:
		_match._stats_tracker.reset()
	if _match._hud != null:
		_match._hud.hide_result()
	if _match._selection != null:
		_match._selection.clear()
	if _match._hud != null:
		_match._hud.refresh_territory_hud()
	_match._refresh_minimap()
	request_restart()


## True only while the authoritative world exposes a resign/forfeit intent.
func can_surrender() -> bool:
	if bool(_match._spectator_mode):
		return false
	if bool(_match._match_over) or _match._world == null or not is_instance_valid(_match._world):
		return false
	return _match._world.has_method("request_resign") or _match._world.has_method("request_forfeit")


## Forwards a surrender request to the authoritative world. Returns false and
## never fakes a result when the world lacks the API or rejects the request.
func request_surrender() -> bool:
	if not can_surrender():
		return false
	var world: Node3D = _match._world as Node3D
	var method_name: StringName = (
		&"request_resign" if world.has_method("request_resign") else &"request_forfeit"
	)
	_match.close_pause_menu()
	var raw: Variant = _match._world_call(method_name, [int(_match.LOCAL_PLAYER_ID)])
	if raw is bool:
		return bool(raw)
	if raw is Dictionary:
		return bool((raw as Dictionary).get("ok", true))
	return true


func on_surrender_requested() -> void:
	_match.request_surrender()


## Requests a fresh skirmish. Reloads the current scene when this match is the
## current scene; embedded/test instances emit [signal restart_requested].
func request_restart() -> void:
	if _match._settings_overlay != null:
		_match._settings_overlay.close()
	if _match._pause_menu != null:
		_match._pause_menu.close()
	set_menu_paused(false)
	if _match._hud != null:
		_match._hud.set_hud_visible(bool(GameSettings.get_value(&"start_hud_visible")))
	var tree: SceneTree = _match.get_tree()
	if tree != null and tree.current_scene == _match:
		var local_plan: Dictionary = _match._local_lobby_plan as Dictionary
		if not local_plan.is_empty():
			# Rematch reloads the same local lobby roster/settings/spectator plan.
			LocalSkirmishState.prepare(local_plan)
		LoadingScreen.reload_current_scene(
			"Preparing the Battlefield",
			LoadingScreen.loading_subtitle_for_scene("res://scenes/match/skirmish_match.tscn")
		)
		return
	_match.emit_signal(&"restart_requested")


func open_pause_menu() -> void:
	var pause_menu: PauseMenu = _match._pause_menu as PauseMenu
	if pause_menu == null:
		return
	if pause_menu.is_open():
		return
	if _match._hud != null:
		_match._hud.close_research_panel()
	pause_menu.set_surrender_available(can_surrender())
	pause_menu.open()
	set_menu_paused(true)
	_match.emit_signal(&"pause_menu_toggled", true)


func close_pause_menu() -> void:
	var settings_overlay: SettingsOverlay = _match._settings_overlay as SettingsOverlay
	if settings_overlay != null and settings_overlay.is_open():
		settings_overlay.close()
	var pause_menu: PauseMenu = _match._pause_menu as PauseMenu
	if pause_menu != null:
		pause_menu.set_input_blocked(false)
		pause_menu.close()
	if bool(_match._menu_paused):
		set_menu_paused(false)
		_match.emit_signal(&"pause_menu_toggled", false)


func open_settings(tab: StringName = &"game") -> void:
	var pause_menu: PauseMenu = _match._pause_menu as PauseMenu
	var settings_overlay: SettingsOverlay = _match._settings_overlay as SettingsOverlay
	if pause_menu != null and not pause_menu.is_open():
		pause_menu.open()
		set_menu_paused(true)
		_match.emit_signal(&"pause_menu_toggled", true)
	if settings_overlay != null:
		settings_overlay.open(tab)
		if pause_menu != null and pause_menu.is_open():
			pause_menu.set_input_blocked(true)


## Returns to the main menu: swaps scenes when this match is the active scene,
## otherwise (embedded/tests) only emits [signal main_menu_requested].
func return_to_main_menu() -> void:
	if _match._settings_overlay != null:
		_match._settings_overlay.close()
	if _match._pause_menu != null:
		_match._pause_menu.close()
	set_menu_paused(false)
	_match.emit_signal(&"main_menu_requested")
	var tree: SceneTree = _match.get_tree()
	if tree != null and tree.current_scene == _match:
		LoadingScreen.finish_loading()
		var main_menu_path: String = str(_match.MAIN_MENU_SCENE_PATH)
		var error: Error = LoadingScreen.go_to_scene(main_menu_path)
		if error != OK:
			push_warning("SkirmishMatch: failed to open main menu (error %d)." % int(error))


func setup_menus() -> void:
	var pause_scene_path: String = str(_match.PAUSE_MENU_SCENE_PATH)
	var pause_scene: PackedScene = load(pause_scene_path) as PackedScene
	if pause_scene != null:
		_match._pause_menu = pause_scene.instantiate() as PauseMenu
		if _match._pause_menu != null:
			_match._pause_menu.name = "PauseMenu"
			_match.add_child(_match._pause_menu)
			var mode_suffix: String = "AI vs AI Spectator" if bool(_match._spectator_mode) else "Skirmish vs AI"
			_match._pause_menu.set_subtitle("%s — %s" % [str(_match._map_title_with_seed()), mode_suffix])
			_match._pause_menu.resumed.connect(Callable(_match, "close_pause_menu"))
			_match._pause_menu.settings_requested.connect(Callable(_match, "open_settings"))
			_match._pause_menu.restart_requested.connect(Callable(_match, "_on_pause_restart_requested"))
			_match._pause_menu.surrender_requested.connect(Callable(_match, "_on_surrender_requested"))
			_match._pause_menu.main_menu_requested.connect(Callable(_match, "return_to_main_menu"))
			_match._pause_menu.set_surrender_available(can_surrender())
	var overlay_scene_path: String = str(_match.SETTINGS_OVERLAY_SCENE_PATH)
	var overlay_scene: PackedScene = load(overlay_scene_path) as PackedScene
	if overlay_scene != null:
		_match._settings_overlay = overlay_scene.instantiate() as SettingsOverlay
		if _match._settings_overlay != null:
			_match._settings_overlay.name = "SettingsOverlay"
			_match.add_child(_match._settings_overlay)
			_match._settings_overlay.handle_cancel_input = false
			_match._settings_overlay.closed.connect(Callable(_match, "_on_settings_closed"))
			_match._settings_overlay.setting_changed.connect(Callable(_match, "_on_setting_changed"))


func on_pause_restart_requested() -> void:
	_match.close_pause_menu()
	_match.request_rematch()


func on_result_rematch_requested() -> void:
	_match.request_rematch()


func on_settings_closed() -> void:
	# The pause menu stays open underneath so closing settings returns to it.
	var pause_menu: PauseMenu = _match._pause_menu as PauseMenu
	if pause_menu != null and pause_menu.is_open():
		pause_menu.set_input_blocked(false)
		var resume_button: Button = pause_menu.get_resume_button()
		if resume_button != null and is_instance_valid(resume_button):
			resume_button.grab_focus()
	else:
		_match.close_pause_menu()


func on_setting_changed(_key: StringName, _value: Variant) -> void:
	apply_live_settings()


func apply_live_settings() -> void:
	if _match._hud != null:
		_match._hud.set_controls_visible(bool(GameSettings.get_value(&"show_controls_in_match")))


func set_menu_paused(paused: bool) -> void:
	if bool(_match._menu_paused) == paused:
		return
	_match._menu_paused = paused
	if _match._world != null and is_instance_valid(_match._world):
		if paused:
			_match._world_was_physics_processing = _match._world.is_physics_processing()
			_match._world_was_processing = _match._world.is_processing()
			if _match._world.has_method("set_auto_process"):
				_match._world.call("set_auto_process", false)
			_match._world.set_physics_process(false)
			_match._world.set_process(false)
		else:
			if _match._world.has_method("set_auto_process"):
				_match._world.call("set_auto_process", _match._world_was_physics_processing)
			_match._world.set_physics_process(_match._world_was_physics_processing)
			_match._world.set_process(_match._world_was_processing)
	if _match._animations != null and is_instance_valid(_match._animations):
		_match._animations.set_auto_process(not paused)
	if _match._vfx != null and is_instance_valid(_match._vfx):
		_match._vfx.set_auto_process(not paused)
	if _match._tree_fx != null and is_instance_valid(_match._tree_fx):
		_match._tree_fx.set_auto_process(not paused)
	if _match._hero_ranged_fx != null and is_instance_valid(_match._hero_ranged_fx):
		_match._hero_ranged_fx.set_auto_process(not paused)
	if _match._hero_skill_vfx != null and is_instance_valid(_match._hero_skill_vfx):
		_match._hero_skill_vfx.set_auto_process(not paused)
	if _match._hero_mount_presenter != null and is_instance_valid(_match._hero_mount_presenter):
		_match._hero_mount_presenter.set_auto_process(not paused)
	if _match._visibility_culler != null and is_instance_valid(_match._visibility_culler):
		_match._visibility_culler.set_auto_process(not paused)
	if _match._fog_controller != null and is_instance_valid(_match._fog_controller):
		_match._fog_controller.set_auto_process(not paused)
		if not paused and bool(_match._backend_ready):
			_match._fog_controller.update_now()
	if _match._fog_presenter != null and is_instance_valid(_match._fog_presenter):
		_match._fog_presenter.set_auto_process(not paused)
		if not paused and bool(_match._backend_ready):
			_match._fog_presenter.update_now()
	if _match._audio_cues != null and is_instance_valid(_match._audio_cues):
		_match._audio_cues.set_auto_process(not paused)
	if _match._world_health_bars != null and is_instance_valid(_match._world_health_bars):
		_match._world_health_bars.set_auto_process(not paused)
		_match._world_health_bars.set_display_enabled(not paused)
	if _match._behind_building_markers != null and is_instance_valid(_match._behind_building_markers):
		_match._behind_building_markers.set_auto_process(not paused)
		_match._behind_building_markers.set_display_enabled(not paused)
	if _match._hud != null:
		var minimap: SkirmishMinimap = _match._hud.get_minimap()
		if minimap != null and is_instance_valid(minimap):
			minimap.set_auto_process(not paused)
	if _match._input_controller != null:
		_match._input_controller.set_commands_enabled(
			not paused and not bool(_match._match_over) and not bool(_match._spectator_mode)
		)
	if _match._hero_controller != null:
		_match._hero_controller.set_controls_enabled(
			not paused and not bool(_match._match_over) and not bool(_match._spectator_mode)
		)
	if paused and _match._build_placer != null and _match._build_placer.is_active():
		_match._build_placer.cancel(false)
		_match._hud.set_build_mode_active(&"")
		_match._update_build_hint()
	if _match._hud != null:
		_match._hud.set_input_blocked(paused)
		_match._hud.set_territory_auto_process(not paused)
	_match._sync_tutorial_visibility()


func on_hero_mode_changed(active: bool) -> void:
	if _match._hud != null:
		_match._hud.set_hero_mode_hud_active(active)
	if _match._input_controller != null:
		_match._input_controller.set_commands_enabled(
			not active and not bool(_match._menu_paused) and not bool(_match._match_over)
			and not bool(_match._spectator_mode)
		)
	if active and _match._build_placer != null and _match._build_placer.is_active():
		_match._build_placer.cancel(false)
		_match._hud.set_build_mode_active(&"")
		_match._update_build_hint()
	if _match._world_health_bars != null and is_instance_valid(_match._world_health_bars):
		_match._world_health_bars.set_hero_mode_active(active)
	_match._configure_visibility_culling()
	_match._configure_fog_of_war()


## Active world camera for health bar projection: third-person hero camera while
## hero mode is on, otherwise the RTS rig camera.
func get_active_world_camera() -> Camera3D:
	var hero_controller: HeroThirdPersonController = _match._hero_controller as HeroThirdPersonController
	if hero_controller != null and is_instance_valid(hero_controller) and hero_controller.is_hero_mode_active():
		return hero_controller.get_camera()
	var camera_rig: RtsCameraController = _match._camera_rig as RtsCameraController
	if camera_rig != null and is_instance_valid(camera_rig):
		return camera_rig.get_camera()
	return null
