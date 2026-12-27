# Map-Edge Backdrop Integration (Part B)

Owner: Agent E. Scope: presentation-only world continuation beyond the terrain
rectangle. All gameplay, navigation, collision and match flow stay untouched.

## Files

- `scripts/presentation/environment/valley_backdrop.gd` — rewritten mesh builder.
- `scripts/presentation/environment/valley_ground.gd` — backdrop gradient stops
  per biome plus a material-level original-albedo cache for shared cloud
  materials (so biome tint/restore is exact even without a prior meadow pass).
- `tests/unit/test_backdrop_edge.gd` — 6 unit tests for the contract below.
- `docs/integration/backdrop_edge.md` — this note.

## Node contract

`ValleyBackdrop.build(definition, parent) -> Node3D` returns a root named
`Backdrop` with:

| Node | Mesh | Casts shadow | Notes |
|---|---|---|---|
| `BackdropHills` | `ArrayMesh` (indexed), vertex colors + analytic smooth normals | OFF | 31 rings × 128 segments, ring offsets 0..395 m |
| `BackdropTreeLine` | `ArrayMesh` (flat-shaded), vertex colors | OFF | dense clumped mixed tree belt |
| `BackdropPeaks` | `ArrayMesh` (flat-shaded), vertex colors | OFF | two layered far ridge/massif bands |
| `BackdropSnowCaps` | `ArrayMesh` (flat-shaded), vertex colors | OFF | upper snow caps on tall peaks |
| `BackdropClouds` | `Node3D` | OFF on puffs | exactly 7 children `Cloud_01..07`, 4 `SphereMesh` puffs each |

All vertex colors are authored in sRGB and stored through `srgb_to_linear()`.
Backdrop materials use `vertex_color_use_as_albedo`, roughness 1 and
`CULL_DISABLED`. Nothing lives under `NavigationRegion3D` and no physics nodes
are created.

Measured mesh budgets (final build):

| Preset | Hills verts / tris | Tree belt verts / tris | Peaks verts / tris | Snow verts / tris |
|---|---|---|---|---|
| duel (48×44) | 3,968 / 7,680 | 48,636 / 16,212 | 3,537 / 1,179 | 384 / 128 |
| four (68×64) | 3,968 / 7,680 | 69,519 / 23,173 | 3,537 / 1,179 | 342 / 114 |
| huge (132×124) | 3,968 / 7,680 | 86,175 / 28,725 | 3,537 / 1,179 | 426 / 142 |

## Seam and hills

- Ring 0 samples `TerrainShape.height_at(definition, bx, bz)` along the clamped
  rectangular border for every segment and tucks down by `SEAM_TUCK = 0.02 m`
  (test tolerance ≤ 0.03 m). Its XZ footprint sits on the rectangle border
  within 0.02 m, so there is no horizontal gap or floating rim.
- Ring 0 color comes from `ValleyBackdrop.terrain_edge_color_at()`, which
  replicates the authored meadow terrain palette (low/mid/lush/dry grass,
  patch noise, height blend) plus a small warm compensation for the rendered
  grass blade lift and sky ambient. Tests compare it with that formula and
  screenshots confirm the rendered border/backdrop match (for example
  `#6fa557` terrain near border against `#6fa05e` backdrop near the corner).
- The border elevation blends into the backdrop profile over the first 2–16 m.
  The mean profile then rises through gentle swell (0–25 m, max ≤ 1.5 m),
  rolling foothills (30–72 m, mean ~1.8 m, max ~5.4 m), ridges (78–142 m, mean
  ~6 m, max ~11.6 m), far hazy hills (150–245 m, mean ~10.4 m, max ≤ 20 m)
  and a horizon skirt out to 395 m past the border. Nine seed-phased Gaussian
  bumps are gated in over 30–44 m so the near swell stays below 1.5 m.
- Normals are computed analytically per vertex from the tangent/radial
  neighbours, normalized and forced upward (unit length, smooth shading across
  all 31 rings).

## Tree belt

- Placement grid-spaced with clump-biased density (themes: conifer, mixed,
  broadleaf), 880 trees scaled by perimeter/184 and clamped to 360..1500.
- Centers sit 3.6–92 m outside the border; every vertex is rejected unless it
  keeps ≥ `spread*1.15 + 0.35 m` clearance from the rectangle, so the whole
  belt stays outside the terrain and > 20 m from the origin on all presets.
- Trees seat at `ground_height_at(x, z) - 0.15` (`TREE_SINK`). Conifers use
  2–4 stacked cone tiers (4 near, 2–3 far); broadleafs use a trunk plus 2
  rounded blobs near the border and 1 larger blob far out. Heights span
  2.2–8.2 m, scaling up slightly with distance; ~14% of broadleaf crowns use
  warm autumn accents.
- Tests verify no vertex sinks > 0.55 m below the sampled surface, no vertex
  floats outside the height budget, low grounded vertices appear in all 16
  angular sectors, and both conifer and accent foliage are present.

## Peaks, snow caps and clouds

- Near ridge: 15 primary mountains (radius 15–22 m, height 16–24 m) plus 8
  lower side peaks, offsets 112–152 m.
- Far massifs: 8 clusters × 3 merged peaks (main height 31–42 m, radius
  21–25 m) plus 8 wide shoulders, offsets 158–234 m. All peak/snow vertices
  measure 91–253 m past the border (test bounds > 84 m and ≤ 262 m), and all
  keep radius > 28 m from the origin.
- Peak palette stays blue-grey hazy (`#5b7482`, `#6f8b99`, `#8aa0ad`, measured
  average `#6a8290`, luminance 0.34–0.65). Heights exceed the
  horizon (far summits up to ~54 m world Y on duel) and far massifs stand
  clearly taller than the near ridge. Flat triangle normals keep the low-poly
  faceting readable.
- Snow caps are built as the upper ~40% of each tall peak (near peaks > 23 m,
  far peaks ≥ 28 m), sharing the summit apex and using cool bright snow tones
  (`#a9c0cc`..`#eef3f5`).
- Clouds are 7 low-poly clusters placed at `border_distance + 52..96 m`
  (scaled by map half-size), 30–46 m high, so they stay in the sky ring beyond
  the border and move outward for bigger presets.

## Biome integration

`ValleyGround._apply_backdrop_tint` still remaps hills/trees/peaks by luminance
(4 stops per biome), warms desert snow caps, tints cloud albedo with alpha 0.82,
and restores the original meshes/colors/materials for meadow.

Backdrop gradient stops in `ValleyGround._palette`:

| Biome | Hills | Trees | Peaks |
|---|---|---|---|
| meadow | `#4c7a3f #6c9150 #97b5a8 #cddfe6` | `#1f4a33 #356840 #4f7a45 #6f8b8c` | `#5b7482 #6f8b99 #8aa0ad #c3d0d6` |
| forest | `#38593b #466a52 #567f84 #9dbac0` | `#12301f #1a3d2b #284e3c #5d7c72` | `#35525c #45656f #5a7c86 #a9bfc2` |
| desert | `#b7a98b #c4b597 #d3c3a4 #ebddc6` | `#6a6a42 #858550 #a39a60 #d8c58c` | `#8a5c42 #9c6f50 #b58a66 #e8cfae` |
| swamp | `#36472f #44573c #4f6f69 #8da69e` | `#14261e #1d3428 #2a4638 #587468` | `#334b47 #42605a #55756e #96ada6` |

The cloud/snow original albedo is cached on the shared material, so applying
forest/desert/swamp first (without an initial meadow pass) and then restoring
meadow returns the exact original cloud color.

## Tests and screenshots

- New suite: `res://tests/unit/test_backdrop_edge.gd` (ring-0 seam tolerance
  and edge color, hill bands/skirt/normals, tree density/outside/grounding,
  peak layering/palette/snow, determinism and cloud size scaling, biome remap
  and meadow restore).
- Regression suites: `test_environment_visuals`, `test_biome_grounds`,
  `test_map_generation`, `test_map_domain`, `test_map_size_presets`,
  `test_seeded_maps`, `test_map_navigation`, `test_multiplayer_map_runtime`,
  `test_code_hygiene`.
- Capture harness (outside the repo): `/tmp/opencode/capture_backdrop.gd`,
  map-only `TestValleyMap` plus the `skirmish_match.tscn` sky/sun/fog and
  camera `fov 45`, `pitch 52°`, `yaw 35°`, `far 150` (matching the real match
  camera; `test_environment_visuals` requires `far == 150`).
- Required shots live in `/tmp/opencode/map_edge_after/`:
  `after_duel_nw_wide.png`, `after_duel_nw_mid.png`, `after_duel_se_opposite.png`,
  `after_duel_center_wide.png`, `after_four_edge.png`, `after_huge_edge.png`,
  `after_biome_forest_edge.png`, `after_biome_desert_edge.png`,
  `after_biome_swamp_edge.png`. Extra diagnostics: `after_duel_se_wide.png`,
  `after_four_edge_opposite.png`, `after_four_center.png`,
  `after_huge_edge_opposite.png`, `after_huge_center.png`,
  `extra_duel_horizon_far.png`, `extra_duel_horizon_se.png` (pitch 24°,
  distance 70, camera far 400) to inspect peaks, snow caps and the horizon
  skirt beyond normal match view distance.

## Known limits

- The real match camera keeps `far = 150` and max zoom 34 m at 52° pitch, so
  far peaks and the 395 m horizon skirt only enter the frame in low-pitch or
  zoomed-out/tools views; those were verified in the `extra_*` shots instead of
  changing the camera contract.
- `six` and `eight` presets use the same size-scaled code path and are covered
  by cloud/tree scaling and unit checks on the preset family, but dedicated
  screenshots were captured for `duel`, `four` and `huge` as requested.
- Backdrop meshes are rebuilt in full on `TestValleyMap.rebuild_for_definition`
  and biome remap rebuilds color arrays; no runtime streaming or LOD is added
  because backdrop draw cost is a handful of static meshes plus 28 small cloud
  puffs.
