extends "res://tests/framework/test_case.gd"
## AmbienceDirector contract: sampled CC0 wind/birds, water and campfire OGG
## loops with runtime loop flags plus deterministic synthesized fallback
## (seamless, peak-limited, low volume), gentle level fades, pause ducking,
## SFX-bus routing with live mute, and headless lifecycle.

var _owned: Array[Node] = []
var _level_events: Array[Dictionary] = []


func after_each() -> void:
	for node: Node in _owned:
		if is_instance_valid(node) and node.is_inside_tree():
			node.queue_free()
	_owned.clear()
	_level_events.clear()
	GameSettings.set_value(&"master_volume", 100)
	GameSettings.set_value(&"music_volume", 100)
	GameSettings.set_value(&"sfx_volume", 100)
	GameSettings.apply_to_engine()
	AudioSettingsApplier.reset_buses()
	AudioCueCatalog.set_sampled_assets_enabled(true)
	AmbienceDirector.clear_stream_cache()
	ProceduralAudioSynth.clear_tables()
	EventBus.reset()


func _make_director() -> AmbienceDirector:
	var holder := Node.new()
	holder.name = "AmbienceTestHolder"
	add_root_node(holder)
	_owned.append(holder)
	var director := AmbienceDirector.new()
	holder.add_child(director)
	return director


func _on_bed_level_changed(bed_id: StringName, level: float) -> void:
	_level_events.append({"bed": bed_id, "level": level})


func test_beds_catalogue_and_synthesis_measurements() -> void:
	var ids: Array[StringName] = AmbienceDirector.get_bed_ids()
	assert_eq(ids.size(), 3, "wind/birds, water and campfire beds")
	assert_eq(ids, AmbienceDirector.BED_IDS)
	for expected: StringName in [AmbienceDirector.BED_WIND, AmbienceDirector.BED_WATER, AmbienceDirector.BED_FIRE]:
		var label: String = String(expected)
		assert_true(ids.has(expected), "catalogue lists %s" % label)
		var spec: Dictionary = AmbienceDirector.get_bed_spec(expected)
		assert_eq(spec.get("bed_id", &""), expected)
		assert_true(bool(spec.get("loop", false)), "%s loops" % label)
		assert_false(String(spec.get("description", "")).is_empty())
		var asset_path: String = str(spec.get("asset_path", ""))
		assert_true(asset_path.begins_with("res://assets/audio/ambience/"), "%s uses an ambience asset path" % label)
		assert_true(FileAccess.file_exists(asset_path), "%s sampled asset exists" % label)
		assert_true(ResourceLoader.exists(asset_path), "%s sampled asset imports" % label)
		var raw_stream: AudioStream = AmbienceDirector.get_stream(expected)
		assert_true(raw_stream is AudioStreamOggVorbis, "%s sampled stream is OGG" % label)
		var ogg: AudioStreamOggVorbis = raw_stream as AudioStreamOggVorbis
		if ogg != null:
			assert_not_null(ogg)
			assert_true(AmbienceDirector.get_stream(expected) == ogg, "beds are cached per id")
			assert_eq(ogg.resource_path, asset_path, "%s loads its sampled asset" % label)
			assert_true(ogg.loop, "%s runtime loop flag is set" % label)
			assert_almost_eq(ogg.get_length(), float(spec["length_seconds"]), 0.01, "%s sampled length matches spec" % label)
		var stream: AudioStreamWAV = AmbienceDirector.synthesize_bed(expected)
		assert_not_null(stream)
		if stream == null:
			continue
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(stream.mix_rate, ProceduralAudioSynth.SAMPLE_RATE)
		assert_false(stream.stereo)
		assert_true(stream.resource_path.is_empty(), "fallback beds are synthesized in memory")
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD)
		var frames: int = stream.data.size() / 2
		assert_eq(stream.loop_begin, 0)
		assert_eq(stream.loop_end, frames, "bed loop spans the whole buffer")
		assert_eq(frames, int(round(float(spec["length_seconds"]) * float(stream.mix_rate))))
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(stream)
		var measured: Dictionary = AmbienceDirector.measure_bed(expected)
		assert_eq(int(measured.get("frames", -1)), frames, "measure_bed reports fallback metrics")
		assert_almost_eq(float(metrics["duration"]), float(spec["length_seconds"]), 0.001)
		assert_true(float(metrics["peak"]) <= ProceduralAudioSynth.PEAK_LIMIT + 0.001)
		assert_true(float(metrics["peak"]) >= 0.65)
		assert_true(float(metrics["rms"]) > 0.05 and float(metrics["rms"]) < 0.3, "%s RMS is a soft bed" % label)
		assert_eq(int(metrics["clipped"]), 0)
		assert_less_equal(float(metrics["seam_step"]), float(metrics["max_step"]) + 0.0001, "%s seam stays within noise sample steps" % label)
		for band: String in ["low_rms", "mid_rms", "high_rms"]:
			assert_greater(float(metrics[band]), 0.01, "%s has %s energy" % [label, band])
	# Character checks from the synthesized fallback: fire is low-heavy, water
	# has body + hiss, wind has airy mids/highs.
	var fire: Dictionary = AmbienceDirector.measure_bed(AmbienceDirector.BED_FIRE)
	assert_greater(float(fire["low_rms"]), float(fire["high_rms"]) * 2.0, "campfire is dominated by low rumble")
	var water: Dictionary = AmbienceDirector.measure_bed(AmbienceDirector.BED_WATER)
	assert_greater(float(water["low_rms"]), float(water["high_rms"]), "waves carry low body with hiss on top")
	var wind: Dictionary = AmbienceDirector.measure_bed(AmbienceDirector.BED_WIND)
	assert_greater(float(wind["mid_rms"]), 0.03, "wind gust band sits in the mids")
	# Determinism per seed.
	var wind_spec: Dictionary = AmbienceDirector.get_bed_spec(AmbienceDirector.BED_WIND)
	var seed_value: int = int(wind_spec["seed"])
	var rebuilt: AudioStreamWAV = AmbienceDirector.synthesize_bed(AmbienceDirector.BED_WIND, seed_value)
	var rebuilt_again: AudioStreamWAV = AmbienceDirector.synthesize_bed(AmbienceDirector.BED_WIND, seed_value)
	assert_eq(rebuilt_again.data, rebuilt.data, "same seed reproduces identical PCM")
	var reseeded: AudioStreamWAV = AmbienceDirector.synthesize_bed(AmbienceDirector.BED_WIND, seed_value + 5)
	assert_true(reseeded.data != rebuilt.data, "different seed produces a different texture")
	assert_eq(reseeded.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_null(AmbienceDirector.get_stream(&"ambience.unknown"))
	assert_null(AmbienceDirector.synthesize_bed(&"ambience.unknown"))
	assert_eq(int(AmbienceDirector.measure_bed(&"ambience.unknown").get("frames", -1)), 0)
	assert_true(AmbienceDirector.get_bed_spec(&"ambience.unknown").is_empty())
	assert_eq(AmbienceDirector.BUS_AMBIENCE, &"SFX", "ambience beds follow the SFX bus")
	assert_true(AmbienceDirector.BED_GAIN.values().all(func(gain: Variant) -> bool: return float(gain) <= 0.25), "bed gains stay low under SFX")


func test_fallback_stream_when_sampled_assets_disabled() -> void:
	AudioCueCatalog.set_sampled_assets_enabled(false)
	AmbienceDirector.clear_stream_cache()
	for bed_id: StringName in AmbienceDirector.BED_IDS:
		var raw_stream: AudioStream = AmbienceDirector.get_stream(bed_id)
		assert_true(raw_stream is AudioStreamWAV, "%s falls back to WAV synthesis" % String(bed_id))
		var stream: AudioStreamWAV = raw_stream as AudioStreamWAV
		if stream == null:
			continue
		assert_true(stream.resource_path.is_empty(), "%s fallback is in memory" % String(bed_id))
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s fallback loops" % String(bed_id))
		var expected: AudioStreamWAV = AmbienceDirector.synthesize_bed(bed_id)
		assert_eq(stream.data, expected.data, "%s runtime fallback matches synthesize_bed" % String(bed_id))
		assert_true(AmbienceDirector.get_stream(bed_id) == stream, "%s fallback is cached" % String(bed_id))
	AudioCueCatalog.set_sampled_assets_enabled(true)
	AmbienceDirector.clear_stream_cache()
	var restored: AudioStream = AmbienceDirector.get_stream(AmbienceDirector.BED_FIRE)
	assert_true(restored is AudioStreamOggVorbis, "re-enabling sampled assets restores OGG playback")
	assert_eq(restored.resource_path, str(AmbienceDirector.get_bed_spec(AmbienceDirector.BED_FIRE)["asset_path"]))
	assert_true((restored as AudioStreamOggVorbis).loop, "restored bed keeps runtime loop flag")


func test_levels_fade_snap_and_stop() -> void:
	var director: AmbienceDirector = _make_director()
	director.bed_level_changed.connect(_on_bed_level_changed)
	assert_false(director.is_active())
	assert_eq(director.get_player_count(), 0, "players are created on start_ambience")
	for bed_id: StringName in AmbienceDirector.BED_IDS:
		assert_eq(director.get_effective_gain(bed_id), 0.0, "inactive ambience is silent")
	director.start_ambience()
	assert_true(director.is_active())
	assert_eq(director.get_bus_name(), &"SFX")
	assert_eq(director.get_player_count(), 3)
	for bed_id: StringName in AmbienceDirector.BED_IDS:
		var player: AudioStreamPlayer = director.get_player(bed_id)
		assert_not_null(player)
		assert_true(player.playing, "%s loops while ambience is active" % String(bed_id))
		assert_eq(player.bus, &"SFX", "%s player is routed to SFX" % String(bed_id))
		var bed_stream: AudioStream = AmbienceDirector.get_stream(bed_id)
		assert_true(bed_stream is AudioStreamOggVorbis, "%s plays the sampled OGG loop" % String(bed_id))
		assert_true((bed_stream as AudioStreamOggVorbis).loop, "%s loop flag set at runtime" % String(bed_id))
		assert_eq(player.stream, bed_stream)
		assert_eq(director.get_level(bed_id), 0.0, "beds start silent")
		assert_almost_eq(player.volume_db, ProceduralAudioSynth.SILENCE_DB, 0.001)
	# Water fades in gently over FADE_SECONDS (linear ramp from 0 to 1).
	director.set_water_level(0.5)
	assert_eq(director.get_target(AmbienceDirector.BED_WATER), 0.5)
	assert_eq(director.get_level(AmbienceDirector.BED_WATER), 0.0, "target changes do not snap levels")
	director.advance(AmbienceDirector.FADE_SECONDS * 0.25)
	assert_almost_eq(director.get_level(AmbienceDirector.BED_WATER), 0.25, 0.001, "quarter fade time reaches 0.25 toward a 0.5 target")
	var water_player: AudioStreamPlayer = director.get_player(AmbienceDirector.BED_WATER)
	var expected_gain: float = float(AmbienceDirector.BED_GAIN[AmbienceDirector.BED_WATER]) * 0.25
	assert_almost_eq(director.get_effective_gain(AmbienceDirector.BED_WATER), expected_gain, 0.0001)
	assert_almost_eq(water_player.volume_db, ProceduralAudioSynth.gain_to_db(expected_gain), 0.01, "player volume_db follows the faded gain")
	assert_greater(float(_level_events.size()), 0.0, "fades emit bed_level_changed")
	director.advance(AmbienceDirector.FADE_SECONDS * 2.0)
	assert_almost_eq(director.get_level(AmbienceDirector.BED_WATER), 0.5, 0.0001, "levels clamp at their target")
	assert_almost_eq(director.get_effective_gain(AmbienceDirector.BED_WATER), float(AmbienceDirector.BED_GAIN[AmbienceDirector.BED_WATER]) * 0.5, 0.0001)
	# Clamping and invalid input.
	director.set_campfire_level(3.0)
	assert_eq(director.get_target(AmbienceDirector.BED_FIRE), 1.0, "campfire target clamps to 1")
	director.set_wind_level(-2.0)
	assert_eq(director.get_target(AmbienceDirector.BED_WIND), 0.0, "wind target clamps to 0")
	director.set_water_level(NAN)
	assert_eq(director.get_target(AmbienceDirector.BED_WATER), 0.0, "non-finite levels are ignored")
	director.set_campfire_level(1.0)
	director.snap_levels()
	assert_eq(director.get_level(AmbienceDirector.BED_FIRE), 1.0, "snap_levels jumps to the target")
	assert_eq(director.get_level(AmbienceDirector.BED_WATER), 0.0)
	assert_almost_eq(director.get_effective_gain(AmbienceDirector.BED_FIRE), float(AmbienceDirector.BED_GAIN[AmbienceDirector.BED_FIRE]), 0.0001)
	director.advance(0.0)
	director.advance(-1.0)
	director.advance(INF)
	# Stop releases every player and zeroes the mix.
	director.stop_all()
	assert_false(director.is_active())
	for bed_id: StringName in AmbienceDirector.BED_IDS:
		var player: AudioStreamPlayer = director.get_player(bed_id)
		assert_false(player.playing, "%s player stops" % String(bed_id))
		assert_null(player.stream)
		assert_eq(director.get_level(bed_id), 0.0)
		assert_eq(director.get_effective_gain(bed_id), 0.0)
	assert_null(director.get_player(&"ambience.unknown"))
	assert_eq(director.get_level(&"ambience.unknown"), 0.0)


func test_pause_duck_bus_routing_and_auto_process() -> void:
	var director: AmbienceDirector = _make_director()
	director.start_ambience()
	director.set_wind_level(1.0)
	director.snap_levels()
	var wind_gain: float = director.get_effective_gain(AmbienceDirector.BED_WIND)
	assert_almost_eq(wind_gain, float(AmbienceDirector.BED_GAIN[AmbienceDirector.BED_WIND]), 0.0001)
	var wind_player: AudioStreamPlayer = director.get_player(AmbienceDirector.BED_WIND)
	director.set_paused(true)
	assert_true(director.is_paused())
	assert_almost_eq(director.get_duck_gain(), AmbienceDirector.PAUSE_DUCK_GAIN, 0.0001, "pause snaps the ambience duck")
	assert_almost_eq(director.get_effective_gain(AmbienceDirector.BED_WIND), wind_gain * AmbienceDirector.PAUSE_DUCK_GAIN, 0.0001)
	assert_almost_eq(wind_player.volume_db, ProceduralAudioSynth.gain_to_db(director.get_effective_gain(AmbienceDirector.BED_WIND)), 0.01)
	director.set_paused(false)
	assert_almost_eq(director.get_duck_gain(), AmbienceDirector.PAUSE_DUCK_GAIN, 0.0001, "unpause ramps back in advance")
	director.advance(AmbienceDirector.PAUSE_DUCK_FADE_SECONDS * 0.5)
	assert_almost_eq(director.get_duck_gain(), AmbienceDirector.PAUSE_DUCK_GAIN + 0.5, 0.01)
	director.advance(AmbienceDirector.PAUSE_DUCK_FADE_SECONDS)
	assert_almost_eq(director.get_duck_gain(), 1.0, 0.0001)
	# Auto process drives fades.
	assert_false(director.is_auto_processing())
	director.set_auto_process(true)
	assert_true(director.is_auto_processing())
	director.set_water_level(1.0)
	director._process(AmbienceDirector.FADE_SECONDS * 0.5)
	assert_almost_eq(director.get_level(AmbienceDirector.BED_WATER), 0.5, 0.02, "auto process fades beds")
	director.set_auto_process(false)
	var frozen: float = director.get_level(AmbienceDirector.BED_WATER)
	director._process(2.0)
	assert_almost_eq(director.get_level(AmbienceDirector.BED_WATER), frozen, 0.0001, "disabled auto process freezes fades")
	# Buses: ambience on SFX -> Master; live sliders mute it.
	var sfx_index: int = AudioServer.get_bus_index(AmbienceDirector.BUS_AMBIENCE)
	assert_true(sfx_index != -1, "SFX bus exists")
	assert_eq(AudioServer.get_bus_send(sfx_index), &"Master", "SFX sends to Master")
	GameSettings.set_value(&"sfx_volume", 0)
	GameSettings.apply_to_engine()
	assert_true(AudioServer.is_bus_mute(sfx_index), "SFX slider at 0 mutes ambience")
	GameSettings.set_value(&"sfx_volume", 60)
	GameSettings.apply_to_engine()
	assert_false(AudioServer.is_bus_mute(sfx_index))
	assert_almost_eq(AudioServer.get_bus_volume_db(sfx_index), linear_to_db(0.6), 0.01, "SFX slider 60% -> -4.4 dB")
	GameSettings.set_value(&"master_volume", 0)
	GameSettings.apply_to_engine()
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "master mute silences everything")
	assert_eq(wind_player.bus, &"SFX", "players keep their bus while buses are muted")
	GameSettings.set_value(&"master_volume", 100)
	GameSettings.set_value(&"sfx_volume", 100)
	GameSettings.apply_to_engine()
	director.detach()
	assert_false(director.is_active())
	assert_eq(director.get_effective_gain(AmbienceDirector.BED_WIND), 0.0)


func test_headless_lifecycle_releases_players() -> void:
	GameSettings.ensure_loaded()
	var tree_root: Node = get_scene_tree().root
	var players_before: int = _count_players(tree_root)
	var holder := Node.new()
	holder.name = "AmbienceLifecycleHolder"
	add_root_node(holder)
	var director := AmbienceDirector.new()
	holder.add_child(director)
	director.set_auto_process(true)
	director.start_ambience()
	director.set_wind_level(1.0)
	director.set_water_level(1.0)
	director.set_campfire_level(1.0)
	director.snap_levels()
	var weak_director: WeakRef = weakref(director)
	var weak_player: WeakRef = weakref(director.get_player(AmbienceDirector.BED_FIRE))
	assert_eq(_count_players(holder), 3, "three ambience players while alive")
	holder.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_null(weak_director.get_ref(), "freed AmbienceDirector is released")
	assert_null(weak_player.get_ref(), "freed ambience player is released")
	assert_eq(_count_players(tree_root), players_before, "no AudioStreamPlayer survives its director")


func _count_players(node: Node) -> int:
	if not is_instance_valid(node):
		return 0
	var count: int = 0
	for child: Node in node.get_children():
		if child is AudioStreamPlayer:
			count += 1
		count += _count_players(child)
	return count
