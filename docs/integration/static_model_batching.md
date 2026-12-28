# Static building-model batching (mesh-count optimisation without detail loss)

User request (TR): "toplam mesh miktarını hesaplayarak optimize etmeye çalış.
test için tamamen bina dolu bir sahne oluştur mesh sayıp modelleri ona göre
optimize et. detay bozmadan yap."

## What was measured

`tools/building_scene_benchmark.gd` builds a dense building-filled scene on a
lit ground plane: all **46 building definitions × 2 teams = 92 completed
BuildingEntity instances** with foundations, team bases, banners, markers and
auras (Build: `res://tools/building_scene_benchmark.gd`). `BATCH=0` disables
batching for an A/B baseline; `SHOT_PATH=<png>` captures a 1600×900 frame.

Measured on the target Linux/Radeon RX 7900 XT window (Xvfb `DISPLAY=:2`,
vsync disabled):

| Metric | Unbatched | Batched | Change |
|---|---:|---:|---:|
| Total MeshInstance3D nodes | 12,695 | 3,833 | **−69.8%** |
| Visible MeshInstance3D | 12,551 | 3,737 | **−70.2%** |
| Triangles | 281,582 | 281,582 | **exact, 0 loss** |
| Scene nodes | 14,082 | 5,568 | −60.5% |
| Draw calls/frame | 24,920 | 6,799 | **−72.7%** |
| Frame avg / p50 / p95 | 34.83 / 33.66 / 38.37 ms | 7.73 / 7.41 / 9.67 ms | **4.5× faster avg** |
| Screenshot pixel diff >4/255 | — | 6,028 / 1,440,000 (0.42%) | visually equivalent |

Per-model cached geometry: 46 decorated building types collapse from **5,899**
source MeshInstance3Ds to **1,468** merged static mesh parts (≈75% fewer),
with identical triangle counts, material sets and ambient motion counts.
Second generation of identical models hits the shared ArrayMesh cache
(no new GPU mesh builds) and instances share ArrayMesh resources across
teams via canonicalised `team_tint_*` cache keys.

## Implementation

New `scripts/presentation/performance/static_model_batcher.gd`
(`class_name StaticModelBatcher`, 476 lines):

- `merge_model(model_root, cache_key)` traverses the decorated model and
  collects visible static MeshInstance3D primitives with their exact local
  transforms (including transforms under groups/domains).
- Geometry is appended per material into `SurfaceTool` buffers and committed
  as one merged `ArrayMesh` per material (material_override preserved), so
  exact source vertices/normals/UVs/indices and material properties are kept.
- **Preserved nodes/subtrees:**
  - Ambient-motion tagged nodes from `BuildingAmbientKit` (e.g. mill sails,
    cogwheels, hanging banners, torches, flames, smoke puffs, lantern bodies)
    stay as separate pivots; static descendants inside motion groups are
    batched into batch children under the pivot so pivots keep their rest
    transforms and names.
  - `FieldCrops` / `FieldStubble` visibility groups keep their group nodes and
    visibility state; their contents are batched per material inside each group.
  - `model_exclude` metadata subtrees and individually hidden meshes are never
    merged.
- Merged ArrayMeshes are cached by a structural signature (paths/indices/
  material canonical keys/transforms/mesh info) plus an optional caller cache
  key. Wiring:
  - `SkirmishAnimationController._ambient_sync_model()` decorates/registers the
    building model and then merges it once with cache key
    `building|<building_id>|<model_key>` (after team visuals are applied).
  - `NetworkEntityView` merges building models with a `network_building|...`
    key so clients get the same draw-call reduction.
- Team-tinted materials (`team_tint_*`) canonicalize to their palette variant
  for shared cache geometry while each merged MeshInstance3D keeps its own
  tinted material_override.

## Tests

- `tests/unit/test_static_model_batcher.gd` (2 tests): every 46 building
  model merges losslessly (exact triangle count, material set, ambient motion
  count, bounds tolerance) with ≥70% mesh-instance reduction; mill sails /
  field groups / hidden stubble preserved; second identical barracks hits
  cache and shares ArrayMesh resources.
- `tests/integration/test_dense_building_scene_budget.gd`: builds the dense
  92-building scene, asserts exact triangle preservation, ≥65% total
  MeshInstance3D reduction and visible-mesh budget ≤4,300.
- Existing building runtime suites passed after wiring:
  `test_building_animations.gd`, `test_building_entity_foundation.gd`,
  `test_building_aura_visual.gd`, `test_building_tiers_world.gd`,
  `test_building_construction_stages.gd` (one pre-existing stale
  per-frame-processing assertion noted separately).

## Remaining

Static batching currently targets buildings (including network building
views). Resource-node models, forest/deco tree models and map props still
build per-part MeshInstance3D trees; extending the same lossless batcher there
is the next performance step.
