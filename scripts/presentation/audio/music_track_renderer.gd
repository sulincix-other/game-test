class_name MusicTrackRenderer
extends RefCounted
## Pure static composition renderers for [MusicDirector]: turns each track id
## into a mono float PCM buffer using [ProceduralAudioSynth] primitives.
## Loop buffers are mixed circularly (release tails wrap to frame 0) so the
## waveform is continuous across the loop seam; stings are linear one-shots.

const SR: float = float(ProceduralAudioSynth.SAMPLE_RATE)


## Renders [param track_id] into [param buffer] (already sized to the track
## length). Unknown ids leave the buffer silent.
static func render(buffer: PackedFloat32Array, track_id: StringName, spec: Dictionary, seed_value: int) -> void:
	match track_id:
		MusicDirector.TRACK_MENU:
			_render_menu(buffer, spec, seed_value)
		MusicDirector.TRACK_CALM:
			_render_calm(buffer, spec, seed_value)
		MusicDirector.TRACK_COMBAT:
			_render_combat(buffer, spec, seed_value)
		MusicDirector.TRACK_VICTORY:
			_render_victory(buffer)
		MusicDirector.TRACK_DEFEAT:
			_render_defeat(buffer)
		MusicDirector.TRACK_AGE_UP:
			_render_age_up(buffer)
		MusicDirector.TRACK_RESEARCH:
			_render_research(buffer)


# --- Static composition helpers ------------------------------------------------

const QUALITY_INTERVALS: Dictionary = {
	&"maj": [0, 4, 7], &"min": [0, 3, 7], &"sus": [0, 5, 7],
}


static func _beat_seconds(spec: Dictionary) -> float:
	return 60.0 / maxf(float(spec.get("tempo_bpm", 96.0)), 1.0)


## Frame index of [param beat] inside [param bar] (0-based) for a loop spec.
static func _frame_at(spec: Dictionary, bar: int, beat: float) -> int:
	var beats: float = float(bar) * float(spec.get("beats_per_bar", 4)) + beat
	return int(round(beats * _beat_seconds(spec) * float(ProceduralAudioSynth.SAMPLE_RATE)))


static func _beats_to_seconds(spec: Dictionary, beats: float) -> float:
	return beats * _beat_seconds(spec)


static func _seconds_to_frame(seconds: float) -> int:
	return int(round(seconds * float(ProceduralAudioSynth.SAMPLE_RATE)))


static func _chord_notes(root: int, quality: StringName, offset: int = 12) -> Array[int]:
	var intervals: Array = QUALITY_INTERVALS.get(quality, QUALITY_INTERVALS[&"maj"]) as Array
	var notes: Array[int] = []
	for interval: Variant in intervals:
		notes.append(root + offset + int(interval))
	return notes


## Sustained strings + organ chord bed for one bar.
static func _mix_pad(
	buffer: PackedFloat32Array, start: int, root: int, quality: StringName,
	seconds: float, gain: float, looped: bool
) -> void:
	var octave: int = root + 24
	ProceduralAudioSynth.mix_tone(buffer, start, ProceduralAudioSynth.midi_to_frequency(octave), seconds, &"strings", gain, looped)
	for note: int in _chord_notes(root, quality, 12):
		var frequency: float = ProceduralAudioSynth.midi_to_frequency(note)
		ProceduralAudioSynth.mix_tone(buffer, start, frequency, seconds, &"strings", gain, looped)
		ProceduralAudioSynth.mix_tone(buffer, start, frequency, seconds, &"organ", gain * 0.45, looped)


## Plucked lute/harp arpeggio: [param pattern] lists semitone offsets from the
## chord root already shifted to the arpeggio octave; step in beats.
static func _mix_arpeggio(
	buffer: PackedFloat32Array, start: int, root: int, offsets: Array,
	note_beats: float, step_beats: float, spec: Dictionary, timbre: StringName,
	gain: float, accent_gain: float, looped: bool, accent_every: int = 4
) -> void:
	var note_seconds: float = maxf(_beats_to_seconds(spec, note_beats), 0.05)
	var step_frames: int = int(round(_beats_to_seconds(spec, step_beats) * float(ProceduralAudioSynth.SAMPLE_RATE)))
	for index: int in range(offsets.size()):
		var note: int = root + int(offsets[index])
		var note_gain: float = accent_gain if index % accent_every == 0 else gain
		ProceduralAudioSynth.mix_tone(
			buffer, start + index * step_frames, ProceduralAudioSynth.midi_to_frequency(note),
			note_seconds, timbre, note_gain, looped
		)


## Plays a single melody note [midi] of [beats] beats at bar/beat.
static func _mix_melody_note(
	buffer: PackedFloat32Array, spec: Dictionary, bar: int, beat: float, midi: int,
	beats: float, timbre: StringName, gain: float, looped: bool, length_scale: float = 0.94
) -> void:
	var seconds: float = maxf(_beats_to_seconds(spec, beats) * length_scale, 0.06)
	ProceduralAudioSynth.mix_tone(
		buffer, _frame_at(spec, bar, beat), ProceduralAudioSynth.midi_to_frequency(midi),
		seconds, timbre, gain, looped
	)


## Melody events are arrays of [beat, midi, beats] played in one bar.
static func _mix_melody_bar(
	buffer: PackedFloat32Array, spec: Dictionary, bar: int, events: Array,
	timbre: StringName, gain: float, looped: bool
) -> void:
	for event: Variant in events:
		var parts: Array = event as Array
		_mix_melody_note(buffer, spec, bar, float(parts[0]), int(parts[1]), float(parts[2]), timbre, gain, looped)


## Low drum hit at a bar/beat.
static func _mix_bar_drum(
	buffer: PackedFloat32Array, spec: Dictionary, bar: int, beat: float, gain: float,
	decay: float, noise: float, pitch: float, duration: float, looped: bool, offset: int
) -> void:
	ProceduralAudioSynth.mix_drum(
		buffer, _frame_at(spec, bar, beat), pitch, pitch * 0.58, duration, gain, decay, noise, offset, looped
	)


# --- Track renderers (loops mix circularly so tails wrap seamlessly) ----------

const MENU_PROGRESSION: Array = [
	[50, &"maj"], [47, &"min"], [43, &"maj"], [45, &"maj"],
	[50, &"maj"], [43, &"maj"], [40, &"min"], [45, &"maj"],
	[47, &"min"], [43, &"maj"], [45, &"maj"], [45, &"maj"],
]
const MENU_MELODY: Array = [
	[[0.0, 69, 2.0], [2.0, 74, 2.0]],
	[[0.0, 71, 1.5], [1.5, 69, 0.5], [2.0, 66, 2.0]],
	[[0.0, 67, 2.0], [2.0, 71, 1.0], [3.0, 74, 1.0]],
	[[0.0, 73, 1.5], [1.5, 71, 0.5], [2.0, 69, 2.0]],
	[[0.0, 74, 2.5], [2.5, 69, 0.5], [3.0, 66, 1.0]],
	[[0.0, 67, 1.5], [1.5, 69, 0.5], [2.0, 71, 2.0]],
	[[0.0, 67, 1.0], [1.0, 64, 1.0], [2.0, 67, 1.0], [3.0, 71, 1.0]],
	[[0.0, 69, 2.0], [2.0, 73, 1.0], [3.0, 76, 1.0]],
	[[0.0, 74, 1.5], [1.5, 73, 0.5], [2.0, 71, 2.0]],
	[[0.0, 71, 1.0], [1.0, 69, 1.0], [2.0, 67, 1.0], [3.0, 71, 1.0]],
	[[0.0, 69, 2.0], [2.0, 73, 1.0], [3.0, 71, 1.0]],
	[[0.0, 69, 2.5], [2.5, 73, 0.75], [3.25, 69, 0.75]],
]
const MENU_BELLS: Array = [[0, 74], [4, 74], [8, 71], [10, 73], [11, 74]]


static func _render_menu(buffer: PackedFloat32Array, spec: Dictionary, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var bar_seconds: float = _beats_to_seconds(spec, 4.0)
	for bar: int in range(12):
		var entry: Array = MENU_PROGRESSION[bar] as Array
		var root: int = int(entry[0])
		var quality: StringName = entry[1] as StringName
		var chord: Array[int] = _chord_notes(root, quality, 12)
		var bar_start: int = _frame_at(spec, bar, 0.0)
		# Sustained strings/organ pad + bass foundation.
		_mix_pad(buffer, bar_start, root, quality, bar_seconds * 0.99, 0.075, true)
		ProceduralAudioSynth.mix_tone(
			buffer, bar_start, ProceduralAudioSynth.midi_to_frequency(root), bar_seconds * 0.9, &"bass", 0.15, true
		)
		if bar >= 8:
			ProceduralAudioSynth.mix_tone(
				buffer, _frame_at(spec, bar, 2.5), ProceduralAudioSynth.midi_to_frequency(root + 7),
				_beats_to_seconds(spec, 1.3), &"bass", 0.09, true
			)
		# Noble lute arpeggio in eighth notes.
		var arp: Array = [chord[0], chord[1], chord[2], root + 24, chord[2], chord[1], root + 24, chord[2]]
		_mix_arpeggio(
			buffer, bar_start, 0, arp, 0.9, 0.5, spec, &"lute",
			0.08 * rng.randf_range(0.9, 1.1), 0.105, true, 4
		)
		# Horn melody carrying the theme.
		_mix_melody_bar(buffer, spec, bar, MENU_MELODY[bar] as Array, &"horn", 0.15, true)
		# Soft timpani: sparse intro hits, then a stately pulse from bar 5.
		if bar >= 4:
			_mix_bar_drum(buffer, spec, bar, 0.0, 0.19, 6.5, 0.08, 104.0, 0.55, true, bar)
			_mix_bar_drum(
				buffer, spec, bar, 2.5, 0.1 * rng.randf_range(0.88, 1.12), 8.0, 0.06, 112.0, 0.3, true, bar + 7
			)
		elif bar == 0 or bar == 2:
			_mix_bar_drum(buffer, spec, bar, 0.0, 0.12, 7.0, 0.06, 104.0, 0.5, true, bar)
	# Heraldic bell accents landing on the main cadences.
	for bell: Variant in MENU_BELLS:
		var pair: Array = bell as Array
		ProceduralAudioSynth.mix_tone(
			buffer, _frame_at(spec, int(pair[0]), 0.0), ProceduralAudioSynth.midi_to_frequency(int(pair[1])),
			1.8, &"bell", 0.07, true
		)


## Calm and combat layers share this 8-bar harmonic grid (and the 96 BPM
## tempo / 20.0 s length) so they can play simultaneously and stay consonant.
const MATCH_PROGRESSION: Array = [
	[43, &"maj"], [40, &"min"], [48, &"maj"], [50, &"maj"],
	[43, &"maj"], [40, &"min"], [45, &"min"], [50, &"maj"],
]
const CALM_MELODY: Array = [
	[[0.0, 74, 1.5], [1.5, 71, 0.5], [2.0, 67, 2.0]],
	[[0.0, 71, 2.0], [2.0, 69, 1.0], [3.0, 67, 1.0]],
	[[0.0, 67, 1.0], [1.0, 72, 1.0], [2.0, 76, 2.0]],
	[[0.0, 74, 2.0], [2.0, 69, 1.0], [3.0, 66, 0.5], [3.5, 69, 0.5]],
	[[0.0, 67, 1.0], [1.0, 71, 1.0], [2.0, 74, 1.5], [3.5, 71, 0.5]],
	[[0.0, 76, 1.5], [1.5, 74, 0.5], [2.0, 71, 2.0]],
	[[0.0, 72, 1.0], [1.0, 71, 1.0], [2.0, 69, 2.0]],
	[[0.0, 69, 1.0], [1.0, 66, 1.0], [2.0, 69, 1.0], [3.0, 74, 1.0]],
]
const COMBAT_HORN_MOTIF: Array = [
	[[0.0, 74, 1.5], [1.5, 71, 0.5], [2.0, 74, 1.0], [3.0, 79, 1.0]],
	[[0.0, 76, 2.0], [2.0, 74, 1.0], [3.0, 71, 1.0]],
	[[0.0, 72, 1.5], [1.5, 71, 0.5], [2.0, 69, 2.0]],
	[[0.0, 69, 1.5], [1.5, 66, 0.5], [2.0, 74, 1.5], [3.5, 69, 0.5]],
]


static func _render_calm(buffer: PackedFloat32Array, spec: Dictionary, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var bar_seconds: float = _beats_to_seconds(spec, 4.0)
	var beat_seconds: float = _beat_seconds(spec)
	for bar: int in range(8):
		var entry: Array = MATCH_PROGRESSION[bar] as Array
		var root: int = int(entry[0])
		var quality: StringName = entry[1] as StringName
		var chord: Array[int] = _chord_notes(root, quality, 12)
		var bar_start: int = _frame_at(spec, bar, 0.0)
		# Warm, airy pad + soft bass.
		_mix_pad(buffer, bar_start, root, quality, bar_seconds * 0.99, 0.085, true)
		ProceduralAudioSynth.mix_tone(
			buffer, bar_start, ProceduralAudioSynth.midi_to_frequency(root), bar_seconds * 0.86, &"bass", 0.12, true
		)
		if bar >= 4:
			ProceduralAudioSynth.mix_tone(
				buffer, _frame_at(spec, bar, 3.0), ProceduralAudioSynth.midi_to_frequency(root + 7),
				beat_seconds * 0.9, &"bass", 0.06, true
			)
		# Gentle quarter-note lute arpeggio.
		var arp: Array = [chord[0], chord[1], chord[2], root + 24]
		_mix_arpeggio(
			buffer, bar_start, 0, arp, 1.35, 1.0, spec, &"lute",
			0.085 * rng.randf_range(0.9, 1.1), 0.10, true, 4
		)
		# Flute melody floating above.
		_mix_melody_bar(buffer, spec, bar, CALM_MELODY[bar] as Array, &"flute", 0.16, true)
		# Sparse soft hand drum + brush ticks (no war drums here).
		_mix_bar_drum(buffer, spec, bar, 0.0, 0.085, 9.0, 0.05, 96.0, 0.32, true, bar)
		_mix_bar_drum(
			buffer, spec, bar, 2.5, 0.055 * rng.randf_range(0.85, 1.15), 10.0, 0.05, 104.0, 0.25, true, bar + 5
		)
		for tick_beat: float in [1.0, 3.0]:
			ProceduralAudioSynth.mix_drum(
				buffer, _frame_at(spec, bar, tick_beat), 420.0, 320.0, 0.07, 0.04, 22.0, 0.85, bar * 3 + int(tick_beat), true
			)


static func _render_combat(buffer: PackedFloat32Array, spec: Dictionary, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var beat_seconds: float = _beat_seconds(spec)
	var half_beat_frames: int = int(round(beat_seconds * 0.5 * float(ProceduralAudioSynth.SAMPLE_RATE)))
	var stab_seconds: float = _beats_to_seconds(spec, 0.42)
	for bar: int in range(8):
		var entry: Array = MATCH_PROGRESSION[bar] as Array
		var root: int = int(entry[0])
		var bar_start: int = _frame_at(spec, bar, 0.0)
		# War drums: heavy downbeats with lighter pickup toms.
		_mix_bar_drum(buffer, spec, bar, 0.0, 0.36, 7.5, 0.10, 92.0, 0.5, true, bar)
		_mix_bar_drum(buffer, spec, bar, 0.75, 0.15 * rng.randf_range(0.9, 1.1), 12.0, 0.08, 132.0, 0.22, true, bar + 11)
		_mix_bar_drum(buffer, spec, bar, 1.5, 0.21, 10.0, 0.08, 108.0, 0.28, true, bar + 3)
		_mix_bar_drum(buffer, spec, bar, 2.0, 0.30, 8.0, 0.10, 92.0, 0.45, true, bar + 5)
		_mix_bar_drum(buffer, spec, bar, 2.75, 0.15 * rng.randf_range(0.9, 1.1), 12.0, 0.08, 136.0, 0.22, true, bar + 13)
		_mix_bar_drum(buffer, spec, bar, 3.5, 0.23, 10.0, 0.08, 118.0, 0.28, true, bar + 7)
		# Tabor/snare backbeat with ghost notes.
		for backbeat: Array in [[1.0, 0.21], [1.75, 0.09], [3.0, 0.22], [3.75, 0.09]]:
			ProceduralAudioSynth.mix_drum(
				buffer, _frame_at(spec, bar, float(backbeat[0])), 215.0, 165.0, 0.12,
				float(backbeat[1]) * rng.randf_range(0.92, 1.08), 19.0, 0.8, bar * 4 + int(float(backbeat[0]) * 4.0), true
			)
		# Driving brass pulse in eighth notes (accents on 1, 2&, 3, 4&).
		for step: int in range(8):
			var accented: bool = step == 0 or step == 3 or step == 4 or step == 6
			var pulse_gain: float = 0.165 if accented else 0.075
			var pulse_frame: int = bar_start + step * half_beat_frames
			ProceduralAudioSynth.mix_tone(
				buffer, pulse_frame, ProceduralAudioSynth.midi_to_frequency(root + 12), stab_seconds, &"horn",
				pulse_gain, true, 0.02, 2.4
			)
			if step == 4:
				ProceduralAudioSynth.mix_tone(
					buffer, pulse_frame, ProceduralAudioSynth.midi_to_frequency(root + 19), stab_seconds, &"horn",
					0.1, true, 0.02, 2.4
				)
		# Spiccato string ostinato.
		var ostinato: Array = [12, 12, 19, 12, 24, 12, 19, 12]
		_mix_arpeggio(
			buffer, bar_start, root, ostinato, 0.5, 0.5, spec, &"ostinato",
			0.095 * rng.randf_range(0.92, 1.08), 0.13, true, 4
		)
		# Second half: horn counter-motif lifts the intensity.
		if bar >= 4:
			_mix_melody_bar(
				buffer, spec, bar, COMBAT_HORN_MOTIF[bar - 4] as Array, &"horn", 0.14, true
			)
			ProceduralAudioSynth.mix_tone(
				buffer, bar_start, ProceduralAudioSynth.midi_to_frequency(root), _beats_to_seconds(spec, 3.6),
				&"bass", 0.14, true, 0.02, 1.2
			)


# --- One-shot stings (linear buffers; finalize applies fade-in/out ramps) -----


static func _render_victory(buffer: PackedFloat32Array) -> void:
	var fanfare: Array = [[0.0, 62, 0.2], [0.25, 69, 0.2], [0.5, 74, 0.2], [0.75, 78, 0.2], [1.0, 81, 0.24]]
	for raw: Variant in fanfare:
		var note: Array = raw as Array
		ProceduralAudioSynth.mix_tone(
			buffer, _seconds_to_frame(float(note[0])), ProceduralAudioSynth.midi_to_frequency(int(note[1])),
			float(note[2]), &"horn", 0.17, false
		)
	for hit: Array in [[0.0, 0.34], [0.5, 0.16], [0.75, 0.18], [1.0, 0.2]]:
		ProceduralAudioSynth.mix_drum(
			buffer, _seconds_to_frame(float(hit[0])), 108.0, 60.0, 0.4, float(hit[1]), 8.5, 0.08,
			int(float(hit[0]) * 10.0), false
		)
	var chord_at: float = 1.25
	for midi: int in [62, 66, 69, 74]:
		ProceduralAudioSynth.mix_tone(
			buffer, _seconds_to_frame(chord_at), ProceduralAudioSynth.midi_to_frequency(midi), 2.7, &"strings", 0.12, false
		)
	ProceduralAudioSynth.mix_tone(
		buffer, _seconds_to_frame(chord_at), ProceduralAudioSynth.midi_to_frequency(74), 2.5, &"horn", 0.15, false
	)
	ProceduralAudioSynth.mix_tone(
		buffer, _seconds_to_frame(chord_at), ProceduralAudioSynth.midi_to_frequency(69), 2.5, &"horn", 0.11, false
	)
	ProceduralAudioSynth.mix_tone(
		buffer, _seconds_to_frame(chord_at), ProceduralAudioSynth.midi_to_frequency(50), 2.6, &"bass", 0.18, false
	)
	ProceduralAudioSynth.mix_drum(buffer, _seconds_to_frame(chord_at), 104.0, 58.0, 0.6, 0.34, 7.0, 0.08, 3, false)
	ProceduralAudioSynth.mix_drum(buffer, _seconds_to_frame(1.75), 104.0, 62.0, 0.3, 0.13, 9.0, 0.06, 4, false)
	ProceduralAudioSynth.mix_drum(buffer, _seconds_to_frame(2.25), 104.0, 62.0, 0.3, 0.1, 9.0, 0.06, 5, false)
	for bell: Array in [[chord_at, 86, 1.9, 0.09], [chord_at + 0.25, 81, 1.6, 0.07], [chord_at + 0.5, 90, 1.4, 0.06]]:
		ProceduralAudioSynth.mix_tone(
			buffer, _seconds_to_frame(float(bell[0])), ProceduralAudioSynth.midi_to_frequency(int(bell[1])),
			float(bell[2]), &"bell", float(bell[3]), false
		)


static func _render_defeat(buffer: PackedFloat32Array) -> void:
	# Low D drone under the whole sting.
	ProceduralAudioSynth.mix_tone(buffer, 0, ProceduralAudioSynth.midi_to_frequency(38), 4.1, &"bass", 0.17, false, 0.15, 0.2)
	for midi: int in [50, 53, 57]:
		ProceduralAudioSynth.mix_tone(
			buffer, 0, ProceduralAudioSynth.midi_to_frequency(midi), 2.3, &"strings", 0.11, false, 0.3
		)
		ProceduralAudioSynth.mix_tone(
			buffer, _seconds_to_frame(2.2), ProceduralAudioSynth.midi_to_frequency(midi), 2.1, &"strings", 0.1, false, 0.3
		)
	var descent: Array = [[0.0, 62, 0.85, 0.16], [0.8, 60, 0.85, 0.155], [1.6, 58, 0.85, 0.15], [2.4, 57, 1.9, 0.14]]
	for raw: Variant in descent:
		var note: Array = raw as Array
		ProceduralAudioSynth.mix_tone(
			buffer, _seconds_to_frame(float(note[0])), ProceduralAudioSynth.midi_to_frequency(int(note[1])),
			float(note[2]), &"horn", float(note[3]), false, 0.09, 0.9
		)
	for hit: Array in [[0.0, 0.3, 74.0, 0.7, 6.0, 0.12], [2.4, 0.21, 70.0, 0.63, 6.5, 0.1], [3.5, 0.09, 66.0, 0.42, 8.0, 0.08]]:
		ProceduralAudioSynth.mix_drum(
			buffer, _seconds_to_frame(float(hit[0])), float(hit[2]), float(hit[2]) * 0.56, float(hit[3]),
			float(hit[1]), float(hit[4]), float(hit[5]), int(float(hit[0]) * 10.0), false
		)
	ProceduralAudioSynth.mix_tone(
		buffer, _seconds_to_frame(2.4), ProceduralAudioSynth.midi_to_frequency(62), 1.8, &"bell", 0.07, false
	)


static func _render_age_up(buffer: PackedFloat32Array) -> void:
	# Timpani roll building into the horn call.
	for index: int in range(8):
		var hit_at: float = 0.03 + float(index) * 0.07
		var roll_gain: float = lerpf(0.09, 0.25, float(index) / 7.0)
		ProceduralAudioSynth.mix_drum(
			buffer, _seconds_to_frame(hit_at), 108.0, 64.0, 0.2, roll_gain, 11.0, 0.05, index, false
		)
	var call: Array = [[0.6, 62, 0.19], [0.8, 66, 0.19], [1.0, 69, 0.19], [1.2, 74, 0.19], [1.4, 78, 0.19]]
	for raw: Variant in call:
		var note: Array = raw as Array
		ProceduralAudioSynth.mix_tone(
			buffer, _seconds_to_frame(float(note[0])), ProceduralAudioSynth.midi_to_frequency(int(note[1])),
			float(note[2]), &"horn", 0.16, false, 0.03, 1.6
		)
	var chord_at: float = 1.6
	for midi: int in [50, 57, 62, 66, 69]:
		ProceduralAudioSynth.mix_tone(
			buffer, _seconds_to_frame(chord_at), ProceduralAudioSynth.midi_to_frequency(midi), 1.65, &"strings", 0.1, false
		)
	ProceduralAudioSynth.mix_tone(
		buffer, _seconds_to_frame(chord_at), ProceduralAudioSynth.midi_to_frequency(74), 1.6, &"horn", 0.13, false
	)
	ProceduralAudioSynth.mix_tone(
		buffer, _seconds_to_frame(chord_at), ProceduralAudioSynth.midi_to_frequency(69), 1.6, &"horn", 0.1, false
	)
	ProceduralAudioSynth.mix_drum(buffer, _seconds_to_frame(chord_at), 106.0, 58.0, 0.55, 0.33, 7.5, 0.08, 11, false)
	for bell: Array in [[chord_at, 86, 1.6, 0.1], [chord_at + 0.25, 81, 1.4, 0.08], [chord_at + 0.5, 90, 1.2, 0.07]]:
		ProceduralAudioSynth.mix_tone(
			buffer, _seconds_to_frame(float(bell[0])), ProceduralAudioSynth.midi_to_frequency(int(bell[1])),
			float(bell[2]), &"bell", float(bell[3]), false
		)


static func _render_research(buffer: PackedFloat32Array) -> void:
	var arpeggio: Array = [[0.0, 79, 0.5, 0.2], [0.09, 83, 0.5, 0.18], [0.18, 86, 0.55, 0.17]]
	for raw: Variant in arpeggio:
		var note: Array = raw as Array
		ProceduralAudioSynth.mix_tone(
			buffer, _seconds_to_frame(float(note[0])), ProceduralAudioSynth.midi_to_frequency(int(note[1])),
			float(note[2]), &"lute", float(note[3]), false
		)
	ProceduralAudioSynth.mix_tone(buffer, _seconds_to_frame(0.27), ProceduralAudioSynth.midi_to_frequency(91), 1.0, &"bell", 0.13, false)
	ProceduralAudioSynth.mix_tone(buffer, _seconds_to_frame(0.36), ProceduralAudioSynth.midi_to_frequency(86), 1.0, &"bell", 0.09, false)
	for midi: int in [67, 74, 79]:
		ProceduralAudioSynth.mix_tone(
			buffer, _seconds_to_frame(0.27), ProceduralAudioSynth.midi_to_frequency(midi), 1.1, &"strings", 0.06, false, 0.05, 1.5
		)
