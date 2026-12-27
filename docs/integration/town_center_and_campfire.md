# Town Center + Campfire Outpost Integration

Follow-up pass replacing the starting **Campfire** with a **Town Center**
(`building.town_center`, settlement heart and victory building) and repurposing
**Campfire** (`building.campfire`) as a cheap forward rest/heal outpost. All
gameplay state stays server-authoritative and data-driven; this pass adds no
new gameplay systems, only data, presentation and validation.

## 1. Final contract

| Field | `building.town_center` (new) | `building.campfire` (repurposed) |
|---|---|---|
| Role | Settlement heart + victory building | Forward rest fire outpost |
| HP / footprint | 1600 / 4.8 x 4.8 | 260 / 2.6 x 2.6 |
| Cost / build time | 350 wood, 120 stone / 60 s | 50 wood / 12 s |
| Population bonus | +15 | 0 |
| Drop-off kinds | wood, stone, gold, food | none |
| Trains | `unit.worker` | none |
| Vision | 15 m | 14 m |
| Heal | none | `heal_per_second = 3.0` within 6.0 m |
| Aura ability | none | `ability.campfire_warmth` (aura, allies, heal, radius 6, tick 1 s, heal 3, warm orange visual) |
| Age host / victory | Yes (`ROOT_BUILDING_ID`, default `AgeDefinition.host_building_id`) | No |
| Prerequisites | `[]` (only root) | `[building.town_center]` |

Dependents that previously listed `building.campfire` as prerequisite
(`barracks`, `farm`, `field`, `healing_shrine`, `hunting_lodge`,
`resource_camp`, `watchtower`, `wooden_wall`) now require
`building.town_center`, so Campfire is an optional rest outpost rather than a
mandatory gateway.

## 2. Files changed in this pass (owned)

- **Data**: new `data/buildings/town_center.tres`, rewritten
  `data/buildings/campfire.tres`, new `data/abilities/campfire_warmth.tres`,
  8 dependent `data/buildings/*.tres` prerequisite updates.
- **Registry/domain**: `scripts/application/services/skirmish_content_registry.gd`
  (`building.town_center` entry first in `BUILDING_FILES`, `ROOT_BUILDING_ID =
  &"building.town_center"`, prerequisite doc comment);
  `scripts/domain/content/age_definition.gd` default
  `host_building_id = &"building.town_center"`.
- **Presentation**: `scripts/presentation/content/building_core_hall_factory.gd`
  (`build_town_center()`: 120 primitive meshes, stone keep + buttresses +
  crenels, plaster/timber great hall with front gable, crest shield, hanging
  banners, warm windows, smoking chimneys, central watch tower with slate
  pyramid roof and gold finial, flanking team flags; bounds 5.11 x 7.50 x 4.92 m
  inside the 4.8 m footprint + 0.25 allowance);
  `scripts/presentation/content/placeholder_model_factory.gd` (structure key +
  display name), `building_review.gd` and `content_gallery.gd` orders,
  `scenes/bootstrap/content_gallery.tscn` subtitle (120 models, camera distance
  104 -> 110 to keep row 0 with 10 buildings inside the 1600x900 frame);
  `scripts/presentation/buildings/building_aura_visual.gd` (`CAMPFIRE_COLOR
  #ff8a3c` selected for `campfire`/`warmth` tags before the green heal default).
- **HUD/icons**: `skirmish_hud_format.gd` (build order, display name, objective
  result/pop-cap strings), `skirmish_hud_icons.gd` (known key + new Town Center
  2D glyph), `skirmish_hud.gd` (`_age_host_building_id` fallback and age-detail
  hint -> Town Center), `scenes/ui/skirmish_hud.tscn` (objective text).
- **Owned tests**: `tests/unit/test_content_models.gd` (120 keys / 48
  structures / 35 buildings / 24 strict footprints / gallery 120 + 125 labels),
  `tests/unit/test_skirmish_definitions.gd` (35 buildings, TC/Campfire contract,
  buildable 27, worker trainers TC+Dock), `tests/unit/test_ages.gd` (35
  buildings, 31 shared buildings, outpost 11/feudal 19/castle 28/imperial 31,
  host = Town Center), new `tests/integration/test_town_center_world.gd`.
- **Docs**: this file, `docs/INTEGRATED_MENU.md` follow-up note.

## 3. Hot files — status and exact patches

### 3.1 `scripts/ai/skirmish_ai_controller.gd` — ALREADY MIGRATED

Verified in tree: `_get_own_town_center()`, `_try_rebuild_town_center()`,
`_can_assault_town_center()`, `building.town_center` assault targeting/training,
and the optional plan entry `{"id": &"building.campfire", "count": 1}` at line
~80 (late forward rest fire, valid 50-wood outpost; keep or drop as desired).
No further patch needed.

### 3.2 `data/ages/*.tres` — ALREADY MIGRATED

Verified in tree: all four ages set
`host_building_id = &"building.town_center"` (line 11) and
`data/ages/outpost.tres` line 22 starts `unlocked_buildings` with
`&"building.town_center"`. `test_ages.gd` passes with these files.

### 3.3 `scripts/application/services/skirmish_world.gd` — APPLIED

Applied by lead at 22:01:42:
- `_spawn_starting_force` (line 878): spawns `building.town_center`; workers at
  `Vector3(3.4, 0.0, 1.9 * side)` and militia at
  `Vector3(3.8, 0.0, -1.2 + 1.2 * index)`, clear of the 4.8 m plinth.
- `_on_building_died` (lines 4496-4510): `was_town_center` /
  `building.town_center` decides legacy 2p victory; extra Campfires no longer
  end the match.
- `HERO_SPAWN_OFFSET` (lines 109-110): `Vector3(-4.4, 0.0, -3.2)`.

`test_town_center_world.gd` is 5/5 green against the patched world. No further
world edits are needed.

## 4. Non-owned tests — status and remaining fixes

Verified after the world patch landed: `test_town_center_world.gd` 5/5 green.
Unit suites passing without edits: `test_content_models`,
`test_skirmish_definitions`, `test_ages`, `test_all_icon_thumbnails`,
`test_hud_building_tiles`, `test_skirmish_hud_icons`,
`test_skirmish_hud_pass3b` (unit), `test_building_grounding`,
`test_skirmish_tech_bonuses`, `test_technology_tree`,
`test_technology_service`, `test_technology_graph_v2`, `test_skirmish_ages`.

Already migrated by other owners (no action needed): `test_nation_world.gd`,
`test_building_progression.gd`, `test_skirmish_world.gd`,
`test_skirmish_animations.gd`, `test_skirmish_match_animations.gd`,
`test_multiplayer_world.gd`, `test_seeded_maps.gd` (they now look up
`building.town_center`; re-run after the patch).

### 4.1 Unit tests still failing (verified, current line numbers)

- `tests/unit/test_skirmish_hud_roster.gd:198` — expects `"Need 150 wood"` for
  Campfire; change to `"Need 50 wood"`. Optional: prepend
  `&"building.town_center"` to `PLAYER_BUILDABLE_IDS` (line 10) to cover the
  new first tile (the test uses a stub list, so not required for green).
- `tests/unit/test_skirmish_hud_visibility.gd:226-228,239-241` — stub models
  old Campfire (Trains Worker + Age host). Change stub id/name to
  `&"building.town_center"` / `"Town Center"`; expected tile `["unit.worker"]`
  stays. Optionally add a Campfire stub assertion (no tabs).
- `tests/unit/test_building_prerequisites.gd` (6 failures):
  - line 7 `ROOT = &"building.campfire"` -> `&"building.town_center"`.
  - lines 90/122: `34` -> `35`.
  - lines 137-143: root assertions target `building.town_center`; add
    `campfire.prerequisite_buildings == [ROOT]`; the dependent list
    (`resource_camp`, `field`, `barracks`, `watchtower`, `healing_shrine`,
    `hunting_lodge`, `wooden_wall`, `farm`) asserts `[ROOT]` (now TC), and
    Campfire requires TC.
  - validator error strings at lines ~183, ~193, ~214, ~271 now interpolate
    `'building.town_center'` (line 214 duplicate prereq uses `ROOT`; line 271
    duplicate role_summary matches root -> `'building.town_center'`).
  - `test_distinctness_...` line 294 auto-passes once ROOT=TC (loads ROOT into
    var `campfire`); clean up by asserting TC accepts food dropoff and
    Campfire rejects dropoff.
- `tests/unit/test_food_resource.gd:125-136` — loop `[camp, market, dock]`
  expects food dropoff; switch to `[town_center, market, dock]` and assert
  Campfire rejects food.
- `tests/unit/test_progression_conditions.gd:273` — unlocked buildings `30` ->
  `31` (Outpost list gained `building.town_center`).
- `tests/unit/test_naval.gd:105-108` — `camp.accepts_dropoff(&"food")` ->
  `town_center`; assert Campfire rejects. (The ship-cost mismatch in
  `test_ship_definitions_...` is unrelated: `data/units/*ship*.tres` costs were
  changed by another pass at 21:28.)

### 4.2 Integration tests still needing edits

Fresh grep shows `building.campfire` starter lookups remain in:
`test_fog_of_war_world.gd:44` (`_camp`; also vision `13.0` -> `15.0` at line
115 and probe distances calibrated to 13 m, Campfire is now 14 m),
`test_harvest_world.gd:55`, `test_rally_point_world.gd:48` (+ line 379 message
and line 422 far Campfire), `test_rally_and_delivery_match.gd:49`,
`test_resource_variety.gd:80`, `test_skirmish_field.gd:56`,
`test_worker_tool_rig.gd:117`, `test_sheep_domestication_world.gd:170`,
`test_battlefield_vfx.gd:66` (keep line 386 campfire stress spawns),
`test_priest_conversion_world.gd:68` (`_origin`),
`test_visibility_culling_runtime.gd:107`,
`test_building_prerequisites_world.gd:82,121,339-360,531-555` plus
`tests/fixtures/building_prerequisite_fixture.gd:9,10-11` (ring `4.0/1.8` ->
`6.0/3.2`). Replace starter lookup id with `building.town_center` (helper
rename optional) and re-run: they otherwise return `null` or hit
`not_dropoff` / `cannot_train`.

HUD/menu integration expectations:
- `test_integrated_command_menu.gd:298-316,519-545` — expects Campfire to host
  Train + Age; switch building lookups/assertions to `building.town_center`
  (or assert Campfire tabs are empty). The research/real-click tests failing
  with `missing_prerequisite building.town_center` should clear on re-run now
  that the world patch landed.
- `test_skirmish_hud_pass3b.gd` (integration) lines 218-233, 316+ — same
  Campfire Train/Age -> Town Center change; re-check
  `test_enemy_selection...` and `test_audio_pause...` after switching lookups.
- `test_skirmish_hud_contextual.gd:325,434` — starter lookup -> town_center;
  line 201 Campfire tile click should clear after the world patch.
- `test_qa_hud_real_clicks.gd:74-85` — no edit needed once world patch ran
  (Campfire tile unlocked by starter TC).
- `test_skirmish_match.gd` — helper `_campfire` lines 67-70 -> town_center;
  population `10` -> `15` at lines 192, 1073, 1515; `150w` -> `50w` and
  Campfire Train+Age/train-panel assertions at lines 208, 236-237, 256-314,
  1006, 1047-1073, 1550-1551, 2427-2436; result strings lines 773-775 now say
  `enemy Town Center` / `Your Town Center` / `Both settlements`; destruction
  labels lines 311-315, 636-641, 715-718.
- `test_skirmish_world.gd`, `test_nation_world.gd`,
  `test_building_progression.gd`, `test_multiplayer_world.gd`,
  `test_skirmish_ages.gd` — already migrated; re-run after patch.


### 4.3 Post-patch re-run snapshot (22:06)

Owners are migrating tests concurrently (`test_rally_point_world.gd` updated
22:05 and now passes; `test_qa_hud_real_clicks.gd`, `test_building_upgrade_tab`
and `test_research_flow` in `test_skirmish_hud_pass3b.gd` now pass).
Post-patch batch: 47 tests, 13 failed. Remaining failures in that batch:
- `test_fog_of_war_world.gd` (2): `_camp` -> town_center; recalibrate probes
  and vision 13 -> 15 (Campfire 14).
- `test_harvest_world.gd` (1): `_campfire` helper -> town_center
  (`global_position` on null at line 373).
- `test_building_prerequisites_world.gd` (3 failures + script errors at lines
  147/346/377): root TC, count 34 -> 35, fixture ring spacing.
- `test_integrated_command_menu.gd` (2): Campfire Train+Age -> Town Center
  lookups (lines 298, 519).
- `test_skirmish_hud_pass3b.gd` (4): `_owned_building(&"building.campfire")`
  at lines 218/316 and enemy-camp/training lookups -> Town Center.
- `test_skirmish_hud_contextual.gd` (1): `_campfire` lookups at lines 325/434.

## 5. Rendered verification (`/tmp/opencode/town_center/`, 1600x900, DISPLAY=:2)

All shots inspected at full resolution; generator is the temporary harness
`/tmp/opencode/town_center_shots.gd` (spawns the Town Center/Campfire through
the real `SkirmishWorld._spawn_building` path and drives the real
`skirmish_match.tscn` HUD/camera):

- `town_center_review.png` — `BuildingReview` close-up: 120 meshes, bounds
  5.11 x 7.50 x 4.92 m, 35 building keys; reads as stone keep + great hall +
  watch tower with team flags/banners and glowing lantern room.
- `campfire_review.png` — Campfire close-up: 80 meshes, bounds 3.02 x 1.58 x
  2.73 m inside the 2.6 m footprint + 0.25 allowance.
- `starting_settlement_rts.png` — RTS start view: Town Center on the plinth,
  workers/militia around it, worker selected, Build page 1 with Town Center
  (350w 120s) tile 1 and Campfire (50w) tile 2, objective text updated to
  "Destroy the enemy Town Center (red)".
- `command_menu_build_tiles.png` + `command_menu_build_tiles_menu2x.png` —
  command menu band and 2x crop: first 16 tiles all 3D thumbnails
  (`building.town_center` 129 px, `building.campfire` 120 px, etc.).
- `campfire_heal_aura.png` — constructed forward Campfire with warm orange
  double ring aura (not green heal color), damaged units resting inside the
  6 m circle, HUD card showing `Campfire · Heals 3/s`.
- `hero_mode_settlement_view.png` — third-person hero camera facing the
  settlement: hero in foreground, Town Center behind, Campfire aura and
  resting units to the right, hero HUD bar visible.

All shots were re-rendered after the world patch landed (run5, DISPLAY=:2):
the settlement shots use the real world-spawned starting Town Center, workers
and militia (no harness spawning for the starter); the forward Campfire is
spawned through `SkirmishWorld._spawn_building` for heal-aura staging.

## 6. Validation commands

```bash
# parse/import check (must print no SCRIPT ERROR / Parse Error)
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --import

# content validator (must end RESULT: PASSED, 0 errors)
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --script res://tools/run_content_validation.gd

# targeted suites (headless)
SUITES="res://tests/unit/test_content_models.gd,res://tests/unit/test_skirmish_definitions.gd,res://tests/unit/test_ages.gd,res://tests/integration/test_town_center_world.gd" \
  timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --script /tmp/opencode/run_suite.gd
```

Wrap-up results: content validator PASSED (0 errors, 6 warnings); headless
import clean; `test_town_center_world.gd` 5/5 green; owned unit suites
(`test_content_models.gd`, `test_skirmish_definitions.gd`, `test_ages.gd`)
green; `test_all_icon_thumbnails`, `test_hud_building_tiles`,
`test_skirmish_hud_icons`, `test_skirmish_hud_pass3b` (unit),
`test_building_grounding`, `test_skirmish_tech_bonuses`,
`test_technology_tree`, `test_technology_service`, `test_technology_graph_v2`,
`test_skirmish_ages` green; `test_code_hygiene.gd` 4/4 green (run last).
Latest unit batch: 132 tests, 12 failed, all in non-owned tests listed in 4.1.
