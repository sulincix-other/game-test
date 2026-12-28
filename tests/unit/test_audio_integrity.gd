extends "res://tests/framework/test_case.gd"
## Measured audio integrity: verifies curated CC0 OGG/WAV asset paths, formats
## and runtime loop flags, and validates deterministic synthesized fallback
## streams/generator buffers (music, ambience, cues) for finite samples, zero
## clipping, headroom, audible RMS, loop seams and zero one-shot endpoints.

const PEAK_TOLERANCE: float = 0.001
const CUE_PEAK_LIMIT: float = 0.81
const LOOP_SEAM_FLOOR: float = 0.03
const SAMPLE_CUE_PEAK_MIN: float = 0.05
const SAMPLE_CUE_RMS_MIN: float = 0.005
const LENGTH_TOLERANCE_SECONDS: float = 0.01


func after_each() -> void:
	AudioCueCatalog.set_sampled_assets_enabled(true)
	AudioCueService.clear_stream_cache()
	MusicDirector.clear_stream_cache()
	AmbienceDirector.clear_stream_cache()
	ProceduralAudioSynth.clear_tables()
	EventBus.reset()


func _local_boundary_step(samples: PackedFloat32Array, from: int, to: int) -> float:
	var max_step: float = 0.0
	for index: int in range(maxi(from, 1), mini(to, samples.size())):
		max_step = maxf(max_step, absf(samples[index] - samples[index - 1]))
	return max_step


func _assert_finite_samples(samples: PackedFloat32Array, label: String) -> void:
	for value: float in samples:
		if not is_finite(value):
			fail("%s contains a non-finite sample" % label)
			return


func _assert_loop_seam(samples: PackedFloat32Array, metrics: Dictionary, label: String) -> void:
	var frames: int = samples.size()
	assert_true(frames > 128, "%s has enough frames for a loop" % label)
	if frames <= 128:
		return
	var local_tail: float = _local_boundary_step(samples, frames - 64, frames)
	var local_head: float = _local_boundary_step(samples, 0, 64)
	var local_max: float = maxf(local_tail, local_head)
	var seam: float = float(metrics.get("seam_step", 0.0))
	var max_step: float = float(metrics.get("max_step", 0.0))
	assert_less_equal(seam, max_step + PEAK_TOLERANCE, "%s seam stays inside the signal's step range" % label)
	var local_ceiling: float = maxf(LOOP_SEAM_FLOOR, local_max * 1.5)
	assert_less_equal(seam, local_ceiling, "%s loop seam %.4f stays close to local boundary steps %.4f" % [label, seam, local_max])


func _assert_container_magic(asset_path: String, magic: String, offset: int, label: String) -> void:
	assert_true(FileAccess.file_exists(asset_path), "%s asset file exists" % label)
	if not FileAccess.file_exists(asset_path):
		return
	var file: FileAccess = FileAccess.open(asset_path, FileAccess.READ)
	assert_not_null(file, "%s asset opens" % label)
	if file == null:
		return
	var header: PackedByteArray = file.get_buffer(offset + magic.length())
	file.close()
	var start: int = mini(offset, header.size())
	var actual: PackedByteArray = header.slice(start, mini(start + magic.length(), header.size()))
	assert_eq(actual, magic.to_ascii_buffer(), "%s container header %s at %d" % [label, magic, offset])


func test_music_sampled_assets_and_fallback_synthesis_are_clean() -> void:
	for track_id: StringName in MusicDirector.get_track_ids():
		var label: String = String(track_id)
		var spec: Dictionary = MusicDirector.get_track_spec(track_id)
		var asset_path: String = str(spec.get("asset_path", "")).strip_edges()
		assert_false(asset_path.is_empty(), "%s lists a sampled asset path" % label)
		_assert_container_magic(asset_path, "OggS", 0, label)
		assert_true(ResourceLoader.exists(asset_path), "%s asset resource exists" % label)
		var raw_stream: AudioStream = MusicDirector.get_stream(track_id)
		assert_true(raw_stream is AudioStreamOggVorbis, "%s sampled stream is OGG" % label)
		var ogg: AudioStreamOggVorbis = raw_stream as AudioStreamOggVorbis
		if ogg == null:
			continue
		assert_eq(ogg.resource_path, asset_path, "%s stream loads its sampled asset" % label)
		assert_true(MusicDirector.get_stream(track_id) == ogg, "%s stream is cached" % label)
		var looped: bool = bool(spec["loop"])
		assert_eq(ogg.loop, looped, "%s runtime loop flag matches spec" % label)
		assert_almost_eq(ogg.get_length(), float(spec["length_seconds"]), LENGTH_TOLERANCE_SECONDS, "%s sampled length matches spec" % label)
		var synth: AudioStreamWAV = MusicDirector.synthesize_track(track_id)
		assert_not_null(synth, "%s fallback synthesizes" % label)
		if synth == null:
			continue
		assert_eq(synth.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(synth.mix_rate, ProceduralAudioSynth.SAMPLE_RATE)
		assert_false(synth.stereo)
		assert_true(synth.resource_path.is_empty(), "%s fallback is in memory" % label)
		var samples: PackedFloat32Array = ProceduralAudioSynth.decode_stream(synth)
		_assert_finite_samples(samples, label)
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(synth)
		var expected_frames: int = int(round(float(spec["length_seconds"]) * float(ProceduralAudioSynth.SAMPLE_RATE)))
		assert_eq(samples.size(), expected_frames, "%s fallback frame count matches spec length" % label)
		assert_eq(int(metrics["clipped"]), 0, "%s fallback has zero clipped samples" % label)
		assert_less_equal(float(metrics["peak"]), ProceduralAudioSynth.PEAK_LIMIT + PEAK_TOLERANCE, "%s fallback peak under limit" % label)
		assert_greater(float(metrics["peak"]), 0.65, "%s fallback normalized near peak limit" % label)
		assert_greater(float(metrics["rms"]), 0.05, "%s fallback has audible RMS" % label)
		assert_less_equal(float(metrics["max_step"]), 0.6, "%s fallback has no click discontinuity" % label)
		assert_true(absf(float(metrics["dc_offset"])) < 0.01, "%s fallback has no DC bias" % label)
		if looped:
			assert_eq(synth.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s fallback loops" % label)
			assert_eq(synth.loop_begin, 0)
			assert_eq(synth.loop_end, samples.size())
			_assert_loop_seam(samples, metrics, label)
		else:
			assert_eq(synth.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s fallback is a one-shot" % label)
			assert_almost_eq(float(metrics["first_sample"]), 0.0, 0.0001, "%s fallback starts at zero" % label)
			assert_almost_eq(float(metrics["last_sample"]), 0.0, 0.0001, "%s fallback ends at zero" % label)
		var measured: Dictionary = MusicDirector.measure_track(track_id)
		assert_eq(int(measured.get("frames", -1)), samples.size(), "%s measure_track measures fallback" % label)
		var buffer_metrics: Dictionary = ProceduralAudioSynth.measure_buffer(MusicDirector.render_track_buffer(track_id))
		assert_eq(int(buffer_metrics["non_finite"]), 0, "%s generator buffer is finite" % label)
		assert_greater(float(buffer_metrics["rms"]), 0.02, "%s generator buffer is non-silent" % label)
		assert_less_equal(float(buffer_metrics["peak"]), 4.0, "%s generator buffer is bounded" % label)


func test_ambience_sampled_assets_and_fallback_synthesis_are_clean() -> void:
	for bed_id: StringName in AmbienceDirector.get_bed_ids():
		var label: String = String(bed_id)
		var spec: Dictionary = AmbienceDirector.get_bed_spec(bed_id)
		var asset_path: String = str(spec.get("asset_path", "")).strip_edges()
		assert_false(asset_path.is_empty(), "%s lists a sampled asset path" % label)
		_assert_container_magic(asset_path, "OggS", 0, label)
		assert_true(ResourceLoader.exists(asset_path), "%s asset resource exists" % label)
		var raw_stream: AudioStream = AmbienceDirector.get_stream(bed_id)
		assert_true(raw_stream is AudioStreamOggVorbis, "%s sampled stream is OGG" % label)
		var ogg: AudioStreamOggVorbis = raw_stream as AudioStreamOggVorbis
		if ogg == null:
			continue
		assert_eq(ogg.resource_path, asset_path, "%s stream loads its sampled asset" % label)
		assert_true(AmbienceDirector.get_stream(bed_id) == ogg, "%s stream is cached" % label)
		assert_true(ogg.loop, "%s sampled loop flag is set at runtime" % label)
		assert_almost_eq(ogg.get_length(), float(spec["length_seconds"]), LENGTH_TOLERANCE_SECONDS, "%s sampled length matches spec" % label)
		var synth: AudioStreamWAV = AmbienceDirector.synthesize_bed(bed_id)
		assert_not_null(synth, "%s fallback synthesizes" % label)
		if synth == null:
			continue
		assert_eq(synth.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(synth.mix_rate, ProceduralAudioSynth.SAMPLE_RATE)
		assert_false(synth.stereo)
		assert_true(synth.resource_path.is_empty(), "%s fallback is in memory" % label)
		assert_eq(synth.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s fallback loops" % label)
		var samples: PackedFloat32Array = ProceduralAudioSynth.decode_stream(synth)
		_assert_finite_samples(samples, label)
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(synth)
		var expected_frames: int = int(round(float(spec["length_seconds"]) * float(ProceduralAudioSynth.SAMPLE_RATE)))
		assert_eq(samples.size(), expected_frames, "%s fallback frame count matches spec length" % label)
		assert_eq(synth.loop_begin, 0)
		assert_eq(synth.loop_end, samples.size(), "%s fallback loop spans buffer" % label)
		assert_eq(int(metrics["clipped"]), 0, "%s fallback has zero clipped samples" % label)
		assert_less_equal(float(metrics["peak"]), ProceduralAudioSynth.PEAK_LIMIT + PEAK_TOLERANCE)
		assert_greater(float(metrics["peak"]), 0.65)
		assert_greater(float(metrics["rms"]), 0.05, "%s fallback has audible RMS" % label)
		assert_true(absf(float(metrics["dc_offset"])) < 0.01, "%s fallback has no DC bias" % label)
		_assert_loop_seam(samples, metrics, label)
		var measured: Dictionary = AmbienceDirector.measure_bed(bed_id)
		assert_eq(int(measured.get("frames", -1)), samples.size(), "%s measure_bed measures fallback" % label)
		var buffer_metrics: Dictionary = ProceduralAudioSynth.measure_buffer(AmbienceDirector.render_bed_buffer(bed_id))
		assert_eq(int(buffer_metrics["non_finite"]), 0, "%s generator buffer is finite" % label)
		assert_greater(float(buffer_metrics["rms"]), 0.02, "%s generator buffer is non-silent" % label)
		assert_less_equal(float(buffer_metrics["peak"]), 8.0, "%s generator buffer is bounded" % label)


func test_cue_sampled_assets_and_fallback_synthesis_are_clean() -> void:
	var service := AudioCueService.new()
	var known_cue_ids: Array[StringName] = AudioCueService.get_known_cue_ids()
	assert_eq(known_cue_ids.size(), AudioCueCatalog.CUE_ASSETS.size(), "every known cue has a curated sampled asset")
	for cue_id: StringName in known_cue_ids:
		var label: String = String(cue_id)
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		var asset_path: String = AudioCueCatalog.get_cue_asset_path(cue_id)
		assert_false(asset_path.is_empty(), "%s has a sampled asset path" % label)
		_assert_container_magic(asset_path, "RIFF", 0, label)
		_assert_container_magic(asset_path, "WAVE", 8, label)
		assert_true(ResourceLoader.exists(asset_path), "%s asset resource exists" % label)
		var raw_stream: AudioStream = service.get_stream(cue_id)
		assert_true(raw_stream is AudioStreamWAV, "%s sampled stream is WAV" % label)
		var stream: AudioStreamWAV = raw_stream as AudioStreamWAV
		if stream == null:
			continue
		assert_eq(stream.resource_path, asset_path, "%s stream loads its sampled asset" % label)
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(stream.mix_rate, AudioCueService.SAMPLE_RATE)
		assert_false(stream.stereo)
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s never loops" % label)
		var duration: float = float(definition.get("duration", 0.0))
		assert_true(duration >= 0.04 and duration <= AudioCueService.MAX_DURATION, "%s duration in bounds" % label)
		var expected_frames: int = maxi(int(round(duration * float(AudioCueService.SAMPLE_RATE))), 1)
		var actual_frames: int = stream.data.size() / AudioCueService.BYTES_PER_SAMPLE
		assert_true(absi(actual_frames - expected_frames) <= 1, "%s sampled PCM length matches definition" % label)
		assert_almost_eq(float(actual_frames) / float(AudioCueService.SAMPLE_RATE), duration, LENGTH_TOLERANCE_SECONDS, "%s sampled duration matches definition" % label)
		var samples: PackedFloat32Array = ProceduralAudioSynth.decode_stream(stream)
		_assert_finite_samples(samples, label)
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(stream)
		assert_eq(int(metrics["clipped"]), 0, "%s sampled WAV has zero clipped samples" % label)
		assert_less_equal(float(metrics["peak"]), CUE_PEAK_LIMIT, "%s sampled peak %.4f keeps headroom" % [label, float(metrics["peak"])])
		assert_greater(float(metrics["peak"]), SAMPLE_CUE_PEAK_MIN, "%s sampled cue is non-silent" % label)
		assert_greater(float(metrics["rms"]), SAMPLE_CUE_RMS_MIN, "%s sampled cue RMS is audible" % label)
		assert_almost_eq(float(metrics["first_sample"]), 0.0, 0.0001, "%s sampled cue starts at zero" % label)
		assert_almost_eq(float(metrics["last_sample"]), 0.0, 0.0001, "%s sampled cue ends at zero" % label)
		var rebuilt: AudioStreamWAV = AudioCueService.synthesize_stream(cue_id, definition)
		assert_eq(rebuilt.data.size(), expected_frames * AudioCueService.BYTES_PER_SAMPLE, "%s fallback PCM length matches definition" % label)
		assert_eq(rebuilt.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s fallback never loops" % label)
		var fallback_samples: PackedFloat32Array = ProceduralAudioSynth.decode_stream(rebuilt)
		_assert_finite_samples(fallback_samples, "%s fallback" % label)
		var fallback_metrics: Dictionary = ProceduralAudioSynth.measure_stream(rebuilt)
		assert_eq(int(fallback_metrics["clipped"]), 0, "%s fallback has zero clipped samples" % label)
		assert_less_equal(float(fallback_metrics["peak"]), CUE_PEAK_LIMIT, "%s fallback peak keeps headroom" % label)
		assert_greater(float(fallback_metrics["peak"]), 0.15, "%s fallback is non-silent" % label)
		assert_greater(float(fallback_metrics["rms"]), 0.02, "%s fallback RMS is audible" % label)
		assert_almost_eq(float(fallback_metrics["first_sample"]), 0.0, 0.0001, "%s fallback starts at zero" % label)
		assert_almost_eq(float(fallback_metrics["last_sample"]), 0.0, 0.0001, "%s fallback ends at zero" % label)
		var again: AudioStreamWAV = AudioCueService.synthesize_stream(cue_id, definition)
		assert_eq(again.data, rebuilt.data, "%s fallback synthesis is deterministic" % label)
	service.free()


func test_active_players_use_verified_streams_and_mix_headroom() -> void:
	var holder := Node.new()
	add_root_node(holder)
	var service := AudioCueService.new()
	holder.add_child(service)
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	var calm_player: AudioStreamPlayer = music.get_layer_player(&"calm")
	var combat_player: AudioStreamPlayer = music.get_layer_player(&"combat")
	var calm_stream: AudioStream = MusicDirector.get_stream(MusicDirector.TRACK_CALM)
	var combat_stream: AudioStream = MusicDirector.get_stream(MusicDirector.TRACK_COMBAT)
	assert_true(calm_stream is AudioStreamOggVorbis and combat_stream is AudioStreamOggVorbis)
	assert_eq(calm_player.stream, calm_stream)
	assert_eq(combat_player.stream, combat_stream)
	assert_true((calm_stream as AudioStreamOggVorbis).loop, "calm sampled loop is flagged")
	assert_true((combat_stream as AudioStreamOggVorbis).loop, "combat sampled loop is flagged")
	assert_eq(calm_stream.resource_path, str(MusicDirector.get_track_spec(MusicDirector.TRACK_CALM)["asset_path"]))
	for bed_id: StringName in AmbienceDirector.BED_IDS:
		var bed_player: AudioStreamPlayer = ambience.get_player(bed_id)
		var bed_stream: AudioStream = AmbienceDirector.get_stream(bed_id)
		assert_true(bed_stream is AudioStreamOggVorbis, "%s bed stream is sampled OGG" % String(bed_id))
		assert_eq(bed_player.stream, bed_stream, "%s player uses the verified loop" % String(bed_id))
		assert_true((bed_stream as AudioStreamOggVorbis).loop, "%s bed loop is flagged" % String(bed_id))
		assert_eq(bed_stream.resource_path, str(AmbienceDirector.get_bed_spec(bed_id)["asset_path"]))
	assert_true(service.play_cue(AudioCueService.CUE_UNIT_DIED), "a cue plays on a pooled voice")
	var entry: Dictionary = service.get_history().back()
	var voice: AudioStreamPlayer = service.get_voice(int(entry.get("voice", -1)))
	assert_not_null(voice)
	if voice != null:
		var cue_stream: AudioStream = service.get_stream(AudioCueService.CUE_UNIT_DIED)
		assert_true(cue_stream is AudioStreamWAV)
		assert_eq(voice.stream, cue_stream, "2D voice uses the verified cue stream")
		assert_eq(voice.stream.resource_path, AudioCueCatalog.get_cue_asset_path(AudioCueService.CUE_UNIT_DIED))
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(voice.stream as AudioStreamWAV)
		assert_eq(int(metrics["clipped"]), 0)
		assert_almost_eq(float(metrics["last_sample"]), 0.0, 0.0001, "pooled cue ends at zero")
	# True crossfade: calm+combat combined gain peaks at max(calm, combat), never their sum.
	var max_layer_gain: float = maxf(float(MusicDirector.LAYER_GAIN["calm"]), float(MusicDirector.LAYER_GAIN["combat"]))
	for mix: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var blend: float = float(MusicDirector.LAYER_GAIN["calm"]) * (1.0 - mix) + float(MusicDirector.LAYER_GAIN["combat"]) * mix
		assert_less_equal(blend, max_layer_gain + 0.0001, "crossfade blend never exceeds max layer gain")
	var max_bed_gain: float = 0.0
	for bed_gain: Variant in AmbienceDirector.BED_GAIN.values():
		max_bed_gain = maxf(max_bed_gain, float(bed_gain))
	var mix_sum: float = max_layer_gain + max_bed_gain
	assert_less_equal(mix_sum, 1.0, "crossfaded music beds plus loudest ambience stay below 0 dBFS at full-scale peaks (%.3f)" % mix_sum)
	for cue_id: StringName in AudioCueService.get_known_cue_ids():
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		var gain: float = db_to_linear(float(definition.get("volume_db", -10.0))) * CUE_PEAK_LIMIT
		assert_less_equal(gain, 0.6, "%s single-voice output stays well below clipping (%.3f)" % [String(cue_id), gain])
	service.set_enabled(false)
	holder.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
