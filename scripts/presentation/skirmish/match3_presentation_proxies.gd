extends RefCounted
## Small presentation queries and safe proxy getters for [SkirmishMatch].
## Keeps map/nation labels, HUD visibility, modal state, fog/culling handles and
## guided-tutorial view flags out of the match composition root.

var _match: Node3D = null


func setup(match_node: Node3D) -> void:
	_match = match_node


func map_name() -> String:
	var map: TestValleyMap = _match._map as TestValleyMap
	var map_definition: MapDefinition = map.definition if map != null else null
	return SkirmishMatchResultAdapter.map_name(map_definition)


func map_title_with_seed() -> String:
	var base: String = map_name()
	var map: TestValleyMap = _match._map as TestValleyMap
	if map != null and map.definition != null and map.definition.terrain_seed > 0:
		return "%s #%d" % [base, map.definition.terrain_seed]
	return base


func nation_display_name(nation_id: StringName) -> String:
	var definition: NationDefinition = NationRegistry.get_nation_definition(nation_id)
	if definition != null:
		return definition.display_name
	return String(nation_id)


func set_hud_visible(visible_now: bool) -> void:
	var hud: SkirmishHud = _match._hud as SkirmishHud
	if hud != null:
		hud.set_hud_visible(visible_now)


func toggle_hud() -> bool:
	var hud: SkirmishHud = _match._hud as SkirmishHud
	if hud == null:
		return false
	return hud.toggle_hud()


func is_hud_visible() -> bool:
	var hud: SkirmishHud = _match._hud as SkirmishHud
	return hud != null and hud.is_hud_visible()


func focus_on_selection() -> bool:
	var input_controller: SkirmishInputController = _match._input_controller as SkirmishInputController
	if input_controller == null:
		return false
	return input_controller.focus_selection()


func is_touch_world_interactive() -> bool:
	if bool(_match._menu_paused) or bool(_match._match_over) or bool(_match._spectator_mode):
		return false
	var hud: SkirmishHud = _match._hud as SkirmishHud
	if hud != null and hud.is_help_open():
		return false
	return true


func visibility_culler() -> VisibilityCullingController:
	var culler: VisibilityCullingController = _match._visibility_culler as VisibilityCullingController
	if culler != null and is_instance_valid(culler):
		return culler
	return null


func fog_controller() -> FogOfWarController:
	var controller: FogOfWarController = _match._fog_controller as FogOfWarController
	if controller != null and is_instance_valid(controller):
		return controller
	return null


func fog_presenter() -> FogVisibilityPresenter:
	var presenter: FogVisibilityPresenter = _match._fog_presenter as FogVisibilityPresenter
	if presenter != null and is_instance_valid(presenter):
		return presenter
	return null


func guided_tutorial_active() -> bool:
	return StringName(_match._tutorial_mode) != &"inactive" and _match._tutorial_model != null


func guided_tutorial_visible() -> bool:
	var panel: GuidedTutorialPanel = _match._tutorial_panel as GuidedTutorialPanel
	return panel != null and panel.visible


func guided_tutorial_card_visible() -> bool:
	var panel: GuidedTutorialPanel = _match._tutorial_panel as GuidedTutorialPanel
	return panel != null and panel.visible and panel.is_card_visible()


func guided_tutorial_complete_timer() -> float:
	return float(_match._tutorial_complete_timer)


func is_pause_menu_open() -> bool:
	var pause_menu: PauseMenu = _match._pause_menu as PauseMenu
	return pause_menu != null and pause_menu.is_open()


func is_settings_open() -> bool:
	var settings_overlay: SettingsOverlay = _match._settings_overlay as SettingsOverlay
	return settings_overlay != null and settings_overlay.is_open()


func is_menu_paused() -> bool:
	return bool(_match._menu_paused)
