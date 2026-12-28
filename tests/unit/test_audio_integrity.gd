extends "res://tests/framework/test_case.gd"
## Measured audio integrity: decodes every synthesized PCM stream (music,
## ambience, cues), verifies finite generator buffers, zero clipped samples,
## peak headroom, audible RMS, loop boundary continuity, one-shot endpoint
## silence and exact cue lengths. Complements the catalogue/state-machine
## tests with objective waveform measurements.

const PEAK_TOLERANCE: float = 0.001
const CUE_PEAK_LIMIT: float = 0.81
const LOOP_SEAM_FLOOR: float = 0.03


func after_each() -> void:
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


func test_music_streams_and_generator_buffers_are_clean() -> void:
	for track_id: StringName in MusicDirector.get_track_ids():
		var label: String = String(track_id)
		var spec: Dictionary = MusicDirector.get_track_spec(track_id)
		var stream: AudioStreamWAV = MusicDirector.get_stream(track_id)
		assert_not_null(stream, "stream for %s" % label)
		if stream == null:
			continue
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(stream.mix_rate, ProceduralAudioSynth.SAMPLE_RATE)
		assert_false(stream.stereo)
		var samples: PackedFloat32Array = ProceduralAudioSynth.decode_stream(stream)
		_assert_finite_samples(samples, label)
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(stream)
		var expected_frames: int = int(round(float(spec["length_seconds"]) * float(ProceduralAudioSynth.SAMPLE_RATE)))
		assert_eq(samples.size(), expected_frames, "%s frame count matches spec length" % label)
		assert_eq(int(metrics["clipped"]), 0, "%s has zero clipped samples" % label)
		assert_less_equal(float(metrics["peak"]), ProceduralAudioSynth.PEAK_LIMIT + PEAK_TOLERANCE, "%s peak under limit" % label)
		assert_greater(float(metrics["peak"]), 0.65, "%s normalized near the peak limit" % label)
		assert_greater(float(metrics["rms"]), 0.05, "%s has audible RMS" % label)
		assert_less_equal(float(metrics["max_step"]), 0.6, "%s has no click discontinuity" % label)
		assert_true(absf(float(metrics["dc_offset"])) < 0.01, "%s has no DC bias" % label)
		var looped: bool = bool(spec["loop"])
		if looped:
			assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s loops" % label)
			assert_eq(stream.loop_begin, 0)
			assert_eq(stream.loop_end, samples.size())
			_assert_loop_seam(samples, metrics, label)
		else:
			assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s is a one-shot" % label)
			assert_almost_eq(float(metrics["first_sample"]), 0.0, 0.0001, "%s starts at zero" % label)
			assert_almost_eq(float(metrics["last_sample"]), 0.0, 0.0001, "%s ends at zero" % label)
		var buffer: PackedFloat32Array = MusicDirector.render_track_buffer(track_id)
		var buffer_metrics: Dictionary = ProceduralAudioSynth.measure_buffer(buffer)
		assert_eq(int(buffer_metrics["non_finite"]), 0, "%s generator buffer is finite" % label)
		assert_greater(float(buffer_metrics["rms"]), 0.02, "%s generator buffer is non-silent" % label)
		assert_less_equal(float(buffer_metrics["peak"]), 4.0, "%s generator buffer stays bounded before normalization" % label)


func test_ambience_streams_and_generator_buffers_are_clean() -> void:
	for bed_id: StringName in AmbienceDirector.get_bed_ids():
		var label: String = String(bed_id)
		var spec: Dictionary = AmbienceDirector.get_bed_spec(bed_id)
		var stream: AudioStreamWAV = AmbienceDirector.get_stream(bed_id)
		assert_not_null(stream, "stream for %s" % label)
		if stream == null:
			continue
		assert_eq(stream.mix_rate, ProceduralAudioSynth.SAMPLE_RATE)
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s loops" % label)
		var samples: PackedFloat32Array = ProceduralAudioSynth.decode_stream(stream)
		_assert_finite_samples(samples, label)
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(stream)
		var expected_frames: int = int(round(float(spec["length_seconds"]) * float(ProceduralAudioSynth.SAMPLE_RATE)))
		assert_eq(samples.size(), expected_frames, "%s frame count matches spec length" % label)
		assert_eq(stream.loop_begin, 0)
		assert_eq(stream.loop_end, samples.size(), "%s loop spans the buffer" % label)
		assert_eq(int(metrics["clipped"]), 0, "%s has zero clipped samples" % label)
		assert_less_equal(float(metrics["peak"]), ProceduralAudioSynth.PEAK_LIMIT + PEAK_TOLERANCE)
		assert_greater(float(metrics["peak"]), 0.65)
		assert_greater(float(metrics["rms"]), 0.05, "%s has audible RMS" % label)
		assert_true(absf(float(metrics["dc_offset"])) < 0.01, "%s has no DC bias" % label)
		_assert_loop_seam(samples, metrics, label)
		var buffer: PackedFloat32Array = AmbienceDirector.render_bed_buffer(bed_id)
		var buffer_metrics: Dictionary = ProceduralAudioSynth.measure_buffer(buffer)
		assert_eq(int(buffer_metrics["non_finite"]), 0, "%s generator buffer is finite" % label)
		assert_greater(float(buffer_metrics["rms"]), 0.02, "%s generator buffer is non-silent" % label)
		assert_less_equal(float(buffer_metrics["peak"]), 8.0, "%s generator buffer stays bounded before normalization" % label)


func test_cue_streams_have_exact_lengths_headroom_and_zero_endpoints() -> void:
	var service := AudioCueService.new()
	for cue_id: StringName in AudioCueService.get_known_cue_ids():
		var label: String = String(cue_id)
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		var stream: AudioStreamWAV = service.get_stream(cue_id)
		assert_not_null(stream, "stream for %s" % label)
		if stream == null:
			continue
		assert_true(stream.resource_path.is_empty(), "%s is generated in memory" % label)
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(stream.mix_rate, AudioCueService.SAMPLE_RATE)
		assert_false(stream.stereo)
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s never loops" % label)
		var duration: float = float(definition.get("duration", 0.0))
		assert_true(duration >= 0.04 and duration <= AudioCueService.MAX_DURATION, "%s duration in bounds" % label)
		var expected_frames: int = maxi(int(round(duration * float(AudioCueService.SAMPLE_RATE))), 1)
		assert_eq(stream.data.size(), expected_frames * AudioCueService.BYTES_PER_SAMPLE, "%s PCM length matches definition" % label)
		var samples: PackedFloat32Array = ProceduralAudioSynth.decode_stream(stream)
		_assert_finite_samples(samples, label)
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(stream)
		assert_eq(int(metrics["clipped"]), 0, "%s has zero clipped samples" % label)
		assert_less_equal(float(metrics["peak"]), CUE_PEAK_LIMIT, "%s peak %.4f keeps headroom" % [label, float(metrics["peak"])])
		assert_greater(float(metrics["peak"]), 0.15, "%s is non-silent" % label)
		assert_greater(float(metrics["rms"]), 0.02, "%s RMS is audible" % label)
		assert_almost_eq(float(metrics["first_sample"]), 0.0, 0.0001, "%s starts at zero" % label)
		assert_almost_eq(float(metrics["last_sample"]), 0.0, 0.0001, "%s ends at zero (no stop click)" % label)
		var rebuilt: AudioStreamWAV = AudioCueService.synthesize_stream(cue_id, definition)
		assert_eq(rebuilt.data, stream.data, "%s synthesis is deterministic" % label)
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
	assert_eq(calm_player.stream, MusicDirector.get_stream(MusicDirector.TRACK_CALM))
	assert_eq(combat_player.stream, MusicDirector.get_stream(MusicDirector.TRACK_COMBAT))
	assert_eq(calm_player.stream.data.size(), MusicDirector.get_stream(MusicDirector.TRACK_CALM).data.size())
	for bed_id: StringName in AmbienceDirector.BED_IDS:
		var bed_player: AudioStreamPlayer = ambience.get_player(bed_id)
		assert_eq(bed_player.stream, AmbienceDirector.get_stream(bed_id), "%s player uses the verified loop" % String(bed_id))
		assert_eq(bed_player.stream.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_true(service.play_cue(AudioCueService.CUE_UNIT_DIED), "a cue plays on a pooled voice")
	var entry: Dictionary = service.get_history().back()
	var voice: AudioStreamPlayer = service.get_voice(int(entry.get("voice", -1)))
	assert_not_null(voice)
	if voice != null:
		assert_eq(voice.stream, service.get_stream(AudioCueService.CUE_UNIT_DIED), "2D voice uses the verified cue stream")
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(voice.stream)
		assert_eq(int(metrics["clipped"]), 0)
		assert_almost_eq(float(metrics["last_sample"]), 0.0, 0.0001, "pooled cue ends at zero")
	# Worst-case music + ambience linear sum stays below full scale.
	var peak: float = ProceduralAudioSynth.PEAK_LIMIT
	var calm_combat_sum: float = float(MusicDirector.LAYER_GAIN["calm"]) * (1.0 - 0.35) * peak + float(MusicDirector.LAYER_GAIN["combat"]) * peak
	var max_bed_gain: float = 0.0
	for bed_gain: Variant in AmbienceDirector.BED_GAIN.values():
		max_bed_gain = maxf(max_bed_gain, float(bed_gain))
	var mix_sum: float = calm_combat_sum + max_bed_gain * peak
	assert_less_equal(mix_sum, 1.0, "music beds plus loudest ambience bed stay below 0 dBFS (%.3f)" % mix_sum)
	for cue_id: StringName in AudioCueService.get_known_cue_ids():
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		var gain: float = db_to_linear(float(definition.get("volume_db", -10.0))) * CUE_PEAK_LIMIT
		assert_less_equal(gain, 0.6, "%s single-voice output stays well below clipping (%.3f)" % [String(cue_id), gain])
	service.set_enabled(false)
	holder.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
