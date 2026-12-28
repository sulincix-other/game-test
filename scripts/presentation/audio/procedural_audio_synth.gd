class_name ProceduralAudioSynth
extends RefCounted
## Deterministic in-memory PCM synthesis primitives shared by [MusicDirector]
## and [AmbienceDirector].
##
## Everything is rendered from fixed recipes and seeded RNG streams into
## 16-bit mono [AudioStreamWAV] buffers, so results are identical on every run
## and platform and never require audio assets or an audio device. Looped
## buffers mix circularly (release tails wrap to the start) so loops are
## seamless; one-shots get global fade-in/out ramps so they start and end at
## zero. Every buffer is normalized to [constant PEAK_LIMIT] (-3.1 dBFS), so
## nothing can clip.

const SAMPLE_RATE: int = 22050
const BYTES_PER_SAMPLE: int = 2
const TABLE_SIZE: int = 1024
const NOISE_TABLE_SIZE: int = 4096
const PEAK_LIMIT: float = 0.70
const SILENCE_DB: float = -80.0
const MIN_LINEAR: float = 0.0001
const FULL_SCALE: float = 32767.0

## Timbre recipes: harmonic amplitudes plus a simplified ADSR envelope
## (attack seconds, exponential decay rate toward sustain, sustain level,
## release seconds, optional vibrato Hz/depth and breath noise mix).
const TIMBRES: Dictionary = {
	&"strings": {
		"harmonics": [1.0, 0.5, 0.28, 0.16, 0.08], "attack": 0.35, "decay": 0.35,
		"sustain": 0.82, "release": 0.5, "vibrato_hz": 4.8, "vibrato_depth": 0.0025, "noise": 0.0,
	},
	&"organ": {
		"harmonics": [1.0, 0.0, 0.42, 0.0, 0.2, 0.0, 0.1], "attack": 0.1, "decay": 0.25,
		"sustain": 0.86, "release": 0.35, "vibrato_hz": 0.0, "vibrato_depth": 0.0, "noise": 0.0,
	},
	&"horn": {
		"harmonics": [1.0, 0.55, 0.42, 0.2, 0.12, 0.05], "attack": 0.06, "decay": 1.1,
		"sustain": 0.76, "release": 0.22, "vibrato_hz": 5.2, "vibrato_depth": 0.003, "noise": 0.0,
	},
	&"lute": {
		"harmonics": [1.0, 0.6, 0.2, 0.12, 0.05], "attack": 0.004, "decay": 3.4,
		"sustain": 0.0, "release": 0.1, "vibrato_hz": 0.0, "vibrato_depth": 0.0, "noise": 0.0,
	},
	&"flute": {
		"harmonics": [1.0, 0.18, 0.06], "attack": 0.08, "decay": 0.5,
		"sustain": 0.8, "release": 0.25, "vibrato_hz": 5.5, "vibrato_depth": 0.006, "noise": 0.05,
	},
	&"bell": {
		"harmonics": [1.0, 0.45, 0.25, 0.18, 0.1], "attack": 0.003, "decay": 2.6,
		"sustain": 0.0, "release": 0.3, "vibrato_hz": 0.0, "vibrato_depth": 0.0, "noise": 0.0,
	},
	&"bass": {
		"harmonics": [1.0, 0.35, 0.12], "attack": 0.02, "decay": 0.8,
		"sustain": 0.62, "release": 0.2, "vibrato_hz": 0.0, "vibrato_depth": 0.0, "noise": 0.0,
	},
	&"ostinato": {
		"harmonics": [1.0, 0.7, 0.45, 0.3, 0.15, 0.08], "attack": 0.012, "decay": 5.0,
		"sustain": 0.0, "release": 0.06, "vibrato_hz": 0.0, "vibrato_depth": 0.0, "noise": 0.0,
	},
}

static var _wave_tables: Dictionary = {}
static var _sine_table: PackedFloat32Array = PackedFloat32Array()
static var _noise_tables: Dictionary = {}


## Equal-temperament frequency for a MIDI note number (A4 = 69 = 440 Hz).
static func midi_to_frequency(note: int) -> float:
	return 440.0 * pow(2.0, float(note - 69) / 12.0)


## Shared sine lookup table in [-1, 1].
static func get_sine_table() -> PackedFloat32Array:
	if _sine_table.is_empty():
		_sine_table.resize(TABLE_SIZE)
		for index: int in range(TABLE_SIZE):
			_sine_table[index] = sin(TAU * float(index) / float(TABLE_SIZE))
	return _sine_table


## Deterministic, zero-mean noise lookup table in [-1, 1] keyed by
## [param seed_value] (one cached table per seed; identical seeds reproduce
## identical bytes regardless of which other tracks were synthesized first).
static func get_noise_table(seed_value: int) -> PackedFloat32Array:
	if _noise_tables.has(seed_value):
		return _noise_tables[seed_value] as PackedFloat32Array
	var table: PackedFloat32Array = PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	table.resize(NOISE_TABLE_SIZE)
	var mean: float = 0.0
	for index: int in range(NOISE_TABLE_SIZE):
		var value: float = rng.randf_range(-1.0, 1.0)
		table[index] = value
		mean += value
	mean /= float(NOISE_TABLE_SIZE)
	for index: int in range(NOISE_TABLE_SIZE):
		table[index] = table[index] - mean
	_noise_tables[seed_value] = table
	return table


## Normalized harmonic wavetable for a timbre key (lazily cached).
static func get_wave_table(timbre: StringName) -> PackedFloat32Array:
	if _wave_tables.has(timbre):
		return _wave_tables[timbre] as PackedFloat32Array
	var recipe: Dictionary = TIMBRES.get(timbre, TIMBRES[&"flute"]) as Dictionary
	var harmonics: Array = recipe.get("harmonics", [1.0]) as Array
	var table: PackedFloat32Array = PackedFloat32Array()
	table.resize(TABLE_SIZE)
	var peak: float = 0.0
	for index: int in range(TABLE_SIZE):
		var angle: float = TAU * float(index) / float(TABLE_SIZE)
		var value: float = 0.0
		for harmonic: int in range(harmonics.size()):
			value += float(harmonics[harmonic]) * sin(angle * float(harmonic + 1))
		table[index] = value
		peak = maxf(peak, absf(value))
	if peak > 0.0:
		for index: int in range(TABLE_SIZE):
			table[index] = table[index] / peak
	_wave_tables[timbre] = table
	return table


## Drops cached wavetables/noise (tests only).
static func clear_tables() -> void:
	_wave_tables.clear()
	_sine_table = PackedFloat32Array()
	_noise_tables.clear()


## Adds one enveloped wavetable note into [param buffer]. Looped buffers wrap
## the note (including its release tail) around the end so seams stay clean.
static func mix_tone(
	buffer: PackedFloat32Array,
	start_frame: int,
	frequency: float,
	duration: float,
	timbre: StringName,
	gain: float,
	looped: bool,
	attack_override: float = -1.0,
	decay_override: float = -1.0
) -> void:
	var frames: int = buffer.size()
	if frames <= 0 or duration <= 0.0 or frequency <= 0.0 or gain == 0.0:
		return
	var recipe: Dictionary = TIMBRES.get(timbre, TIMBRES[&"flute"]) as Dictionary
	var table: PackedFloat32Array = get_wave_table(timbre)
	var attack: float = float(recipe.get("attack", 0.02)) if attack_override < 0.0 else attack_override
	var decay: float = float(recipe.get("decay", 1.0)) if decay_override < 0.0 else decay_override
	var sustain: float = float(recipe.get("sustain", 0.7))
	var release: float = float(recipe.get("release", 0.2))
	var vibrato_hz: float = float(recipe.get("vibrato_hz", 0.0))
	var vibrato_depth: float = float(recipe.get("vibrato_depth", 0.0))
	var noise_mix: float = float(recipe.get("noise", 0.0))
	var total_frames: int = maxi(int(round(duration * float(SAMPLE_RATE))), 1)
	attack = clampf(attack, 0.001, maxf(duration * 0.5, 0.001))
	release = clampf(release, 0.002, maxf(duration * 0.5, 0.002))
	var rate: float = float(SAMPLE_RATE)
	var attack_frames: int = maxi(int(round(attack * rate)), 1)
	var release_frames: int = maxi(int(round(release * rate)), 1)
	var release_start: int = maxi(total_frames - release_frames, attack_frames)
	var phase_step: float = frequency * float(TABLE_SIZE) / rate
	var vibrato_step: float = vibrato_hz * float(TABLE_SIZE) / rate
	var vibrato_phase: float = 0.0
	var vibrato_scale: float = vibrato_depth * float(TABLE_SIZE)
	var decay_factor: float = exp(-decay / rate)
	var decay_level: float = 1.0
	var sine: PackedFloat32Array = get_sine_table()
	var noise: PackedFloat32Array = get_noise_table(7301 + int(timbre.hash() % 997))
	var noise_index: int = int(start_frame) % NOISE_TABLE_SIZE
	var phase: float = 0.0
	var cursor: int = start_frame % frames
	for frame: int in range(total_frames):
		var env: float = 1.0
		if frame < attack_frames:
			env = float(frame) / float(attack_frames)
		else:
			decay_level *= decay_factor
			env = sustain + (1.0 - sustain) * decay_level
		if frame >= release_start:
			env *= float(total_frames - frame) / float(maxi(total_frames - release_start, 1))
		var step: float = phase_step
		if vibrato_depth > 0.0:
			step += sine[int(vibrato_phase) % TABLE_SIZE] * vibrato_scale
			vibrato_phase += vibrato_step
			if vibrato_phase >= float(TABLE_SIZE):
				vibrato_phase -= float(TABLE_SIZE)
		var sample: float = table[int(phase)]
		if noise_mix > 0.0:
			sample = lerpf(sample, noise[noise_index % NOISE_TABLE_SIZE], noise_mix)
			noise_index += 1
		buffer[cursor] += sample * env * gain
		phase += step
		if phase >= float(TABLE_SIZE):
			phase -= float(TABLE_SIZE)
		cursor += 1
		if cursor >= frames:
			if not looped:
				break
			cursor = 0


## Adds one decaying drum/percussion hit: a pitched sine drop plus a noise
## burst (noise_mix 0..1), shaped by a short attack and exponential decay.
static func mix_drum(
	buffer: PackedFloat32Array,
	start_frame: int,
	frequency_start: float,
	frequency_end: float,
	duration: float,
	gain: float,
	decay: float,
	noise_mix: float,
	noise_offset: int,
	looped: bool
) -> void:
	var frames: int = buffer.size()
	if frames <= 0 or duration <= 0.0 or gain == 0.0:
		return
	var total_frames: int = maxi(int(round(duration * float(SAMPLE_RATE))), 1)
	var rate: float = float(SAMPLE_RATE)
	var attack_frames: int = maxi(int(round(0.003 * rate)), 1)
	var release_frames: int = maxi(int(round(0.012 * rate)), 1)
	var release_start: int = maxi(total_frames - release_frames, attack_frames)
	var decay_factor: float = exp(-decay / rate)
	var decay_level: float = 1.0
	var sine: PackedFloat32Array = get_sine_table()
	var noise: PackedFloat32Array = get_noise_table(9109 + noise_offset * 13)
	var noise_amount: float = clampf(noise_mix, 0.0, 1.0)
	var phase: float = 0.0
	var noise_phase: float = float(noise_offset * 37) / float(NOISE_TABLE_SIZE)
	var noise_step: float = 0.83 + 0.0017 * float(noise_offset % 97)
	var pitch_level: float = 1.0
	var pitch_decay: float = exp(-1.0 / (0.07 * rate))
	var cursor: int = start_frame % frames
	for frame: int in range(total_frames):
		var env: float = float(frame) / float(attack_frames) if frame < attack_frames else decay_level
		if frame >= attack_frames:
			decay_level *= decay_factor
		if frame >= release_start:
			env *= float(total_frames - frame) / float(maxi(total_frames - release_start, 1))
		pitch_level *= pitch_decay
		var frequency: float = lerpf(frequency_end, frequency_start, pitch_level)
		phase += frequency * float(TABLE_SIZE) / rate
		if phase >= float(TABLE_SIZE):
			phase -= float(TABLE_SIZE)
		var tone: float = sine[int(phase) % TABLE_SIZE]
		var sample: float = tone
		if noise_amount > 0.0:
			var grain: float = noise[int(noise_phase) % NOISE_TABLE_SIZE]
			sample = lerpf(tone, grain, noise_amount)
			noise_phase += noise_step
			if noise_phase >= float(NOISE_TABLE_SIZE):
				noise_phase -= float(NOISE_TABLE_SIZE)
		buffer[cursor] += sample * env * gain
		cursor += 1
		if cursor >= frames:
			if not looped:
				break
			cursor = 0


## Peak-normalizes [param buffer] to [param peak_limit], applies fade ramps to
## one-shots, and encodes a mono 16-bit [AudioStreamWAV]. Looped streams get
## LOOP_FORWARD over the whole buffer; one-shots get LOOP_DISABLED and start
## and end at exactly zero.
static func finalize_stream(
	buffer: PackedFloat32Array,
	looped: bool,
	peak_limit: float = PEAK_LIMIT,
	fade_in_s: float = 0.004,
	fade_out_s: float = 0.12
) -> AudioStreamWAV:
	var frames: int = buffer.size()
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	if frames <= 0:
		stream.data = PackedByteArray()
		return stream
	if not looped:
		var fade_in_frames: int = clampi(int(round(fade_in_s * float(SAMPLE_RATE))), 1, frames)
		var fade_out_frames: int = clampi(int(round(fade_out_s * float(SAMPLE_RATE))), 1, frames)
		for frame: int in range(fade_in_frames):
			buffer[frame] = buffer[frame] * float(frame) / float(fade_in_frames)
		var out_start: int = frames - fade_out_frames
		for frame: int in range(out_start, frames):
			buffer[frame] = buffer[frame] * float(frames - 1 - frame) / float(fade_out_frames)
	var peak: float = 0.0
	for frame: int in range(frames):
		# Defensive: a non-finite generator sample must never poison the PCM.
		if not is_finite(buffer[frame]):
			buffer[frame] = 0.0
		peak = maxf(peak, absf(buffer[frame]))
	var scale: float = clampf(peak_limit, 0.0, 0.99) / peak if peak > 0.0 else 0.0
	var data: PackedByteArray = PackedByteArray()
	data.resize(frames * BYTES_PER_SAMPLE)
	for frame: int in range(frames):
		data.encode_s16(frame * BYTES_PER_SAMPLE, clampi(int(round(buffer[frame] * scale * FULL_SCALE)), -32768, 32767))
	stream.data = data
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = frames
	else:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		stream.loop_begin = 0
		stream.loop_end = 0
	return stream


## Decodes a synthesized stream and returns objective measurements: peak, RMS
## (linear and dB), DC offset, low/mid/high band RMS (one-pole split at 200 Hz
## and 1.5 kHz), loop seam step, largest sample-to-sample step (click check),
## endpoint samples, clipped-sample count and zero-crossing rate.
static func measure_stream(stream: AudioStreamWAV) -> Dictionary:
	var result: Dictionary = {
		"frames": 0, "duration": 0.0, "sample_rate": 0, "loop_mode": 0, "looped": false,
		"peak": 0.0, "rms": 0.0, "rms_db": -200.0, "dc_offset": 0.0,
		"low_rms": 0.0, "mid_rms": 0.0, "high_rms": 0.0,
		"seam_step": 0.0, "max_step": 0.0, "first_sample": 0.0, "last_sample": 0.0,
		"clipped": 0, "zero_crossings": 0, "zero_cross_rate": 0.0,
	}
	if stream == null:
		return result
	var data: PackedByteArray = stream.data
	var frames: int = data.size() / BYTES_PER_SAMPLE
	result["frames"] = frames
	result["sample_rate"] = stream.mix_rate
	result["duration"] = float(frames) / float(maxi(stream.mix_rate, 1))
	result["loop_mode"] = int(stream.loop_mode)
	result["looped"] = stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
	if frames <= 0:
		return result
	var rate: float = float(maxi(stream.mix_rate, 1))
	var alpha_low: float = 1.0 - exp(-TAU * 200.0 / rate)
	var alpha_mid: float = 1.0 - exp(-TAU * 1500.0 / rate)
	var low_state: float = 0.0
	var mid_state: float = 0.0
	var sum_sq: float = 0.0
	var low_sq: float = 0.0
	var mid_sq: float = 0.0
	var high_sq: float = 0.0
	var sum: float = 0.0
	var peak: float = 0.0
	var max_step: float = 0.0
	var clipped: int = 0
	var zero_crossings: int = 0
	var previous: float = 0.0
	var first: float = 0.0
	for frame: int in range(frames):
		var raw: int = data.decode_s16(frame * BYTES_PER_SAMPLE)
		if raw >= 32767 or raw <= -32768:
			clipped += 1
		var value: float = float(raw) / 32768.0
		if frame == 0:
			first = value
		else:
			max_step = maxf(max_step, absf(value - previous))
			if (value >= 0.0) != (previous >= 0.0):
				zero_crossings += 1
		previous = value
		peak = maxf(peak, absf(value))
		sum += value
		sum_sq += value * value
		low_state += alpha_low * (value - low_state)
		mid_state += alpha_mid * (value - mid_state)
		var low: float = low_state
		var mid: float = mid_state - low_state
		var high: float = value - mid_state
		low_sq += low * low
		mid_sq += mid * mid
		high_sq += high * high
	var count: float = float(frames)
	var rms: float = sqrt(sum_sq / count)
	result["peak"] = peak
	result["rms"] = rms
	result["rms_db"] = linear_to_db(maxf(rms, 0.00001))
	result["dc_offset"] = sum / count
	result["low_rms"] = sqrt(low_sq / count)
	result["mid_rms"] = sqrt(mid_sq / count)
	result["high_rms"] = sqrt(high_sq / count)
	result["seam_step"] = absf(first - previous)
	result["max_step"] = max_step
	result["first_sample"] = first
	result["last_sample"] = previous
	result["zero_crossings"] = zero_crossings
	result["zero_cross_rate"] = float(zero_crossings) / maxf(float(frames) / rate, 0.001)
	return result


## Decodes a 16-bit mono PCM stream into normalized float samples in [-1, 1].
static func decode_stream(stream: AudioStreamWAV) -> PackedFloat32Array:
	var samples: PackedFloat32Array = PackedFloat32Array()
	if stream == null:
		return samples
	var data: PackedByteArray = stream.data
	var frames: int = data.size() / BYTES_PER_SAMPLE
	samples.resize(frames)
	for frame: int in range(frames):
		samples[frame] = float(data.decode_s16(frame * BYTES_PER_SAMPLE)) / 32768.0
	return samples


## Measures a pre-finalize generator buffer: non-finite sample count, peak,
## RMS and loop seam step (last sample -> first sample).
static func measure_buffer(buffer: PackedFloat32Array) -> Dictionary:
	var frames: int = buffer.size()
	var result: Dictionary = {
		"frames": frames, "non_finite": 0, "peak": 0.0, "rms": 0.0,
		"seam_step": 0.0, "max_step": 0.0,
	}
	if frames <= 0:
		return result
	var non_finite: int = 0
	var peak: float = 0.0
	var sum_sq: float = 0.0
	var max_step: float = 0.0
	var previous: float = 0.0
	for frame: int in range(frames):
		var value: float = buffer[frame]
		if not is_finite(value):
			non_finite += 1
			continue
		if frame > 0:
			max_step = maxf(max_step, absf(value - previous))
		previous = value
		peak = maxf(peak, absf(value))
		sum_sq += value * value
	result["non_finite"] = non_finite
	result["peak"] = peak
	result["rms"] = sqrt(sum_sq / float(frames))
	result["max_step"] = max_step
	result["seam_step"] = absf(buffer[0] - previous) if is_finite(buffer[0]) else 0.0
	return result


## Converts a linear gain (0..1) to a player volume in dB, clamped to
## [constant SILENCE_DB] so a zero gain is fully silent.
static func gain_to_db(gain: float) -> float:
	return linear_to_db(maxf(gain, MIN_LINEAR))
