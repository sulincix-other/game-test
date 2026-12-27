# All-3D command-menu icons + premium upgrade tiles

Follow-up to `docs/integration/hud_building_tiles.md`. Every command-menu grid tile category
(buildings, units, worker specializations, technologies/research, ages, upgrade target, multi
selection) now shows a cached offscreen 3D thumbnail in rendered builds, with the 2D
`SkirmishHudIcons` glyph as the pending/headless fallback. The upgrade tile gets a dedicated
premium gold presentation.

## 1. Files

| File | Role |
|---|---|
| `scripts/presentation/hud/building_thumbnail_cache.gd` | Base cache, unchanged public API/static helpers; new virtual seams `_resolve_spec(id, def)`, `_build_model(spec)`, `_thumbnail_size()`, `_view_params(spec)`, `_viewport_node_name()`. `_pending` stores the spec dict. Base still rejects non-`building.*` keys. |
| `scripts/presentation/hud/icon_thumbnail_cache.gd` | `IconThumbnailCache extends BuildingThumbnailCache`: generalized source resolution + 160 px thumbnails + per-category framing. |
| `scripts/presentation/hud/icon_prop_factory.gd` | Procedural low-poly props for worker specs (real worker model + tool accent) and ages (outpost/feudal/castle/imperial), shared pedestal helper, dispatch to the emblem factory. |
| `scripts/presentation/hud/icon_prop_emblem_factory.gd` | Procedural emblem props for all 20 technologies, 15 actions, 3 stances, 10 resource keys. |
| `scripts/presentation/skirmish/skirmish_command_menu_tiles.gd` | Upgrade tile layout constants, `is_upgrade_tile`, `upgrade_styleboxes`, `UpgradeTileBackdrop` and `UpgradeTileDecor` inner controls. |
| `scripts/presentation/skirmish/skirmish_command_menu.gd` | Resolves cached 3D thumbnails for every tile/header/status/list-row icon key and applies upgrade styleboxes. |
| `scripts/presentation/skirmish/skirmish_hud.gd` | Instantiates `IconThumbnailCache` as child `IconThumbnails`; still exposed through `get_building_thumbnail_cache()` (typed base) and preloads the 23 buildable buildings. |
| `tests/unit/test_all_icon_thumbnails.gd` | New unit tests for resolution, prop builds, per-category swap, upgrade premium contract, 2D fallback. |

## 2. Source resolution (`IconThumbnailCache.resolve_icon_spec`)

Pure static `resolve_icon_spec(key, definition = null) -> Dictionary` returns
`{"kind": &"model"|&"prop", "key", "category", "source_key"}` or `{}`:

| Icon key | Source | Category / framing |
|---|---|---|
| `building.*` | Definition `model_key` or key itself via `PlaceholderModelFactory` | `building` (yaw 35, pitch 25, fill 0.92) |
| `unit.*` | Definition `model_key` or key itself via `PlaceholderModelFactory` character model | `unit` (yaw 28, pitch 18, fill 0.94) |
| `hero.*` / other known model keys | `PlaceholderModelFactory` model | `unit` for `hero.*`, else `building` |
| `resource.*` with a real structure model (`wood`, `stone`, `gold`, `berry`, `sheep`, `deer`, `boar`, `fish`) | Real `PlaceholderModelFactory` resource model | `building` |
| `worker.*`, `specialization.worker.*` | `IconPropFactory`: real worker model + tool accent (farmer/miner/builder/lumberjack/fisherman/trader/scholar) | `worker` (yaw 32, pitch 22, fill 0.90) |
| `tech.*` | `IconPropEmblemFactory`: unique emblem per authored tech; unknown techs use deterministic `tech.generic` | `tech` |
| `age.*` | `IconPropFactory`: outpost post/banner/campfire, feudal keep, castle gatehouse, imperial crown | `age` |
| `action.*`, `ability.*`, `stance.*` | `SkirmishHudIcons` procedural glyphs: build/train/drill/specialize/focus/stop/research/upgrade/upgrade_gate/upgrade_tower/recall_hero/hero + hero skills (`ability.warhorse`, `ability.mend_allies`, `ability.call_retinue`, `ability.dawn_benediction`, `ability.sandstorm`, `ability.iron_oath`, `ability.hawkeye_volley`) + stances | `action`, `ability` |
| `resource.food`, `resource.population`, etc. (no world model) | `IconPropEmblemFactory`: crate/apple/figures/... | `resource` |

Unknown top-level keys and `""` resolve to `{}` (fail fast, tile keeps its 2D icon).
`has_3d_source(key, definition = null)` wraps the check. `Handles_key` prefixes are
`tech.`, `age.`, `worker.`, `specialization.`, `action.`, `stance.`, `resource.`.

Capture: 160 px `SubViewport` (`ICON_THUMBNAIL_SIZE`), same batches of `MAX_BATCH = 8`,
transparent background, fixed lights/environment, crop to used rect + 4 px margin, mipmapped,
stored per icon key; captures complete on `thumbnail_ready(id)` and the menu re-applies header,
status and current page tiles/rows.

Headless / dummy renderer / `render_enabled = false`: `is_available()` false, `get_texture`
returns null, no viewports or pending captures; all tiles, header, status and list rows keep the
2D glyphs.

## 3. Menu wiring

- `_tile_render_texture(tile)`: resolves the tile's `building_id` meta (build/upgrade) else its
  `icon_key` through the cache with the building definition when applicable, falling back to
  `SkirmishHudIcons.get_icon(icon_key)`.
- `_resolve_icon_texture(icon_key)`: same resolution for header, status and list-row (`RowIcon`)
  icons.
- `_apply_tile_visual` refreshes the render for every tile category and the row icon in list mode.
- Tile node names and contract are unchanged: `Tile_<id>`, `TileRender`, `NameLabel`, `CostStrip`,
  `BadgeLabel`, `MiniBar`, `LockIcon`; `Button.text == ""`, `Button.icon == null`; tile metadata
  copied verbatim (`building_id` for build/upgrade tiles).

## 4. Premium upgrade tile (`SkirmishCommandMenuTiles`)

Detected by `action == "upgrade"` or `id == "upgrade"`:

- Layout: tile stays 72x80; render slot grows to 68x50 (y 0..50, vs 68x47 normal), `NameLabel`
  sits at y 50..62 (70x12, 9 px gold-cream, clip + ellipsis), cost strip 64..78.
- Added children (only on upgrade tiles): `UpgradeAura` (warm radial halo behind the render),
  `UpgradeDecor` (drawn warm-gold outer frame, bright L-shaped corner brackets, top-centre
  `UPGRADE` pill, lower-left circular double-chevron badge), `UpgradeTag` (`UPGRADE` label over
  the pill), `CostBacking` (dark gold-rimmed panel behind the cost strip). All are mouse-ignore.
- Styleboxes: `upgrade_styleboxes(normal_key)` returns warm gold/amber `StyleBoxFlat`s with 2 px
  border, 6 px radius and amber shadow glow for normal/hover, green border for active, muted green
  for researched, dim gold border for locked/disabled. The menu applies them instead of the
  default tile styles.
- State rules: locked/unaffordable keep `modulate = (0.60, 0.63, 0.68, 1.0)`, disabled + lock cue
  and full-alpha name; active shows the percent badge + progress bar and the `UPGRADE` tag yields
  to the badge (decor `set_tag_visible(false)`) so text never overlaps; researched shows `✓` and
  likewise yields the tag pill.

## 5. Validation

- Headless import: `timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import`
  (no parse errors in owned scripts; unrelated concurrent edits to animation scripts were observed
  transiently and are outside this pass).
- Suites via `/tmp/opencode/run_suite.gd` (`SUITES` env):
  - `tests/unit/test_all_icon_thumbnails.gd`: 5 tests pass (resolution for every category, prop
    factory builds all 59 prop keys + fallbacks, fake-cache swap for worker/train/research/age/
    multi/header, premium upgrade anatomy/states, disabled-cache 2D fallback).
  - `tests/unit/test_building_thumbnail_cache.gd`: 5 tests pass.
  - `tests/unit/test_hud_building_tiles.gd`: 5 tests pass.
  - Combined unit run (`test_all_icon_thumbnails`, `test_building_thumbnail_cache`,
    `test_hud_building_tiles`, `test_skirmish_hud_icons`, `test_skirmish_hud_roster`,
    `test_skirmish_hud_visibility`): 36 tests, 0 failed.
  - `tests/unit/test_match_hud.gd`: 6 tests, 0 failed.
  - Integration run (`test_integrated_command_menu`, `test_skirmish_hud_contextual`,
    `test_skirmish_hud_pass3b`, `test_qa_hud_real_clicks`): 18 tests, 0 failed.
  - `tests/integration/test_skirmish_match.gd`: 23 tests, 7 failed - stale hard-coded unit costs
    and roster counts in that non-owned test (`militia.tres` now costs 50 wood / 15 gold while
    the test expects 40 / 10; worker/spawn counts, minimap blip counts), unrelated to HUD tiles.
  - `tests/unit/test_code_hygiene.gd`: 3 of 4 pass (typed public funcs, discoverability,
    no debug markers). `test_script_size_budget` reports one over-budget script that is not part
    of this pass: `scripts/presentation/environment/valley_water.gd` (1011 lines, concurrently
    edited elsewhere); every owned/new script is within budget (`skirmish_command_menu.gd` 927,
    `skirmish_command_menu_tiles.gd` 447, `icon_prop_factory.gd` 335,
    `icon_prop_emblem_factory.gd` 539, `icon_thumbnail_cache.gd` 123,
    `building_thumbnail_cache.gd` 426; `skirmish_hud.gd` 2669 is allowlisted).
- Rendered screenshots (`DISPLAY=:2`, 1600x900 + 1280x720): `/tmp/opencode/all_3d_icons/` produced
  by `/tmp/opencode/icon3d_shots.gd` and `/tmp/opencode/icon3d_extra.gd`:
  build_p1/build_p2, worker_tab, barracks_train, barracks_research, research_states, age_campfire,
  upgrade_ready, upgrade_locked, upgrade_progress, multi_selection (full shots + 2x menu crops,
  upgrade/age 4x grid crops) and full-resolution galleries:
  `gallery_buildings.png` (27 keys), `gallery_units_1/2.png` (68 keys),
  `gallery_tech_age_specs.png` (31 keys), `gallery_actions_resources.png` (28 keys) — all with
  0 missing thumbnails. Every tile in every shot reported `3d<N>` texture and stayed inside the
  611x164 grid / 216 px menu band at both resolutions.

## 6. Limitations

- Tech/age/action/stance/abstract-resource icons are procedural primitive emblems (no authored
  world models exist for them); they are deterministic and cached per session like building
  thumbnails (no disk cache).
- Micro-glyphs stay 2D for legibility: cost-strip resource badges (6-11 px), 16 px tab icons,
  pager arrows and the small lock cue.
- Unknown `unit.*`/`building.*` keys resolved without a definition fall back to a generic worker
  prop / 2D icon respectively.
- Thumbnails are captured lazily on first tile/header demand after the building preload; the first
  frame of a new category shows its 2D glyph until `thumbnail_ready` fires (no visible stall in
  verification shots once pending captures settle).
