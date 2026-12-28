# Movement & Pathfinding (Reachability Fix)

Server-authoritative land/naval movement for `SkirmishWorld`. All final
positions, routes and blocker decisions are computed on the server; clients
only send move/attack/gather intents.

## Architecture

### `scripts/domain/world/route_planner.gd` (`class_name RoutePlanner`)
Pure, deterministic grid planner shared by land and naval domains:

- **Grid**: world route queries use `SkirmishWorld.ROUTE_CELL_SIZE = 0.3 m`
  (the pure planner default `RoutePlanner.DEFAULT_CELL_SIZE = 0.8 m` is kept
  for standalone planner tests/callers); one cached `PackedByteArray`
  passability grid per planner instance. Each cell centre is tested through the
  world's blocker callback and the playable bounds inset. The 0.3 m cell keeps
  sub-metre gaps such as 1.1 m tile aisles between trees/buildings routable.
- **A\***: 8-connected, octile heuristic, no corner cutting through blocked
  cardinal neighbours, deterministic tie-break `(f, h, cell_index)`, bounded by
  `MAX_EXPANSIONS = 60000`.
- **Edge clearance**: because a blocker thinner than one cell (e.g. the rim
  between a river bank and ford core) can sit between two passable cell
  centres, every A\* edge is verified with a continuous interior sample along
  the cell-centre segment (`LINE_STEP = 0.2 m`, endpoints skipped). Results are
  cached in `_edge_clear` per grid version so repeated queries reuse them.
- **Simplification**: string pulling with verified chords (binary search over
  the raw cell-centre path); every emitted chord passes `line_clear`, which
  also enforces the playable inset.
- **Adjusted targets / no path**: `find_path()` returns
  `{ok, no_path, adjusted, target: Vector3, waypoints: Array[Vector3]}`.
  When the exact destination is blocked or unreachable, the planner targets
  the nearest passable cell (deterministic ring search); when the destination
  is in an enclosed pocket, A\* returns the partial path to the reachable
  cell nearest the pocket with `no_path = true`.
- **Public helpers**: `configure`, `ensure_grid`, `world_to_cell`,
  `cell_to_world`, `is_cell_passable`, `is_clear_at`, `is_position_passable`,
  `nearest_passable_cell`, `line_clear`, `find_path`.

### World integration (`scripts/application/services/skirmish_world.gd`)
- `_get_route_planner(radius, domain)` owns one `RoutePlanner` per
  `"domain:radius"` key; `ensure_grid()` is called with the world's current
  `_route_blocker_version`, bounds, `ROUTE_CELL_SIZE` (`0.3`) and
  `MOVE_BOUNDS_INSET` (`0.3`).
- `_is_route_point_blocked()` delegates to `is_position_blocked_for_unit()`,
  so pathing and step-by-step steering share the exact same blocker truth.
- `plan_land_route(from, to)` keeps the legacy worker/carry waypoint contract
  while now routing around every land blocker (not just water). Results are
  cached in `_land_route_cache` keyed by blocker version + endpoints.
- `_find_unit_route(from, to, radius, domain)` is the uncached route query used
  by move orders, attack approach and `resolve_reachable_destination`.

## Blockers

| Domain | Blocked by | Never blocks |
|---|---|---|
| `land` | deep/shallow water `is_water_position(x, z, -0.25)`, walls/gates and ALL completed solid land buildings (exact OBB footprints; closed gates and unbreached walls block, open gates let everyone pass), static natural obstacles via spatial hash (`NaturalObstacleRules`: trees 0.55 m / 1.1 m tile, wood stacks 0.55 m, stone 1.10, gold 1.00, iron 1.10, berry 0.70, logs 0.90), mountains via `TerrainShape.is_terrain_blocked(def, x, z, -radius)`, playable bounds inset | unfinished building sites, breached/destroyed walls, dock/shipyard (`requires_water`), fields, open gates, harvested/felled/regrowing/carried nodes, live animals/sheep, fish shoals, friendly or hostile units |
| `naval` | everything that is not `is_naval_water_position(x, z, SHIP_WATER_MARGIN)` | fish shoals (never block ships) |

Natural obstacle query uses the existing `4 m`-cell spatial hash
(`_natural_obstacle_grid` / `_natural_obstacle_cells`) and only scans the
cells overlapping `radius + MAX_BLOCKING_RADIUS (1.2 m)`.

Building blockers use two cached lists rebuilt lazily when
`_route_blocker_version` changes:
- `_wall_blocker_cache`: alive + constructed wall/gate buildings whose
  definition has `blocks_movement`, not breached, and not an open gate
  (`is_position_blocked_by_wall` preserves this walls/gates-only contract).
- `_building_blocker_cache`: alive + constructed ordinary land buildings
  (`_definition_blocks_land_units(definition)` = not `requires_water` and not
  field), covering Town Center, houses, barracks, camps, towers, etc.
Both feed `is_position_blocked_for_unit` (land) and the OBB tests use
`FootprintCollision` against `get_building_obb(building)`, so rotated walls and
gates block on their true rotated rectangle, not a circle. See
`docs/integration/building_collision.md` for push-out, spawn, worker and
attack reach contracts.

## Cache invalidation

`_invalidate_routes()` increments `_route_blocker_version` and clears
`_land_route_cache`. It is called from:

- `start_match()` (full reset),
- `_sync_natural_obstacle_node()` and `_remove_natural_obstacle_node()`
  (spawn, stage change, regrow, felling),
- `handle_building_completed()`, `_on_building_died()`,
  `_update_wall_breach_state()`, `_set_gate_state()` (gate state transitions),
  upgrade completion,
- `_spawn_building()` for already-completed solid land buildings
  (`_definition_blocks_land_units`), not only `blocks_movement` walls.

Planner grids rebuild lazily on the next route query after a version bump;
there is no per-frame grid rebuild.

## Mountain terrain features (TERRAIN-FEATURES contract)

Cross-ref: `docs/integration/terrain_features.md` §7 and
`docs/integration/natural_obstacles.md`.

- `_is_mountain_blocked(x, z, radius)` calls
  `TerrainShape.is_terrain_blocked(def, x, z, -maxf(radius, 0.0))` — the negative
  margin expands each mountain core by the unit radius (core radius is
  `mountain_radii[i] * TerrainShape.MOUNTAIN_CORE_FRACTION`). The same sign
  rule is used in `is_position_blocked_for_unit` (land), `_is_resource_position_dry`,
  `resolve_reachable_destination`, and therefore the A* route planner (which
  only sees blockers through `_is_route_point_blocked`).
- `RoutePlanner` treats every mountain core as a circular obstacle with
  effective radius `blocking_radius + unit_radius`; authored gaps/passes between
  cores are ordinary walkable cells, so routes pass through them or detour
  around flanks. It never routes through cores.
- `_validate_building_terrain(definition, position)` rejects non-water
  buildings when `MapDefinition.has_terrain_features()` and:
  - the centre or any of 9 footprint samples (centre + 8 perimeter midpoints/
    corners at half footprint extents) satisfies
    `TerrainShape.is_terrain_blocked(map_def, sx, sz, -0.75)` -> reason
    `&"mountain"`, message `"Cannot build on a mountain."`;
  - the centre slope or any sample
    `TerrainShape.get_slope_degrees(map_def, x, z) > 22.0` ->
    reason `&"steep_slope"`, message `"Cannot build on steep ground."`.
  Water placement keeps `&"invalid_terrain"` (`"Cannot build on water."`).
  Docks (`requires_water`) return earlier through the shoreline check. Hills
  with the recommended `h / r <= 0.22` stay below 22° and remain buildable;
  steep skirts and mountains are rejected on both server (`can_place_building`,
  `request_build`) and client ghost validation.
- Free-spot / spawn helpers avoid mountains:
  `_is_spawn_candidate_free` rejects `_is_mountain_blocked(candidate, 0.5)`
  (so `_find_spawn_position` rings skip the core), and `_animal_spot_ok`
  already uses `_is_resource_position_dry` (mountain-aware).
- Resource/forest placement: `MapResourceLayout._node_ok` rejects points where
  `TerrainShape.is_terrain_blocked(def, x, z, -1.2)`, keeping generated
  resource nodes and forest clumps at least 1.2 m outside mountain cores;
  `TestValleyMap` forest/ridge placement already skips mountain footprints.
  `MapGenerator.build_resource_layout` for test valley + added mountain yields
  104 nodes with 0 on the mountain.

## Reachable destination policy

`resolve_reachable_destination(from_xz, desired_xz, unit_radius = 0.38, domain = &"land") -> Vector3`:

1. Clamp desired point into playable bounds (`MOVE_BOUNDS_INSET = 0.3 m`).
2. If the point passes `_is_reachable_point` (bounds + unified blocker), use it.
3. Otherwise deterministic concentric ring search: `0.4 m` steps, 12 angles
   per ring, up to 24 rings (9.6 m).
4. If still blocked, fall back to the planner's nearest passable grid cell
   (bounded 48 rings).
5. Last resort returns the clamped desired point (caller still rejects invalid
   finite/out-of-bounds inputs as before).

`request_move()` uses `_order_unit_move_with_route()` per unit/formation slot:
- Resolves each slot with `resolve_reachable_destination`.
- Plans a route from the unit's current XZ to the resolved slot.
- Writes `order_move(final_target)` (with ground height, or water surface for
  ships) and `set_move_via(waypoints)`.
- If the planner reports `no_path`, emits once per order:
  `"No path to destination."` and still follows the partial route to the
  nearest reachable edge.

Out-of-bounds/NaN destinations keep the existing
`"Move destination is outside the battlefield."` rejection. Ships ordered to
land keep `"Ships can only move on water."` rejection; mixed groups keep ships
on water.

## Steering, replanning and approach

- `_tick_move_task` follows `move_via` waypoints then the final target with
  `ARRIVAL_DISTANCE = 0.06`.
- Stall handling (`_update_move_stall`): accumulates blocked time with
  progress anchor (`0.35 m` threshold). After `0.5 s` blocked, one
  deterministic replan (`_replan_unit_route`); after `1.6 s` fully stalled,
  drops carried sheep and stops the order. No infinite spinning.
- Attack orders (`_ensure_attack_route`): units move around natural/buildings
  to a reachable approach point outside the target footprint on the unit's
  side (`_attack_approach_point`), throttled to one plan per `0.4 s` / target
  movement `> 0.7 m`. Enemy movement-blocking walls keep the existing
  auto-switch rule (blocked attacker turns on the nearest enemy wall within
  `BLOCKED_ATTACK_SWITCH_SECONDS`) so wall sieging is unchanged.
- Worker gather/deliver/build calls `plan_land_route()` per leg
  (`SkirmishWorkerService._plan_route`) and follows `move_via` around
  blockers; interaction reach (`GATHER_REACH_MARGIN`, build/dropoff margins)
  is unchanged and stops outside obstacle footprints.
- Carry orders (`request_carry_sheep`) plan through `plan_land_route()`;
  `_tick_carry_task` follows the waypoints then closes to pickup distance.
- Rally points (`_apply_rally_point_to_unit`) use the same
  `_order_unit_move_with_route()` for land and naval units (preserving ground
  height / water-level Y semantics).
- Hero third-person input (`request_hero_move_input`) still steps through
  `SkirmishUnitEntity.advance_towards()` with the unified blocker (natural
  obstacles, walls/gates, completed solid buildings and mountains) and axis
  slide; it also pushes the hero out first if scripted inside a footprint, so
  it can never enter or remain inside a blocker.
- Per simulation tick (`_tick_units`) `_resolve_units_inside_solid_buildings()`
  is a deterministic safety net that pushes any land unit/hero/worker whose
  body overlaps a solid building/wall/gate OBB to the nearest free footprint
  edge (prefers an exit clear of every other solid footprint and inside bounds;
  up to 3 passes, no jitter). Completion and upgrade additionally run an
  immediate push-out. Under-construction sites stay walkable until completion.

## Determinism & performance

- All searches use ordered integer cell indices, fixed neighbour order and
  deterministic tie-breaking; identical inputs produce identical waypoints and
  expansion counts (`test_route_planner.gd`, huge-map check).
- No path planning runs per tick; ordering plans once, blocked units replan at
  most once per stall window. Route grid and edge/los caches are reused.
- Measured on test valley (`64 × 58 m`, `80 × 72` route cells):
  - first land grid build (cold): ~`55 ms`,
  - cross-river plan (cold grid): ~`155 ms` (`492` expansions, `2021` edge
    checks),
  - subsequent plan on cached grid/edges: ~`19–44 ms`.
- Pure huge-grid planner sanity (`164 × 150 m`, `205 × 187` cells, wall with
  gap): grid build ~`13 ms`; route query ~`0.41 s` (`13466` expansions,
  `53928` cached edge checks) with the synthetic pure callback. World
  callbacks are more expensive than the synthetic lambda; grids are rebuilt
  lazily only after blocker version changes.

## Tests

- `tests/unit/test_route_planner.gd` — 6 tests: direct path, barrier detour,
  enclosed pocket (no_path nearest edge), deterministic identical paths,
  nearest passable cell, naval domain.
- `tests/integration/test_unit_reachability_world.gd` — 10 tests: map corner,
  forest barrier/stone pile, destination inside stone/wall/building/water
  resolves to nearest free edge, wall enclosure feedback and stop outside,
  5-unit group detour, worker gathering behind a blocking tree, attack target
  behind obstacle, hero RTS detour + hero-mode blocker respect, ship lake route
  + land rejection, deterministic + huge-map bounded performance.
- Updated `tests/integration/test_seeded_maps.gd` ford crossing assertion (grid
  route approaches the ford rather than ending exactly on its center) and
  `tests/integration/test_skirmish_world.gd` wall test (standing wall segment
  is now detoured; destroyed wall is crossed directly).
- `tests/integration/test_mountain_world.gd` — 4 tests: unit cannot enter a
  mountain core and detours around it; units cross a gap between two mountain
  cores; building placement rejects mountain core (`mountain`) and steep skirt
  (`steep_slope`), flat ground stays buildable, spawn-candidate helper skips
  the core and generated resources avoid the mountain; hero third-person input
  is stopped at the flank and RTS move routes around. Result: 4/4 passed.
- `tests/integration/test_natural_obstacles_world.gd` — 6 tests (radii incl.
  wood stack 0.55, non-blocking animals/fish/carcass, depletion/felling/regrow
  grid updates, carried sheep/layout registration/2000-query perf, ships ignore
  obstacles + worker gather clearance). Result: 6/6 passed.
- `tests/integration/test_buildings_block_units_world.gd` — 8 tests for the
  solid land-building collision layer (faces/corners/diagonals, A* detour,
  destination clamping, group formation, hero RTS/input, melee attack edge,
  worker build/deliver, trained spawn, gates/destroyed/unfinished sites,
  adjacent-wall push-out stability, livestock drive, ships/Docks/Fields
  exemptions). Result: 8/8 passed; see `docs/integration/building_collision.md`.
- `tests/integration/test_livestock_control.gd` — 6 tests (drive, spacing,
  validation/feedback, obstacle-resolved destination, stop, selection/input).
  Result: 6/6 passed.

Commands:
```bash
SUITES="res://tests/unit/test_route_planner.gd,res://tests/integration/test_unit_reachability_world.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```
Result: unit 6/6 passed, integration 10/10 passed; `test_seeded_maps.gd` 3/3
passed; content validator PASSED (0 errors / 0 warnings).

## Limitations / follow-ups

- Grid is 2D (XZ); units still steer on terrain height via `snap_unit_to_ground`.
- No slope cost / soft avoidance; all blockers are hard binary obstacles.
- Building footprints are tested as exact rotated OBBs (`FootprintCollision`);
  natural/static resource nodes remain circles.
- Mountain blocking uses the circular core (`is_terrain_blocked`); the steep
  visual skirt outside the core is walkable for units (placement rejects it).
- Gate passability is state-driven: `_set_gate_state()` invalidates routes,
  `_rebuild_wall_blocker_cache()` skips open gates (all units pass) and includes
  closed/opening/closing gates; breached/destroyed gates never block.
- String-pull uses binary-searched verified chords, which may yield slightly
  more waypoints than a globally optimal visibility graph on very twisty
  paths, while keeping the route valid and deterministic.
- Rebuilding the cached grid after a dynamic blocker change is an O(cells)
  lazy scan; on very large maps with frequent construction/destruction this
  can cause a one-frame planning spike when the next move order is issued.
