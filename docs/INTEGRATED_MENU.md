# Integrated Command Menu (HUD pass 3e)

Feature reference for the single, paged in-match command menu that replaces the separate pass-3d
panels (BuildBar, TrainPanel, WorkerPanel, SelectionPanel, ProgressionCard, ResearchOverlay,
floating CombatLogPanel). Contract: `docs/INTEGRATED_MENU_AND_BUILDING_PROGRESSION_CONTRACT.md`.

Follow-up pass (building tiles): tiles are 72x80 with a 3D building render in place of the 2D
building glyph and the building's name written under every tile. See
`docs/integration/hud_building_tiles.md` and section 2.1 below.

Follow-up pass (all-3D icons + premium upgrade tile): every grid tile category now uses a cached
3D thumbnail (buildings, units, worker specs, tech/research, ages, upgrade target, multi selection)
and the upgrade tile has a warm gold frame, corner brackets, chevron badge, `UPGRADE` tag and a
larger render slot. See `docs/integration/all_3d_icons.md` and section 2.1 below.

Follow-up pass (Town Center + Campfire outpost): `building.town_center` is now the settlement root
and heads the Build page (3D keep thumbnail, 350w 120s, lock dims until affordable); `building.campfire`
is the second tile (50w rest/heal outpost, requires Town Center, no train/drop-off/age tabs). The
Age tab and HUD age host now resolve to Town Center; the Campfire selection card shows `Heals 3/s`
with a warm orange ground aura. See `docs/integration/town_center_and_campfire.md`.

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
    linear+mipmaps, mouse ignore): cached 3D thumbnail for every tile category (building/unit
    models or procedural icon props); 2D `SkirmishHudIcons` glyph while a capture is pending and
    in headless/dummy renderers. Upgrade tiles use a taller 68x50 slot.
  - `NameLabel` (`Label`, 70x13 directly under the render, 9 px, centred, clip + ellipsis):
    `tile.name` - building `definition.display_name` (e.g. `Barracks`, `Resource Camp`), or the
    unit/tech/age/spec name on non-building tiles. Long building names (`Dawnspire Sanctum`,
    `Wardengrove Lodge`) ellipsize visually; full name stays in tooltip/detail/header.
  - `CostStrip` (`HFlowContainer`, bottom): resource-icon + number mini-badges in one row using
    the widest style of `(icon px, font px, sep px)` that fits 68 px: 11/9/2 (1-2 costs), 9/8/1
    (3 costs), 7/7/1 (4 costs), 6/6/1 fallback; separation is `(n-1) * sep`.
  - Overlays: `BadgeLabel` (`●` placing, `×N` multi count, `38%` progress, `✓` researched,
    `MAX`), `MiniBar` profile bar, grey `LockIcon` on dimmed tiles.
  - Upgrade tile (`action == "upgrade"` / `id == "upgrade"`): same 72x80 footprint with a 68x50
    render slot, a 70x12 `NameLabel` at y 50..62, plus `UpgradeAura` (warm radial glow),
    `UpgradeDecor` (drawn gold frame, corner brackets, top `UPGRADE` pill, chevron badge),
    `UpgradeTag` (`UPGRADE` label) and `CostBacking`. Styles come from
    `SkirmishCommandMenuTiles.upgrade_styleboxes()` (gold/amber border + glow; green for
    active/researched/disabled variants). While a state badge (`62%`, `✓`) is shown the tag pill
    hides so text never overlaps.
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

### 2.1 3D icon thumbnails (all tile categories)

`IconThumbnailCache` (`scripts/presentation/hud/icon_thumbnail_cache.gd`, `extends
BuildingThumbnailCache`; HUD child `IconThumbnails`, exposed by
`SkirmishHud.get_building_thumbnail_cache()` and bound via
`SkirmishCommandMenu.set_thumbnail_cache(cache)`) renders every command-menu icon category
offscreen and caches a transparent square `ImageTexture` per icon key:

- Sources (`IconThumbnailCache.resolve_icon_spec(key, definition)`): `building.*` structure
  models, `unit.*`/`hero.*` character models (definition `model_key` first), `resource.*` real
  world resource models when present, and procedural props from `IconPropFactory` /
  `IconPropEmblemFactory` for worker specs (`worker.*` = real worker model + tool accent),
  all 20 `tech.*`, 4 `age.*`, 15 `action.*`, 3 `stance.*` and abstract resource keys. Unknown
  top-level keys return `{}` and keep the 2D icon.
- Capture: batched (`MAX_BATCH = 8`) 160x160 `SubViewport`s (`transparent_bg`, `own_world_3d`,
  `UPDATE_ONCE`, MSAA 2X), category framing (building yaw 35/pitch 25/fill 0.92; unit 28/18/0.94;
  prop 32/22/0.90), fov 30, neutral ambient + key/fill/rim lights, read after
  `RenderingServer.frame_post_draw`, cropped to used rect + 4 px margin, mipmapped, viewport and
  model freed immediately.
- Base `BuildingThumbnailCache` keeps its public API, static helpers (`resolve_model_key`,
  `compute_view_basis`, `compute_framing`, `compute_crop_layout`, `is_used_rect_valid`,
  `compute_model_bounds`, `aabb_corners`, `texture_from_render`), 128 px default and rejects
  non-`building.*` keys; new virtual seams `_resolve_spec`, `_build_model`, `_thumbnail_size`,
  `_view_params`, `_viewport_node_name` let the subclass generalize it.
- API: `get_texture(icon_key, definition = null)`, `preload_building`, `clear`, `is_available`,
  `has_texture`, `is_pending`, `get_cached_count`, `get_pending_count`, signal
  `thumbnail_ready(icon_key)`.
- Headless / dummy renderer / `render_enabled = false`: `is_available()` is false,
  `get_texture` returns null without creating viewports or logging, and every tile keeps the 2D
  `SkirmishHudIcons` glyph.
- Wiring: `_tile_render_texture(tile)` resolves the tile's `building_id` meta (build/upgrade)
  else its `icon_key`; `_resolve_icon_texture(key)` does the same for header, status and list-row
  (`RowIcon`) icons. The upgrade tile maps its target display name to a building id
  (`SkirmishHud._building_id_for_display_name`, e.g. `Guard Tower` -> `building.guard_tower`).
  `SkirmishHud.configure(world)` preloads the 23 buildable buildings; `thumbnail_ready`
  re-applies header, status strip and current page tiles/rows so renders swap in without a tile
  rebuild. Micro-glyphs (cost strip, 16 px tab icons, pager, lock cue) stay 2D.

Full details, measurements and limitations: `docs/integration/hud_building_tiles.md` and
`docs/integration/all_3d_icons.md`.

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
| Own worker (or mixed selection containing an own worker) | `Your Worker`; tabs `build`, `worker` | Build: real pageable tiles from `world.get_buildable_building_ids_for_player(1)` (23 shared + own nation unique; 24 with Field for baseline nations); click starts placement (selected tile stays bright and clicking again cancels). Worker: specialization tiles (cost badges when the specialization definition has a cost) + Barracks drill tiles from the worker snapshot. |
| Own constructed building | `Your Building`; tabs only as applicable: `train` (if it trains), `research` (only techs from `world.get_technologies_for_building(building_id)`), `age` (only when `world.get_age_host_building_id(1) == building_id`, i.e. Town Center; `age:max` badge at final age), `upgrade` (if an upgrade option exists) | Train: unit tiles, queue count/progress on tile + strip. Research: host building's techs with researched `✓`, active progress bar + %, available, or dim. Age: next-age tile with cost badges, `Ready: <Age>`, `Advancing NN% · Ns`, or short block reason. Upgrade: premium gold tile (larger 3D target render, gold frame/glow, corner brackets, chevron badge, `UPGRADE` tag, cost backing) + cost + `Requires a later age` when locked; dimmed/locked keeps the name/tag readable. |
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
  Researched = green `✓` tile; active = green border + `%` badge + progress bar. On upgrade
  tiles the warm gold frame, corner brackets, chevron badge and label alpha stay intact while
  dimmed; the `UPGRADE` tag pill yields when a `%`/`✓` badge occupies the top row.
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
  cost / `Requires Barracks, Blacksmith` / missing Town Center / `Advancing`; upgrade -> cost /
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
Building-tiles / all-3D pass additions: `SkirmishHud.get_building_thumbnail_cache()` (returns the
`IconThumbnailCache` instance through the base type);
`SkirmishCommandMenu.get_tile_name_label(tile_id)`, `get_tile_render(tile_id)`,
`get_thumbnail_cache()`, `set_thumbnail_cache(cache)`; tile buttons expose
the tile `meta` dict verbatim (building tiles carry their definition id under `building_id`;
drill tiles carry the host building entity id under `building_id`; other tiles have no
`building_id` meta). Upgrade tile children: `UpgradeAura`, `UpgradeDecor` (method
`set_tag_visible(bool)`), `UpgradeTag` (text `UPGRADE`), `CostBacking`.
`IconThumbnailCache.resolve_icon_spec(icon_key, definition = null) -> Dictionary`,
`IconThumbnailCache.has_3d_source(icon_key, definition = null) -> bool`,
`IconPropFactory.resolve_prop(key)`, `handles_key(key)`, `build(prop_key, variant = 0)`,
`add_pedestal(...)`, `SkirmishCommandMenuTiles.is_upgrade_tile(tile)`,
`upgrade_styleboxes(normal_key)`.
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
- `tests/unit/test_all_icon_thumbnails.gd` (5 tests) - 3D source resolution for every tile
  category, `IconPropFactory` builds meshes for all 59 prop keys + category fallbacks, fake
  `IconThumbnailCache` swaps worker/train/research/age/multi tiles + header to 3D stubs, premium
  upgrade anatomy (aura/decor/tag/cost backing, taller render, gold glowing frame, locked +
  in-progress states, tag yields to badge) with meta/name/cost contract, disabled-cache 2D
  fallback for non-building tiles.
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
- Screenshots (all-3D icons + premium upgrade pass): `/tmp/opencode/all_3d_icons/` - build_p1,
  build_p2, worker_tab, barracks_train, barracks_research, research_states, age_campfire,
  upgrade_ready, upgrade_locked, upgrade_progress, multi_selection at 1600x900 and 1280x720
  (with 2x menu crops and 4x upgrade/age grid crops) plus full-resolution galleries for all
  buildings (27), units (68), tech/age/specs (31) and actions/resources (28) with 0 missing
  thumbnails; captured by `/tmp/opencode/icon3d_shots.gd` and `/tmp/opencode/icon3d_extra.gd`;
  see `docs/integration/all_3d_icons.md` section 5.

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
- 3D thumbnails for all categories are neutral-lit offscreen renders cached per session (no
  disk cache); tech/age/action/stance/abstract-resource icons are procedural primitive emblems.
  Headless/dummy renderers fall back to the 2D glyphs; cost-strip badges, tab icons, pager and
  lock cue stay 2D. See `docs/integration/hud_building_tiles.md` section 6 and
  `docs/integration/all_3d_icons.md` section 6.
