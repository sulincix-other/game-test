# Multiplayer Soak, Loss/Resync & Command-Codec Security Tests

Date: 2026-12-28. Scope: close concrete test/robustness gaps for
**#28 Multiplayer E2E/soak/compatibility** and **#27 Security
privacy/anti-abuse** without gameplay/balance changes. All new tests run
headless, in-process, deterministically (no ENet subprocesses, no sleeps, no
rendering). No commit/push performed by this workstream.

## 1. New test suites

| Suite | Tests | What is covered |
|---|---|---|
| `tests/integration/test_multiplayer_8seat_soak.gd` | 4 | Real `DedicatedServer` + `RoomRegistry` + `SkirmishRoomSimulation` + `RecordingBridge` with 8 real `SkirmishRoomClient` mirrors (no ENet transport). See below. |
| `tests/integration/test_network_loss_resync.gd` | 3 | Deterministic packet loss/latency/reorder/ACK-loss/resync/chunk/truncation tests with real `SkirmishRoomClient` mirrors + `SkirmishWire`. See below. |
| `tests/unit/test_command_codec_fuzz.gd` | 5 | Table-driven negative/fuzz matrix for all 38 `SkirmishCommandCodec` actions. See below. |

### 1.1 8-seat soak (`test_multiplayer_8seat_soak.gd`)

1. `test_eight_humans_lobby_settings_chat_soak_fog_mtu_and_finish`
   - 8 human peers create/join an 8-seat room (`map_size=eight`), 9th peer
     rejected `full`; host settings updates, non-host rejection, invalid
     occupied-slot settings atomic; teams (4v4) + nations + seed applied and
     `room_updated` reaches all 8.
   - Chat: team-only delivery to team 1 only, global broadcast to all 8,
     control/bidi sanitization, empty/oversized raw rejection; chat
     entries/system notices routed through client bridges.
   - 8 human seats ready/start; `room_started` per peer with slot 1..8;
     8-peer `stop` command traffic, host floods beyond 20/s budget (single
     throttled slow-down feedback) while slot 2 still accepted (per-slot
     isolation).
   - 100 deterministic ticks (`advance_server_time(0.05)` + `sim.advance(0.05)`
     = 5 s simulated) with all 8 real mirrors ACKing through the server ack
     handler: per-viewer keyframes + deltas, every compact frame <= 1064 B
     (`SkirmishWire.MAX_FRAME_BYTES`), serialized snapshot RPC <= 1400 B MTU
     safety budget, viewer tags, mirror entity/resource state matches
     authoritative `SkirmishInterest` state and all 8 global players; fog +
     4v4 teams hide hostile entities and hidden-enemy position bytes are
     absent from viewer-1 wire frames.
   - `world._end_match(2, conquest)`: all 8 clients receive one consistent
     `match_ended` (winner slot 2, team 2), strict legacy final snapshots
     filtered to each viewer's team, global `match_ended` event delivered to
     all 8, room finished, simulation freed; leaving/disconnecting all peers
     leaves 0 rooms/simulations/pending deadlines; simulation node freed after
     `queue_free`; reconnect tokens never leaked into client-bound payloads.
2. `test_eight_seat_disconnect_resume_ai_takeover_forfeit_and_cleanup`
   - Two mid-match transport disconnects (slots 3 and 6) at 8 seats: paused,
     `pending_disconnect_count` 1→2, reserved seats/connected-peer lists,
     pause payload lists both slots, no snapshots while paused, commands
     rejected with `Match is paused.`, no forfeit on disconnect.
   - Slot 3 resumes on new peer 203 within grace: token accepted, slot rebound,
     strict fog/team-filtered legacy resume snapshot, still paused because slot
     6 pending, new peer sees pause state.
   - Grace expiry: slot 6 AI takeover; pending 0, room unpaused, 7 remaining
     humans receive `match_resumed` + `player_replaced_by_ai`; AI slot has
     peer 0 and receives no snapshot stream; old disconnected peers receive no
     new frames; connected humans receive keyframe then deltas.
   - Late token for AI-taken slot rejected `reconnect_expired`; active token
     replay rejected `invalid_token`; AI takeover persists.
   - Explicit leave/forfeit by one human while an AI slot exists: all 6
     remaining humans receive one consistent forfeit result (winner slot 1,
     team 1) with strict fog/team-filtered final snapshots; leaver/AI/old
     peers get no result; leaver gets `room_left`; simulation freed; remaining
     humans leave -> room removed; disconnect all known/stale/late peers with
     no crash/leak; token leak scan clean; simulation node freed.
3. `test_mixed_four_humans_four_ai_full_capacity_chat_limits_and_forfeit`
   - 4 humans + 4 AI at `map_size=eight`: AI slots added, humans join remaining
     seats 1/6/7/8, nations/FFA, per-peer chat rate limit isolation (peer 302
     throttled with `rate_limited`, peer 303 unaffected; window refill).
   - Ready/start with 4 AI: 8 active ids, AI slots 2-5 peerless, 60 deterministic
     ticks with AI controllers; AI slots never appear in snapshot peers; only
     human peers receive frames; frame cap respected.
   - Explicit forfeit by peer 303: remaining 3 humans receive consistent
     FFA fog-filtered final result; leaving remaining humans removes the room
     including AI seats; token leak scan clean; cleanup verified.
4. `test_skirmish_all_humans_disconnect_grace_frees_room_and_rejects_late_tokens`
   - 2-human explicit-team room on `duel` map uses skirmish sim; both humans
     disconnect -> pending 2, paused, no connected peers; grace expiry closes
     the all-AI room and frees simulation; late tokens rejected
     `invalid_token`; token leak scan clean; node freed.

### 1.2 Loss / latency / resync (`test_network_loss_resync.gd`)

1. `test_dropped_deltas_duplicates_reorder_ack_loss_and_keyframe_recovery`
   - Drops deltas seq 2/3, delivers seq 4 delta against older cached base 1;
     applies correctly and mirror converges to authoritative fog state.
   - Stale seq 3 and duplicate seq 4 ignored (`stale_frames`/`duplicate_frames`).
   - ACK loss for seq 5..7 leaves server baseline at 4 while client applies
     later deltas; reordered stale seq 6 ignored; continued ACK loss beyond
     `MAX_UNACKED_FRAMES` forces an automatic keyframe with `base_seq=0`;
     recovered ACK advances server baseline, client mirror converges.
   - ACK for a sequence evicted from the 48-entry server history forces next
     frame keyframe.
2. `test_missing_base_resync_truncated_chunks_and_trailing_bad_details_rejected`
   - Fresh client missing server-acked base receives delta -> rejects, requests
     one resync, `missing_base` stats, server throttles duplicate resync,
     next frame keyframe recovers and mirror matches world.
   - Synthetic 8-player/112-entity keyframe (multi-chunk): partial chunk,
     duplicate partial chunk, complete-but-truncated final chunk (rejected, no
     ack, state intact), full retry reassembles; chunk RPC <= MTU budget.
   - Multi-chunk delta touching all 112 entities delivered in reverse order;
     applies after last missing chunk; stale keyframe chunks/malformed envelope
     ignored; valid later keyframe recovers.
   - Strict wire rejections: oversized detail count -> `bad_details`, trailing
     byte -> `trailing_bytes`, truncated detail section -> `bad_details`.
3. `test_deterministic_latency_loss_reorder_converges_four_fog_viewers`
   - Deterministic per-seq latency/drop schedule across 4 fog viewers; drops
     frames for slot 2, produces out-of-order deliveries; final ticks flush
     without delay; all 4 real mirrors converge to final server seq, ack it,
     every accepted snapshot contains only own entities (no hidden hostiles),
     and final mirror state matches authoritative `SkirmishInterest` state.

### 1.3 Command codec 38-action negative fuzz
(`test_command_codec_fuzz.gd`)

- Asserts `action_names()`/`ACTION_FIELDS` size 38, every action has a valid
  minimal fixture, required/optional tables have no collisions/unknown keys,
  all fixture requests sanitize, bridge sanitizer accepts them, canonical output
  is idempotent, and default optional fields normalize (or are omitted when
  explicit defaults are invalid on the wire).
- For all 38 actions: every required field missing/replaced by bad type/range
  (0/negative/over-MAX ids, float/bool/string ids, empty/bad/overlong text ids,
  non-array/empty/65-item id arrays, NaN/INF/huge/wrong-type vectors, wall
  positions >64, hero bounds), every optional field negative matrix (formation
  incl. explicit empty/whitespace, queued/sprint non-bool, index -2/32/non-int,
  yaws bounds, target_id/aim_distance/force/mount-id/building_ids), unknown and
  forged keys (`player_id`, `slot`, `owner`, outcome), non-string keys,
  >`MAX_COMMAND_KEYS`, request_id bounds/types, action wrong types/control/
  overlong/unknown/missing.
- Valid boundaries and normalization: MAX_ID ids, 64-item arrays, 64-char text
  ids uppercase normalization, MAX_COORD/MAX_DIRECTION vectors, cancel index
  -1..31, all formations, wall 64 positions/64 yaws, hero delta/aim bounds,
  garrison force -1..1 and duplicate ids preserved (world dedupes).
- 2500 deterministic random mutations: no crash, every accepted result stays
  canonical and within bounds/allowlist.
- Note: duplicate ids in id arrays are intentionally accepted/preserved by the
  codec (existing `garrison_alarm` contract; world dedupes) and tested as such.

## 2. Bugs found and production fixes

| Area | Finding | Fix |
|---|---|---|
| Command codec canonicalization (real wire bug) | Strict empty-formation rejection (`c3f45dc`) made `sanitize()` non-idempotent: canonical output for `move`/`attack_move`/`patrol` included `formation: &""`, `upgrade_building` included empty `target_id`, and `hero_toggle_mount` included `hero_entity_id: 0`. Because client validation, bridge RPC and `SkirmishRoomSimulation.handle_command` each re-run the codec, valid requests for these 5 actions could be rejected on the second validation pass. | `skirmish_command_codec.gd` now omits optional default keys when they are empty/default (`formation`, `target_id`, `hero_entity_id`); `skirmish_command_executor.gd` reads those optional keys with safe defaults (`params.get(...)`). Canonical output is idempotent and strict explicit-empty wire rejection is preserved. Regression coverage: `test_command_codec_fuzz.gd` (canonical idempotence/default omission) and `test_command_layer_codec.gd`. |
| Bridge ACK sender check | `DedicatedServerBridge.submit_skirmish_ack` emitted for any positive remote sender without the known-peer gate used by other intents; `DedicatedServer._on_skirmish_ack_requested` could track unknown peers in the ack limiter. | Bridge checks `is_peer_known(sender)`; server handler also rejects unknown peers before rate limiting. `test_security_fuzz.gd` updated to assert registered peer 7 throttles/refills and unknown peer 8 is never tracked. |
| Reconnect token compare / expiry cleanup | Bearer token comparisons in `RoomRegistry` used `==` (early-exit diff) and expired-token cleanup on finish/close was untested. | Added `ReconnectPolicy.tokens_equal(a, b)` (fixed-length XOR diff) and used it in `RoomRegistry` resume/token-lookup/unique-token checks. `test_security_fuzz.gd` checks byte-position token diffs and that finishing a room clears expired tokens (`invalid_token` after finish). |

No gameplay/balance/data/HUD/world/AI/map changes. No protocol field or wire
format changes; strictness preserved.

## 3. Validation

Commands run from `/home/a/test/game` with
`/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path .` (targeted
once per suite; failing-method filter reruns only when needed):

- New suites:
  - `SUITES=res://tests/unit/test_command_codec_fuzz.gd` → **5/5 PASS**
    (fast unit run).
  - `SUITES=res://tests/integration/test_multiplayer_8seat_soak.gd` →
    **4/4 PASS**, 33 s.
  - `SUITES=res://tests/integration/test_network_loss_resync.gd` →
    **3/3 PASS**, 10 s.
- Existing net/security suites run once each after production edits:
  - Combined unit batch `SUITES=test_command_layer_codec,test_security_fuzz,test_reconnect_policy,test_room_registry`
    → **36/36 PASS** (4 + 8 + 7 + 17; `test_security_fuzz` includes new
    ack-known-peer/token-diff/token-expiry assertions).
  - `test_network_protocol` → **8/8 PASS**, 2 s.
  - `test_dedicated_bridge_protocol` → **8/8 PASS**, 2 s.
  - `test_network_match_mirror` → **8/8 PASS**, 6 s.
  - `test_repair_cancel_rules` → **4/4 PASS**, 3 s.
  - `test_garrison_alarm_network` → **2/2 PASS**, 5 s.
  - `test_dedicated_reconnect_flow` → **8/8 PASS**, 11 s.
  - `test_network_skirmish_match` → **5/5 PASS**, 21 s.
  - `test_skirmish_room_simulation` → **11/12 PASS**, 17 s. One pre-existing
    unrelated stale fixture: `test_event_codec_covers_every_type_and_rejects_malformed`
    expects `under_attack_alert` in the legacy fixture list (not edited here;
    no snapshot code changed).
  - `test_skirmish_net_sync` → **13/14 PASS**, 53 s. One pre-existing
    unrelated stale fixture: `test_extended_command_codec_matrix` base matrix
    still lists 33 actions and indexes missing `cancel_construction` (repair/
    cancel 5 actions missing from fixture; not edited here). All 38 actions
    are covered by the new `test_command_codec_fuzz.gd`.
- Validator (`tools/run_content_validation.gd`) → **PASSED 0 errors / 0
  warnings**, 4 s.
- Hygiene (`tests/unit/test_code_hygiene.gd`) run last after production
  changes → **4/4 PASS**, 2 s (all current scripts within 1000-line budget;
  new test files 983/541/548 lines).

## 4. Limits and security residuals (honest scope)

This work simulated network conditions deterministically in-process; it did
**not** exercise:

- Real multi-process ENet transport under this new 8-seat soak (existing
  manual multi-process ENet scripts `tests/multiplayer/run_dedicated_server_test.sh`,
  `run_network_skirmish_match_test.sh`, `run_skirmish_room_test.sh` remain the
  transport-level E2E coverage; not rerun here to avoid heavy/duplicate runs).
- Real WAN latency/jitter/packet loss, NAT/firewall behavior, packet
  fragmentation/reassembly at OS/ENET level, or long-duration (minutes/hours)
  soak/leak profiling. The 8-seat soak is 100 deterministic ticks (5 simulated
  seconds) and 60 ticks with 4 AI; memory/node leak checks are bounded to room
  registry/simulation lifecycle and queued node freeing.
- 8-seat human playtest, Windows/macOS runtime, hosted GitHub Actions CI, or
  export/server binary behavior; all tests are Linux headless in-process.
- Authentication, encryption, admin/kick/ban, IP/connection limits, moderation
  or audit logging, persistent accounts/tokens. Reconnect tokens remain
  in-memory bearer tokens (constant-time compared; a token rebinds one
  disconnected seat and replay while that seat is connected or after AI
  takeover is rejected; cleared on finish/close; never exposed in
  room/snapshot/summary payloads); there is no authentication layer in
  Wars of Zurna yet (LAN/firewall/VPN trust model).
- Reconnect tokens can still be replayed before first use if intercepted on an
  unencrypted transport (no TLS/DTLS); expired tokens are bounded by active
  rooms × 8 seats and cleared on room finish/close.
- Rate limits are per-peer/per-slot in-process budgets (lobby 10/s, match
  20/s, chat 3/3 s + 0.35 s gap, ack 60/s); no global ingress/connection-level
  DDoS protection or proxy-aware IP throttling.
- Loss/resync tests cover compact frame chunk loss, ACK loss, missing base,
  keyframe recovery, reordering, duplicates, truncated/trailing/bad-details
  bytes, and 4-viewer convergence; they do not test UDP-level duplicate packet
  ordering delivered by ENet channels themselves beyond the deterministic
  harness, nor every wire detail sub-mask bit combination (existing
  `test_skirmish_net_sync.gd` covers semantic extended/detail roundtrips).
