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
const CUE_AGE_ADVANCED: StringName = &"cue.age_advanced"
const CUE_RESEARCH_COMPLETED: StringName = &"cue.research_completed"
const CUE_BUILDING_PLACED: StringName = &"cue.building_placed"
const CUE_UNDER_ATTACK: StringName = &"cue.under_attack"
const CUE_SITE_CAPTURED: StringName = &"cue.site_captured"
const CUE_UI_CLICK: StringName = &"cue.ui_click"
const CUE_UI_DENY: StringName = &"cue.ui_deny"
const CUE_VICTORY: StringName = &"cue.match_victory"
const CUE_DEFEAT: StringName = &"cue.match_defeat"

## Local player id used by the skirmish match (presentation mirror only).
const LOCAL_PLAYER_ID: int = 1
## Topics that count as combat activity for the music intensity layer.
const COMBAT_TOPICS: Array[StringName] = [
	&"combat_hit", &"ability_cast", &"ability_effect", &"unit_died", &"unit_routed",
	&"hero_leveled_up", &"map_event_started", &"under_attack",
]
## World signals connected defensively when the parent exposes get_world().
const WORLD_SIGNAL_HOOKS: Array[StringName] = [
	&"age_advanced", &"research_completed", &"building_completed", &"entity_spawned",
	&"match_ended", &"capture_site_owner_changed", &"feedback", &"hero_died",
	&"player_eliminated",
]
const STATE_POLL_INTERVAL: float = 0.5
const UNDER_ATTACK_COOLDOWN: float = 5.0
const DENY_COOLDOWN: float = 0.15
const WATER_ARCHETYPE_LEVEL: float = 1.0
const WATER_FEATURE_LEVEL: float = 0.8
const CAMPFIRE_BUILDING_ID: StringName = &"building.campfire"
const CAMPFIRE_LEVEL: float = 1.0
const SETTLEMENT_LEVEL: float = 0.4
const EMITTER_TOPIC_AGE: StringName = &"age_advanced"
const EMITTER_TOPIC_RESEARCH: StringName = &"research_completed"
const EMITTER_TOPIC_PLACED: StringName = &"building_placed"
const EMITTER_TOPIC_UNDER_ATTACK: StringName = &"under_attack"
const EMITTER_TOPIC_CAPTURED: StringName = &"site_captured"
const EMITTER_TOPIC_VICTORY: StringName = &"match_victory"
const EMITTER_TOPIC_DEFEAT: StringName = &"match_defeat"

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
	&"age_advanced": CUE_AGE_ADVANCED,
	&"research_completed": CUE_RESEARCH_COMPLETED,
	&"building_placed": CUE_BUILDING_PLACED,
	&"under_attack": CUE_UNDER_ATTACK,
	&"site_captured": CUE_SITE_CAPTURED,
	&"ui_click": CUE_UI_CLICK,
	&"ui_deny": CUE_UI_DENY,
	&"match_victory": CUE_VICTORY,
	&"match_defeat": CUE_DEFEAT,
}
const SUBSCRIBED_TOPICS: Array[StringName] = [
	&"combat_hit", &"unit_died", &"unit_trained", &"building_completed", &"ability_cast",
	&"ability_effect", &"morale_changed", &"unit_routed", &"formation_changed",
	&"hero_xp_gained", &"hero_leveled_up", &"relic_acquired", &"weather_changed",
	&"season_changed", &"terrain_effect_applied", &"trade_route_updated",
	&"diplomacy_changed", &"map_event_started", &"map_event_ended", &"threat_updated",
	&"tech_tree_refreshed", &"counter_hint", &"combat_log",
	&"age_advanced", &"research_completed", &"building_placed", &"under_attack",
	&"site_captured", &"ui_click", &"ui_deny", &"match_victory", &"match_defeat",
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
var _music: MusicDirector = null
var _ambience: AmbienceDirector = null
var _children_ready: bool = false
var _world: Object = null
var _world_connections: Array[Dictionary] = []
var _poll_remaining: float = 0.0
var _under_attack_remaining: float = 0.0
var _deny_remaining: float = 0.0
var _result_handled: bool = false
var _water_level: float = 0.0
var _campfire_level: float = 0.0


func _init() -> void:
	attach()
	set_process(false)


func _ready() -> void:
	_ensure_directors()
	_bind_world()
	_poll_remaining = 0.0
	_sync_ambience_from_world(true)
	if _enabled:
		_start_match_audio()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _attached or _children_ready or not _world_connections.is_empty():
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


## Unsubscribes from every topic, releases voices and stops music/ambience.
func detach() -> void:
	for entry: Dictionary in _subscriptions:
		EventBus.unsubscribe(entry["topic"] as StringName, entry["callback"] as Callable)
	_subscriptions.clear()
	_attached = false
	_disconnect_world()
	if _music != null and is_instance_valid(_music):
		_music.detach()
	if _ambience != null and is_instance_valid(_ambience):
		_ambience.detach()
	stop_all()


func is_attached() -> bool:
	return _attached


## Silences or re-enables the service. Disabled services ignore events and
## [method play_cue], publish nothing, and stop active voices.
func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not enabled:
		stop_all()
		if _children_ready:
			_music.set_paused(false)
			_music.stop_all()
			_ambience.stop_all()
	elif _children_ready and is_inside_tree():
		_start_match_audio()


func is_enabled() -> bool:
	return _enabled


## Enables/disables automatic advancing. While disabled (pause menu) the
## music/ambience beds are ducked and their crossfades freeze.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)
	if _children_ready:
		_music.set_paused(not enabled)
		_ambience.set_paused(not enabled)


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
	_advance_audio(delta)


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
	if player.is_inside_tree():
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
	if not play_cue_for_topic(topic, payload):
		return
	_apply_topic_audio_effects(topic, payload)
	_maybe_trigger_under_attack(payload)


# --- Music + ambience integration (driven by the service lifecycle) ---------


## Child [MusicDirector] created on enter-tree (null before _ready).
func get_music_director() -> MusicDirector:
	return _music


## Child [AmbienceDirector] created on enter-tree (null before _ready).
func get_ambience_director() -> AmbienceDirector:
	return _ambience


## True once the MusicDirector/AmbienceDirector children exist.
func has_directors() -> bool:
	return _children_ready and _music != null and is_instance_valid(_music) and _ambience != null and is_instance_valid(_ambience)


## Current ambience water target last computed from world/map state.
func get_water_level() -> float:
	return _water_level


## Current ambience campfire target last computed from owned buildings.
func get_campfire_level() -> float:
	return _campfire_level


## True once victory/defeat has been resolved for this match.
func is_result_handled() -> bool:
	return _result_handled


## Convenience: plays the UI click cue (`cue.ui_click`).
func play_ui_click() -> bool:
	return play_cue(CUE_UI_CLICK)


## Convenience: plays the UI deny/error cue (`cue.ui_deny`, throttled).
func play_ui_deny() -> bool:
	if _deny_remaining > 0.0:
		return false
	_deny_remaining = DENY_COOLDOWN
	return play_cue(CUE_UI_DENY)


func _ensure_directors() -> void:
	if _children_ready and _music != null and is_instance_valid(_music) and _ambience != null and is_instance_valid(_ambience):
		return
	_children_ready = false
	_music = MusicDirector.new()
	_music.name = "MusicDirector"
	add_child(_music)
	_music.set_auto_process(false)
	_ambience = AmbienceDirector.new()
	_ambience.name = "AmbienceDirector"
	add_child(_ambience)
	_ambience.set_auto_process(false)
	_children_ready = true


func _start_match_audio() -> void:
	if not _children_ready:
		return
	_music.set_paused(false)
	_music.start_match_music()
	_ambience.set_paused(false)
	_ambience.start_ambience()
	_ambience.set_wind_level(1.0)
	_sync_ambience_from_world(false)


func _advance_audio(delta: float) -> void:
	if not _children_ready:
		return
	_under_attack_remaining = maxf(_under_attack_remaining - delta, 0.0)
	_deny_remaining = maxf(_deny_remaining - delta, 0.0)
	_music.advance(delta)
	_ambience.advance(delta)
	_poll_remaining -= delta
	if _poll_remaining <= 0.0:
		_poll_remaining = STATE_POLL_INTERVAL
		_poll_world_state()


func _bind_world() -> void:
	_disconnect_world()
	var parent: Node = get_parent()
	if parent == null or not parent.has_method("get_world"):
		return
	var raw_world: Variant = parent.call("get_world")
	if raw_world == null or not (raw_world is Object):
		return
	var world_object: Object = raw_world as Object
	if not is_instance_valid(world_object):
		return
	_world = world_object
	for signal_name: StringName in WORLD_SIGNAL_HOOKS:
		if not _world.has_signal(signal_name):
			continue
		var callback: Callable = Callable(self, "_on_world_" + String(signal_name))
		if _world.connect(signal_name, callback) == OK:
			_world_connections.append({"signal": signal_name, "callback": callback})


func _disconnect_world() -> void:
	if _world != null and is_instance_valid(_world):
		for entry: Dictionary in _world_connections:
			var signal_name: StringName = entry["signal"] as StringName
			var callback: Callable = entry["callback"] as Callable
			if _world.has_signal(signal_name) and _world.is_connected(signal_name, callback):
				_world.disconnect(signal_name, callback)
	_world_connections.clear()
	_world = null


## World signal handlers (connected only when the parent exposes get_world()).
func _on_world_age_advanced(player_id: int, _previous_age_id: StringName, _new_age_id: StringName) -> void:
	if not _enabled or not _children_ready or player_id != LOCAL_PLAYER_ID:
		return
	if play_cue(CUE_AGE_ADVANCED):
		_apply_topic_audio_effects(EMITTER_TOPIC_AGE, {"player_id": LOCAL_PLAYER_ID})


func _on_world_research_completed(player_id: int, _tech_id: StringName) -> void:
	if not _enabled or not _children_ready or player_id != LOCAL_PLAYER_ID:
		return
	if play_cue(CUE_RESEARCH_COMPLETED):
		_apply_topic_audio_effects(EMITTER_TOPIC_RESEARCH, {"player_id": LOCAL_PLAYER_ID})


func _on_world_building_completed(building: Variant) -> void:
	if not _enabled or not _children_ready:
		return
	if _owner_of(building as Object) == LOCAL_PLAYER_ID:
		play_cue(CUE_BUILDING_COMPLETED, _entity_position(building as Object))


func _on_world_entity_spawned(entity: Variant) -> void:
	if not _enabled or not _children_ready:
		return
	_handle_entity_spawned(entity as Object)


func _on_world_match_ended(winner_player_id: int) -> void:
	if not _enabled or not _children_ready:
		return
	_handle_match_ended(winner_player_id)


func _on_world_capture_site_owner_changed(_site_id: StringName, owner_team: int, capturing_team: int) -> void:
	if not _enabled or not _children_ready:
		return
	_handle_site_owner_changed(owner_team, capturing_team)


func _on_world_feedback(player_id: int, _message: String, is_error: bool) -> void:
	if not _enabled or not _children_ready:
		return
	_handle_feedback(player_id, is_error)


func _on_world_hero_died(_player_id: int, _hero_id: StringName) -> void:
	if not _enabled or not _children_ready:
		return
	_music.register_combat_event(1.0)


func _on_world_player_eliminated(_player_id: int) -> void:
	if not _enabled or not _children_ready:
		return
	_music.register_combat_event(1.0)


func _apply_topic_audio_effects(topic: StringName, payload: Dictionary) -> void:
	if not _children_ready:
		return
	if COMBAT_TOPICS.has(topic):
		_music.register_combat_event(1.0)
	match topic:
		EMITTER_TOPIC_AGE:
			if _int_arg(payload.get("player_id", LOCAL_PLAYER_ID), LOCAL_PLAYER_ID) == LOCAL_PLAYER_ID:
				_music.play_sting(MusicDirector.TRACK_AGE_UP)
		EMITTER_TOPIC_RESEARCH:
			if _int_arg(payload.get("player_id", LOCAL_PLAYER_ID), LOCAL_PLAYER_ID) == LOCAL_PLAYER_ID:
				_music.play_sting(MusicDirector.TRACK_RESEARCH)
		EMITTER_TOPIC_CAPTURED:
			_music.register_combat_event(0.5)
		EMITTER_TOPIC_VICTORY:
			if not _result_handled:
				_result_handled = true
				_music.play_sting(MusicDirector.TRACK_VICTORY)
		EMITTER_TOPIC_DEFEAT:
			if not _result_handled:
				_result_handled = true
				_music.play_sting(MusicDirector.TRACK_DEFEAT)


func _maybe_trigger_under_attack(payload: Dictionary) -> void:
	if _under_attack_remaining > 0.0 or _world == null or not is_instance_valid(_world):
		return
	if not payload.has("target_id") or not payload.has("attacker_id"):
		return
	if not _world.has_method("get_entity_by_id"):
		return
	var target: Variant = _world.call("get_entity_by_id", _int_arg(payload.get("target_id"), 0))
	var attacker: Variant = _world.call("get_entity_by_id", _int_arg(payload.get("attacker_id"), 0))
	if target == null or attacker == null:
		return
	if not (target is Object) or not (attacker is Object):
		return
	if _owner_of(target as Object) != LOCAL_PLAYER_ID or _owner_of(attacker as Object) == LOCAL_PLAYER_ID:
		return
	_under_attack_remaining = UNDER_ATTACK_COOLDOWN
	play_cue(CUE_UNDER_ATTACK, _entity_position(target as Object))


func _handle_entity_spawned(entity: Object) -> void:
	if entity == null or not is_instance_valid(entity):
		return
	if not entity.has_method("is_constructed") or bool(entity.call("is_constructed")):
		return
	if _owner_of(entity) != LOCAL_PLAYER_ID:
		return
	play_cue(CUE_BUILDING_PLACED, _entity_position(entity))


func _handle_match_ended(winner_player_id: int) -> void:
	if _result_handled:
		return
	_result_handled = true
	if winner_player_id <= 0:
		# Draw: no victory/defeat sting; simply release the match beds.
		_music.stop_all()
		return
	if _is_local_victory(winner_player_id):
		play_cue(CUE_VICTORY)
		_music.play_sting(MusicDirector.TRACK_VICTORY)
	else:
		play_cue(CUE_DEFEAT)
		_music.play_sting(MusicDirector.TRACK_DEFEAT)


func _handle_site_owner_changed(owner_team: int, capturing_team: int) -> void:
	var local_team: int = _local_team_id()
	if owner_team <= 0 or owner_team != local_team or capturing_team != local_team:
		return
	if play_cue(CUE_SITE_CAPTURED):
		_apply_topic_audio_effects(EMITTER_TOPIC_CAPTURED, {})


func _handle_feedback(player_id: int, is_error: bool) -> void:
	if player_id != LOCAL_PLAYER_ID or not is_error:
		return
	play_ui_deny()


func _local_team_id() -> int:
	if _world != null and is_instance_valid(_world) and _world.has_method("get_player_team"):
		return _int_arg(_world.call("get_player_team", LOCAL_PLAYER_ID), LOCAL_PLAYER_ID)
	return LOCAL_PLAYER_ID


func _is_local_victory(winner_player_id: int) -> bool:
	if winner_player_id <= 0:
		return false
	if winner_player_id == LOCAL_PLAYER_ID:
		return true
	if _world == null or not is_instance_valid(_world):
		return false
	if not _world.has_method("get_active_player_ids") or not _world.has_method("get_player_team"):
		return false
	var active_raw: Variant = _world.call("get_active_player_ids")
	if not (active_raw is Array) or not (active_raw as Array).has(winner_player_id):
		return false
	return _int_arg(_world.call("get_player_team", winner_player_id), -1) == _local_team_id()


## Polls the world for ambience targets and result fallback. [param snap]
## applies level changes immediately (initial sync) instead of fading.
func _sync_ambience_from_world(snap: bool) -> void:
	if not _children_ready:
		return
	_water_level = _detect_water_level()
	_campfire_level = _detect_campfire_level()
	_ambience.set_water_level(_water_level)
	_ambience.set_campfire_level(_campfire_level)
	if snap:
		_ambience.snap_levels()


func _poll_world_state() -> void:
	if _world == null or not is_instance_valid(_world):
		_bind_world()
	if _world != null and is_instance_valid(_world):
		_sync_ambience_from_world(false)
	_check_result_fallback()


func _detect_water_level() -> float:
	if _world == null or not is_instance_valid(_world):
		return 0.0
	if _world.has_method("get_map_definition"):
		var map_definition: Variant = _world.call("get_map_definition")
		if map_definition != null and map_definition is Object:
			var map_object: Object = map_definition as Object
			var type_raw: Variant = map_object.get("map_type_id")
			var type_id: StringName = StringName(type_raw) if type_raw != null else &""
			if type_id == &"sea" or type_id == &"island":
				return WATER_ARCHETYPE_LEVEL
			if map_object.has_method("has_water") and bool(map_object.call("has_water")):
				return WATER_FEATURE_LEVEL
			return 0.0
	if _world.has_method("get_water_bounds"):
		var bounds: Variant = _world.call("get_water_bounds")
		if bounds is Rect2 and (bounds as Rect2).size.x > 0.0 and (bounds as Rect2).size.y > 0.0:
			return WATER_FEATURE_LEVEL
	return 0.0


func _detect_campfire_level() -> float:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_buildings"):
		return 0.0
	var raw: Variant = _world.call("get_buildings", LOCAL_PLAYER_ID)
	if not (raw is Array):
		return 0.0
	var owned: int = 0
	var has_campfire: bool = false
	for item: Variant in raw as Array:
		if item == null or not (item is Object) or not is_instance_valid(item as Object):
			continue
		owned += 1
		if _building_id_of(item as Object) == CAMPFIRE_BUILDING_ID:
			has_campfire = true
	if has_campfire:
		return CAMPFIRE_LEVEL
	return SETTLEMENT_LEVEL if owned > 0 else 0.0


func _check_result_fallback() -> void:
	if _result_handled:
		return
	var parent: Node = get_parent()
	if parent == null or not parent.has_method("get_winner_player_id"):
		return
	var winner_raw: Variant = parent.call("get_winner_player_id")
	if not (winner_raw is int or winner_raw is float):
		return
	var winner: int = int(winner_raw)
	if parent.has_method("is_match_over"):
		if not bool(parent.call("is_match_over")):
			return
	elif winner <= 0:
		return
	_handle_match_ended(winner)


func _entity_position(entity: Object) -> Variant:
	if entity == null or not is_instance_valid(entity) or not (entity is Node3D):
		return null
	var node: Node3D = entity as Node3D
	return node.global_position if node.is_inside_tree() else node.position


func _owner_of(entity: Object) -> int:
	if entity == null or not is_instance_valid(entity):
		return -1
	return _int_arg(entity.get("owner_player_id"), -1)


func _building_id_of(entity: Object) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &""
	var definition: Variant = entity.get("definition")
	if definition == null and entity.has_method("get_definition"):
		definition = entity.call("get_definition")
	var raw_id: Variant = null
	if definition is Object and is_instance_valid(definition as Object):
		raw_id = (definition as Object).get("building_id")
	elif definition is Dictionary:
		raw_id = (definition as Dictionary).get("building_id")
	if raw_id is StringName:
		return raw_id as StringName
	if raw_id is String:
		return StringName(raw_id)
	return &""


static func _int_arg(value: Variant, fallback: int) -> int:
	if value is int or value is float:
		return int(value)
	return fallback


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
		CUE_AGE_ADVANCED: _cue(&"age_advanced", &"triangle", 392.0, 783.99, 0.7, -6.0, 5, 0.0, 2.5),
		CUE_RESEARCH_COMPLETED: _cue(&"research_completed", &"sine", 659.25, 987.77, 0.42, -9.0, 4, 0.0, 3.5),
		CUE_BUILDING_PLACED: _cue(&"building_placed", &"triangle", 196.0, 261.63, 0.2, -9.0, 3, 0.1, 7.0),
		CUE_UNDER_ATTACK: _cue(&"under_attack", &"square", 466.16, 349.23, 0.5, -7.0, 5, 0.05, 2.0),
		CUE_SITE_CAPTURED: _cue(&"site_captured", &"triangle", 523.25, 783.99, 0.5, -7.0, 4, 0.0, 3.0),
		CUE_UI_CLICK: _cue(&"ui_click", &"triangle", 880.0, 880.0, 0.045, -15.0, 1, 0.0, 14.0),
		CUE_UI_DENY: _cue(&"ui_deny", &"square", 220.0, 155.56, 0.16, -11.0, 2, 0.1, 9.0),
		CUE_VICTORY: _cue(&"match_victory", &"triangle", 523.25, 1046.5, 0.8, -5.0, 6, 0.0, 1.8),
		CUE_DEFEAT: _cue(&"match_defeat", &"saw", 349.23, 130.81, 0.9, -6.0, 6, 0.0, 1.6),
	}
