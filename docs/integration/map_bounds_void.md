# Map bounds & black void

Goal: no hero, unit, worker, ship, sheep or resource node can exist or move
outside `playable_bounds`, and everything outside the playable map is a clean,
pure-black unshaded void (no collision, no fog tint, no scenery or terrain
margin leaking through).

## Changes

| File | Change |
|---|---|
| `scripts/presentation/bounds/map_edge_void.gd` (new) | `MapEdgeVoid` presentation node: procedural black void ring around `playable_bounds`, hides map `Backdrop` and out-of-bounds scenery, rebuilds on map changes. Pure visuals (no collision, no `_process`). |
| `scripts/application/services/skirmish_world.gd` | Authoritative bounds clamps: `clamp_entity_to_bounds()`, `enforce_world_bounds()`, clamped `request_hero_move_input`, `snap_unit_to_ground`, `_push_units_out_of_completed_wall`, spawn helpers (`_spawn_unit_with_definition`, `_spawn_resource_node`), `_tick_units` + `advance` enforcement. |
| `scripts/application/services/skirmish_worker_service.gd` | Worker waypoint/direct movement clamps to `MOVE_BOUNDS_INSET` before snapping to ground. |
| `scripts/presentation/skirmish/skirmish_match.gd` | Attaches `MapEdgeVoid` as a sibling of the map after backend config/start; `get_map_edge_void()` accessor. Preserved SETUP wiring untouched. |
| `tests/integration/test_map_bounds_void.gd` (new) | 8 headless integration tests (input clamp, orders/chase/rally, long simulation incl. ship+sheep, placement/wall line rejection, void material/mesh contract, dynamic geometry presets, rebuild follow, camera edges). |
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
- **Geometry**: rectangular ring fan around `playable_bounds`; inner loop sits
  exactly on the bounds perimeter (sampled every ~0.75 m), margin rings step
  1 m out to `cover_offset = margin + 0.75` where `margin = max distance from
  bounds to terrain ground edge`. Each perimeter sample height is the maximum
  of `TerrainShape.height_at` along its outward ray up to the next ring, plus
  0.045, and floored by `definition.water_level + 0.045` when the definition
  has water (`has_water()` or non-empty `extra_water_radii`). Outer rings
  continue at +[2, 5, 12, 30, 70, 160, 360, 800, 1600, 3200] m with a 0.015
  slope so the black reaches the camera far-plane horizon (RTS and third-person
  cameras both use far = 400). Nothing is hard-coded to Test Valley: all sizes,
  bounds, water and terrain come from the `MapDefinition` (archetype-agnostic,
  ready for ocean/island definitions).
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
  `get_bounds()`, `get_outer_extent()`, `get_void_material()`,
  `get_mesh_instance()`, `is_backdrop_hidden()`, `get_hidden_scenery_count()`,
  `get_pruned_multimesh_instance_count()`.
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
   match scene: material flags, mesh/material wiring, no collision nodes, no
   processing, `Backdrop` + `EdgePineMultiMesh` hidden, spawns/resources/camera
   bounds regressions.
6. `test_void_geometry_surrounds_full_perimeter_for_test_valley_and_generated_preset`
   — Test Valley + generated `ID_FOUR` preset + synthetic smaller bounds: mesh
   AABB reaches outer extent on all four sides, no vertex inside bounds, all
   four perimeter edges covered, perimeter vertices never below terrain or
   floating.
7. `test_void_rebuilds_and_rehides_backdrop_when_map_definition_changes` —
   `rebuild_for_definition` updates bounds/mesh and re-hides the new Backdrop
   and edge pines.
8. `test_hero_and_rts_cameras_stay_valid_at_map_edges` — RTS focus clamp and
   third-person camera finite/above ground at all four edges; clean hero-mode
   exit.

Run:

```bash
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --import
SUITES="res://tests/integration/test_map_bounds_void.gd" timeout 280 \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script /tmp/opencode/run_suite.gd
```

## Rendered verification

Script: `/tmp/opencode/map_void_shots.gd` (DISPLAY=:2, 1600x900), PNGs in
`/tmp/opencode/map_void/`:

- `01_rts_wide_overview.png` — whole map island on pure black.
- `02_rts_corner_nw.png`, `03_rts_corner_ne.png`, `04_rts_edge_north.png`,
  `04_rts_edge_east.png`, `04_rts_edge_south.png`, `04_rts_edge_west.png`,
  `05_rts_corner_se.png`, `06_rts_corner_sw.png` — RTS rig at all four edges
  and corners at max zoom out.
- `07_hero_north_outward.png`, `08_hero_east_outward.png`,
  `09_hero_south_outward.png`, `10_hero_west_outward.png` — third-person hero at
  each edge looking outward (black to horizon, sky above).
- `11_push_north_clamped.png`, `11_push_east_clamped.png`,
  `11_push_south_clamped.png`, `11_push_west_clamped.png` — hero after 2.5 s of
  sprint input pushing outward from 2.4 m inside; ends pinned on the inset
  boundary (`max_outside ≈ 0`).
- `12_edge_seam_closeup.png`, `13_edge_corner_closeup.png` — seam close-ups
  (grass tufts/terrain cut cleanly at the void, no gap, no fog tint).

## Regression status (this branch state)

- `test_map_bounds_void.gd`: 8/8 pass. `test_code_hygiene.gd`: 4/4 pass.
  `test_hero_mode.gd`: 6/6 pass.
- The wider regression selection (112 tests) currently has failures that trace
  to other agents' in-flight changes, not to bounds/void code:
  - base-building migration: tests expect `building.town_center` while
    `start_match()` still spawns `building.campfire` (breaks rally/delivery,
    gather/deposit, HUD/train and population-cap assertions);
  - age advance now requires a completed host building (`_tick_age_advance`),
    so existing fixtures that force-advance the age stall with `advancing`
    (wall-line tests and several `test_skirmish_world` cases);
  - fog/hero/match assertions affected by the new starting town center layout.
  No failing assertion or script error in that run points at
  `map_edge_void.gd`, the bounds clamps, `enforce_world_bounds()` or the worker
  clamp.
