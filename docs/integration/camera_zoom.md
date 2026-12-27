# RTS Camera View Distance / Max Zoom Expansion (CAMERA-ZOOM)

Scope: extend the presentation-only RTS camera view distance and maximum
zoom-out limit, scale zoom/pan feel for the wider range, keep focus bounds and
clamps intact, verify far-zoom visual integrity in a rendered 1600x900 skirmish
match, and record any culling/shadow follow-ups for ENV-AOE2 / MAP-RECOVERY.

## Files changed (all owned)

| File | Change |
|---|---|
| `scripts/presentation/camera/rts_camera_controller.gd` | New defaults: `min_distance` 12, `max_distance` 60, `starting_distance` 32, `zoom_step` 4.0 (nominal metres per notch **at** `starting_distance`). Proportional zoom step (`get_zoom_step_at_distance`), distance-scaled pan (`get_distance_pan_multiplier`), `_ensure_camera` now re-applies FOV/far even when cached and raises a legacy 150 m far plane to `CAMERA_FAR` (400). Public API unchanged (`zoom_by`, `configure_bounds`, `set_focus_immediate`, `get_effective_pan_speed`, `get_effective_zoom_step`, `get_effective_rotation_speed`, `is_edge_pan_active`, `pan_by_world_offset`, `rotate_by`, `get_focus_point`, `get_yaw_radians`, `get_camera`). |
| `scenes/match/skirmish_match.tscn` | `CameraRig`: `max_distance` 36 -> 60, `starting_distance` 23 -> 32; `min_distance` stays 12; pitch 48/yaw 35 unchanged. Environment/Sun untouched (see shadows below). |
| `scenes/match/dedicated_duel.tscn` | `CameraRig`: explicit `min_distance = 12`, `max_distance = 60`, `starting_distance` 20 -> 32 (was inheriting the old 10/26 script defaults). |
| `tests/unit/test_camera_controller.gd` | 7 new tests (14 total, old 7 kept unchanged and still passing): expanded defaults, scene export targets, legacy far-plane raise, proportional step + wheel notch counts, max-zoom wheel/ground/aim sanity, programmatic min/max changes, distance-scaled pan, huge-map focus bounds + max-zoom footprint. |
| `docs/integration/camera_zoom.md` | This note. |

No edits to `skirmish_match.gd`, `visibility_culling_*`, `scenery_detail_lod`,
`atmosphere_director.gd`, map/forest/env files, HUD or hero camera scripts.
No git commit/push.

## Before / after values

| Setting | Script default before -> after | `skirmish_match.tscn` before -> after | `dedicated_duel.tscn` before -> after |
|---|---|---|---|
| `min_distance` | 10.0 -> **12.0** | 12.0 -> 12.0 | inherited 10.0 -> **12.0** (explicit) |
| `max_distance` | 26.0 -> **60.0** | 36.0 -> **60.0** | inherited 26.0 -> **60.0** (explicit) |
| `starting_distance` | 19.0 -> **32.0** | 23.0 -> **32.0** | 20.0 -> **32.0** |
| `zoom_step` | 2.0 (linear) -> **4.0 nominal at starting distance** (proportional) | inherited -> 4.0 | inherited -> 4.0 |
| `pan_speed` / `edge_pan_speed` | 18.0 / 20.0 unchanged, now multiplied by distance scale 0.8..1.8 | inherited | inherited |
| Camera3D `far` (tscn) | — | 150.0 unchanged in tscn; runtime **400.0** | 150.0 unchanged in tscn; runtime **400.0** |
| Camera3D `fov` / near | 45.0 / 0.1 | 45.0 / 0.2 | 45.0 / 0.2 |
| Pitch / yaw | 52 deg / 35 deg | 48 deg / 35 deg | inherited 52 deg / 35 deg |

Why the tscn `far` stays 150: `tests/unit/test_environment_visuals.gd:261`
asserts raw scene instantiation `camera.far == 150.0`. The rig's `_ensure_camera`
raises any cached/child camera far plane below `CAMERA_FAR` (400) whenever the
rig enters the tree or processes, so live matches render with far = 400 and
large-map terrain is never clipped at max zoom (verified in logs below).

## Formulas and clamp paths

- **Zoom step (proportional):**
  - `get_effective_zoom_step() = zoom_step * GameSettings.camera_zoom_speed` (unchanged getter semantics: nominal step at `starting_distance`).
  - `get_zoom_step_at_distance(d) = get_effective_zoom_step() * clampf(d / maxf(starting_distance, 0.001), 0.5, 2.0)`.
  - `zoom_by(steps)`: `_distance_target = _clamp_distance(_distance_target - steps * get_zoom_step_at_distance(_distance_target))`. Wheel up = `+1`, wheel down = `-1`.
  - World metres per notch: 2.0 m at d=12, 4.0 m at d=32 (start), 7.5 m at d=60.
  - Wheel notch count at 1.0x setting (tested): **min -> max = 14 notches out**, **max -> min = 12 notches in** (inside the 10-14 comfort target; asymmetry comes from the 0.5x floor below 16 m and the final clamp).
- **Pan (distance-scaled):**
  - `get_distance_pan_multiplier() = clampf(_distance_current / maxf(starting_distance, 0.001), 0.8, 1.8)` (1.0 at start).
  - `get_effective_pan_speed() = pan_speed * GameSettings.camera_pan_speed * multiplier`.
  - Edge pan uses `edge_pan_speed * GameSettings.camera_pan_speed * multiplier`.
  - Effective keyboard pan: 14.4 m/s at 12 m, 18.0 m/s at 32 m, 32.4 m/s at 60 m (edge: 16.0 / 20.0 / 36.0 m/s).
  - Mouse-drag pan is unchanged: `drag_sensitivity * _distance_current` metres per pixel (already distance-proportional: 3.2 m per 40 px at start, 6.0 m at max).
- **Clamp paths:** `_clamp_distance` (resolves inverted limits via min/max) is applied in `zoom_by`, `_initialize_from_exports`, and every `_smooth_toward_targets` tick to both target and current distance. All zoom input (wheel actions in `_unhandled_input`, tests, any programmatic caller) routes through `zoom_by`. There is **no pinch/touch gesture handler** anywhere in the codebase (grep for magnify/gesture/pinch in camera/input returns none), so no separate path needed. Runtime edits to exported `max_distance` / `min_distance` clamp the live distance on the next process frame and immediately on the next `zoom_by` (tested including inverted min/max).
- **Ground / far safety:** camera height = `distance * sin(pitch)`: 44.59 m at 60 m / pitch 48, 47.28 m at pitch 52; camera always sits above the focus and aims at it (tested at min/max/corners). `_ensure_camera` enforces `fov = 45`, `far >= 400`.
- **Bounds:** `configure_bounds(_map.get_playable_bounds())` unchanged. Focus XZ clamps to the playable rect; all four corners of the huge preset (`playable_size` 164x150, `Rect2(-82,-75,164,150)`) are reachable at max zoom without changing distance or aim (tested). At max zoom the visible ground footprint (1600x900, FOV 45):
  - pitch 48: ground from ~24.4 m behind the focus to ~53.4 m beyond it (~77.8 m depth); whole duel playable rect (64x58) fits almost completely when focused at map centre (slight corner cut on the bottom/right; all areas remain reachable by panning). At start 32 m the footprint is ~41.5 m deep, so the new start already shows most of a duel valley.
  - pitch 52 (script/duel default): ~23.8 m behind to ~46.7 m ahead.

### Large-map note / optional `skirmish_match.gd` snippet (NOT applied)

No `skirmish_match.gd` change is required for bounds: it already passes the
full playable rect for every preset, so focus pan reaches every corner and the
max zoom frames ~78 m of ground depth. On 6P/8P/Huge maps the whole map cannot
fit on one screen at 60 m. If a full-map overview on large presets is wanted
later, the lead can apply this in `skirmish_match.gd` right after both
`_camera_rig.configure_bounds(_map.get_playable_bounds())` calls (lines ~82
and ~189):

```gdscript
var _playable: Rect2 = _map.get_playable_bounds()
_camera_rig.configure_bounds(_playable)
# Full-map overview on larger presets: 60 m stays the minimum max zoom.
_camera_rig.max_distance = clampf(_playable.size.length() * 0.62, _camera_rig.max_distance, 120.0)
```

(duel 86.3 -> stays 60, four 68.5, six 85.2, eight 105.3, huge 137.8 -> 120).
Caveats at those distances: far plane 400 is fine, shadow reach is capped at
150 m by `AtmosphereDirector` (far-edge shadows may fade on huge), and the
MultiMesh scenery ranges below become even more out of range.

## Far-zoom visual integrity (rendered 1600x900 skirmish match)

Harness: `DISPLAY=:2`, Godot 4.8 stable, GL Compatibility, AMD RX 7900 XT,
window 1600x900, VSync off for probes. Scripts/logs/shots live in
`/tmp/opencode/camera_zoom/` (`capture_camera_zoom.gd`, `verify_full_map.gd`,
`ab_ranges.gd`, `probe_authored.gd`, `probe_fps.gd`, `capture.log`,
`full_map.log`).

### Shot list (all 1600x900 PNG in `/tmp/opencode/camera_zoom/`)

Live match, default fog-of-war on, authored TestValley direct load (AI on, 60 settle frames):
- `01_min_12.png` - 12 m, spawn focus (-19.5, -14.3), yaw 35.
- `02_start_32.png` - 32 m, spawn focus (new default start).
- `03_old_max_36.png` - 36 m, spawn focus (old max baseline).
- `04_mid_46.png` - 46 m, spawn focus.
- `05_max_60.png` - 60 m, spawn focus (new max).
- `06_max_60_rotated.png` - 60 m, spawn focus, yaw 145.
- `07_max_60_center.png` - 60 m, focus (0,0), yaw 35.
- `08_max_60_corner.png` - 60 m, focus playable corner (-32, -29), yaw 35.
- `09_old_max_36_center.png` - 36 m, focus (0,0), yaw 35.

Full-map visibility (fog disabled via match option, generated duel seed 4242, AI/physics paused):
- `full_01_start_32_spawn.png`, `full_02_old_max_36_center.png`,
  `full_03_mid_46_center.png`, `full_04_max_60_center.png`,
  `full_05_max_60_spawn.png`, `full_06_max_60_rotated.png` (yaw 145),
  `full_07_max_60_corner.png`.

MultiMesh range A/B (same camera, ranges on vs lifted to 0 at runtime only):
- `ab_60_spawn_ranges_on.png` / `_ranges_lifted.png` (+ `_ab_crop.png`),
  `ab_60_center_*`, `ab_46_center_*`.

Measured at runtime in the live match: rig start distance 32.00, min 12.00,
max 60.00, zoom_step 4.00, camera far 400.0, FOV 45.0, sun shadow distance
89.86 m, fog density 0.0029.

### 1) Decorative MultiMesh visibility ranges - ENV-AOE2 follow-up required

`VisibilityCullingRanges.MULTIMESH_RANGES` (ENV-owned, **not edited**) sets
`visibility_range_end` relative to the camera: Flower 34 m, Pebble 30 m,
Bush 40 m, EdgePine 46 m (margin 2.0). `VisibilityCullingController` reapplies
these on configure. At the new max zoom the camera-to-focus distance is 60 m
and the **nearest** visible ground point is ~47.3-47.6 m from the camera, so
every ground MultiMesh instance in view is beyond every current range.

Fog-off diagnostic (yaw 35, 1600x900; `in_range` = instance centre inside
frustum and within `range_end + margin`; frustum distance in metres):

| Zoom / focus | Flower 34+2 | Pebble 30+2 | Bush 40+2 | EdgePine 46+2 |
|---|---|---|---|---|
| 32 m spawn | 5/5 in range (25.6..30.8) | 16/16 (26.8..31.7) | 12/12 (29.0..37.1) | 6/6 (44.0..46.4)* |
| 36 m centre (old max) | 41/92 (28.8..46.1) | 26/105 (29.0..52.3) | 2/23 (35.2..60.6) | 0/4 (57.4..64.8)* |
| 46 m centre | 0/96 (37.2..55.7) | 0/112 (36.8..62.0) | 3/31 (36.8..70.0) | 0/8 (65.7..77.4)* |
| **60 m centre (new max)** | **0/96** (50.5..69.3) | **0/112** (50.0..75.6) | **0/37** (47.6..83.3) | **0/18** (50.4..93.4)* |
| 60 m rotated 145 | 0/96 (49.8..78.0) | 0/112 (55.6..75.5) | 0/38 (48.9..82.5) | 0/25 (54.2..97.1)* |
| 60 m spawn | 0/29 in frustum (47.7..56.5) | 0/66 (48.4..59.2) | 0/21 (50.8..64.9) | 0/15 (59.4..72.7)* |

\* `EdgePineMultiMesh` (and, in the generated map, `FlowerMultiMesh`) is hidden
whole by `MapEdgeVoid` (`_hide_multimesh_outside` hides names containing
"edge"; 1 scenery node hidden in the authored live match, 47 in the generated
map) before camera range matters. In the authored live match Flower/Pebble/Bush
nodes are visible with ranges 34/30/40.

A/B proof (runtime-only range lift, no project edits): lifting all range ends
to 0 at 60 m spawn changes 16,371 px (1.14% of frame, 9,478 strong); at 60 m
centre 11,596 px (0.81%); at 46 m centre 16,509 px (1.15%). Reappearing pixels
are pebbles, berry bushes and flower/clutter clusters across the foreground and
midground. With default fog-of-war on, `FogVisibilityPresenter` also hides
scenery outside current unit vision (124/217 scenery groups + 334 MultiMesh
instances hidden at match start) and unexplored ground is opaque black, so the
pop is most visible in revealed areas near the screen bottom, with fog disabled
or once areas are in vision; trees/forest, buildings, units and terrain are
unaffected.

**Exact change needed (for ENV-AOE2, not applied):**
`scripts/presentation/performance/visibility_culling_ranges.gd`:

```gdscript
const MULTIMESH_RANGES: Dictionary = {
	"FlowerMultiMesh": 90.0,      # was 34.0
	"PebbleMultiMesh": 90.0,      # was 30.0
	"BushMultiMesh": 95.0,        # was 40.0
	"EdgePineMultiMesh": 110.0,   # was 46.0 (still hidden by MapEdgeVoid in match)
}
```

and the exact-value assertions in `tests/unit/test_visibility_culling.gd`
(around lines 580-604: 34/30/40/46 -> 90/90/95/110) plus
`tests/integration/test_visibility_culling_runtime.gd` (around line 680).
Cost is at most 4 extra MultiMesh draw calls / 282 tiny instances; negligible.
If ENV prefers keeping near-camera budgets, a dynamic variant is
`range_end = base + max(0.0, camera_distance - 36.0) * 1.25` (needs a camera
distance hook); static values above are simpler and cover the worst-case
frustum distances measured (up to 93.4 m for edge pines).

### 2) Shadows - OK, no change needed

`AtmosphereDirector._apply_shadow_setup()` overwrites the scene-authored
`directional_shadow_max_distance` (95.0 in `skirmish_match.tscn`) with
`clampf(ground_diagonal * 0.92, 88.0, 150.0)` = **89.86 m** on the duel map
(72x66), so bumping the tscn value alone would have no effect. Ground sampling
every 2 m across playable bounds: at max 60 zoom the deepest in-frustum
playable ground view-space depth is 88.2 m (centre, yaw 35 and 145), 72.9 m
(spawn), 60.0 m (corner) -> **0.0% of visible playable ground beyond
89.86 m**. Larger presets get >= 112 m (four) to 150 m (huge), also covering
the ~93 m max view depth at 60 m. Visual check in
`full_04_max_60_center.png` confirms tree/building shadows render across the
visible map. Headroom on duel is only 1.66 m (88.2 vs 89.86); if max distance
is raised further, raise `AtmosphereDirector.SHADOW_DISTANCE_RATIO` (0.92 ->
1.0 gives 97.7 m). Scene shadow value left untouched.

### 3) Camera far plane

Scene `far = 150.0` is raised to 400.0 at runtime by `_ensure_camera()`
(confirmed in logs: `camera_far=400.0` in both live and fog-off matches). Raw
scene instantiation still reads 150.0, keeping
`test_environment_visuals.gd:261` green. If the lead wants the scene files
updated too: change `far = 150.0` to `far = 400.0` in both
`scenes/match/skirmish_match.tscn` and `scenes/match/dedicated_duel.tscn`
(Camera3D) **and** update that assertion in `test_environment_visuals.gd`
from 150.0 to 400.0; not required for runtime correctness.

### 4) Black void outside playable bounds - MAP-RECOVERY design note

`MapEdgeVoid` hides the map Backdrop and draws pure unshaded black outside
playable bounds by contract (`docs/integration/map_bounds_void.md`). At max
60 m the entire duel playable rect (64x58) is visible as a floating diorama in
black (`full_04_max_60_center.png`, `07_max_60_center.png`); black corners are
already visible at the new 32 m start (`02_start_32.png`, `full_01`). Not
caused by the camera change and not edited; flagged for awareness if a
non-black surrounding backdrop is reintroduced later.

## Tests run (exact)

Godot binary: `/home/a/test/Godot_v4.8-stable_linux.x86_64` (4.8.stable.official.6b1d9928d).
Targeted suite runner: `/tmp/opencode/run_suite.gd` with `SUITES=...` env.

| Suite | Result |
|---|---|
| `tests/unit/test_camera_controller.gd` | **14/14 PASS** (7 original + 7 new: expanded defaults, scene exports for both scenes, legacy far raise, proportional step + notch counts 14 out / 12 in, max-zoom wheel 30 notches clamp/ground/aim, programmatic min/max incl. inverted limits, pan scaling 0.8x/1.0x/1.8x + settings stack, huge-map 164x150 bounds corners + footprint) |
| `tests/integration/test_hero_camera.gd` | **8/8 PASS** (RTS rig exit/restore, shadow restore unaffected) |
| `tests/unit/test_pause_menu.gd` | **5/5 PASS** (live pan 1.5x and zoom 0.5x settings multipliers) |
| `tests/unit/test_settings_menu.gd` | **8/8 PASS** |
| `tests/unit/test_environment_visuals.gd` | **3/3 PASS** (raw scene camera far 150.0 preserved) |
| `tests/unit/test_game_settings.gd` | 6/7 PASS; `test_defaults_and_snapshot_contract` FAILS pre-existing/unrelated: `Expected 14, got 15. KEYS lists every setting` (`starting_age_id` was added to `GameSettings.KEYS/DEFAULT_VALUES` by another task while the test still lists 14 keys). Not touched. |
| Content validator (`res://tools/run_content_validation.gd`) | **RESULT: PASSED**, 0 errors, 0 warnings, 186 `.tres` scanned |
| `tests/unit/test_code_hygiene.gd` (run LAST) | **4/4 PASS** (typed public functions, script size budget, discoverable/non-empty scripts, no debug/unfinished markers) |

## Frame-cost probe (rough, shared host)

Not a controlled benchmark: multiple agents were active (load average 6.9 for
the fog-off run), VSync disabled, 1600x900, GL Compatibility, RX 7900 XT.
Counts are GL draw calls / primitives per frame.

Live match, default fog-of-war ON, AI on (authored TestValley, `capture.log`):

| Zoom | fps | avg draw calls | avg primitives |
|---|---|---|---|
| 12 m | 160.1 | 4,062 | 189,970 |
| 32 m (start) | 97.4 | 5,395 | 242,585 |
| 36 m (old max) | 93.0 | 5,247 | 230,548 |
| 60 m (new max) | 75.2 | 5,363 | 219,858 |

Full map visible, fog OFF, AI/physics paused (generated duel seed 4242, 2.5 s probes):

| Zoom / focus | fps | avg ms | p95 ms | draw calls | primitives |
|---|---|---|---|---|---|
| 32 m spawn | 68.3 | 14.63 | 24.64 | 9,028 | 333,773 |
| 36 m centre (old max) | 53.2 | 18.79 | 28.79 | 10,780 | 392,000 |
| 46 m centre | 51.7 | 19.33 | 28.88 | 10,801 | 404,766 |
| 60 m centre (new max) | 40.8 | 24.49 | 34.79 | 11,867 | 440,942 |
| 60 m spawn | 67.3 | 14.86 | 24.80 | 6,788 | 260,499 |
| 60 m centre, yaw 145 | 36.7 | 27.26 | 36.92 | 12,622 | 469,572 |

Reading: in default live play the fog shroud keeps max zoom above 60 fps
(75.2 fps). With the whole map revealed and centred at 60 m the view adds
~10% draw calls vs old max 36 m and drops to ~41 fps (37 fps rotated) on this
loaded GL Compatibility host - below the 60 fps target, unlike 36 m centre
(53 fps, already below 60 under the same full-map probe). If full-map-explored
matches at max zoom need to stay above 60 fps, follow-up belongs to the
fog/culling/performance owners (e.g. distance/visibility LOD on forests), not
to the camera rig.

## Limitations / remaining work

- MultiMesh scenery ranges (Flower 34, Pebble 30, Bush 40, EdgePine 46) are
  exhausted at far zoom; pebbles/bushes/flowers pop out at d > ~36-46 m
  (all four 0 in-range at 60 m). Needs the ENV-AOE2 edit above; camera task
  could not edit those files.
- `EdgePineMultiMesh` is hidden whole by `MapEdgeVoid` in live matches, so
  edge pines do not return from a range change alone.
- Whole-map single-screen overview at 60 m works only for the duel preset;
  larger presets require panning (all corners reachable) or the optional
  per-map `max_distance` snippet above.
- Full-map-explored worst-case fps at 60 m centre is ~37-41 fps on the shared
  GL Compatibility probe host (noise/concurrency caveat).
- Duel shadow coverage at max zoom has 1.66 m headroom (88.2 m vs 89.86 m);
  raise `AtmosphereDirector.SHADOW_DISTANCE_RATIO` if zoom grows further.
- No pinch/touch gesture zoom path exists in the project; all zoom paths use
  `zoom_by`.
