class_name NetworkBehindBuildingMarkerBridge
extends Node
## Owns the behind-building character marker layer for NetworkSkirmishMatch.
## Keeps network_skirmish_match.gd small while sharing the exact same
## BehindBuildingMarkerLayer used by the local skirmish match.

var _layer: BehindBuildingMarkerLayer = null
var _world: NetworkHudWorld = null
var _camera_rig: RtsCameraController = null
var _presenter: NetworkMatchPresenter = null


## Creates/binds the CanvasLayer for the shared network world/presenter/camera.
func configure(
	world: NetworkHudWorld, camera_rig: RtsCameraController, presenter: NetworkMatchPresenter
) -> void:
	_world = world
	_camera_rig = camera_rig
	_presenter = presenter
	if _layer == null or not is_instance_valid(_layer):
		_layer = BehindBuildingMarkerLayer.new()
		_layer.name = "BehindBuildingMarkers"
		_layer.set_auto_process(false)
		add_child(_layer)
	_layer.configure(
		_world, Callable(self, "_get_camera"), 1, Callable(self, "_resolve_visual")
	)
	_layer.set_display_enabled(true)
	_layer.clear_all()


## Starts a (re)session for local viewer [param slot] with fresh marks.
func begin_session(slot: int) -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	_layer.set_local_player_id(slot)
	_layer.set_display_enabled(true)
	_layer.clear_all()


## Advances markers after wrapper positions are synced; hides/clears modally.
func tick(delta: float, hidden: bool) -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	if hidden:
		_layer.set_display_enabled(false)
		_layer.clear_all()
		return
	_layer.set_display_enabled(true)
	_layer.advance(delta)


## Hides and clears markers (terminal/left session).
func hide_and_clear() -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	_layer.set_display_enabled(false)
	_layer.clear_all()


func get_layer() -> BehindBuildingMarkerLayer:
	return _layer if _layer != null and is_instance_valid(_layer) else null


func _get_camera() -> Camera3D:
	if _camera_rig != null and is_instance_valid(_camera_rig):
		return _camera_rig.get_camera()
	return null


func _resolve_visual(entity_id: int) -> Node3D:
	if _presenter == null:
		return null
	var view: NetworkEntityView = _presenter.get_view(entity_id)
	if view == null or not is_instance_valid(view):
		return null
	return view.get_visual_root()
