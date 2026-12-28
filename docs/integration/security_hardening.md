# Security Validation Hardening (Category #14)

Date: 2026-12-28 (working tree on top of command-layer commit `c63b690` plus
active lobby/perf workstreams). No commit/push performed by this workstream.

Scope: dedicated-server/ops security surfaces not owned by concurrent
workstreams. New companion design/risk document:
`docs/SECURITY_THREAT_MODEL.md`.

## 1. Gaps found by inspection

1. **`CommandRateLimiter` unbounded state + no category matrix API.**
   `_timestamps` grew without a key cap on key/peer churn, unlike
   `ChatRateLimiter.MAX_TRACKED_PEERS`; only single-budget `allow()` existed,
   so per-peer/per-category isolation was only implicit in the bridge's two
   limiter instances and untested directly.
2. **Legacy skirmish snapshot accepted non-canonical/coerced input.**
   `SkirmishSnapshot.parse` coerced player dictionary keys through `int(key)`
   (accepting `"1"`/`1.0`/`true`), accepted `StringName` `kind`, silently
   cleaned/truncated non-canonical `def_id`/`state`/`age` ids (e.g. `"bad id!"`
   became `"badid"`), and accepted empty age/entity-state ids.
3. **Compact wire decoder had no direct payload-size cap; text reader could
   emit malformed Unicode diagnostics.** `SkirmishWireDecode.decode_payload`
   trusted payload length (assuming envelope validation happened first), and
   `SkirmishWire.ByteReader.read_text` fed arbitrary bytes (including NUL) to
   `String.chr`, logging engine Unicode errors on fuzzed/hostile tables.
4. **Room summary sanitizer coerced arbitrary values with `str()`/`int()`.**
   Non-finite floats (e.g. `max_players = NAN`) became `INT64_MIN` through
   `int(NAN)`, arbitrary non-string values were stringified, `room_id` was only
   truncated (no charset validation), `state` was not whitelisted, and
   `sanitize_settings` accepted contradictory nested `team_id` + `cycle_team`
   slot requests (rejected later semantically).
5. **Direct chat-relay callers could pass unbounded raw text.**
   `RoomChatRelay.add_message` relied on the bridge's 256-char gate; direct
   calls (or future callers) could force `ChatPolicy.sanitize_limited` to scan
   arbitrarily large whitespace strings before truncating.
6. **Display sanitizers only stripped C0/DEL controls.** C1 controls
   (U+0080–U+009F) and bidi/zero-width display-override controls
   (U+202A–U+202E, U+2066–U+2069, U+200E/U+200F) survived player/room names,
   chat text, server labels, takeover/pause labels and wire settings text.
7. **`BridgeTransportGuard.is_room_state` was too permissive.** It only checked
   `room_id` is a String and `players` is an Array; arbitrary state types/names,
   invalid room ids, >8 rows and non-dictionary rows reached client room-state
   handlers.
8. **Unreliable skirmish ack RPC had no server-side throttle.**
   `submit_skirmish_ack` is an unreliable-ordered RPC that does not use the
   lobby/match limiters; seated peers could flood `DedicatedServer` ack handler
   / simulation `handle_ack` work.
9. **Legacy duel bridge outbound snapshot validation asymmetry.**
   `DedicatedServerBridge.send_room_snapshot` validated `DuelSnapshot`/
   `SkirmishSnapshot`, but `DuelNetworkBridge.send_snapshot` and client
   `state_snapshot` emitted raw snapshot dictionaries without checking the
   `DuelSnapshot.parse` contract.
10. **`DedicatedServerConfig.sanitize()` did not bound `ready_file` for direct
    callers** (CLI parser truncated to 256; direct field assignment did not),
    and `dedicated_server.gd` exceeded the 1000-line hygiene budget after the
    ack-limiter addition (needed ≤999).
11. **No dedicated negative/fuzz regression suite** covering wire/snapshot/
    sanitizer/chat/name/room/seed/config/rate-limiter surfaces.

## 2. Production changes

| File | Change |
|---|---|
| `scripts/networking/command_rate_limiter.gd` | Bounded key table per category (`MAX_TRACKED_KEYS = 256`, oldest-key eviction), internal per-category buckets with unchanged default `allow`/`get_recent_count`/`reset`/`clear` behavior, new `DEFAULT_CATEGORY`, `allow_in_category`, `get_recent_count_in_category`, `reset_category`, `clear_category`, `get_tracked_key_count`. Non-finite clocks rejected before creating bucket/key state. |
| `scripts/networking/skirmish/skirmish_snapshot.gd` | Strict top-level `kind` type (`String` only); player dictionary keys must be `TYPE_INT` 1..8; empty `age`/entity `state` rejected; `_read_id` rejects over-64-byte or non-canonical ids instead of silently normalizing wire input (trusted builders still clean/clamp). |
| `scripts/networking/skirmish/skirmish_wire.gd` | `ByteReader.read_text` rejects bytes outside printable ASCII 32..126 instead of passing NUL/control bytes to `String.chr` (avoids malformed Unicode engine errors and rejects non-canonical table bytes earlier). |
| `scripts/networking/skirmish/skirmish_wire_decode.gd` | `decode_payload` rejects payloads > `SkirmishWire.MAX_CHUNK_BYTES * SkirmishWire.MAX_CHUNKS` (16640 B) with error `&"payload_too_large"` before reading. |
| `scripts/networking/dedicated/skirmish_bridge_sanitizer.gd` | Room summary sanitizer now: validates `room_id` lowercase/digit/`-`/`_` ≤32 and skips invalid entries in lists; whitelists room `state` (`waiting`/`in_match`/`finished` → else `waiting`); safe int/text coercion for NaN/INF/wrong-type fields; strips/rejects C1/bidi controls; rejects nested slot entries containing both `team_id` and `cycle_team`; `_bounded_text` rejects unsafe display controls. |
| `scripts/networking/dedicated/room_chat_relay.gd` | Added `ERROR_TOO_LONG = &"too_long"`; `add_message` rejects raw text beyond `ChatPolicy.is_acceptable_raw` (256) before sanitizing. Bridge behavior unchanged (already rejected before relay). |
| `scripts/networking/dedicated/room_registry.gd` | `sanitize_text` now treats C1 controls and bidi/zero-width display controls as controls (collapsed like C0/DEL) before length clamp. |
| `scripts/domain/chat/chat_policy.gd` | `sanitize_limited` control handling extended to C1 controls and bidi/zero-width display controls (same whitespace collapsing/truncation); Turkish letters and ordinary Unicode unaffected. |
| `scripts/domain/network/reconnect_policy.gd` | Shared `_sanitize_display_text` handles C1/bidi controls; pause-state `label` now sanitized (control/bidi stripped, ≤120) and rejects non-string labels instead of stringifying; names still clamp ≤24. |
| `scripts/networking/dedicated/dedicated_server_config.gd` | `sanitize_label` strips C1/bidi controls; `sanitize()` clamps `ready_file` to `MAX_ARG_LENGTH` (256) after control stripping. |
| `scripts/networking/dedicated/bridge_transport_guard.gd` | `is_room_state` validates room-id charset/length, bounded non-control String/StringName state, players array ≤ `RoomRegistry.MAX_PLAYERS_PER_ROOM` and every row is a Dictionary. |
| `scripts/networking/dedicated/dedicated_server.gd` | Added `ACK_REQUESTS_PER_SECOND = 60`, `_ack_limiter` (reset on connect/disconnect/stop, cleared in `stop_server`, exposed via `get_ack_rate_limiter()`) applied at the start of `_on_skirmish_ack_requested`; ready-file writing delegated to new `DedicatedServerReadiness` (file is now **995 lines** ≤999). |
| `scripts/networking/dedicated/dedicated_server_readiness.gd` (new) | `DedicatedServerReadiness.write_ready_file(path, port, max_rooms) -> Error`: atomic temp-file + rename ready-file publisher isolated from the server composition root; empty path no-op. |
| `scripts/networking/duel_network_bridge.gd` | `send_snapshot` and client `state_snapshot` validate `DuelSnapshot.parse(snapshot)` before emitting; invalid snapshots return `ERR_INVALID_PARAMETER` / are dropped. |
| `tests/unit/test_security_fuzz.gd` (new, 964 lines) | 8 deterministic table-driven tests (see §3). |

No gameplay balance/data changes; no server-authority weakening; existing
protocol compatibility preserved (all wire format/constants unchanged; new
validation only rejects previously malformed/non-canonical input).

## 3. New security fuzz/negative suite

`tests/unit/test_security_fuzz.gd` (pure/headless except one
`DedicatedServer` in-process ack-limiter test and ready-file temp write under
`/tmp/opencode/`), no debug prints, deterministic, <10 s:

1. `test_command_rate_limiter_category_matrix_bounds_and_validation`
   — per-peer/per-category isolation, non-finite clocks, reset/clear scopes,
   window refill, 256-key eviction per category, constructor clamps.
2. `test_skirmish_wire_envelope_and_decode_negative_corpus`
   — malformed/missing/extra/wrong-type envelopes, header mutations (magic/
   version/reserved flags/viewer/seq/chunk bounds/delta-base/winner), empty/
   truncated/trailing/oversized payloads, bad string tables (count/length/zero/
   uppercase/control), delta missing base, non-finite hostile base_state,
   deterministic byte-mutation sweep over header/payload with bounded result
   checks.
3. `test_skirmish_snapshot_strict_rejection_matrix`
   — non-canonical kind, bad top-level fields/types/ranges, string/float/bool
   player keys, oversized player/entity tables, unknown/missing/wrong-type
   player and entity fields, non-finite coords/health, non-canonical/overlong
   ids, empty age/state, boundary-valid acceptance, `parse_wire` rejects.
4. `test_skirmish_event_and_bridge_event_batch_rejections`
   — non-dict/empty/unknown-type/oversized event payloads, bad seq/tick/owner/
   id/coords/types/key sets for representative and node/hero/conversion events,
   batch cap at 16 with malformed entries skipped.
5. `test_bridge_sanitizer_settings_room_summary_and_chat_entries`
   — settings allowlist/type/seed range/non-finite time+score/slot matrix/
   contradictory team+cycle/over-key-count/unknown keys; room summary list
   caps, invalid ids skipped, state whitelist, NaN/INF/wrong-type coercion,
   control/bidi/long names; chat entries dedupe/cap/validation and chat-code
   normalization.
6. `test_chat_policy_history_and_relay_negative_corpus`
   — malformed entries/channels/text/types, NaN/INF numeric coercion, C1/bidi/
   control stripping, truncation bounds, tamper rejection via
   `is_valid_entry`, history rebuild junk/bounds, relay raw-length guard
   (`ERROR_TOO_LONG`), membership/team/system-channel rejection, history limit
   clamp, no token leakage in room state/summaries.
7. `test_names_rooms_reconnect_pause_and_transport_guard_hardening`
   — hostile names across `RoomRegistry`/config/`ReconnectPolicy`/`ChatPolicy`,
   room creation with control/C1/bidi names, token validation matrix,
   reconnect resume/replay/already-in-room/expired-token semantics, pause-state
   malformed/non-finite/control/label/size bounds, transport guard outbound
   preconditions and room-state shape matrix.
8. `test_dedicated_config_duel_bridge_ack_limiter_and_random_corpus`
   — launch-arg fallback/clamps/control names/ready-file length, readiness
   writer no-op + atomic file contents, `DuelNetworkBridge.send_snapshot`
   validation, 60/s ack throttle/refill/invalid-peer, deterministic seeded
   (1337) random wire payload/snapshot/event/chat mutation corpus with bounded
   result assertions.

## 4. Validation (exact commands and results)

All commands run from `/home/a/test/game` with
`/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script
res://tests/run_suites.gd` via `SUITES=...` (no full-batch reruns).

| Command / suites | Result |
|---|---|
| `SUITES="res://tests/unit/test_security_fuzz.gd"` | **8 tests, 0 failed (8/8 PASS)** |
| Targeted unit batch (once): `test_network_protocol`, `test_dedicated_bridge_protocol`, `test_room_registry`, `test_room_roster_settings`, `test_dedicated_server_config`, `test_chat_policy`, `test_chat_history`, `test_reconnect_policy`, `test_dedicated_room_client_seats` | **84 tests, 0 failed** |
| Targeted integration/wire batch (once): `test_chat_relay`, `test_dedicated_reconnect_flow`, `test_skirmish_room_simulation`, `test_skirmish_net_sync` | **45 tests, 1 failed** — see below |
| Failing method rerun ONLY: `SUITES="res://tests/integration/test_dedicated_reconnect_flow.gd" TEST_FILTER="test_grace_expiry_triggers_ai_takeover_and_late_resume_rejected"` | **1 test, 1 failed** (same assertion; unrelated pre-existing/stale AI damage fixture — see below) |
| Import scan: `godot --headless --path . --import` | PASS; registered `DedicatedServerReadiness` global class + `.uid` |
| Content validator: `godot --headless --path . --script res://tools/run_content_validation.gd` | **PASSED** (216 resources, 9 registries/172 entries, 0 errors, 0 warnings, 17 info) |
| Code hygiene LAST: `SUITES="res://tests/unit/test_code_hygiene.gd"` | **4 tests, 0 failed (4/4 PASS)** |

### Unrelated failure note

`test_dedicated_reconnect_flow.gd::test_grace_expiry_triggers_ai_takeover_and_late_resume_rejected`
passes every takeover/resume/validation assertion, then fails at:
`"AI-controlled slot should damage the remaining human"` (predicate waits for
`HeroState.get_current_health() < 100.0` within 1200 physics frames). The
duel heroes start with `max_health = 520.0` from `data/heroes/knight.tres` /
`crimson_knight.tres` (unchanged in HEAD, `max_health = 520.0` since
`fb61240`), and the security slice did not modify duel/AI/combat/world/map/
hero files. The filtered rerun fails identically; this is reported as an
unrelated stale/threshold fixture (or in-flight non-security behavior), not
fixed here because those files/tests are outside this workstream's ownership.

## 5. Residual risks / follow-ups

- No authentication, encryption, accounts, admin/kick/ban, per-IP throttling,
  metrics or audit logging (LAN/firewall/VPN model; see
  `docs/SECURITY_THREAT_MODEL.md` §5).
- Command codec (`SkirmishCommandCodec`/executor, now committed 33 actions)
  does not yet have a dedicated negative fuzz corpus in
  `test_security_fuzz.gd`; add follow-up cases for optional fields, boundary
  ids, request-id/sequence overflow and queue limits.
- `SkirmishInterest`/`SkirmishViewSync`/world route files were not edited
  (owned by concurrent networking/performance workstream); fog-off no-anchor
  fallback and global economy/site visibility remain documented design limits.
- `DedicatedServerBridge.submit_skirmish_ack` itself still checks only
  server-side/room-id/seq/sender>0 (not `_known_peers`), relying on
  `DedicatedServer` room membership + new ack limiter; tightening the bridge
  would require editing `dedicated_server_bridge.gd` (left out of this slice).
- Legacy duel bridge lacks request IDs; final match snapshot validation is
  client-side (`DedicatedServerBridge.send_room_match_ended` validates winner
  slot only).
- Reconnect tokens are bearer secrets in memory/unencrypted transport, not
  rotated on resume, not constant-time compared; `_expired_tokens` retained
  until room finish/close.
- No long-running protocol soak/lag-loss/8-human security soak or engine-level
  packet-size/backpressure tuning.
