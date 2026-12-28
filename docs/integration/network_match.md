# Networked skirmish match scene (NET-MATCH)

**Status: implemented and tested (unified single-player HUD, unit/integration/
parity tests, real 2-client ENet E2E, rendered 1600x900 + 1280x720 screenshots,
hygiene + copy hygiene, content validator).**
This slice adds the playable 2-8 seat RTS skirmish scene that consumes
`SkirmishRoomClient` snapshots/events over ENet from the dedicated server. It is
presentation-only: the local device never simulates gameplay, never predicts
outcomes, and only sends validated command intents. The lobby handoff lands on
this scene; the main menu keeps no Online Rooms card (removed by UI-POLISH).

The networked scene now uses the **same `res://scenes/ui/skirmish_hud.tscn`
(`SkirmishHud`) as the single-player `skirmish_match.tscn`**, including the
shared `PauseMenu`, `SettingsOverlay`, `MatchResultPanel`, `InspectOverlay`,
`HelpOverlay`, minimap, territory panel, command menu and single `ChatPanel`.
The old custom `NetworkMatchHud` / `NetworkMatchCommands` files were removed.
See [Unified HUD with single-player](#unified-hud-with-single-player).

## Files

| File | Lines | Role |
|---|---|---|
| `scenes/match/network_skirmish_match.tscn` | 91 | Match scene: root `DedicatedServer` (Node3D) with `WorldEnvironment`, `Sun`, `CameraRig/Camera3D`, `WorldPicker`, `Bridge` (`DedicatedServerBridge`) and `SkirmishHud` instanced from `res://scenes/ui/skirmish_hud.tscn` (identical HUD scene to single-player). No `TestValley` child: the map is adopted from the lobby prebuild or instantiated in `_ready` (fallback). |
| `scripts/presentation/match/network_skirmish_match.gd` | 916 | Root controller: peer adoption + room-context restore, match boot, snapshot/event/feedback routing, pause/reconnect/AI-takeover/result/rematch/leave/forfeit, stepped cold map build, chat delegation, input gating, shared-HUD wiring. Delegates menu, HUD signal glue and reconnect/result flow to small helpers below. |
| `scripts/presentation/match/network_match_mirror.gd` | 460 | Pure read model: entity/player/resource/site caches, team helpers, deterministic two-sample interpolation buffer (0.1 s delay, 5 m teleport snap, 0.75 s stall resync, 0.25 s clock step clamp), removed-id reporting, population estimate. |
| `scripts/presentation/match/network_match_intents.gd` | 387 | Pure input-to-intent mapping: builders for all 28 allowlisted actions, contextual right-click resolution, `to_request()` through `SkirmishCommandCodec`, local placement advisory + bounds clamp. |
| `scripts/presentation/match/network_match_view_model.gd` | 180 | Retained pure formatting helpers: team label/color, nation/age display names, event humanization, cached ability library. Old custom HUD builders were removed. |
| `scripts/presentation/match/network_entity_view.gd` | 364 | 3D view for one entity/resource: factory model or fallback, `TeamColorApplier` tint, selection ring, billboard health/construction bar, construction scale, smoothed heading yaw. |
| `scripts/presentation/match/network_match_presenter.gd` | 545 | Map adoption/rebuild (now with validated `map_type_id`), entity/resource/site view sync (only mirrored data), snapshot yaw for buildings/stationary units, interpolation application, screen-space picking + box selection, selection rings. |
| `scripts/presentation/match/network_hud_world_rules.gd` | 991 | `NetworkHudWorldRules` base: duck-typed world API for `SkirmishHud` (state vars, configure, player/economy/territory/map/visibility queries, costs/unlocks/age/research/upgrade/recall/hero-skill/production rules, movement callback). |
| `scripts/presentation/match/network_hud_world.gd` | 254 | `NetworkHudWorld extends NetworkHudWorldRules`: mirror/wrapper reconciliation (`sync_from_mirror`, `sync_positions`, `refresh_room_state`) and entity/resource/hero getters. |
| `scripts/presentation/match/network_hud_entity.gd` | 308 | `NetworkHudEntity extends Node3D`: wrapper per mirrored entity/resource implementing the duck-typed entity API (health, task, construction, production queue, mounted, yaw, costs, status, definitions). |
| `scripts/presentation/match/network_hud_presenter.gd` | 823 | Projects mirror/wrapper state into the shared HUD (port of single-player `skirmish_match.gd` refresh pipeline): resources/pop, selection card/context, train/worker/build hint/progression/research/combat log/territory/insights/upgrades/skills/recall, event tracking and `MatchResultModel` result snapshot. |
| `scripts/presentation/match/network_match_chat.gd` | 191 | Chat backend for `SkirmishHud.configure_chat`: bridge chat relay feed (history/entries/notices), `ChatPolicy` validation, 300 ms local throttle, unread/mark-read, availability gate, `set_context`/`clear`/`detach`. Owns no ChatPanel. |
| `scripts/presentation/match/network_match_input.gd` | 871 | Local RTS input: click/box/Shift selection, control groups 1-5, contextual right-click, build ghost + wall-line points, hotkeys, programmatic intent API, minimap selection/move hooks (`get_local_owner_id`, `has_entity`, `request_move`). |
| `scripts/presentation/match/network_match_hud_glue.gd` | 184 | Routes shared HUD signals and input feedback into validated network command intents (placement, train, drill, specialize, research, age, upgrade, hero skill/warhorse, recall, minimap move) and keeps selection state in sync. |
| `scripts/presentation/match/network_match_flow.gd` | 299 | Reconnect/pause overlay + match result flow: `ReconnectOverlay` node, pause/AI-takeover/reconnect handlers, rich result projection through `SkirmishHud.show_match_result`, rematch button labels/state, terminal result (DEFEAT + reason). |
| `scripts/presentation/match/network_match_menu.gd` | 158 | Hosts the shared `PauseMenu` + `SettingsOverlay` scenes. Restart button hidden; Surrender maps to server forfeit; Main Menu leaves; opening the menu never pauses the dedicated server simulation. |
| `scripts/presentation/match/network_match_map_cache.gd` | 147 | Lobby-phase prebuild of the deterministic room map (signature includes `map_type_id`) so the scene handoff stays fast. |
| `scripts/presentation/menus/skirmish_lobby.gd` | 998 | Hook only: `NETWORK_MATCH_SCENE_PATH`, peer-preserving handoff, `NetworkSkirmishMatch.remember_handoff(...)`, debounced/ensure `NetworkMatchMapCache` prebuild. Unchanged by HUD unification. |
| `tests/unit/test_network_match_mirror.gd` | 433 | 8 unit tests (mirror, interpolation, 28-action intent codec coverage, right-click mapping, view-model formatting/event text, map determinism, placement advisory, ...). |
| `tests/integration/test_network_skirmish_match.gd` | 762 | 5 integration tests on the real scene + fake bridge + real shared `SkirmishHud`: boot/map/readouts/minimap/events/fog removal; slot-2 fog absence + reveal/remove; shared HUD selection/build/train/age/upgrade/hero/inspect/right-click/forgery; shared chat box/ChatPanel/rate limit/history; pause/AI takeover/result/rematch/room-left/terminal flows. |
| `tests/integration/test_shared_hud_parity.gd` | 378 | Local-vs-network parity test: same HUD scene/script, identical control skeleton and fixed-panel rects at 1600x900 and 1280x720 for empty selection, worker build tab, Town Center train/age tabs and the shared rich result overlay, plus network chat single-panel sanity. |
| `tests/multiplayer/network_skirmish_match_runner.gd` + `run_network_skirmish_match_test.sh` | 712 / 194 | Real ENet E2E: headless dedicated server + 2 headless clients driving lobby protocol then the real scene with the shared HUD. |
| `tests/integration/test_skirmish_lobby_ui.gd` | +14 | Added `test_network_match_handoff_context_keeps_skirmish_slots`. |

Every owned script is under the 999-line budget; all public functions are typed.

## Unified HUD with single-player

### Architecture

```text
SkirmishRoomClient snapshots/events/room_state
        │
        ▼
NetworkMatchMirror ──► NetworkHudWorld (extends NetworkHudWorldRules)
        │                    ├─ NetworkHudEntity wrappers (entities/resources)
        │                    └─ duck-typed world API consumed by SkirmishHud
        ▼
NetworkHudPresenter ──► SkirmishHud (res://scenes/ui/skirmish_hud.tscn)
        │                    ├─ Minimap, TerritoryPanel, ResourceColumn
        │                    ├─ CommandMenu (build/train/research/age/upgrade/hero)
        │                    ├─ ChatPanel via NetworkMatchChat backend
        │                    ├─ HelpOverlay / InspectOverlay (pause local tree)
        │                    ├─ PauseMenu + SettingsOverlay (NetworkMatchMenu)
        │                    └─ MatchResultPanel (MatchResultModel snapshot)
        ▼
SkirmishHud signals ──► NetworkMatchHudGlue ──► NetworkMatchInput / SkirmishRoomClient intents
```

- **Same scene and script:** the network scene instances
  `res://scenes/ui/skirmish_hud.tscn` as its `SkirmishHud` child; no second HUD
  implementation or duplicate chat UI exists. `NetworkMatchHud` and
  `NetworkMatchCommands` were deleted.
- **World adapter:** `NetworkHudWorld`/`NetworkHudWorldRules` implement the
  methods/properties `SkirmishHud` calls on its world (`get_units`,
  `get_buildings`, resources/wallet/pop, ages/research/unlocks/costs, upgrade
  options, hero skills/recall/mounted, production queue, territory, map/control
  bounds, visibility/fog predicates, move callback). `NetworkHudEntity` wraps
  each mirrored entity/resource (and is freed when the server omits it, e.g.
  fog-hidden enemies) so the HUD can query the same entity API as single-player.
- **Presenter mapping:** `NetworkHudPresenter` ports the single-player
  `SkirmishMatch` HUD refresh pipeline: resources/population readouts,
  selection card/chips/health/status, worker actions (specialize/drill), train
  panel + queue progress, build hint/placement reason/worker count, age/research
  snapshot, upgrade options, hero skill tiles (Warhorse mount toggle) and recall,
  combat log, territory panel, resource insights, feedback toast and rich result
  snapshot. Event tracking accumulates `units_trained` / `buildings_built` for
  result stats and researched technologies from reliable events.
- **HUD intent mapping (all still server-authoritative):**
  - `build_button_pressed` → `begin_placement` / cancel placement (ghost +
    advisory hint from input/presenter; server validates cost/terrain/limits);
  - `train_button_pressed` → `issue_train` for the selected constructed own
    building; `drill_button_pressed` / `specialize_button_pressed` → worker drill
    / specialization intents; `focus_button_pressed` → camera focus selection;
  - `research_requested` → `issue_research`; `age_advance_requested` →
    `issue_advance_age`; `upgrade_option_requested(entity_id, target_id)` →
    `issue_upgrade` (only the option variant is connected, avoiding duplicate
    sends);
  - `hero_skill_requested(ability_id)` → Warhorse (`ability.warhorse`) sends
    `hero_toggle_mount`, other skills send `hero_skill` with `target_position =
    Vector3.ZERO` (world resolves self/aimed skills); `hero_recall_requested` →
    `issue_recall_hero`;
  - `chat_message_submitted`/chat input → `NetworkMatchChat` backend →
    `Bridge.request_chat` with `ChatPolicy` validation and 300 ms local throttle;
  - minimap `request_move` → `issue_move` (only while input is enabled);
  - `menu_requested` → shared pause menu; `result_rematch_requested` →
    `request_rematch_ready`; `result_menu_requested` → leave flow.
- **Read-only authority:** HUD signals never mutate mirrored state locally; every
  action goes through `NetworkMatchInput` → `NetworkMatchIntents.to_request` →
  `SkirmishRoomClient.send_action` (shared codec schema, monotonic request ids),
  and the server remains the only authority for costs, ownership, movement,
  combat, production, capture, score and victory.

### Shared chat, pause menu, result overlay and modals

- **Chat:** `SkirmishHud.configure_chat(chat_backend, slot, team_id, name)` binds
  the HUD's single `ChatPanel` and compact top-right chat box to
  `NetworkMatchChat` (`send_chat`, `can_use_chat`, entries/unread/mark-read,
  notice signal, history replacement). The backend works for seats 1-8
  independently of room-phase guards and disables input while paused,
  reconnecting, AI-taken-over or behind a result/modal.
- **Pause menu:** `NetworkMatchMenu` reuses `scenes/ui/pause_menu.tscn` +
  `settings_overlay.tscn`. Restart is hidden; Surrender calls
  `request_forfeit()` (server leave → room-left terminal result); Main Menu
  leaves the room; Settings changes apply shared HUD controls visibility live.
  The local menu only blocks local input/HUD; the dedicated server simulation
  keeps running.
- **Result overlay:** `NetworkMatchFlow` builds a `MatchResultModel`-shaped
  snapshot from the presenter (winner ids/team, reason, elapsed, teams/scores,
  sites, winner name, map/seed/nation/hero, tracked stats) and calls
  `SkirmishHud.show_match_result(snapshot)`. Rematch button labels are
  "Ready for Rematch" → "Rematch Ready — Waiting" → "Rematch Unavailable"
  (disabled for terminal/AI-takeover states) and prompt text is updated through
  the shared result overlay. Terminal room/connection states use the same rich
  result panel with outcome DEFEAT, reason `&"resign"` or `&"disconnect"`
  (e.g. "You surrendered the match." / "You disconnected from the match."),
  disabled rematch, and the detailed departure text in the feedback toast/combat
  log (no separate custom "ROOM LEFT" title).
- **Help/Inspect modals:** the shared overlays pause the local SceneTree; the
  controller runs `PROCESS_MODE_ALWAYS` (network/presenter keep ticking while
  the modal is open) while `NetworkMatchInput` is explicitly
  `PROCESS_MODE_PAUSABLE` so RTS input cannot leak through. Closing the modal
  restores the previous pause state.
- **Input/hotkeys:** Esc order is settings → surrender confirm → pause menu →
  close HUD secondary panel (chat/combat log/inspect) → open pause menu;
  result overlay Enter = rematch ready, Esc = leave; reconnect-failed
  Enter/Esc = main menu; `TextFocusGuard` keeps chat typing from triggering
  hotkeys; `toggle_hud` toggles HUD visibility; modal/paused states swallow
  world input.

## Connection and room handoff

1. `SkirmishLobby._on_match_started` (server `room_started`) calls
   `_handoff_to_network_match_scene()` when `navigation_enabled` and the scene
   exists: it stores address/port/player/server name and calls
   `NetworkSkirmishMatch.remember_handoff(room_state, local_slot, reconnect_token)`
   (writes `DedicatedConnectionState.room_state/room_id/local_slot` unclamped
   for seats 1-8, keeps the reconnect token, sets `connected_before_scene_change`).
   `_exit_tree` detaches transport signals but skips `disconnect_from_server()`
   only on a match handoff, so the SceneTree ENet peer survives the change.
2. **Map prebuild (why):** rebuilding `TestValleyMap` for a generated 4-seat map
   costs ~3 s on the main thread in the headless/debug binary. Doing that right
   after `room_started` leaves the client unable to ACK the server's reliable
   event burst for ~2-3 s; the server's ENet reliable timeout (~2 s measured)
   then drops the peer. `NetworkMatchMapCache` therefore builds the room map
   once during the lobby phase while the room is `waiting` (debounced 1500 ms
   after stable roster/seed/size/map-type, or synchronously in `lobby_ensure`
   before Ready is sent) under `/root` with `visible = false`, assigning the
   generated definition *before* the node enters the tree so `TestValleyMap._ready`
   builds the room map once. The prebuilt node stays there until the match
   scene adopts it (O(1)).
3. `NetworkSkirmishMatch._ready` adopts the persistent peer
   (`DedicatedRoomClient.adopt_persistent_connection`, restoring address/port/
   name/token), takes the prebuilt map from `NetworkMatchMapCache` if it matches
   the room signature, otherwise instantiates the authored `test_valley.tscn`
   as fallback. `_enter_session(room_state, local_slot)` configures
   `DedicatedRoomClient`, `SkirmishRoomClient`, `NetworkMatchMirror`,
   `NetworkMatchPresenter`, `NetworkHudWorld`, `NetworkHudPresenter`,
   `NetworkMatchInput`, the shared `SkirmishHud` and minimap. It seeds both
   mirrors through the public NET-SYNC restore APIs:
   `SkirmishRoomClient.restore_match_context(room_state, local_slot)` and
   `DedicatedRoomClient.restore_room_context(room_state, local_slot)`; if the
   restore fails (older/partial context) it falls back to emitting
   `Bridge.match_started_received(slot, room_state)` while the controller's
   handler is guarded by `_entering_session`.
4. Snapshot streaming: the new `SkirmishRoomClient` starts at seq 0; the first
   server frames may be deltas against the old lobby baseline, so it triggers
   the existing `submit_skirmish_resync` path and the server answers with a FULL
   keyframe; the mirror also snaps on sequence gaps. `request_chat_history()`
   pulls the receiver-filtered chat log.
5. If the room map inputs changed (seed/size/active seats/map type) the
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
  max(roster.get_player_count(), 2), base, map_type_id)` — the exact call the
  server's `SkirmishRoomSimulation._build_world` makes, including the validated
  `match_options["map_type_id"]` (default `"mainland"`). The map cache signature
  and presenter signature include the map type, so prebuild, cold rebuild and
  rematch reuse stay identical to the server.
  `TestValleyMap.rebuild_for_definition` builds terrain/water/props/forests and
  navigation-free picking colliders; `MapEdgeVoid.attach` binds flush to the
  active definition; `RtsCameraController` bounds are set to
  `playable_bounds`, focus starts on `get_spawn_position_for(local_slot)`.
  Nation colours come from the roster; team tint is
  `LobbyRosterModel.team_color(team_id)` for seats 1-8.
- **Entities:** every mirrored unit/building becomes a `NetworkEntityView`
  (factory model key from `UnitDefinition.model_key` / hero
  `SkirmishHeroRules.get_model_key` / `BuildingDefinition.model_key`, fallback
  primitive if unknown; `TeamColorApplier.apply_to_model` with team colour;
  selection ring; billboard health bar coloured own/ally/enemy; buildings under
  construction scale vertically, show a gold construction bar and progress in
  the selection card). Identity changes (upgrade, conversion, owner change)
  rebuild the model. Building yaw from snapshots is applied immediately;
  stationary units use their snapshot yaw while moving units face their
  horizontal heading. Hero `mounted` state from snapshots drives the shared HUD
  mount/skill display (the 3D hero model itself stays the same placeholder mesh).
- **Fog/interest:** the mirror and the 3D scene only contain entities present in
  the viewer's latest server frame (own + allied always; enemies only when
  visible to this viewer / inside the 55 m fog-off interest radius; resource
  nodes only when explored/visible). `NetworkHudWorld` creates wrappers only for
  mirrored entities and frees removed wrappers immediately; hidden enemies are
  never rendered or shown on the minimap/HUD. No client-side fog shader is drawn
  (the server simply omits hidden data); explored-terrain overlay is not
  implemented.
- **Resources/sites:** `SkirmishRoomClient.get_resource_nodes()` (streamed
  upserts/removals, nearest-first, up to ~1-3 s to populate) are rendered as
  resource views (`tree/wood/stone/gold/berry/sheep/deer/boar/fish` model keys,
  owned sheep get owner tint) and shared-HUD/minimap entries.
  `get_sites()` renders ground ring markers coloured by owner/capturing team with
  a progress pulse; the shared territory panel lists sites with
  owner/capturer/progress/contested status and team scores. Both caches
  self-heal after reconnect/legacy frames.
- **Interpolation:** `NetworkMatchMirror` keeps per-entity samples
  `(t0,p0,t1,p1)` in server `elapsed` seconds (decisecond-quantized). Equal
  elapsed replaces `p1`; normal frames shift; teleport (> 5 m), first frame,
  resume/keyframe gap (seq jump > 2) or elapsed rollback collapse to a snap.
  `advance_clock(delta)` advances a render clock clamped to `[.., elapsed]` with
  a 0.1 s presentation delay, 0.25 s max step and 0.75 s stall resync. Views are
  sampled at `sample_position(id)` each `_process` and face their heading/yaw.
  No local prediction: commands never mutate mirrored positions; authority is
  the next snapshot.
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
  cancelled); Enter finishes a wall line. Shared-HUD helpers
  (`get_idle_worker_ids`, `select_next_idle_worker`, `get_placement_worker_ids`,
  `get_placement_reason`, `focus_selection`, `issue_drill`, `has_entity`) feed
  the idle-worker chip, build hint, minimap and tests.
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
  terrain, prerequisites and ownership rules remain server-side. The shared HUD
  reflects placement mode/hint through `set_build_mode_active` / build hint from
  `NetworkHudPresenter`.
- **Shared command menu:** building/search/train/hero/worker tiles and tooltips
  are generated by `SkirmishHud` from content definitions and adapter queries;
  tile actions route through `NetworkMatchHudGlue` to validated intents (see
  "Unified HUD with single-player"). Programmatic intent helpers
  (`issue_move/stop/gather/attack/train/research/advance_age/upgrade/specialize/
  set_rally/clear_rally/hero_skill/recall_hero/hero_toggle_mount/issue_build/
  issue_build_wall_line/handle_right_click_target`) remain the single path used
  by HUD and tests.
- Disabled input: while paused for a reconnect, locally reconnecting, match
  over, room terminal, HUD modal/pause menu open, or AI-taken-over seat
  (`can_issue_commands()` also gates `SkirmishRoomClient`).

## Tests and exact results

Godot 4.8.stable headless unless noted; targeted suites via
`SUITES=... --script /tmp/opencode/run_suite.gd` (same lifecycle as
`tests/run_suites.gd`).

| Check | Result |
|---|---|
| `--headless --import` | exit 0, 0 `SCRIPT ERROR` / `Parse Error` / `ERROR:` lines |
| `tests/unit/test_network_match_mirror.gd` | 8 tests, 0 failed (mirror caches/teams/removal/stale; interpolation determinism/clamp/equal-elapsed/teleport/gap/clock; 28-action builder↔codec coverage + local rejection; right-click mapping; view-model formatting/event text; map determinism vs. server call; placement advisory/clamp) |
| `tests/integration/test_network_skirmish_match.gd` | 5 tests, 0 failed (real scene + shared `SkirmishHud` + fake bridge: boot/map/views/resources/sites/HUD readouts/minimap/events/fog removal; slot-2 fog absence + reveal/remove; shared HUD worker build ghost/wall line + TC train/queue + age + upgrade + hero skills/warhorse + inspect worker mixed 15 wood/35 food + right-click/gather/carry_sheep/livestock/forge; chat box+ChatPanel/unread/history/300 ms throttle/pause gate; pause/AI takeover/rich result/rematch in place/terminal room-left) |
| `tests/integration/test_shared_hud_parity.gd` | 1 test, 0 failed (same HUD scene/script, identical static Control skeleton + fixed-panel rects at 1600x900 and 1280x720 for empty/worker build/TC train+age/rich result overlay, single network ChatPanel) |
| `tests/unit/test_ui_copy_hygiene.gd` | 3 tests, 0 failed (no ellipsis/Turkish chars in HUD/scene UI strings) |
| `tools/run_content_validation.gd` | exit 0 — `RESULT: PASSED (0 error(s), 0 warning(s))` |
| `tests/unit/test_code_hygiene.gd` (last) | 4 tests, 0 failed (typed public APIs, no debug/unfinished markers, all scripts ≤ 999-line budget, discoverable scripts) |
| E2E `run_network_skirmish_match_test.sh` | `NET_MATCH_TEST_PORT=47912 NET_MATCH_TEST_LOG_DIR=/tmp/opencode/network_match_hud_e2e/e2e_run2 bash tests/multiplayer/run_network_skirmish_match_test.sh 47912` → `MARKER result role=alpha PASS checks=59`, `role=beta PASS checks=51`, `MARKER shell result PASS`, both exits 0, 0 engine/script errors in server/alpha/beta logs. Alpha: `HERO_MOUNTED`, `SYNC keyframes=57 deltas=222 max_frame=564 resources=53`, `STATE P1 wood=185 age=age.outpost P2 wood=200 age=age.outpost`, `RESULT winner=1 team=1 title=VICTORY`. Beta: `FOG_HIDDEN`, `RATE_LIMITED`, `RECONNECTED seq=190`, identical `STATE`, `LEFT title=DEFEAT`. Consolidated targeted batch (mirror 8 + integration 5 + parity 1) `SUITES: 14 tests, 0 failed`. |

### E2E scenario (`run_network_skirmish_match_test.sh`)

Each client process drives the real lobby protocol first (real
`DedicatedServerBridge`, `DedicatedRoomClient`, `SkirmishRoomClient`), prebuilds
the room map via `NetworkMatchMapCache.prepare_for_room` (lobby phase, before
ready), then hands off to the real `network_skirmish_match.tscn` in one
synchronous swap on the persistent ENet peer and interacts through the shared
`SkirmishHud`.

- **Room:** four-seat map, seed 4242, two teams, fog on, heroes on, territory
  on, starting age outpost, AI slot 3 (team 2), slot 4 closed, alpha aurelith
  slot 1, beta ironvale slot 2.
- **Alpha (slot 1):** verifies map `four`/capacity 4/3 active spawns, viewer
  slot 1, view count == mirror count, streamed resources rendered, shared HUD
  wood readout/resource text match the wallet, territory panel visible with
  capture sites, objective strip populated; selects its worker (shared HUD card
  "Worker"), contextual move + gather through the input controller, checks the
  view follows the interpolated mirror position and faces its heading; selects
  the Town Center, opens the shared Train tab and presses the Worker tile
  (`press_train_button`), waits for the new entity excluding starting workers +
  `unit_trained` event; selects the hero, opens the shared Hero tab and presses
  the Warhorse tile (`hero_skill:ability.warhorse`) (`hero_mount_changed`,
  `is_hero_mounted`); observes pause + resume around beta's reconnect and input
  re-enabling; waits for gather delivery to change wood; stops the worker,
  checks keyframes/deltas and `max_frame_bytes <= 1064`; sends a real chat line
  through the server relay; receives the shared rich result overlay (`VICTORY`,
  winner line "Winner: You (Team 1)", message/reason/stat rows populated) and
  readies for a rematch (button locks).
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
  alpha, then forfeits (leave) and sees the shared terminal result overlay
  (DEFEAT, rematch disabled) with `LEFT` marker.

## Rendered screenshots (1600x900 and 1280x720)

Harness `/tmp/opencode/network_match_hud_shots.gd` (real network scene + shared
`SkirmishHud` + presenter/input, fake bridge feeding compact server-shaped
snapshots with `pop_used/pop_cap`, queue, yaw/mounted fields; `DISPLAY=:2`).
Output directory `/tmp/opencode/network_match_hud/` contains the same ten
states at both resolutions (`1600x900_*.png` and `1280x720_*.png`):

| State file prefix | Content |
|---|---|
| `01_overview` | Live match overview: four-seat generated map, own TC/Barracks/House (55% construction)/Watchtower, workers/militia/archer/hero, allied AI seat 4, trees/berries/gold/stone/sheep/deer, capture-site rings, shared TerritoryPanel (holds / capturing 45% / contested), Stockpile (185/100/80/65, Pop 4/20), Objective strip, minimap, top-right chat box + open ChatPanel with global/system lines, combat log/feedback in shared HUD. |
| `02_worker_build_tab` | Worker selected: shared selection card (`Your Worker`, HP 45/45, Gathering), Build tab with building tiles (locked dimmed tiles + costs) and build hint "Workers ready: 1 — pick a building to place." |
| `03_tc_train_tab` | Town Center selected: shared Train tab with Worker tile at 35% queue progress, queue strip `Worker 35%`, building tabs (Train/Age/Hero). |
| `04_hero_tab` | Hero selected (Aurelith Dawnmarshal): shared Hero tab with Warhorse / Mend Allies / Call Retinue / Dawn Benediction skill tiles and "4/4 skills ready" status. |
| `05_inspect_worker` | Right-click InspectOverlay on the Worker selection header: Training cost shows mixed nation cost "15 wood, 35 food" (no gold), stats and description; local tree paused. |
| `06_help_overlay` | Shared HelpOverlay codex (sections, search, quick start) over the dimmed HUD. |
| `07_pause_menu` | Shared PauseMenu: Resume / Settings / Controls / Help / Surrender / Main Menu with room/seat subtitle and hidden Restart button; HUD/input dimmed behind it. |
| `08_result_overlay` | Shared rich MatchResultPanel after forfeit victory: VICTORY title, winner line, reason/message, duration/stat rows, rematch/return buttons and prompt. |
| `09_fog_hidden` | Enemy party absent (fog of war); own + allied views only, feedback "Enemy party hidden by fog of war." |
| `10_fog_revealed` | Enemy scout party revealed (Ironvale swordsman/archer/spearman/hero/campfire/worker) with red markers, mixed multi-selection, feedback "Enemy party spotted near the watchtower." |

`SHOT_STATE` printed by the harness: `fog_hidden views=16 entities=16
resources=20 sites=3`; `fog_revealed before_views=16 after_views=22
entities=22`.

## Known limitations / notes

- **Hero skill cooldowns/mana are not replicated in snapshots:** shared hero
  skill tiles show all skills as ready; casting is still server-validated
  (cooldowns/range failures arrive as feedback). Researched technologies are
  tracked from `research_completed` events, so joining mid-match may miss
  completed techs until a later event/refresh; active research comes from the
  snapshot's `research_id/research_progress/research_remaining`. Production
  queues show the first unit id repeated `queue_count` times with only the
  active item progress (remaining queued units' remaining times are not
  replicated). Rally points and field internals are not replicated (`has_rally_point`
  false, field state empty); worker rate insights are estimated from mirrored
  tasks and local wallet sampling (no target/carry fields in snapshots).
- **Snapshot coverage now includes** building yaw, hero mounted, population
  used/cap, age advancing/progress, research active/progress/remaining and
  building queue count/unit id/progress via NET-SYNC; building yaw is applied to
  views and stationary units use snapshot yaw, while the hero mount state drives
  the shared HUD display (the hero model does not swap to a separate horse mesh).
- **Result overlay:** the dedicated server's final `match_ended` snapshot carries
  no reason token; final victory/defeat uses the shared neutral match-complete
  result unless the local client can infer territory-score/elimination from the
  mirrored state. Terminal local room-left/disconnect states use the rich
  DEFEAT panel with reason `&"resign"`/`&"disconnect"`, disabled rematch and the
  detailed departure text in feedback/combat log (not a separate ROOM LEFT
  banner). Per-seat roster rows from the old custom HUD are replaced by the
  shared territory/scores and result-panel team scores.
- **No local prediction / no fog-of-war terrain shader.** Own commands move
  nothing locally until the next snapshot; hidden areas are simply absent
  because the server omits them (enemy readability is server-authoritative).
- **Map prebuild cost:** building the 4-seat map in the lobby blocks the
  lobby's main thread for ~3 s once per changed room map/roster/map-type
  (debounced; own lobby handoff verified to stay connected). If the cache is
  missed (direct scene launch on a live peer, settings changed after ready
  without ensure), the cold fallback spreads generation/rebuild over frames with
  manual polls, but a very slow machine could still exceed the server's ~2 s
  reliable timeout and rely on auto-reconnect.
- **Hero skill targeting:** shared HUD skill tiles send the network `hero_skill`
  intent with `target_position = Vector3.ZERO` (world resolves self/aimed
  skills authoritatively, like the single-player/local handler); there is no
  network skill aim reticle. Hero movement/attack/embark/land/convert/drill/
  field actions remain contextual right-click (`convert`, `embark`,
  `work_field`, `assign_build`, `carry_sheep`, `move_livestock`) and test
  builders.
- **Forfeit** is a mid-match leave (`request_leave_room`), matching the server
  policy; there is no dedicated resign RPC. **Rematch** restarts the match in
  place via the ready flow; returning to the live lobby scene is not wired, so
  the shared result overlay offers Ready for Rematch and Leave to Menu.
- **Single-player parity details:** the shared HUD includes local
  onboarding/control hints and help/inspect overlays driven by the same
  `GameSettings` toggles; network match uses the same settings keys.
  `NetworkHudWorldRules` supplies adapter fallbacks for missing NET-SYNC getters
  so older/partial contexts still boot.

## NET-SYNC integrations consumed (networking files untouched)

- `SkirmishRoomClient.restore_match_context(room_state, local_slot)` +
  `DedicatedRoomClient.restore_room_context(room_state, local_slot)` are
  preferred in `_enter_session`, with the `Bridge.match_started_received`
  fallback.
- Snapshot fields via wrappers/delegation: entity `yaw`, `mounted`, building
  `queue_count/queue_unit_id/queue_progress`; player
  `get_player_economy_state`, `get_population_state`, `get_age_progress`,
  `get_research_state`/`get_researches`, `get_building_production_state`;
  `match_options["map_type_id"]` passed as the 6th arg of
  `MapGenerator.generate_for_match` in the map cache and presenter.
- All networking/client files remain owned by NET-SYNC; this slice only reads
  these public APIs through `has_method`/fallback guards where appropriate.
