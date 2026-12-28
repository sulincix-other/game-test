extends "res://tests/framework/test_case.gd"
## Positional audio pool: listener/camera detection, 3D voice routing and
## attenuation config, round-robin reuse, range culling, offscreen cleanup,
## 2D fallback without a listener, positional campfire crackle and leak-free
## teardown.

var _services: Array[AudioCueService] = []
var _cues: Array[Dictionary] = []


func after_each() -> void:
	for service: AudioCueService in _services:
		if is_instance_valid(service):
			service.detach()
	_services.clear()
	_cues.clear()
	AudioCueCatalog.set_sampled_assets_enabled(true)
	AudioCueService.clear_stream_cache()
	MusicDirector.clear_stream_cache()
	AmbienceDirector.clear_stream_cache()
	ProceduralAudioSynth.clear_tables()
	EventBus.reset()


func _on_audio_cue(payload: Dictionary) -> void:
	_cues.append(payload)


func _make_holder(with_camera: bool) -> Dictionary:
	var holder := Node.new()
	holder.name = "PositionalHolder"
	add_root_node(holder)
	var camera: Camera3D = null
	if with_camera:
		camera = Camera3D.new()
		camera.name = "TestCamera"
		holder.add_child(camera)
		camera.position = Vector3(0.0, 6.0, 0.0)
		camera.make_current()
	var service := AudioCueService.new()
	service.name = "AudioCueService"
	_services.append(service)
	holder.add_child(service)
	return {"holder": holder, "camera": camera, "service": service}


func _count_3d_players(node: Node) -> int:
	if not is_instance_valid(node):
		return 0
	var count: int = 0
	for child: Node in node.get_children():
		if child is AudioStreamPlayer3D:
			count += 1
		count += _count_3d_players(child)
	return count


func test_positional_pool_routes_world_cues_and_configures_attenuation() -> void:
	var setup: Dictionary = _make_holder(true)
	var service: AudioCueService = setup["service"] as AudioCueService
	var camera: Camera3D = setup["camera"] as Camera3D
	camera.make_current()
	assert_true(EventBus.subscribe(&"audio_cue", Callable(self, "_on_audio_cue")))
	var pool: PositionalAudioPool = service.get_positional_pool()
	assert_not_null(pool)
	if pool == null:
		return
	assert_true(pool.is_listener_available(), "active camera acts as the listener")
	assert_eq(pool.get_bus_name(), &"SFX")
	assert_eq(pool.get_voice_count(), 0, "spatial voices are created lazily")
	var definition: Dictionary = AudioCueService.get_cue_definition(AudioCueService.CUE_COMBAT_HIT)
	var cue_position := Vector3(4.0, 0.0, 2.0)
	assert_true(service.play_cue(AudioCueService.CUE_COMBAT_HIT, cue_position))
	assert_eq(pool.get_voice_count(), PositionalAudioPool.POOL_SIZE, "pool preallocates its bounded voice set on first use")
	assert_eq(pool.get_total_played(), 1)
	var history_entry: Dictionary = service.get_history().back()
	assert_true(bool(history_entry.get("spatial", false)), "positional cue routed to the 3D pool")
	assert_eq(int(history_entry.get("voice", 0)), -1, "2D voice index is unused for spatial cues")
	var spatial_index: int = int(history_entry.get("spatial_voice", -1))
	assert_true(spatial_index >= 0)
	var voice: AudioStreamPlayer3D = pool.get_voice(spatial_index)
	assert_not_null(voice)
	if voice != null:
		assert_true(voice.playing, "spatial voice plays")
		assert_eq(voice.stream, service.get_stream(AudioCueService.CUE_COMBAT_HIT))
		assert_eq(voice.stream.resource_path, AudioCueCatalog.get_cue_asset_path(AudioCueService.CUE_COMBAT_HIT), "spatial voice uses the sampled WAV")
		assert_eq((voice.stream as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_DISABLED, "positional cue never loops")
		assert_eq(voice.bus, &"SFX")
		assert_eq(voice.attenuation_model, AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE)
		assert_almost_eq(voice.unit_size, float(definition["unit_size"]), 0.001)
		assert_almost_eq(voice.max_distance, float(definition["max_distance"]), 0.001)
		assert_almost_eq(voice.max_db, PositionalAudioPool.MAX_DB, 0.001)
		assert_almost_eq(voice.panning_strength, PositionalAudioPool.PANNING_STRENGTH, 0.001)
		assert_almost_eq(voice.global_position.x, cue_position.x, 0.001)
		assert_almost_eq(voice.global_position.z, cue_position.z, 0.001)
	assert_eq(_cues.size(), 1)
	assert_true(bool(_cues[0].get("spatial", false)), "audio_cue event marks spatial playback")
	assert_eq(_cues[0].get("cue_id", &""), AudioCueService.CUE_COMBAT_HIT)
	# Rate limit still applies to positional cues.
	assert_false(service.play_cue(AudioCueService.CUE_COMBAT_HIT, cue_position), "spatial cue honours rate limit")
	assert_true(service.get_suppressed_count(AudioCueService.CUE_COMBAT_HIT) >= 1)
	service.advance(float(definition["duration"]) + 0.05)
	assert_eq(pool.get_active_voice_count(), 0, "finished spatial voice is released")
	if voice != null:
		assert_false(voice.playing)
	# Fill the pool and verify round-robin reuse keeps it bounded.
	var fill_cues: Array[StringName] = [
		AudioCueService.CUE_UNIT_DIED, AudioCueService.CUE_BUILDING_COMPLETED,
		AudioCueService.CUE_BUILDING_DESTROYED, AudioCueService.CUE_WALL_BREACHED,
		AudioCueService.CUE_GATE_CHANGED, AudioCueService.CUE_HERO_SKILL,
		AudioCueService.CUE_UNIT_TRAINED, AudioCueService.CUE_ABILITY_CAST,
	]
	for cue_id: StringName in fill_cues:
		assert_true(service.play_cue(cue_id, Vector3(2.0, 0.0, 1.0)), "spatial cue %s plays near listener" % String(cue_id))
	assert_eq(pool.get_voice_count(), PositionalAudioPool.POOL_SIZE, "pool stays at its size cap")
	assert_eq(pool.get_active_voice_count(), PositionalAudioPool.POOL_SIZE)
	assert_true(service.play_cue(AudioCueService.CUE_ABILITY_EFFECT, Vector3(2.0, 0.0, 1.0)), "ninth cue reuses a busy voice")
	assert_eq(pool.get_voice_count(), PositionalAudioPool.POOL_SIZE)
	assert_eq(pool.get_active_voice_count(), PositionalAudioPool.POOL_SIZE)
	service.stop_all()
	assert_eq(pool.get_active_voice_count(), 0)
	for index: int in range(pool.get_voice_count()):
		assert_false(pool.get_voice(index).playing, "stop_all stops every spatial voice")


func test_out_of_range_culling_and_offscreen_cleanup() -> void:
	var setup: Dictionary = _make_holder(true)
	var service: AudioCueService = setup["service"] as AudioCueService
	var camera: Camera3D = setup["camera"] as Camera3D
	camera.make_current()
	var pool: PositionalAudioPool = service.get_positional_pool()
	assert_true(service.play_cue(AudioCueService.CUE_COMBAT_HIT, Vector3(5.0, 0.0, 0.0)))
	assert_eq(pool.get_active_voice_count(), 1)
	# A cue far beyond its max_distance is culled before allocating a voice.
	var definition: Dictionary = AudioCueService.get_cue_definition(AudioCueService.CUE_UNIT_DIED)
	var far_position := Vector3(float(definition["max_distance"]) + 40.0, 0.0, 0.0)
	assert_false(service.play_cue(AudioCueService.CUE_UNIT_DIED, far_position), "distant cue is culled before playing")
	assert_eq(pool.get_culled_before_play(), 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_UNIT_DIED), 0)
	# Moving the listener away culls an already-playing voice (offscreen cleanup).
	camera.position = Vector3(500.0, 0.0, 0.0)
	service.advance(0.01)
	assert_eq(pool.get_active_voice_count(), 0, "out-of-range voice is stopped early")
	assert_eq(pool.get_out_of_range_stops(), 1)
	# Explicit listener override takes precedence and follows its position.
	var listener := Node3D.new()
	listener.name = "ExplicitListener"
	add_root_node(listener)
	listener.position = Vector3(5.0, 0.0, 0.0)
	pool.set_listener(listener)
	assert_true(pool.is_listener_available())
	assert_almost_eq(pool.get_listener_position().x, 5.0, 0.001)
	var ear_position := Vector3(6.0, 0.0, 0.0)
	service.advance(0.2)
	assert_true(service.play_cue(AudioCueService.CUE_UNIT_DIED, ear_position), "near explicit listener plays")
	assert_eq(pool.get_active_voice_count(), 1)
	listener.position = Vector3(300.0, 0.0, 0.0)
	service.advance(0.01)
	assert_eq(pool.get_active_voice_count(), 0, "voice culled relative to explicit listener")
	assert_eq(pool.get_out_of_range_stops(), 2)


func test_fallback_to_2d_without_listener() -> void:
	var setup: Dictionary = _make_holder(false)
	var service: AudioCueService = setup["service"] as AudioCueService
	var pool: PositionalAudioPool = service.get_positional_pool()
	assert_false(pool.is_listener_available(), "no camera/listener means the positional pool is inactive")
	assert_true(service.play_cue(AudioCueService.CUE_COMBAT_HIT, Vector3(3.0, 0.0, 1.0)), "plays through the 2D pool instead")
	var entry: Dictionary = service.get_history().back()
	assert_false(bool(entry.get("spatial", false)), "fallback is 2D")
	assert_true(int(entry.get("voice", -1)) >= 0, "2D voice index is recorded")
	assert_eq(pool.get_total_played(), 0, "spatial pool is untouched without a listener")
	var voice: AudioStreamPlayer = service.get_voice(int(entry["voice"]))
	assert_not_null(voice)
	if voice != null:
		assert_true(voice.playing)
		assert_eq(voice.stream, service.get_stream(AudioCueService.CUE_COMBAT_HIT))
	# Attaching an explicit listener inside the tree switches routing to 3D.
	var listener := Node3D.new()
	var holder: Node = setup["holder"] as Node
	holder.add_child(listener)
	pool.set_listener(listener)
	listener.position = Vector3(3.0, 0.0, 1.0)
	service.advance(0.2)
	assert_true(service.play_cue(AudioCueService.CUE_UNIT_DIED, Vector3(3.0, 0.0, 1.0)))
	assert_true(bool(service.get_history().back().get("spatial", false)), "explicit listener enables spatial routing")
	assert_eq(pool.get_total_played(), 1)


func test_campfire_crackle_is_positional_and_rate_limited() -> void:
	var before_3d: int = _count_3d_players(get_scene_tree().root)
	var holder := FakeCampfireHost.new()
	holder.name = "CampfireAudioHolder"
	add_root_node(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.position = Vector3(0.0, 6.0, 0.0)
	camera.make_current()
	var world: FakeCampfireWorld = holder.world
	var camp := FakeCampfireEntity.new()
	camp.entity_id = 77
	camp.owner_player_id = 1
	camp.definition = {"building_id": &"building.campfire"}
	camp.position = Vector3(3.0, 0.0, 4.0)
	world.add_child(camp)
	world.buildings = [camp]
	var service := AudioCueService.new()
	_services.append(service)
	holder.add_child(service)
	var pool: PositionalAudioPool = service.get_positional_pool()
	service.advance(AudioCueService.STATE_POLL_INTERVAL + 0.01)
	assert_almost_eq(service.get_campfire_level(), 1.0, 0.001, "owned campfire raises the ambience target")
	service.advance(0.01)
	assert_eq(service.get_played_count(AudioCueService.CUE_CAMPFIRE_CRACKLE), 1, "first campfire crackle plays")
	var entry: Dictionary = service.get_history().back()
	assert_eq(entry.get("cue_id", &""), AudioCueService.CUE_CAMPFIRE_CRACKLE)
	assert_true(bool(entry.get("spatial", false)), "campfire crackle is positional")
	assert_almost_eq((entry.get("position", Vector3.ZERO) as Vector3).x, 3.0, 0.001)
	assert_almost_eq((entry.get("position", Vector3.ZERO) as Vector3).z, 4.0, 0.001)
	assert_greater(pool.get_total_played(), 0.0)
	service.advance(0.2)
	assert_eq(service.get_played_count(AudioCueService.CUE_CAMPFIRE_CRACKLE), 1, "crackle is rate-limited")
	service.advance(AudioCueService.CAMPFIRE_CRACKLE_INTERVAL)
	assert_eq(service.get_played_count(AudioCueService.CUE_CAMPFIRE_CRACKLE), 2, "crackle repeats after its interval")
	camera.position = Vector3(400.0, 0.0, 0.0)
	service.advance(AudioCueService.CAMPFIRE_CRACKLE_INTERVAL)
	assert_eq(service.get_played_count(AudioCueService.CUE_CAMPFIRE_CRACKLE), 2, "distant campfire crackle is culled")
	service.set_enabled(false)
	holder.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(_count_3d_players(get_scene_tree().root), before_3d, "no AudioStreamPlayer3D leaks after freeing the host")


class FakeCampfireEntity:
	extends Node3D
	var entity_id: int = 0
	var owner_player_id: int = 1
	var definition: Dictionary = {}

	func is_constructed() -> bool:
		return true


class FakeCampfireWorld:
	extends Node
	var buildings: Array = []

	func get_buildings(_player_id: int) -> Array:
		return buildings

	func get_active_player_ids() -> Array[int]:
		var ids: Array[int] = [1]
		return ids

	func get_player_team(player_id: int) -> int:
		return player_id

	func get_map_definition() -> Variant:
		return null


class FakeCampfireHost:
	extends Node
	var world: FakeCampfireWorld = FakeCampfireWorld.new()

	func _init() -> void:
		world.name = "World"
		add_child(world)

	func get_world() -> Variant:
		return world
