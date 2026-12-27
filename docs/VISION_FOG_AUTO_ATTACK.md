# Vision, Fog of War & Soldier Auto-Attack

Status: **Phase 1 complete; phase 2 world integration complete**
(`skirmish_world.gd` options/visibility tick/auto-attack/guards/queries +
`test_fog_of_war_world.gd` + `test_auto_attack_world.gd`).
**Pending:** `skirmish_match.gd` wiring (HUD 3e owns the file; copy-paste
snippet in `docs/integration/vision_fog.md`) and overlay screenshots.
Contract: `docs/VISION_FOG_AUTO_ATTACK_CONTRACT.md`. User request TR 19:29.

## Player-facing behaviour

1. **Soldier auto-attack** — idle combat units automatically acquire and
   attack the nearest visible enemy *unit* inside their own vision range,
   chase it up to 1.5 × vision range from where they acquired it, and return
   to that anchor (or stop when already close) if the target dies, is hidden
   by fog, leaves the leash, or an explicit order arrives. Workers, channeling
   Priests and zero-damage support units never auto-attack. Buildings/towers
   keep their existing behaviour.
2. **Fog of war** — each player (viewer 1 and 2) has a per-cell grid
   (2 m cells) over the map's playable bounds. Outside the vision of your
   alive units and alive constructed buildings the world is fogged:
   unexplored areas are opaque dark navy, explored areas stay dimly
   remembered, currently visible areas are clear. The map starts unexplored
   (only the starting camp area lit) unless "Map starts explored" is enabled;
   even then enemies still require current vision.
3. **Settings** — `auto_attack_enabled`, `fog_of_war_enabled`,
   `fog_start_explored` are persisted in `GameSettings` and edited from the
   Settings overlay and Nation Select screen (Settings agent, contract §0).
   Changes apply to the next match start. `SkirmishWorld` defaults without
   options stay legacy-neutral (all three off) so existing world/AI tests are
   deterministic; `SkirmishMatch` passes `GameSettings.get_match_options()`
   (fog ON, map unexplored, auto-attack ON).

## Authority model

- Server/world owns options, visibility state, targeting and auto-attack
  decisions. Presentation only reads `world.get_visibility_service()`,
  `world.is_*_to(...)` and the local player's `FogGrid`.
- `FogGrid` and `VisibilityService` are pure `RefCounted` classes with no
  scene-tree or rendering dependency; `AutoAttackRules` is static pure logic.

## Data: vision ranges

- `UnitDefinition.vision_range` (0–60 m, default 9.0) and
  `BuildingDefinition.vision_range` (0–80 m, default 10.0); validation
  requires a finite value > 0. Every `data/units/*.tres` (68) and
  `data/buildings/*.tres` (34) carries an explicit value:
  - Units: worker 8 (incl. fishing boat); melee infantry 9; ranged 11;
    cavalry 12; scout/outrider/war_hound/scout_skiff 14; siege/mage/support/
    priest/healer 10; ships 11 (merchant_cog 10, bombard_galleon 12,
    scout_skiff 14); nation uniques follow their role.
  - Buildings: campfire 13, watchtower 16, guard_tower 18, ballista_tower 19,
    command_post 13, grand_bastion 16, resource_camp 10, farm/field 7, mill 8,
    walls 6, military production 10, civic/support 9–10, dock/shipyard 11,
    dawnspire_sanctum 13, wardengrove_lodge 11, forgehold 10,
    caravanserai 10.
- Entity getters: `SkirmishUnitEntity.get_vision_range()` (fallback 9.0) and
  `BuildingEntity.get_vision_range()` (fallback 10.0). Only alive units and
  alive **constructed** buildings provide vision.

## Domain & service (phase 1)

### `scripts/domain/vision/fog_grid.gd` — `FogGrid`
- States `STATE_UNEXPLORED=0`, `STATE_EXPLORED=1`, `STATE_VISIBLE=2`;
  `configure(bounds, cell_size=2.0, start_explored=false)` builds a
  `cols × rows` grid (`ceil(size / cell_size)`, capped at 262144 cells;
  invalid bounds give an empty grid).
- Pass API: `begin_visibility_pass()` clears the visible mask,
  `reveal_circle(center, radius)` marks every cell whose XZ rectangle
  intersects the circle (planar, half-open bounds, floor cell math, clamped
  edges), `commit_visibility_pass() -> bool` moves masked cells to VISIBLE,
  demotes previously VISIBLE non-masked cells to EXPLORED, and bumps the
  revision only when something changed.
- Queries: `get_cell_state(cx, cz)`, `get_state_at(pos)`,
  `is_visible_at(pos)`, `is_explored_at(pos)`, `get_revision()`,
  `get_cols()/get_rows()/get_bounds()/get_cell_size()`, `get_states()` (copy),
  `get_visible_cell_count()`, `get_explored_cell_count()` (discovered cells =
  EXPLORED + VISIBLE), `reveal_all_explored()` (UNEXPLORED → EXPLORED, never
  marks VISIBLE), `is_configured()`.

### `scripts/application/services/visibility_service.gd` — `VisibilityService`
- `configure(bounds, enabled, start_explored=false, cell_size=2.0)` creates
  grids for viewers `[1, 2]`. Disabled fog reports everything visible and
  performs no grid work.
- Tick: `begin_update()`, `add_vision_source(viewer_id, position, radius)`
  (radius > 0, finite only), `commit_update() -> bool` (true when any grid
  revision changed). `update_from_world(world)` convenience collects alive
  units + alive constructed buildings per viewer via `get_units(viewer_id)` /
  `get_buildings(viewer_id)`, sorted by `entity_id`, and commits.
- Queries: `is_enabled()`, `is_position_visible(viewer_id, pos)` (true when
  disabled, false for non-finite), `is_position_explored`, `get_state_at`
  (VISIBLE when disabled), `get_grid(viewer_id)`, `get_revision(viewer_id)`,
  `is_entity_visible(viewer_id, owner_id, position)` (own true; neutral/enemy
  requires VISIBLE; disabled → true).

### `scripts/domain/combat/auto_attack_rules.gd` — `AutoAttackRules`
- `can_auto_attack(definition_or_stats, is_worker, is_channeling)`: alive,
  attack_damage > 0, not worker, not channeling (accepts `UnitDefinition`,
  unit entity via `is_alive()`/`get_attack_damage()`, or stats Dictionary).
- `select_target(candidates: Array[Dictionary], from, vision_range) -> int`:
  candidate keys `entity_id`, `position`, `owner_player_id`, `targetable`,
  `visible`; requires targetable + visible + planar distance ≤ vision_range;
  nearest wins, ties break on smaller `entity_id`, 0 when none.
- `LEASH_MULTIPLIER = 1.5`, `get_leash_radius(vision_range)`,
  `is_within_leash(anchor, target_pos, vision_range)` (planar, inclusive),
  `should_return_to_anchor(anchor, unit_pos, epsilon = 1.5)` (strictly beyond
  epsilon, planar).

## Presentation (phase 1)

### `scripts/presentation/fog/fog_of_war_controller.gd` + `fog_of_war_overlay.gdshader`
- `FogOfWarController extends Node3D`. API: `configure(world, map,
  player_id=1)`, `set_auto_process(enabled)`, `is_auto_processing()`,
  `set_refresh_interval(seconds)`, `get_refresh_interval()`, `update_now()`,
  `is_enabled()` (overlay currently shown), `is_active()` (world reports fog
  enabled), `is_entity_hidden_by_fog(entity)`, `get_overlay_mesh_instance()`,
  `get_refresh_count()`, `get_texture_rebuild_count()`, `get_overlay_bounds()`,
  `get_playable_bounds()`, `get_overlay_cols()/get_overlay_rows()`,
  `get_fog_texture()`, `get_fog_image()`, `get_grid()`.
- Builds a ground-following `ArrayMesh` over `playable_bounds.grow(6.0)` at
  ~2 m resolution, every vertex at `map.get_ground_height(x, z) + 0.22`, UV
  normalized to the overlay bounds. Material: `ShaderMaterial` (unshaded,
  cull_disabled, depth_draw_never, shadows disabled, render_priority 1,
  cast_shadow off, GI disabled); no collision, no input handling.
- Texture is an `ImageTexture` (RGBA8: R = visible, G = explored) built from
  the viewer's `FogGrid` states; rebuilt only when the grid revision (or grid
  instance) changes. Shader: visible → alpha 0; explored → translucent cool
  slate (`0.30,0.37,0.46,0.62`); unexplored → opaque dark navy
  (`0.025,0.045,0.095,0.96`), linear filter, UV clamped.
- Hidden when world fog is off, world/map unavailable, or grid missing.
  Pause-aware via `set_auto_process(false)`; `_process` refreshes every
  `refresh_interval` (default 0.1 s, clamped 0.01–10.0).

### `VisibilityCullingController` fog filters
- `set_visibility_filter(entity_filter: Callable = Callable(),
  position_filter: Callable = Callable())`, `get_entity_filter()`,
  `get_position_filter()`. Empty callables (default) keep exact legacy
  frustum-only behaviour.
- `entity_filter(entity: Node3D) -> bool` is ANDed with the frustum test in
  `_update_entity_visibility` (hidden entities use the existing hide/restore
  path and appear in `get_culled_ids()`). `position_filter(position: Vector3)
  -> bool` false makes `is_position_visible()` return false. Clearing the
  entity filter restores hidden entities and re-applies.

### Selection & input guards (duck-typed)
- `SkirmishSelection.set_visibility_context(world, player_id)` (also called
  automatically from `SkirmishInputController.configure`), `flush_hidden()`.
  Hidden enemy/neutral entities cannot be selected, added via `select_many`
  or toggled; own entities are always allowed; neutral entities (owner 0)
  remain inspectable while explored (`is_position_explored_to`). Selected
  entities that become hidden are pruned by `prune_invalid()` /
  `get_selected()` / `flush_hidden()`. Worlds without
  `is_entity_visible_to` behave exactly as before.
- `SkirmishInputController`: `pick_entity` skips fog-hidden entities, box
  select and double-click are guarded, `_request_attack` rejects hidden
  targets with `"Target is hidden by fog of war."`.

### Minimap fog (`scripts/presentation/skirmish/skirmish_minimap.gd`)
- Duck-typed: if the world has `is_fog_enabled()` (must be true) and
  `get_visibility_service().get_grid(local_player)`, the minimap caches an
  `ImageTexture` (unexplored `12,20,36,242`; explored `30,42,60,128`; visible
  transparent) and redraws it over terrain/water/resources and under blips;
  rebuilt only when the grid revision changes. No fog API → legacy rendering.
- Blips: own always shown; enemy blips require `is_entity_visible_to`;
  neutral resource blips require `is_position_explored_to` or
  `is_position_visible_to`; threat markers require `is_position_visible_to`.
  Getters: `has_fog_rendering()`, `get_fog_texture()`, `get_fog_grid()`.

## Tests (phase 1)

- `tests/unit/test_fog_grid.gd` — configure/start explored, floor cell math &
  half-open bounds, reveal circle coverage, visible→explored transitions,
  revision stability, `reveal_all_explored`, defensive copies, invalid bounds.
- `tests/unit/test_visibility_service.gd` — disabled pass-through, per-viewer
  isolation, revision semantics, entity visibility rules, non-finite inputs,
  start explored, `update_from_world` (alive units + constructed buildings).
- `tests/unit/test_auto_attack_rules.gd` — `can_auto_attack` variants,
  `select_target` nearest/tie-break/filter/boundary, leash radius/checks,
  return-to-anchor thresholds.
- `tests/unit/test_fog_of_war_presentation.gd` — overlay mesh bounds/terrain
  heights/UVs/material, texture state mapping and revision caching, hidden
  when fog off, pause-aware refresh, `is_entity_hidden_by_fog`, culling filter
  hide/restore + position filter + clearing, minimap fog/blips/legacy
  fallback, selection guard and flush, input controller pick/attack guard.

## World integration (phase 2, implemented)

- `SkirmishWorld.configure(map, nations = {}, match_options = {})`,
  `set_match_options` (sanitized bool merge), `get_match_options` (copy);
  defaults false/false/false keep legacy tests deterministic.
- `start_match()` configures `VisibilityService` (map playable bounds, cell
  2.0, fog/start-explored flags) and runs the first visibility pass so the
  camp (Campfire + starting units) is lit immediately; `_auto_attack_state`
  is cleared.
- `advance(delta)` runs `_update_visibility()` at the end while fog is enabled
  and the match is live (`VisibilityService.update_from_world(self)`); emits
  `visibility_updated(player_id)` only for viewers whose grid revision changed.
- `_tick_units` runs `_tick_auto_attack(units)` after task ticks when
  `auto_attack_enabled`: validates running auto-attacks (drop + walk home when
  displaced > 1.5 m else stop when target died, is no longer hostile, hidden
  by fog, outside 1.5 × vision leash from anchor, or task changed), then idle
  units (`TASK_IDLE`, `AutoAttackRules.can_auto_attack`) acquire nearest
  visible hostile unit inside own vision via the normal `order_attack`.
- Auto state cleared by explicit `request_attack/move/stop/gather/
  assign_build/work_field/build/convert_unit`, channel start, unit death,
  drill consumption and ownership change; `_clear_attackers_of` keeps state so
  the auto-attacker returns to its anchor when its target dies.
- `request_attack` rejects fog-hidden targets with
  `"Target is hidden by fog of war."` (error feedback, false).
- Read-only APIs: `get_visibility_service`, `is_fog_enabled`,
  `is_auto_attack_enabled`, `get_auto_attack_target_id`,
  `is_unit_auto_attacking`, `get_entity_vision_range`,
  `is_position_visible_to`, `is_position_explored_to`, `get_fog_state_at`,
  `is_entity_visible_to(player_id, entity_or_id)`,
  `get_visible_enemy_unit_ids`.
- Integration tests: `tests/integration/test_fog_of_war_world.gd` (8 tests:
  defaults/sanitization, unexplored start/camp light, revision signal,
  move-reveal/dim, enemy hidden until vision, fog off all visible, start
  explored, request_attack guard) and
  `tests/integration/test_auto_attack_world.gd` (8 tests: in-vision acquire/
  damage/kill/return, out-of-vision/worker/zero-damage/channeling exclusions,
  legacy-off, explicit orders, leash drop + return, fog-hidden drop, tie-break
  + warship auto-attack, ownership/death state clearing).

## Known limitations / notes

- Ghost/remembered enemy *buildings* are not drawn over fog; the overlay only
  hides or shows live entities. Neutral resource nodes on the minimap use the
  explored-or-visible rule; selecting explored neutral nodes works, but world
  `is_entity_visible_to` still requires current visibility for enemy entities.
- `fishing_boat` uses the worker vision value (8) rather than the generic
  ship value (11).
- Minimap fog uses the grid's own bounds mapped onto `MAP_RECT`; a grid
  configured with different bounds than `world.get_bounds()` would stretch.
- Auto-attackers whose chase is blocked by an enemy wall switch target to the
  wall inside `_tick_attack_task`, then drop auto state and return home on the
  next tick (wall switching is treated as leaving the unit-only auto target).
- Playable `SkirmishMatch` wiring (fog controller, culling filters, options
  pass-through, pause) is specified copy-paste-ready in
  `docs/integration/vision_fog.md` §2 and awaits HUD 3e; existing
  `test_skirmish_match.gd` entity-picking assertions for the enemy camp must be
  revised for fog-on start (see guide §3).
