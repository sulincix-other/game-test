# Environment render optimization (500v500 map pass)

## Summary (2026-12-29)

Presentation-only pass over owned environment/effects files. Gameplay state,
positions, colliders, resource nodes and all 3D models/animations are untouched.

- Added `EnvironmentResourceBatcher` (`scripts/presentation/environment/environment_resource_batcher.gd`):
  static resource node models (trees, stone, gold, wood, berry, sapling) are
  merged per material into chunked MultiMesh groups (64-slot capacity), keeping
  exact geometry/materials/transforms and hiding/showing slots with each
  entity's `VisualRoot` visibility (fog/frustum culling). Moving/animated
  resources (sheep, deer, boar, fish) stay as full animated models.
- Removed non-gameplay ground detail: procedural grass/pebble ground cover,
  biome wildflowers/clover/soil patches/ferns/leaf litter/mushrooms/pebbles/
  bones/moss clumps/roots, legacy dressing flowers/pebbles, ford pebbles.
- Merged remaining biome static props (bushes, logs, boulders, cacti,
  sandstone, puddles) into one multi-surface `MergedBiomeProps` mesh per biome
  (no shadows); merged backdrop clouds (28 puffs -> 1 mesh/surface); disabled
  shadow casting on distant merged mountain dressing; collapsed spawn banner
  parts with `StaticModelBatcher`; legacy forest dressing skips small clutter
  and batches placeholder tree models.
- Capped `BurningEffect` dynamic OmniLights to six globally (flames/smoke still
  render on every burning building; extra fires wait for a free light slot).

## Measured scene stats (headless map+world probe, authored TestValley)

| Metric | Before | After |
|---|---:|---:|
| Total scene nodes | 30,199 | 5,923 |
| `MeshInstance3D` | 25,005 | 3,034 |
| Shadow-casting `MeshInstance3D` | 14,832 | 1,543 |
| MultiMesh instances | 4 | 54 |
| Resource static models removed | 0 | 21,913 parts (496 entities) |

Resource batch diagnostics: 50 groups, 485 draw surfaces, 32 tree shadow
groups; grass/ground rock counts 0. Real X11 500v500 bench scene snapshot:
`mesh_instances` ~6,049, `mesh_cast_shadow` ~2,567 (down from ~26k / ~15.8k),
`lights` 25 still reported because 24 are HUD icon-thumbnail SubViewport lights
(outside owned scope; the match scene itself has only the Sun plus budgeted
fire lights).

## Real-renderer verification

- X11 100v100 / 500v500 bench ran with screenshots inspected:
  `/tmp/opencode/after_env_opt.png` (army clash, terrain/town center intact),
  `/tmp/opencode/env_trees.png` (batched pine/oak/birch models render with
  correct 3D silhouettes, materials and tree shadows).
- Targeted suite:
  `tests/unit/test_environment_render_optimization.gd` 5/5 pass.

## Remaining risks / next opportunities

- Resource node live animals/fish (~2.7k `MeshInstance3D`) were intentionally
  left animated; batching them would require per-frame MultiMesh transform
  updates and is outside the static-resource pass.
- Hero third-person foliage cutout/occlusion extents read `MeshInstance3D`
  children under resource `VisualRoot`; batched static resources no longer
  expose those parts there (hero-mode foliage transparency may not trigger).
- HUD icon thumbnail SubViewport lights (24) are outside this file scope.
- Biome merged props use one fog anchor at the merged AABB centre rather than
  per-prop fog cells (decorative props only; resource trees and MultiMesh
  scenery still follow entity/instance fog culling).
