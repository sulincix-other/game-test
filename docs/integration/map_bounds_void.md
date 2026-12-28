# Map bounds & black void

Goal: no hero, unit, worker, ship, sheep or resource node can exist or move
outside `playable_bounds`, and everything outside the playable map is a clean,
pure-black unshaded void (no collision, no fog tint, no scenery or terrain
margin leaking through).

## Changes

| File | Change |
|---|---|
| `scripts/presentation/bounds/map_edge_void.gd` | `MapEdgeVoid` presentation node: procedural black void ring around `playable_bounds`, hides map `Backdrop` and out-of-bounds scenery, rebuilds on map changes. Pure visuals (no collision, no `_process`). Flush path starts black directly on the terrain edge when `playable_bounds == ground rect` (`get_margin() == 0`, `is_flush() == true`); legacy hidden-rim margin cover path retained for synthetic/smaller-playable definitions. |
| `scripts/application/services/skirmish_world.gd` | Authoritative bounds clamps: `clamp_entity_to_bounds()`, `enforce_world_bounds()`, clamped `request_hero_move_input`, `snap_unit_to_ground`, `_push_units_out_of_completed_wall`, spawn helpers (`_spawn_unit_with_definition`, `_spawn_resource_node`), `_tick_units` + `advance` enforcement. |
| `scripts/application/services/skirmish_worker_service.gd` | Worker waypoint/direct movement clamps to `MOVE_BOUNDS_INSET` before snapping to ground. |
| `scripts/presentation/skirmish/skirmish_match.gd` | Attaches `MapEdgeVoid` as a sibling of the map after backend config/start; `get_map_edge_void()` accessor. Preserved SETUP wiring untouched. |
| `tests/integration/test_map_bounds_void.gd` | 8 headless integration tests (input clamp, orders/chase/rally, long simulation incl. ship+sheep, placement/wall line rejection, void material/mesh contract, flush + legacy geometry presets, rebuild follow incl. flush↔legacy, camera edges). Updated for full-ground authored bounds (`world/map/void` bounds == ground rect, flush perimeter math, synthetic legacy margin path). |
| `docs/integration/map_bounds_void.md` (new) | This document. |

No edits were needed in `skirmish_input_controller.gd`, `skirmish_build_placer.gd`,
environment/map files, camera or hero-controller scripts. RTS focus clamping
(`RtsCameraController.configure_bounds`) and third-person camera edge clamping
(`HeroThirdPersonController._clamp_to_playable_bounds`) already existed and are
exercised by tests/screenshots. Cross-file snippets: none required.

## Server-authoritative bounds enforcement

`SkirmishWorld` is the single owner of movement truth. The safe rectangle is
`playable_bounds.grow(-MOVE_BOUNDS_INSET)` (0.3 m) for units/ships/heroes and
`grow(-RESOURCE_BOUNDS_INSET)` (0.15 m) for resource nodes/animals.

Clamp points:

- Hero WASD/sprint input: destination clamped to bounds, then entity clamped
  and snapped to ground after `advance_towards` (`request_hero_move_input`).
- `snap_unit_to_ground()` clamps XZ for every caller (land units, naval units at
  water level, workers, spawn sync).
- Wall push-out (`_push_units_out_of_completed_wall`) clamps before snapping.
- Spawns: `_spawn_unit_with_definition` and `_spawn_resource_node` clamp their
  spawn position; naval Y stays at `get_water_level()`.
- End of every tick: `_tick_units()` and `advance()` (before visibility/AI
  finalization) run `enforce_world_bounds()`, which pulls every living unit,
  ship, hero and non-carried resource node (incl. sheep, updating home) inside
  bounds. Carried sheep are mirrored to their carrier, which is already clamped.
- Existing validation already rejected out-of-bounds move orders, building
  placement (`out_of_bounds`), wall-line segments (skipped) and rally points.

`clamp_entity_to_bounds(entity, inset)` returns `true` when the entity moved.
`enforce_world_bounds()` returns the number of clamped entities.

## MapEdgeVoid

- **Placement**: child of `SkirmishMatch` (not of the map), because
  `TestValleyMap._clear_generated()` frees non-`NavigationRegion3D` map
  children on rebuild. `bind()` dynamically connects to the map's `map_ready`
  signal and rebuilds for the new definition.
- **Flush geometry (authored baseline)**: every `MapSizePreset` and
  `data/maps/test_valley.tres` now sets `playable_bounds = Rect2(-ground_size *
  0.5, ground_size)` (`playable_size == ground_size`, no hidden rim). When the
  raw rim `max distance from playable_bounds to the terrain ground edge` is
  `<= FLUSH_MARGIN_EPSILON` (0.001 m), `MapEdgeVoid` builds the flush layout:
  `get_margin() == 0.0`, `is_flush() == true`, inner loop exactly on the real
  terrain edge (sampled every ~0.75 m), and outer rings starting immediately at
  +2 m with no margin/cover ring or cover pad. `get_outer_extent()` is 3200 m.
  Inner-loop heights sample `TerrainShape.height_at` at the perimeter point
  (floored by `definition.water_level` when the definition has water), sunk by
  `FLUSH_EDGE_SINK` (0.35 m) instead of lifted. The rendered terrain mesh is
  piecewise linear between its grid vertices while `height_at` is analytic, so
  the perimeter mesh edge can sit up to ~0.22 m above/below the sample; keeping
  the void just below the edge guarantees the terrain silhouette always
  occludes the seam, with no lifted-sheet slit showing sky/environment and no
  background strip (verified in close-up renders and pixel scans). Outer rings
  continue at +[2, 5, 12, 30, 70, 160, 360, 800, 1600, 3200] m, each rising by
  `0.015 * base_offset` from the inner-ring heights, so the black reaches the
  camera far-plane horizon (RTS and third-person cameras both use far = 400).
  Nothing is hard-coded to Test Valley: all sizes, bounds, water and terrain
  come from the `MapDefinition` (archetype-agnostic, ready for ocean/island
  definitions).
- **Legacy hidden-rim geometry**: definitions whose `playable_bounds` sit inside
  a larger ground rect (raw rim > epsilon; kept for synthetic/legacy fixtures)
  use the margin cover path: margin rings step 1 m out to `cover_offset = margin
  + 0.75`; each ring height is the maximum of `TerrainShape.height_at` along
  its outward ray up to the next ring plus `EDGE_EPSILON` (0.045 m), floored by
  `water_level + 0.045` when wet; outer rings start at `cover_offset + 2 m` and
  `get_outer_extent() == cover_offset + 3200`.
- **Material**: `StandardMaterial3D`, `SHADING_MODE_UNSHADED`,
  `albedo_color = Color(0, 0, 0, 1)`, `disable_ambient_light`,
  `disable_fog` (scene fog would tint black), `disable_receive_shadows`,
  `cull_mode = CULL_DISABLED`; mesh casts no shadows, GI disabled. Node tree is
  only `MapEdgeVoid (Node3D) -> VoidMesh (MeshInstance3D)`; no physics body, no
  collision shapes, no per-frame processing.
- **Scenery**: hides the map child `Backdrop` at runtime only (no environment
  file edits); recursively hides `MeshInstance3D` props whose world AABB centre
  is outside `bounds.grow(0.05)`; hides `MultiMeshInstance3D` nodes whose
  instances are all outside (e.g. `EdgePineMultiMesh`, also matched by name so
  the dummy headless renderer deterministically hides it) and zero-scales
  out-of-bounds instances in mixed multimeshes. Merged meshes at the origin
  (water surface, river water/foam) stay visible and are covered by the void
  plane. `NavigationRegion3D` (terrain/gameplay colliders) is never touched.
- **API**: `MapEdgeVoid.attach(parent, map, definition = null)`,
  `bind(map, definition = null)`, `rebuild(definition = null)`,
  `get_bounds()`, `get_margin()`, `is_flush()`, `get_outer_extent()`,
  `get_void_material()`, `get_mesh_instance()`, `is_backdrop_hidden()`,
  `get_hidden_scenery_count()`, `get_pruned_multimesh_instance_count()`.
  `SkirmishMatch.get_map_edge_void()` exposes the match instance.

### Notes for lead / future archetypes

- Ocean/island maps: the void floor follows `definition.water_level`; if an
  archetype later renders its ocean surface at a different height than
  `water_level`, update `_water_floor()` in `map_edge_void.gd` to use that
  surface height. `extra_water_centers/radii` already mark the map wet.
- If an out-of-bounds prop belongs to a giant merged mesh (centre at origin,
  extends past bounds) it is not hidden; only ground-level merged meshes are
  expected there (they sit under the void plane). Individual props are hidden.
- `Backdrop` is hidden at runtime; environment/backdrop files do not need
  edits.
- No hero-controller/camera/input-placement snippets are required: cameras
  already clamp to `get_playable_bounds()`/`get_bounds()`, and the void has no
  collider so picking falls through to the world validation that already
  rejects outside-bounds requests.

## Tests

`tests/integration/test_map_bounds_void.gd`:

1. `test_hero_wasd_sprint_input_stays_inside_bounds_at_all_edges_and_diagonal`
   — sprint input toward N/E/S/W and diagonals clamps the hero to the inset
   boundary without ever leaving bounds.
2. `test_ordered_move_attack_chase_and_rally_beyond_bounds_are_clamped_or_rejected`
   — out-of-bounds move rejected, edge move stops on the inset line, displaced
   sheep clamped next tick, attack-chase enemy clamp, rally outside rejected
   (`out_of_bounds`) and edge rally resolves inside.
3. `test_all_units_and_animals_stay_inside_bounds_over_long_simulation` —
   forced-out unit/enemy/sheep/ship clamped after one tick (ship stays on water
   level), 30 s of `advance(0.1)` with all units + resource nodes inside bounds,
   zero extra clamps needed at the end.
4. `test_out_of_bounds_placement_wall_line_and_rally_are_rejected` —
   placement/build beyond bounds rejected with no wood spent, wall line outside
   rejected, mixed line places 2 inside + skips 1 outside, rally rules.
5. `test_match_void_is_black_unshaded_visual_only_and_hides_backdrop` — real
   match scene: world/map/void bounds equal the full ground rect, void is flush
   (`get_margin() == 0`, outer extent 3200), material flags, mesh/material
   wiring, no collision nodes, no processing, `Backdrop` + `EdgePineMultiMesh`
   hidden, spawns/resources/camera bounds regressions.
6. `test_void_geometry_surrounds_full_perimeter_for_test_valley_and_generated_preset`
   — authored Test Valley + generated `ID_FOUR` (both full-ground flush):
   `is_flush()`, zero margin, inner-ring vertices exactly on the bounds
   perimeter with `max(terrain, water_level) - FLUSH_EDGE_SINK` heights, no
   vertex inside bounds, uniform ring count, outer rings starting at +2 m,
   outer rise, AABB reaching outer extent on all four sides; legacy synthetic
   Test Valley (4 m rim) + synthetic smaller bounds (4.5 m rim) verify margin
   rings/cover offset and ray-cover heights; sub-epsilon rim still counts as
   flush.
7. `test_void_rebuilds_and_rehides_backdrop_when_map_definition_changes` —
   `rebuild_for_definition` updates full-ground flush bounds/mesh and re-hides
   the new Backdrop and edge pines; rebuilding into a synthetic 4 m rim legacy
   definition switches back to the margin cover path (`margin 4.0`, extent
   `4.75 + 3200`).
8. `test_hero_and_rts_cameras_stay_valid_at_map_edges` — RTS focus bounds equal
   the full ground rect, clamping at all four edges/corners keeps the RTS
   camera finite/current, and third-person camera stays finite/above ground at
   all four edges; clean hero-mode exit.

Run:

```bash
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --import
SUITES="res://tests/integration/test_map_bounds_void.gd" timeout 280 \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script /tmp/opencode/run_suite.gd
```

## Rendered verification

Script: `/tmp/opencode/map_void_flush_shots.gd` (DISPLAY=:2, 1600x900), PNGs in
`/tmp/opencode/map_void_flush/`, run log `/tmp/opencode/map_void_flush_shots.log`.
The harness runs the real authored match (Test Valley is now full-ground), turns
fog-of-war off at runtime and hides the RTS HUD (`SkirmishHud` + its hidden-HUD
hint) for the captures so the fog shroud and UI panels cannot mask the seam; the
hero-mode overlay HUD stays visible in the third-person frames. No gameplay
files are modified. Frames: 16 PNGs:

- `01_rts_wide_overview.png` — whole terrain on pure black, flush at every edge.
- `02_rts_corner_nw.png`, `03_rts_corner_ne.png`, `04_rts_edge_north.png`,
  `04_rts_edge_east.png`, `04_rts_edge_south.png`, `04_rts_edge_west.png`,
  `05_rts_corner_se.png`, `06_rts_corner_sw.png` — RTS rig at all four edges
  and corners at max zoom (60 m); terrain ends directly against black with no
  ground/backdrop strip.
- `07_hero_north_outward.png`, `08_hero_east_outward.png`,
  `09_hero_south_outward.png`, `10_hero_west_outward.png` — third-person hero at
  each edge looking outward (terrain meets black at the edge, black to horizon,
  sky above). Logged sprint push results: hero ends pinned at
  `end_inset ≈ -7.6e-7` on all four edges (`max_outside` within float noise).
- `12_edge_seam_closeup.png`, `13_edge_corner_closeup.png`,
  `14_edge_west_seam_closeup.png` — close-ups of the terrain/void seam. An
  earlier lifted-sheet version showed a thin light grey/beige background slit
  at the seam (terrain mesh interpolation vs `height_at` + `EDGE_EPSILON`);
  after `FLUSH_EDGE_SINK` the seam is green-to-pure-black with no strip, and a
  pixel scan of dedicated `north_void_on`, `north_close_void_on` and
  `corner_close_void_on` frames (`/tmp/opencode/debug_seam/`) found 0
  non-terrain transition pixels between black and grass.
- Earlier pre-flush renders remain in `/tmp/opencode/map_void/` for comparison
  only (legacy hidden-rim map).

## Regression status (this branch state)

- `tests/integration/test_map_bounds_void.gd`: 8/8 pass
  (`/tmp/opencode/suite_map_bounds_void.log`).
- Regression batch (`/tmp/opencode/suite_map_void_batch.log`):
  `test_hero_mode.gd` 10/10, `test_hero_camera.gd` 8/8,
  `test_camera_controller.gd` 14/14, `test_environment_visuals.gd` 3/3,
  `test_map_archetypes.gd` 11/11 — 54 tests, 0 failed.
- `tests/unit/test_code_hygiene.gd`: 4/4 pass, run last
  (`/tmp/opencode/suite_code_hygiene.log`).
- Rendered flush run (`/tmp/opencode/map_void_flush_shots.log`): authored
  `test_valley` bounds `(-72, -66, 144, 132)` == ground rect (legacy 2026-12-28 pre-expansion: `(-36, -33, 72, 66)`), `void_margin=0.0`,
  `void_flush=true`, `void_extent=3200.0`, `backdrop_hidden=true`,
  `hidden_scenery=1`, `pruned_mm=0`; hero outward sprints stop at
  `end_inset = -7.6e-7` on all four edges.
- Content validator (`tools/run_content_validation.gd`,
  `/tmp/opencode/content_validator_map_void.log`): 1 error, 0 warnings across
  197 `.tres` files —
  `[map_point_outside_ground] res://data/maps/test_valley.tres: map
  'map.test_valley' layout points must stay inside ground_size`. With the
  expanded full-ground `ground_size = (144, 132)` (legacy pre-expansion `(72, 66)`) landed by MAP-FINISH,
  `river_points[0] = (36.0, -1.6108521)` sits exactly on
  `ground_rect.end.x = 36`, which strict `Rect2.has_point` in
  `tools/validators/folder_rules.gd` excludes (end edge is exclusive). Both
  files are outside this task's ownership scope and were not edited; the map
  itself still passes `MapDefinition.validate()` and all map/void tests above.
