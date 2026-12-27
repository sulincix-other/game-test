# Ordered wall construction (Age-of-Empires-style wall lines)

Status: **landed** (lead). Wall placement supports dragging a line: the game plans
adjacent wall segments from the drag start to the drag end, previews every segment as a
chain ghost, places the whole line on release, and a single worker builds the segments
one after another.

## Player-facing behaviour

- Select at least one own Worker and press a wall build tile (`building.wooden_wall`,
  upgraded walls) in the build command tab.
- **Drag** with LMB: the press anchors the first ghost at the drag start, dragging shows a
  chain of ghost segments (`WallLinePlanner.plan_centers`, first center anchored at the
  start, spacing = shorter footprint axis = 2.0 m, diagonal normalized, capped at 24
  segments). Each ghost is tinted valid/invalid. A plain **click** without dragging still
  places a single wall and exits placement mode.
- Releasing the drag calls `SkirmishWorld.request_build_wall_line(player_id, worker_ids,
  building_id, positions)`:
  - validates the building is a wall (`SiegeRules.blocks_movement`), workers are owned/alive
    land workers, early gates (age lock/prerequisites/cost existence) run once;
  - per segment runs full `can_place_building`: invalid/out-of-bounds/duplicate segments are
    skipped; the batch stops when resources run out (already placed segments stay);
  - charges each placed segment atomically and spawns a construction site per valid segment;
  - workers are assigned round-robin to the new sites; when a worker has more than one site
    the remaining sites are queued in `_wall_chain_queues` and `_continue_wall_chains`
    assigns the next unconstructed owned site as each segment completes;
  - the summary feedback reads `"Wall line placed: N segment(s) (K skipped) — out of resources."`
    (or the standard failure text on error).
- After a line is placed the placer **stays in wall placement mode** (tile highlighted) so
  several runs can be chained; right-click/Esc cancels the tool and clears the chain.
- Wall-to-wall joints: adjacent walls may sit one footprint apart (2.0 m). The placement gap
  shrinks from `PLACEMENT_GAP = 0.4` to `-WALL_JOIN_TOLERANCE` (0.05) only when both the
  existing and candidate building are walls, so 1.8 m overlaps stay rejected and non-wall
  buildings keep the full 0.4 gap.
- Completing a wall pushes any land units standing inside the finished wall footprint
  (`half + UNIT_BODY_RADIUS + 0.05`) out to the nearest edge and snaps them to the ground,
  so builders are never trapped inside the wall they just finished.
- Build hint for walls: `"left-click one wall or drag a line, right-click / Esc cancels"`.

## Architecture / files

| File | Role |
|---|---|
| `scripts/domain/construction/wall_line_planner.gd` | pure planning math: `is_wall`, `get_segment_spacing`, `get_segment_count`, `plan_centers`, `DEFAULT_SPACING=2.0`, `MIN_SPACING=0.5`, `MAX_SEGMENTS`/`MAX_WALL_LINE_SEGMENTS=24` |
| `scripts/application/services/skirmish_world.gd` | `request_build_wall_line`, `_wall_chain_queues`, `_continue_wall_chains`, `_push_units_out_of_completed_wall`, `_collect_builders_of`, wall join tolerance, `handle_building_completed`/`_on_unit_died`/`start_match` hooks |
| `scripts/presentation/skirmish/skirmish_build_placer.gd` | `wall_line_placed` signal, `is_wall_placement`, `begin_wall_drag`, `update_wall_drag`, `preview_wall_chain`, `confirm_wall_chain`, `cancel_wall_drag`, chain ghost root/positions/valid flags getters |
| `scripts/presentation/skirmish/skirmish_input_controller.gd` | wall-mode select press/drag/release routed to drag tracking, live preview and chain confirm; cancel paths clear drags |
| `scripts/presentation/skirmish/skirmish_match.gd` | connects `wall_line_placed` → HUD refresh, wall build hint text |
| `data/buildings/{wooden_wall,stone_wall,reinforced_wall,great_wall}.tres` | footprint 2×2, `blocks_movement=true`, wooden wall 220 HP / 12 wood / 5 s, Feudal-locked, upgrades to stone wall |

Simulation remains server-authoritative: the placer only previews and sends positions; the
world re-validates every segment, spends resources atomically and assigns workers.

## Tests

- `tests/unit/test_wall_line_planner.gd` (6 tests): spacing/count/clamping, anchored first
  center, diagonal normalization, fallbacks, `is_wall`.
- `tests/integration/test_wall_line_building.gd` (8 tests): batch placement + costs + worker
  starts first site; one worker builds the whole chain sequentially (queue cleared, worker not
  blocked/trapped); blocked/out-of-bounds/duplicate segments skipped; resource stop and atomic
  failure; validation rejects non-wall/empty/no workers/enemy workers/militia/locked Outpost
  without spending; batch cap of 24 segments; wall join tolerance vs non-wall gap.
- `tests/integration/test_wall_line_match.gd` (3 tests, real `skirmish_match.tscn`): wall tile →
  hint → press/drag/release places the line, keeps wall mode active, sites one segment apart,
  summary feedback; single click places one wall and exits; right-click/Esc cancels mid-drag.
- Lead verification (headless): `test_wall_line_match` + `test_hero_mode` 9/9 passed.

## Screenshots

`/tmp/opencode/wall_line/` — `01_wall_drag_preview.png`, `02_wall_drag_shorter.png`,
`03_wall_line_building.png`, `04_wall_line_done.png` (1600×900, `DISPLAY=:2`).

## Known limitations

- Chain ghosts are primitives (no rotation preview for diagonal walls beyond ghost placement).
- Queue continuation is keyed per worker; if a worker is reassigned manually the queued sites
  are pruned only when the worker dies or the chain finishes.
- Online dedicated rooms (Agent N Phase 4) still need to route the drag through the room
  command endpoint.
