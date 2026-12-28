# Wars of Zurna — Atmosphere & Feel Review (screenshot-backed)

Reviewer: atmosphere agent (presentation-only scope).
Date: 2026-12-27.
Evidence: 1600×900 PNG renders in `/tmp/opencode/atmosphere/` captured with
`/home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game --script
/tmp/opencode/atmo_shots_*.gd` on `DISPLAY=:2` (Compatibility/OpenGL renderer,
the renderer used for all shots). Screenshots live outside the repo on purpose
(no binary assets added to git); re-running the harnesses regenerates them.

## 1. Method

- **Baseline**: 10 categories scored from the pre-change world/menu/action
  shots (`01`–`22` at 21:24–21:32).
- **Rounds**:
  - R1 — environment, sky/sun, camera rig, meadow ground wash, water shader,
    tree shadow budget.
  - R2 — `AtmosphereDirector` (map-scaled PSSM shadows) + `ContactShadowField`,
    warm building foundations, soft VFX particle shader, fog overlay shader
    rewrite, `valley_water.gd` split + pond/ocean archetypes, swamp puddle
    redesign, forest ground wash, biome-dressing still-water clearance,
    soft felling dust.
  - Final — re-shot all sets after every code change and re-ran unit,
    integration and hygiene suites.
- **Map context**: the OPEN-MAP generator chooses biome/archetype per seed;
  seed 4242 on a duel now yields `mainland` + `swamp` biome (72×66 ground,
  64×58 playable). Menus, action shots and world shots use that seed; shots
  `23`–`28` rebuild the match map in-place with `MapGenerator.generate_for_match`
  for the ponds, oasis, island and sea archetypes and the forest/meadow biomes.
  Because of this, the visuals in `04`–`22` are *swamp* biome (darker/mossier
  than the earlier meadow captures).
- **Not claimed**: no score is 10/10. Section 4 lists the blockers, several of
  which live outside this agent's file ownership.

## 2. 10-category scorecard (baseline → final)

| # | Category | Baseline | Final | Main evidence (in `/tmp/opencode/atmosphere/`) |
|---|---|---|---|---|
| 1 | Lighting & sky mood | 5 | **8** | `11_third_person.png` (blue→warm golden horizon, haze, silhouetted pines), `09_lake.png`, `27_sea_desert.png`, `14_settlement_clean.png` |
| 2 | Shadow quality & grounding | 5 | **8** | `08_forest.png`, `09_lake.png`, `14_settlement_clean.png`, `15_construction_site.png`, `19_felling_a.png`, `29_combat_vfx_1.png` |
| 3 | Terrain & water | 5 | **8** | `09_lake.png` (lake/foam/lilies/reeds), `23_ponds_meadow.png`, `24_oasis_desert.png`, `25_island_meadow_wide.png`, `26_island_meadow_shore.png`, `27_sea_desert.png`, `28_forest_mainland.png`, `06_rts_wide.png` (puddles) |
| 4 | Vegetation, dressing & backdrop | 7 | **8** | `08_forest.png`, `09_lake.png`, `23`–`28`, `19_felling_a.png` |
| 5 | Building silhouettes & material detail | 7 | **8** | `13_settlement_hud.png`, `14_settlement_clean.png`, `15_construction_site.png`, `07_rts_camp_close.png` |
| 6 | Unit & hero readability | 7 | **7** | `07_rts_camp_close.png`, `11_third_person.png`, `17_combat_b.png`, `29_combat_vfx_1.png` |
| 7 | VFX & combat feedback | 5 | **7** | `29_combat_vfx_1.png`, `30_death_puff_1.png`, `20_felling_b.png`, `31_felling_dust_soft.png` |
| 8 | RTS camera framing & depth | 7 | **8** | `04_rts_start.png`, `06_rts_wide.png`, `09_lake.png`, `14_settlement_clean.png`, `21_fog_of_war.png` |
| 9 | HUD / command-menu polish | 7 | **7** | `10_hud_command_menu.png`, `13_settlement_hud.png`, `22_victory_overlay.png` |
| 10 | Menus/setup readiness + overall cohesion | 8 / 6 | **8 / 7** | `01_main_menu.png`, `02_nation_select.png`, `03_game_setup.png`, `04`–`28` |

### Category notes

1. **Lighting & sky mood — 8.** Golden-hour `ProceduralSkyMaterial` (top
   `(0.15,0.34,0.72)`, horizon `(0.99,0.8,0.57)`, energy 1.12), ACES exposure
   1.05 / white 1.22, glow, light haze fog (`density 0.0029`, aerial 0.72),
   contrast 1.14 / saturation 1.18, sun `(1,0.85,0.66)` energy 1.34. All four
   biomes now push toward warm horizon + cool sky. Ceiling: BOUNDS hides
   `Backdrop` and draws a pure-black void beyond the playable rectangle, so
   top-down shots show black wedges against the sky; swamp biome still reads
   dark/chilly in top-down.
2. **Shadow quality & grounding — 8.** `AtmosphereDirector` computes
   `clampf(ground_diagonal * 0.92, 88, 150)` (89.86 on 72×66), 4-split PSSM
   `0.07/0.2/0.48`, split blending, fade start 0.9, blur 1.5, angular distance
   0.9, bias 0.035 / normal bias 1.0. `ContactShadowField` adds a single
   MultiMesh (≤3072 soft radial blobs) under units, buildings and trees,
   refreshed every 0.3 s and freed-node safe. Long raking tree/building shadows
   read clearly (`08`, `09`, `14`, `15`). Ceiling: low-poly shadow edges are
   hard-edged blobs in places, heavy team discs and aura rings from other
   agents cover feet and fight the contact shading.
3. **Terrain & water — 8.** Terrain shader now has a painterly emerald meadow
   wash (`pattern_id 0`, keeps authored earth/trails), a painterly moss/duff
   forest floor (`pattern_id 1`, soft dapple + warped leaf drifts instead of
   polka dots/facets), swamp pools/scum, desert ripples. `valley_water.gd`
   split into `water_material.gd`, `water_fords.gd`,
   `water_ridge_dressing.gd` (all ≤1000 lines) and now builds **ponds**
   (`PondWater`, `PondFoam`, `PondLilies`, `PondReeds`) and **ocean**
   (`OceanWater` depth/coast-coloured plane, `OceanFoam` lapping rings around
   island coastlines) from `MapDefinition`. Swamp puddles were redesigned as
   organic lobed meshes with a feathered murky-water shader (no teal discs, no
   rim ring, no hatching — see `06`, `09`). Biome props respect still water
   (`TerrainShape.water_distance` covers lake + ponds + ocean) so grass/cacti
   no longer float in the sea or grow inside oasis ponds. Ceiling: desert sand
   still shows strong per-triangle low-poly facets (`24`, `27`); `WaterPolish`
   keeps one lake palette across biomes because `test_biome_grounds` pins
   "WaterPolish children untouched" for `_apply_water_tint`; ocean shadows read
   slightly violet.
4. **Vegetation, dressing & backdrop — 8.** Dense low-poly pines, broadleaf
   autumn trees, dead trees, mushrooms, reeds/cattails/lilies, moss clumps,
   ocean-island cacti/shrubs/palms, deterministic per-biome dressing. Backdrop
   hills/peaks/treeline exist (menus/duel) but are hidden in-match by BOUNDS;
   black void rim keeps this below 9.
5. **Building silhouettes & material detail — 8.** Warm sandstone foundation
   palette (`#b7a17d` cap, `#5d5142` skirt) removed the pale-gray slab look;
   buildings now sit on readable plinths. Town-center camp, staged construction
   scaffold, roofs/banners/flags and auras come from other agents and look
   strong in `14`/`15`; own contribution is the grounding palette only.
6. **Unit & hero readability — 7.** Clear silhouettes at RTS zoom and in hero
   view (`07`, `11`), contact blobs ground them. Dense melee clumps into a mass
   of heavy blue/red discs (`17`, `29`) so readability did not improve this
   round; the twin aura rings/beam at the town centre are also very dominant.
   Both effects are owned by other agents.
7. **VFX & combat feedback — 7.** New `vfx_particle.gdshader` renders sparks,
   motes, puffs and smoke as camera-facing soft radial billboards (hot core +
   halo, wispy noise); hit sparks are bigger, last 0.24 s and spawn 5 shards;
   felling dust now uses the same soft wisp shader (`20`, `31`). Verified in
   `29`/`30`: soft glowing hit sparks and death puffs render without hard
   squares. Ceiling: sparks are partially hidden by clumped units and team
   discs at default RTS zoom.
8. **RTS camera framing & depth — 8.** Rig pitched to 48° with 23–36 distance
   range, far clip 150; shots `04`, `06`, `09`, `14` frame camps, lake and
   settlements with clear foreground/background layering and long shadows;
   hero camera (`11`) shows the golden horizon. Fog overlay (manual harness
   `21`) adds depth haze. Black void border and oversized aura rings still
   distract in wide shots.
9. **HUD / command-menu polish — 7.** No HUD files owned; command menu cards,
   gold-black theme and victory overlay look consistent (`10`, `13`, `22`).
   The hero-mode chip still overlaps the command-menu footer line at 1280×720
   (reported to lead, HUD not owned).
10. **Menus/setup readiness + overall cohesion — 8 / 7.** Menus unchanged and
    clean (`01`–`03`); match world now forms a coherent low-poly golden-hour
    look across four biomes and five map archetypes (mainland, ponds, oasis,
    island, sea). Cohesion is held at 7 by the black map-edge void, biome
    water tint gap, heavy aura rings/discs, and fog-of-war overlay not wired in
    the live match.

## 3. Validation summary

Exact commands and counts are in the final agent report; logs:

- `/tmp/opencode/atmo_final_unit.log` — 11 unit suites (atmosphere director,
  environment visuals, biome grounds, water visuals, building grounding,
  backdrop edge, forest visuals, fog presentation, camera controller, rubble,
  burning): **61 tests, 0 failed**.
- `/tmp/opencode/atmo_final_integ.log` — 10 integration suites (tree felling
  FX, battlefield visuals, skirmish animations, skirmish match animations, hero
  camera, hero mode, map archetypes, map bounds void, building aura visual,
  battlefield VFX): **61 tests, 2 failed** — both in `test_hero_mode.gd`
  (expects `"240 / 240"`, gets `"650 / 650"` after an external hero-HP balance
  change; not owned here).
- `/tmp/opencode/atmo_action_run2.log` — final action/VFX harness runs: **0
  script errors** after the `ContactShadowField` freed-unit fix.
- New test file `tests/unit/test_atmosphere_director.gd` (4 tests) covers
  shadow-distance scaling/clamps, PSSM settings, contact-field counts/radii,
  freed units and null setup.
- `test_code_hygiene.gd` run last: **4 tests, 0 failed** (typed public APIs,
  1000-line budget, discoverable scripts, no debug/unfinished markers).
- Per lead note, `scripts/presentation/fog/**` and the fog wiring in
  `skirmish_match.gd` were left untouched after FOW-VISION took ownership; the
  fog overlay shader on disk is the version from this task's R2 pass
  (`21_fog_of_war.png` was captured with a manual harness before hand-off).

## 4. Remaining work / blockers (not 10/10 yet)

- **BOUNDS**: black void around the playable rectangle and hidden `Backdrop`
  are the biggest ceiling on lighting, horizon and cohesion. Tinting the void
  to the fog/horizon colour or letting the backdrop show would lift categories
  1, 4, 8 and 10.
- **FOW-VISION**: fog ownership moved mid-task; overlay shader preserved on
  disk. Live match still does not wire `FogOfWarController`; requested
  "unexplored = fully black, units hidden outside current vision, buildings
  last-seen" needs controller/shader changes owned by FOW-VISION.
- **VISUALS / team rings**: heavy blue/red discs and large orange aura
  rings/beam dominate combat and camp shots; lowering fill alpha/thickness for
  non-selected units would restore grounding and contact shadows.
- **Water**: biome-tinted polished water (lake/river) and slightly less faceted
  desert/ocean terrain would push terrain & water toward 9.
- **HUD**: hero chip overlaps command-menu footer at 1280×720.
- **External tests**: `test_hero_mode.gd` 2 failures from hero HP change
  (`240` → `650`); owner should update expectations. `test_battlefield_vfx.gd`
  briefly failed when world startup swapped `building.campfire` for
  `building.town_center`, then passed 6/6 in the last run.
