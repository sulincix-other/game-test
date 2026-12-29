# Thick 2D Forest Blobs (Woodline Rework) — FOREST-PERLIN-POISSON, 2026-12-29

Rework of harvestable forest placement from thin/sparse Perlin+Poisson clumps and
1D tree-line barriers to thick 2D organic forest blobs (3–6+ trees deep, dense
impassable interior, scalloped edges): base woodline blobs at safe TC distance,
edge-anchored large forest blocks, mid-map paired choke forest islands with
deliberate pass corridors, and thick coverage-gap mid copses. Tree models, species,
yaw/scale/HSV variation (0.80–1.35, 0–TAU, 8 cached tone bins for trees and
stone/gold/iron) are preserved untouched. No commit/push; no application/world/
building/HUD/animation/environment/data/test/tool files were edited.

## Algorithm & parameters

- **Dense organic blob filler** (`map_forest_blob_core.gd`, `MapForestBlobCore`):
  - Scalloped ellipse boundary: radius modulation `1 + 0.20·sin(3θ+φa) +
    0.12·sin(5θ+φb) + 0.14·(Perlin(p)-0.5)·2`, clamped `[0.62, 1.28]`; aspect
    1.08–1.42 depending on role (woodline/edge elongated along their axis).
  - Filled with Bridson Poisson-disc (`MapPoissonDisc.sample_bridson`) at dense
    spacing `1.12 ± 0.07` m (floor 1.02, hard cap 1.26) — full packing toward
    `target_count` (no random thinning), so interior blocking circles overlap and
    tile audits show solid mass; `blob_radius(N) = 0.86·√N` (min thickness ≥ 4–9 m
    for typical blobs). Relaxation stages `[1.0, 0.92, 0.84]` radius and
    `[1.0, 0.95, 0.90]` spacing only for terrain-clipped retries.
  - `min_width()` (perpendicular width across diameter axis), `connected()`
    (`LINK_MAX 2.65`), `gap_clear()` (canopy edge gap = centre distance − 1.1 m).
  - Every tree keeps all masks via `MapTreeLayout.tree_point_ok`: inner map margin,
    water/river/pond/lake/ocean signed-distance margin (0.63 m + footprint),
    fords, mountain clearance + slope ≤ 22°, ridges, pass pinches, central plain,
    spawn clearings, forest-zone margins, non-tree resources ≥ 2.0 m, wood stacks
    ≥ 1.1 m, tree-tree ≥ 1.02 m; species/yaw/scale metadata via `append_tree`.
- **Base woodlines** (`map_woodline_blobs.gd`, `MapWoodlineBlobs.place_woodline_blobs`):
  - Budget per spawn = biome home tree budget (`zones·trees_per_zone +
    extra_clumps`), split into 2 medium blobs (24/24 meadow, 44/44 forest/swamp,
    10/10 desert; neutral ocean islands get one 16-tree blob). If cramped (island
    eight 8p), retries with 3 then 4 smaller blobs per spawn (still thick 2D).
  - Blob points keep `effective_clearing + 2.3 m` clearance from every spawn
    (`WOODLINE_SPAWN_MARGIN`) so TC build area/clearing open fraction stay high;
    blobs flank the TC on two zone-biased sides (mostly outward).
  - Stragglers: 4–6 trees/spawn placed as tight 2–3 tree mini-copses (tagged
    `straggler`); only when cramped ocean bases cannot fit a copse they fall back
    to deliberate single stragglers (each its own blob id, never fake clusters).
- **Edge-anchored large forest blocks** (`map_edge_forests.gd`,
  `MapEdgeForests.place_edge_forests`):
  - Land budget `EDGE_FOREST_TREE_BASE {duel 160, four 260, six 360, eight 480,
    huge 640} × tree_feature_scale`, pair-rounded; split across `{duel 4, four 4,
    six 6, eight 6, huge 8}` large blobs (40–100+ trees each), anchored on map
    boundary samples (inset 2.5 m, clipped by inner margin into thick edge walls;
    aspect 1.42 along the edge) with per-blob preferred sides spread around the
    map and quadrant usage penalty; wild edge-biased forest-zone centers are
    secondary anchors; deterministic anchor-grid fallback for anchors only.
  - Ocean maps: one coastal blob per island (`18 trees × scale`, min 8; clipped by
    coast), anchored near shore then dry-anchor fallback.
- **Mid-map choke forest islands** (`map_tree_barriers.gd`,
  `MapTreeBarriers.place_barriers` — replaces thin 1D barrier chains):
  - Land budget `CHOKE_FOREST_TREE_BASE {duel 96, four 144, six 224, eight 288,
    huge 384} × tree_feature_scale`; 2 groups (duel/four) or 4 (six/eight/huge);
    each group = two thick blobs (segment 0/1) separated by a deliberate pass
    corridor (target 5.7–8.2 m canopy-edge gap; contract 5.0–9.5 m). Pair anchors
    are searched in the mid-map ring (map inset + central plain excluded,
    quadrant penalty, coverage-gap seeds); the second blob is slid along the pair
    axis to place its nearest canopy edge inside the corridor range and
    re-validated; groups keep ≥ 3 m clear separation. Tags `feature=&"choke_forest"`,
    `role`, `blob_id` (group), `segment_id` 0/1.
- **Coverage-gap mid copses** (`MapEdgeForests.place_mid_forests`):
  `gap_fill_tree_budget {duel 64, four 104, six 160, eight 216, huge 288} ×
  tree_feature_scale`, split into `clamp(budget/18, 2, 10)` thick 12–25 tree copses
  (aspect ~1.08, radius ~3–4.5 m) on the emptiest dry-land coverage cells outside
  home rings/zone margins, density-gated, with deterministic anchor-grid fallback.
- **Masking/order** (`map_resource_layout.gd`): all mandatory home + contested
  resources (berries, sheep, gold/stone piles, wood stacks, deer, boar) are placed
  BEFORE any forest so blobs mask around them. `LAYOUT_SCHEMA_VERSION = 3`
  (already bumped in prior wave). Budgets/expected counts in `map_biome_profile.gd`:
  `tree = woodline + straggler + edge_forest + choke_forest + gap_fill`
  (existing `barrier_tree_budget` aliases choke budget).
- **Validator** (`multiplayer_map_validator.gd`): all trees must belong to one of
  the 5 forest role tags; exact per-role counts; each blob ≥ min size, dense
  connected mass (`LINK_MAX`), perpendicular width ≥ 2.2 m (0.9/forest edge 2.4,
  choke 2.4) so thin ruler lines fail; base woodline blob count ≥ spawns + neutral
  islands, ≥ 4 woodline trees within 20 m per spawn, woodline points ≥ clearing +
  2.3 m; edge blob count exact; choke group count exact, two segments each,
  paired pass gap 5.0–9.5 m, inter-group clear corridor ≥ 2.8 m; tree-aware
  connectivity/no-sealed audit unchanged (`MapCoverageMetrics`), open-space /
  buildability audits unchanged.

## Metrics (50 matched maps: 10 archetypes × 5 sizes, seed 11, capacity players, `base=null`)

| Metric | Prior Perlin/Poisson wave | New thick blobs |
|---|---:|---:|
| layout nodes avg / trees avg | 698.3 / 472.0 | 1,124.2 / 898.0 |
| largest empty gap avg (min..max) | 20.84 (14.75..29.62) | 23.44 (14.31..37.69) |
| dry-land cover ≤ 8 m / ≤ 12 m | 0.625 / 0.857 | 0.555 / 0.789 |
| open area fraction (land) min | 0.856 | 0.856 |
| forest zone coverage max | 0.090 | 0.090 (≤0.22) |
| spawn clearing open avg (min..max) | 0.880 (0.812..0.937) | 0.883 (0.830..0.939) |
| clearing build slots min | 118 | 118 (≥30) |
| land buildable / structure / large (avg, min) | 0.792/0.727/0.664, min 0.65/0.563/0.495 | **0.798/0.744/0.692, min 0.674/0.615/0.555** |
| center buildable avg (min) | 0.935 (0.775) | 0.923 (0.786) (≥0.30) |
| nearest-neighbour axis-aligned fraction | 0.037 | 0.049 |
| avg generation ms (shared CPU) | 3,273 (max 10,528) | 4,669 (max 21,041) |

Per-map node counts / trees / gap_max (prior→new): mainland duel 208→374 n /
286 t / 21.9→26.5 g; marshlands duel 505→755 / 642 t / 14.9→19.7; oasis duel
198→336 / 248 t / 21.5→27.4; mainland huge 889→1495 / 1166 t / 29.6→32.6;
marshlands huge 2228→3014 / 2610 t / 22.3→28.1. Full per-map table in
`/tmp/opencode/forest_blobs/metrics_summary.txt` (regenerate with
`blob_probe.gd` baseline50).

## Full sweep (final code)

- **560/560 maps** (10 archetypes × 5 sizes × 4 seeds 11–14 × applicable players):
  **0 failures, 0 validator errors, 0 connectivity/sealed errors, 0 tree audit
  violations** (water/ford/footprint, bounds, spawn clearing, woodline safe
  clearance, slope >22°, central plain, pass, tree-tree < 1.0 m min 1.020 m,
  tree-resource < 2.0 m, yaw/scale metadata/range). Budgets exact on 560/560.
- Blob geometry across 560: perpendicular width min **2.23 m**, avg **4.17 m**
  (max 8.63 m) for non-straggler blobs; no disconnected blobs; choke pass gaps
  **5.47–8.21 m** (contract 5.0–9.5), choke group separation clear min **5.12 m**;
  nearest-neighbour axis-aligned fraction avg **0.047** (max 0.077, baseline grid
  0.93; 0% of trees sit on exact tile centres except coincidence).
- Land open-area fraction min **0.856** (≥0.78), forest zone coverage max **0.092**
  (≤0.22). Avg trees 1,006/map (was 472); avg generation 4.93 s, max 27.3 s on
  shared CPU (concurrent agents active).
- **Ocean full-metric subset: 112/112 island/sea maps, 0 failures:** min island
  open **0.660** (≥0.55), min island structure-buildable **0.337** (≥0.22), min
  open combat diameter **19.34 m** (≥18), min clearing open **0.800** (≥0.80),
  min clearing slots 119 (≥30), blob width min 2.23 m, gap_max max 42.3 m.
- **Determinism:** fresh cache-bypassed double builds and two independent
  processes produced identical layout hashes on 6 representative maps
  (`n=536, 1125, 817, 603, 340, 522`); quick probe fresh-rebuild check true on all
  8 representative maps.

## Visual variation runtime verification (real skirmish_match.tscn, headless)

Mainland duel seed 13 meadow: 448 trees, 10 stone, 12 gold; 0 bad
transform/tone/radius; tree scale 0.800–1.350 (coherent interior avg 1.248 vs
low-density edge avg 0.840), stone 0.821–1.310, gold 0.811–1.326; sapling/felled
identity true; team material protection true. Network views: yaw/scale/tone/local
parity 40/40 (0 failures), stone/gold full material parity true; only pre-existing
non-pine species base-model albedo differs because network tree views still use
the pine model and wire records lack `variant` (23/40 samples).

## X11 screenshots (1280x720, final code, 0 script errors)

Path `/tmp/opencode/forest_blobs/`, display `:99` with the supplied Xauthority,
real `skirmish_match.tscn` (HUD hidden, fog off, culling disabled for free
overview camera, probe-only).

| File | Map / camera | Runtime | Assessment |
|---|---|---|---|
| `final_mainland_overview.png` | mainland duel seed 13 meadow, full top-down (pitch 35) | 536 nodes / 448 trees | No ruler rows or sparse dots: thick multi-row blobs at both TCs (two clusters near each base), large edge blocks hugging bottom-left/top/corner boundaries, paired mid-map choke blobs with open corridors. Balanced across map; lake/river/mountain/base clearances respected. Some empty grass between blobs remains by design (open build/army space); gap_max avg 23 m. |
| `final_marshlands_overview.png` | marshlands duel seed 11 swamp, full overview | 817 / 704 | Densest map: large thick forest masses around bases, ponds, edges and mid chokes; elongated edge forest clipped along bottom-right border; no trees in ponds; swamp ground still dark navy (pre-existing biome look). |
| `final_oasis_overview.png` | oasis duel seed 11 desert, full overview | 364 / 276 | Sparse desert with compact thick oasis blobs at both TCs, small paired choke copses mid-map, and thick blocks clipped into corners/edges; no trees in ponds/on mountains; reads clean and sparse without isolated-dot noise. |
| `final_mainland_base_closeup.png` | same, left base close-up | 536 / 448 | Thick scalloped multi-row woodline blob (pines/birches/maples, 3–6 rows deep) at safe distance left of TC + second blob near mountain; spawn clearing, sheep/berries/mines/wood stacks unobstructed; mixed yaw/scale/HSV tones visible. |
| `final_mainland_edge_forest_closeup.png` | same, top-left edge forest | 536 / 448 | Large dense forest wall (5+ rows deep) clipped along the map boundary with irregular organic outline; adjacent river/ford kept clear (no bank/water trees); neighbouring blobs across river remain thick. |
| `final_mainland_choke_closeup.png` | same, choke group 10 | 536 / 448 | Two thick 2D forest blobs (25/26 trees, widths 7.6/7.2 m) separated by a clear ~7 m pass corridor beside the pond shore; reads as a deliberate choke gateway, no thin tree line, trees clear of water. |

## Validation commands & results

- `--check-only` on `map_forest_blob_core`, `map_woodline_blobs`,
  `map_edge_forests`, `map_forest_density`, `map_poisson_disc`,
  `map_forest_visuals`, `map_tree_barriers`, `map_tree_layout`,
  `map_biome_profile`, `map_resource_layout`, `map_density_resources`,
  `multiplayer_map_validator`, `map_coverage_metrics` → all rc=0, 0 errors.
- `blob_probe.gd` full sweep 560 maps → 560/560 0 failures; ocean full 112 → 112/112
  0 failures; baseline50 full → 50/50 0 failures; determinism probe cross-process
  identical.
- `tools/run_content_validation.gd` → `RESULT: PASSED (0 error(s), 0 warning(s))`.
- `SUITES="res://tests/unit/test_code_hygiene.gd"` → 4/4 PASS.
- `git diff --check -- scripts/domain/maps` → clean.
- No full test suite or export run (per scope). Concurrent-agent class-cache
  breakages occurred transiently during X11 capture; a class-cache refresh
  resolved them and all six final screenshots have 0 script errors.

## Risks / honest notes

1. **Tree/entity count and generation cost rose sharply** (+71% trees avg vs
   prior wave, avg 1,006 trees / 1,124 nodes per map, huge marshlands 2,610 trees
   / 3,014 nodes; avg gen 4.7 s, max 27.3 s on shared CPU). World spawn/entity
   update cost should be watched on low-end targets.
2. **Coverage vs thick blobs trade-off:** `gap_max` avg 23.4 m (max 37.7 m on 50
   maps; 42.3 m ocean full) and cover12 0.789 vs prior 0.857/0.734; thicker fewer
   blobs leave larger open pockets between them. Open-space/buildability margins
   actually improved (land buildable min 0.674 vs 0.650), and original pre-density
   baseline was avg gap 41.7 / max 63.7 m.
3. **Ocean straggler fallback:** cramped island 8p bases can fall back to single
   stragglers (one tree per blob id); visually rare/deliberate, but mainland/sea
   maps mostly use 2–3 tree mini-copses.
4. **Choke pass gap lower bound:** builder targets 5.7–8.2 m; measured clear gaps
   5.47–8.21 m (sliding blob along pair axis can land slightly under target) —
   still inside the validated 5.0–9.5 m contract.
5. Pre-existing network tree species model limitation (all trees render pine
   model; wire lacks `variant`) remains; yaw/scale/tone parity is exact, full
   material albedo parity holds for stone/gold and matching species models.
6. Old unused helper functions from the prior wave (`MapTreeLayout.place_zone_trees`,
   `place_stragglers`, `place_extra_clumps`, `MapTreeGroves.place_wild_groves`,
   `MapDensityResources.place_gap_fill_groves`) remain in owned files for API
   compatibility but are no longer called by `MapResourceLayout`.
