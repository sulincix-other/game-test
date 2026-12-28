# Build Grid (AoE2-Style Tile Placement)

Pure rules: `scripts/domain/construction/build_grid.gd` (`class_name BuildGrid`).
Used by the server (`SkirmishWorld.can_place_building` / `request_build`),
content validation and the placement ghost/preview.

## Rules

- **Tile size**: `TILE_SIZE = 1.1 m` — half the House footprint (House is
  `2.2 m` wide = 2×2 tiles). `TILE_EPSILON = 0.001`.
- **Whole-tile footprints**: every non-wall/gate building footprint must be an
  integer multiple of `1.1 m` on both axes (`is_tile_multiple`,
  `is_normalized_footprint`). `normalize_footprint` rounds to the nearest
  positive tile multiple and `get_footprint_tiles` returns whole tiles
  (minimum 1×1). The content validator and data resources enforce this for all
  building definitions.
- **Exempt**: walls and gates (`blocks_movement` / `is_gate`;
  `BuildGrid.is_exempt`) keep exact `2.0 × 2.0 m` footprints, free rotation and
  may join without snapping (`get_definition_tiles` returns `Vector2i.ZERO`).
- **Snapping**: `snap_position(position, footprint)` aligns the building's
  minimum corner to the world tile lattice (`round(min / TILE_SIZE)`), so a
  building covers whole tiles. `snap_for_definition(definition, position)`
  returns walls/gates unchanged.
- **Occupied tiles**: `get_tile_rect(position, footprint)` →
  `Rect2i`, `get_occupied_tiles` → list of `Vector2i`,
  `get_tile_bounds(tile)` → `Rect2`, `get_tile_center(tile)` → `Vector2`.
  Used by placement validation, preview tile overlay and tests.

## Footprint families (normalized)

| Tiles | Metres | Buildings |
|---|---|---|
| 4×4 | 4.4 × 4.4 | Town Center |
| 3×3 | 3.3 × 3.3 | Stable, Workshop, Caravanserai, Command Post, Forgehold, Grand Armory, Monastery, Siege Foundry, Tavern, University, Dawnspire Sanctum |
| 3×2 | 3.3 × 2.2 | Dock, Shipyard, Field (water/field rules separate) |
| 2×2 | 2.2 × 2.2 | House, Barracks, Archery Range, Blacksmith, Campfire, Healing Shrine, Resource Camp, Watchtower, Guard Tower, Ballista Tower, Market, Mill, Farm, Hunting Lodge, Bazaar, Grand Bastion, Wardengrove Lodge |
| 2×2 (exempt) | 2.0 × 2.0 | wooden/stone/reinforced/great walls and gates |

`data/buildings/barracks.tres` and `house.tres` are `2.2 × 2.2`; the 3×3
production buildings are `3.3 × 3.3`; anything not tile-multiple fails content
validation.

## Server placement flow

1. `can_place_building(player_id, building_id, position, include_cost = true, yaw = 0.0)`:
   early `can_build_building` (age/prereq/missing definition), finite check,
   `BuildGrid.snap_for_definition` for non-exempt buildings, OBB construction
   via `_definition_obb` with `_normalize_building_yaw`, full-extent bounds
   check (`_placement_within_bounds`), terrain validation
   (`_validate_building_terrain`: water/mountain/steep slope/shoreline),
   then existing entity overlap:
   - alive buildings: gap `PLACEMENT_GAP = 0.4`, or
     `-WALL_JOIN_TOLERANCE = -0.05` when both candidate and existing are
     `blocks_movement` walls/gates; `FootprintCollision.obb_overlap`;
   - alive non-carried resource nodes: `circle_overlap` with
     `node.get_selection_radius()` + `PLACEMENT_GAP`;
   - optional `can_build_building(player_id, building_id, true)` cost check.
   Returns `{ok, reason, missing_prerequisites, position (snapped), yaw}`.
2. `request_build(player_id, worker_ids, building_id, position, yaw = 0.0)`
   re-validates through `can_place_building`, spends cost atomically, spawns
   a construction site at the snapped position/yaw, assigns workers; failure
   feedback carries the human-readable reason (`invalid_terrain`, `blocked`,
   `mountain`, `steep_slope`, `out_of_bounds`, `not_enough_resources`, ...).
3. `request_build_wall_line(...)` bypasses snapping for walls/gates and places
   chained segments via `WallLinePlanner` (see `walls.md` / `ordered_walls.md`).
4. Construction sites stay walkable for units until completion (see
   `building_collision.md`); placement spacing still reserves the footprint.

## Tests

- `tests/unit/test_build_grid.gd` — tile size is half the House footprint,
  tile multiple/normalization helpers, snap alignment for 2×2/3×3/4×4 and
  rects, walls/gates exempt and keep square footprints, tile rect/center/bounds,
  every non-wall/gate building definition has a whole-tile footprint (PASS).
- `tests/integration/test_building_collision_world.gd::test_request_build_snaps_to_tiles_and_walls_stay_exact`
  and `::test_placement_gap_square_corners_and_wall_join_tolerance` — server
  snap + wall exact placement + gap tests (PASS).
- `tests/integration/test_wall_line_building.gd::test_walls_join_each_other_but_other_structures_keep_placement_gap`
  — wall joining vs non-wall 0.4 m gap; updated for tile snapping searching a
  snapped Barracks slot that violates the gap (PASS, 7/7 suite).
- `tests/integration/test_buildings_block_units_world.gd` — completed
  buildings block land units on their exact snapped OBB footprints (8/8 PASS).

```bash
SUITES="res://tests/unit/test_build_grid.gd,res://tests/integration/test_building_collision_world.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## Known limitations

- Only axis-aligned footprints on the tile lattice (yaw 0) for non-wall/gate
  buildings; rotation snapping is wall/gate-only.
- Placement ghost invalid coloring uses the same server rules through the
  match placer; a client that ignores canonical `position`/`yaw` feedback
  still cannot place off-grid because the server snaps/re-validates.
- Walls/gates are not tile-grid normalized (their 2.0 m footprint is not a
  1.1 m multiple) by design; they join at 2.0 m spacing.
