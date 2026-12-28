extends "res://tests/framework/test_case.gd"
## MusicDirector + MusicTrackRenderer contract: track catalogue, curated CC0
## sampled OGG loading with runtime loop flags and deterministic synthesis
## fallback (peak-limited, click-free loops, fades on stings), objective
## RMS/peak/band measurements, the menu/match/result state machine with true
## calm<->combat crossfade and one-shot stings, pause ducking, Music-bus
## routing with live GameSettings mute/volume, and headless lifecycle safety.

var _owned: Array[Node] = []


func after_each() -> void:
	for node: Node in _owned:
		if is_instance_valid(node) and node.is_inside_tree():
			node.queue_free()
	_owned.clear()
	_restore_volumes()
	AudioCueCatalog.set_sampled_assets_enabled(true)
	MusicDirector.clear_stream_cache()
	ProceduralAudioSynth.clear_tables()
	EventBus.reset()


func _track_tree() -> Node:
	var holder := Node.new()
	holder.name = "MusicTestHolder"
	add_root_node(holder)
	_owned.append(holder)
	return holder


func _make_director(in_tree: bool = true) -> MusicDirector:
	var director := MusicDirector.new()
	if in_tree:
		_track_tree().add_child(director)
	return director


func _restore_volumes() -> void:
	GameSettings.set_value(&"master_volume", 100)
	GameSettings.set_value(&"music_volume", 100)
	GameSettings.set_value(&"sfx_volume", 100)
	GameSettings.apply_to_engine()
	AudioSettingsApplier.reset_buses()


func _assert_player_matches_gain(player: AudioStreamPlayer, gain: float, label: String) -> void:
	var expected_db: float = ProceduralAudioSynth.gain_to_db(gain)
	assert_almost_eq(player.volume_db, expected_db, 0.01, "%s volume_db follows linear gain" % label)


func test_catalogue_specs_are_consistent() -> void:
	var ids: Array[StringName] = MusicDirector.get_track_ids()
	assert_eq(ids.size(), 7, "seven tracks: menu, calm, combat, 4 stings")
	for expected: StringName in [
		MusicDirector.TRACK_MENU, MusicDirector.TRACK_CALM, MusicDirector.TRACK_COMBAT,
		MusicDirector.TRACK_VICTORY, MusicDirector.TRACK_DEFEAT, MusicDirector.TRACK_AGE_UP,
		MusicDirector.TRACK_RESEARCH,
	]:
		assert_true(ids.has(expected), "catalogue lists %s" % String(expected))
		var spec: Dictionary = MusicDirector.get_track_spec(expected)
		assert_eq(spec.get("track_id", &""), expected)
		assert_false(String(spec.get("display_name", "")).is_empty())
		assert_false((spec.get("instrumentation", []) as Array).is_empty(), "%s lists instrumentation" % String(expected))
		assert_false(String(spec.get("description", "")).is_empty())
		var asset_path: String = str(spec.get("asset_path", ""))
		assert_true(asset_path.begins_with("res://assets/audio/music/"), "%s uses a music asset path" % String(expected))
		assert_true(FileAccess.file_exists(asset_path), "%s sampled asset file exists" % String(expected))
		assert_true(ResourceLoader.exists(asset_path), "%s sampled asset resource imports" % String(expected))
	var menu: Dictionary = MusicDirector.get_track_spec(MusicDirector.TRACK_MENU)
	var calm: Dictionary = MusicDirector.get_track_spec(MusicDirector.TRACK_CALM)
	var combat: Dictionary = MusicDirector.get_track_spec(MusicDirector.TRACK_COMBAT)
	assert_true(bool(menu["loop"]) and bool(calm["loop"]) and bool(combat["loop"]), "music beds loop")
	assert_true(MusicDirector.is_loop_track(MusicDirector.TRACK_MENU) and not MusicDirector.is_sting_track(MusicDirector.TRACK_MENU))
	var menu_length: float = float(menu["length_seconds"])
	assert_true(menu_length >= 20.0 and menu_length <= 90.0, "menu theme is a substantial loop (%.2f)" % menu_length)
	for entry: Dictionary in [menu, calm, combat]:
		var expected_length: float = float(entry["bars"]) * float(entry["beats_per_bar"]) * 60.0 / float(entry["tempo_bpm"])
		assert_almost_eq(float(entry["length_seconds"]), expected_length, 0.001, "loop length matches tempo/bars")
	assert_almost_eq(float(calm["length_seconds"]), float(combat["length_seconds"]), 0.0001, "calm and combat layers share a length")
	assert_almost_eq(float(calm["tempo_bpm"]), float(combat["tempo_bpm"]), 0.0001, "calm and combat layers share a tempo")
	assert_eq(int(calm["bars"]), int(combat["bars"]), "calm and combat layers share a bar grid")
	for sting_id: StringName in MusicDirector.STING_TRACKS:
		var spec: Dictionary = MusicDirector.get_track_spec(sting_id)
		assert_false(bool(spec["loop"]), "%s does not loop" % String(sting_id))
		assert_true(MusicDirector.is_sting_track(sting_id) and not MusicDirector.is_loop_track(sting_id))
		var length: float = float(spec["length_seconds"])
		assert_true(length >= 1.0 and length <= 6.0, "%s is a short one-shot (%.2f s)" % [String(sting_id), length])
	assert_greater(float(MusicDirector.get_track_spec(MusicDirector.TRACK_VICTORY)["length_seconds"]),
		float(MusicDirector.get_track_spec(MusicDirector.TRACK_RESEARCH)["length_seconds"]), "victory is longer than the jingle")
	assert_true(MusicDirector.get_track_spec(&"unknown").is_empty())
	assert_null(MusicDirector.get_stream(&"unknown"))
	assert_null(MusicDirector.synthesize_track(&"unknown"))
	assert_eq(int(MusicDirector.measure_track(&"unknown").get("frames", -1)), 0)


func test_synthesis_is_deterministic_per_seed() -> void:
	var spec: Dictionary = MusicDirector.get_track_spec(MusicDirector.TRACK_CALM)
	var seed_value: int = int(spec["seed"])
	var cached: AudioStreamWAV = MusicDirector.synthesize_track(MusicDirector.TRACK_CALM, seed_value)
	var rebuilt: AudioStreamWAV = MusicDirector.synthesize_track(MusicDirector.TRACK_CALM, seed_value)
	assert_eq(rebuilt.data, cached.data, "same track + seed reproduces identical PCM")
	assert_eq(rebuilt.loop_end, cached.loop_end)
	assert_eq(rebuilt.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	var reseeded: AudioStreamWAV = MusicDirector.synthesize_track(MusicDirector.TRACK_CALM, seed_value + 77)
	assert_true(reseeded.data != cached.data, "a different seed changes the humanized velocities")
	var reseeded_again: AudioStreamWAV = MusicDirector.synthesize_track(MusicDirector.TRACK_CALM, seed_value + 77)
	assert_eq(reseeded_again.data, reseeded.data, "custom seeds are deterministic too")
	var jingle: AudioStreamWAV = MusicDirector.synthesize_track(MusicDirector.TRACK_RESEARCH, 123)
	var jingle_again: AudioStreamWAV = MusicDirector.synthesize_track(MusicDirector.TRACK_RESEARCH, 456)
	assert_eq(jingle.data, jingle_again.data, "fixed jingle synthesis is seed-independent")
	assert_eq(jingle.loop_mode, AudioStreamWAV.LOOP_DISABLED)
	assert_less_equal(float(ProceduralAudioSynth.measure_stream(reseeded)["peak"]), ProceduralAudioSynth.PEAK_LIMIT + 0.001)
	# Wavetable + noise tables are cached statically and reproducible.
	ProceduralAudioSynth.clear_tables()
	var table_a: PackedFloat32Array = ProceduralAudioSynth.get_wave_table(&"horn")
	ProceduralAudioSynth.clear_tables()
	var table_b: PackedFloat32Array = ProceduralAudioSynth.get_wave_table(&"horn")
	assert_eq(table_a, table_b, "wavetables rebuild identically")


func test_fallback_synthesis_when_sampled_assets_disabled() -> void:
	AudioCueCatalog.set_sampled_assets_enabled(false)
	MusicDirector.clear_stream_cache()
	for track_id: StringName in MusicDirector.get_track_ids():
		var spec: Dictionary = MusicDirector.get_track_spec(track_id)
		var raw_stream: AudioStream = MusicDirector.get_stream(track_id)
		assert_true(raw_stream is AudioStreamWAV, "%s falls back to WAV synthesis" % String(track_id))
		var stream: AudioStreamWAV = raw_stream as AudioStreamWAV
		if stream == null:
			continue
		assert_true(stream.resource_path.is_empty(), "%s fallback is in memory" % String(track_id))
		var looped: bool = bool(spec["loop"])
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD if looped else AudioStreamWAV.LOOP_DISABLED, "%s fallback loop flag" % String(track_id))
		var seed_value: int = int(spec["seed"])
		var expected: AudioStreamWAV = MusicDirector.synthesize_track(track_id, seed_value)
		assert_eq(stream.data, expected.data, "%s runtime fallback matches synthesize_track" % String(track_id))
		assert_true(MusicDirector.get_stream(track_id) == stream, "%s fallback is cached" % String(track_id))
		assert_eq(int(MusicDirector.measure_track(track_id).get("frames", -1)), stream.data.size() / 2)
	AudioCueCatalog.set_sampled_assets_enabled(true)
	MusicDirector.clear_stream_cache()
	var restored: AudioStream = MusicDirector.get_stream(MusicDirector.TRACK_CALM)
	assert_true(restored is AudioStreamOggVorbis, "re-enabling sampled assets restores OGG playback")
	assert_eq(restored.resource_path, str(MusicDirector.get_track_spec(MusicDirector.TRACK_CALM)["asset_path"]))
	assert_true((restored as AudioStreamOggVorbis).loop, "restored sampled loop keeps runtime loop flag")


func test_menu_and_match_state_machine_crossfades() -> void:
	var director: MusicDirector = _make_director(true)
	assert_false(director.is_auto_processing(), "directors do not self-advance by default")
	assert_eq(director.get_mode(), MusicDirector.Mode.SILENT)
	assert_eq(director.get_mode_name(), "silent")
	assert_eq(director.get_player_count(), 4, "menu, calm, combat and sting players")
	assert_null(director.get_layer_player(&"unknown"))
	var calm_player: AudioStreamPlayer = director.get_layer_player(&"calm")
	var combat_player: AudioStreamPlayer = director.get_layer_player(&"combat")
	var menu_player: AudioStreamPlayer = director.get_layer_player(&"menu")
	var sting_player: AudioStreamPlayer = director.get_layer_player(&"sting")
	# Menu theme.
	director.start_menu_music()
	assert_eq(director.get_mode(), MusicDirector.Mode.MENU)
	assert_eq(director.get_mode_name(), "menu")
	assert_true(menu_player.playing)
	assert_eq(menu_player.stream, MusicDirector.get_stream(MusicDirector.TRACK_MENU))
	assert_false(calm_player.playing or combat_player.playing or sting_player.playing)
	assert_greater(director.get_menu_gain(), 0.5)
	assert_eq(director.get_calm_gain(), 0.0)
	assert_eq(director.get_combat_gain(), 0.0)
	assert_eq(director.get_sting_gain(), 0.0)
	_assert_player_matches_gain(menu_player, director.get_menu_gain(), "menu")
	_assert_player_matches_gain(calm_player, 0.0, "silent calm")
	assert_true(director.is_music_active())
	director.register_combat_event(1.0)
	director.advance(3.0)
	assert_eq(director.get_combat_mix(), 0.0, "combat events are ignored outside MATCH")
	# Match: calm + combat layers start together, combat silent.
	director.start_match_music()
	assert_eq(director.get_mode(), MusicDirector.Mode.MATCH)
	assert_true(calm_player.playing and combat_player.playing, "both match layers run in sync")
	assert_false(menu_player.playing or sting_player.playing)
	assert_eq(calm_player.stream, MusicDirector.get_stream(MusicDirector.TRACK_CALM))
	assert_eq(combat_player.stream, MusicDirector.get_stream(MusicDirector.TRACK_COMBAT))
	var calm_base: float = director.get_calm_gain()
	assert_greater(calm_base, 0.4)
	assert_eq(director.get_combat_gain(), 0.0)
	assert_eq(director.get_combat_mix(), 0.0)
	_assert_player_matches_gain(combat_player, 0.0, "combat layer starts silent")
	assert_almost_eq(combat_player.volume_db, ProceduralAudioSynth.SILENCE_DB, 0.001)
	# Combat cue crossfades the layer in over COMBAT_FADE_IN_SECONDS.
	director.register_combat_event(1.0)
	director.advance(MusicDirector.COMBAT_FADE_IN_SECONDS * 0.5)
	assert_almost_eq(director.get_combat_mix(), 0.5, 0.01, "halfway through the fade-in")
	assert_greater(director.get_combat_gain(), 0.2)
	assert_true(director.get_calm_gain() < calm_base, "calm layer steps back under combat")
	assert_almost_eq(director.get_calm_gain(), calm_base * 0.5, 0.001, "true crossfade halves calm layer halfway through")
	_assert_player_matches_gain(calm_player, director.get_calm_gain(), "calm under combat")
	_assert_player_matches_gain(combat_player, director.get_combat_gain(), "combat")
	director.advance(MusicDirector.COMBAT_FADE_IN_SECONDS)
	assert_almost_eq(director.get_combat_mix(), 1.0, 0.0001, "combat layer fully faded in")
	assert_almost_eq(director.get_combat_gain(), float(MusicDirector.LAYER_GAIN["combat"]), 0.001)
	assert_almost_eq(director.get_calm_gain(), 0.0, 0.0001, "calm layer fully faded out at full combat mix")
	_assert_player_matches_gain(calm_player, 0.0, "calm silent at full combat")
	# Hold, then fade back out after the quiet period.
	director.register_combat_event(1.0)
	director.advance(MusicDirector.COMBAT_HOLD_SECONDS - 0.1)
	assert_almost_eq(director.get_combat_mix(), 1.0, 0.0001, "hold timer keeps combat intensity up")
	director.advance(0.1)
	var fade_started: float = 1.0 - 0.1 / MusicDirector.COMBAT_FADE_OUT_SECONDS
	assert_almost_eq(director.get_combat_mix(), fade_started, 0.001, "fade-out starts once the hold timer expires")
	director.advance(MusicDirector.COMBAT_FADE_OUT_SECONDS * 0.5)
	assert_almost_eq(director.get_combat_mix(), fade_started - 0.5, 0.001, "quiet-period fade-out is linear")
	director.advance(MusicDirector.COMBAT_FADE_OUT_SECONDS)
	assert_eq(director.get_combat_mix(), 0.0, "combat layer fades out fully after quiet period")
	assert_eq(director.get_combat_gain(), 0.0)
	_assert_player_matches_gain(combat_player, 0.0, "combat layer silent again")
	assert_almost_eq(director.get_calm_gain(), calm_base, 0.001, "calm layer returns to full level")
	assert_true(director.get_calm_gain() <= calm_base)
	# A weaker event first still holds the layer at partial intensity.
	director.register_combat_event(0.5)
	director.advance(MusicDirector.COMBAT_FADE_IN_SECONDS * 2.0)
	assert_almost_eq(director.get_combat_mix(), 0.5, 0.001, "intensity argument scales the target")
	director.stop_all()
	assert_eq(director.get_mode(), MusicDirector.Mode.SILENT)
	assert_false(calm_player.playing or combat_player.playing or menu_player.playing or sting_player.playing)
	assert_null(calm_player.stream)
	assert_eq(director.get_calm_gain(), 0.0)
	assert_false(director.is_music_active())


func test_streams_format_determinism_and_measurements() -> void:
	for track_id: StringName in MusicDirector.get_track_ids():
		var label: String = String(track_id)
		var spec: Dictionary = MusicDirector.get_track_spec(track_id)
		var looped: bool = bool(spec["loop"])
		var asset_path: String = str(spec["asset_path"])
		var raw_stream: AudioStream = MusicDirector.get_stream(track_id)
		assert_true(raw_stream is AudioStreamOggVorbis, "sampled OGG stream for %s" % label)
		var ogg: AudioStreamOggVorbis = raw_stream as AudioStreamOggVorbis
		if ogg != null:
			assert_true(MusicDirector.get_stream(track_id) == ogg, "streams are cached per track")
			assert_eq(ogg.resource_path, asset_path, "%s loads its sampled asset" % label)
			assert_eq(ogg.loop, looped, "runtime loop flag for %s" % label)
			assert_almost_eq(ogg.get_length(), float(spec["length_seconds"]), 0.01, "sampled duration for %s" % label)
		var stream: AudioStreamWAV = MusicDirector.synthesize_track(track_id)
		assert_not_null(stream, "fallback stream for %s" % label)
		if stream == null:
			continue
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(stream.mix_rate, ProceduralAudioSynth.SAMPLE_RATE)
		assert_false(stream.stereo, "mono PCM")
		assert_true(stream.resource_path.is_empty(), "fallback streams are synthesized in memory")
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD if looped else AudioStreamWAV.LOOP_DISABLED, "fallback loop mode for %s" % label)
		var frames: int = stream.data.size() / 2
		assert_eq(frames, int(round(float(spec["length_seconds"]) * float(stream.mix_rate))), "frame count matches length")
		if looped:
			assert_eq(stream.loop_begin, 0)
			assert_eq(stream.loop_end, frames, "loops span the whole buffer")
		else:
			assert_eq(stream.loop_begin, 0)
			assert_eq(stream.loop_end, 0)
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(stream)
		assert_almost_eq(float(metrics["duration"]), float(spec["length_seconds"]), 0.001, "duration for %s" % label)
		assert_true(float(metrics["peak"]) <= ProceduralAudioSynth.PEAK_LIMIT + 0.001, "%s peak %.4f <= limit" % [label, float(metrics["peak"])])
		assert_true(float(metrics["peak"]) >= 0.65, "%s is normalized near the peak limit" % label)
		assert_true(float(metrics["rms"]) > 0.05 and float(metrics["rms"]) < 0.4, "%s RMS %.4f is audible and unclipped" % [label, float(metrics["rms"])])
		assert_eq(int(metrics["clipped"]), 0, "%s has no clipped samples" % label)
		assert_true(absf(float(metrics["dc_offset"])) < 0.01, "%s has no DC bias" % label)
		assert_less_equal(float(metrics["seam_step"]), float(metrics["max_step"]) + 0.0001, "%s seam step stays within normal sample steps" % label)
		assert_less_equal(float(metrics["max_step"]), 0.6, "%s has no discontinuous click steps" % label)
		for band: String in ["low_rms", "mid_rms", "high_rms"]:
			assert_greater(float(metrics[band]), 0.01, "%s has %s energy" % [label, band])
		if looped:
			assert_true(float(metrics["seam_step"]) < 0.05, "%s loop seam is clean (%.4f)" % [label, float(metrics["seam_step"])])
		else:
			assert_eq(metrics["first_sample"], 0.0, "%s starts at zero" % label)
			assert_eq(metrics["last_sample"], 0.0, "%s ends at zero" % label)
	# Spectral character checks from the synthesized fallback band split.
	var victory: Dictionary = MusicDirector.measure_track(MusicDirector.TRACK_VICTORY)
	assert_greater(float(victory["low_rms"]), 0.05, "victory has timpani/brass lows")
	assert_greater(float(victory["mid_rms"]), 0.05, "victory has horn/string mids")
	var defeat: Dictionary = MusicDirector.measure_track(MusicDirector.TRACK_DEFEAT)
	assert_greater(float(defeat["low_rms"]), float(defeat["mid_rms"]), "defeat is low-heavy")
	var research: Dictionary = MusicDirector.measure_track(MusicDirector.TRACK_RESEARCH)
	assert_greater(float(research["high_rms"]), float(research["low_rms"]), "research jingle is bright")
	var menu: Dictionary = MusicDirector.measure_track(MusicDirector.TRACK_MENU)
	assert_greater(float(menu["mid_rms"]), 0.05, "menu theme is carried by mid-range melody")
	var combat: Dictionary = MusicDirector.measure_track(MusicDirector.TRACK_COMBAT)
	assert_greater(float(combat["low_rms"]), float(combat["high_rms"]), "combat layer is drum/low-brass heavy")


func test_stings_duck_beds_and_never_loop() -> void:
	var director: MusicDirector = _make_director(true)
	var calm_player: AudioStreamPlayer = director.get_layer_player(&"calm")
	var combat_player: AudioStreamPlayer = director.get_layer_player(&"combat")
	var sting_player: AudioStreamPlayer = director.get_layer_player(&"sting")
	director.start_match_music()
	director.register_combat_event(0.5)
	director.advance(MusicDirector.COMBAT_FADE_IN_SECONDS)
	assert_almost_eq(director.get_combat_mix(), 0.5, 0.0001, "partial combat intensity keeps both layers audible")
	var calm_before: float = director.get_calm_gain()
	var combat_before: float = director.get_combat_gain()
	assert_greater(calm_before, 0.0, "calm layer is audible before ducking")
	assert_greater(combat_before, 0.0, "combat layer is audible before ducking")
	assert_true(director.play_sting(MusicDirector.TRACK_RESEARCH), "research jingle plays in MATCH")
	assert_eq(director.get_mode(), MusicDirector.Mode.MATCH, "short jingles keep the match running")
	assert_eq(director.get_active_sting(), MusicDirector.TRACK_RESEARCH)
	assert_true(sting_player.playing)
	assert_eq(sting_player.stream, MusicDirector.get_stream(MusicDirector.TRACK_RESEARCH))
	assert_true(sting_player.stream is AudioStreamOggVorbis, "sting uses the sampled OGG asset")
	assert_false((sting_player.stream as AudioStreamOggVorbis).loop, "jingles never loop")
	assert_eq(sting_player.stream.resource_path, str(MusicDirector.get_track_spec(MusicDirector.TRACK_RESEARCH)["asset_path"]))
	assert_almost_eq(director.get_bed_gain(), MusicDirector.STING_DUCK_GAIN, 0.0001, "beds duck instantly for a jingle")
	assert_true(director.get_calm_gain() < calm_before, "calm bed is quieter under the jingle")
	assert_greater(director.get_calm_gain(), 0.0, "calm bed keeps playing softly under the jingle")
	assert_true(director.get_combat_gain() < combat_before, "combat bed is quieter under the jingle")
	assert_almost_eq(director.get_combat_gain(), combat_before * MusicDirector.STING_DUCK_GAIN, 0.0001)
	_assert_player_matches_gain(calm_player, director.get_calm_gain(), "calm under jingle")
	_assert_player_matches_gain(combat_player, director.get_combat_gain(), "combat under jingle")
	_assert_player_matches_gain(sting_player, float(MusicDirector.LAYER_GAIN["sting"]), "jingle")
	var reseach_length: float = float(MusicDirector.get_track_spec(MusicDirector.TRACK_RESEARCH)["length_seconds"])
	director.advance(reseach_length * 0.5)
	assert_eq(director.get_active_sting(), MusicDirector.TRACK_RESEARCH, "sting still active before its length")
	director.advance(reseach_length)
	assert_eq(director.get_active_sting(), &"", "sting clears itself after its length")
	assert_false(sting_player.playing, "sting player stops after the one-shot")
	assert_eq(director.get_sting_gain(), 0.0)
	director.advance(MusicDirector.STING_DUCK_FADE_SECONDS * 2.0)
	assert_almost_eq(director.get_bed_gain(), 1.0, 0.0001, "beds return to full level after the jingle")
	# Age-up fanfare: longer duck, still one-shot, stays in MATCH.
	assert_true(director.play_sting(MusicDirector.TRACK_AGE_UP))
	assert_eq(director.get_mode(), MusicDirector.Mode.MATCH)
	assert_eq(director.get_active_sting(), MusicDirector.TRACK_AGE_UP)
	var fanfare_length: float = float(MusicDirector.get_track_spec(MusicDirector.TRACK_AGE_UP)["length_seconds"])
	director.advance(fanfare_length + 0.6)
	assert_eq(director.get_active_sting(), &"")
	assert_almost_eq(director.get_bed_gain(), 1.0, 0.01, "fanfare duck releases after the one-shot")
	# Re-triggering a sting restarts it instead of stacking players.
	assert_true(director.play_sting(MusicDirector.TRACK_AGE_UP))
	assert_true(director.play_sting(MusicDirector.TRACK_AGE_UP))
	assert_eq(director.get_player_count(), 4, "stings reuse one dedicated player")
	# Victory: beds stop, sting plays once, state becomes RESULT.
	assert_true(director.play_sting(MusicDirector.TRACK_VICTORY))
	assert_eq(director.get_mode(), MusicDirector.Mode.RESULT)
	assert_eq(director.get_active_sting(), MusicDirector.TRACK_VICTORY)
	assert_true(sting_player.playing)
	assert_false(calm_player.playing or combat_player.playing, "match beds are released for result stings")
	assert_eq(director.get_calm_gain(), 0.0)
	assert_eq(director.get_combat_gain(), 0.0)
	director.register_combat_event(1.0)
	director.advance(1.0)
	assert_eq(director.get_combat_mix(), 0.0, "combat events are ignored in RESULT")
	var victory_length: float = float(MusicDirector.get_track_spec(MusicDirector.TRACK_VICTORY)["length_seconds"])
	director.advance(victory_length + 0.1)
	assert_eq(director.get_active_sting(), &"")
	assert_false(sting_player.playing, "victory sting never loops")
	assert_eq(director.get_mode(), MusicDirector.Mode.RESULT)
	assert_false(director.is_music_active())
	# Defeat works the same way; non-stings are rejected.
	assert_false(director.play_sting(MusicDirector.TRACK_MENU), "music loops cannot be played as stings")
	assert_false(director.play_sting(&"sting.unknown"))
	assert_true(director.play_sting(MusicDirector.TRACK_DEFEAT))
	assert_eq(director.get_active_sting(), MusicDirector.TRACK_DEFEAT)
	assert_eq(director.get_mode(), MusicDirector.Mode.RESULT)
	director.detach()
	assert_eq(director.get_active_sting(), &"")
	assert_false(sting_player.playing)


func test_pause_duck_and_auto_process() -> void:
	var director: MusicDirector = _make_director(true)
	director.set_auto_process(true)
	assert_true(director.is_auto_processing())
	director.start_match_music()
	var clock_before: float = director.get_clock()
	director._process(0.2)
	assert_greater(director.get_clock(), clock_before + 0.19, "auto process advances the director")
	director.set_auto_process(false)
	var frozen_clock: float = director.get_clock()
	director._process(1.0)
	assert_almost_eq(director.get_clock(), frozen_clock, 0.0001, "disabled auto process freezes the director")
	director.register_combat_event(1.0)
	director.advance(MusicDirector.COMBAT_FADE_IN_SECONDS)
	assert_almost_eq(director.get_combat_gain(), float(MusicDirector.LAYER_GAIN["combat"]), 0.001)
	var combat_base: float = director.get_combat_gain()
	assert_false(director.is_paused())
	director.set_paused(true)
	assert_true(director.is_paused())
	assert_almost_eq(director.get_bed_gain(), MusicDirector.PAUSE_DUCK_GAIN, 0.0001, "pause snaps the bed duck")
	assert_almost_eq(director.get_combat_gain(), combat_base * MusicDirector.PAUSE_DUCK_GAIN, 0.001, "combat bed ducked while paused")
	_assert_player_matches_gain(director.get_layer_player(&"combat"), director.get_combat_gain(), "combat paused")
	director.set_paused(false)
	assert_false(director.is_paused())
	assert_almost_eq(director.get_bed_gain(), MusicDirector.PAUSE_DUCK_GAIN, 0.0001, "unpause starts from the ducked level")
	director.advance(MusicDirector.PAUSE_DUCK_FADE_SECONDS * 0.5)
	assert_almost_eq(director.get_bed_gain(), MusicDirector.PAUSE_DUCK_GAIN + 0.5, 0.01, "unpause ramps linearly to full over the fade time")
	director.advance(MusicDirector.PAUSE_DUCK_FADE_SECONDS)
	assert_almost_eq(director.get_bed_gain(), 1.0, 0.0001)
	director.advance(0.0)
	director.advance(-1.0)
	director.advance(NAN)
	director.stop_all()


func test_bus_routing_settings_mute_and_menu_controller() -> void:
	var director: MusicDirector = _make_director(true)
	director.start_match_music()
	director.register_combat_event(1.0)
	director.advance(MusicDirector.COMBAT_FADE_IN_SECONDS)
	var music_index: int = AudioServer.get_bus_index(MusicDirector.BUS_MUSIC)
	assert_true(music_index != -1, "Music bus exists")
	assert_eq(AudioServer.get_bus_send(music_index), &"Master", "Music sends to Master")
	assert_eq(director.get_bus_name(), MusicDirector.BUS_MUSIC)
	for layer: StringName in [&"menu", &"calm", &"combat", &"sting"]:
		var player: AudioStreamPlayer = director.get_layer_player(layer)
		assert_eq(player.bus, MusicDirector.BUS_MUSIC, "%s player is routed to Music" % String(layer))
	# Live settings: Music 0% mutes the bus, 100% restores 0 dB; Master mute works.
	GameSettings.set_value(&"master_volume", 100)
	GameSettings.set_value(&"sfx_volume", 100)
	GameSettings.set_value(&"music_volume", 0)
	GameSettings.apply_to_engine()
	assert_true(AudioServer.is_bus_mute(music_index), "music slider at 0 mutes the Music bus")
	GameSettings.set_value(&"music_volume", 50)
	GameSettings.apply_to_engine()
	assert_false(AudioServer.is_bus_mute(music_index), "music slider above 0 unmutes the Music bus")
	assert_almost_eq(AudioServer.get_bus_volume_db(music_index), linear_to_db(0.5), 0.01, "music slider 50% -> -6 dB")
	var master_index: int = AudioServer.get_bus_index(AudioSettingsApplier.BUS_MASTER)
	GameSettings.set_value(&"master_volume", 0)
	GameSettings.apply_to_engine()
	assert_true(AudioServer.is_bus_mute(master_index), "master slider at 0 mutes Master (all music)")
	assert_almost_eq(director.get_combat_gain(), float(MusicDirector.LAYER_GAIN["combat"]), 0.001, "player gains are independent of bus faders")
	_restore_volumes()
	assert_false(AudioServer.is_bus_mute(master_index) or AudioServer.is_bus_mute(music_index))
	director.detach()
	# MenuMusicController hosts the menu theme for menus (3-line hookup).
	var holder: Node = _track_tree()
	var controller := MenuMusicController.new()
	controller.name = MenuMusicController.NODE_NAME
	holder.add_child(controller)
	assert_true(controller.is_playing_menu_music())
	var menu_director: MusicDirector = controller.get_music_director()
	assert_not_null(menu_director)
	assert_eq(menu_director.get_mode(), MusicDirector.Mode.MENU)
	assert_true(menu_director.is_auto_processing())
	assert_eq(menu_director.get_bus_name(), MusicDirector.BUS_MUSIC)
	assert_true((menu_director.get_layer_player(&"menu") as AudioStreamPlayer).playing)
	var menu_clock: float = menu_director.get_clock()
	menu_director._process(0.25)
	assert_greater(menu_director.get_clock(), menu_clock + 0.24)
	controller.stop_menu_music()
	assert_false(controller.is_playing_menu_music(), "stop_menu_music releases the theme")
	assert_eq(menu_director.get_mode(), MusicDirector.Mode.SILENT)


func test_headless_lifecycle_releases_players() -> void:
	GameSettings.ensure_loaded()
	var tree_root: Node = get_scene_tree().root
	var players_before: int = _count_players(tree_root)
	var holder := Node.new()
	holder.name = "MusicLifecycleHolder"
	add_root_node(holder)
	var director := MusicDirector.new()
	holder.add_child(director)
	director.set_auto_process(true)
	director.start_menu_music()
	director.play_sting(MusicDirector.TRACK_AGE_UP)
	var controller := MenuMusicController.new()
	holder.add_child(controller)
	var weak_director: WeakRef = weakref(director)
	var weak_controller: WeakRef = weakref(controller)
	var weak_audio_player: WeakRef = weakref(director.get_layer_player(&"menu"))
	assert_eq(_count_players(holder), 8, "two directors own 4 + 4 players while alive")
	holder.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_null(weak_director.get_ref(), "freed MusicDirector is released")
	assert_null(weak_controller.get_ref(), "freed MenuMusicController is released")
	assert_null(weak_audio_player.get_ref(), "freed AudioStreamPlayer is released")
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
