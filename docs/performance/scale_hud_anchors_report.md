# HUD Visual Anchors & Naval Selection Ring Report

**Agent:** HUD-ANCHORS (subagent, no commit/push)
**Repo state:** HEAD `a3f9a90` + large concurrent WIP (menus/HUD, wall upgrade economy, AI, maps, SCALE visuals). Only the files below were edited by this task.
**User request:** Fix visual readability regressions after the SCALE pass: world health-bar anchors were tuned to pre-scale models (floating above shrunk humanoids and small buildings), and ships kept the generic 0.55 m selection radius under 2.6–5.1 m hulls.

---

## 1. Files changed (ownership respected)

| File | Change |
|---|---|
| `scripts/presentation/skirmish/health_bar_rules.gd` (422 → 482 lines) | Retuned pure anchor constants; added `BEAST_ANCHOR_HEIGHT`, `HERO_MOUNTED_ANCHOR_HEIGHT`, per-key `NAVAL_ANCHOR_HEIGHTS`, building margin/min/fallback updates; `unit_anchor_height()` now resolves hero/mounted/beast/naval via `ModelScalePolicy` keys + role with radius fallback; `unit_bar_width()` grows slightly with large/naval radius; `Observation` carries `model_key`, `unit_role`, `hero_mounted`. |
| `scripts/presentation/skirmish/unit_selection_radius_rules.gd` (new, 69 lines) | Pure static selection/picking radius rules: humanoid 0.55, hero 0.6, mounted 0.9, siege 1.0, beast 0.65, per-key naval 0.9–2.1 (hull-order non-decreasing) + 1.2 fallback; `mirror_pick_radius_px()` widens network-view pick pixels for large hulls. |
| `scripts/presentation/skirmish/world_health_bar_layer.gd` (997 → 985 lines) | Reads unit `definition.model_key` / `role` into the observation once and polls `world.is_hero_mounted(player_id)` for heroes; passes them to `HealthBarRules.unit_anchor_height()`. Measured building AABB path already used `top + BUILDING_VISUAL_MARGIN` + clamp, so it automatically inherits the new margin/min. Blank lines between one-line getters were compacted to stay ≤1000 lines. |
| `scripts/entities/skirmish/skirmish_unit_entity.gd` (only `get_selection_radius()`) | Delegates to `UnitSelectionRadiusRules.selection_radius_for(definition.model_key, definition.role, definition.is_naval(), has_meta(&"is_hero"))`. Existing ring calls (`+0.12`) and team emblem ring use the new radius automatically. SCALE gear scaling and all other WIP untouched. |
| `scripts/presentation/match/network_entity_view.gd` (445 lines; unit `_radius`/`pick_radius_px` + `_model_height()`/bar gaps) | Mirrored unit radius uses the same `UnitSelectionRadiusRules` identity (def role/naval/hero), so ring matches local entities; unit pick radius uses `mirror_pick_radius_px`. Follow-up: `_model_height()` now measures only `_model` (excludes `TeamColorApplier` TeamBaseDisc/TeamBanner flagpole) with raised caps, and building billboard bars match `HealthBarRules` anchors (measured top + 0.9 m, clamp 1.9–9.5) while unit/ship bars use measured top + 0.35 m with `UNIT_BAR_TOP_MAX = 4.8` (flagship mast 4.44 → bar 4.79). Building footprint radius, bar height/scale, MULTI-CORE cues, outlines, resource paths and existing concurrent WIP preserved. |
| `scripts/presentation/match/network_hud_entity.gd` (only `get_selection_radius()`) | Mirrored HUD snapshot wrapper delegates unit radii to `UnitSelectionRadiusRules.selection_radius_for()` (def/model key, role, naval, hero) instead of fixed 0.45/0.6; resource 0.55 and building footprint radius behavior preserved. |
| `tests/unit/test_hud_visual_anchors.gd` (new, 7 pure tests) | Verifies anchor kinds/ranges/order, all 11 ship anchors, building clamp/margin/fallbacks, unit bar widths with naval radii, all selection radii + hull ordering + mirror pick growth, observation duplication, and `NetworkHudEntity.get_selection_radius()` parity for humanoid/mounted/siege/ship/hero/resource/building. |
| `docs/performance/scale_hud_anchors_report.md` (this file) | Values, probe evidence, screenshot, validation, risks. |

Not touched: maps/data/world/AI/settings, building factory/scale policy, HUD menus/presenters/hero overlay, wall upgrade/network rules, town colors, existing docs/tools. New untracked files: `unit_selection_radius_rules.gd`, `test_hud_visual_anchors.gd`, this report (plus Godot-generated `.uid` if any — not staged).

---

## 2. Anchor values before → after (metres above entity origin / waterline)

| Kind / key | Before | After | Scaled visual top (probe) | Clearance / note |
|---|---|---|---|---|
| Humanoid (`UNIT_ANCHOR_HEIGHT`) | 2.55 | **2.10** | worker 1.55, swordsman 1.81, archer 1.79, militia 1.97 (spear/pike/banner tips 2.41–2.82) | +0.13–0.55 over heads; long weapons may cross (per target 1.9–2.15). |
| Mounted/siege (`UNIT_LARGE_ANCHOR_HEIGHT`) | 3.05 | **2.95** | cavalry 2.60, knight 2.89, lancer 2.90, catapult 2.77, ballista 2.37, ram 2.80, trebuchet 2.99 | +0.05–0.58 except trebuchet tip −0.04 (within target 2.6–3.0). |
| Beast (`BEAST_ANCHOR_HEIGHT`) | (large 3.05) | **1.60** | war hound 1.15 | +0.45. |
| Hero (`HERO_ANCHOR_HEIGHT`) | 3.25 | **2.45** | knight 2.20, ranger 2.14, rogue 2.15 (commander banner 3.49) | +0.25–0.31; commander banner crosses (per target 2.4–2.7). |
| Mounted hero (`HERO_MOUNTED_ANCHOR_HEIGHT`) | 3.25 | **2.70** | same body + mount state | +0.50; live `is_hero_mounted` polled from world. |
| Naval per-key (`NAVAL_ANCHOR_HEIGHTS`) | 2.90 all | **2.30–4.63** | fishing 1.91, skiff 2.29, fire 2.25, ram 2.44, turtle 2.69, transport 2.96, galley/ballista galley 3.05, cog 3.35, galleon 4.12, flagship 4.44 | +0.19–0.39 above every mast; flagship explicitly **4.63**. |
| Building margin (`BUILDING_VISUAL_MARGIN`) | 1.10 | **0.90** | — | Target 0.8–1.0. |
| Building min (`BUILDING_MIN_ANCHOR_HEIGHT`) | 3.20 | **1.90** | campfire 1.17, bridge 0.62 | Campfire anchor 2.07 (+0.90), bridge clamps to 1.90 (+1.28). |
| Building max (`BUILDING_MAX_ANCHOR_HEIGHT`) | 9.50 | 9.50 | Town Center 7.50, Dawnspire 6.63 | Town Center **8.40** (+0.90, target 8.2–8.8); max stays ≤10. |
| Building fallback base / per-footprint | 3.4 / 0.85 | **2.6 / 0.80** | no-AABB fallback only | 2.2 fp → 4.36, 3.3 → 5.24, 4.4 → 6.12, clamped 1.9–9.5. |

Naval per-key anchor table: fishing_boat 2.30, scout_skiff 2.60, fire_ship 2.60, ram_ship 2.80, turtle_ship 3.05, transport_ship 3.30, war_galley 3.40, ballista_galley 3.40, merchant_cog 3.70, bombard_galleon 4.45, flagship 4.63.

Unit bar width (`unit_bar_width`): humanoid 38 px; mounted/siege 44 px (unchanged reference 1.0 m); capital ships scale from 44 px with `radius - 1.0` × 8 px → flagship 52.8 px at zoom 1.0 (clamped 26–56 after zoom). `LARGE_UNIT_RADIUS` 0.7 still works because naval/mounted/siege all exceed it, and the naval anchor branch runs before the radius fallback.

---

## 3. Selection / picking radii (metres)

| Category | Before | After |
|---|---|---|
| Humanoid (incl. worker) | 0.55 | **0.55** |
| Hero | 0.55 (local) / 0.60 (network `HERO_RADIUS`) | **0.60** both |
| Mounted (cavalry, knight, lancer, 12 keys) | 0.80 | **0.90** |
| Siege (catapult, ballista, trebuchet, ram, scorpion, bombard) | 0.80 | **1.00** |
| Beast (war hound) | 0.55 | **0.65** |
| `unit.fishing_boat` | 0.55 | **0.90** |
| `unit.scout_skiff` | 0.55 | **0.95** |
| `unit.fire_ship` | 0.55 | **1.10** |
| `unit.ram_ship` | 0.55 | **1.30** |
| `unit.merchant_cog` | 0.55 | **1.35** |
| `unit.transport_ship` | 0.55 | **1.45** |
| `unit.war_galley` | 0.55 | **1.50** |
| `unit.turtle_ship` / `unit.ballista_galley` | 0.55 | **1.65** |
| `unit.bombard_galleon` | 0.55 | **1.85** |
| `unit.flagship` | 0.55 | **2.10** (≤2.4 cap) |

All ship radii are non-decreasing with scaled hull length (2.64 m → 5.14 m) and sit at 0.30–0.42 × hull length (ring radius); the ring (`radius + 0.12` local, `+0.15` network) now visibly encloses each hull instead of a 0.67 m puddle under the centre. Network-view pick pixels: base 28 px + 14 px per metre radius above 0.55 (flagship ≈ 49.7 px, fishing boat ≈ 32.9 px; hero base 34 px). Building footprint radius and building ring untouched.

---

## 4. Probe evidence (`/tmp/opencode/scale_hud_anchors/probe.txt`)

Command: `timeout 180 godot --headless --path . --script /tmp/opencode/scale_hud_anchors/probe_hud_anchors.gd`
Result: **`HUD_ANCHOR_PROBE_RESULT fails=0`** — 73 checks pass:
- 33 representative character/hero/ship rows measured via `PlaceholderModelFactory` AABB (after scale): every naval anchor clears its mast by +0.19..+0.39, every ship ring radius within 0.30–0.42 × hull length and ≤2.4, humanoid/hero/mounted/siege anchors plausible.
- 14 building rows: every `clamp(top + 0.9)` clears measured roof by ≥0.80; campfire anchor **2.07**, house **4.45**, watchtower **5.05**, Town Center **8.40**, Dawnspire **7.53**, wooden wall **2.53**, bridge **1.90**.
- `WorldHealthBarLayer._local_visual_top()` matches measured AABB tops for campfire (1.174), house (3.546), town center (7.500), flagship (4.437).

Pure unit tests: `SUITES="res://tests/unit/test_hud_visual_anchors.gd"` → **`SUITES: 6 tests, 0 failed`**.

---

## 5. X11 screenshot inspected (`/tmp/opencode/scale_hud_anchors/`)

`hud_anchors_x11.png` (1280×1024, llvmpipe OpenGL, `DISPLAY=:99`), captured by standalone `/tmp/opencode/scale_hud_anchors/capture_hud_anchors.gd` using real `PlaceholderModelFactory` models, `SkirmishSelectionIndicator` rings with the new radii, fake world entities and the real `WorldHealthBarLayer`:
- **Campfire** (selected, 55 %): bar sits just above the flame/log pile (anchor 2.07; +0.90 m).
- **House** (damaged, 70 %): bar floats above chimney/flag roof line (+0.90 m).
- **Swordsman / hero.knight / cavalry** (selected): bars sit directly above heads/helmets, with widening rings 0.67 / 0.72 / 1.02 m; cavalry ring visibly surrounds the horse.
- **Fishing boat** (worker, 80 %): no bar by design (workers excluded); ring 0.90 visible around hull.
- **Flagship** (selected, 65 %): bar at 4.63 just above mast finial; ring radius 2.10 visibly wraps the hull (arcs at both sides); bar wider (56 px near-clamped) than humanoid bars.
- Crops inspected: `crop_campfire.png`, `crop_house.png`, `crop_units.png`, `crop_flagship.png`.

Assessment: anchors read cleanly at RTS distance (no floating bars over humanoids or campfire); capital ship rings look proportionate, no absurd giant rings. The probe camera is a close showcase rather than default match zoom.

---

## 5b. Follow-up: network 3D billboard bars & mirror radius parity

Probe `/tmp/opencode/scale_hud_anchors/probe_network_bars.gd` (`timeout 120 godot --headless --path . --script ...`): **`NETWORK_BAR_PROBE_RESULT fails=0`**. Results (measured model AABB top → network billboard bar root y):

| Entity | Model top | Network bar y | Expected / note |
|---|---|---|---|
| `building.town_center` | 7.50 | **8.40** | Exact `HealthBarRules` anchor (was capped at 5.5 → 5.95 below roof). |
| `building.campfire` | 1.17 | **2.07** | Exact rules anchor; previously inflated to ~3.8 by TeamBanner flagpole. |
| `building.house` | 3.55 | **4.45** | Exact rules anchor. |
| `building.barracks` | 3.24 | **4.14** | Exact rules anchor. |
| `building.watchtower` | 4.15 | **5.05** | Exact rules anchor. |
| `building.shipyard` | 4.39 | **5.29** | Exact rules anchor. |
| `unit.swordsman` | 1.81 | **2.16** | +0.35 m clearance. |
| `unit.worker` | 1.55 | **1.90** | +0.35 m clearance. |
| `hero.knight` | 2.20 | **2.55** | +0.35 m clearance. |
| `unit.cavalry` | 2.60 | **2.95** | +0.35 m clearance. |
| `unit.trebuchet` | 2.99 | **3.34** | +0.35 m clearance. |
| `unit.fishing_boat` | 1.91 | **2.26** | +0.35 m clearance. |
| `unit.war_galley` | 3.05 | **3.40** | +0.35 m clearance. |
| `unit.bombard_galleon` | 4.12 | **4.47** | +0.35 m clearance (was capped at 3.55). |
| `unit.flagship` | 4.44 | **4.79** | Above scaled mast (was capped at 3.55). |

Radius parity probe: `NetworkEntityView.get_selection_radius()` == `NetworkHudEntity.get_selection_radius()` for all 15 representative entries (town center 2.20, campfire 1.10, swordsman/worker 0.55, hero.knight 0.60, cavalry 0.90, catapult 1.00, fishing boat 0.90, war_galley 1.50, galleon 1.85, flagship 2.10); explicit HUD value checks and resource 0.55 pass. The probe also verifies every network billboard bar sits above its measured model top.

---

## 6. Validation (exact commands / results)

| Check | Command | Result |
|---|---|---|
| Script parse | `godot --headless --path . --check-only --script res://<file>` for `health_bar_rules.gd`, `world_health_bar_layer.gd`, `unit_selection_radius_rules.gd`, `skirmish_unit_entity.gd`, `network_entity_view.gd`, `tests/unit/test_hud_visual_anchors.gd` | PASS (0 errors) |
| Class cache refresh | `timeout 120 godot --headless --path . --editor --quit` | PASS |
| Pure anchor/radius tests | `SUITES="res://tests/unit/test_hud_visual_anchors.gd" timeout 180 godot --headless --path . --script res://tests/run_suites.gd` | **PASS — 7/7** (first pass 6/6; follow-up added `test_network_hud_entity_radius_uses_shared_ruler`; beast assertion single-method rerun passed 1/1) |
| Headless AABB vs anchor probe | `timeout 180 godot --headless --path . --script /tmp/opencode/scale_hud_anchors/probe_hud_anchors.gd` | **PASS — fails=0** |
| Headless network billboard/radius probe | `timeout 120 godot --headless --path . --script /tmp/opencode/scale_hud_anchors/probe_network_bars.gd` | **PASS — `NETWORK_BAR_PROBE_RESULT fails=0`** |
| Related existing suites | `SUITES="res://tests/unit/test_harvest_logic.gd,res://tests/unit/test_procedural_animation_continuity.gd"` | **PASS — 19 tests, 0 failed** |
| Content validator | `timeout 120 godot --headless --path . --script res://tools/run_content_validation.gd` | First run (before concurrent AI edit landed): **PASS — 0 error(s), 0 warning(s)**. Final rerun: **FAILED — 1 error**, outside this task's ownership: `[ai_plan_unknown_id] res://scripts/ai/skirmish_ai_controller.gd: AI build plan references unknown building 'building.castle'` (AI agent WIP; not touched). |
| Hygiene | `SUITES="res://tests/unit/test_code_hygiene.gd"` | First pass **PASS — 4/4**. Final rerun after follow-up: **3/4** — only `test_script_size_budget` fails on concurrent `skirmish_input_controller.gd: 1005 lines` (outside ownership); `test_public_functions_are_fully_typed` PASS; our files 482 / 985 / 69 / 964 / 445 / 387 / 346 lines, all typed. |
| Whitespace | `git diff --check -- <changed scripts/tests>` | PASS |

---

## 7. Risks / follow-ups (outside ownership unless noted)

1. **Network 3D world bars now fixed (follow-up).** `NetworkEntityView._model_height()` measures only `_model` (excludes `TeamBaseDisc`/`TeamBanner` decorations), building bars match `HealthBarRules` measured anchors (clamp 1.9–9.5), and unit/ship bars use measured top + 0.35 m with cap 4.8 (flagship 4.79, galleon 4.47). Network matches still use their own 3D billboard system rather than `WorldHealthBarLayer` (screen-space CanvasLayer), but vertical heights are now aligned with scaled visuals/rules.
2. **`NetworkHudEntity.get_selection_radius()` parity fixed (follow-up).** Unit radii now come from `UnitSelectionRadiusRules` (humanoid 0.55, hero 0.60, mounted 0.90, siege 1.00, ships 0.90–2.10); resource 0.55 and building footprint radius preserved.
3. **Gameplay side effect of naval radius**: `hero_ranged_attack_service.gd` computes projectile hit cylinder radius from `get_selection_radius()` (min 0.25), so ships now present a larger hit cylinder to hero projectiles. This follows directly from changing the shared `get_selection_radius()` per task; combat balance owner should be aware.
4. **Weapon/banner tips**: humanoid anchor 2.10 is intentionally below pike/halberd/banner tips (2.41–2.82) and hero.commander's banner (3.49) to stay in the requested body-height ranges; those thin props can cross the bar. Spear/pike/banner-specific keys could be raised later if it reads poorly in playtests.
5. **Fishing boat + other worker ships** never show a health bar (existing worker exclusion in `unit_bar_needed`), even though they now have a proper ring; HUD card remains their health view.
6. **Whitespace compaction** in `world_health_bar_layer.gd` (blank lines between one-line getters) was needed to keep the file ≤1000 lines after adding anchor metadata wiring; no behavior change there.
7. **No full-suite run** by this subagent; only targeted suites above. Concurrent agents' WIP may still have unrelated failures (content validator `building.castle` AI plan, hygiene `skirmish_input_controller.gd` 1005 lines).
