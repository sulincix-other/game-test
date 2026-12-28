# Map Count Expansion (5 → 10 archetypes on a configurable base)

Date: 2026-12-28. Scope: `scripts/domain/maps/**`, `scripts/infrastructure/
map_type_catalog.gd`, `data/maps/archetypes/*.tres`, map tests and map docs.
See [`map_archetypes_config.md`](map_archetypes_config.md) for the config schema
and the 10-map table; [`map_island_expansion.md`](map_island_expansion.md) for
presets / island counts / open-space thresholds (unchanged).

## 1. What changed

- Added `MapArchetypeConfig` (Resource) + `ConfigurableMapArchetype`; all map
  type metadata, previews and generation parameters now live in 10 `.tres`
  configs under `data/maps/archetypes/` (`mainland`, `ponds`, `island`, `sea`,
  `oasis`, `highlands`, `riverlands`, `twin_lakes`, `badlands`, `marshlands`).
- Removed the 5 hardcoded `scripts/domain/maps/archetypes/*_archetype.gd`
  scripts; `MapArchetypeRegistry` loads configs by `ARCHETYPE_CONFIG_PATHS` and
  exposes `ORDERED_IDS` (10), `get_config`, `get_base_strategy`,
  `validate_configs`. `MapTypeCatalog` delegates and lists all 10.
- Parameterized land-family builder in `MapArchetypeBuilder`: config pond
  counts/radii/opposite mirroring, optional/required corner river with
  width/leg/span/attempts, 1–2 ridge pairs, config biome, water-biased /
  density / radius-scaled forests; trailing model/hill config bonuses wired in
  `MapMountainLayout`; fish budget multiplier wired in `MapBiomeProfile`.
- Validator pond rules are config-driven (exact configured pond count,
  `pond_radius_min..max`) without changing legacy values; spacing validation
  uses a spatial hash and `MapOpenness` lane widths use clearance buckets
  (same thresholds/results, faster generation/validation).
- New map identities: **Highlands** (meadow, 2 ridge pairs, extra hills/peaks,
  tarns), **River Delta** (green, required broad river + wide fords, oxbow
  ponds, +50% fish budget), **Twin Lakes** (2 large mirrored lakes, no river,
  fish-rich), **Badlands** (desert, rock pools, +1 peak pair, sparse scrub,
  open contested middle), **Marshlands** (swamp, 3–6 ponds, dense water-biased
  woodlines, plentiful fish/wood).

## 2. Seed-317 probe (10 archetypes × 5 presets, full capacity)

Command: `/tmp/opencode/map_archetypes_probe2.gd` (headless); all rows
`validate_multiplayer_definition == []` and layout size == expected total.

| Archetype | Strategy | Biome | duel / four / six / eight / huge peaks | hills | ponds | ridge pairs | fish budget (duel..huge) |
|---|---|---|---|---|---|---|---|
| mainland | mainland | seed (meadow) | 2/4/8/8/12 | 2/4/4/6/8 | – (lake) | 1 | 12/13/16/21/22 |
| ponds | ponds | seed (meadow) | 4/6/8/10/12 | 2/4/4/6/8 | 2/3/3/4/4 | 1 | 12/13/16/21/22 |
| island | island | seed (meadow) | 4/4/6/10/10 | 2/2/4/6/8 | – (ocean) | 0–1 (optional) | 12/14/18/24/26 |
| sea | sea | seed (meadow) | 2/4/6/8/9 | 2/4/6/8/8 | – (ocean) | 0 | 12/13/16/21/23 |
| oasis | oasis | desert | 2/4/4/8/10 | 2/4/4/6/8 | 2/2/3/3/3 | 1 | 12/13/16/21/22 |
| highlands | highlands | meadow | 6/6/10/12/12 | 6/8/8/10/12 | 2/2/3/3/3 | 2 | 12/13/16/21/22 |
| riverlands | riverlands | meadow | 4/6/8/10/12 | 2/4/4/6/8 | 2/3/3/4/4 | 1 | 12/16/20/26/28 |
| twin_lakes | twin_lakes | meadow | 2/4/8/10/10 | 4/6/6/8/10 | 2/2/2/2/2 | 1 | 12/15/19/25/27 |
| badlands | badlands | desert | 4/6/10/10/12 | 2/4/4/6/8 | 2/2/3/3/3 | 1 | 12/13/16/21/22 |
| marshlands | marshlands | swamp | 2/6/6/8/10 | 4/6/6/8/10 | 3/4/5/5/6 | 1 | 12/14/18/24/25 |

(Peaks/hills/ponds/ridge counts are deterministic for seed 317; hill counts
include fallback placements on squeezed maps. Powers-of-two fish budgets for
`twin_lakes`/`riverlands`/`marshlands` reflect config `resource_multiplier`
1.4 / 1.5 / 1.25.)

## 3. Acceptance contracts verified

- **10×5 matrix:** every config generates a valid `MapDefinition` on all 5
  expanded presets (full bounds 144×132..352×324, capacity spawns, ids, ground
  size), forced/seed biome rules hold, pond count/radius match config, required
  rivers present with 2–4 fords on centreline.
- **Open-space:** `MapOpenness.validate_open_space` passes for all 50 maps;
  threshold table unchanged (spawn clearing ≥8 m / open ≥0.80 / ≥30 slots,
  land open ≥0.78 / blocked ≤0.10 / cover ≤0.22 / buildable ≥0.30/0.25/0.20 /
  centre ≥0.30 / lane ≥10 m; island radius ≥24 m / open ≥0.55 / buildable
  ≥0.22 / blocked ≤0.12 / open combat diameter ≥18 m). Land maps keep the
  central plain ≥0.995 open.
- **Terrain:** every map carries mirrored peaks + gentle hills; peak cores
  impassable, clear of spawns/ridges/water/fords/bounds; hills `h/r <= 0.22`,
  centre slope ≤22°, walkable, dry, inside bounds; ridges paired with one pass
  each outside the central plain; highlands always places its 2nd ridge pair
  (4 ridges / 2 passes), badlands keeps `+1` peak pair budget.
- **Resources/fish/coverage:** layout size equals `MapResourceLayout.expected_total(
  MapBiomeProfile.expected_counts(def))`; tree/fish budgets follow biome +
  config multipliers; all fish sit in navigable still water (never river),
  every authored pond/lake/ocean holds ≥1 shoal; land nodes dry/clear of
  fords/mountain footprints; nodes spread beyond spawn rings (out>15 m floor
  0.04 land / 0.015 ocean); non-ocean land spawns connected, sea naval-only.
- **Islands:** island/sea counts/radii stay size-preset driven (island 1/2/3/4/5,
  sea 2/4/6/8/9) and independent of player count.
- **Determinism/seeds:** same seed reproduces all layout fields + resource
  layout for every new config; alternate seed (4243 vs 317) changes ≥2 layout
  aspects; unknown id still falls back to mainland; 3-player `four` maps work
  for the new configs.
- **test_valley.tres:** unchanged (mainland, 144×132, 2 peaks, 2 hills, 6
  woodline zones, canonical layout, open-space accepted).

## 4. Tests, validator, hygiene

Commands (headless Godot 4.8, `SUITES=...` via `tests/run_suites.gd`,
`timeout` per batch; reruns only for failing methods):

| Suite | Result |
|---|---|
| `tests/unit/test_map_archetypes_config.gd` (new) | **4/4 PASS** |
| `tests/unit/test_map_count_expansion.gd` (new) | **3/3 PASS** |
| `tests/integration/test_map_archetypes.gd` (10-id list updated) | **11/11 PASS** |
| `tests/unit/test_map_island_expansion.gd` | **7/7 PASS** |
| `tests/unit/test_map_domain.gd` / `test_map_generation.gd` / `test_map_size_presets.gd` | **7/7, 4/4, 4/4 PASS** |
| `tests/unit/test_multiplayer_map_generation.gd` | **6/6 PASS** |
| `tests/unit/test_map_mountains.gd` / `tests/integration/test_map_mountains_layout.gd` | **8/8, 5/5 PASS** |
| `tests/integration/test_map_coverage.gd` | **4/4 PASS** |
| `tests/unit/test_map_preview_3d.gd` | 4/5 first (cache bound 160 for old 5 maps) → threshold updated to 220 for 10 maps → **5/5 PASS** |
| `tests/unit/test_map_select_visuals.gd` | **5/5 PASS** |
| `tests/integration/test_map_select.gd` / `test_map_select_3d.gd` | layout/grid tests updated for 10-card scroll → **12/12 PASS**, 3D **3/3 PASS** |
| `tests/unit/test_room_roster_settings.gd` / `test_match_setup_state.gd` / `test_skirmish_lobby_model.gd` | **13/13, 15/15, 11/11 PASS** |
| `tests/unit/test_qa_content_integrity.gd` / `test_content_validator.gd` | **4/4, 24/24 PASS** |
| `tests/integration/test_map_preview_metadata.gd` | 3/4 pass; remaining failure `island/four/p4/seed=317 central plain buildable 0.13 >= 0.15` reproduces identically on a clean HEAD (`02b8e6c`) worktree — pre-existing, not introduced here |
| `tests/unit/test_resource_scarcity.gd` | 11/12 pass; remaining failure `test_biome_tree_density_and_species_proportions` (`island/eight/seed=4` generation returns empty fallback because `_island_forests` finds no 3-woodline layout for 8 bases + 4 satellites) reproduces identically on clean HEAD `02b8e6c` — pre-existing, not introduced here |
| Content validator (`tools/run_content_validation.gd`) | **PASSED, 0 errors / 0 warnings**, 216 `.tres` (206 + 10 configs), kind `archetype=10`, registries 9 (172 entries), folder `maps/archetypes` covered by `ARCHETYPE_CONFIG_PATHS` |
| `tests/unit/test_code_hygiene.gd` | **4/4 PASS** (run last) |

Probe `/tmp/opencode/map_archetypes_probe2.gd` (seed 317, 10×5 matrix) ran
with 0 validation failures and layout totals matching `expected_counts`.

## 5. Screenshots

One compact batch in `/tmp/opencode/map_archetypes/` (1600×900, tool
`/tmp/opencode/map_archetypes/shot_map_select_new.gd`, `DISPLAY=:2`):

- `00_map_select_1600x900_overview_ten_cards.png` — map-select screen showing
  all 10 cards (scrollable grid) with Mainland hero diorama.
- `01_map_select_1600x900_hero_highlands.png` — Highlands: rocky peaks, extra
  hills, tarns, claim-spire landmarks.
- `02_map_select_1600x900_hero_riverlands.png` — River Delta: main river,
  ponds, green land.
- `03_map_select_1600x900_hero_twin_lakes.png` — Twin Lakes: two large
  mirrored lakes flanking the centre.
- `04_map_select_1600x900_hero_badlands.png` — Badlands: arid ochre land,
  sparse trees, mesas/peaks, rock pools.
- `05_map_select_1600x900_hero_marshlands.png` — Marshlands: dark swamp land,
  four ponds, creek, dense wood clusters.

All shots inspect cleanly (10 available, new cards/hero text/tags, 3D diorama
with land/water/trees/peaks/claim spires).

## 6. Remaining work / limits

- See `map_archetypes_config.md` §7 (legacy `mainland` strategy branch, single
  river polyline for river delta, four existing biome ids, string-only preview
  features, float32 preview radii).
- AI naval logic for sea/island remains as previously documented (unchanged).
- Heavy 10-archetype matrix suites are slower than the old 5-archetype sweep
  (largest maps take ~3–8 s per full generation+validation headless); new
  tests cache generated maps and avoid duplicate validation where possible.
