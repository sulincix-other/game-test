# Natural Obstacles (Server-Authoritative Land Blocking)

User request: "agaçların taşların ve diğer doğal unsurların içinden geçilemesin."
Land units may no longer walk through static natural resource nodes. Live
animals, fish, carcasses, carried sheep and depleted/regrowing nodes never
block. All blocking is computed on the server through the unified movement
blocker and the grid A* route planner; clients only send move/gather/attack
intents.

## Rules (`scripts/domain/world/natural_obstacle_rules.gd`)

Pure, data-driven static helpers (`class_name NaturalObstacleRules`):

| Kind | Blocking stage(s) | Radius (m) |
|---|---|---|
| tree (`pine`/`oak`/`birch`/`maple`/unknown) | `standing` | 0.55 |
| stone | `intact` | 1.10 |
| gold | `intact` | 1.00 |
| iron | `intact` | 1.10 |
| berry bush | `intact` | 0.70 |
| wood stack | `intact` | 0.55 |
| log pile | `intact` | 0.90 |
| sheep / deer / boar / fish | never | 0.0 |

Every standing tree and every wood stack occupies one AoE2-style 1×1 tile
(`BuildGrid.TILE_SIZE = 1.1 m`); its circular blocker radius is half a tile
(`0.55 m`, `TREE_TILE_SIZE * 0.5`) so adjacent trees/wood stacks touch and
tile cleanly while a one-tile aisle stays passable. `SELECTION_RADII[&"wood"]`
is `0.6 m` (same pick radius as trees), while the blocking radius used by
movement/pathing is `get_blocking_radius()` = `0.55 m`.

- A node blocks iff `blocks_movement(kind, stage, remaining, carried)` is true:
  `remaining > 0`, not carried, and the stage matches the table.
- A land unit circle (`UNIT_BODY_RADIUS = 0.38 m`) overlaps an obstacle when the
  squared planar distance is `< (unit_radius + blocking_radius)^2`
  (`circle_overlaps`).
- `cell_for(x, z)` / `cell_range_for(x, z, radius)` use `GRID_CELL_SIZE = 4.0 m`
  and `MAX_BLOCKING_RADIUS = 1.2 m`.

## World integration (`scripts/application/services/skirmish_world.gd`)

- **Spatial grid**: `_natural_obstacle_grid` maps `Vector2i` cells to arrays of
  node entity ids; `_natural_obstacle_cells` maps node id -> cell.
- `_sync_natural_obstacle_node(node)` inserts/updates/removes a node in O(1)
  based on `node.blocks_land_movement()` and bumps `_invalidate_routes()`.
  Called on spawn (`_spawn_resource_node`), stage changes, regrow, felling and
  depletion handling.
- `_remove_natural_obstacle_node(node)` removes a node and invalidates routes.
- `is_position_blocked_by_natural_obstacle(x, z, radius = 0.38)` only scans the
  at most `(radius + 1.2) / 4.0` neighbouring buckets around the query point
  (typically 1–4 buckets), never the whole map.
- `is_position_blocked_for_unit(x, z, radius, domain)` includes natural
  obstacles for `land` only; `naval` queries ignore them (fish shoals never
  block ships). Completed solid land buildings (exact OBB footprints) join the
  same unified blocker — see `docs/integration/building_collision.md`.
- Diagnostics: `get_natural_obstacle_count()`, `get_natural_obstacle_cell_count()`.
- `_is_resource_position_dry(x, z)` also rejects mountain cores (see
  `docs/integration/movement_pathfinding.md`).

### Stage transitions

| Event | Result | Grid |
|---|---|---|
| Stone/gold/iron/wood/logs drained (`take`) then `handle_resource_node_depleted` | node removed | removed |
| Berry bush drained | `begin_regrow()`, stage `regrowing` | removed; re-added when regrown to `intact` |
| Tree chopped to `felled` + `handle_tree_felled` | tree removed, log pile spawned (logs block) | tree removed, logs inserted |
| Log pile harvested | node removed | removed |
| Sheep/deer/boar killed | `alive` -> `carcass` | never inserted |
| Sheep carried / dropped | carried -> free | never inserted |
| Node spawned on map | intact resource | inserted |

## Movement, routing and reach

- The grid A* route planner (`RoutePlanner`) receives blockers through
  `_is_route_point_blocked` -> `is_position_blocked_for_unit`, so it treats
  every static natural node as a circular obstacle. Edge verification samples
  the segment at 0.2 m steps so thin gaps are checked continuously.
- `SkirmishUnitEntity.advance_towards` enforces the same blocker with
  axis-separated sliding; `_update_move_stall` replans once after 0.5 s blocked
  and stops after 1.6 s (no spinning).
- Worker gather/build/deliver legs use `plan_land_route` and stop at the
  existing interaction reach outside the obstacle footprint; workers never
  stand inside a tree/rock. Attack orders route to a reachable approach point.
- `request_move`/`request_attack`/`request_gather`/`request_carry_sheep` all
  preserve server ownership/validation; `resolve_reachable_destination` clamps
  targets inside obstacles to the nearest free edge.

## Tests & measured numbers

`tests/integration/test_natural_obstacles_world.gd` — 5/5 passed:

- expected blocking radius and edge clearance for all 10 static kinds/species;
- live sheep/deer/boar, sheep carcass and fish never block or enter the grid;
- stone depletion removal, berry regrow unblock, tree felling -> log pile
  blocking -> log pile harvest unblocking;
- map layout nodes all register in the grid; carried sheep never block;
  2000 spatial-grid queries: `NATURAL_OBSTACLE_PERF queries=2000 hits=82
  usec=4440`;
- ships ignore natural obstacles (tree on lake ground still allows naval query);
  worker gathering a custom stone pile stays outside its footprint.

Movement/worker/attack end-to-end coverage lives in
`tests/integration/test_unit_reachability_world.gd` (forest barrier, stone pile,
worker gathering behind a tree, attack behind obstacles). Content validator:
0 errors / 0 warnings.

```bash
SUITES="res://tests/integration/test_natural_obstacles_world.gd,res://tests/integration/test_unit_reachability_world.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## Limitations

- Obstacles are 2D circles around the node origin; wide visual canopies of
  trees are intentionally not blocking (only the trunk radius).
- Units may brush close to low-poly prop meshes outside the radius; no
  per-triangle collision is used.
- Building placement still rejects resource nodes by selection radius, not by
  `NaturalObstacleRules` radius (existing placement behavior kept).
- The `0.55 m` wood-stack radius means stacked wood piles can now be walked
  between like 1-tile trees; gather/drop reach still uses the existing margins
  (`get_selection_radius()` 0.6 m for pick/selection, reach margins unchanged).
- Live animals do not block movement; units pass through them.
