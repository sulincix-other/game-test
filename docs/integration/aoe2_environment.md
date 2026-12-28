# AoE2-Inspired Environment Pass + Tree Trunk Ribbon Removal

Date: 2026-12-27
Scope: presentation-only. No simulation, collision, navigation, network, or data `.tres` changes. No git commit or push.

## 1. Goal & Constraints

Two requests are covered by this note:

1. **Environment pass (ENV-AOE2):** "zemin ve diğer çevre elemanları için age of empires 2 referans al ama mevcut tarzı koru" — use
   Age of Empires II as a *composition/layering/readability* reference for ground, dressing, water, backdrop,
   and resource visuals, while keeping Wars of Zurna's procedural low-poly medieval-fantasy golden-hour style.
2. **Follow-up tree request:** "ağaçların gövdesindeki halkayı kaldır." — remove the team-blue ribbon/ring from
   tree trunks (all four species + stump remnant). Trunks, bark, axe notches, wood chips, canopies, and stump
   growth rings stay.

Hard constraints kept:

- Borrow only composition, layering, clustering, proportion, and readability ideas from AoE2. No AoE2 assets,
  textures, models, sounds, or realistic/isometric pre-rendered art were imported or copied.
- All geometry stays project-authored primitives, vertex colours, and the existing procedural shaders/palette
  (`PlaceholderPalette`, golden-hour lighting, low-poly silhouettes).
- Ground grass-tuft layers stay removed (`GrassMultiMesh`, `GrassTuftsMultiMesh`, `DuneGrassMultiMesh` absent,
  no `grass_tufts`/`dune_grass` spec keys).
- No physics/collision/navigation/light/camera nodes were added under dressing, water, backdrop, or resources.
- Unowned files listed in §4.2 were not modified. Unowned map/gallery work by other agents was preserved.

## 2. Sources & Inferences

These were read as design references only; nothing was copied into the repository. All observations were
translated into original procedural geometry/shader behaviour.

| Source | What was taken / inferred |
|---|---|
| <https://steamsolo.com/guide/age-of-empires-ii-definitive-edition-50> | Terrain read comes from broad painted colour zones and contrast between grass, dirt, and water edges; avoid noisy per-pixel ground detail. |
| <https://steamcommunity.com/sharedfiles/filedetails?id=1135697756> | Clustered props/forests read better than evenly sprinkled scatter; keep clearings and readable silhouettes. |
| <https://support.ageofempires.com/hc/en-us/articles/6106133864980-Placing-Ground-Textures> | Terrain textures are layered in patches with soft transitions rather than uniform coverage. |
| <https://forums.ageofempires.com/t/some-random-map-scripts-ive-created/221035> | Resource/forest placement clusters around anchors; biome identity is carried by grouped prop families. |
| <https://www.gamedeveloper.com/design/rebuilding-a-classic-in-i-age-of-empires-ii-definitive-edition-i-> | Remake readability: strong value separation, silhouette first, restrained surface noise, clear water/shore hierarchy. |
| <https://www.gamestar.de/artikel/remake-age-of-empires-2-alles-neu-gebaut,3348128.html> | Layered vegetation walls and dark forest edges frame the playable field; unit/resource readability matters at RTS zoom. |
| <https://textures.spriters-resource.com/pc_computer/ageofempiresii/asset/390693> | Palette/contrast reference only (shoreline/shallow bands, foam lace); no texture pixels imported. |
| <http://aoe2bylazu.blog.fc2.com/blog-entry-91.html> | Ground transitions use feathered earth/grass borders and sparse trampled wear patches. |
| <https://forums.ageofempires.com/t/guide-how-to-create-a-realistic-map/85248> | Edge trees are layered in staggered rows with taller/darker rear silhouettes; water edges need foam/shallow separation. |

Inferences applied to Wars of Zurna's style: keep everything low-poly and procedural; fake depth with vertex
colours, value steps, and broad noise washes; cluster props/resources instead of uniform scatter; frame the
playable area with darker layered tree walls; keep team-blue claim accents on resource nodes only.

## 3. Before / After by System

### 3.1 Ground shader — `scripts/presentation/environment/valley_ground.gd`

- **Meadow:** replaced per-pixel blade streaks, tip/dot stipple, and wildflower flecks with broad painterly
  grass washes, warm/cool fields, a golden-hour light sweep, soft wind-combed fbm shading, and feathered
  earth/grass borders. Added `soil_zone` / `soil_rim` wear patches inside the shader (soft centres, faint
  sunlit rims), while preserving authored camp/trail vertex colours and the `pattern_id`/`tint_*` shader API.
- **Desert:** replaced high-frequency grain stipple with soft wind-combed fbm bands and broad dune drifts.
- **Dressing specs:** added `soil_patches` counts: meadow 8, forest 8, desert 6, swamp 7. Existing spec
  counts for wildflowers (30), clover (26), bushes, cacti, reeds, etc. remain; no grass keys exist.
- **Backdrop tint:** `_apply_backdrop_tint` now also tints the new forest wall via the `"trees"` data entry.

### 3.2 Soil patches, clustered dressing, and winding — `valley_biome_dressing.gd`, `valley_biome_props.gd`, `valley_dressing.gd`

- **New soil patches:** `BiomeDressing/SoilPatch_01..N` are plain `MeshInstance3D` visual nodes
  (4 mesh variants, 180 vertices each, flat y ≈ 0.032 m, max height ≤ 0.05 m, ≥ 4 graded tones from warm
  browns `#4d3c27` / `#6b5637` / `#806a45`, shadow casting off, terrain-hugging, horizontal scale 0.4–1.0).
  They cluster in tight groups (nearest-neighbour median ≤ 1.3 m, ≥ 99.9% within 2.5 m) and respect all
  clearing rules (spawn, ford, trail, water).
- **Clustered scatter:** `_scatter_clustered` now anchors a cluster centre (not only ring offsets), places
  members within `[max(spread_min, min_gap), spread_max]`, and attaches leftover/blocked points to existing
  cluster anchors instead of falling back to unclustered scatter. Plain scatter is only used when no spots
  were placed at all. Default pebble scatter in `valley_dressing.gd` now clusters as well.
- **Winding fix:** `ValleyBiomeProps.face()` computes the face cross product and swaps vertices `b`/`c` when
  `cross.dot(n) > 0` so the front face matches Godot's clockwise convention. A probe over the generated
  probe meshes reported 0 inverted meshes; this fixes soil/clover/lily/wildflower/reed/cattail meshes that
  were previously lit from inside-out and read too dark.

### 3.3 Lake and shoreline — `scripts/presentation/environment/valley_water.gd`

- **Lake bands:** expanded from 8 to 9 concentric colour/alpha rings with extra turquoise shallow bands at
  0.86 and 0.94 of edge radius; lake mesh stays planar at `water_level` (±0.001 m), now 4,320 vertices.
  Measured shallow-band mean luma 0.425 vs deep-centre 0.174 (> 1.5× brighter, test-asserted).
- **Foam:** outer rim plus a broken inner lace ring; 804–840 vertices, peak alpha 0.56 (soft, within
  0.45–0.75), hovering just above water level, broken into ≥ 24 active shoreline columns with ≥ 0.7 m span.
- **Shore dressing:** `LakeReeds` fills 10 dense clusters (1,824–2,304 vertices), `LakeRocks` places
  companion stones around 4 anchor boulders (16 blobs, 960 vertices), and `LakeLilies` keeps 7–14 pads.
- River/pond/ocean builders, foam rules, and existing test contracts are unchanged.

### 3.4 Layered backdrop forest wall — `scripts/presentation/environment/valley_backdrop.gd`

- Added `Backdrop/BackdropForestWall`: a dark, tall silhouette mesh behind the playable tree belt, composed
  of a hedge row at ~10.4 m offset plus three staggered conifer/broadleaf rows at 15.0 / 22.5 / 32.0 m, with
  row heights 7–10 m / 9–12.5 m / 11–15.5 m. Real-map vertex counts: 11,616 (meadow), 12,282 (forest),
  12,390 (desert), 12,522 (swamp).
- Value layering: wall mean luma 0.078 vs tree-belt 0.126 (test requires wall ≤ 0.11 and < 0.8× treeline),
  > 200 distinct authored colours, grounded within the backdrop band, deterministic rebuild, 0 physics.
- `tests/unit/test_backdrop_edge.gd` `GRADIENT_NODES` now includes `BackdropForestWall` so biome tint
  remapping covers it; `tests/unit/test_biome_grounds.gd` `PROP_PREFIXES` includes `soil_patches`.

### 3.5 AoE2-inspired resource clusters — `scripts/presentation/content/placeholder_model_factory.gd`

- `build_structure_model()` intercepts `resource.wood`, `resource.stone`, `resource.gold`, and
  `resource.berry`; all other keys stay delegated to `StructureModelFactory`. Root names are preserved:
  `WoodResourceModel`, `StoneResourceModel`, `GoldResourceModel`, `BerryBushResourceModel`.
- Wood: pyramid log pile with pale cut ends and rope lashings beside a mossy axe stump with a blue forester
  accent (51 meshes, height 1.43 m, half-extent ≤ 2.2 m). Stone: compact `RockCluster` with chiselled quarry
  blocks, moss caps, pickaxe and blue claim post (34 meshes, height 1.73 m, half-extent ≤ 2.0 m). Gold:
  packed `GoldOreCluster` with bright veins, timber brace and blue marker (41 meshes, height 1.57 m).
  Berry: layered `BushClump` with red/purple berries, white blossoms, plus a separate woven `Basket` pick
  anchor with blue ribbon (66 meshes, height 1.31 m, half-extent ≤ 1.15 m).
- These keep the team-blue claim accent, required materials, deterministic rebuilds, and resource contract
  bands (base y −0.45..0.25, mesh/material signatures distinct across all 121 models).

### 3.6 Culling controller split — `visibility_culling_controller.gd`, `visibility_culling_ranges.gd`

- Extracted the decorative MultiMesh distance table into new `VisibilityCullingRanges`
  (`configure_multimesh_ranges(map)`); behaviour unchanged, margin 2.0 m. Current cutoffs (lifted
  2026-12-28 for the 60 m RTS camera): `FlowerMultiMesh` 90 m, `PebbleMultiMesh` 90 m, `BushMultiMesh` 95 m,
  `EdgePineMultiMesh` 110 m (originally 34 / 30 / 40 / 46 m). No new MultiMesh names were added to the table.
- `visibility_culling_controller.gd` is now 999 split-elements (budget 1000; new file 33 lines), preserving
  the `SceneryDetailLod.count_stamped(_map)` FOW hook and runtime culling tests.

### 3.7 Tree trunk ribbon removal (follow-up request)

- **Removed from `scripts/presentation/content/forest_model_factory.gd`:**
  `_add_ribbon()` (torus `team_blue` band, `team_blue_light` knot, `gold_bright` box, hanging tails/prism),
  its pine/oak/birch/maple calls, the `_add_notch_and_ribbon()` wrapper, and the stump `RibbonRemnant`
  group (4 meshes). Header/section comments now state no ribbon or ring wraps trunks.
- **Kept:** bark trunks, root flares, branch/bark ridges, `AxeNotch` wedge cuts with pale timber, `Chips`
  wood chips, all bough/crown/canopy/autumn-crown geometry and palette, stump `CutScar`, chips, and the
  three concentric growth-ring tori on the stump cut top (y = 0.502, `ring_wood` / `log_end` / `wood_light`).
- **Stump growth-ring decision:** retained after inspecting close-ups `tree_stump_closeup.png` and
  `tree_stump_top.png` at 1600×900 — the three tori read as concentric amber/cream growth rings around the
  dark pith on the flat cut surface, not as a trunk band. Stump cut-surface test also checks y ≥ 0.49.
- **Structural evidence (probe + captures):**

  | Key | Meshes before → after | Tori | `team_blue` | `Ribbon`/`RibbonRemnant` | Height / notch y |
  |---|---|---|---|---|---|
  | `resource.tree_pine` | 56 → 50 | 0 | false | false | 8.5 m / 1.26 m |
  | `resource.tree_oak` | 51 → 45 | 0 | false | false | 9.1 m / 1.63 m |
  | `resource.tree_birch` | 46 → 40 | 0 | false | false | 8.9 m / 1.40 m |
  | `resource.tree_maple` | 41 → 35 | 0 | false | false | 9.0 m / 1.52 m |
  | `resource.stump` | 36 → 32 | 3 (cut top) | false | false | 0.55 m / — |

- **Tree dispatch/scan result:** `PlaceholderModelFactory` tree keys (`resource.tree_*`, `resource.stump`)
  delegate through `StructureModelFactory` (lines 60–61) to `ForestModelFactory`. Read-only scans found no
  torus/ribbon/collar trunk ring in `scripts/presentation/environment/valley_forests.gd` (it builds from
  `PlaceholderModelFactory.build_model()`), edge pines (`_merged_pine_mesh()` in `valley_dressing.gd`, cone
  trunk + cone tiers), broadleaf trunks, or backdrop treeline/wall vertex geometry. Saplings are covered by
  the new `test_forest_visuals.gd` no-torus/no-team-blue assertions (5/5 pass).
- **Stale comments left untouched (unowned):** `scripts/presentation/performance/scenery_detail_lod.gd:7`,
  `scripts/entities/skirmish/resource_node_entity.gd:434`, `scripts/presentation/content/structure_model_factory.gd:794`
  still mention ribbon/collar (docs only; not tree-trunk geometry). `placeholder_model_factory.gd` blue
  accents/comments on the wood stump and berry basket are resource-node claim accents, not tree trunks.
- **Unowned test conflict resolved minimally:** `tests/unit/test_content_models.gd` previously asserted
  team-blue ribbon/Ribbon/RibbonRemnant on trees and team recolor for forest keys. Per the newer user
  request, the forest assertions now require no `placeholder_team_blue`, no `Ribbon`/`RibbonRemnant`, 0 tori
  on non-stump species, 3 cut-top tori on the stump (y ≥ 0.49), and neutral forest models in the team-recolor
  test while still checking their palette materials and keeping `checked == 78`. Other agents' uncommitted
  edits in that file (121-model/town-center/house/tree-scale counts) were preserved.

## 4. Files

### 4.1 Created / modified by this work

| File | Change |
|---|---|
| `scripts/presentation/environment/valley_ground.gd` | Shader washes/soil zones/desert bands; `soil_patches` specs; wall tint; (773 lines). |
| `scripts/presentation/environment/valley_biome_dressing.gd` | Clustered scatter hardening; `_add_soil_patches`; soil patch calls per biome; (931 lines). |
| `scripts/presentation/environment/valley_biome_props.gd` | `soil_patch_mesh()` (4 variants); `face()` winding fix; (378 lines). |
| `scripts/presentation/environment/valley_dressing.gd` | Default pebble clustering; (542 lines). |
| `scripts/presentation/environment/valley_water.gd` | Expanded lake bands, shallow turquoise band, lace foam, reed/rock clustering; (885 lines). |
| `scripts/presentation/environment/valley_backdrop.gd` | `BackdropForestWall` layered silhouette mesh; (880 lines). |
| `scripts/presentation/performance/visibility_culling_controller.gd` | Delegates MultiMesh ranges; 999 split-elements. |
| `scripts/presentation/performance/visibility_culling_ranges.gd` | **New** MultiMesh range table/helper; 2026-12-28 zoom lift (33 lines). |
| `scripts/presentation/content/placeholder_model_factory.gd` | AoE2-style wood/stone/gold/berry resource cluster builders (+242 lines). |
| `scripts/presentation/content/forest_model_factory.gd` | Removed trunk ribbons/notch wrapper/stump remnant; kept notches/chips/growth rings. (Working tree also has pre-existing uncommitted tree-proportion code from other agents, preserved.) |
| `tests/unit/test_aoe2_environment.gd` | **New** 602-line, 7-test ENV-AOE2 suite. |
| `tests/unit/test_biome_grounds.gd` | `PROP_PREFIXES` includes `soil_patches` (+4). |
| `tests/unit/test_backdrop_edge.gd` | `GRADIENT_NODES` includes `BackdropForestWall` (+1/−1). |
| `tests/unit/test_forest_visuals.gd` | Added no-ribbon/no-torus/no-team-blue assertions across decorative trees and saplings (+16/−1). |
| `tests/unit/test_content_models.gd` | Unowned conflict: ribbon/team-blue assertions updated for neutral forests (see §3.7). |
| `docs/integration/aoe2_environment.md` | This report. |

### 4.2 Read-only / not modified

`scripts/presentation/environment/valley_forests.gd`, `scripts/domain/maps/map_generator.gd` and map
archetypes/`map_size_preset.gd`/`map_resource_layout.gd`, `scripts/presentation/skirmish/skirmish_*`,
`skirmish_world.gd`/`match.gd`/`hud*`, `data/**/*.tres`, `tests/unit/test_fog_of_war_presentation.gd`,
`docs/GAME_DESIGN.md`, `docs/PROJECT_SCORECARD.md`, `docs/integration/LEAD_CHECKLIST.md`, AOE2-VISUAL docs
(not present in the workspace), and unrelated files edited by other agents.

## 5. Node Counts and Fog-Managed Paths

Real skirmish map audit (seed 1 meadow / 4 forest / 3 desert / 2 swamp), `BiomeDressing` at origin:

| Biome | `BiomeDressing` children | `SoilPatch_*` | Wall vertices |
|---|---|---|---|
| meadow | 19 (2 wildflower MMs + clover MM + 8 bushes + 8 soil) | 8 | 11,616 |
| forest | 95 (3 MMs + 44 mushrooms + 6 fallen logs + 14 moss boulders + 20 bushes + 8 soil) | 8 | 12,282 |
| desert | 139 (16 cacti + 26 barrel cacti + 46 dry shrubs + 10 tumbleweeds + 24 sandstone + 10 bones + pebble MM + 6 soil) | 6 | 12,390 |
| swamp | 242 (74 reeds + 44 cattails + 28 puddles + 40 moss clumps + 12 dead trees + lily MM + 18 roots + 18 mushrooms + 7 soil) | 7 | 12,522 |

Budget tests: `BiomeDressing` ≤ 24 / 110 / 155 / 255, `WaterPolish` ≤ 250, `Backdrop` ≤ 12; no grass
`MultiMeshInstance3D` named `Grass*`.

**Exact fog-managed container paths (no fog script changes were needed):**

- `TestValley/BiomeDressing/SoilPatch_01..N` (8/8/6/7) — plain `MeshInstance3D` nodes directly under the
  non-skipped, zero-position `BiomeDressing`, so fog fans out to them.
- `TestValley/BiomeDressing/<all biome MultiMeshes and prop nodes>` — same non-skipped container.
- `TestValley/WaterPolish/LakeReeds`, `TestValley/WaterPolish/LakeLilies`,
  `TestValley/WaterPolish/LakeRocks` — direct `WaterPolish` children not in
  `FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN`, so they are fog-tracked; `LakeWater` and `LakeFoam`
  stay in the skip list as before.
- `TestValley/Backdrop/BackdropForestWall` — under `Backdrop`, which is in `SKIP_MAP_CHILDREN`; it stays
  visible/tinted with the backdrop, not toggled per fog cell.

## 6. Validation

Godot: `/home/a/test/Godot_v4.8-stable_linux.x86_64` (4.8 stable), run from `/home/a/test/game`.

1. **Final owned/tree/model/fog/map suite batch**
   ```
   SUITES="res://tests/unit/test_environment_visuals.gd,res://tests/unit/test_biome_grounds.gd,res://tests/unit/test_water_visuals.gd,res://tests/unit/test_backdrop_edge.gd,res://tests/unit/test_visibility_culling.gd,res://tests/unit/test_aoe2_environment.gd,res://tests/unit/test_forest_visuals.gd,res://tests/unit/test_forests.gd,res://tests/unit/test_tree_chopping.gd,res://tests/integration/test_visibility_culling_runtime.gd,res://tests/unit/test_content_models.gd,res://tests/unit/test_fog_of_war_presentation.gd,res://tests/integration/test_map_archetypes.gd" \
     timeout 480 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
   ```
   Result: `SUITES: 111 tests, 4 failed` (log `/tmp/opencode/aoe2_final_batchB.log`).
   - Pass: `test_environment_visuals.gd` 3/3, `test_biome_grounds.gd` 12/12, `test_water_visuals.gd` 6/6,
     `test_backdrop_edge.gd` 6/6, `test_visibility_culling.gd` 18/18, `test_aoe2_environment.gd` 7/7,
     `test_forest_visuals.gd` 5/5, `test_forests.gd` 2/2, `test_visibility_culling_runtime.gd` 8/8,
     `test_fog_of_war_presentation.gd` 10/10.
   - `test_tree_chopping.gd` 2/3: **unowned** authored-layout contract fails (`Expected 24, got 54`
     choppable trees; four wood stacks 9.67–11.73 m from spawn vs ≤ 9 m) while species/chop tests pass.
   - `test_content_models.gd` 19/20: all tree/stump ribbon assertions, 121-key/121-model checks,
     resource/team-color checks pass. **Unowned** gallery-layout test
     `test_gallery_models_and_labels_fit_1600x900_frame` fails with all front-row labels at NDC y ≈ −1.05
     (heroes, resources, trees). Ribbon removal does not change any tree/stump AABB or gallery row layout:
     an A/B probe rebuilding ribbon geometry produced identical row 9 `z=93.3`, `label_z=98.3` and tree
     bounds. Root cause is the unowned 121-model content-gallery layout/camera fit, not tree geometry.
   - `test_map_archetypes.gd` 9/11: **unowned** map-recovery work in progress (`ponds/island one forest zone
     per spawn`: 6/12/18/24 vs 2/4/6/8; `layout total`: 204/148/76/104 vs expected 104/45). Map files
     (`map_resource_layout.gd`, `map_generator.gd`, `map_archetype_builder.gd`) were being edited concurrently
     by the map agent.

2. **Content validator**
   ```
   timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd
   ```
   Result: `RESULT: PASSED (0 error(s), 0 warning(s))`; 186 `.tres` resources loaded, 8 registries / 149
   entries, 16 info findings (log `/tmp/opencode/aoe2_validator_final.log`).

3. **Code hygiene — run last after all script edits**
   ```
   SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
   ```
   Result: `SUITES: 4 tests, 0 failed` — public typing, ≤ 1000-line script budget, discoverable scripts and
   no TODO/FIXME/HACK/print markers all pass (log `/tmp/opencode/aoe2_code_hygiene_last.log`).

4. **Capture harnesses (1600×900, `DISPLAY=:2`)**
   - `/tmp/opencode/aoe2_environment_capture.gd` → 48 real-match shots across 4 biomes into
     `/tmp/opencode/aoe2_environment/` (log `/tmp/opencode/aoe2_env_capture5.log`); baseline 16 shots in
     `/tmp/opencode/grass_removed/`.
   - `/tmp/opencode/tree_ring_capture.gd` → 7 tree/stump shots into `/tmp/opencode/aoe2_environment/`:
     `tree_pine_closeup.png`, `tree_oak_closeup.png`, `tree_birch_closeup.png`, `tree_maple_closeup.png`,
     `tree_stump_closeup.png`, `tree_stump_top.png`, `tree_lineup_no_rings.png`
     (log `/tmp/opencode/tree_ring_capture.log`).
   - Total `/tmp/opencode/aoe2_environment/`: 55 PNGs (48 environment + 7 tree).

5. **Multiplayer:** dedicated-server / two-client scenarios were **not run**. This pass is client-side
   presentation/environment geometry only (no RPC, simulation, ownership, or fog logic changes); no
   gameplay authority was touched.

## 7. Visual Verification Summary

- **Environment shots:** per biome `01_rts_start`, `02_camp_mid`, `03_ground_close`, `04_wide`,
  `05_resource_{gold,berry,wood,stone}`, `05_soil_patch`, `06_lake_shore`, `07_edge_wall`, `08_backdrop_wall`.
  Soil patches now read warm brown with feathered edges and proper lighting; clustered dressing groups hold
  together; resources read as compact readable clusters; lake shows turquoise shallows, lace foam and
  clustered shore rocks/reeds; backdrop forest wall layers a dark silhouette row behind the tree belt.
- **Tree close-ups:** pine/oak/birch/maple trunks show bark, root flares, axe notch and chips with **no
  ribbon, torus band, or team-blue material**; front-view lineup confirms all species + stump read neutral.
  Stump close-ups confirm the three cut-top growth-ring tori look correct (kept) and no `RibbonRemnant`.

## 8. Limitations & Remaining Work

- **AOE2-VISUAL handoff docs absent:** `docs/AOE2_VISUAL_REFERENCE.md` and
  `docs/integration/aoe2_visual_layout.md` do not exist in the workspace; tree-proportion changes in
  `forest_model_factory.gd` / tall-tree expectations in `test_content_models.gd` come from concurrent
  workstream and were preserved, not overwritten.
- **Skirmish void edge hides the wall:** unowned `MapEdgeVoid` hides `Backdrop` and outside-bounds scenery to
  keep the black-void skirmish edge. `BackdropForestWall` is visible only when the void is detached (capture
  `08_backdrop_wall` hides `MapEdgeVoid` and calls `_restore_hidden_scenery()`). Lead should decide whether
  the wall should stay visible at the void edge; no unowned void code was changed.
- **Unowned failing tests:** `test_map_archetypes` (2) and `test_tree_chopping` (1) are driven by the active
  map-recovery agent's layout changes; `test_content_models` gallery-fit (1) is an unowned 121-model gallery
  layout/camera issue (A/B probe shows ribbon removal does not affect layout). None involve environment or
  tree-ribbon code.
- **Stale ribbon comments in unowned files** (`scenery_detail_lod.gd`, `resource_node_entity.gd`,
  `structure_model_factory.gd`) remain; only comments mention ribbon/collar, no tree-trunk geometry.
- **Stump growth rings** are kept by visual decision; if the lead wants the stump completely torus-free,
  remove the three `PlaceholderPalette.torus` calls in `_build_stump()` and update the two stump assertions
  in `test_content_models.gd`/`test_forest_visuals.gd`.
- Suggested next smallest tasks: content-gallery layout recalibration (unowned), map-recovery test fixtures
  (unowned), and alignment with the AOE2-VISUAL handoff docs once published.

## 9. Follow-up 2026-12-28: RTS Max-Zoom MultiMesh Range Lift

`CAMERA-ZOOM` raised the RTS camera (`rts_camera_controller.gd`, `skirmish_match.tscn`) to
`max_distance = 60 m`, `starting_distance = 32 m`, runtime `Camera3D.far = 400 m`. The old decorative
cutoffs (`Flower` 34, `Pebble` 30, `Bush` 40, `EdgePine` 46 m; margin 2 m) culled all four cover layers at
max zoom (nearest visible ground ~47.6 m). `VisibilityCullingRanges.MULTIMESH_RANGES` now uses:

| MultiMesh | Old range | New range | Margin |
|---|---|---|---|
| `FlowerMultiMesh` | 34 m | 90 m | 2 m |
| `PebbleMultiMesh` | 30 m | 90 m | 2 m |
| `BushMultiMesh` | 40 m | 95 m | 2 m |
| `EdgePineMultiMesh` | 46 m | 110 m | 2 m |

- No other MultiMesh names were added (still 4 entries; runtime test asserts every unrelated MultiMesh keeps
  `visibility_range_end <= 0`). FOW hooks, forest volumes, instance hiding, and 2 m margin are unchanged.
- Tests updated for exact values: `tests/unit/test_visibility_culling.gd` (range expectations + idempotent
  re-apply 90 m) and `tests/integration/test_visibility_culling_runtime.gd` (runtime expectations; unrelated
  MultiMesh check retained).
- Re-run results: `test_visibility_culling` 18/18, `test_visibility_culling_runtime` 8/8,
  `test_fog_of_war_presentation` 10/10, `test_aoe2_environment` 7/7, `test_environment_visuals` 3/3
  (`SUITES: 46 tests, 0 failed`, log `/tmp/opencode/zoom_range_suites.log`; runtime suite emitted unrelated
  concurrent `ProceduralAnimator.set_spawn_pop_enabled` script errors). Content validator: PASSED,
  193 `.tres`, 0 errors / 0 warnings (`/tmp/opencode/zoom_range_validator.log`). `test_code_hygiene.gd`
  ran last: **2 tests failed, 2 passed** (`/tmp/opencode/zoom_range_code_hygiene.log`), both on unowned files
  under concurrent edits: `test_public_functions_are_fully_typed` flags one-line public functions
  `get_mode_name()` / `clear_sync_hook()` / `has_visual_root()` in
  `scripts/presentation/animation/procedural_animator.gd` (hygiene signature scan misparses their bodies), and
  `test_script_size_budget` flags `scripts/entities/skirmish/resource_node_entity.gd` at 1,011 lines
  (budget 1,000). None of this pass's files are listed; discoverability and TODO/FIXME/HACK/print checks pass.
- Max-zoom capture at 60 m (meadow seed 1, 1600×900): `/tmp/opencode/aoe2_environment/zoom60_flowers_bushes.png`
  (harness `/tmp/opencode/zoom60_capture.gd`, log `/tmp/opencode/zoom60_capture.log`). Probe at camera
  distance 59.9 m: `FlowerMultiMesh` 96 instances visible (`range_end=90`, nearest 51.3 m),
  `PebbleMultiMesh` 112 (nearest 50.7 m), `BushMultiMesh` 40 (nearest 48.0 m); decorative cover is back in
  the rendered shot. `EdgePineMultiMesh` has `range_end=110` but `visible=false` in-match because unowned
  `MapEdgeVoid` hides edge belts (`map_edge_void.gd:404`) and the whole `Backdrop`; `map_edge_void.gd` was
  not edited. Total `/tmp/opencode/aoe2_environment/`: 56 PNGs.

