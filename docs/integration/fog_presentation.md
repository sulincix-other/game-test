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
| Terrain + water | Unexplored (`state 0`) | Fully opaque **pure black** `(0, 0, 0)`, no tint, no mist, no scenery, no resources, no units, no buildings |
| Terrain + water | Explored, not currently visible (`state 1`) | Dark translucent veil `Color(0.10, 0.13, 0.19, 0.42)` over readable terrain; static scenery + neutral static resources stay drawn, dimmed by the veil |
| Terrain + water | Currently visible (`state 2`) | Fully transparent, normal scene lighting |
| Static scenery (trees, rocks, props, water props, banners, decoration MultiMeshes) | Unexplored | Hidden behind the pure black shroud (groups + per-instance MultiMesh) |
| Static scenery | Explored / visible | Drawn (explored under the dim veil, visible fully lit); restored when the cell is explored or visible |
| Neutral static **resource nodes** (trees, wood stacks, logs, stone, gold, iron, berries, fish shoals, carcasses) | Unexplored | Hidden by the culling controller's fog entity filter |
| Neutral static **resource nodes** | Explored / visible | Drawn (explored under the dim veil); remain hoverable/selectable/gatherable once explored |
| Enemy / neutral **live animals** (sheep, deer, boar) and all non-resource neutral units | Any state except VISIBLE | Hidden by the culling controller's fog entity filter (unit rule) |
| Enemy **units** | Any state except VISIBLE | Hidden by the culling controller's fog entity filter |
| Enemy **buildings** | VISIBLE | Live building rendered and animated normally |
| Enemy **buildings** | Explored / unexplored, not visible, snapshot exists | Live building hidden; frozen last-seen ghost (`FogBuildingGhost`) at the last-seen transform; persists if the live building is damaged, upgraded or destroyed while unseen; removed only when the cell is re-scouted (or fog is disabled / player binding changes) |
| Own and allied buildings/units | Any | Never hidden or ghosted by fog (frustum/detail culling still applies independently) |
| Everything | World reports `is_fog_enabled() == false` | Overlay removed, every entity/scenery/ghost restored, nothing hidden or overlaid |

Semantics are **AoE2-like**: the shroud is pure black only where nothing has
been seen; explored cells form a readable, dimmed map of terrain, forests,
rocks and resource nodes; only live/hostile activity (enemy units, live
animals, live hostile buildings replaced by last-seen ghosts) is hidden outside
current vision.

Fog is viewer-relative: the local match uses `SkirmishMatch.LOCAL_PLAYER_ID`
(1) and reads the viewer's grid via
`world.get_visibility_service().get_grid(player_id)`.

## 2. Components

| File | Responsibility |
|---|---|
| `scripts/presentation/fog/fog_of_war_overlay.gdshader` | Terrain shroud shader: pure-black unexplored, translucent explored veil, transparent visible, outside-grid = black |
| `scripts/presentation/fog/fog_of_war_controller.gd` | Builds the terrain-following overlay mesh + `ImageTexture` from the viewer grid; owns material parameters and overlay visibility; `update_now()` / auto-process; subscribes directly to `visibility_updated` (immediate refresh for the bound viewer) and `map_ready` (re-align overlay) |
| `scripts/presentation/fog/fog_visibility_presenter.gd` | Owns the shared explored-aware entity fog rule (`is_entity_hidden_by_fog` / static `is_entity_hidden_by_fog_rule`), hostile-building snapshots/ghosts, destroyed-unseen persistence, and static-scenery hiding for UNEXPLORED cells only (groups + per-instance MultiMesh); restores everything when fog is off |
| `scripts/presentation/fog/fog_building_ghost.gd` | Static Node3D visual for a frozen building: model, foundation, team colors, construction stage, damage/burning decor, duck-typed building API for `BuildingDamageVisual`; no gameplay state, collision, signals or ticking |
| `scripts/presentation/performance/visibility_culling_controller.gd` | Existing culler; owns entity frustum culling and takes the fog entity/position filters used for units, resources and scenery ranges (fog rules live in the presenter / match filters) |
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
  With auto-process enabled the controller subscribes directly to the world's
  `visibility_updated(player_id)` signal and refreshes immediately for the
  bound viewer, so the overlay never lags a movement/exploration tick. The map's
  `map_ready` signal drops the cached texture; `_sync_uv_bounds(grid)` re-aligns
  the overlay mesh (`_overlay_bounds`) and texture UVs whenever the map's
  playable bounds or the grid bounds change in place.
- **Colors** (constants on the controller, pushed to the shader material at
  build time): `UNEXPLORED_COLOR = Color(0, 0, 0, 1)`,
  `EXPLORED_COLOR = Color(0.10, 0.13, 0.19, 0.42)`, `visible_alpha = 0.0`.
  The 0.42 veil was kept deliberately: with static scenery and resource nodes
  drawn in explored cells it reads as a dimmed but readable map layer (see
  rendered shots `02`/`02b`/`03`/`04b`), while unexplored stays pure black.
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

### 5.1 Shared entity fog rule (AoE2-like, supersedes the old "not VISIBLE = hidden" rule)

`FogVisibilityPresenter.is_entity_hidden_by_fog(entity)` (static form
`FogVisibilityPresenter.is_entity_hidden_by_fog_rule(world, player_id, entity, grid)`,
also used by `FogOfWarController.is_entity_hidden_by_fog`) returns `false`
whenever fog is disabled, then:

1. **Own / allied** entities (`owner_player_id == viewer` or in
   `world.get_allied_player_ids(viewer)`) are never hidden.
2. **Currently VISIBLE** entities (`world.is_entity_visible_to(viewer, entity)`,
   i.e. position VISIBLE for non-own) are never hidden.
3. **Hostile** entities (`owner_player_id > 0`) outside current vision are
   hidden — enemy units, enemy live buildings (replaced by ghosts), other
   players' units. Hidden and explored cells both hide them.
4. **Neutral static resource nodes** (`resource_node`/`resource` entities for
   which `is_live_animal()` is false: trees, wood stacks, logs, stone, gold,
   iron, berries, fish shoals, carcasses) stay **visible once the cell is
   EXPLORED** and are hidden only while the cell is **UNEXPLORED**.
5. **Neutral live animals** (`is_live_animal()` / animal kinds, stage `alive`)
   and every other neutral unit follow the unit rule: hidden unless VISIBLE.

Helper predicates `is_neutral_static_resource(entity)` and
`is_live_animal_entity(entity)` are public static functions. The rule is
duck-typed against `is_fog_enabled`, `is_entity_visible_to` /
`is_position_visible_to`, `is_position_explored_to`, `get_allied_player_ids`,
`is_live_animal`, `get_stage`, `get_entity_kind` / `get_resource_kind`; legacy
worlds without an explored query keep the visible-only fallback.

### 5.2 Match culling filters and presentation wiring

- The match installs fog filters on
  `VisibilityCullingController.set_visibility_filter(entity_filter, position_filter)`.
  Both short-circuit `return true` when fog is disabled.
  - **Entity filter**: `not presenter.is_entity_hidden_by_fog(entity)` once the
    presenter is bound/active (falls back to the static rule), so explored
    static resource nodes stay tracked/rendered while enemy units, live enemy
    buildings and live animals are culled outside vision. Hidden entities take
    the culler's existing hide path (VisualRoot, selection indicator,
    animations/VFX pause) and are restored when they re-enter vision, when
    their cell is explored (static resources) or when fog is disabled. A live
    enemy building out of vision is hidden by the same filter and replaced
    visually by its ghost.
  - **Position filter** stays `world.is_position_visible_to(viewer, position)`
    (currently VISIBLE only). This is deliberate: VFX/animations anchored in
    explored cells must not leak unseen enemy combat, even though static
    resources remain drawn there.
- **Static scenery** (`FogVisibilityPresenter`): on configure the presenter
  walks the map children once and groups scenery leaves by object anchor
  (zero-origin grouping nodes such as `Dressing` / `BiomeDressing` fan out to
  their direct children; `Forests` recurses its per-zone containers;
  `NavigationRegion3D` skips `TerrainBody`; `WaterPolish` skips the water
  surfaces; `Backdrop` / water surfaces / `FordMarkers` / `MapEdgeVoid` are
  never touched). A group is hidden **only while its anchor cell is
  UNEXPLORED**; once the cell is EXPLORED or VISIBLE its `MeshInstance3D`
  leaves are (re)shown under the veil/lit. Decoration `MultiMeshInstance3D`
  nodes hide individual instances by shrinking their basis to `0.0001` while
  remembering the original transform, and restore them as soon as the anchor
  cell is explored. Everything is restored on fog-off, map rebuild and
  `_exit_tree()`. Map swap / in-place map rebuild is detected through the map
  `map_ready` signal and instance-id check.
- **Presenter accessors**: `get_hidden_scenery_group_count()` counts groups
  hidden because they are UNEXPLORED; `get_shown_scenery_group_count()` is
  `total - hidden`; `get_shown_scenery_group_anchors()` /
  `get_hidden_scenery_group_anchors()` expose anchors for tests/diagnostics;
  `get_hidden_multimesh_instance_count()`, `get_total_multimesh_instance_count()`
  and `get_shown_multimesh_instance_count()` give the per-instance breakdown.
- **Minimap**: `SkirmishMinimap` draws fog and filters enemy blips from the same
  authoritative grid; neutral resource blips already use explored-aware
  filtering, no extra wiring is required here.
- **Selection / input**: `SkirmishSelection`, `SkirmishCursorController` and
  `SkirmishInputController` treat owned entities as always visible, enemy
  entities as VISIBLE-only and neutral entities as visible once EXPLORED. See
  §10 for the live-animal pick follow-up in `skirmish_input_controller.gd`.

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
- When the binding changes, `_configure_fog_of_war()` also re-runs
  `_visibility_culler.update_now()` after the presenter is bound so the initial
  explored/visible culling state is applied on the first frame.
- Pause: `set_auto_process(not paused)` plus `update_now()` on pause changes.
- `visibility_updated(player_id)`: refreshes overlay + culler, calls
  `_selection.flush_hidden()` and refreshes the minimap. The presenter and the
  fog controller each subscribe to the same signal directly too (immediate
  ghost/scenery pass and immediate overlay texture refresh when auto-process is
  on). Because `SkirmishWorld.advance()` emits the signal at the end of the
  tick that revealed/explored cells, overlay, scenery, resources, ghosts and
  culler all update synchronously with movement — no polling lag.
- `_configure_visibility_culling()` entity filter delegates to the presenter's
  explored-aware rule (static rule fallback before the presenter is bound);
  the position filter stays `is_position_visible_to` (VISIBLE only, VFX safety).
- Hero mode switches the culler camera to the third-person camera; the overlay
  and presenter keep using the same viewer grid, so the horizon beyond own
  vision renders pure black in hero mode while explored cells stay readable.

## 7. Behaviour on lifecycle events

| Event | Result |
|---|---|
| Match start, fog ON, unexplored start | Only cells in vision of own Town Center/units are lit; everything else pure black (scenery/resources hidden until discovered); own camp + HUD visible |
| Match start, fog ON, `fog_start_explored=true` | Every cell starts EXPLORED: entire map's scenery, forests, rocks and static resource nodes are drawn under the dim veil (nothing hidden), own camp/units lit, enemy units/buildings + live animals hidden outside vision |
| Unit ordered to black unexplored ground (right-click / minimap) | Ground move always issued: hidden resource nodes, hidden enemies and live animals under the cursor are not pickable, no fog rejection or "Target is hidden by fog of war."; worker walks there, cells along the path become VISIBLE then EXPLORED; overlay texture, hidden-scenery counts, resource visuals and culler refresh on the same visibility tick; own units are never fog-hidden |
| Explored-not-visible cell | Dimmed terrain + static scenery + neutral static resources remain readable; enemy units/buildings, live animals hidden; hostile building ghost frozen on its last-seen snapshot |
| Map rebuilt in place (new bounds) | `map_ready` drops cached texture and re-syncs overlay mesh/UV bounds; presenter rescans scenery; ghosts cleared on reconfigure; water inside unexplored renders pure black |
| Hero mode toggle | Binding reused (ghosts preserved); overlay stays active; hero camera sees fog correctly |
| Fog disabled option (`fog_of_war_enabled=false`) | Overlay hidden, presenter inactive, no ghosts, scenery restored, culler filters return `true` |
| Disconnect / world replaced | Binding guard reconfigures; old signals disconnected with `sig.get_object() == _world` guard to avoid stale-object errors |

## 8. Tests

| Command | Coverage |
|---|---|
| `tests/unit/test_fog_of_war_presentation.gd` | 13 unit tests: shader/material parameters (`fog_disabled`, priority, colors), overlay mesh/UV/water heights, texture mapping + revision cache, presenter ghosts + destroyed-unseen + own/allied skip, AoE2 scenery semantics (unexplored hidden, explored/visible drawn, MultiMesh bookkeeping), explored-aware entity rules (static resources shown in explored, enemies + live animals hidden), culler explored rules, unexplored/explored ground right-click with hidden resource+enemy under cursor, selection/input guards, minimap fog, fog-off/pause |
| `tests/integration/test_fog_exploration_world.gd` | 4 integration tests: start-explored map-wide scenery + static resources drawn across all quadrants while enemies/animals hidden; scouted quadrants keep scenery/resources visible, ghost lifecycle preserved, overlay texture revision/pixel mapping + immediate `visibility_updated` refresh; real `SkirmishMatch` fog-on right-click on far unexplored ground with hidden resource+enemy under cursor (move accepted, worker travels with camera follow and is never fog-culled, path explored, overlay/presenter/culler update, enemy revealed at arrival); camera focus bounds equal playable map, pan reaches all corners, far corner orders explore both far quadrants |
| `tests/integration/test_fog_of_war_world.gd` | 8 world-level tests for grid states, option sanitization, hidden-target attack rejection, visibility signal (world-owned) |
| `tests/integration/test_fog_visibility_presentation.gd` | 5 integration tests on a real `SkirmishMatch`: overlay + presenter on world start, enemy ghost lifecycle in world, culler filters for enemy units, explored static resources, explored live animals and enemies, map rebuild to sea archetype + fog-off restart, match wiring fog on/off |
| `tests/integration/test_visibility_culling_runtime.gd` | 8 runtime culling tests, including match culler wiring with fog (`fog_of_war_enabled=false` in the pure off-screen culling test so enemies in fog stay hidden by design) |
| `tests/unit/test_fog_grid.gd`, `tests/unit/test_visibility_culling.gd` | Shared grid/culling unit suites |

Run headless with the suite runner used by this project, for example:

```bash
SUITES="res://tests/unit/test_fog_of_war_presentation.gd,res://tests/integration/test_fog_visibility_presentation.gd,res://tests/integration/test_fog_exploration_world.gd,res://tests/integration/test_fog_of_war_world.gd,res://tests/unit/test_fog_grid.gd,res://tests/unit/test_visibility_culling.gd,res://tests/integration/test_visibility_culling_runtime.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd
```

## 9. Rendered verification

### 9.1 Current AoE2 semantics (supersedes the older `/tmp/opencode/fow/` set)

Driver: `/tmp/opencode/fog_exploration_shots.gd` (1600x900 window, `DISPLAY=:2`,
seed 4242, generated mainland duel map, AI/physics disabled with manual
`world.advance(0.1)` ticks, real right-click through `SkirmishInputController`,
camera follows the exploring worker, HUD kept visible, feedback cleared).
Output: `/tmp/opencode/fog_exploration/`, log: `/tmp/opencode/fog_exploration_shots.log`.

| Shot | Proves |
|---|---|
| `01_fog_on_start_near_tc.png` | Fog on, unexplored start: own camp lit with its starting resources/units, surrounding map pure black `(0,0,0)` — 375/482 scenery groups and 169/312 multimesh instances hidden at start |
| `02_explored_trail_dim_forests_resources_visible_circle.png` | Worker ordered by real right-click onto black unexplored ground (~37 m away): after 93 ticks it arrived (`dist 0.07 m`), the trail is EXPLORED and still shows dim terrain, forests, rocks, berry bushes and static resources; black remains only in unexplored pockets; 158/482 groups drawn (107 at start) |
| `02b_explored_landscape_from_far_side.png` | Close view of the arrived area: bright VISIBLE circle around the worker (lake, fish shoals, trees, stone) against dim EXPLORED trail and black unexplored border |
| `03_worker_visible_circle_dim_explored_resources.png` | Close-up of the visible circle vs explored veil: fish, stone, trees, berry bushes stay readable in explored cells while only the visible circle is fully lit |
| `04_fog_on_start_explored_map_wide_dim_scenery_resources.png` | `fog_start_explored=true`: 482/482 scenery groups and 312/312 multimesh instances drawn (0 hidden), 137/137 static resource nodes kept by the culler filter across the whole explored map |
| `04b_fog_on_start_explored_center_overview.png` | Explored map overview: dimmed forests, river, lake with fish shoals, stone/gold/berry clusters across every quadrant; own base lit; HUD/minimap consistent |
| `05_fog_off_control_map_wide_bright.png`, `05b_fog_off_control_center_overview.png` | Fog off control: overlay hidden, presenter inactive, 0 hidden scenery/ghosts, 137/137 static resources drawn, whole map bright |

Log facts: worker never fog-hidden (`own_hidden=false`), 75 overlay texture
rebuilds during the travel, target cell ends VISIBLE, no "hidden by fog of war"
or "outside the valley" feedback for the ground order.

### 9.2 Earlier shroud/ghost shots (kept for ghost/enemy/hero-mode/sea checks)

Driver: `/tmp/opencode/fow_shots.gd` output `/tmp/opencode/fow/` still proves
unexplored black, enemy unit hidden in explored vs visible (03/04), frozen
last-seen hostile building ghost + re-scout (05/06), hero mode shroud (07), sea
archetype black water (08) and fog-off control (09). Note that these older
shots were captured under the previous "hide explored scenery" rule, so their
explored discs look empty by design; the new `02`/`02b`/`03`/`04b` shots above
are the reference for explored-cell readability.

## 10. Known limitations

- **Headless MultiMesh transforms**: without a rendering server
  `MultiMesh.get_instance_transform()` returns identity in headless tests, so
  per-instance anchor hiding/restoring is asserted only via track/total/shown
  count consistency in unit/integration tests; actual per-instance appearance
  in explored cells is verified by the rendered shots (`01` initial hidden
  counts 169/312, `04` 0/312 hidden once explored). GPU runs behave normally
  because instance transforms are populated.
- **Scenery granularity**: hiding is anchored per object / per MultiMesh
  instance. Scenery spanning several cells toggles as a unit based on its
  anchor cell; a tall tree whose base is in an UNEXPLORED cell stays hidden
  until that cell is discovered, even if its crown would reach into an explored
  or visible cell.
- **Live-animal cursor guard follow-up (`skirmish_input_controller.gd`)**:
  the input/selection/cursor guards allow any neutral (`owner_player_id == 0`)
  entity once its cell is explored. That is correct for static resource nodes
  (now drawn in explored cells) but means an invisible explored-fog live animal
  (sheep/deer/boar) can still be picked/gathered by right-click until
  `_is_entity_visible` restricts explored neutrals with
  `FogVisibilityPresenter.is_neutral_static_resource(entity)` (see the
  hand-off snippet in the task report). Hidden resources/enemies in unexplored
  cells and explored enemy units are already ignored and fall through to a
  ground move.
- **`ERROR: NO GRAB`** on stderr when hero mode grabs the mouse in the
  screenshot harness is an X11/display-server warning from the hero controller
  on the virtual display, unrelated to fog.
- **Overlay height** is a 1 m resolution plane at `+0.22` m; see §3 item 3 for
  steep-slope intersection.
