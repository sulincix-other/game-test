# Validator coverage, performance baseline & screenshot harness (P1-11 / P2-06 / P2-07)

Integration note for the validator/perf subagent work. All checks below are
read-only tools/tests/docs; no gameplay scripts or content data were modified by
this task.

## Files

| File | Status | Purpose |
|---|---|---|
| `tools/content_validator.gd` | modified (977 lines) | Orchestrates semantic + reachability validation; 7 previously uncovered folders now report `semantic_coverage` info instead of `uncovered_folder` warnings; `format_report` adds `By folder:` counts |
| `tools/validators/folder_rules.gd` | new | Per-folder semantic checks for abilities, relics, weather/seasons, events, AI profiles, heroes, maps and generic capture-site fixtures; reuses definition class constants instead of duplicating them |
| `tools/validators/reachability.gd` | new | Nation reference checks, shared unit trainability, shared building obtainability (age unlock ∪ `upgrades_to` chain ∪ nation-unique), AI `BUILD_PLAN` reachability (read-only constant lookup) |
| `tests/unit/test_content_validator.gd` | modified | Updated unknown-folder fixture + negative fixtures per semantic folder, duplicates, reachability and AI plan option tests |
| `tools/bench_lib.gd` | new | Pure scenario matrix, percentile/summary, budget verdicts and markdown table helpers |
| `tools/run_perf_benchmarks.gd` | new | Headless benchmark runner (world ticks at 2/4/8 players, skirmish scene boot + 300 frames, snapshot encoding, memory monitors, JSON + markdown output) |
| `tests/unit/test_perf_bench.gd` | new | 7 pure tests for percentile/aggregation/budget/markdown/config math |
| `tools/capture_screenshots.gd` | new | Display-only screenshot harness (headless clean skip, 6 captures, no pixel diffs) |
| `docs/PERFORMANCE_BASELINE.md` | new | Reference host, budgets, measured numbers, findings and limitations |
| `docs/performance/bench_latest.json` | new | Latest full benchmark artifact |
| `docs/TESTING.md` | modified | Short section listing validator/benchmark/screenshot commands and related suites |

## P1-11 — validator coverage and reachability

### Covered folders and rules

| Folder | Checks added (errors unless noted) |
|---|---|
| `abilities` | id prefix, required fields, valid `kind` / `target_type` / `target_filter` / `effect_id` / damage type against `AbilityDefinition` constants, non-negative cooldown/radius/duration/tick, aura requires positive radius + tick interval, at least one effect, duplicate `ability_ids` on heroes, bonus/multiplier ranges |
| `relics` | id prefix, required fields, `acquisition` enum, non-empty `bonuses`, known bonus keys (`RelicDefinition`), finite positive/ranged multipliers |
| `weather` | id prefix (`season.` for seasons), required fields, category is `season` or `weather`, non-negative duration/weight, multiplier ranges, weather duration > 0, unique `season_order` across seasons, seasons must cover order 0, absence of seasons skips cross-checks |
| `events` | `event.` id prefix, `event_kind` enum (`MapEventDefinition`), non-negative weight/cooldown/spawn radius, positive duration, non-empty effects, bounded effect values |
| `ai_profiles` | `aggression`/`defense` and other weights within 0..1, positive `attack_timings` sorted ascending, positive `attack_advantage_threshold` / `target_workers`, non-negative `max_ships`, known resource keys, `counter_weights` unit ids (role keys allowed), `build_priorities`/`train_priorities` references (also reported when target registry is populated) |
| `heroes` | `hero_class` enum (`HeroDefinition`), ranged profile sanity (`ranged_range`/`interval`/`projectile_speed` > 0, aim cone bounds, damage type + projectile kind enums from `SkirmishHeroRangedRules`, non-negative ranged damage) only when ranged damage is enabled, duplicate `ability_ids`, `model_key` must be empty or `hero.*` |
| `maps` | positive `ground_size`, playable bounds inside ground size, spawn inside bounds, water centers inside ground size, `map_size_id` known to `MapSizePreset`, `map_type_id` known to `MapArchetypeRegistry`, `player_capacity` 2..8, biome enum, spawn point spacing, forest radius bounds, parallel list length checks (`spawn_positions`, forests, extra water) |
| `territory` | Generic capture-site checks (non-negative radius/times/caps, parallel resource arrays); if a `CaptureSiteDefinition` global class is present, also validates its own `validate()` errors (currently registry-covered via `CAPTURE_SITE_FILES`) |

### Reachability rules

- Every shared **unit** (not nation-unique) must be listed in `trains` of at least
  one building (`unit_untrainable`), and at least one such trainer must itself be
  obtainable (`unit_trainer_unobtainable`). Nation-unique units are exempt and
  governed by nation checks.
- Every shared **building** must be unlocked by an age (`building_unobtainable`) or
  reachable through an `upgrades_to` chain rooted at an age-unlocked building.
  Nation-unique buildings must additionally have an unlock path
  (`building_nation_unreachable`). Missing age definitions disable this graph
  rather than producing false errors (`no_age_unlocked_buildings` warning).
- If ages unlock no buildings at all, a warning is emitted.
- **AI build plan:** `SkirmishAiController.BUILD_PLAN` is read as a script constant
  (never written). Every id must exist in the loaded building registry
  (`ai_plan_unknown_id`). A missing/unloadable controller yields the non-fatal
  warning `ai_plan_unavailable`; success emits the info finding
  `ai_plan_coverage` (`AI build plan checked 19 building id(s) against the registry`).
- Registry mismatch tests for age-unlocked buildings respect upgrade chains, so
  upgrade-only buildings are not double-reported.

### Real-data validator result

Command:

```bash
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tools/run_content_validation.gd
```

Observed output (exit 0, final run; concurrent agents added `data/territory`
(3 capture sites) and `CAPTURE_SITE_FILES` during this task, so the count grew
from 183 to 186):

```text
Content validation: PASS
Resources: 186 | files: 186 | loaded: 186 | registries: 8 (149 entries)
By kind: ability=9, age=4, ai_profile=5, building=36, capture_site=3, event=5, hero=7, map=1, nation=4, relic=8, technology=20, unit=68, weather=9, worker_specialization=7
By folder: abilities=9, ages=4, ai_profiles=5, buildings=36, events=5, heroes=7, maps=1, nations=4, relics=8, technologies=20, territory=3, units=68, weather=9, worker_specializations=7
Findings: 0 error(s), 0 warning(s), 16 info
  [ai_plan_coverage] AI build plan checked 19 building id(s) against the registry
RESULT: PASSED (0 error(s), 0 warning(s))
```

The 15 non-AI info findings are `registry_coverage` for the 8 registry-covered
folders (`ages`, `buildings`, `heroes`, `nations`, `technologies`, `territory`,
`units`, `worker_specializations`) and `semantic_coverage` for the 6 remaining
unregistered semantic folders (`abilities`, `ai_profiles`, `events`, `maps`,
`relics`, `weather`) plus `scan_summary`. The 7 originally uncovered folders
produce zero warnings.

### Negative-fixture tests (`tests/unit/test_content_validator.gd`, 24 tests)

Added/updated tests:

- `test_clean_semantic_fixtures_pass` — clean ability/relic/weather/season/event/hero/map/AI-profile fixtures pass.
- `test_broken_ability_fixtures_fail` — negative cooldown/radius, bad enums, no effect, aura without radius/tick.
- `test_broken_relic_fixtures_fail` — negative bonus, unknown bonus key, empty bonuses, bad acquisition, out-of-range multiplier.
- `test_broken_weather_and_season_fixtures_fail` — negative duration/weight, out-of-range multiplier, season prefix/category, duplicate and missing season order, zero weather duration.
- `test_broken_event_fixtures_fail` — bad id prefix, unknown kind, negative values, zero duration, empty effects, negative effect values.
- `test_broken_hero_fixtures_fail` — invalid class, invalid ranged profile, negative ranged damage, duplicate ability ids, invalid model key, melee-only hero accepted.
- `test_broken_map_fixtures_fail` — bounds vs ground size, spawn outside bounds, unknown size/type ids, capacity range, biome enum, water outside ground, spawn spacing, forest radius bounds, mismatched water arrays, non-positive ground size.
- `test_broken_ai_profile_fixtures_fail` — out-of-range weights, unsorted timings, non-positive thresholds, negative ship cap, unknown resource key, unknown unit/building references, role keys allowed in `counter_weights`.
- `test_duplicate_ids_across_semantic_folders_fail` — duplicate ability/relic ids.
- `test_reachability_accepts_upgrade_chain_and_reports_unreachable` — upgrade-reachable building passes; orphan building, untrained unit and unit trained only by an unobtainable building fail.
- `test_reachability_ai_build_plan_ids` — known plan ids pass; unknown id errors with source path; `ai_build_plan_ids: null` warns instead of erroring.
- `test_semantic_folders_replace_uncovered_warning_and_territory_skips_gracefully` — semantic folders emit `semantic_coverage` info (never `uncovered_folder`), generic capture-site fixture passes and negative radius fails.
- Existing `test_registry_mismatches_and_unknown_folder` now uses `res://data/unknown_expansion/` because `res://data/weather` is no longer uncovered.

## P2-06 — performance benchmark results

See `docs/PERFORMANCE_BASELINE.md` for the full host/context/limitations and
`docs/performance/bench_latest.json` for the raw artifact. Summary of the full
`tick_scale=1.0` run (exit 0, JSON written):

| Scenario | Status | Samples | Avg ms | P50 ms | P95 ms | Max ms | Budget ms | Verdict |
|---|---|---|---|---|---|---|---|---|
| world_2p | ok | 90 | 20.971 | 20.550 | 22.224 | 39.632 | 33.300 | pass |
| world_4p | ok | 45 | 54.975 | 54.365 | 57.472 | 64.221 | 33.300 | fail |
| world_8p | ok | 30 | 152.665 | 151.153 | 168.457 | 179.906 | 33.300 | fail |
| match_scene_2p | ok | 300 | 2.376 | 1.348 | 4.613 | 20.031 | 16.667 | pass |

- 8-player snapshot: `SkirmishSnapshot.build` avg 1.310 ms; `var_to_bytes` 49,472 bytes,
  JSON 26,560 bytes — both over the 16,384-byte budget (verdict `fail`).
- Memory after `world_8p`: 357.99 MB static (+248.08 MB vs process baseline),
  36,799 nodes. After `match_scene_2p`: 204.93 MB static (peak 359.45 MB),
  5,942 scene tree nodes; boot 3,919.5 ms.
- 2 players passes the 30 Hz tick budget with fog + auto-attack + AI at 121
  world entities; 4 players (200 entities) and 8 players (430 entities) exceed it.
- An ad-hoc diagnostic probe (not part of the committed runner) showed 8-player
  tick cost dropping from ~155 ms (fog+auto+AI) to ~75 ms (fog off) and ~5.8 ms
  (all off), pointing at fog-of-war visibility processing as the primary
  bottleneck to profile next.

## P2-07 — screenshot harness and manual visual checklist

### Harness

`tools/capture_screenshots.gd`:

- Headless (`DisplayServer.get_name() == "headless"` or `has_feature("headless")`):
  prints `SCREENSHOTS_SKIPPED reason=headless ...` and exits 0.
- With a display (X11/Wayland): waits for layout/animation frames, grabs
  `root.get_texture().get_image()`, saves PNGs to `WARS_OF_ZURNA_SHOT_DIR` or
  `/tmp/opencode/wars_of_zurna_screens`, prints `SHOT <id> path=... size=... bytes=...`
  and `SCREENSHOTS_DONE captured=N failed=M`.
- Redirects `GameSettings` save path to a scratch `user://` file and reloads
  missing settings afterward; never writes the real player settings or `res://`.
- No golden images, pixel diffs or color assertions (only null/empty/save
  failure checks), so CI never fails on GPU/font differences.

Commands and observed results:

```bash
# Headless skip (exit 0)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tools/capture_screenshots.gd
# -> SCREENSHOTS_SKIPPED reason=headless (set DISPLAY and rerun without --headless to capture)

# Real display capture (this host: DISPLAY=:2, X11, OpenGL 4.6, Mesa 26.3.1)
DISPLAY=:2 /home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game \
  --script res://tools/capture_screenshots.gd
# -> SCREENSHOTS_START dir=/tmp/opencode/wars_of_zurna_screens display=X11 window=1600x900
#    SHOT 01_main_menu ... bytes=146266
#    SHOT 02_nation_select ... bytes=273499
#    SHOT 03_game_setup ... bytes=207058
#    SHOT 04_settings_overlay ... bytes=95760
#    SHOT 05_content_gallery ... bytes=348163
#    SHOT 06_skirmish_hud ... bytes=1471755
#    SCREENSHOTS_DONE captured=6 failed=0
```

All six captures were 1600×900 and verified non-blank (quick Pillow mean/stddev
check showed varied luminance and full extrema). Artifacts are written under
`/tmp/opencode` and are intentionally not committed.

### Manual visual checklist (review captured PNGs or run the game)

Menus / UI (shots 01–05):

- [ ] Main menu: title, panorama backdrop, and Skirmish vs AI / Online Rooms / Settings / Quit buttons are readable, aligned, and not clipped at 1600×900 and 1280×720.
- [ ] Nation select: four nation cards plus Random are visible with strengths/weaknesses text, clear selected state, and confirm/cancel legible.
- [ ] Game setup: map/seed/options controls fit without overlap or truncation; disabled states are distinguishable.
- [ ] Settings overlay: tab bar, sliders with `%` values, Reset Defaults/close controls fit; it dims/blocks the menu behind it; Controls tab text is scrollable/readable.
- [ ] Content gallery: every model loads with no missing/pink meshes, models sit on the ground plane, labels are legible, camera framing shows the whole lineup.
- [ ] Contrast and hit-target size are acceptable on dark panels; no placeholder text like `TODO`/`null`.

Skirmish HUD (shot 06 and live play):

- [ ] Resources (wood/stone/gold/food), population, age, and match timer are legible over terrain and update.
- [ ] Command card tiles, tooltips/costs, and disabled reasons are readable; building/unit icons match their 3D silhouettes.
- [ ] Minimap reflects terrain, units/buildings, camera viewport and objective sites; clicking/minimap frames behave as documented.
- [ ] Selection panel shows health, stance, queue and multi-select state without clipping; selection rings and health bars are visible on the battlefield.
- [ ] Hero mode overlay / pause menu / settings-from-pause open above the HUD and block world input; HUD hide/show (`H`) toggles cleanly.
- [ ] Team/nation colors remain distinguishable and shapes/cues back up color in the selected fog/auto-attack options.
- [ ] Audio spot-check (not captured by the harness): selection/order/resource/combat/objective cues fire from the documented EventBus topics without repeated log spam.

## Validation summary

| Check | Command | Result |
|---|---|---|
| Import | `godot --headless --path . --import` | exit 0, 0 script/parse errors |
| Core suites | `test_content_validator`, `test_qa_content_integrity`, `test_building_prerequisites`, `test_perf_bench` via suite runner | 44 tests, 0 failed, exit 0 |
| `test_content_validator.gd` alone | same runner | 24 tests, 0 failed |
| Visual/model suites (individually) | `test_content_models` / `test_all_icon_thumbnails` / `test_relic_gallery_provider` | 20 / 5 / 3 tests, 0 failed each |
| Validator | `tools/run_content_validation.gd` | PASS, 186 resources, 8 registries (149 entries), 0 errors, 0 warnings, 16 info |
| Benchmarks | `tools/run_perf_benchmarks.gd` | exit 0, JSON written; verdicts: world_2p pass, world_4p fail, world_8p fail, match_scene_2p pass, 8p snapshot fail |
| Screenshot harness headless | `--headless ... --script res://tools/capture_screenshots.gd` | `SCREENSHOTS_SKIPPED`, exit 0 |
| Screenshot harness display | `DISPLAY=:2 ... --script res://tools/capture_screenshots.gd` | 6 captured, 0 failed, exit 0 |
| Hygiene | `tests/unit/test_code_hygiene.gd` via suite runner | 4 tests: 3 pass, 1 fail — `test_script_size_budget` reports external in-flight `scripts/networking/dedicated/dedicated_server_bridge.gd` and `room_registry.gd` at 1001 lines each (their own files, untouched by this task) |

## Notes, external issues and remaining work

- **Concurrent edits:** other agents were editing `data/`, HUD, AI and scene
  scripts during this task. One combined run of 7 suites hit the 280 s timeout
  after passing 50 tests (slow visual-thumbnail suites in the same process); all
  those suites passed when rerun individually. A transient `SkirmishPicking`
  parse error appeared before `--import` refreshed the class cache and did not
  reproduce after import.
- **Transient leak warning:** one smoke run printed `10 ObjectDB instances leaked
  at exit`; it did not reproduce on the recorded full runs, so it is noted but not
  explained by this harness.
- **External hygiene failure (not ours):** `test_code_hygiene.gd::test_script_size_budget`
  fails because `scripts/networking/dedicated/dedicated_server_bridge.gd` and
  `scripts/networking/dedicated/room_registry.gd` measure 1001 lines under the
  test's trailing-newline line count (`wc -l` reports 1000). Those files belong to
  the dedicated-server/network workstream and were not modified here; the other
  3 hygiene tests pass, and none of this task's scripts/tests are flagged.
- **Not changed / out of scope for this task:** map/seed selection UI and the
  balance simulator report named in P1-11 belong to other owners; network
  latency/packet-loss simulation named in P2-06 is not part of the benchmark
  runner yet; GPU frame-time profiling needs a visible renderer or GPU timer
  queries, not the headless runner.
- **Re-run before merge:** validator counts and benchmark numbers depend on
  in-flight data/AI changes; rerun `run_content_validation.gd` and
  `run_perf_benchmarks.gd` after concurrent agents settle.
