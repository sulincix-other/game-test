class_name SkirmishVisibilityRuntime
extends RefCounted
## Fog-of-war setup, cadence and event-driven dirty tracking for [SkirmishWorld].
##
## Wraps [VisibilityService] for the owning world: source updates run at the
## configured tick cadence unless a visibility-relevant event marks the grid
## dirty (spawn/death, construction, ownership conversion, effect/upgrade
## refresh). A forced refresh path is exposed for deterministic tests.

var _world: SkirmishWorld = null
var _service: VisibilityService = VisibilityService.new()
var _update_countdown: int = 0
var _dirty: bool = true


func configure(world: SkirmishWorld) -> void:
	_world = world


func service() -> VisibilityService:
	return _service


func reset_configure() -> void:
	_dirty = true
	_update_countdown = 0


func mark_dirty() -> void:
	_dirty = true


func is_enabled() -> bool:
	return _service.is_enabled()


func is_position_visible(player_id: int, world_position: Vector3) -> bool:
	return _service.is_position_visible(player_id, world_position)


func is_position_explored(player_id: int, world_position: Vector3) -> bool:
	return _service.is_position_explored(player_id, world_position)


func get_state_at(player_id: int, world_position: Vector3) -> int:
	return _service.get_state_at(player_id, world_position)


func is_entity_visible(player_id: int, owner_id: int, world_position: Vector3) -> bool:
	return _service.is_entity_visible(player_id, owner_id, world_position)


func setup_visibility() -> void:
	var bounds: Rect2 = _world.get_bounds()
	_service.configure(
		bounds,
		bool(_world._match_options["fog_of_war_enabled"]),
		bool(_world._match_options["fog_start_explored"]),
		SkirmishWorld.FOG_CELL_SIZE,
		_world._active_player_ids.duplicate()
	)
	update_visibility()
	_update_countdown = SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS - 1
	_dirty = false


## Rebuilds every active viewer grid (own + allied sources). Returns true when
## any grid revision changed and emits visibility_updated per changed viewer.
func update_visibility() -> bool:
	if not _service.is_enabled():
		return false
	var before: Dictionary = {}
	for player_id: int in _world._active_player_ids:
		before[player_id] = _service.get_revision(player_id)
	var changed: bool = _service.update_from_world(_world)
	if not changed:
		return false
	for player_id: int in _world._active_player_ids:
		if _service.get_revision(player_id) != int(before.get(player_id, 0)):
			_world.visibility_updated.emit(player_id)
	return true


## Advances the 5 Hz fog cadence by one simulation tick; dirty events force an
## immediate refresh and restart the countdown.
func tick_cadence() -> void:
	if not _service.is_enabled():
		return
	if _dirty or _update_countdown <= 0:
		update_visibility()
		_dirty = false
		_update_countdown = SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS - 1
	else:
		_update_countdown -= 1


## Deterministic forced refresh ignoring cadence/dirty state.
func force_refresh() -> bool:
	_dirty = false
	_update_countdown = SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS - 1
	return update_visibility()
