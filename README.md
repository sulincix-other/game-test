# Bannerfall

Competitive multiplayer **hybrid RTS + hero action** prototype built with Godot 4.8 and typed GDScript. The visual direction is low-poly medieval fantasy with procedural/primitive placeholder assets.

> **Status (truth reset 2026-12-27):** active prototype. The complete local **Skirmish vs AI** loop is playable (nation select, ages, 68 units, 34 buildings, resources, construction, production, combat, stances, optional fog of war/auto-attack, win by destroying the enemy Campfire). Bannerfall's main menu offers **Skirmish vs AI** for local matches plus a **Multiplayer** button that opens the online server browser and lobby (dedicated skirmish rooms, 2–8 seats). The old local Duel vs AI, LAN listen-server duel and Online Rooms card were removed on 2026-12-27 (see [`docs/integration/duel_removal.md`](docs/integration/duel_removal.md) and [`docs/integration/skirmish_only_mode.md`](docs/integration/skirmish_only_mode.md)); the headless dedicated 1v1 duel server, server browser and lobby scenes remain in the repository as internal server/developer tooling only (not reachable from the main menu). **Skirmish multiplayer** (2–8 seats, teams, lobby, seeded maps, fog-filtered delta snapshots, networked match scene `scenes/match/network_skirmish_match.tscn`) is implemented via the dedicated-server/lobby tooling ([`docs/integration/network_match.md`](docs/integration/network_match.md), [`docs/integration/skirmish_rooms.md`](docs/integration/skirmish_rooms.md)); it is not linked from the main menu because Skirmish vs AI is the only player-facing mode. See [Current scope](#current-scope).

## Overview

Bannerfall combines direct hero control with hybrid RTS group orders, player-built forward settlements, a resource economy, territory control (planned), and counter-based combat. The design baseline lives in [`AGENTS.md`](AGENTS.md) §1 and [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md).

What works today:

- **Main menu** (`scenes/menus/main_menu.tscn`): Skirmish vs AI (→ nation select) and Multiplayer (→ online server browser/lobby) buttons in the single mode card, Help Codex, Settings overlay, content gallery via CLI, Quit. The old Online Rooms card and local/LAN duel entries stay removed (`docs/integration/main_menu_multiplayer.md`, `docs/integration/skirmish_only_mode.md`, `docs/integration/duel_removal.md`).
- **Skirmish vs AI** (`scenes/match/skirmish_match.tscn`): the full RTS loop on procedurally generated Test Valley — pick one of 4 nations, gather wood/stone/gold/food (+ iron/mana), build from 34 buildings across 4 ages, research 20 technologies, train 68 unit types, use 8 abilities/7 worker specializations/8 relics, fight with stances and counters, destroy the enemy Campfire to win. Pause menu and live Settings overlay included.
- **Dedicated server tooling** (`scenes/server/dedicated_server.tscn`, `scenes/multiplayer/server_browser.tscn`, `scenes/match/dedicated_duel.tscn`, `scripts/networking/dedicated/`): headless multi-room 1v1 duel rooms with lobby, ready-up, rematch, reconnect/AI takeover and server browser, kept as internal server/developer tooling for CLI, exports and tests (`docs/DEDICATED_SERVER.md`). The main-menu **Multiplayer** button opens the server browser/lobby for these rooms; Skirmish rooms (up to 8 seats) run on the same headless server and hand off to the networked skirmish match scene (`docs/integration/network_match.md`).
- **Settings** (`scenes/ui/settings_overlay.tscn`): Game tab (display, camera, audio, interface, match rules) and Controls tab, persisted to `user://settings.cfg` via `GameSettings` (14 keys incl. master/music/SFX volume applied live to audio buses).
- **Content gallery** (`scenes/bootstrap/content_gallery.tscn`, CLI `--gallery`) and building review scene (`scenes/bootstrap/building_review.tscn`): procedural placeholder models.

## Requirements

- **Godot 4.8 stable** (standard GDScript build). Verified with `Godot 4.8.stable.official.6b1d9928d` at `/home/a/test/Godot_v4.8-stable_linux.x86_64` on Linux.
- Renderer: **GL Compatibility** (OpenGL).
- No addons, plugins or external asset packages: all geometry, materials and audio cues are procedural/in-project; the only files under `assets/` are in-project SVG cursor icons (`assets/ui/cursors/`).
- Release exports additionally need the official **Godot 4.8-stable export templates** installed under `~/.local/share/godot/export_templates/4.8.stable/` (templates for other versions, e.g. 4.1.3, do not work). See [docs/RELEASE.md](docs/RELEASE.md).
- Desktop target: tested on Linux; Windows and macOS are not yet verified at runtime.

## Quick start

Clean checkout (from a fresh clone, using the Godot binary path or `GODOT_BIN`):

```bash
cd /home/a/test/game
GODOT="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"

# 1. Refresh import cache / global class cache (first run on a clean checkout)
timeout 120 "$GODOT" --headless --path . --import

# 2. Run the project (main menu)
"$GODOT" --path .

# 3. Skirmish vs AI directly (optional nation override)
"$GODOT" --path . -- --skirmish --nation=aurelith --enemy-nation=ironvale

# 4. Headless dedicated duel/skirmish-room server (developer tooling; not a main-menu mode)
tools/start_dedicated_server.sh 7000 16

# 5. Content gallery
"$GODOT" --path . -- --gallery

# 6. Export release builds and run the packaged smoke test (needs 4.8 templates)
tools/export_all.sh          # -> build/Bannerfall.x86_64, build/Bannerfall.exe, build/BannerfallServer.x86_64
tools/release_smoke.sh       # boots exported client (menu + skirmish) and dedicated server headless
```

- Main scene: `res://scenes/menus/main_menu.tscn`; base viewport 1600×900 (`canvas_items` stretch, `expand` aspect); physics 30 ticks/s. The top-bar label shows the version stamp from `BuildInfo` (`PROTOTYPE  ·  v0.1.0`, commit from `BANNERFALL_BUILD_COMMIT` or git when present).
- Open the project in the Godot 4.8 editor and press **F5** instead if preferred.
- Dedicated server tooling details: [docs/DEDICATED_SERVER.md](docs/DEDICATED_SERVER.md); networking authority/validation and legacy protocol notes: [docs/NETWORKING.md](docs/NETWORKING.md). Removed client launch flags `--host`/`--join` are rejected as unknown options; `--port` is valid only with `--dedicated-server`.
- Exported dedicated server: `./build/BannerfallServer.x86_64 --headless -- --port=7000 --max-rooms=16 [--ready-file=/tmp/ready] [--verbose]` (boots `dedicated_server.tscn` directly via the `dedicated_server` feature tag).

## Export & release

| Command | Result |
|---|---|
| `tools/export_linux.sh` | `build/Bannerfall.x86_64` (embedded PCK) |
| `tools/export_windows.sh` | `build/Bannerfall.exe` (embedded PCK, x86_64) |
| `tools/export_dedicated_server.sh` | `build/BannerfallServer.x86_64` (headless dedicated server) |
| `tools/export_all.sh [linux] [windows] [server]` | All or selected artifacts, with sizes |
| `tools/release_smoke.sh` | Re-exports Linux client + server, boots exported client menu/skirmish and exported server headless; falls back to `--export-pack` PCK + project server smoke (exit 3) when 4.8 templates are missing |

- `export_presets.cfg` defines `Linux Client`, `Windows Client` and `Linux Dedicated Server`; `tests/`, `docs/`, `tools/`, `source_archives/`, `*.md`, `AGENTS.md` and `export_presets.cfg` are excluded from packages.
- Override `GODOT_BIN` or `PROJECT_DIR` when needed. Outputs go to git-ignored `build/` with logs in `build/logs/`.
- Full template install steps, exit codes, cross-platform notes and limitations: [docs/RELEASE.md](docs/RELEASE.md); verification notes: [docs/integration/release_export.md](docs/integration/release_export.md).

## Controls

All bindings are InputMap actions in `project.godot` (26 actions); scripts never hard-code physical keys.

| Action | Input | InputMap action | Status |
|---|---|---|---|
| Pan / drag / zoom / rotate camera | WASD/arrows/edge, middle-drag, wheel, Q/E | `camera_pan_*`, `camera_drag`, `camera_zoom_*`, `camera_rotate_*` | Implemented |
| Select / box select / Shift add | Left click, drag, Shift | `select`, `add_to_selection` | Implemented in skirmish |
| Move / attack / gather / build / rally interactions | Right click | `command` | Implemented in skirmish (HUD tile right-click opens the inspect overlay) |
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
- **Dedicated duel room tooling (internal):** headless multi-room 1v1 duels with Knight vs Crimson Knight, lobby/ready/rematch, reconnect/AI takeover, server browser and room codes (`DuelRoomSimulation`, `DedicatedDuelClient`, `ServerBrowser`; `docs/DEDICATED_SERVER.md`). These scenes are server/developer tooling reached through `--dedicated-server`, the dedicated-server export build or tests, not a player-facing main-menu mode. The shared `HeroEntity`/`CombatService`/`DuelMatchService`/`DuelAiController` services remain in use by the dedicated rooms and tests; the local Duel vs Computer, LAN listen-server duel entries and the main-menu Online Rooms card were removed 2026-12-27 (`docs/integration/duel_removal.md`, `docs/integration/skirmish_only_mode.md`).
- **Skirmish multiplayer (internal tooling):** 2–8 seats, 8-slot lobby, fog/interest-filtered compact chunked delta/keyframe snapshots (≤1064 B frames), 28-command allowlist, `scenes/match/network_skirmish_match.tscn` with interpolated fog-safe presentation, command intents, lightweight HUD/chat/result and reconnect (`docs/integration/network_match.md`).
- **Menus/settings/UI:** Skirmish-only main menu, nation select, Help Codex, server browser, pause menu, shared Settings overlay (Game + Controls tabs; 21 persisted `GameSettings` keys including audio volumes/accessibility), HUDs for skirmish/network match, right-click full-screen inspect overlay, health bars/territory/result panels.
- **Presentation:** procedural Test Valley terrain/water/props/biomes, procedural low-poly character/structure models, weapon/tool rigs, animation, VFX, synthesized audio cues, RTS camera, selection, minimap.
- **Release/export:** `export_presets.cfg` (Linux + Windows x86_64 clients, Linux headless dedicated server), `tools/export_*.sh`, `tools/release_smoke.sh`, `BuildInfo` version/build stamp (`scripts/infrastructure/build_info.gd`), `docs/RELEASE.md`, `tests/unit/test_release_config.gd`.

In progress / not implemented yet (see [`docs/RTS_GAP_CHECKLIST.md`](docs/RTS_GAP_CHECKLIST.md)):

- **Command layer wiring:** attack-move, Shift order queue, rally points (pure domain modules `OrderQueue`/`OrderRules` exist and are tested; world/input/HUD wiring pending, P0-03); control groups/idle-worker cycle/attack alerts (P1-07).
- **Building prerequisite enforcement** in `request_place_building`/AI build plan (data + validator exist; P0-01 in progress) and **match-start settings pass-through** into skirmish world (P0-02 in progress).
- **Territory capture, score/timer victory, match phases/rematch stats** (P0-04/P1-08), hero in skirmish, full hero ability/respawn loop, reconnect/resume, interest management, latency/packet-loss tooling.
- Several pure modules/services (e.g. `world_sim_service`, `tactics_service`, `conversion_service`, `stance_controller`, hero RPG service) are delivered/tested in isolation and only partially wired; wiring status is tracked in `docs/integration/*.md` and the checklist.

## Project layout

```text
res://
├── project.godot              # Engine config, 26 InputMap actions, 1600x900, GL Compatibility, 30 Hz physics
├── export_presets.cfg         # Release presets: Linux Client, Windows Client, Linux Dedicated Server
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
├── tests/                     # Headless test scripts (unit + integration), multiplayer runners and test shell scripts
├── tools/                     # Content validator, balance simulator, dedicated server launcher, export_*.sh, release_smoke.sh
├── build/                     # Git-ignored export artifacts and smoke/export logs (created by tools/export_*.sh)
├── docs/                      # Design, technical, networking, testing, release, credits, contracts, ADRs, integration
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

# Release config checks (presets, scripts, BuildInfo, docs) and packaged smoke
SUITES="res://tests/unit/test_release_config.gd,res://tests/unit/test_main_menu.gd" \
  timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd
tools/release_smoke.sh

# Real multi-process ENet tests (dedicated server, reconnect, chat relay)
bash /home/a/test/game/tests/multiplayer/run_dedicated_server_test.sh
bash /home/a/test/game/tests/multiplayer/run_dedicated_reconnect_test.sh
bash /home/a/test/game/tests/multiplayer/run_chat_network_test.sh
```

Run `test_code_hygiene.gd` last after code edits. See [docs/TESTING.md](docs/TESTING.md) for the targeted `SUITES=` runner, coverage areas, exact current status caveats, and manual checklist.

## Known limitations

- **Templates/export:** release builds require the official Godot **4.8-stable** export templates in `~/.local/share/godot/export_templates/4.8.stable/`; older installed templates (4.1.3) are ignored. Export scripts exit 3 with install instructions when they are missing, and `tools/release_smoke.sh` then runs only a PCK + project-level fallback smoke (exit 3).
- **Platforms:** the Linux x86_64 client/server are exported and smoke-tested headless on this host. `build/Bannerfall.exe` is produced with the official Windows template but is not executed on Linux. No macOS preset, installer, code signing or auto-updater exists.
- **Windows metadata:** `application/modify_resources=false` (deterministic export without `rcedit`), so the `.exe` icon/version resources are not embedded; see [docs/RELEASE.md](docs/RELEASE.md) to enable them.
- **Build stamp:** exported binaries report commit `dev` unless `BANNERFALL_BUILD_COMMIT` is set at runtime (no `.git` directory ships with builds).
- **Headless exit warning:** headless menu runs log `WARNING: 2 ObjectDB instances were leaked at exit`; pre-existing and not a smoke failure.
- **Dedicated server export log errors:** the exported server currently logs GDScript `free()` parse errors from `scripts/networking/dedicated/duel_room_simulation.gd` and `scripts/networking/skirmish/skirmish_room_simulation.gd` during precompiled script loading even though it binds successfully; `tools/release_smoke.sh` reports them until those calls become `queue_free()` (see [docs/integration/release_export.md](docs/integration/release_export.md)).
- **Gameplay scope:** local Skirmish vs AI and online Multiplayer skirmish rooms (2–8 seats) are both reachable from the main menu; headless dedicated 1v1 duel rooms remain internal server tooling. See [Current scope](#current-scope).

## Documentation

- [`AGENTS.md`](AGENTS.md) — project-wide source of truth (engineering rules, design baseline, milestones)
- [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md) — current rules/content vs. planned design baseline
- [`docs/TECHNICAL_DESIGN.md`](docs/TECHNICAL_DESIGN.md) — layers, modules, skirmish/dedicated duel data flow, scenes, data, collision layers
- [`docs/NETWORKING.md`](docs/NETWORKING.md) — dedicated rooms, authority/validation, limitations, and legacy listen-server protocol notes (client entry removed)
- [`docs/DEDICATED_SERVER.md`](docs/DEDICATED_SERVER.md) — headless dedicated server + server browser
- [`docs/RELEASE.md`](docs/RELEASE.md) — export presets, matching template install, export commands, packaged smoke test, cross-platform notes, release limitations
- [`docs/TESTING.md`](docs/TESTING.md) — commands, coverage, known status, manual checklist
- [`docs/ASSET_CREDITS.md`](docs/ASSET_CREDITS.md) — asset status and license register
- [`docs/CODEBASE_MAP.md`](docs/CODEBASE_MAP.md) — generated scene/script/data map
- [`docs/RTS_GAP_AUDIT.md`](docs/RTS_GAP_AUDIT.md) / [`docs/RTS_GAP_CHECKLIST.md`](docs/RTS_GAP_CHECKLIST.md) — completeness audit and prioritized plan
- [`docs/adr/`](docs/adr/) — architecture decision records (0001–0006)
- [`docs/integration/`](docs/integration/) — per-agent wiring notes and `LEAD_CHECKLIST.md`
