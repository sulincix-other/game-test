class_name PositionalAudioPool
extends Node3D
## Lightweight pool of [AudioStreamPlayer3D] voices for world-space cues
## (combat impacts, destruction, gates, campfire crackle).
##
## The pool is owned by [AudioCueService] and only engages when a listener is
## available ([method is_listener_available]): an explicit listener override or
## the active [Camera3D] of the viewport. Without a listener (menus, headless
## unit hosts) callers fall back to the 2D voice pool. Voices are reused in
## round-robin order, released when their cue duration elapses, and culled as
## soon as they move farther than their cue `max_distance` from the listener.

const POOL_SIZE: int = 8
const BUS_SFX: StringName = &"SFX"
const DEFAULT_MAX_DISTANCE: float = AudioCueCatalog.DEFAULT_MAX_DISTANCE
const DEFAULT_UNIT_SIZE: float = AudioCueCatalog.DEFAULT_UNIT_SIZE
const DEFAULT_ATTENUATION: int = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
const MAX_DB: float = 3.0
const PANNING_STRENGTH: float = 0.35

var _players: Array[AudioStreamPlayer3D] = []
var _remaining: Array[float] = []
var _cues: Array[StringName] = []
var _next_voice: int = 0
var _listener_override: Node3D = null
var _total_played: int = 0
var _out_of_range_stops: int = 0
var _culled_before_play: int = 0


func _init() -> void:
	AudioSettingsApplier.ensure_buses()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		stop_all()


## Explicit listener (camera rig anchor, test camera); when unset the pool uses
## the viewport's current [Camera3D].
func set_listener(listener: Node3D) -> void:
	_listener_override = listener


## True when a spatial listener exists and this pool is in the scene tree.
func is_listener_available() -> bool:
	if not is_inside_tree():
		return false
	return _resolve_listener() != null


## Current listener world position, or [constant Vector3.ZERO] when none.
func get_listener_position() -> Vector3:
	var listener: Node3D = _resolve_listener()
	if listener == null or not is_instance_valid(listener):
		return Vector3.ZERO
	return listener.global_position


## Bus every spatial voice is routed to (`SFX`).
func get_bus_name() -> StringName:
	return BUS_SFX


## Plays [param stream] for [param cue_id] at [param position]. Returns the
## voice index, or -1 when culled before play (no listener or initially out of
## [param max_distance] range).
func play(
	cue_id: StringName, stream: AudioStreamWAV, position: Vector3, volume_db: float,
	duration: float, max_distance: float = DEFAULT_MAX_DISTANCE,
	unit_size: float = DEFAULT_UNIT_SIZE, attenuation: int = DEFAULT_ATTENUATION
) -> int:
	if stream == null or duration <= 0.0:
		return -1
	if not is_listener_available():
		return -1
	if get_listener_position().distance_to(position) > max_distance:
		_culled_before_play += 1
		return -1
	_ensure_players()
	var index: int = _acquire_voice()
	var player: AudioStreamPlayer3D = _players[index]
	player.stream = stream
	player.volume_db = volume_db
	player.max_distance = maxf(max_distance, 0.5)
	player.unit_size = maxf(unit_size, 0.1)
	player.attenuation_model = attenuation
	player.max_db = MAX_DB
	player.panning_strength = PANNING_STRENGTH
	player.bus = BUS_SFX
	if is_inside_tree():
		player.global_position = position
	else:
		player.position = position
	_remaining[index] = duration
	_cues[index] = cue_id
	_next_voice = (index + 1) % POOL_SIZE
	_total_played += 1
	if player.is_inside_tree():
		player.play()
	return index


## Releases finished voices and culls voices beyond their `max_distance` from
## the listener (offscreen / out-of-range cleanup).
func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	var listener_pos: Vector3 = get_listener_position()
	var has_listener: bool = is_listener_available()
	for index: int in range(_players.size()):
		if _remaining[index] <= 0.0:
			continue
		_remaining[index] = maxf(_remaining[index] - delta, 0.0)
		var player: AudioStreamPlayer3D = _players[index]
		if _remaining[index] <= 0.0:
			player.stop()
			player.stream = null
		elif has_listener and listener_pos.distance_to(player.global_position) > player.max_distance:
			player.stop()
			player.stream = null
			_remaining[index] = 0.0
			_cues[index] = &""
			_out_of_range_stops += 1


## Pauses/unpauses active spatial voices (menu pause / settings overlay).
func set_streams_paused(paused: bool) -> void:
	for index: int in range(_players.size()):
		var player: AudioStreamPlayer3D = _players[index]
		if not is_instance_valid(player):
			continue
		if _remaining[index] > 0.0:
			player.stream_paused = paused
		elif player.stream_paused:
			player.stream_paused = false


## Stops every voice immediately.
func stop_all() -> void:
	for index: int in range(_players.size()):
		if is_instance_valid(_players[index]):
			_players[index].stop()
			_players[index].stream = null
		if index < _remaining.size():
			_remaining[index] = 0.0
		if index < _cues.size():
			_cues[index] = &""


## Number of child [AudioStreamPlayer3D] nodes created so far.
func get_voice_count() -> int:
	return _players.size()


## Active (still playing) spatial voices.
func get_active_voice_count() -> int:
	var active: int = 0
	for remaining: float in _remaining:
		if remaining > 0.0:
			active += 1
	return active


## Spatial voice by index, or null.
func get_voice(index: int) -> AudioStreamPlayer3D:
	if index < 0 or index >= _players.size():
		return null
	return _players[index]


## Cue currently assigned to voice [param index] (&"" when free).
func get_voice_cue(index: int) -> StringName:
	if index < 0 or index >= _cues.size():
		return &""
	return _cues[index]


func get_total_played() -> int:
	return _total_played


func get_out_of_range_stops() -> int:
	return _out_of_range_stops


func get_culled_before_play() -> int:
	return _culled_before_play


func _ensure_players() -> void:
	while _players.size() < POOL_SIZE:
		var player := AudioStreamPlayer3D.new()
		player.name = "SpatialVoice%d" % _players.size()
		player.bus = BUS_SFX
		player.attenuation_model = DEFAULT_ATTENUATION
		player.max_distance = DEFAULT_MAX_DISTANCE
		player.unit_size = DEFAULT_UNIT_SIZE
		player.max_db = MAX_DB
		player.panning_strength = PANNING_STRENGTH
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_players.append(player)
		_remaining.append(0.0)
		_cues.append(&"")


func _acquire_voice() -> int:
	for index: int in range(_players.size()):
		if _remaining[index] <= 0.0:
			return index
	var index: int = _next_voice % _players.size()
	_next_voice = (index + 1) % _players.size()
	return index


func _resolve_listener() -> Node3D:
	if _listener_override != null and is_instance_valid(_listener_override):
		if _listener_override.is_inside_tree():
			return _listener_override
		return null
	if not is_inside_tree():
		return null
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return null
	return viewport.get_camera_3d() as Node3D
