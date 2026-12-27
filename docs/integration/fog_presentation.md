# Fog-of-war presentation

> Scope: how the client renders fog of war for the local skirmish viewer.
> Authoritative fog state (which cell is unexplored / explored / visible, and
> who may see which entity) remains owned by `FogGrid`, `VisibilityService` and
> `SkirmishWorld`; everything described here is **presentation-only** and never
> mutates gameplay state.

Related: `docs/integration/vision_fog.md` (world APIs, grid and option flags),
`docs/adr/0004-vision-fog-and-auto-attack.md`, `docs/GAME_DESIGN.md`.

## 1. Visual contract

| Area / object | Fog state | Rendered result |
|---|---|---|
| Terrain + water | Unexplored (`state 0`) | Fully opaque **pure black** `(0, 0, 0)`, no tint, no mist, no scenery, no units, no buildings |
| Terrain + water | Explored, not currently visible (`state 1`) | Dark translucent veil `Color(0.10, 0.13, 0.19, 0.42)` over the terrain; static scenery hidden |
| Terrain + water | Currently visible (`state 2`) | Fully transparent, normal scene lighting |
| Enemy / neutral **units** (incl. neutral resource nodes) | Any state except VISIBLE | Hidden by the culling controller's entity filter |
| Enemy **buildings** | VISIBLE | Live building rendered and animated normally |
| Enemy **buildings** | Explored / unexplored, not visible, snapshot exists | Frozen last-seen ghost (`FogBuildingGhost`) at the last-seen transform; persists if the live building is damaged, upgraded or destroyed while unseen; removed only when the cell is re-scouted (or fog is disabled / player binding changes) |
| Own and allied buildings/units | Any | Never hidden or ghosted by fog (frustum/detail culling still applies independently) |
| Static scenery (trees, rocks, props, water props, banners, decoration MultiMeshes) | Any cell that is not VISIBLE | Hidden so bright meshes never poke through the black shroud or veil |
| Everything | World reports `is_fog_enabled() == false` | Overlay removed, every entity/scenery/ghost restored, nothing hidden or overlaid |

Fog is viewer-relative: the local match uses `SkirmishMatch.LOCAL_PLAYER_ID`
(1) and reads the viewer's grid via
`world.get_visibility_service().get_grid(player_id)`.

## 2. Components

| File | Responsibility |
|---|---|
| `scripts/presentation/fog/fog_of_war_overlay.gdshader` | Terrain shroud shader: pure-black unexplored, translucent explored veil, transparent visible, outside-grid = black |
| `scripts/presentation/fog/fog_of_war_controller.gd` | Builds the terrain-following overlay mesh + `ImageTexture` from the viewer grid; owns material parameters and overlay visibility; `update_now()` / auto-process |
| `scripts/presentation/fog/fog_visibility_presenter.gd` | Owns hostile-building snapshots/ghosts, destroyed-unseen persistence, and static-scenery hiding (groups + per-instance MultiMesh); restores everything when fog is off |
| `scripts/presentation/fog/fog_building_ghost.gd` | Static Node3D visual for a frozen building: model, foundation, team colors, construction stage, damage/burning decor, duck-typed building API for `BuildingDamageVisual`; no gameplay state, collision, signals or ticking |
| `scripts/presentation/performance/visibility_culling_controller.gd` | Existing culler; owns entity frustum culling and now takes the fog entity/position filters used for units, resources and scenery ranges (unmodified fog logic lives in the match filters) |
| `scripts/presentation/skirmish/skirmish_match.gd` | Creates both fog nodes, binds them to world/map/player, wires culler filters, `visibility_updated` handler, pause and hero-mode hooks |

Selection/input/minimap guards from the vision/fog phase remain in
`skirmish_selection.gd` (`flush_hidden()` on visibility updates),
`skirmish_input_controller.gd` (cannot pick/attack hidden enemies) and
`skirmish_minimap.gd` (fog overlay on the minimap and hidden-blip filtering).

## 3. Terrain shroud (`FogOfWarController` + shader)

- **Mesh**: grid-aligned rectangle over the player grid's playable bounds grown
  by `OVERLAY_MARGIN = 6.0` m. `1.0` m cells, clamped to `256 x 256` vertices.
  Every vertex height is `max(ground_height, water_surface_y) + 0.22` m, so the
  shroud sits above terrain **and** above lakes/rivers/ocean water on every map
  archetype (`TestValleyMap.get_ground_height`, `get_water_surface_y`,
  `get_player_grid_bounds` / playable bounds).
- **UVs** span the grid bounds, not the mesh margin. The shader multiplies the
  masks by `inside = step(0..1, uv)` so the margin renders as unexplored black
  and never shows terrain outside the grid.
- **Texture**: `ImageTexture` built from `FogGrid` (visible in R, explored in G),
  cached by grid id + revision; rebuilt on grid replacement / map rebuild.
- **Colors** (constants on the controller, pushed to the shader material at
  build time): `UNEXPLORED_COLOR = Color(0, 0, 0, 1)`,
  `EXPLORED_COLOR = Color(0.10, 0.13, 0.19, 0.42)`, `visible_alpha = 0.0`.
- **Masks**: small 4-tap blur blended by `edge_softness` then
  `smoothstep(0.35, 0.65, explored)` / `smoothstep(0.45, 0.85, visible)`. The
  sharp threshold prevents bilinear bleed from tinting the frontier between
  explored and unexplored cells so unexplored cells stay pure black.

### Critical rendering requirements (do not regress)

1. **`fog_disabled` render mode is mandatory** in
   `fog_of_war_overlay.gdshader`. The match scene's `WorldEnvironment` enables
   height fog (`fog_enabled = true`, `fog_density = 0.0029`; biome ground code
   also adjusts `fog_density`). Without `fog_disabled` the unshaded black
   shroud is mixed with the environment fog and turns olive/brown at RTS
   distance instead of pure black.
2. **`render_priority = 50`** on the overlay `ShaderMaterial`. Transparent
   water materials (`scripts/presentation/water/water_material.gd`) draw at
   priority 2 and building aura at 3; a lower overlay priority lets water draw
   on top of the shroud in unexplored areas.
3. The overlay plane is horizontal at `+0.22` m above ground/water: above-ground
   ghosts and visible entities in explored cells remain readable, while terrain
   and water are veiled/black. Very steep 1 m ridges can intersect the plane by
   a few centimetres; raise `OVERLAY_HEIGHT_OFFSET` only if that becomes
   visible in play.
4. When `is_fog_enabled()` is false (or the world has no fog API) the overlay
   mesh is hidden and `update_now()` is a no-op restore.

## 4. Hostile building ghosts (`FogVisibilityPresenter` + `FogBuildingGhost`)

Snapshots are captured the first time a hostile building's cell is VISIBLE and
refreshed on every pass while it stays visible:

- entity id, resolved `BuildingDefinition`, owner player id, transform,
  construction progress / constructed flag, health / max health.

Lifecycle:

1. **Seen**: live building stays visible (culler + fog presenter agree) and the
   snapshot is overwritten with the current live values.
2. **Leaves vision** (explored or unexplored): the live building root is hidden
   by the culler's entity filter (same hide path as entity culling) and the
   presenter instantiates one `FogBuildingGhost` under `FogVisibility/FogGhosts`
   at the snapshot transform. The ghost builds its placeholder model once,
   applies team colors, foundation, staged scaffold look from the captured
   construction progress and `BuildingDamageVisual` decor from the captured
   health, and then never ticks.
3. **Changes while unseen** (construction completes, damage, upgrade,
   destruction): the ghost is untouched because it is never refreshed from live
   state while hidden. A building destroyed unseen keeps the ghost alive and
   marks the snapshot `destroyed_unseen`.
4. **Re-scouted**: the cell becomes VISIBLE again → ghost is freed, the live
   building is re-shown with its current state and the snapshot is refreshed
   (a formerly destroyed-unseen building clears its ghost because the entity is
   gone from the world).
5. **Own/allied buildings** are skipped entirely; **neutral** entities are not
   buildings and follow unit visibility rules.

Ghosts are cleared on `configure()` (new world/map/player binding), on
`_exit_tree()` and whenever fog becomes inactive. `get_ghost(entity_id)`,
`has_ghost`, `has_snapshot`, `is_snapshot_destroyed_unseen`, `get_ghost_count`,
`get_seen_count` are read-only accessors used by tests.

## 5. Units, resources and scenery

- **Units and resource nodes**: the match installs fog filters on
  `VisibilityCullingController.set_visibility_filter(entity_filter, position_filter)`.
  Both short-circuit `return true` when `not world.is_fog_enabled()`; otherwise
  they delegate to `world.is_entity_visible_to(viewer, entity)` /
  `world.is_position_visible_to(viewer, position)`. Hidden entities take the
  culler's existing hide path (VisualRoot, selection indicator, animations/VFX
  pause) and are restored when they re-enter vision or fog is disabled. A live
  enemy building that is out of vision is hidden by the same filter and
  replaced visually by its ghost.
- **Static scenery** (`FogVisibilityPresenter`): on configure the presenter
  walks the map children once and groups scenery leaves by object anchor
  (zero-origin grouping nodes such as `Dressing` / `BiomeDressing` fan out to
  their direct children; `Forests` recurses its per-zone containers;
  `NavigationRegion3D` skips `TerrainBody`; `WaterPolish` skips the water
  surfaces; `Backdrop` / water surfaces / `FordMarkers` / `MapEdgeVoid` are
  never touched). Any group whose anchor cell is not VISIBLE has its
  `MeshInstance3D` leaves hidden; decoration `MultiMeshInstance3D` nodes hide
  individual instances by shrinking their basis to `0.0001` while remembering
  the original transform. Everything is restored on fog-off, map rebuild and
  `_exit_tree()`. Map swap / in-place map rebuild is detected through the map
  `map_ready` signal and instance-id check.
- **Minimap**: `SkirmishMinimap` draws fog and filters enemy blips from the same
  authoritative grid; no extra wiring is required here.

## 6. Match wiring (`skirmish_match.gd`)

- Nodes created in `_ready`: `FogVisibility` (`FogVisibilityPresenter`) and
  `FogOfWar` (`FogOfWarController`). Getters: `get_fog_controller()`,
  `get_fog_presenter()`.
- `_configure_fog_of_war()` is called after world start, from `refresh_hud()`
  and from hero-mode / pause toggles. It is **idempotent**: a full
  `configure()` (which clears snapshots/ghosts and rescans scenery) runs only
  when the binding `(world, map, player_id)` changes or a node was freed;
  otherwise it only syncs auto-process and calls `update_now()`. This keeps
  last-seen ghosts intact across HUD refreshes and hero-mode toggles, while
  in-place map rebuilds are picked up via `map_ready` and the map id check.
- Pause: `set_auto_process(not paused)` plus `update_now()` on pause changes.
- `visibility_updated(player_id)`: refreshes overlay + culler, calls
  `_selection.flush_hidden()` and refreshes the minimap. The presenter also
  subscribes to the same signal directly for immediate ghost/scenery passes.
- Hero mode switches the culler camera to the third-person camera; the overlay
  and presenter keep using the same viewer grid, so the horizon and terrain
  beyond own vision render pure black in hero mode (see screenshot 07).

## 7. Behaviour on lifecycle events

| Event | Result |
|---|---|
| Match start, fog ON, unexplored start | Only cells in vision of own Town Center/units are lit; everything else pure black; own camp + HUD visible |
| Map rebuild / restart (e.g. sea archetype) | `configure()` / `map_ready` rebuild overlay mesh + texture and scenery cache; ghosts cleared; water inside unexplored renders pure black |
| Hero mode toggle | Binding reused (ghosts preserved); overlay stays active; hero camera sees fog correctly |
| Fog disabled option (`fog_of_war_enabled=false`) | Overlay hidden, presenter inactive, no ghosts, scenery restored, culler filters return `true` |
| Disconnect / world replaced | Binding guard reconfigures; old signals disconnected with `sig.get_object() == _world` guard to avoid stale-object errors |

## 8. Tests

| Command | Coverage |
|---|---|
| `tests/unit/test_fog_of_war_presentation.gd` | 10 unit tests: shader/material parameters (`fog_disabled`, priority, colors), overlay mesh/UV/water heights, texture mapping + revision cache, presenter ghosts + destroyed-unseen + own/allied skip, scenery + MultiMesh hiding counts, culling filter hide/restore, selection guard, input guard, minimap fog, fog-off/pause |
| `tests/integration/test_fog_of_war_world.gd` | 8 world-level tests for grid states, option sanitization, hidden-target attack rejection, visibility signal |
| `tests/integration/test_fog_visibility_presentation.gd` | 5 integration tests on a real `SkirmishMatch`: overlay + presenter on world start, enemy ghost lifecycle in world, culler filters for enemy units and neutral resources, map rebuild to sea archetype + fog-off restart, match wiring fog on/off |
| `tests/integration/test_visibility_culling_runtime.gd` | 8 runtime culling tests, including match culler wiring with fog (`fog_of_war_enabled=false` in the pure off-screen culling test so enemies in fog stay hidden by design) |
| `tests/unit/test_fog_grid.gd`, `tests/unit/test_visibility_culling.gd` | Shared grid/culling unit suites |

Run headless with the suite runner used by this project, for example:

```bash
SUITES="res://tests/unit/test_fog_of_war_presentation.gd,res://tests/integration/test_fog_of_war_world.gd,res://tests/integration/test_fog_visibility_presentation.gd,res://tests/unit/test_fog_grid.gd,res://tests/unit/test_visibility_culling.gd,res://tests/integration/test_visibility_culling_runtime.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd
```

## 9. Rendered verification

Driver: `/tmp/opencode/fow_shots.gd` (1600x900 window, `DISPLAY=:2`, seed 4242,
fog on/off options, world AI/physics disabled with manual `advance(0.2)` ticks,
HUD kept visible, feedback cleared). Output: `/tmp/opencode/fow/`.

| Shot | Proves |
|---|---|
| `01_match_start_rts_overview.png` | Match start: own camp lit with HUD; unexplored map pure black `(0,0,0)` including frontier; no scenery or water poking through |
| `02_explored_midmap_veil_vs_black.png` | Explored-not-visible mid-map disc reads as dark translucent veil clearly distinct from surrounding pure-black unexplored cells; scenery hidden |
| `03_enemy_unit_in_fog_hidden.png` | Enemy cavalry spawned in explored-not-visible cell (`cell=1`, `is_entity_visible_to=false`, `culled=true`, `root_vis=false`) is not rendered |
| `04_same_enemy_unit_in_vision_visible.png` | Same enemy unit becomes visible (`cell=2`, `culled=false`, `root_vis=true`) once an own scout unit brings vision to the cell |
| `05_enemy_building_last_seen_ghost_frozen.png` | Hostile barracks first seen at 35 % construction then left in explored fog: live root hidden, ghost shown as frozen scaffold; after unseen completion to 100 % the ghost still reports progress 0.35 / not constructed |
| `06_rescouted_live_building_updated.png` | Re-scouting removes the ghost and shows the live completed building at 100 % |
| `07_hero_mode_with_fog.png` | Hero (third-person) mode: own camp/units/buildings visible, horizon and terrain outside vision pure black |
| `08_ocean_archetype_water_pure_black.png` | Sea archetype (`Sea Archipelago`): water surface covered by shroud, unexplored corner pure black `(0,0,0)`, scenery hidden |
| `09_fog_disabled_control.png` | Fog disabled control: overlay hidden, whole map visible (including enemy side and all resources), no ghosts, no hidden scenery |

Verification logs printed by the driver (saved in `/tmp/opencode/fow_shots.log`)
record grid states, entity visibility/culling flags, ghost snapshot values and
probe pixel values for each shot.

## 10. Known limitations

- **Headless MultiMesh transforms**: without a rendering server
  `MultiMesh.get_instance_transform()` returns identity in headless tests, so
  per-instance hide/restore math is asserted only via track/count bookkeeping
  in unit tests; actual per-instance appearance is verified by the rendered
  screenshots (`09` restores all; `03`/`05` hide scenery). GPU runs behave
  normally because instance transforms are populated.
- **Scenery granularity**: hiding is anchored per object / per MultiMesh
  instance. Scenery spanning several cells toggles as a unit based on its
  anchor cell; a tall tree whose base is in a non-visible cell is hidden even
  if its crown would reach into a visible cell.
- **`ERROR: NO GRAB`** on stderr when hero mode grabs the mouse in the
  screenshot harness is an X11/display-server warning from the hero controller
  on the virtual display, unrelated to fog.
- **Overlay height** is a 1 m resolution plane at `+0.22` m; see §3 item 3 for
  steep-slope intersection.
