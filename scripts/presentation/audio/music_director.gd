class_name MusicDirector
extends Node
## Deterministic music director for Wars of Zurna.
##
## Owns every music player (menu theme, synchronized calm + combat match
## layers, and one-shot stings) and drives them through a small state machine:
## SILENT -> MENU (menu theme loop) or MATCH (calm loop + combat layer that
## crossfades in on combat events and out after a quiet period). Victory and
## defeat stings duck out the match beds, play once and leave the director in
## RESULT; age-up and research jingles briefly duck the beds and never loop.
##
## Playback prefers the curated CC0 OGG assets in `assets/audio/music/` and
## falls back to deterministic in-memory synthesis from [ProceduralAudioSynth]
## recipes when an asset is missing or asset loading is disabled. No audio
## hardware is needed. Every player is routed to the `Music` bus so persisted
## Music/Master sliders and mutes (see [AudioSettingsApplier]) apply live.
## Presentation only: nothing here is read by gameplay rules.

signal mode_changed(mode: int)
signal sting_started(sting_id: StringName)

enum Mode { SILENT, MENU, MATCH, RESULT }

const BUS_MUSIC: StringName = &"Music"
const TRACK_MENU: StringName = &"music.menu_theme"
const TRACK_CALM: StringName = &"music.match_calm"
const TRACK_COMBAT: StringName = &"music.match_combat"
const TRACK_VICTORY: StringName = &"sting.victory"
const TRACK_DEFEAT: StringName = &"sting.defeat"
const TRACK_AGE_UP: StringName = &"sting.age_up"
const TRACK_RESEARCH: StringName = &"sting.research_complete"

const LOOP_TRACKS: Array[StringName] = [TRACK_MENU, TRACK_CALM, TRACK_COMBAT]
const ONE_SHOT_TRACKS: Array[StringName] = [TRACK_VICTORY, TRACK_DEFEAT, TRACK_AGE_UP, TRACK_RESEARCH]
const STING_TRACKS: Array[StringName] = [TRACK_VICTORY, TRACK_DEFEAT, TRACK_AGE_UP, TRACK_RESEARCH]

## Base linear gains per player (before crossfade/duck), keeping music beds
## under SFX while stings stay clearly audible.
const LAYER_GAIN: Dictionary = {
	"menu": 0.62, "calm": 0.55, "combat": 0.62, "sting": 0.82,
}
## Combat layer crossfade: quick swell in, slower release after quiet period.
const COMBAT_FADE_IN_SECONDS: float = 1.6
const COMBAT_FADE_OUT_SECONDS: float = 4.5
const COMBAT_HOLD_SECONDS: float = 6.0
## Fanfare/jingle ducking of the match beds.
const STING_DUCK_GAIN: float = 0.35
const STING_DUCK_FADE_SECONDS: float = 0.35
## Pause duck applied while the owning service stops advancing.
const PAUSE_DUCK_GAIN: float = 0.4
const PAUSE_DUCK_FADE_SECONDS: float = 0.6
const RESULT_BED_FADE_SECONDS: float = 0.9
const STING_PREWARM_ORDER: Array[StringName] = [TRACK_AGE_UP, TRACK_RESEARCH, TRACK_VICTORY, TRACK_DEFEAT]

## Wall-clock budget for incremental background sting-stream warming per advance.
const PREWARM_FRAME_BUDGET_USEC: int = 2500

static var _stream_cache: Dictionary = {}

var _auto_process: bool = false
var _prewarm_queue: Array[StringName] = []
var _mode: int = Mode.SILENT
var _players: Dictionary = {}
var _menu_player: AudioStreamPlayer = null
var _calm_player: AudioStreamPlayer = null
var _combat_player: AudioStreamPlayer = null
var _sting_player: AudioStreamPlayer = null
var _sting_id: StringName = &""
var _sting_remaining: float = 0.0
var _combat_mix: float = 0.0
var _combat_target: float = 0.0
var _combat_hold: float = 0.0
var _bed_gain: float = 1.0
var _duck_gain: float = 1.0
var _paused: bool = false
var _clock: float = 0.0


func _init() -> void:
	set_process(false)


func _ready() -> void:
	_ensure_bus()
	_ensure_players()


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


## Current director mode ([enum Mode]).
func get_mode() -> int:
	return _mode


## Decoded mode name for diagnostics/tests: "silent", "menu", "match", "result".
func get_mode_name() -> String:
	match _mode:
		Mode.MENU:
			return "menu"
		Mode.MATCH:
			return "match"
		Mode.RESULT:
			return "result"
		_:
			return "silent"


## Starts the looping main-menu theme (Music bus). No-op when already in MENU.
func start_menu_music() -> void:
	_ensure_bus()
	_ensure_players()
	_stop_sting()
	_combat_mix = 0.0
	_combat_target = 0.0
	_combat_hold = 0.0
	_stop_layer(_calm_player)
	_stop_layer(_combat_player)
	_apply_player_track(_menu_player, TRACK_MENU)
	_start_player(_menu_player)
	_bed_gain = 1.0
	_set_mode(Mode.MENU)
	_apply_volumes()
	_enqueue_sting_prewarm()
	# Warm the upcoming match beds while the menu idles so entering a match
	# does not pay their OGG load cost on the handoff frame.
	_enqueue_track_prewarm(TRACK_CALM)
	_enqueue_track_prewarm(TRACK_COMBAT)


## Starts the synchronized calm + combat match layers (Music bus). The calm
## loop is always audible; the combat layer starts silent and crossfades in
## via [method register_combat_event].
func start_match_music() -> void:
	_ensure_bus()
	_ensure_players()
	_stop_sting()
	_stop_layer(_menu_player)
	_combat_mix = 0.0
	_combat_target = 0.0
	_combat_hold = 0.0
	_apply_player_track(_calm_player, TRACK_CALM)
	_apply_player_track(_combat_player, TRACK_COMBAT)
	_start_player(_calm_player)
	_start_player(_combat_player)
	_bed_gain = 1.0
	_set_mode(Mode.MATCH)
	_apply_volumes()
	_enqueue_sting_prewarm()


## Records a combat cue/event: pushes the hold timer back and raises the
## combat crossfade target to [param intensity] (clamped 0..1, 1 = full).
func register_combat_event(intensity: float = 1.0) -> void:
	if _mode != Mode.MATCH:
		return
	_combat_target = maxf(_combat_target, clampf(intensity, 0.0, 1.0))
	_combat_hold = maxf(_combat_hold, COMBAT_HOLD_SECONDS)


## Plays a one-shot sting ([constant STING_TRACKS]). Victory/defeat fade the
## match beds out and switch to RESULT; age-up/research only duck the beds.
## Returns false for unknown or non-sting track ids.
func play_sting(sting_id: StringName) -> bool:
	if not STING_TRACKS.has(sting_id):
		return false
	_ensure_bus()
	_ensure_players()
	var is_result: bool = sting_id == TRACK_VICTORY or sting_id == TRACK_DEFEAT
	_apply_player_track(_sting_player, sting_id)
	_sting_id = sting_id
	_sting_remaining = float((get_track_spec(sting_id) as Dictionary).get("length_seconds", 0.0))
	_restart_player(_sting_player)
	if is_result:
		_stop_layer(_menu_player)
		_stop_layer(_calm_player)
		_stop_layer(_combat_player)
		if _mode != Mode.RESULT:
			_set_mode(Mode.RESULT)
	else:
		_duck_gain = minf(_duck_gain, STING_DUCK_GAIN)
	_apply_volumes()
	sting_started.emit(sting_id)
	return true


## Stops every music player immediately and returns to SILENT.
func stop_all() -> void:
	for player: AudioStreamPlayer in _all_players():
		if player != null and is_instance_valid(player):
			player.stop()
			player.stream = null
	_sting_id = &""
	_sting_remaining = 0.0
	_combat_mix = 0.0
	_combat_target = 0.0
	_combat_hold = 0.0
	_bed_gain = 1.0
	_duck_gain = 1.0
	_prewarm_queue.clear()
	_set_mode(Mode.SILENT)
	_apply_volumes()


## Alias used by owners that detach the audio layer on scene exit.
func detach() -> void:
	stop_all()


## Pauses/unpauses music progression. While paused, match beds are ducked
## immediately (the owner stops calling [method advance]); unpausing ramps the
## duck back out over the next advances.
func set_paused(paused: bool) -> void:
	if _paused == paused:
		return
	_paused = paused
	if paused:
		_duck_gain = minf(_duck_gain, PAUSE_DUCK_GAIN)
	else:
		_duck_gain = maxf(_duck_gain, PAUSE_DUCK_GAIN)
	_apply_volumes()


func is_paused() -> bool:
	return _paused


## Advances crossfades, sting timers and ducking by [param delta] seconds.
func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	_clock += delta
	_warm_streams_step()
	if _sting_remaining > 0.0:
		_sting_remaining = maxf(_sting_remaining - delta, 0.0)
		if _sting_remaining <= 0.0 and _sting_player != null and is_instance_valid(_sting_player):
			_sting_player.stop()
			_sting_id = &""
	if _mode == Mode.MATCH:
		if _combat_hold > 0.0:
			_combat_hold = maxf(_combat_hold - delta, 0.0)
			if _combat_hold <= 0.0:
				_combat_target = 0.0
		var combat_step: float = delta / (COMBAT_FADE_IN_SECONDS if _combat_target > _combat_mix else COMBAT_FADE_OUT_SECONDS)
		_combat_mix = move_toward(_combat_mix, _combat_target, combat_step)
	var duck_target: float = 1.0
	var duck_seconds: float = PAUSE_DUCK_FADE_SECONDS
	if _paused:
		duck_target = PAUSE_DUCK_GAIN
	elif _is_fanfare_playing():
		duck_target = STING_DUCK_GAIN
		duck_seconds = STING_DUCK_FADE_SECONDS
	_duck_gain = move_toward(_duck_gain, duck_target, delta / duck_seconds)
	_apply_volumes()


## Current combat layer mix (0 = calm only, 1 = full combat intensity).
func get_combat_mix() -> float:
	return _combat_mix


## Current bed gain after ducking (1 = un-ducked, 0.35 = jingle duck, 0.4 = pause).
func get_bed_gain() -> float:
	return _bed_gain


## Effective linear gain applied to the calm layer player (true crossfade out
## as the independent sampled combat track fades in).
func get_calm_gain() -> float:
	if _mode != Mode.MATCH:
		return 0.0
	return float(LAYER_GAIN["calm"]) * (1.0 - _combat_mix) * _bed_gain


## Effective linear gain applied to the combat layer player.
func get_combat_gain() -> float:
	if _mode != Mode.MATCH:
		return 0.0
	return float(LAYER_GAIN["combat"]) * _combat_mix * _bed_gain


## Effective linear gain applied to the menu theme player.
func get_menu_gain() -> float:
	if _mode != Mode.MENU:
		return 0.0
	return float(LAYER_GAIN["menu"]) * _bed_gain


## Effective linear gain applied to the one-shot sting player.
func get_sting_gain() -> float:
	return float(LAYER_GAIN["sting"]) if _sting_id != &"" else 0.0


## Track id of the sting currently playing, or &"".
func get_active_sting() -> StringName:
	return _sting_id


## True when the director is producing music (MENU, MATCH, or RESULT sting).
func is_music_active() -> bool:
	return _mode == Mode.MENU or _mode == Mode.MATCH or _sting_id != &""


## Number of child [AudioStreamPlayer] nodes owned by the director.
func get_player_count() -> int:
	return _all_players().size()


## Player for a layer name ("menu", "calm", "combat", "sting") or null.
func get_layer_player(layer: StringName) -> AudioStreamPlayer:
	match layer:
		&"menu":
			return _menu_player
		&"calm":
			return _calm_player
		&"combat":
			return _combat_player
		&"sting":
			return _sting_player
		_:
			return null


## Bus name every music player is routed to.
func get_bus_name() -> StringName:
	return BUS_MUSIC


func get_clock() -> float:
	return _clock


# --- Internal runtime helpers ---


func _set_mode(mode: int) -> void:
	if _mode == mode:
		return
	_mode = mode
	if mode != Mode.MATCH:
		# Menu/result/silent states own no match layers: clear combat intensity.
		_combat_mix = 0.0
		_combat_target = 0.0
		_combat_hold = 0.0
	mode_changed.emit(mode)


func _is_fanfare_playing() -> bool:
	return _sting_id != &"" and _sting_id != TRACK_VICTORY and _sting_id != TRACK_DEFEAT


func _all_players() -> Array[AudioStreamPlayer]:
	return [_menu_player, _calm_player, _combat_player, _sting_player] as Array[AudioStreamPlayer]


func _ensure_bus() -> void:
	AudioSettingsApplier.ensure_buses()


func _ensure_players() -> void:
	if _players.size() == 4 and is_instance_valid(_menu_player) and is_instance_valid(_calm_player) and is_instance_valid(_combat_player) and is_instance_valid(_sting_player):
		return
	_menu_player = _create_player("MenuPlayer")
	_calm_player = _create_player("CalmLoopPlayer")
	_combat_player = _create_player("CombatLoopPlayer")
	_sting_player = _create_player("StingPlayer")
	_players = {"menu": _menu_player, "calm": _calm_player, "combat": _combat_player, "sting": _sting_player}


func _create_player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = BUS_MUSIC
	player.volume_db = ProceduralAudioSynth.SILENCE_DB
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	return player


func _start_player(player: AudioStreamPlayer) -> void:
	if not _audio_playback_enabled():
		return
	if player != null and is_instance_valid(player) and not player.playing and player.is_inside_tree():
		player.play(0.0)


func _restart_player(player: AudioStreamPlayer) -> void:
	if not _audio_playback_enabled():
		return
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	player.stop()
	player.play(0.0)


## Headless runs have no audio device; skipping playback avoids dummy-driver
## playback objects surviving abrupt tree teardown as leaked resources.
static func _audio_playback_enabled() -> bool:
	return DisplayServer.get_name() != "headless"


func _apply_player_track(player: AudioStreamPlayer, track_id: StringName) -> void:
	if player == null:
		return
	var stream: AudioStream = get_stream(track_id)
	if player.stream != stream:
		player.stream = stream


func _stop_layer(player: AudioStreamPlayer) -> void:
	if player != null and is_instance_valid(player):
		player.stop()


func _stop_sting() -> void:
	if _sting_player != null and is_instance_valid(_sting_player):
		_sting_player.stop()
	_sting_id = &""
	_sting_remaining = 0.0


func _apply_volumes() -> void:
	_duck_gain = clampf(_duck_gain, 0.0, 1.0)
	# Beds are ducked only while paused or under a fanfare/jingle; result
	# stings release the duck so the victory/defeat tail plays at full gain.
	if _mode == Mode.MATCH:
		_bed_gain = _duck_gain
	elif _mode == Mode.MENU:
		_bed_gain = _duck_gain if (_paused or _is_fanfare_playing()) else 1.0
	else:
		_bed_gain = 1.0
	_assign_volume(_menu_player, get_menu_gain())
	_assign_volume(_calm_player, get_calm_gain())
	_assign_volume(_combat_player, get_combat_gain())
	_assign_volume(_sting_player, get_sting_gain())


func _assign_volume(player: AudioStreamPlayer, gain: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	# Calm and combat players keep running while silent so the two loops never
	# drift apart; audibility is controlled purely through volume_db.
	player.volume_db = ProceduralAudioSynth.gain_to_db(gain)


# --- Static track catalogue + synthesis ---------------------------------------

## Authored track catalogue. `length_seconds` always equals bars * beats *
## 60 / tempo for loops and the explicit duration for one-shot stings.
const TRACK_SPECS: Dictionary = {
	TRACK_MENU: {
		"display_name": "Market Day", "kind": &"music", "loop": true,
		"tempo_bpm": 45.0, "bars": 12, "beats_per_bar": 4, "length_seconds": 64.0,
		"key": "D major", "seed": 1101,
		"asset_path": "res://assets/audio/music/menu_theme.ogg",
		"instrumentation": ["medieval folk ensemble", "lute", "fiddle", "hand drums"],
		"description": "Warm medieval market-day loop (CC0 sample: \"Medieval: Market Day\" by Bobjt).",
	},
	TRACK_CALM: {
		"display_name": "Exploration", "kind": &"music", "loop": true,
		"tempo_bpm": 48.0, "bars": 8, "beats_per_bar": 4, "length_seconds": 40.0,
		"key": "G major", "seed": 2202,
		"asset_path": "res://assets/audio/music/match_calm.ogg",
		"instrumentation": ["medieval strings", "flute", "lute", "soft percussion"],
		"description": "Calm medieval exploration loop (CC0 sample: \"Medieval: Exploration\" by -Ryu-).",
	},
	TRACK_COMBAT: {
		"display_name": "Battle", "kind": &"music", "loop": true,
		"tempo_bpm": 48.0, "bars": 8, "beats_per_bar": 4, "length_seconds": 40.0,
		"key": "G major", "seed": 3303,
		"asset_path": "res://assets/audio/music/match_combat.ogg",
		"instrumentation": ["war drums", "brass", "strings ostinato", "choir"],
		"description": "Medieval battle loop crossfaded in over the calm layer (CC0 sample: \"Medieval: Battle\" by SuperGamersGames).",
	},
	TRACK_VICTORY: {
		"display_name": "Victory", "kind": &"sting", "loop": false,
		"tempo_bpm": 120.0, "bars": 0, "beats_per_bar": 4, "length_seconds": 4.2,
		"key": "D major", "seed": 4404,
		"asset_path": "res://assets/audio/music/victory_sting.ogg",
		"instrumentation": ["orchestral brass", "strings", "timpani"],
		"description": "One-shot victory sting from the CC0 \"Medieval: Victory\" theme by RandomMind.",
	},
	TRACK_DEFEAT: {
		"display_name": "Defeat", "kind": &"sting", "loop": false,
		"tempo_bpm": 72.0, "bars": 0, "beats_per_bar": 4, "length_seconds": 4.6,
		"key": "D minor", "seed": 5505,
		"asset_path": "res://assets/audio/music/defeat_sting.ogg",
		"instrumentation": ["low strings", "horn", "drums"],
		"description": "One-shot defeat sting from the CC0 \"Medieval: Defeat Theme\" by RandomMind.",
	},
	TRACK_AGE_UP: {
		"display_name": "New Age Fanfare", "kind": &"sting", "loop": false,
		"tempo_bpm": 120.0, "bars": 0, "beats_per_bar": 4, "length_seconds": 3.4,
		"key": "D major", "seed": 6606,
		"asset_path": "res://assets/audio/music/age_up_sting.ogg",
		"instrumentation": ["medieval rejoicing ensemble", "strings", "brass"],
		"description": "One-shot age-up fanfare excerpt from the CC0 \"Medieval: Rejoicing\" loop by Bobjt.",
	},
	TRACK_RESEARCH: {
		"display_name": "Research Complete", "kind": &"sting", "loop": false,
		"tempo_bpm": 150.0, "bars": 0, "beats_per_bar": 4, "length_seconds": 1.324,
		"key": "G major", "seed": 7707,
		"asset_path": "res://assets/audio/music/research_sting.ogg",
		"instrumentation": ["plucked strings jingle"],
		"description": "Short one-shot research-complete jingle (CC0 sample: Kenney Music Jingles Pizzicato).",
	},
}


## All track ids in catalogue order (menu, calm, combat, victory, defeat,
## age-up fanfare, research jingle).
static func get_track_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key: Variant in TRACK_SPECS.keys():
		ids.append(StringName(key))
	return ids


## Copy of the catalogue entry for [param track_id] (empty when unknown).
static func get_track_spec(track_id: StringName) -> Dictionary:
	if not TRACK_SPECS.has(track_id):
		return {}
	var spec: Dictionary = (TRACK_SPECS[track_id] as Dictionary).duplicate(true)
	spec["track_id"] = track_id
	return spec


## True when [param track_id] is a looping music track (menu/calm/combat).
static func is_loop_track(track_id: StringName) -> bool:
	return LOOP_TRACKS.has(track_id)


## True when [param track_id] is a one-shot sting.
static func is_sting_track(track_id: StringName) -> bool:
	return STING_TRACKS.has(track_id)


## Drops cached synthesized music streams (tests / audio device reload).
static func clear_stream_cache() -> void:
	_stream_cache.clear()


## True when [param track_id] already has a cached playback stream.
static func is_stream_cached(track_id: StringName) -> bool:
	if not TRACK_SPECS.has(track_id):
		return false
	var spec: Dictionary = TRACK_SPECS[track_id] as Dictionary
	return _stream_cache.has(_cache_key(track_id, int(spec.get("seed", 0))))


## Eagerly loads/synthesizes [param track_ids] (default: every track) into the
## process-wide stream cache, using the same sampled/fallback rules as
## [method get_stream]. Returns the number of tracks newly warmed.
static func prewarm_streams(track_ids: Array[StringName] = []) -> int:
	var ids: Array[StringName] = track_ids if not track_ids.is_empty() else get_track_ids()
	var warmed: int = 0
	for track_id: StringName in ids:
		if not TRACK_SPECS.has(track_id):
			continue
		var spec: Dictionary = TRACK_SPECS[track_id] as Dictionary
		var seed_value: int = int(spec.get("seed", 0))
		var cache_key: String = _cache_key(track_id, seed_value)
		if _stream_cache.has(cache_key):
			continue
		_stream_cache[cache_key] = _build_stream(track_id, spec, seed_value)
		warmed += 1
	return warmed


## Cached playback stream for [param track_id] (null when unknown). Prefers
## the curated CC0 OGG asset listed in the track spec and falls back to
## deterministic in-memory synthesis when the asset is unavailable or sampled
## asset loading is disabled. Loop flags are always enforced at runtime.
static func get_stream(track_id: StringName) -> AudioStream:
	if not TRACK_SPECS.has(track_id):
		return null
	var spec: Dictionary = TRACK_SPECS[track_id] as Dictionary
	var seed_value: int = int(spec.get("seed", 0))
	var cache_key: String = _cache_key(track_id, seed_value)
	if not _stream_cache.has(cache_key):
		_stream_cache[cache_key] = _build_stream(track_id, spec, seed_value)
	return _stream_cache[cache_key] as AudioStream


static func _cache_key(track_id: StringName, seed_value: int) -> String:
	return "%s|%d" % [String(track_id), seed_value]


static func _build_stream(track_id: StringName, spec: Dictionary, seed_value: int) -> AudioStream:
	var asset_path: String = str(spec.get("asset_path", "")).strip_edges()
	if AudioCueCatalog.are_sampled_assets_enabled() and not asset_path.is_empty() and ResourceLoader.exists(asset_path):
		var loaded: AudioStream = load(asset_path) as AudioStream
		if loaded != null:
			var looped: bool = bool(spec.get("loop", false))
			if loaded is AudioStreamOggVorbis:
				(loaded as AudioStreamOggVorbis).loop = looped
			elif loaded is AudioStreamWAV:
				var wav: AudioStreamWAV = loaded as AudioStreamWAV
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if looped else AudioStreamWAV.LOOP_DISABLED
				wav.loop_begin = 0
				wav.loop_end = (wav.data.size() / ProceduralAudioSynth.BYTES_PER_SAMPLE) if looped else 0
			return loaded
	return synthesize_track(track_id, seed_value)


func _enqueue_sting_prewarm() -> void:
	for track_id: StringName in STING_PREWARM_ORDER:
		_enqueue_track_prewarm(track_id)


func _enqueue_track_prewarm(track_id: StringName) -> void:
	if not is_stream_cached(track_id) and not _prewarm_queue.has(track_id):
		_prewarm_queue.append(track_id)


func _warm_streams_step() -> void:
	if _prewarm_queue.is_empty():
		return
	var start_usec: int = Time.get_ticks_usec()
	while not _prewarm_queue.is_empty() and Time.get_ticks_usec() - start_usec < PREWARM_FRAME_BUDGET_USEC:
		var track_id: StringName = _prewarm_queue.pop_front()
		if is_stream_cached(track_id) or not TRACK_SPECS.has(track_id):
			continue
		var spec: Dictionary = TRACK_SPECS[track_id] as Dictionary
		var seed_value: int = int(spec.get("seed", 0))
		_stream_cache[_cache_key(track_id, seed_value)] = _build_stream(track_id, spec, seed_value)


## Renders the raw pre-finalize float buffer for [param track_id] (finite-sample
## verification and analysis; unknown ids return an empty buffer).
static func render_track_buffer(track_id: StringName, seed_value: int = -1) -> PackedFloat32Array:
	var buffer: PackedFloat32Array = PackedFloat32Array()
	if not TRACK_SPECS.has(track_id):
		return buffer
	var spec: Dictionary = TRACK_SPECS[track_id] as Dictionary
	if seed_value < 0:
		seed_value = int(spec.get("seed", 0))
	var frames: int = maxi(int(round(float(spec.get("length_seconds", 1.0)) * float(ProceduralAudioSynth.SAMPLE_RATE))), 1)
	buffer.resize(frames)
	MusicTrackRenderer.render(buffer, track_id, spec, seed_value)
	return buffer


## Synthesizes [param track_id] from scratch. Deterministic: identical
## (track_id, seed_value) pairs always produce identical PCM bytes. Unknown
## ids return null.
static func synthesize_track(track_id: StringName, seed_value: int = -1) -> AudioStreamWAV:
	if not TRACK_SPECS.has(track_id):
		return null
	var spec: Dictionary = TRACK_SPECS[track_id] as Dictionary
	var looped: bool = bool(spec.get("loop", false))
	var buffer: PackedFloat32Array = render_track_buffer(track_id, seed_value)
	var fade_out: float = 0.18
	if track_id == TRACK_DEFEAT:
		fade_out = 0.35
	elif track_id == TRACK_VICTORY or track_id == TRACK_AGE_UP:
		fade_out = 0.3
	return ProceduralAudioSynth.finalize_stream(buffer, looped, ProceduralAudioSynth.PEAK_LIMIT, 0.004, fade_out)


## Objective measurements for a track's synthesized fallback stream (peak,
## RMS, bands, seam step, endpoint samples, clipping). Sampled assets are
## validated separately by their OGG source file.
static func measure_track(track_id: StringName) -> Dictionary:
	if not TRACK_SPECS.has(track_id):
		return ProceduralAudioSynth.measure_stream(null)
	var stream: Variant = get_stream(track_id)
	if stream is AudioStreamWAV:
		return ProceduralAudioSynth.measure_stream(stream as AudioStreamWAV)
	var seed_value: int = int((TRACK_SPECS[track_id] as Dictionary).get("seed", 0))
	return ProceduralAudioSynth.measure_stream(synthesize_track(track_id, seed_value))
