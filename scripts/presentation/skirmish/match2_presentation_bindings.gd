extends RefCounted
## Presentation controller bindings for [SkirmishMatch]: binds animation, VFX,
## fog, culling, minimap, providers, territory-visual and map-edge layers to the
## live world/camera and detaches them on scene exit. Presentation-only: the
## authoritative world keeps simulating independently of these nodes.

var _match: Node3D = null
## Coalesces visibility presentation work (fog overlay/presenter, culling,
## selection fog flush, minimap) to the next presentation frame instead of
## running it synchronously inside SkirmishWorld.advance().
var _visibility_presentation_pending: bool = false
var _visibility_pending_player_id: int = -1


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
	if bool(_match._spectator_mode):
		# Observer mode shows the whole battlefield regardless of player fog.
		culler.set_visibility_filter()
	elif world != null and world.has_method("is_entity_visible_to") and world.has_method("is_position_visible_to") \
			and (not world.has_method("is_fog_enabled") or bool(world.call("is_fog_enabled"))):
		var filters: Array = _make_visibility_filters(world, _match, int(_match.LOCAL_PLAYER_ID))
		culler.set_visibility_filter(filters[0] as Callable, filters[1] as Callable)
	else:
		# Fog disabled for this match: frustum-only culling avoids a per-entity
		# Callable + state refresh for all 2,000 units on every culling pass.
		culler.set_visibility_filter()
	var animations: SkirmishAnimationController = _match._animations as SkirmishAnimationController
	var vfx: BattlefieldVfxController = _match._vfx as BattlefieldVfxController
	var tree_fx: TreeFellingFxController = _match._tree_fx as TreeFellingFxController
	if camera != null:
		if animations != null and is_instance_valid(animations):
			animations.set_visibility_provider(culler.is_position_visible)
			animations.set_camera_provider(Callable(culler, "get_camera"))
		if vfx != null and is_instance_valid(vfx):
			vfx.set_visibility_provider(culler.is_position_visible)
		if tree_fx != null and is_instance_valid(tree_fx):
			tree_fx.set_visibility_provider(culler.is_position_visible)
	else:
		if animations != null and is_instance_valid(animations):
			animations.clear_visibility_provider()
			animations.clear_camera_provider()
		if vfx != null and is_instance_valid(vfx):
			vfx.clear_visibility_provider()
		if tree_fx != null and is_instance_valid(tree_fx):
			tree_fx.clear_visibility_provider()
	culler.update_now()


## Binds the presentation-only fog shroud and visibility presenter to the live
## world/map for the local viewer, and subscribes to the world's visibility
## revision signal. Idempotent; safe with fog disabled (nothing overlaid).
func configure_fog_of_war() -> void:
	var world: Node3D = _match._world as Node3D
	var map: TestValleyMap = _match._map as TestValleyMap
	var fog_controller: FogOfWarController = _match._fog_controller as FogOfWarController
	var fog_presenter: FogVisibilityPresenter = _match._fog_presenter as FogVisibilityPresenter
	if bool(_match._spectator_mode):
		_configure_spectator_fog(fog_controller, fog_presenter, map)
		return
	# Reconfigure only when the binding changes: a full configure clears
	# last-seen snapshots/ghosts and rescans map scenery, so HUD refreshes and
	# hero-mode toggles must reuse the live binding. In-place map rebuilds are
	# picked up through the map's `map_ready` signal and `update_now()`.
	var local_player_id: int = int(_match.LOCAL_PLAYER_ID)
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
			fog_controller.set_deferred_signal_refresh(true)
		if fog_presenter != null and is_instance_valid(fog_presenter):
			fog_presenter.configure(world, map, local_player_id)
			fog_presenter.set_deferred_signal_refresh(true)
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


func _configure_spectator_fog(
	fog_controller: FogOfWarController,
	fog_presenter: FogVisibilityPresenter,
	map: TestValleyMap
) -> void:
	if int(_match._fog_bound_player_id) != -2:
		if fog_controller != null and is_instance_valid(fog_controller):
			fog_controller.configure(null, map, 0)
		if fog_presenter != null and is_instance_valid(fog_presenter):
			fog_presenter.configure(null, map, 0)
		_match._fog_bound_world = null
		_match._fog_bound_map = map
		_match._fog_bound_player_id = -2
	if fog_controller != null and is_instance_valid(fog_controller):
		fog_controller.set_auto_process(false)
		fog_controller.update_now()
	if fog_presenter != null and is_instance_valid(fog_presenter):
		fog_presenter.set_auto_process(false)
		fog_presenter.update_now()


func on_world_visibility_updated(player_id: int) -> void:
	if bool(_match._spectator_mode):
		return
	if bool(_match._menu_paused) or player_id != int(_match.LOCAL_PLAYER_ID):
		return
	# Runs inside the simulation tick (world.advance emits visibility_updated):
	# only mark pending here; all scans/rebuilds run once on the next frame.
	_visibility_presentation_pending = true
	_visibility_pending_player_id = player_id


## Next-frame flush of the deferred visibility presentation pass (called from
## SkirmishMatch._process before the regular lifecycle presentation tick).
func flush_visibility_presentation() -> void:
	if not _visibility_presentation_pending:
		return
	_visibility_presentation_pending = false
	if _match == null or not is_instance_valid(_match):
		return
	if bool(_match._spectator_mode) or bool(_match._menu_paused):
		return
	if _visibility_pending_player_id != int(_match.LOCAL_PLAYER_ID):
		return
	var fog_controller: FogOfWarController = _match._fog_controller as FogOfWarController
	if fog_controller != null and is_instance_valid(fog_controller):
		fog_controller.flush_deferred_refresh()
	# Frustum culling stays on its own cadence (0.25 s in mass battles) instead
	# of being forced on every fog update; foreground visibility changes still
	# arrive through entity_spawned/removed and the culler's _process pass.
	if _match._selection != null:
		_match._selection.flush_hidden()
	# Minimap refresh stays on its own unit-scaled cadence (0.3-1 s); forcing it
	# here caused an ~11 ms spike on every visibility update in 8-player matches.


func setup_providers() -> void:
	_match._combat_log_provider = null
	_match._threat_provider = null
	if bool(_match.has_local_human_viewer()):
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
	if not bool(_match.has_local_human_viewer()):
		# AI-only spectator: no human minimap view to maintain.
		minimap.set_auto_process(false)
		minimap.visible = false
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
	if minimap.has_method("set_immediate_event_refresh"):
		minimap.set_immediate_event_refresh(false)


func refresh_minimap() -> void:
	if not bool(_match.has_local_human_viewer()):
		return
	var hud: SkirmishHud = _match._hud as SkirmishHud
	var minimap: SkirmishMinimap = hud.get_minimap() if hud != null else null
	if minimap == null or not is_instance_valid(minimap):
		return
	if minimap.has_method("request_refresh"):
		minimap.request_refresh()
	else:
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


## Builds fast per-frame-cached fog visibility filters for the culling
## controller. Equivalent to FogVisibilityPresenter's rules, but hoists the
## world method lookups and resolves the viewer FogGrid once per frame so the
## per-entity filter does a single grid cell query instead of several world
## calls. Falls back to the world query callables when no grid is available.
func _make_visibility_filters(world: Node3D, match_node: Node3D, viewer_id: int) -> Array:
	# State array slots (Array indexing is cheaper than Dictionary keys here).
	# 0=frame 1=enabled 2=grid 3=allied 4=neutral 5=vis_pos 6=vis_result
	# 7=grid_revision 8=neutral_known (explored is monotonic, enemy cache keyed by grid revision)
	var state: Array = [-1, false, null, null, {}, {}, {}, -2, {}]
	var fog_callable: Callable = Callable(world, &"is_fog_enabled") if world.has_method(&"is_fog_enabled") else Callable()
	var pos_vis_callable: Callable = Callable(world, &"is_position_visible_to") if world.has_method(&"is_position_visible_to") else Callable()
	var pos_exp_callable: Callable = Callable(world, &"is_position_explored_to") if world.has_method(&"is_position_explored_to") else Callable()
	var ent_vis_callable: Callable = Callable(world, &"is_entity_visible_to") if world.has_method(&"is_entity_visible_to") else Callable()
	var allied_callable: Callable = Callable(world, &"get_allied_player_ids") if world.has_method(&"get_allied_player_ids") else Callable()
	var service_callable: Callable = Callable(world, &"get_visibility_service") if world.has_method(&"get_visibility_service") else Callable()
	var refresh_state := func() -> void:
		var frame: int = Engine.get_process_frames()
		if int(state[0]) == frame:
			return
		state[0] = frame
		var enabled: bool = true
		if fog_callable.is_valid():
			enabled = bool(fog_callable.call())
		state[1] = enabled
		var grid: Variant = null
		if enabled:
			var presenter: Variant = match_node.get("_fog_presenter")
			if presenter != null and presenter is Node and is_instance_valid(presenter as Node):
				grid = (presenter as Node).call(&"get_grid")
			if grid == null and service_callable.is_valid():
				var service: Variant = service_callable.call()
				if service != null and service is Object and is_instance_valid(service as Object) and (service as Object).has_method(&"get_grid"):
					grid = (service as Object).call(&"get_grid", viewer_id)
		state[2] = grid if grid is FogGrid and (grid as FogGrid).is_configured() else null
		var grid_rev: int = -1
		if state[2] is FogGrid:
			grid_rev = (state[2] as FogGrid).get_revision()
		if grid_rev != int(state[7]):
			state[7] = grid_rev
			(state[5] as Dictionary).clear()
			(state[6] as Dictionary).clear()
		if allied_callable.is_valid():
			var raw_allied: Variant = allied_callable.call(viewer_id)
			state[3] = raw_allied if raw_allied is Array else null
		else:
			state[3] = null
		if (state[5] as Dictionary).size() > 4096:
			(state[5] as Dictionary).clear()
			(state[6] as Dictionary).clear()
		if (state[8] as Dictionary).size() > 8192:
			(state[8] as Dictionary).clear()
	var position_filter := func(position: Vector3) -> bool:
		refresh_state.call()
		if not bool(state[1]):
			return true
		var grid_now: Variant = state[2]
		if grid_now is FogGrid:
			return (grid_now as FogGrid).is_visible_at(position)
		if pos_vis_callable.is_valid():
			return bool(pos_vis_callable.call(viewer_id, position))
		return true
	var entity_filter := func(entity: Node3D) -> bool:
		if not is_instance_valid(entity):
			return true
		var raw_owner: Variant = entity.get(&"owner_player_id")
		var owner_id: int = int(raw_owner) if raw_owner is int or raw_owner is float else 0
		if owner_id == viewer_id and owner_id > 0:
			return true
		var frame: int = Engine.get_process_frames()
		if int(state[0]) != frame:
			refresh_state.call()
		if not bool(state[1]):
			return true
		if owner_id > 0:
			var allied: Variant = state[3]
			if allied is Array and allied.has(owner_id):
				return true
		var iid: int = entity.get_instance_id()
		if owner_id > 0:
			var pos: Vector3 = entity.global_position
			var pos_cache: Dictionary = state[5]
			var res_cache: Dictionary = state[6]
			if pos_cache.get(iid) == pos:
				return bool(res_cache.get(iid, false))
			var grid_now: Variant = state[2]
			var visible_now: bool = true
			if grid_now is FogGrid:
				visible_now = (grid_now as FogGrid).is_visible_at(pos)
			elif ent_vis_callable.is_valid():
				visible_now = bool(ent_vis_callable.call(viewer_id, entity))
			pos_cache[iid] = pos
			res_cache[iid] = visible_now
			return visible_now
		var neutral_map: Dictionary = state[4]
		var neutral_flag: Variant = neutral_map.get(iid)
		if neutral_flag == null:
			neutral_flag = FogVisibilityPresenter.is_neutral_static_resource(entity)
			if neutral_map.size() > 8192:
				neutral_map.clear()
			neutral_map[iid] = neutral_flag
		var grid_now2: Variant = state[2]
		if not bool(neutral_flag):
			if grid_now2 is FogGrid:
				return (grid_now2 as FogGrid).is_visible_at(entity.global_position)
			if ent_vis_callable.is_valid():
				return bool(ent_vis_callable.call(viewer_id, entity))
			return true
		var res_map: Dictionary = state[8]
		var known_cache: Variant = res_map.get(iid)
		if known_cache != null:
			return bool(known_cache)
		var known: bool = false
		if grid_now2 is FogGrid:
			known = (grid_now2 as FogGrid).is_explored_at(entity.global_position)
		elif pos_vis_callable.is_valid() and bool(pos_vis_callable.call(viewer_id, entity.global_position)):
			known = true
		elif pos_exp_callable.is_valid():
			known = bool(pos_exp_callable.call(viewer_id, entity.global_position))
		res_map[iid] = known
		return known
	return [entity_filter, position_filter]
