class_name AudioCueService
extends Node
## Maps EventBus topics to deterministic procedural audio cues and plays them
## through a small pooled set of [AudioStreamPlayer] voices.
##
## No external audio assets are used: every cue is synthesized into an
## [AudioStreamWAV] from fixed parameters, so output is identical on every run
## and every platform. The service is safe in headless/dedicated runs and can
## be silenced with [method set_enabled]. Each played cue re-publishes
## `audio_cue` (`{cue_id, position, topic}`) so HUD/visual feedback can react.

const TOPIC_AUDIO_CUE: StringName = &"audio_cue"
const POOL_SIZE: int = 6
const DEFAULT_HISTORY_CAPACITY: int = 64
const SAMPLE_RATE: int = 22050
const BYTES_PER_SAMPLE: int = 2
const MIN_FREQUENCY: float = 40.0
const MAX_FREQUENCY: float = 4000.0
const MAX_DURATION: float = 1.0

const CUE_COMBAT_HIT: StringName = &"cue.combat_hit"
const CUE_UNIT_DIED: StringName = &"cue.unit_died"
const CUE_UNIT_TRAINED: StringName = &"cue.unit_trained"
const CUE_BUILDING_COMPLETED: StringName = &"cue.building_completed"
const CUE_ABILITY_CAST: StringName = &"cue.ability_cast"
const CUE_ABILITY_EFFECT: StringName = &"cue.ability_effect"
const CUE_MORALE_CHANGED: StringName = &"cue.morale_changed"
const CUE_UNIT_ROUTED: StringName = &"cue.unit_routed"
const CUE_FORMATION_CHANGED: StringName = &"cue.formation_changed"
const CUE_HERO_XP: StringName = &"cue.hero_xp_gained"
const CUE_HERO_LEVEL_UP: StringName = &"cue.hero_leveled_up"
const CUE_RELIC_ACQUIRED: StringName = &"cue.relic_acquired"
const CUE_WEATHER_CHANGED: StringName = &"cue.weather_changed"
const CUE_SEASON_CHANGED: StringName = &"cue.season_changed"
const CUE_TERRAIN_EFFECT: StringName = &"cue.terrain_effect"
const CUE_TRADE_ROUTE: StringName = &"cue.trade_route"
const CUE_DIPLOMACY_CHANGED: StringName = &"cue.diplomacy_changed"
const CUE_MAP_EVENT_STARTED: StringName = &"cue.map_event_started"
const CUE_MAP_EVENT_ENDED: StringName = &"cue.map_event_ended"
const CUE_THREAT_UPDATED: StringName = &"cue.threat_updated"
const CUE_TECH_TREE_REFRESHED: StringName = &"cue.tech_tree_refreshed"
const CUE_COUNTER_HINT: StringName = &"cue.counter_hint"
const CUE_COMBAT_LOG: StringName = &"cue.combat_log"

## EventBus topic -> deterministic cue id.
const TOPIC_TO_CUE: Dictionary = {
	&"combat_hit": CUE_COMBAT_HIT,
	&"unit_died": CUE_UNIT_DIED,
	&"unit_trained": CUE_UNIT_TRAINED,
	&"building_completed": CUE_BUILDING_COMPLETED,
	&"ability_cast": CUE_ABILITY_CAST,
	&"ability_effect": CUE_ABILITY_EFFECT,
	&"morale_changed": CUE_MORALE_CHANGED,
	&"unit_routed": CUE_UNIT_ROUTED,
	&"formation_changed": CUE_FORMATION_CHANGED,
	&"hero_xp_gained": CUE_HERO_XP,
	&"hero_leveled_up": CUE_HERO_LEVEL_UP,
	&"relic_acquired": CUE_RELIC_ACQUIRED,
	&"weather_changed": CUE_WEATHER_CHANGED,
	&"season_changed": CUE_SEASON_CHANGED,
	&"terrain_effect_applied": CUE_TERRAIN_EFFECT,
	&"trade_route_updated": CUE_TRADE_ROUTE,
	&"diplomacy_changed": CUE_DIPLOMACY_CHANGED,
	&"map_event_started": CUE_MAP_EVENT_STARTED,
	&"map_event_ended": CUE_MAP_EVENT_ENDED,
	&"threat_updated": CUE_THREAT_UPDATED,
	&"tech_tree_refreshed": CUE_TECH_TREE_REFRESHED,
	&"counter_hint": CUE_COUNTER_HINT,
	&"combat_log": CUE_COMBAT_LOG,
}
const SUBSCRIBED_TOPICS: Array[StringName] = [
	&"combat_hit", &"unit_died", &"unit_trained", &"building_completed", &"ability_cast",
	&"ability_effect", &"morale_changed", &"unit_routed", &"formation_changed",
	&"hero_xp_gained", &"hero_leveled_up", &"relic_acquired", &"weather_changed",
	&"season_changed", &"terrain_effect_applied", &"trade_route_updated",
	&"diplomacy_changed", &"map_event_started", &"map_event_ended", &"threat_updated",
	&"tech_tree_refreshed", &"counter_hint", &"combat_log",
]

static var _cue_table: Dictionary = {}
static var _stream_cache: Dictionary = {}

var _enabled: bool = true
var _attached: bool = false
var _subscriptions: Array[Dictionary] = []
var _voices: Array[AudioStreamPlayer] = []
var _voice_remaining: Array[float] = []
var _next_voice: int = 0
var _played_counts: Dictionary = {}
var _history: Array[Dictionary] = []
var _history_capacity: int = DEFAULT_HISTORY_CAPACITY
var _clock: float = 0.0
var _volume_offset_db: float = 0.0
var _total_played: int = 0
var _auto_process: bool = false


func _init() -> void:
	attach()
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _attached:
		detach()


func _process(delta: float) -> void:
	if _auto_process:
		advance(delta)


## Re-subscribes to the EventBus topics (idempotent).
func attach() -> void:
	if _attached:
		return
	for topic: StringName in SUBSCRIBED_TOPICS:
		var callback: Callable = Callable(self, "_on_topic_event").bind(topic)
		if EventBus.subscribe(topic, callback):
			_subscriptions.append({"topic": topic, "callback": callback})
	_attached = true


## Unsubscribes from every topic and releases voices.
func detach() -> void:
	for entry: Dictionary in _subscriptions:
		EventBus.unsubscribe(entry["topic"] as StringName, entry["callback"] as Callable)
	_subscriptions.clear()
	_attached = false


func is_attached() -> bool:
	return _attached


## Silences or re-enables the service. Disabled services ignore events and
## [method play_cue], publish nothing, and stop active voices.
func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not enabled:
		stop_all()


func is_enabled() -> bool:
	return _enabled


func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)


func is_auto_processing() -> bool:
	return _auto_process


## Adds a global volume offset in dB applied to every voice.
func set_volume_offset_db(offset_db: float) -> void:
	_volume_offset_db = clampf(offset_db, -80.0, 12.0)


func get_volume_offset_db() -> float:
	return _volume_offset_db


## Advances the service clock and releases voices whose cue has finished.
func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	_clock += delta
	for index: int in range(_voice_remaining.size()):
		if _voice_remaining[index] <= 0.0:
			continue
		_voice_remaining[index] = maxf(_voice_remaining[index] - delta, 0.0)
		if _voice_remaining[index] <= 0.0 and index < _voices.size() and is_instance_valid(_voices[index]):
			_voices[index].stop()


## Stops every voice immediately.
func stop_all() -> void:
	for index: int in range(_voices.size()):
		if is_instance_valid(_voices[index]):
			_voices[index].stop()
	for index: int in range(_voice_remaining.size()):
		_voice_remaining[index] = 0.0


## Deterministic cue id mapped to [param topic], or &"" when unmapped.
static func get_cue_id_for_topic(topic: StringName) -> StringName:
	return TOPIC_TO_CUE.get(topic, &"") as StringName


## All known cue ids in sorted order.
static func get_known_cue_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for raw_id: Variant in _get_cue_table().keys():
		ids.append(StringName(raw_id))
	ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b)
	)
	return ids


## Static cue definition (parameters only, no streams) or empty Dictionary.
static func get_cue_definition(cue_id: StringName) -> Dictionary:
	var table: Dictionary = _get_cue_table()
	if not table.has(cue_id):
		return {}
	var definition: Dictionary = (table[cue_id] as Dictionary).duplicate(true)
	definition["cue_id"] = cue_id
	return definition


## Drops cached synthesized streams (tests / audio device reload).
static func clear_stream_cache() -> void:
	_stream_cache.clear()


## Plays [param cue_id] on a pooled voice and publishes `audio_cue`.
## Returns false when disabled, unknown, or the node is not usable.
func play_cue(cue_id: StringName, position: Variant = null) -> bool:
	if not _enabled:
		return false
	var definition: Dictionary = get_cue_definition(cue_id)
	if definition.is_empty():
		return false
	var voice_index: int = _acquire_voice()
	if voice_index < 0:
		return false
	_ensure_voices(voice_index + 1)
	var player: AudioStreamPlayer = _voices[voice_index]
	var stream: AudioStreamWAV = get_stream(cue_id)
	if stream != null:
		player.stream = stream
	player.volume_db = float(definition.get("volume_db", -10.0)) + _volume_offset_db
	var duration: float = float(definition.get("duration", 0.1))
	_voice_remaining[voice_index] = duration
	_voice_cues[voice_index] = cue_id
	player.play()
	_total_played += 1
	_played_counts[cue_id] = int(_played_counts.get(cue_id, 0)) + 1
	var cue_position: Vector3 = position as Vector3 if position is Vector3 else Vector3.ZERO
	_history.append({
		"cue_id": cue_id, "topic": definition.get("topic", &""), "position": cue_position,
		"time": _clock, "voice": voice_index, "priority": int(definition.get("priority", 1)),
	})
	while _history.size() > _history_capacity:
		_history.remove_at(0)
	EventBus.publish(TOPIC_AUDIO_CUE, {
		"cue_id": cue_id, "position": cue_position, "topic": definition.get("topic", &""),
	})
	return true


## Convenience: resolves the cue for an EventBus [param topic] from a payload.
func play_cue_for_topic(topic: StringName, payload: Dictionary = {}) -> bool:
	var cue_id: StringName = get_cue_id_for_topic(topic)
	if cue_id == &"":
		return false
	var position: Variant = payload.get("position", null) if payload != null else null
	return play_cue(cue_id, position if position is Vector3 else null)


## Deterministic synthesized stream for [param cue_id] (null when unknown).
func get_stream(cue_id: StringName) -> AudioStreamWAV:
	var table: Dictionary = _get_cue_table()
	if not table.has(cue_id):
		return null
	if not _stream_cache.has(cue_id):
		_stream_cache[cue_id] = synthesize_stream(cue_id, table[cue_id] as Dictionary)
	return _stream_cache[cue_id] as AudioStreamWAV


## Pure synthesis entry point: builds an [AudioStreamWAV] from a cue
## definition. Identical (cue_id, definition) pairs always produce identical
## PCM bytes.
static func synthesize_stream(cue_id: StringName, definition: Dictionary) -> AudioStreamWAV:
	var duration: float = clampf(float(definition.get("duration", 0.12)), 0.01, MAX_DURATION)
	var frames: int = maxi(int(round(duration * float(SAMPLE_RATE))), 1)
	var frequency: float = clampf(float(definition.get("frequency", 440.0)), MIN_FREQUENCY, MAX_FREQUENCY)
	var frequency_end: float = clampf(float(definition.get("frequency_end", frequency)), MIN_FREQUENCY, MAX_FREQUENCY)
	var waveform: StringName = definition.get("waveform", &"sine") as StringName
	var noise_mix: float = clampf(float(definition.get("noise", 0.0)), 0.0, 1.0)
	var decay: float = maxf(float(definition.get("decay", 6.0)), 0.05)
	var gain: float = clampf(float(definition.get("gain", 0.8)), 0.0, 1.0)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(definition.get("seed", int(String(cue_id).hash())))
	var data: PackedByteArray = PackedByteArray()
	data.resize(frames * BYTES_PER_SAMPLE)
	var phase: float = 0.0
	for frame: int in range(frames):
		var t: float = float(frame) / float(frames)
		var step_frequency: float = lerpf(frequency, frequency_end, t)
		phase += TAU * step_frequency / float(SAMPLE_RATE)
		var sample: float = 0.0
		match waveform:
			&"square":
				sample = 1.0 if sin(phase) >= 0.0 else -1.0
			&"triangle":
				sample = asin(sin(phase)) * (2.0 / PI)
			&"saw":
				sample = 2.0 * (phase / TAU - floor(phase / TAU + 0.5))
			_:
				sample = sin(phase)
		if noise_mix > 0.0:
			sample = lerpf(sample, rng.randf_range(-1.0, 1.0), noise_mix)
		var attack: float = minf(t * 40.0, 1.0)
		var envelope: float = exp(-decay * t) * attack
		var pcm: int = clampi(int(round(sample * envelope * gain * 32767.0)), -32768, 32767)
		data.encode_s16(frame * BYTES_PER_SAMPLE, pcm)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream


## Recent cue history (oldest -> newest) with cue ids, topics, positions, times.
func get_history() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in _history:
		result.append(entry.duplicate(true))
	return result


## Number of times [param cue_id] played, or the total for &"".
func get_played_count(cue_id: StringName = &"") -> int:
	if cue_id == &"":
		return _total_played
	return int(_played_counts.get(cue_id, 0))


func get_active_voice_count() -> int:
	var active: int = 0
	for remaining: float in _voice_remaining:
		if remaining > 0.0:
			active += 1
	return active


func get_voice_count() -> int:
	return _voices.size()


func get_voice(index: int) -> AudioStreamPlayer:
	if index < 0 or index >= _voices.size():
		return null
	return _voices[index]


func get_clock() -> float:
	return _clock


# --- Internal ---

var _voice_cues: Array[StringName] = []


func _ensure_voices(count: int) -> void:
	while _voices.size() < mini(count, POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "CueVoice%d" % _voices.size()
		add_child(player)
		_voices.append(player)
		_voice_remaining.append(0.0)
		_voice_cues.append(&"")


func _acquire_voice() -> int:
	if _voices.is_empty():
		return 0
	for index: int in range(_voices.size()):
		if _voice_remaining[index] <= 0.0:
			return index
	if _voices.size() < POOL_SIZE:
		return _voices.size()
	var index: int = _next_voice % _voices.size()
	_next_voice = (index + 1) % _voices.size()
	return index


func _on_topic_event(payload: Dictionary, topic: StringName) -> void:
	if not _enabled:
		return
	play_cue_for_topic(topic, payload)


static func _get_cue_table() -> Dictionary:
	if _cue_table.is_empty():
		_cue_table = _build_cue_table()
	return _cue_table


static func _cue(
	topic: StringName, waveform: StringName, frequency: float, frequency_end: float,
	duration: float, volume_db: float, priority: int, noise: float = 0.0, decay: float = 6.0
) -> Dictionary:
	return {
		"topic": topic, "waveform": waveform, "frequency": frequency, "frequency_end": frequency_end,
		"duration": duration, "volume_db": volume_db, "priority": priority, "noise": noise,
		"decay": decay, "gain": 0.8,
	}


static func _build_cue_table() -> Dictionary:
	return {
		CUE_COMBAT_HIT: _cue(&"combat_hit", &"square", 180.0, 120.0, 0.08, -8.0, 2, 0.15, 8.0),
		CUE_UNIT_DIED: _cue(&"unit_died", &"saw", 140.0, 60.0, 0.28, -6.0, 4, 0.2, 5.0),
		CUE_UNIT_TRAINED: _cue(&"unit_trained", &"triangle", 440.0, 660.0, 0.16, -9.0, 3, 0.0, 7.0),
		CUE_BUILDING_COMPLETED: _cue(&"building_completed", &"triangle", 330.0, 520.0, 0.3, -7.0, 4, 0.0, 5.0),
		CUE_ABILITY_CAST: _cue(&"ability_cast", &"sine", 520.0, 780.0, 0.22, -8.0, 3, 0.0, 5.0),
		CUE_ABILITY_EFFECT: _cue(&"ability_effect", &"sine", 300.0, 420.0, 0.18, -9.0, 2, 0.0, 6.0),
		CUE_MORALE_CHANGED: _cue(&"morale_changed", &"triangle", 260.0, 220.0, 0.12, -12.0, 1, 0.0, 7.0),
		CUE_UNIT_ROUTED: _cue(&"unit_routed", &"saw", 400.0, 160.0, 0.3, -8.0, 3, 0.1, 4.0),
		CUE_FORMATION_CHANGED: _cue(&"formation_changed", &"triangle", 300.0, 320.0, 0.08, -14.0, 1, 0.0, 9.0),
		CUE_HERO_XP: _cue(&"hero_xp_gained", &"sine", 660.0, 880.0, 0.12, -12.0, 2, 0.0, 8.0),
		CUE_HERO_LEVEL_UP: _cue(&"hero_leveled_up", &"triangle", 523.25, 1046.5, 0.4, -6.0, 5, 0.0, 4.0),
		CUE_RELIC_ACQUIRED: _cue(&"relic_acquired", &"sine", 783.99, 1174.66, 0.45, -6.0, 5, 0.0, 4.0),
		CUE_WEATHER_CHANGED: _cue(&"weather_changed", &"sine", 220.0, 180.0, 0.5, -14.0, 2, 0.3, 3.0),
		CUE_SEASON_CHANGED: _cue(&"season_changed", &"sine", 196.0, 261.63, 0.5, -12.0, 2, 0.0, 3.0),
		CUE_TERRAIN_EFFECT: _cue(&"terrain_effect_applied", &"triangle", 240.0, 200.0, 0.15, -13.0, 1, 0.1, 7.0),
		CUE_TRADE_ROUTE: _cue(&"trade_route_updated", &"sine", 600.0, 700.0, 0.1, -13.0, 1, 0.0, 8.0),
		CUE_DIPLOMACY_CHANGED: _cue(&"diplomacy_changed", &"triangle", 392.0, 392.0, 0.16, -11.0, 2, 0.0, 6.0),
		CUE_MAP_EVENT_STARTED: _cue(&"map_event_started", &"saw", 160.0, 240.0, 0.5, -6.0, 5, 0.25, 3.0),
		CUE_MAP_EVENT_ENDED: _cue(&"map_event_ended", &"saw", 240.0, 120.0, 0.4, -8.0, 4, 0.15, 4.0),
		CUE_THREAT_UPDATED: _cue(&"threat_updated", &"square", 110.0, 90.0, 0.1, -14.0, 1, 0.0, 8.0),
		CUE_TECH_TREE_REFRESHED: _cue(&"tech_tree_refreshed", &"triangle", 523.25, 659.25, 0.14, -12.0, 2, 0.0, 8.0),
		CUE_COUNTER_HINT: _cue(&"counter_hint", &"sine", 880.0, 880.0, 0.07, -12.0, 2, 0.0, 9.0),
		CUE_COMBAT_LOG: _cue(&"combat_log", &"triangle", 440.0, 440.0, 0.06, -16.0, 1, 0.0, 10.0),
	}
