# Map Archetypes Configuration (data-driven base, 10 map types)

Status: implemented. Scope: `scripts/domain/maps/**`, `scripts/infrastructure/
map_type_catalog.gd`, `data/maps/archetypes/*.tres`, map tests and map docs.
Companion docs: [`map_archetypes.md`](map_archetypes.md) (original contract),
[`map_island_expansion.md`](map_island_expansion.md) (sizes / islands / open-space),
[`map_count_expansion.md`](map_count_expansion.md) (expansion acceptance + results).

## 1. Architecture

- `scripts/domain/maps/map_archetype_config.gd` — `MapArchetypeConfig extends Resource`.
  One `.tres` per map archetype holds **all** selection metadata, preview dictionary
  data and generation parameters. `validate()` rejects bad ids/labels/preview
  shapes/colors/strategy/parameter ranges.
- `scripts/domain/maps/configurable_map_archetype.gd` — `ConfigurableMapArchetype
  extends MapArchetype`: thin wrapper exposing `get_config()` plus metadata/preview/
  `generate()` for a config. No per-map script is required.
- `scripts/domain/maps/map_archetype_registry.gd` — loads ordered configs from
  `ARCHETYPE_CONFIG_PATHS` (10 `.tres` under `data/maps/archetypes/`),
  `ORDERED_IDS` = `[mainland, ponds, island, sea, oasis, highlands, riverlands,
  twin_lakes, badlands, marshlands]`. `get_config(id)`, `get_archetype(id)`
  (cached `ConfigurableMapArchetype`), `get_base_strategy(id)`, `validate_configs()`
  and the existing metadata/preview accessors. Unknown/empty ids normalize to
  `mainland`. `ARCHETYPE_CONFIG_PATHS` is also discovered by the content
  validator as a registry map (`archetype=10` resources; folder
  `data/maps/archetypes` covered).
- `scripts/domain/maps/map_archetype_builder.gd` — dispatches on
  `config.base_strategy`: `mainland` keeps the legacy `MapGenerator.generate_mainland`
  path; `ponds`, `oasis`, `highlands`, `riverlands`, `twin_lakes`, `badlands`,
  `marshlands` share the parameterized land builder (`_build_land_config`:
  config pond counts/radii/opposite mirroring, optional/required river with
  width/leg/span/attempt parameters, 1–2 ridge pairs, config biome, config
  treeline overrides); `island`/`sea` keep the ocean builders. Retries and
  deterministic RNG seeds (`bannerfall.archetype.<id>.<seed>.<size>.<players>.<attempt>`)
  are unchanged.
- `scripts/domain/maps/map_biome_profile.gd` — `tree_profile()` now reads
  `water_biased_forests`, `extra_clump_cap`, `forest_radius_scale`,
  `forest_density_multiplier` from the config; `default_biome()` returns
  `config.biome_id`; `fish_budget()` multiplies the preset resource multiplier
  by `config.resource_multiplier`.
- `scripts/domain/maps/map_mountain_layout.gd` — applies config
  `mountain_pair_bonus` / `hill_pair_bonus` (clamped to 6 mountain pairs / 8 hill
  pairs) and `mountain_radius_scale` / `hill_radius_scale`; existing `oasis`
  pair reduction preserved. Sea ocean planner unchanged.
- `scripts/domain/maps/multiplayer_map_validator.gd` — land-family validation is
  config-driven: expected pond count = `config.pond_count_for(size_id)` and pond
  radii bounded by `config.pond_radius_min..max` (old `ponds`/`oasis` values match
  the legacy contract; `MapDefinition` still caps 12 ponds). Legacy `mainland`
  strict lake/river branch and ocean branches unchanged. Layout spacing uses a
  spatial hash; `MapOpenness` lane widths use 0.05 m clearance buckets (same
  thresholds, faster validation).
- `scripts/infrastructure/map_type_catalog.gd` — lazy UI adapter over the registry;
  lists all 10 ids/metadata/features, adds `get_base_strategy(id)`.
- Preview dictionaries keep the existing shape:
  `{kind, land, water, river, accent, biome, biome_label, land_color,
  water_color, features, recommended_players}` (+ optional `mountain_centers/
  mountain_radii/mountain_heights`, `hill_centers/hill_radii/hill_heights` for
  configs that want explicit diorama peaks/hills; `MapPreviewModel` and
  `MapPreview3DModel` already consume those keys). `MapPreview`/`MapPreview3D`
  read the registry and therefore render all 10 maps with no preview-file edits.

## 2. Config schema (`MapArchetypeConfig`)

| Group | Fields | Notes |
|---|---|---|
| Identity / UI | `archetype_id`, `display_name`, `description`, `tags`, `recommended_players` | stable id; `recommended_players` range parsed by map select (`2–8`) |
| Preview | `preview_kind`, `preview_land_centers/radii`, `preview_water_centers/radii`, `preview_river`, `preview_accent`, `preview_land_color`, `preview_water_color`, `preview_biome`, `preview_biome_label`, `preview_features`, optional `preview_mountain_*`, `preview_hill_*` | centers/river normalized `[-1,1]`, radii `0..1.2`; features are unique non-empty strings |
| Strategy / biome | `base_strategy`, `biome_id` | strategies: `mainland` (legacy reserved), `ponds`, `oasis`, `island`, `sea`, `highlands`, `riverlands`, `twin_lakes`, `badlands`, `marshlands`; `biome_id` empty = seed-driven, else forced `meadow`/`forest`/`desert`/`swamp` |
| Water | `pond_counts[5]`, `pond_radius_min/max`, `opposite_ponds` | counts in `MapSizePreset.PRESET_ORDER` (duel..huge), each 2..8; radii 4..14 m |
| River | `river_enabled`, `river_required`, `river_skip_duel`, `river_width_min/max`, `river_leg_fraction_min/max`, `river_min_span_fraction`, `river_attempts` | corner river + 2 fords; required rivers retry until placed |
| Ridges / terrain | `ridge_pairs` (1–2), `mountain_pair_bonus` (0–2), `hill_pair_bonus` (0–4), `mountain_radius_scale`, `hill_radius_scale` | applied by land builder + `MapMountainLayout` |
| Forests / resources | `forest_radius_scale`, `forest_density_multiplier` (0.5–1.5), `water_biased_forests`, `extra_clump_cap` (-1..8), `resource_multiplier` (0.5–2.5) | tree profile + fish budget overrides |

`validate()` checks unique/non-empty metadata, legal strategy/biome, preview
normalization/color opacity/feature uniqueness, pond counts/radii, river
width/leg/span/attempt ranges, ridge/mountain/hill bounds, forest/resource
multipliers. `MapArchetypeRegistry.validate_configs()` additionally checks
file↔id mapping, duplicate ids and `ORDERED_IDS` completeness.

## 3. The 10 map types

| Id | Label | Strategy | Biome (forced / preview) | Distinguishing features / parameters |
|---|---|---|---|---|
| `mainland` | Mainland Valley | `mainland` | seed-driven / meadow | legacy open valley: lake + corner river + wide fords, 1 ridge pair |
| `ponds` | Ponds Plain | `ponds` | seed-driven / meadow | 2–4 ponds (5.6–7.6 m), optional corner creek (non-duel), water-biased woods |
| `island` | Island | `island` | seed-driven / meadow | shared main island + size-scaled neutral satellites (1–5 islands), ocean |
| `sea` | Sea Archipelago | `sea` | seed-driven / meadow | fixed size-scaled archipelago 2–9 islands, naval-only crossings |
| `oasis` | Desert Oasis | `oasis` | desert / desert | 2–3 oasis ponds (5.6–8.0 m), no river, sparse desert woodlines, 1 fewer peak pair |
| `highlands` | Highlands | `highlands` | meadow / meadow | 2 ridge pairs + extra passes, +2 hill pairs, +1 mountain pair, 2–3 tarns, optional creek; preview shows peaks/hills |
| `riverlands` | River Delta | `riverlands` | meadow / meadow | 2–4 ponds + required broad main river (6.0–7.4 m, legs 0.36–0.56, 2 wide fords) all presets, water-biased woods, fish `resource_multiplier 1.5` |
| `twin_lakes` | Twin Lakes | `twin_lakes` | meadow / meadow | 2 large mirrored lakes (8.4–10.4 m) flanking the centre, no river, +1 hill pair, fish `resource_multiplier 1.4` |
| `badlands` | Badlands | `badlands` | desert / desert | 2–3 rock pools (5.2–7.4 m), no river, +1 mountain pair, sparse desert woodlines, preview peaks/hills |
| `marshlands` | Marshlands | `marshlands` | swamp / swamp | 3–6 ponds (5.2–7.6 m), water-biased dense swamp woodlines, optional marsh creek (96 attempts), +1 hill pair, fish `resource_multiplier 1.25` |

All 10 configs advertise `Mountains` and `Hills` in preview features and
recommend `2–8` players across all 5 sizes (`duel` 144×132, `four` 180×164,
`six` 220×200, `eight` 272×248, `huge` 352×324).

## 4. How to add a new map (no new code)

1. Copy an existing `data/maps/archetypes/<id>.tres` to `<new_id>.tres`.
2. Set `archetype_id` and `preview_kind` to `&"<new_id>"`, plus display
   name/description/tags/features/colors/preview shapes and desired parameters
   (pick any `base_strategy` from `MapArchetypeConfig.VALID_STRATEGIES`;
   `mainland` is reserved for the legacy default; e.g. copy `twin_lakes` or
   `highlands` and change pond counts/radii/ridge/hill bonuses/biome/multiplier).
3. Add `&"<new_id>": "res://data/maps/archetypes/<new_id>.tres"` to
   `MapArchetypeRegistry.ARCHETYPE_CONFIG_PATHS` and append `&"<new_id>"` to
   `ORDERED_IDS` (stable display order).
4. Run `MapArchetypeRegistry.validate_configs()`, the content validator
   (`tools/run_content_validation.gd` scans every `.tres` under `data/` and
   checks registry coverage/id match/`validate()`) and map tests. UI, preview
   models, generator, validator and resource layout pick up the new config
   automatically.

## 5. Preserved contracts

- **Determinism / seeds:** same RNG seed strings and retry loops; unknown ids
  still fall back to `mainland`; `test_valley.tres` untouched (mainland, 144×132,
  canonical layout).
- **Legacy 5 output:** `mainland` delegates to `generate_mainland`; `ponds`,
  `oasis`, `island`, `sea` configs keep the legacy counts/radii/strategy/RNG
  call order (preview dicts/metadata preserved, radius floats stored as
  PackedFloat32Array).
- **Open-space:** `MapOpenness.OPEN_SPACE_THRESHOLDS` unchanged and enforced by
  every archetype generation retry + validator; no per-config threshold lowering.
- **Islands:** `island`/`sea` size-driven island counts/radii, neutral island
  woodlines/fish/contested resources, team-paired sea spawn slots and ship
  channels unchanged.
- **Mountains/hills:** every archetype still populates mirrored peaks + gentle
  hills (`h/r <= 0.22`), config bonuses only add pairs/scales within
  `MapDefinition` caps; clearances/slope/nav checks unchanged.
- **Resources/fish:** scarcity counts and gold/stone stock contract unchanged;
  `expected_counts`/layout/validator share `MapBiomeProfile` including the
  config `resource_multiplier` on the fish budget; every authored pond/lake/ocean
  gets fish.

## 6. Tests & results

- New: `tests/unit/test_map_archetypes_config.gd` (4 tests) — config validation,
  10 ordered ids/unique labels, legacy preview dict preservation, new preview
  draw-model + 3D diorama, invalid config rejection matrix, config parameters
  driving generated maps.
- New: `tests/unit/test_map_count_expansion.gd` (3 tests) — 10 archetypes × 5
  sizes matrix (generation, biome/forced biome, terrain clearances, ponds/river,
  resources/fish/coverage, `MapOpenness.validate_open_space`, island metrics),
  determinism + seed sensitivity + 3-player four preset for new archetypes,
  authored `test_valley.tres` intact.
- Updated: `tests/integration/test_map_archetypes.gd` (10 archetype list),
  `tests/integration/test_map_preview_metadata.gd` (catalog count 10),
  `tests/integration/test_map_select.gd` (10-card grid scroll expectation).
- Results: new tests 4/4 + 3/3 PASS; `test_map_archetypes` 11/11 PASS with all
  10 ids; validator PASSED 0 errors/0 warnings (216 `.tres`, 10 `archetype`
  configs). Follow-up fix: the two pre-existing island edge failures were
  resolved in map domain files (island/four seed 317 central plain buildable
  0.130 → 0.935; island/eight seed 4 now generates 27 forest zones / 717
  layout nodes instead of empty fallback) — see
  [`map_island_expansion.md`](map_island_expansion.md) §5b. Both failing test
  methods now pass, along with `test_map_island_expansion` 7/7,
  `test_map_coverage` 4/4, `test_map_archetypes` 11/11.
- Screenshots: `/tmp/opencode/map_archetypes/` (1600×900 map-select dioramas
  for the new maps + overview; list in `map_count_expansion.md`).

## 7. Known limitations

- `base_strategy = mainland` remains a dedicated legacy branch (not
  parameterized like the land-family strategies).
- `MapDefinition` has only one river polyline; "River Delta" is realized as one
  broad main river with wide fords plus 2–4 oxbow ponds, not multiple river
  splines. Preview `river` likewise stays a single normalized polyline.
- Biome ids remain the four existing `MapDefinition.BIOME_IDS` (`meadow`,
  `forest`, `desert`, `swamp`); palette/flavor differences (Highlands meadow,
  Badlands desert, etc.) come from preview colors/landforms/params, not new biome
  simulation values.
- Preview `features` for registry configs must stay strings (existing contract);
  extra peak/hill diorama data uses the optional `mountain_*`/`hill_*` keys.
- Config preview lake/pond radii are `PackedFloat32Array` (float32 precision);
  e.g. legacy `0.22` becomes `0.2199999988` internally.
