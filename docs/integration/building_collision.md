# Building Collision (Solid Land Footprints / OBB)

User request: "binaların içinden geçme sorununu düzelt." (units passing
through / walking inside buildings). Every **completed** land building is now a
solid obstacle for land units, using its exact rotated OBB footprint, in
addition to the existing walls/gates, natural obstacles, water, mountains and
bounds blockers. All decisions are server-authoritative in
`SkirmishWorld`; clients only send move/attack/gather/build intents.

## What blocks and what does not

| Object | Blocks land units? | Notes |
|---|---|---|
| Town Center, House, Barracks, Archery Range, Stable, Workshop, camps, towers, Blacksmith, Shrine, Farm, etc. (completed) | **Yes** | Exact OBB from `BuildingDefinition.footprint` + building yaw (`get_building_obb`). |
| Walls (`wooden_wall`, `stone_wall`, `reinforced_wall`, `great_wall`) | **Yes** (alive + constructed + not breached) | Existing walls-only contract kept in `is_position_blocked_by_wall`. |
| Gates (`wooden_gate`, `stone_gate`, `reinforced_gate`, `great_gate`) | **Closed / Opening / Closing: yes. Open: no (all units incl. enemies).** | `SiegeRules.blocks_movement` + `is_gate_open`; breached/destroyed never block. |
| Under-construction sites (any building) | **No until completion** | Kept existing behavior; completion pushes overlapping units out (`handle_building_completed` / upgrade completion). |
| `requires_water` buildings (Dock, Shipyard) | **No** | Never land blockers. |
| Fields (`definition.is_field()`) | **No** | Farm fields stay walkable. |
| Unbreached/breached state | Breached walls/gates never block | `_update_wall_breach_state` invalidates routes. |
| Naval units (ships) | **Never blocked by land buildings** | `is_position_blocked_for_unit(..., &"naval")` ignores them; ships only use naval water checks. |

### Blocker cache & unified query

`_route_blocker_version` is the single invalidation counter (`_invalidate_routes()`).
Two lazy caches rebuild when the version changes (`_ensure_building_blocker_caches`
→ `_rebuild_wall_blocker_cache`):

- `_wall_blocker_cache`: alive + constructed buildings whose definition has
  `blocks_movement` (walls/gates), skipping open gates and breached/destroyed
  pieces (existing `is_position_blocked_by_wall` semantics).
- `_building_blocker_cache`: alive + constructed ordinary land buildings where
  `_definition_blocks_land_units(definition)` is true (not `requires_water`,
  not a field, not `blocks_movement`).

Public queries:

- `is_position_blocked_by_wall(x, z, radius = UNIT_BODY_RADIUS)` — walls/gates only.
- `is_position_blocked_by_building(x, z, radius = UNIT_BODY_RADIUS)` — completed
  ordinary land buildings (OBB test).
- `is_position_blocked_for_unit(x, z, radius, domain)` — the single truth used
  by movement, steering, A* route planner (`_is_route_point_blocked`), worker
  legs, livestock, wild animals and spawn checks: on `land` it ORs
  wall + building + natural obstacle + water + mountain blockers. `radius <= 0`
  uses `FootprintCollision.point_in_obb` (strict interior), positive radius uses
  `FootprintCollision.circle_overlap(obb, point, radius)`.

Invalidation call sites: `start_match`, `_sync_natural_obstacle_node`,
`_remove_natural_obstacle_node`, `handle_building_completed`,
`_on_building_died`, `_update_wall_breach_state`, `_set_gate_state` (every gate
state transition), upgrade completion, and `_spawn_building` for already
constructed solid land buildings (`_definition_blocks_land_units`, no longer
only `blocks_movement`).

## Push-out safety net

1. **Building completion / upgrade**: `_push_units_out_of_completed_wall()`
   (name kept for callers/tests) now handles every solid land building via
   `_building_blocks_land_units()`; it pushes overlapping land units out of
   all solid blockers immediately (builders finishing a house/wall segment are
   never trapped). Completed walls/gates still push overlap along their OBB.
2. **Per-tick server net** (`_tick_units` → `_resolve_units_inside_solid_buildings`
   before `enforce_world_bounds`): any alive land unit/hero/worker whose body
   (margin `UNIT_BODY_RADIUS + 0.05 = 0.43 m`) overlaps a solid building/wall/
   gate OBB is moved to the nearest free footprint edge, up to 3 passes, then
   `snap_unit_to_ground`. Candidate exits come from
   `FootprintCollision.push_out_candidates(obb, point, margin)` (4 face exits
   of the grown OBB, nearest-first). The closest candidate that is inside the
   playable bounds (`MOVE_BOUNDS_INSET`) and clear of every other solid
   footprint is chosen; if none is free, `push_point_out` of the primary OBB is
   used. Deterministic, no random jitter, no ping-pong between adjacent walls.
3. **Hero third-person input** (`request_hero_move_input`): pushes the hero out
   of any solid footprint before applying WASD input; `advance_towards` already
   blocks entry via the unified blocker with axis sliding.

`_spawn_unit_with_definition` intentionally does **not** push at spawn time
(existing tests spawn inside a wall and then call push/tick explicitly);
trained/rallied spawns use the safe spawn finder below.

## Spawns, destinations, workers, combat, livestock

- **Trained unit spawn** (`_find_spawn_position` + `_is_spawn_candidate_free`):
  rejects walls, solid buildings (`is_position_blocked_by_building(0.55)`),
  natural obstacles (`0.55`), water, mountains, units/resources. Fallback
  rings first pick the nearest candidate that is building/wall/water/mountain
  clear (`_is_spawn_candidate_building_clear`), then wider rings up to 12 m;
  a trained unit never spawns inside a completed building footprint.
- **Move destination inside a building** (`request_move` →
  `resolve_reachable_destination`): clamps to the nearest free edge via
  deterministic ring search / planner nearest passable cell, then routes
  around buildings with A*. `_is_land_destination_blocked` includes building
  blockers.
- **Attack / melee** (`_tick_attack_task`, `_attack_approach_point`,
  `_ensure_attack_route`): approach point is the closest point on the target
  building OBB pushed out by `UNIT_BODY_RADIUS + 0.2`; `_get_target_body_radius`
  already returns the max footprint half extent so attack reach from outside
  reaches the footprint edge. Attackers never need to enter the footprint and
  never step inside while approaching.
- **Workers** (`SkirmishWorkerService`): gather/build/deliver legs plan with
  `plan_land_route` around the unified blockers and stop at the existing reach
  margins (`BUILD_REACH_MARGIN = 0.9`, `DROPOFF_REACH_MARGIN = 0.9`,
  `GATHER_REACH_MARGIN = 1.35`) outside the building footprint.
- **Livestock drive** (`request_move_livestock`, `_tick_livestock_movement`):
  target slots resolve through `resolve_land_move_destination` (building-aware);
  per-tick walkability rejects `_is_resource_position_dry` (which now also
  rejects `is_position_blocked_by_building(x, z, 0.3)`) and natural obstacles.
  A sheep driven into a building clamps to the outside edge and never enters.
- **Wild animals / sheep wandering**: walkable checks use
  `is_position_blocked_for_unit(..., &"land")` (or
  `_is_resource_position_dry`), so they also avoid buildings.
- **Ship landing** (`validate_ship_landing`): landing spots reject wall,
  building and natural-obstacle blockers.
- **AI**: AI units/orders go through `request_move` / the same route planner,
  so AI paths detour around building clusters.

## Tests

- `tests/integration/test_buildings_block_units_world.gd` — **8/8 passed**:
  1. `test_completed_buildings_block_faces_corners_and_diagonals` — House,
     Barracks and Town Center block centres, all four faces, square diagonal
     corners (not circle approximations); diagonal steering never squeezes
     inside; a body spawned inside a building is pushed out on the next tick
     with no jitter.
  2. `test_route_around_building_cluster_clamps_destinations_and_group_formation`
     — three adjacent houses form a wall; A* waypoints stay outside; single
     unit detours and arrives; destination inside a house clamps to nearest
     edge; 5-unit group all settle outside; enemy (AI-style) unit also routes.
  3. `test_hero_rts_and_third_person_input_cannot_enter_building` — hero RTS
     move into a house stops at the edge; WASD input never crosses the wall;
     scripted inside is pushed out by the next hero input.
  4. `test_melee_attack_building_stops_at_edge_not_inside` — frontal and
     diagonal militia attackers damage an enemy house from the OBB edge and
     never step inside.
  5. `test_worker_builds_and_delivers_outside_and_trained_unit_spawns_outside`
     — construction site is walkable until completion; worker never stands
     inside while building; completed house blocks; wood gather + Town Center
     delivery from outside; trained militia spawns outside the Barracks.
  6. `test_gate_closed_open_destroyed_and_unfinished_site_policies` — closed
     gate blocks, friendly proximity opens it, mover crosses the gateway, gate
     closes again; destroyed house walkable next tick and crossed; unfinished
     site walkable and pushes unit out on completion.
  7. `test_push_out_between_adjacent_walls_is_stable_and_bounds_safe` — body
     inside one of two adjacent walls picks the free outer exit (no
     oscillation), stays inside bounds; rotated wall pushes along its true
     local axes.
  8. `test_livestock_drive_clamps_and_ships_docks_fields_ignore_land_blockers`
     — driven sheep target and path stay outside a house; Dock/Field never
     land blockers; a house overlapping lake water blocks land queries but
     never naval queries.

- `tests/integration/test_building_collision_world.gd` — OBB/placement gaps,
  bounds from full rotated extents, resource circle-vs-rotated-rect, wall
  push-out, snap rules (wood stack test now uses `get_blocking_radius()`).
- `tests/integration/test_unit_reachability_world.gd` — destination inside
  building/wall resolves to nearest free edge; A* route around obstacles.
- `tests/integration/test_wall_gate.gd`, `test_wall_siege_only.gd`,
  `test_wall_rotation.gd`, `test_wall_line_building.gd`,
  `test_wall_line_match.gd`, `test_natural_obstacles_world.gd`,
  `test_fishing_world.gd`, `test_skirmish_naval.gd` — all passed in the
  regression batch (65 tests, only pre-existing unrelated stale fixtures
  failed before they were root-caused: `test_combat_options_contract_keeps_legacy_dicts`
  expects `GameSettings.get_snapshot().size() == 15` but concurrent settings
  work added keys -> 21, and the tile-grid placement-gap fixture in
  `test_wall_line_building.gd` was updated for `BuildGrid` snapping and now
  passes 7/7).

```bash
SUITES="res://tests/integration/test_buildings_block_units_world.gd,res://tests/integration/test_building_collision_world.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## Known limitations

- Under-construction sites are intentionally non-blocking until completion
  (existing contract); ghost/placement validation handles spacing.
- Units are pushed out via the nearest footprint face exit; in extremely dense
  base layouts where every face exit is overlapped by another solid footprint
  the fallback clamps to the primary OBB face (subsequent passes/tick continue
  resolving); no path is sent through solid geometry.
- Unit-vs-unit collision is not hard blocking (kept existing behavior); only
  buildings, walls/gates, natural obstacles, water, mountains and bounds are
  hard blockers.
- Projectiles/arrows are presentation/event driven and are not simulated
  against building collision.
- `_spawn_unit_with_definition` does not auto-push at spawn (tests rely on
  explicit placement); the next simulation tick resolves any unit spawned
  inside a solid footprint.
