# X11 100v100 simulation CPU wave 2 (`world.advance`)

Scope: authoritative simulation CPU only, strictly inside
`scripts/application/services/skirmish_world.gd` and
`scripts/application/services/world/*.gd`. No gameplay rules, tie-breaks,
iteration/delta order, server authority, or 3D visuals changed. No commit/push.

## Results (headless `world_100v100`, fast matrix)

Command (baseline before any edit on `d9bb152`, then after final changes):

```bash
PERF_FAST=1 PERF_OUT_JSON=/tmp/opencode/bench_fast_sim_wave2.json \
  timeout 300 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . \
  --script res://tools/run_perf_benchmarks.gd
```

Shared-host caveat: other agents ran concurrent jobs; only the before/after
pair below was measured with the same command/tool in this session. X11
rendered timings were intentionally not used for absolute claims. Committed
Rev83 reference for the same headless scenario was avg 19.593 / P95 29.727 ms.

| Scenario (fast, headless) | Before avg / P50 / P95 / max ms | After avg / P50 / P95 / max ms | Delta avg |
|---|---:|---:|---:|
| `world_100v100` (23 samples) | 19.127 / 17.333 / 29.082 / 34.028 | **9.541 / 8.458 / 15.800 / 16.110** | **-50.1%** |
| `world_2p` (23) | 2.568 / 2.368 / 2.740 / 6.208 | **1.806 / 1.602 / 1.819 / 5.449** | -29.7% |
| `world_4p` (11) | 5.225 / 5.131 / 6.145 / 6.391 | **2.810 / 2.801 / 2.960 / 2.990** | -46.2% |
| `world_8p` (8) | 11.243 / 11.215 / 11.863 / 12.123 | **6.498 / 6.431 / 6.813 / 6.824** | -42.2% |
| `match_scene_2p` (75) | 3.038 / 1.820 / 4.414 / 36.095 | **2.634 / 1.460 / 3.774 / 33.120** | -13.3% |
| `route_planner` (25) | 55.989 / 15.173 / 243.514 / 352.230 | 55.215 / 14.963 / 242.180 / 352.784 | noise |

Artifacts: `/tmp/opencode/bench_fast_sim_wave2_before.json`,
`/tmp/opencode/bench_fast_sim_wave2.json`; logs
`/tmp/opencode/bench_fast_sim_wave2_before.log`, `/tmp/opencode/bench_final_wave2.log`.

### Deterministic probe (90 ticks, manual phase profile)

Direct deterministic world_100v100 probe (same seed/scenario, 10 warmup + 90
ticks, manual `advance` phase replication) was run before edits and after:

- Fingerprint before: `units=165 elapsed_s=3.333 state_hash=80572196`
- Fingerprint after: `units=165 elapsed_s=3.333 state_hash=80572196` (identical)
- Profile total avg/P95: **17.652 / 25.463 ms → 10.050 / 14.620 ms**
  (probe adds timing overhead; compare before/after only).
- Visibility parity check: runtime-rendered visible mask compared against a
  fresh `VisibilityService.update_from_world(world)` at 47 checkpoints
  (94 viewer refreshes over 100 ticks): **0 mismatches** (visible-cell sets
  identical; explored history persists as in the original service).

The X11 rendered bench hash (`1684493161`) was not re-run in this worktree
because concurrent render agents were active; the deterministic 90-tick world
fingerprint above is identical before/after, and visibility/route/raster
outputs were checked for exact parity. Parent should confirm `1684493161`
during integration run.

### Phase breakdown (direct probe, avg ms/tick, 90 ticks)

| Phase | Before | After |
|---|---:|---:|
| `_tick_units` total | 12.629 | **7.018** |
| `units.attack_loop` | 5.967 | **2.885** |
| `units.spacing` | 2.480 | **1.539** |
| `units.auto_attack` | 2.045 | **0.983** |
| `resource_nodes` | 2.517 | **1.519** |
| `visibility` | 1.461 | **0.793** |
| `units.move_loop` | 1.246 | 0.842 |
| `ai` | 0.463 | 0.484 |
| `units.solid_buildings` | 0.306 | 0.176 |
| `units.bounds` | 0.270 | 0.299 |
| `towers` | 0.243 | 0.128 |
| `income` | 0.277 | **0.029** |
| `units.other_loop` / `units.livestock` | 0.136 / 0.044 | 0.123 / 0.047 |

## Changes by file

| File | Lines before → after | Key behavior-preserving changes |
|---|---:|---|
| `scripts/application/services/skirmish_world.gd` | 5685 → 5964 | Lazy map-definition/bounds/water-level cache and sync in `configure`/`start_match`/`advance`; direct navigation blocker binding; inlined terrain snap path; formation multiplier + per-unit cache; active-player/hostility bitmask cache; wall-only attack blocker list; inline unit-target validation + siege guard; skip snap when already in reach; no per-tick zero dict writes for `_blocked_attack_time`; fast `request_move` single-unit path and skip unused water probe; fast ford query; skip passive-income invalidation for non-income combat soldiers; fast resource dry/wildlife bounds predicates; refreshed `_has_channeling_channels`/`_morale_enabled_active` flags per tick; add/clear spacing cache on match start |
| `scripts/application/services/world/skirmish_world_navigation.gd` | 623 → 960 | Versioned flat natural-obstacle cell triples + packed cell keys + coarse presence bitmap (exact empty-region reject); 2 m static water/mountain classification cache with conservative Lipschitz slack and exact `TerrainShape` fallback + last-cell memo; fast exact dry-land predicate for wildlife/gathering; exact DDA positive certificate for straight-line-clear routes via `RouteBlockMask` zero-flag cells with authoritative `RoutePlanner` fallback |
| `scripts/application/services/world/skirmish_visibility_runtime.gd` | 101 → 467 | Direct source collection from maintained entity lists + typed source snapshots; row-interval bitmask union rasterizer matching `FogGrid.reveal_circle` cell inclusion (exact boundary predicate only near integer boundaries) with redundant contained-circle removal and unchanged revision/signal behavior |
| `scripts/application/services/world/skirmish_auto_attack_runtime.gd` | 238 → 328 | Merged validation + idle collection single pass; stored target references; stamped visibility cache without per-tick dict clears; candidate buckets with packed ids/positions and bbox prefilter instead of per-idle nested loops; inline auto-attack eligibility; allocation-free target selection over bucket arrays |
| `scripts/application/services/world/skirmish_unit_spacing.gd` | 206 → 238 | Cached body radii; typed buckets; hoisted separation gap; local per-index delta accumulation preserving pair iteration/float order; precomputed domain bounds clamp; direct navigation blocker call |
| `scripts/application/services/world/skirmish_wildlife_service.gd` | 660 → 797 | Reused deer buffer; flattened land-unit alert scan buffers with unit bbox early-out (preserves `<=` tie order); livestock ownership 16 m spatial grid with exact planar-distance queries; skip livestock movement setup when no driven sheep |
| `scripts/application/services/world/world3_entity_hooks_service.gd` | 513 → 570 | Single-pass resource tick (no full node copy), per-kind branch simplification; calm-boar spatial superset candidate arrays in original unit order (enraged boars keep full list); uses fast dry predicate |
| `scripts/application/services/world/world3_nation_tech_service.gd` | 583 → 616 | Cached nation validation and modifier payloads per immutable `NationDefinition`; internal hot getters read cached payloads; public `get_nation_modifiers` still returns a defensive duplicate |
| `scripts/application/services/world/world3_combat_service.gd` | 432 → 456 | Cached formation damage/armor multipliers; direct single-literal combat-hit payload; allocation-free ford query |
| `scripts/application/services/world/world3_command_service.gd` | 649 → 650 | Invalidate per-unit formation multiplier cache on `set_formation_preference` |
| `scripts/application/services/world/world3_build_production_service.gd` | 748 → 757 | Per-unit building-overlap AABB prefilter before push-out resolution |
| `scripts/application/services/world/world3_tick_service.gd` | 355 → 364 | Tower cooldown iteration without `.keys()` copy; hostile nearest-unit scan over maintained list with bbox prefilter (no per-tick owner dictionary build) |

All edited helpers remain under the 1000-line budget (max 960 navigation).

## Validation run

- `--check-only` on all 12 edited scripts: exit 0, no script errors.
- `PERF_FAST=1 ... run_perf_benchmarks.gd`: PASS all rows; `world_100v100`
  fast avg 9.541 ms / P95 15.800 ms (baseline 19.127 / 29.082 ms).
- Direct 90-tick deterministic probe: fingerprint `80572196` identical
  before/after; visibility visible-mask parity 94/94 checks, 0 mismatches.
- `tools/run_content_validation.gd`: PASSED (218 `.tres`, 9 registries,
  174 entries, 0 errors, 0 warnings).
- `SUITES=res://tests/unit/test_code_hygiene.gd ... run_suites.gd`: 4 tests,
  0 failed.
- Full test suites/export/X11 rendered bench: not run (scope/concurrent render
  agents).

## Remaining limitations / risks

- Headless fast avg is 9.54 ms (P50 8.46 ms), close to but not consistently
  below the ~8 ms ideal; P95 15.80 ms is driven by deterministic spikes:
  first synchronized melee volley damage (~1.5 ms), first livestock ownership
  claim tint/visual sync at 0.5 s (~2.7 ms, mostly entity/presentation-side
  `ResourceNodeVisualSync`), fog raster refresh (~2.2 ms on refresh ticks), and
  death-wave auto-target reacquisition (~2–3 ms).
- Remaining cheap-ish wins if a wave 3 is requested: optimize `TerrainShape`
  sampling or reduce moved-unit snaps (requires domain/shared code), further
  visibility raster/area dedup, and the combat resolver/damage payload path
  (`SkirmishCombatResolver`/`CounterRules` are outside this ownership).
- The fast path caches read private fields of domain helpers
  (`FogGrid._visible_mask/_pass_cells/_states`, `RoutePlanner._safe_rect`,
  `RouteBlockMask._cols/_rows/_origin/_inv_cell_size/_active`,
  `ConversionService._channels`); these are deterministic and covered by
  parity/fingerprint checks here, but should be re-checked if those domain
  classes are refactored.
- Visibility raster/terrain dry classification rely on conservative slacks
  near boundaries with exact fallback; any future change to `FogGrid` or
  `TerrainShape` rasterization semantics must keep the parity probe green.
- Boar calm prefilter and deer alert flattening preserve unit/order rules and
  public behavior, but rely on `is_boar_enraged()` state at tick start.
- X11 hash `1684493161` not re-measured in this wave; verify during parent
  integration on the rendered bench.
