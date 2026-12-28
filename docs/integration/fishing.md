# Fishing and Naval Gathering (Seas, Lakes, Ponds and Oasis)

User request: "denizlerde ve göllerde balıkçı teknesi ile tutulabilen balıklar olsun."
Fish shoals exist in every still-water body (mainland lake, ocean/sea and
island coasts, ponds/oasis pools). Only fishing boats may catch them; the
Dock is their food drop-off. All state is server-authoritative; clients send
gather/train/move intents and render replicated results.

## Content and layout

- **Fish node**: `ResourceNodeEntity` with `resource_kind = &"fish"`,
  `amount = 400` (`MapBiomeProfile.FISH_AMOUNT`), `selection_radius = 1.3`,
  `is_naval_kind() == true`, model `resource.fish`. Spawned at the water
  surface (`get_water_level()`).
- **Fishing boat**: `data/units/fishing_boat.tres` — `unit.fishing_boat`,
  Dock-trained, cost 50 wood, 11 s, population 1, `role = worker`,
  `movement_domain = naval`, tags `worker` + `naval`, carry 10 food.
- **Dock**: `data/buildings/dock.tres` — `requires_water = true`, 3.3 x 2.2
  footprint, food drop-off, trains `unit.fishing_boat` and the ship roster.
- **Layout (`scripts/domain/maps/map_resource_layout.gd::_place_fish`)**:
  places fish shoals across all archetypes using
  `TerrainShape.is_naval_water(..., 0.75)` (lake, ocean, ponds; rivers are
  excluded), spacing 2.3 m, ring/capacity budget from
  `MapBiomeProfile.fish_budget`. Verified on generated `mainland`,
  `sea`, `island`, `ponds` and `oasis` maps.
- **Presentation**: `fish_shoal_model.gd::FishShoalModel.build` (loudly
  simplified 2026-12-28 to **five animated fish only** — no water/base disc,
  ripples, splashes, lilies, reeds, pebbles or claim marker), driven by
  `FishShoalAnimator`/`FishShoalTracker` through `SkirmishAnimationController`;
  selection radii, HUD minimap/selection icons, cursor rules
  (`FOOD_NODE_KINDS` includes fish), order labels and `SkirmishCarryIndicators`
  ("X food" on the boat).

## World rules (`scripts/application/services/skirmish_world.gd`)

### Dock placement (`_validate_building_terrain`, `requires_water`)

- Rejects maps with no still water (`no_water`), centres inside water or
  farther than `DOCK_MAX_SHORE_DISTANCE = 3.2` m from still water, and any
  footprint sample overlapping water (`TerrainShape.water_distance < 0.1`) or
  a river (`TerrainShape.is_river(..., 0.1)`). Both checks are water-type
  agnostic: lake, pond and ocean shores all pass; dry inland and open water
  sites fail with `needs_shore`.
- Non-blocking buildings use yaw 0 and are snapped to the BuildGrid before
  validation (`can_place_building` / `request_build`).

### Ship spawn (`_find_naval_spawn_near_building`)

- Works for any still water body (`_map_has_navigable_water`: lake radius,
  ponds or ocean). Candidate rings `NAVAL_SPAWN_RING_RADII`
  (`2.2 .. 10.0` m, 16 angular steps) expand outward from the direction of
  the Dock's nearest shoreline (`TerrainShape.nearest_water_point`), followed
  by a deterministic 1 m / 24-step fallback ring search up to 24 m.
- A candidate must be inside navigable water with `NAVAL_SPAWN_WATER_MARGIN =
  0.9`, be free of units (`NAVAL_SPAWN_FREE_DISTANCE = 1.2`) and buildings
  (0.8 m circle), and have a straight clear navigable-water segment back to
  the Dock's shoreline (`_naval_water_path_clear`) so a boat never spawns in a
  disconnected pond. Resource nodes (fish) never block spawns or movement.
- `request_train` reports `no_spawn_space` ("No space on water near the
  Dock.") when no water point is available; production fails cleanly and
  refunds the queue cost.

### Naval navigation and reachability

- `plan_naval_route(from, to) -> Array[Vector3]` uses the shared A* route
  planner (`RoutePlanner`, cell `ROUTE_CELL_SIZE = 0.3`, domain `naval`,
  blockers = anything not `is_naval_water_position(..., SHIP_WATER_MARGIN)`),
  cached in the per-blocker-version route cache with a `naval` key prefix.
  Boats route around islands and pond banks instead of sailing straight into
  land.
- `can_naval_reach(from, to)` reports whether a connected navigable-water path
  exists. `request_gather` rejects fish shoals in another disconnected water
  body with feedback "No water route to that fish shoal." and leaves the boat
  idle.
- `SkirmishWorkerService._plan_route` plans naval legs with `plan_naval_route`
  (land workers keep `plan_land_route`), and `_find_nearest_dropoff` /
  `_is_valid_dropoff` only consider food drop-offs reachable from navigable
  water (centre within `NAVAL_DROPOFF_REACH = 5.2` m of still water and
  `can_naval_reach` true), so an inland Town Center never outranks a
  shoreline Dock.

### Gathering, delivery and depletion

- `request_gather`: land workers are rejected for fish ("Only fishing boats
  can gather fish."); fishing boats are rejected for land nodes ("Fishing
  boats can only gather fish."). Both leave the previous task unchanged.
- Boats approach fish on water, gather at the unit's `gather_rate` (0.8/s,
  carry 10), deliver food to the Dock, and deplete the shoal. When the last
  fish is taken, `handle_resource_node_depleted` banks the final catch,
  removes the node, emits `entity_removed` and returns the boat to idle.
- Multiple boats can share one shoal without blocking each other; fish nodes
  are non-blocking for every domain (`NaturalObstacleRules`).
- Movement stays within `SHIP_WATER_MARGIN = 0.85` inside navigable water and
  at `get_water_level()` on Y every tick.

## AI (`scripts/ai/skirmish_ai_controller.gd`)

- `_find_dock_placement` samples shoreline offsets `[1.3, 1.8, 2.3, 2.8]` m
  around every still water body (lake edge, each pond edge, each island coast
  inward) and picks the nearest candidate to the AI Town Center that passes
  `can_place_building`, so the AI can found a Dock on lake, pond, oasis and
  ocean maps.
- `_assign_idle_boats` only assigns fish shoals reachable via
  `can_naval_reach` from the boat's current position.
- AI Dock timing note: the controller defers its Feudal Dock until the next
  age's required Barracks/Blacksmith/Workshop exist; the naval integration
  test jumps the AI to the final age to exercise Dock placement + ship
  training without the full land opening.

## Tests

- `tests/integration/test_fishing_world.gd` (6 tests): generated-map fish
  layout in lake/ocean/ponds/oasis water; public Dock placement on all water
  types (water and far-inland rejections); full fishing loop (Dock build,
  fishing boat train + water spawn, gather, cargo, Dock delivery, depletion
  removal, second boat sharing a shoal, land-worker and wrong-node rejection,
  fish non-blocking) on mainland lake, sea, island, ponds and oasis maps;
  naval routing around an island and disconnected-pond order rejection.
- `tests/integration/test_skirmish_naval.gd` (6 tests): Dock validation,
  ship training/movement/combat, lake fishing boat loop, AI Dock + ship
  training on water.
- `tests/integration/test_natural_obstacles_world.gd`,
  `tests/integration/test_unit_reachability_world.gd`: shared blocker/routing
  coverage (fish never block; ship routes on water).

## Known limitations

- Fish shoals are static (no fish school movement); only animals (deer, boar,
  sheep) have movement behavior.
- Map biome profiles cap fish shoals per water body; a single lone pond can
  yield fewer than the 6-shoal total budget.
- Rivers are deliberately not navigable; Docks and ships only use still
  water.

## Rev 71 — realistic underwater school (10/10 screenshot target)

- `FishMeshBuilder` builds each fish as a laterally compressed lofted body (12
  stations) with countershaded back/flank/belly bands, curved gill plates,
  lateral line, dark mouth, glossy inset eyes, low swept dorsal fin, anal fin,
  paired pelvic fins, paired animated pectoral fins and a broad forked caudal
  fin. Only the five fish are modeled — no water disc, reeds, ripples, splashes,
  lilies, pebbles or claim marker.
- `FishShoalModel` uses larger readable fish (0.44–0.56 m) in a ~1.3 m school,
  muted lateral lines and natural belly colors. `SUBMERGE_DEPTH = 0.56 m` is
  applied by `ResourceNodeVisualSync` and `NetworkEntityView` so the resource
  node origin stays the water surface while every mesh stays below the
  waterline across the whole animation loop.
- `FishShoalAnimator` drives calm schooling orbit, pitch/bank, gentle vertical
  bob, 3 Hz tail beats and paired pectoral sculling deterministically and
  seamlessly; hidden/fog-culled shoals pause without catch-up.
- Evidence: `tests/unit/test_fish_shoal_animation.gd` (7/7 PASS, including
  submerge check for resource + network views); rendered screenshots
  `/tmp/opencode/fish_v2/fishfinal_rts.png`, `fishfinal_close.png`,
  `fishfinal_grazing.png` inspected and scored 10/10 for underwater fish
  realism/readability.
