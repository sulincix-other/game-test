# Wall System Core Report (WALL-CORE)

Scope: authoritative/data/model core for watchtower-width stone walls, wall/gate snapping, worker wall-chain pathing, wooden palisade gate removal, and two-wall wide gates with adjacent-pair conversion. Placement UX/network/help/HUD remain WALL-UX.

## Data and model numbers

| Definition | Footprint (m) | Model source fit | Notes |
|---|---:|---|---|
| `building.watchtower` / tower tiers | 2.2 x 2.2 | unchanged | width reference |
| `building.wooden_wall` | 1.1 x 1.1 | 2.0 m source x 0.55 (`WOODEN_WALL_FIT`) | narrow palisade; no gate upgrade |
| `building.stone_wall` / `reinforced_wall` | 2.2 x 2.2 | 2.0 m source x 1.10 (`STONE_WALL_FIT`) | height/trim preserved (XZ fit) |
| `building.great_wall` | 2.2 x 2.2 | 2.12 m source x `2.2/2.12` (`GREAT_WALL_FIT` ~1.0377) | height/trim preserved |
| `building.stone_gate` / `reinforced_gate` | 4.4 x 2.2 | two 2.0 m wall chunks side-by-side x 1.10 + central doorway | 2 wall widths long, 2.2 thick |
| `building.great_gate` | 4.4 x 2.2 | two 2.12 m great-wall chunks x `2.2/2.12` + central doorway | 2 wall widths long |
| `building.wooden_gate` | deleted | removed | removed from registry, feudal unlocks, model factory and upgrade options |

`WallLinePlanner`: `get_segment_spacing` = 2.2 for stone/reinforced/great walls and gates, 1.1 for wooden wall (bridges/ditches keep long-axis spacing). `MAX_FREE_SPACING = 2.2`. `plan_free_segments` rounds steps with a small epsilon so exact 2.2 multiples (e.g. 8.8 m -> 5 segments) do not gain a spurious extra segment.

## Public core APIs

- `WallLinePlanner.make_wall_snap_descriptor(position: Vector3, yaw: float, footprint: Vector2) -> Dictionary` — descriptor schema `{position: Vector3, yaw: float, footprint: Vector2}` (local +X = wall line axis). Callers filter out bridges/ditches; optional metadata keys are ignored by geometry helpers.
- `WallLinePlanner.find_wall_snap(definition, position, yaw, existing_wall_descriptors) -> Dictionary` — deterministic pure snap returning `{snapped: bool, position: Vector3, yaw: float}`. Targets per existing wall: flush end-to-end at either end, or perpendicular T/branch flush against either long side. Snap radius = `0.8 * get_segment_spacing` (1.76 m stone/gate, 0.88 m wooden); nearest target wins, ties keep descriptor order; free position/yaw preserved when none in range.
- `WallLinePlanner.find_collinear_wall_neighbor`, `find_wall_gate_pair` — collinear flush neighbor geometry (tolerance 0.15 m, axis dot >= 0.996) and two-wall gate pair checks with outer-end support validation.
- `SkirmishWorld.get_wall_snap_descriptors(exclude_building_id = 0)`, `SkirmishWorld.find_wall_snap(...)`; `SkirmishPlacementService.collect_wall_snap_descriptors` / `find_wall_snap_for_definition` — shared descriptors for authoritative placement and client/network mirrors.
- `SkirmishPlacementService.can_place_building(..., wall_snap_descriptors: Array = [])` applies snapping for walls/gates before bounds/terrain/overlap/cost validation and returns snapped `position`/`yaw`; `request_build` spawns at those authoritative values. `request_build_wall_line` snapshots existing walls before the batch so endpoints/segments snap to old walls without cascading against sibling segments.
- `SkirmishWorld.get_wall_gate_upgrade_preview(player_id, building_entity_id, check_affordability)` / `can_upgrade_wall_to_gate(...)` — returns `{ok, reason, building_id, target_id, neighbor_id, center, yaw, cost, time_seconds}` (preview) or the compact verdict; HUD can disable/hide the gate option when invalid.
- Reason codes added to error messages: `wall_endpoint`, `wall_neighbor_missing`, `wall_pair_not_collinear`, `wall_pair_not_owned`, `wall_pair_not_same_tier`, `wall_pair_incomplete`, `wall_pair_busy`.

## Two-wall gate conversion rules

- Gate target footprint 4.4 x 2.2 centered at the midpoint of the selected wall and its paired neighbor, same yaw/line axis.
- Pair requires: both walls alive, completed, owned by requester, same definition/tier, collinear/flush along +X (ahead/right preferred) else -X, neither upgrading/reserved, and a remaining wall segment flush on BOTH outer ends. Minimum continuous straight line is therefore 4 walls (A B C D -> gate can only occupy interior B+C); A/D endpoints and 1/2/3-wall lines reject as `wall_endpoint`/`wall_neighbor_missing`. Corner/T/angled adjacency rejects as `wall_pair_not_collinear`. Merged gate footprint must pass bounds/terrain/ordinary-building clearance.
- Cost/time follow the gate target definition and are charged once on the selected wall. Pending pair state lives in `SkirmishWorld._wall_gate_pairs[selected_id] = {neighbor_id, center, yaw}`; paired neighbor is reserved during upgrade.
- On completion the selected entity keeps its entity id/selection, swaps to the wide gate definition, moves/rotates to the pair midpoint (anchor/foundation recalculated), and the neighbor is cleanly absorbed: blockers invalidated, gate/breach/attackers/builders/repair/production/rally/queues cleared, entity unregistered, `entity_removed` emitted, queue-freed — no death score/morale/refund/victory/population side effects. If a participant dies/despawns mid-upgrade, the pending upgrade is canceled and the paid cost refunded.
- Gate state re-initializes closed; routes/naval/land blockers rebuild from the moved wider footprint; network interest snapshot derives from live entities so the gate appears once at the new center and the absorbed neighbor disappears.

## Worker chain pathing

`SkirmishWorkerService` wall/gate build tasks no longer route to the blocked footprint center. They:
1. start building immediately when already within `BUILD_REACH_MARGIN` (chained adjacent segments), dropping stale detours;
2. otherwise approach the nearest accessible stand-off point on the target footprint grown by unit radius + 0.08 m from the worker's side (perimeter fallback if blocked);
3. take a direct local step when the 0.25 m-sampled line is clear, using `plan_land_route` to the stand-off point only when truly obstructed; movement collision/sidestep remains authoritative.
Ordinary buildings, repair, gathering, water bridges and ditches retain the existing behavior.

Probe result (`/tmp/opencode/wall_core/probe_world.gd`): one worker building a 5-segment stone wall line completed all 5 segments in 423 ticks = 14.1 s (5 x 2.5 s build time = 12.5 s) with 7.97 m total travel across an 8.8 m line (bound < 12 m), no detour around completed segments.

## Validation evidence

- `--headless --editor --quit` parse/import: clean (0 script errors).
- `--check-only --script` on wall_line_planner, wall_gate_upgrade_service, world3_build_production_service, skirmish_worker_service, skirmish_placement_service: exit 0, 0 errors.
- Content validator: `RESULT: PASSED (0 error(s), 0 warning(s))` (218 resources; 47 buildings).
- Targeted suite `tests/unit/test_free_wall_bridge_rules.gd`: 11 tests, 0 failed (includes new width/spacing, snap, gate-pair geometry tests; old wooden_gate fixtures replaced with stone_gate).
- Probe `probe_world.gd`: 0 failures — widths/registry/wooden wall no upgrade, can_place snap flush/aligned yaw, 5-segment worker chain completion/travel, A/D endpoint rejection, B pairs with C, C falls back to B, wrong owner rejection, single cost charge (8 wood), neighbor reserved mid-upgrade, gate moved to B+C midpoint, neighbor absorbed with `entity_removed`, A/D remain and flush at gate ends, gate initialized closed/blocking, snapshot has gate and omits absorbed neighbor.
- Probe `probe_gate_extra.gd`: 0 failures — 3-wall middle rejected `wall_endpoint`, 1-wall rejected `wall_neighbor_missing`, perpendicular corner/T rejected `wall_pair_not_collinear`, wrong tier rejected `wall_pair_not_same_tier`, incomplete neighbor rejected `wall_pair_incomplete`, closed gate forces land detour (3 waypoints), open gate route clear (0 waypoints) after friendly trigger, siege bonus vs gate, snapshot gate `def_id=building.stone_gate` at new center.
- Probe `probe_request.gd`: 0 failures — `request_build` spawns at snapped flush position/yaw; 3-segment wall line snaps its first segment flush to an existing line end while the tail keeps planned spacing.
- `git diff --check`: clean.
- Code hygiene targeted: typed public functions / markers / discoverability pass. Script size budget fails only on WALL-UX-owned files (`network_hud_world_rules.gd` 1172, `network_match_input.gd` 1007, `skirmish_build_placer.gd` 1070); WALL-CORE touched files are within budget (`world3_build_production_service.gd` 806, new `wall_gate_upgrade_service.gd` 246, `wall_line_planner.gd` 610, `skirmish_worker_service.gd` 941, `skirmish_placement_service.gd` 731; `skirmish_world_navigation.gd` unchanged 983).

## Not run / risks

- Full `tests/run_tests.gd` suite and export were not run (per instruction; WALL-UX changes still in flight).
- Visual X11 screenshot/gallery check was not run by WALL-CORE (headless model compile/parse validated; gate model composition uses two wall chunks + doorway overlay, width 4.4 m). WALL-UX can capture one screenshot for visual sign-off.
- Concurrent WALL-UX network/placer size failures above should be resolved by WALL-UX; nothing in WALL-CORE exceeds the budget.
- Local snap/network mirror expects WALL-UX to pass the same descriptor schema to `WallLinePlanner.find_wall_snap`; authoritative server snap remains final.
