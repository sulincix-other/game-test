# Skirmish rooms — server core integration (P0-05, contract §6 + §8)

**Status: server core implemented and tested; UI/network-match scene wiring pending lead integration.**
This slice adds authoritative 2–8 player skirmish rooms to the headless dedicated
server while keeping the existing 1v1 duel flow, reconnect/pause/AI-takeover
semantics and chat behaviour intact. It does not add menu, lobby, HUD or
`skirmish_match` presentation code; the client endpoint is a headless mirror
(`SkirmishRoomClient`) ready for a future network match scene.

## Owned files

| File | Role |
|---|---|
| `scripts/networking/skirmish/skirmish_room_simulation.gd` | Authoritative skirmish room simulation: builds a hidden `SkirmishWorld` from the room's `MatchRoster`, ticks it, emits 20 Hz snapshots + reliable event batches, validates/executes seat commands with request-id dedupe, stale detection and a 20/s per-seat rate limit; pause/resume, peer rebind, AI takeover for any slot and a single result broadcast. |
| `scripts/networking/skirmish/skirmish_snapshot.gd` | Strict snapshot + reliable-event codec (`build`, `parse`, `is_skirmish_snapshot`, `sanitize_event`, `make_player_entry`, `make_entity_entry`). Envelope `{kind:"skirmish", seq, tick, elapsed, players, entities, winner_player_id, winner_team_id}`. |
| `scripts/networking/skirmish/skirmish_room_client.gd` | Client-side skirmish mirror (lobby/roster state, host settings request, monotonic command intents + convenience wrappers, validated snapshot sequence, deduped event queue, pause/resume, feedback, AI takeover, match result/resume). |
| `scripts/networking/dedicated/room_roster_support.gd` | Pure roster helpers used by `RoomRegistry`: validation/start readiness, atomic settings apply, summaries, slot/team helpers, chat team ids. |
| `scripts/networking/dedicated/skirmish_bridge_sanitizer.gd` | Wire gates for room settings, skirmish commands, events, room summaries and chat payloads. |
| `scripts/networking/dedicated/room_chat_relay.gd` | Chat relay extraction kept in its own small module. |
| `scripts/networking/dedicated/bridge_transport_guard.gd` | Outbound transport/peer preconditions and room-state shape gate. |
| `scripts/networking/dedicated/room_registry.gd` | Room lifecycle for 2–8 seats: default duel roster, join/open-slot fill, host-only settings, derived `mode`/`max_players`/`host_peer_id`/`roster`, team chat ids, forfeit/finish release rules. |
| `scripts/networking/dedicated/dedicated_server_config.gd` | `MAX_PLAYERS_PER_ROOM=8`, `MIN_PLAYERS_PER_ROOM=2`, clamped `max_players_per_room`, `--max-players` / `--max-players-per-room`. |
| `scripts/networking/dedicated/dedicated_server_bridge.gd` | New RPCs (`submit_room_settings`, `submit_skirmish_command`, `room_skirmish_events`), slot bounds 1..8 / winner 0..8, room-snapshot envelope routing. |
| `scripts/networking/dedicated/dedicated_server.gd` | Routes host settings, seat commands, skirmish snapshots/events, pause/rebind/AI takeover, forfeit and finish results; duel routing stays duel-only. |
| `tests/unit/test_skirmish_room_simulation.gd` | Codec, simulation and client mirror unit tests. |
| `tests/unit/test_room_roster_settings.gd` | Registry capacity, roster/settings/AI/team/chat unit tests. |
| `tests/multiplayer/skirmish_room_runner.gd` + `run_skirmish_room_test.sh` | Real multi-process ENet test: headless server + 2 clients + 1 AI slot. |

Legacy test expectation updates were minimal and limited to the new defaults
(room capacity/host fields/roster summaries); duel reconnect flow tests keep
their original assertions apart from health caps matching current hero data
(see Validation).

## Protocol additions (RPC table)

All RPCs live on `/root/DedicatedServer/Bridge` (`DedicatedServerBridge`).
Client→server intents authenticate the sender from `multiplayer.get_remote_sender_id()`
and never accept a client-supplied slot/player identity.

| Direction | Method / signal | Mode | Payload | Server handling |
|---|---|---|---|---|
| C→S | `submit_room_settings(settings: Dictionary)` | `any_peer`, reliable, ch 0 | Settings patch (see below) | Lobby rate limiter (10/s) → `SkirmishBridgeSanitizer.sanitize_settings` → `room_settings_requested(peer_id, settings)` → `RoomRegistry.apply_room_settings` (host-only). Broadcasts `room_updated` to every peer in the room, system chat + room list. Invalid wire shape emits `room_feedback`/`lobby_error` via `request_rejected`. |
| C→S | `submit_skirmish_command(request: Dictionary)` | `any_peer`, reliable, ch 0 | Command intent with monotonic `request_id` | Match rate limiter (20/s) → `sanitize_command` → `skirmish_command_requested(peer_id, request)` → `DedicatedServer` maps peer→seat via simulation (never from payload) → `SkirmishRoomSimulation.handle_command(slot, request)`. |
| S→C | `room_skirmish_events(events: Array)` | `authority`, reliable, ch 0 | Batch of sanitized events, ≤5 per packet, monotonic `seq` | Emitted from `SkirmishRoomSimulation` events to every non-AI human peer in the room; client signal `skirmish_events_received`. |
| S→C | `room_snapshot(room_id, snapshot)` | `authority`, unreliable_ordered, ch 1 | `{kind:"skirmish", ...}` or legacy duel envelope | Same RPC as duel; bridge validates/clamps and client endpoint parses with `SkirmishSnapshot.parse`. ~20 Hz (0.05 s cadence, max 4 catch-up snapshots per tick). |
| S→C | `room_updated`, `room_started`, `room_match_ended`, `room_feedback`, `match_paused`, `match_resumed`, `player_replaced_by_ai`, `resume_session_result`, `room_left` | existing | Existing payloads, extended slots/roster | Slot validation now accepts 1..8 (`is_valid_player_slot`) and winner 0..8 (`is_valid_room_winner_slot`); duel helpers remain 1..2 / 0..2. |

Client bridge helpers added: `request_room_settings(settings) -> Error` and
`request_skirmish_command(request) -> Error` (both sanitize locally and return
`ERR_INVALID_PARAMETER` on malformed payloads, `ERR_UNCONFIGURED` when not a
connected client).

## Room settings

`RoomRegistry.apply_room_settings(peer_id, settings)` validates everything on a
candidate copy of the roster and applies atomically. Error codes:
`not_in_room`, `room_in_match`, `not_host`, `invalid_settings`,
`capacity_exceeded` (map size capacity > registry cap), `slot_occupied`
(shrinking over a human, changing a human seat's kind, or slot/human conflict).

Allowed keys (strict allowlist, duplicate/non-string keys rejected):

- `map_size` / `size_id`: `duel` (2), `four` (4), `six` (6), `eight` (8), `huge` (capacity bounded by server `max_players_per_room`). Expanding opens new seats; shrinking rejects if a human sits beyond the new capacity.
- `seed`: integer `0..MAX_SEED`.
- `team_mode`: `auto`, `ffa`, `two_teams`, `three_teams`, `four_teams` (validated against active player count at start).
- `slots`: `{slot: {kind?, nation_id?, team_id?, cycle_team?}}`; `kind` may be `open`, `ai`, `closed` (never `human`); `nation_id` must resolve in `NationRegistry`; `team_id` 1..8 (active seats only); `cycle_team` bool advances to the next team and cannot combine with `team_id`.
- `add_ai` (bool): promotes the lowest open seat to AI.
- `remove_ai` / `cycle_team` (slot 1..8): removes an AI seat to open / cycles that active seat's team.

Derived room state fields: `mode` (`skirmish` when the roster needs the
skirmish simulation: AI seats, >2 players, explicit non-auto/non-FFA team mode,
or a shared team of ≥2 active seats; otherwise `duel`), `max_players`,
`host_peer_id`, and `roster` (`size_id`, `seed`, `team_mode`, `slots` without
`capacity` — derive capacity with `MatchRoster.from_dict(roster).get_capacity()`).
Room summaries add `mode`, `max_players`, `host_peer_id`, `size_id`,
`player_count` and bounded `player_names`.

## Skirmish command validation (server-authoritative)

Commands accepted on a live, unpaused, controllable human seat:

| Action | Required keys | Extra validation |
|---|---|---|
| `move` | `entity_ids` (1..64 ids), `destination` (`Vector3`) | finite, `abs(coord) <= 1024`; world validates ownership/bounds/terrain |
| `stop` | `entity_ids` | same |
| `attack` | `unit_ids`, `target_entity_id` | target id `1..MAX_ID` |
| `gather` | `worker_ids`, `node_entity_id` | node id `1..MAX_ID` |
| `build` | `worker_ids`, `building_id` (id string), `position` (`Vector3`) | id regex `[a-z0-9._-]{1,64}`; position bounds; world validates cost/placement |
| `train` | `building_entity_id`, `unit_id` (id string) | id regex; world validates ownership/cost/unlocks/queue |
| `research` | `tech_id` (id string) | id regex; world validates prerequisites/cost |
| `advance_age` | none | world validates age/prerequisites/cost |

Every payload must carry `request_id` (int `1..MAX_ID`), must not contain
unknown keys (including `player_id`, `slot`, `owner`), and every id array must be
bounded (`1..64` entries, each int `1..MAX_ID`). Execution order in
`SkirmishRoomSimulation.handle_command`:

1. Match over → `"Match has ended."` error feedback, reject.
2. Paused → `"Match is paused."` error feedback, reject.
3. Non-human/AI/unbound seat → reject (AI-controlled feedback for AI seats).
4. Schema-invalid request id → `"Invalid command."`, reject.
5. Duplicate `request_id` already seen → silently ignore (no feedback, no budget spent, no double spend).
6. `request_id <= last_id` unseen → `"Stale command."` error feedback.
7. Per-seat sliding window 20 commands/s → throttled `"Too many commands - slow down."` (at most once per second).
8. Schema validation (`_validate_request`) → `"Invalid command."`; invalid schema does **not** consume the request id.
9. Record request id, execute against `SkirmishWorld`, flush reliable events; world-rejected valid commands **do** consume the request id (idempotency safe), and only world-accepted commands return `true`.

## Lifecycle, result and reconnect policy

1. Host creates a room: default roster is `duel` (capacity 2, slot 1 human, slot 2 open; a third join fails `full`).
2. Host sends settings (map size, teams, AI, seed, nations, open/closed seats); every update is broadcast to room members.
3. Humans join lowest open seat; ready-up (`set_ready`) starts the match only when every human is ready, no open seat remains within capacity, seats beyond capacity are closed, and `MatchRoster.validate_for_start()` passes (connected humans, ≥2 active players, valid team mode for player count).
4. Server creates `SkirmishRoomSimulation` when room mode is skirmish (otherwise the existing `DuelRoomSimulation`), maps transport peers to seats, sends `room_match_starting` then `room_started`.
5. Simulation owns the hidden `SkirmishWorld`, advances it on the server frame loop, sends snapshots to non-AI human peers and reliable event batches (`building_placed`, `building_completed`, `unit_trained`, `entity_removed`, `research_started`, `research_completed`, `age_advance_started`, `age_advanced`, `player_eliminated`, `match_ended`, `capture`). Events with no world source yet (e.g. capture) are supported by the codec.
6. Match end has two paths: the world ends a match (`_on_world_match_ended`) or an explicit mid-match leave forfeits to the first remaining connected human (`_handle_leave`). `finish_match` resets readiness, releases AI-takenover seats to open, and keeps pure roster AI seats for rematches. The result (`room_match_ended(winner_slot, final_snapshot)`) is sent once, then the simulation is shut down.
7. Disconnect/reconnect reuses the duel policy on the same server hooks:
   - transport disconnect in-match → `mark_disconnected`, `simulation.set_paused(true)`, pause broadcast with grace deadline; snapshots/commands stop while paused;
   - resume within grace → `rebind_slot_peer(slot, new_peer)` + `capture_snapshot()` in `resume_session_result`, unpause when no other seat is pending;
   - grace expiry → `registry.apply_ai_takeover`, `simulation.enable_ai_for_slot(slot)` (any active slot, including host slot 1; roster seat becomes AI with its team/nation preserved, host migrates to the next connected human), unpause when no pending deadline remains; a room with no connected humans is closed;
   - explicit leave during a match forfeits immediately and frees the simulation.
   Pure AI seats (added through settings) reject human commands with AI-controlled feedback and never receive RPCs; AI takeover seats are released on match finish so humans can reclaim them.
8. `SkirmishRoomClient` mirrors all of this locally without predicting outcomes: snapshots require room id + strict `SkirmishSnapshot.parse` + strictly increasing `seq`; events are sanitized and deduped by `seq` into a drainable queue (`take_events()`); local command ids are monotonic and invalid local payloads do not consume an id; commands are blocked while paused, match-over, or after local AI takeover.

## Validation and test commands

```bash
# Import/class cache check
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --import

# Unit suites (grep for PASS/FAIL, SCRIPT ERROR and SUITES:)
SUITES="res://tests/unit/test_room_roster_settings.gd,res://tests/unit/test_skirmish_room_simulation.gd" \
  timeout 200 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --script /tmp/opencode/run_suite.gd

# Real ENet skirmish room test (headless server + 2 clients + 1 AI seat)
SKIRMISH_TEST_PORT=47872 SKIRMISH_TEST_LOG_DIR=/tmp/opencode/skirmish_room_run \
  timeout 140 bash tests/multiplayer/run_skirmish_room_test.sh

# Existing duel/chat/reconnect ENet regressions
DEDICATED_TEST_PORT=47863 DEDICATED_TEST_LOG_DIR=/tmp/opencode/enet_dedicated \
  timeout 180 bash tests/multiplayer/run_dedicated_server_test.sh
DEDICATED_RECONNECT_TEST_PORT=47862 DEDICATED_RECONNECT_LOG_DIR=/tmp/opencode/enet_reconnect \
  timeout 180 bash tests/multiplayer/run_dedicated_reconnect_test.sh
CHAT_TEST_PORT=47880 CHAT_TEST_LOG_DIR=/tmp/opencode/enet_chat \
  timeout 180 bash tests/multiplayer/run_chat_network_test.sh
```

The ENet skirmish test drives two real client processes with no UI scenes:
alpha hosts room-1, sets map size `four`, seed `4242`, `two_teams`, nations,
AI slot 3 + closed slot 4, readies; beta lists/joins slot 2, has a non-host
settings request rejected, readies; the match starts with AI slot 3; alpha
trains a Worker and moves a unit; both clients assert identical snapshot state
(`wood=150`, trained worker id, player-1 entity count), reliable `unit_trained`
events, forged command rejection (local extra-key payload, raw RPC with forged
`player_id`, and a valid-schema ownership forgery against alpha's town center
that spends nothing/spawns nothing), and the forfeit result when beta leaves
(`winner=1, team=1`, final snapshot includes the trained worker, room returns to
`waiting`).

### Observed results (final run)

All runs below are on `/home/a/test/Godot_v4.8-stable_linux.x86_64`
(headless, Godot 4.8.stable). Each unit suite had 0 `SCRIPT ERROR`, 0 `FAIL`.

| Check | Result |
|---|---|
| `--import` | exit 0, 0 `SCRIPT ERROR` |
| `test_dedicated_bridge_protocol.gd` + `test_dedicated_server_config.gd` + `test_room_roster_settings.gd` | `SUITES: 25 tests, 0 failed` |
| `test_duel_room_simulation.gd` + `test_room_registry.gd` + `tests/integration/test_chat_relay.gd` | `SUITES: 34 tests, 0 failed` |
| `test_room_roster_settings.gd` + `test_skirmish_room_simulation.gd` | `SUITES: 23 tests, 0 failed` |
| `tests/integration/test_dedicated_reconnect_flow.gd` | `SUITES: 6 tests, 0 failed` |
| `run_skirmish_room_test.sh` (port 47873) | alpha `PASS checks=32`, beta `PASS checks=30`, `MARKER shell result PASS`; state agreed `wood=150 trained_id=<same> p1_entities=5`; only server log notice is the documented ENet MTU warning |
| `run_dedicated_server_test.sh` (port 47863) | alpha/beta/gamma PASS, `MARKER shell result PASS` |
| `run_dedicated_reconnect_test.sh` (port 47862) | alpha/beta PASS, `MARKER shell result PASS` |
| `run_chat_network_test.sh` (port 47880) | alpha/beta PASS, `MARKER shell result PASS` |
| `test_code_hygiene.gd` (last) | `SUITES: 4 tests, 0 failed` |

Notes on test maintenance:

- **Reconnect flow regression root cause (not a networking regression):**
  hero data (`data/heroes/knight.tres`, `crimson_knight.tres`) now sets
  `max_health = 520.0` (balance-owned), while old tests capped parsed health at
  `100.0`; `DuelSnapshot.parse` therefore dropped valid snapshots and the
  reconnect flow stalled. The six caps in
  `tests/integration/test_dedicated_reconnect_flow.gd` were updated to
  `{1: 1000.0, 2: 1000.0}`; the older ENet client runners now compare against
  the hero's current max health instead of hard-coded `99/100`, and the KO
  wait timeouts were raised to 45 s to match 520 HP. Duel server semantics are
  unchanged.
- **Script size budget:** `dedicated_server_bridge.gd` 974 lines (hygiene split
  count 975), `room_registry.gd` 969 (970), `dedicated_server.gd` 975 (976) —
  all within the 990-line check; helpers that were split out are listed under
  Owned files.
- **Out-of-scope unblock:** during the session a concurrent edit added duplicate
  `@export var tags` declarations in `scripts/domain/content/unit_definition.gd`
  and `building_definition.gd` (already inherited from `BaseResource`), breaking
  all script compilation; the two duplicate lines were removed to restore
  parsing. `scripts/domain/maps/map_generator.gd` was also transiently broken
  by another concurrent agent mid-session and later repaired by its owner; the
  final runs above were made after that repair and are clean.

## Known limitations

- **No UI/network match scene wiring yet.** Client presentation (lobby controls,
  skirmish HUD, 3D entity mirror, network match scene hand-off) is owned by the
  UI/presentation pass; `SkirmishRoomClient` is the headless endpoint.
- **Snapshot wire size.** Dictionary-based entity/player entries produce ~4.3 KB
  per snapshot with 2 humans + 1 AI seat, above ENet's 1392-byte MTU (Godot logs
  one unreliable-packet size warning; fragmented unreliable snapshots are more
  loss-prone). At 6–8 full seats payload size grows linearly. Interest
  management sends all active entities to every human peer; no fog/vision
  filtering or spatial culling yet.
- **Result coverage in ENet test.** The multi-process skirmish test exercises
  the server-authoritative forfeit result path; natural world victory
  (`match_ended` / final snapshot winner ids) is unit-tested in
  `test_skirmish_room_simulation.gd`.
- **Skirmish reconnect ENet coverage.** Pause/resume/rebind/AI takeover for
  skirmish rooms reuses the duel server hooks and is covered at simulation and
  client level; the multi-process reconnect script remains duel-focused.
- **Capture events.** `SkirmishSnapshot` supports the `capture` event type, but
  the current read-only skirmish world wrapper does not forward a capture-site
  signal into the simulation yet (no capture events are emitted in live
  skirmish snapshots).
- **Snapshots are sent to all humans unconditionally** (except AI-taken seats
  and paused state), and client mirror does not interpolate or predict; a
  network match scene must add its own interpolation/presentation.

## Pending lead integration snippets

### 1. Skirmish network match scene (presentation owner)

```gdscript
# Assumes the scene root is named DedicatedServer with a Bridge child
# (DedicatedServerBridge, RPC path /root/DedicatedServer/Bridge) and an
# already-connected DedicatedRoomClient that adopted the persistent peer.
var _room_client: DedicatedRoomClient = DedicatedRoomClient.new()
var _skirmish: SkirmishRoomClient = SkirmishRoomClient.new()

func _ready() -> void:
    var bridge: DedicatedServerBridge = get_node("Bridge") as DedicatedServerBridge
    _room_client.configure(bridge)
    _skirmish.configure(bridge)
    _skirmish.snapshot_accepted.connect(_on_snapshot)
    _skirmish.event_received.connect(_on_event)
    _skirmish.feedback_received.connect(_on_feedback)
    _skirmish.match_finished.connect(_on_match_finished)
    _skirmish.pause_changed.connect(_on_pause_changed)
    _skirmish.resumed.connect(_on_resumed)
    _skirmish.local_ai_takeover.connect(_on_local_ai_takeover)
    _skirmish.resume_result.connect(_on_resume_result)

func _on_snapshot(snapshot: Dictionary) -> void:
    # Render mirror only: players[player_id].wood/stone/gold/food, entities[]
    # {id, kind, owner, def_id, x, y, z, health, max_health, state, construction}.
    pass

func _unhandled_input(event: InputEvent) -> void:
    if not _skirmish.can_issue_commands():
        return  # paused, match over, spectator or AI-taken seat
    # Convert click/selection to a validated intent; the server decides success:
    # _skirmish.request_move(selected_ids, world_pos)
    # _skirmish.request_attack(selected_ids, target_id)
    # _skirmish.request_build(worker_ids, &"building.barracks", world_pos)
```

### 2. Lobby UI (host settings + ready)

```gdscript
# Render host controls from _skirmish.get_room_state() / get_roster().
# Non-host controls should be disabled; the server still rejects them.
if _skirmish.is_host():
    # Example: expand to four seats, add AI, switch to two teams, close slot 4.
    _skirmish.request_settings({
        "map_size": "four", "seed": 4242, "team_mode": "two_teams",
        "slots": {3: {"kind": "ai"}, 4: {"kind": "closed"}},
    })
    # Other valid patches: {"add_ai": true}, {"seed": 7}, {"team_mode": "ffa"},
    # {"slots": {1: {"nation_id": "nation.aurelith"}}}, {"cycle_team": 2}.

_skirmish.request_ready(true)  # all connected humans ready + closed/filled seats
```

Drive slot rows from `get_room_state()["roster"]["slots"]` (kind `human`/`ai`/
`open`/`closed`, `name`, `nation_id`, `team_id`, `ready`, `peer_id`), and show
`"Waiting for host / players"` until `_skirmish.is_in_match()`.

### 3. Server browser room summary

`DedicatedRoomClient.get_rooms()` entries now carry the extended summary; the
server-browser list can badge skirmish rooms and show occupancy without extra
requests:

```gdscript
for room: Dictionary in _browser_room_client.get_rooms():
    var mode_text: String = "Skirmish" if String(room.get("mode", "duel")) == "skirmish" else "Duel"
    var occupancy: String = "%d/%d" % [int(room.get("player_count", 0)), int(room.get("max_players", 2))]
    var size_id: String = String(room.get("size_id", "duel"))
    # host_peer_id / player_names are also available for richer rows.
```

Join/create/leave/chat RPCs are unchanged, so existing browser buttons work for
both duel and skirmish rooms; `DedicatedRoomClient` still handles
`room_updated`/`room_started`/chat/reconnect, and the skirmish scene should
adopt the persistent peer and call `_skirmish.configure(bridge)`.


---

## NET-SYNC update — compact fog-filtered replication (supersedes wire limitations above)

**Status: implemented; see `docs/integration/network_sync.md` for the full contract, format and measurements.**

The P0-05 server core above is unchanged in lifecycle/commands/events, but the
snapshot wire described in the earlier sections has been upgraded:

- **Per-viewer snapshots replace broadcast snapshots.** `SkirmishRoomSimulation`
  now emits `on_snapshot(room_id, {slot: [envelope...]})` and
  `on_event(room_id, {slot: [[events...], ...]})`; `DedicatedServer` routes each
  slot's envelopes/batches to that peer only (`room_snapshot` accepts compact
  envelopes via `SkirmishSnapshot.parse_wire`). The 2-arg callback shapes are
  the only breaking change for harnesses/tests (unit + E2E tests updated).
- **Fog/interest filtering**: own/allied entities always; enemies only per
  world fog visibility (or 55 m interest radius when fog is off); resource nodes
  only when explored/visible (fog on); players/sites global; enemy-private
  events filtered per viewer. Hidden enemy positions are absent from serialized
  frame bytes (tested).
- **Compact chunked delta codec**: `{"kind":"skirmish2","v":1,"f":PackedByteArray}`
  binary frames (0.05 m / 0.25 HP / 1% quantization, string table, delta
  updates/removals, resource stream, sites), chunked under 1064 B so each RPC
  packet stays under ENet MTU. Budgets (RPC arg bytes incl. room id):
  2p duel 2944 → **496 B** keyframe / **232 B** delta; 4p 5656 → **752/232 B**;
  8p 11108 → **856/236 B**; 8p huge 11088 → **780/232 B**; 112-entity 8p stress
  = 2 chunks, max **1168 B**, small delta **204 B**.
- **Ack/keyframe/resync**: client acks applied compact frames
  (`submit_skirmish_ack`, unreliable_ordered); deltas are computed against the
  last acked state; periodic keyframes every 20 snapshots; missing baseline
  triggers `submit_skirmish_resync` (reliable, throttled) → full keyframe.
  Reconnect/late join uses `capture_snapshot_for_slot(slot)` (fog-filtered
  legacy `SkirmishSnapshot.parse` full snapshot) + keyframe reset for that
  viewer (`rebind_slot_peer` resets sync).
- **Settings**: host room settings now also accept `starting_age_id`,
  `fog_of_war_enabled`, `fog_start_explored`, `auto_attack_enabled`,
  `heroes_enabled`, `combat_morale_enabled`, `territory_enabled`,
  `territory_time_limit`, `territory_score_target`; stored in room
  `match_options` and passed to `SkirmishWorld.configure`.
- **Commands**: 28 actions via `SkirmishCommandCodec` (adds wall line, upgrade
  building with `target_id`, specialize/drill worker, rally set/clear, assign
  build/work field, livestock move/stop/carry, embark/land, convert, hero
  move/attack/ranged/skill, recall hero, mount toggle).
- **Events**: 12 new reliable event types (building_upgraded,
  worker_specialized, hero_spawned/died/skill_used/mount_changed, wall_breached,
  tree_felled, animal_killed, livestock_owner_changed, site_captured,
  unit_converted) with per-viewer audience filtering, batch ≤ 5.
- **Resume/final snapshots** remain legacy `SkirmishSnapshot.parse` format and
  are now viewer-filtered per recipient.
- The earlier "Snapshot wire size" and "no fog/vision filtering" limitations are
  resolved for compact streaming. Follow-up: `DedicatedRoomClient` and
  `DedicatedConnectionState` are now seat-agnostic (1..8): they accept skirmish
  legacy full snapshots (stored in `get_last_resume_snapshot()`) and compact
  `"skirmish2"` header summaries via `DedicatedRoomClientSnapshots`, restore
  room context for slots 1..8, and auto-reconnect/resume skirmish seats 3..8
  (verified in-process and with a 3-client real ENet run where gamma in slot 3
  reconnects). Remaining limitations (resource streaming cadence, 55 m fog-off
  radius, explicit-leave result RPC to winner peer only) are listed in
  `network_sync.md`.


---

## NET-SYNC follow-up (NET-MATCH protocol gaps)

- `SkirmishRoomClient.restore_match_context(room_state, local_slot) -> bool`
  adopts a live room/match context in a fresh client (validated via
  `SkirmishClientContext`: seat 1..8, room id, `state=="in_match"`, roster,
  match options) and emits `match_started` once; no synthetic bridge signal.
- Compact snapshots now carry additive semantic fields behind header flag bit3
  `FLAG_EXTENDED`: building/unit `yaw` (uint8 0..2π), hero `mounted` flag,
  building production queue summary (`queue_count`, `queue_unit_id`,
  `queue_progress`), player meta (`pop_used`, `pop_cap`, `age_advancing`,
  `age_progress`, `age_remaining`, `research_id`, `research_progress`,
  `research_remaining`). Old frames without the flag decode defaults; delta
  masks 16/32/64 update yaw/queue/mounted; meta diffs against acked base.
  Client getters: `get_player_economy_state`, `get_population_state`,
  `get_age_progress`, `get_research_state`, `get_researches`,
  `get_building_production_state`. Keyframe RPC budgets: 2p 516 B, 4p 800 B,
  8p eight 924 B, 8p huge 848 B (≤ 1064 B/frame, 3-chunk 112-entity stress
  1168 B max RPC).
- Explicit leave/forfeit in 3+ human rooms sends viewer-filtered final
  snapshots and `room_match_ended` to every remaining connected human with the
  same winner slot (2-player/duel behavior unchanged).
- Host settings accept `map_type_id` (validated `MapArchetypeRegistry` ids,
  default `mainland`) and lobby aliases `match_time_limit_seconds`/
  `score_target`; the time-limit alias is accepted for compatibility and
  coerced to `0.0` (unlimited matches). The simulation generates the selected
  map archetype.
