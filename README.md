# Bannerfall

Competitive multiplayer **hybrid RTS + hero action** prototype built with Godot 4.8 and typed GDScript. The visual direction is low-poly medieval fantasy with procedural/primitive placeholder assets.

> **Status (docs sync against HEAD `d3eca32`, runtime/data through `66650da`, scorecard Rev 61):** active prototype, version **0.1.0** (`prototype`), rubric **91.4 / 100** across **40 categories** (weighted 91.38; [`docs/PROJECT_SCORECARD.md`](docs/PROJECT_SCORECARD.md); queue: [`docs/NEXT_TODO.md`](docs/NEXT_TODO.md)). Local **Skirmish vs AI** is playable end-to-end and the main menu's **Multiplayer** button opens the online server browser → 8-slot lobby → dedicated-server **networked skirmish match** (2–8 seats) using the same shared `SkirmishHud` as single-player. Matches are **unlimited** (no time limit or countdown): a team wins by destroying the enemy Town Center, by being first to strictly reach the territory score target, or by sudden death after a tie at the target. **Live today:** hero RPG (XP/levels 1–10, 8 relic pickups/effects, snapshot flag, HUD/Inspect), 10 map archetypes × 5 sizes, 69 units, 46 buildings (incl. 6 tier variants and 4 gates), 22 technologies, building tiers, transport ships, field-aura economy conditions, 1×1-tile walls/gates, garrison alarm, **repair/cancel/refund lifecycle** (server-authoritative cancel construction/production/research/upgrade with refund-once, worker repair, HUD tiles/feedback; 38-action network allowlist), **wired RTS command layer** (`R` attack-move, `P` patrol, Shift order queue + `OrderQueueStrip`, Line/Column/Wedge/Loose formations, `X` stop clears active + queue, under-attack toast/minimap ping/audio locally and owner-only in network matches), **network state/HUD parity** (optional `0xA7` snapshot details for cargo/garrison/passive income/order queue/rally, research mask, self-audience under-attack event, shared HUD parity), visual/UX wave (local relic 3D beacons + minimap blips, Farm/Mill 8 m aura rings, wall/gate visuals + chain ghost, tier banners/rank bands, live text scaling, transport/garrison/result/tutorial/map-select/inspect/pause fixes), guided 10-step tutorial, accessibility/gamepad menu navigation and measured audio. **Balance:** fresh 4× full batch after `66650da` is **5/5 PASS** — Feudal 14/14 median 3:10, Castle 12/14 median 6:19 (11/14 ≤8:00), Imperial 10/14 median 9:12, match end 5/5 median 11:37, snowball 2:08 + costs 312.5→327.5→381.25, unit efficiency 69 units/66 combat pool/median 0.3148/0 outliers; honest caveat: all 5 finishes are AI `request_resign` concessions (not elimination; server first-resign FFA/2v2 rule is a lead follow-up), and other 9 archetypes/sea-island, transport/garrison/command-layer AI usage and all 22 tech end-to-end effects remain untested. **Known open:** manual gate control, unit repair, AI profile selector, lifecycle/network display residuals (upgrade-in-progress/repair crew/remaining HP not replicated, approximate production preview, construction refund preview uses definition cost, cancel_upgrade tile hidden in network HUD), residual parity gaps (relic pickup visuals, hero cooldown/mana + Field internals, mixed production-queue badge approximation, server formation preference, non-building passive rows), cold map prewarm > 2 s, 8-seat human soak, Windows runtime unverified and hosted CI unrun. See [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md).

## Overview

Bannerfall combines direct hero control with hybrid RTS group orders, player-built forward settlements, a resource economy, territory control and counter-based combat. The design baseline lives in [`AGENTS.md`](AGENTS.md) §1 and [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md).

What works today (counts verified against the tree at HEAD `d3eca32` in this docs sync; runtime/data through `66650da`):

- **Main menu** (`scenes/menus/main_menu.tscn`): **Skirmish vs AI** (→ Nation Select / Game Setup) and **Multiplayer** (→ server browser + skirmish lobby), Help Codex, Settings, Quit, CLI `--gallery`. Removed entries stay removed (`docs/integration/main_menu_multiplayer.md`, `skirmish_only_mode.md`, `duel_removal.md`).
- **Skirmish vs AI** (`scenes/match/skirmish_match.tscn`): 4 nations, 4 ages (Feudal 250 food/45 s; Castle 70 gold + 150 food/32 s; Imperial 75 gold + 185 food/25 s), 22 technologies, 69 units, 46 buildings (40 base incl. 4 gates + 6 upgrade-only tier variants), 3 territory capture sites, 16 abilities (7 hero skills + 9 shared), 8 live relics, 7 worker specializations, 7 heroes, 5 AI profiles, 9 weather/seasons, 5 events, 10 map archetypes × 5 sizes, 1 authored map. Starts with Town Center, 2 Workers, 1 Militia and nation hero. Hero mode (`T`), 4 hero skills, paid Town Center recall, hero XP/levels/relics, repair/cancel/refund lifecycle (cancel construction/production/research/upgrade with refund-once, worker repair; HUD tiles/feedback; `docs/integration/repair_cancel_lifecycle.md`), command layer (attack-move, patrol, Shift queue, formations, under-attack alerts/pings/audio), stances, counters, walls/gates, naval, transport ship embark/land, conversion, livestock, fishing, fields/trade, passive income conditions, Fog of War/auto-attack, starting age, guided tutorial, Pause/Help/Inspect/Settings. Visual polish: local relic beacons/minimap blips, Farm/Mill 8 m aura rings, wall/gate visuals and chain ghost, tier banners/rank bands, live passive-income/effective-HP inspect, live HUD text scaling (`docs/integration/visual_fix_world_hud.md`, `visual_fix_ui.md`, `visual_regression_fix.md`).
- **Multiplayer skirmish** (dedicated server): 2–8 seats, teams, AI/open/closed seats, nations, map size/type/seed, starting age, fog, heroes, territory score target, lobby chat, ready-up, reconnect/resume + AI takeover, forfeit, result/rematch; server browser search/mode filter/live counts/Clear/Quick Match, lobby map-type detail/rematch labels/1280×720 fit (`docs/integration/lobby_ux_polish.md`). `scenes/match/network_skirmish_match.tscn` uses the **same** `scenes/ui/skirmish_hud.tscn` as local skirmish, with networked HUD parity for cargo/garrison/passive/queue/rally/research/progression/alerts plus lifecycle getters/intents (cancel/repair) and documented display residuals (`docs/integration/network_match.md`, `skirmish_rooms.md`, `network_parity.md`, `repair_cancel_lifecycle.md`).
- **Dedicated server** (`scenes/server/dedicated_server.tscn`): headless multi-room ENet server (default port 7000/UDP) hosting skirmish rooms and legacy 2-player duel rooms; exported as `build/BannerfallServer.x86_64` (clean-clone export/checksum/smoke verified at `5aa0160`; see `docs/RELEASE_CHECKLIST.md` to re-verify at current HEAD; `docs/DEDICATED_SERVER.md`). Security hardening: bounded category rate limiter, canonical strict parsers, C1/bidi display scrub, 60/s skirmish-ack limit, negative fuzz suite (`docs/SECURITY_THREAT_MODEL.md`, `docs/integration/security_hardening.md`).
- **Settings & accessibility** (`scenes/ui/settings_overlay.tscn`): 21 persisted `GameSettings` keys, **42 managed/rebindable InputMap actions** saved to `user://keybinds.cfg`, colorblind-safe world cues/team shapes, gamepad menu navigation/hints, live text-size scaling across menus/overlays/lobby/HUD/server browser, guided tutorial 48×44 gamepad controls with hidden-panel input guard (`docs/integration/accessibility_settings.md`, `accessibility_world_gamepad.md`).
- **Content gallery / review scenes** (`scenes/bootstrap/`): 126 procedural primitive-only models; no external art.

## Requirements

- **Godot 4.8 stable** — verified with `Godot 4.8.stable.official.6b1d9928d` at `/home/a/test/Godot_v4.8-stable_linux.x86_64` on Linux.
- Renderer: **GL Compatibility** (OpenGL). 1600×900 base viewport, physics 30 ticks/s.
- No addons/plugins/external asset packages: geometry, materials and audio are procedural/in-project; `assets/` holds only self-authored SVG cursor icons (`assets/ui/cursors/`). No third-party assets (`docs/ASSET_CREDITS.md`).
- Release exports need the official **Godot 4.8-stable export templates** under `~/.local/share/godot/export_templates/4.8.stable/` (other versions such as 4.1.3 are ignored). See [`docs/RELEASE.md`](docs/RELEASE.md).
- Desktop target: Linux x86_64 exported and smoke-tested; Windows x86_64 client exported but **not executed** on this host (no Wine). macOS and consoles are not supported.

## Quick start

Last clean-checkout verification: 2026-12-28 on a fresh clone of `5aa0160` under `/tmp/opencode/release_artifacts/clean_checkout` (no `.godot/` or `build/`); exact evidence in [`docs/integration/release_readiness.md`](docs/integration/release_readiness.md). Not repeated at HEAD `d3eca32` in this docs sync — rerun per [`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md) before release:

```bash
cd /home/a/test/game
GODOT="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"

# 1. Refresh import cache / global class cache (first run on a clean checkout)
timeout 120 "$GODOT" --headless --path . --import

# 2. Headless boot check of the main menu (exits 0, logs only known 2-ObjectDB warning)
timeout 60 "$GODOT" --headless --path . --quit-after 30

# 3. Run the project (main menu)
"$GODOT" --path .

# 4. Skirmish vs AI directly (optional nation override)
"$GODOT" --path . -- --skirmish --nation=aurelith --enemy-nation=ironvale

# 5. Headless dedicated server for Multiplayer rooms (developer/ops tooling)
tools/start_dedicated_server.sh 7000 16

# 6. Content gallery
"$GODOT" --path . -- --gallery

# 7. Export release builds, write checksums/manifest and run packaged smoke (needs 4.8 templates)
tools/export_all.sh          # -> build/Bannerfall.x86_64, build/Bannerfall.exe, build/BannerfallServer.x86_64
tools/release_manifest.sh    # -> build/release/SHA256SUMS + build/release/BUILD_INFO.txt
tools/release_smoke.sh       # boots exported Linux client (menu + skirmish) and dedicated server headless
```

- **Multiplayer flow:** start the dedicated server, launch the game, click **Multiplayer**, connect to `127.0.0.1:7000`, choose **Create Skirmish Room** (or join), configure the 8-slot lobby, ready up and start. The lobby hands off to `scenes/match/network_skirmish_match.tscn` with the shared HUD.
- Main scene: `res://scenes/menus/main_menu.tscn`. Top-bar label shows the `BuildInfo` version stamp (`PROTOTYPE · v0.1.0`, commit from `BANNERFALL_BUILD_COMMIT` or git when present; exported builds without `.git`/env report `dev`).
- Dedicated server details: [`docs/DEDICATED_SERVER.md`](docs/DEDICATED_SERVER.md); networking authority/validation/RPC contracts: [`docs/NETWORKING.md`](docs/NETWORKING.md). `--host`/`--join` are rejected; `--port` is valid only with `--dedicated-server`.
- Exported dedicated server: `./build/BannerfallServer.x86_64 --headless -- --port=7000 --max-rooms=16 [--max-players=8] [--ready-file=/tmp/ready] [--verbose]`.

## Export & release

| Command | Result |
|---|---|
| `tools/export_linux.sh` | `build/Bannerfall.x86_64` (embedded PCK) |
| `tools/export_windows.sh` | `build/Bannerfall.exe` (embedded PCK, x86_64) |
| `tools/export_dedicated_server.sh` | `build/BannerfallServer.x86_64` (headless dedicated server) |
| `tools/export_all.sh [linux] [windows] [server]` | All or selected artifacts, with sizes |
| `tools/release_manifest.sh` | `build/release/SHA256SUMS` + `build/release/BUILD_INFO.txt` |
| `tools/release_smoke.sh` | Re-exports Linux client + server, boots exported client menu/skirmish and server headless; PCK fallback exits 3 if 4.8 templates missing. `SMOKE_REBUILD=0` reuses existing Linux binaries. |

- `export_presets.cfg` defines `Linux Client`, `Windows Client`, `Linux Dedicated Server`; `tests/`, `docs/`, `tools/`, `source_archives/`, `*.md`, `AGENTS.md`, `export_presets.cfg` are excluded from packages.
- Outputs go to git-ignored `build/` with logs in `build/logs/`. Override `GODOT_BIN` or `PROJECT_DIR` when needed.
- **CI/CD:** `.github/workflows/ci.yml` runs the fast gate (`tools/run_fast_checks.sh`: import, validator, fast unit subset, shared-HUD parity, hygiene last) on push/PR and offers a manual Linux release-smoke job. `.github/workflows/release.yml` (manual dispatch or `v*` tag) exports Linux + Windows + server artifacts with pinned Godot 4.8 templates, writes/verifies checksums, runs packaged Linux/server smoke, uploads `bannerfall-release` artifacts + logs, and has an advisory `windows-latest` runtime smoke job (untested locally).
- Full template install, exit codes, versioning/changelog policy, Windows metadata, platform matrix, installer/signing decision, rollback: [`docs/RELEASE.md`](docs/RELEASE.md), [`docs/RELEASE_ARTIFACTS.md`](docs/RELEASE_ARTIFACTS.md), [`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md); historical notes: [`docs/integration/release_export.md`](docs/integration/release_export.md).

## Controls

All bindings are InputMap actions in `project.godot`: **44 entries** = **42 managed/rebindable game actions** (`KeyBindingService`) + built-in `ui_accept`/`ui_cancel` gamepad menu actions. Contextual sharing: `1`–`4` are control groups in RTS view and hero skills in hero mode; `A` pans left while `Ctrl+A`/`F2` selects the army.

| Action | Input | InputMap action | Status |
|---|---|---|---|
| Pan / drag / zoom / rotate camera | WASD/arrows/edge, middle-drag, wheel, Q/E | `camera_pan_*`, `camera_drag`, `camera_zoom_*`, `camera_rotate_*` | Implemented |
| Focus selection | Space or F | `focus_selection` | Implemented |
| Select / box select / Shift add | LMB, drag, Shift | `select`, `add_to_selection` | Implemented (local + network) |
| Context command | RMB | `command` | Implemented |
| Force gather / carry sheep | Ctrl + RMB | `force_gather`, `carry_sheep` | Implemented |
| Stop | X | `stop` | Implemented (clears active command + pending queue) |
| Attack-move | R then left-click ground (Shift queues; right-click/Esc cancels) | `attack_move` | Implemented (world/input/HUD + network action) |
| Patrol | P then left-click ground (Shift queues; right-click/Esc cancels) | `patrol` | Implemented (persistent until stop/new order; network action) |
| Queue order | Shift + move/attack/attack-move/patrol | `queue_order` | Implemented (per-unit queue, `OrderQueueStrip` chips/cancel last/clear) |
| Formations | Multi-selection Orders tab | `formation` order hint / preference | Implemented (Line/Column/Wedge/Loose; movement/layout only, no stat modifiers) |
| Under-attack alert | Automatic (hostile damage only, rate-limited) | world signal / `under_attack_alert` event | Implemented (local toast + minimap ping + audio; owner-only network event/toast/ping/audio) |
| Control groups 1–5 | 1–5 | `group_1`–`group_5` | Implemented |
| Idle worker / all army | `.` / Ctrl+A or F2 | `select_idle_worker`, `select_all_army` | Implemented |
| Build menu / cancel-pause | B / Esc | `toggle_build_menu`, `cancel_action` | Implemented |
| Cycle stance | V | `cycle_stance` | Implemented |
| Garrison alarm | G | `garrison_alarm` | Implemented (HUD tile + network action; workers shelter in TC/tower aura) |
| Toggle HUD | H or F10 | `toggle_hud` | Implemented |
| Toggle hero mode | T | `toggle_hero_mode` | Implemented (third-person camera) |
| Hero move / sprint / aim / attack | WASD, Shift, RMB, LMB | `camera_pan_*`, `hero_sprint`, `hero_ranged_aim`, `hero_attack` | Implemented |
| Hero skills 1–4 | 1–4 (hero mode) | `hero_skill_mount`, `hero_skill_mend`, `hero_skill_retinue`, `hero_skill_nation` | Implemented |
| Combat log | L | `toggle_combat_log` | Implemented |
| Help Codex | F1 | `toggle_help` | Implemented (pauses while open) |
| Restart / rematch | Enter on overlay | `restart_match` | Implemented |
| Chat | Enter, Tab ALL↔TEAM, Esc; `/t ` `/a ` prefixes | `ChatPanel` | Lobby + networked skirmish |
| Gamepad menu navigation | D-pad, A/B | built-in `ui_accept`, `ui_cancel` | Menus/overlays, guided tutorial (48×44 buttons, hidden panel releases focus), pause/result gamepad hints; in-match gamepad commands absent |

UI clicks are excluded from world commands: world input uses `_unhandled_input`; HUD cards/buttons and overlays consume pointer events.

## Current scope

Implemented:

- **Skirmish vs AI (local, authoritative `SkirmishWorld`):** 4 nations, Game Setup (10 map archetypes, 5 sizes, seed, starting age, Fog of War, starts explored, Auto-attack), 4 ages, 22 techs, 69 units, 46 buildings (incl. 6 tier variants, 4 gates) with prerequisite graph and tier upgrades, 7 worker specs, 16 abilities, 8 live relics + hero XP/levels 1–10, 3 territory sites, 5 AI profiles, 9 weather/seasons + 5 events, resources wood/stone/gold/food (+iron/mana), conditioned passive income/field aura, gathering/farming/hunting/fishing/livestock/trade, 1×1-tile walls/gates with continuous wall lines, transport ship embark/land, garrison alarm, conversion, naval, stances/auto-retaliation, **wired command layer** (attack-move, patrol, Shift order queue + queue strip, formations, under-attack alerts), hero mode/skills/paid recall, fog/auto-attack, unlimited matches, surrender, rich result overlay, rematch, guided tutorial, pause/settings/help/inspect.
- **Dedicated-server Multiplayer (2–8 seats):** browser (search/mode filter/counts/Clear/Quick Match) → 8-slot lobby → networked match with shared HUD; host settings; fog-filtered compact delta/keyframe snapshots (chunk cap 1064 B; 2p keyframe 524 B/delta 232 B, 8p 716/236 B, 112-entity stress 1168 B across 3 chunks), **38-action** command allowlist with request IDs/rate limits (incl. `cancel_construction`, `cancel_production`, `cancel_research`, `cancel_upgrade`, `repair`; explicit empty/whitespace formation rejected, omit key for default), optional `0xA7` detail section (cargo, garrison, passive income, order queue, rally), `researched_mask`, hero RPG wire flag/events, owner-only `under_attack_alert` event, network HUD parity (garrison/cargo/rally/production summary/passive/queue/formation highlight/progression/lifecycle getters), chat relay, reconnect/resume + AI takeover, forfeit, result/rematch. Legacy 2-player duel rooms remain for compatibility/tests.
- **Presentation/content:** 10 procedural map archetypes × 5 sizes (duel 144×132 … huge 352×324), procedural low-poly models (126 keys), animation/VFX, local relic pickup beacons + minimap blips, Farm/Mill 8 m aura rings, wall/gate and tier visual differentiation, synthesized 43-cue audio catalog/matrix/rate limits + music/ambience, RTS camera, selection, minimap pings, 3D map preview, guided tutorial panel, live inspect passive-income/effective-HP fields.
- **Release/export:** three presets, export/smoke scripts, `tools/release_manifest.sh`, `BuildInfo` stamp, `test_release_config.gd`, `docs/RELEASE*.md`, `RELEASE_CHECKLIST.md`, `KNOWN_LIMITATIONS.md`, `CHANGELOG.md`, `RELEASE_ARTIFACTS.md`, CI + release workflows.

Not implemented / known gaps (see [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md), [`docs/PROJECT_SCORECARD.md`](docs/PROJECT_SCORECARD.md)):

- **Economy/QoL:** lifecycle live (cancel construction/production/research/upgrade with refund-once; worker building repair; HUD tiles/feedback/statuses; `docs/integration/repair_cancel_lifecycle.md`), with residuals: manual gate hold/open controls intentionally skipped (auto proximity gate state machine), unit repair absent, depleted-node auto-retarget, full worker task-cancel/idle notifications, builder assignment UI polish, trade/fish/livestock fine UX. Network display limits: upgrade-in-progress/target not replicated (cancel_upgrade tile hidden in network HUD), production cancel preview approximate (server refunds stored paid_cost), repair crew/remaining HP not replicated, construction refund preview uses definition cost (server authoritative).
- **Command-layer residuals:** network does not replicate server-side per-unit formation preferences; mixed production-queue items show approximate per-unit badges (count/current/progress exact); worker queued orders wait until the worker becomes idle; AI does not use command-layer orders.
- **Hero RPG remaining:** multi-relic snapshot, network relic pickup visuals, morale aura resolver wire, 2-client relic E2E.
- **AI/balance:** no profile/difficulty selector in setup; AI counter/site/naval policy simplified; AI does not use transport/garrison/command-layer orders. Fresh 4× balance batch after `66650da` is **5/5 PASS** (Feudal 14/14 median 3:10, Castle 12/14 median 6:19 with 11/14 ≤8:00, Imperial 10/14 median 9:12, match end 5/5 median 11:37, snowball 2:08/costs 312.5→327.5→381.25; unit efficiency 69/66 combat pool, median 0.3148, S0/A16/B23/C24/D3, 0 outliers). **Honest caveat:** all 5 finishes are AI `request_resign` concessions (no TC/workers/≤1 fighter vs Imperial, ≥480 s), not elimination; current server resign rule ends FFA/2v2 on first resign (lead follow-up). Other 9 archetypes (sea/island), transport/garrison/command-layer AI usage and end-to-end all 22 tech effects are untested by the batch.
- **Networking:** LAN-appropriate only (no accounts/auth/encryption/matchmaking/NAT/admin); residual parity gaps (network relic pickup visuals, hero skill cooldown/mana + Field internal state, mixed queue badges, server formation preference, non-building passive rows, lifecycle display residuals above); no local prediction/fog shader; 8-seat human soak/live-peer lobby return unverified.
- **Performance (PERF-4X, clean `c63b690` + patch):** `world_2p` 5.999/6.217 ms avg/P95, `world_4p` 10.404/10.842, `world_8p` 27.839/29.511 (max 34.485, ~1.2 ms over 33.3 budget); `match_scene_2p` max 8143→34.1 ms (avg 5.10/P95 8.99 PASS); 8p net keyframe/delta 54.35/56.01→29.73/31.32 ms (combined P95 31.77 PASS 50); route P95 163.2 PASS 250; compact 1018 B PASS ≤1064. Residual: 8p max overrun, >1024-cell pockets, route-mask prewarm 65–240 ms, map prewarm cold 3.30 s / warm 50 ms (cold > 2 s target), 8p map total 6.79 s, gate ignores scene/net rows, legacy snapshot diagnostic 49.5 KB.
- **Testing/CI:** workflows exist but hosted runs are unverified; full-suite green not demonstrated at HEAD (355 suites: 217 unit + 138 integration); repair/cancel rules/world/HUD (4/4+8/8+3/3), network parity/HUD parity and balance/ages/AI (35/35) targeted batches PASS, balance loop PASS published with resign caveat; remaining fixture sweep is queued (`docs/integration/testing_ci.md` §10 records map-sweep decision; lead/test owner updates); security fuzz (`test_security_fuzz.gd`), lobby/visual/network parity suites added; no 8-seat soak/perf gate in workflows.
- **Platforms/release:** Windows runtime unverified locally (no Wine; advisory CI job untested); no macOS/console; no installer/code signing/notarization/auto-updater; artifacts unsigned; clean-clone export/smoke evidence is from `5aa0160` (later release-manifest follow-up `d070350`), not repeated at HEAD `d3eca32`.

## Project layout

```text
res://
├── project.godot              # Engine config, 44 InputMap entries (42 managed game actions), 1600x900, GL Compatibility, 30 Hz
├── export_presets.cfg         # Linux Client, Windows Client, Linux Dedicated Server
├── data/                      # 216 .tres: 69 units, 46 buildings (40 base incl. 4 gates + 6 tier variants),
│                              #   22 technologies, 4 ages, 16 abilities, 8 relics, 7 worker specs, 4 nations,
│                              #   7 heroes, 5 AI profiles, 9 weather/seasons, 5 events, 3 capture sites,
│                              #   1 authored map, 10 map archetype configs
├── scenes/                    # 23 scenes: menus, skirmish/network/dedicated matches, HUDs, overlays, showrooms
├── scripts/                   # 411 GDScript files
│   ├── ai/                    # Skirmish AI (planner/threat/counter-production/recovery), duel AI
│   ├── application/services/  # SkirmishWorld + worker/production/tech/age/combat/territory/hero/RPG/visibility/...
│   ├── core/                  # CollisionLayers
│   ├── domain/                # Pure rules: combat, commands, content, economy, entities, heroes, maps, nations,
│   │                          #   technology, territory, vision, world, chat, network
│   ├── entities/              # Scene-bound hero/skirmish entities, TestValleyMap
│   ├── infrastructure/        # GameSettings, KeyBindingService, AudioSettingsApplier, MatchSetupState, BuildInfo
│   ├── networking/            # Dedicated server/bridge/rooms, skirmish room sim/client/wire, legacy duel bridge
│   └── presentation/          # Camera, selection, input, shared HUDs, minimap, menus, settings, help, inspect,
│                              #   network match, tutorial, accessibility cues, content models, VFX, audio, fog
├── tests/                     # 355 headless suites (217 unit + 138 integration) + 5 multiplayer E2E shell runners
├── tools/                     # Validator, balance/perf tools, screenshots, dedicated server, export_*.sh,
│                              #   release_manifest.sh, release_smoke.sh, run_fast_checks.sh
├── .github/workflows/         # ci.yml (fast gate + manual release smoke), release.yml (artifacts + checksums + smoke)
├── build/                     # Git-ignored export artifacts, manifest and logs
├── docs/                      # Design, technical, networking, testing, release, checklist, limitations, changelog,
│                              #   artifacts, credits, scorecard, contracts, ADRs, integration notes
└── AGENTS.md                  # Project-wide engineering rules and design baseline
```

Dependency direction is **Presentation → Application → Domain**. `docs/CODEBASE_MAP.md` is generated and may lag the tree.

## Validation commands

```bash
# Import / parse check (headless, refreshes class cache)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# Local fast gate: import, validator, fast unit subset, shared-HUD parity, hygiene LAST
bash tools/run_fast_checks.sh

# Targeted suites (comma-separated res:// paths)
SUITES="res://tests/unit/test_release_config.gd,res://tests/unit/test_main_menu.gd" \
  timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
# Single failing method rerun (exact name or suffix, comma-separated)
SUITES="res://tests/unit/test_release_config.gd" TEST_FILTER="test_release_manifest_script_is_executable_and_checksum_ready" \
  timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd

# Full headless unit + integration suite (release gate; 355 suites at HEAD; not re-run in docs pass)
timeout 600 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd

# Content validator
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd

# Export + checksums + packaged smoke
tools/export_all.sh && tools/release_manifest.sh && SMOKE_REBUILD=0 tools/release_smoke.sh

# Real multi-process ENet tests
bash tests/multiplayer/run_dedicated_server_test.sh
bash tests/multiplayer/run_dedicated_reconnect_test.sh
bash tests/multiplayer/run_chat_network_test.sh
bash tests/multiplayer/run_skirmish_room_test.sh
bash tests/multiplayer/run_network_skirmish_match_test.sh
```

**Test rule (AGENTS.md §0.2/§15.3):** use targeted tests; when a failure appears, rerun **only the failing test / test method** (via `TEST_FILTER`), never the whole batch or already-passing suites. Run `test_code_hygiene.gd` last after code edits. Do not assume the full suite is green — read [docs/TESTING.md](docs/TESTING.md) for exact status caveats and the manual checklist.

## Known limitations

- **Platforms:** Linux x86_64 client + dedicated server exported and smoke-tested headless. `build/Bannerfall.exe` exported with the official Windows template but **not run locally** (no Wine/Windows host); `.github/workflows/release.yml` has an advisory `windows-latest` smoke job that is itself untested until its first green run. No macOS/console preset, installer, code signing, notarization or auto-updater.
- **Windows metadata:** `application/modify_resources=false` (deterministic export without `rcedit`), so `.exe` icon/version resources are not embedded; see [`docs/RELEASE.md`](docs/RELEASE.md).
- **Build stamp:** exported binaries report commit `dev` unless `BANNERFALL_BUILD_COMMIT` is set at runtime (no `.git` ships with builds).
- **Templates/export:** require official Godot **4.8-stable** templates in `~/.local/share/godot/export_templates/4.8.stable/`; missing templates exit 3 with install help and only a PCK/project fallback smoke (exit 3).
- **Headless exit warning:** headless client runs log `WARNING: 2 ObjectDB instances were leaked at exit`; known, warnings counted, errors fail smoke.
- **Hero RPG:** remaining multi-relic snapshot, network relic pickup visuals, morale aura resolver wire and 2-client relic E2E.
- **Command layer:** live locally and over the 38-action network codec; remaining gaps are server formation-preference replication, worker queued orders waiting until idle, AI not using command orders; repair/cancel lifecycle is live with manual gate control/unit repair absent and network display residuals (upgrade-in-progress/crew/remaining HP, approximate production preview, definition-cost construction refund preview, cancel_upgrade tile hidden in network HUD).
- **Networking:** LAN-appropriate only — no accounts/auth/encryption/matchmaking/NAT/admin; `0xA7` snapshot details cover cargo/garrison/passive/queue/rally but network relic visuals, hero cooldown/mana + Field internals, mixed queue badges, server formation preference, non-building passive rows and lifecycle display residuals remain; 8-seat soak open (see [`docs/NETWORKING.md`](docs/NETWORKING.md)).
- **Balance:** fresh 4× full batch after `66650da` is **5/5 PASS** (Feudal 14/14 3:10, Castle 12/14 6:19, Imperial 10/14 9:12, match end 5/5 11:37, snowball + unit efficiency 0 outliers); **honest caveat:** all 5 finishes are AI `request_resign` concessions, not elimination (FFA/2v2 first-resign rule is a lead follow-up); other 9 archetypes/sea-island, transport/garrison/command-layer AI usage and all 22 tech end-to-end effects untested.
- **Performance:** PERF-4X cleared the scene spike and 8p net frame-build failures; residual 8p max 34.485 ms (~1.2 ms over 33.3), route-mask prewarm 65–240 ms, cold map prewarm 3.30 s > 2 s target, gate ignores scene/net rows.
- **Testing/CI:** CI and release workflows exist but hosted runs are not verified in repo records; full-suite green not demonstrated at HEAD (355 suites); fresh balance PASS published (clean-worktree batch after `66650da`) with resign caveat; fixture sweep follow-up queued.
- Full categorized list: [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md).

## Documentation

- [`AGENTS.md`](AGENTS.md) — project-wide source of truth
- [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md) — current rules/content/modes vs. planned baseline
- [`docs/TECHNICAL_DESIGN.md`](docs/TECHNICAL_DESIGN.md) — layers, modules, skirmish/network data flow, scenes, data, collision layers
- [`docs/NETWORKING.md`](docs/NETWORKING.md) — dedicated server, skirmish/duel room protocols, authority, validation, reconnect/chat, limitations
- [`docs/DEDICATED_SERVER.md`](docs/DEDICATED_SERVER.md) — headless dedicated server launch, browser/lobby, protocol details
- [`docs/RELEASE.md`](docs/RELEASE.md) — presets, templates, commands, smoke test, versioning, platform matrix, signing decision
- [`docs/RELEASE_ARTIFACTS.md`](docs/RELEASE_ARTIFACTS.md) — artifact manifest, checksums, CI release workflow, verification, rollback
- [`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md) — pre-release gate checklist + sign-off log
- [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md) — categorized known gaps at HEAD `d3eca32`
- [`docs/CHANGELOG.md`](docs/CHANGELOG.md) — versioning/changelog policy + waves by commit
- [`docs/TESTING.md`](docs/TESTING.md) — commands, test rule, CI, coverage, status caveats, manual checklist
- [`docs/PROJECT_SCORECARD.md`](docs/PROJECT_SCORECARD.md) / [`docs/NEXT_TODO.md`](docs/NEXT_TODO.md) — 40-category rubric (91.4/100, Rev 61; weighted 91.38) and queue
- [`docs/ASSET_CREDITS.md`](docs/ASSET_CREDITS.md) — asset status/license register (no third-party assets)
- [`docs/integration/release_readiness.md`](docs/integration/release_readiness.md) — release engineering audit/verification evidence
- [`docs/CODEBASE_MAP.md`](docs/CODEBASE_MAP.md) — generated scene/script/data map (may lag)
- [`docs/adr/`](docs/adr/) — architecture decision records (0001–0006)
- [`docs/integration/`](docs/integration/) — per-agent wiring notes and historical records
