# Multiplayer Disconnect, Reconnect & AI Takeover

Status: **implemented for dedicated-server online rooms** (1v1 duel rooms via
`DuelRoomSimulation`; the policy is generic over a room simulation so upcoming
skirmish rooms can plug in — see
[`docs/integration/multiplayer_reconnect.md`](integration/multiplayer_reconnect.md)).
The listen-server LAN duel (`NetworkDuel`) and its legacy disconnect behavior
(informational `OPPONENT LEFT` / `DISCONNECTED` overlay, no reconnect) were
removed on 2026-12-27 together with the local Duel vs AI mode; see
[integration/duel_removal.md](integration/duel_removal.md). Dedicated 1v1 duel
rooms are the only current reconnect target; skirmish-room reconnect is future
work.

## Policy summary

- **Transport drop mid-match pauses the match, not a forfeit.** When a human
  player's ENet connection drops while their room is `in_match`, the server
  marks the seat disconnected, freezes the authoritative simulation and pauses
  the match for every remaining human. No winner is declared and no snapshot
  clock advances while paused.
- **Seat + slot + reconnect token are reserved for a grace window.** Default
  grace is **60 seconds**; server operators can configure it with
  `--reconnect-timeout=<seconds>` or `DEDICATED_RECONNECT_GRACE` (clamped to
  `5`–`300` seconds, see [Configuration](#configuration)).
- **Resume within grace returns to the same seat and state.** The client
  auto-reconnects to the same server, presents its token and display name,
  receives the authoritative room state and a fresh snapshot, and continues in
  its original slot. All connected peers receive `match_resumed_received` and
  the fresh snapshot before the simulation ticks again.
- **Grace expiry hands the seat to server-side AI.** The registry converts the
  disconnected human into an AI player (`is_ai = true`, `connected = true`,
  `peer_id = 0`, name `"AI · <name>"` truncated to 24 chars), clears the active
  token, transfers room ownership to the lowest connected human when needed,
  enables the simulation's AI controller for that slot and resumes the match
  (unless another seat is still pending). Late resume attempts for that token
  return `reconnect_expired` while the room is still `in_match`.
- **All humans gone means the room is freed.** If no connected human remains
  when a grace deadline expires into AI, the server closes the room and frees
  its simulation rather than running an all-AI match.
- **Explicit leave still forfeits.** Sending `submit_leave_room()` during a
  match is an intentional quit: the opponent wins immediately, the simulation
  is freed and any pending disconnect deadline for that room is cancelled.
  Disconnects outside a match (`waiting`/`finished`) still use the normal leave
  path.
- **Server authority is absolute.** Clients only request resume; they never
  declare pause, resume, expiry, takeover, health, positions or results. The
  server owns tokens, the monotonic match clock, deadlines, pause state and AI
  conversion.

## Authority and data model

### Reconnect tokens

- Generated server-side by `ReconnectPolicy.make_token(rng)` as **32 lowercase
  hex characters** (~128 bits) when a seat is created or joined.
- Delivered to the owning peer through the reliable `session_token` RPC right
  after `room_joined` (create/join). The token stays stable from lobby through
  match start and rematches while the seat remains a human seat.
- Persisted client-side in `DedicatedRoomClient._reconnect_token` and
  `DedicatedConnectionState.reconnect_token` across the browser → duel scene
  hand-off. It is only used for auto-resume; it is never displayed.
- **Never exposed in room state.** `RoomRegistry.get_room_state(room_id)` and
  room summaries contain `{peer_id, name, slot, ready, connected, is_ai}` for
  each player and omit `reconnect_token` entirely. `get_room_for_token(token)`
  is a server-side lookup only.
- Cleared when the seat is explicitly left, converted to AI, the match/room is
  reset or closed. On AI takeover the previous token is remembered internally
  (`_expired_tokens[token] = room_id`) only so a late resume can be answered
  with `reconnect_expired` while that room is still `in_match`; the map entries
  are removed on `finish_match`, `close_room` and `reset`.

### Room player fields

| Field | Meaning |
|---|---|
| `connected` | `true` for connected humans and for AI seats; `false` while a human is inside reconnect grace |
| `is_ai` | `true` after grace expiry / AI takeover |
| `peer_id` | Current peer id for humans; `0` for AI and while disconnected (old peer removed from lookup maps) |
| `ready` | Reset to `false` while disconnected/taken over; `start_match` rejects disconnected or AI seats with `not_ready` |

Server-only player entries also keep `reconnect_token`. The public room state
returned to clients exposes only the fields above (plus room metadata).

### Reconnect policy helpers (`ReconnectPolicy`)

`scripts/domain/network/reconnect_policy.gd` is a pure, deterministic helper
(`RefCounted`, no nodes/singletons):

- `sanitize_grace_seconds(value)` / `deadline_ms(now_ms, grace)` /
  `remaining_ms` / `remaining_seconds` / `format_countdown(seconds)` (`M:SS`,
  ceiling seconds).
- `make_token(rng)` / `is_valid_token(raw)`.
- `build_pause_state(disconnected, now_ms)` → `{paused, players: [{slot, name,
  remaining_ms, remaining_seconds, deadline_ms, grace_seconds}],
  min_remaining_ms, label}` sorted by slot; label is
  `"Waiting for Alice to reconnect (0:47)…"` or `"Waiting for 2 players to
  reconnect (0:47)…"`.
- `sanitize_pause_state(payload)` for untrusted/malformed client-side input.
- `takeover_name(original_name)` → `"AI · <base>"` within 24 characters;
  `is_ai_name(name)`.
- `resume_error_message(code)` → `invalid_token`: `"Reconnect token is
  invalid."`; `reconnect_expired`: `"Reconnect window expired. AI now controls
  your forces."`; `not_found`: `"That match is no longer running."`; default
  `"Could not reconnect."`.

## Server flow

### Clock and deadlines

`DedicatedServer` owns a monotonic match clock (`_clock_ms`) accumulated from
its fixed physics tick through `advance_server_time(delta_seconds)` (called by
`_physics_process`; tests can call it directly). Deadlines live in
`_disconnect_deadlines` keyed by `"<room_id>|<slot>"`:

```gdscript
{room_id, slot, old_peer_id, player_name, deadline_ms, grace_seconds}
```

While paused, pause state is re-broadcast to the room's connected human peers
roughly once per second (`PAUSE_BROADCAST_INTERVAL_MS`) with fresh
`remaining_ms` so client countdowns stay in sync. The server is the only clock
authority; client timers are presentation/reconnect-retry only.

### 1. In-match disconnect (`_on_peer_disconnected` → `_handle_match_disconnect`)

1. `RoomRegistry.mark_disconnected(peer_id)` marks the player
   `connected = false`, resets `ready`, removes the old peer mapping, keeps the
   slot reservation and token and returns the remaining connected peers.
2. `DuelRoomSimulation.set_paused(true)` freezes hero physics, combat, AI and
   the snapshot accumulator; `advance(delta)` returns immediately while paused.
3. A deadline record is stored at `_clock_ms + grace * 1000`; the old peer is
   unregistered from the bridge, but its display name is kept for pause UI and
   takeover naming.
4. The room receives `room_updated` (disconnected player shows `connected =
   false`) and connected peers receive `match_paused` with the sanitized pause
   state. **No `room_match_ended` is sent and no simulation is freed.** The old
   peer mapping is dropped so snapshots/feedback never target it.

### 2. Resume within grace (`_on_resume_session_requested`)

A freshly connected peer performs the normal `submit_hello` handshake and then
sends `submit_resume_session(token, display_name)` (rate-limited under the
lobby limiter). The server:

1. Calls `RoomRegistry.resume_session(token, new_peer_id, display_name)`.
   Validation failures return `resume_session_result(ok=false, {}, 0, {},
   code, ReconnectPolicy.resume_error_message(code))`:
   - unknown/malformed token → `invalid_token`
   - token converted to AI while room still `in_match` → `reconnect_expired`
   - room no longer `in_match` / no longer exists → `not_found`
   - peer already seated in a room → `already_in_room`
2. On success rebinds the registry seat (`peer_id = new_peer_id`,
   `connected = true`, optional sanitized name update), cancels the slot
   deadline, calls `simulation.rebind_slot_peer(slot, new_peer_id)` so future
   feedback and snapshots route to the new peer, and captures a fresh snapshot
   (`capture_snapshot()` increments the snapshot sequence, so the resumed
   client's strictly-increasing sequence validation accepts it).
3. Sends `resume_session_result(ok=true, room_state, slot, snapshot)` to the
   resumed peer. If another disconnected human is still pending, the room
   receives a fresh pause broadcast and stays paused. Otherwise the server
   calls `simulation.set_paused(false)`, broadcasts `match_resumed(room_state)`
   to all connected peers and broadcasts the fresh snapshot to each connected
   non-AI slot. Finally `room_updated` is broadcast to the room.

### 3. Grace expiry and AI takeover (`advance_server_time` → `_apply_ai_takeover`)

When `remaining_ms(deadline_ms, _clock_ms) <= 0`:

1. `RoomRegistry.apply_ai_takeover(old_peer_id)` requires the disconnected
   human seat and `in_match` room. It stores the old token in `_expired_tokens`,
   converts the player to `is_ai = true`, `connected = true`, `peer_id = 0`,
   `reconnect_token = ""`, name `"AI · <name>"` and transfers room ownership to
   the lowest connected human if the owner was taken over.
2. `DuelRoomSimulation.enable_ai_for_slot(slot)` attaches a server-side
   `DuelAiController` for the slot. The controller is stepped deterministically
   from `advance(delta)` (never its own frame loop) and submits attack orders
   through the same `CombatService`/endpoint as human intents. `_gate_intent`
   rejects any player intent for an AI slot with feedback `"AI controls this
   hero."`.
3. Connected humans receive `player_replaced_by_ai(slot, ai_name)` and
   `room_updated`. If another disconnected human is still pending, the room
   stays paused and receives a fresh pause broadcast. Otherwise the simulation
   is unpaused, `match_resumed` + fresh snapshot are sent to connected humans
   and the pause throttle state is cleared.
4. If no connected human remains (`connected_human_peers` empty), the server
   clears deadlines, closes the room (`RoomRegistry.close_room`), frees the
   simulation and broadcasts the room list — no empty AI-only match runs.

The AI slot stays AI until the match ends. `finish_match` removes AI-taken
slots from the player list, making them open again for a rematch with the
remaining humans, and clears expired-token records for that room.

### 4. Explicit leave (`submit_leave_room`)

Explicit leave during `in_match` keeps the legacy forfeit path: the opponent
receives `room_match_ended(winner_slot, final_snapshot)`, the room returns to
`waiting` with the remaining player kept/promoted, the simulation is freed and
all pending deadlines/pause state for that room are cleared. If the last
connected human explicitly leaves while the opponent is disconnected, the room
is closed silently (nobody is left to award a forfeit to). `room_left` is sent
to the leaver. Disconnects in `waiting`/`finished` rooms use the ordinary leave
path as before.

### Edge cases

| Situation | Behavior |
|---|---|
| Both humans disconnect in-match | Each seat gets a deadline; simulation stays paused until every pending seat is resumed. Resuming one keeps pause and sends a new pause state listing the other seat; resuming the last unpauses and sends `match_resumed` to both connected peers. |
| One seat expires into AI while another is still pending | AI slot is enabled and `player_replaced_by_ai` is announced; room remains paused with a fresh pause state for the remaining pending seat(s). |
| Late resume after AI takeover | `resume_session_result(ok=false, error_code=&"reconnect_expired", message=&"Reconnect window expired. AI now controls your forces.")`. No room state or snapshot is returned and the peer stays unseated in the lobby. Once the room leaves `in_match`, the same token resolves to `not_found`. |
| Invalid/malformed token or display name | Token must be valid 32-char lowercase hex; name sanitized ≤ 24 chars. Rejections are bounded; malformed bridge payloads are dropped/rate-limited. |
| Intent from disconnected/AI slot | `rebind_slot_peer`/slot routing rejects stale peer ids; AI slot intents are rejected with `"AI controls this hero."`; paused intents get `"Match is paused."`. |
| Disconnect outside match | `waiting`/`finished` rooms treat peer loss as leave; only `in_match` humans enter grace/AI flow. |
| Server restarts / room closes | Tokens and deadlines live in memory only. A restart loses rooms and tokens; clients retry within budget then show the terminal reconnect failure overlay. |
| Client never returns | After grace the AI plays the seat out; the remaining human keeps receiving authoritative snapshots and can finish the match normally. |

## Client state machine

`DedicatedRoomClient` (shared by `ServerBrowser` and `DedicatedDuelClient`)
tracks phase, room/slot, snapshots, pause state and reconnect state.

- **Capturing the token:** `session_token_received` stores the validated token
  and persists it through `DedicatedConnectionState.remember_token` once room
  state exists. `adopt_persistent_connection()` restores server address/port
  from `DedicatedConnectionState` so auto-reconnect dials the same endpoint
  after the browser → duel scene hand-off.
- **Auto-reconnect trigger:** on ENet `server_disconnected`, if the client is
  in `Phase.IN_MATCH`, holds a valid token and non-empty room state, and the
  disconnect was not user-initiated, it does **not** go `FAILED`. It tears down
  the old peer, enters `is_reconnecting() == true` (`get_resume_status()` =
  `&"reconnecting"`) and starts retry ticks. Lobby-phase disconnects behave as
  before.
- **Retry loop:** `tick(delta)` drives a retry attempt every
  `ReconnectPolicy.RETRY_INTERVAL_SECONDS` (1.5 s): create a fresh
  `ENetMultiplayerPeer`, connect to the stored address/port, then on
  `connected_to_server` send `submit_hello` and `request_resume_session(token,
  player_name)` and wait for `resume_session_result_received`.
- **Budget:** if a pause state with `min_remaining_ms` was known, the budget is
  `min_remaining_ms / 1000 + 1 s`; otherwise `DEFAULT_GRACE_SECONDS` (60 s) +
  `CONNECT_TIMEOUT_SECONDS` (6 s). `set_reconnect_grace_override(seconds)`
  overrides this for tests. When the budget elapses the client fails with
  `reconnect_expired`.
- **Success:** the result must carry a valid slot and room state; the snapshot
  is fed through the existing snapshot validation path (`_accept_snapshot`,
  which enforces matching room id and strictly increasing `seq`), phase returns
  to `IN_MATCH`, pause state clears, `resumed_from_reconnect(snapshot)` fires
  and `get_resume_status()` becomes `&"resumed"`. The server's following
  `match_resumed` and live snapshots keep streaming; the duplicate snapshot
  with the same `seq` is ignored.
- **Terminal failure:** `reconnect_expired`, `invalid_token`, `not_found`,
  `match_not_running` (or `already_in_room`) stop retrying, clear the token,
  reset room/pause state, set `Phase.FAILED`, emit `reconnect_failed(reason,
  message)` and set `get_resume_status() == &"expired"`. Transient rejections
  and transport failures keep retrying until the budget expires.
- **Pause tracking:** `match_paused_received` sanitizes the payload, stores it
  and emits `pause_state_changed`; `match_resumed_received` replaces room state
  and clears pause state. `player_replaced_by_ai_received` updates the local
  room copy (and marks `is_local_ai_taken_over()` if the slot matches).
- **Peer ownership:** `_teardown_peer()` only clears `multiplayer.multiplayer_peer`
  when this client actually owned the peer (prevents a direct-launch duel scene
  from wiping the engine's default offline multiplayer peer).

### Duel UI (`DedicatedDuelClient` + `ReconnectOverlay`)

`ReconnectOverlay` (`scripts/presentation/match/reconnect_overlay.gd`,
`ReconnectLayer/ReconnectOverlay` in `scenes/match/dedicated_duel.tscn`) is a
presentation-only full-screen dim + dark/brass panel with title, body,
countdown and hint:

| Event | Overlay state | Match presentation |
|---|---|---|
| Another player disconnects | `show_waiting(name, seconds)` or `show_waiting_many(count, seconds)` (`MATCH PAUSED`) | Input disabled, interpolation frozen, world stays visible under dim |
| Local player transport drops | `show_self_reconnect(seconds)` (`RECONNECTING`) | Input disabled; client retries in background |
| Pause countdown tick | `update_countdown(seconds_left)` | Updated from server pause broadcasts / local reconnect budget |
| AI takeover of another seat | `show_ai_takeover(name)` (`AI TAKEOVER`, auto-hides ~4 s) | HUD feedback line "AI now controls <name>'s forces."; shown even if the unpause RPC arrives immediately after |
| Resume success | `hide_overlay()` | Snapshot resync, interpolation resumes, input re-enabled, HUD "Reconnected - match resumed." |
| Resume failure | `show_failed(message)` (`RECONNECT FAILED`) | Terminal state; Enter/Esc returns to the browser/menu; token cleared |
| Match resumed after pause | `hide_overlay()` (keeps AI notice if it is showing) | Input re-enabled |

Public test API on `DedicatedDuelClient`: `get_reconnect_overlay()`,
`is_paused_for_reconnect()`, `is_reconnecting()`, `is_reconnect_failed()`,
`get_pause_state()`. `ReconnectOverlay` exposes `show_self_reconnect`,
`show_waiting`, `show_waiting_many`, `show_ai_takeover`, `show_failed`,
`update_countdown`, `hide_overlay`, `is_overlay_visible`, `get_kind`,
`is_failed`, `get_title_text`, `get_body_text`, `get_countdown_text`,
`get_hint_text`.

## Wire protocol additions (`/root/DedicatedServer/Bridge`)

All new RPCs are reliable channel 0 and share the existing bridge node. See
[NETWORKING.md](NETWORKING.md) and [DEDICATED_SERVER.md](DEDICATED_SERVER.md)
for the rest of the protocol.

**Server → client** (`@rpc("authority", "call_remote", "reliable", 0)`):

| RPC | Payload | Purpose |
|---|---|---|
| `session_token(token)` | 32-char lowercase hex | Sent right after `room_joined` on create/join; stored client-side for auto-resume |
| `match_paused(pause_state)` | sanitized pause dict | Initial pause, ~1 Hz countdown refresh while paused, changes when another seat resolves |
| `match_resumed(room_state)` | room state dict | Pause lifted; fresh room state for all connected peers |
| `player_replaced_by_ai(slot, player_name)` | slot 1..2, sanitized ≤ 24 | Announce AI takeover of a seat |
| `resume_session_result(ok, room_state, assigned_slot, snapshot, error_code, message)` | bool, dict, int, snapshot dict, `StringName`, ≤ 160 chars | Resume outcome for the requesting peer; `ok=true` includes room state, slot and fresh snapshot; `ok=false` returns empty room/slot/snapshot, error code and message |

**Client → server** (`@rpc("any_peer", "call_remote", "reliable", 0)`):

| RPC | Payload | Notes |
|---|---|---|
| `submit_resume_session(token, display_name)` | token ≤ 64 chars (validated 32 hex), display name ≤ 24 sanitized | Allowed for any connected peer after hello (including a fresh connection that is not in a room); lobby rate limit; emits `resume_session_requested(peer_id, token, display_name)` |

Outgoing wrappers on `DedicatedServerBridge` (`send_session_token`,
`send_match_paused`, `send_match_resumed`, `send_player_replaced_by_ai`,
`send_resume_session_result`, and client-side `request_resume_session`) check
payload bounds and transport/peer preconditions and return `Error` without
emitting RPCs when invalid. Client signals:
`session_token_received`, `match_paused_received`, `match_resumed_received`,
`player_replaced_by_ai_received`, `resume_session_result_received`.

New registry errors: `invalid_token`, `reconnect_expired`,
`match_not_running` (message copy; client treats it as terminal),
`not_found` (returned by `resume_session` when the room is no longer
`in_match`), `invalid_state`.

## Configuration

| Setting | Default | Notes |
|---|---|---|
| `DedicatedServerConfig.reconnect_grace_seconds` | `60.0` | Clamped by `ReconnectPolicy.sanitize_grace_seconds` to `5.0`–`300.0`; non-finite/non-positive falls back to `60.0` |
| `--reconnect-timeout=<seconds>` (or `--reconnect-timeout <seconds>`) | — | Server user arg (`OS.get_cmdline_user_args()`), parsed by `DedicatedServerConfig.from_user_args` |
| `DEDICATED_RECONNECT_GRACE=<seconds>` | — | Environment fallback for tests/deployments; explicit arg takes precedence |

The multi-process reconnect ENet test starts the server with
`--reconnect-timeout=6`.

## Testing

- **Unit:** `tests/unit/test_reconnect_policy.gd` (tokens, grace clamping,
  deadlines, countdown, pause labels, sanitization, takeover names),
  `tests/unit/test_room_registry.gd` (tokens, disconnect/resume rebinding,
  takeover, late resume, rematch reset, explicit leave),
  `tests/unit/test_dedicated_server_config.gd`,
  `tests/unit/test_duel_room_simulation.gd` (pause freeze, rebind, AI slot
  control and intent rejection), `tests/unit/test_dedicated_bridge_protocol.gd`
  (new RPC wrappers/bounds), `tests/unit/test_reconnect_overlay.gd` (overlay
  states, auto-hide, duel-scene wiring).
- **In-process integration:**
  `tests/integration/test_dedicated_reconnect_flow.gd` drives the real
  `DedicatedServer`/`RoomRegistry`/`DuelRoomSimulation` with a recording bridge
  (no ENet): pause broadcast remaining ≈ grace, 1 Hz refresh, frozen sim,
  resume snapshot + `match_resumed` to both peers, expiry → AI takeover,
  unpaused AI damage, late resume → `reconnect_expired`, double disconnect,
  all humans gone → room freed, explicit leave forfeit, token never in payloads.
- **Real ENet end-to-end:**
  `tests/multiplayer/run_dedicated_reconnect_test.sh` launches the dedicated
  server with `--reconnect-timeout=6` and two client processes running
  `tests/multiplayer/dedicated_reconnect_runner.gd`:
  beta drops its peer → alpha sees pause overlay and frozen state; beta
  auto-reconnects and resumes; beta drops and stays down past grace → alpha sees
  the AI takeover notice, unpause, AI hero chasing/damaging alpha and notice
  auto-hide; beta reconnects fresh and its late resume is rejected with
  `reconnect_expired`.
- **Regression ENet suites:** `tests/multiplayer/run_dedicated_server_test.sh`
  (explicit leave flows) stays green. The former listen-server
  `run_duel_network_test.sh` was deleted with the mode on 2026-12-27.
- **Screenshots:** `/tmp/opencode/reconnect/` contains 1600×900 and 1280×720
  captures of the duel scene for waiting-for-player pause, self-reconnecting,
  AI takeover notice and expired overlays (generated from the real
  `dedicated_duel.tscn` + `ReconnectOverlay`).

## Security properties and limitations

- **Server authority:** only `DedicatedServer` advances `_clock_ms`, expires
  deadlines, sends pause/resume/AI events and frees rooms. Client messages are
  bounded requests; client-side reconnect timers and overlay countdowns are
  advisory.
- **Token handling:** tokens are random 128-bit bearer secrets used only for
  resume; they are omitted from room state/summaries and comparison is not
  hardened against timing attacks (not required for this threat model). There
  is still no account authentication, encryption or transport security — do
  not expose the server to untrusted networks without a VPN/firewall. Tokens
  are in-memory only and vanish on server restart.
- **Replay / double resume:** a human seat resumes once and rebinds its peer;
  old peer ids are removed from slot maps, and resumed peers get fresh
  snapshots. A second resume from a peer already seated is rejected with
  `already_in_room`.
- **AI takeover scope:** takeover is currently implemented for
  `DuelRoomSimulation` via `DuelAiController`. Skirmish rooms must implement
  the same simulation contract (`set_paused`/`is_paused`,
  `enable_ai_for_slot`/`is_ai_slot`, `rebind_slot_peer`, `capture_snapshot`,
  `is_finished`) — see
  [`docs/integration/multiplayer_reconnect.md`](integration/multiplayer_reconnect.md).
- **Limitations:** 1v1 duel rooms only today; pause freezes the entire room
  (no per-team pause); no persistence of in-progress matches across server
  restarts; no reconnect grace extension; `cancel_reconnect()` abandons local
  reconnect state without a server RPC (the server deadline still applies).

## Related files

- `scripts/domain/network/reconnect_policy.gd`
- `scripts/networking/dedicated/{dedicated_server_config,room_registry,dedicated_server_bridge,dedicated_server,duel_room_simulation}.gd`
- `scripts/networking/{dedicated_room_client,dedicated_connection_state}.gd`
- `scripts/presentation/match/{dedicated_duel_client,reconnect_overlay}.gd`,
  `scenes/match/dedicated_duel.tscn`
- Tests: `tests/unit/test_{reconnect_policy,reconnect_overlay,room_registry,dedicated_server_config,dedicated_bridge_protocol,duel_room_simulation}.gd`,
  `tests/integration/test_dedicated_reconnect_flow.gd`,
  `tests/multiplayer/{dedicated_reconnect_runner.gd,run_dedicated_reconnect_test.sh}`
- [`docs/integration/multiplayer_reconnect.md`](integration/multiplayer_reconnect.md),
  [`docs/NETWORKING.md`](NETWORKING.md), [`docs/DEDICATED_SERVER.md`](DEDICATED_SERVER.md)
