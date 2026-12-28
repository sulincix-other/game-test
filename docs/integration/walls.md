# Walls, Gates, Rotated OBB & Multi-Option Upgrades

Server-authoritative wall/gate system in `SkirmishWorld`
(`scripts/application/services/skirmish_world.gd`) backed by pure rules in
`SiegeRules` (`scripts/domain/combat/siege_rules.gd`),
`FootprintCollision` (`scripts/domain/construction/footprint_collision.gd`)
and `WallLinePlanner` (`scripts/domain/construction/wall_line_planner.gd`).

## Data (`data/buildings/*.tres`)

| Building | HP | Cost | Build s | `blocks_movement` | `is_gate` | `siege_only_attack` | Upgrades |
|---|---|---|---|---|---|---|---|
| `building.wooden_wall` | 220 | 6 wood | 4.0 | true | false | false | `wooden_gate` (primary) |
| `building.stone_wall` | 480 | 8 stone | 7.0 | true | false | true | `stone_gate` (primary), `watchtower` (option) |
| `building.reinforced_wall` | 760 | — | — | true | false | true | `reinforced_gate` (primary), `guard_tower` (option) |
| `building.great_wall` | 1200 | — | — | true | false | true | `great_gate` (primary), `grand_bastion` (option) |
| `building.wooden_gate` | 220 | 20 wood | 5.0 | true | true | false | none |
| `building.stone_gate` | 480 | 30 wood + 20 stone | 8.0 | true | true | true | none |
| `building.reinforced_gate` | 760 | — | — | true | true | true | none |
| `building.great_gate` | 1200 | — | — | true | true | true | none |

All walls/gates have a `2.0 × 2.0 m` footprint and are exempt from the
tile-grid snapping (`BuildGrid.is_exempt`); they may be freely rotated
(`_normalize_building_yaw`/wall yaw helpers fold yaw into 0–90° for joined
segments) and placed with exact position.

Gate timings (`gate_open_seconds` / `gate_close_seconds` / `gate_trigger_radius`):
wooden 0.8 s / 0.8 s / 2.6 m; stone 1.0 / 1.0 / 2.8; reinforced 1.2 / 1.2 / 3.0;
great 1.5 / 1.5 / 3.2.

## Rotated OBB & bounds

- `get_building_obb(building)` returns `{center, half, yaw, ...}` using the
  definition footprint and building rotation.
- Placement/bounds checks use the full rotated bounding extents
  (`FootprintCollision`), not axis-aligned half extents or circles:
  `_placement_within_bounds(obb)`, `_definition_obb`, gap/overlap via
  `FootprintCollision.obb_overlap` (SAT), `circle_overlap` for resources.
- Adjacent walls may join: `PLACEMENT_GAP = 0.4` shrinks to
  `-WALL_JOIN_TOLERANCE = -0.05` only when both candidate and existing
  buildings are `blocks_movement` walls/gates. Overlapping walls (1.8 m) stay
  rejected; non-wall buildings keep the full 0.4 m gap.
- Wall segments snap/rotate via `WallLinePlanner.plan_centers` (spacing =
  shorter footprint axis = 2.0 m, diagonal normalized, capped at
  `MAX_WALL_LINE_SEGMENTS = 24`); diagonal lines get a shared line yaw.
- Movement/collision uses the true rotated OBB (`is_position_blocked_by_wall` →
  `FootprintCollision.circle_overlap(obb, point, radius)`), so a rotated wall
  blocks differently from an axis-aligned one and push-out exits along the
  wall's local axes. See `docs/integration/building_collision.md`.

## Siege-only attacks (`needs_siege`)

- Stone/reinforced/great walls and gates have `siege_only_attack = true`
  (`SiegeRules.blocks_movement` / `SiegeRules.requires_siege_attacker`):
  non-siege melee/ranged/hero attacks are rejected with feedback
  (`"Needs siege units."`) without spending cooldowns; mixed selections filter
  to siege units only; non-siege damage to promoted walls/gates is rejected
  both at order time and in the per-tick damage guard.
- Wooden wall and wooden gate accept attacks from any unit.
- `SiegeRules.blocks_movement(definition, health, max_health)` closes a
  wall/gate's passability when breached (health below the breach threshold);
  breached/destroyed pieces are dropped from `_wall_blocker_cache` and routes
  are invalidated, keeping permanent passage.

## Gate state machine

States (`SkirmishWorld.GATE_STATE_*`): `closed → opening → open → closing → closed`.

- Every gate spawns/closes at `GATE_STATE_CLOSED` with progress `0`.
- Only `GATE_STATE_OPEN` is passable, for **all** units including enemies
  (`is_gate_open` → route/blocker cache excludes open gates).
- Closed/opening/closing gates block all land units. Every transition calls
  `_set_gate_state()` which invalidates routes (`_invalidate_routes()`) and
  emits `gate_state_changed(entity_id, previous, new_state)`.
- Friendly (same team) living land units within `gate_trigger_radius` trigger
  `opening` (`gate_open_seconds`); enemies never trigger opening.
- `open` starts `closing` when no friendly is in radius and no living land
  unit overlaps the doorway OBB grown by `UNIT_BODY_RADIUS + 0.05`;
  `closing` reverses back to `opening` from current progress if a friendly
  approaches or a unit overlaps; otherwise closes after `gate_close_seconds`.
- Breached gates keep their permanent passage state and skip the state machine.
- Client gate visuals are driven by `gate_state_changed` / `get_gate_state`,
  `get_gate_progress`; server remains the only authority on passability.

## Wall line construction & chains

- `request_build_wall_line(player_id, worker_ids, building_id, positions)`
  validates a wall batch, runs `can_place_building` per segment (skips
  invalid/out-of-bounds/duplicate), stops when resources run out, charges each
  placed segment atomically, spawns one construction site per valid segment,
  assigns workers round-robin and queues later sites per worker in
  `_wall_chain_queues`.
- `_continue_wall_chains()` assigns the next owned unconstructed segment when a
  worker finishes one; a single worker can build an entire wall line
  sequentially without being trapped (completion pushes units out).
- UI (`skirmish_build_placer.gd`, `skirmish_input_controller.gd`) previews the
  ghost chain on drag, confirms on release, keeps wall mode active for chained
  runs, cancels on right-click/Esc. Details in `docs/integration/ordered_walls.md`.

## Multi-option upgrades

- `BuildingDefinition.get_upgrade_target_ids()` returns `upgrades_to` first
  (legacy primary) followed by unique `upgrade_options`.
- `world.get_upgrade_options(building_entity_id, player_id = 0)` returns one
  dictionary per target: `option_id`, `target_id`, `name`, `display_name`,
  `cost`, `time`, `time_seconds`, `available`, `reason`, `reason_text` —
  view-model only (no mutation).
- `world.can_upgrade_building_to(player_id, building_entity_id, target_id = &"")`
  validates ownership, completed/non-upgrading state, target exists, target
  cost affordable and age/prerequisites; empty `target_id` resolves the
  primary (first) option.
- `request_upgrade_building(player_id, building_entity_id, target_id = &"")`
  spends the target's cost atomically, calls `building.begin_upgrade(target)`
  (no worker needed; `_tick_production`/upgrade tick advances it); on
  completion `_initialize_gate_state` resets a gate target to closed,
  `_invalidate_routes()` + `_push_units_out_of_completed_wall()` apply, and
  `building_upgraded(building, previous_id, new_id)` fires. Upgrade preserves
  the building entity id; a wall upgraded to a gate becomes closed/passable
  by the gate state machine (siege-only stone+ gates as above).
- Failure paths refund the spent cost if `begin_upgrade` fails and emit
  player feedback with the reason.

## Tests

| Suite | Coverage | Result |
|---|---|---|
| `tests/integration/test_wall_rotation.gd` | yaw helpers/folding, world places/spawns rotated walls without grid snapping, rotated OBB collision differs from AABB, batch places rotated lines with auto/explicit yaw | PASS |
| `tests/integration/test_wall_siege_only.gd` | data flags & siege attacker rules, hero ranged `needs_siege` no cooldown spend, mixed selection filtering, non-siege rejection + tick damage guard, wooden tiers accept non-siege, breach/destroy passage | PASS |
| `tests/integration/test_wall_gate.gd` | timed state machine friendly/enemy/overlap/reverse, rotated closed spawn + enemy passes when open, wall→gate upgrade preserves identity and starts closed, breached/destroyed gates permanent passage | PASS |
| `tests/integration/test_wall_line_building.gd` | batch placement/costs/workers, sequential single-worker chain, skipped segments, resource stop, validation matrix, 24 cap, wall join tolerance vs non-wall gap (snapped for `BuildGrid`), placement-gap fixture | 7/7 PASS |
| `tests/integration/test_wall_line_match.gd` | real match scene wall drag preview/confirm/keep mode/cancel | PASS |
| `tests/unit/test_wall_line_planner.gd` | pure planner spacing/count/anchoring/diagonals/`is_wall` | PASS |
| `tests/integration/test_buildings_block_units_world.gd::test_gate_closed_open_destroyed_and_unfinished_site_policies` | closed blocks → friendly opens → passes gateway → recloses | PASS |
| `tests/integration/test_building_collision_world.gd` | OBB extents, join tolerance, rotated circle-vs-rect, wall push-out, placement snapping | PASS |

```bash
SUITES="res://tests/integration/test_wall_rotation.gd,res://tests/integration/test_wall_siege_only.gd,res://tests/integration/test_wall_gate.gd,res://tests/integration/test_wall_line_building.gd,res://tests/integration/test_wall_line_match.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## Known limitations

- Online dedicated-room command routing for wall drag/upgrade UI is still a
  separate net-client task; world APIs are already server-validated.
- Chain queue continuation is pruned when the worker dies or the chain
  finishes; manual worker reassignment leaves queued sites until next tick.
- Gate animation presentation is progress-driven; visual polish is covered by
  building animation docs.
