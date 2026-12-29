# Testing — Wars of Zurna (Rev 94)

> **Test tree status (Rev 94, 2026-12-30):** full suite **79 suites / 703 tests / 703 passed / 0 failed / 18,724 assertions PASS** (`tests/run_tests.gd`). Rev 94 added 9 focused suites: `test_wall_gate_conversion_world` (5), `test_building_upgrade_paths` (7), `test_building_edge_navigation` (9), `test_cannon_models`, `test_cannon_models_vfx`, `test_ai_decision_budget`, `test_ai_conversion_upgrades`, `test_worker_menu_merge` (5), `test_sheep_carry_command` (5); updated `test_command_layer_codec` (38 actions), `test_ai_production_planning_diversity`, `test_free_wall_bridge_rules`, `test_wall_upgrade_economics`. Targeted runs PASS; validator 0 errors/0 warnings; hygiene 4/4. AI decision timing probe (not a suite): `tools/bench_ai_decisions.gd` (env `AI_BENCH_PLAYERS/SECONDS/SEED/HUMAN/MASS/LEGACY/ROUTE_PROBE`).

> **Test tree status (Rev 92, 2026-12-29):** active full suite = **70 suites / 655 tests / 17,296 assertions** (`tests/run_tests.gd`, PASS). Rev 92 added 15 focused suites: `test_ai_attack_retarget`, `test_ai_production_planning_diversity`, `test_ai_site_hold`, `test_building_unit_pushout`, `test_ditch_edge_navigation`, `test_hero_selection`, `test_local_skirmish_lobby`, `test_local_skirmish_match_wiring`, `test_map_forests`, `test_map_generation_modes`, `test_map_strategic_distinctness`, `test_sheep_owner_ribbon`, `test_ui_icon_ux`, `test_worker_demolition_ui`, `test_worker_demolition_world`; existing map/codec/menu/HUD/hero/AI suites were updated (codec 40 actions, map counts 15, hero picker, etc.). Validator **226 `.tres` 0 errors/0 warnings** (9 registry maps / 182 entries); code hygiene 4/4 (2 grandfathered facades: world 6,547 / HUD 1,197 lines). The table below is retained as the **Rev 85 core-suite historical snapshot**; current suites live under `tests/unit/` and `tests/integration/`. Active verification = `tests/run_tests.gd` + `tools/run_content_validation.gd` + `tests/unit/test_code_hygiene.gd` (LAST). Historical integration evidence stays in `docs/integration/*.md` (archival only).

Engine binary: `/home/a/test/Godot_v4.8-stable_linux.x86_64` (Godot `4.8.stable.official.6b1d9928d`).

## Policy

- Keep tests small, pure-logic, fast, and high-value. Do not add scene/UI/visual/screenshot fanout or duplicate data assertions (content data is checked by the validator).
- Run targeted suites only; on failure rerun **only** the failing method with `TEST_FILTER`.
- Run the content validator and `test_code_hygiene.gd` last after code edits.
- No automated pixel-diff, real-socket E2E, balance-loop, or perf gate is part of the default gate; manual X11 smoke / WebGL harness / export smoke scripts (`tools/export_all.sh`, `tools/release_smoke.sh`, `tools/webgl_bench.py`) are run when releasing or verifying a wave.
- Strict visual rule: performance work must preserve full 3D models and limb/pose animations — no 2D/billboard/static-impostor or animation-disabling shortcuts.

## Rev 85 core suite snapshot (historical; current full run = 70 suites / 655 tests)

| Suite | Tests | Covers |
|---|---:|---|
| `tests/unit/test_test_runner_filter.gd` | 3 | `SUITES`/`TEST_SUITES` CSV/alias/dedup and `TEST_FILTER` exact/suffix selection + summary |
| `tests/unit/test_combat_rules.gd` | 3 | Hero combat resource stats/validation, flat XZ distance |
| `tests/unit/test_counter_rules.gd` | 7 | Dynamic counter tag bonuses, hint text, counter-unit ranking |
| `tests/unit/test_order_rules.gd` | 8 | Attack-move acquisition/leash/resume, rally validation/slots/arrival |
| `tests/unit/test_order_queue.gd` | 6 | Order queue clamps, append/replace/insert/pop, Shift/full semantics, normalize rejections, JSON round-trip |
| `tests/unit/test_network_protocol.gd` | 3 | Per-peer command rate limiter sliding window, isolation, invalid input/sanitization |
| `tests/unit/test_command_layer_codec.gd` | 4 | 39-action allowlist, sanitize/normalize defaults, invalid payload rejection, intent builders |
| `tests/unit/test_security_fuzz.gd` | 8 | Deterministic negative/fuzz corpus: rate limiter categories, wire/snapshot/event/sanitizer/chat/name/room/config/transport guards |
| `tests/unit/test_harvest_logic.gd` | 8 | Harvest rules/yields, carcass/tree/berry stages, shared-hit credit, retarget/fish/ore rules |
| `tests/unit/test_route_planner.gd` | 6 | Deterministic grid A* routing, barriers, enclosed targets, nearest cell, naval domain |
| `tests/unit/test_castle_rules.gd` | 5 | Castle/Grand Castle definitions, 4.4×4.4 footprint, 57-unit train roster (49 shared + 8 nation uniques, excludes worker/naval), age/prereq/upgrade/attack rules, 220-resource counts |
| `tests/unit/test_free_build_snap.gd` | 6 | Free placement/no grid coordinates + full yaw, wall/gate/tower bidirectional snap descriptors, rotated footprint checks, network ghost advisory |
| `tests/unit/test_free_wall_bridge_rules.gd` | 11 | Free wall/bridge/ditch placement, construction-site blockers, wall passage rules, bridge rules, worker chain semantics, wooden-gate removal |
| `tests/unit/test_wall_upgrade_economics.gd` | 5 | `BuildingUpgradeRules` source overrides (wall→gate/watchtower/guard/bastion), exact cost/time/refund parity, gate pair upgrade rules, registry validation |
| `tests/unit/test_starting_resources.gd` | 6 | Starting resources multiplier 0x/0.5x/1x/5x/50x/500x default 1x validation/sanitization/scaling across GameSettings/MatchSetupState/world |
| `tests/unit/test_ai_strength_rules.gd` | 9 | AI backoff memory, no miner ping-pong, worker/army/house/farm/field/production scaling, age/tech progression, failed-wave cooldown, `BuildingUpgradeRules` costs, guarded castle plan |
| `tests/unit/test_hud_visual_anchors.gd` | 7 | Health bar anchor + `UnitSelectionRadiusRules` parity, `ModelScalePolicy` scales, hero-cam HUD state restore/compact layout rules |
| `tests/unit/test_multi_building_hud.gd` | 7 | Multi-building selection rules, grouped chip/title, merged tabs, train broadcast/research single request/owning-building action routing |
| `tests/unit/test_procedural_animation_continuity.gd` | 11 | Procedural animation continuity/weapon stance poses, ship pose/steady hull, VFX/lighting/ambient helpers |
| `tests/unit/test_code_hygiene.gd` | 4 | No debug/unfinished markers, typed public functions, 1000-line budget (2 grandfathered facades: world 6,547 / hud 1,197 lines), script discoverability |

Support files: `tests/framework/test_case.gd`, `tests/framework/test_selection.gd`, `tests/run_suites.gd`, `tests/run_tests.gd`.

## Commands

```bash
# 1. Import / parse check
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# 2. Content validator (all data/*.tres definitions + semantic checks)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tools/run_content_validation.gd

# 3. Targeted suite(s)
SUITES="res://tests/unit/test_combat_rules.gd,res://tests/unit/test_order_rules.gd" \
  timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd

# 3b. Rerun only one failing method
SUITES="res://tests/unit/test_order_rules.gd" TEST_FILTER="test_leash_defaults_and_helpers" \
  timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd

# 4. All unit suites (discovers tests/unit/test_*.gd)
timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_tests.gd

# 5. Local fast gate (import → validator → unit_fast → hygiene LAST)
bash tools/run_fast_checks.sh

# 6. Hygiene last after code edits
SUITES="res://tests/unit/test_code_hygiene.gd" timeout 120 \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd

# 7. Docs/codebase map check
python3 tools/generate_codebase_map.py --check

# 8. Manual X11 / WebGL / export checks when needed
bash tools/export_all.sh
python3 tools/webgl_bench.py --help
```

## Verified status (Rev 85, parent-validated on HEAD `a3f9a90` + uncommitted wave)

- Full `tests/run_tests.gd`: **20 suites / 127 tests / 0 failed / 8,173 assertions PASS**.
- `bash tools/run_fast_checks.sh`: **4/4 PASS** (24 s).
- `test_code_hygiene.gd`: **4/4 PASS** (run last); targeted hygiene 4/4.
- Content validator: **PASSED (0 errors, 0 warnings, 17 info)** — **220 `.tres`** loaded (49 buildings, 69 units), 9 registries / 176 entries.
- Editor class-cache refresh exit 0; `git diff --check` clean.
- X11 final `skirmish_match` smoke PASS (`X11_MATCH_SHOT ... err=0 size=1280x720 units_p1=4 world=true`, only XIM/V-Sync warnings; `/tmp/opencode/x11_smoke_match.png`); free-build snap capture PASS (`tower side ok=true snapped=true yaw=-1.571`; house yaw 0.620 no grid; `/tmp/opencode/free_build_snap/{wall_tower_snap_ghost,rotated_house_ghost}.png`); parent inspected screenshots under `/tmp/opencode/{castle,herocam_hud,multi_hud,town_colors,starting_resources,scale_review,scale_hud_anchors,forest_blobs}`.
- Web export exit 0: wasm 32,012,415 B, pck 11,193,316 B (previous 13,229,964 → -2,036,648 B / -15.4%; zip 19,690,855 B vs 21,572,159; total 41.54 MiB); WebGL Chrome127 SwiftShader 1600×900 default Low menu ready 3,808.8 ms / FPS 10.14 / 0 errors; skirmish load 18,851.6 ms wall / 18,300.6 ms probe / FPS 4.07 (21 frames) / warmup 12 batches 0 dropped / 0 console/exception/log/network/page errors-warnings (**software SwiftShader only — no hardware-GPU FPS claim**).
- Not automated (manual/script only): integration/scene/HUD/UI suites, real multi-process network E2E runners, balance loop, X11 FPS 60 target (unresolved), hardware-GPU profiling, physical device tests. Use manual checklist entries in `docs/RELEASE_CHECKLIST.md` and `tools/` scripts when releasing.
- Node script checks used by DOCS-RV85: `godot --headless --path . --check-only --script <file>` on the two owned network hint files (`network_hud_presenter.gd` exit 0; `network_match_hud_glue.gd` prints a pre-existing standalone autoload resolution error for `LoadingScreen` in its dependency chain while exiting 0 — unrelated to the hint strings; full project was parent-validated).

## Adding a test

Add only a small pure-logic suite under `tests/unit/test_<name>.gd` extending `tests/framework/test_case.gd`. Do not reintroduce integration/visual/E2E bloat or tests that duplicate `tools/run_content_validation.gd`. Keep scripts under the 1000-line hygiene budget and type public functions.
