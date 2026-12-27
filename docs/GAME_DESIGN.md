# Game Design — Bannerfall

This document records the **current rules, content, controls, and balance assumptions** of the prototype and the approved design baseline. `AGENTS.md` §1 remains the project-wide source of truth; when a deliberate design decision changes, update both `AGENTS.md` and this file.

> **Status (truth reset 2026-12-27):** active prototype. Local **Skirmish vs AI** is playable end-to-end (nations, ages, economy, 36 buildings, 68 units, combat, stances, optional fog/auto-attack, win by destroying the enemy Town Center). A 1v1 **Duel** exists only on the headless dedicated duel server with **Online Rooms** (currently dedicated 1v1 duel rooms; the local Duel vs Computer and LAN listen-server duel modes were removed on 2026-12-27 — see `docs/integration/duel_removal.md`). **Skirmish multiplayer** (2–4 players, teams, lobby, seeded maps) is in progress (`docs/MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md`) and not playable yet. **Team/global chat** is implemented in dedicated lobby rooms and duels; offline skirmish and skirmish-room chat hooks are ready but not wired into those scenes yet (`docs/TEAM_AND_GLOBAL_CHAT.md`). Only what is listed under "Implemented today" exists; "Design baseline" and items marked in progress are targets, not claims.

## Design pillars

1. **Hero action** — each player directly commands one hero with RTS point-and-click movement and targeted abilities.
2. **Hybrid RTS** — players command groups with high-level orders instead of constant micro.
3. **Field construction** — no permanent pre-existing main base; players build forward camps and structures during the match.
4. **Resource economy** — workers gather wood, stone, and gold from contested locations.
5. **Territory control** — strategic sites grant score and/or economic advantage.
6. **Counter-based combat** — soft counters between unit roles matter without making any unit useless.

Readability, meaningful decisions over clicks, comeback potential, short feedback loops, and fair server-validated competition guide all rules.

## Implemented today

### Game modes

| Mode | Scene | Players | Forces | Result |
|---|---|---|---|---|
| Skirmish vs AI | `scenes/menus/nation_select.tscn` (+ `scenes/menus/game_setup.tscn`) → `scenes/match/skirmish_match.tscn` | 1 human + 1 AI | Chosen nation vs enemy nation on a generated map (map size + seed from setup; authored Test Valley layout for direct scene loads) | Match-ended overlay when a Town Center falls; pause menu/rematch flow |
| Online Rooms (Dedicated) | `scenes/multiplayer/server_browser.tscn` → `scenes/match/dedicated_duel.tscn` | Headless server runs rooms of 2 remote players | Knight vs Crimson Knight per room | Lobby, ready-up, rematch, reconnect/AI takeover, result overlay, lobby/duel chat; see `docs/DEDICATED_SERVER.md` |

Online Rooms currently host **dedicated 1v1 duel rooms only**; skirmish multiplayer rooms are not available yet. The removed local **Duel vs Computer** (`scenes/match/prototype_match.tscn`) and **LAN Duel (Host / Join)** (`scenes/match/network_duel.tscn`) modes are documented for history in `docs/integration/duel_removal.md`; their client launch flags `--host`/`--join` are now rejected as unknown options.

The **main menu** (`scenes/menus/main_menu.tscn`) is the project's main scene. It offers Skirmish vs AI (opens nation select), Online Rooms (opens the dedicated server browser), Settings, Quit and the CLI-only content gallery, and hosts the shared Settings overlay. Invalid CLI flags show an inline status/error line; `--port` is accepted only with `--dedicated-server`.

### Skirmish rules (local vs AI)

- **Setup:** main menu → nation select (Aurelith Compact, Ironvale, Dunescar, Thornwood; `NationRegistry`, nation-unique buildings/units, strengths/weaknesses) → `SkirmishMatch` → authoritative `SkirmishWorld` with `SkirmishContentRegistry` loading all `.tres` content. Player id 1 vs AI id 2.
- **Game Setup & map selection:** the nation-select header strip (`MatchSetupBar`) and the dedicated Game Setup page (`scenes/menus/game_setup.tscn`) hold all pre-match setup: map size (`MatchSetupState` + `MapSizePreset` chips 2P/4P/6P/8P/HUGE), terrain seed (fixed or Roll; stable across rematch restart) and the three match rules — Fog of War, map starts explored, Auto-attack. Rules are persisted in `GameSettings` and snapshotted on Start; the in-match Settings overlay only covers Display/Camera/Audio/Interface and **cannot change fog or match rules during a battle** (`SkirmishMatch._match_options` / `world.get_match_options()` are authoritative for the running match). Menu-started matches rebuild the map through `MapGenerator.generate_for_match(seed, size_id, player_count, base)`; see `docs/integration/game_setup.md`.
- **Start:** each side begins with a Town Center and a small starting force (worker + militia). The Town Center is the settlement heart (trains workers, hosts age advances, accepts all four resources, +15 pop) and the victory building; the Campfire is an Outpost support post (requires a Town Center) providing a heal aura and vision.
- **Economy:** server-owned resources wood, stone, gold, food (plus iron/mana and extended trade/field income from later expansions). Workers gather trees/stone/gold/food sources (farms, hunting, fishing, fields), deliver to valid drop-offs, construct, repair and specialize (7 paid specializations with drawbacks, `SkirmishWorkerService`).
- **Worker specializations:** server-authoritative one-time fee per Worker (`request_specialize_worker` spends atomically or rejects with `not_enough_resources`, no refund on rejected calls). Every profile has an advantage and an explicit drawback (`off_role_multiplier` + role build penalties):

| Specialization | Fee (w/s/g) | Advantage | Drawback |
|---|---|---|---|
| Farmer | 5 / 5 / 15 | +60% wood, tree, berries, sheep, deer, boar, farm | −20% other gathering, −25% build speed |
| Miner | 5 / 15 / 10 | +60% stone & gold | −20% other gathering & build speed |
| Builder | 10 / 10 / 10 | +80% build speed | −30% all gathering |
| Lumberjack | 10 / 5 / 20 | +80% wood & tree | −25% other gathering & build speed |
| Fisherman | 5 / 10 / 20 | +90% fish | −25% other gathering & build speed |
| Trader | 5 / 0 / 25 | +30% gold, +10% gold income, +15% trade | −20% other gathering & build speed |
| Scholar | 5 / 15 / 15 | +25% research speed | −20% gathering & build speed |

  Fees are weighted wood + stone + 2×gold: AI-used Farmer/Miner/Builder cost 40 so the unmodified AI can still afford two opening Workers and its first four specializations; the other profiles cost 50–55. Full contract, tradeoffs and pending HUD wiring are in `docs/integration/worker_specializations.md`.
- **Construction & production:** 36 data-driven buildings placed via ghost preview/`SkirmishBuildPlacer`; `SkirmishWorld.request_place_building` validates ownership, cost, bounds, terrain/slope/water, overlap, shore/dock rules and deducts atomically. Buildings progress construction (staged construction visuals: foundation + scaffold → low walls → partial shell → full model at completion; `BuildingConstructionVisual`), can be upgraded, and host unit production (`SkirmishProductionService`), drill conversions to specializations, and building-hosted research/age advances. Ordered **Wooden Wall** placement supports single walls or drag-defined lines (`SkirmishBuildPlacer` + `WallLinePlanner`); the server places validated segments and workers build the chain sequentially. Buildings with `aura_ability_id` (**Healing Shrine**, **Dawnspire Sanctum**) show a translucent pulsing ground aura ring at the resolved ability radius (`BuildingAuraVisual`; cosmetic only). Building roles/prerequisite data are listed below; runtime prerequisite rejection in `request_place_building` and the AI gate are phase-2 in progress (P0-01).
- **Technology & ages:** 4 ages (Outpost → Feudal → Castle → Imperial) and 20 technologies with prerequisites, building hosts and bonuses (`AgeService`, `TechnologyService`, `SkirmishTechBonuses`).
- **Army & combat:** 68 unit definitions across infantry/ranged/cavalry/siege/naval/support roles with soft counters (`CounterRules`, `DamageMatrix`), combat stances (aggressive/defend/patrol/hold), auto-retaliation, priest conversion, abilities/relics data and services, plus optional fog of war and auto-attack match options in `SkirmishWorld`, snapshotted at Start from Game Setup (`SkirmishMatch._match_options` → `SkirmishWorld.configure(..., match_options)`), never read live from `GameSettings` during a match.
- **Content systems:** 5 AI profiles (`SkirmishAiController` + `StrategicPlanner`, `ThreatAssessor`, `CounterProduction`), seasons/weather (`WorldSimService`), 5 map events, trade network, terrain effects. Some pure modules are delivered/tested but not yet ticked in the live world; status is tracked in `docs/integration/*.md`.
- **Production rally points & worker delivery:** select own completed production buildings (no own units selected) and right-click ground to set a server-validated rally point (3D flag marker); newly produced units move there on spawn (naval producers need open water). Workers display `Carrying: N kind` in the status card plus world-space carry badges, and right-clicking an own drop-off building sends them to deposit and resume their previous gather/build task (`SkirmishWorkerService`, `docs/integration/rally_and_delivery.md`).
- **Hero mode:** each player has a nation hero (respawns after 20 s). Press `T` to toggle a third-person action camera on the hero (WASD move, mouse look, LMB strike, wheel zoom, Sprint; RTS input is suspended and restored on exit) while simulation stays server-authoritative (`HeroThirdPersonController`, `HeroModeOverlay`).
- **Victory:** destroying the enemy Town Center ends the match (`match_ended(winner_player_id)`); `SkirmishMatch` shows the result overlay. There is no territory capture, score or timer victory yet (P0-04).
- **Not in skirmish yet:** attack-move/Shift queue input wiring (pure `OrderQueue`/`OrderRules` landed, P0-03), control groups (P1-07), offline skirmish chat UI hookup (`ChatPanel.configure_local` exists), skirmish multiplayer rooms (roster/diplomacy world layer landed in `SkirmishWorld`; dedicated rooms pending).

### Hero duel rules (shared simulation used by dedicated online rooms and retained unit tests)

> Local Duel vs Computer and LAN listen-server duel were removed as player-facing modes on 2026-12-27. The rules below describe the shared `HeroEntity`/`HeroCommandService`/`CombatService`/`DuelMatchService` simulation that still runs authoritatively inside each dedicated room (`DuelRoomSimulation`) and in the retained service tests.

- **Selection:** left-click your own hero to select it (selection torus appears, HUD shows its health). Clicking the enemy hero or empty ground does not select it. Only heroes owned by the local slot can be selected; clicking elsewhere deselects.
- **Move:** right-click ground issues a move intent. `HeroCommandService` validates bounds, finiteness, hero validity, and life state; accepted orders are executed by `HeroEntity` through `NavigationAgent3D` path following. A move order cancels any active attack; a rejected move does not cancel the active attack.
- **Attack:** right-click the hostile hero issues an attack intent. `CombatService` validates registration, distinct living owners, range, and cooldown. An accepted attack stops the attacker's movement and starts a chase (`HeroCommandService` move order toward the target) if the target is out of range. Once within `attack_range` (flat XZ distance), the attacker deals `attack_damage` through `HeroState.apply_damage` every `attack_interval` seconds. An attack on a target that dies ends automatically.
- **Stop:** pressing `X` issues a stop intent; the hero halts and any active attack is cancelled.
- **Health and death:** `HeroState` is the sole owner of health. The HUD displays the local hero panel (bottom-left) and enemy panel (top-right) read-only. Dead heroes are cleared from selection and cannot receive orders.
- **Match result:** `DuelMatchService` watches the two heroes' authoritative `died` signals and declares exactly one outcome (`player_won`, `player_lost`, or `draw`). On match end, commands are disabled, attacks are cancelled, AI is disabled, selection is cleared, and the result overlay blocks pointer input (in dedicated rooms `Enter`/`Esc` handling lives in `DedicatedDuelClient`).
- **UI isolation:** clicks on HUD cards and on the visible result overlay are consumed by the UI and never become world selection, move, or attack commands.
- **Feedback:** accepted moves/attacks, damage hits, rejected orders, waiting/connecting states, disconnects, and results appear as HUD toast/overlay messages.

### Local AI (Skirmish and dedicated-room AI takeover)

- **Duel AI (server-side takeover only):** the former local Duel vs Computer mode (player Knight vs a weaker AI Vanguard) was removed as a player-facing mode on 2026-12-27; `hero.vanguard` data and the Vanguard scene remain for tests/content validation. `DuelAiController` remains in use as the intent-only controller that `DuelRoomSimulation.enable_ai_for_slot` attaches when a dedicated-room player's reconnect grace expires. It waits `0.75 s` before its first engage, then evaluates on a slow retry interval (`0.4 s`). It **only submits attack intents** through `CombatService.request_attack`; chase movement, cooldowns, damage, death, and results are handled by the same authoritative services the human players use. It never writes health, positions, cooldowns, or outcomes directly. The AI stops and its attack is cancelled when the match ends or the controller is disabled.
- **Skirmish AI:** `SkirmishAiController` uses the same intent-only model against `SkirmishWorld` (gather/build/train/research/attack requests, profile-driven via `data/ai_profiles/*.tres`, with strategic planner, threat assessor and counter-production helpers). It has no privileged state access; the world validates every request like a player command.

### Online Rooms (dedicated server, 1v1 duel rooms)

- **Topology:** a headless `DedicatedServer` (`scenes/server/dedicated_server.tscn`, `tools/start_dedicated_server.sh`) hosts up to `max_rooms` independent 2-player duel rooms with lobby, ready-up, rematch, reconnect/AI takeover and a server browser (`scenes/multiplayer/server_browser.tscn` → `scenes/match/dedicated_duel.tscn`). Both players are remote clients; the server has no player slot.
- **Slots and fairness:** each room seats slot 1 with **Knight** (`hero.knight`) and slot 2 with **Crimson Knight** (`hero.crimson_knight`). Crimson Knight has identical stats to Knight (100 HP, 5.5 m/s, 18 damage, 1.9 m range, 0.9 s interval) so the duel is mirrored and fair.
- **Authority and replication:** only the server's `DuelRoomSimulation` runs `HeroCommandService`, `CombatService`, and `DuelMatchService`. Clients send intent-only RPCs (`move`, `stop`, `attack` by target slot), never apply orders locally, never mutate health upward, and render replicated 20 Hz snapshots with interpolation and downward-only health mirroring. The server derives the sender slot from the transport peer id, checks room membership and rate limits, then feeds the intent into the room's command endpoint.
- **Session flow:** browse rooms → join/create → lobby ready-up → authoritative 1v1 match → result overlay → rematch or leave. A transport drop mid-match pauses the room for a 60 s reconnect grace window with token resume; grace expiry hands the seat to server AI (`DuelAiController`). Explicit leave forfeits.
- **Chat:** room-scoped global/team/system chat is relayed by the dedicated server with rate limiting, sanitizing, team filtering, history resync and lobby/duel UI; see [TEAM_AND_GLOBAL_CHAT.md](TEAM_AND_GLOBAL_CHAT.md) and [integration/chat.md](integration/chat.md).
- **Removed modes:** the local Duel vs Computer (`prototype_match.tscn`) and LAN listen-server duel (`network_duel.tscn`, `--host`/`--join` CLI flags) were removed on 2026-12-27. Shared protocol helpers (`DuelNetworkBridge`, `DuelSnapshot`, `CommandRateLimiter`, `NetworkClientCommandEndpoint`, `NetworkLaunchConfig`) remain in `scripts/networking/` for the dedicated bridge/tests; see `docs/integration/duel_removal.md`.
- **Not available yet:** skirmish rooms (2–4 players, teams, lobby) are planned/in progress under the 19:52 contract and are not implemented. Online Rooms currently means dedicated 1v1 duel rooms only.
- Exact RPC contract, validation rules, and limitations (no dedicated-server export preset, no matchmaking, no skirmish network play) are in [DEDICATED_SERVER.md](DEDICATED_SERVER.md), [MULTIPLAYER_RECONNECT.md](MULTIPLAYER_RECONNECT.md) and [NETWORKING.md](NETWORKING.md).

### Chat (lobby rooms and dedicated duels)

- **Channels:** `ALL` (general, everyone in the same room including the sender) and `TEAM` (same-team peers only; unavailable and dimmed when the local player has no active ally, so always dimmed in 1v1 duels). System lines are server-authored only. Leading `/t ` `/team ` `/takim ` `/takım ` and `/a ` `/all ` `/g ` `/genel ` prefixes override the active channel.
- **Server authority:** clients send only channel + raw text (≤ 256 chars). The dedicated server rate-limits every request (3 messages / 3 s sliding window and a 0.35 s minimum gap; over-limit gets the notice "You are sending messages too fast." and is not stored), sanitizes control characters/whitespace, truncates to 160 chars, validates channel/team/empty and stores up to 60 entries per room. Team messages are addressed only to same-team recipients. Chat entries are not part of room state/summaries and never carry reconnect tokens.
- **History and notifications:** joiner/late/resumed clients receive a receiver-filtered history snapshot; history survives a rematch and clears when the room closes. System lines cover join/leave, match start, pause on disconnect, AI takeover, reconnect, and match result (forfeit result precedes the leave line on explicit mid-match leave).
- **UI:** the lobby shows an embedded 5-line chat card inside the room box (no toggle/close). The dedicated duel shows a compact `CHAT` toggle with unread badge (`1`…`9+`) on `ChatLayer` above the HUD; Enter opens chat during an active match, Tab switches ALL ↔ TEAM while open, Esc closes it; the panel closes and hides while paused for reconnect, reconnecting, on terminal overlays or when the result overlay is visible, so Enter/Esc keep their result/rematch meanings. The open panel docks above the HUD controls card at 1600×900 and 1280×720 and never uses a scroll container. Online skirmish-room teams use the roster team map; offline skirmish chat UI hooks exist (`ChatPanel.configure_local`, `append_system`, `append_local_entry`) but are not wired into `SkirmishHud`/`SkirmishMatch` yet — AI never reads or answers chat.

### Current controls

All 26 bindings live in `project.godot` as InputMap actions.

| Action | Input | InputMap action | Status |
|---|---|---|---|
| Pan / drag / zoom / rotate camera | `WASD`/arrows/edge, middle drag, wheel, `Q`/`E` | `camera_pan_*`, `camera_drag`, `camera_zoom_*`, `camera_rotate_*` | Implemented |
| Select / box select / Shift add | LMB, drag, Shift | `select`, `add_to_selection` | Skirmish; online duel rooms select own hero by click |
| Context command (move/attack/gather/build/assign/set rally/deliver) | RMB | `command` | Skirmish (right-click ground with production buildings selected sets their rally point; right-click own drop-off delivers carrying workers); online duel rooms move/attack |
| Hero mode toggle | `T` | `toggle_hero_mode` | Skirmish — third-person hero camera (WASD/`hero_sprint`, mouse look, LMB `hero_attack`, wheel zoom); `T` returns to RTS camera |
| Stop | `X` | `stop` | Implemented |
| Attack-move | `R` | `attack_move` | Mapped only — pure `OrderRules` ready, wiring pending (P0-03) |
| Queue order | Shift | `queue_order` | Mapped only — `OrderQueue` ready, wiring pending (P0-03) |
| Control groups | `1`–`5` | `group_1`–`group_5` | Mapped only (P1-07) |
| Build menu / cancel action | `B` / `Esc` | `toggle_build_menu`, `cancel_action` | Skirmish command menu / build-placer cancel / pause |
| Focus selection | Space or `F` | `focus_selection` | Skirmish |
| Cycle stance | `V` | `cycle_stance` | Skirmish (selected units) |
| Toggle HUD | `H` (also Shift+`H`) | `toggle_hud` | Skirmish |
| Restart / return | `Enter` on overlay | `restart_match` | Online duel overlay return / skirmish pause-rematch / return to menu |
| Chat | `Enter` open/submit, `Tab` ALL ↔ TEAM, `Esc` close; `/t ` `/a ` prefixes | handled by `ChatPanel` (no InputMap action) | Lobby room card + dedicated duel active match; disabled/hidden on pause, reconnect and result overlays |

### Current content

183 data resources under `data/` (validated by `tools/content_validator.gd`): **68 units**, **36 buildings**, **20 technologies**, **4 ages**, **8 abilities**, **8 relics**, **7 worker specializations**, **4 nations**, **5 AI profiles**, **9 weather/seasons** (4 seasons + 5 weather), **5 map events**, **7 hero definitions**, **1 map**.

| Content | ID | Data | Key values / notes |
|---|---|---|---|
| Knight (hero, duel slot 1) | `hero.knight` | `data/heroes/knight.tres` | 100 HP, 5.5 m/s, 18 damage, 1.9 m range, 0.9 s interval |
| Vanguard (hero, retired local-duel AI) | `hero.vanguard` | `data/heroes/vanguard.tres` | 80 HP, 4.6 m/s, 12 damage, 1.9 m range, 1.1 s interval; retained data/scene for tests and content validation (local Duel vs Computer removed 2026-12-27) |
| Crimson Knight (hero, duel slot 2) | `hero.crimson_knight` | `data/heroes/crimson_knight.tres` | 100 HP, 5.5 m/s, 18 damage, 1.9 m range, 0.9 s interval (mirrored Knight) |
| Test Valley (map) | `map.test_valley` | `data/maps/test_valley.tres` | 48×44 m, 16 subdivisions, procedural terrain/water/props/biomes, playable bounds `Rect2(-22, -19, 44, 38)`, nav agent radius 0.75 m / height 2.0 m / max climb 0.5 m / max slope 30°, nav cell 0.25 m; `MapGenerator` supports seeded maps |
| Nations | `aurelith`, `ironvale`, `dunescar`, `thornwood` | `data/nations/*.tres` | Strengths/weaknesses, unique building + two unique units each |
| Ages | `age.outpost`, `age.feudal`, `age.castle`, `age.imperial` | `data/ages/*.tres` | Hosted at a completed Town Center (Campfire is an Outpost support post, not an age host); unlock tiers for buildings/units/techs. Escalating advance costs/times (W/S/G, s): Outpost 0/0/0, 5 (free first age); Feudal 170/30/0, 42; Castle 110/50/100, 38; Imperial 180/90/180, 50 (weighted cost 207.5 → 372.5 → 652.5; AI pacing audit in `docs/BALANCE_LOOP.md`) |
| Units / buildings / techs / abilities / relics / worker specs | `unit.*`, `building.*`, `tech.*`, `ability.*`, `relic.*`, `worker.*` | `data/units/`, `data/buildings/`, ... | Skirmish content registry; see `docs/CODEBASE_MAP.md` §3 for every file |

Heroes are used only by the dedicated duel rooms (and retained service tests); skirmish does not spawn a hero yet. Test Valley is generated at runtime and contains rocks, pines, water features, resource nodes and a runtime-baked navigation mesh; in dedicated duel rooms, the opposing duelist spawns 5 m past the map centre in line with the player spawn.

#### Skirmish building roles & construction prerequisites (data + validation)

The skirmish content registry (`data/buildings/*.tres`, 36 buildings) gives every building a unique,
data-declared role (`BuildingDefinition.role_summary`) and a construction prerequisite graph
(`BuildingDefinition.prerequisite_buildings`). Details and runtime/UI/AI contract:
[BUILDING_ROLES_AND_PREREQUISITES.md](BUILDING_ROLES_AND_PREREQUISITES.md).

- **Starter root:** only **Town Center** (settlement heart: 1600 HP, 350 wood / 120 stone / 60 s,
  +15 pop, trains workers, hosts age advances, accepts wood/stone/gold/food) can be built without a
  prerequisite. **Campfire** is an Outpost support post (50 wood / 12 s, 260 HP, requires Town Center;
  heal aura 3/s, vision 14; no pop, drop-off or training).
- **Outpost Age tier:** Resource Camp (raw-material depot: wood/stone/gold only + economy research;
  requires Town Center), Field (worker-tended crops; Town Center), Barracks (core melee infantry;
  Town Center), Watchtower (early defense/vision; Town Center), Healing Shrine (heal aura + healer/banner bearer;
  Town Center), House (pop cap; Town Center), Archery Range and Stable (require Barracks),
  Blacksmith (requires Resource Camp), Workshop (light siege engines, requires Resource Camp + Barracks).
- **Feudal Age tier:** Wooden Wall (Town Center) → Stone Wall (direct-build requires Wooden Wall),
  Hunting Lodge and Farm (Town Center), Market and Dock (Resource Camp), Tavern (Market).
- **Castle Age tier:** Siege Foundry (Workshop + Blacksmith), Command Post and Grand Armory (Barracks +
  Blacksmith), University (Market + Blacksmith), Monastery (Healing Shrine).
- **Nation-unique:** Forgehold (Barracks), Dawnspire Sanctum (Healing Shrine), Wardengrove Lodge
  (Hunting Lodge), Caravanserai (Market).
- **Upgrade-only (no direct build, empty prerequisites):** Bazaar (Market), Mill (Farm), Guard Tower →
  Ballista Tower → Grand Bastion (Watchtower line), Reinforced Wall → Great Wall (Stone Wall line),
  Shipyard (Dock).
- **Distinctness:** Resource Camp no longer accepts food (Town Center is the universal starter dropoff;
  food also goes to Dock, Hunting Lodge, Mill, Market, Wardengrove Lodge). Monastery has
  `heal_per_second = 0.0` — Healing Shrine is the heal-aura building; Monastery trains monks, war
  priests and priests (conversion/support).
- **Enforcement (phase 2):** server-authoritative — a prerequisite counts only when owned, alive and
  completed; sites/enemy/ally buildings do not count; `request_build` rejects with
  `missing_prerequisite` and spends nothing, feedback `"Requires <X>."`. UI dims locked tiles, AI
  builds prerequisites first, validator (`get_building_prerequisite_errors`) enforces the full graph.

#### Procedural placeholder models (presentation only)

No external art assets exist; all visuals are procedural Godot primitives/materials built in-project (`scripts/presentation/content/`, see [ASSET_CREDITS.md](ASSET_CREDITS.md)):

- **Content gallery** (`scenes/bootstrap/content_gallery.tscn`, CLI `-- --gallery`): showroom of the original **24-key** `PlaceholderModelFactory` catalogue — 4 heroes (Knight, Ranger, Rogue, Commander), 8 units (Militia, Swordsman, Spearman, Archer, Crossbowman, Cavalry, Catapult, Healer), 9 buildings (Campfire, Barracks, Archery Range, Stable, Workshop, Watchtower, Resource Camp, Blacksmith, Healing Shrine), 3 resources (Wood, Stone, Gold).
- **Expanded runtime model factories:** `CharacterModelFactory` / `RosterCharacterFactory` build player/AI roster visuals with weapon/tool rigs; `StructureModelFactory` builds runtime structures with team/nation/building visual passes; `BuildingReview` (`scenes/bootstrap/building_review.tscn`) shows the structure catalogue. These are presentation wrappers driven by data keys; gameplay never depends on a specific model.

Hero visuals exist only for the three duel hero definitions (`hero.knight`, `hero.vanguard`, `hero.crimson_knight`) plus gallery models; the Ranger/Rogue/Commander hero classes, hero gameplay in skirmish, abilities tree UI and relic pickups in the live world are not implemented beyond their pure domain modules/data (tracked in `docs/RTS_GAP_CHECKLIST.md`).

## Design baseline (planned, not implemented)

The following targets come from `AGENTS.md` §1.2 and remain the long-term direction. Status column reflects the truth reset: local skirmish already exceeds the original unit/building/content scope, while the competitive multiplayer shape is still under construction.

| Area | Baseline target | Status 2026-12-27 |
|---|---|---|
| Camera / selection | RTS camera, click/box select, Shift add | Implemented |
| Local construction & economy | Place buildings, workers gather/build, production | Implemented in local skirmish |
| Permanent base | None; players establish forward settlements | Implemented (Town Center start; Campfire is a late support post) |
| Army orders | Move, attack, attack-move, defend, follow, retreat, hold | Partial: stances + orders live; attack-move/Shift queue/rally wiring pending (P0-03); follow/retreat/hold data exists |
| Skirmish hero | Hero in skirmish with abilities/respawn | Not implemented (heroes only in dedicated duel rooms) |
| Match length / modes | 8–15 min; 2v2 Conquest + FFA; 2–4 players first | In progress: 2–4 player roster/teams/lobby/skirmish network rooms (Agent M/W/U/N) |
| Territory & victory | Capture sites, score, timer, highest score wins | Not implemented; current skirmish victory = destroy enemy Town Center (P0-04) |
| Match flow | Countdown, resign, rematch, result stats | Duel rooms have ready/rematch; skirmish has pause/rematch only (P1-08) |
| Content | Baseline 4 heroes, 8 units, 9 buildings | Data/content expanded to 68 units / 36 buildings / 4 nations / 4 ages / 20 techs / 8 abilities / 8 relics / 9 weather / 5 events |
| Visuals | Low-poly medieval fantasy, readable silhouettes | Procedural primitive placeholders only (no external assets yet) |
| Scale target | Test 6–8 players before 12+ | Untested; current rooms are 1v1 duels |

### Planned rules and systems

- **Combat (local skirmish):** centralized damage pipeline with counter rules, damage matrix, morale/siege/amphibious/conversion rules data and services; stances + auto-retaliation; optional fog/auto-attack. Still planned/pending: hidden-target and match-option pass-through verification (P0-02), skirmish hero abilities/respawn, and full wiring of every pure tactic service (`docs/integration/combat_tactics.md`).
- **Army control:** formations (line, wedge, shield wall, loose) exist in pure `FormationRules` and `OrderRules` rally slots; attack-move, Shift-queued orders and rally points need world/input/HUD wiring (P0-03, design in `docs/integration/rts_command_layer.md`). Control groups/idle-worker cycle/under-attack alerts are P1-07.
- **Economy & construction (local skirmish):** implemented with server-side validation in `SkirmishWorld`/`SkirmishWorkerService`/`SkirmishProductionService`; building prerequisites still need runtime rejection + AI gate + HUD tile reasons (P0-01).
- **Heroes:** three hero definitions/scenes exist for dedicated duel rooms and tests (`HeroDefinition`). Ranger/Rogue/Commander, hero abilities in live play, ability trees/relic pickups in skirmish, and death/respawn rules for skirmish remain planned (pure `HeroProgression`/`HeroAbilityTree`/`RelicInventory`/`HeroRpgService` modules exist; `HeroRpgService` attachment is no longer wired into any playable duel scene after the local/LAN duel removal).
- **Territory and victory:** capture objectives with stable IDs, radius, capture rate, contest rules, score and time limit are **not implemented** (P0-04). Current local skirmish victory = enemy Town Center destroyed; server alone decides the winner.
- **Match flow:** dedicated duel rooms use lobby → ready-up → match → result overlay → rematch, with reconnect/AI takeover on transport drop. Full skirmish flow (`WaitingForPlayers → Lobby → Loading → Countdown → InProgress → Completed`) and resign/rematch/stats (P1-08) are planned with skirmish multiplayer (new 19:52 contract).
- **Disconnects:** dedicated duel rooms pause on transport drop, hold the seat for a 60 s token-resume grace window, then hand the seat to server AI (`DuelAiController`); explicit leave forfeits ([MULTIPLAYER_RECONNECT.md](MULTIPLAYER_RECONNECT.md)). Unit/building handover and abandoned-match resolution for skirmish multiplayer remain **undecided** and must be centralized in match rules (tracked in [NETWORKING.md](NETWORKING.md)).

## Balance assumptions

- All hero, map, unit, building, technology, age, ability, relic, worker-spec, nation, AI-profile and weather/event tuning lives in data resources under `data/` (custom `Resource` definitions validated on load and by `tools/content_validator.gd`), never in duplicated script constants. AI timing knobs (`initial_delay_seconds`, `retarget_interval_seconds`) are controller configuration; the AI has no unique combat numbers.
- Current numbers are **placeholder prototype tuning**, not competitive balance:
  - Dedicated online duel rooms are intentionally symmetric (Knight vs Crimson Knight, identical stats) for fairness; AI takeover uses the same controller with its configured engage timing.
  - The retired local Duel vs Computer was asymmetric and player-favored (Knight 100 HP/18 dmg/0.9 s vs Vanguard 80 HP/12 dmg/1.1 s); the Vanguard values remain in data for tests and content validation only.
  - Skirmish numbers come from the data files, `docs/BALANCE_REPORT.md` and `tools/balance_simulator.gd`; they have not been playtest-tuned for competitive 2–4 player matches. The latest automated pass re-tuned the 15 unit cost outliers (0 composite outliers now) and the age cost/time curve (Feudal 170/30/0 42 s, Castle 110/50/100 38 s, Imperial 180/90/180 50 s on a Town Center host); measured AI pacing on the 64×58 Test Valley loop is in `docs/BALANCE_LOOP.md`.
- Target match length (8–15 minutes, tuned around 12) and counter relationships apply to planned competitive modes; current local skirmish length depends on AI profile and data tuning.
- Content definitions use stable IDs (`hero.knight`, `hero.vanguard`, `hero.crimson_knight`, `map.test_valley`, `unit.*`, `building.*`, `tech.*`, `age.*`, ...); display names are never identifiers.

## Scope boundaries

The prototype currently spans a complete local skirmish-vs-AI loop and a headless dedicated server for online 1v1 duel rooms with server-authoritative room chat. The original local-AI and LAN listen-server 1v1 duel modes were removed on 2026-12-27 (`docs/integration/duel_removal.md`). It does **not** yet include skirmish multiplayer (2–4 players, teams, lobby, seeded maps — in progress), offline or skirmish-room chat scene wiring, territory/score/timer victory, skirmish heroes, attack-move/queue/rally wiring, prerequisite enforcement, dedicated-server export presets, interest management or latency/packet-loss tooling (duel reconnect/resume is implemented). Priorities and acceptance criteria are tracked item-by-item in [`docs/RTS_GAP_CHECKLIST.md`](docs/RTS_GAP_CHECKLIST.md) and [`docs/RTS_GAP_AUDIT.md`](docs/RTS_GAP_AUDIT.md).
