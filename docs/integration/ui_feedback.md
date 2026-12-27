# Agent 6 integration note — UI providers, audio cues & EventBus

Agent 6 owns presentation data providers only (`scripts/presentation/ui_providers/*`,
`scripts/presentation/audio/audio_cue_service.gd`, `scripts/core/event_bus.gd`).
No HUD/scene files were edited. The HUD/match agents can wire the snippets below.

## EventBus additions (non-breaking)

- `EventBus.has_listeners(topic) -> bool`
- `EventBus.unsubscribe_all(callback) -> int`
- `get_topics()` now sorts via `String(a) < String(b)` (typed `StringName.sort()` was unreliable).

## Providers

| Class | Construct | Key API |
|---|---|---|
| `TechTreeDataProvider` | `new()` | `build(state)`, `build_from_definitions(defs, ages, state)`, `get_nodes/get_edges/get_node/get_available_tech_ids(state)`, `publish_refresh(player_id, state)`, `static state_from_world(world, player_id)` |
| `CounterHintProvider` | `new()` | `get_hint(attacker, target)`, `get_multiplier(a, t)`, `get_counter_units(target, available_ids = [])`, `publish_hint(a, t)`, `has_counter_rules()`, `has_damage_matrix()`, `static clear_caches()` |
| `CombatLogProvider` | `new(capacity = 64)` | auto-subscribes; `get_entries(filter)`, `get_recent(count, filter)`, `get_last_entry(filter)`, `add_entry(...)`, `set_capacity`, `clear`, `advance(delta)`, `detach/attach`, `static format_event(topic, payload)` |
| `MinimapThreatProvider` | `new(bounds = Rect2(-22,-19,44,38), max_markers = 32)` | auto-subscribes; `get_markers()`, `get_top_markers(count)`, `advance(delta)`, `normalize_position(Vector3)`, `configure_bounds`, `set_max_markers`, `set_ttl(kind, s)`, `get_last_threat_level(player_id)`, `clear()`, `detach/attach` |
| `RelicGalleryProvider` | `new(dir = "res://data/relics")` | `refresh()`, `is_available()`, `get_relics(owned_ids = [])`, `get_relic(id, owned_ids = [])`, `get_count()`, `has_relic(id)` |
| `AudioCueService` (Node) | `new()` (auto-subscribes) | `set_enabled(bool)`, `set_volume_offset_db(db)`, `play_cue(cue_id, position = null)`, `play_cue_for_topic(topic, payload)`, `advance(delta)`, `set_auto_process(bool)`, `get_history()`, `get_played_count(cue_id = &"")`, `get_active_voice_count()`, `detach/attach`; static `get_cue_id_for_topic`, `get_known_cue_ids`, `get_cue_definition`, `synthesize_stream`, `clear_stream_cache` |

## Events consumed

- `CombatLogProvider`: `combat_hit, unit_died, counter_hint, ability_cast, ability_effect, morale_changed, unit_routed, formation_changed, hero_xp_gained, hero_leveled_up, relic_acquired, weather_changed, season_changed, terrain_effect_applied, trade_route_updated, diplomacy_changed, map_event_started, map_event_ended, unit_trained, building_completed, combat_log`.
- `MinimapThreatProvider`: `threat_updated` (`position` or `threats[].position/pos/world_position`, `severity|threat_level|threat|value|strength`), `map_event_started` (`position`, `severity`/`payload.severity`, `duration`/`payload.duration`), `map_event_ended` (`event_id`), `combat_hit` (`position|world_position|target_position|pos` — world hook should include one).
- `AudioCueService`: all 23 topics in `AudioCueService.SUBSCRIBED_TOPICS` (same catalogue as combat log minus `combat_log`? includes it; includes `threat_updated`, `tech_tree_refreshed`).

## Events published

- `tech_tree_refreshed` by `TechTreeDataProvider.publish_refresh(player_id, state)` → `{player_id, available_techs, researched_techs, active_research, node_count}`.
- `counter_hint` by `CounterHintProvider.publish_hint(attacker, target)` → `{attacker_id, target_id, multiplier, text, source}`.
- `audio_cue` by `AudioCueService.play_cue(...)` → `{cue_id, position, topic}`.

## HUD wiring (suggested, in HUD-owned files)

`scripts/presentation/skirmish/skirmish_match.gd` (around world/HUD setup):
```gdscript
var _combat_log_provider: CombatLogProvider = null
var _threat_provider: MinimapThreatProvider = null
var _audio_cues: AudioCueService = null

# after world.configure(map) / start_match():
_combat_log_provider = CombatLogProvider.new(64)
_threat_provider = MinimapThreatProvider.new(world.get_bounds(), 32)
_audio_cues = AudioCueService.new()
_audio_cues.name = "AudioCueService"
add_child(_audio_cues)
_audio_cues.set_auto_process(true)
```
Per-frame (`advance(delta)` or `_process`): call `_threat_provider.advance(delta)`; minimap draws markers:
```gdscript
var map: Rect2 = minimap.get_map_rect()
for marker: Dictionary in _threat_provider.get_markers():
    var point: Vector2 = map.position + Vector2(float(marker["x"]), float(marker["y"])) * map.size
    # color by marker["kind"] (threat/event/combat), alpha by marker["severity"]
```
Threat payload from the AI/world hook should include world positions inside `threats[]` (Vector3 or `{x, z}`) and `combat_hit` should add `position` (or `world_position`); otherwise those markers are skipped (`get_ignored_count()`).

Tech panel:
```gdscript
var tree_provider := TechTreeDataProvider.new()
var state: Dictionary = TechTreeDataProvider.state_from_world(world, local_player_id)
var snapshot: Dictionary = tree_provider.build(state)
tree_provider.publish_refresh(local_player_id, state)
# snapshot["nodes"] -> per-node state/cost/prerequisites/unlocked_units/unlocked_buildings/stat_modifiers
```
Tooltips:
```gdscript
var hint: Dictionary = CounterHintProvider.new().get_hint(attacker_def, target_def)
# hint["ok"], hint["multiplier"], hint["text"] (safe when CounterRules/DamageMatrix absent)
```
Cleanup on match teardown (`_exit_tree` or scene teardown): `_combat_log_provider.detach()`, `_threat_provider.detach()`, `_audio_cues.detach()` (or `EventBus.reset()` only in tests).

## Limitations

- `CounterHintProvider` adapters match the current `CounterRules.get_counter_hint(attacker, target, context = {})`, `CounterRules.get_counter_units(target, attacker_defs, context = {})` and `DamageMatrix.get_multiplier(damage_type, armor_type)` shapes; other signatures are ignored and the tag/role fallback is used.
- Hints clamp to `>= 1.0` (positive counters only); raw rule values/text are exposed as `rules_multiplier` / `rules_text`.
- `combat_hit` markers need a position in the payload; the current world hook does not publish `combat_hit` yet.
- `AudioCueService` synthesizes mono 16-bit PCM at 22050 Hz lazily; no positional `AudioStreamPlayer3D` panning (plain `AudioStreamPlayer` pool).
- `RelicGalleryProvider` currently scans 8 relics in `res://data/relics` via duck-typed fields (`relic_id`, `display_name`, `description`, `stat_modifiers|effects|bonuses`, `rarity`, `tags`, `icon_path`).
