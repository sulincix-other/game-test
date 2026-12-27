# Mountains and hills on the minimap and map previews

Display half of the terrain-features request ("haritaya dogal engeller daglar ve
yukseltiler ekle"): the RTS minimap and the procedural map preview now render
`MapDefinition.mountain_*` / `hill_*` features. World authority (height math,
impassable cores, movement/placement blocking) stays in
`scripts/domain/maps/terrain_shape.gd`; this layer only visualizes it.
`docs/integration/terrain_features.md` remains owned by TERRAIN-FEATURES.

## Files

- NEW `scripts/presentation/skirmish/minimap_terrain_layer.gd`
  (`class_name MinimapTerrainLayer`): pure shape builder + canvas painter for
  minimap mountains and hills. Kept separate so `skirmish_minimap.gd` stays
  under the 1000-line budget (971 lines).
- `scripts/presentation/skirmish/skirmish_minimap.gd`: new
  `get_terrain_feature_shapes(definition := null)`,
  `get_terrain_feature_counts()`, `has_terrain_feature_rendering()`, and one
  draw call in `_draw_terrain` after decorative forests and before the grid.
- `scripts/presentation/menus/map_preview_model.gd`: consumes preview terrain
  fields, exports `mountains` / `hills` layers, adds
  `preview_from_definition(definition: MapDefinition)`.
- `scripts/presentation/menus/map_preview.gd`: draws hills then mountains in
  `_draw`; adds `set_preview_definition(definition)`.
- Tests: NEW `tests/unit/test_minimap_terrain.gd` (3 tests),
  NEW `tests/unit/test_map_preview_terrain.gd` (3 tests),
  `tests/unit/test_map_select_visuals.gd` (`KNOWN_KEYS` now lists
  `mountains`/`hills`).

## Minimap

`SkirmishMinimap.get_terrain_feature_shapes(definition = null)` resolves the
active map definition (explicit argument, `set_map_definition`, or lazily
`world.get_map_definition()`), projects through the same bounds->map transform
used by water (`_water_bounds()` + `get_map_rect()`) and returns an
`Array[Dictionary]`:

- Hills first (drawn underneath), one per `TerrainShape.hill_count(def)`:
  `kind = &"hill"`, `index`, `world_center`, `center` (minimap px), `radius`
  (mean-axis px), `rx`/`ry`, `height`, `fill_color`, `highlight_color`,
  `rim_color`.
- Mountains after, one per `TerrainShape.get_mountain_blockers(def)` entry:
  `kind = &"mountain"`, `index`, `world_center`, `center`, `radius` (outer
  footprint px), `core_radius` (`0.78 * radius`), `rx`/`ry`, `core_rx`/
  `core_ry`, `height`, `has_snow` (`height >= 6.0`), `skirt_color`,
  `core_color`, `rim_color`, `snow_color`.

Palette (`MinimapTerrainLayer`): skirt `#6f6a5f` alpha 0.55, core `#565c66`
alpha 0.95, cliff rim `#33373d`, snow `#eef2f4`; hill fill `#cfe0a0` alpha
0.28, highlight `#e6ecc6` alpha 0.18, rim `#e6ecc6` alpha 0.45. Snow caps and
a small secondary snow dot are drawn only for `has_snow` mountains.

Draw order in `_draw`: `_draw_terrain` (base, water, contour lines, path,
forests, NEW terrain features, grid) -> fog overlay -> view polygon -> blips
-> threat markers -> camera marker -> frame/compass. Mountains/hills therefore
sit under fog and under all entities, selection and view markers. Trees and
resource blips are untouched. `set_map_definition` re-redraws; legacy maps with
empty feature arrays produce zero shapes and look unchanged. Parallel arrays
are truncated through `TerrainShape.hill_count` / `get_mountain_blockers`.

`get_terrain_feature_counts()` returns
`{"mountains": N, "hills": M, "snow_caps": K}` and
`has_terrain_feature_rendering()` mirrors `has_water_rendering()`.

## Map preview

Raw preview dictionaries (archetype previews, selected map cards, Game Setup
preview) may now carry terrain fields in normalized preview space
(`[-1.6, 1.6]` centers, normalized radii, heights in metres):

- parallel arrays `mountain_centers` / `mountain_radii` / `mountain_heights`
  and `hill_centers` / `hill_radii` / `hill_heights` (accepts `Array` or
  packed arrays; missing heights default to 7.0 m mountains / 1.5 m hills);
- dictionary lists `mountains` / `hills` with
  `{center|position, radius|size, height}`;
- `features` entries with a center and `kind` `mountain`/`mountains`/`peak`/
  `peaks` or `hill`/`hills` (optional `height`); centerless strings such as
  the upcoming `"Mountains"` / `"Hills"` feature labels stay metadata/contour
  hints and do not create fake peaks.

`MapPreviewModel.build_draw_model(preview)` returns two new layers:

- `mountains`: `{center, radius, core_radius (0.78 * radius), height,
  has_snow (height >= 6.0)}`;
- `hills`: `{center, radius, height}`.

Centers clamp to `MAX_CENTER`, radii to `[MIN_RADIUS, MAX_RADIUS]`, heights to
`[0, 30]`; malformed/wrong-type keys are ignored and legacy previews return
empty arrays. Model output stays deterministic (pure `build_draw_model`).

`MapPreview` draws hills after paths and before mountains, then resource
features and markers: hills use soft pale-green blobs (`#cfe0a0` alpha 0.30),
an upper-left highlight (`HILL_HIGHLIGHT_COLOR`) and a lit top-left / shaded
bottom-right rim arc; mountains draw a shadowed
talus skirt (`#6f6a5f`), a faceted slate core (`#565c66`), light/dark peak
faces, a `#33373d` outline and, for snow peaks, a jagged `#eef2f4` snow cap
with a bright snow dot.

`MapPreviewModel.preview_from_definition(definition)` converts a concrete
`MapDefinition` into normalized preview data: landmass (or ocean islands),
lake/ponds, river, player starts, `map_type_id`/`biome`, and the
`mountain_*`/`hill_*` arrays projected from `playable_bounds` (fallback
`ground_size`, then the 44x38 default) with `PREVIEW_EXTENT = 0.92`.
`MapPreview.set_preview_definition(definition)` wraps it; `null` falls back to
the generic empty preview. Selected map cards and Game Setup keep using
`set_preview_for_type`; once MAP-FINISH/MAP-MOUNTAINS adds terrain fields or
generated definitions, the same code path renders them without menu changes.
Existing generic feature strings/tags (e.g. `"Mountains"`, `"Hills"`) already
render through the existing chip/tag rows.

## Integration note for MAP-FINISH / MAP-MOUNTAINS

Preview dictionaries may supply either the parallel `mountain_*`/`hill_*`
fields (normalized preview coordinates) or `mountains`/`hills` list entries.
For a concrete generated map definition, call
`MapPreview.set_preview_definition(definition)` or
`MapPreviewModel.preview_from_definition(definition)`. The minimap needs no
extra wiring: `SkirmishMatch._configure_minimap` already calls
`minimap.set_map_definition(_map.definition)`.

## Validation (exact results)

- `tests/unit/test_minimap_terrain.gd`: 3 tests, 0 failed. Shape projection
  for a 2-mountain + 2-hill definition (positions, radii, core fraction,
  palette, snow only at height >= 6), counts `{mountains: 2, hills: 2,
  snow_caps: 1}`, legacy/null/mismatched arrays safe, lazy
  `world.get_map_definition()` resolution with world bounds projection and
  redraw smoke.
- `tests/unit/test_map_preview_terrain.gd`: 3 tests, 0 failed. Parallel array
  input, dict lists, feature entries, defaults/clamping, malformed keys,
  legacy empty model; `preview_from_definition` counts/positions/radii (3
  mountains, 2 snow caps, 3 hills) and legacy/null fallbacks; `MapPreview`
  control model parity and fallback draw.
- Combined UI batch (`test_skirmish_minimap.gd`, `test_minimap_terrain.gd`,
  `test_minimap_threat_provider.gd`, `test_map_select_visuals.gd`,
  `test_map_preview_terrain.gd`, `tests/integration/test_map_select.gd`,
  `test_skirmish_hud_visibility.gd`): 46 tests, 0 failed.
- Content validator `res://tools/run_content_validation.gd`: PASSED
  (0 errors, 0 warnings).
- `tests/unit/test_ui_copy_hygiene.gd`: 3 tests, 0 failed.
- `tests/unit/test_code_hygiene.gd` (run last): 3 tests passed, 1 failed
  (`test_script_size_budget`) only for parallel-agent files outside this
  task: `res://scripts/domain/maps/map_resource_layout.gd` (1002 lines) and
  `res://scripts/presentation/animation/procedural_animator.gd` (1049 lines
  at last run). Every file touched here is under the 1000-line budget
  (`minimap_terrain_layer.gd` 161, `skirmish_minimap.gd` 971,
  `map_preview_model.gd` 737, `map_preview.gd` 818).

## Screenshots (1600x900, `/tmp/opencode/minimap_terrain/`)

Harness: `/tmp/opencode/minimap_terrain/capture.gd` (uses a custom
`MapDefinition` with 3 mountains incl. 2 snow peaks + 3 hills because generated
maps are not populated yet by MAP-FINISH):

- `minimap_preview_terrain_1600x900.png`: 3x scaled minimap panel (dark slate
  mountain blobs with dark cores and white snow dots on >= 6 m peaks, pale
  green hill blobs with rims; count strip "mountains: 3 hills: 3 snow caps: 2")
  next to a standalone MapPreview card rendered from the same definition
  (faceted slate peaks with snow caps, soft hills, lake/river, player markers).
- `map_select_terrain_card_1600x900.png`: real `map_select.tscn` at 1600x900
  with the Mainland Valley hero preview and its first card preview overridden
  via `set_preview_definition` to show terrain features in the existing card
  layout; titles/tags/selected badge unchanged.

## Known limitations

- Generated maps do not yet carry mountain/hill fields (MAP-FINISH /
  MAP-MOUNTAINS); registry archetype previews only show mountains/hills once
  their preview dictionaries or generated definitions supply terrain data.
- The minimap projects circles as ellipses (x/y scales differ for non-square
  bounds) and clamps centers at the map edge; very large footprints may be
  clipped at the minimap border.
- The map preview is an approximate schematic: `preview_from_definition`
  ignores ridge/ford/forest fields, and mountain skirt wobble is not drawn
  (circles/blobs only).
- Snow cap threshold is 6 m in both minimap and preview, matching
  `ValleyMountains`; height does not otherwise scale peak size in the
  preview.
