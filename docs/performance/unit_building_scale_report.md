# Unit, Hero, Ship and Building Scale Report

**Agent:** SCALE (subagent, no commit/push)
**Repo state:** HEAD `a3f9a90` + large concurrent WIP (maps/forest, settings/start resources, hero overlay/HUD, town-center/resource-camp palette, selection visuals, menus). Only the files listed below were edited by this task.
**User request:** Re-evaluate and scale hero, character/unit, ship and building visual sizes so relative in-world RTS scale is coherent and readable.

---

## 1. Files changed

| File | Change |
|---|---|
| `scripts/presentation/content/model_scale_policy.gd` (new, 155 lines) | Central scale policy: category scales for characters, per-key ship scales, explicit per-key building scales, `apply_to_character` / `apply_to_structure` uniform root-scale helpers, fort reference constants. |
| `scripts/presentation/content/placeholder_model_factory.gd` (+2 calls) | `build_character_model()` invokes `ModelScalePolicy.apply_to_character()` after `HandAttachmentRig.apply()`; `_finish_structure_model()` invokes `ModelScalePolicy.apply_to_structure()` after the building material remap. All building/character callers (match, network view, gallery, thumbnails, ghosts, bridge, previews) inherit the scale automatically. |
| `scripts/entities/skirmish/skirmish_unit_entity.gd` (+7 lines, visual-only) | `_refresh_specialization_gear()` scales the cosmetic `SpecializationGear` root (farmer hat, miner helmet, builder mallet/plank, gear marker) by the unit's policy scale so it stays on the shrunken worker's head/back. No selection, order, health, movement or footprint code touched. |
| `docs/performance/unit_building_scale_report.md` (this file) | Audit, policy, before/after tables, validation evidence and follow-ups. |

Not touched: maps/forest, fort/wall/gate/data builders, `building_core_hall_factory.gd`, `structure_settlement_builders.gd`, `prop_builder.gd`, `building_material_palette.gd`, `building_entity.gd`, selection indicator code, `network_entity_view.gd`, hero overlay/HUD, settings/menus, tests, tools, data footprints.

---

## 2. Audit findings (before)

World reference: `BuildGrid.TILE_SIZE = 1.1 m`; building footprints are 1.1 m (wooden wall), 2.2 m (house/barracks/watchtower/etc.), 3.3 m (stable/workshop/dock/etc.) and 4.4 m (town center/gates). Trees were already normalized to 3.6–4.4 m tall / 1.8–2.6 m crowns on 1.1 m tiles.

Measured problems (headless AABB probe + X11 screenshots):

1. **Characters were oversized against the tile/building scale.** Human bodies were ~1.86–2.0 m tall (~2.2–2.5 m with helmets/plumes), 1.2–2.1 m wide with gear, on a 1.1 m tile. A swordsman was 2.26 m tall and 1.76 m wide — as tall as a house roof line (house 3.94 m tall, 2.62 m wide) and nearly as wide as a 2.2 m building footprint. In the line-up capture the infantry shoulder line reached the house eaves and the spearman's pike was taller than the oak tree.
2. **Heroes were indistinguishable by size.** `hero.knight` 2.29 m vs `unit.swordsman` 2.26 m (1.01x); `hero.ranger` 2.23 m vs `unit.archer` 2.24 m (0.99x).
3. **Buildings overhung their footprints inconsistently.** Footprint-width ratios (model max XZ / footprint max axis) ranged 0.84–1.51 on 2.2 m plots: campfire 1.37, barracks 1.39, guard tower 1.51, ballista tower 1.45, bazaar 1.37, hunting lodge 1.34, grand bastion 1.32, wardengrove 1.30, resource camp 1.29, archery range/workshop/farm/mill 1.25–1.27. Nation 3.3 m buildings were undersized: Dawnspire 0.84, caravanserai 0.88.
4. **Fort set mismatch.** Stone wall is 2.14 m wide (2.2 m footprint), gates 4.34–4.41 m wide, but the watchtower was 2.50 m wide — 0.36 m wider than the stone wall it connects to, and guard/ballista tower upgrades were 3.16–3.32 m wide on the same 2.2 m footprint (1.45–1.51x).
5. **Ships were slightly small against the 3.3 m dock/shipyard.** The shipyard (4.39 m tall, 3.32 m wide) was taller than every ship except the flagship, and the fishing boat/skiff read as toys. Flagship (4.43 m long) was only 1.34x the dock's 3.3 m width; ship heights 1.88–4.00 m.

---

## 3. Scale policy (after)

All scale is a **uniform root scale in model-local space**, so pivot (feet/keel on y = 0), +Z facing, turrets, weapon/equipment anchors, hand rigs, procedural animation pivots, MultiMesh batcher transforms and building placement centers stay aligned. Non-uniform scales authored inside builders (e.g. watchtower 0.62, hall wings 0.86) are multiplied, not replaced. No colors/materials changed.

### Characters / heroes / ships

| Category | Keys | Scale |
|---|---|---|
| Heroes | `hero.knight/ranger/rogue/commander` | **0.96** |
| Humanoid units (infantry, ranged, support, worker, elite) | all remaining land humanoids (40 keys) | **0.80** |
| Mounted units | `unit.cavalry/scout/lancer/knight/horse_archer/outrider/templar/cataphract/dragoon/paladin/stagrider/dune_lancer` | **0.84** |
| Siege engines | `unit.catapult/ballista/trebuchet/battering_ram/scorpion/bombard` | **0.86** |
| Beast | `unit.war_hound` | **0.82** |
| Ships | per key (below) | **1.08–1.16** |

Rationale: humans become ~1.46 m body height (~1.55–2.0 m with headgear/weapons), fit a 1.1 m tile, and sit clearly below a 3.55 m house. Heroes keep ~1.75 m body height (0.96 also preserves the existing 1.75 m third-person camera pivot) and are ~22% taller than a swordsman. Mounted riders read ~2.0 m tall; siege engines stay 2.2–3.6 m long (large machines, still smaller than houses). Ships grow modestly so capital ships are landmark-scale above the dock/shipyard while beams (max 1.72 m) still fit 2.6 m rivers and keels dip only ~0.2 m below the waterline.

### Buildings

Explicit map in `ModelScalePolicy.BUILDING_SCALES` (40 entries, `building.wooden_bridge` 1.00; `building.ditch`/resources untouched). Target: model max XZ / footprint max axis **0.90–1.20** (guard tower balcony 1.28 accepted), heights ordered by landmark importance, walls/gates untouched.

| Building key | Scale | Model XZ / height after | Ratio before → after |
|---|---|---|---|
| `building.town_center` | 1.00 | 5.11 × 7.50 | 1.16 → 1.16 |
| `building.campfire` | 0.78 | 2.36 × 1.24 | 1.37 → 1.07 |
| `building.house` | 0.90 | 2.35 × 3.55 | 1.19 → 1.07 |
| `building.barracks` | 0.80 | 2.44 × 3.25 | 1.39 → 1.11 |
| `building.archery_range` | 0.88 | 2.47 × 2.88 | 1.27 → 1.12 |
| `building.stable` | 1.00 | 3.24 × 3.32 | 0.98 → 0.98 |
| `building.workshop` | 1.00 | 3.22 × 3.84 | 0.97 → 0.97 |
| `building.watchtower` | 0.86 | 2.15 × 4.15 | 1.14 → 0.98 |
| `building.resource_camp` | 0.84 | 2.39 × 2.49 | 1.29 → 1.09 |
| `building.blacksmith` | 0.88 | 2.41 × 3.46 | 1.25 → 1.10 |
| `building.healing_shrine` | 0.93 | 2.35 × 3.25 | 1.15 → 1.07 |
| `building.guard_tower` | 0.85 | 2.82 × 4.21 | 1.51 → 1.28 |
| `building.ballista_tower` | 0.82 | 2.62 × 4.38 | 1.45 → 1.19 |
| `building.market` | 0.92 | 2.36 × 2.99 | 1.16 → 1.07 |
| `building.tavern` | 1.00 | 3.17 × 4.48 | 0.96 → 0.96 |
| `building.siege_foundry` | 1.00 | 3.60 × 4.47 | 1.09 → 1.09 |
| `building.command_post` | 1.00 | 2.99 × 5.22 | 0.90 → 0.90 |
| `building.university` | 1.00 | 3.27 × 4.82 | 0.99 → 0.99 |
| `building.grand_bastion` | 0.84 | 2.43 × 5.73 | 1.32 → 1.11 |
| `building.dock` | 1.00 | 2.96 × 3.60 | 0.90 → 0.90 (3.3×2.2 fp) |
| `building.farm` | 0.88 | 2.46 × 2.62 | 1.27 → 1.12 |
| `building.field` | 1.00 | 3.18 × 3.11 | 0.96 → 0.96 (3.3×2.2 fp) |
| `building.mill` | 0.88 | 2.46 × 4.03 | 1.27 → 1.12 |
| `building.hunting_lodge` | 0.83 | 2.45 × 3.07 | 1.34 → 1.12 |
| `building.grand_armory` | 1.00 | 3.42 × 4.62 | 1.04 → 1.04 |
| `building.monastery` | 1.00 | 3.04 × 5.25 | 0.92 → 0.92 |
| `building.bazaar` | 0.81 | 2.44 × 2.92 | 1.37 → 1.11 |
| `building.shipyard` | 1.00 | 3.32 × 4.39 | 1.01 → 1.01 |
| `building.dawnspire_sanctum` | 1.10 | 3.05 × 6.63 | 0.84 → 0.92 |
| `building.forgehold` | 1.00 | 2.99 × 5.47 | 0.91 → 0.91 |
| `building.wardengrove_lodge` | 0.86 | 2.46 × 3.33 | 1.30 → 1.12 |
| `building.caravanserai` | 1.08 | 3.13 × 5.00 | 0.88 → 0.95 |
| `building.wooden_wall` | 1.00 | 1.13 × 1.68 | 1.02 → 1.02 |
| `building.stone_wall` | 1.00 | 2.14 × 1.82 | 0.97 → 0.97 |
| `building.reinforced_wall` | 1.00 | 2.20 × 2.15 (z 2.29) | 1.04 → 1.04 |
| `building.great_wall` | 1.00 | 2.21 × 2.74 | 1.00 → 1.00 |
| `building.stone_gate` | 1.00 | 4.34 × 2.09 | 0.99 → 0.99 |
| `building.reinforced_gate` | 1.00 | 4.40 × 2.15 | 1.00 → 1.00 |
| `building.great_gate` | 1.00 | 4.41 × 2.74 | 1.00 → 1.00 |

Fort set (not edited directly; watchtower scale applied at factory root): watchtower width **2.15 m** vs stone wall **2.14 m** (0.01 m difference, was 0.36 m) and reinforced wall 2.20 m; gates remain 4.34/4.40/4.41 m on 4.4 m footprints. Height hierarchy after: campfire 1.24 < resource camp 2.49 < farm 2.62 < archery range 2.88 < bazaar 2.92 < market 2.99 < hunting lodge 3.07 < barracks/healing shrine 3.25 < stable 3.32 < wardengrove 3.33 < blacksmith 3.46 < house 3.55 < dock 3.60 < workshop 3.84 < mill 4.03 < watchtower 4.15 < guard tower 4.21 < ballista tower 4.38 < shipyard 4.39 < siege foundry/tavern 4.47–4.48 < grand armory 4.62 < university 4.82 < caravanserai 5.00 < command post 5.22 < monastery 5.25 < forgehold 5.47 < grand bastion 5.73 < Dawnspire 6.63 < Town Center 7.50. Town Center remains the tallest building; upgrade towers stay strictly taller than the watchtower they replace.

### Representative character/ship AABB before → after (metres, X × Y × Z)

| Key | Before | After |
|---|---|---|
| `hero.knight` | 1.80 × 2.29 × 0.94 | 1.73 × 2.20 × 0.90 |
| `hero.ranger` | 1.35 × 2.23 × 0.86 | 1.29 × 2.14 × 0.83 |
| `hero.rogue` | 1.54 × 2.24 × 0.76 | 1.48 × 2.15 × 0.73 |
| `hero.commander` | 1.88 × 3.67 × 0.97 | 1.81 × 3.52 × 0.93 |
| `unit.worker` | 1.21 × 1.93 × 1.43 | 0.97 × 1.55 × 1.14 |
| `unit.militia` | 1.69 × 2.46 × 1.02 | 1.35 × 1.97 × 0.82 |
| `unit.swordsman` | 1.76 × 2.26 × 0.85 | 1.41 × 1.81 × 0.68 |
| `unit.spearman` | 1.79 × 3.01 × 0.88 | 1.43 × 2.41 × 0.71 |
| `unit.archer` | 1.36 × 2.24 × 0.86 | 1.09 × 1.79 × 0.69 |
| `unit.crossbowman` | 1.30 × 2.32 × 1.61 | 1.04 × 1.86 × 1.29 |
| `unit.healer` | 1.60 × 2.38 × 1.15 | 1.28 × 1.90 × 0.92 |
| `unit.cavalry` | 1.76 × 3.10 × 2.99 | 1.48 × 2.60 × 2.51 |
| `unit.knight` (mounted) | 2.30 × 3.44 × 3.63 | 1.93 × 2.89 × 3.05 |
| `unit.catapult` | 2.67 × 3.23 × 2.50 | 2.30 × 2.78 × 2.15 |
| `unit.ballista` | 2.14 × 2.76 × 3.41 | 1.84 × 2.37 × 2.93 |
| `unit.trebuchet` | 2.84 × 3.49 × 4.17 | 2.45 × 3.00 × 3.58 |
| `unit.battering_ram` | 2.13 × 3.27 × 3.87 | 1.83 × 2.81 × 3.33 |
| `unit.war_hound` | 0.69 × 1.40 × 2.26 | 0.57 × 1.15 × 1.86 |
| `unit.fishing_boat` | 1.35 × 1.88 × 2.45 | 1.46 × 2.03 × 2.64 |
| `unit.scout_skiff` | 1.18 × 2.25 × 2.59 | 1.27 × 2.43 × 2.79 |
| `unit.fire_ship` | 1.35 × 2.23 × 3.02 | 1.46 × 2.40 × 3.27 |
| `unit.ram_ship` | 1.40 × 2.41 × 3.50 | 1.54 × 2.66 × 3.85 |
| `unit.war_galley` | 1.44 × 2.92 × 4.00 | 1.61 × 3.27 × 4.48 |
| `unit.ballista_galley` | 1.45 × 2.91 × 4.36 | 1.63 × 3.25 × 4.88 |
| `unit.merchant_cog` | 1.38 × 3.33 × 3.61 | 1.52 × 3.66 × 3.97 |
| `unit.turtle_ship` | 1.49 × 2.58 × 4.32 | 1.67 × 2.88 × 4.84 |
| `unit.transport_ship` | 1.54 × 2.82 × 3.95 | 1.73 × 3.15 × 4.42 |
| `unit.bombard_galleon` | 1.51 × 3.81 × 4.40 | 1.72 × 4.34 × 5.02 |
| `unit.flagship` | 1.48 × 4.00 × 4.43 | 1.72 × 4.63 × 5.14 |

Full per-key before/after dumps are in `/tmp/opencode/scale_review/before.txt` and `after.txt` (temporary, outside repo). Hero/infantry total-height ratio: `hero.knight` 2.20 m vs `unit.swordsman` 1.81 m = **1.22x** (was 1.01x). Ships: flagship 5.14 m long vs dock width 3.3 m (1.56x), flagship beam 1.72 m vs 2.6 m minimum river width; flagship/bombard galleon heights 4.63/4.34 m now exceed the 4.39 m shipyard.

No gameplay footprints, costs, stats, collision or selection radii were changed.

---

## 4. Screenshots inspected (X11, llvmpipe, 1600×900, `DISPLAY=:99`)

Probe scripts live in `/tmp/opencode/scale_review/` (`probe_visual.gd`, `probe_gallery.gd`), outside the repo. Ground is a 1.1 m tile grid; building gameplay footprints drawn as yellow wireframe pads.

| File | Content | Assessment |
|---|---|---|
| `before_lineup.png` / `after_lineup.png` | Heroes, 8 core units, hound, 2 trees; cavalry, mounted knight, siege, 3 ships; Town Center, house, barracks, watchtower, stone wall, gate, campfire, dock, resource camp with footprint pads. | Before: soldiers as tall as house eaves, infantry row wider than building fronts. After: humans ~40–45% of house roof height, clear gap between 1.8 m foot and 2.2 m hero, soldiers fit their shadow/ground footprint, hero capes/plumes still readable, campfire compact, dock front fits 3.3 m pad, watchtower/wall/gate line up flush. |
| `before_village.png` / `after_village.png` (32 m RTS camera) and `..._village_close.png` (18 m) | Town center cluster with 2.2 m/3.3 m buildings, wall + guard tower, trees, 19-unit mixed line including hero and cavalry. | Before: army blob dominated the village, units as wide as doorways. After: settlement reads as the landmark cluster, units are ~35–50 px at default zoom and still distinguishable by silhouette/team colour; hero is the tallest foot model; trees now clearly taller than houses and units. |
| `before_naval.png` / `after_naval.png` | Dock, shipyard, 11 ships, shore units, siege (water/land boundary). | Before: shipyard taller than almost every ship; small boats toy-like. After: ships have clear small→capital progression; flagship/galleon dominate the harbor, boats still fit beside the dock; keels sit in the water plane, no clipping into dock or shoreline at probe spacing. |
| `before_gallery.png` / `after_gallery.png` | Live `res://scenes/bootstrap/content_gallery.tscn` scene (auto-layout gallery with all 131 exhibits). | Layout auto-fit still succeeds after scaling; no clipped rows, headings or labels; ships visibly larger, heroes/units slightly smaller, buildings tighter. |

Notes: the probe shots were rendered while other agents' palette work was landing (`after_*` shows the newer warm town-center roof, unrelated to this task). `building.ballista_tower` was tuned from 0.83 to 0.82 after the `after_*` captures; it is not part of the probe line-up and its final size was verified by the headless probe. No in-match skirmish screenshot was taken (avoided concurrent HUD/menus WIP).

---

## 5. Validation (exact commands / results)

| Check | Command | Result |
|---|---|---|
| Script parse | `godot --headless --path . --check-only --script res://<file>` for `model_scale_policy.gd`, `placeholder_model_factory.gd`, `skirmish_unit_entity.gd` | PASS (no parse/script errors) |
| Class cache refresh | `timeout 120 godot --headless --path . --editor --quit` | PASS |
| Headless AABB before/after probe | `godot --headless --path . --script /tmp/opencode/scale_review/probe_scale.gd` | PASS (all 73 character keys + 40 building keys + bridge/ditch measured; output in `/tmp/opencode/scale_review/{before,after}.txt`) |
| Scale assertions (thresholds) | `godot --headless --path . --script /tmp/opencode/scale_review/probe_assert.gd` | **PASS** (`SCALE_ASSERT_RESULT fails=0`: classification coverage 73/73 chars, 40/40 buildings; footprint ratios 0.90–1.28; watchtower 2.15 vs stone wall 2.14; gates 4.34/4.40; hero/swordsman 1.22x; ships 2.64–5.14 m with flagship beam 1.72 m; tower heights 4.15 < 4.21 < 4.38; TC tallest 7.50; root scales 0.96/0.80/0.84/1.12; rig anchors applied) |
| Targeted tests | `SUITES="res://tests/unit/test_procedural_animation_continuity.gd,res://tests/unit/test_combat_rules.gd,res://tests/unit/test_harvest_logic.gd" timeout 240 godot --headless --path . --script res://tests/run_suites.gd` | **PASS** — `SUITES: 22 tests, 0 failed` (includes rig coverage, animation continuity, weapon poses, worker states, combat rules, harvest/entity smoke) |
| Content validator | `timeout 120 godot --headless --path . --script res://tools/run_content_validation.gd` | **PASS** — `RESULT: PASSED (0 error(s), 0 warning(s))` |
| Hygiene | `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 godot --headless --path . --script res://tests/run_suites.gd` | **2/4 pass; 2 failures are outside this task's ownership** — `test_public_functions_are_fully_typed` fails on `scripts/presentation/menus/lobby_roster_model.gd` (lines 142/162/822) and `scripts/presentation/menus/skirmish_lobby.gd` (lines 226/982); `test_script_size_budget` fails on `skirmish_lobby.gd` at 1001 lines. Both files are concurrently modified by another agent (` M` in git status before this task). `test_scripts_are_discoverable_and_non_empty` and `test_scripts_have_no_debug_or_unfinished_markers` PASS. This task's files are 155 / 682 / 959 lines (≤1000) and fully typed. |
| Diff whitespace | `git diff --check -- scripts/presentation/content/placeholder_model_factory.gd scripts/entities/skirmish/skirmish_unit_entity.gd` (new file is untracked) | PASS (exit 0, no output) |

---

## 6. Risks / limitations / recommended follow-ups

1. **Health-bar world anchors (not owned here).** `scripts/presentation/skirmish/health_bar_rules.gd` uses fixed unit anchors: `UNIT_ANCHOR_HEIGHT = 2.55`, `UNIT_LARGE_ANCHOR_HEIGHT = 3.05`, `NAVAL_ANCHOR_HEIGHT = 2.9`, `HERO_ANCHOR_HEIGHT = 3.25`, and building clamp min 3.2. With units now 1.55–2.0 m tall (heroes 2.2 m, cavalry 2.6 m, ships up to 4.63 m, campfire 1.24 m) bars will float higher above units and small buildings than before. Recommend HUD owner retune to ~1.9 / 2.6 / 3.6 / 2.5 and lower building min clamp (~1.8), or derive from measured visual top. Not edited because hero/HUD and skirmish HUD files are owned by other agents and no tests currently pin these values.
2. **Hero third-person camera pivot.** `hero_third_person_controller.gd` uses `PIVOT_HEIGHT = 1.75`; hero scale 0.96 keeps body top ≈1.75 m so framing stays close, but the helmet/plume top is now ~1.88–2.1 m. If the hero camera owner wants eye-level framing, lower the pivot ~0.1–0.15 m; not edited here.
3. **Ship selection radius.** Ships keep the generic `get_selection_radius()` of 0.55 (and ring radius 0.67) even though hulls are now 2.6–5.1 m long. Selection rings therefore sit under the center of the hull rather than enclosing it. Changing this would alter picking/placement rules and was intentionally left untouched; recommend a visual-only or gameplay-reviewed naval selection radius follow-up.
4. **Guard tower overhang.** `building.guard_tower` is 2.82 m wide on a 2.2 m footprint (ratio 1.28, 0.31 m per side) — the largest remaining overhang, kept so the upgrade stays wider/taller than the 2.15 m watchtower while its height remains below the ballista tower. Could be reduced by a future model-specific base narrowing or footprint change (not done; gameplay footprint unchanged).
5. **Watchtower extra local scale.** The watchtower builder already authored a 0.62 root/inner scale; the policy multiplies it by 0.86. Final rendered width was verified (2.15 m vs wall 2.14 m) and foundation slabs for watchtower/walls now match (max(model, 2.2)+0.12).
6. **Test coverage.** No repo test was added for the new policy (tests are outside ownership and concurrent work is active). Recommend promoting the checks from `/tmp/opencode/scale_review/probe_assert.gd` (classification coverage, footprint ratio bounds 0.90–1.20/guard 1.28, hero > infantry, fort width alignment, ship length ordering) into `tests/unit/` once the worktree is quiet. Concurrent menu WIP blocks a green full hygiene run at the moment.
7. **Not visually verified:** actual skirmish match HUD screenshot with the new health-bar offsets, construction/upgrade ghost overlays, and hero third-person view. Gallery, line-up, village (32 m/18 m) and naval X11 captures were inspected.
