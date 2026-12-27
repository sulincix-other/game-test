# Integrated Command Menu (HUD pass 3e)

Feature reference for the single, paged in-match command menu that replaces the separate pass-3d
panels (BuildBar, TrainPanel, WorkerPanel, SelectionPanel, ProgressionCard, ResearchOverlay,
floating CombatLogPanel). Contract: `docs/INTEGRATED_MENU_AND_BUILDING_PROGRESSION_CONTRACT.md`.

Follow-up pass (building tiles): tiles are 72x80 with a 3D building render in place of the 2D
building glyph and the building's name written under every tile. See
`docs/integration/hud_building_tiles.md` and section 2.1 below.

## 1. Layout

One `CommandMenu` (`PanelContainer` -> `SkirmishCommandMenu`) is docked in the bottom band to the
right of the minimap, with its top/bottom edges exactly matching the minimap's (216 px at every
resolution; never above the minimap top). All rects are recomputed on viewport/minimap resize by
`SkirmishHud._apply_bottom_band_layout()`:

- `minimap`: 200 x 216 at `(20, viewport.height - 236)` (bottom margin 20).
- `right slot`: 44 px wide at `viewport.width - 20 - 44`; stacks the in-band toggles top-down:
  `CombatLogButton` (log section), `HelpToggleTile` (`?` controls section), `HudToggleTile` (eye).
  `RIGHT_SLOT_WIDTH = 44`, `RIGHT_SLOT_GAP = 8`, `SLOT_BUTTON_GAP = 8`.
- `CommandMenu`: `left = minimap.right + 10`, `right = slot.left - 8`, `top = minimap.top`,
  `bottom = minimap.bottom`, `custom_minimum_size = (right - left, band height)`.
  Resulting sizes: 1600x900 -> 1298 x 216; 1280x720 -> 978 x 216; 1920x1080 -> 1618 x 216.
- Top band: `TitleCard` (20,20) and centred `ResourceBar`. `_apply_top_band_layout()` measures the
  map/nation subtitle and wraps it onto a second line inside the TitleCard whenever it would reach
  the ResourceBar (e.g. 1280x720), so the two never overlap.
- No `ScrollContainer` exists in `scenes/ui/skirmish_hud.tscn` or in the menu scripts. Wheel over
  the menu turns pages and is consumed (camera zoom is not triggered).

`scenes/ui/skirmish_hud.tscn` keeps only: `TitleCard`, `ResourceBar`, `FeedbackToast`, `Minimap`,
`CommandMenu`, `CombatLogButton`, `HelpToggleTile`, `HudToggleTile`, `ResultOverlay`,
`HudHiddenHint`. The `CommandMenu` node script builds all children programmatically.

## 2. Menu structure (`SkirmishCommandMenu`)

```
CommandMenu (PanelContainer, SkirmishCommandMenu)
├── Margin (MarginContainer 10/4/10/4)
│   └── Row (HBox, separation 12)
│       ├── Header (VBox, 214 px wide)
│       │   ├── TopRow: HeaderIcon (46) + Kicker (9 px) / Name (15 px)
│       │   ├── HP bar + HP label (hidden when the entity has no health text)
│       │   ├── HeaderStatus (10 px, first status line, tooltip = full status)
│       │   └── Spacer + FocusButton (40x28, icon)
│       └── Content (VBox, separation 2, expand)
│           ├── TopBar (22 px): icon tabs + spacer + pager (prev, dots, n/N, next)
│           ├── Body (HBox, 164 px):
│           │   ├── TilesGrid (GridContainer 8 cols x 2 rows, 72x80 tiles, 5/4 px gaps, 611 px)
│           │   │   or TextList (VBox, 4 rows of 32 px, list mode)
│           │   └── DetailPanel (wrap labels: title 12, costs flow, state 10, hint 9)
│           └── StatusRow (16 px): status icon + progress bar (150x10) + label (10 px)
```

- `TILE_SIZE = Vector2(72, 80)`, `TILE_GAP = 5`, `TILE_ROW_GAP = 4`, `GRID_COLUMNS = 8`,
  `PAGE_ROWS = 2`, `PAGE_SIZE = 16`, `LIST_PAGE_SIZE = 4`, `LIST_ROW_HEIGHT = 32`,
  `GRID_WIDTH = 611`, `GRID_HEIGHT = 164`, `TOP_BAR_HEIGHT = 22`, `STATUS_ROW_HEIGHT = 16`,
  `CONTENT_SEPARATION = 2`, `PANEL_MARGIN_Y = 4`. Content stack is 22 + 2 + 164 + 2 + 16 = 206
  px, plus 8 px margins = 214 px minimum inside the fixed 216 px band.
- Tile anatomy (`Tile_<id>`, 72x80, `Button.icon = null`, `Button.text = ""`):
  - `TileRender` (`TextureRect`, 68x47 at top, `EXPAND_IGNORE_SIZE`, `KEEP_ASPECT_CENTERED`,
    linear+mipmaps, mouse ignore): cached 3D building thumbnail for building tiles, otherwise the
    2D `SkirmishHudIcons` glyph. 2D fallback is used while a capture is pending and in
    headless/dummy renderers.
  - `NameLabel` (`Label`, 70x13 directly under the render, 9 px, centred, clip + ellipsis):
    `tile.name` - building `definition.display_name` (e.g. `Barracks`, `Resource Camp`), or the
    unit/tech/age/spec name on non-building tiles. Long building names (`Dawnspire Sanctum`,
    `Wardengrove Lodge`) ellipsize visually; full name stays in tooltip/detail/header.
  - `CostStrip` (`HFlowContainer`, bottom): resource-icon + number mini-badges in one row using
    the widest style of `(icon px, font px, sep px)` that fits 68 px: 11/9/2 (1-2 costs), 9/8/1
    (3 costs), 7/7/1 (4 costs), 6/6/1 fallback; separation is `(n-1) * sep`.
  - Overlays: `BadgeLabel` (`●` placing, `×N` multi count, `38%` progress, `✓` researched,
    `MAX`), `MiniBar` profile bar, grey `LockIcon` on dimmed tiles.
- Tiles carry no paragraph text; cost/description/block reason live in the tooltip built by
  `SkirmishHudFormat.format_tile_tooltip` (which still starts with the display name).
- Tile geometry/visual construction lives in `SkirmishCommandMenuTiles`
  (`skirmish_command_menu_tiles.gd`) so `skirmish_command_menu.gd` stays under the 1000-line
  budget.
- State strip `state_text` is a short label (<= ~24 chars) in the detail panel and status strip:
  `Need 80 wood`, `Requires Feudal Age`, `Requires Barracks, Blacksmith`, `Population cap
  reached`, `Queue full`, `Researching 38% · 8s`, `Advancing 49% · 8s`, `Ready: Feudal Age`,
  `Placing — click to cancel`, `Click to place`, `Drill at Barracks (7.2s)`.
- Pager: `‹` / dots / `n/N` / `›`, clamp at ends (prev disabled on page 1, next disabled on last
  page). Hidden for identity cards with no tabs and a single page. Page index resets on context or
  tab change but is preserved across affordability refreshes; it clamps when the page count drops.
- `DetailPanel` labels wrap (`AUTOWRAP_WORD_SMART`, max 2/2/3 lines) and the cost row is an
  `HFlowContainer`, so the panel stays readable at 1280x720 (113 px wide) without clipping.
- Tabs are 32x22 icon buttons (`Tab_<id>`) with tooltips; the active tab uses the brass/gold style.
  Tabs appear only when the context has more than one section (Build+Worker, Train+Research,
  Train+Research+Age, etc.).
- Styles live in `SkirmishCommandMenuStyles.build()` (`skirmish_command_menu_styles.gd`).

### 2.1 Building 3D thumbnails

`BuildingThumbnailCache` (`scripts/presentation/hud/building_thumbnail_cache.gd`, a `Node` child
of the HUD named `BuildingThumbnails`, exposed by `SkirmishHud.get_building_thumbnail_cache()`
and bound to the menu via `SkirmishCommandMenu.set_thumbnail_cache(cache)`) renders each
building's real `PlaceholderModelFactory` model offscreen and caches a transparent 128-class
square `ImageTexture` per building id:

- Capture: batched (`MAX_BATCH = 8`) offscreen `SubViewport`s (128x128, `transparent_bg`,
  `own_world_3d`, `UPDATE_ONCE`, MSAA 2X), fixed 3/4 view (yaw 35, pitch 26, fov 30, fill 0.88)
  framed from the model AABB, neutral ambient + key/fill/rim lights, read after
  `RenderingServer.frame_post_draw`, cropped to the used rect + 4 px margin into a square
  transparent canvas, mipmapped, viewport/model freed immediately.
- API: `get_texture(building_id, definition = null)`, `preload_building`,
  `clear`, `is_available`, `has_texture`, `is_pending`, `get_cached_count`,
  `get_pending_count`, signal `thumbnail_ready(building_id)`; pure helpers
  `resolve_model_key`, `compute_view_basis`, `compute_framing`, `compute_crop_layout`,
  `is_used_rect_valid`, `compute_model_bounds`, `aabb_corners`, `texture_from_render`.
- Headless / dummy renderer / `render_enabled = false`: `is_available()` is false,
  `get_texture` returns null without creating viewports or logging, and tiles keep the 2D
  `SkirmishHudIcons` building glyph.
- Wiring: building tiles carry `"building_id"` and resolve `cache.get_texture(...)` before the
  2D fallback; the upgrade tile maps its target display name to a building id
  (`SkirmishHud._building_id_for_display_name`, e.g. `Guard Tower` -> `building.guard_tower`);
  building header/status icons (`icon_key` = `building.*`) use the same cache.
  `SkirmishHud.configure(world)` preloads the 23 buildable buildings; `thumbnail_ready`
  re-applies the header, status strip and current page tiles so renders swap in without a tile
  rebuild. Non-building tiles (units, drills, specs, techs, ages, multi summaries) always keep
  their 2D icon and still show the name row.

Full details, measurements and limitations: `docs/integration/hud_building_tiles.md`.

## 3. Paging and wheel

- `turn_page(delta)` clamps to `[0, page_count - 1]`; `set_view()` clamps the current index after
  the page count changes; `select_tab()` / context change resets to page 0.
- Wheel over any visible menu control switches page: `SkirmishHud._input` checks
  `_is_event_over_visible_card` and calls `menu.turn_page(-1/+1)`, then marks the event handled.
  Camera zoom does not receive the wheel event.
- The combat log and controls sections use list mode (4 rows per page). Log is newest-first
  (`log:0` newest); Esc closes the log via `SkirmishMatch._unhandled_input` ->
  `SkirmishHud.close_secondary_panel()` (returns `true` only when the log was open; a second Esc
  opens pause). Controls stay open until toggled with the `?` button.

## 4. Dynamic selection contexts

`SkirmishMatch._apply_selection_context()` builds a context dictionary for the current selection;
`SkirmishHud.set_selection_context(context)` stores it and `_resolve_context()` maps it to a menu
context. Empty selection hides the menu (`is_command_menu_visible() == false`).

| Selection | Kicker / tabs | Content |
|---|---|---|
| None (and overlay closed) | menu hidden | - |
| Own worker (or mixed selection containing an own worker) | `Your Worker`; tabs `build`, `worker` | Build: real pageable tiles from `world.get_buildable_building_ids_for_player(1)` (22 shared + own nation unique; 23 with Field for baseline nations); click starts placement (selected tile stays bright and clicking again cancels). Worker: specialization tiles (cost badges when the specialization definition has a cost) + Barracks drill tiles from the worker snapshot. |
| Own constructed building | `Your Building`; tabs only as applicable: `train` (if it trains), `research` (only techs from `world.get_technologies_for_building(building_id)`), `age` (only when `world.get_age_host_building_id(1) == building_id`, i.e. Campfire; `age:max` badge at final age), `upgrade` (if an upgrade option exists) | Train: unit tiles, queue count/progress on tile + strip. Research: host building's techs with researched `✓`, active progress bar + %, available, or dim. Age: next-age tile with cost badges, `Ready: <Age>`, `Advancing NN% · Ns`, or short block reason. Upgrade: icon + cost + `Requires a later age` when locked. |
| Own building under construction | `Your Building`; no tabs | identity card + build progress rows/bar (`Under construction`). |
| Own unit / hero | `Your Unit`; no tabs | identity card: header icon/name/HP/status + body rows for remaining status lines (e.g. `Counter with: Archer`), focus button. |
| Own multi-selection (no worker) | `Your Units`; no tabs | paged `multi:N` icon+count tiles (`×N` badge, overflow `+K more` beyond 16), detail `N selected`, header `N units · <composition>`. |
| Own building with no action tabs (e.g. Field) | `Your Building`; no tabs | identity card; Field status row `Field: 150/150 food · Right-click with Workers to tend`. |
| Enemy unit / building | `Enemy Unit` / `Enemy Building`; no tabs | identity card only (HP/status, e.g. `Trains: Worker`, `Counter with: Catapult`); no foreign action tiles. |
| Resource node | `Resource Node`; no tabs | identity card (remaining amount, e.g. `Sheep deposit · 110 / 110 remaining`). |
| Combat log / Controls section | overrides the whole menu | list rows, pager, own header (`Combat Log` / `Controls`); closing restores the selection view. |

Tabs never show tiles from another context: Research only lists techs whose host is the selected
building (`get_technologies_for_building`), Age only appears on the age host building
(`get_age_host_building_id`), and Train filters to units the building can train while keeping
age-locked units visible-but-dimmed (nation-unique units of the other nation are filtered out via
`NationRegistry.get_item_owner_nation` + `world.get_player_nation_id(1)`).

## 5. Dimmed-but-visible rule (addendum)

Every option tile stays in its page but is **dimmed, disabled and non-clickable** when it cannot
be used right now:

- Visual: `button.disabled = true`, `modulate = (0.60, 0.63, 0.68, 1.0)`, grey `LockIcon`
  visible. The render/icon, name row and cost badges remain legible (alpha 1.0; dimming comes
  from the tile modulate only). Selected build tile and active/researched tiles stay bright.
  Researched = green `✓` tile; active = green border + `%` badge + progress bar.
- Clicking/pressing a dimmed tile (`_on_tile_button_pressed`, `press_*` helpers, real GUI clicks)
  emits nothing and starts no placement.
- Tooltip carries the short block reason plus the normal name/cost/description and optional role
  summary (`get_building_role_summary`).
- State refreshes on every HUD refresh, so a tile brightens as soon as resources arrive or the
  requirement is met, and dims again when spent.
- Block text sources: `_not_enough_text` -> `Need 80 wood`; `_unlock_block_text` -> `Requires
  Feudal Age` (via `get_unlocking_age_definition`); build prerequisites -> `Requires Resource
  Camp, Barracks`; train -> cost / `Population cap reached` / `Queue full` / unlock age; research
  -> cost / `Requires <prereq>` / `Requires <host>` / `Research in progress` / unlock age; age ->
  cost / `Requires Barracks, Blacksmith` / missing Campfire / `Advancing`; upgrade -> cost /
  `Requires a later age`; worker specialize/drill -> cost / unlock age (age-locked drills show
  the lock and ignore clicks).

Build tiles use the authoritative world gate first: `world.can_build_building(1, id, true)` via
`_world_call` -> `{ok, reason, missing_prerequisites}` with reasons `match_over`,
`unknown_building`, `not_buildable`, `age_locked`, `nation_locked`, `missing_prerequisite`,
`not_enough_resources`. While that method is absent the HUD falls back to
`definition.prerequisite_buildings` compared against constructed `world.get_buildings(1)` plus a
local affordability check. `get_building_role_summary` and `get_missing_prerequisites` are also
preferred via `_world_call` with definition fallbacks.

## 6. Public API

`SkirmishHud` keeps its signals: `build_button_pressed`, `train_button_pressed`,
`drill_button_pressed`, `specialize_button_pressed`, `focus_button_pressed`,
`hud_visibility_changed`, `hud_toggle_button_pressed`, `research_requested`,
`age_advance_requested`, `upgrade_requested`, `research_panel_toggled`, `combat_log_toggled`.
Building-tiles pass additions: `SkirmishHud.get_building_thumbnail_cache()`;
`SkirmishCommandMenu.get_tile_name_label(tile_id)`, `get_tile_render(tile_id)`,
`get_thumbnail_cache()`, `set_thumbnail_cache(cache)`; tile buttons expose
the tile `meta` dict verbatim (building tiles carry their definition id under `building_id`;
drill tiles carry the host building entity id under `building_id`; other tiles have no
`building_id` meta).
Legacy helpers kept where meaningful: `set_selection_context`, `set_selection_summary` /
`clear_selection_summary`, `set_selection_chips`, `get_command_menu`, `is_command_menu_visible`,
`is_build_bar_visible`, `get_build_button_ids` / `get_build_button` / `press_build_button` /
`get_build_button_text`, `get_train_button_text`, `press_train_button`, `press_specialize_button`,
`press_drill_button`, `get_tile_button`, `get_tile_tooltip`, `press_focus_button`,
`press_upgrade_button`, `is_controls_card_visible`, `close_secondary_panel`, result APIs.
`get_age_button_text()` was removed in favour of `current_age_button_text()`. Scroll accessors are
gone (there are no scroll containers).

`SkirmishCommandMenu` exposes: `set_view`, `get_view`, `get_page`, `get_page_count`,
`get_active_tab`, `get_context`, `turn_page`, `get_tile_button`, `get_tile_ids`,
`get_all_tile_ids` (all pages), `get_tile_tooltip`, `get_tile_data`, `get_tab_button`,
`get_tab_ids`, pager accessors (`get_pager_prev_button`, `get_pager_next_button`,
`get_pager_label`, `get_page_dots`), header accessors (`get_header_icon`,
`get_header_kicker_label`, `get_header_name_label`, `get_header_hp_bar`,
`get_header_hp_label`, `get_header_status_label`, `get_focus_button`), body accessors
(`get_tiles_grid`, `get_text_list`, `get_detail_panel`, `get_detail_title_label`,
`get_detail_state_label`, `get_detail_hint_label`), and status accessors (`get_status_icon`,
`get_status_progress_bar`, `get_status_label`, `is_list_mode`).

## 7. Tests and screenshots

- `tests/unit/test_building_thumbnail_cache.gd` (5 tests) - headless fallback, pure framing/crop/
  model helpers, deferred batch + cache hit + `thumbnail_ready`, batch cap/blank frames,
  `clear()`/recapture.
- `tests/unit/test_hud_building_tiles.gd` (5 tests) - name row under every build tile (headless
  2D fallback), dimmed/locked/unaffordable names readable, non-building tiles keep 2D icons +
  names, building tiles/header swap to 3D thumbnails on `thumbnail_ready`, upgrade tile resolves
  `Guard Tower` render + name.
- `tests/unit/test_skirmish_hud_visibility.gd` (10 tests) - empty/hidden, legacy card, worker
  tabs, dim/click-ignored/brighten, log section, result overlay.
- `tests/unit/test_skirmish_hud_pass3b.gd` (3) - card body rows, header truncation, counter hints.
- `tests/unit/test_skirmish_hud_roster.gd` (5) - build roster paging, no foreign tiles, dimming,
  prerequisite gate (fake world gate + live brighten), age-locked tiles, nation train filter.
- `tests/integration/test_skirmish_hud_pass3b.gd` (7) - HUD wiring and progress.
- `tests/integration/test_skirmish_hud_contextual.gd` (3) - selection context switching,
  construction/upgrade/research/age snapshots, band layout + wheel paging at 1600x900 and
  1280x720.
- `tests/integration/test_integrated_command_menu.gd` (5) - real `SkirmishMatch`: band geometry
  at both resolutions, context switching, real GUI clicks on pager/tabs/build/specialize, dimmed
  prerequisite click ignored, host-building research/age progress and completion, log paging.
- `tests/integration/test_qa_hud_real_clicks.gd` (3) - real input clicks on HUD tiles.
- `tests/integration/test_skirmish_match.gd` (23) - shared match suite incl. HUD assertions, drill
  age-lock dimming, nation wiring.
- Screenshots (pass 3e): `/tmp/opencode/hud_pass3e/` (21 states x 2 resolutions = 42 PNGs at
  1600x900 and 1280x720), captured by `/tmp/opencode/vis_pass3e.gd`.
- Screenshots (building tiles pass): `/tmp/opencode/hud_building_tiles/` (8 states x 2
  resolutions = 16 PNGs: worker_build1, worker_build2, worker_build1_dimmed_all, worker_tab,
  barracks_research, blacksmith_research, age_card, watchtower_upgrade), captured by
  `/tmp/opencode/vis_building_tiles.gd`; see `docs/integration/hud_building_tiles.md` section 5.

## 8. Known limitations

- Combat log text is produced by `CombatLogProvider` and may contain raw ids (e.g.
  `building.watchtower`); the HUD renders it verbatim.
- Identity cards for single-line statuses (e.g. `Idle`, `Infantry · Ready`) show the same short
  line in the header status and as the single body row; multi-line cards skip the duplicate line.
- Multi-selection header composition truncates with an ellipsis when the list is long (full text
  is in the header name tooltip).
- Tile cost numbers for 3-cost items use 9 px glyphs / 8 px digits and for 4-cost items 7/7 px to
  stay on one row inside the 68 px strip.
- Building name rows are 9 px; `Dawnspire Sanctum` and `Wardengrove Lodge` visually ellipsize
  (`Dawnspire Sa...`) while the full name stays in tooltip/detail/header.
- 3D building thumbnails are neutral-lit offscreen renders cached per session (no disk cache);
  headless/dummy renderers fall back to the 2D building glyph. See
  `docs/integration/hud_building_tiles.md` section 6.
