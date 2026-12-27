# Technical Design — Bannerfall

Describes the current architecture and the rules that keep it testable, server-authoritative, and safe to extend. `AGENTS.md` §3, §5–§7, and §22 are the governing rules. Truth reset 2026-12-27 against the live tree (213 scripts, 18 scenes, 180 `.tres` resources at time of writing after the local/LAN duel removal — other agents are still landing files; see `docs/integration/duel_removal.md`); regenerate `docs/CODEBASE_MAP.md` for exact per-file detail.

## Engine and project configuration

| Setting | Value |
|---|---|
| Engine | Godot `4.8.stable.official.6b1d9928d` (verified Linux binary: `/home/a/test/Godot_v4.8-stable_linux.x86_64`) |
| Language | Typed GDScript |
| Renderer | GL Compatibility (`gl_compatibility`) |
| Base viewport | 1600×900, stretch mode `canvas_items`, aspect `expand` |
| Physics tick rate | 30 ticks/s |
| Main scene | `res://scenes/menus/main_menu.tscn` |
| InputMap | 26 actions in `project.godot` (camera, select/command, add_to_selection, queue_order, stop, restart_match, attack_move, group_1..5, toggle_build_menu, cancel_action, focus_selection, cycle_stance, toggle_hud) |
| Persisted settings | 14 `GameSettings` keys in `user://settings.cfg` (display, camera, audio volumes, HUD, match rules) |
| Addons / dependencies / `assets/` | None — all geometry, materials and audio cues are procedural in-project |

## Layers and dependency direction

```text
Presentation  →  Application  →  Domain
(scene-bound)    (use cases)     (pure rules)
        Infrastructure / Networking / AI implement adapters
```

- **Domain** (`scripts/domain/`) depends on nothing scene-related: pure rules, content `Resource` definitions, math and state.
- **Application** (`scripts/application/services/`) orchestrates rules and validates intents; presentation-agnostic.
- **Entities** (`scripts/entities/`) are scene-bound adapters/builders connecting domain/application state to Godot nodes (navigation, physics, visuals).
- **AI** (`scripts/ai/`) submits intent requests only; `SkirmishAiController` and `DuelAiController` never mutate authoritative state.
- **Infrastructure** (`scripts/infrastructure/`) owns `GameSettings`, `AudioSettingsApplier`, `MatchSetupState`.
- **Networking** (`scripts/networking/`, `scripts/networking/dedicated/`) owns ENet transport, RPC bridges, snapshots, rate limiting, launch config, dedicated server/rooms. RPCs live on dedicated bridge nodes, never on gameplay services.
- **Presentation** (`scripts/presentation/`) interprets input, renders state, plays audio/VFX. Composition roots (`MainMenu`, `NationSelect`, `SkirmishMatch`, `DedicatedDuelClient`, `ServerBrowser`) wire modules together.

Avoid circular dependencies; communicate across boundaries with signals/events. Do not create monolithic managers — `skirmish_world.gd` is a large grandfathered facade (hygiene suite `LEGACY_LARGE_SCRIPTS`); new logic belongs in focused services.

## Modules

| Layer / folder | Key types | Responsibility |
|---|---|---|
| `core/` | `CollisionLayers` | Physics layer masks and navigation source mask |
| `domain/combat/` | `CombatRules`, `CounterRules`, `DamageMatrix`, `CombatStance`, `CombatStanceRules`, `FormationRules`, `AutoAttackRules`, `MoraleRules`, `SiegeRules`, `AmphibiousRules`, `ConversionRules` | Pure combat/counter/stance/formation/auto-attack/target math |
| `domain/commands/` | `OrderQueue`, `OrderRules` | Pure per-unit command queue (Shift semantics, wire encode/decode) and attack-move/rally rules; reuse `FormationRules`/`AutoAttackRules`; wiring pending (P0-03) |
| `domain/content/` | `ContentResource`, `UnitDefinition`, `BuildingDefinition`, `HeroDefinition`, `MapDefinition`, `TechnologyDefinition`, `AgeDefinition`, `AbilityDefinition`, `RelicDefinition`, `WorkerSpecializationDefinition`, `NationDefinition`, `AiProfileDefinition`, `WeatherDefinition`, `MapEventDefinition`, `BaseResource`, `ProgressionResource` | Immutable authored definitions with `validate()` |
| `domain/economy/` | `ResourceInventory`, `FieldState` | Resource totals, costs/affordability, field crop state |
| `domain/entities/` | `HeroState`, `UnitState` | Pure runtime state (health, life state, signals) |
| `domain/heroes/` | `HeroProgression`, `HeroAbilityTree`, `RelicInventory` | Pure hero RPG rules (tested/isolated; `HeroRpgService` no longer wired into any playable scene after duel removal) |
| `domain/maps/` | `TerrainShape`, `MapGenerator`, `MapSizePreset`, `MultiplayerMapBuilder`, `MultiplayerMapValidator` | Deterministic terrain, seeded generation, map-size presets/multi-spawn helpers (M/N phase in progress) |
| `domain/nations/` | `NationRegistry` | Nation ids, selection normalization, defaults |
| `domain/technology/` | `TechnologyTree` | Tech prerequisite/tree validation |
| `domain/vision/` | `FogGrid` | Pure per-team visibility grid |
| `domain/world/` | `WeatherCycle`, `MapEventScheduler`, `TerrainEffects`, `TradeNetwork`, `DiplomacyState` | Pure world-simulation rules |
| `application/services/` | `SkirmishWorld`, `SkirmishContentRegistry`, `SkirmishWorkerService`, `SkirmishProductionService`, `SkirmishTechBonuses`, `AgeService`, `TechnologyService`, `CombatService`, `AbilityService`, `ConversionService`, `VisibilityService`, `StanceController`, `WorldSimService`, `TacticsService`, `HeroRpgService`, `HeroCommandService`, `DuelMatchService`, `DuelCommandEndpoint`, `LocalDuelCommandEndpoint` | Authoritative use cases; `SkirmishWorld` validates every player/AI request and ticks simulation |
| `ai/` | `SkirmishAiController`, `StrategicPlanner`, `ThreatAssessor`, `CounterProduction`, `DuelAiController` | Intent-only AI |
| `entities/` | `TestValleyMap`, `entities/hero/HeroEntity`, `entities/skirmish/{SkirmishUnitEntity, BuildingEntity, ResourceNodeEntity, HarvestState, ...}` | Scene-bound entities and map builder |
| `infrastructure/` | `GameSettings`, `AudioSettingsApplier`, `MatchSetupState` | Persisted settings + audio bus application, menu→skirmish setup state |
| `networking/` | `DuelNetworkBridge`, `DuelSnapshot`, `CommandRateLimiter`, `NetworkClientCommandEndpoint`, `NetworkLaunchConfig`, `DedicatedConnectionState`, `DedicatedRoomClient`, `dedicated/*` | Duel RPC, snapshots, rate limits, dedicated server (`DedicatedServer`, `DedicatedServerBridge`, `DedicatedServerConfig`, `RoomRegistry`, `DuelRoomSimulation`, `DedicatedClientCommandEndpoint`) |
| `presentation/camera/`, `selection/` | `RtsCameraController`, `WorldPicker`, `HeroSelectionController`, `PrototypeInputController` | RTS camera rig and dedicated-duel-room pick/selection/input |
| `presentation/skirmish/` | `SkirmishMatch`, `SkirmishInputController`, `SkirmishSelection`, `SkirmishBuildPlacer`, `SkirmishHud`, `SkirmishCommandMenu`, `SkirmishMinimap`, `SkirmishHudFormat/Decor/Icons` | Skirmish composition root, input, selection, HUD, command card, minimap |
| `presentation/menus/`, `ui/` | `MainMenu`, `NationSelect`, `ServerBrowser`, `SettingsOverlay`, `PauseMenu`, `NationEmblem` | Menus, overlays, pause |
| `presentation/match/` | `DedicatedDuelClient`, `DuelChatController`, `ReconnectOverlay` | Dedicated online-room duel client, chat toggle, reconnect overlay |
| `presentation/content/` | `PlaceholderModelFactory`, `CharacterModelFactory`, `RosterCharacterFactory`, `StructureModelFactory`, `PlaceholderPalette`, `ContentGallery` | Procedural model factories and review scenes (37 scripts) |
| `presentation/animation/`, `effects/`, `environment/`, `audio/`, `fog/`, `hud/`, `performance/`, `ui_providers/` | Animation controllers, VFX, sky/water/biome builders, `AudioCueService`, fog controllers, `MatchHud`, culling | Presentation-only feedback and providers |

## Runtime data flow — local skirmish (`SkirmishMatch`)

1. `MainMenu.select_skirmish()` opens `NationSelect` (`scenes/menus/nation_select.tscn`); the chosen nations are stored in `MatchSetupState` and the scene changes to `skirmish_match.tscn` (CLI `--skirmish --nation --enemy-nation` bypasses nation select).
2. `SkirmishMatch._ready()` builds playable map + `SkirmishWorld`, loads nation starts, configures `SkirmishContentRegistry` (all `data/` `.tres`), spawns both sides (Campfire + starting worker/militia), and wires presentation: camera, picker, `SkirmishSelection`, `SkirmishBuildPlacer`, `SkirmishInputController`, `SkirmishHud`, `SkirmishCommandMenu`, `SkirmishMinimap`, fog/visibility culling, animations, VFX, tree-felling FX and audio cues.
3. `SkirmishInputController` turns unhandled mouse/keyboard input (filtered to `LOCAL_PLAYER_ID`) into world requests: `request_move`, `request_attack`, `request_stop`, `request_gather`, `request_assign_build`, `request_place_building`, `request_train`, `request_research`, `request_advance_age`, `request_convert_unit`, `request_set_stance`, worker drill/specialization, field work, etc. HUD buttons route through `SkirmishMatch` → the same world requests.
4. `SkirmishWorld` (authoritative, presentation-agnostic) validates ownership, match state, bounds/terrain, costs, prerequisites/ages, population and rate limits, deducts resources atomically, spawns/queues entities and emits `feedback` / state signals. It ticks research, ages, production, upgrades, income, fields, trade, units, towers, healing, conversion, visibility/auto-attack and AI when `advance(delta)` is called by the match.
5. Entities (`SkirmishUnitEntity`, `BuildingEntity`, `ResourceNodeEntity`) are scene-bound adapters under `SkirmishWorld`; `SkirmishWorkerService` drives gather/deliver/build/drill tasks; `SkirmishProductionService` handles queues. Save-free deterministic stepping is used by tests.
6. Replication for RTS multiplayer does **not** exist yet; planned 2–4 player skirmish rooms/teams/lobby follow `docs/MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md` in phases (M: maps/roster → W: world/teams → U: setup UI → N: dedicated rooms).
7. Victory: destroying the enemy Campfire calls `_end_match(winner)` → `match_ended` → `SkirmishMatch` result overlay. No territory/score/timer victory yet (P0-04).

### Wiring status (honest snapshot)

- **Landed in world:** candidate system, ages/techs, extended resources, fields/trade, worker specializations, conversion, naval/water, fortifications, `VisibilityService` + `_match_options` (fog/auto-attack defaults off) + `_tick_auto_attack`, harvest states, tech bonuses.
- **Pure modules delivered but partially/unwired** (see individual `docs/integration/*.md` for snippets): `OrderQueue`/`OrderRules` (P0-03), `WorldSimService`, `TacticsService`, `StanceController`/stance requests (world/AI/input references exist; verify at integration), `HeroRpgService` (isolated/tested; no playable scene wiring after the local/LAN duel removal), building prerequisite enforcement/AI gate/HUD reasons (P0-01 in progress), `GameSettings.get_match_options()` pass-through from `SkirmishMatch` (P0-02 in progress).
- `docs/integration/LEAD_CHECKLIST.md` is the rolling handoff list for wiring tasks.

## Runtime data flow — dedicated duel rooms (online rooms)

> The standalone local Duel vs Computer (`PrototypeMatch`) and LAN listen-server duel (`NetworkDuel`) composition roots/scenes were removed on 2026-12-27 (`docs/integration/duel_removal.md`). The shared command/combat/result services and RPC helpers remain in use by the dedicated server and tests.

- **Shared duel simulation:** `DuelRoomSimulation` → `LocalDuelCommandEndpoint` → `HeroCommandService`/`CombatService` → `HeroEntity`/`HeroState`; `DuelMatchService` decides the result; `DuelAiController` submits attack intents only for a seat after reconnect-grace AI takeover. `DedicatedDuelClient` renders the room snapshot through `MatchHud`, `PrototypeInputController`/`HeroSelectionController` and `DuelChatController`.
- **Dedicated server (`DedicatedServer` + `DuelRoomSimulation` + `RoomRegistry`):** presentation-free headless scene `scenes/server/dedicated_server.tscn` hosting up to `max_rooms` independent 2-player duel rooms, each with its own `DuelNetworkBridge`, lobby, ready-up, rematch, reconnect/pause/AI-takeover and authoritative simulation; clients use `ServerBrowser` (`DedicatedRoomClient`, `DedicatedConnectionState`) and `DedicatedDuelClient`. Clients send intent-only RPCs through `DuelNetworkBridge` (sender auth from transport, room membership, rate limit, payload validation); the server sends 20 Hz `unreliable_ordered` snapshots (validated by `DuelSnapshot.parse`, monotonic `seq`, downward-only health mirroring) and reliable session/feedback/match-end events. Launch and protocol: [DEDICATED_SERVER.md](DEDICATED_SERVER.md), [MULTIPLAYER_RECONNECT.md](MULTIPLAYER_RECONNECT.md), [NETWORKING.md](NETWORKING.md).
- **Legacy protocol helpers kept (input removed):** `DuelNetworkBridge` server-request ingress (single-peer allowlist + `CommandRateLimiter`), `NetworkClientCommandEndpoint`, `NetworkLaunchConfig` and the `DuelSnapshot` wire format remain in `scripts/networking/` and are covered by `test_network_protocol.gd`; `MainMenu` no longer writes `NetworkLaunchConfig` or accepts `--host`/`--join`.
- **Skirmish multiplayer:** not implemented yet; dedicated skirmish rooms are Agent N phase 4 of the 19:52 contract. Do not add a parallel `scripts/networking/skirmish/` effort.

## Settings, match options and audio

- `GameSettings` (`scripts/infrastructure/game_settings.gd`) is a static, `ConfigFile`-backed store (section `[settings]` of `user://settings.cfg`; test hook `set_save_path_override`). Keys: `window_mode`, `vsync_enabled`, camera speeds/edge-pan/zoom/rotate, `show_controls_in_match`, `start_hud_visible`, `auto_attack_enabled`, `fog_of_war_enabled`, `fog_start_explored`, `master_volume`, `music_volume`, `sfx_volume`.
- `apply_to_engine()` applies window mode/VSync and audio before the headless early return: `AudioSettingsApplier.apply_values()` ensures `Master`/`Music`/`SFX` buses exist (Music/SFX routed to Master), sets bus volume in dB and mutes disabled buses for volume 0; values are clamped 0–100 and stored as ints. Match rules (`get_match_options()`) are snapshots persisted as user prefs and must be passed into `SkirmishWorld.configure(..., match_options)` at match start (never mid-match) — pass-through is P0-02.
- `SettingsOverlay` (shared by main menu and skirmish pause) edits settings live with sliders/options and writes through `GameSettings.set_value()`; reset-to-defaults restores memory, file and engine state. Layout is tested to fit 1600×900 and 1280×720 without scrolling.

## Content resources and validation

- Definitions live under `data/` (180 `.tres`): 68 units, 34 buildings, 20 technologies, 4 ages, 8 abilities, 8 relics, 7 worker specializations, 4 nations, 5 AI profiles, 9 weather/seasons, 5 events, 7 heroes, 1 map.
- `SkirmishContentRegistry` loads and indexes content by stable ID (e.g., `unit.spearman`, `building.barracks`, `tech.bronze_weapons`); clients/requests carry IDs, never resource paths. Definitions validate positive stats, non-negative costs, prereqs, IDs, role/description fields; invalid content is reported by `tools/content_validator.gd` (via `tools/run_content_validation.gd`) and test suites.
- Balance numbers belong in `.tres` files, not scripts. `tools/balance_simulator.gd` and `docs/BALANCE_REPORT.md` cover balance checks.

## Scenes

| Scene | Purpose |
|---|---|
| `scenes/menus/main_menu.tscn` | Main scene: skirmish, online rooms (dedicated server browser), Settings, quit |
| `scenes/menus/nation_select.tscn` | Skirmish nation + start settings selection |
| `scenes/match/skirmish_match.tscn` | Local skirmish vs AI composition root |
| `scenes/match/dedicated_duel.tscn` | Client session inside a dedicated room |
| `scenes/multiplayer/server_browser.tscn` | Dedicated server browser/lobby |
| `scenes/server/dedicated_server.tscn` | Headless multi-room dedicated duel server |
| `scenes/maps/test_valley.tscn` | Runtime-generated Test Valley map wrapper |
| `scenes/entities/heroes/{knight,vanguard,crimson_knight}.tscn` | Duel hero scenes |
| `scenes/ui/{match_hud,skirmish_hud,pause_menu,settings_overlay}.tscn` | HUDs and overlays |
| `scenes/bootstrap/{content_gallery,building_review}.tscn` | Procedural model showrooms (presentation only) |

## Collision layers

Defined in `scripts/core/collision_layers.gd`; keep in sync with named layers in `project.godot`. Gameplay/presentation code must use these constants instead of raw integers.

| Constant | Bit | Value | Used by |
|---|---|---|---|
| `CollisionLayers.WORLD` | 1 | `1 << 0` | Terrain, rocks, pines, water/map static props; navigation source geometry |
| `CollisionLayers.HEROES` | 2 | `1 << 1` | Duel hero bodies; collide with `WORLD`, not each other |
| `CollisionLayers.NAVIGATION_SOURCE_MASK` | — | `WORLD` | Masks parsed when baking navigation meshes |

## Test and tool layout

- `tests/run_tests.gd` discovers `tests/unit/test_*.gd` (131 files at time of writing) and `tests/integration/test_*.gd` (43 files), runs every `test_*` method at a 1600×900 headless root and exits non-zero on failure. `tests/unit/test_code_hygiene.gd` enforces typed public functions, no debug `print(`/TODO/FIXME/HACK markers and the 1000-line budget for new scripts; run it last.
- `tests/multiplayer/` holds real multi-process ENet runners/scripts (`run_dedicated_server_test.sh`, `run_dedicated_reconnect_test.sh`, `run_chat_network_test.sh` with their `*_runner.gd`). The former `run_duel_network_test.sh`/`duel_network_runner.gd` LAN listen-server test was removed with the mode (2026-12-27).
- `tools/` holds `content_validator.gd` + `run_content_validation.gd` (content integrity incl. building prerequisite graph), `balance_simulator.gd`, and `start_dedicated_server.sh`.
- `docs/TESTING.md` lists exact commands, the targeted `SUITES=` helper, coverage areas and current caveats.

## Authority boundaries

- **Local skirmish:** `SkirmishWorld` is the sole authority for entities, ownership, economy, construction, production, research, ages, combat, visibility and victory, even though it runs in the same process as presentation. UI/AI submit requests; `SkirmishWorld` validates and mutates. Pure modules never trust caller-supplied outcomes.
- **Shared duel services (unit/in-process tests):** `LocalDuelCommandEndpoint` → `HeroCommandService`/`CombatService` → `HeroEntity`/`HeroState`; used by `DuelRoomSimulation` on the server and by retained service tests.
- **Dedicated duel rooms:** the server-side `DuelRoomSimulation` on `DedicatedServer` is the only authority for session start, transforms, attack acceptance, cooldowns, damage, death, pause/resume and result. Client RPCs are intent-only; sender identity comes from `multiplayer.get_remote_sender_id()`; commands are rate-limited and payload-validated before reaching the same services. Clients never submit health, damage, resources, ownership or outcomes.
- **Skirmish multiplayer (planned):** the dedicated skirmish room on `DedicatedServer` will own `SkirmishWorld`; clients send intent requests with request IDs/sequence numbers and receive replicated snapshots/events. Design constraints are fixed in `docs/NETWORKING.md` and the 19:52 contract; implementation is in progress.
- **Not hardened yet:** no dedicated-server export preset, no authentication/encryption, no interest management/fog-filtered replication for network play, no lag/packet-loss tooling, no command request IDs on duel RPCs (duel commands are last-writer-wins and idempotent enough for the prototype). Duel-room reconnect/resume with AI takeover is implemented; skirmish-room reconnect remains future work.

## Extension constraints

- Put new gameplay rules in domain/application code first; keep scenes/UI as adapters. UI must not compute outcomes or mutate domain state directly.
- Add narrow services (e.g., planned `TerritoryService`, order/rally service for P0-03) rather than expanding `SkirmishWorld` further; move logic out of the grandfathered world file when touching related systems.
- Do not add RPCs to arbitrary gameplay nodes; keep RPCs on a single bridge/server node per mode and document the authority contract and message schemas in `NETWORKING.md` first, with sender-derived identity and rate/payload validation.
- Use signals/registries instead of per-frame scene-tree searches as entity counts grow; stagger expensive AI/path decisions.
- Avoid `await` in authoritative simulation paths unless asynchronous behavior is intentional and race-safe.
- Keep critical rules runnable without a renderer so headless tests stay deterministic; use typed GDScript for public APIs, exports, collections and signals.
- Update the owning docs/ADRs in the same change (`AGENTS.md` §17); record significant architecture choices under `docs/adr/`.
