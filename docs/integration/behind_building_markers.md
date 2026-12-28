# Behind-building character markers

User request (TR): "binaların arkasında kalan karakterleri görsel olarak işaretle arkasında olduğu belli olsun."
→ Visually mark characters occluded by buildings so it is clear they are behind them.

## Behaviour

- Presentation-only `BehindBuildingMarkerLayer` (`CanvasLayer` index **7**,
  beneath contextual health bars at 8 and HUD at 10) projects every visible
  living **unit** whose camera-to-unit ray is blocked by a visible building
  prism.
- Marker: translucent team-colored ghost silhouette (head + torso + diagonal
  see-through hatch) inside a dotted halo, a ground contact ring and a subtle
  pulse (disabled by reduced-motion), with dark backing stroke, bright rim and
  a gold rim when selected; enemy markers use hostile red; hero units add a
  small crown tick above the head. It is drawn over the 3D building so the
  player can read position/ownership of hidden units without moving camera or
  altering the 3D models.
- Only **visible** units/buildings participate: local fog (`is_entity_visible_to`)
  hides fogged units and fogged buildings; network wrappers only exist for
  visible mirrored entities. Dead entities, unfogged/culled units, buildings
  behind the unit, roofs below the camera ray, and units on screen in front of
  the building are never marked.
- Deterministic stepping: `advance(delta)` does one full pass; auto-process
  throttles to `REFRESH_INTERVAL` (0.05 s). Pause menu hides the layer and
  clears marks; local match end disables it; network match hides it under pause
  / Help / Inspect modals or after match end and advances after wrapper
  positions are synced.
- Works for both local `SkirmishMatch` (`SkirmishWorld.get_selectables()`) and
  `NetworkSkirmishMatch` (`NetworkHudWorld` wrappers + `NetworkMatchPresenter`
  visual roots). Building footprint OBB yaw and visual top are read from the
  entity; completed building heights are cached.

## Files

- `scripts/presentation/skirmish/behind_building_marker_math.gd` — pure
  camera-ray vs rotated building-footprint-prism slab test, silhouette height
  clamp (px) and screen-bounds helper.
- `scripts/presentation/skirmish/behind_building_marker_layer.gd` — world
  collection/visibility/fog filtering, building occluder cache, projection and
  `_draw` ghost marker painting; test getters (`get_marked_ids`, `has_mark`,
  `get_mark_screen_position`, `get_mark_height_px`, `get_mark_color`,
  `is_mark_selected`, `get_occluder_count`, `clear_all`, display/auto-process
  toggles).
- `scripts/presentation/skirmish/skirmish_match.gd` — creates/configures the
  layer with the active world camera provider and pauses/clears it with the
  health bar layer.
- `scripts/presentation/match/network_skirmish_match.gd` +
  `network_entity_view.gd::get_visual_root()` — wired to shared network
  wrappers/presenter.
- `tests/unit/test_behind_building_marker.gd` — 3 tests (ray/prism/rotation/
  height math, metrics/screen bounds, stub layer visibility/fog/selection/
  display/clear behavior).

## Verification (2026-12-28)

- `test_behind_building_marker.gd` — 3/3 PASS (two math expectations fixed and
  rerun alone).
- `test_match_flow_hud.gd` 5/5 + `test_network_skirmish_match.gd` 5/5 PASS
  (scene boot with the layer wired in local/network matches).

## Limits

- Markers are 2D CanvasLayer silhouettes (not per-pixel 3D mesh outlines);
  building occlusion uses footprint OBB + measured visual top (slightly
  conservative for complex roofs). Trees/terrain do not occlude markers (user
  asked specifically about buildings). Network mirrored units have no
  server-side task prediction; marker only depends on camera/positions.
