# Atmosphere Polish — Integration Notes for Lead

Owner: atmosphere agent (presentation lighting/shadows/water/VFX/fog polish).
This file lists the small hooks outside this agent's ownership that would let the
polish reach the last mile. Nothing here is required for the current changes to
run; each item is a suggestion with a concrete snippet.

## 1. What already landed in owned files

- `scenes/match/skirmish_match.tscn`: golden-hour `WorldEnvironment` + `Sun`
  (`ProceduralSkyMaterial` kept, test-pinned), camera rig pitch/distance tuned.
  `WorldEnvironment` now carries `scripts/presentation/effects/atmosphere_director.gd`.
- `scripts/presentation/effects/atmosphere_director.gd` (`WorldEnvironment` script):
  scales `Sun.directional_shadow_max_distance` from the map's `ground_size`
  diagonal (`clampf(diag * 0.92, 88, 150)`), sets 4-split PSSM with tuned split
  fractions, soft penumbra (`light_angular_distance = 0.9`), bias/normal bias,
  and spawns one `ContactShadowField`.
  Public helpers: `get_contact_field()`, `get_effective_shadow_distance()`.
- `scripts/presentation/effects/contact_shadow_field.gd` + `contact_shadow.gdshader`:
  one MultiMesh (up to 3072 instances) of soft radial blobs under buildings,
  units, forest trees (`DecoTree_*`, `Sapling_*`), broadleaf props and resource
  trees (`ResourceNode_*` via `world.get_tree_nodes()`). Rebuilt every 0.3 s,
  no physics, no gameplay state. Look for `ContactShadowField` under
  `WorldEnvironment`.
- `scripts/presentation/fog/fog_of_war_overlay.gdshader`: feathered frontier
  (extra linear taps), drifting procedural mist banks, bluish unexplored shroud;
  uniform names `fog_state`, `unexplored_color`, `explored_color`,
  `visible_alpha` unchanged (plus `mist_color`, `explored_mist_color`,
  `edge_softness`, `mist_strength`, `mist_speed`, `mist_scale`).
- `scripts/presentation/environment/valley_ground.gd`: richer emerald meadow
  wash (`pattern_id == 0`) that keeps painted earth/trail colours.
- `scripts/presentation/environment/valley_water.gd` split into
  `scripts/presentation/water/water_material.gd`,
  `water_fords.gd`, `water_ridge_dressing.gd` (all files ≤ 1000 lines).
  New archetype support, built automatically from `MapDefinition`:
  - ponds (`extra_water_centers` / `extra_water_radii`): `PondWater`, `PondFoam`,
    `PondLilies` (optional), `PondReeds` (optional), container metas
    `pond_count`, `has_ocean`.
  - ocean (`land_centers` / `land_radii`): `OceanWater` (depth/coast-coloured
    grid over the full `ground_size` at `water_level`) and `OceanFoam`
    (lapping rings around every island coastline); meta `has_ocean`.
  - Legacy lake/river/ford/ridge nodes unchanged.
- `scripts/presentation/content/building_grounding.gd`: foundation plinth
  palette warmed to sandstone (`#b7a17d` cap, `#5d5142` skirt) so settlements
  no longer show pale gray slabs.
- `scripts/presentation/animation/battlefield_vfx_controller.gd` +
  `scripts/presentation/effects/vfx_particle.gdshader`: sparks, motes, puffs
  and campfire smoke now render as soft billboarded radial particles (hot core
  + halo, wispy smoke) instead of flat squares; hit sparks are larger, slightly
  longer-lived and spawn 5 shards.
- `scripts/presentation/animation/tree_felling_fx_controller.gd`: falling-tree
  dust puffs reuse `vfx_particle.gdshader` (soft wispy billboard, `wisp 0.78`)
  so felling dust is a feathered cloud instead of hard white squares.
- `scripts/presentation/environment/valley_ground.gd`: `pattern_id == 1`
  (forest biome) repainted as a painterly moss/duff wash with soft dappled
  canopies and warped leaf-litter drifts (no per-triangle facets, no polka-dot
  grid); swarm/desert/meadow atmosphere values nudged toward golden hour.
- `scripts/presentation/environment/valley_biome_dressing.gd`: biome props now
  respect still water on every archetype (`TerrainShape.water_distance` already
  folds in lake + ponds + ocean); grass tufts / cacti no longer float in the
  sea or grow inside oasis ponds (also checked by `test_biome_grounds.gd`).

## 2. Fog of war — ownership moved to FOW-VISION (notes only)

Lead update: a dedicated FOW-VISION agent now owns `scripts/presentation/fog/**`
(including `fog_of_war_overlay.gdshader`) and the fog wiring in
`skirmish_match.gd`. This agent made no further fog edits after that note and
left the current shader on disk untouched as a starting point. Requested
behavior to keep in mind while wiring (from the lead note): units inside the
player's fog-of-war memory (previously explored, currently out of vision) must
not render, buildings stay visible in their last-seen state, and unexplored
areas must be fully black. The current overlay shader blends a bluish mist
(`unexplored_color`, `explored_mist_color`, `mist_strength`, `mist_speed`,
`mist_scale`, `edge_softness`) over both regions; reaching "fully black"
unexplored areas means either passing near-black colors / zero mist from the
controller or retuning the shader, which is now FOW-VISION's call.

Earlier observation kept for reference: `world.is_fog_enabled()` reads `true`
by default in a match while `skirmish_match.gd` does not instantiate
`FogOfWarController`, so the main viewport showed no overlay in baseline shots
(`12_fog_of_war.png`); the minimap fog was already active. A manual harness
that instantiates `FogOfWarController` and calls `configure(world, map, player)`
confirmed the overlay renders with feathered edges (`21_fog_of_war.png`).
Also check that `MatchSetupState`'s `fog_of_war_enabled` option is forwarded to
`world.set_match_options(...)`.

## 3. HUD / third-person overlap

- In hero (third-person) mode the hero-mode chip overlaps the open command
  menu footer line ("Workers ready") at 1280×720; the command menu footer sits
  under the chip. Suggest moving the chip left of the command menu or hiding
  the footer while the chip is visible (HUD files are not owned here).
- Command-menu / HUD hierarchy, icons and gold-black theming scored well in
  baseline; no changes made here.

## 4. Selection/team rings in dense combat

`team_color_applier.gd` draws fairly heavy opaque blue discs/rings on every
owned unit and resource node; in a 20-unit melee (`16_combat_*` shots) the
rings merge into a flat blue mass that hides feet/grounding and fights the new
contact shadows. `test_team_color_applier`-style tests pin ring colour/alpha
contracts, so this agent did not weaken them. Suggested next step: lower the
fill alpha or ring thickness for *selected/non-selected* states, or draw only
the outer rim for non-selected units (owners of `team_color_applier.gd` /
HUD selection visuals).

## 5. Backdrop vs map-edge void

`BOUNDS` hides the `Backdrop` node in matches and adds a black void beyond the
playable bounds. `ValleyBackdrop` (still used by menus/duel) keeps its warm
peak and treeline palette; in-match the horizon is now driven by the
`ProceduralSkyMaterial` horizon/ground colours + warm haze fog. If the void
plane reads as a hard dark band against the sky, tinting the void to the fog
colour (or letting it fade into the sky horizon) would blend it; that file is
owned by BOUNDS, so this is a note only.

## 6. External test regression observed (not owned here)

`tests/integration/test_battlefield_vfx.gd` currently has 3 failing tests
(`test_deterministic_across_two_identical_runs`,
`test_effect_cap_eviction_clear_detach_and_world_freed`,
`test_gather_chips_campfire_embers_and_healing_shrine_glow`) plus 2 follow-on
`global_position` nil errors. They come from world startup now spawning
`building.town_center` instead of `building.campfire`
(`skirmish_world.gd` line ~878): the test helper `_campfire()` looks for a
starting `building.campfire` entity, and `BattlefieldVfxController` only emits
campfire embers for `building.campfire`. Suggested owner-side fix: either keep
a campfire entity at the town centre or update the test helper + ember trigger
to accept `building.town_center`. This agent did not edit that test or the
world. Everything else in the atmosphere/VFX presentations was verified with
the new-test and harness passes listed in `docs/ATMOSPHERE_REVIEW.md`.

## 7. Dedicated duel / other scenes

Only `scenes/match/skirmish_match.tscn` was edited. If `dedicated_duel.tscn`
(or future menu backdrops) want the same procedural look, copy the
environment subresource values and attach `atmosphere_director.gd` to its
`WorldEnvironment` node; it is a no-op when the `WorldEnvironment` has no
sibling `Sun` / `TestValley` / `SkirmishWorld` nodes (it simply does nothing).
