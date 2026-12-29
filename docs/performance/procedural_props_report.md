# Procedural Building Prop Details (PropBuilder)

## Scope and files
Presentation-only low-poly yard props for real building models (match, network
views, build ghosts, gallery, thumbnails, building review). No gameplay,
collision, physics, navigation, HUD, environment, map, data or test files were
touched. No commit/push.

Owned files changed/added:
- `scripts/presentation/content/prop_builder.gd` (new, 412 lines, `class_name PropBuilder`)
- `scripts/presentation/content/wave2_structure_factory.gd` (Farm/Mill hooked via `PropBuilder.decorate`)
- `scripts/presentation/content/house_structure_factory.gd` (House hooked)
- `scripts/presentation/content/building_core_hall_factory.gd` (Town Center hooked)
- `docs/performance/procedural_props_report.md` (this file)

Auto-generated side effect: `scripts/presentation/content/prop_builder.gd.uid`
(untracked, not staged).

Hook points (single source for every consumer): all callers
(`PlaceholderModelFactory.build_model`, `building_thumbnail_cache`,
`network_entity_view`, `network_build_ghost`, `skirmish_build_placer`,
`content_gallery`, `building_review`) route through `StructureModelFactory` /
`PlaceholderModelFactory`, so props appear in live matches, network building
views, build ghosts/previews, HUD thumbnails, gallery and close-up review
without further edits.

## PropBuilder API
`class_name PropBuilder extends RefCounted` — all functions static and typed.

| Function | Purpose |
|---|---|
| `build(building_key: StringName) -> Node3D` | Fresh `Node3D` root named `Props` with one merged `MeshInstance3D` per palette material (children `Prop_<mat>`), or `null` for unknown keys. Meshes are cached and shared per building key. |
| `decorate(model: Node3D, building_key: StringName) -> Node3D` | Appends `build(building_key)` to `model` once (guarded by meta `prop_builder_key`); returns `model`. Safe on null/unknown models. |
| `has_props(building_key: StringName) -> bool` | True when a prop set exists for the key. |
| `get_prop_keys() -> Array[StringName]` | Keys with props: `building.farm`, `building.mill`, `building.town_center`, `building.house`. |
| `get_stats(building_key: StringName) -> Dictionary` | Deterministic cost stats: `materials`, `meshes`, `nodes`, `triangles`, `primitives`. |
| `get_cache_stats() -> Dictionary` | `{"keys", "builds", "hits"}` for probes/diagnostics. |
| `clear_cache() -> void` | Drops baked mesh/stats caches and counters (probes/tests only). |

Implementation notes:
- Props are authored as palette primitives (`PlaceholderPalette.box/cylinder/
  prism/sphere/torus`, cached BoxMesh/CylinderMesh/PrismMesh/SphereMesh/TorusMesh,
  cached `StandardMaterial3D` palette) into a scratch `Node3D`, then baked via
  `SurfaceTool.append_from` into one merged `ArrayMesh` per palette material and
  cached statically per building key. Output nodes are only `Node3D` /
  `MeshInstance3D` with `material_override` pointing at shared palette materials;
  no scripts, collision shapes, physics bodies, navigation nodes or ambient
  metadata are created.
- Prop groups use neutral names (`FarmProps`, `MillProps`, `TownCenterProps`,
  `HouseProps`, `StrawBale`, `RoundBale`, `BannerPole`, merged leaves
  `Prop_<mat>`). None match `BuildingAmbientKit.rule_for` motion keywords, none
  collide with curated ambient spec node names/positions, and ambient motion
  counts are unchanged (probe: prop ambient hits = 0 before and after decorate).
- Materials are chosen from each host building's existing palette buckets where
  possible, so `StaticModelBatcher` adds zero new buckets for Town Center, Farm
  and House, and only two (`hay`, `rope`) for Mill. `team_blue*` materials are
  used on Town Center banner poles so `TeamColorApplier` tints them per team, and
  `StaticModelBatcher.canonical_material_key` keeps merged geometry shared.
- Props stay inside existing model AABB (probe delta = 0.0000 on all axes for all
  four buildings), so foundation slab extents, gallery row spacing and thumbnail
  camera framing are unchanged. Entrances/road sides stay clear: Farm front path
  corridor around x≈0 and Mill door approach around x=-0.22 are unfenced.

## Prop lists
- **Town Center** (64 primitives, 1416 tris): 6 stone walkway slabs flanking the
  front steps on the dark plinth rim + 4 flagstone strips along the hall flanks;
  3 wooden barrels (two left-rear flank, one right-front beside the path);
  stacked firewood (6 logs with cut ends, 2 rows) along the right keep wall;
  2 rear-corner flag poles with hanging team-blue swallow-tail banners, gold
  crossbars/finials and diamond emblems.
- **Farm** (69 primitives, 1344 tris): split-rail perimeter fences (back edge 7
  posts, left edge 4, right-rear 3, front-right 3; front path corridor left
  open); 1 round hay bale (hoops + end rings); 2 stacked rectangular straw bales
  (thatch body, twine); 3 tied flour sacks (canvas/cloth_cream) between the barn
  hay bale and round bale.
- **Mill** (67 primitives, 1340 tris): split-rail fences (back 5 posts, left 5,
  right-rear 3, front-left 2; door approach left open); 2 stacked straw bales +
  1 round hay bale in the left yard; 2 flour sacks + 1 small barrel tucked
  between the plinth and right fence.
- **House** (17 primitives, 564 tris): 3-log firewood stack along the left
  cottage wall; 2 tied grain sacks beside the existing front-left water barrel.
  (Existing woodpile, stump, barrel, picket fence and path are untouched.)

## Measured cost (headless probe `/tmp/opencode/procedural_props/probe.gd`)
| Building | Source primitives | Prop merged meshes (+root nodes) | Material buckets | Added tris | Meshes before batch (raw → +props) | Batched meshes (raw → +props) | Added batched meshes | Total tris (raw → +props) | AABB delta (x/y/z) | Ambient motion (total, prop hits) |
|---|---|---|---|---|---|---|---|---|---|---|
| Town Center | 64 | 12 (+1 = 13) | 12 (0 new vs baseline) | 1416 | 120 → 132 | 17 → 17 | 0 | 2128 → 3544 | 0 / 0 / 0 | 6, 0 |
| Farm | 69 | 7 (+1 = 8) | 7 (0 new) | 1344 | 123 → 130 | 25 → 25 | 0 | 2644 → 3988 | 0 / 0 / 0 | 2, 0 |
| Mill | 67 | 10 (+1 = 11) | 10 (2 new: hay, rope) | 1340 | 140 → 150 | 21 → 23 | 2 | 2866 → 4206 | 0 / 0 / 0 | 5, 0 |
| House | 17 | 4 (+1 = 5) | 4 (0 new) | 564 | 145 → 149 | 24 → 24 | 0 | 2592 → 3156 | 0 / 0 / 0 | 7, 0 |

- Determinism/sharing: two `PropBuilder.build(key)` calls return nodes sharing the
  same cached `ArrayMesh` resources (`deterministic_shared_first_mesh=true`);
  cache stats show 1 build per key then hits.
- Node classes in decorated models are only `Node3D` and `MeshInstance3D` (e.g.
  Town Center `{"MeshInstance3D":132,"Node3D":17}`, including original groups).
- `StaticModelBatcher.merge_model` preserves triangle totals exactly (source tris
  == post-batch tris) with props included; in runtime match/network views the
  props therefore cost 0 extra draw calls for Town Center/Farm/House and 2 for
  Mill, versus up to 12 extra draws if left unbatched in thumbnails/review.
- Batching cache keys change automatically (signature includes prop geometry), so
  cached meshes never mix prop-less and prop-decorated models.

## Visual verification (X11, 1280x720, llvmpipe)
Environment: `DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority`.
Screenshots in `/tmp/opencode/procedural_props/`:
- `review_town_center_three_quarter.png` — square/blocking model review: front
  walkway slabs flanking steps, right-front barrel, firewood log stack on right
  keep flank, rear banner pole visible behind right side; shadows and team-blue
  flags/hanging banners intact; front entrance clear.
- `review_farm.png` (3/4) and `review_farm_front.png` (front) — perimeter fences,
  thatch straw bales, round hay bale, flour sacks; front path and barn doors
  clear; team-blue trim/pennant and shadows intact.
- `review_mill_three_quarter.png` and `review_mill_left.png` — left/back/right/
  front-left fences with door approach clear, round bale and stacked bales in
  left yard, flour sacks + small barrel at right-rear; existing sails, sacks,
  millstone and shadows intact.
- `review_house_three_quarter.png` and `review_house_left.png` — left-wall
  firewood logs and two grain sacks beside existing barrel visible from left
  angle; right-angle view unchanged.
- `showroom_row.png`, `showroom_town_center_team.png`, `showroom_farm_team.png`,
  `showroom_mill_house_team.png` — runtime-faithful presentation pipeline
  (`TeamColorApplier.apply_to_model` + `BuildingAmbientKit.decorate` +
  `StaticModelBatcher.merge_model` + `BuildingGrounding.build_foundation`).
  Town Center/Farm use red team (player 2), Mill/House blue (player 1): props'
  team-blue banners on Town Center turn red with the rest of the model, ambient
  banners/flags still animate (motions 6/2/5/7), merged batch renders props
  correctly with shadows and unchanged foundation slabs.

Honest assessment: props read clearly at close-up and add believable yard
life without changing silhouettes or footprint. Under the bright review key
light the pale palette `hay`/`canvas` tones wash out toward cream, so straw
bales and flour sacks read mostly through twine bands, hoops and placement;
using `thatch` for Farm straw bales improved their contrast. The Mill's 2.2 m
plot is tight: from the default front-right 3/4 view the left-yard hay bales are
partially hidden by the tower/fence, and the two rear Town Center banner poles
are best seen from rear/left angles. No gameplay-facing regression observed.

## Validation
- `--check-only` (headless) on `prop_builder.gd`, `wave2_structure_factory.gd`,
  `house_structure_factory.gd`, `building_core_hall_factory.gd`: all OK.
- Class cache refresh: `godot --headless --path . --editor --quit` (required for
  new `class_name PropBuilder`).
- `timeout 120 godot --headless --path . --script res://tools/run_content_validation.gd`:
  `RESULT: PASSED (0 error(s), 0 warning(s))` (218 .tres scanned).
- `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 godot --headless
  --path . --script res://tests/run_suites.gd`: 3/4 pass; the single failure
  `test_public_functions_are_fully_typed` points at concurrent untracked WIP
  `res://scripts/presentation/skirmish/hud_theme_tokens.gd:99 tile_box`
  (false positive from `Color(...)` default args split on commas). No prop or
  owned file appears in the violation list.
- `git diff --check` (whole repo): clean (0 lines); owned-file diff clean.
- Probes: `/tmp/opencode/procedural_props/probe.gd` (bounds, node classes,
  ambient, batching, determinism), `aabb.gd` (per-material prop AABBs),
  `showroom.gd` (runtime pipeline + screenshots), `capture.gd` (review harness).
- Not run: full test suite, export, full skirmish match (only the runtime
  presentation pipeline was exercised in `showroom.gd`).

## Risks / follow-ups
- Mill adds 2 post-batch material buckets (`hay`, `rope`); replacing them with
  existing Mill colors would remove the last 2 extra batched draw calls at the
  cost of yellow hay readability (currently kept intentionally).
- Prop meshes are cached statically forever (4 keys, ~33 small ArrayMeshes);
  `clear_cache()` exists if hot-reload/tests need to drop them.
- New `prop_builder.gd.uid` was generated by the editor class-cache refresh and
  intentionally left unstaged.
- Hygiene suite needs the concurrent `hud_theme_tokens.gd` WIP fixed (not in this
  agent's ownership) before the full hygiene test passes.
