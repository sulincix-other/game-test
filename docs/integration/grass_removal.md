# Ground Grass-Tuft Removal

Date: 2026-12-27
Scope: presentation-only (~no simulation, collision, navigation, network or data `.tres` changes).

## Goal

Remove every ground-placed grass-tuft / dune-grass / sedge MultiMesh layer that
read as noisy "grass particles" on the terrain, while keeping:

- the painted biome ground shader and per-biome terrain colours (`ValleyGround.SHADER_CODE`,
  palettes, terrain restyling),
- default valley dressing: `FlowerMultiMesh`, `PebbleMultiMesh`, `BushMultiMesh`,
  `EdgePineMultiMesh`, broadleaf trees, fallen logs, ruins, fence posts/rails,
- biome dressing: wildflower stems/blooms, clover patches, meadow bushes, ferns,
  leaf litter, woodland flowers, mushrooms, fallen logs, mossy boulders, bushes,
  cacti, barrel cacti, dry shrubs, tumbleweeds, sandstone, bones, desert pebbles,
  reeds, cattails, puddles, moss clumps, dead trees, lily pads, roots, swamp mushrooms.

## What Was Removed (per file)

### `scripts/presentation/environment/valley_dressing.gd` (581 -> 530 lines, -51)
- Removed `const GRASS_TUFT_COUNT: int = 520`.
- Removed `const TUFT_COLORS: Array[Color]`.
- Removed `_build_grass(definition, root)` and its call in `build()`; the default
  `Dressing/GrassMultiMesh` node (520 tufts) is no longer created.
- Removed the now-dead `_tuft_mesh()` helper.
- Kept `_in_clearing`, `_near_obstacle`, `_path_distance`, `_new_multimesh` (still
  used by flowers, pebbles, bushes, edge pines).

### `scripts/presentation/environment/valley_biome_dressing.gd` (881 -> 842 lines, +3/-42)
- `_build_meadow`: removed the `grass_tufts` scatter and `GrassTuftsMultiMesh`
  creation (was 190 tufts).
- `_build_forest`: removed the `grass_tufts` scatter and `GrassTuftsMultiMesh`
  creation (was 150 tufts).
- `_build_desert`: removed the `dune_grass` scatter and `DuneGrassMultiMesh`
  creation (was 170 dune tufts).
- `_build_swamp`: removed the `grass_tufts` sedge scatter and `GrassTuftsMultiMesh`
  creation (was 60 sedge tufts).
- Removed the shared `_tuft_mesh()` mesh builder (only used by the four layers above).
- `HIDE_BY_BIOME` allowlists updated to drop `"Dressing/GrassMultiMesh"`:
  - forest: `["Dressing/FlowerMultiMesh"]`
  - desert: `["Dressing/FlowerMultiMesh", "Dressing/BushMultiMesh", "Dressing/EdgePineMultiMesh", "Forests"]`
  - swamp: `["Dressing/FlowerMultiMesh", "Dressing/EdgePineMultiMesh", "Forests"]`
  - meadow: `[]` (unchanged)
- Note: because the removed scatter calls consumed RNG draws, the deterministic
  positions of surviving biome props for a given seed shifted; they remain fully
  deterministic across fresh maps (verified by `test_dressing_and_terrain_are_deterministic_across_fresh_maps`).

### `scripts/presentation/environment/valley_ground.gd` (numstat +4/-4; 772 lines)
- `_specs` keys removed consistently (keys dropped, not zeroed, so the
  "every spec value > 0" catalog invariant holds):
  - `BIOME_MEADOW`: removed `"grass_tufts": 190` (keeps `wildflower_clusters` 30,
    `clover_patches` 26, `meadow_bushes` 8).
  - `BIOME_FOREST`: removed `"grass_tufts": 150` (keeps ferns 84, mushrooms 44,
    fallen_logs 6, leaf_litter 72, mossy_boulders 14, bushes 20, flowers 14).
  - `BIOME_DESERT`: removed `"dune_grass": 170` (keeps cacti 16, barrel_cacti 26,
    dry_shrubs 46, tumbleweeds 10, sandstone 24, bones 10, pebbles 60).
  - `BIOME_SWAMP`: removed `"grass_tufts": 60` (keeps reeds 74, cattails 44,
    puddles 28, moss_clumps 40, dead_trees 12, lily_pads 30, roots 18, mushrooms 18).
- Ground shader (`SHADER_CODE`), palettes, terrain vertex-colour restyling, water /
  backdrop / environment tinting untouched.

### `scripts/presentation/performance/visibility_culling_controller.gd` (-1; 977 lines)
- Removed `"GrassMultiMesh": 34.0` from `MULTIMESH_RANGES`. Remaining runtime
  distance cutoffs: `FlowerMultiMesh` 34 m, `PebbleMultiMesh` 30 m,
  `BushMultiMesh` 40 m, `EdgePineMultiMesh` 46 m (margin 2.0 m unchanged).

## Node Deltas (real skirmish map, 4 biomes audited)

Removed nodes (never created anywhere under the map):
`Dressing/GrassMultiMesh`, `BiomeDressing/GrassTuftsMultiMesh` (meadow/forest/swamp),
`BiomeDressing/DuneGrassMultiMesh` (desert).

| Biome (seed) | Dressing MultiMeshes after | BiomeDressing MultiMeshes after | Removed tuft layer |
|---|---|---|---|
| meadow (1) | FlowerMultiMesh, PebbleMultiMesh, BushMultiMesh, EdgePineMultiMesh | WildflowerStemsMultiMesh, WildflowerBloomsMultiMesh, CloverPatchMultiMesh (+ 8 MeadowBush_NN) | GrassMultiMesh 520, GrassTuftsMultiMesh 190 |
| forest (4) | FlowerMultiMesh (hidden), PebbleMultiMesh, BushMultiMesh, EdgePineMultiMesh | FernMultiMesh, LeafLitterMultiMesh, FlowerBMultiMesh (+ mushrooms, logs, boulders, bushes) | GrassMultiMesh 520, GrassTuftsMultiMesh 150 |
| desert (3) | FlowerMultiMesh/BushMultiMesh/EdgePineMultiMesh hidden, PebbleMultiMesh visible | PebbleMultiMesh (+ cacti, barrel cacti, dry shrubs, tumbleweeds, sandstone, bones) | GrassMultiMesh 520, DuneGrassMultiMesh 170 |
| swamp (2) | FlowerMultiMesh/EdgePineMultiMesh hidden, PebbleMultiMesh/BushMultiMesh visible | LilyPadMultiMesh (+ reeds, cattails, puddles, moss clumps, dead trees, roots, mushrooms) | GrassMultiMesh 520, GrassTuftsMultiMesh 60 |

Default visibility counts changed: forest hides 1 default Dressing child (was 2),
desert hides 4 paths incl. `Forests` (was 5), swamp hides 3 paths incl. `Forests`
(was 4); meadow hides 0. `Dressing/FlowerMultiMesh` and `Dressing/PebbleMultiMesh`
survive for every biome.

## Tests Updated

- `tests/unit/test_environment_visuals.gd` (+12/-7):
  - `GrassMultiMesh` removed from expected default MultiMeshes; surviving
    `FlowerMultiMesh`, `PebbleMultiMesh`, `BushMultiMesh`, `EdgePineMultiMesh`
    still checked for instance colours/counts/shadow flags.
  - Added explicit `assert_null(dressing.get_node_or_null("GrassMultiMesh"))` and
    `GrassTuftsMultiMesh` absence; terrain-footprint check now runs on surviving
    flat dressing (`FlowerMultiMesh`, `PebbleMultiMesh`).
- `tests/unit/test_biome_grounds.gd` (+62/-10):
  - `HIDDEN_PATHS` and `PROP_PREFIXES` synced with production (no grass/dune keys).
  - `test_palettes_and_specs_are_complete_and_distinct`: prop-count floor relaxed
    from `> 3` to `>= 3` (meadow now has 3 specs).
  - New `test_grass_tuft_layers_are_removed_for_every_biome`: for meadow, forest,
    desert, swamp asserts spec lacks `grass_tufts`/`dune_grass`, `Dressing/` and
    `BiomeDressing/` have no `GrassMultiMesh`/`GrassTuftsMultiMesh`/`DuneGrassMultiMesh`
    (`get_node_or_null` null and `find_children` count 0), surviving dressing nodes
    exist (11-12 paths per biome incl. flowers, clover, bushes, ferns, pebbles,
    cacti, reeds, lily pads), and painted ground `ShaderMaterial` keeps its biome
    `pattern_id`.
  - `test_default_dressing_visibility_is_toggled_not_deleted`: forest hidden count
    now 1; asserts `Dressing/GrassMultiMesh` is null for every biome.
- `tests/unit/test_visibility_culling.gd` (+13/-5):
  - FakeMap fixture and range expectations no longer include `GrassMultiMesh`;
    idempotent re-registration now exercises `FlowerMultiMesh`.
  - Added check that a synthetic `GrassMultiMesh` receives no visibility range
    (`visibility_range_end` stays 0.0).
- `tests/integration/test_visibility_culling_runtime.gd` (+3/-1):
  - `expected_ranges` drops `Dressing/GrassMultiMesh`; asserts
    `Dressing/GrassMultiMesh`, `BiomeDressing/GrassTuftsMultiMesh` and
    `BiomeDressing/DuneGrassMultiMesh` are absent on the real skirmish map.
- `tests/unit/test_fog_of_war_presentation.gd` (NOT edited — active FOW-VISION work):
  - It remains modified by another agent (+306/-4). It references `GrassMultiMesh`
    only as a synthetic StubMap fixture (lines ~626 and ~794) that the test builds
    itself, not via `ValleyDressing`/`ValleyBiomeDressing`; all 10 tests pass as-is.
    Optional fixture rename for the lead: line 626 `mm_instance.name = "GrassMultiMesh"`
    -> `"FlowerMultiMesh"`, line 794 `map.get_node("Dressing/GrassMultiMesh")`
    -> `map.get_node("Dressing/FlowerMultiMesh")`.
  - `tests/unit/test_fog_visibility_presentation.gd` has no grass-node references.

## Validation

All commands run from `/home/a/test/game` with Godot 4.8 stable.

1. Targeted suites (exact command from task):
   ```
   SUITES="res://tests/unit/test_environment_visuals.gd,res://tests/unit/test_biome_grounds.gd,res://tests/unit/test_visibility_culling.gd,res://tests/integration/test_visibility_culling_runtime.gd,res://tests/unit/test_fog_of_war_presentation.gd,res://tests/integration/test_map_archetypes.gd" timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
   ```
   Result: exit 0, `SUITES: 62 tests, 0 failed`; grep for `FAIL` = 0 matches,
   `SCRIPT ERROR` = 0 matches (log: `/tmp/opencode/grass_removed_suite3.log`).
   Per suite: environment_visuals 3/3, biome_grounds 12/12, visibility_culling 18/18,
   visibility_culling_runtime 8/8, fog_of_war_presentation 10/10, map_archetypes 11/11.
   (An earlier run `grass_removed_suite2.log` had 1 failure, the meadow `spec.size() > 3`
   fixture, fixed above.)
2. Extra regression check (ValleyGround.apply_to_map consumer):
   `SUITES="res://tests/unit/test_backdrop_edge.gd" ...` -> `SUITES: 6 tests, 0 failed`
   (`/tmp/opencode/grass_removed_backdrop.log`).
3. Code hygiene run LAST:
   `SUITES="res://tests/unit/test_code_hygiene.gd" ...` -> `SUITES: 4 tests, 0 failed`
   (`/tmp/opencode/grass_removed_hygiene.log`). Script sizes:
   `valley_dressing.gd` 530, `valley_biome_dressing.gd` 842, `valley_ground.gd` 772,
   `visibility_culling_controller.gd` 977 (all <= 1000 budget).

### Rendered visual check

Capture script: `/tmp/opencode/grass_removed_capture.gd` (1600x900, real
`skirmish_match.tscn` with `MatchSetupState.configure(..., "duel", ...)`, AI off,
fog off). Run:
```
DISPLAY=:2 timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game --script /tmp/opencode/grass_removed_capture.gd
```
Result: exit 0, 16 PNGs at 1600x900 in `/tmp/opencode/grass_removed/`
(log: `/tmp/opencode/grass_removed_capture.log`):
- `meadow_01_rts_start.png`, `meadow_02_camp_mid.png`, `meadow_03_ground_close.png`, `meadow_04_wide.png`
- `forest_01_rts_start.png`, `forest_02_camp_mid.png`, `forest_03_ground_close.png`, `forest_04_wide.png`
- `desert_01_rts_start.png`, `desert_02_camp_mid.png`, `desert_03_ground_close.png`, `desert_04_wide.png`
- `swamp_01_rts_start.png`, `swamp_02_camp_mid.png`, `swamp_03_ground_close.png`, `swamp_04_wide.png`

Runtime audit printed by the capture:
- meadow: `removed_found=[]`, `dressing_mm=[FlowerMultiMesh, PebbleMultiMesh, BushMultiMesh, EdgePineMultiMesh]`, `biome_mm=[WildflowerStemsMultiMesh, WildflowerBloomsMultiMesh, CloverPatchMultiMesh]`
- forest: `removed_found=[]`, `biome_mm=[FernMultiMesh, LeafLitterMultiMesh, FlowerBMultiMesh]`
- desert: `removed_found=[]`, `biome_mm=[PebbleMultiMesh]`
- swamp: `removed_found=[]`, `biome_mm=[LilyPadMultiMesh]`

Visual inspection (meadow/forest/desert/swamp close + wide shots): ground reads as
clean painted terrain (meadow grass wash with clover and wildflowers; dark forest
moss/duff with leaf litter, ferns, mushrooms; clean sand with cacti, dry shrubs,
tumbleweeds, sandstone, bones, pebbles; wet swamp floor with puddles, reeds, cattails,
lily pads, dead trees, moss clumps). No grass-tuft speckle layer remains.

## External Follow-Ups for Lead

1. `tests/unit/test_fog_of_war_presentation.gd` (actively edited by FOW-VISION):
   optional fixture rename `GrassMultiMesh` -> `FlowerMultiMesh` at lines ~626/~794
   as described above. Tests already pass without the rename.
2. `docs/VISIBILITY_CULLING_CONTRACT.md` line 14 still documents a `GrassMultiMesh`
   34 m visibility cutoff; remove that entry from the contract text.
3. `docs/BIOME_GROUND_CONTRACT.md` line 17 still describes `GrassMultiMesh`-style
   grass / grass tufts / pale dune grass tufts as biome dressing; update wording to
   reflect the removal.
4. `docs/CODEBASE_MAP.md` line 947 lists `GRASS_TUFT_COUNT` and `TUFT_COLORS` under
   `ValleyDressing` consts; regenerate or edit that entry.
5. `scripts/presentation/content/building_core_hall_factory.gd:78` comment mentions
   "grass tufts" on the Town Center base — that is building decoration, untouched
   and out of scope.
6. Historical notes (`docs/integration/atmosphere_polish.md`,
   `docs/integration/map_bounds_void.md`) mention old grass tufts; left as history.
