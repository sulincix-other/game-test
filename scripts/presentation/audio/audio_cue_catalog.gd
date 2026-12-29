class_name AudioCueCatalog
extends RefCounted
## Static catalogue of SFX cues: ids, EventBus topic mapping, curated CC0
## sampled asset paths, synthesis fallback parameters, playback rate limits and
## positional metadata. Kept separate from [AudioCueService] so the runtime
## service stays within the project script-size budget while cue data remains
## data-driven.

const SAMPLE_RATE: int = 22050
const BYTES_PER_SAMPLE: int = 2
const MIN_FREQUENCY: float = 40.0
const MAX_FREQUENCY: float = 4000.0
const MAX_DURATION: float = 1.0
const FADE_IN_SECONDS: float = 0.003
const FADE_OUT_SECONDS: float = 0.008
const DEFAULT_MAX_DISTANCE: float = 42.0
const DEFAULT_UNIT_SIZE: float = 5.0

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
const CUE_UNIT_SELECTED: StringName = &"cue.unit_selected"
const CUE_ORDER_ACK: StringName = &"cue.order_acknowledged"
const CUE_BUILDING_DESTROYED: StringName = &"cue.building_destroyed"
const CUE_RESEARCH_STARTED: StringName = &"cue.research_started"
const CUE_AGE_STARTED: StringName = &"cue.age_advance_started"
const CUE_WALL_BREACHED: StringName = &"cue.wall_breached"
const CUE_GATE_CHANGED: StringName = &"cue.gate_changed"
const CUE_HERO_MOUNT: StringName = &"cue.hero_mount"
const CUE_HERO_RECALL: StringName = &"cue.hero_recall"
const CUE_HERO_SKILL: StringName = &"cue.hero_skill_used"
const CUE_CAMPFIRE_CRACKLE: StringName = &"cue.campfire_crackle"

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
	&"unit_selected": CUE_UNIT_SELECTED,
	&"order_acknowledged": CUE_ORDER_ACK,
	&"building_destroyed": CUE_BUILDING_DESTROYED,
	&"research_started": CUE_RESEARCH_STARTED,
	&"age_advance_started": CUE_AGE_STARTED,
	&"wall_breached": CUE_WALL_BREACHED,
	&"gate_changed": CUE_GATE_CHANGED,
	&"hero_mount_changed": CUE_HERO_MOUNT,
	&"hero_recalled": CUE_HERO_RECALL,
	&"hero_skill_used": CUE_HERO_SKILL,
	&"campfire_crackle": CUE_CAMPFIRE_CRACKLE,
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
	&"unit_selected", &"order_acknowledged", &"building_destroyed", &"research_started",
	&"age_advance_started", &"wall_breached", &"gate_changed", &"hero_mount_changed",
	&"hero_recalled", &"hero_skill_used", &"campfire_crackle",
]

## Topics that count as combat activity for the music intensity layer.
const COMBAT_TOPICS: Array[StringName] = [
	&"combat_hit", &"ability_cast", &"ability_effect", &"unit_died", &"unit_routed",
	&"hero_leveled_up", &"map_event_started", &"under_attack", &"wall_breached",
	&"hero_skill_used",
]

## Key gameplay/UI event -> cue id matrix used by audit tests and docs.
const EVENT_MATRIX: Dictionary = {
	&"selection": CUE_UNIT_SELECTED,
	&"order_ack": CUE_ORDER_ACK,
	&"building_placed": CUE_BUILDING_PLACED,
	&"building_completed": CUE_BUILDING_COMPLETED,
	&"building_upgraded": CUE_BUILDING_COMPLETED,
	&"building_destroyed": CUE_BUILDING_DESTROYED,
	&"unit_trained": CUE_UNIT_TRAINED,
	&"worker_specialized": CUE_UNIT_TRAINED,
	&"unit_converted": CUE_UNIT_TRAINED,
	&"relic_acquired": CUE_RELIC_ACQUIRED,
	&"relic_picked_up": CUE_RELIC_ACQUIRED,
	&"relic_dropped": CUE_RELIC_ACQUIRED,
	&"research_started": CUE_RESEARCH_STARTED,
	&"research_completed": CUE_RESEARCH_COMPLETED,
	&"age_advance_started": CUE_AGE_STARTED,
	&"age_advanced": CUE_AGE_ADVANCED,
	&"attack_hit": CUE_COMBAT_HIT,
	&"unit_died": CUE_UNIT_DIED,
	&"wall_breached": CUE_WALL_BREACHED,
	&"gate_changed": CUE_GATE_CHANGED,
	&"gate_state_changed": CUE_GATE_CHANGED,
	&"site_captured": CUE_SITE_CAPTURED,
	&"capture": CUE_SITE_CAPTURED,
	&"hero_skill": CUE_HERO_SKILL,
	&"hero_mount": CUE_HERO_MOUNT,
	&"hero_recall": CUE_HERO_RECALL,
	&"hero_level_up": CUE_HERO_LEVEL_UP,
	&"feedback_error": CUE_UI_DENY,
	&"ui_click": CUE_UI_CLICK,
	&"match_victory": CUE_VICTORY,
	&"match_defeat": CUE_DEFEAT,
}

static var _cue_table: Dictionary = {}
static var _sampled_assets_enabled: bool = true


## Enables/disables loading the curated CC0 sampled assets. When disabled (or
## when an asset file is missing) directors fall back to deterministic in-memory
## synthesis. Clear stream caches after toggling so cached streams are rebuilt.
static func set_sampled_assets_enabled(enabled: bool) -> void:
	_sampled_assets_enabled = enabled


## True while directors prefer sampled assets over synthesized fallbacks.
static func are_sampled_assets_enabled() -> bool:
	return _sampled_assets_enabled


static func get_cue_table() -> Dictionary:
	if _cue_table.is_empty():
		_cue_table = _build_cue_table()
	return _cue_table


static func _cue(
	topic: StringName, waveform: StringName, frequency: float, frequency_end: float,
	duration: float, volume_db: float, priority: int, noise: float = 0.0, decay: float = 6.0,
	rate_limit: float = 0.0, positional: bool = false,
	max_distance: float = DEFAULT_MAX_DISTANCE, unit_size: float = DEFAULT_UNIT_SIZE
) -> Dictionary:
	return {
		"topic": topic, "waveform": waveform, "frequency": frequency, "frequency_end": frequency_end,
		"duration": duration, "volume_db": volume_db, "priority": priority, "noise": noise,
		"decay": decay, "gain": 0.8, "rate_limit": rate_limit, "positional": positional,
		"max_distance": max_distance, "unit_size": unit_size,
	}


static func _build_cue_table() -> Dictionary:
	return {
		CUE_COMBAT_HIT: _cue(&"combat_hit", &"square", 180.0, 120.0, 0.16, -8.0, 2, 0.15, 8.0, 0.05, true, 38.0, 5.0),
		CUE_UNIT_DIED: _cue(&"unit_died", &"saw", 140.0, 60.0, 0.32, -6.0, 4, 0.2, 5.0, 0.08, true, 42.0, 6.0),
		CUE_UNIT_TRAINED: _cue(&"unit_trained", &"triangle", 440.0, 660.0, 0.3, -9.0, 3, 0.0, 7.0, 0.10, true, 36.0, 4.0),
		CUE_BUILDING_COMPLETED: _cue(&"building_completed", &"triangle", 330.0, 520.0, 0.55, -7.0, 4, 0.0, 5.0, 0.15, true, 44.0, 6.0),
		CUE_ABILITY_CAST: _cue(&"ability_cast", &"sine", 520.0, 780.0, 0.22, -8.0, 3, 0.0, 5.0, 0.06, true, 40.0, 5.0),
		CUE_ABILITY_EFFECT: _cue(&"ability_effect", &"sine", 300.0, 420.0, 0.28, -9.0, 2, 0.0, 6.0, 0.06, true, 40.0, 5.0),
		CUE_MORALE_CHANGED: _cue(&"morale_changed", &"triangle", 260.0, 220.0, 0.14, -12.0, 1, 0.0, 7.0, 0.25),
		CUE_UNIT_ROUTED: _cue(&"unit_routed", &"saw", 400.0, 160.0, 0.32, -8.0, 3, 0.1, 4.0, 0.20, true, 38.0, 5.0),
		CUE_FORMATION_CHANGED: _cue(&"formation_changed", &"triangle", 300.0, 320.0, 0.1, -14.0, 1, 0.0, 9.0, 0.20),
		CUE_HERO_XP: _cue(&"hero_xp_gained", &"sine", 660.0, 880.0, 0.22, -12.0, 2, 0.0, 8.0, 0.20),
		CUE_HERO_LEVEL_UP: _cue(&"hero_leveled_up", &"triangle", 523.25, 1046.5, 0.98, -6.0, 5, 0.0, 4.0, 0.20),
		CUE_RELIC_ACQUIRED: _cue(&"relic_acquired", &"sine", 783.99, 1174.66, 0.55, -6.0, 5, 0.0, 4.0, 0.20),
		CUE_WEATHER_CHANGED: _cue(&"weather_changed", &"sine", 220.0, 180.0, 0.5, -14.0, 2, 0.3, 3.0, 0.50),
		CUE_SEASON_CHANGED: _cue(&"season_changed", &"sine", 196.0, 261.63, 0.5, -12.0, 2, 0.0, 3.0, 0.50),
		CUE_TERRAIN_EFFECT: _cue(&"terrain_effect_applied", &"triangle", 240.0, 200.0, 0.2, -13.0, 1, 0.1, 7.0, 0.30),
		CUE_TRADE_ROUTE: _cue(&"trade_route_updated", &"sine", 600.0, 700.0, 0.25, -13.0, 1, 0.0, 8.0, 0.30),
		CUE_DIPLOMACY_CHANGED: _cue(&"diplomacy_changed", &"triangle", 392.0, 392.0, 0.3, -11.0, 2, 0.0, 6.0, 0.30),
		CUE_MAP_EVENT_STARTED: _cue(&"map_event_started", &"saw", 160.0, 240.0, 0.55, -6.0, 5, 0.25, 3.0, 0.50),
		CUE_MAP_EVENT_ENDED: _cue(&"map_event_ended", &"saw", 240.0, 120.0, 0.45, -8.0, 4, 0.15, 4.0, 0.50),
		CUE_THREAT_UPDATED: _cue(&"threat_updated", &"square", 110.0, 90.0, 0.08, -14.0, 1, 0.0, 8.0, 0.30),
		CUE_TECH_TREE_REFRESHED: _cue(&"tech_tree_refreshed", &"triangle", 523.25, 659.25, 0.18, -12.0, 2, 0.0, 8.0, 0.20),
		CUE_COUNTER_HINT: _cue(&"counter_hint", &"sine", 880.0, 880.0, 0.07, -12.0, 2, 0.0, 9.0, 0.30),
		CUE_COMBAT_LOG: _cue(&"combat_log", &"triangle", 440.0, 440.0, 0.06, -16.0, 1, 0.0, 10.0, 0.15),
		CUE_AGE_ADVANCED: _cue(&"age_advanced", &"triangle", 392.0, 783.99, 1, -6.0, 5, 0.0, 2.5, 0.50),
		CUE_RESEARCH_COMPLETED: _cue(&"research_completed", &"sine", 659.25, 987.77, 0.85, -9.0, 4, 0.0, 3.5, 0.20),
		CUE_BUILDING_PLACED: _cue(&"building_placed", &"triangle", 196.0, 261.63, 0.35, -9.0, 3, 0.1, 7.0, 0.15, true, 38.0, 5.0),
		CUE_UNDER_ATTACK: _cue(&"under_attack", &"square", 466.16, 349.23, 1, -7.0, 5, 0.05, 2.0, 0.0, true, 75.0, 8.0),
		CUE_SITE_CAPTURED: _cue(&"site_captured", &"triangle", 523.25, 783.99, 0.65, -7.0, 4, 0.0, 3.0, 0.30, true, 55.0, 6.0),
		CUE_UI_CLICK: _cue(&"ui_click", &"triangle", 880.0, 880.0, 0.07, -15.0, 1, 0.0, 14.0, 0.04),
		CUE_UI_DENY: _cue(&"ui_deny", &"square", 220.0, 155.56, 0.22, -11.0, 2, 0.1, 9.0, 0.15),
		CUE_VICTORY: _cue(&"match_victory", &"triangle", 523.25, 1046.5, 1, -5.0, 6, 0.0, 1.8, 0.0),
		CUE_DEFEAT: _cue(&"match_defeat", &"saw", 349.23, 130.81, 1, -6.0, 6, 0.0, 1.6, 0.0),
		CUE_UNIT_SELECTED: _cue(&"unit_selected", &"sine", 740.0, 880.0, 0.12, -15.0, 1, 0.0, 12.0, 0.05),
		CUE_ORDER_ACK: _cue(&"order_acknowledged", &"triangle", 587.33, 659.25, 0.14, -13.0, 2, 0.0, 11.0, 0.06),
		CUE_BUILDING_DESTROYED: _cue(&"building_destroyed", &"saw", 180.0, 48.0, 0.6, -6.0, 5, 0.35, 2.5, 0.15, true, 48.0, 7.0),
		CUE_RESEARCH_STARTED: _cue(&"research_started", &"sine", 440.0, 554.37, 0.35, -11.0, 3, 0.0, 5.0, 0.20),
		CUE_AGE_STARTED: _cue(&"age_advance_started", &"triangle", 293.66, 440.0, 0.45, -10.0, 4, 0.0, 4.0, 0.50),
		CUE_WALL_BREACHED: _cue(&"wall_breached", &"saw", 120.0, 55.0, 0.55, -6.0, 5, 0.45, 2.5, 0.25, true, 46.0, 7.0),
		CUE_GATE_CHANGED: _cue(&"gate_changed", &"triangle", 150.0, 110.0, 0.4, -11.0, 3, 0.15, 5.0, 0.35, true, 34.0, 4.0),
		CUE_HERO_MOUNT: _cue(&"hero_mount_changed", &"triangle", 330.0, 495.0, 0.35, -10.0, 3, 0.0, 5.0, 0.25, true, 36.0, 4.0),
		CUE_HERO_RECALL: _cue(&"hero_recalled", &"sine", 392.0, 783.99, 0.6, -8.0, 5, 0.0, 3.0, 0.50),
		CUE_HERO_SKILL: _cue(&"hero_skill_used", &"sine", 620.0, 930.0, 0.3, -8.0, 4, 0.0, 4.5, 0.15, true, 42.0, 5.0),
		CUE_CAMPFIRE_CRACKLE: _cue(&"campfire_crackle", &"saw", 900.0, 420.0, 0.14, -20.0, 1, 0.85, 16.0, 1.00, true, 22.0, 2.5),
	}


## Optional sampled CC0 assets imported from Kenney / OpenGameArt (see
## docs/ASSET_CREDITS.md). Runtime playback prefers these samples and falls back
## to the deterministic synthesized recipes above when an asset is missing.
const CUE_ASSETS: Dictionary = {
	CUE_ABILITY_CAST: "res://assets/audio/sfx/ability_cast.wav",
	CUE_ABILITY_EFFECT: "res://assets/audio/sfx/ability_effect.wav",
	CUE_AGE_ADVANCED: "res://assets/audio/sfx/age_advanced.wav",
	CUE_AGE_STARTED: "res://assets/audio/sfx/age_started.wav",
	CUE_BUILDING_COMPLETED: "res://assets/audio/sfx/building_completed.wav",
	CUE_BUILDING_DESTROYED: "res://assets/audio/sfx/building_destroyed.wav",
	CUE_BUILDING_PLACED: "res://assets/audio/sfx/building_placed.wav",
	CUE_CAMPFIRE_CRACKLE: "res://assets/audio/sfx/campfire_crackle.wav",
	CUE_COMBAT_HIT: "res://assets/audio/sfx/combat_hit.wav",
	CUE_COMBAT_LOG: "res://assets/audio/sfx/combat_log.wav",
	CUE_COUNTER_HINT: "res://assets/audio/sfx/counter_hint.wav",
	CUE_DEFEAT: "res://assets/audio/sfx/defeat.wav",
	CUE_DIPLOMACY_CHANGED: "res://assets/audio/sfx/diplomacy_changed.wav",
	CUE_FORMATION_CHANGED: "res://assets/audio/sfx/formation_changed.wav",
	CUE_GATE_CHANGED: "res://assets/audio/sfx/gate_changed.wav",
	CUE_HERO_LEVEL_UP: "res://assets/audio/sfx/hero_level_up.wav",
	CUE_HERO_MOUNT: "res://assets/audio/sfx/hero_mount.wav",
	CUE_HERO_RECALL: "res://assets/audio/sfx/hero_recall.wav",
	CUE_HERO_SKILL: "res://assets/audio/sfx/hero_skill.wav",
	CUE_HERO_XP: "res://assets/audio/sfx/hero_xp.wav",
	CUE_MAP_EVENT_ENDED: "res://assets/audio/sfx/map_event_ended.wav",
	CUE_MAP_EVENT_STARTED: "res://assets/audio/sfx/map_event_started.wav",
	CUE_MORALE_CHANGED: "res://assets/audio/sfx/morale_changed.wav",
	CUE_ORDER_ACK: "res://assets/audio/sfx/order_ack.wav",
	CUE_RELIC_ACQUIRED: "res://assets/audio/sfx/relic_acquired.wav",
	CUE_RESEARCH_COMPLETED: "res://assets/audio/sfx/research_completed.wav",
	CUE_RESEARCH_STARTED: "res://assets/audio/sfx/research_started.wav",
	CUE_SEASON_CHANGED: "res://assets/audio/sfx/season_changed.wav",
	CUE_SITE_CAPTURED: "res://assets/audio/sfx/site_captured.wav",
	CUE_TECH_TREE_REFRESHED: "res://assets/audio/sfx/tech_tree_refreshed.wav",
	CUE_TERRAIN_EFFECT: "res://assets/audio/sfx/terrain_effect.wav",
	CUE_THREAT_UPDATED: "res://assets/audio/sfx/threat_updated.wav",
	CUE_TRADE_ROUTE: "res://assets/audio/sfx/trade_route.wav",
	CUE_UI_CLICK: "res://assets/audio/sfx/ui_click.wav",
	CUE_UI_DENY: "res://assets/audio/sfx/ui_deny.wav",
	CUE_UNDER_ATTACK: "res://assets/audio/sfx/under_attack.wav",
	CUE_UNIT_DIED: "res://assets/audio/sfx/unit_died.wav",
	CUE_UNIT_ROUTED: "res://assets/audio/sfx/unit_routed.wav",
	CUE_UNIT_SELECTED: "res://assets/audio/sfx/unit_selected.wav",
	CUE_UNIT_TRAINED: "res://assets/audio/sfx/unit_trained.wav",
	CUE_VICTORY: "res://assets/audio/sfx/victory.wav",
	CUE_WALL_BREACHED: "res://assets/audio/sfx/wall_breached.wav",
	CUE_WEATHER_CHANGED: "res://assets/audio/sfx/weather_changed.wav",
}


## Sampled asset path for [param cue_id], or &"" when using the synthesized fallback.
static func get_cue_asset_path(cue_id: StringName) -> String:
	if CUE_ASSETS.has(cue_id):
		return str(CUE_ASSETS[cue_id])
	return ""


## Pure synthesis: builds a deterministic mono 16-bit [AudioStreamWAV] from a
## cue definition. Gain stays at or below 0.8 (20% headroom) and explicit
## fade-in/out ramps make both endpoints land on exact zero samples, so
## stopping or starting a cue can never click.
static func synthesize_stream(cue_id: StringName, definition: Dictionary) -> AudioStreamWAV:
	var duration: float = clampf(float(definition.get("duration", 0.12)), 0.01, MAX_DURATION)
	var frames: int = maxi(int(round(duration * float(SAMPLE_RATE))), 1)
	var frequency: float = clampf(float(definition.get("frequency", 440.0)), MIN_FREQUENCY, MAX_FREQUENCY)
	var frequency_end: float = clampf(float(definition.get("frequency_end", frequency)), MIN_FREQUENCY, MAX_FREQUENCY)
	var waveform: StringName = definition.get("waveform", &"sine") as StringName
	var noise_mix: float = clampf(float(definition.get("noise", 0.0)), 0.0, 1.0)
	var decay: float = maxf(float(definition.get("decay", 6.0)), 0.05)
	var gain: float = clampf(float(definition.get("gain", 0.8)), 0.0, 0.8)
	var fade_in_frames: int = clampi(int(round(FADE_IN_SECONDS * float(SAMPLE_RATE))), 1, frames)
	var fade_out_frames: int = clampi(int(round(FADE_OUT_SECONDS * float(SAMPLE_RATE))), 1, frames)
	var fade_out_start: int = frames - fade_out_frames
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
		if frame < fade_in_frames:
			envelope *= float(frame) / float(fade_in_frames)
		if frame >= fade_out_start:
			envelope *= float(frames - 1 - frame) / float(fade_out_frames)
		var pcm: int = clampi(int(round(sample * envelope * gain * 32767.0)), -32768, 32767)
		data.encode_s16(frame * BYTES_PER_SAMPLE, pcm)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
