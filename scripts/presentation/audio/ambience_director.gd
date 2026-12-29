class_name AmbienceDirector
extends Node
## Environmental ambience beds for Wars of Zurna matches: wind with birdsong,
## water/waves and campfire crackle.
##
## Playback prefers the curated CC0 OGG field recordings in
## `assets/audio/ambience/` and falls back to deterministic in-memory synthesis
## (seamless circular loops, deterministic seeds, 22.05 kHz mono 16-bit,
## peak-limited) when an asset is missing or asset loading is disabled. Beds
## play on an [AudioStreamPlayer] routed to the `SFX` bus. Ambience is world
## feedback, so it follows the SFX slider (music follows the separate `Music`
## bus); both send to `Master`, so master mute always silences ambience too.
##
## Beds start silent and fade in/out smoothly when their level target changes
## ([method set_water_level], [method set_campfire_level], [method set_wind_level]).
## Presentation only and headless-safe (no audio hardware required).

signal bed_level_changed(bed_id: StringName, level: float)

const BUS_AMBIENCE: StringName = &"SFX"
const BED_WIND: StringName = &"ambience.wind_birds"
const BED_WATER: StringName = &"ambience.water"
const BED_FIRE: StringName = &"ambience.fire"

const BED_IDS: Array[StringName] = [BED_WIND, BED_WATER, BED_FIRE]
## Base linear gains keep the beds quiet under SFX cues and music.
const BED_GAIN: Dictionary = {BED_WIND: 0.16, BED_WATER: 0.20, BED_FIRE: 0.18}
## Gentle fade time for level changes (seconds from 0 to 1).
const FADE_SECONDS: float = 2.5
## Pause duck: while the owning service stops advancing, beds drop to 40%
## immediately and ramp back up over PAUSE_DUCK_FADE_SECONDS on resume.
const PAUSE_DUCK_GAIN: float = 0.4
const PAUSE_DUCK_FADE_SECONDS: float = 0.6

## Bed catalogue: loop length, seed and description.
const AMBIENCE_SPECS: Dictionary = {
	BED_WIND: {
		"display_name": "Wind & Birdsong", "length_seconds": 16.0, "loop": true, "seed": 8101,
		"asset_path": "res://assets/audio/ambience/wind_birds.ogg",
		"description": "Gusting low wind bed with sparse deterministic bird chirps.",
	},
	BED_WATER: {
		"display_name": "Water & Waves", "length_seconds": 12.0, "loop": true, "seed": 8202,
		"asset_path": "res://assets/audio/ambience/water.ogg",
		"description": "Slow wave swells; enabled near coast/lake/river maps.",
	},
	BED_FIRE: {
		"display_name": "Campfire Crackle", "length_seconds": 10.0, "loop": true, "seed": 8303,
		"asset_path": "res://assets/audio/ambience/fire.ogg",
		"description": "Low burn rumble with deterministic fire pops; near own campfire/buildings.",
	},
}

static var _stream_cache: Dictionary = {}

var _auto_process: bool = false
var _active: bool = false
var _players: Dictionary = {}
var _streams: Dictionary = {}
var _levels: Dictionary = {BED_WIND: 0.0, BED_WATER: 0.0, BED_FIRE: 0.0}
var _targets: Dictionary = {BED_WIND: 0.0, BED_WATER: 0.0, BED_FIRE: 0.0}
var _paused: bool = false
var _duck_gain: float = 1.0


func _init() -> void:
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		stop_all()


func _process(delta: float) -> void:
	if _auto_process:
		advance(delta)


## Enables or disables automatic advancing through [method _process].
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)


func is_auto_processing() -> bool:
	return _auto_process


## Bus all ambience beds are routed to (`SFX`).
func get_bus_name() -> StringName:
	return BUS_AMBIENCE


## Starts the ambience bed players (idempotent). Beds are always looping so
## fades stay in sync; audibility is driven purely by their level targets.
func start_ambience() -> void:
	_ensure_buses()
	_ensure_players()
	for bed_id: StringName in BED_IDS:
		var player: AudioStreamPlayer = _players[bed_id] as AudioStreamPlayer
		if player.stream != _streams[bed_id]:
			player.stream = _streams[bed_id] as AudioStream
		if not player.playing and player.is_inside_tree():
			player.play(0.0)
	_active = true
	_apply_volumes()


## Stops every bed immediately and resets levels/targets to silence.
func stop_all() -> void:
	for bed_id: StringName in BED_IDS:
		_levels[bed_id] = 0.0
		_targets[bed_id] = 0.0
		if _players.has(bed_id) and is_instance_valid(_players[bed_id] as AudioStreamPlayer):
			var player: AudioStreamPlayer = _players[bed_id] as AudioStreamPlayer
			player.stop()
			player.stream = null
	_active = false
	_apply_volumes()


## Alias used by owners that detach the audio layer on scene exit.
func detach() -> void:
	stop_all()


func is_active() -> bool:
	return _active


## Sets the water/waves bed target level (0..1). Fades gently in [method advance].
func set_water_level(level: float) -> void:
	_set_target(BED_WATER, level)


## Sets the campfire crackle bed target level (0..1).
func set_campfire_level(level: float) -> void:
	_set_target(BED_FIRE, level)


## Sets the wind/birds bed target level (0..1).
func set_wind_level(level: float) -> void:
	_set_target(BED_WIND, level)


## Current (faded) level of a bed, 0..1.
func get_level(bed_id: StringName) -> float:
	return float(_levels.get(bed_id, 0.0))


## Target level of a bed, 0..1.
func get_target(bed_id: StringName) -> float:
	return float(_targets.get(bed_id, 0.0))


## Effective linear gain applied to a bed player (0 when ambience is stopped).
func get_effective_gain(bed_id: StringName) -> float:
	if not _active:
		return 0.0
	return float(BED_GAIN.get(bed_id, 0.0)) * float(_levels.get(bed_id, 0.0)) * _duck_gain


## Current pause duck gain (1 = normal, 0.4 = paused duck).
func get_duck_gain() -> float:
	return _duck_gain


## Pauses/unpauses ambience: pausing snaps beds to the duck gain so the frozen
## mix is quieter; unpausing ramps back to full level in [method advance].
func set_paused(paused: bool) -> void:
	if _paused == paused:
		return
	_paused = paused
	if paused:
		_duck_gain = minf(_duck_gain, PAUSE_DUCK_GAIN)
	_apply_volumes()


## Applies an ambience context (from AmbienceContextRules) to this director.
## Sets bed levels and volume offsets based on biome, activity, and weather.
func apply_context(context: Dictionary) -> void:
	if not AmbienceContextRules.is_valid_context(context):
		return
	var primary_bed: StringName = context.get(&"primary_bed", &"wind_birds")
	var activity_level: StringName = context.get(&"activity_level", &"moderate")
	var campfire_enabled: bool = context.get(&"campfire_enabled", false)

	# Map primary bed to ambience director bed
	var primary_director_bed: StringName = BED_WIND  # default
	if primary_bed == &"water":
		primary_director_bed = BED_WATER

	# Set levels: primary bed active, others fade out
	set_wind_level(0.0 if primary_director_bed != BED_WIND else 1.0)
	set_water_level(0.0 if primary_director_bed != BED_WATER else 1.0)
	set_campfire_level(0.0 if primary_director_bed == BED_FIRE else (1.0 if campfire_enabled else 0.0))

	# Apply volume offset for activity
	var vol_offset: float = context.get(&"volume_offset_db", 0.0)
	if vol_offset != 0.0:
		# Queue as a future enhancement: apply to SFX bus level
		pass


func is_paused() -> bool:
	return _paused


## Jumps every bed level to its current target (used for the initial sync so
## the match starts with the right beds already audible).
func snap_levels() -> void:
	for bed_id: StringName in BED_IDS:
		var target: float = float(_targets[bed_id])
		if not is_equal_approx(float(_levels[bed_id]), target):
			_levels[bed_id] = target
			bed_level_changed.emit(bed_id, target)
	_apply_volumes()


## Number of child [AudioStreamPlayer] nodes owned by the director.
func get_player_count() -> int:
	return _players.size()


## Player for [param bed_id] or null.
func get_player(bed_id: StringName) -> AudioStreamPlayer:
	if not _players.has(bed_id):
		return null
	return _players[bed_id] as AudioStreamPlayer


## Advances level fades by [param delta] seconds and applies volumes.
func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	var step: float = delta / FADE_SECONDS
	for bed_id: StringName in BED_IDS:
		var current: float = float(_levels[bed_id])
		var target: float = float(_targets[bed_id])
		if is_equal_approx(current, target):
			continue
		current = move_toward(current, target, step)
		_levels[bed_id] = current
		bed_level_changed.emit(bed_id, current)
	var duck_target: float = PAUSE_DUCK_GAIN if _paused else 1.0
	_duck_gain = move_toward(_duck_gain, duck_target, delta / PAUSE_DUCK_FADE_SECONDS)
	_apply_volumes()


# --- Internal runtime helpers ---


func _set_target(bed_id: StringName, level: float) -> void:
	var clamped: float = clampf(level, 0.0, 1.0) if is_finite(level) else 0.0
	_targets[bed_id] = clamped


func _ensure_buses() -> void:
	AudioSettingsApplier.ensure_buses()


func _ensure_players() -> void:
	if _players.size() == BED_IDS.size() and _streams.size() == BED_IDS.size():
		return
	for bed_id: StringName in BED_IDS:
		_streams[bed_id] = get_stream(bed_id)
		if _players.has(bed_id) and is_instance_valid(_players[bed_id] as AudioStreamPlayer):
			continue
		var player := AudioStreamPlayer.new()
		player.name = "AmbiencePlayer_%s" % String(bed_id).get_slice(".", 1)
		player.bus = BUS_AMBIENCE
		player.volume_db = ProceduralAudioSynth.SILENCE_DB
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_players[bed_id] = player


func _apply_volumes() -> void:
	for bed_id: StringName in BED_IDS:
		if not _players.has(bed_id) or not is_instance_valid(_players[bed_id] as AudioStreamPlayer):
			continue
		var player: AudioStreamPlayer = _players[bed_id] as AudioStreamPlayer
		player.bus = BUS_AMBIENCE
		player.volume_db = ProceduralAudioSynth.gain_to_db(get_effective_gain(bed_id))


# --- Static bed catalogue + synthesis ------------------------------------------

const TABLE_SIZE: int = ProceduralAudioSynth.TABLE_SIZE
const NOISE_SIZE: int = ProceduralAudioSynth.NOISE_TABLE_SIZE
const SR: float = float(ProceduralAudioSynth.SAMPLE_RATE)


## All bed ids in catalogue order (wind/birds, water, campfire).
static func get_bed_ids() -> Array[StringName]:
	return BED_IDS.duplicate()


## Copy of the catalogue entry for [param bed_id] (empty when unknown).
static func get_bed_spec(bed_id: StringName) -> Dictionary:
	if not AMBIENCE_SPECS.has(bed_id):
		return {}
	var spec: Dictionary = (AMBIENCE_SPECS[bed_id] as Dictionary).duplicate(true)
	spec["bed_id"] = bed_id
	return spec


## Drops cached synthesized ambience streams (tests only).
static func clear_stream_cache() -> void:
	_stream_cache.clear()


## Cached loop stream for [param bed_id] (null when unknown). Prefers the
## curated CC0 OGG field-recording loop and falls back to deterministic
## in-memory synthesis when the asset is unavailable or sampled asset loading
## is disabled. Loop flags are always enforced at runtime.
static func get_stream(bed_id: StringName) -> AudioStream:
	if not AMBIENCE_SPECS.has(bed_id):
		return null
	var spec: Dictionary = AMBIENCE_SPECS[bed_id] as Dictionary
	var seed_value: int = int(spec.get("seed", 0))
	var cache_key: String = "%s|%d" % [String(bed_id), seed_value]
	if not _stream_cache.has(cache_key):
		var asset_path: String = str(spec.get("asset_path", "")).strip_edges()
		if AudioCueCatalog.are_sampled_assets_enabled() and not asset_path.is_empty() and ResourceLoader.exists(asset_path):
			var loaded: AudioStream = load(asset_path) as AudioStream
			if loaded != null:
				if loaded is AudioStreamOggVorbis:
					(loaded as AudioStreamOggVorbis).loop = true
				elif loaded is AudioStreamWAV:
					var wav: AudioStreamWAV = loaded as AudioStreamWAV
					wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
					wav.loop_begin = 0
					wav.loop_end = wav.data.size() / ProceduralAudioSynth.BYTES_PER_SAMPLE
				_stream_cache[cache_key] = loaded
				return loaded
		_stream_cache[cache_key] = synthesize_bed(bed_id, seed_value)
	return _stream_cache[cache_key] as AudioStream


## Renders the raw pre-finalize float buffer for [param bed_id] (finite-sample
## verification and analysis; unknown ids return an empty buffer).
static func render_bed_buffer(bed_id: StringName, seed_value: int = -1) -> PackedFloat32Array:
	var buffer: PackedFloat32Array = PackedFloat32Array()
	if not AMBIENCE_SPECS.has(bed_id):
		return buffer
	var spec: Dictionary = AMBIENCE_SPECS[bed_id] as Dictionary
	if seed_value < 0:
		seed_value = int(spec.get("seed", 0))
	var frames: int = maxi(int(round(float(spec.get("length_seconds", 8.0)) * SR)), 1)
	buffer.resize(frames)
	match bed_id:
		BED_WIND:
			_render_wind(buffer, seed_value)
		BED_WATER:
			_render_water(buffer, seed_value)
		BED_FIRE:
			_render_fire(buffer, seed_value)
	return buffer


## Synthesizes [param bed_id] from scratch (deterministic per seed). Unknown
## ids return null.
static func synthesize_bed(bed_id: StringName, seed_value: int = -1) -> AudioStreamWAV:
	if not AMBIENCE_SPECS.has(bed_id):
		return null
	var buffer: PackedFloat32Array = render_bed_buffer(bed_id, seed_value)
	return ProceduralAudioSynth.finalize_stream(buffer, true, ProceduralAudioSynth.PEAK_LIMIT)


## Objective measurements for a bed's synthesized fallback stream (sampled
## OGG assets are validated separately by their source files).
static func measure_bed(bed_id: StringName) -> Dictionary:
	if not AMBIENCE_SPECS.has(bed_id):
		return ProceduralAudioSynth.measure_stream(null)
	var stream: Variant = get_stream(bed_id)
	if stream is AudioStreamWAV:
		return ProceduralAudioSynth.measure_stream(stream as AudioStreamWAV)
	var seed_value: int = int((AMBIENCE_SPECS[bed_id] as Dictionary).get("seed", 0))
	return ProceduralAudioSynth.measure_stream(synthesize_bed(bed_id, seed_value))


## Crossfades the first [param fade_frames] of a loop with the continuation
## rendered just past the loop end, so the last sample flows exactly into the
## wrapped first sample (noise beds otherwise have an arbitrary phase jump).
static func _fold_seam(buffer: PackedFloat32Array, extended: PackedFloat32Array, fade_frames: int) -> void:
	var frames: int = buffer.size()
	var fade: int = mini(maxi(fade_frames, 0), frames)
	for index: int in range(fade):
		var weight: float = float(index) / float(maxi(fade, 1))
		buffer[index] = extended[index] * weight + extended[frames + index] * (1.0 - weight)
	for index: int in range(fade, frames):
		buffer[index] = extended[index]


## Wind + birdsong loop: filtered gusting noise bed with sparse chirps.
static func _render_wind(buffer: PackedFloat32Array, seed_value: int) -> void:
	var frames: int = buffer.size()
	var noise: PackedFloat32Array = ProceduralAudioSynth.get_noise_table(seed_value)
	var sine: PackedFloat32Array = ProceduralAudioSynth.get_sine_table()
	var alpha_low: float = 1.0 - exp(-TAU * 150.0 / SR)
	var alpha_high: float = 1.0 - exp(-TAU * 620.0 / SR)
	var low_a: float = 0.0
	var low_b: float = 0.0
	var pre_roll: int = 3000
	var fade_frames: int = maxi(int(round(0.05 * SR)), 1)
	var extended: PackedFloat32Array = PackedFloat32Array()
	extended.resize(frames + fade_frames)
	var noise_index: int = 0
	for step_index: int in range(pre_roll + frames + fade_frames):
		var index: int = step_index - pre_roll
		var phase_index: int = ((index % frames) + frames) % frames
		var lfo: int = int(float(phase_index) * float(TABLE_SIZE) / float(frames))
		var gust: float = 0.52 + 0.24 * sine[(lfo * 1) % TABLE_SIZE] + 0.15 * sine[(lfo * 3 + 211) % TABLE_SIZE] + 0.07 * sine[(lfo * 5 + 97) % TABLE_SIZE]
		var raw: float = noise[noise_index % NOISE_SIZE]
		noise_index += 1
		low_a += alpha_low * (raw - low_a)
		low_b += alpha_high * (low_a - low_b)
		if index >= 0 and index < extended.size():
			extended[index] = low_b * gust * 5.2
	_fold_seam(buffer, extended, fade_frames)
	# Sparse bird chirps (2-3 syllables each) spread around the loop.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 17
	for chirp_index: int in range(12):
		var start: float = (float(chirp_index) + rng.randf_range(0.12, 0.88)) * float(frames) / 12.0
		var base_frequency: float = rng.randf_range(2250.0, 3550.0)
		var syllables: int = 2 + (chirp_index % 2)
		var cursor: float = start
		for syllable: int in range(syllables):
			var duration: float = rng.randf_range(0.05, 0.085)
			var frequency: float = base_frequency * (1.0 + 0.06 * float(syllable))
			_mix_chirp(buffer, int(round(cursor)), frequency, duration, 0.34 * rng.randf_range(0.75, 1.0))
			cursor += duration + rng.randf_range(0.055, 0.095)


## One bird syllable: rising sine sweep with a light second harmonic and a
## zero-to-zero envelope so it never clicks; wraps around loop boundaries.
static func _mix_chirp(buffer: PackedFloat32Array, start_frame: int, frequency: float, duration: float, gain: float) -> void:
	var frames: int = buffer.size()
	if frames <= 0:
		return
	var sine: PackedFloat32Array = ProceduralAudioSynth.get_sine_table()
	var total: int = maxi(int(round(duration * SR)), 1)
	var phase: float = 0.0
	var cursor: int = ((start_frame % frames) + frames) % frames
	for step: int in range(total):
		var progress: float = float(step) / float(total)
		var step_frequency: float = frequency * (1.0 + 0.3 * progress - 0.1 * progress * progress)
		phase += step_frequency * float(TABLE_SIZE) / SR
		if phase >= float(TABLE_SIZE):
			phase -= float(TABLE_SIZE)
		var phase_index: int = int(phase)
		var sample: float = sine[phase_index] + 0.2 * sine[(phase_index * 2) % TABLE_SIZE]
		buffer[cursor] += sample * sin(PI * progress) * gain
		cursor += 1
		if cursor >= frames:
			cursor = 0


## Water/wave loop: low body noise shaped by slow periodic wave swells plus a
## brighter hiss band peaking with each swell.
static func _render_water(buffer: PackedFloat32Array, seed_value: int) -> void:
	var frames: int = buffer.size()
	var noise: PackedFloat32Array = ProceduralAudioSynth.get_noise_table(seed_value)
	var sine: PackedFloat32Array = ProceduralAudioSynth.get_sine_table()
	var alpha_body: float = 1.0 - exp(-TAU * 340.0 / SR)
	var alpha_hiss: float = 1.0 - exp(-TAU * 2400.0 / SR)
	var body_a: float = 0.0
	var body_b: float = 0.0
	var hiss_low: float = 0.0
	var pre_roll: int = 3000
	var fade_frames: int = maxi(int(round(0.05 * SR)), 1)
	var extended: PackedFloat32Array = PackedFloat32Array()
	extended.resize(frames + fade_frames)
	var noise_index: int = 0
	for step_index: int in range(pre_roll + frames + fade_frames):
		var index: int = step_index - pre_roll
		var phase_index: int = ((index % frames) + frames) % frames
		var lfo: int = int(float(phase_index) * float(TABLE_SIZE) / float(frames))
		var swell: float = 0.42 + 0.36 * sine[(lfo * 5) % TABLE_SIZE] + 0.12 * sine[(lfo * 11 + 300) % TABLE_SIZE]
		swell = clampf(swell, 0.06, 1.0)
		var raw: float = noise[noise_index % NOISE_SIZE]
		noise_index += 1
		body_a += alpha_body * (raw - body_a)
		body_b += alpha_body * (body_a - body_b)
		hiss_low += alpha_hiss * (raw - hiss_low)
		var hiss_band: float = raw - hiss_low
		if index >= 0 and index < extended.size():
			extended[index] = body_b * 2.6 * swell + hiss_band * 0.4 * swell * swell
	_fold_seam(buffer, extended, fade_frames)


## Campfire loop: low burn rumble, soft airy hiss and deterministic pops.
static func _render_fire(buffer: PackedFloat32Array, seed_value: int) -> void:
	var frames: int = buffer.size()
	var noise: PackedFloat32Array = ProceduralAudioSynth.get_noise_table(seed_value)
	var alpha_rumble: float = 1.0 - exp(-TAU * 95.0 / SR)
	var alpha_air: float = 1.0 - exp(-TAU * 1300.0 / SR)
	var rumble_a: float = 0.0
	var rumble_b: float = 0.0
	var air_low: float = 0.0
	var pre_roll: int = 3000
	var fade_frames: int = maxi(int(round(0.05 * SR)), 1)
	var extended: PackedFloat32Array = PackedFloat32Array()
	extended.resize(frames + fade_frames)
	var noise_index: int = 0
	for step_index: int in range(pre_roll + frames + fade_frames):
		var index: int = step_index - pre_roll
		var raw: float = noise[noise_index % NOISE_SIZE]
		noise_index += 1
		rumble_a += alpha_rumble * (raw - rumble_a)
		rumble_b += alpha_rumble * (rumble_a - rumble_b)
		air_low += alpha_air * (raw - air_low)
		if index >= 0 and index < extended.size():
			extended[index] = rumble_b * 5.0 + (raw - air_low) * 0.16
	_fold_seam(buffer, extended, fade_frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 29
	for pop_index: int in range(30):
		var pop_at: float = rng.randf_range(0.0, float(frames))
		var pop_pitch: float = rng.randf_range(620.0, 1450.0)
		var pop_duration: float = rng.randf_range(0.018, 0.05)
		var pop_gain: float = rng.randf_range(0.3, 0.85)
		ProceduralAudioSynth.mix_drum(
			buffer, int(round(pop_at)), pop_pitch, pop_pitch * 0.45, pop_duration, pop_gain,
			rng.randf_range(32.0, 55.0), rng.randf_range(0.75, 0.92), pop_index, true
		)
