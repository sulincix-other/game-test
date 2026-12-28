# Tile Walls, Gates, OBB & Multi-Option Upgrades

Server-authoritative wall/gate system in `SkirmishWorld`
(`scripts/application/services/skirmish_world.gd`) backed by pure rules in
`SiegeRules`, `FootprintCollision`, `BuildGrid` and `WallLinePlanner`.
Full tile-wall details/data tables: `docs/integration/tile_walls.md`.

## Data (`data/buildings/*_{wall,gate}.tres`)

All walls/gates are **1×1 tile cells** (`footprint = Vector2(1.1, 1.1)`,
`BuildGrid.TILE_SIZE`) on the 1.1 m lattice (not exempt; tile-center snap).

| Building | HP | Cost | Build s | `is_gate` | `siege_only_attack` | Upgrades |
|---|---|---|---|---|---|---|
| `wooden_wall` | 120 | 2 wood | 1.5 | false | false | `wooden_gate` |
| `stone_wall` | 260 | 3 stone | 2.5 | false | true | `stone_gate`, `watchtower` |
| `reinforced_wall` | 420 | 4 stone | 3.5 | false | true | `reinforced_gate`, `guard_tower` |
| `great_wall` | 660 | 5 stone + 3 gold | 4.0 | false | true | `great_gate`, `grand_bastion` |
| `wooden_gate` | 120 | 5 wood | 2.0 | true | false | none |
| `stone_gate` | 260 | 8 wood + 5 stone | 3.0 | true | true | none |
| `reinforced_gate` | 420 | 9w + 9s + 3g | 4.0 | true | true | none |
| `great_gate` | 660 | 10w + 11s + 4g | 4.5 | true | true | none |

Gate timings (`open`/`close`/`trigger radius`): wooden 0.6/0.6/1.8 m; stone
0.8/0.8/2.0 m; reinforced 1.0/1.0/2.2 m; great 1.2/1.2/2.4 m.

## Tile snap, adjacency & OBB

- `BuildGrid.is_exempt()` returns `false`; `can_place_building` snaps every
  building via `BuildGrid.snap_for_definition`. Wall/gate centers land on tile
  centers `(cell + 0.5) * 1.1` and claim exactly one tile cell.
- Placement/bounds use rotated OBBs (`FootprintCollision`): `_placement_within_bounds`,
  `_definition_obb`, `obb_overlap` (SAT), `circle_overlap` for resources.
- Adjacent tile walls join edge-to-edge at 1.1 m center spacing:
  `PLACEMENT_GAP = 0.4` shrinks to `-WALL_JOIN_TOLERANCE = -0.05` only when
  both buildings are `blocks_movement` walls/gates; half extent 0.55 + 0.55
  = 1.1, separation 1.1 > 1.05 → allowed. Same-cell duplicate is blocked;
  non-wall buildings keep the full 0.4 m gap. 45°-rotated standalone walls keep
  their folded yaw but their rotated OBB blocks neighbouring tile cells.
- Wall lines use `WallLinePlanner` 4-connected tile paths, axis-aligned yaws
  (`_resolve_wall_line_yaws` rounds explicit yaws to 0/90 and folds to 0 for
  the square cell) and cap 64. See `ordered_walls.md`.
- Movement/collision uses true building OBBs (`is_position_blocked_by_wall` →
  `FootprintCollision.circle_overlap(obb, point, radius)`); push-out exits along
  local axes and avoids adjacent tiles (`building_collision.md`).

## Siege-only attacks (`needs_siege`)

- Stone/reinforced/great walls and gates have `siege_only_attack = true`;
  wooden tiers accept any attacker. Non-siege orders/damage are rejected with
  `"Needs siege units."` / `needs_siege`, mixed selections filter to siege
  units, tick guard blocks non-siege damage after promotion.
- `SiegeRules.blocks_movement(definition, health, max_health)` opens passage
  when breached (≤35% HP); breached/destroyed pieces are dropped from the
  blocker cache and routes invalidated.

## Gate state machine

`closed → opening → open → closing → closed` (`GATE_STATE_*`).

- Gates spawn/convert closed (`GATE_STATE_CLOSED`, progress 0); only `open`
  is passable, for all units including enemies.
- Closed/opening/closing blocks all land units; transitions invalidate routes
  and emit `gate_state_changed`.
- Friendly same-team living land units within `gate_trigger_radius` trigger
  opening (`gate_open_seconds`); enemies never trigger.
- Open starts closing when no friendly is in radius and no unit overlaps the
  doorway OBB grown by `UNIT_BODY_RADIUS + 0.05`; closing reverses smoothly if
  approached/re-entered. Open tile corridor is 1.1 m > unit diameter 0.76 m, so
  standard units pass through the single open tile.
- Breached gates keep permanent passage and skip the state machine.

## Wall line construction & chains

`request_build_wall_line` snaps centers to tile cells, checks 4-adjacency and
places only a contiguous prefix, stopping at the first invalid/occupied cell or
when resources run out (reject if first cell invalid; no interior skips). Spawn
uses validated tile-center position/yaw; workers start on first sites and queue
the rest per worker in `_wall_chain_queues` (`_continue_wall_chains`).
UI: `skirmish_build_placer.gd` drag preview/confirm; online
`network_match_input.gd` tile-sampled click line; codec cap 64.

## Multi-option upgrades

- `BuildingDefinition.get_upgrade_target_ids()` returns `upgrades_to` then
  unique `upgrade_options`; `world.get_upgrade_options` returns view-model
  option dictionaries; `can_upgrade_building_to`/`request_upgrade_building`
  validate and spend atomically, preserve entity id/tile-cell position/yaw,
  heal to full, reset gate state closed, fire `building_upgraded`.

## Tests (targeted, tile contract)

| Suite | Coverage |
|---|---|
| `tests/integration/test_tile_wall_seamless_world.gd` (4) | 17-tile exact 17 contiguous walls/no gap, obstacle/duplicate/resource stop no hole, 64 cap + data stats, wall→gate tile upgrade/open/close |
| `tests/integration/test_wall_line_building.gd` (7) | tile batch spend, sequential worker chain, contiguous stop/no hole, resource stop, validation, 64 cap, tile join vs non-wall gap |
| `tests/integration/test_wall_rotation.gd` (5) | yaw helpers, axis tile yaws, tile-center snap/spawn, tile join & rotated OBB collision, explicit yaw line batch |
| `tests/integration/test_wall_gate.gd` (4) | gate state machine, rotated closed spawn/open, wall→gate tile upgrade closed, breach/destroy passage |
| `tests/integration/test_wall_siege_only.gd` (6) | data flags, siege-only rejection/filter, tick guard, wooden exception, hero ranged needs_siege |
| `tests/unit/test_wall_line_planner.gd` (8) + `test_tile_wall_planner.gd` (5) | tile snap/paths/17-tile proof/cap 64/yaws |
| `tests/integration/test_wall_line_match.gd` (3) | real-scene drag preview/confirm/cancel/single click |

```bash
SUITES="res://tests/integration/test_tile_wall_seamless_world.gd,res://tests/integration/test_wall_line_building.gd,res://tests/integration/test_wall_rotation.gd,res://tests/integration/test_wall_line_match.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## Known limitations

- Online wall-line placement is click/tile-path sampled rather than drag
  ghost preview.
- Chain queue continuation prunes on worker death/chain end; manual
  reassignment leaves queued sites until next completion/death tick.
- Diagonal/45° walls are standalone only (cannot join adjacent tile cells).
