# HUD building tiles: 3D building renders + name under every tile

Hand-off notes for the follow-up HUD pass on top of pass 3e. Contract:
`docs/HUD_BUILDING_TILES_3D_NAMES_CONTRACT.md`. Feature reference for the menu:
`docs/INTEGRATED_MENU.md`.

User request (TR): "hud içindeki bina simgelerinin altında binanın adını yaz. simge kullanmak
yerine binanın 3d görüntüsünü kullan." -> building tiles in the HUD command menu show the
building's **name directly under the tile render**, and building tiles/headers show an offscreen
**3D render of the building's real placeholder model** instead of the 2D glyph icon.

## 1. Files changed (HUD-owned only)

| File | Change |
|---|---|
| `scripts/presentation/hud/building_thumbnail_cache.gd` | NEW (390 lines) `BuildingThumbnailCache extends Node`: offscreen `SubViewport` render of each building's `PlaceholderModelFactory` model, batched capture, transparent square `ImageTexture` cache per building id, `thumbnail_ready` signal, headless/dummy fallback, pure framing/crop/model-key helpers. |
| `scripts/presentation/skirmish/skirmish_command_menu_tiles.gd` | NEW (261 lines) `SkirmishCommandMenuTiles` static helpers: 72x80 grid tile factory (`TileRender` + `NameLabel` + `CostStrip` + `BadgeLabel` + `MiniBar` + `LockIcon`), single-row cost strip cascade, detail-panel costs, id sanitizer. |
| `scripts/presentation/skirmish/skirmish_command_menu.gd` | 908 lines (was 965): tile size 72x80, grid 164 px, top bar 22, status row 16, content separation 2, panel y margin 4; uses the tile helper module; tile `meta` dict copied verbatim (build/upgrade tiles carry the definition id as `building_id`; drill tiles keep their building entity id) + render texture resolution from the tile's `building_id`/`icon_key`; `get_tile_name_label`, `get_tile_render`, `get_thumbnail_cache`, `set_thumbnail_cache`; building header/status icon uses cached thumbnails; `thumbnail_ready` refreshes header/status/current page. |
| `scripts/presentation/skirmish/skirmish_hud.gd` | Grandfathered size (not increased by a new subsystem): creates/adds the `BuildingThumbnails` cache in `_ready`, binds it to the menu, `get_building_thumbnail_cache()`, `_preload_building_thumbnails()` in `configure(world)`, `"building_id"` key on build tiles, `_building_id_for_display_name()` for the upgrade tile. |
| `tests/unit/test_building_thumbnail_cache.gd` | NEW (5 tests): headless fallback/no viewports, pure model-key/framing/crop/image/model-bounds helpers, deferred batches + cache hit + ready signal, batch cap + blank frame handling, clear/recapture. |
| `tests/unit/test_hud_building_tiles.gd` | NEW (5 tests): names + headless 2D fallback on all 23 build tiles, dimmed/locked/unaffordable names, non-building tiles keep 2D icons + names, building tiles + header swap to 3D thumbnail on `thumbnail_ready`, upgrade tile targets Guard Tower render. |
| `tests/unit/test_skirmish_hud_roster.gd` | Tile geometry assertions updated to 72x80 + `TileRender`/`NameLabel` + `building_id` meta. |
| `tests/integration/test_integrated_command_menu.gd` | `_all_visible_band_controls_inside` asserts 72x80 tiles, render + name label inside the tile, name under render. |
| `tests/integration/test_skirmish_match.gd` | `_assert_square_icon_tile` covers new grid tiles (72x80, `TileRender` texture, `NameLabel`, no `Button.icon`) while keeping the legacy square check for standalone controls (HUD toggle slot); multi-summary tile asserts updated; inline square-tile assertions updated to 72x80. |
| `docs/INTEGRATED_MENU.md` | Layout constants, tile anatomy, thumbnail cache section, API/tests/limitations updated. |
| `docs/integration/hud_building_tiles.md` | This file. |

No world/AI/data/domain/network/animation/entity files were edited by this pass.
`docs/integration/LEAD_CHECKLIST.md` was not touched.

## 2. Tile layout and labels

Menu geometry stays inside the 216 px minimap band (top/bottom aligned with the minimap):

| Constant | Value |
|---|---|
| `TILE_SIZE` | `Vector2(72, 80)` (was 72x72) |
| `TILE_GAP` / `TILE_ROW_GAP` | 5 / 4 |
| `GRID_COLUMNS` x `PAGE_ROWS` | 8 x 2 = 16 tiles per page |
| `GRID_WIDTH` / `GRID_HEIGHT` | 611 / 164 (`2 * 80 + 4`) |
| `TOP_BAR_HEIGHT` / `STATUS_ROW_HEIGHT` | 22 / 16 |
| `CONTENT_SEPARATION` / `PANEL_MARGIN_Y` | 2 / 4 |

Content stack: 22 + 2 + 164 + 2 + 16 = 206 px; with 4 px top/bottom margins the menu minimum is
214 px and it fills the fixed 216 px band (same height as the minimap). Detail panel, list mode
(4 x 32 px rows), pager, tabs, wheel paging and the no-`ScrollContainer` rule are unchanged.

Grid tile anatomy (`button = Tile_<id>`, `custom_minimum_size = 72x80`, `text = ""`, `icon = null`):

| Child | Rect (tile-local) | Purpose |
|---|---|---|
| `TileRender` (`TextureRect`) | x 2..70, y 1..48 (68x47) | Cached 3D building thumbnail, or 2D `SkirmishHudIcons` fallback while pending/headless. `EXPAND_IGNORE_SIZE`, `STRETCH_KEEP_ASPECT_CENTERED`, `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS`, `MOUSE_FILTER_IGNORE`. |
| `NameLabel` (`Label`) | x 1..71, y 48..61 (13 px) | `tile.name` (building `definition.display_name`, or unit/tech/age/spec display name). 9 px Open Sans SemiBold, HUD main text colour, centred, `clip_text` + ellipsis, `MOUSE_FILTER_IGNORE`. |
| `CostStrip` (`HFlowContainer`) | x 2..70, y bottom-16..bottom-2 | Single-row resource icon + number badges; cascade `(icon, font, sep)`: 11/9/2 for 1-2 costs, 9/8/1 for 3 costs (fits every 3-cost building), 7/7/1 for 4 costs, 6/6/1 fallback. Separation is `(n-1) * sep`. |
| `BadgeLabel`, `MiniBar`, `LockIcon` | unchanged overlays | Selected `●`, multi `×N`, progress `%`/`✓`; active progress bar; grey lock on dimmed tiles. |

- Every grid tile (build, upgrade, age, train, research, worker specialize/drill, multi summary)
  gets the `NameLabel` row; list-mode rows (`RowLabel`/`RowIcon`/`KeyCap`) are unchanged.
- Building tiles are identified by an explicit `"building_id"` key in the tile dictionary (build
  tiles set it in `SkirmishHud._make_build_tile`; the upgrade tile resolves its target display
  name via `SkirmishHud._building_id_for_display_name`, e.g. `"Guard Tower"` ->
  `building.guard_tower`). Building tiles prefer the cached 3D thumbnail for that id and fall
  back to `SkirmishHudIcons.get_icon(icon_key)`; non-building tiles always use their 2D icon and
  still show their name row.
- Dimmed/locked/unaffordable tiles keep the existing `modulate = (0.60, 0.63, 0.68, 1.0)` +
  `disabled = true` + `LockIcon` treatment, so the name row dims with the rest of the tile but
  stays opaque and readable (unit-tested with resources drained, an age-locked building and a
  prerequisite-gated building).
- Font fit at 9 px with a 70 px label width: 32 of 34 building names fit; `Dawnspire Sanctum`
  and `Wardengrove Lodge` ellipsize visually (label text keeps the full name; full name stays in
  tooltip, detail panel and header). `Dawnspire Sanctum` renders as `Dawnspire Sa...` at
  1280x720 and 1600x900.
- Building selection header icons (`HeaderIcon`) and the status strip icon use the same
  thumbnail resolution when `icon_key` is a `building.*` id with a registry definition.

## 3. Building thumbnail cache (`BuildingThumbnailCache`)

Presentation-only `Node` service (no gameplay state). Public API:

| Member | Behaviour |
|---|---|
| `signal thumbnail_ready(building_id: StringName)` | Emitted once per captured building when its texture is stored (or failed batches emit nothing). |
| `get_texture(building_id, definition = null) -> Texture2D` | Returns the cached texture, else queues a deferred capture and returns `null` (tile keeps its 2D fallback). `definition` may be a `BuildingDefinition`, a `Dictionary` with `model_key`, or omitted. |
| `preload_building(building_id, definition = null) -> void` | Queues a capture without waiting for a tile; ignored while pending/cached/failed/unavailable. |
| `clear() -> void` | Drops cached textures and pending/failed state and bumps a generation counter; in-flight batches finishing after `clear()` are discarded. |
| `is_available() -> bool` | `render_enabled and is_renderer_available()`; false on headless display server or dummy renderer. |
| `has_texture`, `is_pending`, `get_cached_count`, `get_pending_count` | Cache introspection (also used by tests). |
| `render_enabled: bool` | Client-side opt-out switch. |

Pure static helpers (unit-tested without a renderer):

- `resolve_model_key(building_id, definition)` -> definition/dict `model_key` (falls back to the
  building id) when `PlaceholderModelFactory.is_known_key`, else empty (no capture, no warning).
- `compute_view_basis(yaw_deg, pitch_deg)` -> orthonormal basis with +Z toward the camera, +Y up.
- `compute_framing(bounds, fov_deg, yaw_deg, pitch_deg, fill)` -> focus, camera position, distance
  and camera `Transform3D`; the distance is the smallest value keeping every AABB corner inside
  the square FOV cone scaled by `fill`.
- `compute_crop_layout(used, margin)`, `is_used_rect_valid(used)`, `aabb_corners(box)`,
  `compute_model_bounds(model)`, `texture_from_render(image)`, `capture_viewport_texture(vp)`.

Capture pipeline (rendered clients):

1. First request queues the id; `_run_batch()` pops up to `MAX_BATCH = 8` ids and renders them in
   parallel, each in its own offscreen `SubViewport` (128x128, `transparent_bg = true`,
   `own_world_3d = true`, `UPDATE_ONCE`, MSAA 2X, `gui_disable_input`) parented under the cache.
2. Each viewport builds the real model with `PlaceholderModelFactory.build_model(model_key)`,
   computes its world AABB, adds a `Camera3D` (fov 30, near 0.05, far 240) at the fixed 3/4 view
   (`VIEW_YAW_DEG = 35`, `VIEW_PITCH_DEG = 26`, `FRAME_FILL = 0.88`), a `WorldEnvironment`
   (`BG_CLEAR_COLOR`, ambient colour 0.70/0.76/0.84 at 0.55, filmic tonemap) and three
   shadowless directional lights (key 1.35 warm, fill 0.5 cool, rim 0.35 warm).
3. After two process frames and `RenderingServer.frame_post_draw`, the viewport texture image is
   read as RGBA8, cropped to `get_used_rect()` + 4 px margin, blitted centred into a square
   transparent canvas (no resampling, so no alpha-edge halos), mipmapped and stored as an
   `ImageTexture`. Blank/degenerate frames (< 4 px) are treated as failures.
4. The SubViewport (and its model/camera/lights) is removed and `queue_free()`d immediately after
   pixel read; nothing keeps rendering per frame. One cache entry per building id for the session.

Headless / unavailable fallback: `is_available()` is false when `DisplayServer.get_name() ==
"headless"` or the rendering driver is empty/`dummy`; `get_texture`/`preload_building` return
without creating viewports, queueing work or logging, so tiles show their 2D glyph and the 23
buildable preloads are a no-op in tests.

Preload and refresh: `SkirmishHud.configure(world)` calls `_preload_building_thumbnails()` for
`_resolve_buildable_ids()` (23 buildings at start); `SkirmishCommandMenu.set_thumbnail_cache()`
binds the cache after menu `_ready()`, and `thumbnail_ready` triggers a cheap re-apply of the
header, status strip and current page tiles so the 3D render swaps in without rebuilding tiles.
A page that opens before its captures finish shows 2D fallbacks for at most a few frames.

Measured on the rendered harness (OpenGL Compatibility, AMD RX 7900 XT):

- `thumb_probe.gd` rendering all 34 registered buildings through the cache: 34 captures in
  3 batches, 13 frames, 237 ms wall clock; 0 errors, thumbnails 88-112 px square with
  transparent corners.
- Match harness (`vis_building_tiles.gd`): 23 buildable thumbnails preloaded during match spawn;
  `cached=23 pending=0` when the first HUD interaction ran (~408 ms after spawn including match
  boot), and 0 pending captures on the first build-page open.

## 4. Menu / HUD API additions

- `SkirmishCommandMenu`: `get_tile_name_label(tile_id) -> Label`, `get_tile_render(tile_id) ->
  TextureRect`, `get_thumbnail_cache() -> BuildingThumbnailCache`, `set_thumbnail_cache(cache)`.
  Tile buttons copy the tile `meta` dict verbatim (build/upgrade tiles carry their definition id
  under `building_id`; drill tiles carry the host building entity id under `building_id`) and
  expose `meta["icon_key"]`.
- `SkirmishHud`: `get_building_thumbnail_cache() -> BuildingThumbnailCache` (null before `_ready`).
- `SkirmishCommandMenuTiles`: static `create_tile_button(tile, size)`, `fill_cost_strip`,
  `cost_strip_fits`, `fill_detail_costs`, `sanitize_id` plus the layout/font/colour constants.
- Existing signals, press helpers, tooltips, pager and context rules are unchanged.

## 5. Tests and screenshots

New unit suites:

- `tests/unit/test_building_thumbnail_cache.gd` (5 tests): headless fallback creates no
  viewports/queue; model-key/framing/view-basis/crop/canvas/mipmap/model-bounds pure helpers;
  fake-cache deferred batch -> cache hit -> single `thumbnail_ready`, unknown ids fail fast;
  batch size <= 8, blank frames not cached and not retried; `clear()` cancels pending, discards
  late results and allows recapture.
- `tests/unit/test_hud_building_tiles.gd` (5 tests): all 23 build tiles show their exact
  `definition.display_name` under a non-empty 47 px render slot (2D fallback headless), long
  names untruncated in label data; dimmed/locked/unaffordable tiles keep visible readable names;
  worker spec/drill tiles keep 2D icons, names, no thumbnail requests; building tiles and building
  header swap to 3D thumbnails on `thumbnail_ready` (incl. dimmed prerequisite tile, tab switch
  re-applies cache, no recapture); upgrade tile resolves `building.guard_tower`, shows its 3D
  render and keeps the dimmed `Guard Tower` name.

Updated suites: `tests/unit/test_skirmish_hud_roster.gd`,
`tests/integration/test_integrated_command_menu.gd`,
`tests/integration/test_skirmish_match.gd` (tile geometry, `TileRender`, `NameLabel`).

Screenshots in `/tmp/opencode/hud_building_tiles/` (8 states x 2 resolutions = 16 PNGs at
1600x900 and 1280x720, captured by `/tmp/opencode/vis_building_tiles.gd` on a rendered client):

| State | Shows |
|---|---|
| `worker_build1_{1600,1280}.png` | Worker Build page 1: 16 building tiles with 3D renders + names, 11 dimmed prerequisite/age-locked tiles with lock cues. |
| `worker_build2_{1600,1280}.png` | Build page 2 (7 tiles: Dock, Farm, Field, Hunting Lodge, Grand Armory, Monastery, Dawnspire Sanctum) reached by real mouse wheel over the menu. |
| `worker_build1_dimmed_all_{1600,1280}.png` | Same page with resources drained: all 16 tiles dimmed (lock cues) while names stay legible. |
| `worker_tab_{1600,1280}.png` | Worker tab: 8 specialize/drill 2D icons + names incl. dimmed age-locked drills. |
| `barracks_research_{1600,1280}.png` | Barracks selected: 3D Barracks header icon + Research tiles (2D tech icons + names). |
| `blacksmith_research_{1600,1280}.png` | Blacksmith selected: 3D Blacksmith header icon. |
| `age_card_{1600,1280}.png` | Campfire selected: 3D Campfire header icon, Age tile named `Feudal Age`. |
| `watchtower_upgrade_{1600,1280}.png` | Watchtower selected: Upgrade tile renders the Guard Tower model and is named `Guard Tower` (dimmed). |

Test results and remaining limits are listed in the hand-off report (and rerun with
`TEST_SUITES=<suite> godot --headless --path . --script /tmp/opencode/hud_runner.gd`).

Coordination note (concurrent balance pass): during this pass another owner changed
`data/ages/*.tres` (Feudal Age now 190 wood / 40 stone / 48 s research) and
`data/worker_specializations/*.tres` (specializations now cost resources and have new gather
rates). Older tests that hard-code the previous values (80 wood Feudal Age, 20 s cap, free
specialization, 0.80/1.28 rates) fail on those stale data assumptions even though their HUD/tile
assertions pass: `tests/integration/test_skirmish_hud_pass3b.gd` age-advance/upgrade tests,
`tests/integration/test_integrated_command_menu.gd::test_campfire_age_page_real_click_progress_and_train_queue`,
`tests/integration/test_skirmish_match.gd` food/worker-specialization tests, and the unrelated
`tests/integration/test_nation_world.gd::test_ironvale_ai_builds_forgehold_and_trains_ironbreaker`.
The screenshots and tile checks above were regenerated after those data changes.

## 6. Known limitations

- `Dawnspire Sanctum` and `Wardengrove Lodge` visually ellipsize in the 70 px name row at 9 px
  (full text remains in the label data, tooltip, detail panel and header).
- Thumbnails use neutral studio lighting, not team colours or in-game time-of-day; they are
  session-cached only (no disk cache) and captured once per building id.
- Header icons stretch the square thumbnail into the existing 46x46 icon box with
  `STRETCH_KEEP_ASPECT_CENTERED`; there is no separate header framing.
- On a rendered client the first capture batch (up to 8 SubViewports) runs in the frame the first
  building tiles appear; the HUD mitigates this by preloading the 23 buildable buildings in
  `configure(world)`. Additional (non-buildable) buildings such as upgrade targets capture on
  first demand.
- Headless tests exercise the cache through a fake-cache seam for the "ready" path; actual
  offscreen pixels are verified by the rendered screenshot harness, which is not checked into the
  repository (same convention as earlier HUD passes).
