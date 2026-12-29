# Free Wall / Bridge Visual + Rules Verification (VERIFY-FREE-WALL-BRIDGE)

## Scope / ownership

Verification-only slice for free-placed walls/gates/wooden bridges, water and
land bridge crossings, gap-free wall sealing against trees/rocks/mountain edge,
and deliberate wall openings. No runtime, world, UX, map, existing test or
existing doc file was modified. No commit or push was made.

Owned files:

- `tests/unit/test_free_wall_bridge_rules.gd` (new, 343 lines)
- `docs/integration/free_wall_bridge_visual.md` (this report, new)
- Temporary probe scripts, logs and screenshots under
  `/tmp/opencode/free_wall_bridge_visual/` (not committed)

## 1. Pure unit tests

File: `tests/unit/test_free_wall_bridge_rules.gd` (extends
`res://tests/framework/test_case.gd`, 8 tests):

- `test_build_grid_free_placement_flags_walls_gates_bridges` —
  `BuildGrid.is_free_placement` / `is_exempt` true for wooden wall, wooden gate,
  wooden bridge and dictionary `blocks_movement` / `is_bridge` flags; false for
  house, null, scalar and empty dictionary.
- `test_snap_for_definition_keeps_free_positions_and_snaps_house` — free
  definitions leave exact non-grid position (and Y) unchanged; house snaps to
  the 1.1 m tile lattice with Y preserved; dictionary definitions behave the
  same.
- `test_plan_free_segments_spacing_endpoints_and_yaw_alignment` — 20/30/45/63
  degree drags: both endpoints inclusive, spacing <= 1.1 m, full `rotation.y`
  aligns local +X with drag direction, wrapped in `[-PI, PI)`.
- `test_plan_free_segments_cap_and_degenerate_inputs` — zero-length and
  `max_segments=1` single segment, default 64-segment cap, explicit cap,
  invalid spacing fallback (`0`, negative, NAN, INF) to 1.1 m, tiny spacing
  clamped to `MIN_SPACING` 0.5 m, non-finite start/end empty.
- `test_plan_free_segments_diagonal_continuity` — 45 degree diagonal segments
  collinear with drag, rotated local +X alignment, spacing <= 1.1 m and
  adjacent wall centers <= 1.1 m along rotated wall axis (no translational gap).
- `test_normalize_free_yaw_wraps_and_invalid_values` — `[-PI, PI)` wrapping
  (`PI -> -PI`, `3PI/2 -> -PI/2`, `TAU -> 0`, multi-turn), non-finite fallback
  to 0, `get_free_yaw_for_direction` convention (+X -> 0, +Z -> -PI/2, zero/NAN
  -> 0).
- `test_footprint_collision_touching_and_wall_join_tolerance` — exact touching
  allowed at gap 0, positive gap clearance, negative `-WALL_JOIN_TOLERANCE`
  (0.05 m) accepted for 0.015 m overlap and rejected for 0.1 m overlap, rotated
  30 degree wall touching/clearance.
- `test_route_block_mask_land_bridge_carves_water_crossing` — synthetic lake
  `MapDefinition`: lake center blocked without bridge; bridge deck OBB carves
  water passable and a straight shore-to-shore `RoutePlanner` route becomes
  passable with no detour waypoints; rotated deck OBB carves along its rotated
  long axis while off-deck water stays blocked.

Command:

```
SUITES="res://tests/unit/test_free_wall_bridge_rules.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
```

Result: **PASS — `SUITES: 8 tests, 0 failed`** (all 8 PASS).

## 2. X11 visual / integration probe

Probe: `/tmp/opencode/free_wall_bridge_visual/probe_x11.gd` (log:
`/tmp/opencode/free_wall_bridge_visual/probe_x11.log`).

Boot: real `res://scenes/match/skirmish_match.tscn` (real TestValleyMap,
skirmish world, RTS camera rig, HUD, material/sky/sun shadows, procedural
animation controller) with a compact custom `MapDefinition` assigned to the
scene's `TestValley` node before `add_child` (`probe_visual_map`, 72x64 m,
terrain seed 317, meadow): 1.8 m wide river at x=14 (for a 2.2 m single-span
bridge crossing), navigable lake radius 4.6 at (-18, 18), barrier mountain
(-7.22, -10) r3.0, natural-pass mountains (19, 24)/(25, 24) r2.5 with
`pass_point` (22, 24), forest zones and scattered resources. Start age Feudal,
fog of war off, auto-attack off via `GameSettings` before standalone
`MatchSetupState` consume (no menu setup, so the custom authored map is not
replaced by map generation). `world.set_physics_process(false)`,
`world.set_ai_enabled(false)`; `world.advance(0.1)` drives simulation and
`anim_controller.set_auto_process(false)` + `anim_controller.advance(0.1)`
keeps procedural gait deterministic in sync with world ticks.

Command:

```
DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --resolution 1280x720 --path . --script /tmp/opencode/free_wall_bridge_visual/probe_x11.gd
```

Result: **PASS — `PROBE_RESULT: PASS (109 checks, 0 failures)`**, exit code 0;
display X11, renderer llvmpipe, window 1280x720, shadows enabled, 5 screenshots
saved with `err=0`, size 1280x720, 3600/3600 sampled pixels non-transparent.

### Key probe evidence

- Boot: `PROBE_BOOT display=X11 ... window=(1280, 720) map=probe_visual_map fog=false shadow=true sun=true`.
- Water bridge (rotated 25 deg over river water at x=14):
  - Navigable lake check: `river_naval=false lake_naval=true`; lake center
    `can_place ok=true pos=(-18.0, 0.0, 18.0) yaw=0.4363`.
  - Crossing site: `WATER_CHECK can_place ok=true reason=ok pos=(14.0, 0.0, 5.0) yaw=0.4363`
    (position exact, yaw 25 deg preserved); `request_build` accepted, worker
    completed via 80 `advance(0.1)` ticks, neutral owner 0, anchor at water
    level (-0.35), deck Y helper matches anchor + `DECK_SURFACE_Y` = -0.150.
  - Two friendly units (`militia` lead, `swordsman` follow) crossed with
    `request_move`: lead 10 ticks to east shore, follow 17 ticks to east shore;
    both registered at deck Y (-0.150) on the deck OBB; route across bridge
    `no_path=false`, river water south of bridge still blocked.
  - Animation: `WATER_ANIM slots=4 mode=move is_moving=true pose_changed=true`;
    bridge visual node `WoodenBridgeModel` with 19 mesh instances; unit meshes
    present.
- Land bridge (rotated 35 deg on dry land at (-8, 12)):
  - `LAND_CHECK can_place ok=true reason=ok pos=(-8.0, 0.0, 12.0) yaw=0.6109 dry=true`;
    `request_build` accepted, worker completed via 81 advance ticks, neutral
    owner 0, anchor (-8.0, -0.20055, 12.0), deck Y -0.001 (terrain ground
    -0.268).
  - Two friendly units (`militia`, `archer`) crossed in 15 ticks; both stood at
    deck Y on the bridge and reached opposite shore; bridge has real
    `WoodenBridgeModel` (19 meshes).
- Free-angle wall line (diagonal 30 deg, yaw `-0.5236`, from (-33.2, -25.0)
  to river bank (12.53, 1.4), 1.1 m center spacing):
  - Natural obstacles spawned on/at the line: 2 trees (pine/oak) and 2 rocks
    (blocking); `can_place_building` wall overlapping tree = ok, wall
    overlapping rock = ok, wall center deep in mountain = rejected `mountain`.
  - Line candidates: 49 checked, 45 accepted, 4 rejected `mountain`, 0 other
    skips; wall near mountain core edge accepted (centers at 2.50 m and 3.00 m
    from mountain center, footprint overlaps core edge).
  - `request_build_wall_line`: `ok=true placed=45 skipped=0`; stored positions
    match requested free XZ 45/45, yaw matches `-0.5236` 45/45, full yaw not
    folded to tile right angles 45/45; all 45 constructed.
  - Sealed barrier: blocked points verified at wall mid, tree A/B, rock A/B,
    mountain center and river-bank wall end; `SEALED_ROUTE ok=true no_path=true
    adjusted=true wps=2`; near-river route also `no_path=true`.
  - Natural pass: `NATURAL_PASS center_blocked=false route_ok=true no_path=false
    wps=0 west_mountain=true east_mountain=true` (pass open, flanked by
    blocking mountain cores).
  - Deliberate opening (adjacent walls k=23..24 near tree/mountain, 2.2 m
    breach): center blocked before opening, both walls destroyed, gap center
    walkable, `OPEN_ROUTE ok=true no_path=false adjusted=false wps=3`,
    route crossing barrier line at distance 0.54 m from gap center, friendly
    swordsman walked through opening to north side.
- Planner/join diagnostic (see risk 1): 10 m 45 deg planner drag gives 11
  segments at 1.000 m spacing; `FootprintCollision.obb_overlap(..., -0.05)` is
  true (overlaps beyond join tolerance).
- Optional ghost preview: rotated wooden bridge at 25 deg validates `ok=true
  reason=ok`, placer `is_free_placement()=true`, ghost node `rotation.y=0.4363`
  (25 deg), HUD placement hint and translucent green bridge ghost visible.

### Screenshots inspected

All screenshots are under `/tmp/opencode/free_wall_bridge_visual/` and were
inspected directly:

- `bridge_water_crossing.png` — 3D TestValley meadow, stream running
  bottom-to-top, wooden bridge visibly rotated across the water (25 deg), a
  militia unit mid-stride standing on the bridge deck (deck Y -0.15) with a
  swordsman approaching on the west bank, real low-poly models, cast shadows,
  terrain/hills, HUD/minimap/objective bar intact, no billboard/2D artifacts.
  Bridge is a small single-span structure (2.2 x 1.1 m) crossing the 1.8 m
  stream as expected by its footprint.
- `bridge_land_rotated.png` — dry-land wooden bridge at 35 deg on open grass
  near the lake, militia unit clearly standing mid-stride on the deck (deck Y
  -0.001, local ground -0.268), lake edge, trees, hills, rocks, shadows and HUD
  rendered correctly. (Bridge site moved from (-14, 8) to (-8, 12) because a
  generated tree clump occluded the first spot; not a runtime bug.)
- `wall_tree_barrier.png` — side-on view of the diagonal 30 deg wall line:
  unbroken palisade spanning the screen, meeting the mountain core in the
  center (walls stop on both mountain edges), continuing on the right through
  trees that directly abut/overlap the wall line without a visible gap;
  rock clusters and other props visible; walls cast shadows and show
  real 3D palisade models. Walls on the mountain skirt edges sit on tall
  tan foundation plinths (see risk 3).
- `wall_pass_gap.png` — close-up of the deliberate 2-segment breach beside a
  broadleaf tree/pine near the mountain; wall ends and the open gap are
  visible, a swordsman (blue selection ring) is in the gap crossing to the
  north side, another friendly unit stands just behind; real 3D models and
  shadows; mountain-edge wall plinth visible at top.
- `ghost_bridge_rotated.png` — placement mode HUD text "Placing Wooden Bridge
  — left-click valid ground; mouse wheel rotates; right-click or Esc to
  cancel." with a translucent green rotated bridge ghost (25 deg) and valid
  preview tint anchored on open grass; real worker/building/tree models and
  shadows around it.

## 3. Bugs / risks found (reported only; not fixed outside ownership)

1. **High — `WallLinePlanner.plan_free_segments` spacing conflicts with
   `WALL_JOIN_TOLERANCE` (integrated free wall-line gap bug).**
   `plan_free_segments` chooses `steps = max(1, ceil(distance / 1.1))`, so
   actual center spacing `distance / steps` can drop below the 1.05 m minimum
   implied by `can_place_building` wall-like join tolerance
   (`obs_overlap(..., -WALL_JOIN_TOLERANCE=0.05)` rejects overlap > 0.05 m;
   1.1 m wall footprint means spacing must be >= 1.05 m to be accepted).
   `request_build_wall_line` silently skips blocked segments, leaving ~2 m
   gaps (every other segment rejected). Clean headless reproduction
   (`/tmp/opencode/free_wall_bridge_visual/probe_planner_bug.gd`, open map):
   - `dist=10.00 angle=30 spacing=1.000 planned=11 placed=6 skipped=5 ok=true`
   - `dist=11.00 angle=30 spacing=1.100 planned=11 placed=11 skipped=0 ok=true`
   - `dist=8.80 angle=30 spacing=0.978 planned=10 placed=5 skipped=5 ok=true`
   - `dist=5.50 angle=45 spacing=0.917 planned=7 placed=4 skipped=3 ok=true`
   - `dist=10.10 angle=30 spacing=1.010 planned=11 placed=6 skipped=5 ok=true`
   - `dist=7.00 angle=45 spacing=1.000 planned=8 placed=4 skipped=4 ok=true`
   The visual probe avoided this by passing manually 1.1 m-spaced free
   positions/yaws to `request_build_wall_line`; a real UX drag using
   `plan_free_segments` on typical lengths will currently produce gapped walls
   that do not seal. Fix needs coordination between planner spacing math and
   wall join tolerance (out of this slice's ownership).

2. **Medium — single 1.1 m wall removal / narrow opening is not routable by
   the route grid even though the point query and unit movement pass.**
   During probe iteration, removing one wall segment (1.1 m gap between
   neighbour wall faces) left `is_position_blocked_for_unit(gap_center)` false
   and a unit physically walked through on a move order, but
   `_find_unit_route` from (-5, -27) to (-5, 5) still returned `no_path`:
   wall OBBs grown by unit radius 0.38 m leave only a ~0.34 m corridor for the
   0.3 m route grid, so no grid cell center threads it at 30 deg. Widening the
   deliberate opening to two adjacent walls (2.2 m breach) made
   `_find_unit_route` pass (`OPEN_ROUTE ... no_path=false`). Open gates
   (1.1 m footprint) flanked by walls may hit the same narrow-corridor routing
   limitation and should be checked in a gate/route test.

3. **Low / visual — wall segments on mountain core edge sit on tall
   foundation plinths.** A wall accepted near the mountain core edge (anchor
   y = 3.07 at center (-9.38, -11.25) in the probe) gets its anchor from the
   highest footprint corner on the mountain skirt, producing a tall tan
   foundation block under a wall that visually looks elevated on the slope
   (visible in `wall_tree_barrier.png` and `wall_pass_gap.png`). Placement and
   sealing rules work, but the grounding/plinth presentation is a visual quirk.

4. **Design/coverage note — bridge span and chaining.** The 2.2 m wooden
   bridge cannot span the authored TestValley lake (radius ~8.47 m) or river
   (width ~5.33 m) with one span, so crossing was verified on a real
   TestValleyMap run with a compact custom 1.8 m stream; rotated placement on a
   navigable lake (r 4.6 m) was separately accepted by `can_place_building`.
   Multi-bridge chaining across wide water was not verified; bridge/bridge
   placement uses the 0.4 m ordinary `PLACEMENT_GAP` (not wall join tolerance),
   so chained 2.2 m bridges would leave 0.4 m seams that may break deck
   walkability/routing and should be tested before relying on multi-span
   bridges.

Related integration checks passed in this run: water/land bridge constructed
via real `request_build` + worker `advance` ticks, neutral owner, deck Y
walking, real bridge model; wall free positions/yaws preserved; mountain seam
and natural pass behavior; free rotated bridge ghost preview.

## 4. Final validation commands

- Unit suite:
  `SUITES="res://tests/unit/test_free_wall_bridge_rules.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd`
  -> **PASS, 8 tests, 0 failed**.
- X11 probe: exact DISPLAY/XAUTHORITY command above -> **PASS, 109 checks, 0 failures**.
- Content validation:
  `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd`
  -> **RESULT: PASSED (0 error(s), 0 warning(s))**, 218 `.tres` files loaded.
- Hygiene:
  `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd`
  -> **PASS, 4 tests, 0 failed** (no concurrent HUD/map WIP issues flagged in
  this run).
- Formatting: `git diff --check` -> exit 0 (clean; concurrent WIP not touched).
  Owned new test file has no trailing whitespace; 343 lines (well under 1000).
- Not run: full export, Web bench, full repository test suite, live
  multiplayer smoke.
