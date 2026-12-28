# Wars of Zurna

Competitive multiplayer **hybrid RTS + hero action** game built with Godot 4.8 and typed GDScript. The visual direction is low-poly medieval fantasy with procedural/primitive placeholder assets and no third-party art/addons.

> **Status — Wars of Zurna 1.0.0 (`release`, menu stamp `RELEASE  ·  v1.0.0`):** committed baseline HEAD `b9aa354`, scorecard **Rev 67 — 92.8 / 100** across **40 categories** (weighted 92.75; [`docs/PROJECT_SCORECARD.md`](docs/PROJECT_SCORECARD.md); queue: [`docs/NEXT_TODO.md`](docs/NEXT_TODO.md)). **1.0.0 is a Skirmish-only product:** local **Skirmish vs AI** plus **Multiplayer** dedicated-server skirmish rooms (2–8 seats) via server browser → 8-slot lobby → networked skirmish match sharing the single-player HUD. **Legacy 1v1 duel mode/rooms and their legacy HUD/input/bridge code are removed** in the 1.0.0 productization wave (user request; no duel entry in menu/browser). Matches are **unlimited** (no time limit or countdown): win by destroying the enemy Town Center, being first to strictly reach the territory score target, or sudden death after a tie at the target. **Live in 1.0.0:** hero RPG (XP/levels 1–10, 8 relic pickups/effects/drop/AI, local 3D beacons + minimap blips, network relic sync), 10 map archetypes × 5 sizes, 69 units, 46 buildings (40 base incl. 4 gates + 6 tier variants), 22 technologies, 4 ages, 16 abilities, 7 worker specs, 7 heroes, 4 nations, 3 capture sites, building tiers, transport ships, field-aura economy/passive income, 1×1-tile walls/gates, garrison alarm, **repair/cancel/refund lifecycle** (server-authoritative cancel construction/production/research/upgrade refund-once, worker building repair, HUD tiles/feedback; **38 network actions**), **wired RTS command layer** (`R` attack-move, `P` patrol, Shift order queue + strip, formations, `X` stop, under-attack alerts), **network parity** (`0xA7` upgrade/repair/production/cargo/garrison/passive/queue/rally details, own hero cooldowns, `0xA8` fog-filtered relic pickups, research mask, shared-HUD parity), **host kick/transfer + dedicated ops** (in-process drain, metrics, bounded audit ring, optional redacted rotating log), hardened validation/rate limits/constant-time reconnect tokens, deterministic **8-seat soak**, **loss/resync** and **38-action codec fuzz** coverage, route connectivity/mask prewarm optimizations + scene/net perf gates, guided 10-step tutorial, accessibility/gamepad menus, measured procedural audio. **Balance:** fresh 4× batch after `66650da` is **5/5 PASS** (Feudal 14/14 median 3:10, Castle 12/14 median 6:19, Imperial 10/14 median 9:12, match end 5/5 median 11:37, unit efficiency 69/66 pool/median 0.3148/0 outliers) with the honest caveat that **all 5 finishes are AI `request_resign` concessions** (FFA/2v2 first-resign policy caveat; committed AI profile/difficulty selector absent, active AI/UI worktree changes are not part of 1.0.0) and other 9 archetypes/transport/garrison/command-layer AI/all 22 tech end-to-end effects are untested. **Release posture:** Linux x86_64 client + dedicated server primary target (clean-clone export/packaged smoke evidence is historical `5aa0160`, not rerun at `b9aa354`); Windows x86_64 is an **unsigned portable export, runtime-unverified** (no Wine/Windows host; advisory CI job untested); unsigned portable release bundle only (no installer/signing/notarization/auto-updater/crash reporter/storefront); hosted CI runs unverified; full-suite green at HEAD not demonstrated. See [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md) for the cleaned authoritative limitation/product-boundary list and [`docs/RELEASE_NOTES_1.0.0.md`](docs/RELEASE_NOTES_1.0.0.md) for the 1.0.0 summary.

## Overview

Wars of Zurna combines direct hero control with hybrid RTS group orders, player-built forward settlements, a resource economy, territory control and counter-based combat. The design baseline lives in [`AGENTS.md`](AGENTS.md) §1 and [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md).

What works in 1.0.0:

- **Main menu** (`scenes/menus/main_menu.tscn`): **Skirmish vs AI** (→ Nation Select / Game Setup) and **Multiplayer** (→ server browser + skirmish lobby), Help Codex, Settings, Quit, CLI `--gallery`. Removed entries stay removed; legacy 1v1 duel mode is removed for 1.0.0.
- **Skirmish vs AI** (`scenes/match/skirmish_match.tscn`): 4 nations, 4 ages (Feudal 250 food/45 s; Castle 70 gold + 150 food/32 s; Imperial 75 gold + 185 food/25 s), 22 technologies, 69 units, 46 buildings, 3 territory capture sites, 16 abilities (7 hero skills + 9 shared), 8 relics, 7 worker specializations, 7 heroes, 5 AI profiles in data, 9 weather/seasons + 5 events in data, 10 map archetypes × 5 sizes, 1 authored map. Starts with Town Center, 2 Workers, 1 Militia and nation hero. Hero mode (`T`), hero skills, paid Town Center recall, hero XP/levels/relics, repair/cancel/refund lifecycle, command layer, stances/counters, walls/gates, naval, transport ship embark/land, conversion, livestock/fishing/fields/trade, passive income conditions, Fog of War/auto-attack, starting age, guided tutorial, Pause/Help/Inspect/Settings, visual/UX polish (`docs/integration/visual_fix_world_hud.md`, `visual_fix_ui.md`, `visual_regression_fix.md`).
- **Multiplayer skirmish (dedicated server):** 2–8 seats, teams, AI/open/closed seats, nations, map size/type/seed, starting age, fog, heroes, territory score target, lobby chat, ready-up, reconnect/resume + AI takeover, forfeit, in-place rematch ready flow, server browser search/mode filter/live counts/Clear/Quick Match, lobby map-type detail/1280×720 fit, host-only Kick/Transfer for waiting/finished rooms. `scenes/match/network_skirmish_match.tscn` uses the **same** `scenes/ui/skirmish_hud.tscn` as local skirmish, with networked HUD parity for cargo/garrison/passive/queue/rally/research/progression/cooldowns/relic beacons/alerts and lifecycle tiles/cancel previews (`docs/integration/network_match.md`, `skirmish_rooms.md`, `network_parity.md`, `network_parity_followup.md`, `dedicated_ops_security.md`).
- **Dedicated server** (`scenes/server/dedicated_server.tscn`): headless multi-room ENet server (default port 7000/UDP) hosting **skirmish rooms** (2–8 seats); exported as `build/WarsOfZurnaServer.x86_64` (clean-clone export/checksum/smoke verified historically at `5aa0160`; rerun per `docs/RELEASE_CHECKLIST.md`). Host moderation (kick/transfer waiting/finished), drain API, bounded metrics/audit ring, optional redacted size-rotated log; security hardening (per-category rate limiter, strict parsers/sanitizers, 60/s skirmish-ack limit, 38-action codec fuzz, `test_security_fuzz.gd`, deterministic 8-seat soak/loss-resync suites; `docs/DEDICATED_SERVER.md`, `docs/SECURITY_THREAT_MODEL.md`).
- **Settings & accessibility** (`scenes/ui/settings_overlay.tscn`): 21 persisted `GameSettings` keys, **42 managed/rebindable InputMap actions** saved to `user://keybinds.cfg`, colorblind-safe world cues/team shapes, gamepad menu navigation/hints, live text-size scaling across menus/overlays/lobby/HUD/server browser, guided tutorial 48×44 gamepad controls with hidden-panel input guard. No screen reader/virtual keyboard (`docs/integration/accessibility_settings.md`, `accessibility_world_gamepad.md`).
- **Content gallery / review scenes** (`scenes/bootstrap/`): 126 procedural primitive-only models; no external art.

## Requirements

- **Godot 4.8 stable** — verified with `Godot 4.8.stable.official.6b1d9928d` at `/home/a/test/Godot_v4.8-stable_linux.x86_64` on Linux.
- Renderer: **GL Compatibility** (OpenGL). 1600×900 base viewport, physics 30 ticks/s.
- No addons/plugins/external asset packages: geometry, materials and audio are procedural/in-project; `assets/` holds only self-authored SVG cursor icons (`assets/ui/cursors/`). No third-party assets (`docs/ASSET_CREDITS.md`).
- Release exports need the official **Godot 4.8-stable export templates** under `~/.local/share/godot/export_templates/4.8.stable/` (other versions such as 4.1.3 are ignored). See [`docs/RELEASE.md`](docs/RELEASE.md).
- Desktop target: Linux x86_64 primary (exported and smoke-tested historically at `5aa0160`); Windows x86_64 client exported as unsigned portable `.exe` but **runtime-unverified** (not executed on this host, no Wine); macOS and consoles are out of scope.

## Quick start

Last clean-checkout verification: 2026-12-28 on a fresh clone of historical `5aa0160` under `/tmp/opencode/release_artifacts/clean_checkout` (no `.godot/` or `build/`); exact evidence in [`docs/integration/release_readiness.md`](docs/integration/release_readiness.md). **Not repeated at 1.0.0 HEAD `b9aa354`** in this release-docs pass — rerun per [`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md) before tagging `v1.0.0`:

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

# 5. Headless dedicated server for Multiplayer skirmish rooms (developer/ops tooling)
tools/start_dedicated_server.sh 7000 16

# 6. Content gallery
"$GODOT" --path . -- --gallery

# 7. Export release builds, write checksums/manifest and run packaged smoke (needs 4.8 templates)
tools/export_all.sh          # -> build/WarsOfZurna.x86_64, build/WarsOfZurna.exe, build/WarsOfZurnaServer.x86_64
tools/release_manifest.sh    # -> build/release/SHA256SUMS + build/release/BUILD_INFO.txt (version 1.0.0, label release)
tools/release_smoke.sh       # boots exported Linux client (menu + skirmish) and dedicated server headless
```

- **Multiplayer flow:** start the dedicated server, launch the game, click **Multiplayer**, connect to `127.0.0.1:7000`, create/join a **Skirmish Room**, configure the 8-slot lobby, ready up and start. The lobby hands off to `scenes/match/network_skirmish_match.tscn` with the shared HUD. LAN/self-hosted only (no accounts/auth/TLS/NAT traversal); do not expose the UDP port to the untrusted internet without firewall/VPN.
- Main scene: `res://scenes/menus/main_menu.tscn`. Top-bar label shows the `BuildInfo` version stamp (`RELEASE  ·  v1.0.0`; commit from `WARS_OF_ZURNA_BUILD_COMMIT` or git when present; exported builds without `.git`/env report `dev`).
- Dedicated server details: [`docs/DEDICATED_SERVER.md`](docs/DEDICATED_SERVER.md); networking authority/validation/RPC contracts: [`docs/NETWORKING.md`](docs/NETWORKING.md) (some residual parity lines predate NET-PARITY-2; see `KNOWN_LIMITATIONS.md`). `--host`/`--join` are rejected; `--port` is valid only with `--dedicated-server`.
- Exported dedicated server: `./build/WarsOfZurnaServer.x86_64 --headless -- --port=7000 --max-rooms=16 [--max-players=8] [--ready-file=/tmp/ready] [--log-file=/tmp/wars_of_zurna.log] [--verbose]`.

## Export & release

| Command | Result |
|---|---|
| `tools/export_linux.sh` | `build/WarsOfZurna.x86_64` (embedded PCK) |
| `tools/export_windows.sh` | `build/WarsOfZurna.exe` (embedded PCK, x86_64; unsigned portable, runtime-unverified) |
| `tools/export_dedicated_server.sh` | `build/WarsOfZurnaServer.x86_64` (headless dedicated server) |
| `tools/export_all.sh [linux] [windows] [server]` | All or selected artifacts, with sizes |
| `tools/release_manifest.sh` | `build/release/SHA256SUMS` + `build/release/BUILD_INFO.txt` (version 1.0.0, label `release`, unsigned-portable note) |
| `tools/release_smoke.sh` | Re-exports Linux client + server, boots exported client menu/skirmish and server headless; PCK fallback exits 3 if 4.8 templates missing. `SMOKE_REBUILD=0` reuses existing Linux binaries. |

- `export_presets.cfg` defines `Linux Client`, `Windows Client`, `Linux Dedicated Server`; `tests/`, `docs/`, `tools/`, `source_archives/`, `*.md`, `AGENTS.md`, `export_presets.cfg` are excluded from packages. Windows preset carries `file_version`/`product_version="1.0.0.0"` but `application/modify_resources=false` so icon/version resources are not embedded.
- Outputs go to git-ignored `build/` with logs in `build/logs/`. Override `GODOT_BIN` or `PROJECT_DIR` when needed.
- **1.0.0 distribution decision:** unsigned portable release bundle (standalone binaries + checksums + manifest); **no installer, code signing, notarization, auto-updater, crash reporter or storefront publishing**. This is a deliberate product decision with a post-1.0 roadmap in [`docs/RELEASE_ARTIFACTS.md`](docs/RELEASE_ARTIFACTS.md) §4.
- **CI/CD:** `.github/workflows/ci.yml` runs the fast gate (`tools/run_fast_checks.sh`: import, validator, fast unit subset, shared-HUD parity, hygiene last) on push/PR and offers a manual Linux release-smoke job. `.github/workflows/release.yml` (manual dispatch or `v*` tag) exports Linux + Windows + server artifacts with pinned Godot 4.8 templates, writes/verifies checksums, runs packaged Linux/server smoke, uploads `wars-of-zurna-release` artifacts + logs (14-day retention, not permanent publishing), and has an advisory `windows-latest` runtime smoke job (`continue-on-error`, no recorded hosted pass). Hosted GitHub runs are **unverified** in repo records.
- Full template install, exit codes, versioning/changelog policy, Windows metadata, platform matrix, packaging decision, rollback: [`docs/RELEASE.md`](docs/RELEASE.md), [`docs/RELEASE_ARTIFACTS.md`](docs/RELEASE_ARTIFACTS.md), [`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md), [`docs/RELEASE_NOTES_1.0.0.md`](docs/RELEASE_NOTES_1.0.0.md); historical notes: [`docs/integration/release_export.md`](docs/integration/release_export.md).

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

- **Skirmish vs AI (local, authoritative `SkirmishWorld`):** 4 nations, Game Setup (10 map archetypes, 5 sizes, seed, starting age, Fog of War, starts explored, Auto-attack), 4 ages, 22 techs, 69 units, 46 buildings (incl. 6 tier variants, 4 gates) with prerequisite graph and tier upgrades, 7 worker specs, 16 abilities, 8 relics + hero XP/levels 1–10, 3 territory sites, 5 AI profiles in data, 9 weather/seasons + 5 events in data, resources wood/stone/gold/food (+iron/mana), conditioned passive income/field aura, gathering/farming/hunting/fishing/livestock/trade, 1×1-tile walls/gates with continuous wall lines, transport ship embark/land, garrison alarm, conversion, naval, stances/auto-retaliation, **wired command layer** (attack-move, patrol, Shift order queue + queue strip, formations, under-attack alerts), hero mode/skills/paid recall, fog/auto-attack, unlimited matches, surrender, rich result overlay, rematch, guided tutorial, pause/settings/help/inspect.
- **Dedicated-server Multiplayer skirmish (2–8 seats, Skirmish-only product):** browser (search/mode filter/counts/Clear/Quick Match) → 8-slot lobby (host settings, Kick/Transfer for waiting/finished rooms, chat, ready-up) → networked match with shared HUD; fog-filtered compact delta/keyframe snapshots (chunk cap 1064 B; 2p keyframe 524 B/delta 232 B, 8p 716/236 B, 112-entity stress 1168 B across 3 chunks, NET-PARITY-2 worst-case synthetic 680/388 B within caps), **38-action** command allowlist with request IDs/rate limits, optional `0xA7` detail section (cargo, garrison, passive income, order queue, rally, upgrading/repair/production entries), own-viewer hero cooldowns, `0xA8` fog-filtered relic pickups, `researched_mask`, hero RPG wire flag/events, owner-only `under_attack_alert` event, network HUD parity incl. lifecycle previews/tiles, chat relay, reconnect/resume + AI takeover, forfeit, in-place rematch ready flow. Legacy 1v1 duel mode/rooms are removed for 1.0.0.
- **Dedicated server ops/security:** headless multi-room server, optional redacted rotating event log, bounded metrics/audit ring, in-process drain, host moderation, per-category rate limiting/ACK gate, strict canonical parsers/sanitizers, constant-time reconnect-token compare/expiry cleanup; LAN/trusted-community trust model only.
- **Presentation/content:** 10 procedural map archetypes × 5 sizes (duel 144×132 … huge 352×324), procedural low-poly models (126 keys), animation/VFX, local relic pickup beacons + minimap blips, Farm/Mill 8 m aura rings, wall/gate and tier visual differentiation, synthesized 43-cue audio catalog/matrix/rate limits + music/ambience, RTS camera, selection, minimap pings, 3D map preview, guided tutorial panel, live inspect passive-income/effective-HP fields.
- **Release/export:** three presets, export/smoke scripts, `tools/release_manifest.sh`, `BuildInfo` (v1.0.0, label `release`), `test_release_config.gd`, product docs `RELEASE*.md`/`RELEASE_NOTES_1.0.0.md`/`KNOWN_LIMITATIONS.md`/`CHANGELOG.md`, CI + release workflows.

Not implemented / known gaps — authoritative cleaned list in [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md):

- **Gameplay:** manual gate control/unit repair absent; worker/economy QoL residuals (depleted-node auto-retarget, idle-worker notices, full task-cancel UX, builder UI polish, farm reseed, fish/trade/livestock polish); command-layer residuals (server formation preference not replicated, queued worker waits for idle, committed AI lacks command-layer use, follow/retreat/hold partial); Hero RPG/hero residuals (primary-relic-only ownership replication, morale aura resolver, mounted model mesh swap/aimed ground skill polish, no hero skill mana costs or mana bar); committed AI profile/difficulty selector absent (active AI wave uncommitted); weather/event VFX unwired; some result rows `—`, no start countdown/score graph, no network hero-skill aim reticle.
- **Balance/AI:** fresh 4× batch after `66650da` **5/5 PASS** (Feudal 14/14 3:10, Castle 12/14 6:19, Imperial 10/14 9:12, match end 5/5 11:37, snowball + unit efficiency 0 outliers), all finishes via AI `request_resign` concessions (not elimination; FFA/2v2 first-resign policy caveat); other 9 archetypes/sea-island, transport/garrison/command-layer AI, nation uniques and all 22 tech end-to-end effects untested; no freshness gate.
- **Networking/security/ops:** LAN/self-hosted only (no accounts/auth/TLS/encryption/matchmaking/NAT traversal/anti-cheat/per-IP limits/persistent bans/remote admin/log shipping); tokens in-memory bearer over unencrypted ENet; kick/transfer waiting/finished only; drain in-process; metrics/audit memory-only; optional log default-off; network parity residuals (placement cancel preview definition cost, Field internals, own-viewer cooldown only/no skill mana, full relic resend ≤16, primary-relic-only ownership, server formation preference, non-building passive rows, legacy resume mask, no prediction/fog shader); deterministic 8-seat soak is not real WAN/human soak; live match-to-lobby rematch return not wired; chat in-memory/no moderation.
- **Performance:** PERF-4X + route/mask/gate improvements pass 5/5 on artifact, residuals: 8p max tick 34.485 ms (~1.2 ms over 33.3), cold map prewarm 3.30 s > 2 s target, lazy-grid first-query sweep, 60k route cap, legacy full snapshot 49.5 KB diagnostic, no GPU profiling, perf gate opt-in not in workflows.
- **Accessibility/audio/testing/release:** no screen reader/virtual keyboard/in-match gamepad commands; 1280 minimum-text/contrast manual audit partial; audio has no human listening pass, tests headless logic/layout with no pixel-diff; full-suite green at committed HEAD `b9aa354` not demonstrated (366 suites before legacy-duel removal); hosted CI and Windows runtime unverified; clean-checkout export/smoke historical `5aa0160` not repeated; no installer/signing/notarization/auto-updater/crash reporter; macOS/consoles out of scope; `skirmish_world.gd`/`skirmish_hud.gd` large facades; `docs/CODEBASE_MAP.md` stale inventory; active AI/UI worktree work not part of 1.0.0.

## Project layout

```text
res://
├── project.godot              # Engine config, config/version="1.0.0", 44 InputMap entries, 1600x900, GL Compatibility, 30 Hz
├── export_presets.cfg         # Linux Client, Windows Client (1.0.0.0 metadata, modify_resources=false), Linux Dedicated Server
├── data/                      # 216 .tres: 69 units, 46 buildings (40 base incl. 4 gates + 6 tier variants),
│                              #   22 technologies, 4 ages, 16 abilities, 8 relics, 7 worker specs, 4 nations,
│                              #   7 heroes, 5 AI profiles, 9 weather/seasons, 5 events, 3 capture sites,
│                              #   1 authored map, 10 map archetype configs
├── scenes/                    # 23 scenes (baseline b9aa354; legacy duel scenes removed in 1.0.0 productization)
├── scripts/                   # 419 GDScript files (baseline b9aa354 before legacy-duel deletion; final count finalized at release commit)
│   ├── ai/                    # Skirmish AI (planner/threat/counter-production/recovery)
│   ├── application/services/  # SkirmishWorld + worker/production/tech/age/combat/territory/hero/RPG/visibility/...
│   ├── core/                  # CollisionLayers
│   ├── domain/                # Pure rules: combat, commands, content, economy, entities, heroes, maps, nations,
│   │                          #   technology, territory, vision, world, chat, network
│   ├── entities/              # Scene-bound skirmish entities, TestValleyMap
│   ├── infrastructure/        # GameSettings, KeyBindingService, AudioSettingsApplier, MatchSetupState, BuildInfo
│   ├── networking/            # Dedicated server/bridge/rooms, skirmish room sim/client/wire, ops/audit/log helpers
│   └── presentation/          # Camera, selection, input, shared HUDs, minimap, menus, settings, help, inspect,
│                              #   network match, tutorial, accessibility cues, content models, VFX, audio, fog
├── tests/                     # 366 headless suites (223 unit + 143 integration) at baseline b9aa354 + 5 multiplayer E2E runners
│                              #   (legacy-duel test files removed in 1.0.0 productization; final counts lower)
├── tools/                     # Validator, balance/perf tools, screenshots, dedicated server, export_*.sh,
│                              #   release_manifest.sh, release_smoke.sh, run_fast_checks.sh
├── .github/workflows/         # ci.yml (fast gate + manual release smoke), release.yml (artifacts + checksums + smoke)
├── build/                     # Git-ignored export artifacts, manifest and logs
├── docs/                      # Design, technical, networking, testing, release, release notes, checklist, limitations,
│                              #   changelog, artifacts, credits, scorecard, contracts, ADRs, integration notes
└── AGENTS.md                  # Project-wide engineering rules and design baseline
```

Dependency direction is **Presentation → Application → Domain**. `docs/CODEBASE_MAP.md` is a stale 2026-12-27 inventory (only its warning banner is current); use `docs/TECHNICAL_DESIGN.md`, `docs/GAME_DESIGN.md` and `docs/integration/*.md` for current structure.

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

# Full headless unit + integration suite (release gate; 366 committed suites at b9aa354 before legacy-duel deletion; not rerun in docs pass)
timeout 600 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd

# Content validator
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd

# Export + checksums + packaged smoke
tools/export_all.sh && tools/release_manifest.sh && SMOKE_REBUILD=0 tools/release_smoke.sh

# Real multi-process ENet tests (remaining skirmish/server runners; legacy-duel runners removed with duel wave)
bash tests/multiplayer/run_dedicated_server_test.sh
bash tests/multiplayer/run_dedicated_reconnect_test.sh
bash tests/multiplayer/run_chat_network_test.sh
bash tests/multiplayer/run_skirmish_room_test.sh
bash tests/multiplayer/run_network_skirmish_match_test.sh
```

**Test rule (AGENTS.md §0.2/§15.3):** use targeted tests; when a failure appears, rerun **only the failing test / test method** (via `TEST_FILTER`), never the whole batch or already-passing suites. Run `test_code_hygiene.gd` last after code edits. Do not assume the full suite is green — read [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md) and [docs/TESTING.md](docs/TESTING.md) for exact status caveats and the manual checklist.

## Known limitations

- **Product scope/platforms:** 1.0.0 is Skirmish-only (local Skirmish vs AI + 2–8 seat dedicated-server skirmish rooms; legacy 1v1 duel mode removed). Linux x86_64 client + dedicated server primary target (export/packaged smoke evidence historical `5aa0160`, not repeated at `b9aa354`). Windows `.exe` is unsigned portable, **runtime-unverified** (no Wine/Windows host; advisory CI job untested); no macOS/consoles.
- **Distribution:** unsigned portable release bundle only (binaries + `SHA256SUMS` + `BUILD_INFO.txt`); no installer, code signing, notarization, auto-updater, crash reporter or storefront publishing (deliberate 1.0.0 decision/post-1.0 roadmap). Windows preset metadata `1.0.0.0` is not embedded while `modify_resources=false`.
- **Build/export:** exported binaries report commit `dev` unless `WARS_OF_ZURNA_BUILD_COMMIT` is set at runtime; 4.8-stable templates required (missing templates exit 3 PCK fallback, not a packaged pass); headless boot logs the known `2 ObjectDB instances were leaked at exit` warning; `SMOKE_REBUILD=0` can reuse stale binaries; hosted CI workflows unverified.
- **Gameplay/AI/balance:** manual gate control/unit repair absent; worker/economy QoL and command-layer/Hero RPG residuals (see above); committed AI profile selector absent, counter/site/island-crossing/transport/garrison unproven; balance fully tested batch **5/5 PASS** but all finishes are AI resignation concessions (not elimination; FFA/2v2 first-resign policy caveat), other 9 archetypes/all 22 tech end-to-end untested.
- **Network/security/ops:** LAN/self-hosted only (no accounts/auth/TLS/matchmaking/NAT traversal/anti-cheat/per-IP limits/persistent bans/remote admin/log shipping); reconnect tokens in-memory bearer over unencrypted ENet; host kick/transfer waiting/finished only; drain in-process, metrics/audit memory-only, optional log default-off; residual parity limits (placement cancel preview definition cost, Field internals, own-viewer hero cooldown only/no skill mana, full relic resend ≤16, primary-relic-only ownership, server formation preference, non-building passive rows, legacy resume mask, no prediction/fog shader); deterministic 8-seat soak/loss-resync passed in-process, no real WAN/human 8-seat soak or long-duration leak profiling; live match-to-lobby rematch return not wired; chat in-memory/no moderation.
- **Performance/testing/architecture:** 8p max tick 34.485 ms (~1.2 ms over budget), cold map prewarm 3.30 s > 2 s target, lazy-grid first-query sweep, 60k route cap, legacy full snapshot diagnostic 49.5 KB, no GPU profiling, perf gate opt-in/not in workflows; full-suite green at HEAD not demonstrated (366 suites at baseline b9aa354 before legacy-duel deletion); no screen reader/virtual keyboard/in-match gamepad commands, 1280 text/contrast audit partial; audio no human listening pass; tests headless logic/layout, no pixel-diff; `skirmish_world.gd`/`skirmish_hud.gd` large facades; `docs/CODEBASE_MAP.md` stale inventory; active uncommitted AI/UI worktree work not part of 1.0.0.
- Full cleaned categorization, retired stale items and explicit non-goals/post-1.0 roadmap: [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md).

## Documentation

- [`AGENTS.md`](AGENTS.md) — project-wide source of truth
- [`docs/RELEASE_NOTES_1.0.0.md`](docs/RELEASE_NOTES_1.0.0.md) — 1.0.0 release summary (what ships, modes, controls, platforms, verification)
- [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md) — authoritative 1.0.0 limitations/product boundaries
- [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md) — current rules/content/modes vs. planned baseline (product status synced for 1.0.0; some deeper sections lag active waves)
- [`docs/TECHNICAL_DESIGN.md`](docs/TECHNICAL_DESIGN.md) — layers, modules, skirmish/network data flow, scenes, data, collision layers
- [`docs/NETWORKING.md`](docs/NETWORKING.md) — dedicated server, skirmish room protocol, authority, validation, reconnect/chat, limitations (some residual lines predate NET-PARITY-2 and duel removal)
- [`docs/DEDICATED_SERVER.md`](docs/DEDICATED_SERVER.md) — headless dedicated server launch, browser/lobby, protocol/ops details
- [`docs/RELEASE.md`](docs/RELEASE.md) — presets, templates, commands, smoke test, versioning, platform matrix, packaging decision
- [`docs/RELEASE_ARTIFACTS.md`](docs/RELEASE_ARTIFACTS.md) — artifact manifest, checksums, CI release workflow, verification, rollback
- [`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md) — pre-release gate checklist + sign-off log
- [`docs/CHANGELOG.md`](docs/CHANGELOG.md) — versioning/changelog policy, `[1.0.0]` release + historical waves by commit
- [`docs/TESTING.md`](docs/TESTING.md) — commands, test rule, CI, coverage, status caveats, manual checklist (version stamp/counts predate 1.0.0)
- [`docs/PROJECT_SCORECARD.md`](docs/PROJECT_SCORECARD.md) / [`docs/NEXT_TODO.md`](docs/NEXT_TODO.md) — 40-category rubric (92.8/100, Rev 67; weighted 92.75) and queue (lead-owned)
- [`docs/ASSET_CREDITS.md`](docs/ASSET_CREDITS.md) — asset status/license register (no third-party assets)
- [`docs/integration/release_readiness.md`](docs/integration/release_readiness.md) — historical release-engineering audit/verification evidence (`5aa0160`)
- [`docs/CODEBASE_MAP.md`](docs/CODEBASE_MAP.md) — generated scene/script/data map (stale 2026-12-27 inventory; warning banner current)
- [`docs/adr/`](docs/adr/) — architecture decision records (historical, 0001–0006)
- [`docs/integration/`](docs/integration/) — per-agent wiring notes and historical wave records
