# Technical Design — Bannerfall

Describes the current architecture and the rules that keep it testable, server-authoritative, and safe to extend. `AGENTS.md` §3, §5–§7, and §22 are the governing rules. Truth reset 2026-12-28 against HEAD `5aa0160` (scorecard rev 50, 88.0/100): **389 `.gd` scripts**, 23 `.tscn` scenes, **216 `.tres` data resources**, **43 InputMap entries** (41 managed/rebindable game actions + built-in `ui_accept`/`ui_cancel`), 21 persisted settings keys, **333 headless test suites** (207 unit + 126 integration). Regenerate `docs/CODEBASE_MAP.md` for per-file detail; it may lag the live tree.

## Engine and project configuration

| Setting | Value |
|---|---|
| Engine | Godot `4.8.stable.official.6b1d9928d` (verified Linux binary: `/home/a/test/Godot_v4.8-stable_linux.x86_64`) |
| Language | Typed GDScript |
| Renderer | GL Compatibility (`gl_compatibility`) |
| Base viewport | 1600×900, stretch mode `canvas_items`, aspect `expand` |
| Physics tick rate | 30 ticks/s |
| Main scene | `res://scenes/menus/main_menu.tscn` |
| Version | `0.1.0`, build label `prototype` (`BuildInfo`, `scripts/infrastructure/build_info.gd`) |
| InputMap | 43 entries in `project.godot` = 41 managed/rebindable game actions (camera, select/command, modifiers, orders, control groups, build/cancel/focus/stance/HUD, hero mode/sprint/attack/aim/skills, combat log, idle/all-army, help, restart, garrison_alarm) + built-in `ui_accept`/`ui_cancel` gamepad menu actions; managed actions rebindable via `KeyBindingService` |
| Persisted settings | 21 `GameSettings` keys in `user://settings.cfg` + per-action keybinds in `user://keybinds.cfg` |
| Addons / dependencies / external assets | None — all geometry, materials and audio cues are procedural in-project; `assets/` contains only self-authored SVG cursor icons |

## Layers and dependency direction

```text
Presentation  →  Application  →  Domain
(scene-bound)    (use cases)     (pure rules)
        Infrastructure / Networking / AI implement adapters
```

- **Domain** (`scripts/domain/`) depends on nothing scene-related: pure rules, content `Resource` definitions, math and state (combat, commands, content, economy, entities, heroes, maps, nations, technology, territory, vision, world, chat, network reconnect policy).
- **Application** (`scripts/application/services/`) orchestrates rules and validates intents; presentation-agnostic.
- **Entities** (`scripts/entities/`) are scene-bound adapters/builders connecting domain/application state to Godot nodes (navigation, physics, visuals).
- **AI** (`scripts/ai/`) submits intent requests only; `SkirmishAiController` and `DuelAiController` never mutate authoritative state directly.
- **Infrastructure** (`scripts/infrastructure/`) owns `GameSettings`, `KeyBindingService`, `AudioSettingsApplier`, `MatchSetupState`, `BuildInfo`.
- **Networking** (`scripts/networking/`, `scripts/networking/dedicated/`, `scripts/networking/skirmish/`) owns ENet transport, RPC bridges, snapshots/wire codecs, rate limiting, room simulation/client mirrors, dedicated server/rooms, chat relay, reconnect. RPCs live on dedicated bridge nodes, never on gameplay services.
- **Presentation** (`scripts/presentation/`) interprets input, renders state, plays audio/VFX. Composition roots (`MainMenu`, `NationSelect`, `GameSetup`, `MapSelect`, `ServerBrowser`, `SkirmishLobby`, `SkirmishMatch`, `NetworkSkirmishMatch`, `DedicatedDuelClient`) wire modules together.

Avoid circular dependencies; communicate across boundaries with signals/events. Do not create monolithic managers — `skirmish_world.gd` (~8.5k lines) and `skirmish_hud.gd` (~5.1k lines) are large grandfathered facades (hygiene suite `LEGACY_LARGE_SCRIPTS`); new logic belongs in focused services below the size budget.

## Modules

| Layer / folder | Key types | Responsibility |
|---|---|---|
| `core/` | `CollisionLayers` | Physics layer masks and navigation source mask |
| `domain/combat/` | `CombatRules`, `CounterRules`, `DamageMatrix`, `CombatStance`, `CombatStanceRules`, `FormationRules`, `AutoAttackRules`, `MoraleRules`, `SiegeRules`, `AmphibiousRules`, `TransportRules`, `ConversionRules` | Pure combat/counter/stance/formation/auto-attack/morale/siege/amphibious/transport/conversion math |
| `domain/commands/` | `OrderQueue`, `OrderRules` | Pure per-unit command queue (Shift semantics, wire encode/decode) and attack-move/rally rules; world/input/HUD wiring pending (command-layer workstream in progress, not claimed at HEAD) |
| `domain/content/` | `ContentResource`, `UnitDefinition`, `BuildingDefinition`, `HeroDefinition`, `MapDefinition`, `MapArchetypeConfig`, `TechnologyDefinition`, `AgeDefinition`, `AbilityDefinition`, `RelicDefinition`, `WorkerSpecializationDefinition`, `NationDefinition`, `AiProfileDefinition`, `WeatherDefinition`, `MapEventDefinition`, `CaptureSiteDefinition`, `BaseResource`, `ProgressionResource` | Immutable authored definitions with `validate()` |
| `domain/economy/` | `ResourceInventory`, `FieldState`, `PassiveIncomeRules` | Resource totals, costs/affordability, field crop state, conditioned passive income/field-aura rates |
| `domain/entities/` | `HeroState`, `UnitState` | Pure runtime state (health, life state, signals) |
| `domain/heroes/` | `HeroProgression`, `HeroAbilityTree`, `RelicInventory`, `HeroRpgRules`, hero skill rules | Pure hero RPG/skill rules; XP/levels/relics wired live via `SkirmishHeroRpgService` |
| `domain/maps/` | `TerrainShape`, `MapGenerator`, `MapSizePreset`, `MapArchetypeRegistry`/`ConfigurableMapArchetype`/`MapArchetypeConfig`/builder, `MapOpenness`, `MultiplayerMapBuilder`, `MultiplayerMapValidator`, mountain/openness/resource/tree/fish layout helpers | Deterministic terrain, seeded **10-archetype × 5-size** data-driven generation (144×132 … 352×324), mirrored mountains/hills, open-space validation, multi-spawn helpers |
| `domain/onboarding/` | `GuidedTutorialModel` | Pure 10-step option-adaptive guided first-match tutorial predicates/cascade/snapshot state (persisted by `presentation/ui/guided_tutorial_state.gd` in `user://guided_tutorial.cfg`, shown by `presentation/skirmish/guided_tutorial_panel.gd`) |
| `domain/nations/` | `NationRegistry` | Nation ids, selection normalization, defaults, nation hero catalog |
| `domain/technology/` | `TechnologyTree` | Tech prerequisite/tree validation |
| `domain/territory/` | `TerritoryRules`, `TerritoryVictoryRules`, `TerritoryPlacement`, `CaptureSiteRegistry` | Capture/contest/decay/income/score rules, unlimited-match score-target + sudden-death precedence, deterministic site placement |
| `domain/vision/` | `FogGrid` | Pure per-team visibility grid |
| `domain/world/` | `WeatherCycle`, `MapEventScheduler`, `TerrainEffects`, `TradeNetwork`, `DiplomacyState` | Pure world-simulation rules |
| `domain/network/`, `domain/chat/` | `ReconnectPolicy`, `ChatPolicy`, `ChatHistory`, chat rate limiter | Pure reconnect/grace/token math and chat validation/filtering/limits |
| `application/services/` | `SkirmishWorld`, `SkirmishContentRegistry`, `SkirmishWorkerService`, `SkirmishProductionService`, `SkirmishTechBonuses`, `AgeService`, `TechnologyService`, `TerritoryService`, `CombatService`, `AbilityService`, `HeroSkillService`, `SkirmishHeroRpgService` (live), `ConversionService`, `VisibilityService`, `StanceController`, `WorldSimService`, `TacticsService`, `HeroCommandService`, `DuelMatchService`, `DuelCommandEndpoint`, `LocalDuelCommandEndpoint` | Authoritative use cases; `SkirmishWorld` validates every player/AI request and ticks simulation (hero XP/levels/relics, building tiers, transport, garrison alarm, conditioned passive income) |
| `ai/` | `SkirmishAiController`, `StrategicPlanner`, `ThreatAssessor`, `CounterProduction`, `DuelAiController` | Intent-only AI |
| `entities/` | `TestValleyMap`, `entities/hero/HeroEntity`, `entities/skirmish/*` | Scene-bound entities and map builder |
| `infrastructure/` | `GameSettings`, `KeyBindingService`, `AudioSettingsApplier`, `MatchSetupState`, `BuildInfo` | Persisted settings/audio/keybinds, menu→match setup state, version/build stamp |
| `networking/` | `DuelNetworkBridge`, `DuelSnapshot`, `CommandRateLimiter`, `NetworkClientCommandEndpoint`, `NetworkLaunchConfig`, `DedicatedConnectionState`, `DedicatedRoomClient`, `DedicatedRoomClientSnapshots`, `RoomChatClient` | Legacy duel RPC/snapshot helpers, client connection state machine, chat client |
| `networking/dedicated/` | `DedicatedServer`, `DedicatedServerBridge`, `DedicatedServerConfig`, `RoomRegistry`, `RoomRosterSupport`, `DuelRoomSimulation`, `DedicatedClientCommandEndpoint`, `SkirmishBridgeSanitizer`, `RoomChatRelay`, `BridgeTransportGuard` | Headless multi-room server, lobby/roster registry, legacy duel room simulation, bridge validation |
| `networking/skirmish/` | `SkirmishRoomSimulation`, `SkirmishRoomClient`, `SkirmishSnapshot`, `SkirmishCommandCodec`, `SkirmishCommandExecutor`, `SkirmishClientContext`, `SkirmishWire`, `SkirmishWireDecode`, `SkirmishInterest`, `SkirmishViewSync` | Authoritative 2–8 seat skirmish room, fog/interest-filtered compact wire (delta/ack/keyframe/resync, optional `FLAG_HERO_RPG`), **29-action** command allowlist, client mirror/context restore |
| `presentation/camera/`, `selection/` | `RtsCameraController`, `WorldPicker`, `HeroSelectionController`, `PrototypeInputController` | RTS camera rig and legacy-duel pick/selection/input |
| `presentation/skirmish/` | `SkirmishMatch`, `SkirmishInputController`, `SkirmishSelection`, `SkirmishBuildPlacer`, `SkirmishHud`, `SkirmishCommandMenu`, `SkirmishMinimap`, `TerritoryHudModel/Panel`, `MinimapObjectiveLayer`, `MatchResultModel/Panel`, `MatchStatsTracker`, `HeroThirdPersonController`, `HeroModeOverlay`, `SkirmishHudFormat/Decor/Icons`, `GuidedTutorialPanel`, `GarrisonAuraVisualLayer`, `HeroRpg` HUD/inspect helpers | Local skirmish composition root, input, selection, shared HUD, command menu, minimap, territory/result/guided-tutorial presentation |
| `presentation/match/` | `NetworkSkirmishMatch`, `NetworkMatchMirror`, `NetworkMatchIntents`, `NetworkMatchViewModel`, `NetworkEntityView`, `NetworkMatchPresenter`, `NetworkHudWorldRules`, `NetworkHudWorld`, `NetworkHudEntity`, `NetworkHudPresenter`, `NetworkMatchChat`, `NetworkMatchInput`, `NetworkMatchHudGlue`, `NetworkMatchFlow`, `NetworkMatchMenu`, `NetworkMatchMapCache`, `DedicatedDuelClient`, `DuelChatController`, `ReconnectOverlay` | Networked skirmish scene (shared-HUD adapter/input/result/chat/menu), legacy duel client, reconnect overlay |
| `presentation/menus/`, `ui/` | `MainMenu`, `NationSelect`, `GameSetup`, `MapSelect`, `MatchSetupBar`, `ServerBrowser`, `SkirmishLobby`, `LobbyRosterModel`, `LobbyWidgets`, `SettingsOverlay`, `KeyBindingControls/Capture`, `PauseMenu`, `HelpOverlay`, `InspectOverlay`, `NationEmblem` | Menus, lobby, settings/key rebinding, pause, Help Codex, inspect overlay |
| `presentation/content/` | `PlaceholderModelFactory`, `CharacterModelFactory`, `RosterCharacterFactory`, `StructureModelFactory`, `NationCharacterFactory`, `PlaceholderPalette`, `ContentGallery`, review scenes | Procedural model factories and showrooms (125 models; no external art) |
| `presentation/animation/`, `effects/`, `environment/`, `audio/`, `fog/`, `hud/`, `performance/`, `ui_providers/` | Animation controllers, VFX, sky/water/biome/mountain builders, `AudioCueService`/music/ambience directors, fog controllers, `MatchHud` (legacy duel), culling/LOD, combat log/onboarding/help providers | Presentation-only feedback and providers |

## Runtime data flow — local skirmish (`SkirmishMatch`)

1. `MainMenu.select_skirmish()` opens `NationSelect` (`scenes/menus/nation_select.tscn`); Nation Select/Game Setup/Map Select store nation, map type, map size, seed and match rules in `MatchSetupState` + `GameSettings`. Start stores the plan and changes to `skirmish_match.tscn` (CLI `--skirmish --nation --enemy-nation` bypasses menus with defaults).
2. `SkirmishMatch._ready()` resolves the match plan (`MatchSetupState.resolve_match_plan`), merges non-persisted territory defaults (`territory_enabled=true`, `score_target=600`, no time limit) and forces `heroes_enabled=true`, builds/rebuilds the deterministic map via `MapGenerator.generate_for_match` (or keeps the authored Test Valley layout for direct standalone loads), configures `SkirmishContentRegistry` (all `data/` `.tres`), spawns both sides (Town Center + 2 Workers + 1 Militia + nation hero, plus resources/sites), and wires presentation: camera, picker, `SkirmishSelection`, `SkirmishBuildPlacer`, `SkirmishInputController`, shared `SkirmishHud` (command menu, minimap, territory panel, result panel, Help/Inspect/Pause/Settings), fog/visibility culling, animations, VFX, tree-felling FX and audio cues.
3. `SkirmishInputController` turns unhandled mouse/keyboard input (filtered to `LOCAL_PLAYER_ID`, yielding when text UI has focus) into world requests: move, attack, stop, gather, assign/help build, place building, train, research, advance age, convert unit, set stance, worker drill/specialization, field work, hero move/attack/skills, recall, resign, etc. HUD buttons route through `SkirmishMatch` → the same validated requests.
4. `SkirmishWorld` (authoritative, presentation-agnostic) validates ownership, match state, bounds/terrain, costs, age/tech/building prerequisites, population, placement, route reachability and rate limits, deducts resources atomically, spawns/queues entities and emits `feedback`/state signals. It ticks research, ages, production, upgrades, income, fields, trade, units, towers, healing, conversion, visibility/auto-attack, territory, hero skills and AI when `advance(delta)` is called by the match.
5. Entities (`SkirmishUnitEntity`, `BuildingEntity`, `ResourceNodeEntity`) are scene-bound adapters under `SkirmishWorld`; `SkirmishWorkerService` drives gather/deliver/build/drill tasks; `SkirmishProductionService` handles queues; `TerritoryService` ticks 3 capture sites and unlimited-match victory rules; `HeroSkillService` resolves hero skills/mount/recall hooks; `VisibilityService` handles fog.
6. **Victory:** `_end_match(winner, reason)` is guarded by `_match_over`; reasons live are `town_center_destroyed` (or elimination), `score_target`, `sudden_death`, `resign`. Pause menu Surrender calls `request_resign`; `SkirmishHud.show_match_result(snapshot)` shows `MatchResultPanel` with `MatchResultModel` rows and `MatchStatsTracker` counters; Rematch reloads preserving `MatchSetupState`, Return to Menu leaves.
7. **Presentation-only systems:** onboarding hint cards, Help/Inspect, combat log filters, fog veil, health bars, minimap markers, audio, VFX — none own gameplay truth.

### Wiring status (honest snapshot, HEAD `5aa0160`)

- **Landed in world:** nations/starting bonuses, Town Center start + Campfire support post, ages/techs/starting age, extended resources, fields/trade/fish/livestock/wild animals, worker specializations, conversion, naval/water, transport ship embark/land with capacity 5→8→12, fortifications/1×1-tile walls/gates with contiguous wall lines, 1.1 m build grid + OBB collision/push-out, natural obstacles + route planning/reachability, building prerequisites + 46 buildings incl. 6 tier variants with per-instance Veteran/Elite upgrades + HUD reasons, `VisibilityService` + match options, territory sites + unlimited victory precedence, hero mode/nation heroes/skills/paid recall, **live hero RPG** (XP/levels 1–10, 8 relic pickups/effects/drop/AI, `FLAG_HERO_RPG` snapshot/events, HUD/Inspect), conditioned passive income/Field auras, garrison alarm (29th network action), 10-archetype config-driven maps × 5 sizes, guided 10-step tutorial, upgrade options, resign, gathered-resource stats, result panel.
- **Pure/isolated or partially wired:** `OrderQueue`/`OrderRules`/`FormationRules` (attack-move/Shift queue/rally/patrol/formation input wiring pending; command-layer work in progress in working tree is not claimed), `TacticsService`/`WorldSimService` presentation coverage, follow/retreat/hold, cancel/refund/repair, under-attack alerts, AI profile selector. Hero RPG follow-ups: multi-relic snapshot, 3D pickup markers, morale aura resolver, 2-client relic E2E. See `docs/integration/*.md` and `docs/KNOWN_LIMITATIONS.md`.
- `docs/integration/LEAD_CHECKLIST.md` is the rolling lead handoff list; `docs/PROJECT_SCORECARD.md` tracks category scores/gaps (rev 50: 88.0/100).

## Runtime data flow — networked skirmish (`NetworkSkirmishMatch`)

1. Main menu **Multiplayer** → `ServerBrowser` connects to a dedicated server address/port (ENet UDP, default 7000), lists rooms, creates a skirmish room or joins one → `SkirmishLobby`.
2. `SkirmishLobby` (`SkirmishRoomClient`/`DedicatedRoomClient`) shows the 8-slot roster (+ AI/open/closed seats) and host-controlled room settings. `RoomRegistry.apply_room_settings` validates atomically (host-only). Ready-up starts when every human is ready, no open seat remains within capacity and roster validation passes.
3. On start the server creates `SkirmishRoomSimulation` (skirmish mode) or `DuelRoomSimulation` (legacy duel mode) and maps transport peers to seats. The lobby hands off peer-preservingly to `scenes/match/network_skirmish_match.tscn` (lobby prebuilds the deterministic map in `NetworkMatchMapCache`; handoff context restored).
4. **Server tick:** `SkirmishRoomSimulation` builds the hidden authoritative `SkirmishWorld` from the room roster/options, ticks it, validates/executes seat commands through `SkirmishCommandCodec`/`SkirmishCommandExecutor` with request-ID dedupe/stale detection and 20/s per-seat rate limiting, broadcasts reliable event batches (`room_skirmish_events`, ≤5 events/packet) and sends fog/interest-filtered snapshots at ~20 Hz (`room_snapshot`, `unreliable_ordered` channel 1, compact chunked wire with delta/ack/keyframe/resync, frames ≤1064 B).
5. **Client mirror:** `SkirmishRoomClient` + `DedicatedRoomClient` validate snapshots/events; `NetworkSkirmishMatch` uses `NetworkMatchMirror` (interpolation buffer, entity/player caches), `NetworkHudWorld`/`NetworkHudEntity` wrappers, `NetworkHudPresenter` and `NetworkMatchPresenter` to drive the **same `SkirmishHud`** and 3D view. `NetworkMatchInput` maps RTS input/right-click/build ghost/wall line/hero mode to `NetworkMatchIntents` → `SkirmishCommandCodec` → `send_action`; `NetworkMatchHudGlue` routes shared-HUD signals into the same intents. `NetworkMatchFlow`/`NetworkMatchMenu` handle pause, reconnect overlay, AI-takeover notice, result/rematch and forfeit.
6. **Reconnect/AI takeover:** transport drop in-match pauses the simulation and starts a grace deadline (default 60 s, 5–300 s). Resume within grace rebinds the slot/peer with a fresh snapshot and unpauses; grace expiry converts the seat to server AI and transfers ownership; explicit leave forfeits. `RoomRegistry` closes a room with no connected humans. Chat is relayed by the server (`RoomChatRelay`, `ChatPolicy`, rate limits/history) into the shared HUD `ChatPanel`.
7. **Parity/test:** `tests/integration/test_shared_hud_parity.gd` checks local vs network HUD scene/script/layout/rects at 1600×900 and 1280×720; 2-client E2E (`tests/multiplayer/run_network_skirmish_match_test.sh`) drives server + lobby + scene with the shared HUD.

## Runtime data flow — legacy dedicated duel rooms (internal tooling)

- `DuelRoomSimulation` → `LocalDuelCommandEndpoint` → `HeroCommandService`/`CombatService` → `HeroEntity`/`HeroState`; `DuelMatchService` decides the mirror Knight vs Crimson Knight result; `DuelAiController` submits attack intents only after reconnect-grace takeover. `DedicatedDuelClient` renders room snapshots via legacy `MatchHud`, `PrototypeInputController`/`HeroSelectionController` and `DuelChatController`.
- `DedicatedServer` + `RoomRegistry` keep duel defaults (capacity 2) while supporting 2–8 seat skirmish rosters. RPCs live only on `/root/DedicatedServer/Bridge` (`DedicatedServerBridge`); sender identity always comes from `multiplayer.get_remote_sender_id()`.
- **Legacy helpers kept (input removed):** `DuelNetworkBridge` server-request ingress, `NetworkClientCommandEndpoint`, `NetworkLaunchConfig`, `DuelSnapshot`. `MainMenu` no longer writes `NetworkLaunchConfig` or accepts `--host`/`--join`.

## Dedicated server and settings

- **Dedicated server config** (`DedicatedServerConfig.from_user_args`, args after `--`): `--port=N` (1024–65535, default 7000), `--max-rooms=N` (1–64, default 16), `--max-players=K` / `--max-players-per-room=K` (2–8, default 8), `--server-name=NAME` (≤32 sanitized), `--ready-file=PATH` (atomically writes `ready port=<p> max_rooms=<n>` after bind), `--reconnect-timeout=N` (default 60 s, clamped 5–300 s), `--verbose`. Unknown server user args are ignored with defaults; main-menu `--dedicated-server` shortcut flags are validated with visible errors. Exported server boots `dedicated_server.tscn` directly via the `dedicated_server` custom feature tag.
- **Settings, match options, audio:** `GameSettings` (`scripts/infrastructure/game_settings.gd`) is a static `ConfigFile`-backed store (`[settings]` of `user://settings.cfg`; test hook `set_save_path_override`). **21 keys:** `window_mode`, `vsync_enabled`, `camera_pan_speed`, `camera_edge_pan`, `camera_zoom_speed`, `camera_rotate_speed`, `show_controls_in_match`, `start_hud_visible`, `auto_attack_enabled`, `fog_of_war_enabled`, `fog_start_explored`, `starting_age_id`, `master_volume`, `music_volume`, `sfx_volume`, `ui_scale`, `text_size`, `colorblind_mode`, `reduced_motion`, `hud_toast_seconds`, `tooltip_delay_seconds`. Match-rule keys (`auto_attack_enabled`, `fog_of_war_enabled`, `fog_start_explored`, `starting_age_id`) are snapshotted into `MatchSetupState` at Start; the Settings overlay shows them read-only/skipped and edits only display/camera/audio/interface/accessibility. Territory options are non-persisted defaults (`GameSettings.get_territory_match_options()`, score target 600, time limit 0 unlimited) merged locally by `SkirmishMatch`.
- `apply_to_engine()` applies window mode/VSync, root `content_scale_factor` (UI scale), tooltip delay and audio: `AudioSettingsApplier` ensures `Master`/`Music`/`SFX` buses, sets dB volumes, mutes zero-volume buses.
- **Key rebinding:** `KeyBindingService` manages all 40 InputMap actions, persists `user://keybinds.cfg` (`[keybinds]`, one event array per action), matches physical keycodes, supports conflict detection/swap/block/reset, applies at boot via `GameSettings.ensure_loaded()`. Controls tab UI is split into `KeyBindingControls` + `KeyBindingCapture`; Settings/Help/pause overlays fit 1600×900 and 1280×720 without scrolling.
- `HelpOverlay` (8 data-driven sections: Start, Controls, Economy, Ages, Counters, Heroes, Map, Victory; live InputMap labels; search; `F1` toggle in match, `Esc` closes) and `InspectOverlay` (right-click full-screen page for command-menu tiles, selection card and hero/building cards) are shared between local and network matches.

## Content resources and validation

- Definitions live under `data/` (**216 `.tres`**): 69 units (incl. transport ship), 46 buildings (40 base incl. 4 gates + 6 upgrade-only tier variants), 22 technologies (incl. 2 transport-capacity techs), 4 ages, 16 abilities, 8 relics, 7 worker specializations, 4 nations, 7 heroes, 5 AI profiles, 9 weather/seasons, 5 events, 3 capture sites, 1 authored map, 10 map archetype configs (`data/maps/archetypes/*.tres`). Content validator: 216 loaded, 216 files, 9 registries / 172 entries, 0 errors/warnings (17 info).
- `SkirmishContentRegistry` loads and indexes content by stable ID (e.g., `unit.spearman`, `building.barracks`, `tech.bronze_weapons`); clients/requests carry IDs, never resource paths. Definitions validate positive stats, non-negative costs, prereqs, IDs, role/description fields. `tools/content_validator.gd` (via `tools/run_content_validation.gd`) checks data integrity incl. building prerequisite graph, AI plan reachability, semantic folders and registries.
- Balance numbers belong in `.tres` files, not scripts. `tools/balance_simulator.gd`, `tools/balance_match_simulator.gd`, `tools/run_balance_loop.gd` and `docs/BALANCE_REPORT.md`/`docs/BALANCE_LOOP.md` cover balance checks (last complete loop predates recent combat/map/unlimited changes).

## Scenes (23)

| Scene | Purpose |
|---|---|
| `scenes/menus/main_menu.tscn` | Main scene: Skirmish vs AI, Multiplayer (server browser), Help, Settings, Quit; version stamp |
| `scenes/menus/nation_select.tscn` | Nation choice + map size/seed summary + Game Setup entry; Start Skirmish |
| `scenes/menus/game_setup.tscn` | Pre-match rules: map type entry, map size, seed, Fog of War, map starts explored, Auto-attack, Starting Age |
| `scenes/menus/map_select.tscn` | Map archetype picker with 3D bird's-eye previews (**10 types**) |
| `scenes/menus/skirmish_lobby.tscn` | 8-slot online skirmish room lobby (roster, host settings, chat, ready/start) |
| `scenes/multiplayer/server_browser.tscn` | Dedicated server browser/connection card, room list, create skirmish/duel room, join |
| `scenes/match/skirmish_match.tscn` | Local skirmish vs AI composition root (shared `SkirmishHud`) |
| `scenes/match/network_skirmish_match.tscn` | Networked 2–8 seat skirmish match (client mirror, shared `SkirmishHud`, fog/map prewarm handoff) |
| `scenes/match/dedicated_duel.tscn` | Legacy dedicated 1v1 duel room client |
| `scenes/server/dedicated_server.tscn` | Headless multi-room dedicated server (skirmish + legacy duel rooms) |
| `scenes/maps/test_valley.tscn` | Runtime-generated Test Valley map wrapper (authored fallback) |
| `scenes/entities/heroes/{knight,vanguard,crimson_knight}.tscn` | Legacy duel hero scenes |
| `scenes/ui/skirmish_hud.tscn` | Shared local + network skirmish HUD |
| `scenes/ui/match_hud.tscn` | Legacy duel room HUD |
| `scenes/ui/pause_menu.tscn` | Shared pause menu (resume/settings/controls/help/surrender/restart/main menu; network variant hides restart, maps surrender to forfeit) |
| `scenes/ui/settings_overlay.tscn` | Shared Settings overlay (Game + Controls tabs) |
| `scenes/ui/help_overlay.tscn` | Shared Help Codex overlay |
| `scenes/bootstrap/{content_gallery,building_review,sheep_review,chat_review}.tscn` | Presentation showrooms / review scenes (CLI `--gallery` etc.) |

## Collision layers

Defined in `scripts/core/collision_layers.gd`; keep in sync with named layers in `project.godot`. Gameplay/presentation code must use these constants instead of raw integers.

| Constant | Bit | Value | Used by |
|---|---|---|---|
| `CollisionLayers.WORLD` | 1 | `1 << 0` | Terrain, rocks, trees and static props; navigation source geometry |
| `CollisionLayers.HEROES` | 2 | `1 << 1` | Hero bodies (collide with `WORLD`, not each other) |
| `CollisionLayers.NAVIGATION_SOURCE_MASK` | — | `WORLD` | Masks parsed when baking navigation meshes |

Skirmish unit/building collision and build-placement checks use gameplay-level tile-grid/OBB/route-planner rules in domain/application code rather than dedicated physics layers outside `WORLD`.

## Test and tool layout

- `tests/run_tests.gd` discovers `tests/unit/test_*.gd` (**207**) and `tests/integration/test_*.gd` (**126**) — **333 suites** at HEAD `5aa0160` — runs every `test_*` method at a 1600×900 headless root and exits non-zero on failure. `tests/run_suites.gd` runs comma-separated `SUITES=` (or `TEST_SUITES`) paths and supports `TEST_FILTER=` exact/suffix single-method reruns (`tests/framework/test_selection.gd`, `test_test_runner_filter.gd`). `tests/unit/test_code_hygiene.gd` enforces typed public functions, no debug `print(`/TODO/FIXME/HACK markers and the 1000-line budget for new scripts; run it last after code edits.
- `tests/multiplayer/` holds real multi-process ENet runners/scripts (5 shell runners + 6 `*_runner.gd`): `run_dedicated_server_test.sh` (dedicated_client_runner.gd), `run_dedicated_reconnect_test.sh` (dedicated_reconnect_runner.gd), `run_chat_network_test.sh` (chat_runner.gd), `run_skirmish_room_test.sh` (skirmish_room_runner.gd), `run_network_skirmish_match_test.sh` (network_skirmish_match_runner.gd). `run_tests.gd` does not discover `tests/multiplayer/`.
- `tools/` holds `content_validator.gd` + `run_content_validation.gd`, `balance_simulator.gd`, `balance_match_simulator.gd`, `run_balance_loop.gd`, `run_perf_benchmarks.gd` + `bench_lib.gd` + `check_perf_regression.gd`, `verify_audio_integrity.gd`, `capture_screenshots.gd`, `start_dedicated_server.sh`, `export_common.sh`, `export_linux.sh`, `export_windows.sh`, `export_dedicated_server.sh`, `export_all.sh`, `release_manifest.sh`, `release_smoke.sh`, `run_fast_checks.sh`, `validators/`.
- **CI/workflows:** `.github/workflows/ci.yml` runs the fast gate (`tools/run_fast_checks.sh`: import → validator → 12 explicit fast unit suites (102 tests observed) → shared-HUD parity integration → hygiene last) on push/PR/dispatch plus a manual `release-smoke` job (Linux client/server export or PCK fallback exit 3). `.github/workflows/release.yml` (dispatch or `v*` tag) exports Linux + Windows + server artifacts on pinned Godot 4.8, generates/verifies `build/release/SHA256SUMS` + `BUILD_INFO.txt`, uploads `bannerfall-release`, runs packaged Linux/server smoke with `SMOKE_REBUILD=0`, and has an advisory `windows-latest` runtime smoke job (`continue-on-error`, untested locally). Hosted GitHub runs are not verified in repo records yet; full-suite green at HEAD is not claimed.
- `docs/TESTING.md` lists exact commands, the targeted `SUITES=` helper, coverage areas, current caveats and the manual checklist.

## Authority boundaries

- **Local skirmish:** `SkirmishWorld` is the sole authority for entities, ownership, economy, construction, production, research, ages, combat, visibility, hero skills/recall, territory/score, elapsed time and victory, even though it runs in the same process as presentation. UI/AI submit requests; `SkirmishWorld` validates and mutates. Pure modules never trust caller-supplied outcomes.
- **Networked skirmish:** `SkirmishRoomSimulation` on `DedicatedServer` is the only authority for the hidden `SkirmishWorld`, command validation/execution, resource/economy state, fog-filtered snapshots, reconnect/pause/AI takeover, forfeit and result. Clients send intent-only commands with monotonic request IDs; sender identity comes from `multiplayer.get_remote_sender_id()`; the server never trusts payload player_id/slot/owner, unknown keys, out-of-range ids or non-finite values.
- **Legacy duel rooms:** server-side `DuelRoomSimulation` is the only authority for transforms, attack acceptance, cooldowns, damage, death, pause/resume and result; client RPCs are intent-only (move/stop/attack-slot); snapshots are validated (schema, bounds, finiteness, max health, monotonic seq) and health mirroring is downward-only.
- **Not hardened yet (LAN-appropriate prototype):** no accounts/authentication/encryption/matchmaking/NAT traversal; reconnect tokens are in-memory unencrypted bearer secrets; no admin/kick/metrics/observability/graceful-drain tests/log rotation; no protocol fuzz/soak corpus; no adaptive interest radius; no lag/packet-loss simulation tooling; duel RPCs have no request IDs (skirmish commands do, 29 actions); snapshot parity gaps (hero skill cooldown/mana, full queue/rally/field state, mid-join research, multi-relic); 8-seat human soak not run; performance open failures per `docs/PERFORMANCE_BASELINE.md` (`match_scene_2p` 8.14 s spike; 8p net frame build 54–56 ms > 50 ms). Legacy duel rooms retained for tests/compatibility.

## Extension constraints

- Put new gameplay rules in domain/application code first; keep scenes/UI as adapters. UI must not compute outcomes or mutate domain state directly.
- Add narrow services (e.g., territory/history/cancel-refund/hero-RPG wiring) rather than expanding `SkirmishWorld`/`SkirmishHud` further; move logic out of the grandfathered facades when touching related systems.
- Do not add RPCs to arbitrary gameplay nodes; keep RPCs on the bridge/server node per mode and document the authority contract and message schemas in `NETWORKING.md` first, with sender-derived identity and rate/payload validation.
- Use signals/registries instead of per-frame scene-tree searches as entity counts grow; stagger expensive AI/path decisions; avoid per-frame allocation in HUD refresh.
- Avoid `await` in authoritative simulation paths unless asynchronous behavior is intentional and race-safe.
- Keep critical rules runnable without a renderer so headless tests stay deterministic; use typed GDScript for public APIs, exports, collections and signals.
- Update the owning docs/ADRs in the same change (`AGENTS.md` §17); record significant architecture choices under `docs/adr/` (existing ADRs 0001–0006).
