# Dedicated Headless Server & Online Rooms

Bannerfall ships a true headless dedicated-server mode plus online rooms: a
server process with no player slot accepts ENet clients, publishes a room
browser, runs independent authoritative 1v1 duels per room, and supports
rematch, forfeit and leave. A mid-match transport drop pauses the room for a
reconnect grace window (default 60 s) with token resume; if the player does not
return, server-side AI takes over the seat. See
[MULTIPLAYER_RECONNECT.md](MULTIPLAYER_RECONNECT.md) for the full policy.
Dedicated **Online Rooms** is now the only networked game mode: the former
listen-server flow (`NetworkDuel` host/join) and local Duel vs AI were removed
on 2026-12-27 (see [integration/duel_removal.md](integration/duel_removal.md));
the shared `DuelNetworkBridge`/snapshot helpers they used are retained and reused
here. Online Rooms currently host 1v1 duel rooms only; skirmish rooms are not
available yet.

## Launch

All forms run the same scene `res://scenes/server/dedicated_server.tscn`
(root `DedicatedServer` + child `Bridge` at `/root/DedicatedServer/Bridge`).

```bash
# Wrapper (recommended): [port] [max_rooms]
tools/start_dedicated_server.sh 7000 16

# With a readiness file, display name and verbose logging
READY_FILE=/tmp/bannerfall_ready.txt SERVER_NAME="EU Frankfurt #1" \
  DEDICATED_SERVER_VERBOSE=1 tools/start_dedicated_server.sh 7000 16

# Direct scene launch (optional reconnect grace override)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  res://scenes/server/dedicated_server.tscn -- \
  --port=7000 --max-rooms=16 --ready-file=/tmp/ready --reconnect-timeout=60

# Wrapper with reconnect grace via environment
DEDICATED_RECONNECT_GRACE=90 tools/start_dedicated_server.sh 7000 16

# Main-menu CLI shortcut (parsed by MainMenu, navigates to the server scene)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  res://scenes/menus/main_menu.tscn -- \
  --dedicated-server --port=7000 --max-rooms=16 --ready-file=/tmp/ready
```

Wrapper environment overrides: `GODOT_BIN` (default
`/home/a/test/Godot_v4.8-stable_linux.x86_64`), `PROJECT_DIR`, `READY_FILE`,
`SERVER_NAME`, `DEDICATED_SERVER_VERBOSE`, `DEDICATED_SERVER_PORT`,
`DEDICATED_SERVER_MAX_ROOMS`, `DEDICATED_RECONNECT_GRACE`.

| Argument / env | Default | Range / notes |
|---|---|---|
| `--port=N` / first wrapper arg | `7000` | `1024`–`65535`, clamped |
| `--max-rooms=N` / second wrapper arg | `16` | `1`–`64`, clamped |
| `--ready-file=PATH` / `READY_FILE` | none | written atomically as `ready port=<p> max_rooms=<n>\n` after ENet bind succeeds |
| `--server-name=NAME` / `SERVER_NAME` | `Bannerfall Dedicated` | sanitized, shown in the browser |
| `--reconnect-timeout=N` / `DEDICATED_RECONNECT_GRACE` | `60` s | clamped `5`–`300` s; in-match disconnect grace before AI takeover. Explicit `--reconnect-timeout` arg beats the env var |
| `--verbose` / `DEDICATED_SERVER_VERBOSE` | off | `printerr("[dedicated] ...")` diagnostics |

`DedicatedServerConfig.from_user_args()` ignores unknown flags and falls back
to defaults for invalid values so the server always boots. `--max-rooms`,
`--ready-file`, `--verbose` and invalid `--port` on the main-menu shortcut are
rejected with a visible error instead of silently hosting.

### Network / deployment

- Transport: ENet over UDP, one port (default `7000/udp`). Open that UDP port
  on the host firewall and forward it on the router for internet play.
- Local: connect the client browser to `127.0.0.1:7000`.
- LAN: connect to the host's LAN IP, e.g. `192.168.1.20:7000`.
- VPS: run the wrapper under a process supervisor (systemd, tmux, container)
  with `--headless`; no display, GPU, audio or X11 is required. Use a fixed
  high port and restrict/rate-limit the UDP port at the firewall if desired.
- Client count bound: `max_rooms * 2 + 16` ENet peers (lobby browsers plus
  two players per room).
- No NAT traversal, relay, encryption, accounts or matchmaking. Do not expose
  the port to untrusted internet traffic without an external firewall/VPN.

## Architecture

- `scripts/networking/dedicated/dedicated_server.gd`: composition root. Creates
  `ENetMultiplayerPeer.create_server()`, routes bridge signals to
  `RoomRegistry`, starts/stops one `DuelRoomSimulation` per in-match room,
  advances simulations from `_physics_process(delta)`, forwards 20 Hz snapshots
  and match results, and cleans up on disconnect.
- `scripts/networking/dedicated/room_registry.gd`: pure deterministic lobby
  state (no ENet/scene deps): rooms, slots, ready, start/finish, forfeit,
  owner transfer, summaries. Unit-testable standalone.
- `scripts/networking/dedicated/duel_room_simulation.gd`: one hidden
  authoritative duel per room (`Node3D`): `TestValleyMap` bounds, two hero
  scenes (slot 1 Knight, slot 2 Crimson Knight, visuals hidden), reused
  `HeroCommandService`, `CombatService`, `DuelMatchService`,
  `DuelSnapshot`, `CommandRateLimiter`. Rooms never share services. Supports
  `set_paused`/`is_paused`, `enable_ai_for_slot`/`is_ai_slot` (deterministic
  `DuelAiController` stepped from `advance()`), `rebind_slot_peer` and
  `capture_snapshot` while paused.
- `scripts/domain/network/reconnect_policy.gd`: pure helper (RefCounted, no
  nodes) for token generation/validation, grace clamping, deadline/countdown
  math, pause-state build/sanitize, AI takeover names and resume error
  messages.
- `scripts/networking/dedicated/dedicated_server_bridge.gd`: the single RPC
  node with all client→server submissions, server→client events, payload
  validation, sender authentication and per-peer rate limits.
- `scripts/networking/dedicated_connection_state.gd`: static
  scene hand-off (address, port, player/server name, room id, local slot,
  room state, reconnect token/remember flag) between browser and duel scenes.
- `scripts/networking/dedicated_room_client.gd`: shared client state machine
  used by browser and duel scenes (connect timeout 6 s, hello, room state,
  local slot, snapshot sequence validation, intent senders, pause state,
  token persistence, auto-reconnect retry loop and terminal failure handling).
- Client scenes: `scenes/multiplayer/server_browser.tscn`
  (`ServerBrowser`) and `scenes/match/dedicated_duel.tscn`
  (`DedicatedDuelClient`). Both use root name `DedicatedServer` + child
  `Bridge` so RPC node paths match the server.

## Room lifecycle

1. **Connect / hello.** The browser opens an ENet client, sends
   `submit_hello(display_name)`, and receives `lobby_welcome(peer_id, rooms,
   server_name)`. Displays names are sanitized (control chars stripped, ≤ 24
   chars) and default to `"Player"` when empty.
2. **Browse.** `submit_list_rooms()` returns `lobby_rooms(rooms)`; the server
   also broadcasts the list after create/join/leave/disconnect. Summaries are
   sorted by `created_order` and contain `room_id`, `name`, `mode`, `state`,
   `player_count`, `max_players`, `player_names`.
3. **Create.** `submit_create_room(room_name)` assigns the next sequential
   `room-1`, `room-2`, … and slot 1 to the creator. Name is sanitized (1–32
   chars, default `"Room <n>"`). Errors: `already_in_room`, `max_rooms`,
   `invalid_name`, `invalid_peer`.
4. **Join.** `submit_join_room(room_id)` assigns the lowest free slot (1 or
   2). Errors: `not_found`, `full`, `already_in_room`, `room_in_match`,
   `invalid_peer`. Both members receive `room_updated`.
5. **Ready / start.** `submit_set_ready(true/false)` updates ready flags and
   broadcasts `room_updated`. When two players are present, all ready and the
   room is `waiting` or `finished`, the registry moves it to `in_match`,
   members receive `room_match_starting(room_state)` and then
   `room_started(assigned_slot, room_state)`, and the server creates a
   `DuelRoomSimulation`. Both clients switch to `dedicated_duel.tscn` while
   keeping the same ENet peer.
6. **Match.** Server simulation steps at physics rate, accepts move/stop/
   attack intents only from the two slot owners, and sends
   `room_snapshot(room_id, snapshot)` on unreliable channel 1 at 20 Hz
   (`DuelSnapshot`: `seq` + heroes keyed by slot 1/2 with position, yaw,
   health). Rejections arrive as `room_feedback(message, is_error)`.
7. **Match end.** When `DuelMatchService` reports a KO/draw, the server calls
   `finish_match`, frees the simulation and sends reliable
   `room_match_ended(winner_slot, final_snapshot)` (slot `0` = draw) to both
   members. Room state becomes `finished`; players stay in the room.
8. **Rematch.** Either player sends `submit_set_ready(true)` (Rematch ready
   from the result screen). Both ready → step 5 repeats with a fresh
   simulation and full-health heroes without leaving the room.
9. **Leave / forfeit.** `submit_leave_room()` during `in_match` forfeits: the
   opponent is awarded the match (`winner_slot` = remaining player's slot,
   final snapshot sent), room returns to `waiting` with ready flags reset and
   the remaining player kept (and promoted to slot 1/owner if needed). Leaving
   a `waiting`/`finished` room removes the player; an empty room is deleted.
   Leavers receive `room_left(reason)`; remaining members receive
   `room_updated`.
10. **Disconnect / reconnect / AI takeover.** A transport drop during
    `in_match` pauses the simulation, marks the player `connected = false`
    (seat/slot/token reserved) and starts a grace deadline (default 60 s,
    `--reconnect-timeout=N` or `DEDICATED_RECONNECT_GRACE`). Connected humans
    see `match_paused` (~1 Hz countdown refresh). `submit_resume_session(token,
    display_name)` within grace rebinds the slot/peer, returns room state + a
    fresh snapshot, broadcasts `match_resumed` and the snapshot, and unpauses
    when no seat is pending. Grace expiry converts the seat to server AI
    (`player_replaced_by_ai`), unpauses if no other seat is pending, and
    rejects late resume with `reconnect_expired`; if no connected human
    remains the room is closed and its simulation freed. Disconnects in
    `waiting`/`finished` use the ordinary leave path. Full policy:
    [MULTIPLAYER_RECONNECT.md](MULTIPLAYER_RECONNECT.md).

## Wire protocol (`/root/DedicatedServer/Bridge`)

All RPCs live on the bridge node; gameplay/simulation scripts contain no RPC
annotations. Sender identity is always `multiplayer.get_remote_sender_id()` —
peer ids inside payloads are never trusted.

**Client → server** (`@rpc("any_peer", "call_remote", "reliable", 0)`):

| RPC | Payload | Effect |
|---|---|---|
| `submit_hello(display_name)` | sanitized ≤ 24 chars | register name, reply `lobby_welcome` |
| `submit_list_rooms()` | — | reply `lobby_rooms` |
| `submit_create_room(room_name)` | sanitized ≤ 32 chars | `room_joined` + broadcast list |
| `submit_join_room(room_id)` | bounded id ≤ 32 chars | `room_joined` or `lobby_error` |
| `submit_leave_room()` | — | `room_left`, forfeit if in match, broadcast list |
| `submit_set_ready(ready)` | bool | `room_updated`; may start match / rematch |
| `submit_move(destination)` | finite `Vector3` in bounds | order slot hero; feedback on reject |
| `submit_stop()` | — | stop slot hero movement |
| `submit_attack(target_slot)` | int 1 or 2 | attack opposing hero; feedback on reject |
| `submit_resume_session(token, display_name)` | token ≤ 64 chars (valid 32 hex), name ≤ 24 sanitized | resume a disconnected seat within grace; reply `resume_session_result` |

**Server → client** (`@rpc("authority", "call_remote", ...)`, reliable ch 0
unless noted):

| RPC | Payload | Purpose |
|---|---|---|
| `lobby_welcome(peer_id, rooms, server_name)` | int, array, string | hello reply |
| `lobby_rooms(rooms)` | array of summaries | browser refresh |
| `lobby_error(code, message)` | `StringName`, ≤ 160 chars | rejected lobby action |
| `room_joined(room_state, assigned_slot)` | dict, int | create/join result |
| `room_updated(room_state)` | full room state | slot/ready/state changes |
| `room_left(reason)` | `StringName` | leave acknowledged |
| `room_match_starting(room_state)` | dict | pre-start banner |
| `room_started(assigned_slot, room_state)` | int, dict | enter duel scene |
| `room_feedback(message, is_error)` | ≤ 160 chars, bool | in-match validation feedback |
| `room_match_ended(winner_slot, final_snapshot)` | int 0/1/2, dict | result + closing snapshot |
| `room_closed(reason)` | `StringName` | room gone / server closing |
| `server_notice(message)` | ≤ 160 chars | throttled notices (e.g. rate limit) |
| `room_snapshot(room_id, snapshot)` | string, dict; **unreliable_ordered ch 1** | 20 Hz authoritative state |
| `session_token(token)` | 32-char lowercase hex | sent right after `room_joined`; stored client-side for auto-resume |
| `match_paused(pause_state)` | sanitized dict | pause state + per-seat countdown; initial, ~1 Hz refresh and on seat changes |
| `match_resumed(room_state)` | room state dict | pause lifted; fresh room state |
| `player_replaced_by_ai(slot, player_name)` | int, sanitized ≤ 24 chars | AI takeover announcement (`"AI · <name>"`) |
| `resume_session_result(ok, room_state, assigned_slot, snapshot, error_code, message)` | bool, dict, int, dict, `StringName`, ≤ 160 chars | resume outcome (fresh snapshot when `ok=true`; error code/message when false) |

Outgoing wrappers (`send_lobby_welcome`, `send_lobby_rooms`,
`send_lobby_error`, `send_room_joined`, `send_room_updated`, `send_room_left`,
`send_room_match_starting`, `send_room_started`, `send_room_feedback`,
`send_room_match_ended`, `send_room_snapshot`, `send_room_closed`,
`send_session_token`, `send_match_paused`, `send_match_resumed`,
`send_player_replaced_by_ai`, `send_resume_session_result`) return
`Error`/`bool` and refuse to send to unknown/unconnected/self peers (or when
payload bounds fail). The shared `DuelNetworkBridge` helper is unchanged and
still covered by `test_network_protocol.gd`.

## Security properties & validation

- **Server authority.** The dedicated process owns rooms, slots, readiness,
  match start/end, hero positions, cooldowns, damage, health and winners.
  Clients only submit intents; snapshots/results are read-only views.
- **Transport-derived sender.** Every `submit_*` handler derives `peer_id`
  from `multiplayer.get_remote_sender_id()`; payload peer ids, slots or
  outcomes are ignored. Unknown/not-yet-hello peers are rejected.
- **Bridge loopback guard.** Server-side RPC implementations and outgoing
  wrappers check `is_server_side()` / live peer state, so authority events are
  never executed locally on the server or sent to unknown/disconnected peers.
- **Bounded payloads.** Coordinates must be finite and within ±1024; attack
  target slot must be 1 or 2 (not self); names/errors/feedback/room ids are
  length-clamped and control characters stripped; room list payloads are
  bounded (`MAX_ROOMS_PAYLOAD = 64`).
- **Rate limits.** Reuses `CommandRateLimiter`: lobby requests 10/s per peer,
  in-match intents 20/s per peer, with throttled `room_feedback` /
  `server_notice` instead of log spam.
- **State-machine checks.** Create while in a room → `already_in_room`; join
  a full/in-match/missing room → `full` / `room_in_match` / `not_found`;
  ready ignored outside a room; move/stop/attack accepted only from a peer
  whose room is `in_match` and whose slot owns the acting hero; commands after
  match end are rejected with feedback.
- **Simulation isolation.** Each room instantiates its own map bounds, hero
  entities, `HeroCommandService`, `CombatService`, `DuelMatchService` and
  snapshot sequence; a room's state cannot affect another room.
- **Headless hygiene.** Hero visuals are hidden, no camera/HUD/audio/input is
  created on the server, no client-supplied resource paths are loaded (hero
  and map scenes are fixed server-side), and server scripts contain no debug
  `print()` calls (`printerr` only when verbose or on errors).

## Client scenes & flow

- **Main menu** (`main_menu.tscn/gd`): the multiplayer card has an
  `OnlineRoomsButton` labelled "Online Rooms — Dedicated Server" calling
  `MainMenu.select_server_rooms()` → `server_browser.tscn`. CLI
  `-- --dedicated-server [--port=N] [--max-rooms=M] [--ready-file=PATH]
  [--verbose]` navigates to `dedicated_server.tscn`.
- **Server browser** (`server_browser.tscn/gd`): connection card (address,
  port, player name, Connect/Disconnect, status/error), room browser (list,
  Refresh, Create Room, empty state, Join), and lobby (room name, two slot
  labels, Ready toggle, Leave Room, hint "Match starts when both players are
  ready."). On `room_match_started` it stores room context in
  `DedicatedConnectionState` and changes to `dedicated_duel.tscn` **without
  dropping the ENet peer**.
- **Dedicated duel** (`dedicated_duel.tscn`, `DedicatedDuelClient`): client-only
  composition root named `DedicatedServer` with child `Bridge`, map, camera,
  picker, selection, input controller, Knight/Crimson Knight and `MatchHud`.
  No host services or AI run locally. It validates/parses snapshots with
  `DuelSnapshot.parse`, ignores wrong `room_id` or stale sequence numbers,
  interpolates remote and local heroes toward server positions, mirrors health,
  shows feedback and the result overlay. Enter on the result sends
  `submit_set_ready(true)` as rematch-ready (a new `room_started` reloads the
  duel scene); Esc returns to the browser lobby. Direct scene launch without a
  connection shows a "Not connected to a server room" overlay with no errors.
- **Reconnect overlay**: `ReconnectLayer/ReconnectOverlay`
  (`scripts/presentation/match/reconnect_overlay.gd`, presentation only) shows
  `MATCH PAUSED` (waiting for another player, singular/plural),
  `RECONNECTING` (local transport drop, retrying in background), `AI TAKEOVER`
  (auto-hides ~4 s, shown even if unpause arrives immediately after) and
  `RECONNECT FAILED` (terminal, Enter/Esc returns). `DedicatedDuelClient` shows
  it on `match_paused_received`, `is_reconnecting()`,
  `player_replaced_by_ai_received` and `reconnect_failed`; hides it on resume /
  `match_resumed`. Test hooks: `get_reconnect_overlay()`,
  `is_paused_for_reconnect()`, `is_reconnecting()`, `is_reconnect_failed()`,
  `get_pause_state()`.
- **Disconnect / leave**: explicit `room_left`, `room_closed` or transport loss
  outside a reconnectable match update the overlay/state; browser returns to
  the room list and clears room context when appropriate. In-match transport
  loss triggers auto-reconnect instead of disconnect (see
  [MULTIPLAYER_RECONNECT.md](MULTIPLAYER_RECONNECT.md)).

## Testing

```bash
# Unit suites (includes test_dedicated_* and test_room_registry):
#   tests/unit/test_dedicated_server_config.gd      config/ranges/arg fallback
#   tests/unit/test_room_registry.gd                rooms/slots/ready/forfeit/rematch
#   tests/unit/test_dedicated_bridge_protocol.gd    payload/rate/wrapper checks
#   tests/unit/test_duel_room_simulation.gd         headless sim/snapshots/KO/isolation/pause/AI slot
#   tests/unit/test_reconnect_policy.gd             tokens/grace/countdown/pause state/takeover names
#   tests/unit/test_reconnect_overlay.gd            overlay states, auto-hide, duel scene defaults
#   tests/unit/test_dedicated_ui_scenes.gd          scenes, state, menu args
#   tests/unit/test_main_menu.gd                    existing menu regression
#   tests/integration/test_dedicated_reconnect_flow.gd  in-process pause/resume/expiry/leave flow
timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . \
  --script res://tests/run_tests.gd
# Real multi-process ENet test (3 client roles + 1 server):
DEDICATED_TEST_PORT=47860 DEDICATED_TEST_LOG_DIR=/tmp/opencode/ded_logs \
  timeout 170 bash tests/multiplayer/run_dedicated_server_test.sh
# Real multi-process ENet reconnect test (server --reconnect-timeout=6 + alpha/beta):
DEDICATED_RECONNECT_TEST_PORT=47862 DEDICATED_RECONNECT_LOG_DIR=/tmp/opencode/reconnect_net \
  timeout 150 bash tests/multiplayer/run_dedicated_reconnect_test.sh

# (The removed LAN listen-server ENet test run_duel_network_test.sh was deleted
#  on 2026-12-27 with the duel mode; see integration/duel_removal.md.)

# Headless smoke with ready file:
READY_FILE=/tmp/opencode/dedicated_ready.txt \
  timeout 6 tools/start_dedicated_server.sh 47998 4
```

The dedicated ENet harness starts `tests/multiplayer/dedicated_server_runner.gd`
(prints `MARKER dedicated_ready port=...`), then runs `dedicated_client_runner.gd`
roles against real scenes: **alpha** (creates `room-1`, readies, moves hero to
valley centre from snapshots, rematch ready, then leaves to lobby after beta
forfeits), **beta** (joins, readies, walks into range and KOs alpha, rematch,
leaves mid-rematch → forfeit loss), **gamma** (concurrent browser checks: room
list, `not_found` / `room_in_match` errors, creates `room-2`, leaves, confirms
`room-1` still listed). The shell asserts PASS markers, exit codes and zero
`ERROR`/`SCRIPT ERROR` lines in all logs. Set `DEDICATED_TEST_VERBOSE=1` to
enable server `[dedicated]` diagnostics.

## Limitations

- Duels are 1v1 only (`max_players_per_room = 2`), one map (`TestValleyMap`),
  fixed Knight/Crimson Knight heroes; no spectators, teams or matchmaking.
  Reconnect/AI takeover is implemented for duel rooms; skirmish rooms still
  need the generic simulation hooks wired (see
  [docs/integration/multiplayer_reconnect.md](integration/multiplayer_reconnect.md)).
- Mid-match transport loss pauses the whole room for the grace window (default
  60 s, clamped 5–300 s) and then hands the seat to AI; no per-team pause,
  grace extension, invulnerability on resume, or persistence across server
  restarts. Explicit `submit_leave_room()` still forfeits immediately.
- Reconnect tokens are in-memory 128-bit bearer secrets (not exposed in room
  state, never logged), with no account binding or transport encryption.
- In-match commands have no sequence/request IDs (move/stop/attack are
  last-writer-wins); duplicate replay protection and atomic economy commands
  are future work. Interest management is still "both heroes to both peers".
- Snapshots are unreliable at 20 Hz with client interpolation; no lag
  compensation, rollback or client-side prediction for the local hero.
- No authentication, encryption, rate-limit persistence or DDoS protection;
  run on trusted networks or behind an external firewall/VPN.
- No dedicated-server export preset or load/performance benchmark yet; the
  headless scene runs from the project (or a future export) on desktop Linux.

## Related files

- `scripts/networking/dedicated/` — server config, registry, simulation,
  bridge, server root, client command endpoint.
- `scripts/domain/network/reconnect_policy.gd` — pure reconnect policy helper.
- `scripts/ai/duel_ai_controller.gd` — server-side AI for takeover seats.
- `scripts/networking/dedicated_room_client.gd`,
  `scripts/networking/dedicated_connection_state.gd` — shared client helpers
  (incl. auto-reconnect and token/room persistence).
- `scripts/presentation/menus/server_browser.gd` +
  `scenes/multiplayer/server_browser.tscn`.
- `scripts/presentation/match/dedicated_duel_client.gd`,
  `scripts/presentation/match/reconnect_overlay.gd` +
  `scenes/match/dedicated_duel.tscn`.
- `scenes/server/dedicated_server.tscn`, `tools/start_dedicated_server.sh`.
- `tests/multiplayer/dedicated_server_runner.gd`,
  `tests/multiplayer/dedicated_client_runner.gd`,
  `tests/multiplayer/run_dedicated_server_test.sh`.
- `tests/multiplayer/dedicated_reconnect_runner.gd`,
  `tests/multiplayer/run_dedicated_reconnect_test.sh`,
  `tests/integration/test_dedicated_reconnect_flow.gd`.
- `docs/DEDICATED_SERVER_ROOMS_CONTRACT.md` (original contract),
  `docs/MULTIPLAYER_RECONNECT.md` (reconnect/AI-takeover policy),
  `docs/integration/multiplayer_reconnect.md` (skirmish integration hooks),
  `docs/integration/dedicated_server.md` (integration notes),
  `docs/NETWORKING.md` (listen-server protocol).

## Skirmish rooms (P0-05 server core, implemented)

Authoritative 2–8 player skirmish rooms are implemented in the dedicated
server while the 1v1 duel flow remains unchanged. Details (RPC table, command
validation, settings, lifecycle, reconnect policy, tests and pending UI/scene
integration) are in [integration/skirmish_rooms.md](integration/skirmish_rooms.md).

- New server modules: `scripts/networking/skirmish/skirmish_room_simulation.gd`,
  `skirmish_snapshot.gd`; client mirror: `skirmish_room_client.gd`.
- New dedicated helpers: `room_roster_support.gd`, `room_chat_relay.gd`,
  `skirmish_bridge_sanitizer.gd`, `bridge_transport_guard.gd` (keeps the bridge
  and registry within the script size budget).
- New config: `max_players_per_room` (2..8, default 8; `--max-players` /
  `--max-players-per-room`).
- New ENet test: `tests/multiplayer/run_skirmish_room_test.sh` (headless server
  + two headless clients + one AI slot; settings, ready-up, snapshots/events,
  resource/entity convergence, forged command rejection, forfeit result).
- Limitation: snapshot payloads are dictionary-based and can exceed the ENet
  MTU once several seats are active (Godot logs an unreliable-packet size
  warning); next optimization is compact/columnar snapshot encoding or
  interest filtering. No lobby/HUD/network match scene wiring yet — see the
  integration doc for lead snippets.
