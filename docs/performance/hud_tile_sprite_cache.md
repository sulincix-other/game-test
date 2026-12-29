# HUD 3D Tile → Dynamic In-Memory Sprite Cache

**Revision:** dynamic HUD icon rendering wave (uncommitted subagent work)
**Scope:** `scripts/presentation/hud/building_thumbnail_cache.gd`,
`scripts/presentation/hud/icon_thumbnail_cache.gd`,
`scripts/presentation/hud/hud_icon_prewarm.gd`,
`scripts/presentation/skirmish/hud3_setup.gd`,
`scripts/presentation/ui/loading_screen.gd` (icon-prewarm hook only),
`tools/prerender_hud_icons.gd`.

## Goal

Keep HUD command-menu tiles on crisp rendered 3D sprites without shipping any
pre-rendered PNGs in the game package or persisting generated sprites to
`user://`. Rendered clients now render every icon tile dynamically at game
opening into a process-wide in-memory sprite cache; headless/dummy clients
create nothing and tiles keep their 2D vector glyph fallback.

## Removed embedded assets

- Deleted **202 shipped 160 px PNGs + 202 `.png.import` files** (404 tracked
  files, **1,671,487 raw bytes**: 1,454,111 PNG + 217,376 import).
- Removed the `res://` pre-rendered icon fast path (`ResourceLoader`, PNG-path
  lookup) and the `user://` disk sprite cache (read/write/fingerprint directory
  helpers).
- `IconThumbnailCache.has_prerendered()` / `prerendered_path()` remain only as
  API-compatibility stubs returning `false` / `""`; no icon asset path exists
  in runtime scripts, tools or this document.
- `tools/prerender_hud_icons.gd` is now a memory-only diagnostic (no files
  written).

## Cache design

1. **Process-wide in-memory 2D sprite cache:** `BuildingThumbnailCache._shared_sprites`
   (static `Dictionary`) keyed by `"<tag>|<key>"` (`building` = 128 px base,
   `icon` = 160 px `IconThumbnailCache`). Every cache instance (HUD, menus,
   inspect overlay, later matches, startup prewarm) shares the same
   `Texture2D` instances. Helpers: `get_shared_sprite_count(tag)`,
   `clear_shared_sprites(tag)`, `has_shared_sprite(tag, key)`,
   `is_shared_sprite_inflight(tag, key)`.
2. **Global in-flight dedupe / waiting:** `BuildingThumbnailCache._inflight_owners`
   (static, shared key → `WeakRef` owner) claims a capture before any
   SubViewport is created. A second cache requesting the same key:
   - returns the shared texture immediately if ready,
   - otherwise joins as a waiter (`get_texture`) and receives the texture plus
     `thumbnail_ready` when the owner finishes (or takes over if the owner is
     cleared/freed),
   - or (`preload_building`) only prioritizes the key in the owner's queue
     without creating duplicate 3D work or extra pending waiters.
   Live instances are tracked with weak refs and filtered by cache tag so
   128 px building sprites and 160 px icon sprites never mix.
3. **Lookup order:** instance `_cache` → shared memory cache → deferred
   offscreen 3D capture queue (or foreign in-flight waiter). No disk/ResourceLoader
   lookup anywhere.
4. **Captures:** same framing/lighting/crop/visual look as before (`SubViewport`,
   transparent background, FOV 30°, yaw/pitch/fill per category, 3-key lights +
   filmic ambient environment, alpha crop with 4 px margin, mipmapped RGBA8
   `ImageTexture`). Every SubViewport/model is removed and freed right after
   pixels are read; active viewports are also freed on `clear()`/`_exit_tree()`.
5. **`clear()` semantics:** clears only the instance `_cache`, `_failed`,
   pending queue, claimed captures (waiters are re-dispatched) and in-flight
   batches. Shared sprites deliberately survive `clear()` and `_exit_tree()`
   so reopening a menu/HUD or starting another match never re-renders a tile.
   `clear_shared_sprites()` is the explicit test/tool reset.
6. **Headless/dummy contract preserved:** when `DisplayServer` is headless,
   driver is `dummy`, or `render_enabled == false`, `is_available()` is false;
   `get_texture`/`preload_building` return without touching shared cache,
   creating viewports, reading files or logging; tiles use 2D vector glyphs.

## Startup prewarm (`HudIconPrewarm`)

- `LoadingScreen._ready()` defers `_start_icon_prewarm()` on non-headless
  clients only (existing ShaderWarmup / WebglDebugProbe / graphics-quality
  behavior unchanged). Headless/dedicated runs never create the node.
- `HudIconPrewarm` lives under the persistent `LoadingScreen` autoload
  (`PROCESS_MODE_ALWAYS`) so it survives scene changes and match loading, and
  stops/frees cleanly with the autoload on exit.
- It waits 2 idle frames before starting (does not block main-menu boot), then
  resolves all `IconThumbnailCache.collect_icon_keys()` (**209 keys**, **202**
  with a 3D source including `building.wooden_bridge` via `WoodenBridgeModel`,
  7 unsupported keys skipped), claims them in one batch queue and renders
  incrementally: **batch size 4**, **1 extra frame gap between batches**. This
  keeps menu frames responsive and is safe on software/WebGL SwiftShader
  renderers; HUD tiles show 2D vector icons until each sprite arrives.
- HUD `hud3_setup.preload_building_thumbnails()` prioritizes buildable
  buildings in any in-flight prewarm queue (`prioritize_shared_keys` /
  `prioritize_keys`), then iterates all dynamic icon keys and buildable
  buildings through `preload_building()`: already-shared sprites are adopted
  instantly, captures owned by prewarm are joined without duplicating work, and
  if no prewarm is active (e.g. a standalone HUD test/probe) the HUD cache
  renders keys itself in the background with the same shared registry.

## Verification (exact commands / results)

- **Headless probe** (`/tmp/opencode/hud_probe_headless.gd`, headless):
  `keys=209 renderable=202 failures=0`; `get_texture(building.wooden_bridge)`
  null, cached 0, pending 0, viewport children 0, shared cache 0; no new
  `user://` disk writes; `has_prerendered=false`, `prerendered_path=""`.
- **X11 prewarm probe** (`/tmp/opencode/hud_prewarm_probe.gd`,
  `DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority`, llvmpipe OpenGL 4.6):
  - `MID_PRELOAD keys=209 elapsed_ms=2 hud_pending=0 hud_cached=12 hud_viewports=0`
    (second cache requesting keys mid-prewarm queued no duplicate captures).
  - `PREWARM_DONE elapsed_ms=1692 frames=151 total=209 renderable=202 skipped=7
    cached=202 failed=0 pending=0 shared=202 max_viewports=4 max_frame_ms=150.5
    prewarm_viewports=0` (runs ranged 1692–2007 ms on llvmpipe).
  - `BRIDGE tex=():<ImageTexture#…> is_texture2d=true is_image=true width=145
    height=145 pending=0 viewports=0` (non-null mipmapped 2D `ImageTexture`,
    no `CompressedTexture2D` PNG).
  - `FRESH_CACHE elapsed_ms=10 ok=202 bad=0 mismatch=0 pending=0 viewports=0
    shared=202`; repeated/other-cache requests return the same texture instance
    ids with zero viewports; `clear()` keeps shared 202 and returns the same
    bridge instance immediately.
  - `PREWARM_PROBE failures=0`.
- **Cancel/free probe** (`/tmp/opencode/hud_prewarm_cancel_probe.gd`, X11):
  freed `HudIconPrewarm` mid-flight (shared=12); waiter took over in 1 frame,
  `final_tex` non-null `ImageTexture`, `shared_after=13`, waiter pending 0,
  waiter viewports 0, no errors.
- **Memory-only diagnostic tool** (X11):
  `... --script res://tools/prerender_hud_icons.gd` →
  `DIAGNOSTIC_DONE rendered=202 skipped=7 failed=0 shared=202 bridge_ok=true
  elapsed_ms=1632`;
  `... -- --only=building.wooden_bridge` →
  `DIAGNOSTIC_DONE rendered=1 skipped=0 failed=0 shared=1 bridge_ok=true`.
- **HUD visual probe** (`/tmp/opencode/hud_visual_probe.gd`, X11 1600×900,
  screenshot `/tmp/opencode/hud_dynamic_icons_shot.png`): worker build command
  menu visible with 28 tiles; 18 visible tile `TileRender` textures all
  `ImageTexture` (e.g. `building.town_center` 129×129); HUD cache cached 202,
  pending 0, viewports 0; prewarm complete 202, failed 0; HUD bridge sprite
  non-null. Screenshot inspected: Town Center, Campfire, House, Resource Camp,
  Barracks, Archery Range, Stable, Workshop, Watchtower, Blacksmith, Healing
  Shrine, walls, Market, Tavern and Plant tiles show rendered 3D sprites.
  In an earlier run where match load raced ahead of the 2-frame prewarm delay,
  the HUD cache itself rendered all 202 keys once and prewarm adopted the shared
  result — still zero duplicate captures.
- **Project launch smoke** (X11, `--quit-after 90`): no errors/warnings from
  icon prewarm.
- **Content validation:** `timeout 120 ... --headless --path . --script
  res://tools/run_content_validation.gd` → `RESULT: PASSED (0 error(s),
  0 warning(s))`.
- **Targeted hygiene:** `SUITES="res://tests/unit/test_code_hygiene.gd" ...`
  → `SUITES: 4 tests, 0 failed` (no `print`/TODO/FIXME/HACK; all scripts under
  1000 lines: 859 / 245 / 135).
- **Asset audit:** former icon directory has 0 PNG / 0 import files remaining;
  404 deletions visible in `git status`.

## Visual / performance notes

- Same fixed 3/4 camera, FOV 30°, 3 directional lights, transparent background,
  filmic ambient environment and alpha crop/margin as the previous runtime
  captures, so dynamic sprites are visually consistent across categories.
- On Xvfb llvmpipe all 202 icons finish in ~1.8–2.0 s wall time (151 process
  frames at 4 icons/batch + 1 frame gap); worst observed single-frame delta
  167.8 ms. Startup prewarm waits 2 frames after `LoadingScreen._ready()` so
  main-menu boot/paint is not blocked.
- Memory is bounded to the shared sprite set (202 cropped mipmapped 160 px
  `ImageTexture`s max ~14–28 MB worst case) and temporary SubViewport/model
  nodes are freed each batch (0 retained children after batch).

## Risks / limitations

- Every session re-renders the 202 icon sprites once (by design, memory-only).
  On software/WebGL SwiftShader renderers this background work is slower; batch
  size/frame gap live in `HudIconPrewarm` if tuning is needed. Tiles use 2D
  vector fallback until ready.
- No persistent cache means model/geometry changes are reflected automatically
  on the next session (no version fingerprint invalidation needed). A legacy
  `user://hud_icon_sprites/` directory from the previous build is ignored and
  never read or written; it is not auto-deleted.
- Shared cache is per-process; tests/tools that need fresh capture behavior
  should call `BuildingThumbnailCache.clear_shared_sprites(tag)`.
- Full WebGL benchmark and export/PCK size measurement were not run in this
  subagent (parent runs final Web/Linux export after integration); removed raw
  asset bytes are listed above.
- No commit/push performed; unrelated concurrent work left untouched.
