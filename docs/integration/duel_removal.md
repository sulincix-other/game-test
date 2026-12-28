# Local, LAN and Legacy Online Duel Removal (2026-12-27 / 2026-12-28)

> **Update 2026-12-28:** the remaining legacy online 1v1 duel path described in
> the historical notes below has now also been removed. The dedicated server
> and Online Rooms flow is skirmish-only (2–8 seats). See
> [Online legacy 1v1 duel removal (2026-12-28)](#online-legacy-1v1-duel-removal-2026-12-28)
> at the end of this file; the older "Remaining online-duel notes" section is
> historical context only.

Status: **done**. Wars of Zurna's player-facing local **Duel vs Computer** and
**LAN listen-server duel (Host / Join)** were removed while keeping the local
Skirmish vs AI loop, the headless **dedicated server + Online Rooms** flow,
Settings, Quit and all shared/tested duel domain services working.

## Why

Online Rooms on the dedicated server replaced the earlier 1v1 prototype duel
slice (ADR 0002). Keeping two menu entries, a second networking client
(`NetworkDuel`), address/port validation and `--host`/`--join` launch flags for
modes that are no longer the supported multiplayer path duplicated UI, tests
and docs and blurred what "Online Rooms" actually offers today (dedicated 1v1
duel rooms; skirmish rooms are Agent N work and not available yet). The shared
simulation/services underneath (`HeroEntity`, `HeroState`, `HeroCommandService`,
`CombatService`, `DuelMatchService`, `DuelCommandEndpoint`,
`LocalDuelCommandEndpoint`, `DuelAiController`, `HeroRpgService`) are still
used by `DuelRoomSimulation`, `DedicatedDuelClient` and unit tests, so only the
two composition roots/scenes, their menu entries, flags and dead tests were
deleted.

## Removed

### Menu (`scenes/menus/main_menu.tscn`, `scripts/presentation/menus/main_menu.gd`)

- **Duel vs AI** / **Duel vs Computer** entry and glyph (`DuelVsAiButton`,
  `DuelTopRow`, `DuelGlyphHost`, `DuelHeadingBox`, `DuelKicker`, `DuelHeading`,
  `SingleDescription`, `SingleDivider`), `SCENE_DUEL_VS_AI`,
  `select_duel_vs_ai()`, `KIND_DUEL` and the swords glyph.
- **Host / Join LAN duel** entries, address/port fields and hints
  (`HostButton`, `JoinButton`, `AddressInput`, `PortInput`, `AddressField`,
  `PortField`, `AddressCaption`, `PortCaption`, `FieldsRow`, `MultiButtons`,
  `MultiEnterHint`, plus the now-unused `StyleInputNormal`, `StyleInputFocus`,
  `StyleKeyChip` styleboxes), `SCENE_NETWORK_DUEL`,
  `select_host_multiplayer()`, `select_join_multiplayer()`, `ACTION_HOST`,
  `ACTION_JOIN`, `MAX_ADDRESS_LENGTH`, `DEFAULT_ADDRESS`,
  `DEFAULT_PORT_TEXT`, `STATUS_READY_COLOR`, address validation helpers
  (`normalize_address`, `_get_address_error`, `_split_join_target`), address /
  port field accessors and handlers, and `_refresh_ready_hint()`.
- Status label stays (`%StatusLabel`, hidden when empty) and is now placed in
  `MultiColumn/StatusSlot` below `OnlineRoomsButton`; CLI errors still render
  there in red.
- The single-player card now contains only Skirmish vs AI; the multiplayer
  card is titled **Online Rooms** with kicker `MULTIPLAYER  ·  ONLINE ROOMS`,
  helper text `Browse 1v1 duel rooms hosted on dedicated servers. Skirmish
  multiplayer rooms are not available yet.`, and
  `Online Rooms — Dedicated Server` button at the same path
  `PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/OnlineRoomsButton`.
  Initial keyboard focus is `%SkirmishButton`.

### CLI flags (`MainMenu.parse_launch_args`)

| Flag | Before | Now |
|---|---|---|
| `--skirmish [--nation --enemy-nation]` | kept | **Kept** (same behaviour; resets pending setup when no nation flags) |
| `--gallery` | kept | **Kept** |
| `--dedicated-server [--port --max-rooms --ready-file --verbose]` | kept | **Kept** (values parsed/clamped by `DedicatedServerConfig`) |
| `--port` without `--dedicated-server` | host/join port | **Rejected**: `--port requires --dedicated-server.` (or `--dedicated-server cannot be combined...` / other combined-action error when combined) |
| `--max-rooms` / `--ready-file` / `--verbose` without `--dedicated-server` | rejected | **Rejected**: `--max-rooms, --ready-file and --verbose require --dedicated-server.` |
| `--host`, `--join`, `--join=...` (anywhere, including with `--dedicated-server`/`--skirmish`) | LAN host/join | **Rejected** as `Unknown launch option: <arg>` |

Parser result keys stay `{action, address, port, error}` for compatibility:
`address` is always `""` and `port` always `0` now (the dedicated server scene
reads `--port` itself). Combined actions other than `--dedicated-server` are
rejected with `Choose only one of --skirmish or --gallery.`; combining
`--dedicated-server` with another action reports
`--dedicated-server cannot be combined with other actions.`. `--port` is still
validated against `1024`–`65535` via `MainMenu.parse_port_text` when used with
`--dedicated-server`.

### Files deleted

- `scenes/match/prototype_match.tscn`
- `scripts/presentation/match/prototype_match.gd` (+ `.uid`)
- `scenes/match/network_duel.tscn`
- `scripts/presentation/match/network_duel.gd` (+ `.uid`)
- `tests/multiplayer/run_duel_network_test.sh`
- `tests/multiplayer/duel_network_runner.gd` (+ `.uid`)
- `tests/integration/test_prototype_match.gd` (+ `.uid`)
- `tests/integration/test_prototype_duel.gd` (+ `.uid`)
- `tests/integration/test_qa_hero_arrival.gd` (+ `.uid`)
- `tests/integration/test_hero_animations.gd` (+ `.uid`)

No stale `.uid` files were regenerated for any deleted path after
`--headless --import`.

## Kept (and why)

- **Online Rooms / dedicated flow (untouched):**
  `scenes/match/dedicated_duel.tscn`,
  `scripts/presentation/match/dedicated_duel_client.gd`,
  `scripts/presentation/match/duel_chat_controller.gd`,
  `scripts/presentation/match/reconnect_overlay.gd`,
  `scripts/networking/**` (including `dedicated/*`),
  `scripts/presentation/menus/server_browser.gd`,
  `scenes/multiplayer/server_browser.tscn`,
  `scenes/server/dedicated_server.tscn`,
  `tools/start_dedicated_server.sh`,
  `tests/multiplayer/run_dedicated_server_test.sh`,
  `tests/multiplayer/run_dedicated_reconnect_test.sh`,
  `tests/multiplayer/run_chat_network_test.sh` and their runners.
- **Shared duel simulation/application code (used by dedicated rooms/tests):**
  `scripts/application/services/{duel_command_endpoint,local_duel_command_endpoint,duel_match_service,hero_command_service,hero_rpg_service}.gd`,
  `scripts/ai/duel_ai_controller.gd`,
  `scripts/entities/hero/hero_entity.gd`, `HeroState`, hero scenes
  `scenes/entities/heroes/{knight,crimson_knight,vanguard}.tscn` and their
  `data/heroes/*.tres` definitions.
- **Presentation kept for the dedicated client/HUD tests:**
  `scripts/presentation/selection/{prototype_input_controller,hero_selection_controller}.gd`,
  `scripts/presentation/hud/{match_hud,hero_status_panel}.gd`,
  `scenes/ui/match_hud.tscn`.
- **Orphan-kept (left untouched by scope; now unused by the main menu):**
  - `scripts/networking/network_launch_config.gd` — `MainMenu` no longer writes
    it; still exercised by `tests/unit/test_network_protocol.gd` and its
    `MODE_LOCAL_AI`/`MODE_HOST`/`MODE_JOIN` values remain. Safe to trim once
    the networking owner and tests drop it.
  - `scripts/networking/{duel_network_bridge,duel_snapshot,command_rate_limiter,network_client_command_endpoint}.gd`
    — legacy listen-server protocol helpers with comments still mentioning
    `NetworkDuel`; retained per scope and still covered by
    `test_network_protocol.gd` (and `DuelNetworkBridge`-style ingress tests).
  - `hero.vanguard` definition/scene and `HeroRpgService` — no longer wired
    into any playable scene; kept for content validation, domain tests and
    potential skirmish hero wiring.
- **Skirmish, HUD/command menu, sheep, animation/binder, data, tools and
  `docs/integration/LEAD_CHECKLIST.md`** were not touched (the latter was
  explicitly out of scope and still contains historical references).

## Tests and docs updated

- `tests/unit/test_main_menu.gd` — rewritten for the stripped menu: required
  controls/text/initial focus, removed nodes/copy absent, 1600×900 and
  1280×720 layout without overlap, skirmish/online-rooms navigation, settings
  overlay focus/blocking, parser coverage for all kept/rejected flags and
  errors, deferred navigation and error status, skirmish nation flags.
- `tests/unit/test_qa_menu_clicks.gd` — real-mouse clicks now cover
  SkirmishButton → nation select and OnlineRoomsButton → server browser;
  removed join-validation test replaced with a check that removed controls do
  not exist and Enter activates initial focus.
- `tests/unit/test_menu_and_duel_hud_visuals.gd` — glyph hosts only Skirmish +
  Multi; primary/secondary button hierarchy checks Skirmish vs Online Rooms;
  Quit font smaller than Online Rooms.
- `tests/unit/test_environment_visuals.gd` — `MATCH_SCENE_PATHS` uses
  `skirmish_match.tscn` ("SkirmishMatch") and `dedicated_duel.tscn`
  ("DedicatedServer") instead of the deleted duel scenes.
- `tests/integration/test_hero_team_visuals.gd` — rewritten to spawn
  `knight.tscn` + `crimson_knight.tscn` directly, attach
  `ProceduralAnimationBinder` + `TeamColorApplier`, and assert blue/red team
  markers, alpha/unshaded material, selection ring toggle, animator presence,
  idempotent re-apply and clean free.
- `tests/unit/test_code_hygiene.gd` — removed `main_menu.gd` (now 934 lines,
  under the 1000-line budget) and deleted `network_duel.gd` from
  `LEGACY_LARGE_SCRIPTS`.
- `tests/unit/test_dedicated_ui_scenes.gd` — unchanged; continues to pass
  because `--dedicated-server --host` errors (unknown option) and
  `OnlineRoomsButton` keeps its path/text.
- Docs updated: `README.md`, `docs/GAME_DESIGN.md`, `docs/TECHNICAL_DESIGN.md`,
  `docs/TESTING.md`, `docs/NETWORKING.md`, `docs/DEDICATED_SERVER.md`,
  `docs/MULTIPLAYER_RECONNECT.md`, `docs/CONTRIBUTING.md`,
  `docs/CODEBASE_MAP.md`, `docs/MAINTAINABILITY_CONTRACT.md`,
  `docs/BATTLEFIELD_VISUALS_CONTRACT.md`, `docs/QA_BUG_LOG.md`,
  `docs/RTS_GAP_AUDIT.md`, `docs/RTS_GAP_CHECKLIST.md`,
  `docs/TEAM_AND_GLOBAL_CHAT.md`, `docs/adr/0002-duel-combat-ai-and-listen-server-multiplayer.md`,
  `docs/integration/{hero_rpg,dedicated_server}.md`, and post-contract notes in
  `docs/{SKIRMISH_CONTRACT,ROSTER_DRILL_CONTRACT,DEDICATED_SERVER_ROOMS_CONTRACT,MULTIPLAYER_RECONNECT_POLICY_CONTRACT,MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT,VISIBILITY_CULLING_CONTRACT,BUILDING_GROUNDING_AND_MAP_EDGE_CONTRACT}.md`.

## Validation (exact commands + results)

Engine: `/home/a/test/Godot_v4.8-stable_linux.x86_64` (Godot 4.8.stable).

| Check | Result |
|---|---|
| `--headless --path /home/a/test/game --import` | exit 0, no errors/warnings |
| Targeted menu/visual/hero suites (`test_main_menu`, `test_qa_menu_clicks`, `test_dedicated_ui_scenes`, `test_menu_and_duel_hud_visuals`, `test_environment_visuals`, `test_hero_team_visuals`, `test_qa_hud_real_clicks`) | **7 suites / 31 tests / 0 failed** |
| Related hero/combat/duel/dedicated/network/reconnect/menu suites via `tests/run_suites.gd` (includes `test_duel_ai_controller`, `test_duel_match_service`, `test_local_duel_command_endpoint`, `test_duel_room_simulation`, `test_dedicated_bridge_protocol`, `test_dedicated_server_config`, `test_dedicated_reconnect_flow`, `test_network_protocol`, `test_room_registry`, `test_reconnect_policy`, `test_reconnect_overlay`, `test_hero_rpg_service`, `test_hero_command_service`, `test_combat_service`, `test_match_hud`, and the menu/visual suites) | **29 suites / 191 tests / 0 failed** |
| `test_code_hygiene.gd` (run last) | **4 tests / 0 failed** (4/4) |
| Full headless suite `res://tests/run_tests.gd` | **168 suites / 1214 tests / 1206 passed / 8 failed** — all 8 failures are unrelated in-flight failures owned by other active work: `test_nation_select.test_layout_fits_at_1600x900_and_1280x720_without_clipping` (known 1280×720 content-scale leak), `test_skirmish_match` ×4 (1280×720 scale + worker drill/specialize UI), `test_skirmish_naval` ×1 (AI dock ship), `test_skirmish_world` ×2 (AI build plan / wall spawn). None touch the menu, duel-removal, dedicated-room or hero-visual areas. |
| `run_dedicated_server_test.sh` (port 47890) | PASS — alpha 67 checks, beta 50, gamma 34, 0 failures; shell PASS |
| `run_dedicated_reconnect_test.sh` (port 47892) | PASS — alpha 36 checks, beta 41, 0 failures; shell PASS |
| Headless smokes `--quit-after 30` with no args / `--skirmish` / `--host` / `--join=127.0.0.1` / `--port=7000` / `--dedicated-server --host` | all exit 0, 0 errors/warnings |
| `--skirmish` route probe (instantiate main menu, `apply_launch_args(["--skirmish"])`) | accepted, `current_scene=SkirmishMatch` |
| Menu screenshots `DISPLAY=:2` | `/tmp/opencode/duel_removal/menu_1600x900.png` and `menu_1280x720.png` inspected: two cards (Skirmish vs AI primary, Online Rooms secondary), no gaps, removed labels/glyphs gone, no clipping |

Full-suite log: `/tmp/opencode/duel_removal/full_suite.log`; targeted logs in
the same directory.

## Remaining online-duel notes for Agent N (and next maintainers)

1. **Online Rooms is dedicated 1v1 duel rooms only right now.** The main-menu
   helper text says so explicitly and `test_main_menu.gd` asserts it
   (`ONLINE_ROOMS_HELPER_TEXT`); update both when skirmish rooms become
   available. `test_dedicated_ui_scenes.gd` pins `OnlineRoomsButton`'s path
   (`PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/OnlineRoomsButton`),
   text (`Online Rooms — Dedicated Server`) and `MainMenu.SCENE_SERVER_BROWSER`.
2. **Untouched dedicated server path:** `DedicatedServer`,
   `DedicatedServerBridge`, `RoomRegistry`, `DuelRoomSimulation`,
   `DedicatedDuelClient`, `ServerBrowser`, reconnect/pause/AI-takeover and chat
   were not modified by this removal; `DuelAiController` remains the
   server-side AI takeover controller. Keep `DuelRoomSimulation` as the 2-human
   duel fast path when adding skirmish rooms (per the 19:52 contract).
3. **Legacy helpers left in place:** `scripts/networking/network_launch_config.gd`
   is no longer written by `MainMenu`; `scripts/networking/duel_network_bridge.gd`
   and `network_client_command_endpoint.gd` still carry `NetworkDuel` comments
   and single-peer listen-server assumptions. They were intentionally not
   edited in this task (networking scope) and remain covered by
   `test_network_protocol.gd`. If Agent N replaces them, remove/retarget that
   suite and `test_dedicated_server_config.gd`'s direct call to
   `DedicatedServerConfig.is_dedicated_server_requested(["--host", "--port=7000"])`
   (it tests the dedicated helper in isolation, not the removed menu flag).
4. **CLI/parser contract:** `MainMenu.parse_launch_args` rejects `--host`/`--join`
   as `Unknown launch option: <arg>` and rejects `--port` without
   `--dedicated-server` with `--port requires --dedicated-server.`. New
   dedicated/skirmish-room flags should extend the parser and
   `test_main_menu.gd`; keep `address`/`port` keys (`""`/`0`) or update tests
   and docs together.
5. **Shared hero/simulation code stays:** `hero.vanguard` data/scene and
   `HeroRpgService` are currently test-only; `DuelNetworkBridge`, `MatchHud`,
   `HeroEntity`, `CombatService`, `DuelMatchService` are shared with dedicated
   rooms/tests. `docs/integration/LEAD_CHECKLIST.md` was not edited and still
   lists historical `prototype_match.gd`/`run_duel_network_test.sh` items.
   `docs/CODEBASE_MAP.md` was updated by hand for the removed scenes/scripts
   and stripped main menu; regenerate it when convenient.


---

## Online legacy 1v1 duel removal (2026-12-28)

Status: **done**. The remaining legacy 1v1 online duel vertical slice was
removed from product code, scenes, server room flow, browser/lobby UI and
tests. Dedicated rooms and the Online Rooms flow are now **skirmish-only
(2–8 seats)**, while local Skirmish vs AI, Skirmish rooms, reconnect/pause/AI
takeover, chat, ops/moderation and skirmish network play remain intact.

### Removed

- **Legacy duel scenes/entities/presentation:** `scenes/match/dedicated_duel.tscn`,
  `scenes/ui/match_hud.tscn`, `scenes/entities/heroes/{knight,crimson_knight,vanguard}.tscn`,
  `DedicatedDuelClient`, `DuelChatController`, `MatchHud`, `HeroStatusPanel`,
  `HeroEntity`, `HeroState`, `HeroSelectionController`,
  `DuelLegacyInputController`/`PrototypeInputController`, `ServerBrowserDuelLobby`
  and the inline 2-seat lobby inside `ServerBrowser`.
- **Legacy duel application/AI/network:** `DuelCommandEndpoint`,
  `LocalDuelCommandEndpoint`, `DedicatedClientCommandEndpoint`,
  `NetworkClientCommandEndpoint`, `HeroCommandService`, `CombatService`,
  `DuelMatchService`, `DuelAiController`, `DuelRoomSimulation`,
  `DuelNetworkBridge`, `DuelSnapshot`, `NetworkLaunchConfig` (unused LAN-duel
  launch state) and the legacy `submit_move`/`submit_stop`/`submit_attack`
  bridge RPCs/signals plus `DuelSnapshot` validation paths.
- **Server/browser duel mode:** `RoomRegistry.MODE_DUEL` and all duel branches
  (rooms now always report `mode = "skirmish"` and always start
  `SkirmishRoomSimulation`); `DedicatedServerConfig.DEFAULT_ROOM_NAME` is now
  `"Skirmish Room"`; `DedicatedServer.get_simulation()` duel accessor removed;
  `RoomRosterSupport.needs_skirmish()` duel/skirmish split removed;
  `DedicatedRoomClient` move/stop/attack RPC helpers and duel snapshot fallback
  removed; browser filter modes are `All rooms` / `Joinable` / `Skirmish`,
  every room row opens the skirmish lobby and Quick Match only joins/creates
  skirmish rooms; lobby mode badge is always `SKIRMISH`.
- **Legacy duel tests/runners:** `test_duel_ai_controller`,
  `test_duel_match_service`, `test_duel_room_simulation`,
  `test_local_duel_command_endpoint`, `test_hero_command_service`,
  `test_combat_service`, `test_match_hud`, `test_menu_and_duel_hud_visuals`,
  `test_hero_team_visuals`, plus durable duel-only multiplayer ENet runners
  `dedicated_client_runner.gd`, `dedicated_reconnect_runner.gd`,
  `chat_runner.gd` and the `run_dedicated_server_test.sh`,
  `run_dedicated_reconnect_test.sh`, `run_chat_network_test.sh` wrappers.
  Affected surviving suites (room registry/roster, bridge protocol, room
  client seats, security fuzz, protocol, reconnect/moderation flows, browser/
  lobby/chat UI, menu/camera/environment visuals) were updated to skirmish-only
  fixtures and expectations.

### Retained intentionally

- **2-player Skirmish map size preset:** `MapSizePreset.ID_DUEL` (`"duel"`,
  label `"2 Players"`) is a map-size preset used by local Skirmish/Test Valley
  defaults, generated 2-player maps, lobby `size_id` and many map/resource
  tests. It is **not** the removed online duel mode; new skirmish rooms still
  default to this valid 2-seat map size. No map preset IDs were renamed.
- **Hero content/data:** `res://data/heroes/*.tres` (including `hero.knight`,
  `hero.vanguard`, `hero.crimson_knight` alternate definitions),
  `HeroDefinition`, `NationHeroCatalog`, `HeroRpgService` (its
  `load_relic_definitions()` static loader is still used by
  `SkirmishHeroRpgService`, network HUD view models and inspect pages), and the
  skirmish hero/RPG/skill systems remain. The obsolete `HeroEntity` scene-body
  wrapper and `HeroState` runtime were removed; `test_hero_domain` and
  `test_hero_rpg_service` were trimmed to the surviving data/service coverage.
- **Shared presentation/domain helpers:** `WorldPicker` (ground picking for
  skirmish; hero picking removed), `CombatRules.flat_distance` (used by
  `CombatStanceRules`), `CombatAnimationFeedback` (generic combat-signal
  listener used by animation tests), `ReconnectOverlay`, `ChatPanel`,
  `RoomChatClient`, and the skirmish HUD/result/reconnect stack.
- **Dedicated server skirmish flow:** room create/join/ready/start, roster
  settings, AI seats, teams, host kick/transfer, drain, chat, 60 s reconnect
  grace/pause/resume, AI takeover, late-token rejection, forfeit and metrics/
  audit/logs all continue through `SkirmishRoomSimulation`.
- **Multiplayer test assets kept:** `tests/multiplayer/dedicated_server_runner.gd`,
  `run_skirmish_room_test.sh` + `skirmish_room_runner.gd`, and
  `run_network_skirmish_match_test.sh` + `network_skirmish_match_runner.gd`.

### Validation (exact commands + results)

Engine: `/home/a/test/Godot_v4.8-stable_linux.x86_64` (Godot 4.8.stable).
Logs: `/tmp/opencode/duel_removal_targeted*.log`, `/tmp/opencode/duel_removal_skirmish_room.log`.

| Check | Result |
|---|---|
| `SUITES=test_dedicated_server_config,test_room_registry,test_room_roster_settings,test_dedicated_bridge_protocol,test_dedicated_room_client_seats,test_network_protocol` | **51 tests, 0 failed** |
| `SUITES=test_dedicated_reconnect_flow,test_dedicated_moderation_ops,test_chat_relay,test_server_browser_ux_ui,test_skirmish_lobby_ui,test_dedicated_ui_scenes,test_chat_ui_wiring` | **43 tests, 0 failed** |
| Unit/integration batch `test_security_fuzz,test_skirmish_room_simulation,test_reconnect_overlay,test_environment_visuals,test_camera_controller,test_hero_domain,test_hero_rpg_service,test_combat_rules,test_skirmish_lobby_model,test_qa_menu_clicks,test_visual_fix_ui_widgets,test_dedicated_moderation_bridge,test_dedicated_ops,test_room_moderation,test_lobby_moderation_model,test_lobby_ux_helpers` | **93 tests, 1 failed** (`test_environment_visuals::test_match_scenes_share_improved_sky_lighting_and_fog` — wrong replacement scene expectation; fixed to skirmish-only scene list) |
| Failing-method rerun ONLY `TEST_FILTER=test_match_scenes_share_improved_sky_lighting_and_fog` | **1 test, 0 failed** |
| `SUITES=test_multiplayer_8seat_soak,test_gamepad_navigation,test_accessibility_text_layout` | **14 tests, 0 failed** |
| `SUITES=test_main_menu,test_ui_copy_hygiene,test_procedural_animation_binder,test_building_hit_recoil_disabled` | **26 tests, 0 failed** |
| `SUITES=test_network_skirmish_match,test_shared_hud_parity,test_skirmish_interest_shared,test_network_hud_parity` | **11 tests, 0 failed** |
| `SUITES=test_server_browser_ux,test_network_match_mirror,test_lobby_host_moderation_ui,test_lobby_ux_polish` | **15 tests, 0 failed** |
| `bash tests/multiplayer/run_skirmish_room_test.sh 47870` (real ENet server + alpha/beta/gamma skirmish clients) | **PASS** — alpha 45 checks, beta 50, gamma 23; shell PASS |
| `--headless --path . --import` | **exit 0** |
| `--headless --path . --script res://tools/run_content_validation.gd` | **PASSED** — 0 errors, 0 warnings |
| `test_code_hygiene.gd` (run last) | **4 tests, 0 failed (4/4)** — `/tmp/opencode/duel_removal_hygiene.log` |

### Stale documentation references for lead/PRODUCT sync

The following docs were intentionally not rewritten here (owned by
lead/PRODUCT or historical archives) and still mention legacy duel classes or
deleted test/runner names:

- `docs/NETWORKING.md` (legacy duel rooms/RPCs, deleted test runner names),
  `docs/TESTING.md` (deleted duel/multiplayer suites and runner names),
  `docs/GAME_DESIGN.md`, `docs/TECHNICAL_DESIGN.md`, `docs/CODEBASE_MAP.md`,
  `docs/DEDICATED_SERVER_ROOMS_CONTRACT.md`, `docs/MULTIPLAYER_RECONNECT.md`,
  `docs/MULTIPLAYER_RECONNECT_POLICY_CONTRACT.md`,
  `docs/SECURITY_THREAT_MODEL.md`, `docs/MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md`,
  `docs/SKIRMISH_CONTRACT.md`, `docs/ROSTER_DRILL_CONTRACT.md`,
  `docs/VISIBILITY_CULLING_CONTRACT.md`, `docs/adr/0002-duel-combat-ai-and-listen-server-multiplayer.md`.
- `docs/integration/`: `dedicated_server.md`, `chat.md`, `multiplayer_reconnect.md`,
  `skirmish_rooms.md`, `network_sync.md`, `security_hardening.md`,
  `lobby_ux_polish.md`, `main_menu_multiplayer.md`, `skirmish_lobby.md`,
  `hud_pass3e.md`, `starting_age.md`, `map_count_expansion.md`, `testing_ci.md`,
  `visual_fix_ui.md`, `multiplayer_soak_security.md`, `release_docs_truth.md`,
  `LEAD_CHECKLIST.md` (historical notes), plus the earlier 2026-12-27 sections
  of this file.
- `docs/DEDICATED_SERVER.md` was updated to skirmish-only (rooms, client
  scenes, tests/runners and limitations); `README.md`/release/known-limitations
  docs are PRODUCT-owned and were not touched by this task.
