# Reconnect Integration Notes (Skirmish Rooms / Agent N)

Status: **reconnect policy is implemented for dedicated duel rooms** (Agent R,
see [`docs/MULTIPLAYER_RECONNECT.md`](../MULTIPLAYER_RECONNECT.md)). The shared
server/registry/bridge/client plumbing is generic, but **dedicated skirmish
rooms (`SkirmishRoomSimulation`) are not wired yet** — Agent N must connect the
skirmish room simulation and client mirror to the contract below when phase 4
lands. This note records the exact hooks, payload expectations and the places
where the current code is still duel-specific.

## Already reusable (do not duplicate)

- **Registry semantics** in `RoomRegistry`: tokens (`make_token` 32 lowercase
  hex), `connected`/`is_ai` flags, `mark_disconnected`, `resume_session`,
  `apply_ai_takeover`, `_expired_tokens` (`reconnect_expired` while room is
  `in_match`), owner transfer to lowest connected human, `finish_match` AI-slot
  release, `get_connected_peers`, `get_token_for_peer`/`get_room_for_token`,
  close-room on zero connected humans. Tokens never appear in
  `get_room_state()` or summaries.
- **Server reconnect flow** in `DedicatedServer`: `_handle_match_disconnect`
  (pause + deadline + `match_paused`), `advance_server_time` (clock, deadline
  expiry, ~1 Hz pause refresh), `_apply_ai_takeover`
  (`enable_ai_for_slot` + `player_replaced_by_ai` + unpause / all-humans-gone
  close), `_on_resume_session_requested` (`resume_session` +
  `rebind_slot_peer` + `capture_snapshot` + `resume_session_result` +
  `match_resumed` + snapshot broadcast), explicit-leave forfeit cancelling
  deadlines. These paths call only the simulation interface listed below.
- **Bridge messages** on `/root/DedicatedServer/Bridge`:
  `session_token`, `match_paused`, `match_resumed`, `player_replaced_by_ai`,
  `resume_session_result`, `request_resume_session`/`submit_resume_session`,
  with validation, rate limiting, channel 0 reliable delivery and signals on
  both sides.
- **Client state machine** in `DedicatedRoomClient`: token persistence
  (`DedicatedConnectionState.remember_token`), pause state tracking,
  auto-reconnect retry loop, budget/override, terminal failure handling,
  `resumed_from_reconnect(snapshot)`, address/port restoration in
  `adopt_persistent_connection()`.
- **Presentation overlay** `ReconnectOverlay` with
  `show_waiting`/`show_waiting_many`/`show_self_reconnect`/`show_ai_takeover`/
  `show_failed`/`update_countdown`/`hide_overlay`. It is presentation-only and
  can be dropped into the skirmish network match HUD layer.

## Required room-simulation contract

`SkirmishRoomSimulation` must implement the same methods the server calls on
`DuelRoomSimulation` today (the server should be generalized to a shared
interface/base or duck-typed `RoomSimulation` type):

| Method | Required behavior for skirmish |
|---|---|
| `configure(room_id, slot_peers, on_snapshot, on_finished, on_feedback)` | Build the authoritative `SkirmishWorld` from the validated lobby roster/map seed/options; `slot_peers` maps every active human slot to its current peer id (AI/open slots absent). All content comes from trusted server data/resources, never client paths. |
| `advance(delta)` | Fixed server tick; **returns immediately while paused** (no world tick, AI, command processing, match timer, territory capture or snapshot timer). Steps AI controllers only from here (disable their own frame processing). Emits snapshot/command events via callbacks. |
| `set_paused(paused)` / `is_paused()` | Freeze/resume authoritative simulation exactly. `capture_snapshot()` must still work while paused. |
| `rebind_slot_peer(slot, new_peer_id)` | Update slot↔peer maps so future feedback and snapshots route to the resumed peer. Reject AI slots, finished/shutdown sims, invalid slots or a peer already bound to another slot; remove the old peer mapping. |
| `enable_ai_for_slot(slot)` / `is_ai_slot(slot)` | Convert a disconnected human's skirmish side to server AI: roster `set_player_kind(slot, &"ai")` (keep nation, team, color, player id/owner slot); spawn/attach `SkirmishAiController` for that player id; enable it; clear/ignore the old peer routing. Idempotent; returns `true` on success. Player intents for that slot are rejected with feedback `"AI controls this hero."` (or skirmish equivalent). AI stays active until match ends; `finish_match`/room reset releases the AI seat back to open per roster rules. |
| `capture_snapshot()` | Build a full authoritative resync payload for a resumed client (world entities, positions, health, economy, construction/production queues, territory, score, phase, tick/command-log tail as designed in the skirmish contract) and **increment the snapshot sequence**. Used while paused and for final results. |
| `is_finished()` / `shutdown()` | Report match completion; cancel orders/AI, disconnect callbacks, free children safely on teardown (defer freeing while the server parent is exiting the tree). |
| `get_peer_for_slot(slot)` / `get_slot_for_peer(peer_id)` | Used by server snapshot/feedback routing; AI/disconnected slots must not resolve to a stale human peer. |

Intent handling can stay skirmish-specific (`apply_*` or command-request
methods), but **all gameplay gates must be enforced inside the simulation**
(paused → feedback `"Match is paused."`; AI slot → reject; finished → reject;
ownership/bounds/cost validated server-side). The server must never let a
client bypass pause or AI control by sending a different RPC.

## Duel-specific places Agent N must generalize

These are the exact remaining hard-coded duel assumptions in shared code
(grep for `DuelRoomSimulation` / `DuelSnapshot` / `SLOT_ONE`):

1. **`DedicatedServer` simulation type and slot loops.**
   - `_simulations` and helpers (`get_simulation`, `_start_room`,
     `_physics_process`, `_on_simulation_snapshot`, `_on_simulation_finished`,
     `_route_match_intent`, `_handle_leave`, `_free_simulation`,
     `_apply_ai_takeover`, `_on_resume_session_requested`,
     `_broadcast_snapshot_to_connected`) are typed `DuelRoomSimulation`.
     Introduce a shared room-simulation interface/base (or typed union) and
     pick `DuelRoomSimulation` for 2-human/no-AI rooms vs `SkirmishRoomSimulation`
     for AI slots, >2 active players or team play inside `_start_room`.
   - `_start_room` currently builds `slot_peers` for slots 1..2 only; build it
     from the registry/roster active human slots (up to the skirmish roster
     limit) and skip AI/open/closed slots.
   - `_on_simulation_snapshot` and `_broadcast_snapshot_to_connected` iterate
     the hard-coded `[SLOT_ONE, SLOT_TWO]`. Iterate connected, non-AI human
     slots instead (skip AI-taken slots and peers with no live bridge peer).
   - `_on_simulation_finished(room_id, winner_slot, final_snapshot)` and
     `RoomRegistry.finish_match` assume a 1..2 winning slot; extend winner
     encoding/team result handling consistently with the skirmish room
     contract while keeping duel results (`0` draw, `1`/`2` slots) unchanged.
2. **Registry capacity.** `RoomRegistry.MAX_PLAYERS_PER_ROOM = 2` and slot
   loops (`range(1, MAX_PLAYERS_PER_ROOM + 1)`) are duel-sized. Parameterize
   room `max_players` from the roster/mode (duel stays 2; skirmish up to the
   map/roster limit) without changing token, `connected`, `is_ai`, ownership
   transfer, resume or AI-takeover semantics. `start_match` must keep rejecting
   disconnected humans and AI seats as not ready; tokens stay stable across
   rematches.
3. **Bridge snapshot validation.** `DedicatedServerBridge.send_room_snapshot`
   and `send_resume_session_result` (server-side wrapper) and the client
   `resume_session_result` RPC handler validate snapshots with
   `DuelSnapshot.parse(snapshot).is_empty()`. Add a skirmish snapshot envelope
   validator (bounded, finite, room/tick/seq/checksum shape) and dispatch by
   snapshot kind or room mode. Snapshot payloads must remain bounded and
   validated before any `rpc_id`/signal emission; `room_snapshot` stays
   `unreliable_ordered` channel 1, resume result snapshot stays reliable channel
   0.
4. **`DedicatedRoomClient` snapshot/slot assumptions.**
   - `_accept_snapshot` and `_finish_reconnect_success` call
     `DuelSnapshot.parse(...)`; replace with pluggable validation per room
     mode/snapshot kind while keeping the same-room-id and strictly increasing
     `seq` gate shared by live and resumed snapshots.
   - `restore_room_context`, `_finish_reconnect_success` and
     `DedicatedConnectionState.has_room_context` accept only slots 1..2; widen
     to the roster slot range (duel stays 1..2). `DedicatedDuelClient` remains
     slot-1/2; skirmish network client uses the same `DedicatedRoomClient`
     state machine and slot value from the room state.
   - Duel intent senders (`request_move`/`stop`/`attack`) stay duel-only; add
     skirmish command-request senders on `DedicatedRoomClient` (or a skirmish
     command endpoint backed by it) with the same `can_issue_commands()`
     gating so paused/AI/finished phases never send locally applied orders.

## Client resync and pause UI for skirmish

- **Pause:** on `match_paused_received` disable local command input, freeze
  client-side interpolation/mirror prediction and show team-shared
  `ReconnectOverlay` via `show_waiting(name, seconds)` or
  `show_waiting_many(count, seconds)`. Refresh the countdown from each ~1 Hz
  pause broadcast; do not run gameplay timers/AI locally. On
  `match_resumed_received` hide the overlay (unless an AI notice is showing),
  replace room state and re-enable input only when the local seat is a
  connected human and the match phase allows commands.
- **AI notice:** `player_replaced_by_ai_received(slot, name)` updates the
  roster display (`is_ai = true`, `connected = true`, AI name) for every
  player and shows `show_ai_takeover(name)` for other seats. The local seat
  never receives this while connected; a disconnected local player learns its
  fate from `resume_session_result(false, ..., &"reconnect_expired", ...)` and
  shows `show_failed(message)` with token cleared.
- **Self reconnect:** reuse `DedicatedRoomClient` auto-reconnect; overlay
  `show_self_reconnect(remaining)` while `is_reconnecting()`, hide on
  `resumed_from_reconnect(snapshot)` after resync, `show_failed(message)` on
  terminal `reconnect_failed`. Keep `Enter`/`Esc` on the failed overlay to
  return to the browser/menu.
- **State resync order on resume:**
  1. Server calls `capture_snapshot()` while paused (full authoritative state,
     incremented `seq`) and sends it in `resume_session_result(ok=true, ...)`.
  2. Resumed client validates the envelope/schema, applies the full state
     (world entities/buildings/territory/economy/score/phase, roster with
     `is_ai` flags), and replays/aligns any command-log tail included in the
     snapshot per the skirmish contract before accepting live deltas.
  3. Server unpauses (if no other pending seat), sends `match_resumed` and the
     fresh snapshot to connected humans; subsequent live snapshots/deltas have
     higher sequence/tick numbers and are accepted normally. Duplicate seq is
     ignored.
  4. If another human is still pending, the resumed client stays paused and
     receives the fresh `match_paused` state; the match must not tick until
     every pending seat resolves.
- **Fog/teams:** `room_state` and pause state are shared per room; team chat
  and pause UI are team-shared as required by the skirmish/chat contracts. Do
  not leak hidden enemy state through resume snapshots — apply the same
  visibility/interest filtering used for live snapshots. AI takeover keeps the
  disconnected player's nation/team so the AI continues their side.

## Skirmish acceptance checklist (phase 4)

- [ ] `SkirmishRoomSimulation.set_paused(true)` freezes world tick, AI, match
      timer, territory capture, economy and snapshot emission; `capture_snapshot()`
      still returns full state.
- [ ] Human transport drop in an active skirmish room pauses all humans,
      broadcasts `match_paused` (~1 Hz) and reserves the slot/token; no
      forfeit/result is emitted.
- [ ] Resume within grace rebinds slot→peer, sends full resync snapshot and
      `match_resumed` to all connected humans; the resumed client's mirror
      continues without desync/checksum error and paused commands are rejected.
- [ ] Grace expiry converts the slot via roster `set_player_kind(slot, ai)` +
      `SkirmishAiController`, keeps nation/team, broadcasts
      `player_replaced_by_ai`, unpauses when no pending seats remain and lets
      the AI play the side to a valid match result.
- [ ] Late resume after takeover returns `reconnect_expired` with the contract
      message; zero connected humans after takeover closes the room/frees the
      simulation; explicit leave still forfeits.
- [ ] Pause/reconnect/AI notes appear in the skirmish HUD using
      `ReconnectOverlay` at 1600×900 and 1280×720, including multi-player
      waiting count and team-shared visibility.
- [ ] Tokens never appear in room state, summaries, snapshots or logs.
- [ ] Existing duel reconnect tests (`tests/unit/test_reconnect_*.gd`,
      `tests/unit/test_room_registry.gd`, `tests/unit/test_duel_room_simulation.gd`,
      `tests/integration/test_dedicated_reconnect_flow.gd`,
      `tests/multiplayer/run_dedicated_reconnect_test.sh`) plus dedicated and
      listen-server regressions stay green after generalization.

## Pitfalls to avoid

- Do not implement a parallel reconnect loop in the skirmish client: extend
  `DedicatedRoomClient`/bridge and reuse tokens, pause state and error codes.
- Do not step `SkirmishAiController` per frame on the server; step AI inside
  the simulation's `advance(delta)` after the pause early-return so pause and
  deterministic ticks hold.
- Do not snapshot only a checksum: resumed clients need full authoritative
  state (or snapshot + command-log tail) to rebuild the deterministic mirror.
- Do not reuse the old peer id after resume/AI conversion; always route by the
  current slot↔peer maps and drop old peer ids from bridge/broadcast targets.
- Do not free the simulation or clear deadlines during explicit leave without
  clearing the room's pause throttle state; do not leave stale deadlines when a
  match finishes or a new match starts.
