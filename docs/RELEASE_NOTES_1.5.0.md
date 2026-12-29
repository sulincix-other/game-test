# Wars of Zurna 1.5.0 — Release Notes

**Release date:** 2026-12-30 · **Version:** `1.5.0` (SemVer minor, build label `release`, menu stamp `RELEASE  ·  v1.5.0`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game: build a settlement from a minimal Town Center foothold, gather and manage an economy, raise counter-based armies, capture territory sites, and directly control a nation hero in third-person hero mode. It is a Skirmish-only product (local **Skirmish** plus dedicated-server **2–8 seat skirmish rooms** in **Multiplayer**) built with typed GDScript, low-poly medieval-fantasy procedural art/audio and no third-party assets/addons.

## What is new in 1.5.0

### Walls and gates: conversion that works on real wall lines

- **Any two adjacent completed walls of the same tier** on one straight line can now be converted into a **4.4×2.2 gate**. Walls that touch or slightly overlap (as produced by dragging a wall line) count as neighbours; walls stacked on top of each other (<40% offset) are ignored; interior pairs are preferred over line ends.
- Fixes two bugs that blocked conversion: short 2–3 wall lines always failed with `wall_endpoint`, and dragged lines (evenly spaced, e.g. 1.825 m) failed the old exact 2.2 m neighbour check.
- The same gate-pair rule (`WallLinePlanner.collect_gate_pair_candidates`) drives both the server and the network HUD, so online players see the same gate option as the server accepts.
- Wooden walls have no gate yet (a wooden gate model is needed).

### Upgrade-only buildings and new conversions

- **Workers build only base tiers.** Advanced structures are reached by upgrading an existing building in place:
  - **Stone Wall → Reinforced Wall (Castle) → Great Wall (Imperial)** — every tier keeps its gate and tower conversion options.
  - **Barracks (any tier) → Command Post** (Castle Age, 900 HP): trains every Elite Barracks unit plus 7 command units. Cost is the remaining tier path — from Barracks 270 wood / 105 stone / 50 gold, 56 s; from Veteran 200/80/50, 42 s; from Elite 100/25/25.
  - **Workshop → Siege Foundry.**
  - **Blacksmith → Forgehold** (Ironvale only, Feudal Age; other nations see `nation_locked`).
  - **Blacksmith → Grand Armory** (Castle Age, every nation; 90 wood / 20 stone / 20 gold, 20 s instead of a fresh 110/25/20, 24 s; trains Foot Knight / Legionnaire).
  - The **Watchtower** remains a buildable base tower.
- Converted buildings keep their lineage: prerequisites, age requirements and research hosting still count the original building family.
- Conversions that grow the footprint (2.2 → 3.3 m) are checked when requested and again on completion; blocked upgrades are rejected with `upgrade_blocked` (a mid-upgrade block cancels and refunds), and units are pushed out safely.
- HUD: the build bar no longer lists Command Post / Siege Foundry; clear disabled reasons (`upgrade_blocked`, `nation_locked`, `not_buildable`); Inspect shows an "upgrade from" line; online players no longer see other nations' upgrades.
- One Blacksmith can take one conversion — Ironvale needs a second Blacksmith to have both Forgehold and Grand Armory.

### Movement: no more units stuck on building edges

- Units and workers no longer get stuck against buildings, walls, gates or construction sites. The push-out margin now matches the movement radius exactly (no per-tick teleporting or wiped routes), and route waypoints are relaxed around every solid land obstacle while bridge decks, final targets and narrow corridors are preserved.
- Example probes: a route around a rotated house corner now completes (previously stuck ~2.9 m short); a route along a wall line completes.

### Visible cannon and artillery shots

- Bombard, Cannon Galleon, Mangonel, Trebuchet, Scorpion, Ballista Galleon and Fire Thrower now fire visible projectiles (previously none appeared).
- Projectiles use distinct profiles — dark cast-iron cannonballs, stones, bolts, fireballs, magic and arrows — launched from muzzle height with a lobbed arc; effect pooling is kept.

### Smoother AI: no more decision CPU spikes

- AI unit orders now go through an order gate: at most one long route plan per AI per tick, queued fairly (latest order per unit wins, duplicate moves skipped, attack/stop cancels queued moves). AI thinking is spread across ticks (threat → core economy/hero → optional spending → attack), and failed building-placement searches are retried at most every 5 s.
- Measured per-AI tick time over 600 game seconds (before → after):

| Match | Max | p99 | Avg |
|---|---|---|---|
| 2 players | 71.6 → 23.5 ms | 17.3 → 7.7 ms | 2.15 → 1.31 ms |
| 4 players | 134.0 → 78.7 ms | 48.3 → 16.8 ms | 4.35 → 2.25 ms |
| 8 players | 182.0 → 118.3 ms | 52.8 → 21.0 ms | 6.58 → 3.25 ms |
| 1000v1000 order handling (25 s) | 5509 → 161 ms | — | 110 → 19.3 ms |

- AI behavior stays deterministic (same seed → same match state). Trade-off: a large retreat (20 units) is fully ordered over ~0.7 s instead of instantly.
- The AI now uses the new conversions: Barracks → Command Post, Workshop → Siege Foundry, Blacksmith → Forgehold / Grand Armory (Ironvale builds Forgehold first, then converts a second Blacksmith).

### Worker menu and sheep

- **One Worker tab** (Build stays separate): Plant Sapling → Carry Sheep (`C`) → Dismantle (`Del`) → Repair → 7 specializations → Drill, with a pager when entries overflow and new distinct icons (sprout, worker with sheep, hammer breaking a plank, wrench + hammer, worker → sword, pickaxe, sickle + wheat, hammer + bricks, axe + log, rod + fish, coin bag, book + quill).
- **Sheep carry fixed:** press `C` (rebindable) and left-click a sheep — the nearest selected Worker carries it. Right-click on a sheep slaughters it, both locally and online. Sheep can no longer be moved or stopped directly and are not added to army selections by box/Shift selection.
- Network command allowlist is now **38 actions** (`move_livestock` / `stop_livestock` removed).

### Fixes

- Ambient effects no longer raise a signal-arity error when buildings upgrade in matches with 4+ players.

## Builds and assets

The GitHub Release for `v1.5.0` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages target `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed `WarsOfZurna.apk` when release keystore secrets are configured), arm64-v8a + x86_64
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.5.0`)

Release metadata (version strings in `project.godot`, export presets, main-menu stamp `RELEASE  ·  v1.5.0`) is updated in the version-bump commit.

## Known limitations

The authoritative list is [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); highlights for this release:

- **Walls/buildings:** wooden walls have no gate (model needed); one Blacksmith takes only one conversion; footprint-growing conversions can be rejected with `upgrade_blocked` when space is tight, and the network HUD does not pre-check the bigger footprint (the server decides).
- **Sheep:** carried sheep are not auto-delivered to a pen — the Worker sets them down on arrival/stop.
- **AI performance:** a single long navigation route search can still take up to ~117 ms on 8-player maps, and the 1000v1000 threat check is ~44 ms; the AI still does not build walls.
- **Performance target still open:** 1000v1000 X11 GUI remains around 8.5 FPS — not the requested 60 FPS; optimization continues under the strict full-3D/animation rule.
- **Unchanged from 1.4.0:** enemy health bars combat-only filtering, network per-seat hero selection, network demolition percent/ETA, online lobby icon pass, two grandfathered large facades, and the distribution boundaries (unsigned desktop binaries, debug Android APK, LAN/self-hosted trust model, Windows interactive runtime unverified locally).

## Verification summary

- Full suite `tests/run_tests.gd`: **79 suites / 703 tests / 703 passed / 0 failed / 18,724 assertions PASS**.
- New/updated targeted suites PASS: `test_wall_gate_conversion_world` (5), `test_building_upgrade_paths` (7), `test_building_edge_navigation` (9), `test_cannon_models`, `test_cannon_models_vfx`, `test_ai_decision_budget`, `test_ai_conversion_upgrades`, `test_worker_menu_merge` (5), `test_sheep_carry_command` (5), updated codec tests (38 actions).
- Content validator: **PASSED** — 226 `.tres`, 9 registry maps / 182 entries, 0 errors / 0 warnings.
- Code hygiene (last): **4/4 PASS**.
- Release-specific validation: version strings across `project.godot`, `export_presets.cfg`, `BuildInfo`, main-menu scene; `git diff --check` clean; `docs/CODEBASE_MAP.md` regenerated (`2bb2869-rev95`) and `--check` clean.
- Screenshots inspected: `/tmp/opencode/cannon_models_render.png`, `/tmp/opencode/cannon_vfx_render.png`, `/tmp/opencode/worker_menu/worker_tab_p1.png`, `worker_tab_world_p1.png`, `worker_tab_overflow_p1.png`, `worker_tab_overflow_p2.png`.
- AI timing probe: `tools/bench_ai_decisions.gd` (600 game-seconds, seed 4242; details in `docs/performance/post_1_3_0_optimization.md`).
- Hosted release: `.github/workflows/release.yml` auto-tag/release `v1.5.0` + CI + Pages + advisory Windows smoke result is recorded in `docs/integration/github_release_pages.md` and `RELEASE_CHECKLIST.md` after push.
