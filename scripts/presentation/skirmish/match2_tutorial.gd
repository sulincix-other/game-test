extends RefCounted
## Guided first-match tutorial presentation for [SkirmishMatch].
## Owns the tutorial model/panel lifecycle, public collapse/expand/skip/open
## controls, snapshot/view projection and visibility/timer state. Presentation
## only: all snapshot inputs come from authoritative world reads.

var _match: Node3D = null


func setup(match_node: Node3D) -> void:
	_match = match_node


## Hides the card into a compact "Tutorial n / N" chip for this match only.
## On the completed card it closes the celebration immediately.
func collapse() -> bool:
	if _match._tutorial_model == null or _match._tutorial_panel == null:
		return false
	if StringName(_match._tutorial_mode) == &"completed":
		dismiss_completed_tutorial()
		return true
	if StringName(_match._tutorial_mode) != &"expanded":
		return false
	_match._tutorial_mode = &"collapsed"
	apply_tutorial_panel_view()
	sync_tutorial_visibility()
	return true


## Expands the collapsed chip again. Returns false unless collapsed.
func expand() -> bool:
	if _match._tutorial_model == null or _match._tutorial_panel == null:
		return false
	if StringName(_match._tutorial_mode) != &"collapsed":
		return false
	_match._tutorial_mode = &"expanded"
	refresh_guided_tutorial(true)
	return true


## Stops tutorial tracking for this match, records the skip and keeps a small
## "Tutorial" launcher chip that reopens it on demand.
func skip() -> bool:
	if _match._tutorial_model == null or _match._tutorial_panel == null:
		return false
	if _match._tutorial_model.is_completed() or StringName(_match._tutorial_mode) == &"launcher" or StringName(_match._tutorial_mode) == &"inactive":
		return false
	if not _match._tutorial_model.skip():
		return false
	GuidedTutorialState.mark_skipped()
	_match._tutorial_complete_timer = 0.0
	_match._tutorial_mode = &"launcher"
	apply_tutorial_panel_view()
	sync_tutorial_visibility()
	return true


## Reopens the panel from its launcher chip (resuming tracking and clearing the
## persisted skip) or shows the completed card again. Returns true when active.
func open() -> bool:
	if _match._tutorial_model == null or _match._tutorial_panel == null:
		return false
	if not bool(_match._backend_ready):
		return false
	if _match._tutorial_model.is_completed():
		_match._tutorial_mode = &"completed"
		_match._tutorial_complete_timer = 0.0
		apply_tutorial_panel_view()
		sync_tutorial_visibility()
		return true
	if GuidedTutorialState.is_skipped() or _match._tutorial_model.is_skipped():
		GuidedTutorialState.clear_skipped()
		_match._tutorial_model.resume()
	_match._tutorial_mode = &"expanded"
	refresh_guided_tutorial(true)
	return true


## Forces an immediate snapshot/panel refresh (events, tests, diagnostics).
func refresh() -> void:
	refresh_guided_tutorial(true)


## Plain snapshot fed to the tutorial model (exposed for tests/diagnostics).
func snapshot() -> Dictionary:
	return tutorial_snapshot()


func setup_guided_tutorial() -> void:
	if not bool(_match._backend_ready) or _match._world == null or not is_instance_valid(_match._world):
		return
	_match._tutorial_model = GuidedTutorialModel.new(tutorial_options())
	_match._tutorial_view_signature = ""
	_match._tutorial_visibility_initialized = false
	_match._tutorial_panel = GuidedTutorialPanel.new()
	_match._tutorial_panel.name = "GuidedTutorialPanel"
	_match.add_child(_match._tutorial_panel)
	_match._tutorial_panel.hide_requested.connect(Callable(_match, "_on_tutorial_hide_requested"))
	_match._tutorial_panel.skip_requested.connect(Callable(_match, "_on_tutorial_skip_requested"))
	_match._tutorial_panel.chip_requested.connect(Callable(_match, "_on_tutorial_chip_requested"))
	if GuidedTutorialState.has_completed():
		_match._tutorial_model.complete_all()
	if GuidedTutorialState.should_skip_for_environment() or GuidedTutorialState.has_completed():
		_match._tutorial_mode = &"inactive"
	elif GuidedTutorialState.is_skipped():
		_match._tutorial_mode = &"launcher"
	else:
		_match._tutorial_mode = &"expanded"
	refresh_guided_tutorial(true)


func tutorial_options() -> Dictionary:
	return SkirmishTutorialAdapter.build_options(_match._world, _match._match_options)


func is_military_tutorial_unit(unit: Variant) -> bool:
	return SkirmishTutorialAdapter.is_military_unit(_match._world, unit)


func entity_alive(entity: Variant) -> bool:
	return SkirmishTutorialAdapter.entity_alive(entity)


func is_local_tutorial_worker(entity: Variant) -> bool:
	return SkirmishTutorialAdapter.is_local_worker(
		_match._world, entity, int(_match.LOCAL_PLAYER_ID)
	)


func local_match_won() -> bool:
	return SkirmishTutorialAdapter.local_match_won(
		_match._world, bool(_match._match_over), int(_match._winner_player_id), int(_match.LOCAL_PLAYER_ID)
	)


func tutorial_snapshot() -> Dictionary:
	var selected_entities: Array = []
	if _match._world != null and is_instance_valid(_match._world) and _match._selection != null:
		selected_entities = _match._selection.get_selected()
	return SkirmishTutorialAdapter.build_snapshot(
		_match._world,
		int(_match.LOCAL_PLAYER_ID),
		selected_entities,
		int(_match._resources.get("food", 0)),
		int(_match._tutorial_military_trained),
		bool(_match._tutorial_hero_skill_used),
		bool(_match._match_over),
		int(_match._winner_player_id)
	)


func refresh_guided_tutorial(force: bool) -> void:
	if _match._tutorial_model == null or _match._tutorial_panel == null:
		return
	var mode: StringName = StringName(_match._tutorial_mode)
	if mode == &"inactive" or mode == &"launcher" or mode == &"completed":
		apply_tutorial_panel_view()
		sync_tutorial_visibility()
		return
	if not force and float(_match._tutorial_refresh_accumulator) < float(_match.TUTORIAL_REFRESH_INTERVAL):
		sync_tutorial_visibility()
		return
	_match._tutorial_refresh_accumulator = 0.0
	var snap: Dictionary = tutorial_snapshot()
	var result: Dictionary = _match._tutorial_model.apply_snapshot(snap)
	if bool(result.get("newly_finished", false)):
		on_guided_tutorial_completed()
		return
	apply_tutorial_view(tutorial_view(snap))
	sync_tutorial_visibility()


func tutorial_view(snap: Dictionary) -> Dictionary:
	return SkirmishTutorialAdapter.build_view(_match._tutorial_model, _match._tutorial_mode, snap)


func apply_tutorial_panel_view() -> void:
	if _match._tutorial_panel == null or _match._tutorial_model == null:
		return
	var snap: Dictionary = {}
	if StringName(_match._tutorial_mode) == &"expanded":
		snap = tutorial_snapshot()
	apply_tutorial_view(tutorial_view(snap))


func apply_tutorial_view(view: Dictionary) -> void:
	if _match._tutorial_panel == null or not is_instance_valid(_match._tutorial_panel):
		return
	if not _match._tutorial_panel.is_node_ready():
		_match._tutorial_panel.apply_view(view)
		return
	var signature: String = "%s|%s" % [
		"1" if ControllerHintBar.is_gamepad_last_input() else "0",
		str(view),
	]
	if signature == String(_match._tutorial_view_signature):
		return
	_match._tutorial_panel.apply_view(view)
	_match._tutorial_view_signature = signature


func tutorial_should_show() -> bool:
	if _match._tutorial_panel == null or StringName(_match._tutorial_mode) == &"inactive" or not bool(_match._backend_ready):
		return false
	var hud: SkirmishHud = _match._hud as SkirmishHud
	if hud != null:
		if not hud.is_hud_visible():
			return false
		if hud.is_help_open() or hud.is_inspect_open():
			return false
	if bool(_match._menu_paused):
		return false
	if bool(_match._match_over) or (hud != null and hud.is_result_visible()):
		# Only the completed card may sit above the result overlay; the hold
		# timer dismisses it by switching the mode to inactive.
		return StringName(_match._tutorial_mode) == &"completed"
	return true


func sync_tutorial_visibility() -> void:
	if _match._tutorial_panel == null or not is_instance_valid(_match._tutorial_panel):
		return
	var should_show: bool = tutorial_should_show()
	if bool(_match._tutorial_visibility_initialized) and bool(_match._tutorial_visible_applied) == should_show:
		return
	_match._tutorial_visibility_initialized = true
	_match._tutorial_visible_applied = should_show
	_match._tutorial_panel.visible = should_show


func advance_timer(delta: float) -> void:
	if StringName(_match._tutorial_mode) != &"completed" or float(_match._tutorial_complete_timer) <= 0.0:
		return
	_match._tutorial_complete_timer = maxf(
		float(_match._tutorial_complete_timer) - maxf(delta, 0.0), 0.0
	)
	if float(_match._tutorial_complete_timer) <= 0.0:
		dismiss_completed_tutorial()


func on_guided_tutorial_completed() -> void:
	if _match._tutorial_model == null or not _match._tutorial_model.is_completed():
		return
	GuidedTutorialState.mark_completed()
	_match._tutorial_mode = &"completed"
	_match._tutorial_complete_timer = float(_match.TUTORIAL_COMPLETE_HOLD_SECONDS)
	apply_tutorial_panel_view()
	sync_tutorial_visibility()


func dismiss_completed_tutorial() -> void:
	_match._tutorial_complete_timer = 0.0
	if StringName(_match._tutorial_mode) == &"completed":
		_match._tutorial_mode = &"inactive"
	apply_tutorial_panel_view()
	sync_tutorial_visibility()


func on_tutorial_hide_requested() -> void:
	if StringName(_match._tutorial_mode) == &"completed":
		dismiss_completed_tutorial()
		return
	_match.collapse_guided_tutorial()


func on_tutorial_skip_requested() -> void:
	_match.skip_guided_tutorial()


func on_tutorial_chip_requested() -> void:
	var mode: StringName = StringName(_match._tutorial_mode)
	if mode == &"collapsed":
		_match.expand_guided_tutorial()
	elif mode == &"launcher":
		_match.open_guided_tutorial()


func on_hud_overlay_state_changed(_flag: bool) -> void:
	sync_tutorial_visibility()
