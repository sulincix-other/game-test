# Networking — Bannerfall

`AGENTS.md` §7 and §11 are the governing rules for multiplayer. This document records the **implemented dedicated headless server + online rooms** mode (the only networked mode reachable from the game menu) and preserves the **legacy listen-server duel protocol** as historical reference.

> **Status (2026-12-27):** the player-facing **listen-server LAN duel was removed** (`scenes/match/network_duel.tscn`, `scripts/presentation/match/network_duel.gd`, the main-menu Host/Join fields, and the `--host`/`--join` CLI flags no longer exist; see [`docs/integration/duel_removal.md`](integration/duel_removal.md)). The shared protocol helpers it used (`DuelNetworkBridge`, `NetworkClientCommandEndpoint`, `DuelSnapshot`, `CommandRateLimiter`, `NetworkLaunchConfig`) remain in `scripts/networking/` because the dedicated bridge/tests reuse them. A **dedicated headless server with online rooms, lobby, rematch, per-room authoritative duels, pause-on-disconnect, 60 s reconnect/resume grace, AI takeover after expiry with client auto-reconnect and reconnect UI** is implemented (`DedicatedServer`, `DedicatedServerBridge`, `RoomRegistry`, `DuelRoomSimulation`, `DedicatedRoomClient`, `ReconnectPolicy`, `ReconnectOverlay`, `ServerBrowser`, `DedicatedDuelClient`); see [DEDICATED_SERVER.md](DEDICATED_SERVER.md) and [MULTIPLAYER_RECONNECT.md](MULTIPLAYER_RECONNECT.md). **Server-authoritative room chat** (team/global/system relay, rate limiting, filtered history, lobby card and in-duel panel) is implemented and documented in [TEAM_AND_GLOBAL_CHAT.md](TEAM_AND_GLOBAL_CHAT.md). It is not a hardened production multiplayer stack: there is **no dedicated-server export preset, matchmaking, authentication/encryption, or multi-client interest management yet**. **Skirmish RTS multiplayer** (2–4 players, teams, lobby, seeded multiplayer maps, dedicated skirmish rooms) is **not implemented yet**: it is in progress under [`MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md`](MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md) (Agent M maps/roster → Agent W world/teams → Agent U offline setup UI → Agent N dedicated skirmish rooms). The reconnect policy is generic over the room simulation; see [`docs/integration/multiplayer_reconnect.md`](integration/multiplayer_reconnect.md) for the skirmish wiring hooks. Authoritative skirmish design constraints will be added here when Agent N's protocol lands; do not add a separate `scripts/networking/skirmish/` effort in parallel.

## Legacy topology — listen-server duel (client entry removed 2026-12-27)

> The bullets below describe the removed `NetworkDuel` composition root and `network_duel.tscn`; they are kept so the retained RPC contract/bridge tests remain understandable. Nothing in the main menu or CLI launches them anymore, and `MainMenu` no longer writes `NetworkLaunchConfig`.

- **Host = authoritative listen server + player 1.** The host process creates an `ENetMultiplayerPeer` server (`create_server(port, 1)` — one remote client), sets it as `multiplayer.multiplayer_peer`, runs the gameplay services locally, and also plays slot 1 (Knight) through its own local input.
- **Guest = presentation-only client + player 2.** The guest creates `ENetMultiplayerPeer.create_client(address, port)`, runs **no** `HeroCommandService`, `CombatService`, or `DuelMatchService`, and only sends intent RPCs and renders replicated state as slot 2 (Crimson Knight).
- **AI:** the listen-server mode had no AI. The shared `DuelAiController` is used today only by `DuelRoomSimulation` for dedicated-room AI takeover after reconnect grace expiry.
- **Transport:** ENet (UDP). The removed mode defaulted to `127.0.0.1` and port `7000`; the retained bridge/rate limiter are transport-agnostic.
- **Launch configuration (legacy):** formerly `MainMenu` wrote `mode` (`host` or `join`), `address`, and `port` into `NetworkLaunchConfig` and changed to `scenes/match/network_duel.tscn`; `NetworkDuel` consumed it. The scene and menu fields are deleted; `NetworkLaunchConfig` remains as a tested static helper. Removed CLI shortcuts: `-- --host [--port=N]`, `-- --join=<address>[:<port>] [--port=N]` (now rejected as unknown options; `--port` requires `--dedicated-server`).
- **RPC node (legacy):** `NetworkDuel/NetworkBridge` (a `DuelNetworkBridge` node under the removed match root). Every RPC in the protocol lived on this one node; gameplay services contain no RPC annotations. `DuelNetworkBridge` itself is retained and reused under the dedicated server's room bridge.

## Slots, ownership, and fairness

| Slot | Hero | Definition | Stats | Controlled by |
|---|---|---|---|---|
| 1 | Knight (blue) | `hero.knight` | 100 HP, 5.5 m/s, 18 dmg, 1.9 m range, 0.9 s interval | Host player (local input) |
| 2 | Crimson Knight (red) | `hero.crimson_knight` | 100 HP, 5.5 m/s, 18 dmg, 1.9 m range, 0.9 s interval | Remote guest (intent RPCs) |

The networked heroes are stat-identical mirrors (the retired solo AI Vanguard was weaker). Hero scenes default to `owner_peer_id` 1 (`Knight`) and 2 (`CrimsonKnight`); dedicated rooms assign those slots explicitly (`DuelRoomSimulation`). In the removed `network_duel.tscn`, `NetworkDuel` reasserted those slots on startup.

## RPC contract

All RPCs are declared on `DuelNetworkBridge` (`scripts/networking/duel_network_bridge.gd`) with explicit mode, transfer mode, and channel:

| RPC | Direction | Annotation | Channel | Purpose |
|---|---|---|---|---|
| `submit_move(destination: Vector3)` | client → server | `@rpc("any_peer", "call_remote", "reliable", 0)` | 0 | Intent: move my hero toward world position |
| `submit_stop()` | client → server | `@rpc("any_peer", "call_remote", "reliable", 0)` | 0 | Intent: stop my hero / cancel my attack |
| `submit_attack(target_slot: int)` | client → server | `@rpc("any_peer", "call_remote", "reliable", 0)` | 0 | Intent: attack hero in `target_slot` (1 or 2) |
| `session_started(local_slot: int)` | server → client | `@rpc("authority", "call_remote", "reliable", 0)` | 0 | Your assigned slot; duel begins |
| `state_snapshot(snapshot: Dictionary)` | server → client | `@rpc("authority", "call_remote", "unreliable_ordered", 1)` | 1 | 20 Hz authoritative pose/health snapshot |
| `feedback(message: String, is_error: bool)` | server → client | `@rpc("authority", "call_remote", "reliable", 0)` | 0 | HUD toast line (≤160 chars) |
| `match_ended(winner_slot: int, final_snapshot: Dictionary)` | server → client | `@rpc("authority", "call_remote", "reliable", 0)` | 0 | Final result (`0` draw, `1` host, `2` guest) + closing snapshot |

Outgoing wrappers (`request_move`, `request_stop`, `request_attack`, `send_session_started`, `send_snapshot`, `send_feedback`, `send_match_ended`) check connection/server state and payload limits before calling `rpc_id`. The bridge never contains gameplay rules; it authenticates, rate-limits, validates shape/bounds, and emits plain signals that `NetworkDuel` maps to service calls or presentation.

### Client → server commands are intent-only

- The guest cannot send positions, velocities, health, cooldowns, ownership, damage, or a winner. `submit_move` carries only a destination; `submit_attack` carries only a target slot; `submit_stop` carries nothing.
- The server **never trusts a peer id in the payload** — none exists. It derives the sender from `multiplayer.get_remote_sender_id()`, requires the sender to equal the single admitted remote peer id (`_allowed_remote_peer_id`), and maps that sender to slot 2 / `CrimsonKnight`. The host's own hero is always slot 1 / `Knight`.
- `NetworkClientCommandEndpoint` on the guest refuses to send while disconnected, before `session_started`, or when asked to control a hero whose `owner_peer_id` is not the local slot. It returns false immediately; it never applies an order locally.
- On the host, admitted remote intents reach the same `LocalDuelCommandEndpoint` used by local input, so `HeroCommandService` (bounds, finite destination, living hero) and `CombatService` (registration, hostility, target alive, self-target, range/cooldown) perform all gameplay validation. Out-of-bounds moves are rejected with HUD feedback (`Cannot move there - outside the valley.`); dead-hero, invalid-target, and cooldown rejections follow the same paths as the local duel.
- A client selecting or clicking the host's Knight cannot control or select it: the input controller filters selection to `local_owner_id` (2 on guest), and right-clicking a non-hostile/own hero does not produce a valid attack intent.

### Server ingress hardening (implemented)

`DuelNetworkBridge._accept_server_request()` drops any inbound command unless:

1. The node is in the tree and `multiplayer.is_server()` is true (a guest ignores `any_peer` RPCs).
2. `multiplayer.get_remote_sender_id()` is a positive peer id equal to the single allowlisted remote peer (`set_allowed_remote_peer` is called only when the host admits its first peer).
3. `CommandRateLimiter.allow(sender, now)` admits the request: a sliding 1-second window with a default budget of **20 requests/second per sender**. Excess requests are dropped before reaching gameplay and emit `request_rejected(sender, &"rate_limited")`.
4. Payload checks pass: move destinations must be finite with `|x|,|y|,|z| ≤ 1024`; attack `target_slot` must be 1 or 2. Invalid payloads emit `request_rejected(sender, &"invalid_payload")` instead of reaching the services.

Rejections for the admitted peer are surfaced as reliable `feedback` error toasts. Rate-limit feedback is throttled to at most once per second so a flood cannot amplify into outbound spam; unknown senders receive no reply (and, with `max_clients = 1`, cannot establish a second session). Feedback strings sent by the host are truncated to 160 characters and rejected by the guest if oversized.

### Snapshot wire format (`DuelSnapshot`)

```gdscript
{
    "seq": 123,                       # strictly increasing positive int (<= 2147483647)
    "heroes": [
        {"slot": 1, "position": Vector3, "yaw": float, "health": float},
        {"slot": 2, "position": Vector3, "yaw": float, "health": float},
    ],
}
```

- Host builds snapshots at **20 Hz** (`SNAPSHOT_INTERVAL_SECONDS = 0.05`) from authoritative `HeroEntity.global_position`, `VisualRoot.rotation.y`, and `HeroState.get_current_health()`; delivery is `unreliable_ordered` on channel 1, so newer snapshots supersede late older ones.
- Guest validates every snapshot with `DuelSnapshot.parse(snapshot, max_health_by_slot)` before using it: exact top-level keys (`seq`, `heroes`), integer `seq`, exactly two hero entries with exact keys (`slot`, `position`, `yaw`, `health`), slots 1 and 2 present exactly once, finite bounded position (`≤ 1024`), finite bounded yaw (`≤ 1024`), `0 ≤ health ≤ max_health[slot]`. Anything malformed/oversized/non-finite is ignored. Out-of-order/duplicate `seq ≤ last_seq` snapshots are ignored.
- First snapshot and the final snapshot in `match_ended` snap poses directly; subsequent snapshots set interpolation targets (`1 - exp(-12 * delta)` position lerp, `lerp_angle` visual yaw in `_process`). Guest hero bodies have physics processing disabled and never simulate movement or combat locally.
- **Health mirroring:** the guest only applies downward changes via `HeroState.apply_damage(current_health - replicated_health)`. This keeps `HeroState` as the sole owner of health, fires `health_changed`/`died` for the HUD, and prevents a snapshot from healing the local copy. Health increases are ignored on the guest (no healing exists in the duel).
- `yaw` is the visual yaw (`VisualRoot.rotation.y`), not collision-body rotation, so client-side visual interpolation cannot affect gameplay.

## Session state machine (legacy listen-server `NetworkDuel`, removed)

`NetworkDuel.Phase` was the removed composition root's state machine; gameplay outcomes still come only from host services. Kept for protocol history.

| Phase | Side | Meaning |
|---|---|---|
| `HOST_WAITING` | Host | Server bound; input disabled; `Waiting for opponent... Port N` toast repeated every 2 s |
| `HOST_SESSION` | Host | One peer admitted, `session_started(2)` sent, input enabled, snapshots running |
| `CLIENT_CONNECTING` | Guest | Client peer created; input disabled; `Connecting to ADDRESS:PORT...` toast repeated every 2 s |
| `CLIENT_SESSION` | Guest | `session_started(2)` received, network endpoint active, input enabled |
| `MATCH_OVER` | Both | Authoritative result decided (host) / received (guest); input disabled, selection cleared, result overlay shown |
| `OPPONENT_LEFT` | Host | Guest disconnected mid-session; attacks cancelled; `OPPONENT LEFT` overlay |
| `DISCONNECTED` | Guest | Host disconnected; `DISCONNECTED` overlay |
| `FAILED` | Either | Host bind failure (`HOST FAILED`), guest connect failure/timeout/invalid slot (`CONNECTION FAILED`) |

### Flow details

1. **Host bind:** `create_server(port, 1)`. If it fails, the host shows `HOST FAILED` (`Could not host a duel on port N.`), disables input, and closes the peer. On success it waits.
2. **Guest connect:** `create_client(address, port)`. While connecting, a **6-second timeout** (`CONNECT_TIMEOUT_SECONDS`) applies until the transport connects; `connection_failed` shows `CONNECTION FAILED` immediately, and the timeout shows `CONNECTION FAILED` (`Connection to ADDRESS:PORT timed out.`). `connected_to_server` only marks transport connected — input stays disabled until `session_started(2)`.
3. **Session start:** on host `peer_connected`, the host admits only the first peer (subsequent connections are ignored; server capacity is one client), calls `bridge.set_allowed_remote_peer(peer_id)`, sends `session_started(2)`, enables its own input, and starts 20 Hz snapshots. Guest enables input and its `NetworkClientCommandEndpoint` on receiving `session_started(2)`.
4. **Gameplay:** host services tick normally. Feedback routing: move/attack rejections go only to the acting hero's owner (host HUD for slot 1, `feedback` RPC for slot 2); attack accepted and damage-resolved events go to both host HUD and guest via `feedback`. The guest never computes hits, cooldowns, deaths, or winners.
5. **Match end:** host `DuelMatchService.match_ended(outcome)` maps `player_won → winner_slot 1`, `player_lost → winner_slot 2`, `draw → 0`. Host disables input, cancels both heroes' attacks, clears selection, increments `seq`, builds a final snapshot, reliably sends `match_ended(winner_slot, final_snapshot)` if a guest is present, and shows its own overlay. Guest validates `winner_slot` (0..2), applies the final snapshot if valid, disables input/selection, and shows its own personalized overlay. Titles are from the local player's perspective (`VICTORY` / `DEFEAT` / `DRAW`).
6. **Return to menu:** pressing `Enter` (or `restart_match`) while a result/error overlay is visible calls `request_return_to_menu()`. When `NetworkDuel` is the current scene it changes to `res://scenes/menus/main_menu.tscn`; embedded test instances emit `return_to_menu_requested()`. `_exit_tree()` closes the peer, clears `multiplayer.multiplayer_peer`, resets bridge transport state, and resets `NetworkLaunchConfig`.
7. **Guest leaves mid-match:** host `peer_disconnected` cancels both heroes' attacks, disables input, clears selection, resets bridge allowlist/rate limiter, and shows `OPPONENT LEFT` / `Opponent disconnected.` with the shared result overlay. If the guest had connected but the session had not started, the host resumes `HOST_WAITING` for a new peer.
8. **Host leaves mid-match:** guest `server_disconnected` shows `DISCONNECTED` / `Host left the duel.` with input disabled. No reconnect or AI takeover is attempted.

## Disconnect and reconnect policy

### Listen-server duel (`NetworkDuel`, removed 2026-12-27; legacy protocol notes)

- **Disconnect mid-match = forfeit/abandon, no winner by game rules.** The remaining peer sees an informational overlay (`OPPONENT LEFT` or `DISCONNECTED`), not a fabricated `VICTORY`/`DEFEAT`; `Enter` returns to the main menu.
- **No reconnect window**, no state snapshot resume and no AI takeover exist in listen-server mode. This is a deliberate prototype limit, not the final policy for larger modes.

### Dedicated rooms (implemented — full details in [MULTIPLAYER_RECONNECT.md](MULTIPLAYER_RECONNECT.md))

- **Transport drop mid-match pauses, not forfeit.** `RoomRegistry.mark_disconnected` keeps the seat/slot/token reserved and marks the player `connected = false`; the room stays `in_match`, the authoritative simulation is paused (`set_paused(true)`), and every connected human receives a `match_paused` state with per-seat countdowns (~1 Hz refresh). No winner is declared and snapshots stop advancing.
- **60 s grace + token resume.** Default grace is 60 s (`--reconnect-timeout=<seconds>` or `DEDICATED_RECONNECT_GRACE`, clamped 5–300 s). On reconnect the client auto-dials the same address/port and sends `submit_resume_session(token, display_name)`. Valid resume rebinds the slot to the new peer (`rebind_slot_peer`), sends `resume_session_result` with room state and a fresh snapshot, then `match_resumed` + snapshot broadcast and unpauses once no seat is still pending. Tokens are 128-bit random hex, delivered once via `session_token`, and never exposed in room state/summaries.
- **Grace expiry = server AI takeover.** `apply_ai_takeover` converts the seat to `is_ai`, `connected = true`, `peer_id = 0`, name `"AI · <name>"` (≤ 24 chars), transfers ownership to the lowest connected human, calls `enable_ai_for_slot(slot)` and broadcasts `player_replaced_by_ai`; the room unpauses if no other seat is pending. Late resume attempts return `reconnect_expired` while the room is still `in_match`. If no connected human remains, the room closes and its simulation is freed. AI slots are rejected by `start_match` (`not_ready`) and released by `finish_match` for rematch.
- **Explicit leave still forfeits.** `submit_leave_room()` during a match is an intentional quit and uses the legacy forfeit path, cancelling any pending deadline/pause state for the room. Disconnects outside `in_match` still use the ordinary leave path.
- **Client auto-reconnect + UI.** `DedicatedRoomClient` retries every 1.5 s within the remaining grace budget, validates the resumed snapshot through the same strictly-increasing `seq` gate, emits `resumed_from_reconnect(snapshot)` on success or `reconnect_failed(reason, message)` on terminal errors (`invalid_token`, `reconnect_expired`, `not_found`, `match_not_running`). `DedicatedDuelClient` shows `ReconnectOverlay` for waiting-for-player pause, self-reconnecting, AI takeover notice and terminal failure.
- **New bridge RPCs (all reliable channel 0):** server→client `session_token(token)`, `match_paused(pause_state)`, `match_resumed(room_state)`, `player_replaced_by_ai(slot, name)`, `resume_session_result(ok, room_state, slot, snapshot, error_code, message)`; client→server `submit_resume_session(token, display_name)`.
- **Generic simulation contract.** Pause/reconnect/AI calls only the shared simulation hooks `set_paused`/`is_paused`, `enable_ai_for_slot`/`is_ai_slot`, `rebind_slot_peer`, `capture_snapshot`, `is_finished` so skirmish rooms (Agent N) can plug in. Remaining duel-specific generalization points (simulation typing, 2-slot loops, snapshot envelope validator, slot range) are listed in [`docs/integration/multiplayer_reconnect.md`](integration/multiplayer_reconnect.md).

## Room chat (implemented)

Chat is relayed by the dedicated server for lobby rooms and duels. Clients send
intent only; the server validates, sanitizes, stores (per-room `ChatHistory`
ring, max 60 entries) and delivers to receiver-filtered recipients. Full rules,
controls, notices and system-line wording are in
[TEAM_AND_GLOBAL_CHAT.md](TEAM_AND_GLOBAL_CHAT.md); integration hook snippets
are in [integration/chat.md](integration/chat.md).

| RPC (all reliable, channel 0) | Direction | Annotation | Purpose / bounds |
|---|---|---|---|
| `submit_chat(channel, text)` | client → server | `any_peer` | Chat intent. Sender authenticated from `get_remote_sender_id()` and required to be a known peer. Channel String/StringName, non-empty, ≤ 32 chars; raw text String ≤ 256 chars (`ChatPolicy.MAX_RAW_LENGTH`). Malformed/oversized → `invalid_payload` rejection, never reaches the server. Emits `chat_requested(peer_id, channel, text)`. |
| `submit_chat_history()` | client → server | `any_peer` | Requests a fresh receiver-filtered history snapshot (scene hand-off/resync). Bounded by the lobby limiter; emits `chat_history_requested(peer_id)`. |
| `chat_received(entries: Array)` | server → client | `authority` | Live chat batch (usually one entry), re-sanitized/deduped client-side; emits `chat_entries_received(entries)`. |
| `chat_history_received(entries: Array)` | server → client | `authority` | Filtered history snapshot (≤ 60), sanitized client-side; emits `chat_history_loaded(entries)`. |
| `chat_notice_received(code: StringName, message: String)` | server → client | `authority` | Short notice: `rate_limited`, `unavailable`, `empty`, `no_team`, `invalid_channel`; message sanitized ≤ 160 chars; emits `chat_notice(code, message)`. |

- **Server relay:** `DedicatedServer._on_chat_requested` checks the peer is
  seated in a room, consumes the per-peer chat limiter (`ChatRateLimiter`: 3
  messages / 3 s sliding window + 0.35 s minimum gap; every request counts
  before validation; state reset on peer register/unregister and transport
  reset), calls `RoomRegistry.add_chat_message` (message validation + storage)
  and sends `send_chat_entry` to each connected human recipient for whom
  `ChatPolicy.should_deliver` passes. Global → every peer in the room including
  sender; team → same-team peers only (roster teams when present, otherwise
  slot-as-team so 1v1 has no team channel); system → everyone (`team_id = 0`)
  or one team. AI seats never send or receive chat. System lines bypass the
  chat limiter.
- **History:** pushed to a peer on room create/join, on match start, on
  successful resume and on `submit_chat_history` (seated known peers only),
  filtered per receiver by team. Cleared when the room is closed/erased;
  preserved across `finish_match` for rematches. Chat entries never contain
  reconnect tokens and chat is **not** exposed in `get_room_state()` or room
  summaries.
- **System lines:** join/leave, `Match started.`, `"<Name> lost connection —
  game paused."`, `"AI now controls <Name>'s forces."` (the `AI · ` prefix is
  stripped for chat only), `"<Name> reconnected."`, match result (duel/team
  wording) and forfeit result before the leave line on explicit mid-match
  leave.
- **UI hosts:** `ServerBrowser` embeds a 5-line `ChatPanel` card in the lobby
  box (no toggle/close, always marked read while visible, TEAM dimmed in duel
  rooms). `DedicatedDuelClient` mounts a `ChatPanel` on `ChatLayer` (layer 12,
  above `MatchHud` 10 and below `ReconnectLayer` 20), hidden and closed while
  paused/reconnecting/terminal/result overlay is visible; Enter opens chat only
  during an active match, Esc closes chat before pause/result handling, and
  result Enter/Esc still work. Panel/toggle dock above the HUD controls card.
- **Tests:** `tests/integration/test_chat_relay.gd`,
  `tests/integration/test_chat_ui_wiring.gd`,
  `tests/unit/test_{chat_policy,chat_history,chat_rate_limiter}.gd`,
  `tests/integration/test_chat_panel.gd`, extended
  `tests/unit/test_{room_registry,dedicated_bridge_protocol,dedicated_ui_scenes}.gd`,
  and the 2-client ENet test `tests/multiplayer/chat_runner.gd` +
  `run_chat_network_test.sh`.

## Security properties and limitations

**Implemented today**

- Server authority: all gameplay rules, cooldowns, damage, health, death, and result live on the host services; guest RPCs are intents only.
- Sender authentication from the transport (`get_remote_sender_id()`), single-peer allowlist, loopback of RPCs ignored on non-server peers.
- Bounded payload validation (finite bounded move destination, attack target slot 1..2, feedback length, snapshot schema/range/finiteness/max-health validation).
- Per-sender sliding-window rate limit (20 requests/s) with throttled rate-limit feedback.
- Client snapshot sequence monotonicity, downward-only health mirroring, physics disabled on guest hero bodies.
- Result/winner only ever transmitted by the authority; guest validates the winner slot range and snapshot before display.
- Server-authoritative chat: sender derived from transport, raw payload bounded (≤ 256 chars), text sanitized/truncated to 160 chars, per-peer rate limit (3 / 3 s + 0.35 s gap), team messages addressed server-side only to same-team peers, client re-sanitizes every inbound entry/history batch, tokens never sent in chat payloads, chat excluded from room state/summaries.

**Not implemented yet / known limitations**

- **Listen-server host was also a player (mode removed).** The removed listen server trusted its host process; only hostless dedicated rooms remain, in [DEDICATED_SERVER.md](DEDICATED_SERVER.md) (still no export preset; run the scene from the project).
- **No authentication/accounts, encryption, or matchmaking.** Anyone who can reach the UDP port can attempt to connect (listen-server: single guest; dedicated: up to `max_rooms * 2 + 16` peers, room code not secret). Reconnect tokens are unencrypted bearer secrets in memory only (no account binding, lost on server restart); do not expose the server to untrusted networks without a VPN/firewall.
- **Legacy listen-server limitations (mode removed):** it had no reconnect/resume, no spectators, no more than one remote client, no lobby/team assignment and no rematch handshake. Dedicated rooms have a 2-player lobby, ready-up, rematch, pause-on-disconnect, token resume, AI takeover and the reconnect overlay, but still have no spectators, teams or >2 players per room (skirmish rooms pending).
- **No sequence/request IDs on commands.** Each command is idempotent enough for the duel (move/stop/attack are last-writer-wins orders), but duplicate-replay protection and spending-idempotency will be required once economy/construction/production commands exist.
- **No lag compensation, rollback, or client prediction** for the guest's own hero; the guest renders at snapshot rate with interpolation (~50 ms at 20 Hz), so guest movement/attack feedback feels slightly delayed on high-latency links.
- **Unreliable snapshots** may drop under loss; the next snapshot arrives ~50 ms later. Reliable events (session start, feedback, match end) are ENet reliable on channel 0.
- **No latency/packet-loss simulation tooling or performance/load benchmarks**; only the two-process localhost test exists (see [TESTING.md](TESTING.md)).
- **Removed listen-server headless launch loaded presentation nodes.** The deleted `NetworkDuel` ran a shared match scene with HUD/camera/sky even with `--headless`. The dedicated server (`DedicatedServer` + `DuelRoomSimulation`) is a separate presentation-free composition root that hides hero visuals and creates no camera/HUD, and runs multiple rooms; profiling and a server-safe entity representation remain M6 work.
- **Interest management** is trivially "send both heroes to both peers" in both modes; there is no spatial partitioning/fog-of-war filtering yet.
- **Chat limits:** "global" means everyone in the same room (no server-wide or cross-room channel); chat is in-memory only (lost on room close/server restart), has no moderation/profanity filter or report log, and is not yet wired into offline skirmish or Agent N skirmish rooms (hooks are ready; see [integration/chat.md](integration/chat.md)).

## Dedicated-server slice (implemented) and remaining M6 work

A hostless headless server and online rooms are implemented; see [DEDICATED_SERVER.md](DEDICATED_SERVER.md) for launch, protocol, security and tests. Completed from the old plan: a presentation-free server composition root (`DedicatedServer`), remote-only slots (no server player), lobby/ready/rematch, per-peer rate limits, sender validation, multiple concurrent rooms and a real multi-process ENet test. Remaining M6+ work:

1. Add a dedicated-server export preset and validate it separately from running the scene from the project.
2. Add request IDs/sequence numbers for economic and construction commands, replay protection, and atomic spend semantics.
3. Generalize the reconnect/pause/AI-takeover flow to skirmish rooms (2–4 players, teams, full-state resync) following [`docs/integration/multiplayer_reconnect.md`](integration/multiplayer_reconnect.md); duel reconnect is implemented.
4. Add interest management/spatial cells before scaling entity counts (more units/buildings or larger maps).
5. Add automated latency/jitter/packet-loss tests, cross-player abuse tests, load/performance budgets, and authentication/encryption for untrusted networks.

## Related files

- `scripts/networking/duel_network_bridge.gd` — RPC boundary, sender allowlist, rate/payload validation.
- `scripts/networking/duel_snapshot.gd` — snapshot build/parse/validation.
- `scripts/networking/command_rate_limiter.gd` — pure sliding-window rate limiter.
- `scripts/networking/network_client_command_endpoint.gd` — guest intent endpoint.
- `scripts/networking/network_launch_config.gd` — static launch-intent helper (kept for tests; the main menu no longer writes it after the local/LAN duel removal).
- ~~`scripts/presentation/match/network_duel.gd` / `scenes/match/network_duel.tscn`~~ — deleted 2026-12-27 with the LAN listen-server duel entry; see [`docs/integration/duel_removal.md`](integration/duel_removal.md).
- `tests/unit/test_network_protocol.gd` — retained protocol unit tests (bridge/snapshot/rate limiter/launch config). ~~`tests/multiplayer/duel_network_runner.gd`, `tests/multiplayer/run_duel_network_test.sh`~~ — deleted with the mode; see [TESTING.md](TESTING.md) for the dedicated multi-process tests.
- Dedicated mode: `scripts/networking/dedicated/*`, `scripts/domain/network/reconnect_policy.gd`, `scripts/ai/duel_ai_controller.gd`, `scripts/networking/{dedicated_room_client,room_chat_client,dedicated_connection_state}.gd`, `scripts/domain/chat/*`, `scripts/presentation/hud/{chat_panel,chat_panel_style,chat_panel_builder}.gd`, `scripts/presentation/menus/server_browser.gd`, `scripts/presentation/match/{dedicated_duel_client,duel_chat_controller,reconnect_overlay}.gd`, `scenes/server/dedicated_server.tscn`, `scenes/multiplayer/server_browser.tscn`, `scenes/match/dedicated_duel.tscn`, `scenes/bootstrap/chat_review.tscn`, `tools/start_dedicated_server.sh`, `tests/unit/test_dedicated_*.gd`, `tests/unit/test_room_registry.gd`, `tests/unit/test_duel_room_simulation.gd`, `tests/unit/test_reconnect_policy.gd`, `tests/unit/test_reconnect_overlay.gd`, `tests/unit/test_chat_*.gd`, `tests/integration/test_dedicated_reconnect_flow.gd`, `tests/integration/test_chat_*.gd`, `tests/multiplayer/dedicated_*`, `tests/multiplayer/chat_runner.gd`, `tests/multiplayer/run_chat_network_test.sh`, `docs/DEDICATED_SERVER.md`, `docs/MULTIPLAYER_RECONNECT.md`, `docs/TEAM_AND_GLOBAL_CHAT.md`, `docs/integration/multiplayer_reconnect.md`, `docs/integration/chat.md`.

## Skirmish rooms (P0-05 server core, implemented)

The dedicated server now supports authoritative 2–8 player skirmish rooms in
addition to duel rooms; see [integration/skirmish_rooms.md](integration/skirmish_rooms.md)
for the full RPC table, validation rules, lifecycle/reconnect policy, tests and
lead integration snippets. Summary:

- `RoomRegistry` keeps duel defaults (capacity 2) and supports map-size expansion
  (2/4/6/8 seats clamped by server `max_players_per_room`), host-only atomic
  room settings (seed, teams, nations, AI/open/closed seats, team cycling), AI
  takeover for any slot of a live skirmish simulation, team ids for chat, and
  derived room `mode`/`max_players`/`host_peer_id`/`roster` fields.
- `DedicatedServerBridge` adds `submit_room_settings`, `submit_skirmish_command`
  and reliable `room_skirmish_events`; `room_snapshot` also carries
  `{kind:"skirmish", seq, tick, elapsed, players, entities, winner_player_id,
  winner_team_id}` envelopes. Legacy duel routing stays duel-only.
- `SkirmishRoomSimulation` (server) and `SkirmishRoomClient` (headless mirror)
  implement the skirmish command/event/snapshot protocol with request-id
  dedupe, stale detection, 20/s per-seat rate limiting, pause/resume, peer
  rebind, AI takeover and a single server-authored result.
- Presentation is intentionally not wired here (no lobby UI, HUD or network
  skirmish match scene); `SkirmishRoomClient` is ready for the lead integration
  described in the integration doc.
