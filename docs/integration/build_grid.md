# Build Grid (AoE2-Style Tile Placement)

Pure rules: `scripts/domain/construction/build_grid.gd` (`class_name BuildGrid`).
Used by the server (`SkirmishWorld.can_place_building` / `request_build` /
`request_build_wall_line`), content validation and ghost previews.

## Rules

- **Tile size**: `TILE_SIZE = 1.1 m` — half the House footprint (House 2.2 m =
  2×2 tiles). `TILE_EPSILON = 0.001`.
- **Whole-tile footprints**: every building footprint (including walls/gates)
  must be an integer multiple of 1.1 m on both axes (`is_tile_multiple`,
  `is_normalized_footprint`); `normalize_footprint` rounds to nearest positive
  tile multiple, `get_footprint_tiles` returns whole tiles (min 1×1).
  Content validator/data enforce this for all building definitions.
- **No exemptions**: `BuildGrid.is_exempt()` is kept as a legacy API and
  returns `false` for every definition. Walls and gates are 1×1 tile cells
  (`1.1 × 1.1 m`, `get_definition_tiles` = `(1, 1)`), snapped to tile centers
  like every other building.
- **Snapping**: `snap_position(position, footprint)` aligns the building's
  minimum corner to the 1.1 m lattice (`round(min / TILE_SIZE)`), so it covers
  whole tiles. A 1×1 footprint snaps to the exact tile center
  `(cell + 0.5) * 1.1` (0.55, 1.65, …). `snap_for_definition(definition,
  position)` snaps all definitions (including walls/gates).
- **Tile queries**: `get_tile_at(position)` → nearest containing `Vector2i`
  cell; `get_tile_rect(position, footprint)` → `Rect2i`;
  `get_occupied_tiles` → `Array[Vector2i]`; `get_tile_bounds(tile)` → `Rect2`;
  `get_tile_center(tile)` → `Vector2`. Used by placement validation, ghost
  overlay, wall-line planner and tests.

## Footprint families

| Tiles | Metres | Buildings |
|---|---|---|
| 4×4 | 4.4 × 4.4 | Town Center |
| 3×3 | 3.3 × 3.3 | Stable, Workshop, Caravanserai, Command Post, Forgehold, Grand Armory, Monastery, Siege Foundry, Tavern, University, Dawnspire Sanctum |
| 3×2 | 3.3 × 2.2 | Dock, Shipyard, Field (water/field rules separate) |
| 2×2 | 2.2 × 2.2 | House, Barracks, Archery Range, Blacksmith, Campfire, Healing Shrine, Resource Camp, Watchtower, Guard Tower, Ballista Tower, Market, Mill, Farm, Hunting Lodge, Bazaar, Grand Bastion, Wardengrove Lodge |
| 1×1 | 1.1 × 1.1 | Wooden/Stone/Reinforced/Great Walls and Gates (8 definitions) |

## Server placement flow

1. `can_place_building(player_id, building_id, position, include_cost = true, yaw = 0.0)`:
   early `can_build_building` (age/prereq/missing definition), finite check,
   `BuildGrid.snap_for_definition` for **all** buildings, OBB construction via
   `_definition_obb` with `_normalize_building_yaw`, full-extent bounds check
   (`_placement_within_bounds`), terrain validation
   (`_validate_building_terrain`: water/mountain/steep slope/shoreline), then
   existing entity overlap:
   - alive buildings: gap `PLACEMENT_GAP = 0.4`, or
     `-WALL_JOIN_TOLERANCE = -0.05` when both candidate and existing are
     `blocks_movement` walls/gates; `FootprintCollision.obb_overlap`
     (adjacent 1.1 m tile cells have separation 1.1 > 1.05 → join with zero gap;
     same-cell duplicate overlaps → `blocked`);
   - alive non-carried resource nodes: `circle_overlap` with
     `node.get_selection_radius()` + `PLACEMENT_GAP`;
   - optional `can_build_building(player_id, building_id, true)` cost check.
   Returns `{ok, reason, missing_prerequisites, position (snapped), yaw}`.
2. `request_build(...)` re-validates, spends atomically, spawns a construction
   site at the snapped `validation.position`/yaw, assigns workers; failure
   feedback carries the human-readable reason.
3. `request_build_wall_line(...)` snaps every center to its 1×1 tile cell,
   verifies 4-adjacency, and places only a contiguous prefix stopping at the
   first invalid/occupied cell or when resources run out (cap 64). See
   `walls.md` / `ordered_walls.md` / `tile_walls.md`.
4. Construction sites stay walkable until completion; placement spacing still
   reserves the footprint.

## Tests

- `tests/unit/test_build_grid.gd` — tile size/half-House, multiple/normalize
  helpers, snap alignment for 2×2/3×3/4×4, all buildings whole-tile footprints,
  walls/gates 1×1 tile cells with no exemption and tile-center snap/occupied
  cell checks, `get_tile_at`/center/bounds roundtrips including negative cells.
- `tests/integration/test_building_collision_world.gd` — server tile snap for
  walls, 1.1 m wall join vs non-wall 0.4 m gap, square corner/resource/bounds
  probes, wall push-out.
- `tests/integration/test_tile_wall_seamless_world.gd` — 17-tile contiguous
  wall fill, no interior holes, 64 cap, tile wall→gate.
- `tests/integration/test_buildings_block_units_world.gd` — completed 1.1 m
  tile walls/gates block/pass on exact OBB footprints.

```bash
SUITES="res://tests/unit/test_build_grid.gd,res://tests/integration/test_building_collision_world.gd,res://tests/integration/test_tile_wall_seamless_world.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## Known limitations

- Non-wall buildings are axis-aligned only (yaw 0) after tile snapping.
- Standalone walls/gates may rotate 45° (folded 0–90°) but a 45°-rotated cell
  overlaps neighbouring tile cells; seamless chains use 0/90° tile line yaws.
- Client ghost preview is advisory; server snap/re-validation remains final.
