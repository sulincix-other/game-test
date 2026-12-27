# Skirmish network sync — fog-filtered compact snapshots (NET-SYNC)

**Status: implemented and tested (unit, integration, real ENet E2E, export smoke).**
This slice upgrades the skirmish room simulation from one unfiltered, verbose
dictionary snapshot per tick broadcast to every peer to per-viewer,
fog-respecting, compact, chunked, delta-encoded snapshots with reliable-event
audience filtering, host match options, and full extended command coverage.
Duel rooms keep their existing snapshot format and RPC semantics.

## Files

| File | Role |
|---|---|
| `scripts/networking/skirmish/skirmish_wire.gd` | Compact binary codec: envelope `{"kind":"skirmish2","v":1,"f":frame}`, 24-byte frame header, full/delta payload encoder, 10-bit-safe ULEB128 ids, 0.05 m int16 positions, 0.25 HP uint16 health, 1% construction uint8, per-frame string table, chunk splitter, strict header validation, quantization helpers. |
| `scripts/networking/skirmish/skirmish_wire_decode.gd` | Strict payload decoder: validates every length/index/value, rebuilds client-shaped state (players, entities, sites, resource upserts/removals) from a full payload or a delta payload + base state. No partial apply. |
| `scripts/networking/skirmish/skirmish_interest.gd` | Per-viewer interest/fog filter and canonical state extraction (own/allied always; enemies by fog visibility or 55 m interest radius; explored/visible resource nodes; global players/sites). |
| `scripts/networking/skirmish/skirmish_view_sync.gd` | Per-viewer sync state: keyframes, acked delta baselines, history ring, resync, chunked envelope emission, bounded resource upsert/removal/sweep streaming. |
| `scripts/networking/skirmish/skirmish_command_codec.gd` | Single strict command allowlist/normalizer shared by bridge sanitizer and simulation validation (28 actions). |
| `scripts/networking/skirmish/skirmish_command_executor.gd` | Maps normalized actions to `SkirmishWorld.request_*` public APIs (ownership check helper for `clear_rally`). |
| `scripts/networking/skirmish/skirmish_snapshot.gd` | Legacy full snapshot codec kept for resume/final results; `is_skirmish_snapshot` / `parse_wire` accept both formats; reliable event codec extended with 12 new event types. |
| `scripts/networking/skirmish/skirmish_room_simulation.gd` | Per-slot frame/event callbacks, host match options passed to `SkirmishWorld.configure`, viewer-filtered legacy snapshots (`capture_snapshot_for_slot`), ack/resync hooks, per-viewer event audience, new world signal forwarding. |
| `scripts/networking/skirmish/skirmish_room_client.gd` | Mirror applies compact full/delta frames with chunk reassembly, base lookup in a 16-state history, resource/site caches, ack sending, throttled resync requests, sync stats, and wrappers for every new command. |
| `scripts/networking/dedicated/room_roster_support.gd` | Host match-option settings (fog, start explored, auto-attack, heroes, combat morale, territory, starting age), defaults, atomic validation, summary fields, registry error text. |
| `scripts/networking/dedicated/skirmish_bridge_sanitizer.gd` | Settings wire allowlist extended for the new option keys; command sanitizer delegates to `SkirmishCommandCodec`; summaries carry `starting_age_id`/fog/heroes flags. |
| `scripts/networking/dedicated/room_registry.gd` | `get_match_options(room_id)`, `match_options` in room state. |
| `scripts/networking/dedicated/dedicated_server_bridge.gd` | `submit_skirmish_ack` (C→S unreliable_ordered), `submit_skirmish_resync` (C→S reliable), `request_skirmish_ack/resync` helpers; `send_room_snapshot` validates via `SkirmishSnapshot.parse_wire`. |
| `scripts/networking/dedicated/dedicated_server.gd` | Passes room match options into the simulation; routes per-slot envelope lists/batches; forwards ack/resync to the sender's seat; resume/forfeit/finish send viewer-filtered legacy snapshots; skirmish resume/AI-takeover requests keyframes instead of broadcasting an unfiltered snapshot. |
| `scripts/networking/dedicated/duel_room_simulation.gd` | Export fix (lead note): removed bare `free()` else-branch, uses `queue_free()`. |
| `tests/integration/test_skirmish_net_sync.gd` | 9 integration tests: codec round-trip/quantization/malformed matrix, delta/ack/keyframe/resync/client determinism, fog hidden-bytes + scout reveal + event filtering, fog-off interest culling + global sites, chunk reassembly in client, MTU budgets 2/4/8p + huge + 112-entity stress, extended command matrix, options/heroes/rally/world routing, reconnect/resume snapshot + rebind keyframe. |
| `tests/unit/test_skirmish_room_simulation.gd` | Updated to per-slot callback shapes/in-test compact mirror; age/worker cost assertions read current balance/nation data (`get_unit_cost`, `get_age_advance_cost`) so nation-specific wood/food worker cost mixes (e.g. Aurelith 15 wood + 35 food) stay valid. |
| `tests/unit/test_room_roster_settings.gd` | New match-option settings sanitize/apply/atomicity/summary test. |
| `scripts/networking/dedicated_room_client_snapshots.gd` | Pure snapshot acceptance helper for `DedicatedRoomClient`: duel (`DuelSnapshot.parse`), legacy full skirmish (`SkirmishSnapshot.parse`) and compact skirmish envelopes (`SkirmishSnapshot.parse_wire` → header summary without payload); seat bound helper `1..MatchRoster.MAX_SLOTS`. |
| `scripts/networking/dedicated_connection_state.gd` | Room context hand-off remembers/validates seats 1..8 (`has_room_context`, `remember_room` clamp to `MatchRoster.MAX_SLOTS`). |
| `scripts/networking/dedicated_room_client.gd` | Seat-agnostic room context restore (1..8), snapshot acceptance delegate, resume/reconnect seat guard 1..8, skirmish resume snapshot stored in `get_last_resume_snapshot()`, active room-context slot refresh on join/match start (969 lines). |
| `tests/unit/test_dedicated_room_client_seats.gd` | 4 tests: connection state 1–8 seat context; duel/skirmish-legacy/compact envelope acceptance; auto-reconnect + resume for slots 3 and 8 (resume snapshot stored, compact stream continues, slot 9 rejected); restore context slots 1–8 + invalid rejection + context slot refresh. |
| `tests/multiplayer/skirmish_room_runner.gd` + `run_skirmish_room_test.sh` | E2E extended: 3 real clients (alpha slot 1, beta slot 2, gamma slot 3 human ally + closed slot 4): fog hiding, hero mount, gather, compact frame budget stats, forged command rejection, ownership forgery, abrupt-disconnect auto-reconnect + fog-filtered full resume snapshot for beta (slot 2) and gamma (slot 3, `DedicatedRoomClient` resume snapshot), rate-limit burst, forfeit. |

## Interest management and fog rule

Server builds one canonical viewer state per bound human slot per snapshot tick
(`SkirmishInterest.build_state(world, roster, viewer_slot)`):

| Data | Rule |
|---|---|
| Active player economy/age/score/eliminated | Global to every viewer (all active roster players). |
| Territory capture sites (x, z, owner/capturing team, progress, contested) | Global when `territory_enabled` (never fog filtered). |
| Own + allied units/buildings | Always included (roster team id equality). |
| Enemy units/buildings — fog ON (`world.is_fog_enabled()`) | Included only while `world.is_entity_visible_to(viewer_slot, entity)` is true; hidden enemies are absent from the state, delta removal prunes previously seen enemies when they leave vision. |
| Enemy units/buildings — fog OFF | Included only within `SkirmishInterest.INTEREST_RADIUS` (55 m) of any own/allied alive entity; distant enemies are culled (spectator with no own/allied entities sees all in-fog-off state). |
| Resource nodes | Fog ON: only nodes whose position is explored or currently visible to the viewer (`is_position_explored_to`/`is_position_visible_to`). Fog OFF: all nodes, nearest-to-anchor first. Streamed as idempotent upserts/removals capped per frame (8 delta / 16 keyframe, 8 removals, 2 sweep) and swept round-robin so a lost snapshot self-heals. Never sent outside explored area. |
| Events | `GLOBAL` (match_ended, player_eliminated, site_captured, livestock_owner_changed): everyone. `OWNER` (buildings, training, research/age, heroes/skills/mount, upgrades, specialization, wall breach, conversion, entity removal): owner + allies always; enemies only when the event position is visible (fog) / within 55 m interest (fog off). `POSITION` (tree felled, animal killed): any viewer that can see the position. Enemy private outcomes (research/age/completions/training) never reach enemies; batches are ≤ 5 events per packet per viewer. |
| Viewer slot (`you`) | Frame header carries `viewer` (1..8); client rejects frames whose viewer ≠ its local slot. |

Verified at byte level: with fog on, viewer 1's serialized compact frame and
RPC payload contain none of slot 2's quantized 6-byte position triples; moving a
scout into vision reveals enemy entities in viewer 1's mirror; resource nodes
appear only after exploration and never shrink.

## Compact snapshot wire format

Envelope: `{"kind":"skirmish2","v":1,"f":PackedByteArray}` (strict: exactly 3
keys; `f` = one chunk frame, 24-byte header + ≤ 1040 payload bytes).

Header: magic `0x53`, version `1`, flags (bit0 delta, bit1 winner, bit2
territory, bits3–7 must be 0), viewer u8, seq u32, tick u32, elapsed deciseconds
u32, base_seq u32, chunk_index u8, chunk_count u8 (1..16), winner_player u8,
winner_team u8.

Assembled payload sections:
1. String table (count ≤ 64, each ≤ 64 chars `[a-z0-9._-]`, sorted unique).
2. Players: full = all active; delta = changed players only (`id, wood, stone, gold, food, score, age_idx, eliminated`).
3. Entities: full = all sorted by id; delta = adds (full entries for new/identity-changed), updates (`id + mask + changed fields` — position 6 B, health/max 4 B, state 1 B, construction 1 B), removes (ids no longer visible/alive). Mask-0 entities are omitted; positions 0.05 m int16, health 0.25 HP uint16, construction 1% uint8.
4. Resources: upsert count + node records (`id, kind_code, x/y/z, remaining, owner, carried`), removal count + ids.
5. Sites (when territory flag set): id_str_idx, owner_team, capturing_team, progress 0..100, contested, x, z.

Chunking: payloads > 1040 bytes split into chunks sharing identical header
metadata; the client reassembles by seq before applying. Every transmitted RPC
packet stays under the 1392-byte ENet MTU (measured max 1168 B for a 112-entity
8p keyframe, 204 B for its small delta).

## Delta / ack / keyframe / resync protocol

- First frame for every viewer is a FULL keyframe (`delta=false`, `base_seq=0`).
- Client sends `submit_skirmish_ack(room_id, seq)` (unreliable_ordered, channel 1) after applying a frame (legacy resume snapshots are not acked; next compact frame is a keyframe).
- Delta frames are computed against the viewer's **last acknowledged state** (`acked_seq` / `acked_state` stored in a 48-entry history ring), not against the previous sent frame. Losing intermediate frames never requires replay: one received delta from any base cached by the client (16-state history) catches it up. Frames with `seq <= last_snapshot_seq` are ignored deterministically.
- Periodic keyframe every `KEYFRAME_INTERVAL = 20` snapshots (~1 s at 20 Hz) and when unacked frames exceed 10.
- If a client receives a delta whose `base_seq` is not in its history it drops the frame, increments `missing_base`, and sends `submit_skirmish_resync(room_id)` (reliable, throttled 500 ms client / 0.1 s sim time); the server forces a FULL keyframe for that viewer.
- An ack for a sequence no longer in the server history forces the next frame to be a keyframe.
- Late join / reconnect / rebind: `rebind_slot_peer` resets that viewer's sync; `capture_snapshot_for_slot(slot)` returns a fog-filtered legacy full snapshot (validated by strict `SkirmishSnapshot.parse`, delivered via `resume_session_result`), seeds the viewer history with its seq, and the next streamed frame is a keyframe; other viewers keep streaming undisturbed.
- Final/forfeit results use viewer-filtered legacy snapshots (`capture_snapshot_for_slot`); natural match end sends each remaining human peer its own filtered final snapshot.

## Budget measurements (bytes, `var_to_bytes(["room-1", envelope])`)

Legacy full-dictionary snapshot (before): duel 2p **2944 B**, four 4p **5656 B**,
eight 8p **11108 B**, huge 8p **11088 B** (all single unfragmented RPC args
above the 1392 B MTU; 8p ~11 KB).

Compact frames measured by `test_snapshot_budget_two_four_eight_players_and_large_map`
(fog off = worst-case replication; first keyframe and subsequent delta after
ack; every case single-chunk):

| Scenario | Keyframe RPC max | Delta RPC max | Chunks | Active seats |
|---|---|---|---|---|
| 2 humans, `duel` map (`2p_duel`) | **496 B** | **232 B** | 1 | 2 |
| 2 humans + 2 AI, `four` map (`4p_four`) | **752 B** | **232 B** | 1 | 4 |
| 2 humans + 6 AI, `eight` map (`8p_eight`) | **856 B** | **236 B** | 1 | 8 |
| 2 humans + 6 AI, `huge` map (`8p_huge`) | **780 B** | **232 B** | 1 | 8 |
| Synthetic 8p × 14 entities = 112 entities + site | **1168 B** (2 chunks) | **204 B** (small delta) | 2 | 8 |

Targets: ≤ ~1200 B for 2p duel, ≤ ~1400 B for 4–8p stress → met; all chunks
bounded by `MAX_FRAME_BYTES = 1064 B` so a larger state chunks instead of
exceeding MTU. Delta RPC max includes resource upserts/sweeps for that tick.

## Host settings coverage

`RoomRosterSupport.apply_settings` (strict allowlist, atomic; invalid values
return `invalid_settings` leaving previous options intact):

| Setting key | Type / rule | Stored world option |
|---|---|---|
| `starting_age_id` | id resolving in `SkirmishContentRegistry.get_age_definition` | `starting_age_id` |
| `fog_of_war_enabled`, `fog_start_explored`, `auto_attack_enabled`, `heroes_enabled`, `combat_morale_enabled`, `territory_enabled` | strict bool | same key |
| `territory_time_limit` | int/float > 0, clamped 5..7200 s | `match_time_limit_seconds` |
| `territory_score_target` | int/float > 0, clamped 1..100000 | `score_target` |

Defaults: `starting_age_id="age.outpost"`, all bools false, time limit 900 s,
score target 600. Existing `map_size`/`size_id`/`seed`/`team_mode`/`slots`/
`add_ai`/`remove_ai`/`cycle_team` unchanged. Room state exposes
`match_options`; room summaries add `starting_age_id`, `fog_of_war_enabled`,
`heroes_enabled`. `DedicatedServer._start_room` passes
`RoomRegistry.get_match_options(room_id)` into `SkirmishRoomSimulation.configure`
→ `SkirmishWorld.configure(map, {}, match_options, roster)`.

## Command coverage (client intent → server validation → world request_*)

All commands require `request_id` 1..MAX_ID and `action`; unknown keys (incl.
`player_id`/`slot`/`owner`) are rejected; ids arrays 1..64; ids `[a-z0-9._-]{1,64}`;
vectors finite within ±1024 (±4 for directions); booleans strict; monotonic
request-id dedupe/stale detection and 20/s per-seat rate limit unchanged.

Existing: `move`, `stop`, `attack`, `gather`, `build`, `train`, `research`, `advance_age`.

Added: `build_wall_line` (1..24 positions, optional yaws ≤ 24), `upgrade_building`
(optional `target_id`, empty = primary), `specialize_worker`, `drill_worker`,
`set_rally`, `clear_rally` (ownership-checked before world clear), `assign_build`,
`work_field`, `move_livestock`, `stop_livestock`, `carry_sheep`, `embark`, `land`,
`convert`, `hero_move` (bounded `delta` 0..1, optional `look_direction`/`sprint`),
`hero_attack`, `hero_ranged_attack` (optional `aim_distance` -1..200),
`hero_skill` (optional `target_position`/`aim_direction`), `recall_hero`,
`hero_toggle_mount` (optional `hero_entity_id`).

Every action maps 1:1 to a public `SkirmishWorld.request_*` call; cost,
ownership, team, range, cooldown, age unlock and placement rules remain in the
world. Schema-invalid commands emit `"Invalid command."` without consuming the
request id; schema-valid but world-rejected commands consume the id and surface
the world feedback.

## Reliable events

Batch ≤ 5 per packet per viewer, monotonic global `seq` (gaps allowed for
filtered events), client dedupes `seq <= last_event_seq`. Types: `building_placed`,
`building_completed`, `unit_trained`, `entity_removed`, `research_started`,
`research_completed`, `age_advance_started`, `age_advanced`, `player_eliminated`,
`match_ended`, `capture` (legacy) plus new `building_upgraded`,
`worker_specialized`, `hero_spawned`, `hero_died`, `hero_skill_used`,
`hero_mount_changed`, `wall_breached`, `tree_felled`, `animal_killed`,
`livestock_owner_changed`, `site_captured`, `unit_converted`.
Audience filtering as per the interest matrix; all events are re-sanitized on
the client/bridge from the strict codec (unknown keys/bad ids/bounds rejected).

## Client mirror reconstruction (for NET-MATCH)

`SkirmishRoomClient.get_last_snapshot()` returns a legacy-shaped dictionary
plus extra keys:
`{kind:"skirmish", seq, tick, elapsed, players, entities, resources, sites,
winner_player_id, winner_team_id, you_slot}` where `entities` = units/buildings
visible to this viewer sorted by id (legacy entity fields), `resources` =
explored/streamed resource nodes sorted by id `{id, kind, x, y, z, remaining,
owner, carried}`, `sites` = global capture sites, `you_slot` = local viewer.
New helpers: `get_resource_nodes()`, `get_resource_node_count()`, `get_sites()`,
`get_viewer_slot()`, `get_sync_stats()` (`legacy_frames`, `keyframes`, `deltas`,
`chunks`, `duplicate_frames`, `stale_frames`, `missing_base`, `invalid_frames`,
`resync_requests`, `last_frame_bytes`, `max_frame_bytes`).
`get_entity_state(id)`, `get_entity_count()`, `get_player_state(id)`,
`snapshot_accepted`, `take_events()` keep their previous contracts.

## Validation and results (final run)

```bash
# Import / class cache
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import
# Unit/integration suites via SUITES=... run_suite.gd (see docs/TESTING.md)
# Skirmish E2E
SKIRMISH_TEST_PORT=47873 SKIRMISH_TEST_LOG_DIR=/tmp/opencode/skirmish_sync_run \
  timeout 110 bash tests/multiplayer/run_skirmish_room_test.sh
# Export + smoke (lead note: export precompile free() fix)
GODOT_BIN=/home/a/test/Godot_v4.8-stable_linux.x86_64 bash tools/export_dedicated_server.sh
GODOT_BIN=/home/a/test/Godot_v4.8-stable_linux.x86_64 bash tools/release_smoke.sh
```

| Check | Result |
|---|---|
| `--import` | exit 0, 0 `SCRIPT ERROR` |
| `tests/integration/test_skirmish_net_sync.gd` | `SUITES: 9 tests, 0 failed`; budget prints as table above |
| `tests/unit/test_skirmish_room_simulation.gd` | `SUITES: 12 tests, 0 failed` |
| `tests/unit/test_room_roster_settings.gd` | `SUITES: 12 tests, 0 failed` |
| `tests/unit/test_dedicated_bridge_protocol.gd` + `test_dedicated_server_config.gd` + `test_duel_room_simulation.gd` + `test_room_registry.gd` | pass (see final report) |
| `tests/integration/test_chat_relay.gd` | `SUITES: 11 tests, 0 failed` |
| `tests/integration/test_dedicated_reconnect_flow.gd` | `SUITES: 7 tests, 0 failed` (added skirmish slot 3 disconnect → resume on new peer: slot 3 preserved, fog-filtered legacy snapshot, compact keyframe stream resumes, no token leak) |
| `tests/unit/test_dedicated_room_client_seats.gd` + `test_dedicated_ui_scenes.gd` + `test_reconnect_policy.gd` + `tests/integration/test_chat_ui_wiring.gd` | `SUITES: 22 tests, 0 failed` |
| `tests/unit/test_skirmish_room_simulation.gd` + `test_room_roster_settings.gd` + `tests/integration/test_dedicated_reconnect_flow.gd` | `SUITES: 31 tests, 0 failed` |
| `run_skirmish_room_test.sh` (port 47878, 3 real clients) | `MARKER shell result PASS`; alpha `PASS checks=45` (`HERO_MOUNTED`, `SYNC keyframes=13 deltas=154 max_frame=468 resources=55`, `STATE wood=200 age=age.outpost`, `RESULT winner=1 team=1`); beta `PASS checks=50` (`FOG_HIDDEN`, `RECONNECTED seq=32`, `RATE_LIMITED`, `LEFT`); gamma slot 3 `PASS checks=23` (`FOG_HIDDEN`, `RECONNECTED seq=14`, `DONE`); 0 error lines in server/alpha/beta/gamma logs |
| `run_dedicated_server_test.sh` (47863), `run_dedicated_reconnect_test.sh` (47864, duel 1–2 seat reconnect), `run_chat_network_test.sh` (47880) | `MARKER shell result PASS` each |
| `tools/run_content_validation.gd` | `RESULT: PASSED (0 error(s), 0 warning(s))` |
| `tools/export_dedicated_server.sh` | exit 0, `BannerfallServer.x86_64` 77M, 0 `SCRIPT ERROR`/`ERROR:` |
| `tools/release_smoke.sh` | `RELEASE SMOKE PASSED` (exported client menu + skirmish + dedicated server 0 errors) |
| `tests/unit/test_code_hygiene.gd` (last) | 3/4 pass; `test_script_size_budget` flags only unowned concurrent files `scripts/presentation/match/network_skirmish_match.gd` (1031 lines) and `scripts/presentation/menus/skirmish_lobby.gd` (1013 lines) — every NET-SYNC/room-client file is under the 1000-entry budget (`dedicated_room_client.gd` 969, `dedicated_room_client_snapshots.gd` 82, `dedicated_connection_state.gd` 65). |

## Known limitations / integration notes

- **Seat-agnostic `DedicatedRoomClient` (follow-up, resolved):**
  `DedicatedRoomClient._accept_snapshot` now accepts legacy duel snapshots,
  legacy full skirmish snapshots (resume/final, stored in
  `get_last_resume_snapshot()`) and compact `"skirmish2"` envelopes (validated
  header summary via `DedicatedRoomClientSnapshots.parse`, payload bytes not
  retained; `SkirmishRoomClient` still owns chunk reassembly/delta apply).
  `restore_room_context`, `_finish_reconnect_success`, room-join/match-start
  slot handling and `DedicatedConnectionState.has_room_context/remember_room`
  now accept seats `1..MatchRoster.MAX_SLOTS` (1..8; invalid slots clamp to
  0/8 or are rejected). Duel 1–2 seat reconnect/context behavior is unchanged.
  Verified in-process (`test_dedicated_reconnect_flow.gd` slot 3
  disconnect/resume + fog-filtered snapshot) and over real ENet with a third
  headless client (`gamma`, slot 3) that drops its transport, auto-reconnects,
  stores the skirmish resume snapshot and resumes compact streaming.
- **Legacy resume/final snapshots** intentionally keep `SkirmishSnapshot.parse`
  strict format (no resource/site arrays) for backward compatibility with the
  bridge resume validator and existing result consumers; sites/resources reach
  the client through compact frames. `capture_snapshot()` (no slot) filters for
  the first bound human slot; natural finish and forfeit now use
  `capture_snapshot_for_slot` per recipient.
- **Resource nodes are a streamed mirror cache**, not part of `entities`;
  `NET-MATCH` should render them from `get_resource_nodes()`/snapshot
  `resources` and tolerate nodes arriving over the first ~1–3 s (bounded
  per-frame caps, nearest first) and disappearing/reappearing when sheep are
  carried (carried sheep drop out of `get_resource_nodes`).
- **Interpolated fields**: `elapsed` is decisecond-quantized (0.1 s), positions
  0.05 m, health 0.25 HP, construction 1%, site progress 1%. Client networking
  prediction/interpolation remains presentation-owned (`NET-MATCH`).
- **Fog-off interest radius** is a fixed 55 m constant in `SkirmishInterest`;
  large-map tuning can make it roster/map-driven later.
- **Cancel/delete building, repair, manual drop-off deliver** actions are not
  in the wire allowlist yet (world APIs exist for deliver; add when UI exposes
  them).
- **Lobby UI (`NET-LOBBY`)** can send the new settings keys
  (`starting_age_id`, `fog_of_war_enabled`, `fog_start_explored`,
  `auto_attack_enabled`, `heroes_enabled`, `combat_morale_enabled`,
  `territory_enabled`, `territory_time_limit`, `territory_score_target`) in
  `request_settings` and read them from `get_room_state()["match_options"]` /
  summary fields.
- `skirmish_room_simulation.gd` 971 lines, `skirmish_room_client.gd` 835,
  `skirmish_snapshot.gd` 577, `dedicated_server.gd` 999,
  `dedicated_server_bridge.gd` 997, `room_registry.gd` 979,
  `dedicated_room_client.gd` 969, `dedicated_connection_state.gd` 65,
  `dedicated_room_client_snapshots.gd` 82; helper splits keep every owned
  script under the 999-line budget.
- **Explicit-leave forfeit result RPC targets the winner peer only.** In a 3+
  human room, when one player leaves mid-match, `DedicatedServer._handle_leave`
  sends `room_match_ended` to the forfeit winner peer; other remaining humans
  (e.g. the leaver's ally) observe `room_updated` returning to `waiting`
  instead of a `match_finished` event. Reconnect/pause/resume and natural world
  finishes notify every connected human. Lobby/network-match UI can refresh
  from `room_updated`; a future change can send per-viewer final snapshots to
  all remaining peers on explicit leave.
