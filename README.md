# Bannerfall

Competitive multiplayer **hybrid RTS + hero action** prototype built with Godot 4.8 and typed GDScript. The visual direction is low-poly medieval fantasy with procedural/primitive placeholder assets.

> **Status (truth reset 2026-12-28, baseline commit `26a8a8f` / HEAD `f7dad3a`):** active prototype, version **0.1.0** (`prototype`). Local **Skirmish vs AI** is playable end-to-end and the main menu's **Multiplayer** button opens the online server browser → 8-slot lobby → dedicated-server **networked skirmish match** (2–8 seats) that uses the same shared `SkirmishHud` as single-player. Matches are **unlimited** (no time limit or countdown): a team wins by destroying the enemy Town Center, by being first to strictly reach the territory score target, or by sudden death after a tie at the target. The local Duel vs AI, LAN listen-server duel and old Online Rooms card were removed on 2026-12-27; legacy 1v1 dedicated duel rooms remain in the server/browser as internal tooling and tests. Known gaps: hero XP/levels and live relic pickup/equip are **not** in the game yet (8 relics are data/domain only), and attack-move (`R`), Shift order queue and patrol are not wired. Evaluation baseline: 28-category rubric at **79.6 / 100** in [`docs/PROJECT_SCORECARD.md`](docs/PROJECT_SCORECARD.md); prioritized queue in [`docs/NEXT_TODO.md`](docs/NEXT_TODO.md). See [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md).

## Overview

Bannerfall combines direct hero control with hybrid RTS group orders, player-built forward settlements, a resource economy, territory control and counter-based combat. The design baseline lives in [`AGENTS.md`](AGENTS.md) §1 and [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md).

What works today (counts verified against `data/` at baseline `f7dad3a`):

- **Main menu** (`scenes/menus/main_menu.tscn`): **Skirmish vs AI** (→ Nation Select / Game Setup) and **Multiplayer** (→ online server browser and skirmish lobby) buttons, Help Codex, Settings overlay, Quit, CLI content gallery. Removed entries stay removed (`docs/integration/main_menu_multiplayer.md`, `docs/integration/skirmish_only_mode.md`, `docs/integration/duel_removal.md`).
- **Skirmish vs AI** (`scenes/match/skirmish_match.tscn`): 4 nations, 4 ages, 20 technologies, 68 units, 40 buildings (including 4 gates), 3 territory capture sites, 16 abilities (7 hero skills + 9 shared), 7 worker specializations, 5 AI profile definitions, 9 weather/seasons, 5 map events, 5 map archetypes × 5 map sizes, 8 relic definitions (data only). Each side starts with a Town Center, 2 workers, 1 militia and its nation hero. Hero mode (`T`), 4 hero skills, paid Town Center hero recall, stances, counters, walls/gates, naval, conversion, livestock, fishing, fields/trade, optional fog of war/auto-attack and starting age in Game Setup. Pause menu, Help Codex, Inspect overlay and live Settings overlay included.
- **Multiplayer skirmish** (dedicated server): 2–8 seats, teams, AI/open/closed seats, nations, map size/type/seed, starting age, fog, heroes, territory score target, lobby chat, ready-up, reconnect/resume + AI takeover, forfeit, rich result/rematch. The networked match scene (`scenes/match/network_skirmish_match.tscn`) uses the **same** `scenes/ui/skirmish_hud.tscn` as local skirmish (`docs/integration/network_match.md`, `docs/integration/skirmish_rooms.md`).
- **Dedicated server** (`scenes/server/dedicated_server.tscn`): headless multi-room ENet server (default port 7000/UDP) hosting skirmish rooms and legacy 2-player duel rooms; exported as `build/BannerfallServer.x86_64` and smoke-tested (`docs/DEDICATED_SERVER.md`).
- **Settings & accessibility** (`scenes/ui/settings_overlay.tscn`): Game and Controls tabs; 21 persisted `GameSettings` keys (display, camera, audio, interface/accessibility, setup rules) plus 40 rebindable InputMap actions saved to `user://keybinds.cfg` (`docs/integration/accessibility_settings.md`).
- **Content gallery / review scenes** (`scenes/bootstrap/`): procedural model showrooms; lint-free placeholder art only.

## Requirements

- **Godot 4.8 stable** (standard GDScript build). Verified with `Godot 4.8.stable.official.6b1d9928d` at `/home/a/test/Godot_v4.8-stable_linux.x86_64` on Linux.
- Renderer: **GL Compatibility** (OpenGL).
- No addons, plugins or external asset packages: all geometry, materials and audio cues are procedural/in-project; the only files under `assets/` are in-project SVG cursor icons (`assets/ui/cursors/`).
- Release exports additionally need the official **Godot 4.8-stable export templates** installed under `~/.local/share/godot/export_templates/4.8.stable/` (templates for other versions, e.g. 4.1.3, do not work). See [docs/RELEASE.md](docs/RELEASE.md).
- Desktop target: exported and smoke-tested on Linux x86_64; the Windows x86_64 client is exported but **not executed** on this host (no Wine). macOS and consoles are not supported yet.

## Quick start

Clean checkout (from a fresh clone, using the Godot binary path or `GODOT_BIN`). Verified 2026-12-28 on a fresh clone of `f7dad3a` with no `.godot/` or `build/` directory — see [`docs/integration/release_docs_truth.md`](docs/integration/release_docs_truth.md):

```bash
cd /home/a/test/game
GODOT="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"

# 1. Refresh import cache / global class cache (first run on a clean checkout)
timeout 120 "$GODOT" --headless --path . --import

# 2. Headless boot check of the main menu (optional smoke; exits 0, logs 2 ObjectDB leaked at exit)
timeout 60 "$GODOT" --headless --path . --quit-after 30

# 3. Run the project (main menu)
"$GODOT" --path .

# 4. Skirmish vs AI directly (optional nation override)
"$GODOT" --path . -- --skirmish --nation=aurelith --enemy-nation=ironvale

# 5. Headless dedicated server for Multiplayer rooms (developer/ops tooling)
tools/start_dedicated_server.sh 7000 16

# 6. Content gallery
"$GODOT" --path . -- --gallery

# 7. Export release builds and run the packaged smoke test (needs 4.8 templates)
tools/export_all.sh          # -> build/Bannerfall.x86_64, build/Bannerfall.exe, build/BannerfallServer.x86_64
tools/release_smoke.sh       # boots exported Linux client (menu + skirmish) and dedicated server headless
```

- **Multiplayer flow:** start the dedicated server (`tools/start_dedicated_server.sh 7000 16`), launch the game, click **Multiplayer**, connect to `127.0.0.1:7000`, choose **Create Skirmish Room** (or join a room), configure the 8-slot lobby (host controls map size/type/seed, teams, nations, AI seats, starting age, rules, territory score target), ready up and start. The lobby hands off to `scenes/match/network_skirmish_match.tscn` with the shared HUD.
- Main scene: `res://scenes/menus/main_menu.tscn`; base viewport 1600×900 (`canvas_items` stretch, `expand` aspect); physics 30 ticks/s. The top-bar label shows the version stamp from `BuildInfo` (`PROTOTYPE  ·  v0.1.0`, commit from `BANNERFALL_BUILD_COMMIT` or git when present; exported builds without `.git`/env report `dev`).
- Open the project in the Godot 4.8 editor and press **F5** instead if preferred.
- Dedicated server tooling details: [docs/DEDICATED_SERVER.md](docs/DEDICATED_SERVER.md); networking authority/validation/RPC contracts: [docs/NETWORKING.md](docs/NETWORKING.md). Removed client launch flags `--host`/`--join` are rejected as unknown options; `--port` is valid only with `--dedicated-server`.
- Exported dedicated server: `./build/BannerfallServer.x86_64 --headless -- --port=7000 --max-rooms=16 [--max-players=8] [--ready-file=/tmp/ready] [--verbose]` (boots `dedicated_server.tscn` directly via the `dedicated_server` feature tag; see [docs/RELEASE.md](docs/RELEASE.md) §6).

## Export & release

| Command | Result |
|---|---|
| `tools/export_linux.sh` | `build/Bannerfall.x86_64` (embedded PCK) |
| `tools/export_windows.sh` | `build/Bannerfall.exe` (embedded PCK, x86_64) |
| `tools/export_dedicated_server.sh` | `build/BannerfallServer.x86_64` (headless dedicated server) |
| `tools/export_all.sh [linux] [windows] [server]` | All or selected artifacts, with sizes |
| `tools/release_smoke.sh` | Re-exports Linux client + server, boots exported client menu/skirmish and exported server headless; falls back to `--export-pack` PCK + project server smoke (exit 3) when 4.8 templates are missing. `SMOKE_REBUILD=0` reuses existing Linux binaries. |

- `export_presets.cfg` defines `Linux Client`, `Windows Client` and `Linux Dedicated Server`; `tests/`, `docs/`, `tools/`, `source_archives/`, `*.md`, `AGENTS.md` and `export_presets.cfg` are excluded from packages.
- Override `GODOT_BIN` or `PROJECT_DIR` when needed. Outputs go to git-ignored `build/` with logs in `build/logs/`.
- Full template install steps, exit codes, versioning policy, cross-platform notes, installer/signing decision and CI artifact recommendation: [docs/RELEASE.md](docs/RELEASE.md); pre-release gate: [docs/RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md); verification notes: [docs/integration/release_export.md](docs/integration/release_export.md) and [docs/integration/release_docs_truth.md](docs/integration/release_docs_truth.md).

## Controls

All bindings are InputMap actions in `project.godot` (**40 actions**); scripts never hard-code physical keys, and every action is rebindable in Settings → Controls (`KeyBindingService`, `user://keybinds.cfg`). Contextual sharing: `1`–`4` are control groups in RTS view and hero skills in hero mode; `A` pans left while `Ctrl+A`/`F2` selects the army.

| Action | Input | InputMap action | Status |
|---|---|---|---|
| Pan / drag / zoom / rotate camera | WASD/arrows/edge, middle-drag, wheel, Q/E | `camera_pan_*`, `camera_drag`, `camera_zoom_*`, `camera_rotate_*` | Implemented |
| Focus selection | Space or F | `focus_selection` | Implemented |
| Select / box select / Shift add | LMB, drag, Shift | `select`, `add_to_selection` | Implemented (local + network match) |
| Context command (move/attack/gather/help build/rally/deliver) | RMB | `command` | Implemented |
| Force gather / carry sheep modifier | Ctrl + RMB | `force_gather`, `carry_sheep` | Implemented |
| Stop | X | `stop` | Implemented |
| Attack-move | R | `attack_move` | Mapped only; world/input wiring pending (scorecard #24) |
| Queue order | Shift + order | `queue_order` | Mapped only; queue wiring pending (scorecard #24) |
| Control groups 1–5 | 1–5 | `group_1`–`group_5` | Implemented in skirmish (assign/recall) |
| Idle worker / all army | `.` / Ctrl+A or F2 | `select_idle_worker`, `select_all_army` | Implemented |
| Build menu / cancel-pause | B / Esc | `toggle_build_menu`, `cancel_action` | Implemented |
| Cycle stance | V | `cycle_stance` | Implemented |
| Toggle HUD | H or F10 | `toggle_hud` | Implemented |
| Toggle hero mode | T | `toggle_hero_mode` | Implemented (third-person hero camera) |
| Hero mode move / sprint / aim / attack | WASD, Shift, RMB, LMB | `camera_pan_*`, `hero_sprint`, `hero_ranged_aim`, `hero_attack` | Implemented |
| Hero skills 1–4 | 1–4 (hero mode) | `hero_skill_mount`, `hero_skill_mend`, `hero_skill_retinue`, `hero_skill_nation` | Implemented |
| Combat log | L | `toggle_combat_log` | Implemented |
| Help Codex | F1 | `toggle_help` | Implemented (pauses match while open) |
| Restart / rematch | Enter on overlay | `restart_match` | Implemented |
| Chat (lobby / online match) | Enter open/send, Tab ALL↔TEAM, Esc close; `/t ` `/a ` prefixes | handled by `ChatPanel` (no InputMap action) | Implemented in lobby and networked skirmish |

UI clicks are excluded from world commands: world input is handled in `_unhandled_input`; HUD cards/buttons and open overlays consume pointer events.

## Current scope

Implemented:

- **Skirmish vs AI (local, authoritative `SkirmishWorld`):** nation select (4 nations), Game Setup (5 map archetypes, 5 map sizes, seed, starting age, Fog of War, map starts explored, Auto-attack), 4 ages, 20 technologies, 68 units, 40 buildings (incl. 4 gates) with server-enforced prerequisite graph, 7 worker specializations, 16 abilities (7 hero skills + 9 shared), 8 relic definitions (data only), 3 territory sites, 5 AI profile definitions, 9 weather/seasons + 5 map events, wood/stone/gold/food (+ iron/mana) economy, gathering/farming/hunting/fishing/livestock/trade, 1.1 m tile-grid construction with rotated walls and timed gates, upgrades, conversion, naval units, stances + auto-retaliation, hero mode + skills + paid recall, optional vision/fog and auto-attack, unlimited matches, surrender, rich result overlay, rematch, pause menu, Settings overlay.
- **Dedicated-server Multiplayer (skirmish rooms 2–8 seats):** server browser → 8-slot lobby → networked match with the shared single-player `SkirmishHud`; host settings (map size/type/seed, teams, nations, AI/open/closed seats, starting age, fog, heroes, territory score target); fog-filtered compact delta/keyframe snapshots (≤1064 B frames), 28-action command allowlist with request IDs, rate limits, chat relay, reconnect/resume + AI takeover, forfeit, result/rematch. Legacy 2-player duel rooms (`DuelRoomSimulation`, `DedicatedDuelClient`) remain for compatibility/tests.
- **Menus/settings/UI:** Skirmish + Multiplayer main menu, nation select, Game Setup, Map Select, server browser, 8-slot skirmish lobby, Help Codex, pause menu, Settings overlay with key rebinding, unified `SkirmishHud`, right-click full-screen Inspect overlay, minimap objectives, territory panel, health bars, rich result panel, chat.
- **Presentation:** procedural terrain/water/props/biomes, mirrored mountains/hills, procedural low-poly character/structure models (125-model gallery), weapon/tool rigs, animation, VFX, synthesized audio cues/music/ambience, RTS camera, selection, minimap.
- **Release/export:** `export_presets.cfg` (Linux + Windows x86_64 clients, Linux headless dedicated server), `tools/export_*.sh`, `tools/release_smoke.sh` (Linux client + server smoke observed PASS), `BuildInfo` version/build stamp (`scripts/infrastructure/build_info.gd`), `docs/RELEASE.md`, `docs/RELEASE_CHECKLIST.md`, `tests/unit/test_release_config.gd`.

In progress / not implemented yet (see [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md) and [`docs/PROJECT_SCORECARD.md`](docs/PROJECT_SCORECARD.md)):

- **Hero RPG:** no XP/level progression live, no relic pickup/equip/effect loop or HUD/network replication (8 relics and `HeroRpgService`/`HeroProgression`/`RelicInventory` exist as data/domain code only; Wave A HERO-RPG work in progress).
- **Command layer:** attack-move (`R`), Shift order queue, patrol and formations are not wired into world/input; visible queue strip missing.
- **Economy/construction QoL:** cancel construction/production with atomic refund, repair, depleted-node auto-retarget, full worker task-cancel UX.
- **AI:** 5 profile definitions exist but no difficulty/profile selector in setup; simplified counter/field/capture-site play.
- **Balance:** last balance loop predates COMBAT/mountains/unlimited matches; refresh pending.
- **Testing/CI:** no automated CI workflow exists at this baseline (TEST-CI agent owns it); several known stale/failing fixtures are listed in the scorecard #27; full suite green is not claimed.
- **Performance:** last published baseline (2026-12-27) passes 2-player scenarios but misses 4p/8p server tick budgets; re-profile pending (PERF-BASELINE in progress).

## Project layout

```text
res://
├── project.godot              # Engine config, 40 InputMap actions, 1600x900, GL Compatibility, 30 Hz physics
├── export_presets.cfg         # Release presets: Linux Client, Windows Client, Linux Dedicated Server
├── data/                      # 197 Resource files: 68 units, 40 buildings (4 gates), 20 technologies,
│                              #   4 ages, 16 abilities, 8 relics, 7 worker specs, 4 nations, 7 heroes,
│                              #   5 AI profiles, 9 weather/seasons, 5 events, 3 capture sites, 1 map
├── scenes/                    # 23 scenes: menus, skirmish/network/dedicated matches, HUDs, overlays, showrooms
├── scripts/                   # 360 GDScript files
│   ├── ai/                    # Skirmish AI (planner/threat/counter-production), duel AI
│   ├── application/services/  # SkirmishWorld + worker/production/tech/age/combat/territory/hero/visibility/...
│   ├── core/                  # CollisionLayers
│   ├── domain/                # Pure rules: combat, commands, content defs, economy, entities, heroes,
│   │                          #   maps, nations, technology, territory, vision, world, chat, network
│   ├── entities/              # Scene-bound hero/skirmish entities, TestValleyMap
│   ├── infrastructure/        # GameSettings, KeyBindingService, AudioSettingsApplier, MatchSetupState, BuildInfo
│   ├── networking/            # Dedicated server/bridge/rooms, skirmish room sim/client/wire, legacy duel bridge
│   └── presentation/          # Camera, selection, input, shared HUDs, minimap, menus, settings, help, inspect,
│                              #   network match, content models, VFX, animation, environment, audio, fog
├── tests/                     # 296 headless test suites at baseline f7dad3a (187 unit + 109 integration) + multiplayer E2E runners
├── tools/                     # Content validator, balance/perf tools, dedicated server launcher, export_*.sh, release_smoke.sh
├── build/                     # Git-ignored export artifacts and smoke/export logs
├── docs/                      # Design, technical, networking, testing, release, checklist, limitations, changelog,
│                              #   credits, scorecard, contracts, ADRs, integration notes
└── AGENTS.md                  # Project-wide engineering rules and design baseline
```

Dependency direction is **Presentation → Application → Domain**. `docs/CODEBASE_MAP.md` is the auto-generated full map of scenes, scripts and data resources (may lag the live tree; regenerate when needed).

## Validation commands

```bash
# Import / parse check (headless, refreshes class cache — run after adding/renaming files)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# Targeted suites (comma-separated res:// paths; run only what your change needs)
SUITES="res://tests/unit/test_release_config.gd,res://tests/unit/test_main_menu.gd" \
  timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd

# Full headless unit + integration suite (exits non-zero on failure; discovers all test_*.gd; 296 at baseline f7dad3a)
timeout 600 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd

# Content validator
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd

# Packaged release smoke (existing build artifacts; omit SMOKE_REBUILD=0 to re-export)
SMOKE_REBUILD=0 tools/release_smoke.sh

# Real multi-process ENet tests
bash /home/a/test/game/tests/multiplayer/run_dedicated_server_test.sh
bash /home/a/test/game/tests/multiplayer/run_dedicated_reconnect_test.sh
bash /home/a/test/game/tests/multiplayer/run_chat_network_test.sh
bash /home/a/test/game/tests/multiplayer/run_skirmish_room_test.sh
bash /home/a/test/game/tests/multiplayer/run_network_skirmish_match_test.sh
```

**Test rule (AGENTS.md §0.2/§15.3):** use targeted tests; when a failure appears, rerun **only the failing test / test method** (or the single small suite when unavoidable), never the whole batch or already-passing suites. Run `test_code_hygiene.gd` last after code edits. Do not assume the full suite is green — read [docs/TESTING.md](docs/TESTING.md) for exact status caveats and the manual checklist.

## Known limitations

- **Platforms:** Linux x86_64 client + dedicated server are exported and smoke-tested headless on this host. `build/Bannerfall.exe` is exported with the official Windows template but has **not** been run (no Wine / Windows host). No macOS preset, console preset, installer, code signing, notarization or auto-updater exists.
- **Windows metadata:** `application/modify_resources=false` (deterministic export without `rcedit`), so `.exe` icon/version resources are not embedded; see [docs/RELEASE.md](docs/RELEASE.md) to enable them.
- **Build stamp:** exported binaries report commit `dev` unless `BANNERFALL_BUILD_COMMIT` is set at runtime (no `.git` directory ships with builds).
- **Templates/export:** release builds require official Godot **4.8-stable** export templates in `~/.local/share/godot/export_templates/4.8.stable/`; older templates (4.1.3) are ignored. Export scripts exit 3 with install help when missing, and `tools/release_smoke.sh` then runs only the PCK + project fallback smoke (exit 3).
- **Headless exit warning:** headless client runs log `WARNING: 2 ObjectDB instances were leaked at exit`; pre-existing, not treated as a smoke failure (warnings counted, errors fail).
- **Hero RPG:** XP/levels and live relics are not implemented in skirmish; 8 relic definitions and pure progression/domain services exist and are tested in isolation only.
- **Command layer:** attack-move (`R`), Shift order queue, patrol and formations are missing/pending despite being mapped or described in Help.
- **Networking:** LAN-appropriate security only — no accounts/authentication/encryption/matchmaking/NAT traversal/admin tools; snapshot parity gaps and 8-seat soak remain open (see [docs/NETWORKING.md](docs/NETWORKING.md), [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md)).
- **Testing/CI:** no `.github` CI workflow at baseline `f7dad3a` (owned by TEST-CI workstream); some known stale fixtures and heavy suites are tracked in scorecard #27.
- Full categorized list: [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md).

## Documentation

- [`AGENTS.md`](AGENTS.md) — project-wide source of truth (engineering rules, design baseline, milestones)
- [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md) — current rules/content/modes vs. planned design baseline
- [`docs/TECHNICAL_DESIGN.md`](docs/TECHNICAL_DESIGN.md) — layers, modules, skirmish/network data flow, scenes, data, collision layers
- [`docs/NETWORKING.md`](docs/NETWORKING.md) — dedicated server, skirmish/duel room protocols, authority, validation, reconnect/chat, limitations
- [`docs/DEDICATED_SERVER.md`](docs/DEDICATED_SERVER.md) — headless dedicated server launch, browser/lobby, protocol details
- [`docs/RELEASE.md`](docs/RELEASE.md) — export presets, templates, commands, smoke test, versioning, platform matrix, signing/CI decisions
- [`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md) — pre-release gate checklist and sign-off log
- [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md) — categorized known gaps at baseline `f7dad3a`
- [`docs/CHANGELOG.md`](docs/CHANGELOG.md) — feature waves by commit
- [`docs/TESTING.md`](docs/TESTING.md) — commands, test rule, coverage, status caveats, manual checklist
- [`docs/PROJECT_SCORECARD.md`](docs/PROJECT_SCORECARD.md) / [`docs/NEXT_TODO.md`](docs/NEXT_TODO.md) — 28-category rubric (79.6/100 baseline) and prioritized queue
- [`docs/ASSET_CREDITS.md`](docs/ASSET_CREDITS.md) — asset status and license register (no third-party assets)
- [`docs/CODEBASE_MAP.md`](docs/CODEBASE_MAP.md) — generated scene/script/data map
- [`docs/RTS_GAP_AUDIT.md`](docs/RTS_GAP_AUDIT.md) / [`docs/RTS_GAP_CHECKLIST.md`](docs/RTS_GAP_CHECKLIST.md) — historical completeness audit and prioritized plan
- [`docs/adr/`](docs/adr/) — architecture decision records (0001–0006)
- [`docs/integration/`](docs/integration/) — per-agent wiring notes, `LEAD_CHECKLIST.md`, `release_docs_truth.md`
