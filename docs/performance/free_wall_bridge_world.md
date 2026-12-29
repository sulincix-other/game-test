# Free Walls, Bridges and World Rules (BRIDGE-WALL-WORLD)

## Scope
Server/domain authority for free-placed walls/gates/wooden bridges, land/water
bridge placement and walkability, gap-free wall/bridge chains, construction-site
blocking, wall mountain grounding and natural completed bridges. No client UX,
network codec, map generator or test files were modified by this slice.

## Implemented rules
- `BuildGrid.is_free_placement(definition)` is true for `blocks_movement`
  definitions (walls/gates) and `is_bridge`; `snap_for_definition` leaves free
  definitions untouched and ordinary buildings on the 1.1 m tile lattice.
  `is_exempt` is the legacy alias for free placement.
- `WallLinePlanner`:
  - `up to 2.2 m` spacing max (`MAX_CHAIN_SPACING`): walls pass <= 1.1 m,
    bridges pass `get_segment_spacing() = max(footprint.x, footprint.y) = 2.2 m`.
  - `plan_free_segments` returns inclusive start/end `{center, yaw}` segments
    with full Godot `rotation.y` (`normalize_free_yaw` wraps `[-PI, PI)`).
  - `is_wall` stays wall/gate-only; `is_chainable` is true for walls, gates and
    wooden bridges. Legacy tile APIs remain unchanged.
- `SkirmishWorld.can_place_building` preserves free positions and normalized
  full yaw; ordinary buildings snap with yaw 0. `request_build` forwards yaw.
  `request_build_wall_line` accepts chainable walls/gates/bridges with arbitrary
  free positions/yaws (no tile snap/cell adjacency), per-segment cost/validation,
  workers chained via existing queues/result shape.
- Wall/gate-to-wall/gate and bridge-to-bridge overlaps are allowed so
  inclusive-endpoint free-angle chains never leave holes from non-multiple drag
  spacing (e.g. 10 m @ 30 deg -> 1.0 m spacing / 0.1 m overlap); every segment
  still pays full cost/time and passes bounds/terrain/resource/other-building
  checks so there is no free stacking exploit.
- Wooden bridge placement accepts water, land or shoreline-mixed footprints
  (any water body; land samples reject mountain/steep slope). Water/shoreline
  footprints ignore land-only resource nodes and all bridges ignore
  non-blocking fish; blocking land resource nodes still block all-land bridges.
  Anchor Y is `water_level` on water, terrain max on land and
  `max(water_level, ground max)` when mixed.
- Constructed alive bridges are neutral/ownerless, excluded from land
  wall/building blockers, included in naval blockers, and carve an expanded
  (`DECK_WALK_MARGIN = 0.2`) rotated deck OBB passable in land route masks,
  point queries, continuous line checks, reachability and
  `is_position_blocked_for_unit`. Land ground snap, route target Y and unit
  spawn use `DECK_SURFACE_Y = 0.2` above the bridge anchor. Unfinished bridge
  sites block land; completed bridges are walkable; destroyed bridges remove
  deck walkability/naval blocking.
- Narrow wall-opening routing: `skirmish_wall_passage_rules.gd` detects separated
  wall OBB pairs (gap <= 1.8 m) and stitches verified two-leg routes through the
  exact gap centre when the coarse 0.3 m grid misses a 0.34 m corridor (single
  1.1 m wall gap or open gate at arbitrary angle). Every leg and the crossing
  line are checked with the planner's exact clearance; sealed barriers still
  return `no_path`.
- Construction sites block land immediately for ordinary buildings, walls,
  gates and land-bridge sites (fields/docks/shipyards remain non-blocking);
  spawning invalidates routes and pushes out overlapping units; cancel/death
  removes the blocker; worker land/water bridge builds still complete.
- Wall/gate anchoring uses the median footprint terrain height (flat ground
  unchanged) and an adaptive foundation skirt reaching the lowest footprint
  terrain (capped at `MAX_SKIRT_DEPTH = 6.0`), embedding uphill into mountain
  cliffs without downhill gaps; other buildings keep max-sample anchoring and
  standard skirt depth.
- Completed bridges naturalize (`BuildingEntity.mark_natural_feature()`):
  ownerless, `is_selectable() == false`, removed from local selectables/HUD
  selection/health bars, no selection ring/team markers/damage or construction
  visuals; still rendered, attack-targetable/destructible with authoritative
  health/death. Network presenters exclude natural bridges from selection/box/
  inspect picks but include them in attack picks and render their model;
  right-click/ordered attacks still damage/kill them. On bridge death, land
  units standing on the old deck are deterministically relocated to the
  nearest valid land/shore; neutral death grants no player kill/morale/score/
  elimination effects.

## Validation evidence
- `--check-only` passed on every owned script changed/added.
- `tools/run_content_validation.gd`: PASSED (0 errors, 0 warnings).
- `tests/unit/test_code_hygiene.gd`: 4 tests, 0 failed.
- Headless probes under `/tmp/opencode/`:
  - `probe_domain.gd`: free placement/yaw/segment math, legacy tile APIs,
    route-mask bridge carving/adjacent water blocked.
  - `probe_followup.gd`: wall lines 10.00@30, 8.8@8.8, 5.5@45 all segments
    placed skipped=0, gap-free edges, rotated 30deg sealed ring blocked,
    single 1.1 m wall opening route ok/clear, closed/open 1.1 m gate ring tests.
  - `probe_sites.gd`: house/wall/gate/land-bridge sites block land, route
    detours, cancel clears, push-out on spawn, worker completes wall/land
    bridge site, completed ordinary still blocks, completed bridge walkable,
    dock/field sites non-blocking.
  - `probe_chain.gd`: 5-segment bridge chain across 10 m river and 30deg
    bridge chain placed fully, cost/queue/worker completion on completed deck,
    ownerless completion, full-chain route + actual unit walk across.
  - `probe_natural.gd`: site selectable/solid before completion; completed
    bridge non-selectable, selection pruned, indicator hidden, no health-bar
    candidate/damage visual, ordered attack reduces health and damage kills,
    walker relocated off destroyed deck to valid land, naval water/route reopen,
    network view renders without ring/bar, selection pick/box exclude, attack
    pick includes, target descriptor/attack context valid.
  - `probe_world.gd` (updated): existing bridge/wall/placement/route/ship
    checks pass, bridge accepted in chain request.
- X11 screenshots (`DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority`,
  1280x720, llvmpipe) of wall/gate line at a mountain cliff edge:
  - `/tmp/opencode/mountain_wall_before.png`: old max-sample anchor with 1.0 m
    skirt raised the wall onto a tall floating tan/grey plinth with visible
    undercut/shadow gap.
  - `/tmp/opencode/mountain_wall_after.png`: median anchor + adaptive skirt
    embeds the uphill wall into the slope and seals the downhill base to the
    terrain with no floating plinth gap.

## Follow-up fixes (VERIFY-FREE-WALL-BRIDGE + chain/sites/grounding/natural bridge)
- Wall-line planner overlap parity: `request_build_wall_line` tests with real
  `WallLinePlanner.plan_free_segments` outputs (10.00 m @ 30deg, 8.8 m @ 8.8deg,
  5.5 m @ 45deg) place every planned segment with `skipped=0`, gap-free edges
  and preserved free yaw. 30deg closed wall ring blocks route; destroying one
  wall leaves a single 1.1 m opening where route is `ok/no_path=false` and all
  sampled path points are clear of solid walls. Closed ring with 1.1 m gate
  blocks route; opening the gate routes cleanly from distance through the gap.
- Narrow opening route stitching lives in
  `scripts/application/services/world/skirmish_wall_passage_rules.gd`; every
  stitched leg and crossing line uses exact planner clearance, so sealed
  barriers stay `no_path` and water/obstacles remain blocked.
- Bridge chains end-to-end: `WallLinePlanner.is_chainable` includes bridges,
  `is_wall` excludes bridges, `get_segment_spacing(bridge)` returns 2.2 m
  (local +X length), `plan_free_segments` honors spacing up to 2.2 m, and
  bridge-to-bridge overlaps are allowed while bridge-vs-other-building/
  resource/terrain checks remain. `request_build_wall_line` accepts bridges,
  charges cost per segment, preserves result shape, chains workers through
  existing queues and completes neutral ownerless bridges. Probe: 5-segment
  chain across 10 m river and 30deg bridge chain place fully; worker spends 150
  wood, queue has 5 sites, worker advances onto completed deck for the far
  segment, all complete ownerless, full-chain land route is clear and a unit
  walks across to the opposite shore (x=6.70).
- Fresh construction sites (ordinary buildings, walls/gates, land bridge sites)
  now block land via wall/building blocker caches, route masks, point queries,
  `is_position_blocked_by_wall|building|for_unit`, and
  `is_land_destination_blocked`. Spawning invalidates routes and pushes
  overlapping units out; cancel/death clears the blocker; fields/docks stay
  non-blocking. Workers still complete wall, ordinary (probe-canceled), land
  bridge and water bridge sites.
- Wall/gate mountain grounding: median footprint anchor + adaptive skirt depth
  (`BuildingGrounding.MAX_SKIRT_DEPTH = 6.0`) with unchanged flat-ground look
  and unchanged other-building max anchoring. X11 before/after screenshots:
  `/tmp/opencode/mountain_wall_before.png` (max anchor + 1.0 m skirt, floating
  tall plinth with undercut shadow) vs `/tmp/opencode/mountain_wall_after.png`
  (walls embedded into cliff slope, skirt meets terrain without floating gap).
- Completed bridges naturalize but remain destructible: construction site is
  selectable/cancelable/solid; completion calls `mark_natural_feature()` (owner
  0, `is_selectable()==false`, `is_attack_targetable()==true`), clears/hides
  selection and indicator, removes team markers/damage/fire/construction
  visuals and health-bar eligibility, and excludes from local selectables/HUD
  cards/network selection/box/inspect picks while network views still render
  the bridge model and attack pickers include it (local
  `SkirmishPicking.pick_attack_target`/`pick_command_target`, world
  `get_attack_targets`, network
  `NetworkMatchPresenter.pick_attack_target_at_screen` and target descriptor
  `is_natural_bridge`). Ordered attack reduces health and damage kills via the
  normal pipeline; `building_completed`/`entity_removed` still fire; neutral
  death has no player kill/morale/score/elimination effect; routes/naval
  blockers invalidate; units standing on the removed deck relocate
  deterministically to the nearest valid land/shore (probe: walker at (0,0)
  moved to `(0.8, 0.0)`), and naval water/route reopen after pond bridge death.
- Final probes all PASS: `probe_domain.gd`, `probe_followup.gd`,
  `probe_sites.gd`, `probe_chain.gd`, `probe_natural.gd`, `probe_world.gd`.
  Content validator PASSED (0 errors/warnings); hygiene 4/4 PASS; owned-script
  `--check-only` passed for every changed/owned script; `git diff --check`
  clean.

## Water-collapse deaths on destroyed bridges
- When a completed bridge is destroyed, its pre-removal deck OBB (with walk
  margin) and footprint water coverage are sampled deterministically.
- Purely land bridges never kill: all land units on the old deck are relocated
  safely to valid land as before.
- Water bridges and mixed/shoreline bridges: any land unit whose position is on
  the old deck and over water (`TerrainShape.is_water(..., 0.0)`) dies through
  the authoritative unit death flow (lethal `UnitState.apply_damage` with no
  attacker, triggering `_on_unit_died`); deck units over dry land portions
  relocate safely. Naval units are unaffected by this deck check.
- Drowning uses no attacker/combat event, so there is no enemy kill credit,
  combat score or hero XP; existing death cleanup handles carried sheep, order
  queues/command orders, attack targets, repairs, conversion/transport/garrison
  bookkeeping, selection, `entity_removed`, population, hero death hooks and
  elimination refresh. `_on_unit_died` additionally clears move-stall, attack
  route, formation and order-queue entries for the dead unit.
- Probe `probe_water_death.gd` PASS: 3 units (including enemy + ordered/queued
  unit) on a river bridge deck all die and unregister with `entity_removed`, no
  combat hits/kill credit, no double-death, orders cleared, shore unit
  survives; 2 units on a land bridge survive relocated to valid dry land; on a
  mixed shoreline bridge the water-side deck unit dies while the dry-side unit
  survives relocated. All earlier probes (`probe_domain`, `probe_followup`,
  `probe_sites`, `probe_chain`, `probe_natural`, `probe_world`) still PASS.

## Final validation note (water-collapse slice)
- Owned-script `--check-only` passed for every changed/owned script.
- Content validator PASSED (0 errors/warnings); `git diff --check` clean.
- All headless probes PASS (`probe_domain`, `probe_followup`, `probe_sites`,
  `probe_chain`, `probe_natural`, `probe_world`, `probe_water_death`).
- Hygiene: final `test_code_hygiene.gd` run PASSED 4/4 (typing, script size
  budget, discoverability, no debug/unfinished markers).

## Non-attackable completed bridges
- Completed natural bridges are excluded from direct targeting:
  `BuildingEntity.is_attack_targetable()` false, `_is_enemy_attack_target`
  false (without affecting construction sites, which keep normal owner-based
  site attackability), `get_attack_targets()` returns selectables only,
  `request_attack`/`can_attack_target` reject them as `invalid_target`, and
  auto-attack/attack-move/tower/hero scans via `_is_enemy_attack_target` skip
  them. Local `SkirmishPicking` attack/command pickers and network selection +
  attack pickers/intents exclude them; right-click over a completed bridge
  yields a normal ground move intent (local ground move route and network
  `context_right_click` `move`), and units path onto/across the deck.
- Construction site remains selectable/cancelable and enemy-attackable as a
  normal owned site. Left-click/box/health-bar/inspect remain disabled for
  completed bridges.
- Bridge health/damage/death stays authoritative for non-targeted area/splash
  damage: `_apply_damage_to_entity` still lowers health and destroys bridges,
  preserving water-collapse deck drowning and land-bridge safe relocation.
- Probe `probe_no_bridge_attack.gd` PASS: completed bridge not attack target
  for either player, absent from get_attack_targets/selectables/pickers
  (local + network selection/attack/box), attack request rejected, direct
  damage lowers health/destroys, water deck unit dies, land deck unit
  survives, bridge construction site selectable/enemy-attackable, repeated
  move orders cross the bridge without attack task, network ground click over
  bridge produces move intent. `probe_natural.gd` updated and PASS, plus all
  earlier probes PASS.
