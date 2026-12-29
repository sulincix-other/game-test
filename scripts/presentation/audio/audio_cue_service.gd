class_name AudioCueService
extends Node
## Maps EventBus topics to audio cues and plays them through a small pooled
## set of [AudioStreamPlayer] voices.
##
## Playback prefers the curated CC0 sampled WAV assets in `assets/audio/sfx/`
## and falls back to deterministic in-memory synthesis when an asset is
## missing. The service is safe in headless/dedicated runs and can be silenced
## with [method set_enabled]. Each played cue re-publishes `audio_cue`
## (`{cue_id, position, topic}`) so HUD/visual feedback can react.

const TOPIC_AUDIO_CUE: StringName = &"audio_cue"
const POOL_SIZE: int = 6
const DEFAULT_HISTORY_CAPACITY: int = 64
const SAMPLE_RATE: int = AudioCueCatalog.SAMPLE_RATE
const BYTES_PER_SAMPLE: int = AudioCueCatalog.BYTES_PER_SAMPLE
const MIN_FREQUENCY: float = AudioCueCatalog.MIN_FREQUENCY
const MAX_FREQUENCY: float = AudioCueCatalog.MAX_FREQUENCY
const MAX_DURATION: float = AudioCueCatalog.MAX_DURATION
const CAMPFIRE_CRACKLE_INTERVAL: float = 1.4
## Wall-clock budget for incremental background stream warming per advance.
const PREWARM_FRAME_BUDGET_USEC: int = 2500

const CUE_COMBAT_HIT: StringName = AudioCueCatalog.CUE_COMBAT_HIT
const CUE_UNIT_DIED: StringName = AudioCueCatalog.CUE_UNIT_DIED
const CUE_UNIT_TRAINED: StringName = AudioCueCatalog.CUE_UNIT_TRAINED
const CUE_BUILDING_COMPLETED: StringName = AudioCueCatalog.CUE_BUILDING_COMPLETED
const CUE_ABILITY_CAST: StringName = AudioCueCatalog.CUE_ABILITY_CAST
const CUE_ABILITY_EFFECT: StringName = AudioCueCatalog.CUE_ABILITY_EFFECT
const CUE_MORALE_CHANGED: StringName = AudioCueCatalog.CUE_MORALE_CHANGED
const CUE_UNIT_ROUTED: StringName = AudioCueCatalog.CUE_UNIT_ROUTED
const CUE_FORMATION_CHANGED: StringName = AudioCueCatalog.CUE_FORMATION_CHANGED
const CUE_HERO_XP: StringName = AudioCueCatalog.CUE_HERO_XP
const CUE_HERO_LEVEL_UP: StringName = AudioCueCatalog.CUE_HERO_LEVEL_UP
const CUE_RELIC_ACQUIRED: StringName = AudioCueCatalog.CUE_RELIC_ACQUIRED
const CUE_WEATHER_CHANGED: StringName = AudioCueCatalog.CUE_WEATHER_CHANGED
const CUE_SEASON_CHANGED: StringName = AudioCueCatalog.CUE_SEASON_CHANGED
const CUE_TERRAIN_EFFECT: StringName = AudioCueCatalog.CUE_TERRAIN_EFFECT
const CUE_TRADE_ROUTE: StringName = AudioCueCatalog.CUE_TRADE_ROUTE
const CUE_DIPLOMACY_CHANGED: StringName = AudioCueCatalog.CUE_DIPLOMACY_CHANGED
const CUE_MAP_EVENT_STARTED: StringName = AudioCueCatalog.CUE_MAP_EVENT_STARTED
const CUE_MAP_EVENT_ENDED: StringName = AudioCueCatalog.CUE_MAP_EVENT_ENDED
const CUE_THREAT_UPDATED: StringName = AudioCueCatalog.CUE_THREAT_UPDATED
const CUE_TECH_TREE_REFRESHED: StringName = AudioCueCatalog.CUE_TECH_TREE_REFRESHED
const CUE_COUNTER_HINT: StringName = AudioCueCatalog.CUE_COUNTER_HINT
const CUE_COMBAT_LOG: StringName = AudioCueCatalog.CUE_COMBAT_LOG
const CUE_AGE_ADVANCED: StringName = AudioCueCatalog.CUE_AGE_ADVANCED
const CUE_RESEARCH_COMPLETED: StringName = AudioCueCatalog.CUE_RESEARCH_COMPLETED
const CUE_BUILDING_PLACED: StringName = AudioCueCatalog.CUE_BUILDING_PLACED
const CUE_UNDER_ATTACK: StringName = AudioCueCatalog.CUE_UNDER_ATTACK
const CUE_SITE_CAPTURED: StringName = AudioCueCatalog.CUE_SITE_CAPTURED
const CUE_UI_CLICK: StringName = AudioCueCatalog.CUE_UI_CLICK
const CUE_UI_DENY: StringName = AudioCueCatalog.CUE_UI_DENY
const CUE_VICTORY: StringName = AudioCueCatalog.CUE_VICTORY
const CUE_DEFEAT: StringName = AudioCueCatalog.CUE_DEFEAT
const CUE_UNIT_SELECTED: StringName = AudioCueCatalog.CUE_UNIT_SELECTED
const CUE_ORDER_ACK: StringName = AudioCueCatalog.CUE_ORDER_ACK
const CUE_BUILDING_DESTROYED: StringName = AudioCueCatalog.CUE_BUILDING_DESTROYED
const CUE_RESEARCH_STARTED: StringName = AudioCueCatalog.CUE_RESEARCH_STARTED
const CUE_AGE_STARTED: StringName = AudioCueCatalog.CUE_AGE_STARTED
const CUE_WALL_BREACHED: StringName = AudioCueCatalog.CUE_WALL_BREACHED
const CUE_GATE_CHANGED: StringName = AudioCueCatalog.CUE_GATE_CHANGED
const CUE_HERO_MOUNT: StringName = AudioCueCatalog.CUE_HERO_MOUNT
const CUE_HERO_RECALL: StringName = AudioCueCatalog.CUE_HERO_RECALL
const CUE_HERO_SKILL: StringName = AudioCueCatalog.CUE_HERO_SKILL
const CUE_CAMPFIRE_CRACKLE: StringName = AudioCueCatalog.CUE_CAMPFIRE_CRACKLE

## Local player id used by the skirmish match (presentation mirror only).
const LOCAL_PLAYER_ID: int = 1
## Topics that count as combat activity for the music intensity layer.
const COMBAT_TOPICS: Array[StringName] = AudioCueCatalog.COMBAT_TOPICS
## World signals connected defensively when a world-like object is bound.
const WORLD_SIGNAL_HOOKS: Array[StringName] = [
	&"age_advanced", &"research_completed", &"building_completed", &"building_upgraded",
	&"entity_spawned", &"match_ended", &"capture_site_owner_changed", &"feedback",
	&"hero_died", &"player_eliminated", &"unit_trained", &"worker_specialized",
	&"unit_converted", &"hero_relic_picked_up", &"hero_relic_dropped",
	&"research_started", &"age_advance_started", &"gate_state_changed",
	&"hero_skill_used", &"hero_mount_changed", &"hero_spawned", &"entity_removed",
	&"under_attack_alert",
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
const TOPIC_TO_CUE: Dictionary = AudioCueCatalog.TOPIC_TO_CUE
const SUBSCRIBED_TOPICS: Array[StringName] = AudioCueCatalog.SUBSCRIBED_TOPICS
const EVENT_MATRIX: Dictionary = AudioCueCatalog.EVENT_MATRIX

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
var _positional: PositionalAudioPool = null
var _children_ready: bool = false
var _bridge: AudioWorldBridge = AudioWorldBridge.new()
var _poll_remaining: float = 0.0
var _under_attack_remaining: float = 0.0
var _result_handled: bool = false
var _water_level: float = 0.0
var _campfire_level: float = 0.0
var _local_player_id: int = LOCAL_PLAYER_ID
var _cue_cooldowns: Dictionary = {}
var _suppressed_counts: Dictionary = {}
var _campfire_crackle_remaining: float = 0.0
var _ui_buttons: Array[BaseButton] = []
var _ui_tree_connected: bool = false
var _prewarm_queue: Array[StringName] = []


func _init() -> void:
	_bridge.setup(self)
	attach()
	set_process(false)


func _ready() -> void:
	_ensure_directors()
	_ensure_positional_pool()
	_bind_world()
	_bind_ui_audio()
	_poll_remaining = 0.0
	_sync_ambience_from_world(true)
	if _enabled:
		_start_match_audio()
		_enqueue_stream_prewarm()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _attached or _children_ready or _bridge.get_world() != null:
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
	_prewarm_queue.clear()
	_disconnect_world()
	_unbind_ui_audio()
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
		_cue_cooldowns.clear()
		_prewarm_queue.clear()
		stop_all()
		if _children_ready:
			_music.set_paused(false)
			_music.stop_all()
			_ambience.stop_all()
	elif _children_ready and is_inside_tree():
		_start_match_audio()
		_enqueue_stream_prewarm()


func is_enabled() -> bool:
	return _enabled


## Enables/disables automatic advancing. While disabled (pause menu) the
## music/ambience beds are ducked and their crossfades freeze.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)
	for index: int in range(_voices.size()):
		var player: AudioStreamPlayer = _voices[index]
		if not is_instance_valid(player):
			continue
		var active: bool = player.stream_paused or player.playing or (index < _voice_remaining.size() and _voice_remaining[index] > 0.0)
		if active:
			player.stream_paused = not enabled
	if _positional != null and is_instance_valid(_positional):
		_positional.set_streams_paused(not enabled)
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
	_warm_streams_step()
	for cue_id: Variant in _cue_cooldowns.keys():
		var remaining: float = float(_cue_cooldowns[cue_id]) - delta
		if remaining <= 0.0:
			_cue_cooldowns.erase(cue_id)
		else:
			_cue_cooldowns[cue_id] = remaining
	for index: int in range(_voice_remaining.size()):
		if _voice_remaining[index] <= 0.0:
			continue
		_voice_remaining[index] = maxf(_voice_remaining[index] - delta, 0.0)
		if _voice_remaining[index] <= 0.0 and index < _voices.size() and is_instance_valid(_voices[index]):
			_voices[index].stop()
	if _positional != null and is_instance_valid(_positional):
		_positional.advance(delta)
	_advance_audio(delta)


## Stops every voice immediately.
func stop_all() -> void:
	for index: int in range(_voices.size()):
		if is_instance_valid(_voices[index]):
			_voices[index].stop()
	for index: int in range(_voice_remaining.size()):
		_voice_remaining[index] = 0.0
	if _positional != null and is_instance_valid(_positional):
		_positional.stop_all()


## Deterministic cue id mapped to [param topic], or &"" when unmapped.
static func get_cue_id_for_topic(topic: StringName) -> StringName:
	return TOPIC_TO_CUE.get(topic, &"") as StringName


## All known cue ids in sorted order.
static func get_known_cue_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for raw_id: Variant in AudioCueCatalog.get_cue_table().keys():
		ids.append(StringName(raw_id))
	ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b)
	)
	return ids


## Static cue definition (parameters only, no streams) or empty Dictionary.
static func get_cue_definition(cue_id: StringName) -> Dictionary:
	var table: Dictionary = AudioCueCatalog.get_cue_table()
	if not table.has(cue_id):
		return {}
	var definition: Dictionary = (table[cue_id] as Dictionary).duplicate(true)
	definition["cue_id"] = cue_id
	return definition


## Drops cached synthesized streams (tests / audio device reload).
static func clear_stream_cache() -> void:
	_stream_cache.clear()


## Eagerly loads/synthesizes [param cue_ids] (default: every catalog cue) into
## the process-wide stream cache so first playback never pays asset-load or
## synthesis cost. Samples are used when enabled/present, matching [method get_stream].
static func prewarm_streams(cue_ids: Array[StringName] = []) -> int:
	var table: Dictionary = AudioCueCatalog.get_cue_table()
	var ids: Array[StringName] = cue_ids if not cue_ids.is_empty() else get_known_cue_ids()
	var warmed: int = 0
	for cue_id: StringName in ids:
		if not table.has(cue_id) or _stream_cache.has(cue_id):
			continue
		_stream_cache[cue_id] = _build_stream(cue_id, table[cue_id] as Dictionary)
		warmed += 1
	return warmed


## Plays [param cue_id] on a pooled voice and publishes `audio_cue`.
## Positional cues with a [Vector3] position use the 3D pool when a listener is
## available, otherwise the 2D pool. Returns false when disabled, unknown,
## rate-limited or culled before play.
func play_cue(cue_id: StringName, position: Variant = null) -> bool:
	if not _enabled:
		return false
	var table: Dictionary = AudioCueCatalog.get_cue_table()
	if not table.has(cue_id):
		return false
	var definition: Dictionary = table[cue_id] as Dictionary
	if float(_cue_cooldowns.get(cue_id, 0.0)) > 0.0:
		_suppressed_counts[cue_id] = int(_suppressed_counts.get(cue_id, 0)) + 1
		return false
	var stream: AudioStreamWAV = get_stream(cue_id)
	if stream == null:
		return false
	var volume_db: float = float(definition.get("volume_db", -10.0)) + _volume_offset_db
	var duration: float = float(definition.get("duration", 0.1))
	var cue_position: Vector3 = position as Vector3 if position is Vector3 else Vector3.ZERO
	var spatial: bool = false
	var voice_index: int = -1
	var spatial_voice: int = -1
	if position is Vector3 and bool(definition.get("positional", false)) and _positional != null and is_instance_valid(_positional) and _positional.is_listener_available():
		spatial_voice = _positional.play(
			cue_id, stream, cue_position, volume_db, duration,
			float(definition.get("max_distance", AudioCueCatalog.DEFAULT_MAX_DISTANCE)),
			float(definition.get("unit_size", AudioCueCatalog.DEFAULT_UNIT_SIZE))
		)
		if spatial_voice < 0:
			_suppressed_counts[cue_id] = int(_suppressed_counts.get(cue_id, 0)) + 1
			return false
		spatial = true
	else:
		voice_index = _acquire_voice()
		if voice_index < 0:
			return false
		_ensure_voices(voice_index + 1)
		var player: AudioStreamPlayer = _voices[voice_index]
		player.stream = stream
		player.volume_db = volume_db
		_voice_remaining[voice_index] = duration
		_voice_cues[voice_index] = cue_id
		if player.is_inside_tree():
			player.play()
	_apply_cooldown(cue_id, definition)
	_total_played += 1
	_played_counts[cue_id] = int(_played_counts.get(cue_id, 0)) + 1
	_history.append({
		"cue_id": cue_id, "topic": definition.get("topic", &""), "position": cue_position,
		"time": _clock, "voice": voice_index, "spatial_voice": spatial_voice,
		"spatial": spatial, "priority": int(definition.get("priority", 1)),
	})
	while _history.size() > _history_capacity:
		_history.remove_at(0)
	EventBus.publish(TOPIC_AUDIO_CUE, {
		"cue_id": cue_id, "position": cue_position, "topic": definition.get("topic", &""),
		"spatial": spatial,
	})
	return true


## Convenience: resolves the cue for an EventBus [param topic] from a payload.
func play_cue_for_topic(topic: StringName, payload: Dictionary = {}) -> bool:
	var cue_id: StringName = get_cue_id_for_topic(topic)
	if cue_id == &"":
		return false
	var position: Variant = payload.get("position", null) if payload != null else null
	return play_cue(cue_id, position if position is Vector3 else null)


## Playback stream for [param cue_id] (null when unknown): prefers the curated
## CC0 sampled WAV asset (unless sampled asset loading is disabled), falling
## back to deterministic in-memory synthesis.
func get_stream(cue_id: StringName) -> AudioStreamWAV:
	var table: Dictionary = AudioCueCatalog.get_cue_table()
	if not table.has(cue_id):
		return null
	if not _stream_cache.has(cue_id):
		_stream_cache[cue_id] = _build_stream(cue_id, table[cue_id] as Dictionary)
	return _stream_cache[cue_id] as AudioStreamWAV


static func _build_stream(cue_id: StringName, definition: Dictionary) -> AudioStreamWAV:
	var asset_path: String = AudioCueCatalog.get_cue_asset_path(cue_id)
	if AudioCueCatalog.are_sampled_assets_enabled() and not asset_path.is_empty() and ResourceLoader.exists(asset_path):
		var loaded: AudioStreamWAV = load(asset_path) as AudioStreamWAV
		if loaded != null:
			# Cues are one-shots; never inherit a looping import setting.
			loaded.loop_mode = AudioStreamWAV.LOOP_DISABLED
			loaded.loop_begin = 0
			loaded.loop_end = 0
			return loaded
	return synthesize_stream(cue_id, definition)


func _enqueue_stream_prewarm() -> void:
	for cue_id: StringName in get_known_cue_ids():
		if not _stream_cache.has(cue_id) and not _prewarm_queue.has(cue_id):
			_prewarm_queue.append(cue_id)


func _warm_streams_step() -> void:
	if _prewarm_queue.is_empty():
		return
	var start_usec: int = Time.get_ticks_usec()
	var table: Dictionary = AudioCueCatalog.get_cue_table()
	while not _prewarm_queue.is_empty() and Time.get_ticks_usec() - start_usec < PREWARM_FRAME_BUDGET_USEC:
		var cue_id: StringName = _prewarm_queue.pop_front()
		if _stream_cache.has(cue_id):
			continue
		if table.has(cue_id):
			_stream_cache[cue_id] = _build_stream(cue_id, table[cue_id] as Dictionary)


## Pure synthesis entry point (delegates to [AudioCueCatalog]).
static func synthesize_stream(cue_id: StringName, definition: Dictionary) -> AudioStreamWAV:
	return AudioCueCatalog.synthesize_stream(cue_id, definition)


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
	AudioSettingsApplier.ensure_buses()
	while _voices.size() < mini(count, POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "CueVoice%d" % _voices.size()
		player.bus = AudioSettingsApplier.BUS_SFX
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
	if get_cue_id_for_topic(topic) == &"":
		return
	play_cue_for_topic(topic, payload)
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


## Configures which player id is treated as "local" for world signal filters.
func set_local_player_id(player_id: int) -> void:
	_local_player_id = maxi(player_id, 1)


func get_local_player_id() -> int:
	return _local_player_id


## Child positional pool (created on enter-tree; null before _ready).
func get_positional_pool() -> PositionalAudioPool:
	return _positional


## Binds a world-like object explicitly (network match HUD adapter) and hooks
## any matching signals defensively.
func bind_world(world_object: Object) -> void:
	_bridge.bind_world(world_object)


## World currently bound to the service (null when none).
func get_world() -> Object:
	return _bridge.get_world()


## Restarts the audio timeline for a new/rematch session (network rematch).
func reset_for_new_match() -> void:
	_result_handled = false
	_bridge.clear_tracking()
	_cue_cooldowns.clear()
	_suppressed_counts.clear()
	_under_attack_remaining = 0.0
	_campfire_crackle_remaining = 0.0
	if not _children_ready:
		return
	_sync_ambience_from_world(true)
	if _enabled:
		_start_match_audio()
		_enqueue_stream_prewarm()


## Public result entry point when the caller already knows the local outcome.
func resolve_result(local_won: bool) -> void:
	if _result_handled or not _children_ready:
		return
	_result_handled = true
	if local_won:
		play_cue(CUE_VICTORY)
		_music.play_sting(MusicDirector.TRACK_VICTORY)
	else:
		play_cue(CUE_DEFEAT)
		_music.play_sting(MusicDirector.TRACK_DEFEAT)


## Number of plays suppressed by a cue's rate limit or range culling.
func get_suppressed_count(cue_id: StringName) -> int:
	return int(_suppressed_counts.get(cue_id, 0))


## Remaining rate-limit cooldown for [param cue_id] in seconds.
func get_cue_cooldown(cue_id: StringName) -> float:
	return float(_cue_cooldowns.get(cue_id, 0.0))


## Convenience: plays the UI click cue (`cue.ui_click`, rate-limited).
func play_ui_click() -> bool:
	return play_cue(CUE_UI_CLICK)


## Convenience: plays the UI deny/error cue (`cue.ui_deny`, rate-limited).
func play_ui_deny() -> bool:
	return play_cue(CUE_UI_DENY)


## Convenience: plays the selection cue (`cue.unit_selected`, rate-limited).
func play_selection_changed() -> bool:
	return play_cue(CUE_UNIT_SELECTED)


## Convenience: plays the order acknowledgement cue (`cue.order_ack`, limited).
func play_order_ack() -> bool:
	return play_cue(CUE_ORDER_ACK)


## Number of live [BaseButton] nodes currently wired to the UI click cue.
func get_bound_ui_button_count() -> int:
	var count: int = 0
	for button: BaseButton in _ui_buttons:
		if is_instance_valid(button):
			count += 1
	return count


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


func _bind_ui_audio() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	if not tree.node_added.is_connected(_on_tree_node_added):
		tree.node_added.connect(_on_tree_node_added)
		_ui_tree_connected = true
	_scan_ui_buttons(tree.root)


func _scan_ui_buttons(node: Node) -> void:
	if node == null:
		return
	if node is BaseButton:
		_bind_ui_button(node as BaseButton)
	for child: Node in node.get_children():
		_scan_ui_buttons(child)


func _bind_ui_button(button: BaseButton) -> void:
	if button == null or not is_instance_valid(button):
		return
	if _ui_buttons.has(button):
		return
	if not button.pressed.is_connected(_on_ui_button_pressed):
		button.pressed.connect(_on_ui_button_pressed)
	_ui_buttons.append(button)


func _on_tree_node_added(node: Node) -> void:
	if node is BaseButton:
		_bind_ui_button(node as BaseButton)


func _on_ui_button_pressed() -> void:
	play_ui_click()


func _unbind_ui_audio() -> void:
	if _ui_tree_connected and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null and tree.node_added.is_connected(_on_tree_node_added):
			tree.node_added.disconnect(_on_tree_node_added)
	_ui_tree_connected = false
	for button: BaseButton in _ui_buttons:
		if is_instance_valid(button) and button.pressed.is_connected(_on_ui_button_pressed):
			button.pressed.disconnect(_on_ui_button_pressed)
	_ui_buttons.clear()


func _ensure_positional_pool() -> void:
	if _positional != null and is_instance_valid(_positional):
		return
	_positional = PositionalAudioPool.new()
	_positional.name = "PositionalAudioPool"
	add_child(_positional)


func _apply_cooldown(cue_id: StringName, definition: Dictionary) -> void:
	var limit: float = maxf(float(definition.get("rate_limit", 0.0)), 0.0)
	if limit > 0.0:
		_cue_cooldowns[cue_id] = limit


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
	_music.advance(delta)
	_ambience.advance(delta)
	_advance_campfire_crackle(delta)
	_poll_remaining -= delta
	if _poll_remaining <= 0.0:
		_poll_remaining = STATE_POLL_INTERVAL
		_poll_world_state()


func _apply_topic_audio_effects(topic: StringName, payload: Dictionary) -> void:
	if not _children_ready:
		return
	if COMBAT_TOPICS.has(topic):
		_music.register_combat_event(1.0)
	match topic:
		EMITTER_TOPIC_AGE:
			if _int_arg(payload.get("player_id", _local_player_id), _local_player_id) == _local_player_id:
				_music.play_sting(MusicDirector.TRACK_AGE_UP)
		EMITTER_TOPIC_RESEARCH:
			if _int_arg(payload.get("player_id", _local_player_id), _local_player_id) == _local_player_id:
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
	if _under_attack_remaining > 0.0:
		return
	if not payload.has("target_id") or not payload.has("attacker_id"):
		return
	var world: Object = _bridge.get_world()
	if world == null or not is_instance_valid(world) or not world.has_method("get_entity_by_id"):
		return
	var target: Variant = world.call("get_entity_by_id", _int_arg(payload.get("target_id"), 0))
	var attacker: Variant = world.call("get_entity_by_id", _int_arg(payload.get("attacker_id"), 0))
	if target == null or attacker == null:
		return
	if not (target is Object) or not (attacker is Object):
		return
	if _owner_of(target as Object) != _local_player_id or _owner_of(attacker as Object) == _local_player_id:
		return
	_under_attack_remaining = UNDER_ATTACK_COOLDOWN
	play_cue(CUE_UNDER_ATTACK, _entity_position(target as Object))


func _advance_campfire_crackle(delta: float) -> void:
	if _campfire_level <= 0.0 or _positional == null or not is_instance_valid(_positional) or not _positional.is_listener_available():
		_campfire_crackle_remaining = 0.0
		return
	_campfire_crackle_remaining = maxf(_campfire_crackle_remaining - delta, 0.0)
	if _campfire_crackle_remaining > 0.0:
		return
	_campfire_crackle_remaining = CAMPFIRE_CRACKLE_INTERVAL
	var position: Variant = _bridge.find_campfire_position()
	if position is Vector3:
		play_cue(CUE_CAMPFIRE_CRACKLE, position)


func handle_match_ended(winner_player_id: int) -> void:
	_handle_match_ended(winner_player_id)


func handle_site_owner_changed(owner_team: int, capturing_team: int) -> void:
	_handle_site_owner_changed(owner_team, capturing_team)


func handle_feedback(player_id: int, is_error: bool) -> void:
	_handle_feedback(player_id, is_error)


func register_combat_event(intensity: float = 1.0) -> void:
	if _children_ready and _music != null and is_instance_valid(_music):
		_music.register_combat_event(intensity)


func handle_entity_spawned(entity: Object) -> void:
	if entity == null or not is_instance_valid(entity):
		return
	if not entity.has_method("is_constructed") or bool(entity.call("is_constructed")):
		return
	_bridge.track_building(entity)
	if _owner_of(entity) != _local_player_id:
		return
	play_cue(CUE_BUILDING_PLACED, _entity_position(entity))


func handle_entity_removed(entity_id: int) -> void:
	var info: Dictionary = _bridge.consume_removed_building(entity_id)
	if info.is_empty():
		return
	var position: Variant = info.get("position", null)
	play_cue(CUE_BUILDING_DESTROYED, position if position is Vector3 else null)
	register_combat_event(1.0)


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
	var local_team: int = _bridge.local_team_id()
	if owner_team <= 0 or owner_team != local_team or capturing_team != local_team:
		return
	if play_cue(CUE_SITE_CAPTURED):
		_apply_topic_audio_effects(EMITTER_TOPIC_CAPTURED, {})


func _handle_feedback(player_id: int, is_error: bool) -> void:
	if player_id != _local_player_id or not is_error:
		return
	play_ui_deny()


func _is_local_victory(winner_player_id: int) -> bool:
	if winner_player_id <= 0:
		return false
	if winner_player_id == _local_player_id:
		return true
	var world: Object = _bridge.get_world()
	if world == null or not is_instance_valid(world):
		return false
	if not world.has_method("get_active_player_ids") or not world.has_method("get_player_team"):
		return false
	var active_raw: Variant = world.call("get_active_player_ids")
	if not (active_raw is Array) or not (active_raw as Array).has(winner_player_id):
		return false
	return _int_arg(world.call("get_player_team", winner_player_id), -1) == _bridge.local_team_id()


func _bind_world() -> void:
	_bridge.bind_from_parent(get_parent())


func _disconnect_world() -> void:
	_bridge.disconnect_world()


## Polls the world for ambience targets and result fallback. [param snap]
## applies level changes immediately (initial sync) instead of fading.
func _sync_ambience_from_world(snap: bool) -> void:
	if not _children_ready:
		return
	_water_level = _bridge.detect_water_level()
	_campfire_level = _bridge.detect_campfire_level()
	_ambience.set_water_level(_water_level)
	_ambience.set_campfire_level(_campfire_level)
	if snap:
		_ambience.snap_levels()


func _poll_world_state() -> void:
	var world: Object = _bridge.get_world()
	if world == null or not is_instance_valid(world):
		_bind_world()
	else:
		_bridge.refresh_tracking()
	if _bridge.get_world() != null:
		_sync_ambience_from_world(false)
	_check_result_fallback()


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
	if value is int:
		return value as int
	if value is float:
		var numeric: float = value as float
		if is_finite(numeric):
			return int(numeric)
	return fallback
