# Ditch Core (DITCH-CORE) — Authoritative Digging, Water Fill, Ship Channel and Bridge Cover

## Scope and ownership
Implemented the authoritative ditch simulation/presentation core plus the
minimal follow-up fixes requested after DITCH-UX-NET landed:

New files:
- `data/buildings/ditch.tres` — neutral buildable `building.ditch` definition.
- `scripts/entities/skirmish/ditch_rules.gd` — `DitchRules` pure geometry,
  OBB connectivity, static navigable-water contact, connected-component fill
  computation and channel OBB layout.
- `scripts/application/services/world/skirmish_ditch_navigation.gd` —
  `SkirmishDitchNavigation` extracted ditch blocker / filled-channel cache and
  shared flat-OBB query helpers (keeps navigation under the 1000-line budget).
- `scripts/presentation/content/ditch_model.gd` — `DitchModel` procedural
  dry trench / raised banks / toggleable animated water visual.

Modified files:
- `scripts/domain/content/building_definition.gd` — `is_ditch` export +
  validation (ditch requires `blocks_movement = true`, cannot be bridge/gate).
- `scripts/application/services/skirmish_content_registry.gd` — registers
  `building.ditch`.
- `data/ages/outpost.tres` — unlocks `building.ditch` in Outpost Age.
- `scripts/domain/construction/build_grid.gd` — `is_ditch` also free-places.
- `scripts/domain/construction/wall_line_planner.gd` — ditch is chainable
  (`is_chainable`, not `is_wall`), spacing 2.2 m; legacy spacing contract
  restored (spacing <= 2.2 honored, > 2.2 / invalid falls back to 1.1, tiny
  clamps to 0.5; wall callers keep <= 1.1 m).
- `scripts/application/services/world/skirmish_placement_service.gd` — ditch
  terrain/resource/overlap rules, bridge-over-ditch and ditch-under-bridge
  overlaps allowed.
- `scripts/domain/world/route_block_mask.gd` — naval filled-ditch channel
  carving (before OBB blockers so bridges still block ships), land bridge-deck
  shoulder carving by body radius, naval dynamic-blocker check for channel
  points, land bridge-deck point override by body radius.
- `scripts/application/services/world/skirmish_world_navigation.gd` — ditch
  cache delegates to `SkirmishDitchNavigation`; ditch land/naval rules, bridge
  deck precedence, ship water Y; file is 983 lines.
- `scripts/application/services/skirmish_world.gd` — ditch anchor, neutral
  natural conversion, dynamic water-fill recompute, `is_water_position` /
  `is_naval_water_position` include filled ditch channels, ship/spawn/route Y,
  bridge anchor clearance over filled ditches, ditch blocker query.
- `scripts/application/services/world/world3_build_production_service.gd` —
  ditches always block land, solid-blocker list includes ditch blockers, and
  bridge-deck shoulder units are not pushed out of ditches.
- `scripts/application/services/world/world3_entity_hooks_service.gd` —
  completion turns ditches into ownerless natural features + recomputes fill;
  destruction unregisters then recomputes fill (component splitting).
- `scripts/application/services/skirmish_worker_service.gd` — no logic change
  required beyond existing bridge/hover reach (existing WIP retained); workers
  dig ditch sites with normal build reach, water-bridge reach still applies.
- `scripts/entities/skirmish/building_entity.gd` — additive ditch handling:
  `is_ditch()`, `is_ditch_water_filled()`, `set_ditch_water_filled()` toggling
  `DitchModel` water mesh, direct `DitchModel.build()` primary model, no stone
  foundation plinth for ditches.
- `scripts/presentation/content/placeholder_model_factory.gd` — minimal
  follow-up fix: `building.ditch` added to `BESPOKE_KEYS`; build hook returns
  `DitchModel.build()` (water material not remapped). Content validator now
  sees the key.
- `docs/performance/ditch_core_report.md` — this report.

No commit/push. Unrelated WIP files left untouched.

## Design and contract
### Definition (`data/buildings/ditch.tres`)
- `building_id = &"building.ditch"`, `model_key = &"building.ditch"`.
- `footprint = Vector2(2.2, 2.2)`, `blocks_movement = true`, `is_ditch = true`,
  `is_bridge = false`, `requires_water = false`.
- Costs: wood 4, stone 6, gold 0, food 0; `build_time_seconds = 5.0`;
  `max_health = 180`; vision 5.0.
- Prerequisite `building.town_center`; unlocked in `data/ages/outpost.tres`.
- Tags: `building`, `ditch`, `earthwork`; unique role summary.

### Placement and digging chain
- `BuildGrid.is_free_placement` true for `is_ditch` (Object or Dictionary).
- `WallLinePlanner.is_chainable(ditch) == true`, `is_wall(ditch) == false`,
  `get_segment_spacing(ditch) == 2.2` (max footprint axis).
- `SkirmishWorld.request_build_wall_line` already accepts every chainable
  definition; ditch segments use exact requested free positions/full yaws
  (no tile snap/adjacency), per-segment validation/payment/skip, existing
  worker chain queue/continuation/cancel/refund.
- Ditch terrain validation:
  - center deeper than `DitchRules.SHORE_DEPTH_LIMIT = 0.35 m` into any static
    water (lake/pond/ocean/river) is rejected (`invalid_terrain@`); center on
    land or slightly overlapping the static-water edge (shoreline start) is
    allowed;
  - center and non-water footprint samples reject mountain core
    (`MOUNTAIN_BUILDING_CLEARANCE`) and land samples reject slopes >
    `MAX_BUILDING_SLOPE_DEGREES` (22°); water samples skip slope checks;
  - alive blocking land resource nodes still block; non-blocking water nodes
    (fish shoals) are ignored;
  - ditch-to-ditch overlaps allowed (chain); bridge-to-ditch and ditch-to-
    bridge overlaps allowed; walls/ordinary buildings still block;
  - bounds validated by placement OBB.
- Workers dig sites with the normal build pipeline; sites block land
  immediately. On completion owner becomes 0, selection cleared,
  `mark_natural_feature()` (non-selectable, no team visuals/health bar/damage
  fire) while health/damage/death pipeline remains authoritative.

### Water-fill propagation
- `DitchRules.compute_filled_flags(entries, map_definition)` recomputes from
  scratch over all alive ditches:
  - unfinished sites are always dry;
  - completed ditch footprints are connected when their OBBs overlap/touch
    within `CONNECT_TOLERANCE = 0.2 m` (positive SAT clearance tolerance);
  - a connected component fills iff at least one member's footprint sampled
    5x5 grid point is within `WATER_TOUCH_TOLERANCE = 0.05 m` of static
    navigable still water (`TerrainShape.water_distance <= tol`, which covers
    lake/pond/ocean and ignores rivers).
- Recompute runs on ditch spawn (constructed preset), ditch completion, ditch
  death (after unregister so split components re-evaluate), and configure/start
  reset via fresh state. Changed fill toggles `BuildingEntity` visual state and
  calls `_invalidate_routes()`.
- Dry and filled ditches both block land. Filled ditches alone expose a
  ship-navigable channel.

### Ship navigation / Y model
- Channel OBB (`DitchRules.channel_obb`): local +X length = footprint.x +
  2 * `CHANNEL_EXTEND (1.0 m)` (extension guarantees shoreline overlap with
  the global 0.85 m ship water margin and 0.3 m route-cell connectivity);
  local Z width = 2 * `CHANNEL_HALF_WIDTH (0.8 m)` = 1.6 m (0.3 m banks each
  side of the 2.2 m footprint). The same channel is used by point checks,
  route masks and the ship Y lookup.
- Naval `is_position_blocked_for_unit`: checks `_naval_blocker_obbs`
  (walls/ordinary buildings/bridge sites + completed bridge footprints first),
  then filled ditch channel returns passable, else static naval water check.
  Dry ditch OBBs are never in naval blockers as water; land blockers remain
  separate.
- Naval `RouteBlockMask`: filled channel OBBs are carved passable on the 0.3 m
  grid before dynamic OBB blockers are rasterised, so bridge footprints still
  block ships across the channel; continuous point callback treats points in
  the channel as passable unless a dynamic OBB/obstacle overlaps. Land masks
  receive all land OBBs (walls/buildings/ditches) and carve completed bridge
  deck OBBs (grown by body radius) passable afterwards.
- `SkirmishWorld.is_water_position` and `is_naval_water_position` return true
  for points in completed filled ditch channels (inset beyond
  `SHIP_WATER_MARGIN` only when caller margin exceeds it); destination/rally/
  ship order checks can target filled ditches, dry ditches resolve away.
- Ship Y: `get_naval_water_y_at(x, z)` returns the mean
  `DitchRules.water_surface_y(anchor_y)` of every filled channel OBB containing
  the point (`anchor + WATER_SURFACE_OFFSET = 0.16 m`), else world
  `water_level`. Used by `_snap_unit_to_ground_at`, unit spawn and naval move
  target Y. Ditch anchor is the median of non-water footprint terrain samples
  (shoreline segments ignore water-bed samples), so shore-adjacent ditch water
  tracks bank-side ground and sits close to world water level at the shore;
  inland connected ditches form a gently raised water channel whose ship Y
  follows the ditch water surface (documented deviation from world
  water_level).

### Wooden bridge cover
- Placement allows bridge over ditch (existing or future) and ditch under a
  completed bridge; bridge remains free-positioned/rotated and paid normally.
  Bridge terrain/anchor logic is unchanged plus
  `_bridge_anchor_clear_of_filled_ditches`: bridge anchor is raised when needed
  so its deck (anchor + `WoodenBridgeModel.DECK_SURFACE_Y`) clears every
  overlapped filled ditch surface (+0.03 m).
- Bridge sites block land and ships until completed (existing site rules).
  Completed bridges are neutral natural features; their deck OBBs (physical
  half extents + `DECK_WALK_MARGIN = 0.2 m`) carve land route cells over ditch
  blockers and override ditch blockers in point queries. The carve/override
  uses the unit body radius (`0.38 m`) so a unit standing within body radius
  of the deck shoulder is supported by the deck instead of colliding with the
  ditch OBB expanded by body radius; the periodic unit push-out safety net
  skips ditch blockers for bodies overlapping the deck. Hard blockers (walls/
  ordinary buildings) still take priority over deck carve as before. Naval
  blockers still include completed bridge footprints, blocking ships over
  both dry and filled ditches.

### Visual (`DitchModel`)
- Local +X = chain direction (2.2 m), local Z = 2.2 m. Dark earth bed
  (`bark`) top at +0.13 m above anchor with 0.9 m deep skirt, darker centre
  stripe top +0.145 m, raised banks (`sand_dark` + `sand` cap) top +0.38 m
  with deep skirts, bank slopes, end mounds, clods. Geometry starts above the
  existing terrain `BuildingGroundPatches` lift (0.085 m) and extends below
  anchor to hide slope gaps. No stone foundation plinth.
- Water node `DitchWater` is an ArrayMesh quad (`+Y` normal, vertex colour
  `Color(0.40, 0.74, 0.76, 0.66)`) using the shared
  `WaterMaterial.water_material()` animated shader, placed at anchor + 0.16 m,
  hidden while dry and toggled by `DitchModel.apply_water_state` /
  `BuildingEntity.set_ditch_water_filled`. Using vertex colours was required
  because `WaterMaterial` reads `COLOR` (a plain `PlaneMesh` has no vertex
  colours and rendered invisible).
- `PlaceholderModelFactory.build_model(&"building.ditch")` now returns a fresh
  `DitchModel.build()` (validator + HUD/ghost fallbacks); `BuildingEntity`
  still builds `DitchModel` directly for live entities.

### DITCH-UX contract compliance
- `BuildingDefinition.is_ditch` flag present.
- `WallLinePlanner.is_chainable` true for ditch; `get_segment_spacing` = 2.2.
- `SkirmishWorld.request_build_wall_line` accepts `building.ditch` with free
  positions/yaws.
- `DitchModel.build()` static available for ghost icons; `DitchModel.build()`
  returns dry trench by default and `DitchModel.build(true)` optional filled.
- `PlaceholderModelFactory` now knows `building.ditch`.

## Validation (exact results)
- Owned-script syntax (`--headless --path . --check-only --script res://...`)
  on every new/modified owned script: PASS (0 parse/compile errors), including
  `ditch_rules.gd`, `ditch_model.gd`, `skirmish_ditch_navigation.gd`,
  `skirmish_world_navigation.gd`, `route_block_mask.gd`, `skirmish_world.gd`,
  `building_entity.gd`, `placeholder_model_factory.gd`.
- Class cache refresh: `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --editor --quit` PASS.
- `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd`:
  PASSED (0 errors, 0 warnings), 219 `.tres` files, 48 buildings; the earlier
  `building.ditch` unknown-model-key error is fixed.
- `SUITES="res://tests/unit/test_free_wall_bridge_rules.gd,res://tests/unit/test_code_hygiene.gd" ... --script res://tests/run_suites.gd`:
  12 tests, 0 failed (`test_free_wall_bridge_rules`: 8/8 including
  `test_plan_free_segments_spacing_endpoints_and_yaw_alignment`; hygiene:
  4/4; navigation file 983 lines <= 1000).
- `SUITES="res://tests/unit/test_route_planner.gd" ...`: 6 tests, 0 failed.
- Headless core probes (files under `/tmp/opencode/ditch_core/`):
  - `probe_1.gd` PASS — definition flags, free placement, planner
    chainable/spacing, shoreline placement allowed, deep water rejected,
    filled shore chain placement/cost, neutral natural completion, fill
    propagation, land blocked, ship route and actual ship sail into filled
    ditch + ship Y on ditch water surface.
  - `probe_2.gd` PASS — real worker digs 3-segment shore chain (289 ticks),
    first completed segment fills while next site stays dry, all segments
    filled/neutral, queue cleared, ship route ok; single site blocks land,
    cancel refunds stone and removes blocker; inland chain stays dry, blocks
    land/ships, no naval route; completing shoreline connector fills entire
    connected inland chain; destroying connector dries inland component.
  - `probe_3.gd` PASS — dry chain unbridged blocks land and routes detour
    clear; bridge over dry ditch placement ok, site blocks land, real worker
    completes bridge (172 ticks), neutral natural, deck overrides ditch
    blocker, land unit walks onto deck and crosses; bridge over filled ditch
    placement ok, ship route passes before placement, site blocks ships,
    bridge completed neutral, deck Y clears ditch water surface, bridge
    footprint blocks ships at center, ship route to far side `no_path=true`,
    ship cannot cross, land unit crosses on wet deck; bridge over ordinary
    wall still blocked; plain wall/bridge placement unchanged; ditch under
    existing completed bridge allowed/completes and deck stays walkable.
  - Legacy world probes rerun PASS: `/tmp/opencode/probe_chain.gd`,
    `/tmp/opencode/probe_domain.gd`, `/tmp/opencode/probe_sites.gd`.
- X11 real skirmish scene probe:
  `DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority timeout 300 /home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game --resolution 1280x720 --script /tmp/opencode/ditch_core/probe_x11.gd`
  -> **X11 DITCH PROBE RESULT: PASS** (llvmpipe, X11, window 1280x720; log at
  `/tmp/opencode/ditch_core/probe_x11.log`). Checks: real `skirmish_match.tscn`
  boot; dry inland chain placed 3/3 and real worker digs it dry/neutral;
  water-edge chain placed 4/4, worker completes filled; filled ditch blocks
  land; ship sails from lake into filled channel with Y on ditch water;
  bridge over filled ditch requested and worker completes; deck walkable over
  filled ditch; second ship from lake is blocked on lake side of bridge while
  inside shoreline channel; land unit walks onto bridge deck and crosses;
  bridge over dry ditch requested/completed by worker; land unit crosses dry
  bridge.
  Screenshots inspected:
  - `/tmp/opencode/ditch_core/ditch_dry.png` (+ crop `crop_dry.png`) — 3-segment
    dry chain shows dark brown trenched soil strip between raised pale banks
    and clods; reads as a dry dug ditch.
  - `/tmp/opencode/ditch_core/ditch_filled_ship.png` (+ crop
    `crop_filled_ship.png`) — shoreline chain displays teal-blue animated water
    strip; ship hull sits on the water surface near the lake mouth (narrow
    water strip relative to hull; slight bank overhang visible).
  - `/tmp/opencode/ditch_core/ditch_bridge_filled.png` (+ crop
    `crop_bridge_filled.png`) — wooden bridge spans filled ditch; land unit on
    deck, blocked ship waiting at lake side.
  - `/tmp/opencode/ditch_core/ditch_bridge_dry.png` (+ crop
    `crop_bridge_dry.png`) — wooden bridge spans dry trench, unit on deck
    crossing over dark soil trench.
  Visual score (honest): readable and functional; dry trench/water/bridge
  states are clearly distinguishable. Main visual blemish is the pre-existing
  `BuildingGroundPatches` sandy halo under every building (including ditches,
  controlled outside this slice) and narrow 1.6 m water strip causing minor
  ship-bank overhang.

## Risks / limitations
- Ditch is a footprint-model earthwork, not terrain deformation; banks sit on
  the terrain surface with deep skirts, so steep slopes can show bank
  intersections/clipping at footprint edges.
- Filled water channel is 1.6 m wide inside a 2.2 m footprint; channel OBBs
  extend 1.0 m beyond each segment's local +X ends to guarantee shoreline
  static-water overlap and 0.3 m route-cell continuity. Consequence: at an
  inland dead-end a ship can nose up to ~1 m past the visible last segment
  (still within ditch water Y). Chains must be within `CONNECT_TOLERANCE`
  footprint contact (2.4 m center spacing end-to-end along the 2.2 m
  footprint) to propagate water.
- Ditch placement center may overlap static water by at most 0.35 m; a chain
  whose first segment center is further inside deep water is rejected even if
  its footprint touches the shore.
- Inland filled ditches form a raised canal: ship Y follows ditch
  anchor + 0.16 m rather than world `water_level`; at overlapping channel OBBs
  Y is the mean of containing ditch surfaces. At the shoreline probe the
  transition step was small (~6–12 cm) but non-zero.
- Filled ditch water counts as water in `is_water_position`; water-bridge
  worker reach therefore treats bridge sites over filled ditches like water
  bridges (8 m shore reach). Dry ditch bridges use ordinary approach reach.
- `PlaceholderModelFactory.is_known_key(&"building.ditch")` is now true
  (required by validator). DITCH-UX HUD/ghost code checks
  `is_ditch_model_key` before the factory and is unaffected; the older
  DITCH-UX `probe_local.gd` assertion expecting the key to be unknown is now
  stale by design.
- Ditch site construction uses normal worker pathing around blocking sites;
  long chains are completed sequentially and workers walk around completed
  neighbors (verified 3–4 segment chains; no full-suite/export run performed).
