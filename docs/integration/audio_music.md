# Audio & Music Integration (Wars of Zurna)

> **Current (2026-12-28 sampled CC0 asset update):** Playback now prefers
> curated CC0 assets: 43 SFX WAVs in `assets/audio/sfx/`, 7 music OGGs in
> `assets/audio/music/` and 3 ambience OGG loops in `assets/audio/ambience/`
> (sources/licenses in `docs/ASSET_CREDITS.md`). `AudioCueService`,
> `MusicDirector` and `AmbienceDirector` load the sampled streams first,
> enforce runtime loop flags (music/ambience loops `true`; stings and cues
> non-looping) and keep the deterministic in-memory synthesis below as fallback
> when an asset is missing or sampled asset loading is disabled
> (`AudioCueCatalog.set_sampled_assets_enabled(false)`). Music beds use a true
> calm↔combat crossfade: calm gain = `LAYER_GAIN.calm * (1 - combat_mix)`.
> Sampled lengths are menu 64.0 s, calm/combat 40.0 s and stings 4.2 / 4.6 /
> 3.4 / 1.324 s; the historical tables below describe the synthesized fallback
> and earlier baseline.

> Rev 28 update: see `docs/integration/audio_polish.md` for the
> 43-cue catalog, measured seam/headroom table, positional pool and network
> match parity (measurements below are the earlier baseline).

Music, ambience and extra SFX coverage for the match and menus. Playback
prefers the curated CC0 sampled WAV/OGG assets; when an asset is unavailable
the deterministic synthesis engine renders in-memory `AudioStreamWAV`
resources (16-bit mono PCM, 22,050 Hz, peak-limited to 0.70). Headless/dedicated
runs need no audio device either way.

Owned files (this task):

```text
scripts/presentation/audio/procedural_audio_synth.gd   synthesis primitives + measurements
scripts/presentation/audio/music_track_renderer.gd     pure track renderers (menu/calm/combat/stings)
scripts/presentation/audio/music_director.gd           music catalogue + runtime state machine
scripts/presentation/audio/ambience_director.gd        wind/birds, water, campfire beds + fades
scripts/presentation/audio/menu_music_controller.gd    drop-in menu theme host
scripts/presentation/audio/audio_cue_service.gd        SFX service + music/ambience lifecycle integration
tests/unit/test_music_director.gd                      music catalogue, synthesis, state machine, buses
tests/unit/test_ambience_director.gd                   ambience synthesis, fades, buses, lifecycle
tests/unit/test_audio_cue_service.gd                   existing cue tests + new cue/world-signal tests
tests/integration/test_audio_in_match.gd               audio layer inside a real SkirmishMatch
docs/integration/audio_music.md                        this document
```

No menu, HUD, `skirmish_match.gd`, `skirmish_world.gd`, `data/**` or other
agent-owned file was edited.

---

## Tracks

| Track id | Length | Musical spec | Loop | Instrumentation / purpose |
|---|---|---|---|---|
| `music.menu_theme` | 30.000 s (12 bars, 96 BPM, D major, seed 1101) | D major progression with bell accents | `LOOP_FORWARD` | Lute, strings, organ pad, flute melody, bells; main-menu theme |
| `music.match_calm` | 20.000 s (8 bars, 96 BPM, G major, seed 2102) | `G–Em–C–D–G–Em–Am–D` | `LOOP_FORWARD` | Strings pad, lute arpeggio, low bass, flute; calm match layer |
| `music.match_combat` | 20.000 s (8 bars, 96 BPM, G major, seed 2103) | Same progression and grid as calm | `LOOP_FORWARD` | War drums, low brass pulse, ostinato strings; combat intensity layer |
| `sting.victory` | 4.200 s | Rising brass fanfare + timpani | one-shot | Victory result sting |
| `sting.defeat` | 4.600 s | Falling low brass/strings cadence | one-shot | Defeat result sting |
| `sting.age_up` | 3.400 s | Fanfare flourish | one-shot | Age-up fanfare |
| `sting.research_complete` | 1.500 s | Bright bell/strings jingle | one-shot | Research-complete jingle |

Design notes:

- `music.match_calm` and `music.match_combat` share key, tempo, bar count and
  the exact 8-bar progression `G, Em, C, D, G, Em, Am, D`, so both players can
  run continuously in lock-step and only their gains crossfade. The combat
  layer is layered, not restarted, when combat begins.
- Loops are rendered with circular mixing (release tails wrap to the start) and
  `loop_begin = 0`, `loop_end = frame_count`, giving a near-zero seam step.
- Stings use `LOOP_DISABLED`, start/end on exact zero samples with a 4 ms fade-in
  and 0.18–0.35 s fade-out, and are played on one dedicated `StingPlayer`.
- Seeds are fixed per track (humanized velocities); the same track id + seed
  reproduces byte-identical PCM. `MusicDirector.synthesize_track(id, seed)` and
  `AmbienceDirector.synthesize_bed(id, seed)` allow tests to re-render.

---

## Music state machine (`MusicDirector`)

`enum Mode { SILENT, MENU, MATCH, RESULT }` (`get_mode()`, `get_mode_name()`).

```text
SILENT --start_menu_music()--> MENU
SILENT/MENU/RESULT --start_match_music()--> MATCH
MENU/MATCH --stop_all()/detach()--> SILENT
MATCH --play_sting(victory|defeat)--> RESULT
```

- **MENU**: `MenuPlayer` loops `music.menu_theme` at `LAYER_GAIN.menu = 0.62`.
  `MenuMusicController` owns a `MusicDirector`, enables auto-processing and
  calls `start_menu_music()` on `_ready`, stopping on `_exit_tree`.
- **MATCH**: `CalmPlayer` and `CombatPlayer` both start at 0.0 s and loop.
  - Calm gain = `LAYER_GAIN.calm (0.55) * (1 - 0.35 * combat_mix) * bed_gain`.
  - Combat gain = `LAYER_GAIN.combat (0.62) * combat_mix * bed_gain`.
  - `register_combat_event(intensity)` raises the combat target (clamped 0..1)
    and resets the 6.0 s hold timer. Crossfade in: `COMBAT_FADE_IN_SECONDS = 1.6`
    linear toward the target. After the hold expires, crossfade out:
    `COMBAT_FADE_OUT_SECONDS = 4.5` linear back to zero.
  - Combat events are ignored outside `MATCH`; leaving `MATCH` clears intensity.
- **Stings**:
  - `sting.research_complete` and `sting.age_up` play in `MATCH`, immediately
    duck the beds to `STING_DUCK_GAIN = 0.35`, then ramp back to 1.0 over
    `STING_DUCK_FADE_SECONDS = 0.35` after the one-shot finishes. Re-triggering
    restarts the same player (no stacking, still 4 players total).
  - `sting.victory` / `sting.defeat` stop both match beds and enter `RESULT`.
    Re-triggering another result is ignored by `AudioCueService`.
  - Stings are never looped; `play_sting()` rejects loop tracks.
- **Pause duck**: while the owning service stops calling `advance()` (pause
  menu), `MusicDirector.set_paused(true)` snaps `bed_gain` to
  `PAUSE_DUCK_GAIN = 0.4` and freezes the mix. `set_paused(false)` ramps `bed_gain`
  back to 1.0 in `PAUSE_DUCK_FADE_SECONDS = 0.6` on subsequent advances.
- `MusicDirector` does not self-advance unless `set_auto_process(true)`; the
  `AudioCueService` keeps it on `set_auto_process(false)` and drives it from
  `AudioCueService.advance(delta)` so pausing the service freezes everything
  together.

---

## Ambience (`AmbienceDirector`)

| Bed id | Length | Seed | Loop | Character | Base gain |
|---|---|---|---|---|---|
| `ambience.wind_birds` | 16.000 s | 8101 | `LOOP_FORWARD` | Wind gust band + sparse bird chirps | 0.16 |
| `ambience.water` | 12.000 s | 8202 | `LOOP_FORWARD` | Low wave body with shoreline hiss | 0.20 |
| `ambience.fire` | 10.000 s | 8303 | `LOOP_FORWARD` | Campfire low rumble + crackle pops | 0.18 |

- All three bed players are created on `start_ambience()` and loop
  continuously; audibility is controlled by `volume_db = gain_to_db(base * level * duck)`
  with `gain_to_db(0) = -80 dB`.
- Targets fade linearly at `1 / FADE_SECONDS` per second (`FADE_SECONDS = 2.5`
  from 0 to 1); `snap_levels()` is only used on the initial match sync.
- Pause duck: pausing snaps levels to `PAUSE_DUCK_GAIN = 0.4` of effective gain
  and ramps back over `PAUSE_DUCK_FADE_SECONDS = 0.6`.
- World-driven levels (`AudioCueService` polls every `STATE_POLL_INTERVAL = 0.5 s`,
  defensive getter checks, safe with fake/partial hosts):
  - Wind: always target `1.0` while ambience is active.
  - Water: map `map_type_id` is `sea`/`island` → `1.0`; otherwise
    `MapDefinition.has_water()` (or non-empty `get_water_bounds()`) → `0.8`; else `0`.
  - Campfire: own `building.campfire` in `world.get_buildings(1)` → `1.0`;
    other owned buildings (starting settlement/town center) → `0.4`; none → `0`.

---

## Bus routing and volume controls

```text
Music:   MenuPlayer / CalmLoopPlayer / CombatLoopPlayer / StingPlayer  ->  Music bus  ->  Master
SFX:     CueVoice0..5 (pooled cues) + AmbienceDirector beds            ->  SFX bus    ->  Master
```

- **Ambience bus choice:** ambience beds are routed to the existing `SFX` bus
  (constant `AmbienceDirector.BUS_AMBIENCE = &"SFX"`) rather than `Music`. They
  are environmental sound effects, not score; they follow the SFX slider, share
  the SFX headroom, and stay at low base gains (0.16–0.20). Music players are on
  the `Music` bus (`MusicDirector.BUS_MUSIC = &"Music"`).
- Buses are created on demand by `AudioSettingsApplier`; both send to `Master`.
- Live settings: `GameSettings` keys `master_volume`, `music_volume`,
  `sfx_volume` (0–100) are applied through `GameSettings.apply_to_engine()` /
  `AudioSettingsApplier.apply_bus_volume()`. A slider at 0 mutes its bus
  (`AudioServer.is_bus_mute`), above 0 unmutes with `linear_to_db(percent/100)`.
  Master mute therefore silences music, cues and ambience together. Player-level
  gains (`volume_db`) stay independent of bus faders.
- Cue voices keep their existing pooled design (6 voices, `CueVoiceN` children).

---

## `AudioCueService` lifecycle integration

`AudioCueService` remains attached to the `EventBus` as before and now hosts the
music/ambience children without any edits to `skirmish_match.gd`:

- `_ready()`: creates `MusicDirector` (child `MusicDirector`) and
  `AmbienceDirector` (child `AmbienceDirector`) with their own auto-process
  disabled, binds defensively to the parent world
  (`get_parent().has_method("get_world")` → `has_signal` checks), snaps ambience
  to world state, starts match music + ambience when enabled.
- `_process(delta)` / `advance(delta)`: drains the existing cue voices, then
  advances music and ambience, polls the world every 0.5 s for ambience targets
  and result fallback, and decrements under-attack/deny cooldowns.
- `set_auto_process(enabled)`: `SkirmishMatch._set_menu_paused` calls this with
  `not paused`; disabling sets `MusicDirector.set_paused(true)` and
  `AmbienceDirector.set_paused(true)` (pause duck, frozen crossfades).
- `detach()`: unsubscribes `EventBus`, disconnects all world signal hooks,
  calls `detach()` on both directors and stops cue voices. `NOTIFICATION_PREDELETE`
  also detaches.
- `set_enabled(false)`: stops voices and both directors; `set_enabled(true)`
  restarts match music/ambience when in the tree.

Defensive world hooks (connected only if the signal exists):

| World signal | Effect |
|---|---|
| `age_advanced(player_id, prev, new)` | local player (id 1) → `cue.age_advanced` + `sting.age_up` |
| `research_completed(player_id, tech_id)` | local player → `cue.research_completed` + `sting.research_complete` |
| `building_completed(building)` | own building → `cue.building_completed` at building position |
| `entity_spawned(entity)` | own entity with `is_constructed() == false` → `cue.building_placed` |
| `capture_site_owner_changed(site, owner_team, cap_team)` | local team capture → `cue.site_captured` + combat intensity 0.5 |
| `feedback(player_id, message, is_error)` | local player error → throttled `cue.ui_deny` (0.15 s cooldown) |
| `hero_died` / `player_eliminated` | combat intensity 1.0 |
| `match_ended(winner_player_id)` | resolves result once: victory/defeat cue + result sting; draw stops beds |

Combat/under-attack integration through the existing `EventBus` subscriptions:

- Topics in `AudioCueService.COMBAT_TOPICS` (`combat_hit`, `ability_cast`,
  `ability_effect`, `unit_died`, `unit_routed`, `hero_leveled_up`,
  `map_event_started`, `under_attack`) call `MusicDirector.register_combat_event(1.0)`.
- A `combat_hit` payload with `attacker_id` and `target_id` is resolved through
  `world.get_entity_by_id()`; if the target belongs to player 1 and the attacker
  does not, `cue.under_attack` plays at the target position, rate-limited to
  once per `UNDER_ATTACK_COOLDOWN = 5.0 s`. Own attacks never alert.
- Result fallback: when the parent exposes `is_match_over()` /
  `get_winner_player_id()`, the 0.5 s poll resolves the result if `match_ended`
  was not observed. First result wins (`is_result_handled()`).

### Cue additions (additive; existing mapping contract preserved)

| Topic | Cue id | Length | Source |
|---|---|---|---|
| `age_advanced` | `cue.age_advanced` | 0.70 s | EventBus or world `age_advanced` |
| `research_completed` | `cue.research_completed` | 0.42 s | EventBus or world `research_completed` |
| `building_placed` | `cue.building_placed` | 0.20 s | EventBus or world `entity_spawned` (construction site) |
| `under_attack` | `cue.under_attack` | 0.50 s | EventBus or derived from `combat_hit` payload |
| `site_captured` | `cue.site_captured` | 0.50 s | EventBus or world capture signal (local team) |
| `ui_click` | `cue.ui_click` | 0.045 s | EventBus or `play_ui_click()` |
| `ui_deny` | `cue.ui_deny` | 0.16 s | EventBus, `play_ui_deny()` or local feedback errors |
| `match_victory` | `cue.match_victory` | 0.80 s | EventBus or resolved local victory |
| `match_defeat` | `cue.match_defeat` | 0.90 s | EventBus or resolved local defeat |

`TOPIC_TO_CUE`, `SUBSCRIBED_TOPICS` and the cue table remain 1:1 (32 topics / 32
cue ids); `get_known_cue_ids()` stays sorted and equal in size.

---

## Menu hookup snippets (pending lead application)

`MenuMusicController` starts the looping menu theme on `_ready` and stops it on
`_exit_tree`; nothing else is needed. No menu script was edited by this task.

`scripts/presentation/menus/main_menu.gd` — inside `_ready()` (after
`GameSettings.ensure_loaded()`):

```gdscript
	var menu_music := MenuMusicController.new()
	menu_music.name = MenuMusicController.NODE_NAME
	add_child(menu_music)
```

`scripts/presentation/menus/nation_select.gd` — inside `_ready()` (after
`_ensure_refs()`):

```gdscript
	var menu_music := MenuMusicController.new()
	menu_music.name = MenuMusicController.NODE_NAME
	add_child(menu_music)
```

`scripts/presentation/menus/server_browser.gd` — inside `_ready()` (after
`_refresh_view()`):

```gdscript
	var menu_music := MenuMusicController.new()
	menu_music.name = MenuMusicController.NODE_NAME
	add_child(menu_music)
```

(If a menu scene is re-entered without being freed, the controller sees
`get_mode() == MENU` and simply keeps the existing loop running.)

---

## Validation

Commands (Godot 4.8 stable, headless / Dummy audio driver):

```bash
# Import / class_name registration (0 parse errors)
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# Targeted suites (music + ambience + cues + settings + match integration)
SUITES="res://tests/unit/test_music_director.gd,res://tests/unit/test_ambience_director.gd,res://tests/unit/test_audio_cue_service.gd,res://tests/unit/test_game_settings.gd,res://tests/integration/test_audio_in_match.gd" \
  timeout 115 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd

# Hygiene (run last, after all script/test edits)
SUITES="res://tests/unit/test_code_hygiene.gd" \
  timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
```

Exact results:

| Run | Result |
|---|---|
| Import | Completed with no parse/import errors |
| `test_music_director.gd` | 8 tests, 0 failed |
| `test_ambience_director.gd` | 4 tests, 0 failed |
| `test_audio_cue_service.gd` | 12 tests, 0 failed (7 existing + 5 new) |
| `test_game_settings.gd` | passed inside 36-test targeted run |
| `test_audio_in_match.gd` | 5 tests, 0 failed |
| Combined targeted run | **36 tests, 0 failed**, no SCRIPT ERROR / WARNING lines |
| `test_code_hygiene.gd` (last) | **4 tests, 0 failed** |

What the tests cover:

- **Music** (`test_music_director.gd`): 7-track catalogue consistency and
  tempo/bar math, menu length in 20–40 s, calm/combat shared length/tempo/grid,
  stings non-looping, 16-bit mono 22,050 Hz in-memory streams, frame counts,
  loop spans, peak ≤ 0.70 and peak normalization ≥ 0.65, audible RMS and
  low/mid/high band energy, zero clipped samples, DC bias < 0.01, seam step
  within max sample step (loops < 0.05), zero start/end samples for stings,
  deterministic same-seed PCM and different-seed variation, full
  SILENT→MENU→MATCH→RESULT state machine, combat fade-in/hold/fade-out timing,
  intensity scaling, jingle/fanfare duck and release, re-trigger reuse,
  victory/defeat bed shutdown, pause duck snap/ramp, auto-process gating,
  Music-bus routing, live 0% music mute / 50% −6 dB / master mute, menu
  controller, and freeing a holder leaves no `AudioStreamPlayer` behind.
- **Ambience** (`test_ambience_director.gd`): 3-bed catalogue, deterministic
  loops, peak/RMS/band/seam/no-clip checks, character checks (fire low-heavy,
  water body+hiss, wind mid gust), non-loop/unknown rejection, gentle linear
  fades and target clamping, non-finite input ignored, `snap_levels()`,
  pause duck/ramp, auto-process gating, SFX bus routing and live SFX/master
  mute math, stop/detach releases streams and zeroes gains, lifecycle leak check.
- **Cues + world hooks** (`test_audio_cue_service.gd` additions): new cue
  constants/topics/definitions (≤ 1.0 s cap), director creation on `_ready`
  without a host, UI click/deny throttle, fake host/world signal drive
  (age/research stings, placed vs completed ownership filters, local-team
  capture, feedback error deny, polled campfire target, snap and fade),
  `combat_hit` under-attack derivation/position/cooldown/own-attack exclusion,
  combat layer fade-in/out from topics, auto-process clock + pause ducking,
  result once-only, poll fallback (victory/defeat), draw handling, detach
  disconnecting world signals and stopping both directors, re-enable restart.
- **Match integration** (`test_audio_in_match.gd`): real `SkirmishMatch`
  instance has `AudioCueService` with `MusicDirector`/`AmbienceDirector`
  children, correct MATCH start state, calm+combat pre-rolled playing and bus
  routing (`Music` / `SFX` → `Master`), world-derived fire/water targets,
  `open_pause_menu()`/`close_pause_menu()` toggle auto-process/paused duck and
  freeze clocks, live music mute, world signal age/research/building/feedback
  cues, stings, unit_died crossfade, `match_ended` victory result and ignored
  second result, `detach()` drops world connections/stops audio, freeing the
  match releases every player with no leaks, and `MenuMusicController` starts,
  advances, routes on `Music` and leaves no players when freed.

### Pre-existing unrelated suite observation

`res://tests/integration/test_skirmish_match.gd` currently reports
**23 tests, 18 failed** in this working tree due to concurrent content/UI work
(cost/population expectations, build bounds, selection/picking targets, HUD
tiles) — the same 18 failures appear in the pre-existing log
`/tmp/opencode/fow_suite_match.log` recorded before this audio task, and none of
the stack traces touch `scripts/presentation/audio/**`. It was not modified.

---

## Measurements (headless probe, Dummy driver)

Fresh-process synthesis timings and `ProceduralAudioSynth.measure_stream`
results (22050 Hz mono 16-bit, peak limit 0.70):

| Track | Length | Synth ms | Peak | RMS (dB) | Low / Mid / High RMS | Seam step | Max step | Loop |
|---|---|---|---|---|---|---|---|---|
| `music.menu_theme` | 30.000 s | 1769 | 0.7000 | 0.1638 (-15.7) | 0.1010 / 0.1048 / 0.0381 | 0.0060 | 0.1798 | loop |
| `music.match_calm` | 20.000 s | 1103 | 0.7000 | 0.1719 (-15.3) | 0.0963 / 0.1167 / 0.0395 | 0.0011 | 0.1685 | loop |
| `music.match_combat` | 20.000 s | 466 | 0.7000 | 0.1147 (-18.8) | 0.0828 / 0.0630 / 0.0266 | 0.0000 | 0.3762 | loop |
| `sting.victory` | 4.200 s | 155 | 0.7000 | 0.1542 (-16.2) | 0.0877 / 0.1003 / 0.0433 | 0.0000 | 0.2218 | one-shot |
| `sting.defeat` | 4.600 s | 145 | 0.7000 | 0.1809 (-14.9) | 0.1405 / 0.0958 / 0.0249 | 0.0000 | 0.1172 | one-shot |
| `sting.age_up` | 3.400 s | 112 | 0.7000 | 0.1424 (-16.9) | 0.0840 / 0.0905 / 0.0401 | 0.0000 | 0.2736 | one-shot |
| `sting.research_complete` | 1.500 s | 40 | 0.7000 | 0.1407 (-17.0) | 0.0315 / 0.0934 / 0.0693 | 0.0000 | 0.4553 | one-shot |

| Bed | Length | Synth ms | Peak | RMS (dB) | Low / Mid / High RMS | Seam step | Max step | Loop |
|---|---|---|---|---|---|---|---|---|
| `ambience.wind_birds` | 16.000 s | 157 | 0.7000 | 0.1174 (-18.6) | 0.0907 / 0.0576 / 0.0281 | 0.0162 | 0.6348 | loop |
| `ambience.water` | 12.000 s | 115 | 0.7000 | 0.0984 (-20.1) | 0.0699 / 0.0493 / 0.0322 | 0.0150 | 0.4113 | loop |
| `ambience.fire` | 10.000 s | 67 | 0.7000 | 0.1386 (-17.2) | 0.1174 / 0.0441 / 0.0433 | 0.1666 | 0.8465 | loop |

All tracks/beds: 0 clipped samples, |DC offset| < 0.01, loop seams are within
the normal per-sample step range (`seam_step <= max_step`), and stings start/end
at exactly 0.0. Total one-time cold synthesis for all 7 tracks is ~3.8 s, all 3
beds ~0.34 s (cached statically afterwards; a fresh spawn rebuilds only what is
used). Cue catalogue: 32 known cue ids.

---

## Limitations and notes

- Verification is headless only (Dummy audio driver). Synthesis correctness is
  checked objectively (PCM determinism, peak/RMS/bands, seam steps, fades, bus
  state, state machine), but no human listening pass on real speakers was done.
- Music/ambience are mono 22,050 Hz 16-bit PCM (kept in the 22–32 kHz budget);
  no positional audio for beds, no reverb, no streaming/Ogg encoding.
- Calm and combat layers are two always-running 20 s loops; if the game window
  loses focus the engine may keep audio playing while the service clock is
  paused only via the explicit pause-menu path. Drift correction is unnecessary
  because both loops share length and start together.
- `set_auto_process(false)` intentionally freezes the whole audio timeline
  (crossfades, stings and ambience fades) instead of only ducking, matching
  `SkirmishMatch` pause semantics; manual `advance()` still works.
- Under-attack detection relies on `combat_hit` payloads carrying
  `attacker_id`/`target_id` and the world exposing `get_entity_by_id()`; payloads
  without ids still drive combat music intensity but do not trigger the alert
  cue. Alerts are rate-limited to one per 5 s globally, not per building.
- World hooks bind only on `_ready()` (re-attaching the service does not
  re-bind world signals); this matches the match lifecycle where the service is
  created once per match.
- Menu music is wired via `MenuMusicController`; the three menu scripts still
  need the 3-line snippets above applied by their owner (this task did not edit
  menu files).
- Draw results (`winner_player_id <= 0`) stop match beds without playing a
  victory/defeat cue or sting.
- No commit or push was made; all changes are working-tree only.
