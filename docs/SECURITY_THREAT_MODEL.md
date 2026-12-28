# Wars of Zurna Security Threat Model

Status: working security baseline for the LAN-first dedicated-server prototype
(reviewed 2026-12-28 against the dedicated server, room registry, chat relay,
skirmish/duel snapshot codecs, bridge sanitizers, reconnect policy and security
regression suite).

This document follows `AGENTS.md` §7 (multiplayer authority/RPC safety) and §18
(security/privacy/operations). It is intentionally honest about what is
enforced, what is only mitigated, and what is out of scope for the current
prototype.

## 1. Scope and security objectives

**In scope**

- Dedicated headless server (`scenes/server/dedicated_server.tscn`,
  `DedicatedServer`, `DedicatedServerBridge`) and its room/lobby/chat/reconnect
  operations.
- Authoritative simulation boundaries for skirmish and legacy duel rooms
  (`SkirmishRoomSimulation`, `DuelRoomSimulation`). The command codec
  (`SkirmishCommandCodec`/executor) is validated by its own suites; its
  negative fuzz corpus is a follow-up because that area is under active
  concurrent work.
- Wire codecs and client-facing sanitizers: compact skirmish wire
  (`SkirmishWire`, `SkirmishWireDecode`), legacy skirmish snapshots/events
  (`SkirmishSnapshot`), duel snapshots (`DuelSnapshot`), interest filtering
  (`SkirmishInterest`), bridge sanitizers (`SkirmishBridgeSanitizer`), chat
  (`ChatPolicy`, `ChatHistory`, `ChatRateLimiter`, `RoomChatRelay`), reconnect
  (`ReconnectPolicy`, `RoomRegistry`), launch config (`DedicatedServerConfig`).
- Operational hygiene of the server process: input bounds, rate limits,
  logging, secrets, readiness file, and failure behavior under malformed input.

**Out of scope / explicitly not implemented**

- Accounts, authentication, identity verification, matchmaking, moderation
  tooling, encrypted transport (TLS/DTLS), or client attestation. The model is
  LAN/community-hosted; use an external firewall/VPN if exposed beyond a
  trusted network (`docs/NETWORKING.md`, `docs/DEDICATED_SERVER.md`,
  `docs/MULTIPLAYER_RECONNECT.md`).
- Host machine compromise, operating-system/Godot engine memory-safety bugs,
  supply-chain integrity, and malicious server operators against their own
  clients (client-side sanitizers are defense in depth, not a trust boundary
  replacement).

## 2. Assets

| Asset | Owner | Why it matters |
|---|---|---|
| Authoritative match state (positions, health, cooldowns, resources, construction, production, ages/tech, territory, timer, winner) | Server simulation | Cheating or corruption decides matches; clients must never write it directly. |
| Room seats, host ownership, ready state, room settings (seed/map/teams/AI/slots/options) | `RoomRegistry` / `RoomRosterSupport` | Hijacking host/settings or a seat breaks fair play. |
| Reconnect tokens and reserved seats | `RoomRegistry` / `ReconnectPolicy` | Bearer secret for a paused in-match seat; leak/hijack allows session takeover. |
| Hidden enemy positions/entities and unexplored resource nodes | Fog/vision + `SkirmishInterest` | Revealing hidden enemy bytes is an information leak/cheat. |
| Chat messages/history (global/team/system) | `RoomChatRelay` / `ChatPolicy` | Team chat privacy, abuse/rate-limit, injection/display spoofing. |
| Server availability (CPU/memory/bandwidth/ENet listener) | Dedicated server | Flooding RPCs, huge payloads, or unbounded state growth can DoS matches. |
| Server logs/readiness file/launch config | `DedicatedServer` / `DedicatedServerConfig` | Operational secrets (tokens), path injection into ready-file writes, log spam. |

## 3. Trust boundaries and data flow

```
Untrusted client peer (ENet)
   │  RPCs over UDP (no encryption/auth; peer id = transport identity)
   ▼
DedicatedServerBridge (/root/DedicatedServer/Bridge)
   │  - sender = multiplayer.get_remote_sender_id()
   │  - known-peer check + lobby/match CommandRateLimiter
   │  - type/length/shape gates + SkirmishBridgeSanitizer
   ▼
DedicatedServer handlers ──► RoomRegistry / RoomRosterSupport (lobby, chat, reconnect)
   │                         └─► RoomChatRelay / ChatHistory / ChatRateLimiter
   └──► SkirmishRoomSimulation / DuelRoomSimulation (authoritative world)
           └─► per-viewer SkirmishInterest + SkirmishWire/SkirmishSnapshot/DuelSnapshot
                   ▼
             Outbound authority RPCs to clients (client re-sanitizes/parses)
```

Trust assumptions:

1. **Server is authoritative.** Client RPCs are intents (`submit_move`,
   `submit_attack`, `submit_room_settings`, `submit_skirmish_command`,
   `submit_chat`, `submit_resume_session`, ...). Clients never submit health,
   damage, resources, ownership, results, positions as final state, or completed
   production/construction.
2. **Transport peer id is the only authentication primitive.** The bridge
   always derives sender identity from `multiplayer.get_remote_sender_id()`;
   payloads may not claim a different peer/slot/owner. There is no
   account/password/device identity beyond the ENet connection.
3. **Clients are untrusted input sources; the server is trusted by clients.**
   Authority-only server→client RPCs are rejected on the server side
   (`is_server_side()` guards). Clients still parse/sanitize
   server-authored payloads defensively (corrupted/malicious server or future
   relay), but transport encryption/authentication is absent.
4. **The host OS/firewall protects UDP exposure.** The application does not
   provide account bans, per-IP rate limits, or DDoS protection.

## 4. Attack surfaces and existing controls

### 4.1 Dedicated server RPC boundary (`DedicatedServerBridge`)

- **Sender authentication:** every client→server handler routes through
  `_accept_lobby_request()` / `_accept_match_request()` (server-side check,
  `get_remote_sender_id()`, rejects `<= 0` and `SERVER_PEER_ID == 1`, requires
  `_known_peers` registration via `register_peer`). `submit_chat`,
  `submit_skirmish_ack` and `submit_skirmish_resync` have explicit equivalents;
  server membership/room checks happen again in `DedicatedServer`.
- **Rate limits (per peer, sliding 1 s window):**
  - Lobby RPCs: `_lobby_limiter = CommandRateLimiter.new(10, 1.0)`.
  - Match/command RPCs: `_match_limiter = CommandRateLimiter.new(20, 1.0)`.
  - Chat: `ChatRateLimiter` (3 messages / 3 s + 0.35 s minimum interval,
    bounded 256 tracked peers; every chat request counts before validation).
  - Unreliable skirmish acks: `DedicatedServer._ack_limiter =
    CommandRateLimiter.new(60, 1.0)` (new; applies before room/simulation
    lookups, reset on connect/disconnect/stop).
  - Rate-limit rejection notices are throttled per peer
    (`RATE_NOTICE_INTERVAL_MS = 1000`) so rejection feedback cannot amplify a
    flood. Simulation-level per-slot command budgets, request-id dedupe/stale
    checks and resync cooldowns add second-layer limits.
- **Shape/length gates before signals:**
  - `submit_hello`: display name length ≤ `MAX_NAME_INPUT_LENGTH` (128) then
    `sanitize_display_name` → `RoomRegistry.sanitize_text(..., 24, "Player")`.
  - `submit_create_room`: room name payload ≤ `MAX_ROOM_NAME_INPUT_LENGTH`
    (128), sanitized/clamped to 32 in `RoomRegistry.create_room` (default
    `"Room <n>"`; control-only names rejected as `invalid_name`).
  - `submit_join_room`/ack/resync: room id validated by
    `DedicatedServerBridge.is_valid_room_id` (1–32 chars, lowercase a–z, 0–9,
    `-`, `_`).
  - `submit_room_settings`: `SkirmishBridgeSanitizer.sanitize_settings`
    allowlist (`MAX_SETTINGS_KEYS = 16`, `MAX_SETTINGS_TEXT = 32`,
    `MAX_SLOTS_KEYS = 8`, `MAX_SLOT_FIELDS = 8`; rejects unknown keys, duplicate
    string/stringname keys, wrong types, out-of-range `seed` beyond
    `MatchRoster.MAX_SEED`, non-finite/negative time limits, non-finite/
    non-positive score targets, bad slot indices/fields, and contradictory
    `team_id` + `cycle_team` slot requests). Semantic validation then runs
    host-only/not-in-match in `RoomRegistry.apply_room_settings` via
    `RoomRosterSupport.apply_settings` on a duplicated roster candidate
    (atomic accept/reject).
  - `submit_chat`: channel `String`/`StringName` ≤ `MAX_CHAT_CHANNEL_LENGTH`
    (16), text `String` ≤ `ChatPolicy.MAX_RAW_LENGTH` (256); malformed payload
    is rejected as `invalid_payload` before signals. Raw length is re-checked
    in `RoomChatRelay.add_message` (`ERROR_TOO_LONG`) for direct/non-RPC
    callers.
  - `submit_move`: finite vector with `|coord| <= 1024`
    (`is_bounded_vector`); `submit_attack`: target slot 1..2.
  - `submit_skirmish_command`: `SkirmishBridgeSanitizer.sanitize_command`
    delegates to the strict action allowlist codec (see §4.4).
- **Outbound transport guards:** `BridgeTransportGuard.check_outbound` verifies
  node in tree, live multiplayer peer, server side, valid non-server peer id,
  known peer, and connected ENet peer before `rpc_id` (avoids engine errors and
  sending to stale/unknown peers). `BridgeTransportGuard.is_room_state` now
  validates room id, bounded non-control state name and ≤8 dictionary player
  rows before clients accept lobby state RPCs.

### 4.2 Lobby, rooms, names, settings (`RoomRegistry` / `RoomRosterSupport`)

- **Room lifecycle invariants:** `create_room`/`join_room` validate peer > 0,
  already-in-room, max rooms/capacity, room state (`room_in_match` blocks
  mid-match joins), and map roster slots; `leave_room` during match forfeits to
  the remaining human; empty connected-human rooms are removed.
- **Host-only settings:** `apply_room_settings` requires room membership,
  non-`in_match` state and `peer_id == host_peer_id`; `host_peer_id` migrates
  on leave/disconnect/AI takeover. `RoomRosterSupport.apply_settings` checks
  every key against an allowlist, bounds `slot` count/fields, validates map
  size/type aliases, seed, team mode, nations, slot kinds, AI add/remove and
  team cycling before committing.
- **Public state minimization:** `get_room_state` rebuilds copies with
  `peer_id`, `name`, `slot`, `ready`, `connected`, `is_ai`, roster/match
  options and metadata only; it omits `reconnect_token`, `chat_history` and
  `chat_roster`. `get_room_summaries` exposes lobby rows with sanitized room
  names/player names and no peer ids or tokens.
- **Display sanitizing:** `RoomRegistry.sanitize_text` strips C0/C1/DEL
  controls plus bidi/zero-width display controls (`U+202A..202E`,
  `U+2066..2069`, `U+200E/200F`), collapses whitespace, trims and clamps to
  the caller budget. `ChatPolicy`, `DedicatedServerConfig.sanitize_label`,
  `ReconnectPolicy._sanitize_display_text` and
  `SkirmishBridgeSanitizer._bounded_text` apply the same control/bidi policy
  (wire settings reject such text; display names strip it).
- **Launch config:** `DedicatedServerConfig.from_user_args`/`sanitize` clamp
  port 1024–65535, max rooms 1–64, max players 2–8, labels to 32 chars with
  fallback, reconnect grace 5–300 s (non-finite/non-positive → 60 s by
  `ReconnectPolicy.sanitize_grace_seconds`), and truncate `ready_file` to
  `MAX_ARG_LENGTH` (256) after control stripping. Unknown flags fall back to
  defaults. `ready_file` remains an operator-supplied local path (path
  traversal is not a remote input; see residual risks).

### 4.3 Chat relay (`DedicatedServerBridge` → `DedicatedServer` → `RoomRegistry` → `RoomChatRelay`)

- **Ingress validation:** `submit_chat(channel, text)` checks server side,
  known sender, channel type/length, and `ChatPolicy.is_acceptable_raw(text)`
  (≤ `MAX_RAW_LENGTH` 256) before emitting; malformed/oversized requests count
  as rejected payloads and do not reach the relay.
- **Server authority:** `DedicatedServer._on_chat_requested` requires known
  peer + seated room, runs `ChatRateLimiter.try_consume(peer_id, _clock_ms)`
  before validation (every invalid/empty/team-denied request consumes budget),
  then calls `RoomRegistry.add_chat_message`, which requires the sender to be a
  seated, connected, non-AI member of that exact room.
- **Message rules:** `ChatPolicy.normalize_channel` only accepts
  global/team aliases (and `system` for server-authored entries); client
  `submit_chat` cannot create system lines (`validate_message` rejects
  `system` as `invalid_channel`); team channel requires
  `RoomRegistry.has_team_ally(peer_id)` otherwise `no_team`. Text/name are
  sanitized (C0/C1/DEL + bidi/zero-width controls collapsed/removed, whitespace
  collapsed) and bounded to `MAX_MESSAGE_LENGTH` 160 / `MAX_NAME_LENGTH` 24;
  `make_entry` clamps ids/slots/team/timestamps non-negative and rejects empty
  text/team without positive team id.
- **Storage/replication bounds:** `ChatHistory` ring holds at most
  `MAX_HISTORY_ENTRIES` 60 entries and accepts at most `MAX_RAW_ENTRIES` 240
  raw array entries per merge; ids dedupe; `next_id` is clamped to
  `MAX_NEXT_ID`. `RoomChatRelay.add_message` rejects raw text over
  `ChatPolicy.is_acceptable_raw` with `ERROR_TOO_LONG` before sanitizing
  (protects direct/non-RPC callers from large-input CPU work).
- **Receiver filtering:** `RoomChatRelay.history_for` and `recipients_for`
  deliver team lines only to matching team ids and team-scoped system lines
  only to that team; `limit` is clamped `1..MAX_HISTORY_ENTRIES`. Chat history
  is never part of `RoomRegistry.get_room_state()` or room summaries
  (`get_room_state` rebuilds a whitelisted copy). `RoomRegistry.get_chat_history_for`
  only returns history for the peer's own current room.
- **Client-side defense:** `DedicatedServerBridge` authority chat RPCs
  re-sanitize entries via `SkirmishBridgeSanitizer.sanitize_chat_entries`
  (skips non-dictionaries/invalid entries, dedupes positive ids, caps at 60)
  and normalize notice codes to lowercase `a-z_` ≤32 chars.

### 4.4 Command intents and simulation authority

- **Ingress:** `submit_skirmish_command` requires known peer + match rate limit
  (20/s), then `SkirmishBridgeSanitizer.sanitize_command` delegates to
  `SkirmishCommandCodec.sanitize` (strict action allowlist / required +
  optional key schema / finite bounded vectors / entity-type ownership handled
  in the authoritative executor). Legacy duel `submit_move`/`submit_stop`/
  `submit_attack` use the same known-peer/match-limiter gate and bounded
  vector/target-slot checks (`DuelNetworkBridge` mirrors these gates for the
  retained legacy bridge).
- **Routing:** `DedicatedServer._on_skirmish_command_requested` requires known
  peer, room membership, room state `in_match`, a `SkirmishRoomSimulation`, and
  maps peer→slot via `simulation.get_slot_for_peer(peer_id)` before
  `handle_command(slot, request)`; clients cannot submit slot/owner/player ids.
  `DuelRoomSimulation` routes through `_route_match_intent` similarly.
- **Simulation layer:** request IDs are monotonic per slot, duplicates ignored,
  stale IDs rejected, and per-slot command budgets/throttled feedback are
  enforced in `SkirmishRoomSimulation`/`DuelRoomSimulation`; world/combat/
  economy/territory logic runs only on the authoritative simulation.
- **Follow-up:** negative fuzz corpus for the command codec/executor itself is
  outside this security slice's owned files; existing codec suites cover the
  allowlist and malformed matrices. Add a dedicated codec/executor fuzz suite
  in a follow-up.

### 4.5 Snapshots, compact wire, events, and interest filtering

- **Legacy skirmish snapshot (`SkirmishSnapshot.parse`)**: exact top-level key
  set (8 keys), `kind` must be canonical `String` `"skirmish"`, `seq` 1..MAX_ID,
  `tick` 0..MAX_ID, finite `elapsed` ≤ `MAX_ELAPSED`, winner fields 0..8,
  player table 1..8 with canonical integer keys 1..8, exact 7-field player rows
  (stats 0..`MAX_STAT`, canonical non-empty age id ≤64, bool eliminated),
  entities array ≤512 with exact 11-key rows, unique positive ids, canonical
  def/state ids, owner 0..8, finite coordinates within ±1024, finite health
  `0..max_health ≤ MAX_HEALTH`, construction 0..1. Non-canonical ids are
  rejected rather than silently normalized for wire input.
- **Reliable events (`SkirmishSnapshot.sanitize_event`)**: dictionary with
  ≤ `EVENT_MAX_KEYS` (10), seq 1..MAX_ID, tick ≥0, type in the 26-entry
  `EVENT_TYPES` allowlist, exact per-type key allowlist, bounded ids/owners/
  teams/coords (finite), bool type checks; unknown types/keys rejected.
  `SkirmishBridgeSanitizer.sanitize_events` skips invalid entries and caps a
  batch at `MAX_EVENTS_PER_PACKET` (16).
- **Compact skirmish wire (`SkirmishWire.validate_envelope`)**:
  exact envelope keys `{kind:"skirmish2", v:1, f:PackedByteArray}`, frame size
  `HEADER_BYTES..MAX_FRAME_BYTES` (24..1064), magic/version, reserved flag bits
  rejected, viewer 0..8, seq 1..MAX_ID, tick/elapsed/base_seq/winner bounds,
  delta requires `1 <= base_seq < seq`, non-delta requires base_seq 0, chunk
  count 1..`MAX_CHUNKS` (16) and index < count, winner flag consistency.
  `SkirmishWireDecode.decode_payload` re-validates every payload section:
  bounded string table (≤64 entries, each 1..64 printable ASCII canonical
  lowercase id text; `ByteReader.read_text` now rejects control/NUL/non-ASCII
  bytes before `String.chr` to avoid malformed-Unicode handling), players/
  entities/updates/removals/resources/sites counts/ids/duplicates/masks,
  extended player/hero meta bounds, trailing-bytes rejection, delta base
  requirement, and payload size cap `MAX_CHUNK_BYTES * MAX_CHUNKS` (16640 B).
  `SkirmishWire.quantize_*`/`q_to_*` clamp and handle non-finite inputs.
- **Duel snapshot (`DuelSnapshot.parse`)**: exactly `seq` + `heroes`, seq
  0..MAX_SEQ, exactly two hero entries for slots 1/2 (distinct, no extras),
  finite bounded position/yaw/health, health non-negative and ≤ provided
  `max_health_by_slot` when supplied. `DuelNetworkBridge.send_snapshot` and its
  client `state_snapshot` RPC now validate this contract before emitting;
  `DedicatedServerBridge.send_room_snapshot` already validates duel or compact
  skirmish envelopes before RPC.
- **Fog/interest (`SkirmishInterest`)**: per-viewer `build_state` always
  includes active player economy/age/score/eliminated rows and territory sites
  (design choice / public scoreboard data); own/allied alive entities are
  always included; with fog on enemy entities require
  `world.is_entity_visible_to(viewer_slot, entity)`; resources require
  `is_position_explored_to`; with fog off enemy entities outside
  `INTEREST_RADIUS` (55 m) of any own/allied anchor are culled. `SkirmishWire`
  encodes only that filtered state per viewer, so hidden enemies are absent
  from bytes, not merely hidden by UI.

### 4.6 Reconnect, takeover, and pause state

- **Tokens:** generated server-side via `ReconnectPolicy.make_token(rng)` (32
  lowercase hex chars from RNG bytes; `RandomNumberGenerator.randomize()` in
  `RoomRegistry`), checked by `ReconnectPolicy.is_valid_token` (exact length 32,
  lowercase hex only—uppercase, control chars, whitespace, short/long rejected).
  Delivered once via reliable `session_token` RPC; `RoomRegistry.get_room_state`
  and summaries never expose them. Tokens live only in server memory and are
  lost on restart.
- **Seat reservation/resume:** transport disconnect mid-match
  (`DedicatedServer._handle_match_disconnect` → `RoomRegistry.mark_disconnected`)
  marks the human disconnected, keeps seat/slot/token, pauses the simulation,
  and starts a deadline on the authoritative server clock
  (`advance_server_time`, `ReconnectPolicy.deadline_ms`). `resume_session`
  requires valid token, new peer >0 and not already in `_peer_room`, targets
  only a disconnected non-AI seat whose room is `in_match`, rebinds peer and
  optionally sanitizes display name. Replay against an already connected seat
  fails closed (`already_in_room`/`invalid_token` as appropriate). Resume is
  lobby-rate-limited at the bridge and allowed from any connected peer
  (including a fresh connection after drop).
- **AI takeover/expiry:** on deadline expiry `DedicatedServer._apply_ai_takeover`
  → `RoomRegistry.apply_ai_takeover` clears the token, renames the seat via
  `ReconnectPolicy.takeover_name` (`AI · <name>`), opens the AI seat through
  `DuelAiController`/skirmish AI, transfers host ownership, and records the
  expired token in `_expired_tokens` so late resumes get `reconnect_expired`
  while the room is still `in_match` (and `not_found` once no longer in match).
  `finish_match`/`close_room` clear expired-token bookkeeping for the room.
- **Pause state:** `ReconnectPolicy.build_pause_state` sorts/caps ≤
  `MAX_PAUSE_PLAYERS` (8), clamps slots, sanitizes names (≤24);
  `sanitize_pause_state` defensively rebuilds untrusted payloads with clamped
  ints/remaining ms, default grace, sanitized label ≤120 and non-control/bidi
  display text; bridge sends sanitized pause payloads too.

### 4.7 Secrets, logs, readiness, and operations

- **Secrets:** the only per-session secret is the reconnect token; no
  passwords/API keys/credentials are stored in the repo or config. Server
  verbose logging (`printerr("[dedicated] ...")`) logs peer ids, room ids,
  slots, sanitized names, settings/move summaries and result slots; it does
  **not** log reconnect tokens, chat message contents, or client addresses
  (verified by inspection of `dedicated_server.gd` log statements). ENet/OS
  may log transport-level events under engine debug settings, not controlled
  here.
- **Readiness file:** `DedicatedServerReadiness.write_ready_file` writes
  `ready port=<p> max_rooms=<n>\n` via temp-file + rename after bind; path and
  numeric values come from already-sanitized `DedicatedServerConfig`
  (`ready_file` ≤256 chars, port/rooms clamped). It logs path/error context on
  failure but does not include tokens.
- **Process bounds:** `DedicatedServerConfig` clamps rooms 1–64, players per
  room 2–8, ENet max clients = `max_rooms * max_players_per_room + 16`
  (`EXTRA_LOBBY_SLOTS`), label lengths 32, grace 5–300 s.
  `CommandRateLimiter` now bounds each category to `MAX_TRACKED_KEYS` (256)
  keys with oldest-key eviction (previously unbounded dictionary growth on key
  churn) and supports independent category budgets via
  `allow_in_category`/`get_recent_count_in_category`/`reset_category`;
  `ChatRateLimiter` already bounds 256 peers. `DedicatedServer` resets per-peer
  rate-limit state on connect/disconnect/stop.

## 5. Residual risks and explicit limits

1. **No authentication or transport encryption.** Any peer that can reach the
   UDP port can connect, choose a display name, create/join rooms, send chat
   and intents within rate limits. Reconnect tokens are bearer secrets sent
   unencrypted on the ENet connection and are not bound to accounts/IP; an
   on-path attacker or untrusted LAN peer could observe/replay a token while
   the seat is disconnected within its grace window. Use firewall/VPN or add
   authenticated encrypted transport before internet exposure.
2. **No admin/moderation/observability plane.** No kick/ban/mute, per-IP rate
   limits, metrics, structured audit log, log rotation, or graceful drain
   policy/soak tests. Flood protection is per-peer application rate limiting;
   ENet-level packet floods/large RPC deserialization happen before sanitizers
   see values (no transport max-packet setting tuned here) and remain a DoS
   risk. A connected client can spam allowed-rate RPCs from many peers.
3. **Interest/fog-off fallback and global data.** With fog disabled, enemy
   entities are culled by 55 m interest radius only when the viewer has at
   least one own/allied alive entity anchor; eliminated/spectator/no-anchor
   viewers receive all enemies (documented behavior in `SkirmishInterest`).
   Active player economy/age/score and territory sites are global by design.
   `SkirmishInterest`/`SkirmishViewSync` were not modified or fuzzed by this
   security slice (owned by the networking/performance workstreams). With fog
   on, hidden enemy entities/resources are filtered by vision and
   explored-state checks (verified by existing net-sync tests).
4. **Command codec fuzz deferred.** This slice did not add a negative fuzz
   corpus for `SkirmishCommandCodec`/executor or alter the 33-action allowlist.
   Existing codec tests validate schema/unknown-key/non-finite rejection. Add
   codec/executor fuzz cases in a follow-up (including boundary ids,
   request_id overflow/dedupe, formation/index optional fields, queue limits).
5. **Legacy duel bridge limits.** `DuelNetworkBridge` has no request IDs
   (idempotent last-writer-wins intents) and snapshot/final-result validation
   is now enforced for outbound snapshots but legacy duel final-snapshot
   delivery is parsed client-side (`DedicatedServerBridge.send_room_match_ended`
   checks winner slot only; `DuelNetworkBridge.send_match_ended` checks winner
   slot). No legacy listen-server UI remains (`docs/integration/duel_removal.md`).
6. **Token lifecycle details.** Token comparison is ordinary string equality;
   `_expired_tokens` entries are cleaned on finish/close but are retained while
   a room remains in match after takeover; no explicit token rotation on
   resume (token stays stable until room finish/close) and no constant-time
   comparison. Risk is low for LAN prototype but would be hardened with
   authenticated sessions.
7. **Name/chat display spoofing.** Controls C0/C1/DEL and common bidi/zero-width
   formatting controls are stripped/rejected; lookalike Unicode homoglyphs,
   zero-width joiners not in the stripped set, and impersonation/non-unique
   names are not prevented (no account identity).
8. **Config/path surfaces.** `DedicatedServerConfig.ready_file` is an operator
   path written on bind; path traversal is not a remote threat because it is
   CLI/env-only, but a misconfigured path can write outside expected dirs.
   `NetworkLaunchConfig.configure_join` only trims/falls back addresses (local
   boot intent, not server authority).
9. **TLS/memory safety/fuzzing depth.** Deterministic negative corpus exists
   for wire/snapshot/event/settings/chat/name/room/seed/config/rate-limiter
   surfaces (`tests/unit/test_security_fuzz.gd`), but there is no long-running
   protocol soak, fuzzing with coverage guidance, packet-loss/lag simulation,
   8-human soak, or formal verification. Engine/GDScript memory safety is
   assumed; malformed-input rejection is best-effort tested, not proven.

## 6. Verification and ownership

- Security regression suite: `tests/unit/test_security_fuzz.gd` (deterministic,
  pure/headless, no sockets; runs well under 10 s).
- Related existing suites covering touched surfaces:
  `test_network_protocol`, `test_dedicated_bridge_protocol`, `test_room_registry`,
  `test_room_roster_settings`, `test_dedicated_server_config`, `test_chat_policy`,
  `test_chat_history`, `test_reconnect_policy`, `test_dedicated_room_client_seats`,
  `test_skirmish_room_simulation`, `test_skirmish_net_sync`,
  `test_chat_relay`, `test_dedicated_reconnect_flow`.
- Detailed change list, commands, results and follow-ups:
  `docs/integration/security_hardening.md`.
- Governing project rules: `AGENTS.md` §7/§15/§18; related design docs
  `docs/NETWORKING.md`, `docs/DEDICATED_SERVER.md`,
  `docs/MULTIPLAYER_RECONNECT.md`, `docs/TEAM_AND_GLOBAL_CHAT.md`.

