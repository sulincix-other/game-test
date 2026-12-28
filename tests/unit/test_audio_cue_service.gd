extends "res://tests/framework/test_case.gd"
## AudioCueService: deterministic topic -> cue mapping, sampled CC0 WAV
## playback with deterministic synthesis fallback, pooled playback, audio_cue
## publication, enable toggle and lifecycle cleanup.

var _services: Array[AudioCueService] = []
var _cues: Array[Dictionary] = []


func after_each() -> void:
	for service: AudioCueService in _services:
		if is_instance_valid(service):
			service.detach()
			if not service.is_inside_tree():
				service.free()
	_services.clear()
	_cues.clear()
	AudioCueCatalog.set_sampled_assets_enabled(true)
	AudioCueService.clear_stream_cache()
	MusicDirector.clear_stream_cache()
	AmbienceDirector.clear_stream_cache()
	ProceduralAudioSynth.clear_tables()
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


func test_streams_prefer_sampled_assets_and_cache_per_cue() -> void:
	AudioCueCatalog.set_sampled_assets_enabled(true)
	AudioCueService.clear_stream_cache()
	var service := _make_service(false)
	for raw_cue: Variant in AudioCueCatalog.CUE_ASSETS.keys():
		assert_true(
			AudioCueService.get_known_cue_ids().has(raw_cue as StringName),
			"asset entry %s maps to a known cue" % String(raw_cue)
		)
	for cue_id: StringName in AudioCueService.get_known_cue_ids():
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		var asset_path: String = AudioCueCatalog.get_cue_asset_path(cue_id)
		assert_false(asset_path.is_empty(), "cue %s has a sampled asset path" % String(cue_id))
		assert_true(FileAccess.file_exists(asset_path), "asset file exists for %s" % String(cue_id))
		assert_true(ResourceLoader.exists(asset_path), "asset resource imports for %s" % String(cue_id))
		var raw_stream: AudioStream = service.get_stream(cue_id)
		assert_true(raw_stream is AudioStreamWAV, "sampled cue stream is WAV for %s" % String(cue_id))
		var stream: AudioStreamWAV = raw_stream as AudioStreamWAV
		if stream == null:
			continue
		assert_eq(stream.resource_path, asset_path, "stream %s loads the sampled asset" % String(cue_id))
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(stream.mix_rate, AudioCueService.SAMPLE_RATE)
		assert_false(stream.stereo)
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "sampled cue %s never loops" % String(cue_id))
		var frames: int = maxi(int(round(float(definition["duration"]) * float(AudioCueService.SAMPLE_RATE))), 1)
		var actual_frames: int = stream.data.size() / AudioCueService.BYTES_PER_SAMPLE
		assert_true(absi(actual_frames - frames) <= 1, "sampled cue %s length matches definition" % String(cue_id))
		assert_true(service.get_stream(cue_id) == stream, "stream is cached per cue")
		var rebuilt: AudioStreamWAV = AudioCueService.synthesize_stream(cue_id, definition)
		assert_true(rebuilt.resource_path.is_empty(), "fallback synthesis stays in memory")
		assert_eq(rebuilt.loop_mode, AudioStreamWAV.LOOP_DISABLED)
	assert_null(service.get_stream(&"cue.unknown"))


func test_fallback_synthesis_when_assets_disabled_is_deterministic() -> void:
	AudioCueCatalog.set_sampled_assets_enabled(false)
	AudioCueService.clear_stream_cache()
	var service := _make_service(false)
	for cue_id: StringName in AudioCueService.get_known_cue_ids():
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		var raw_stream: AudioStream = service.get_stream(cue_id)
		assert_true(raw_stream is AudioStreamWAV, "fallback stream is WAV for %s" % String(cue_id))
		var stream: AudioStreamWAV = raw_stream as AudioStreamWAV
		if stream == null:
			continue
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(stream.mix_rate, AudioCueService.SAMPLE_RATE)
		assert_false(stream.stereo)
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "fallback cue %s never loops" % String(cue_id))
		var frames: int = maxi(int(round(float(definition["duration"]) * float(AudioCueService.SAMPLE_RATE))), 1)
		assert_eq(stream.data.size(), frames * AudioCueService.BYTES_PER_SAMPLE)
		assert_true(stream.resource_path.is_empty(), "fallback streams are generated in memory, not loaded from disk")
		var rebuilt: AudioStreamWAV = AudioCueService.synthesize_stream(cue_id, definition)
		assert_eq(rebuilt.data, stream.data, "synthesis is deterministic for %s" % String(cue_id))
		assert_true(service.get_stream(cue_id) == stream, "fallback stream is cached per cue")
	AudioCueService.clear_stream_cache()
	var first: AudioStreamWAV = service.get_stream(AudioCueService.CUE_MAP_EVENT_STARTED) as AudioStreamWAV
	AudioCueService.clear_stream_cache()
	var second: AudioStreamWAV = service.get_stream(AudioCueService.CUE_MAP_EVENT_STARTED) as AudioStreamWAV
	assert_eq(first.data, second.data, "cleared cache regenerates identical PCM")
	assert_null(service.get_stream(&"cue.unknown"))
	assert_false(first.data.is_empty())
	var all_zero: bool = true
	for byte: int in first.data:
		if byte != 0:
			all_zero = false
			break
	assert_false(all_zero, "synthesized PCM is not silent")
	assert_true(service.play_cue(AudioCueService.CUE_MAP_EVENT_STARTED), "fallback stream plays through the pooled voice")
	AudioCueCatalog.set_sampled_assets_enabled(true)
	AudioCueService.clear_stream_cache()
	var restored: AudioStreamWAV = service.get_stream(AudioCueService.CUE_MAP_EVENT_STARTED) as AudioStreamWAV
	assert_eq(
		restored.resource_path,
		AudioCueCatalog.get_cue_asset_path(AudioCueService.CUE_MAP_EVENT_STARTED),
		"re-enabling sampled assets restores the WAV asset"
	)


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
	var voice_durations: Dictionary = {}
	for entry: Dictionary in service.get_history():
		if bool(entry.get("spatial", false)):
			continue
		var cue: StringName = entry.get("cue_id", &"") as StringName
		voice_durations[int(entry.get("voice", -1))] = float(AudioCueService.get_cue_definition(cue)["duration"])
	var elapsed: float = 0.25
	var expected_active: int = 0
	var freed_voice: int = -1
	for index: int in range(AudioCueService.POOL_SIZE):
		var duration: float = float(voice_durations.get(index, 0.0))
		if duration > elapsed:
			expected_active += 1
		elif duration > 0.0 and freed_voice < 0:
			freed_voice = index
	assert_true(freed_voice >= 0 and expected_active > 0, "fixture spans finished and still-playing cue lengths")
	service.advance(elapsed)
	assert_eq(service.get_active_voice_count(), expected_active, "voices finish according to their cue duration")
	assert_true(service.play_cue(AudioCueService.CUE_COMBAT_HIT), "a finished voice can be reused")
	assert_eq(service.get_voice_count(), AudioCueService.POOL_SIZE, "freed voices are reused")
	assert_eq(service.get_active_voice_count(), expected_active + 1)
	assert_eq(int(service.get_history()[-1]["voice"]), freed_voice, "first free voice is reused")
	service.advance(5.0)
	assert_eq(service.get_active_voice_count(), 0)
	assert_almost_eq(service.get_clock(), elapsed + 5.0, 0.001)
	service.advance(-1.0)
	service.advance(NAN)
	assert_almost_eq(service.get_clock(), elapsed + 5.0, 0.001)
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


func test_new_cue_constants_cover_music_and_feedback_events() -> void:
	var expected: Dictionary = {
		AudioCueService.CUE_AGE_ADVANCED: &"age_advanced",
		AudioCueService.CUE_RESEARCH_COMPLETED: &"research_completed",
		AudioCueService.CUE_BUILDING_PLACED: &"building_placed",
		AudioCueService.CUE_UNDER_ATTACK: &"under_attack",
		AudioCueService.CUE_SITE_CAPTURED: &"site_captured",
		AudioCueService.CUE_UI_CLICK: &"ui_click",
		AudioCueService.CUE_UI_DENY: &"ui_deny",
		AudioCueService.CUE_VICTORY: &"match_victory",
		AudioCueService.CUE_DEFEAT: &"match_defeat",
	}
	for cue_id: StringName in expected.keys():
		var topic: StringName = expected[cue_id] as StringName
		assert_true(AudioCueService.SUBSCRIBED_TOPICS.has(topic), "%s topic is subscribed" % String(topic))
		assert_eq(AudioCueService.get_cue_id_for_topic(topic), cue_id, "%s maps to its cue" % String(topic))
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		assert_false(definition.is_empty(), "%s has a definition" % String(cue_id))
		assert_eq(definition.get("topic", &""), topic)
		assert_true(float(definition.get("duration", 0.0)) <= AudioCueService.MAX_DURATION, "%s stays within the cue length cap" % String(cue_id))
		assert_true(float(definition.get("duration", 0.0)) >= 0.04)
		assert_not_null(AudioCueService.synthesize_stream(cue_id, definition))
	assert_eq(AudioCueService.get_cue_id_for_topic(&"age_advanced"), AudioCueService.CUE_AGE_ADVANCED)
	assert_eq(AudioCueService.get_cue_id_for_topic(&"research_completed"), AudioCueService.CUE_RESEARCH_COMPLETED)
	assert_true(AudioCueService.COMBAT_TOPICS.has(&"combat_hit"), "combat hit counts as combat intensity")


func test_directors_are_created_on_ready_without_host() -> void:
	var service: AudioCueService = _make_service(true)
	assert_true(service.has_directors(), "directors are created in _ready")
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	assert_not_null(music)
	assert_not_null(ambience)
	assert_eq(service.get_node_or_null("MusicDirector"), music)
	assert_eq(service.get_node_or_null("AmbienceDirector"), ambience)
	assert_eq(music.get_mode(), MusicDirector.Mode.MATCH, "match music starts with the service")
	assert_eq(music.get_bus_name(), MusicDirector.BUS_MUSIC)
	assert_true(ambience.is_active())
	assert_eq(ambience.get_bus_name(), AmbienceDirector.BUS_AMBIENCE)
	assert_false(music.is_auto_processing(), "child director defers to the service clock")
	assert_false(ambience.is_auto_processing(), "child ambience defers to the service clock")
	assert_true(service.play_ui_click())
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_CLICK), 1)
	assert_true(service.play_ui_deny())
	assert_false(service.play_ui_deny(), "deny cue is throttled against spam")
	service.advance(AudioCueService.DENY_COOLDOWN + 0.01)
	assert_true(service.play_ui_deny(), "deny cue becomes available again after the cooldown")
	service.set_enabled(false)
	assert_eq(music.get_mode(), MusicDirector.Mode.SILENT, "disabled service silences music")
	assert_false(ambience.is_active(), "disabled service silences ambience")
	assert_false(service.play_ui_click(), "disabled service plays nothing")
	service.set_enabled(true)
	assert_eq(music.get_mode(), MusicDirector.Mode.MATCH, "re-enabled service restarts match music")
	assert_true(ambience.is_active(), "re-enabled service restarts ambience")


func test_world_signals_drive_cues_and_stings() -> void:
	var host := _make_host(&"mainland", true)
	host.set_team_override(1, 1)
	var service: AudioCueService = _make_service_in(host)
	var world: FakeAudioWorld = host.world
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	var camp := FakeAudioEntity.new()
	camp.owner_player_id = 1
	camp.definition = {"building_id": &"building.campfire"}
	world.add_child(camp)
	assert_eq(service.get_campfire_level(), 0.0, "no owned buildings yet")
	world.age_advanced.emit(2, &"age.settlement", &"age.fortress")
	assert_eq(service.get_played_count(AudioCueService.CUE_AGE_ADVANCED), 0, "other players' age-ups are ignored")
	world.age_advanced.emit(1, &"age.settlement", &"age.fortress")
	assert_eq(service.get_played_count(AudioCueService.CUE_AGE_ADVANCED), 1)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_AGE_UP, "age-up plays the fanfare sting")
	service.advance(4.0)
	assert_eq(music.get_active_sting(), &"", "fanfare is a one-shot")
	world.research_completed.emit(1, &"tech.masonry")
	assert_eq(service.get_played_count(AudioCueService.CUE_RESEARCH_COMPLETED), 1)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_RESEARCH, "research plays the jingle sting")
	service.advance(2.0)
	assert_eq(music.get_active_sting(), &"")
	# Building placed: only own, unconstructed buildings from entity_spawned.
	var site := FakeAudioEntity.new()
	site.owner_player_id = 1
	site.constructed = false
	site.definition = {"building_id": &"building.barracks"}
	world.add_child(site)
	var enemy_site := FakeAudioEntity.new()
	enemy_site.owner_player_id = 2
	enemy_site.constructed = false
	enemy_site.definition = {"building_id": &"building.barracks"}
	world.add_child(enemy_site)
	var unit := FakeAudioEntity.new()
	unit.owner_player_id = 1
	unit.constructed = true
	world.add_child(unit)
	world.entity_spawned.emit(site)
	world.entity_spawned.emit(enemy_site)
	world.entity_spawned.emit(unit)
	assert_eq(service.get_played_count(AudioCueService.CUE_BUILDING_PLACED), 1, "only own construction sites play the placed cue")
	service.advance(AudioCueService.STATE_POLL_INTERVAL + 0.01)
	assert_eq(service.get_campfire_level(), 0.0, "entity_spawned alone does not add to get_buildings")
	world.buildings = [camp]
	service.advance(AudioCueService.STATE_POLL_INTERVAL + 0.01)
	assert_eq(service.get_campfire_level(), 1.0, "own campfire raises the fire bed target on the poll interval")
	assert_almost_eq(ambience.get_target(AmbienceDirector.BED_FIRE), 1.0, 0.0001)
	service.advance(0.2)
	assert_true(ambience.get_level(AmbienceDirector.BED_FIRE) > 0.0, "fire bed fades in from world state")
	world.building_completed.emit(camp)
	var enemy_camp := FakeAudioEntity.new()
	enemy_camp.owner_player_id = 2
	enemy_camp.definition = {"building_id": &"building.campfire"}
	world.add_child(enemy_camp)
	world.building_completed.emit(enemy_camp)
	assert_eq(service.get_played_count(AudioCueService.CUE_BUILDING_COMPLETED), 1, "building completion is local-ownership only")
	world.capture_site_owner_changed.emit(&"site.a", 1, 1)
	world.capture_site_owner_changed.emit(&"site.b", 2, 2)
	assert_eq(service.get_played_count(AudioCueService.CUE_SITE_CAPTURED), 1, "only local team captures play the cue")
	world.feedback.emit(1, "Not enough wood.", true)
	world.feedback.emit(1, "Not enough stone.", true)
	world.feedback.emit(2, "Not enough wood.", true)
	world.feedback.emit(1, "Construction site placed: Barracks.", false)
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_DENY), 1, "error feedback plays one throttled deny cue")
	service.advance(AudioCueService.DENY_COOLDOWN + 0.05)
	world.feedback.emit(1, "Invalid placement.", true)
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_DENY), 2)
	# World-derived ambience targets: mainland with water -> water bed already snapped.
	assert_eq(service.get_water_level(), 0.8, "mainland with water raises the water bed target")
	assert_almost_eq(ambience.get_target(AmbienceDirector.BED_WATER), 0.8, 0.0001)
	assert_almost_eq(ambience.get_level(AmbienceDirector.BED_WATER), 0.8, 0.0001, "initial ambience is snapped to world state")


func test_combat_hit_under_attack_and_combat_layer() -> void:
	var host := _make_host(&"sea", false)
	host.set_team_override(1, 1)
	var service: AudioCueService = _make_service_in(host)
	var world: FakeAudioWorld = host.world
	var music: MusicDirector = service.get_music_director()
	var own := FakeAudioEntity.new()
	own.owner_player_id = 1
	own.position = Vector3(4.0, 0.0, 2.0)
	world.add_child(own)
	world.entities[10] = own
	var enemy := FakeAudioEntity.new()
	enemy.owner_player_id = 2
	enemy.position = Vector3(8.0, 0.0, 2.0)
	world.add_child(enemy)
	world.entities[20] = enemy
	assert_eq(service.get_water_level(), 1.0, "sea archetype starts with the full water bed")
	assert_almost_eq(service.get_ambience_director().get_level(AmbienceDirector.BED_WATER), 1.0, 0.0001, "initial ambience is snapped to the world state")
	EventBus.publish(&"combat_hit", {"attacker_id": 20, "target_id": 10, "damage": 12.0, "position": Vector3(4.0, 0.0, 2.0)})
	assert_eq(service.get_played_count(AudioCueService.CUE_UNDER_ATTACK), 1, "enemy hitting own entity triggers the alert")
	var alert: Dictionary = service.get_history().back()
	assert_eq(alert.get("cue_id", &""), AudioCueService.CUE_UNDER_ATTACK)
	var alert_position: Vector3 = alert.get("position", Vector3.ZERO)
	assert_almost_eq(alert_position.x, 4.0, 0.001, "alert is positioned at the attacked entity")
	assert_eq(music.get_combat_mix(), 0.0, "combat layer responds on advance")
	service.advance(MusicDirector.COMBAT_FADE_IN_SECONDS)
	assert_greater(music.get_combat_mix(), 0.9, "combat cues crossfade the combat layer in")
	assert_greater(music.get_combat_gain(), 0.3)
	EventBus.publish(&"combat_hit", {"attacker_id": 20, "target_id": 10, "damage": 4.0})
	assert_eq(service.get_played_count(AudioCueService.CUE_UNDER_ATTACK), 1, "under-attack alerts are rate-limited")
	# Own attack on an enemy does not alert; other combat topics still drive intensity.
	service.advance(AudioCueService.UNDER_ATTACK_COOLDOWN)
	assert_greater(service.get_music_director().get_combat_gain(), 0.0, "repeated activity holds the combat layer up")
	EventBus.publish(&"combat_hit", {"attacker_id": 10, "target_id": 20, "damage": 7.0})
	assert_eq(service.get_played_count(AudioCueService.CUE_UNDER_ATTACK), 1, "own attacks do not trigger under-attack")
	service.advance(0.1)
	EventBus.publish(&"combat_hit", {"attacker_id": 20, "target_id": 10, "damage": 3.0})
	assert_eq(service.get_played_count(AudioCueService.CUE_UNDER_ATTACK), 2, "alert returns after the cooldown")
	EventBus.publish(&"ability_cast", {"position": Vector3.ZERO})
	EventBus.publish(&"unit_died", {"position": Vector3.ZERO})
	assert_eq(service.get_played_count(AudioCueService.CUE_COMBAT_HIT), 4, "every combat_hit plays its cue")
	assert_eq(service.get_played_count(AudioCueService.CUE_UNIT_DIED), 1)
	# Quiet period fades the combat layer back out.
	service.advance(MusicDirector.COMBAT_HOLD_SECONDS + MusicDirector.COMBAT_FADE_OUT_SECONDS + 0.5)
	assert_eq(music.get_combat_mix(), 0.0, "combat layer fades out after the quiet period")


func test_result_handling_pause_fallback_and_detach() -> void:
	var host := _make_host(&"mainland", false)
	host.set_team_override(1, 1)
	var service: AudioCueService = _make_service_in(host)
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	service.set_auto_process(true)
	var clock_before: float = service.get_clock()
	service._process(0.25)
	assert_greater(service.get_clock(), clock_before + 0.24, "auto process advances the service clock")
	var music_clock: float = music.get_clock()
	assert_almost_eq(music_clock, service.get_clock(), 0.001, "service advance drives the music director clock")
	service.set_auto_process(false)
	assert_true(music.is_paused(), "pause freezes and ducks music")
	assert_almost_eq(music.get_bed_gain(), MusicDirector.PAUSE_DUCK_GAIN, 0.0001)
	assert_almost_eq(ambience.get_duck_gain(), AmbienceDirector.PAUSE_DUCK_GAIN, 0.0001)
	var frozen: float = service.get_clock()
	var frozen_music: float = music.get_clock()
	service._process(1.0)
	assert_almost_eq(service.get_clock(), frozen, 0.0001, "manual _process tick is ignored while auto process is off")
	assert_almost_eq(music.get_clock(), frozen_music, 0.0001)
	service.set_auto_process(true)
	assert_false(music.is_paused(), "resume releases the pause duck")
	service.advance(MusicDirector.PAUSE_DUCK_FADE_SECONDS + 0.1)
	assert_almost_eq(music.get_bed_gain(), 1.0, 0.0001)
	host.world.match_ended.emit(1)
	assert_true(service.is_result_handled())
	assert_eq(service.get_played_count(AudioCueService.CUE_VICTORY), 1)
	assert_eq(music.get_mode(), MusicDirector.Mode.RESULT)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_VICTORY)
	host.world.match_ended.emit(2)
	assert_eq(service.get_played_count(AudioCueService.CUE_DEFEAT), 0, "first result wins; repeated match_ended ignored")
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_VICTORY)
	# Poll fallback for hosts that end without emitting (fresh host, defeat by winner id).
	var host2 := _make_host(&"mainland", false)
	host2.set_team_override(1, 1)
	var service2: AudioCueService = _make_service_in(host2)
	var music2: MusicDirector = service2.get_music_director()
	service2.advance(AudioCueService.STATE_POLL_INTERVAL + 0.01)
	assert_false(service2.is_result_handled(), "match in progress does not resolve a result")
	host2.over = true
	host2.winner = 2
	service2.advance(AudioCueService.STATE_POLL_INTERVAL + 0.01)
	assert_true(service2.is_result_handled(), "poll fallback resolves the result")
	assert_eq(service2.get_played_count(AudioCueService.CUE_DEFEAT), 1)
	assert_eq(music2.get_mode(), MusicDirector.Mode.RESULT)
	assert_eq(music2.get_active_sting(), MusicDirector.TRACK_DEFEAT)
	# Draw result: beds stop, no victory/defeat sting.
	var host3 := _make_host(&"mainland", false)
	var service3: AudioCueService = _make_service_in(host3)
	var music3: MusicDirector = service3.get_music_director()
	host3.over = true
	host3.winner = 0
	service3.advance(AudioCueService.STATE_POLL_INTERVAL + 0.01)
	assert_true(service3.is_result_handled())
	assert_eq(service3.get_played_count(AudioCueService.CUE_VICTORY), 0)
	assert_eq(service3.get_played_count(AudioCueService.CUE_DEFEAT), 0)
	assert_eq(music3.get_active_sting(), &"")
	# Detach releases world connections and stops both directors.
	assert_eq(host.world.get_signal_connection_list(&"age_advanced").size(), 1, "service listens to world signals")
	service.detach()
	assert_eq(host.world.get_signal_connection_list(&"age_advanced").size(), 0, "detach drops world connections")
	assert_eq(service.get_music_director().get_mode(), MusicDirector.Mode.SILENT)
	assert_false(service.get_ambience_director().is_active())
	var played_before: int = service.get_played_count()
	host.world.research_completed.emit(1, &"tech.after_detach")
	EventBus.publish(&"combat_hit", {"damage": 1.0})
	assert_eq(service.get_played_count(), played_before, "detached service ignores world signals and events")
	service.set_enabled(false)
	var listeners_after_detach: int = EventBus.get_listener_count(&"combat_hit")
	service.attach()
	assert_eq(EventBus.get_listener_count(&"combat_hit"), listeners_after_detach + 1, "attach re-subscribes exactly once")


## ---- Test doubles for host/world integration -------------------------------

class FakeAudioMap:
	extends RefCounted
	var map_type_id: StringName = &"mainland"
	var water: bool = true

	func has_water() -> bool:
		return water


class FakeAudioEntity:
	extends Node3D
	var owner_player_id: int = 1
	var definition: Dictionary = {}
	var constructed: bool = true

	func is_constructed() -> bool:
		return constructed


class FakeAudioWorld:
	extends Node
	signal match_ended(winner_player_id: int)
	signal player_eliminated(player_id: int)
	signal entity_spawned(entity: Variant)
	signal building_completed(building: Variant)
	signal feedback(player_id: int, message: String, is_error: bool)
	signal research_completed(player_id: int, tech_id: StringName)
	signal age_advanced(player_id: int, previous_age_id: StringName, new_age_id: StringName)
	signal hero_died(player_id: int, hero_id: StringName)
	signal capture_site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int)

	var map_type: StringName = &"mainland"
	var has_water_feature: bool = true
	var buildings: Array = []
	var entities: Dictionary = {}
	var teams: Dictionary = {}

	func get_map_definition() -> Variant:
		var map_definition := FakeAudioMap.new()
		map_definition.map_type_id = map_type
		map_definition.water = has_water_feature
		return map_definition

	func get_buildings(_player_id: int) -> Array:
		return buildings

	func get_entity_by_id(entity_id: int) -> Variant:
		return entities.get(entity_id, null)

	func get_player_team(player_id: int) -> int:
		return int(teams.get(player_id, player_id))

	func get_active_player_ids() -> Array[int]:
		var ids: Array[int] = []
		for raw_id: Variant in teams.keys():
			ids.append(int(raw_id))
		return ids


class FakeAudioHost:
	extends Node
	var world: FakeAudioWorld = FakeAudioWorld.new()
	var over: bool = false
	var winner: int = 0

	func _init() -> void:
		world.name = "FakeWorld"
		add_child(world)

	func get_world() -> Variant:
		return world

	func is_match_over() -> bool:
		return over

	func get_winner_player_id() -> int:
		return winner

	func set_team_override(player_id: int, team_id: int) -> void:
		world.teams[player_id] = team_id

	func set_map_type(map_type: StringName, water_feature: bool) -> void:
		world.map_type = map_type
		world.has_water_feature = water_feature


func _make_host(map_type: StringName, water_feature: bool) -> FakeAudioHost:
	var host := FakeAudioHost.new()
	host.name = "FakeAudioHost"
	host.set_map_type(map_type, water_feature)
	host.set_team_override(1, 1)
	host.set_team_override(2, 2)
	add_root_node(host)
	return host


func _make_service_in(host: FakeAudioHost) -> AudioCueService:
	var service := AudioCueService.new()
	service.name = "AudioCueService"
	_services.append(service)
	host.add_child(service)
	return service
