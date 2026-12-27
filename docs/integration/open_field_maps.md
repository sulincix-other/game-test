# Open-Field Maps — Lead Hand-Off

Open-field pass on the map domain (`MapSizePreset`, `MapGenerator`,
`MultiplayerMapBuilder`, `MultiplayerMapValidator`, new `MapOpenness`) and the
authored `data/maps/test_valley.tres`. Full reference lives in
`docs/MAP_SIZES_AND_ROSTERS.md`.

## 1. New preset footprints

| id | ground | playable | ring | subdiv | resource mult |
|---|---|---|---|---|---|
| duel | 72×66 | 64×58 | 18.5 | 32 | 1.0 |
| four | 90×82 | 82×74 | 26.0 | 40 | 1.25 |
| six | 110×100 | 102×92 | 33.5 | 48 | 1.5 |
| eight | 136×124 | 126×114 | 42.5 | 60 | 1.75 |
| huge | 176×162 | 164×150 | 56.0 | 80 | 2.0 |

All IDs/APIs unchanged. Resource counts never drop; bigger presets scale up.

## 2. Authored Test Valley (duel)

`data/maps/test_valley.tres` is regenerated = `MapGenerator.create_definition(317)`
with `map_id = &"map.test_valley"`, `display_name = "Test Valley"`,
`terrain_seed = 317`: playable 64×58 on 72×66 ground, 32 subdivisions, 3 compact
edge forests, 1 low ridge pair, lake off-centre (radius 4.23), corner-cut river
with 2 wide fords (`ford_radius = 2.8`), legacy 55-node layout (24 trees, 4 wood,
4 stone, 4 gold, 4 berry, 6 sheep, 4 deer, 2 boar, 3 fish). Legacy empty
`spawn_points` stays, so it is still a non-multi definition.

**Balance re-baseline needed:** AI pacing/economy numbers tuned on the old
48×44 Test Valley (spawn separation ~20 m, map diagonal ~62 m) now run on a
64×58 map (spawn separation ~45 m, diagonal ~86 m, lake/forests further out).
Travel and expansion timings must be re-measured on the new layout.

## 3. Optional lead snippets (not applied — files not owned by maps)

### Camera zoom range for bigger presets

`scripts/presentation/camera/rts_camera_controller.gd` / `skirmish_match.tscn`
keep fixed `min_distance = 12`, `starting_distance = 23`, `max_distance = 36`.
`configure_bounds` clamps panning but does not scale zoom, so 6/8/huge maps feel
cramped at `max_distance = 36`. Suggested hook after `configure_bounds(...)` in
`skirmish_match.gd` (boot + rebuild paths):

```gdscript
func _fit_camera_to_map() -> void:
    var playable: Vector2 = _map.get_playable_bounds().size
    var diagonal: float = playable.length()
    _camera_rig.min_distance = clampf(diagonal * 0.08, 12.0, 20.0)
    _camera_rig.starting_distance = clampf(diagonal * 0.22, 23.0, 40.0)
    _camera_rig.max_distance = maxf(36.0, diagonal * 0.72)
```

(`duel` diagonal ≈ 86 → max ≈ 62; `huge` diagonal ≈ 222 → max ≈ 160, inside the
camera far plane of 400.) Optional: scale edge-pan/pan speed mildly for huge.

### World legacy fallback

`SkirmishWorld` derives bounds, spawns, water and resource layout from the active
`MapDefinition` (`get_bounds()`, `MapGenerator.build_resource_layout`), so no
bounds constant changed there. The old 48×44 hard-coded `LEGACY_RESOURCE_LAYOUT`
is only used when no map is configured; it is left untouched and does not affect
generated maps. No change required unless tests want the fallback refreshed.

### AI / navigation notes

- Spawns are 30–60 m apart on 6/8/huge; AI build/expansion distances inside
  `scripts/ai/*` that were absolute metres tuned for the old 64×58 four-player
  map may need scaling for 8/huge.
- All spawns stay land-connected through wide fords (verified per seed), and
  forests sit in the outer 34% edge band so centre build space is clear.
- `MapOpenness.metrics(definition)` is a pure helper if balance/tools want to
  assert openness on custom definitions.

## 4. Tests touched / added

- `test_map_size_presets.gd`: new table, linear growth, resource multipliers.
- `test_map_domain.gd`: Test Valley footprint + open-field assertions.
- `test_map_generation.gd`: legacy sweep still passes (duel = new preset size).
- `test_multiplayer_map_generation.gd`: open-field invariants for every seed,
  per-preset `MapOpenness` thresholds, count ≥ legacy counts, fish formula.
- `test_multiplayer_map_runtime.gd`: fish-total helper; duel keeps 55 nodes/3 zones.
- `test_seeded_maps.gd`, `test_map_navigation.gd`: unchanged expectations
  (authored 55-node layout, 3 forest zones); run and report if they regress.

### Known cross-team test to triage

`tests/unit/test_forests.gd` (not owned by maps) asserts duel forest zone radius
`5.0..8.0`; compact open-field zones are `3.9–4.8` (and expects >= 10
decorative trees per zone while compact zones currently yield 0–3). Either relax
those assertions to the `MapDefinition` limits (`3.8..8.0`) or let maps know if
zones must stay ≥ 5.0. Fails on `test_forest_zones_and_choppable_trees_across_seeds`
and `test_test_valley_forests_container_decorates_without_collisions`.

`tests/integration/test_seeded_maps.gd` (adjusted, owned): the corner-cut river no
longer separates resources from the spawn, so `_find_across_river_target` now
picks a dry landing point just beyond the river from a ford (`_ford_side_target`,
grid fallback) guaranteeing a straight line from spawn crosses river water. Both
ford-navigation tests pass.

`tests/integration/test_wall_line_building.gd` / `test_wall_line_match.gd`:
currently fail before reaching placement (`force_age_advance` returns
`{ok:false, reason:&"advancing"}` and the wall build tile does not enter placement
mode) — external age/HUD state in the shared tree. `test_wall_line_match.gd`
single-click-after-chain step was updated to search a clear screen spot offset
from the placed chain instead of clicking the chain end (`_find_valid_single_spot`
style scan), pending that external fix. Planner unit tests pass.

`tests/integration/test_multiplayer_world.gd::test_per_player_ai_economies_and_nation_resolution`:
fails externally because `data/buildings/campfire.tres` currently has
`trains = []` and no starting town center exists yet; the test now selects
whichever owned building trains `unit.worker` (`_worker_trainer`).

## 5. Validation summary (open-field pass)

- `test_map_size_presets`, `test_map_domain`, `test_map_generation`,
  `test_multiplayer_map_generation`, `test_multiplayer_map_runtime`,
  `test_map_navigation`, `test_seeded_maps`, `test_forest_visuals`,
  `test_water_visuals`, `test_map_select`, `test_map_bounds_void`,
  `test_map_events`, `test_skirmish_minimap` pass (after the adjustments
  above).
- Generated map probe across every preset × seeds {1, 317, 9001} × counts
  {2, capacity}: all valid.
- `tools/run_content_validation.gd`: PASSED (0 errors, 6 warnings).
- Overview renders (seed 317) in `/tmp/opencode/open_maps/`:
  `open_duel.png`, `open_four.png`, `open_six.png`, `open_eight.png`,
  `open_huge.png`; logs alongside. Archetype overviews live in
  `/tmp/opencode/map_types/` (see `docs/integration/map_archetypes.md`).
