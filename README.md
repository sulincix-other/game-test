# Bannerfall

Competitive multiplayer **hybrid RTS + hero action** prototype built with Godot 4.8 and typed GDScript. The visual direction is low-poly medieval fantasy with procedural/primitive placeholder assets.

> **Status (truth reset 2026-12-27):** active prototype. The complete local **Skirmish vs AI** loop is playable (nation select, ages, 68 units, 34 buildings, resources, construction, production, combat, stances, optional fog of war/auto-attack, win by destroying the enemy Campfire). A 1v1 **Duel** remains playable only through headless dedicated-server **Online Rooms** (dedicated 1v1 rooms); the local Duel vs AI and LAN listen-server duel modes were removed on 2026-12-27 (see [`docs/integration/duel_removal.md`](docs/integration/duel_removal.md)). **Skirmish multiplayer** (2–4 players, teams, lobby, seeded maps) is in progress under [`docs/MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md`](docs/MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md); no RTS network play exists yet. Territory/timer victory, skirmish heroes, and full command-queue/rally wiring are not implemented. See [Current scope](#current-scope).

## Overview

Bannerfall combines direct hero control with hybrid RTS group orders, player-built forward settlements, a resource economy, territory control (planned), and counter-based combat. The design baseline lives in [`AGENTS.md`](AGENTS.md) §1 and [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md).

What works today:

- **Main menu** (`scenes/menus/main_menu.tscn`): Skirmish vs AI (→ nation select), Online Rooms — Dedicated Server browser, Settings overlay, content gallery via CLI, Quit. Local/LAN duel entries were removed; CLI and layout details are in `docs/integration/duel_removal.md`.
- **Skirmish vs AI** (`scenes/match/skirmish_match.tscn`): the full RTS loop on procedurally generated Test Valley — pick one of 4 nations, gather wood/stone/gold/food (+ iron/mana), build from 34 buildings across 4 ages, research 20 technologies, train 68 unit types, use 8 abilities/7 worker specializations/8 relics, fight with stances and counters, destroy the enemy Campfire to win. Pause menu and live Settings overlay included.
- **Dedicated server / Online Rooms** (`scenes/server/dedicated_server.tscn`, `scenes/multiplayer/server_browser.tscn`, `scenes/match/dedicated_duel.tscn`, `scripts/networking/dedicated/`): headless multi-room 1v1 duel rooms with lobby, ready-up, rematch, reconnect/AI takeover and server browser (`docs/DEDICATED_SERVER.md`). Skirmish rooms are not available yet.
- **Settings** (`scenes/ui/settings_overlay.tscn`): Game tab (display, camera, audio, interface, match rules) and Controls tab, persisted to `user://settings.cfg` via `GameSettings` (14 keys incl. master/music/SFX volume applied live to audio buses).
- **Content gallery** (`scenes/bootstrap/content_gallery.tscn`, CLI `--gallery`) and building review scene (`scenes/bootstrap/building_review.tscn`): procedural placeholder models.

## Requirements

- **Godot 4.8 stable** (standard GDScript build). Verified with `Godot 4.8.stable.official.6b1d9928d` at `/home/a/test/Godot_v4.8-stable_linux.x86_64` on Linux.
- Renderer: **GL Compatibility** (OpenGL).
- No addons, plugins, external asset packages, or `assets/` directory: all geometry, materials and audio cues are procedural/in-project.
- Desktop target: tested on Linux; Windows and macOS are not yet verified.

## Quick start

```bash
# Run the project (main menu)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game

# Skirmish vs AI directly (optional nation override)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game -- --skirmish --nation=aurelith --enemy-nation=ironvale

# Headless dedicated duel server (multi-room + server browser)
tools/start_dedicated_server.sh 7000 16

# Content gallery
/home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game -- --gallery
```

- Main scene: `res://scenes/menus/main_menu.tscn`; base viewport 1600×900 (`canvas_items` stretch, `expand` aspect); physics 30 ticks/s.
- Open the project in the Godot 4.8 editor and press **F5** instead if preferred.
- Online rooms (dedicated server) details: [docs/DEDICATED_SERVER.md](docs/DEDICATED_SERVER.md); networking authority/validation and legacy protocol notes: [docs/NETWORKING.md](docs/NETWORKING.md). Removed client launch flags `--host`/`--join` are rejected as unknown options; `--port` is valid only with `--dedicated-server`.

## Controls

All bindings are InputMap actions in `project.godot` (26 actions); scripts never hard-code physical keys.

| Action | Input | InputMap action | Status |
|---|---|---|---|
| Pan / drag / zoom / rotate camera | WASD/arrows/edge, middle-drag, wheel, Q/E | `camera_pan_*`, `camera_drag`, `camera_zoom_*`, `camera_rotate_*` | Implemented |
| Select / box select / Shift add | Left click, drag, Shift | `select`, `add_to_selection` | Implemented in skirmish (online duel rooms: click-select own hero) |
| Move / attack / gather / build / rally interactions | Right click | `command` | Implemented in skirmish; move/attack in online duel rooms |
| Stop | X | `stop` | Implemented |
| Attack-move | R | `attack_move` | Mapped; world/input wiring pending (P0-03) |
| Queue order (Shift) | Shift | `queue_order` | Mapped; queue model exists, wiring pending (P0-03) |
| Control groups 1–5 | 1–5 | `group_1`–`group_5` | Mapped only (P1-07) |
| Build menu / cancel | B / Esc | `toggle_build_menu`, `cancel_action` | Implemented in skirmish (command menu/placement cancel) |
| Focus selection / cycle stance / toggle HUD | Space or `F` / `V` / `H` | `focus_selection`, `cycle_stance`, `toggle_hud` | Implemented in skirmish |
| Restart / return | Enter on overlay | `restart_match` | Implemented |

UI clicks are excluded from world commands: world input is handled in `_unhandled_input`; HUD cards/buttons and open overlays consume pointer events.

## Current scope

Implemented:

- **Skirmish vs AI (local, authoritative `SkirmishWorld`):** nation select (4 nations), 4 ages, 20 technologies, 68 units, 34 buildings with roles/prerequisite data, 7 worker specializations, 8 abilities, 8 relics, 5 AI profiles, seasons/weather + 5 map events, wood/stone/gold/food(/iron/mana) economy, gathering/farming/hunting/fishing, construction, production, research, upgrades, conversion, naval/water units, stances + auto-retaliation, optional vision/fog of war and auto-attack match options, pause menu, Settings overlay. Victory = destroy the enemy Campfire.
- **Online duel rooms (dedicated server):** headless multi-room 1v1 duels with Knight vs Crimson Knight, lobby/ready/rematch, reconnect/AI takeover, server browser and room codes (`DuelRoomSimulation`, `DedicatedDuelClient`, `ServerBrowser`; `docs/DEDICATED_SERVER.md`). The shared `HeroEntity`/`CombatService`/`DuelMatchService`/`DuelAiController` services remain in use by the dedicated rooms and tests; the local Duel vs Computer and LAN listen-server duel entries were removed 2026-12-27 (`docs/integration/duel_removal.md`).
- **Menus/settings/UI:** main menu, nation select, server browser, pause menu, shared Settings overlay (Game + Controls tabs; 14 persisted `GameSettings` keys including audio volumes), HUDs for duel and skirmish.
- **Presentation:** procedural Test Valley terrain/water/props/biomes, procedural low-poly character/structure models, weapon/tool rigs, animation, VFX, synthesized audio cues, RTS camera, selection, minimap.

In progress / not implemented yet (see [`docs/RTS_GAP_CHECKLIST.md`](docs/RTS_GAP_CHECKLIST.md)):

- **Skirmish multiplayer** (2–4 players, teams, lobby, seeded maps) — contract phases with Agents M/W/U/N; no RTS network play yet.
- **Command layer wiring:** attack-move, Shift order queue, rally points (pure domain modules `OrderQueue`/`OrderRules` exist and are tested; world/input/HUD wiring pending, P0-03); control groups/idle-worker cycle/attack alerts (P1-07).
- **Building prerequisite enforcement** in `request_place_building`/AI build plan (data + validator exist; P0-01 in progress) and **match-start settings pass-through** into skirmish world (P0-02 in progress).
- **Territory capture, score/timer victory, match phases/rematch stats** (P0-04/P1-08), hero in skirmish, full hero ability/respawn loop, reconnect/resume, dedicated-server export preset, interest management, latency/packet-loss tooling.
- Several pure modules/services (e.g. `world_sim_service`, `tactics_service`, `conversion_service`, `stance_controller`, hero RPG service) are delivered/tested in isolation and only partially wired; wiring status is tracked in `docs/integration/*.md` and the checklist.

## Project layout

```text
res://
├── project.godot              # Engine config, 26 InputMap actions, 1600x900, GL Compatibility, 30 Hz physics
├── data/                      # 180 Resource files: 68 units, 34 buildings, 20 technologies, 4 ages,
│                              #   8 abilities, 8 relics, 7 worker specs, 4 nations, 5 AI profiles,
│                              #   9 weather/seasons, 5 events, 7 heroes, 1 map
├── scenes/                    # 18 scenes: menus, skirmish/dedicated match, HUDs, overlays, showrooms
├── scripts/
│   ├── ai/                    # Skirmish AI (planner/threat/counter-production), duel AI
│   ├── application/services/  # SkirmishWorld + worker/production/tech/age/combat/visibility/... services
│   ├── core/                  # CollisionLayers
│   ├── domain/                # Pure rules: combat, commands (OrderQueue/OrderRules), content defs,
│   │                          #   economy, entities, heroes, maps, nations, technology, vision, world
│   ├── entities/              # Scene-bound hero/skirmish entities, TestValleyMap
│   ├── infrastructure/        # GameSettings, AudioSettingsApplier, MatchSetupState
│   ├── networking/            # Duel bridge/snapshot/rate limiter + dedicated/ server & room modules
│   └── presentation/          # Camera, selection, input, HUDs, minimap, menus, settings, content, VFX,
│                              #   animation, environment, audio, fog, UI providers
├── tests/                     # 174 headless test scripts (131 unit, 43 integration, still growing) + 4 multiplayer runners + 3 shell scripts
├── tools/                     # Content validator, balance simulator, dedicated server launcher
├── docs/                      # Design, technical, networking, testing, credits, contracts, ADRs, integration
└── AGENTS.md                  # Project-wide engineering rules and design baseline
```

Dependency direction is **Presentation → Application → Domain**. `docs/CODEBASE_MAP.md` is the auto-generated full map of scenes, scripts and data resources.

## Validation commands

```bash
# Import / parse check (headless, refreshes class cache — run after adding/renaming files)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# Full headless unit + integration suite (exits non-zero on failure)
timeout 600 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd

# Content validator
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd

# Real multi-process ENet tests (dedicated server, reconnect, chat relay)
bash /home/a/test/game/tests/multiplayer/run_dedicated_server_test.sh
bash /home/a/test/game/tests/multiplayer/run_dedicated_reconnect_test.sh
bash /home/a/test/game/tests/multiplayer/run_chat_network_test.sh
```

Run `test_code_hygiene.gd` last after code edits. See [docs/TESTING.md](docs/TESTING.md) for the targeted `SUITES=` runner, coverage areas, exact current status caveats, and manual checklist.

## Documentation

- [`AGENTS.md`](AGENTS.md) — project-wide source of truth (engineering rules, design baseline, milestones)
- [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md) — current rules/content vs. planned design baseline
- [`docs/TECHNICAL_DESIGN.md`](docs/TECHNICAL_DESIGN.md) — layers, modules, skirmish/dedicated duel data flow, scenes, data, collision layers
- [`docs/NETWORKING.md`](docs/NETWORKING.md) — dedicated rooms, authority/validation, limitations, and legacy listen-server protocol notes (client entry removed)
- [`docs/DEDICATED_SERVER.md`](docs/DEDICATED_SERVER.md) — headless dedicated server + server browser
- [`docs/TESTING.md`](docs/TESTING.md) — commands, coverage, known status, manual checklist
- [`docs/ASSET_CREDITS.md`](docs/ASSET_CREDITS.md) — asset status and license register
- [`docs/CODEBASE_MAP.md`](docs/CODEBASE_MAP.md) — generated scene/script/data map
- [`docs/RTS_GAP_AUDIT.md`](docs/RTS_GAP_AUDIT.md) / [`docs/RTS_GAP_CHECKLIST.md`](docs/RTS_GAP_CHECKLIST.md) — completeness audit and prioritized plan
- [`docs/adr/`](docs/adr/) — architecture decision records (0001–0006)
- [`docs/integration/`](docs/integration/) — per-agent wiring notes and `LEAD_CHECKLIST.md`
