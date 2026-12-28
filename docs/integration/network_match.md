# Networked skirmish match scene (NET-MATCH)

**Status: implemented and tested (unit, integration, real 2-client ENet E2E,
rendered 1600x900 screenshots, hygiene + copy hygiene, content validator).**
This slice adds the playable 2-8 seat RTS skirmish scene that consumes
`SkirmishRoomClient` snapshots/events over ENet from the dedicated server. It is
presentation-only: the local device never simulates gameplay, never predicts
outcomes, and only sends validated command intents. The lobby handoff now lands
on this scene; the main menu keeps no Online Rooms card (removed by UI-POLISH).

## Files

| File | Lines | Role |
|---|---|---|
| `scenes/match/network_skirmish_match.tscn` | 103 | Match scene: root `DedicatedServer` (Node3D) with `WorldEnvironment`, `Sun`, `CameraRig/Camera3D`, `WorldPicker`, `Bridge` (`DedicatedServerBridge`). HUD/presenter/input/chat are created in code. No `TestValley` child: the map is adopted from the lobby prebuild or instantiated in `_ready` (fallback). |
| `scripts/presentation/match/network_skirmish_match.gd` | 973 | Root controller: peer adoption + room-context restore, match boot, snapshot/event/feedback routing, pause/reconnect/AI-takeover/result/rematch/leave/forfeit, stepped cold map build, chat delegation, input gating. |
| `scripts/presentation/match/network_match_mirror.gd` | 460 | Pure read model: entity/player/resource/site caches, team helpers, deterministic two-sample interpolation buffer (0.1 s delay, 5 m teleport snap, 0.75 s stall resync, 0.25 s clock step clamp), removed-id reporting, population estimate. |
| `scripts/presentation/match/network_match_intents.gd` | 387 | Pure input-to-intent mapping: builders for all 28 allowlisted actions, contextual right-click resolution, `to_request()` through `SkirmishCommandCodec`, local placement advisory + bounds clamp. |
| `scripts/presentation/match/network_match_view_model.gd` | 648 | Pure HUD derivations/formatting: top bar, roster rows, territory rows, selection summaries, train/build/research/upgrade/age/hero-skill/specialization options, result summary, event log lines. |
| `scripts/presentation/match/network_entity_view.gd` | 364 | 3D view for one entity/resource: factory model or fallback, `TeamColorApplier` tint, selection ring, billboard health/construction bar, construction scale, heading yaw. |
| `scripts/presentation/match/network_match_presenter.gd` | 526 | Map adoption/rebuild, entity/resource/site view sync (only mirrored data), interpolation application, screen-space entity/resource picking + box selection, selection rings. |
| `scripts/presentation/match/network_match_input.gd` | 775 | Local RTS input: click/box/Shift selection, control groups 1-5, contextual right-click, build ghost + wall-line points, hotkeys (Esc, S/X stop, M mount, F focus, Enter finish wall), programmatic intent API for HUD/tests. |
| `scripts/presentation/match/network_match_commands.gd` | 267 | Contextual command card (scrollable button flow) driven by the view model; emits `action_requested(kind, payload)`. |
| `scripts/presentation/match/network_match_hud.gd` | 968 | Lightweight HUD: top resource/age/clock/territory/units strip, seat roster, territory panel, battle log, selection card, feedback toast, status banner, pause menu, result overlay, selection box overlay. |
| `scripts/presentation/match/network_match_chat.gd` | 219 | `ChatPanel` + bridge chat relay feed (history/entries/notices, local validation, 300 ms rate limit, layout). Works for seats 1-8 independently of room-phase guards. |
| `scripts/presentation/match/network_match_map_cache.gd` | 136 | Lobby-phase prebuild of the deterministic room map so the scene handoff stays fast (see "Handoff" below). |
| `scripts/presentation/menus/skirmish_lobby.gd` | 998 | Hook only: `NETWORK_MATCH_SCENE_PATH = res://scenes/match/network_skirmish_match.tscn`, `_exit_tree` keeps the ENet peer alive on match handoff, handoff calls `NetworkSkirmishMatch.remember_handoff(...)`, `_process` / ready debounce calls into `NetworkMatchMapCache`, `_leave_to_browser` disposes the cache. `match_start_requested` is still emitted on every start (tests with `navigation_enabled = false` keep the pending-handoff path). |
| `tests/unit/test_network_match_mirror.gd` | 519 | 8 unit tests (mirror, interpolation, 28-action intent codec coverage, right-click mapping, view model, map determinism, placement advisory). |
| `tests/integration/test_network_skirmish_match.gd` | 636 | 5 integration tests (real scene + fake bridge: boot/map/views/resources/sites/HUD, fog-hidden enemy, selection/command card/intents/placement, pause/AI-takeover/result/rematch/room-left, chat feed/rate limit). |
| `tests/multiplayer/network_skirmish_match_runner.gd` + `run_network_skirmish_match_test.sh` | 679 / 190 | Real ENet E2E: headless dedicated server + 2 headless clients driving lobby protocol then the real scene. |
| `tests/integration/test_skirmish_lobby_ui.gd` | +14 | Added `test_network_match_handoff_context_keeps_skirmish_slots`. |

Every owned script is under the 999-line budget; all public functions are typed.

## Connection and room handoff

1. `SkirmishLobby._on_match_started` (server `room_started`) calls
   `_handoff_to_network_match_scene()` when `navigation_enabled` and the scene
   exists: it stores address/port/player/server name and calls
   `NetworkSkirmishMatch.remember_handoff(room_state, local_slot, reconnect_token)`
   (writes `DedicatedConnectionState.room_state/room_id/local_slot` unclamped
   for seats 1-8, keeps the reconnect token, sets `connected_before_scene_change`).
   `match_start_requested(room_state)` is still emitted before the scene change.
   `_exit_tree` detaches transport signals but skips `disconnect_from_server()`
   only on a match handoff, so the SceneTree ENet peer survives the change.
2. **Map prebuild (why):** rebuilding `TestValleyMap` for a generated 4-seat map
   costs ~3 s on the main thread in the headless/debug binary. Doing that right
   after `room_started` leaves the client unable to ACK the server's reliable
   event burst for ~2-3 s; the server's ENet reliable timeout (~2 s measured)
   then drops the peer. The real lobby handoff was verified to disconnect this
   way before the fix. `NetworkMatchMapCache` therefore builds the room map
   once during the lobby phase while the room is `waiting` (debounced 1500 ms
   after stable roster/seed/size, or synchronously in `lobby_ensure` before
   Ready is sent) under `/root` with `visible = false`, assigning the generated
   definition *before* the node enters the tree so `TestValleyMap._ready`
   builds the room map once. The prebuilt node stays there until the match
   scene adopts it (O(1)).
3. `NetworkSkirmishMatch._ready` adopts the persistent peer
   (`DedicatedRoomClient.adopt_persistent_connection`, restoring address/port/
   name/token), takes the prebuilt map from `NetworkMatchMapCache` if it matches
   the room signature, otherwise instantiates the authored `test_valley.tscn`
   as fallback. `_enter_session(room_state, local_slot)` configures
   `DedicatedRoomClient`, `SkirmishRoomClient`, `NetworkMatchMirror`,
   `NetworkMatchPresenter`, `NetworkMatchInput` and seeds both mirrors with the
   handed-off match context by emitting `Bridge.match_started_received(slot,
   room_state)` while the controller's own handler is guarded by
   `_entering_session`. This sets `SkirmishRoomClient._in_match/_local_slot` and
   `DedicatedRoomClient` phase `IN_MATCH` + chat context for seats 1-8.
4. Snapshot streaming: the new `SkirmishRoomClient` starts at seq 0; the first
   server frames may be deltas against the old lobby baseline, so it triggers
   the existing `submit_skirmish_resync` path and the server answers with a FULL
   keyframe; the mirror also snaps on sequence gaps. `request_chat_history()`
   pulls the receiver-filtered chat log.
5. If the room map inputs changed (rematch with same seed/size/active seats) the
   presenter reuses the existing 3D map (`matches_built_room()`); only a cold
   rebuild on a live peer is spread over frames (definition generation in one
   frame, `rebuild_for_definition` in the next), with a manual
   `multiplayer.poll()` before each heavy step to flush ACKs.
6. Reconnect/resume, pause, AI takeover and room close reuse the existing bridge
   signals through `DedicatedRoomClient` + `SkirmishRoomClient`: pause overlay
   (`ReconnectOverlay` waiting / waiting-many / self-reconnect / AI-takeover /
   failed), input disabled while paused/reconnecting, compact keyframe stream +
   resume snapshot re-populate the mirror and views, `player_replaced_by_ai`
   shows notices for others and spectator state for the local seat.

## Map, mirror-to-view mapping and interpolation

- **Map:** `MapGenerator.generate_for_match(roster.seed, roster.size_id,
  max(roster.get_player_count(), 2), base)` — the exact call the server's
  `SkirmishRoomSimulation._build_world` makes (no map-type override: room
  settings do not carry `map_type_id`, so both sides use the default `mainland`
  archetype; the lobby keeps `map_type_id` as a local-only preference).
  `TestValleyMap.rebuild_for_definition` builds terrain/water/props/forests and
  navigation-free picking colliders; `MapEdgeVoid.attach` binds flush to the
  active definition; `RtsCameraController` bounds are set to
  `playable_bounds`, focus starts on `get_spawn_position_for(local_slot)`.
  Nation colours come from the roster (random nations resolved with the seed);
  team tint is `LobbyRosterModel.team_color(team_id)` for seats 1-8.
- **Entities:** every mirrored unit/building becomes a `NetworkEntityView`
  (factory model key from `UnitDefinition.model_key` / hero
  `SkirmishHeroRules.get_model_key` / `BuildingDefinition.model_key`, fallback
  primitive if unknown; `TeamColorApplier.apply_to_model` with team colour;
  selection ring; billboard health bar coloured own/ally/enemy; buildings under
  construction scale vertically, show a gold construction bar and progress in
  the selection card). Identity changes (upgrade, conversion, owner change)
  rebuild the model. Building `state` complete/construction and unit `state`
  task (`idle/move/gather/deliver/build/attack/carry`) drive the selection card.
- **Fog/interest:** the mirror and the 3D scene only contain entities present in
  the viewer's latest server frame (own + allied always; enemies only when
  visible to this viewer / inside the 55 m fog-off interest radius; resource
  nodes only when explored/visible). When an entity disappears from the stream
  the view is freed immediately. Hidden enemies are never rendered; the test
  asserts view count == mirror entity count and that no enemy-owned view or
  snapshot entity exists for an unscouted player. No client-side fog shader is
  drawn (the server simply omits hidden data); explored-terrain overlay is not
  implemented.
- **Resources/sites:** `SkirmishRoomClient.get_resource_nodes()` (streamed
  upserts/removals, nearest-first, up to ~1-3 s to populate) are rendered as
  resource views (`tree/wood/stone/gold/berry/sheep/deer/boar/fish` model keys,
  owned sheep get owner tint). `get_sites()` renders ground ring markers
  coloured by owner/capturing team with a progress pulse; the HUD lists sites
  with owner/capturer/progress/contested status. Both caches self-heal after
  reconnect/legacy frames.
- **Interpolation:** `NetworkMatchMirror` keeps per-entity samples
  `(t0,p0,t1,p1)` in server `elapsed` seconds (decisecond-quantized). Equal
  elapsed replaces `p1`; normal frames shift; teleport (> 5 m), first frame,
  resume/keyframe gap (seq jump > 2) or elapsed rollback collapse to a snap.
  `advance_clock(delta)` advances a render clock clamped to `[.., elapsed]` with
  a 0.1 s presentation delay, 0.25 s max step and 0.75 s stall resync. Views are
  sampled at `sample_position(id)` each `_process` and face their horizontal
  movement heading (smoothed `lerp_angle`). No local prediction: commands never
  mutate mirrored positions; authority is the next snapshot. Tests verify
  deterministic sampling, clamping at both ends, equal-elapsed handling,
  teleport/gap snapping and clock catch-up.
- **Picking:** screen-space projection picking over known views/resources
  (distance-to-camera scaled radius, units biased over buildings, entities over
  resources); box selection projects anchors into the screen rect. Ground
  picking uses `WorldPicker.pick_ground` with a ray-plane + bounds-clamped
  fallback.

## Local input, intents and authority

- `NetworkMatchInput` selects only own entities (`select_ids` filters owner ==
  local slot; enemy clicks clear selection; sheep resource nodes can be
  selected as livestock). Shift/Ctrl adds/toggles; drag box selects own units
  first, else own buildings; Ctrl+1..5 assign, 1..5 recall; S/X stop; M toggles
  the selected hero's mount; F focuses the camera; Esc cancels placement/clears
  selection (the controller opens the local pause menu when nothing was
  cancelled); Enter finishes a wall line. The selection box is drawn by the HUD
  overlay.
- `NetworkMatchIntents.context_right_click(mirror, selected_ids,
  selected_livestock, target)` maps right-click: enemy entity → `attack`
  (`convert` when the selected unit can convert), allied building under
  construction → `assign_build`, field → `work_field`, own ship + unit →
  `embark`; resource node → `gather` (`carry_sheep` for sheep with workers,
  `move` for units only); ground → `move_livestock` (livestock selected), `move`
  (units), `set_rally` (buildings only).
- Every intent goes through `NetworkMatchIntents.to_request(intent, next_id)`
  (the shared 28-action `SkirmishCommandCodec` schema) before
  `SkirmishRoomClient.send_action(action, params)`, so locally malformed
  payloads/forged keys (`player_id`, `slot`, `owner`) return `{}` and consume no
  request id. Request ids stay monotonic; the server re-validates schema,
  ownership, pause/match state, dedupe/stale ids and the 20/s rate limit.
- **Build placement:** `begin_placement(building_id)` requires own selected
  workers; a ghost model (transparent) with green/red disc follows the cursor.
  Advisory checks (`placement_advisory`): playable bounds minus half footprint,
  not water (`TerrainShape.is_water` margin 0.35; water-requiring buildings
  skip), max distance from the worker (18 m / 26 m walls). Invalid placement
  sends nothing and keeps the ghost active; right-click/Esc cancels. Single
  buildings send `build`; wall-type buildings accumulate up to 24 wall points
  (markers) and send `build_wall_line` on Enter/right-click. Cost, overlap,
  terrain, prerequisites and ownership rules remain server-side.
- **Command card:** `NetworkMatchCommands` builds buttons from
  `NetworkMatchViewModel`: `advance_age` first when available, worker → stop,
  all buildable buildings (compact cost, scrollable when > ~12), worker
  specializations; single own building → train (`BuildingDefinition.trains`,
  nation worker cost), research (`TechnologyDefinition.required_building`),
  upgrade targets (`upgrades_to`/`upgrade_options`), clear rally; hero → active
  abilities from the nation hero definition (`AbilityDefinition` non-passive),
  toggle mount, recall hero, stop. Hero skill buttons send the selected hero's
  current mirrored position as `target_position` when the ability needs a
  target (world validates range/cooldown). The card never greys out on cost; the
  server feedback toast reports rejections. Programmatic helpers
  (`issue_move/stop/gather/attack/train/research/advance_age/upgrade/specialize/
  set_rally/clear_rally/hero_skill/recall_hero/hero_toggle_mount/issue_build/
  issue_build_wall_line/handle_right_click_target`) are used by HUD and tests.
- Disabled input: while paused for a reconnect, locally reconnecting, match
  over, room terminal, or AI-taken-over seat (`can_issue_commands()` also gates
  `SkirmishRoomClient`).

## HUD, chat, overlays and result

- `NetworkMatchHud` (CanvasLayer 15) built in code from `BannerfallTheme`,
  `SkirmishHudIcons` (resource chips, command icons), `SkirmishHudFormat` and
  `BannerfallTheme.panel_box` styleboxes:
  - top bar: map/size/seed · room · local seat & team, wood/stone/gold/food
    chips, age label, match clock (`mm:ss`), territory score/target + remaining
    limit, estimated unit count;
  - seat roster (team swatch, name, AI/OUT/YOU tags, team letter, age, score);
  - territory panel (site, owner/capturing progress %, contested/holds);
  - battle log (last 5 reliable events humanized; tree fells/animal kills are
    log-silent), feedback toast (4 s, server + local messages);
  - selection card (single/multi/livestock: title, relation, team, state/task,
    health, construction %), command card;
  - persistent status banner (paused, reconnecting, AI takeover spectating);
  - local pause menu (Esc: Resume / Forfeit Match & Leave, "match keeps running
    on the server");
  - result overlay (VICTORY/DEFEAT/DRAW by seat or team, winner subtitle, match
    time, per-seat team/score/compact resources/WINNER/YOU/OUT tags, note,
    "Ready for Rematch" + "Leave to Menu"); also reused for terminal states
    (NO ROOM, ROOM LEFT, ROOM CLOSED, DISCONNECTED with rematch disabled).
- Rematch: `request_rematch_ready()` calls `SkirmishRoomClient.request_ready(true)`
  (server resets the room to `waiting` after finish and restarts when every
  human is ready); a new `room_started` re-enters `_enter_session` in place,
  clears views, keeps the already-built map when the room map inputs match, and
  re-enables input on the first snapshot. Forfeit/leave sends
  `DedicatedRoomClient.request_leave_room()` (mid-match leave forfeits to the
  remaining human), resets `DedicatedConnectionState`, disposes the map cache
  and changes scene to the main menu.
- Chat (`NetworkMatchChat`): `ChatPanel` + `ChatHistory` fed directly by
  `Bridge.chat_entries_received/chat_history_loaded/chat_notice` so seats 1-8
  work regardless of room-phase guards; input uses `ChatPolicy.validate_message`
  (team channel only when the local team has ≥ 2 active seats), 300 ms local
  send throttle, bridge `request_chat`; hidden when paused/reconnecting/result/
  AI-taken/no input. Panel toggle sits bottom-right (band rect above margin),
  command card bottom-center, selection card bottom-left.
- Escape/Enter handling: result overlay (Enter = rematch ready, Esc = leave),
  reconnect-failed (Enter/Esc = menu), paused/reconnecting input swallowed,
  otherwise Esc opens/closes the local pause menu; TextFocusGuard keeps chat
  typing from triggering hotkeys.

## Tests and exact results

Godot 4.8.stable headless unless noted; targeted suites via
`SUITES=... --script /tmp/opencode/run_suite.gd` (same lifecycle as
`tests/run_suites.gd`).

| Check | Result |
|---|---|
| `--headless --import` | exit 0, 0 `SCRIPT ERROR` |
| `tests/unit/test_network_match_mirror.gd` | 8 tests, 0 failed (mirror caches/teams/removal/stale; interpolation determinism/clamp/equal-elapsed/teleport/gap/clock; 28-action builder↔codec coverage + local rejection; right-click mapping; view-model formatting/rows/options/result/event text; map settings determinism vs. server call; placement advisory/clamp) |
| `tests/integration/test_network_skirmish_match.gd` | 5 tests, 0 failed (scene boot/map four/spawn count/views/resources/sites/HUD/log/mount; slot-2 fog absence + reveal/remove; selection/command card/build ghost/wall line/train/age/upgrade/hero skills/right-click/livestock/forgery; pause/AI takeover/result/rematch-in-place/room-left; chat feed/panel/rate limit) |
| `tests/integration/test_skirmish_lobby_ui.gd` + `tests/unit/test_skirmish_lobby_model.gd` + the two suites above | 34 tests, 0 failed (includes `test_network_match_handoff_context_keeps_skirmish_slots` and existing `test_start_match_conditions_and_match_start_requested` with `navigation_enabled = false`) |
| `tests/unit/test_skirmish_room_simulation.gd`, `tests/unit/test_room_roster_settings.gd`, `tests/integration/test_skirmish_net_sync.gd`, `tests/integration/test_dedicated_reconnect_flow.gd` | `SUITES: 40 tests, 0 failed` |
| `tests/unit/test_ui_copy_hygiene.gd` | 3 tests, 0 failed (ellipsis-free HUD/chat/command text; no Turkish characters) |
| `tests/unit/test_code_hygiene.gd` (last) | 4 tests, 0 failed (typed public APIs, no debug markers, all owned scripts ≤ 999 lines) |
| `tools/run_content_validation.gd` | `RESULT: PASSED (0 error(s), 0 warning(s))` (197 .tres) |
| `NET_MATCH_TEST_PORT=47900 NET_MATCH_TEST_LOG_DIR=/tmp/opencode/network_match/e2e_final_run bash tests/multiplayer/run_network_skirmish_match_test.sh 47900` | `MARKER result role=alpha PASS checks=53`, `role=beta PASS checks=48`, `MARKER shell result PASS`, alpha/beta exit 0, 0 engine errors in server/alpha/beta logs. Alpha: `HERO_MOUNTED`, `SYNC keyframes=16 deltas=183 max_frame=540 resources=53`, `STATE P1 wood=185 age=age.outpost P2 wood=200 age=age.outpost`, `RESULT winner=1 team=1 title=VICTORY`. Beta: `FOG_HIDDEN`, `RATE_LIMITED`, `RECONNECTED seq=67`, identical `STATE`, `LEFT title=ROOM LEFT`. Earlier runs (ports 47891-47895) also passed with `max_frame` 510-540 B (≤ 1064 B chunk budget). |
| Real lobby handoff probe (temporary `/tmp/opencode/nm_lobby_handoff_probe.gd`, real `skirmish_lobby.tscn` → `change_scene_to_file` against the real server) | `ready pressed=true cached=true`; final `status=2 active=true slot=1 seq=5 entities=5 views=5 resources=50/50 map=four input=true keyframes=5 resync=0 maxframe=510` (previously disconnected without the prebuild cache) |

### E2E scenario (`run_network_skirmish_match_test.sh`)

Each client process drives the real lobby protocol first (real
`DedicatedServerBridge`, `DedicatedRoomClient`, `SkirmishRoomClient`), prebuilds
the room map via `NetworkMatchMapCache.prepare_for_room` (lobby phase, before
ready), then hands off to the real `network_skirmish_match.tscn` in one
synchronous swap (same as `change_scene_to_file`) on the persistent ENet peer.

- **Room:** four-seat map, seed 4242, two teams, fog on, heroes on, territory
  on, starting age outpost, AI slot 3 (team 2), slot 4 closed, alpha aurelith
  slot 1, beta ironvale slot 2.
- **Alpha (slot 1):** verifies map `four`/capacity 4/3 active spawns, viewer
  slot 1, view count == mirror count, streamed resources rendered, HUD wallet,
  territory sites listed; selects its worker, contextual move + gather through
  the input controller, checks the view follows the interpolated mirror
  position and faces its heading; trains a worker from the HUD command card
  (waits for the new entity excluding starting workers + `unit_trained` event);
  mounts the hero from the command card (`hero_mount_changed`,
  `is_hero_mounted`); observes pause + resume around beta's reconnect and input
  re-enabling; waits for the gather delivery to change wood; stops the worker,
  checks keyframes/deltas and `max_frame_bytes <= 1064`; sends a real chat line
  through the server relay; receives the forfeit result overlay (`VICTORY`,
  rows for all seats, subtitle "Alpha wins for Team A") and readies for a
  rematch (button locks).
- **Beta (slot 2):** verifies own + allied AI entities, no slot-1 entity/view
  ever observed (fog), viewer slot 2, resource views, forged local intent
  rejected without consuming a request id, raw RPC with `player_id` → server
  error feedback `Invalid command.`, valid-schema ownership forgery against the
  allied AI Town Center (wallet/entity count unchanged, valid scene intent keeps
  monotonic request id), duplicate request id (raw RPC sent twice → no
  feedback/error, no state change), 28-command burst → `Too many commands -
  slow down.`, abrupt transport close → reconnect state/overlay/input disabled,
  auto-reconnect + filtered resume snapshot (`legacy_frames` grows) + compact
  keyframe stream + input re-enabled + views reconciled + fog still intact,
  waits for alpha's chat marker, checks global state stability/equality with
  alpha, then forfeits (leave) and sees the terminal `ROOM LEFT` overlay.

## Rendered screenshots (1600x900)

Harness `/tmp/opencode/network_match_shots.gd` (real scene + HUD/presenter/
input, fake bridge feeding server-shaped snapshots; DISPLAY=:2, 1600x900):

| File (`/tmp/opencode/network_match/`) | Content |
|---|---|
| `01_match_overview.png` | Net match in play: four-seat generated map, own TC/Barracks/House (55% construction)/Watchtower, workers/militia/archer/hero, allied AI seat 4 units, trees/berries/gold/stone/sheep/deer, capture-site rings, top bar (185/100/80/65, Outpost Age, 01:04, Team A 65/600, Limit 13:55, Units 4), seat roster (4 seats, AI tags), territory panel (holds / capturing 45% / contested), battle log, feedback toast, selection card, idle command card with hint, open chat panel with global/system lines. 16 visible entities/16 views, 20 resource views, 3 sites (enemy fog-hidden). |
| `02_worker_selected_build_menu.png` | Worker selected: selection card (You · Team A · Gathering, Health 45/45), command card "Worker": Stop, Campfire, House, Resource Camp, Barracks, Archery Range, Stable, Workshop (scroll area), selected worker ring/health bar. |
| `03_town_center_train_menu.png` | Town Center selected: "Train Worker (15w 35f)", "Advance: Feudal Age", Clear Rally. |
| `04_hero_selected_skills.png` | Hero selected (Aurelith Dawnmarshal): Advance: Feudal Age, Command Aura, Rally Cry, Healing Aura, Shield Wall, Toggle Mount, Recall Hero, Stop. |
| `05_build_placement_ghost.png` | Worker selected with Barracks build ghost + green validity disc near the TC and "Placing Barracks — left-click to confirm, right-click/Esc to cancel." toast. |
| `06_enemy_revealed.png` | After the scout reveal: Ironvale party (swordsman/archer/spearman/hero/worker/campfire) rendered with red team markers/rings; 22 views/22 entities (was 16 before), multi-selection card (Militia, Aurelith Dawnmarshal, Archer) and hero command card. |
| `07_result_overlay.png` | Result overlay after forfeit: VICTORY, "Alpha wins for Team A", "Alpha · Team A", match time 06:52, per-seat rows (team, points, compact resources 185w 100s 80g 65f, WINNER/YOU tags), rematch note and buttons. |

`SHOT_STATE` printed by the harness: `fog_hidden views=16 entities=16
resources=20 sites=3`; `enemy_revealed before_views=16 after_views=22
entities=22`.

## Known limitations / notes

- **Snapshot lacks building yaw and hero mounted state.** Walls/gates render
  with yaw 0; hero mount is tracked only from `hero_mount_changed` events
  (absent after joining/reconnecting mid-match until the next change).
- **Snapshot lacks population/cap, production queues, research/age progress.**
  The HUD shows "Units N" estimated from mirrored own unit definitions
  (`population_cost`; heroes 0) and generic feedback/event lines instead of
  progress bars.
- **No local prediction / no fog-of-war terrain shader.** Own commands move
  nothing locally until the next snapshot; hidden areas are simply absent
  because the server omits them (enemy readability is server-authoritative).
- **Map prebuild cost:** building the 4-seat map in the lobby blocks the
  lobby's main thread for ~3 s once per changed room map/roster (debounced; own
  lobby handoff verified to stay connected). If the cache is missed (e.g.
  scene launched directly on a live peer, settings changed after ready without
  ensure), the cold fallback spreads generation/rebuild over frames with manual
  polls, but a very slow machine could still exceed the server's ~2 s reliable
  timeout and rely on auto-reconnect.
- **Map type:** room settings/registry do not carry `map_type_id`, so the
  server always builds the default archetype and the client matches it; the
  lobby's map-type selector stays a local-only preference.
- **Hero skill targeting:** command-card skill buttons default
  `target_position` to the selected hero's position (world validates range/
  cooldown); there is no skill aim reticle. There is also no hero
  ranged-attack/hero-move/embark/land/convert/drill/field UI beyond contextual
  right-click (`convert`, `embark`, `work_field`, `assign_build`, `carry_sheep`,
  `move_livestock`) and the builders used by tests.
- **Forfeit** is a mid-match leave (`request_leave_room`), matching the server
  policy; there is no dedicated resign RPC.
- **Rematch** restarts the match in place via the ready flow; returning to the
  lobby scene with the live peer is not wired (lobby does not adopt a peer on
  boot), so the result overlay offers "Ready for Rematch" and "Leave to Menu".
- **Command card** shows all buildable buildings in a small scroll area (no
  categories/tech-tree gating in the UI; the server rejects locked/expensive
  orders with feedback).

## Snippets for NET-SYNC (networking owner)

1. **`SkirmishRoomClient` context restore (missing public API).** The scene
   currently boots a fresh `SkirmishRoomClient` after scene handoff by emitting
   `Bridge.match_started_received(slot, room_state)` during `_enter_session`
   (with `_entering_session` guarding the controller's handler). A first-class
   API would remove that indirection:

   ```gdscript
   # scripts/networking/skirmish/skirmish_room_client.gd
   ## Restores room + live match context after a scene handoff (peer already seated).
   func restore_match_context(room_state: Dictionary, local_slot: int) -> void:
       if room_state.is_empty() or local_slot < 1 or local_slot > MatchRoster.MAX_SLOTS:
           return
       _local_slot = local_slot
       _reset_match_state()
       _in_match = true
       _apply_room_state(room_state)
   ```

2. **Optional snapshot fields for richer presentation** (additive, quantized):
   `yaw` (uint8 0..255 → 0..2π) for buildings (walls/gates), and `mounted`
   (bool bit in entity flags) for heroes; optionally per-player `pop_used`,
   `pop_cap`, `queue_count`/`queue_unit_id`/`queue_progress` and
   `research_id`/`research_progress`.
3. **Verified already fixed by NET-SYNC during this slice:**
   `DedicatedConnectionState.remember_room/has_room_context` now use
   `MatchRoster.MAX_SLOTS` and `DedicatedRoomClient.restore_room_context` /
   `_finish_reconnect_success` accept slots 1-8; the scene reads
   `DedicatedConnectionState.room_state/local_slot` directly and also works
   with the earlier 2-seat guards for seats 1-2.
