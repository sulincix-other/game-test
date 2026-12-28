extends SceneTree
## Self-contained waveform verification tool for Wars of Zurna's procedural audio.
## Decodes every synthesized music track, ambience bed and SFX cue and prints a
## markdown measurement table, exiting non-zero when any integrity check fails.
##
## Usage:
##   godot --headless --path . --script res://tools/verify_audio_integrity.gd

const PEAK_TOLERANCE: float = 0.001
const CUE_PEAK_LIMIT: float = 0.81
const LOOP_SEAM_FLOOR: float = 0.03

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _local_boundary_step(samples: PackedFloat32Array, from: int, to: int) -> float:
	var max_step: float = 0.0
	for index: int in range(maxi(from, 1), mini(to, samples.size())):
		max_step = maxf(max_step, absf(samples[index] - samples[index - 1]))
	return max_step


func _check(condition: bool, label: String, message: String) -> void:
	if not condition:
		_failures.append("%s: %s" % [label, message])


func _check_common(label: String, stream: AudioStreamWAV, metrics: Dictionary) -> void:
	_check(int(metrics["clipped"]) == 0, label, "clipped samples=%d" % int(metrics["clipped"]))
	_check(float(metrics["peak"]) <= 1.0, label, "peak %.4f exceeds full scale" % float(metrics["peak"]))
	_check(float(metrics["rms"]) > 0.02, label, "RMS too low (%.4f)" % float(metrics["rms"]))
	_check(is_finite(float(metrics["peak"])) and is_finite(float(metrics["rms"])), label, "non-finite metric")
	if stream != null:
		for sample: float in ProceduralAudioSynth.decode_stream(stream):
			if not is_finite(sample):
				_failures.append("%s: non-finite decoded sample" % label)
				break


func _check_loop(label: String, samples: PackedFloat32Array, metrics: Dictionary) -> void:
	var frames: int = samples.size()
	var local_max: float = maxf(_local_boundary_step(samples, frames - 64, frames), _local_boundary_step(samples, 0, 64))
	var seam: float = float(metrics["seam_step"])
	_check(seam <= float(metrics["max_step"]) + PEAK_TOLERANCE, label, "seam %.4f exceeds max step" % seam)
	_check(seam <= maxf(LOOP_SEAM_FLOOR, local_max * 1.5), label, "seam %.4f far above local steps %.4f" % [seam, local_max])


func _row(label: String, stream: AudioStreamWAV, metrics: Dictionary, kind: String) -> String:
	return "| `%s` | %s | %.3f | %.4f | %.1f | %.4f | %.4f | %d | %d |" % [
		label, kind, float(metrics["duration"]), float(metrics["peak"]), float(metrics["rms_db"]),
		float(metrics["seam_step"]), float(metrics["max_step"]), int(metrics["clipped"]), int(metrics["frames"]),
	]


func _run() -> void:
	print("| Stream | Kind | Length s | Peak | RMS dB | Seam step | Max step | Clipped | Frames |")
	print("|---|---|---|---|---|---|---|---|---|")
	for track_id: StringName in MusicDirector.get_track_ids():
		var label: String = String(track_id)
		var stream: AudioStreamWAV = MusicDirector.get_stream(track_id)
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(stream)
		var samples: PackedFloat32Array = ProceduralAudioSynth.decode_stream(stream)
		_check_common(label, stream, metrics)
		_check(float(metrics["peak"]) <= ProceduralAudioSynth.PEAK_LIMIT + PEAK_TOLERANCE, label, "peak above limit")
		var looped: bool = MusicDirector.is_loop_track(track_id)
		if looped:
			_check_loop(label, samples, metrics)
			_check(stream.loop_end == samples.size(), label, "loop_end mismatch")
		else:
			_check(absf(float(metrics["first_sample"])) < 0.0001 and absf(float(metrics["last_sample"])) < 0.0001, label, "one-shot endpoint not zero")
		var buffer_ok: bool = int(ProceduralAudioSynth.measure_buffer(MusicDirector.render_track_buffer(track_id))["non_finite"]) == 0
		_check(buffer_ok, label, "generator buffer has non-finite samples")
		print(_row(label, stream, metrics, "loop" if looped else "one-shot"))
	for bed_id: StringName in AmbienceDirector.get_bed_ids():
		var label: String = String(bed_id)
		var stream: AudioStreamWAV = AmbienceDirector.get_stream(bed_id)
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(stream)
		var samples: PackedFloat32Array = ProceduralAudioSynth.decode_stream(stream)
		_check_common(label, stream, metrics)
		_check(float(metrics["peak"]) <= ProceduralAudioSynth.PEAK_LIMIT + PEAK_TOLERANCE, label, "peak above limit")
		_check_loop(label, samples, metrics)
		_check(stream.loop_end == samples.size(), label, "loop_end mismatch")
		var buffer_ok: bool = int(ProceduralAudioSynth.measure_buffer(AmbienceDirector.render_bed_buffer(bed_id))["non_finite"]) == 0
		_check(buffer_ok, label, "generator buffer has non-finite samples")
		print(_row(label, stream, metrics, "loop"))
	var service := AudioCueService.new()
	var min_peak: float = 1.0
	var max_peak: float = 0.0
	var min_rms: float = 1.0
	var total_frames: int = 0
	var cue_ids: Array[StringName] = AudioCueService.get_known_cue_ids()
	for cue_id: StringName in cue_ids:
		var label: String = String(cue_id)
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		var stream: AudioStreamWAV = service.get_stream(cue_id)
		var metrics: Dictionary = ProceduralAudioSynth.measure_stream(stream)
		_check_common(label, stream, metrics)
		var expected_frames: int = maxi(int(round(float(definition.get("duration", 0.12)) * float(AudioCueService.SAMPLE_RATE))), 1)
		_check(stream.data.size() == expected_frames * AudioCueService.BYTES_PER_SAMPLE, label, "cue length mismatch")
		_check(float(metrics["peak"]) <= CUE_PEAK_LIMIT, label, "headroom violation")
		_check(absf(float(metrics["first_sample"])) < 0.0001 and absf(float(metrics["last_sample"])) < 0.0001, label, "endpoint not zero")
		_check(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, label, "cue must not loop")
		min_peak = minf(min_peak, float(metrics["peak"]))
		max_peak = maxf(max_peak, float(metrics["peak"]))
		min_rms = minf(min_rms, float(metrics["rms"]))
		total_frames += int(metrics["frames"])
	service.free()
	print("")
	print("Cues: %d, total %.3f s, peak %.4f..%.4f, min RMS %.4f, all endpoints 0.0, all non-looping." % [
		cue_ids.size(), float(total_frames) / float(AudioCueService.SAMPLE_RATE), min_peak, max_peak, min_rms,
	])
	if _failures.is_empty():
		print("AUDIO_INTEGRITY: PASS (%d tracks, %d beds, %d cues)" % [MusicDirector.get_track_ids().size(), AmbienceDirector.get_bed_ids().size(), cue_ids.size()])
		quit(0)
		return
	for failure: String in _failures:
		print("FAIL: " + failure)
	print("AUDIO_INTEGRITY: FAIL (%d issues)" % _failures.size())
	quit(1)
