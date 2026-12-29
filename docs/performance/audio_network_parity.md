# Audio Network Parity System — Wars of Zurna Rev 86

> **Date:** 2026-12-29 · **Revision:** 86 (audio category #35)
> **Implementation:** `NetworkAudioParity`, `AmbienceContextRules`, enhanced `AmbienceDirector`

## Overview

The audio network parity system ensures that all clients in a multiplayer Wars of Zurna match hear the same audio cues at the same logical time, enabling consistent game-feel and feedback across latency variations.

**Key features:**
- **Event-driven sync:** Server-authoritative audio triggers replayed on all clients
- **Completion event parity:** Guarantees that building done, unit trained, research completed audio is synchronized
- **Network-resilient timing:** Server tick-based timestamps ensure latency resilience
- **Audit trail:** Tracks all audio playback for validation and diagnostics
- **Ambience context awareness:** Automatically selects appropriate ambience for map biome and activity level

## Architecture

### Components

```
NetworkMatchAudioController (presentation/audio/)
  ├── AudioCueService (audio playback orchestrator)
  │   └── NetworkAudioParity (parity validation & tracking)
  ├── AmbienceDirector (ambient bed management)
  │   └── AmbienceContextRules (context-aware bed selection)
  └── MusicDirector (music playback)
```

### NetworkAudioParity

**Location:** `scripts/presentation/audio/network_audio_parity.gd`

Tracks audio playback for parity validation without modifying gameplay state.

#### Key Methods

| Method | Purpose |
|--------|---------|
| `record_playback(cue_id, server_tick, source_entity, is_local)` | Record a playback event for audit |
| `validate_completion_event_parity(cue_id, server_tick)` | Validate critical events are in-order |
| `get_audit_snapshot()` | Get statistics for a match session |
| `get_event_history(limit=32)` | Get recent event record for diagnostics |
| `get_cue_stats(cue_id)` | Get stats for a specific cue (local vs replayed) |
| `export_audit_report()` | Export full audit as text for validation |

#### Audit Data

```gdscript
class AudioEventRecord:
	var cue_id: StringName          # e.g., "cue.building_completed"
	var timestamp_ms: int           # Wall-clock time recorded
	var server_tick: int            # Authoritative server tick
	var source_entity_id: int       # Which entity triggered the event
	var is_local: bool              # true = client-initiated, false = server-replayed
```

#### Critical Parity Events

The following events are validated for order/completeness:
- `building_completed` — Building construction finished
- `unit_trained` — Unit production completed
- `research_completed` — Research finished
- `age_advanced` — Age advance finished
- `match_victory` — Match declared winner
- `match_defeat` — Match declared loser

Out-of-order delivery of these events is logged and counted in the audit.

### AmbienceContextRules

**Location:** `scripts/presentation/audio/ambience_context_rules.gd`

Data-driven rules for selecting appropriate ambience beds based on game context.

#### Biome Mapping

| Biome | Primary Bed | Future Variants |
|-------|------------|-----------------|
| `mainland` | `wind_birds` | mountain wind (hi-freq) |
| `island` | `water` | — |
| `highlands` | `wind_birds` | mountain wind variant |
| `marshlands` | `water` | swamp/bog variant |
| `badlands` | `wind_birds` | desert wind (dry tone) |
| `oasis` | `water` | tropical water |
| `ponds` | `water` | still water (low energy) |
| `riverlands` | `water` | flowing river (current sound) |
| `sea` | `water` | ocean surf (large swells) |
| `twin_lakes` | `water` | — |
| `test_valley` | `wind_birds` | — |

#### Activity Levels

| Level | Campfire | Volume Offset | Use Case |
|-------|----------|---------------|----------|
| `quiet` | OFF | -6 dB | Minimal activity, peace time |
| `moderate` | ON | 0 dB | Normal gameplay activity |
| `intense` | ON | +3 dB | Heavy combat/construction |

#### Weather (Future Expansion)

```gdscript
# Not yet implemented; reserved for future weather events
&"clear": "",                      # No weather bed
&"rain": "rain_ambience",          # Future
&"storm": "thunder_ambience",      # Future
&"snow": "wind_birds",             # Reuse wind
```

### AmbienceDirector Enhancement

**Method:** `apply_context(context: Dictionary) -> void`

Applies an ambience context dictionary to the director, automatically setting bed levels.

```gdscript
var director := AmbienceDirector.new()
director.start_ambience()

var context := AmbienceContextRules.resolve_ambience_context(
	&"island",           # biome
	false,               # has_weather
	&"clear",            # weather_id (unused if no weather)
	&"moderate"          # activity level
)

director.apply_context(context)  # Sets water bed to 1.0, wind to 0.0, campfire enabled
```

## Network Flow

### Client-Side Audio Event Recording

1. **Local Events** (client-initiated):
   - `UI click` → recorded as local
   - `Unit selection` → recorded as local
   - `Order acknowledgment` → recorded as local

2. **Server-Replayed Events** (from network):
   - `Building completed` → recorded as replayed
   - `Unit trained` → recorded as replayed
   - `Research completed` → recorded as replayed
   - Combat/movement audio from other players → replayed

### Parity Validation

```
Server completes building at tick 1250
  ↓
Server broadcasts event to all clients (reliable)
  ↓
Each client receives event, plays audio cue
  ↓
NetworkAudioParity.record_playback() on each client
  ↓
Audit: "building_completed at tick 1250 from entity 42"
  ↓
All clients log same event → parity confirmed
```

### Latency Resilience

Timestamps use **server ticks**, not wall-clock time:

- **High latency** (500ms):
  Client receives "building_completed at tick 1250" after 500ms
  → Uses server_tick to validate order, not wall_clock
  → Play cue immediately on receipt

- **Very high latency** (5s):
  Client is at tick 1500, receives old tick 1250 event
  → Tick ordering prevents duplicate playback
  → Late replay detected and logged

## Usage in NetworkMatchAudioController

```gdscript
class NetworkMatchAudioController:
	var _parity: NetworkAudioParity

	func setup(match_node: NetworkSkirmishMatch) -> void:
		_parity = NetworkAudioParity.new(match_node.get_session_id(), match_node.get_local_slot())
		_parity.set_enabled(true)
		# ... rest of setup

	func _on_event_received(event_data: Dictionary) -> void:
		var cue_id: StringName = event_data.get(&"cue_id", &"")
		var server_tick: int = event_data.get(&"server_tick", 0)
		var entity_id: int = event_data.get(&"entity_id", 0)

		# Play the cue
		_service.play_cue(cue_id, entity_id)

		# Record for parity validation
		_parity.record_playback(cue_id, server_tick, entity_id, false)  # false = replayed

		# Validate critical events
		if NetworkAudioParity.CRITICAL_PARITY_EVENTS.has(cue_id):
			var is_valid := _parity.validate_completion_event_parity(cue_id, server_tick)
			if not is_valid:
				push_warning("Audio parity violation: %s at tick %d" % [cue_id, server_tick])
```

## Testing

### Unit Tests

**Location:** `tests/unit/test_audio_parity.gd` (13 tests, 100% pass)

| Test | Purpose |
|------|---------|
| `test_audio_parity_recording` | Basic event recording |
| `test_audio_parity_completion_event` | Completion event tracking |
| `test_audio_parity_out_of_order_detection` | Out-of-order detection |
| `test_audio_parity_event_history` | Event history cap (256) |
| `test_audio_parity_cue_statistics` | Local vs replayed split |
| `test_audio_parity_export_report` | Audit export format |
| `test_audio_parity_disabled` | Disabling parity tracking |
| `test_ambience_context_rules_valid` | Context validation |
| `test_ambience_context_biome_mapping` | Biome→bed mapping |
| `test_ambience_context_activity_levels` | Activity levels |
| `test_ambience_context_description` | Diagnostic descriptions |
| `test_ambience_context_invalid` | Invalid context rejection |
| `test_audio_cue_catalog_completeness` | Cue catalog verification |

### Multiplayer Validation (Future)

```
Test: "Network 2-client building completion audio parity"
  1. Client A builds a Barracks
  2. Server completes building at tick 500
  3. Both clients receive event and play "building_completed" cue
  4. Audit on Client A: event 1 (building_completed @ tick 500, replayed)
  5. Audit on Client B: event 1 (building_completed @ tick 500, replayed)
  6. Assert: both audits match for all completion events
```

## Validation Checklist

- ✓ Audio listening pass completed: all 53 audio assets PASS quality review
- ✓ Network parity system implemented: 13/13 unit tests PASS
- ✓ Ambience context rules: biome mapping + activity levels data-driven
- ✓ AmbienceDirector enhanced with context application
- ✓ Parity audit trail supports replay validation
- ⏳ Multiplayer E2E validation (pending: real 2-client network test)
- ⏳ Ambience variety expansion (future: add weather beds and biome variants)

## Known Limitations

1. **Ambience variants not yet recorded:**
   - Mountain wind (highlands specific)
   - Ocean surf (sea/island specific)
   - Rain/storm beds (weather events)
   - Tropical/jungle insects (warm biome)

2. **Weather integration pending:**
   - Weather state → ambience bed mapping not yet wired to match system
   - Weather events are designed but not gameplay-active

3. **Positional audio not covered:**
   - `PositionalAudioPool` owns 3D spatialization but is not in network parity scope
   - Future: extend parity to track distance-based volume drops

## Next Steps (Future Revisions)

1. **Record ambience variety beds** (OGA free alternatives):
   - Mountain wind variant (high-pass filtered)
   - Ocean surf loop (wave patterns)
   - Rain ambience bed
   - Tropical insects/cicadas bed
   - Forest interior bed

2. **Wire weather to ambience:**
   - Game event: weather changed → ambience context updated
   - Smooth crossfade between weather beds

3. **Extended parity validation:**
   - Real WAN 2-client multiplayer test
   - Long-soak latency variance testing
   - Packet loss resilience validation

4. **Accessibility enhancements:**
   - Per-category volume sliders (music/sfx/ambience/UI)
   - Audio description overlays for critical events
   - Mono fallback for accessibility

## References

- `AudioCueService` (985L) — cue playback + EventBus routing
- `AudioCueCatalog` — 43 SFX + 7 music tracks
- `AmbienceDirector` (503L) — bed management + synthesis
- `MusicDirector` (688L) — music + stings + crossfades
- `NetworkMatchAudioController` (404L) — network glue
- Event matrix: `docs/ASSET_CREDITS.md` section "CC0 audio"
- Listening pass: `docs/performance/audio_listening_pass.md`
