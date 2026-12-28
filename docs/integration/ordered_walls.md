# Ordered tile wall construction

Status: **landed + tile-cell world patch applied** (1.1 m tile cells, 64 cap).
See `docs/integration/tile_walls.md` for the full contract/data/model tables
and `tile_walls_world_patch.md` for the applied world diff.

## Player-facing behaviour

- Select an owned Worker and press a wall build tile (`building.wooden_wall`,
  upgraded walls). Walls/gates are 1x1 tile cells (`footprint = Vector2(1.1, 1.1)`).
- **Drag** with LMB: press anchors at the snapped start tile; dragging previews
  a 4-connected tile path (`WallLinePlanner.plan_segments`: start/end cells
  inclusive, straight X/Z gives `|delta| + 1` cells — a 17-tile span = 17
  walls; diagonal drags are deterministic staircases with no corner-only
  steps; axis-aligned 0/90° yaw; cap 64). Each cell ghost is tinted valid/invalid.
  A plain **click** still places one tile wall and exits mode.
- Releasing calls `SkirmishWorld.request_build_wall_line(...)`:
  - validates wall/workers/early age+prereq gates once;
  - snaps every requested center to its 1.1 m tile cell, requires 4-adjacency,
    then validates/pays in order;
  - **stops at the first invalid cell** (blocked/duplicate/out-of-bounds/
    non-adjacent/insufficient resources) and places only the contiguous prefix
    from index 0 — no interior holes; an invalid first cell rejects the batch;
  - duplicate/occupied cell stops the line (no skipping); spawn uses the
    validated snapped tile-center position;
  - workers start on the first sites; remaining sites queue per worker in
    `_wall_chain_queues` and `_continue_wall_chains` advances as sites complete;
  - feedback: `"Wall line placed: N segment(s)"` with exact placed tile count,
    plus `(K not placed)` and/or `— out of resources` when applicable.
- Placer stays in wall mode after placing a line; right-click/Esc cancels.
- Adjacent tile walls join edge-to-edge at 1.1 m centers (`gap =
  -WALL_JOIN_TOLERANCE = -0.05`, half extent 0.55 → overlap 0). Completing a
  wall pushes units out of the 1.1 m cell footprint.
- Build hint mentions left-click one 1.1 m wall tile or drag a tile line.

## Architecture / files

| File | Role |
|---|---|
| `scripts/domain/construction/wall_line_planner.gd` | tile path planner: `plan_cells`, `plan_segments` (`{cell, center, yaw}`), `get_tile_step_yaw`, `normalize_tile_yaw`, `are_cells_edge_adjacent`, `is_contiguous_path`, `MAX_SEGMENTS = MAX_WALL_LINE_SEGMENTS = 64`, legacy aliases |
| `scripts/domain/construction/build_grid.gd` | 1.1 m tile grid; walls/gates not exempt; `get_tile_at`, tile-center snap |
| `scripts/application/services/skirmish_world.gd` | `MAX_WALL_LINE_SEGMENTS = 64`, tile snap in `can_place_building`, tile-axis `_resolve_wall_line_yaws`, contiguous-prefix `request_build_wall_line`, `_wall_chain_queues`/`_continue_wall_chains`, wall join tolerance/push-out |
| `scripts/presentation/skirmish/skirmish_build_placer.gd` | drag preview via tile path, 1.1 m ghost/plates, `get_chain_cells`, contiguous-prefix confirm, `wall_line_placed` |
| `scripts/presentation/skirmish/skirmish_input_controller.gd` | routes wall press/drag/release and cancel paths |
| `scripts/presentation/match/network_match_input.gd` | online wall-line: tile-snapped ghost + 1.1 m plate/markers, click samples tile path, 64 cap |
| `scripts/networking/skirmish/skirmish_command_codec.gd` | `MAX_WALL_SEGMENTS = MAX_POSITIONS = 64` |
| `data/buildings/*_wall.tres`, `*_gate.tres` | 1.1×1.1 footprint, per-tile costs/HP/build times |

Simulation remains server-authoritative: placer/network input only preview and
send tile centers; world re-validates every cell, spends atomically and assigns
workers.

## Tests

- `tests/unit/test_wall_line_planner.gd` (8) + `tests/unit/test_tile_wall_planner.gd` (5):
  tile snapping, 17-tile X/Z exact, diagonal 4-connected, determinism, cap 64.
- `tests/integration/test_tile_wall_seamless_world.gd` (4): 17 contiguous tile
  walls/no gaps, obstacle/duplicate/resource prefix stops, 64 cap + data stats,
  wall→gate tile upgrade + closed/open/close.
- `tests/integration/test_wall_line_building.gd` (7): tile batch spending,
  single-worker chain, contiguous stop/no hole, resource stop, validation,
  cap, tile join vs non-wall 0.4 m gap.
- `tests/integration/test_wall_line_match.gd` (3): real-scene drag preview →
  release places line/keeps mode; single click; cancel.
- `tests/integration/test_wall_rotation.gd` (5): yaw folding, axis yaws,
  tile-center snap/spawn, tile join & rotated standalone OBB.

## Known limitations

- Online wall line is click/tile-path sampled (ghost + markers), not a drag
  ghost chain.
- Chain queue continuation is keyed per worker; manual reassignment pruning
  happens on death/chain end.
- 45°-rotated single walls remain supported standalone but cannot join
  neighbouring tile cells (rotated OBB overlaps); use axis-aligned tile lines.
