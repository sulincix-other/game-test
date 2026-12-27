# Contextual World Health Bars (buildings + soldiers)

Date: 2026-12-28
Status: implemented, headless tests passing (exact runs below), screenshots rendered at 1600×900
Scope: presentation-only. No gameplay state, simulation rule, data file, world method or input handling was changed.

## 1. What the feature does

Skirmish matches now draw readable, AoE2-style health bars **in screen space above
the 3D world** for buildings and soldiers, but **only while a bar is contextually
needed**:

- a building that is **under construction** (health fill + gold progress strip),
  **being upgraded in place** (health fill + teal progress strip), **damaged**,
  **recently damaged** (3.0 s linger after healing), or **just completed**
  (2.5 s linger at full health);
- a **soldier** (any non-worker combat unit, including ships, siege, support
  casters, heroes, and enemy/allied units) that is **selected**, **attacking**
  (attack task or attack cooldown running), **damaged**, or **recently in
  combat/damaged** (4.0 s linger).

Full-health, idle, finished buildings and full-health idle unselected soldiers
show **nothing**, keeping the golden-hour battlefield clean. The local hero's
own bar is hidden while hero mode is active because `HeroModeOverlay` already
shows the hero's health in its overlay card.

The Turkish request was: *"yeni inşa edilen binalarda ve savaştaki askerlerin
üstünde can barı göster. sadece gerektiğinde gözüksün."* — "show a health bar
above newly constructed buildings and soldiers in combat; it should only appear
when needed."

## 2. Owner / architecture

| Layer | File | Responsibility |
|---|---|---|
| Pure rules | `scripts/presentation/skirmish/health_bar_rules.gd` (`class_name HealthBarRules`) | `Observation` snapshot type, visibility decisions, linger windows, secondary-progress strip, deterministic priority/cap ranking, fade step, bar geometry/anchors, zoom scaling, screen-margin visibility. No scene-tree access; unit-testable. |
| Rendering + tracking | `scripts/presentation/skirmish/world_health_bar_layer.gd` (`class_name WorldHealthBarLayer extends CanvasLayer`) | CanvasLayer (`layer = 8`, over the 3D world, **below HUD layer 10**, hero overlay 12, pause 30), one full-rect `Control` with `mouse_filter = IGNORE`, `focus_mode = NONE`, painting via `_draw()`. Polls read-only entity state, tracks per-entity event timestamps on its own monotonic clock, projects anchors with the active camera, fades bars in/out, enforces the cap. |
| Match wiring | `scripts/presentation/skirmish/skirmish_match.gd` (small hunks only) | Creates `WorldHealthBars` once in `_ready()` right after `CarryIndicators`, calls `configure(world, active-camera provider, LOCAL_PLAYER_ID, selection)`, forwards hero-mode changes, pause pauses/hides it, match end clears/stops it, exposes `get_world_health_bar_layer()`. |

All authority stays in `SkirmishWorld` / `UnitState` / `BuildingEntity`: the
layer only calls read-only getters (`get_health`, `get_max_health`,
`is_alive`, `is_entity_visible_to`, `get_selectables`, `is_hostile`,
`get_task`, `get_attack_cooldown`, `is_constructed`, `get_construction_progress`,
`get_upgrade_progress`, `get_visual_root`, `get_selection_radius`, …), all via
duck-typed `has_method` guards. It never calls a gameplay mutator and never
captures input.

### Match hook summary (already applied in `skirmish_match.gd`)

1. `var _world_health_bars: WorldHealthBarLayer = null`
2. `_ready()`: create + `add_child` + `configure(_world, Callable(self, "_get_active_world_camera"), LOCAL_PLAYER_ID, _selection)`
3. `get_world_health_bar_layer() -> WorldHealthBarLayer`
4. `_get_active_world_camera()`: returns `_hero_controller.get_camera()` while hero mode is active, else `_camera_rig.get_camera()`
5. `_set_menu_paused(paused)`: `set_auto_process(not paused)` + `set_display_enabled(not paused)`
6. `_on_hero_mode_changed(active)`: `set_hero_mode_active(active)`
7. `_on_world_match_ended`: `set_auto_process(false)`, `set_display_enabled(false)`, `clear_all()`

The layer is a child of `SkirmishMatch` alongside other presentation
controllers; it survives until the scene is freed/reloaded on restart. No
world/entity/HUD file needed to be modified.

## 3. Visibility rule matrix

Legend: ✅ shows bar, ❌ hidden (bar fades out in 0.22 s; instant hide if dead or fog-hidden).

### Buildings (all owners, including enemy/neutral, only while visible to the local player)

| State | Bar | Notes |
|---|---|---|
| Under construction (`is_constructed() == false` or `construction_progress < 1`) | ✅ | Blue/red/tan health fill + **gold construction strip** (`secondary_kind = &"construction"`), strip width = `get_construction_progress()`. Shows from the first tick even at 0 % progress. |
| In-place upgrade (`get_upgrade_progress() > 0`) | ✅ | Health fill + **teal upgrade strip** (`secondary_kind = &"upgrade"`), strip width = `get_upgrade_progress()`. Strip disappears with the bar once the upgrade finishes (heals to full). |
| Damaged (`health / max < 1 − 0.005`) | ✅ | Stays as long as the building is damaged, regardless of timers. |
| Healed / full after damage | ✅ → ❌ | Stays 3.0 s (`BUILDING_DAMAGE_LINGER`) since the last health-ratio drop, then fades out. |
| Just completed construction | ✅ → ❌ | 2.5 s (`BUILDING_COMPLETE_LINGER`) at full health: detected by polling `is_constructed()` and by the entity's `construction_completed` signal. Pre-built/spawned-complete buildings (Town Center at start, `_spawn_building(..., true)`) do **not** trigger the linger. |
| Full-health, finished, no recent event, even if **selected** | ❌ | Choice: selection ring, HUD selection card and HUD hero panel already show health; adding a bar on a pristine building would violate "only when needed". |
| Dead | ❌ | Tracking entry removed immediately. |
| Hidden by fog of war | ❌ | Not tracked while hidden; no ghost bar leaks unseen enemy buildings. Explored ghost meshes are not live entities and are never iterated (`get_selectables()`). |

### Soldiers — units of kind `&"unit"` that are not workers

Included: militia/infantry, ranged, cavalry, siege, support (healer/monk/priest/banner bearer), warships (naval, non-worker), heroes (own and enemy).  
Excluded: workers (`is_worker()`: `unit.worker`, `unit.fishing_boat`, any worker-role ship), resource nodes, trees, rocks, sheep/deer/boar/fish (not `&"unit"` or never selectable combat units).

| State | Bar | Notes |
|---|---|---|
| Selected (alive, visible) | ✅ | Selected soldier bars are 7 px tall with a warm gold border; `SkirmishSelection` selects also set the entity's `is_selected()` flag, both are checked. |
| Attack task (`get_task() == &"attack"`) | ✅ | Covers ordered attacks, auto-attack and attack-move attacks (attack-move sets the same task while engaging). |
| Attack cooldown counting down (`get_attack_cooldown() > 0.001`) | ✅ | Refreshes the combat timestamp every tick the cooldown is active, so the bar stays through the swing and into the 4.0 s linger. |
| Damaged (`ratio < 1 − 0.005`) | ✅ | Shown even while idle/out of combat; hides only when healed to full **and** the 4.0 s linger ends. |
| Recently attacked / damaged / left combat | ✅ → ❌ | 4.0 s (`UNIT_COMBAT_LINGER`) since the last attack task, attack cooldown or health-ratio drop; covers post-fight fade-out and heal-to-full after a hit. |
| Full-health, idle, not in combat, not selected | ❌ | Includes workers gathering/building (workers never get bars), idle heroes in RTS mode, full-health ships. |
| Own hero while **hero mode** is active | ❌ | Hidden even if selected/damaged/in combat; `HeroModeOverlay` health card + HUD hero panel show health. Own hero bar returns in RTS mode when selected/damaged/in combat. Enemy/allied heroes keep the normal rules in hero mode. |
| Dead / hidden by fog | ❌ | Entry dropped the same tick; fog-hidden enemies never get a fading ghost bar. |

### World-level rules

| Condition | Behaviour |
|---|---|
| Local player | `LOCAL_PLAYER_ID` (1) from `SkirmishMatch`; own + allied (`not world.is_hostile`) = blue fill, hostile = red fill, neutral (`owner_player_id <= 0`) = tan. |
| Fog of war | `world.is_entity_visible_to(player_id, entity)` every tick. Fog off returns true for everything. On becoming hidden the entry is erased and the bar disappears immediately (no 0.22 s ghost fade). |
| Camera | Active camera comes from a provider: RTS rig camera, or the third-person hero camera while hero mode is active; projection follows the switch automatically. Bars behind the camera (`is_position_behind`) or outside the viewport + 28 px margin are skipped (not clamped to the edge). |
| Hero mode | World bars keep projecting through the hero camera for combatants/damaged entities in view; only the local hero's own bar is suppressed. |
| Pause menu / settings overlay | `set_auto_process(false)` + `set_display_enabled(false)` → canvas hidden, frozen bars never sit under the pause overlay. Resume re-enables both. |
| Match over | Layer cleared, auto-process stopped and canvas hidden; result overlay is clean. |
| Restart / scene reload | New scene creates a fresh layer; `configure()` resets clock/entries/caches. |

## 4. Constants and timing

| Constant | Value | Meaning |
|---|---|---|
| `BUILDING_DAMAGE_LINGER` | 3.0 s | Building bar survives this long after the last health-ratio drop (heal linger). |
| `BUILDING_COMPLETE_LINGER` | 2.5 s | Newly completed building bar linger at full health. |
| `UNIT_COMBAT_LINGER` | 4.0 s | Soldier bar survival after last attack task / cooldown / damage event. |
| `DAMAGED_EPSILON` | 0.005 | Ratio shortfall counted as "damaged" (0.5 %; sub-pixel scratch ignored). |
| `HEALTH_DROP_EPSILON` | 0.0005 | Ratio drop required to register a new damage event between polls. |
| `FADE_IN_SECONDS` / `FADE_OUT_SECONDS` | 0.15 s / 0.22 s | Linear alpha fade; bars drawn while `alpha > 0.004`. |
| `MAX_VISIBLE_BARS` | 64 | Hard cap over all painted bars (needed bars first, then fading bars). |
| `SCREEN_MARGIN` | 28 px | Anchors beyond viewport + margin are not drawn. |

Damage events are detected by polling the health **ratio** each tick
(`ratio < last_ratio − 0.0005`), so max-health rescales that preserve the ratio
do not false-trigger, heals never trigger, and upgrades that raise max health
and heal do not register as damage. New entries seed their timers from the
current state (already damaged → damage/combat linger starts now; already in
attack task/cooldown → combat timer starts now; pre-built complete building →
**no** completion linger).

## 5. Priority, cap and draw order

`HealthBarRules.priority(obs)` (higher wins; deterministic):

| Situation | Score contribution |
|---|---|
| Selected (any) | +25 |
| Building under construction | +50 |
| Building upgrading | +46 |
| Building damaged | +24 + 40 × damage fraction |
| Soldier attacking / on cooldown | +30 |
| Soldier damaged | +12 + 28 × damage fraction |
| Combat linger (soldier) | up to +6 × remaining fraction |
| Damage linger (soldier) | up to +4 × remaining fraction |
| Hero soldier | +4 |
| Building damage linger | up to +6 × remaining fraction |
| Building completion linger | +6 + up to +8 × remaining fraction |

`rank_observations(observations, MAX_VISIBLE_BARS)` sorts by priority
descending, then entity id ascending, and truncates. The layer applies the cap
to **all** painted bars: needed bars sorted first, then fade-outs filling any
leftover slots. Paint order is the reverse (low priority first, urgent bars on
top; tie-break entity id descending), so overlaps resolve deterministically.
`get_bar_ids()` returns sorted ids for tests.

## 6. Colours and geometry

| Element | Value |
|---|---|
| Own / allied health fill | `#3c92f6` (vivid blue, matching Player 1's team palette) |
| Enemy health fill | `#ec473a` (vivid red) |
| Neutral health fill | `#d6c28f` (sand) |
| Bar track (lost health) | `#1b1511` at 92 % alpha |
| Border (normal) | `#090807` at 96 % alpha, 2 px |
| Border (selected soldier) | `#ffdb8c` warm gold, 2 px; fill row grows 5 → 7 px |
| Health top highlight / right shade | +38 % lightened 1 px hairline at 55 % alpha, −34 % darkened 1 px edge at 70 % alpha |
| Construction strip | `#f5b84a` gold, 3 px tall, 1 px gap below health row |
| Upgrade strip | `#6bdbcc` teal, 3 px tall, 1 px gap below health row |

Geometry (pixels, before camera-distance zoom):

- Unit bar width: 38 px (foot/ranged/support), 44 px (selection radius ≥ 0.7: cavalry/siege), 46 px (hero); clamped 26–56 px after zoom.
- Building bar width: `clamp(max(footprint.x, footprint.y) × 11 + 32, 56, 84)` → 2.2 m ≈ 56 px, 3.3 m ≈ 68 px, 4.4 m (Town Center) ≈ 80 px; clamped 48–96 px after zoom.
- Zoom factor: camera-distance mapping 12 m → 1.15, 60 m → 0.85, clamped; default RTS zoom (32–34 m from anchor) ≈ 0.97–1.0. Hero-camera close-ups stay within the clamps.
- Total height: 2 px border + 5 px fill (7 px when selected/hero) + optional 1 px gap + 3 px strip → 9 px normal, 11 px selected/hero, 13 px with progress strip.
- Anchor point is the bar's bottom-centre; the bar sits completely above the projected anchor (`rect.end.y == anchor.y`).

World anchor heights (metres above the entity origin, which already includes
terrain height):

- Units: 2.55 (foot), 3.05 (large radius ≥ 0.7: cavalry/siege), 2.9 (ships, above mast/deck), 3.25 (heroes). Chosen from a headless probe of all 68 unit models' visual AABBs (typical bodies 2.2–2.5 m, banners/pikes 3.0–3.5 m; bars clear the bodies without sitting on banner tips).
- Buildings: highest visible `MeshInstance3D` AABB top under `get_visual_root()` (local-space recursion, cached per entity keyed by visual-root instance id + model key + constructed flag) **+ 1.1 m** clear air, clamped 3.2–9.5 m. Fallback when no visual mesh is available: `clamp(3.4 + 0.85 × max(footprint.x, footprint.y), 3.2, 9.5)`. Measured tops: campfire 2.9 m, barracks 4.05 m, watchtower 4.82 m, Town Center 7.5 m, grand bastion 6.8 m.

## 7. Rendering details and performance

- `WorldHealthBarLayer` (CanvasLayer 8) holds one `BarsCanvas` Control with full-rect anchors, `mouse_filter = MOUSE_FILTER_IGNORE`, `focus_mode = FOCUS_NONE`; it never consumes clicks or keys.
- `advance(delta)` is the single deterministic tick: advance layer clock → collect selectable units/buildings sorted by entity id → read-only observations (drop invisible/dead entries) → rank/cap → fade alphas → project anchors → build `BarDraw` records → queue `_draw` only when bars exist or the last bar just vanished. `_process(delta)` calls `advance(delta)` when auto-process is on; tests disable it and step manually alongside `world.advance()`.
- `_draw()` paints: dark border rect → track rect → health fill (+ highlight/shade) → optional progress strip. No per-bar Control nodes, no allocations per draw beyond the record list (≤ 64 records).
- Candidates are only units + buildings from `world.get_selectables()`; resource nodes and other kinds are filtered out before any observation work.
- Building visual AABBs are computed once per building visual state and cached; per-tick anchor lookup is a dictionary read.
- Idle camp with zero bars: one `get_selectables()` scan + observation pass per frame, canvas not redrawn. Cost measured in headless benchmark: see §8 perf probe.

## 8. Tests

### Pure rules — `tests/unit/test_health_bar_rules.gd` (21 tests)

Construction site always shows with gold strip and live progress/health fill;
pre-built full-health selected building stays hidden; newly completed building
lingers 2.5 s then hides; damaged building shows, sub-epsilon scratch ignored,
heal lingers 3.0 s then hides; upgrade shows teal strip with progress and hides
when done; dead and fog-hidden buildings never show; idle full-health soldier
hidden; attack task / cooldown show; combat linger 4.0 s show/hide; damaged
soldier shows and heal linger expires; selected soldier shows while workers
(including fishing boat) never show; ships, own/enemy heroes in RTS and hero
mode, unknown kinds (animals/resources); fog filter for soldiers; priority
ordering (construction / damaged building / active combat / hurt soldier >
selected idle > linger); deterministic cap ranking with 90 observations (64
kept, priority desc + id asc, repeatable, sites survive cap, lowest ids win
ties); hidden observations never ranked; fade timings; widths and zoom clamps;
heights and bar rect above anchor; screen margin visibility; anchor heights.

### Integration — `tests/integration/test_world_health_bars.gd` (5 tests, real `skirmish_match.tscn`)

1. `test_layer_setup_layer_order_and_input_passthrough` — layer exists, layer index 8 below HUD 10, `MOUSE_FILTER_IGNORE`, `FOCUS_NONE`, auto-process toggled off by test, canvas visible, zero bars before first tick.
2. `test_building_construction_completion_damage_and_upgrade_bars` (fog off) — home building clean → site bar with construction strip, 0.5 progress mirrored → completion linger present after ~2.4 s, gone after 2.8 s → pre-built barracks hidden → damage to 60 % shows blue bar, geometry above entity inside viewport → heal to full lingers inside 3.0 s window, gone after 3.2 s → `begin_upgrade`/`advance_upgrade`/`complete_upgrade` shows teal upgrade strip matching live progress, hides after completion.
3. `test_soldier_combat_selection_linger_colors_and_hero_mode` (fog off) — idle full-health own/enemy hidden → selection shows blue bar with geometry → deselect hides → damaged enemy shows red bar at 75 % → heal linger > 3.6 s then hidden after 4.7 s → mutual `request_attack` shows both bars (blue vs red) → `request_stop` + heal lingers 2.2 s, gone after 5.8 s → damaged selected worker excluded → selected own hero bar in RTS, hidden in hero mode with projection following `HeroThirdPersonController.get_camera()`, returns after exit.
4. `test_fog_hides_enemy_bars_until_visible_then_drops_immediately` (fog on) — fighting+damaged enemy unit and enemy construction site in fog: no bars, not tracked; own damaged building still needed → scout reveal shows red unit bar and red construction bar → killing scout hides both in the very next tick (no ghost fade, untracked) → own damaged building shows when camera looks at it under fog → camera back at enemy base: still needed but off-screen bar skipped.
5. `test_pause_match_over_bar_cap_and_many_unit_cost` — damaged building bar → `open_pause_menu` hides canvas, zero drawn bars, auto-process off → `close_pause_menu` restores → 72 extra soldiers (mixed owners, varied damage): drawn count ≤ 64, all drawn ids live, average layer tick over 10 ticks ≤ 40 ms, identical id list across ticks → enemy Town Center destroyed ends match: canvas hidden, zero bars, zero tracked, auto-process off.

Fog-specific assumptions: the enemy-only start has no Campfire (Town Center only), so the match-over check destroys the enemy Town Center; the Town Center auto-fires (6 dmg, 7.5 m) so the combat test fights in the open 13 m south of the player Town Center and the hero-mode test uses a fresh match.

### Commands run and exact results

| Check | Command (engine `/home/a/test/Godot_v4.8-stable_linux.x86_64`) | Result |
|---|---|---|
| Import / parse check | `--headless --import` | Clean (no parse errors) once concurrent edits settled |
| Rules + integration + smoke suites | `SUITES="res://tests/unit/test_health_bar_rules.gd,res://tests/integration/test_world_health_bars.gd,res://tests/integration/test_skirmish_animations.gd,res://tests/integration/test_hero_mode.gd,res://tests/unit/test_camera_controller.gd,res://tests/unit/test_ui_copy_hygiene.gd" ... --script res://tests/run_suites.gd` | **59 tests, 0 failed** — log `/tmp/opencode/health_bars/final_suites.log` (rules 21 + integration 5 pass; all four smoke suites pass) |
| Rules + integration only (pre-margin-change run) | same runner, two suites | **26 tests, 0 failed** — `/tmp/opencode/health_bars/both_test.log` |
| Content validator | `--headless --script res://tools/run_content_validation.gd` | **PASSED, 0 errors, 0 warnings** (197 `.tres`, 8 registry maps, 153 entries) — `/tmp/opencode/health_bars/content_validator.log` |
| Code hygiene (run last) | `SUITES="res://tests/unit/test_code_hygiene.gd"` | **3 of 4 pass**; sole failure is another agent's in-flight file `res://scripts/presentation/menus/server_browser.gd: 1022 lines (budget 1000)`. Typed public APIs, no debug/unfinished markers and discoverability all pass for the new files (422 + 914 + 385 + 445 lines). Log `/tmp/opencode/health_bars/hygiene_test.log` |

Performance probe (`/tmp/opencode/health_bars/probe_perf.gd`, headless debug
build, 300 ticks averaged, 1600×900-equivalent camera): idle camp (no bars
needed) **0.65 ms/tick**; stress scene with 206 units (200 added damaged
soldiers, 64 bars drawn, 127 tracked entries, camera pulled back to 58 m)
**12.76 ms/tick**. The integration test separately bounds the 72-soldier case
at ≤ 40 ms/tick and passes comfortably.

Notes on test environment: other agents were editing unrelated files concurrently
(e.g. `scripts/domain/maps/multiplayer_map_builder.gd`, HUD territory panel),
which occasionally produced transient parse errors during import/render runs;
the final logs above were captured after the affected files compiled again. No
full-suite run was performed by this task.

## 9. Rendered screenshots (1600×900, `/tmp/opencode/health_bars/`)

Capture script: `/tmp/opencode/health_bars/capture_health_bars.gd` (real
`skirmish_match.tscn`, AI disabled, deterministic lockstep `world.advance` +
`layer.advance`, `DISPLAY=:2`, OpenGL 4.6 AMD). Log: `capture.log`.

| File | Content | Observed |
|---|---|---|
| `01_idle_clean_no_bars.png` | Player camp at match start, nothing selected/damaged | 0 bars drawn; clean golden-hour scene with HUD. |
| `02_construction_and_just_completed.png` | Barracks construction site (42 % built) + Workshop completed 0.55 s earlier | 2 bars: site = blue health row + gold strip at 42 %; workshop = blue full-health linger bar. Both float above scaffold/roof. |
| `03_damaged_and_upgrading_buildings.png` | 50 % damaged own barracks, 65 % damaged enemy barracks, Archery Range upgrading at ~47 % (plus the lingering site/workshop from shot 2) | 5 bars: blue partial, red partial, blue + teal upgrade strip, site + linger. Clear separation above roofs after raising building clearance to 1.1 m. |
| `04_units_in_combat.png` | 4 own vs 4 enemy soldiers (militia ×2, cavalry, archer each) fighting in the open; own group selected; explicit damage on cavalry/spearman/cavalry | 8 bars: own blue with gold selected border and 7 px fill, enemy red; wider bars on cavalry; readable over grass; melee clump bars overlap slightly. |
| `05_hero_mode_enemy_bars.png` | Fresh match, hero mode, hero selected, three engaged damaged enemies spawned 8–12 m ahead of the hero camera | 3 red enemy bars projected through the hero camera; own hero has **no** world bar (0 for hero id), overlay card and HUD hero panel show 650/650. |
| `crop_02_site.png`, `crop_02_workshop.png`, `crop_03_enemy.png`, `crop_03_upgrade.png` | 4–5× nearest-neighbour crops used to inspect pixels | Confirm 2 px near-black border, blue/red fill, top highlight/edge shade, gold construction strip, teal upgrade strip, 5 px vs 7 px height. |

Readability notes from inspecting the shots:

- At the default RTS zoom, bars are compact (38 px unit / 56–80 px building)
  and clearly readable against grass, water edges and golden trees thanks to
  the near-black border and dark track.
- Blue vs red is immediately distinguishable; selected gold border reads well
  even over bright foliage.
- Building bars initially crossed the roof ridge by a few pixels at +0.55 m
  clearance; raised `BUILDING_VISUAL_MARGIN` to 1.1 m so every roof bar floats
  visibly above the model.
- Melee clumps stack several bars at similar head heights; they remain legible
  for small groups but can overlap in large blobs (see limitations).

## 10. Known limitations / notes

- **No de-overlap pass** for bars in dense melee clumps or tightly packed
  buildings; deterministic priority decides which bars paint on top, and the
  64-bar cap prevents unbounded clutter.
- **Workers and animals** intentionally never show bars (even when damaged or
  selected), matching "soldiers" in the request; their health remains visible
  through the HUD selection card when selected.
- **Selection alone** does not add a bar to a pristine finished building
  (HUD card covers it); selected soldiers do get bars (common RTS behavior for
  group health reading).
- **Fade-out** is 0.22 s; the integration test waits a few ticks beyond each
  linger window before asserting absence. Fog loss and death hide immediately.
- **Hero camera projection**: third-person close-ups can show bars for distant
  combatants/damaged buildings that are still in view; this is intended
  ("keep bars for entities in view/combat except own hero"), and full-health
  idle entities stay clean.
- **Zoom scaling** uses camera-to-anchor distance per bar, so bars near the
  bottom of the RTS view are marginally larger than bars at the top (natural
  perspective cue, clamped 0.85–1.15).
- **Headless tests** verify logic, projection geometry, colors, counts and
  thresholds; they do not measure GPU draw time. The layer draws at most 64
  flat rects per frame (a few hundred vertices), negligible next to the 3D
  scene.
- **Performance**: idle camp ticks cost ~0.65 ms; a 206-unit stress scene costs
  ~12.8 ms/tick in headless debug GDScript, which is acceptable for rare mass
  battles but leaves little frame budget at 60 FPS if hundreds of units are
  ever active at once. If profiling on target hardware shows pressure, the
  cheapest next win is throttling observation polling to 20–30 Hz while still
  projecting/drawing bars every frame (event timestamps would be at most
  33 ms late, invisible next to the 3.0–4.0 s linger windows), and/or using
  direct typed getters for `SkirmishUnitEntity`/`BuildingEntity` instead of
  duck-typed `call()` lookups in `_observe`.
- **Hygiene**: `test_code_hygiene.gd` run last passes 3/4; the only failure is
  `res://scripts/presentation/menus/server_browser.gd` at 1022 lines, owned by
  another in-flight agent (not touched by this task).
- **No full-suite run** was executed in this task; broader regression status
  is owned by the lead session.
- Other agents modified HUD/territory/map files concurrently; shots 02–05 show
  the HUD as it existed in the working tree at capture time (territory panel
  and first-match tip are their work, not part of this feature).

## 11. Suggested next step

- Optional polish: vertical de-overlap/stagger for bars within a few pixels of
  each other inside a melee blob, and/or a tiny damage flash on the health row
  when a drop is detected. Both are pure presentation and would extend
  `HealthBarRules` + `_draw_single_bar` without touching gameplay.
