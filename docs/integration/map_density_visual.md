# Map Density Visual Verification (VERIFY-MAP-DENSITY, 2026-12-29)

Subagent verification of the uncommitted map density wave
(`docs/performance/map_density_wave.md`). No runtime, map/domain, scene, test or
tool files were modified; no commit/push was performed. Only this report was
added under `res://`; probes, logs and screenshots live outside the repo in
`/tmp/opencode/map_density_visual/`.

## X11 setup and probe method

- Display used for every capture:
  `DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority`.
- Renderer reported by Godot: X11, OpenGL 4.6 Compatibility, Mesa llvmpipe
  (LLVM 22.1.8), window `1280x720`.
- `visual_probe.gd` instantiates the real `res://scenes/match/skirmish_match.tscn`
  after `MatchSetupState.configure(&"", &"", seed, size, {fog off, auto-attack
  off}, archetype)`, so the map, terrain, water, props, `SkirmishWorld` resource
  entities, starting buildings/units, `Sun` shadows and `WorldEnvironment` are
  the shipped ones. After synchronous bootstrap the world/AI are frozen and the
  camera is replaced by an angled full-map overview camera (pitch 35 deg, fov 40).
- Probe-only overview adjustments (needed because the QA camera sits at 175 m /
  219 m from target, far outside the gameplay RTS camera max distance 60 m):
  - all gameplay `CanvasLayer`s (SkirmishHud, HeroOverlay, health bars,
    behind-building markers) hidden;
  - `VisibilityCullingController` disabled (otherwise it frustum-culls every
    resource entity/forest/scenery container against the gameplay RTS camera at
    the spawn area and most of the map renders empty);
  - `Environment.fog_enabled = false` and `Sun.directional_shadow_max_distance
    = 350` (at 175 m the default fog washes the whole map beige; default shadow
    distance 95 m would drop overview shadows);
  - no runtime file was changed for these probe-only settings.
- Full overview fit is automatic per map bounds: pitch 35 deg / yaw 0 / fov 40 /
  margins x 0.94 y 0.88; the resulting map fills ~1200 px width at 1280x720.
  Screenshots were captured with `root.get_texture().get_image()` after
  `await RenderingServer.frame_post_draw` and inspected with the read tool.

## Screenshots and visual assessment (1280x720, real skirmish scene)

| # | File (`/tmp/opencode/map_density_visual/`) | Map (real skirmish 2 active players) | Runtime counts (world / layout) | Visual assessment |
|---|---|---|---|---|
| 1 | `01_mainland_meadow_overview.png` | `mainland`, `duel`, seed 13 (meadow), 2/2 players | 296 nodes / 208 trees (+20 berry, 16 sheep, 12 gold, 10 stone, 6 wood, 12 deer, 4 boar, 8 fish); 2 barriers (8+7 trees each, 30 barrier trees), gaps 5.50 / 6.60 m | Dense home clusters at both bases (woodline blocks, berry hex, sheep, gold/stone, boar, deer); neutral stone/gold/berry/deer/boar clusters visibly fill mid/outer land; no large blank area. Both barrier tree chains read as tree lines with clear pass openings. Real low-poly models and shadows, no visible clipping/overlap of base buildings with trees. Terrain shows strong dark/light green mottling from biome ground palette. |
| 2 | `02_marshlands_swamp_overview.png` | `marshlands`, `duel`, seed 11 (swamp), 2/2 | 505 nodes / 392 trees (+28 berry, 16 sheep, 16 gold, 14 stone, 8 wood, 18 deer, 4 boar, 9 fish); 2 barriers (11+10 trees each, 42 barrier trees), gaps 5.59 / 8.36 m | Densest map: woodline walls and copses surround both bases and ponds; tree barrier lines with deliberate gaps are visible (left-center near pond and right-center near mountain); no empty land gaps. Swamp ground renders almost black/dark navy in overview, so ground contrast is low and tree/resource highlights dominate readability — visual polish concern, not a density/placement failure. No clipping seen; bases keep clear footprint around Town Centers. |
| 3 | `03_oasis_desert_overview.png` | `oasis`, `duel`, seed 11 (desert), 2/2 | 198 nodes / 110 trees (+20 berry, 16 sheep, 12 gold, 10 stone, 6 wood, 12 deer, 4 boar, 8 fish); 2 barriers (5+5 trees each, 20 barrier trees), gaps 5.50 / 6.60 m | Sparser tree cover, but resource clusters (gold/stone/berry/deer/sheep/boar) plus desert dressing (cacti, shrubs, sandstone) cover the land so no huge blank gap is visible; two oasis ponds and two bases read clearly. Barrier chains are two short tree rows each with a clean open sand pass (crop `_c03_barrier0.png` / `_c03_barrier1.png`); no visible clipping in water/terrain. |
| 4 | `04_sea_archipelago_overview.png` | `sea`, `four`, seed 11 (desert), 2 active / 4 capacity | Layout 197 nodes / 106 trees; live world 235 nodes / 114 trees because `SkirmishWorld` adds ghost-base resources for 2 unused spawn slots (`ghost_delta`: tree+8, gold+6, stone+4, berry+12, sheep+4, wood+4 = +38); 2 barriers (5+5 trees each), gaps 5.50 / 6.60 m | Four islands all populated: active bases on left/right islands, ghost resource bases on top/bottom unused spawn islands; each island has woodline/forage/mine clusters; land-scaled density looks full without crowding the shore. Shore tree barrier chains with open shore pass gaps visible (`_c04_barrier1.png`). Water rendering clean, no island/resource in deep water clipping seen. |

All four captures show actual 3D low-poly assets, shadows, terrain, water and
resource nodes (not minimap/preview): 1280x720 PNG, 492–1008 KB each.

## Runtime probe metrics (fresh `skirmish_match.tscn` per case)

Command (headless, real match scene bootstrap; log
`/tmp/opencode/map_density_visual/runtime_probe.log`):

```bash
timeout 300 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . \
  --script /tmp/opencode/map_density_visual/runtime_probe.gd \
  > /tmp/opencode/map_density_visual/runtime_probe.log 2>&1
```

Note: `mainland` duel seed 11 resolves to `biome=desert` via
`MapBiomeProfile.biome_for_seed` (`(seed*3+1)%4`); seed 13 is `meadow`, seed 12
is `forest`. The real skirmish scene always generates with 2 active players;
oversized maps keep capacity and `SkirmishWorld` fills unused spawn slots with
ghost home resources.

| Runtime case | Biome | Active/cap/spawns | Layout nodes/trees | World nodes/trees | Ghost | Gap max / cover12 | Barriers (seg trees, pass gap, open pass len, gap-sealed detour) | Validator / connectivity errors | Sealed world nodes |
|---|---|---|---:|---:|---|---:|---|---|---:|
| `mainland_duel_s11` | desert | 2/2/2 | 208 / 120 | 208 / 120 | 0 | 20.49 m / 0.790 | b0 6+6, 5.50 m, 6.6 m pass, 26.4 m detour; b1 6+6, 6.60 m, 6.6 m, 33.0 m | 0 / 0 | 0 of 74 |
| `mainland_duel_s13` (shot 01) | meadow | 2/2/2 | 296 / 208 | 296 / 208 | 0 | 20.67 m / 0.812 | b0 8+7, 5.50 m, 8.8 m pass, 24.2 m detour; b1 8+7, 6.60 m, 6.6 m, 30.8 m | 0 / 0 | 0 of 74 |
| `marshlands_duel_s11` (shot 02) | swamp | 2/2/2 | 505 / 392 | 505 / 392 | 0 | 15.61 m / 0.976 | b0 11+10, 5.59 m, 5.5 m pass, 36.3 m detour; b1 11+10, 8.36 m, 8.8 m, 41.8 m | 0 / 0 | 0 of 96 |
| `oasis_duel_s11` (shot 03) | desert | 2/2/2 | 198 / 110 | 198 / 110 | 0 | 20.93 m / 0.776 | b0 5+5, 5.50 m, 6.6 m pass, 24.2 m detour; b1 5+5, 6.60 m, 6.6 m, 24.2 m | 0 / 0 | 0 of 74 |
| `sea_four_s11_skirmish2p` (shot 04) | desert | 2/4/2 | 197 / 106 | 235 / 114 | 2 anchors (+38 nodes, +12 trees) | 17.44 m / 0.894 | b0 5+5, 5.50 m, 6.6 m pass, 24.2 m detour; b1 5+5, 6.60 m, 6.6 m, 24.2 m | 0 / 0 | 0 of 102 |

Runtime audit method: `MapCoverageMetrics.gap_metrics` / validator on the live
map's `MapDefinition` + generated layout; barrier tags grouped by
`feature=&"barrier"` / `barrier_id` / `segment_id` on the 1.1 m tile lattice
(segment connectivity, nearest endpoint pass gap = center distance − 1.1 m);
4-neighbour BFS from two tiles ~3.2 m either side of the pass gap must reach the
other side in 5.5–8.8 m and its path must cross the gap corridor; sealing only
the doorway cells between the two segment endpoints must force a 24.2–41.8 m
global detour (no alternative opening through the tree line). Runtime
connectivity audit rebuilds the 1.1 m blocked grid from every world tree/wood
node (including ghost trees), labels free components and checks all spawns and
all non-tree/non-fish world resource nodes (including ghost resources): 0 sealed
nodes and `spawn_ok=true` for every case (`free_components` 1 on land maps except
mainland s13 = 2 with tiny water-cut pocket; 4 on sea four islands).

Headless scene ready times (shared CPU, llvmpipe/headless): 2.0–4.4 s; visual
X11 probe ready times 2.4–5.1 s (`mainland s13` 2.84 s, `marshlands s11`
5.06 s, `oasis s11` 2.39 s, `sea four` 2.87 s).

## Deterministic layout / barrier probe (12 maps x both base modes)

Commands (logs `metrics_null_base.log` / `metrics_authored_base.log`):

```bash
PROBE_BASE_MODE=null timeout 420 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . \
  --script /tmp/opencode/map_density_visual/metrics_probe.gd \
  > /tmp/opencode/map_density_visual/metrics_null_base.log 2>&1
PROBE_BASE_MODE=authored timeout 420 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . \
  --script /tmp/opencode/map_density_visual/metrics_probe.gd \
  > /tmp/opencode/map_density_visual/metrics_authored_base.log 2>&1
```

`metrics_probe.gd` calls `MapGenerator.generate_for_match(seed, size, players,
base, archetype)` with `base=null` (sweep/simulator path) and with
`base=res://data/maps/test_valley.tres` (the base template the real
skirmish/network match scene passes in). Representative `base=null` results
(`n`=nodes, `t`=trees, `gap`=largest empty gap, `c12`=cover within 12 m,
`bt`=barrier trees; `sea_four` row here is 4-player layout, whereas the runtime
table above is the real 2-player skirmish plan):

| Case | Biome | n / t | barrier trees | gap / c12 | Validator / connectivity / sealed |
|---|---|---:|---:|---|---|
| mainland duel s11 | desert | 208 / 120 | 24 (6+6 twice, gaps 5.50/6.60) | 21.53 m / 0.792 | 0 / 0 / 0 |
| mainland duel s12 | forest | 430 / 342 | 34 (9+8 twice, gaps 5.50/7.28) | 17.62 m / 0.906 | 0 / 0 / 0 |
| mainland duel s13 | meadow | 296 / 208 | 30 (8+7 twice, gaps 5.50/6.91) | 20.67 m / 0.823 | 0 / 0 / 0 |
| mainland four s13 | meadow | 542 / 394 | 48 (12+12 twice, gaps 8.23/6.60) | 21.41 m / 0.829 | 0 / 0 / 0 |
| marshlands duel s11 | swamp | 505 / 392 | 42 (11+10 twice, gaps 5.59/8.36) | 15.61 m / 0.976 | 0 / 0 / 0 |
| marshlands four s11 | swamp | 883 / 706 | 66 (17+16 twice, gaps 5.50/6.60) | 16.52 m / 0.973 | 0 / 0 / 0 |
| oasis duel s11 | desert | 198 / 110 | 20 (5+5 twice, gaps 5.50/6.60) | 20.93 m / 0.776 | 0 / 0 / 0 |
| oasis four s11 | desert | 351 / 204 | 32 (8+8 twice, gaps 5.50/6.60) | 21.80 m / 0.779 | 0 / 0 / 0 |
| badlands duel s11 | desert | 194 / 106 | 18 (5+4 twice, gaps 5.50/6.60) | 23.20 m / 0.765 | 0 / 0 / 0 |
| sea duel s11 | desert | 149 / 62 | 0 (budget 0, no barriers) | 14.80 m / 0.985 | 0 / 0 / 0 |
| sea four s11 (4p) | desert | 294 / 146 | 22 (6+5 twice, gaps 5.50/6.60) | 15.48 m / 0.964 | 0 / 0 / 0 |
| island duel s11 | desert | 169 / 82 | 16 (4+4 twice, gaps 5.50/6.60) | 17.22 m / 0.934 | 0 / 0 / 0 |

Across both base modes (12 maps each = 44 barrier chains checked): all
validator and connectivity error lists empty, 0 sealed nodes, all segments
connected, all pass gaps 5.50–8.36 m (within 5.0–9.5 m contract), every open
pass route 5.5–8.8 m and crossing the gap corridor, and sealing only the gap
cells forces 22.0–52.8 m detours (or no route on some ocean islands). Largest
observed gap across the 24 probe layouts: 23.20 m (badlands duel s11).
Authored-base results are identical in counts/validation, with layout positions
differing for `mainland duel s11` (barriers move; gaps 5.50/6.60; detours
26.4/33.0 m) and `mainland duel s13` barrier 1 (gap shifts 6.91→6.60 m); runtime
table matches authored-base results because the real scene uses that template.

## Issues / observations (reported, not fixed)

1. **Seed→layout depends on the `base` template** (observability note, not a
   validator failure): `generate_for_match(seed, size, players, null, archetype)`
   used by sweep/simulator tools produces different barrier/spawn positions for
   some seeds than the real skirmish/network scene, which passes
   `data/maps/test_valley.tres` as `base` (e.g. `mainland duel seed 13` barrier 1
   at x=52.25, z=-34.7..-12.7, gap 6.60 m vs null-base gap 6.91 m near x=34).
   Counts/validation/gaps remain valid in both; seed-sharing or visual
   repro commands should specify the base template.
2. **Ghost economy inflates runtime counts on undersubscribed maps** (intended,
   needs accounting in checks): 2 active players on `sea four` produce layout
   197 nodes but world 235 nodes (+38: tree+8, gold+6, stone+4, berry+12,
   sheep+4, wood+4) around 2 unused spawn anchors; all ghost nodes pass the
   runtime sealed-node audit.
3. **Swamp overview readability**: marshlands ground renders near-black/dark
   navy at overview distance, making terrain relief hard to read (models,
   ponds, tree lines and resources remain clear). Visual polish risk only.
4. **Barrier anchoring is soft**: feature proximity is a placement score bonus,
   not a hard constraint; chains can be freestanding arcs. Route audit still
   measures 22–53 m detours when the pass gap is sealed, so barriers function as
   obstacles with a deliberate pass, but some chain ends can be walked around
   instead of being sealed against terrain/forest edges.
5. **Probe-only culling/fog interaction** (not a gameplay bug): an independent
   overview camera sees almost no resource models until
   `VisibilityCullingController` is disabled, because it culls against the
   gameplay RTS camera reference; full-map captures >95 m also need shadow range
   raised and fog disabled to avoid washed-out frames. Gameplay camera ranges
   are unaffected.
6. **Performance**: representative duel/four scenes boot in 2.0–5.1 s on shared
   CPU (marshlands duel slowest at 5.06 s). Huge marshlands cases were not
   re-timed or captured in this verification pass.

## Validation

- `git diff --no-index --check /dev/null docs/integration/map_density_visual.md`
  (untracked new report; standard `git diff --check` does not cover untracked
  files) → no whitespace/conflict output (exit 1 only because files differ).
  `grep -n '[[:blank:]]$' docs/integration/map_density_visual.md` → no matches.
- `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd`
  → `RESULT: PASSED (0 error(s), 0 warning(s))`, 218 `.tres` loaded, 9 registry
  maps / 174 entries (log `/tmp/opencode/map_density_visual/content_validation.log`).
- No full test suite, hygiene suite or export was run, per task scope.
- `git status --short docs/integration/map_density_visual.md` → only
  `?? docs/integration/map_density_visual.md` from this subagent; runtime/map/
  domain/test/tool files untouched by VERIFY-MAP-DENSITY.

## Artifacts

- Report: `docs/integration/map_density_visual.md` (new, only repo file added).
- Screenshots (1280x720, `/tmp/opencode/map_density_visual/`):
  `01_mainland_meadow_overview.png`, `02_marshlands_swamp_overview.png`,
  `03_oasis_desert_overview.png`, `04_sea_archipelago_overview.png`;
  crop evidence `_c01_*.png` … `_c04_*.png`.
- Probes: `/tmp/opencode/map_density_visual/visual_probe.gd`,
  `metrics_probe.gd`, `runtime_probe.gd`, helpers `dump_case.gd`,
  `dump_barriers.gd`, `runtime_debug.gd`.
- Logs: `/tmp/opencode/map_density_visual/shot01.log` … `shot04.log`,
  `runtime_probe.log`, `metrics_null_base.log`, `metrics_authored_base.log`.
