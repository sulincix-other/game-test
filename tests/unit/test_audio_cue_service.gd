extends "res://tests/framework/test_case.gd"
## AudioCueService: deterministic topic -> cue mapping, procedural
## AudioStreamWAV synthesis, pooled playback, audio_cue publication,
## enable toggle and lifecycle cleanup.

var _services: Array[AudioCueService] = []
var _cues: Array[Dictionary] = []


func after_each() -> void:
	for service: AudioCueService in _services:
		if is_instance_valid(service):
			service.detach()
	_services.clear()
	_cues.clear()
	EventBus.reset()


func _make_service(in_tree: bool = true) -> AudioCueService:
	var service := AudioCueService.new()
	_services.append(service)
	if in_tree:
		add_root_node(service)
	return service


func _on_audio_cue(payload: Dictionary) -> void:
	_cues.append(payload)


func test_topic_to_cue_mapping_is_deterministic_and_complete() -> void:
	var seen_cues: Dictionary = {}
	for topic: StringName in AudioCueService.SUBSCRIBED_TOPICS:
		var cue_id: StringName = AudioCueService.get_cue_id_for_topic(topic)
		assert_true(cue_id != &"", "topic %s maps to a cue" % String(topic))
		assert_eq(AudioCueService.get_cue_id_for_topic(topic), cue_id, "mapping is stable")
		assert_false(seen_cues.has(cue_id), "cue ids are unique per topic")
		seen_cues[cue_id] = true
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		assert_eq(definition.get("topic", &""), topic, "cue definition points back to its topic")
		assert_true(definition.has("waveform") and definition.has("frequency") and definition.has("duration"))
	assert_eq(AudioCueService.get_cue_id_for_topic(&"unknown_topic"), &"")
	assert_eq(AudioCueService.get_known_cue_ids().size(), AudioCueService.SUBSCRIBED_TOPICS.size())
	var sorted_ids: Array[StringName] = AudioCueService.get_known_cue_ids()
	for index: int in range(1, sorted_ids.size()):
		assert_true(String(sorted_ids[index - 1]) <= String(sorted_ids[index]), "known cue ids are sorted")
	assert_true(AudioCueService.get_cue_definition(&"cue.unknown").is_empty())
	assert_true(AudioCueService.get_cue_definition(AudioCueService.CUE_COMBAT_HIT).has("cue_id"))


func test_streams_are_synthesized_deterministically_without_assets() -> void:
	AudioCueService.clear_stream_cache()
	var service := _make_service(false)
	for cue_id: StringName in AudioCueService.get_known_cue_ids():
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		var stream: AudioStreamWAV = service.get_stream(cue_id)
		assert_not_null(stream, "stream synthesized for %s" % String(cue_id))
		if stream == null:
			continue
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(stream.mix_rate, AudioCueService.SAMPLE_RATE)
		assert_false(stream.stereo)
		var frames: int = maxi(int(round(float(definition["duration"]) * float(AudioCueService.SAMPLE_RATE))), 1)
		assert_eq(stream.data.size(), frames * AudioCueService.BYTES_PER_SAMPLE)
		assert_true(stream.resource_path.is_empty(), "streams are generated in memory, not loaded from disk")
		var rebuilt: AudioStreamWAV = AudioCueService.synthesize_stream(cue_id, definition)
		assert_eq(rebuilt.data, stream.data, "synthesis is deterministic for %s" % String(cue_id))
		assert_true(service.get_stream(cue_id) == stream, "stream is cached per cue")
	AudioCueService.clear_stream_cache()
	var first: AudioStreamWAV = service.get_stream(AudioCueService.CUE_MAP_EVENT_STARTED)
	AudioCueService.clear_stream_cache()
	var second: AudioStreamWAV = service.get_stream(AudioCueService.CUE_MAP_EVENT_STARTED)
	assert_eq(first.data, second.data, "cleared cache regenerates identical PCM")
	assert_null(service.get_stream(&"cue.unknown"))
	assert_false(first.data.is_empty())
	var all_zero: bool = true
	for byte: int in first.data:
		if byte != 0:
			all_zero = false
			break
	assert_false(all_zero, "synthesized PCM is not silent")


func test_events_play_cues_and_publish_audio_cue() -> void:
	var service := _make_service()
	assert_true(service.is_enabled())
	assert_true(EventBus.subscribe(&"audio_cue", Callable(self, "_on_audio_cue")))
	EventBus.publish(&"combat_hit", {"attacker_id": 1, "target_id": 2, "damage": 10.0, "position": Vector3(2.0, 0.0, 3.0)})
	assert_eq(_cues.size(), 1)
	assert_eq(_cues[0].get("cue_id", &""), AudioCueService.CUE_COMBAT_HIT)
	assert_eq(_cues[0].get("position", Vector3.ZERO), Vector3(2.0, 0.0, 3.0))
	assert_eq(_cues[0].get("topic", &""), &"combat_hit")
	assert_eq(service.get_played_count(AudioCueService.CUE_COMBAT_HIT), 1)
	assert_eq(service.get_played_count(), 1)
	assert_eq(service.get_history().size(), 1)
	var entry: Dictionary = service.get_history()[0]
	assert_eq(entry["cue_id"], AudioCueService.CUE_COMBAT_HIT)
	assert_eq(entry["topic"], &"combat_hit")
	assert_eq(entry["position"], Vector3(2.0, 0.0, 3.0))
	assert_true(service.get_active_voice_count() >= 1)
	var voice: AudioStreamPlayer = service.get_voice(int(entry["voice"]))
	assert_not_null(voice)
	assert_eq(voice.stream, service.get_stream(AudioCueService.CUE_COMBAT_HIT))
	EventBus.publish(&"ability_cast", {"caster_id": 4, "ability_id": &"ability.rally_cry"})
	assert_eq(_cues.size(), 2)
	assert_eq(_cues[1].get("cue_id", &""), AudioCueService.CUE_ABILITY_CAST)
	assert_eq(_cues[1].get("position", Vector3.ONE), Vector3.ZERO, "missing positions default to the origin")
	var before_total: int = service.get_played_count()
	var topics_to_fire: Array[StringName] = AudioCueService.SUBSCRIBED_TOPICS.duplicate()
	for topic: StringName in topics_to_fire:
		if topic == &"combat_hit" or topic == &"ability_cast":
			continue
		EventBus.publish(topic, {"position": Vector3(1.0, 0.0, 1.0)})
	assert_eq(_cues.size(), topics_to_fire.size())
	assert_eq(service.get_played_count(), topics_to_fire.size())
	assert_eq(service.get_played_count() - before_total, topics_to_fire.size() - 2)
	var cue_ids_seen: Dictionary = {}
	for cue: Dictionary in _cues:
		cue_ids_seen[cue["cue_id"]] = true
	assert_eq(cue_ids_seen.size(), topics_to_fire.size(), "each topic produced its own cue")
	for topic: StringName in topics_to_fire:
		assert_true(cue_ids_seen.has(AudioCueService.get_cue_id_for_topic(topic)), "cue for %s was published" % String(topic))


func test_enabled_toggle_blocks_and_stops_cues() -> void:
	var service := _make_service()
	EventBus.subscribe(&"audio_cue", Callable(self, "_on_audio_cue"))
	EventBus.publish(&"unit_died", {"entity_id": 5})
	assert_eq(_cues.size(), 1)
	service.set_enabled(false)
	assert_false(service.is_enabled())
	assert_eq(service.get_active_voice_count(), 0, "disabling stops active voices")
	EventBus.publish(&"unit_died", {"entity_id": 6})
	assert_eq(_cues.size(), 1, "disabled service publishes nothing")
	assert_eq(service.get_played_count(), 1)
	assert_false(service.play_cue(AudioCueService.CUE_UNIT_DIED))
	assert_false(service.play_cue_for_topic(&"unit_died", {}))
	service.set_enabled(true)
	EventBus.publish(&"unit_died", {"entity_id": 7})
	assert_eq(_cues.size(), 2)
	assert_eq(service.get_played_count(), 2)
	assert_true(service.play_cue(AudioCueService.CUE_HERO_LEVEL_UP, Vector3(3.0, 0.0, 4.0)))
	assert_false(service.play_cue(&"cue.unknown"))
	assert_false(service.play_cue_for_topic(&"unknown_topic", {}))
	assert_eq(service.get_played_count(), 3)


func test_pool_is_bounded_and_advance_releases_finished_voices() -> void:
	var service := _make_service()
	EventBus.publish(&"combat_hit", {"damage": 5.0})
	EventBus.publish(&"unit_died", {"entity_id": 1})
	EventBus.publish(&"unit_trained", {"unit_id": &"unit.archer"})
	EventBus.publish(&"building_completed", {"building_id": &"building.barracks"})
	EventBus.publish(&"ability_cast", {"ability_id": &"ability.rally_cry"})
	EventBus.publish(&"ability_effect", {"ability_id": &"ability.rally_cry"})
	assert_eq(service.get_voice_count(), AudioCueService.POOL_SIZE)
	assert_eq(service.get_active_voice_count(), AudioCueService.POOL_SIZE)
	assert_true(service.play_cue(AudioCueService.CUE_SEASON_CHANGED), "seventh cue reuses a busy voice")
	assert_eq(service.get_voice_count(), AudioCueService.POOL_SIZE, "voice pool never grows past its limit")
	assert_eq(service.get_played_count(), 7)
	assert_eq(service.get_history().size(), 7)
	service.advance(0.2)
	assert_eq(service.get_active_voice_count(), 4, "voices 2 and 5 finished their short cues after 0.2s")
	assert_true(service.play_cue(AudioCueService.CUE_COMBAT_HIT))
	assert_eq(service.get_voice_count(), AudioCueService.POOL_SIZE, "freed voices are reused")
	assert_eq(service.get_active_voice_count(), 5)
	assert_eq(int(service.get_history()[-1]["voice"]), 2, "first free voice (index 2) is reused")
	service.advance(5.0)
	assert_eq(service.get_active_voice_count(), 0)
	assert_almost_eq(service.get_clock(), 5.2, 0.001)
	service.advance(-1.0)
	service.advance(NAN)
	assert_almost_eq(service.get_clock(), 5.2, 0.001)
	assert_null(service.get_voice(-1))
	assert_null(service.get_voice(99))
	service.set_volume_offset_db(-6.0)
	service.play_cue(AudioCueService.CUE_COMBAT_HIT)
	var voice: AudioStreamPlayer = service.get_voice(int(service.get_history()[-1]["voice"]))
	assert_almost_eq(voice.volume_db, float(AudioCueService.get_cue_definition(AudioCueService.CUE_COMBAT_HIT)["volume_db"]) - 6.0, 0.001)
	service.set_volume_offset_db(-500.0)
	assert_almost_eq(service.get_volume_offset_db(), -80.0, 0.001)
	service.set_volume_offset_db(99.0)
	assert_almost_eq(service.get_volume_offset_db(), 12.0, 0.001)


func test_auto_process_flag_drives_advance() -> void:
	var service := _make_service(false)
	assert_false(service.is_auto_processing())
	service.set_auto_process(true)
	assert_true(service.is_auto_processing())
	service.play_cue(AudioCueService.CUE_COMBAT_HIT)
	assert_eq(service.get_active_voice_count(), 1)
	service._process(0.5)
	assert_greater(service.get_clock(), 0.49)
	assert_eq(service.get_active_voice_count(), 0, "auto process releases finished voices")
	service.set_auto_process(false)
	assert_false(service.is_auto_processing())
	var clock_before: float = service.get_clock()
	service._process(1.0)
	assert_almost_eq(service.get_clock(), clock_before, 0.0001)


func test_detach_attach_and_predelete_cleanup() -> void:
	var service := AudioCueService.new()
	_services.append(service)
	assert_true(service.is_attached())
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 1)
	EventBus.subscribe(&"audio_cue", Callable(self, "_on_audio_cue"))
	service.detach()
	service.detach()
	assert_false(service.is_attached())
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 0)
	EventBus.publish(&"combat_hit", {"damage": 1.0})
	assert_eq(_cues.size(), 0)
	service.attach()
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 1)
	EventBus.publish(&"combat_hit", {"damage": 1.0})
	assert_eq(_cues.size(), 1)
	service.detach()
	var ghost := AudioCueService.new()
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 1)
	ghost.free()
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 0, "freeing an attached service detaches it")
	EventBus.publish(&"combat_hit", {"damage": 2.0})
	assert_eq(_cues.size(), 1, "freed service no longer plays cues")
