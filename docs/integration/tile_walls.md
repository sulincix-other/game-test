# Tile Walls — seamless 1.1 m tile wall placement

Status: **COMPLETE — world patch applied**. Domain/data/models/placer/network
input AND `skirmish_world.gd` integration are landed (see final results below);
`docs/integration/tile_walls_world_patch.md` records the applied old→new blocks.

## Contract

1. **Walls and gates are 1×1 tile cells**: `footprint = Vector2(1.1, 1.1)`
   (`BuildGrid.TILE_SIZE`), snapped to tile centers on the 1.1 m lattice
   (`(cell + 0.5) * 1.1`). `BuildGrid.is_exempt()` now returns `false` for
   everything (legacy API kept); `snap_for_definition()` snaps walls/gates like
   every other building; `get_definition_tiles()` returns `Vector2i(1, 1)` for
   all 8 wall/gate definitions (wooden/stone/reinforced/great walls and gates).
   Non-wall buildings are unchanged.
2. **Tile path planner** (`WallLinePlanner`):
   - drag start/end snap to nearest tile cells (`BuildGrid.get_tile_at`);
   - deterministic 4-connected (edge-adjacent) tile path from start cell to end
     cell inclusive;
   - straight X/Z runs produce `|delta| + 1` cells; a 17-tile span yields
     exactly **17** segments; diagonal/general drags use an exact-integer DDA
     staircase supercover (X step wins exact ties) of `|dx| + |dz| + 1` cells —
     never a corner-only diagonal step;
   - entries `{"cell": Vector2i, "center": Vector3, "yaw": float}`; `center` is
     the tile center (y copied from start); `yaw` is axis-aligned along the
     outgoing/incoming tile step (`0` for X step, `PI/2` for Z step; never 45°)
     so the square cell never rotates into neighbouring cells;
   - cap `MAX_SEGMENTS = MAX_WALL_LINE_SEGMENTS = 64` (raised from 24), truncating
     to a contiguous prefix;
   - legacy aliases kept: `is_wall`, `get_segment_spacing` (1.1 m for walls),
     `get_segment_count`, `plan_centers`, `plan_segments`, `normalize_wall_yaw`,
     `get_yaw_for_direction`, `get_line_yaw`; new helpers `get_tile_at`,
     `get_cell_center`, `are_cells_edge_adjacent`, `is_contiguous_path`,
     `build_tile_path`, `plan_cells`, `get_tile_step_yaw`, `get_cell_yaw`,
     `normalize_tile_yaw`.
3. **No interior holes (world patch)**: `request_build_wall_line` snaps every
   requested center, verifies 4-adjacency, validates/pays in order and **stops
   at the first invalid cell** (blocked/duplicate/out-of-bounds/non-adjacent/
   insufficient resources), placing only the contiguous prefix from index 0.
   An invalid first cell rejects the whole batch; duplicate/occupied cells
   stop the line instead of skipping. Batch cap 64. Feedback:
   `"Wall line placed: N segment(s)"` with exact placed tile count.
4. **Placer** (`SkirmishBuildPlacer`): wall drag preview uses
   `WallLinePlanner.plan_segments`, shows one 1.1 m ghost/plate per planned tile
   (`_chain_cells`, `get_chain_cells()`), tints each cell green/red, and
   `confirm_wall_chain` sends only the contiguous valid prefix
   (`valid_positions`/`valid_yaws`); an invalid interior cell stops the prefix
   (red cell stays visible). Plain wall placement/ghost snap to tile centers and
   show the 1×1 tile overlay. Hint text mentions 1.1 m wall tiles.
5. **Network input**: `NetworkMatchInput` wall-line mode snaps the ghost to the
   tile center, draws a 1.1 m square `WallTilePlate` (and 1.1 m square markers
   per sampled tile), and each click samples the tile path from the previous
   tile to the new tile with `WallLinePlanner.plan_cells` (edge-connected, no
   gaps), capped at 64. `SkirmishCommandCodec.MAX_WALL_SEGMENTS` and
   `MAX_POSITIONS` raised 24 → 64 (safe: file was clean/unmodified). Executor
   already forwards positions/yaws; no executor change needed.
6. **Gate passability**: open gate removes its 1.1×1.1 tile from the wall
   blocker cache; free corridor width 1.1 m > unit body diameter 0.76 m
   (`UNIT_BODY_RADIUS = 0.38`), so standard units pass. Closed/opening/closing
   gate tile blocks like a wall; wall→gate upgrade keeps entity id, tile cell
   and yaw 0, resets closed. Gate trigger radii scaled to 1.8 / 2.0 / 2.2 / 2.4.

## 17-tile proof (pure planner)

`test_tile_wall_planner.gd` builds a tile row from cell `(-3, 5)` to `(13, 5)`
(17 cells inclusive) and asserts:

- `plan_segments` returns exactly **17** entries; cell `i` is
  `(-3 + i, 5)`; each center lies inside its tile bounds and maps back via
  `get_tile_at` to the same cell;
- consecutive centers are exactly 1.1 m apart; the merged bounds span exactly
  `17 * 1.1 = 18.7 m` × `1.1 m` with zero gap; neighbours meet exactly on
  their shared edge; `is_contiguous_path` is true.

The world integration proof is `tests/integration/test_tile_wall_seamless_world.gd`
(17 walls spawned on planned centers, cost 34 wood, completed strip sweep shows
every 0.1 m sample blocked and unit body cannot fit through shared edges;
obstacle/duplicate/resource stops leave no interior hole; gate upgrade opens and
closes on the same tile). It is blocked until the world patch is applied.

## Data: old 2×2 m chunk → new 1.1×1.1 m tile cell

| Building | Footprint old→new | HP old→new | Cost old→new | Build s old→new |
|---|---|---|---|---|
| `wooden_wall` | 2.0×2.0 → 1.1×1.1 | 220 → 120 | 6 wood → 2 wood | 4.0 → 1.5 |
| `stone_wall` | 2.0×2.0 → 1.1×1.1 | 480 → 260 | 8 stone → 3 stone | 7.0 → 2.5 |
| `reinforced_wall` | 2.0×2.0 → 1.1×1.1 | 760 → 420 | 12 stone → 4 stone | 10.0 → 3.5 |
| `great_wall` | 2.0×2.0 → 1.1×1.1 | 1200 → 660 | 16 stone+10 gold → 5 stone+3 gold | 12.0 → 4.0 |
| `wooden_gate` (upgrade) | 2.0×2.0 → 1.1×1.1 | 220 → 120 | 20 wood → 5 wood | 5.0 → 2.0 |
| `stone_gate` (upgrade) | 2.0×2.0 → 1.1×1.1 | 480 → 260 | 30 wood+20 stone → 8 wood+5 stone | 8.0 → 3.0 |
| `reinforced_gate` (upgrade) | 2.0×2.0 → 1.1×1.1 | 760 → 420 | 35w+35s+10g → 9w+9s+3g | 11.0 → 4.0 |
| `great_gate` (upgrade) | 2.0×2.0 → 1.1×1.1 | 1200 → 660 | 40w+45s+15g → 10w+11s+4g | 13.0 → 4.5 |

Gate timings (`open` / `close` / `trigger radius`): wooden 0.6 / 0.6 / 1.8 m;
stone 0.8 / 0.8 / 2.0 m; reinforced 1.0 / 1.0 / 2.2 m; great 1.2 / 1.2 / 2.4 m
(old 0.8–1.5 s / 2.6–3.2 m). Rules/upgrades unchanged: wooden→wooden_gate;
stone→stone_gate + watchtower; reinforced→reinforced_gate + guard_tower;
great→great_gate + grand_bastion; gates terminal, non-buildable, gates cannot
upgrade. `siege_only_attack` unchanged (wooden tiers false, stone+ true).
A 17-tile wooden wall line costs 34 wood (vs 10 old 2 m chunks costing 60 wood).

## Models (1.1 m fit)

Wall/gate bodies stay authored in 2 m source space and are wrapped in
`BuildingCoreFortFactory.fit_tile_cell()`: X/Z scaled by `0.55` (great wall
`0.51`), height unchanged, root name preserved under a scaled `TileCellFit`
pivot (`BuildingGrounding.model_bounds` and tests include the transform).
Gate frames are authored at ±0.84 width 0.18 so the inner doorway stays wide
after scaling. Measured bounds (X × Y × Z):

| Model | Width X | Height Y | Depth Z |
|---|---|---|---|
| wooden_wall / wooden_gate | 1.126 | 1.680 / 2.020 | 0.803 |
| stone_wall / stone_gate | 1.070 | 1.817 / 1.970 | 1.023 |
| reinforced_wall / reinforced_gate | 1.099 | 2.150 | 1.144 |
| great_wall / great_gate | 1.086 | 2.737 | 0.841 |

Silhouettes stay readable (wooden < stone < reinforced heights, gate frames,
great-wall gatehouse/braziers/banners) and widths ~1.07–1.13 m fill the 1.1 m
tile with at most ~0.013 m overlap per side, no appreciable neighbour overflow.

## World / network patch status

- `docs/integration/tile_walls_world_patch.md` contains exact old→new blocks for
  `skirmish_world.gd`: cap 64, `can_place_building` snap, `_resolve_wall_line_yaws`
  right-angle tile yaws, and `request_build_wall_line` contiguous-prefix
  placement/feedback. **Not applied** — HERO-RPG owns the file this pass.
- `SkirmishCommandCodec` limit was applied directly (64) with
  `test_network_match_mirror.gd` updated (64 accepted, 65 rejected).
- Old integration docs `docs/integration/walls.md`, `ordered_walls.md`,
  `build_grid.md` still describe the earlier 2 m/exempt contract until the
  follow-up pass updates them with the world patch.

## Tests in this pass

Changed/added (pure, runnable now):

- `tests/unit/test_wall_line_planner.gd` (rewritten, 8 tests) — tile spacing/caps,
  snapping, straight X/Z, diagonal 4-connected, cap 64, yaw helpers, invalid
  fallbacks.
- `tests/unit/test_tile_wall_planner.gd` (new, 5 tests) — 17-cell X/Z proof,
  snapping/both ends, general 4-connected paths, determinism + 64 cap.
- `tests/unit/test_build_grid.gd` (updated) — walls/gates 1×1 tile cells,
  `is_exempt` false, tile-center snap, tile query roundtrips; all buildings
  whole-tile footprints.
- `tests/unit/test_content_models.gd` (updated wall/gate sections) — 1.1 m model
  width/depth bounds, footprint 1.1 data.
- `tests/unit/test_skirmish_definitions.gd`, `test_roster_wave2.gd`,
  `test_building_upgrade_options.gd`, `test_network_match_mirror.gd` — updated
  wall/gate costs/HP/times/footprints/codec cap assertions.
- `tests/integration/test_wall_gate.gd` — breach hit scaled to tile gate HP
  (single method rerun green).
- `tests/integration/test_wall_rotation.gd`,
  `test_wall_line_building.gd`, `test_wall_line_match.gd`,
  `test_building_collision_world.gd`, `test_buildings_block_units_world.gd` —
  updated to 1.1 m tile geometry/contiguous-prefix contract (rerun after world
  patch follow-up).
- `tests/integration/test_tile_wall_seamless_world.gd` (new, 4 tests) — full 17-tile
  seamless world integration, obstacles/duplicates/resources, 64 cap, data
  stats, wall→gate tile upgrade/open/close. **Not run** (needs world patch).

Exact results of the pure/current runs are reported in the final task summary.
Integration wall-line suite command is in `tile_walls_world_patch.md`.

## Screenshots

No rendered screenshots were captured in this pass (headless-only environment
while world file is owned by HERO-RPG); capture after the world patch follow-up
(17-tile drag preview + completed wall line + gate opening).

## Known limitations

- World `request_build_wall_line` currently still skips invalid interior cells
  until the prepared patch lands; seamless guarantee is therefore **planner +
  placer + codec now, world pending**.
- Single manually placed 45°-rotated walls still keep their folded yaw
  (`_normalize_building_yaw` unchanged); only tile line placement emits
  axis-aligned yaws. Adjacent tile cells next to a 45° wall are rejected by the
  rotated OBB overlap check, so seamless chains require axis-aligned cells.
- Offline `SkirmishMatch` placer is full drag-preview; online
  `NetworkMatchInput` uses click/tile-path sampling (ghost + 1.1 m markers)
  rather than drag preview.
- Wall-line worker queue continuation (`_wall_chain_queues`) is unchanged and
  still keyed per worker; manual reassignment pruning remains a follow-up.


## World patch applied — final results (follow-up pass)

HERO-RPG committed `01f3f34` freeing `skirmish_world.gd`; applied all four
blocks from `tile_walls_world_patch.md`:
- `MAX_WALL_LINE_SEGMENTS = 64`;
- `can_place_building` snaps every building via `BuildGrid.snap_for_definition`;
- `_resolve_wall_line_yaws` uses right-angle `normalize_tile_yaw` + snapped
  tile-step yaw (`get_tile_step_yaw`, folded 0 for square cells);
- `request_build_wall_line` snaps centers, enforces 4-adjacency, stops at first
  invalid cell (no interior skip), rejects when first cell invalid, spawns
  `validation.position`, `skipped = positions.size() - placed_count`, feedback
  `"Wall line placed: N segment(s)"` + `(K not placed)` / out-of-resources.
No additional gate/upgrade/collision/tolerance code changes were needed: 1×1
open gate corridor is 1.1 m > unit diameter 0.76 m, and adjacent tile walls
join at 1.1 m centers under `-WALL_JOIN_TOLERANCE = -0.05`.

Targeted tests (run once after patch; two fixture fixes rerun ONLY those
methods):
- `test_tile_wall_seamless_world.gd` — 4/4 PASS (17-tile exact 17 contiguous
  walls/no gaps, obstacle/duplicate/resource stop no hole, 64 cap + costs/HP,
  wall→gate same-tile upgrade + closed/open/close).
- `test_wall_line_building.gd` — 7/7 PASS (resource-stop fixture updated to
  2-wood tile cost; single-method rerun PASS).
- `test_wall_rotation.gd` — 5/5 PASS.
- `test_wall_line_match.gd` — 3/3 PASS (real-scene drag preview/confirm).
- Gate/upgrade seamless fixture: far-corner park fixed to farthest corner from
  the gate (single-method rerun PASS); `test_wall_gate.gd`/`test_wall_siege_only.gd`
  unchanged and previously green (not impacted by world line-yaw/skip patch).
- Content validator: PASSED 0 errors / 0 warnings. Code hygiene: 4/4 PASS.
- Docs updated to tile cells: `walls.md`, `ordered_walls.md`, `build_grid.md`.
- `tile_walls_world_patch.md` old→new blocks now match the applied world code.
- Screenshots: none captured (headless pass).
