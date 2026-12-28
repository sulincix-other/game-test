# Dedicated Headless Server & Online Rooms

Wars of Zurna ships a headless dedicated-server mode plus online rooms: a server
process with no player slot accepts clients over **WebSocket TCP by default**
(shared by WebGL/Web, Android and desktop clients; optional ENet UDP for
desktop/LAN via `--transport=enet`), publishes a room browser, and
runs independent authoritative skirmish rooms (2–8 seats) with settings,
ready-up, chat, rematch, forfeit, leave, reconnect grace and server-side AI
takeover. See [MULTIPLAYER_RECONNECT.md](MULTIPLAYER_RECONNECT.md)
for the reconnect policy and [integration/skirmish_rooms.md](integration/skirmish_rooms.md)
for the skirmish command/snapshot protocol. Ops, moderation and security
changes from this wave are detailed in
[integration/dedicated_ops_security.md](integration/dedicated_ops_security.md);
the optional shared-secret join password and persistent sanitized audit file
are detailed in
[integration/server_auth_and_audit.md](integration/server_auth_and_audit.md).

## Launch

All forms run the same scene `res://scenes/server/dedicated_server.tscn`
(root `DedicatedServer` + child `Bridge` at `/root/DedicatedServer/Bridge`).

```bash
# Wrapper (recommended): [port] [max_rooms]
tools/start_dedicated_server.sh 7000 16

# Readiness file, display name, verbose diagnostics and optional event log
READY_FILE=/tmp/wars_of_zurna_ready.txt SERVER_NAME="EU Frankfurt #1" \
  DEDICATED_SERVER_VERBOSE=1 DEDICATED_LOG_FILE=/var/log/wars_of_zurna/server.log \
  tools/start_dedicated_server.sh 7000 16

# Direct scene launch with extra ops flags
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  res://scenes/server/dedicated_server.tscn -- \
  --port=7000 --max-rooms=16 --ready-file=/tmp/ready --reconnect-timeout=60 \
  --log-file=/tmp/wars_of_zurna/server.log --log-max-bytes=262144 --log-max-backups=3 \
  --kick-cooldown=3 --password=<shared-secret> --audit-file=/tmp/wars_of_zurna/audit.log \
  --audit-max-bytes=262144 --audit-max-backups=3

# Optional shared join password / persistent sanitized audit file via env
# (explicit CLI flags win; empty password keeps the open LAN compatibility)
WARS_OF_ZURNA_SERVER_PASSWORD='<shared-secret>' \
WARS_OF_ZURNA_AUDIT_FILE=/var/log/wars_of_zurna/audit.log \
  tools/start_dedicated_server.sh 7000 16

# Wrapper environment shortcuts read by the script / server config
DEDICATED_RECONNECT_GRACE=90 DEDICATED_SERVER_PORT=7000 \
  DEDICATED_SERVER_MAX_ROOMS=16 tools/start_dedicated_server.sh

# Optional ENet UDP LAN listener (desktop/native clients must also request enet)
DEDICATED_SERVER_TRANSPORT=enet tools/start_dedicated_server.sh 7000 16
# or: ... dedicated_server.tscn -- --port=7000 --transport=enet

# Main-menu CLI shortcut (parsed by MainMenu, navigates to the server scene)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  res://scenes/menus/main_menu.tscn -- \
  --dedicated-server --port=7000 --max-rooms=16 --ready-file=/tmp/ready
```

Wrapper environment overrides: `GODOT_BIN` (default
`/home/a/test/Godot_v4.8-stable_linux.x86_64`), `PROJECT_DIR`, `READY_FILE`,
`SERVER_NAME`, `DEDICATED_SERVER_VERBOSE`, `DEDICATED_SERVER_PORT`,
`DEDICATED_SERVER_MAX_ROOMS`, `DEDICATED_SERVER_TRANSPORT` (or
`WARS_OF_ZURNA_TRANSPORT`). Server config itself also reads
`DEDICATED_RECONNECT_GRACE`, `DEDICATED_LOG_FILE`,
`WARS_OF_ZURNA_SERVER_PASSWORD`, `WARS_OF_ZURNA_AUDIT_FILE` and
`WARS_OF_ZURNA_TRANSPORT` from the process environment; explicit CLI flags win
over environment values.

| Argument / env | Default | Range / notes |
|---|---|---|
| `--port=N` / wrapper arg / `DEDICATED_SERVER_PORT` | `7000` | `1024`–`65535`, clamped; WebSocket TCP by default, ENet UDP when `--transport=enet` |
| `--transport=websocket\|enet` / `WARS_OF_ZURNA_TRANSPORT` | `websocket` | cross-play default (TCP, WebGL+Android+desktop); `enet` = optional desktop/LAN UDP; aliases `ws`/`wss`/`udp`; invalid values fall back to `websocket`; Web clients are always WebSocket |
| `--max-rooms=N` / wrapper arg / `DEDICATED_SERVER_MAX_ROOMS` | `16` | `1`–`64`, clamped |
| `--max-players` / `--max-players-per-room=N` | `8` | `2`–`8`, clamped; skirmish room capacity is also bounded by roster map size |
| `--ready-file=PATH` / `READY_FILE` | none | written atomically as `ready port=<p> max_rooms=<n>\n` after the transport bind succeeds |
| `--server-name=NAME` / `SERVER_NAME` | `Wars of Zurna Dedicated` | sanitized (controls/bidi stripped, ≤ 32 chars), shown in the browser |
| `--reconnect-timeout=N` / `DEDICATED_RECONNECT_GRACE` | `60` s | clamped `5`–`300` s; in-match disconnect grace before AI takeover; explicit arg beats env |
| `--kick-cooldown=N` | `3` s | `0`–`60` s; per-peer delay before a kicked peer may join a room again (`0` disables) |
| `--log-file=PATH` / `DEDICATED_LOG_FILE` | none (disabled) | optional operational event log; enabled only by operator config, never by clients |
| `--log-max-bytes=N` | `262144` | clamped `1024`–`8388608` bytes per active log file before rotation |
| `--log-max-backups=N` | `3` | clamped `0`–`9` rotated backups (`<path>.1` newest … `<path>.N`) |
| `--password=<value>` / `--password <value>` / `WARS_OF_ZURNA_SERVER_PASSWORD` | empty (open LAN) | optional shared join secret; control/bidi stripped, ≤128 chars, spaces preserved, never written to ready file/logs/audit/metrics/errors |
| `--audit-file=PATH` / `WARS_OF_ZURNA_AUDIT_FILE` | none (disabled) | optional persistent sanitized audit log (line-delimited, allowlist-redacted); CLI wins over env |
| `--audit-max-bytes=N` | `262144` | clamped `1024`–`8388608` bytes per active audit file before rotation |
| `--audit-max-backups=N` | `3` | clamped `0`–`9` rotated audit backups |
| `--verbose` / `DEDICATED_SERVER_VERBOSE` | off | `printerr("[dedicated] ...")` diagnostics (never echoes password) |

`DedicatedServerConfig.from_user_args()` ignores unknown flags and falls back
to defaults for invalid values so the server always boots. `--max-rooms`,
`--ready-file`, `--verbose` and invalid `--port` on the main-menu shortcut are
rejected with a visible error instead of silently hosting. The main-menu
shortcut accepts port/max-rooms/ready-file/verbose/transport; use the dedicated
server scene directly (or env vars, which the shortcut inherits) for
`--password`/`--audit-file`.

## Architecture

- `scripts/networking/network_transport.gd`: pure transport selection
  (`websocket` default / `enet` optional, `WARS_OF_ZURNA_TRANSPORT`, Web forced
  to WebSocket), address/port sanitization, `ws://host:port` URL builder and
  peer factories used by both server and `DedicatedRoomClient` (connect +
  auto-reconnect).
- `scripts/networking/dedicated/dedicated_server.gd`: composition root. Creates
  the listener peer through `NetworkTransport.create_server_peer()`
  (`WebSocketMultiplayerPeer.create_server(port, "*")` by default, ENet
  optionally), routes bridge signals to
  `RoomRegistry`, starts/stops simulations, advances them from
  `_physics_process(delta)`, forwards snapshots/results and exposes the ops API
  below. Room lifecycle, reconnect and chat dispatch are delegated to helper
  scripts to keep the root inside the 1000-line budget.
- `scripts/networking/dedicated/room_registry.gd`: pure deterministic lobby
  state (no ENet/scene deps): rooms, slots, ready, start/finish, forfeit,
  disconnect reservation/resume/AI takeover, summaries, chat storage and
  host moderation (`kick_player`, `transfer_host`). Unit-testable standalone.
- `scripts/networking/dedicated/room_moderation_support.gd`: pure kick/transfer
  rules and reconnect-token lookup used by `RoomRegistry`.
- `scripts/networking/dedicated/room_roster_support.gd`: roster/settings
  adapter (`MatchRoster` sync, map size/teams/nations/AI seats, summaries,
  error copy, match result chat line).
- `scripts/networking/dedicated/room_chat_relay.gd`,
  `dedicated_server_chat.gd`: chat validation/storage/receiver filtering and
  server-side chat dispatch extracted from the composition root.
- `scripts/networking/dedicated/dedicated_server_room_flow.gd`: leave/forfeit
  cleanup, match start, match finish and room-settings broadcast.
- `scripts/networking/dedicated/dedicated_server_reconnect_flow.gd`:
  disconnect-grace pause, resume and AI-takeover orchestration.
- `scripts/networking/dedicated/dedicated_server_ops.gd`: counters, metrics
  snapshot, graceful-drain state and capped sanitized audit log, plus optional
  audit sink callback (wired to the audit file log).
- `scripts/networking/dedicated/dedicated_server_auth.gd`: pure shared-secret
  password sanitizer/payload validator, constant-time verify and per-peer auth
  gate (open/pending/accepted/rejected states, 5 attempts/10 s rate limit,
  duplicate/malformed handling).
- `scripts/networking/dedicated/dedicated_server_log.gd`: optional
  size-rotated, allowlist-redacted event file log and
  `write_audit_entry` for the persistent sanitized audit trail.
- `scripts/networking/dedicated/dedicated_server_bridge.gd`: single RPC node
  with client→server submissions (`submit_*`), server→client events,
  sender authentication (`multiplayer.get_remote_sender_id()`), lobby/match
  rate limits, payload bounds and outbound transport preconditions.
- `scripts/networking/dedicated/bridge_transport_guard.gd`: pure outbound
  transport checks, payload validators/sanitizers and room-state shape guard.
- `scripts/networking/dedicated/skirmish_bridge_sanitizer.gd`: strict
  settings/command/event/chat-entry/room-summary sanitizers.
- `scripts/networking/skirmish/skirmish_room_simulation.gd`
  (`SkirmishRoomSimulation`): authoritative 2–8 seat skirmish simulation with
  per-viewer fog/team-filtered compact snapshots and AI seats.
- `scripts/domain/network/reconnect_policy.gd`: pure reconnect helpers (token
  generation/validation/constant-time comparison, grace clamping, deadlines,
  pause payloads, takeover names, resume errors, shared safe-text sanitizer).
- `scripts/networking/dedicated_room_client.gd`,
  `scripts/networking/skirmish/skirmish_room_client.gd`,
  `scripts/networking/dedicated_connection_state.gd`: shared client state
  machine, skirmish mirror and scene hand-off state.
- Client scenes: `scenes/multiplayer/server_browser.tscn`
  (`ServerBrowser`), `scenes/menus/skirmish_lobby.tscn` (`SkirmishLobby`) and
  `scenes/match/network_skirmish_match.tscn` (`NetworkSkirmishMatch`). All use
  a root named `DedicatedServer` + child `Bridge` so RPC paths match the server.
- `tools/start_dedicated_server.sh`, `tools/export_dedicated_server.sh` and
  the server export preset provide headless launch/packaging.

## Room lifecycle

1. **Connect / authenticate / hello.** A client opens the transport (WebSocket `ws://host:port` by default, ENet when requested), sends `submit_authenticate(password)` (`""` on open servers), waits for `auth_result(ok, code, message)`, then sends `submit_hello(display_name)` and receives `lobby_welcome(peer_id, rooms, server_name)` (plus a `server_notice` when the server is draining). With no server password configured peers are auto-accepted for legacy compatibility and the empty auth still succeeds immediately; with a password configured every other RPC is ignored until auth succeeds. Wrong passwords return `auth_result(false, "invalid_password", "Incorrect server password.")`, lock the peer (no further responses/operations) and schedule a transport disconnect after 500 ms server time. Display names are sanitized (controls/bidi stripped, ≤ 24 chars) and default to `"Player"`.
2. **Browse.** `submit_list_rooms()` returns sanitized `lobby_rooms(rooms)`.
   Room summaries contain counts/names/host peer id/options only — never
   reconnect tokens or chat text.
3. **Create / join.** `submit_create_room` / `submit_join_room` are rejected
   with explicit lobby errors: `draining`, `max_rooms`, `full`,
   `room_in_match`, `already_in_room`, `not_found`, `kicked_cooldown` (per-peer
   rejoin cooldown after a kick). A successful create/join sends
   `room_joined`, a private `session_token` and refreshes the room list.
4. **Lobby (`waiting` / `finished`).** The host edits settings, adds/removes AI
   or opens/closes seats, and can kick another seated human or transfer host.
   Every human toggles ready (`submit_set_ready`); once the roster is
   structurally startable and all humans are ready, the registry enters
   `in_match` and simulations start. Readiness clears on every structural
   change, kick, host transfer, match finish and leave.
5. **Host moderation (server-authoritative).**
   - `submit_kick_player(target_slot)` → `kick_player_requested` →
     `RoomRegistry.kick_player`. Only the current host, only in
     `waiting`/`finished`, only another seated connected human (AI seats use
     `remove_ai`, host cannot kick self). Success removes the player, releases
     the seat to open (AI/other seats keep their slots), invalidates the
     reconnect token, clears readiness, returns a `finished` room to `waiting`,
     sends `room_left(kicked)` + `server_notice` to the target, broadcasts
     `room_updated` to remaining peers, a room chat line and the room list,
     and applies a short per-peer rejoin cooldown.
   - `submit_transfer_host(target_slot)` → `transfer_host_requested` →
     `RoomRegistry.transfer_host`. Only the current host, only in
     `waiting`/`finished`, only another seated connected human. Updates
     `owner_peer_id` and `host_peer_id`, clears readiness, broadcasts
     `room_updated`/chat/room list. The new host immediately owns settings,
     kick/transfer and match-start; the old host loses host authority.
   - Both rejects use explicit lobby errors (`not_host`, `room_in_match`,
     `invalid_target`, `cannot_kick_self`, `not_in_room`, `invalid_payload`).
   - In-match moderation is intentionally rejected; mid-match exits use the
     existing explicit leave/forfeit or disconnect/grace/AI-takeover flows.
6. **In match.** Commands are validated per-seat by the simulation; explicit
   `submit_leave_room` forfeits and sends fog-filtered final snapshots + result
   to remaining humans; transport disconnect reserves the seat/token and pauses
   until resume or AI takeover at grace expiry.
7. **Finish / rematch.** `finish_match` releases AI-taken seats, resets ready,
   clears expired tokens; connected humans get `room_match_ended`, then ready up
   for a rematch in the same room.

## Operations API (DedicatedServer)

- **Graceful drain:** `request_drain(reason = "", close_existing_rooms = false)`
  returns the drain state `{draining, reason, started_ms}`. While draining:
  `submit_create_room` / `submit_join_room` fail with lobby error `draining`;
  hello/list replies and every connected room peer receive a `server_notice`
  plus a room system chat line; existing rooms keep running (settings, ready,
  start, kick/transfer, match finish) unless `close_existing_rooms` is true,
  which sends `room_closed(draining)` to connected peers and closes every room
  (freeing simulations/deadlines). `cancel_drain()` clears drain mode and
  broadcasts the reopened notice. `is_draining()` / `get_drain_state()` expose
  state. Drain mode is in-memory only and resets on restart; there is no remote
  admin RPC — operators trigger it in-process (embedding/console scripting).
- **Metrics:** `get_metrics()` returns a flat dictionary of plain integers only
  (booleans as `1`/`0`): `connected_peers` (transport-registered peers),
  `seated_peers`, `rooms`, `rooms_waiting`, `rooms_in_match`, `rooms_finished`,
  `pending_disconnects`, `simulations`, `max_rooms`, `max_players_per_room`,
  `uptime_ms`, `draining`, `drain_started_ms`, `audit_entries`,
  `audit_dropped`, plus counters `ticks`, `joins`, `joins_rejected`, `leaves`,
  `disconnects`, `rooms_created`, `matches_started`, `matches_finished`,
  `commands_accepted`, `commands_rejected`, `snapshots_sent`, `chat_messages`,
  `chat_rejected`, `kicks`, `host_transfers`, `reconnects`,
  `room_settings_updates`, `rate_limited`, `invalid_payloads`. No names,
  tokens, chat or free text are present.
- **Audit log:** `get_audit_log(limit = 0)` returns deep copies (oldest first)
  of a capped in-memory ring buffer (`MAX_AUDIT_ENTRIES = 128`; overflow oldest
  dropped and counted in `audit_dropped`); `clear_audit_log()` empties it.
  Entries `{seq, t, event, fields}` cover room create/join/leave/settings,
  host kick/transfer, join-cooldown/drain rejections, chat rejections,
  bridge/ack rate limits, invalid payloads, auth success/failure
  (`auth_success`/`auth_failed` with actor + reason code, never the password),
  reconnect resume, match start/finish and drain requested/cancelled/room-closed.
  Event/key names are normalized; sensitive keys (`token`, `password`,
  `secret`, `auth`, `name`, `chat`, `text`, `message`) are dropped; values are
  scalars clamped to 96 chars; 32-char lowercase hex token shapes and
  C0/C1/bidi controls are scrubbed.
- **Persistent audit file (optional, default off):**
  `--audit-file=PATH` / `WARS_OF_ZURNA_AUDIT_FILE` enables
  `DedicatedServerLog.write_audit_entry` via the ops audit sink: each ring
  entry (`{seq, t, event, fields}`) is appended as an allowlist-redacted,
  ≤240-byte line (same rotation limits as the event log, configurable with
  `--audit-max-bytes`/`--audit-max-backups`). Sensitive keys are dropped before
  formatting, token shapes/controls are scrubbed, and passwords are never
  included. Invalid paths fail safely (`last_error` set, no crash). Access via
  `get_audit_file_log()`; diagnostics use `last_error`, `lines_written`,
  `rotations`.
- **Event file log (optional, default off):** `DedicatedServerLog` writes
  bounded lines `t=<server_ms> event=<code> key=value ...` (≤ 240 bytes, ≤ 8
  fields). Only allowlisted operational keys (`actor`, `code`, `count`,
  `duration_ms`, `error`, `event`, `mode`, `peer`, `peers`, `reason`, `result`,
  `room`, `rooms`, `slot`, `state`, `target`, `target_slot`, `tick`) keep
  their value; every other key is `[redacted]`, strings with spaces/`=` are
  redacted, token shapes/controls are scrubbed and directory creation is
  automatic. Rotation keeps at most `log_max_backups` files (`<path>.1`
  newest … `<path>.N`); the active file stays ≤ `log_max_bytes`. Access via
  `get_log()`; `last_error`, `lines_written`, `rotations` support diagnostics.

## Networking, hosting and privacy model

- **Transport:** WebSocket over TCP by default, one port (default `7000/tcp`),
  so WebGL/Web, Android and desktop clients share one server. Open/forward TCP
  `7000` (or put an `https`/`wss` TLS reverse proxy in front for internet play;
  browsers block `ws://` from `https://` pages). Optional ENet UDP
  (`--transport=enet`, default port `7000/udp`) remains for desktop/native LAN;
  native clients select it with `WARS_OF_ZURNA_TRANSPORT=enet` or the
  `DedicatedRoomClient.connect_to_server(..., "enet")` argument. Client count
  bound: `max_rooms * max_players_per_room + 16` ENet peers; Godot's WebSocket
  server has no bind-time max-clients argument, so capacity is enforced by
  `RoomRegistry`/bridge limits instead.
- **Hosting:** run headless under a process supervisor (systemd, tmux,
  container) on a VPS or LAN host with a fixed high port. No display/GPU/audio
  is required. Local test: `127.0.0.1:7000`; LAN: host LAN IP; the client
  browser accepts address/port/player name.
- **Trust model:** optional **shared-secret join password** (server-side gate
  before every lobby/room/chat/match RPC, constant-time compare, per-peer
  attempt limit) but no accounts, per-user identity, TLS/DTLS encryption, NAT
  traversal, matchmaking, remote admin RPC or DDoS protection. Treat the
  server as LAN/trusted-community infrastructure or front it with a VPN /
  firewall / external proxy. The password travels inside unencrypted transport
  packets (plain `ws://` WebSocket or ENet UDP) during connect/reconnect and
  is a shared gate, not transport security. Reconnect tokens are 128-bit
  in-memory bearer secrets compared in constant time and never sent in
  room/lobby payloads, logs, audit entries or metrics; they are not bound to
  hardware/accounts and travel inside transport packets (not encrypted).
- **Abuse limits:** per-peer lobby (10/s), match (20/s), chat and skirmish ack
  (60/s) rate limits, bounded payloads/names/chat/room lists, strict allowlist
  sanitizers, max rooms/players per room, per-room seat ownership checks,
  host-only settings/moderation and a per-peer kicked-rejoin cooldown. There
  is no per-IP connection limit, global bandwidth quota, persistent ban list or
  out-of-process admin API; the cooldown keys on the transient transport peer id, so
  a reconnecting client gets a new id (documented residual, no fake identity).
- **Data retention/privacy:** rooms, tokens, audit ring buffer and counters are
  memory-only and vanish on restart; the optional log file is the only
  persistent artifact and excludes tokens, passwords, player names, chat text
  and free-text values by allowlist. Operators choose the log path/rotation
  and retention externally.

## Tests

```bash
# New ops/moderation/security suites (in-process, headless, deterministic)
SUITES="res://tests/unit/test_room_moderation.gd,res://tests/unit/test_dedicated_ops.gd,res://tests/unit/test_dedicated_moderation_bridge.gd,res://tests/unit/test_lobby_moderation_model.gd,res://tests/integration/test_dedicated_moderation_ops.gd,res://tests/integration/test_lobby_host_moderation_ui.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd

# Optional join password + persistent audit trail suites
SUITES="res://tests/unit/test_dedicated_auth.gd,res://tests/integration/test_dedicated_auth_and_audit.gd,res://tests/unit/test_server_auth_client_ui.gd,res://tests/unit/test_network_transport.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd

# Existing related coverage
#   tests/unit/test_room_registry.gd / test_room_roster_settings.gd / test_skirmish_room_simulation.gd
#   tests/unit/test_dedicated_server_config.gd / test_dedicated_bridge_protocol.gd / test_security_fuzz.gd
#   tests/unit/test_skirmish_lobby_model.gd / test_lobby_ux_helpers.gd / test_ui_copy_hygiene.gd
#   tests/integration/test_skirmish_lobby_ui.gd / test_lobby_ux_polish.gd
#   tests/integration/test_dedicated_reconnect_flow.gd / test_chat_relay.gd
#   tests/integration/test_multiplayer_8seat_soak.gd (8-seat lobby/chat/commands/disconnect/forfeit)

# Real multi-process cross-play transport tests (WebSocket TCP default; set
# SKIRMISH_TEST_TRANSPORT=enet or NET_MATCH_TEST_TRANSPORT=enet for optional ENet):
SKIRMISH_TEST_PORT=47870 SKIRMISH_TEST_LOG_DIR=/tmp/opencode/skirmish_logs \
  timeout 170 bash tests/multiplayer/run_skirmish_room_test.sh
NET_MATCH_TEST_PORT=47891 NET_MATCH_TEST_LOG_DIR=/tmp/opencode/net_match_logs \
  timeout 150 bash tests/multiplayer/run_network_skirmish_match_test.sh
```

## Limitations

- Transport is unencrypted WebSocket (TCP) by default or ENet (UDP) when
  selected over trusted/LAN/VPN networks; the optional shared password is a
  join gate (plaintext on the wire, no TLS/accounts/per-user identity/per-IP
  limits/persistent bans/external admin console). Drain is an in-process API,
  not a remote RPC. Auth lockout is per transient peer id; audit file is local
  append-only rotation with no shipping/fsync/tamper-evidence.
- Moderation (kick/transfer) applies to `waiting`/`finished` rooms only; an
  in-match exit uses explicit leave/forfeit or disconnect grace + AI takeover.
  Kicking an AI seat is done through the existing `remove_ai` settings action.
- Kicked-rejoin cooldown is keyed on the transport peer id and is advisory
  against deliberate reconnects; it is not an identity ban.
- Reconnect tokens are bearer secrets valid until kick, AI takeover, match
  finish cleanup or room close; no per-team pause, grace extension,
  invulnerability on resume or persistence across server restarts.
- Audit ring buffer and metrics are in-memory snapshots with no push/exporter;
  file logging is single-process append + size rotation only (no syslog/JSON
  exporter/log shipping).
- No lag compensation/rollback; snapshots are unreliable 20 Hz with client
  interpolation and per-viewer compact fog/team filtering for skirmish rooms.
- Windows/macOS runtime and real WAN/hosted-CI 8-seat soaks remain unverified
  in this environment (real multi-process WebSocket harness covers local
  skirmish rooms and the networked match scene; ENet is covered by the
  3-client room harness).

## Related files

- `scripts/networking/dedicated/` — server composition root, config, registry,
  moderation/roster/chat/lifecycle/reconnect/ops/log helpers, simulations,
  bridge and sanitizers.
- `scripts/networking/skirmish/` — skirmish simulation, client mirror, wire,
  interest and command codec.
- `scripts/domain/network/reconnect_policy.gd` — pure reconnect/text helpers.
- `scripts/presentation/menus/skirmish_lobby.gd`, `lobby_widgets.gd`,
  `lobby_roster_model.gd`, `lobby_moderation_model.gd`, `lobby_ux_helpers.gd`.
- `docs/integration/dedicated_ops_security.md` (this wave's ops/moderation/
  security implementation + verification report),
  `docs/integration/skirmish_rooms.md`, `docs/integration/skirmish_lobby.md`,
  `docs/integration/multiplayer_reconnect.md`, `docs/integration/security_hardening.md`,
  `docs/MULTIPLAYER_RECONNECT.md`, `docs/SECURITY_THREAT_MODEL.md`.
