extends RefCounted
## Presentation controller bindings for [SkirmishMatch]: binds animation, VFX,
## fog, culling, minimap, providers, territory-visual and map-edge layers to the
## live world/camera and detaches them on scene exit. Presentation-only: the
## authoritative world keeps simulating independently of these nodes.

var _match: Node3D = null


func setup(match_node: Node3D) -> void:
	_match = match_node


## Binds procedural animations to the started world. Called after start_match()
## so every starting unit/building is already registered; the controller also
## listens for later entity_spawned/entity_removed signals. Safe if the world is
## missing or was freed/replaced (refresh re-reads world selectables).
func configure_animations() -> void:
	var animations: SkirmishAnimationController = _match._animations as SkirmishAnimationController
	if animations == null or not is_instance_valid(animations):
		return
	var world: Node3D = _match._world as Node3D
	if world == null or not is_instance_valid(world):
		animations.configure(null)
		return
	animations.configure(world)
	animations.refresh_from_world()


## Binds the presentation-only VFX controller to the started world. Mirrors
## [method configure_animations]; safe if the world is missing/freed.
func configure_vfx() -> void:
	var vfx: BattlefieldVfxController = _match._vfx as BattlefieldVfxController
	if vfx == null or not is_instance_valid(vfx):
		return
	var world: Node3D = _match._world as Node3D
	if world == null or not is_instance_valid(world):
		vfx.detach()
		return
	if vfx.get_world() == world:
		return
	vfx.configure(world)


## Binds the presentation-only tree-felling FX controller (falling ghost, chips,
## stump) to the started world. Reconfigures on world replacement.
func configure_tree_fx() -> void:
	var tree_fx: TreeFellingFxController = _match._tree_fx as TreeFellingFxController
	if tree_fx == null or not is_instance_valid(tree_fx):
		return
	var world: Node3D = _match._world as Node3D
	if world == null or not is_instance_valid(world):
		tree_fx.detach()
		return
	if tree_fx.get_world() == world:
		return
	tree_fx.configure(world)


## Binds the pooled hero ranged projectile FX to the started world (idempotent
## per world so a HUD refresh never clears in-flight shots).
func configure_hero_ranged_fx() -> void:
	var ranged_fx: HeroRangedProjectileFx = _match._hero_ranged_fx as HeroRangedProjectileFx
	if ranged_fx == null or not is_instance_valid(ranged_fx):
		return
	var world: Node3D = _match._world as Node3D
	var has_bound: bool = ranged_fx.has_meta(&"bound_world")
	var bound_world: Variant = ranged_fx.get_meta(&"bound_world") if has_bound else null
	if world == null or not is_instance_valid(world):
		if has_bound:
			ranged_fx.remove_meta(&"bound_world")
			ranged_fx.configure(null)
		return
	if has_bound and bound_world == world:
		return
	ranged_fx.set_meta(&"bound_world", world)
	ranged_fx.configure(world)


## Binds the mount presenter and pooled hero skill VFX to the live world
## (idempotent per world so a HUD refresh never resets active effects).
func configure_hero_skills_fx() -> void:
	var world: Node3D = _match._world as Node3D
	for fx_node: Node in [_match._hero_mount_presenter, _match._hero_skill_vfx]:
		if fx_node == null or not is_instance_valid(fx_node):
			continue
		var has_bound: bool = fx_node.has_meta(&"bound_world")
		var bound_world: Variant = fx_node.get_meta(&"bound_world") if has_bound else null
		if world == null or not is_instance_valid(world):
			if has_bound:
				fx_node.remove_meta(&"bound_world")
				fx_node.call("configure", null)
			continue
		if has_bound and bound_world == world:
			continue
		fx_node.set_meta(&"bound_world", world)
		fx_node.call("configure", world)


## Binds the presentation-only culling controller to the live camera, world and
## map (auto-registers forest zones and scenery MultiMesh ranges) and hands its
## frustum predicate to the animation/VFX hooks. Called after the world starts
## and again on refresh so replaced worlds re-register cleanly.
func configure_visibility_culling() -> void:
	var culler: VisibilityCullingController = _match._visibility_culler as VisibilityCullingController
	if culler == null or not is_instance_valid(culler):
		return
	var hero_controller: HeroThirdPersonController = _match._hero_controller as HeroThirdPersonController
	var camera_rig: RtsCameraController = _match._camera_rig as RtsCameraController
	var hero_camera_active: bool = hero_controller != null and hero_controller.is_hero_mode_active()
	var camera: Camera3D = (
		hero_controller.get_camera() if hero_camera_active
		else (camera_rig.get_camera() if camera_rig != null else null)
	)
	var world: Node3D = _match._world as Node3D
	if world != null and not is_instance_valid(world):
		world = null
	var map: TestValleyMap = _match._map as TestValleyMap
	culler.configure(camera, world, map)
	if world != null and world.has_method("is_entity_visible_to") and world.has_method("is_position_visible_to"):
		var viewer_id: int = int(_match.LOCAL_PLAYER_ID)
		var match_node: Node3D = _match
		culler.set_visibility_filter(
			func(entity: Node3D) -> bool:
				if world.has_method("is_fog_enabled") and not bool(world.call("is_fog_enabled")):
					return true
				# Fog entity rule (AoE2-like): own/allied/visible entities show;
				# hostile units & live animals need current vision; neutral static
				# resources stay drawn once EXPLORED (hidden only while UNEXPLORED).
				if (
					match_node._fog_presenter != null and is_instance_valid(match_node._fog_presenter)
					and match_node._fog_presenter.is_active()
				):
					return not match_node._fog_presenter.is_entity_hidden_by_fog(entity)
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
		culler.set_visibility_filter()
	var animations: SkirmishAnimationController = _match._animations as SkirmishAnimationController
	var vfx: BattlefieldVfxController = _match._vfx as BattlefieldVfxController
	var tree_fx: TreeFellingFxController = _match._tree_fx as TreeFellingFxController
	if camera != null:
		if animations != null and is_instance_valid(animations):
			animations.set_visibility_provider(culler.is_position_visible)
		if vfx != null and is_instance_valid(vfx):
			vfx.set_visibility_provider(culler.is_position_visible)
		if tree_fx != null and is_instance_valid(tree_fx):
			tree_fx.set_visibility_provider(culler.is_position_visible)
	else:
		if animations != null and is_instance_valid(animations):
			animations.clear_visibility_provider()
		if vfx != null and is_instance_valid(vfx):
			vfx.clear_visibility_provider()
		if tree_fx != null and is_instance_valid(tree_fx):
			tree_fx.clear_visibility_provider()
	culler.update_now()


## Binds the presentation-only fog shroud and visibility presenter to the live
## world/map for the local viewer, and subscribes to the world's visibility
## revision signal. Idempotent; safe with fog disabled (nothing overlaid).
func configure_fog_of_war() -> void:
	# Reconfigure only when the binding changes: a full configure clears
	# last-seen snapshots/ghosts and rescans map scenery, so HUD refreshes and
	# hero-mode toggles must reuse the live binding. In-place map rebuilds are
	# picked up through the map's `map_ready` signal and `update_now()`.
	var local_player_id: int = int(_match.LOCAL_PLAYER_ID)
	var world: Node3D = _match._world as Node3D
	var map: TestValleyMap = _match._map as TestValleyMap
	var fog_controller: FogOfWarController = _match._fog_controller as FogOfWarController
	var fog_presenter: FogVisibilityPresenter = _match._fog_presenter as FogVisibilityPresenter
	var culler: VisibilityCullingController = _match._visibility_culler as VisibilityCullingController
	var same_binding: bool = (
		_match._fog_bound_world == world
		and _match._fog_bound_map == map
		and int(_match._fog_bound_player_id) == local_player_id
		and fog_controller != null and is_instance_valid(fog_controller)
		and fog_presenter != null and is_instance_valid(fog_presenter)
	)
	if not same_binding:
		if fog_controller != null and is_instance_valid(fog_controller):
			fog_controller.configure(world, map, local_player_id)
		if fog_presenter != null and is_instance_valid(fog_presenter):
			fog_presenter.configure(world, map, local_player_id)
		_match._fog_bound_world = world
		_match._fog_bound_map = map
		_match._fog_bound_player_id = local_player_id
		# The presenter is now bound: re-run the culler so its fog entity filter
		# reflects the initial explored/visible state immediately.
		if culler != null and is_instance_valid(culler):
			culler.update_now()
	if fog_controller != null and is_instance_valid(fog_controller):
		fog_controller.set_auto_process(not bool(_match._menu_paused))
		fog_controller.update_now()
	if fog_presenter != null and is_instance_valid(fog_presenter):
		fog_presenter.set_auto_process(not bool(_match._menu_paused))
		fog_presenter.update_now()
	if world != null and is_instance_valid(world) and world.has_signal(&"visibility_updated"):
		var vis_sig: Signal = Signal(world, &"visibility_updated")
		var callback: Callable = Callable(_match, "_on_world_visibility_updated")
		if not vis_sig.is_connected(callback):
			vis_sig.connect(callback)


func on_world_visibility_updated(player_id: int) -> void:
	if bool(_match._menu_paused) or player_id != int(_match.LOCAL_PLAYER_ID):
		return
	var fog_controller: FogOfWarController = _match._fog_controller as FogOfWarController
	if fog_controller != null and is_instance_valid(fog_controller):
		fog_controller.update_now()
	var culler: VisibilityCullingController = _match._visibility_culler as VisibilityCullingController
	if culler != null and is_instance_valid(culler):
		culler.update_now()
	if _match._selection != null:
		_match._selection.flush_hidden()
	refresh_minimap()


func setup_providers() -> void:
	_match._combat_log_provider = CombatLogProvider.new(64)
	# Enemy actions must never reach the local combat log: only events that
	# concern LOCAL_PLAYER_ID (owner fields or resolved entity owners) and
	# global world topics are stored. Resolved lazily at event time.
	_match._combat_log_provider.set_local_player_id(int(_match.LOCAL_PLAYER_ID))
	_match._combat_log_provider.set_entity_owner_resolver(Callable(_match, "_resolve_entity_owner_player_id"))
	var bounds := Rect2(-22.0, -19.0, 44.0, 38.0)
	var bounds_raw: Variant = _match._world_call(&"get_bounds", [])
	if bounds_raw is Rect2 and (bounds_raw as Rect2).size.x > 0.0 and (bounds_raw as Rect2).size.y > 0.0:
		bounds = bounds_raw as Rect2
	_match._threat_provider = MinimapThreatProvider.new(bounds, 32)
	_match._counter_hints = CounterHintProvider.new()
	_match._audio_cues = AudioCueService.new()
	_match._audio_cues.name = "AudioCueService"
	_match.add_child(_match._audio_cues)
	_match._audio_cues.set_auto_process(not bool(_match._menu_paused))


func configure_minimap() -> void:
	var hud: SkirmishHud = _match._hud as SkirmishHud
	var minimap: SkirmishMinimap = hud.get_minimap() if hud != null else null
	if minimap == null:
		return
	var map: TestValleyMap = _match._map as TestValleyMap
	minimap.set_map_name(str(_match._map_title_with_seed()))
	if map != null and map.definition != null:
		minimap.set_map_definition(map.definition)
	minimap.set_threat_provider(_match._threat_provider)
	minimap.set_auto_process(not bool(_match._menu_paused))
	minimap.configure(_match._world, _match._camera_rig, _match._selection, _match._input_controller)
	var feedback_callback: Callable = Callable(_match, "_on_feedback")
	if not minimap.feedback.is_connected(feedback_callback):
		minimap.feedback.connect(feedback_callback)
	minimap.refresh()


func refresh_minimap() -> void:
	var hud: SkirmishHud = _match._hud as SkirmishHud
	var minimap: SkirmishMinimap = hud.get_minimap() if hud != null else null
	if minimap != null and is_instance_valid(minimap):
		minimap.refresh()


## Creates (once) and re-syncs the capture-site landmark layer from the world.
func configure_territory_visuals() -> void:
	if _match._territory_visuals == null or not is_instance_valid(_match._territory_visuals):
		_match._territory_visuals = TerritorySiteVisualLayer.new()
		_match._territory_visuals.name = "TerritorySiteVisuals"
		_match.add_child(_match._territory_visuals)
	_match._territory_visuals.sync_from_world(_match._world)
	_match._territory_sync_accumulator = 0.0


## Builds (or rebinds) the map edge void from the current map definition.
func configure_map_edge_void() -> void:
	var map: TestValleyMap = _match._map as TestValleyMap
	if map == null or not is_instance_valid(map):
		return
	var definition: MapDefinition = map.definition
	if _match._map_edge_void != null and is_instance_valid(_match._map_edge_void):
		_match._map_edge_void.bind(map, definition)
		return
	_match._map_edge_void = MapEdgeVoid.attach(_match, map, definition)


func detach_on_exit() -> void:
	if _match._tree_fx != null and is_instance_valid(_match._tree_fx):
		_match._tree_fx.detach()
	if _match._hero_mount_presenter != null and is_instance_valid(_match._hero_mount_presenter):
		_match._hero_mount_presenter.detach()
	if _match._hero_skill_vfx != null and is_instance_valid(_match._hero_skill_vfx):
		_match._hero_skill_vfx.detach()
	if _match._combat_log_provider != null:
		_match._combat_log_provider.detach()
	if _match._threat_provider != null:
		_match._threat_provider.detach()
	if _match._audio_cues != null and is_instance_valid(_match._audio_cues):
		_match._audio_cues.detach()
	if _match._cursor_controller != null and is_instance_valid(_match._cursor_controller):
		_match._cursor_controller.restore_default_cursor()
