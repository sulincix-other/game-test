# Audio Polish (Rev 28, scorecard #21)

> **Current (2026-12-28 sampled CC0 asset update):** Runtime playback now
> prefers curated CC0 WAV/OGG assets under `assets/audio/`
> (`docs/ASSET_CREDITS.md`). The procedural streams described below remain as
> the deterministic synthesized fallback (asset missing or
> `AudioCueCatalog.set_sampled_assets_enabled(false)`) and are still validated
> for waveform cleanliness. Audio tests verify sampled asset paths/formats/
> loop flags at runtime alongside the fallback synthesis measurements.

Follow-up to `audio_music.md`: objective waveform verification, full
event→cue matrix with rate limiting, positional world audio, network-match
audio parity, and pause/result duck auditing. Audio is headless-safe and
prefers sampled CC0 assets with deterministic in-memory fallback.

Owned files touched:

```text
scripts/presentation/audio/audio_cue_catalog.gd        NEW cue ids/topics/matrix/synthesis (43 cues)
scripts/presentation/audio/audio_world_bridge.gd       NEW defensive world-signal adapter + building tracking
scripts/presentation/audio/positional_audio_pool.gd    NEW AudioStreamPlayer3D pool + listener/range culling
scripts/presentation/audio/network_match_audio_controller.gd NEW network-match audio parity controller
scripts/presentation/audio/audio_cue_service.gd        rate limits, spatial routing, UI-button binding, SFX bus, pause pausing, world hooks
scripts/presentation/audio/procedural_audio_synth.gd   per-seed zero-mean noise tables, buffer measurement, PCM decode, non-finite guard
scripts/presentation/audio/music_director.gd           raw buffer render entry (finite checks)
scripts/presentation/audio/ambience_director.gd        seam crossfade on noise beds + raw buffer render entry
scripts/presentation/match/network_skirmish_match.gd   +7 lines only: creates/hosts NetworkMatchAudioController
tests/unit/test_audio_integrity.gd                     NEW measured waveform verification
tests/unit/test_audio_event_matrix.gd                  NEW matrix/orphan/rate-limit/world-hook/UI-click audit
tests/unit/test_positional_audio.gd                    NEW positional pool tests
tests/unit/test_audio_duck_audit.gd                    NEW pause/result/menu/settings duck audit
tests/integration/test_audio_network_match.gd          NEW network match parity + cleanup test
tests/unit/test_audio_cue_service.gd                   adjusted 1 existing hit test for the new hit rate limit
tools/verify_audio_integrity.gd                        NEW standalone waveform report/verifier (exit 1 on failure)
docs/integration/audio_polish.md                       this document
```

No menus, HUD, `skirmish_match.gd`, `skirmish_world.gd`, networking wire,
data, maps or core docs were edited.

---

## 1. Measured audio integrity

Run the standalone verifier (decodes every PCM stream, exits non-zero on any
failure):

```bash
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tools/verify_audio_integrity.gd
```

Current output (fresh process, Dummy driver):

| Stream | Kind | Length s | Peak | RMS dB | Seam step | Max step | Clipped | Frames |
|---|---|---|---|---|---|---|---|---|
| `music.menu_theme` | loop | 30.000 | 0.7000 | -15.7 | 0.0060 | 0.1798 | 0 | 661500 |
| `music.match_calm` | loop | 20.000 | 0.7000 | -15.2 | 0.0011 | 0.1700 | 0 | 441000 |
| `music.match_combat` | loop | 20.000 | 0.7000 | -18.8 | 0.0000 | 0.3830 | 0 | 441000 |
| `sting.victory` | one-shot | 4.200 | 0.7000 | -16.1 | 0.0000 | 0.2299 | 0 | 92610 |
| `sting.defeat` | one-shot | 4.600 | 0.7000 | -15.1 | 0.0000 | 0.1085 | 0 | 101430 |
| `sting.age_up` | one-shot | 3.400 | 0.7000 | -17.0 | 0.0000 | 0.2713 | 0 | 74970 |
| `sting.research_complete` | one-shot | 1.500 | 0.7000 | -17.0 | 0.0000 | 0.4553 | 0 | 33075 |
| `ambience.wind_birds` | loop | 16.000 | 0.7000 | -19.1 | 0.0020 | 0.5274 | 0 | 352800 |
| `ambience.water` | loop | 12.000 | 0.7000 | -19.8 | 0.0051 | 0.3823 | 0 | 264600 |
| `ambience.fire` | loop | 10.000 | 0.7000 | -16.2 | 0.0605 | 0.8403 | 0 | 220500 |

Cues: **43**, total **12.725 s**, peak **0.2869..0.7590** (≥ 0.24 headroom),
minimum RMS **0.0420**, every cue starts/ends on exact **0.0**, all
`LOOP_DISABLED`, exact frame counts matching definitions.

Verification assertions (`test_audio_integrity.gd`, 4 tests):

- All decoded samples finite; all generator float buffers
  (`MusicDirector.render_track_buffer`, `AmbienceDirector.render_bed_buffer`)
  finite (0 non-finite) and bounded.
- Zero clipped samples on every stream; music/bed peaks in 0.65..0.70;
  cues ≤ 0.81 and ≥ 0.15; audible RMS; DC bias < 0.01 for music/beds.
- Loop boundary continuity: `loop_begin = 0`, `loop_end = frame_count`,
  seam step ≤ max step **and** seam ≤ `max(0.03, 1.5 × local 64-sample
  boundary step)`; stings/cues start and end at exactly 0.0.
- Exact cue length (`frames = round(duration × 22050)`), non-silent PCM and
  deterministic re-synthesis; active MusicDirector/AmbienceDirector/AudioCue
  players reference those same verified streams.
- Headroom math: worst-case calm+combat+ambience linear sum 0.824 < 1.0;
  every single-voice cue output stays below 0.6 linear.

### Defects found and fixed

1. **Shared noise table ignored seed after first call**
   (`ProceduralAudioSynth.get_noise_table` cached one table globally): the
   first synthesized track dictated the noise texture of every later track/bed,
   causing test-order-dependent seams and breaking per-seed determinism.
   Fixed with a per-seed cache (`_noise_tables`), and each table is mean-centered
   to remove DC bias from the finite 4096-sample noise pool.
2. **Noise-bed loop seam jumps** (wind up to 0.30 step): the IIR pre-roll only
   fixed filter state, while the noise sequence at the loop end did not
   continue into the start. Fixed by rendering 50 ms past the loop end and
   crossfading the head with that continuation (`AmbienceDirector._fold_seam`).
   Wind seam 0.3003 → 0.0020, water 0.2086 → 0.0051, fire 0.1666 → 0.0605
   (the fire remainder is wrapped pop tails).
3. **Cue end clicks / non-zero endpoints**: `AudioCueService.synthesize_stream`
   had no end fade; 20+ cues ended at ±0.02..0.10. Added 3 ms fade-in / 8 ms
   fade-out ramps (and clamped gain ≤ 0.8); every cue now ends at exact 0.0.
4. **Pooled cue voices bypassed the SFX bus**: `_ensure_voices` created
   `AudioStreamPlayer` without `bus = &"SFX"` (default `Master`), so the SFX
   slider did not affect cues. Now routed to `SFX` through
   `AudioSettingsApplier.ensure_buses()`.
5. **Non-finite generator samples**: `finalize_stream` now sanitizes any
   non-finite value to 0.0 before peak normalization.
6. **SFX did not pause on menu pause**: active 2D and 3D voices now set
   `stream_paused` with `set_auto_process(false)` and restore on resume.

---

## 2. Event → cue matrix (43 cues, 43 topics)

Cue data lives in `AudioCueCatalog` (`EVENT_MATRIX` is the auditable key-event
map). `TOPIC_TO_CUE`, `SUBSCRIBED_TOPICS` and known cue ids are 1:1 (43/43/43);
`test_audio_event_matrix.gd` asserts no missing key event, no orphan cue,
non-null generator/stream/pooled player, and that every definition round-trips
to its topic.

| Key event | Source hook | Cue id | Rate limit | Spatial |
|---|---|---|---|---|
| Selection | `play_selection_changed()` / EventBus `unit_selected`; network input `selection_changed` | `cue.unit_selected` | 0.05 s | 2D |
| Order ack | `play_order_ack()` / EventBus `order_acknowledged`; network input `command_sent` | `cue.order_acknowledged` | 0.06 s | 2D |
| Building placed | EventBus `building_placed`; world `entity_spawned` (unconstructed, own) | `cue.building_placed` | 0.15 s | 3D |
| Building completed | EventBus `building_completed`; world `building_completed` (own) | `cue.building_completed` | 0.15 s | 3D |
| Building destroyed | World `entity_removed` for tracked building id; network `entity_removed` | `cue.building_destroyed` | 0.15 s | 3D |
| Unit trained | EventBus `unit_trained`; world `unit_trained` (own) | `cue.unit_trained` | 0.10 s | 3D |
| Research start | world `research_started` (own) | `cue.research_started` | 0.20 s | 2D |
| Research complete | world/EventBus `research_completed` + research jingle | `cue.research_completed` | 0.20 s | 2D |
| Age start | world `age_advance_started` (own) | `cue.age_advance_started` | 0.50 s | 2D |
| Age complete | world/EventBus `age_advanced` + age-up sting | `cue.age_advanced` | 0.50 s | 2D |
| Attack / hit | EventBus `combat_hit` + combat music intensity | `cue.combat_hit` | 0.05 s | 3D |
| Unit death | EventBus `unit_died` (wire gap: see limitations) | `cue.unit_died` | 0.08 s | 3D |
| Rout / ability cast / effect | EventBus `unit_routed`, `ability_cast`, `ability_effect` | existing cues | 0.06–0.20 s | 3D |
| Wall breach | EventBus `wall_breached` (world publishes) + combat intensity | `cue.wall_breached` | 0.25 s | 3D |
| Gate open/closed | world `gate_state_changed` (own gate, endpoint states only) | `cue.gate_changed` | 0.35 s | 3D |
| Site captured | world `capture_site_owner_changed` (own team) / EventBus `site_captured` | `cue.site_captured` | 0.30 s | 3D |
| Hero skill | world `hero_skill_used` (own) + combat intensity | `cue.hero_skill_used` | 0.15 s | 3D |
| Hero mount | world `hero_mount_changed` (own) | `cue.hero_mount` | 0.25 s | 3D |
| Hero recall | world `hero_spawned` (own) | `cue.hero_recall` | 0.50 s | 3D |
| Hero level-up | EventBus `hero_leveled_up` | `cue.hero_leveled_up` | 0.20 s | 2D |
| Feedback error | world `feedback` (error, own) / network feedback/input error | `cue.ui_deny` | 0.15 s | 2D |
| UI click | automatic binding of every `BaseButton.pressed` in tree while service active + `play_ui_click()` | `cue.ui_click` | 0.04 s | 2D |
| Pause | `set_auto_process(false)` ducks music/ambience (0.4) and pauses SFX voices | — | — | — |
| Victory / defeat | world/network result once + result sting, beds released | `cue.match_victory` / `cue.match_defeat` | one-shot | 2D |

Rate limiting: each definition carries `rate_limit` seconds enforced in
`AudioCueService.play_cue` with `get_suppressed_count(cue_id)` and
`get_cue_cooldown(cue_id)` diagnostics; `ui_deny` (0.15 s) and under-attack
(5 s) keep their previous behavior. Bursts of 10–25 identical events collapse
to one cue and the voice pool stays bounded (6 2D + 8 3D). World events are
also filtered by local player ownership (`set_local_player_id`, default 1;
network uses the local seat).

World signals hooked defensively (only when present):
`age_advanced`, `age_advance_started`, `research_started`, `research_completed`,
`building_completed`, `entity_spawned`, `entity_removed`, `unit_trained`,
`gate_state_changed`, `hero_skill_used`, `hero_mount_changed`, `hero_spawned`,
`hero_died`, `player_eliminated`, `capture_site_owner_changed`, `feedback`,
`match_ended`.

---

## 3. Positional audio (`PositionalAudioPool`)

- Owned as child `PositionalAudioPool` of `AudioCueService`; **8 pooled
  `AudioStreamPlayer3D`** voices (lazy preallocation on first use), routed to
  `SFX` bus, attenuation `ATTENUATION_INVERSE_DISTANCE`, `max_db = 3 dB`,
  `panning_strength = 0.35`.
- Listener: explicit `set_listener(Node3D)` override, otherwise the viewport's
  active `Camera3D`. If no listener exists (menus, headless unit hosts) cues
  automatically fall back to the 2D pooled voices.
- Per-cue `positional` / `max_distance` / `unit_size` live in the catalog
  (e.g. combat hit 38 m / 5 m, unit death 42 m / 6 m, building destroyed
  48 m / 7 m, wall breach 46 m / 7 m, under-attack 75 m / 8 m, campfire crackle
  22 m / 2.5 m). UI/feedback/result/selection cues remain 2D.
- Range culling: cues starting beyond `max_distance` are skipped before voice
  allocation (`get_culled_before_play`); playing voices whose listener moves
  out of range are stopped early (`get_out_of_range_stops`), and finished
  voices release their stream/null the player. Pool reuses round-robin.
- Ambient campfire: while the campfire target > 0 and a listener exists,
  `cue.campfire_crackle` plays every 1.4 s at the owned campfire (or first
  owned building) position via the 3D pool; rate-limited and culled when far.
  The 2D wind/water/fire beds remain on `AmbienceDirector`.
- Positional vs 2D summary: world impact/destruction/gate/ability/hero/campfire
  cues = 3D when a listener exists; UI, selection/order ack, music stings,
  research/age/feedback/result cues and all ambience beds = 2D/bus-scoped.
- Tests (`test_positional_audio.gd`): camera listener + attenuation/max_db/
  unit_size/panning/bus config, spatial `audio_cue` payload, rate limit,
  finish release, pool cap + round-robin reuse, far cull before play, camera
  move offscreen cleanup, explicit listener override, 2D fallback without
  listener, positional campfire timing/culling, no leaked 3D players.

---

## 4. Network match audio parity

`NetworkSkirmishMatch` now hosts `AudioController`
 (`NetworkMatchAudioController`, inserted in `_ready()` before
`_start_from_connection_state()`; only 7 lines added to the match scene
controller + `get_audio_controller()` getter). The controller:

- owns an `AudioCueService` bound to the shared `NetworkHudWorld` adapter
  (map water ambience, owned mirrored buildings → campfire bed, local seat
  ownership filter), starting MATCH music + ambience and restarting on
  `session_ready` (rematch) via `reset_for_new_match()`.
- maps server `event_received` batches to the same cues/music stings as the
  local match: `building_placed/completed/upgraded`, `entity_removed`
  (tracked building → `building_destroyed`, otherwise `unit_died`),
  `unit_trained`, `research_started/completed`, `age_advance_started/advanced`,
  `site_captured`/`capture`, `wall_breached`, `hero_skill_used`,
  `hero_mount_changed`, `hero_spawned`, `hero_died`, `player_eliminated`;
  future-proof cases for `combat_hit`/`hero_leveled_up` are present but those
  event types are not yet in the network wire list.
- plays selection/order-ack cues from `NetworkMatchInput` signals (guarded
  until the session is live so boot-time `clear_selection()` is quiet), UI
  clicks from bound HUD/overlay buttons, and throttled `ui_deny` from
  feedback/input errors.
- ducks on pause menu / settings / reconnect pause via existing match state
  polling (no extra hooks in `network_match_flow.gd`), resets pause on close.
- resolves result once from `SkirmishRoomClient.match_finished`
  (`handle_match_ended` / team fallback / terminal defeat), plays
  victory/defeat cue + sting, releases beds; rematch via `session_ready`
  resets result state and restarts.
- detaches on scene exit/free; `test_audio_network_match.gd` verifies no
  `AudioStreamPlayer`/`AudioStreamPlayer3D` leaks.
- Positions for network events are resolved from mirrored `NetworkHudEntity`
  wrappers (when present); events without a mirrored entity play as 2D.
  Events away from the active camera beyond `max_distance` are culled like
  local cues (test uses an explicit listener override near the mirrored
  entities).

### Pause / result / menu duck audit

- Pause (`set_auto_process(false)`): music `bed_gain` snaps to 0.4, ambience
  `duck_gain` 0.4, music/ambience clocks and service clock freeze, active 2D
  and 3D SFX voices set `stream_paused = true`; resume restores clocks/voices
  and ramps duck to 1.0 over 0.6 s.
- Result: victory/defeat sting stops calm+combat beds, enters RESULT, plays
  once, ignores repeat result; pause does not duck the result sting (beds
  already released); sting ends and stops cleanly.
- Menu: `MenuMusicController` owns an independent 4-player director; stopping
  it never affects a match director; calling `start_menu_music` /
  `start_match_music` on the same director stops the other layer set — no
  overlapping menu/match music; repeated starts never exceed 4 players.
- Live settings: Music/SFX/Master 0% mute their bus, 50% = -6 dB, 75% = -2.5 dB;
  2D cue voices, 3D positional voices, ambience beds and all 4 music layers
  keep their bus routing and player-level gains independent of bus faders.

---

## 5. Validation (exact commands / results)

```bash
# Import (0 parse errors)
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# Waveform verifier tool
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tools/verify_audio_integrity.gd
# -> AUDIO_INTEGRITY: PASS (7 tracks, 3 beds, 43 cues)

# Combined targeted audio + settings suites (66 tests, 0 failed)
SUITES="res://tests/unit/test_audio_cue_service.gd,res://tests/unit/test_music_director.gd,\
res://tests/unit/test_ambience_director.gd,res://tests/unit/test_audio_integrity.gd,\
res://tests/unit/test_audio_event_matrix.gd,res://tests/unit/test_positional_audio.gd,\
res://tests/unit/test_audio_duck_audit.gd,res://tests/integration/test_audio_in_match.gd,\
res://tests/integration/test_audio_network_match.gd,res://tests/unit/test_game_settings.gd,\
res://tests/unit/test_settings_menu.gd" \
  timeout 300 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
# -> SUITES: 66 tests, 0 failed

# Content validator
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tools/run_content_validation.gd
# -> RESULT: PASSED (0 error(s), 0 warning(s))

# Hygiene (run LAST)
SUITES="res://tests/unit/test_code_hygiene.gd" \
  timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
# -> SUITES: 4 tests, 1 failed — only test_script_size_budget on the
#    concurrently edited res://scripts/networking/skirmish/skirmish_room_simulation.gd
#    (1014 lines > 1000; not owned by this task). Typed/markers/discoverability
#    checks pass and all audio files are within budget (largest: audio_cue_service 920).
```

Per-suite counts in the 66-test targeted run: `test_audio_cue_service` 12,
`test_music_director` 8, `test_ambience_director` 4, `test_audio_integrity` 4,
`test_audio_event_matrix` 5, `test_positional_audio` 4,
`test_audio_duck_audit` 4, `test_audio_in_match` 5,
`test_audio_network_match` 2, `test_game_settings` 9, `test_settings_menu` 9.

Pre-existing/in-flight observation: `res://tests/integration/test_network_skirmish_match.gd`
reports 5 tests, 1 failed (`test_shared_hud_selection_commands_inspect_and_intents`,
`Expected 2, got 3`) in this concurrently edited tree; the failing assertion is
a HUD/command-intent count unrelated to audio (our only change in that scene
was hosting `NetworkMatchAudioController`; audio tests for the scene pass).

---

## 6. Limitations and lead snippets

- Verification is headless (Dummy driver); no human speaker listening pass.
  Measurements are objective PCM/threshold checks.
- Single-player selection/order-ack cues are exposed by the audio service and
  wired in the network match, but `skirmish_match.gd` is owned by the HERO-RPG
  agent and was not edited. Small safe hookup when that file is free:

```gdscript
# In SkirmishMatch._on_selection_changed(), after the _match_over guard:
if _audio_cues != null and is_instance_valid(_audio_cues):
    _audio_cues.play_selection_changed()

# After a successful local order/command dispatch (order router/input handler):
if _audio_cues != null and is_instance_valid(_audio_cues):
    _audio_cues.play_order_ack()
```

- UI click cues are auto-bound to every `BaseButton` in the scene tree while an
  `AudioCueService` is active (match HUD, pause menu, settings, network match);
  main-menu scenes only host `MenuMusicController` and do not emit UI click
  cues yet (could reuse the same binder if desired).
- Network wire lacks `unit_died` / `combat_hit` / `hero_leveled_up` event types
  (room simulation `EVENT_TYPES` has no such entries); the controller already
  maps them if they are ever added, but today network unit death cues rely on
  `entity_removed` (owner audience) and combat music intensity is driven on
  `hero_skill_used` / `wall_breached` / `entity_removed` / `hero_died` /
  `player_eliminated`. Adding those wire events would complete parity.
- Network `entity_removed` has no `def_id`/kind field; building vs unit is
  inferred from previously tracked building ids / still-alive mirror wrapper.
  If both are already gone it falls back to `cue.unit_died`.
- Positional voices are 3D one-shots; ambience beds themselves stay 2D except
  the positional campfire crackle cue. No reverb/occlusion/Doppler tuning.
- Rate limits are per cue id globally (not per entity/player); sustained
  battles collapse repeated hits into one cue per 0.05 s. `RATE_LIMIT` values
  are data-driven in `AudioCueCatalog`.
- Existing `test_audio_cue_service` was adjusted by one line (`advance(0.1)`)
  for the new `combat_hit` 0.05 s rate limit; the rate limit itself is covered
  in the new matrix test.
- No commit/push was made; working-tree only.

