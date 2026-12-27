# Population Building "House" (`building.house`)

End-to-end delivery of a new data-driven population building: **House**
(`building.house`, display name **House**). Outpost-age unlock, +10 population
cap per completed House, 40 wood, 10 s build time, 2.2 m footprint, 220 HP,
built by workers like any other structure. All gameplay state remains
server-authoritative and data-driven; the world already sums
`BuildingDefinition.population_bonus` over constructed buildings in
`SkirmishWorld.get_population()`, so no `skirmish_world.gd` edit was needed.

## 1. Final contract

| Field | Value |
|---|---|
| ID / display name / model key | `building.house` / `House` / `building.house` |
| Role summary | `Raises the population cap by 10. Build several Houses to support a larger army.` (unique, no ellipsis, "population cap by 10" inside the first 32 chars) |
| Max health / footprint | 220.0 / `Vector2(2.2, 2.2)` (radius 1.1 m) |
| Cost | 40 wood, 0 stone, 0 gold, 0 food |
| Build time | 10.0 s |
| Population bonus | **+10** per completed House (sites add 0; destroyed Houses remove their own +10) |
| Prerequisites | `[building.town_center]` |
| Age unlock | `age.outpost` (listed once, right after Campfire in `unlocked_buildings`) |
| Buildable / blocks movement / requires water | true / false / false |
| Trains / drop-off / attack / heal / income / upgrades | none / none / 0 / 0 / 0 / `&""` |
| Vision range | 7.0 |
| Registry order (`BUILDING_FILES` -> build menu order) | index 2: Town Center, Campfire, **House**, Resource Camp, ... (page 1 tile 3 of 16; page 1 still fits 16 tiles, page 2 still 9) |
| Stacking / per-type cap | none: each completed House adds +10 independently |

Runtime behaviour verified in `SkirmishWorld`: pop cap 15 (Town Center) -> 25
after one completed House -> 35 -> 45; unfinished sites add 0; destroying one
House drops only its own +10; Reachability via `request_train`:
`population_cap` rejection at 15/15 becomes `ok` at 15/25.

## 2. Files created / changed (owned)

### Created
- `data/buildings/house.tres` — `BuildingDefinition` resource (stats above).
- `scripts/presentation/content/house_structure_factory.gd` — `HouseStructureFactory`
  (`class_name`, `RefCounted`, 264 lines). Primitive-only model via
  `BuildingVisualKit` + `PlaceholderPalette`: 145 meshes, one root `Node3D`
  (`HouseBuildingModel`) and `MeshInstance3D` children only (no scripts,
  collision or physics). Stone plinth, plastered timber-frame walls with dark
  timbers, steep terracotta gable roof with ridge cap/gold finials and
  bargeboards, gabled dormer, stone chimney with smoke puffs, plank door,
  timber porch with sloped roof, shuttered glowing windows (team-blue accents,
  flower box), fence with gate posts, woodpile under a lean-to, chopping stump
  with axe, barrels/sack, stepping-stone path and team pennant. Bounds:
  `min=(-1.29, 0.00, -1.14) max=(1.326, 3.94, 1.18)` -> rests on y=0, height
  3.94 m (3.5-4.0 m target), centered (centre x 0.018, z 0.02), half-extents
  1.326 x 1.180 inside `footprint/2 + 0.25` = 1.35 m.
- `tests/unit/test_population_building.gd` — 5 tests: definition contract,
  registry/build-menu order + Outpost unlock, role summary uniqueness/wording,
  model factory registration + primitive-only node audit + feature nodes,
  bounds/footprint/team-color recolor (team-blue accents through
  `TeamColorApplier`).
- `tests/integration/test_population_building_world.gd` — 3 tests: real worker
  build flow (cost rejection at 39 wood, atomic 40-wood spend, unfinished site
  adds no cap, completion 15 -> 25, second/third Houses stack to 35/45,
  destruction drops to 35), training unlock at cap (blocked `population_cap` at
  15/15 -> House -> training accepted and spawns at 16/25), and deterministic AI
  behaviour (no House far from cap, one House site on first decision when
  `used + 4 >= cap`, completes -> cap 25, bounded at 4 Houses, unaffordable falls
  through and resumes when affordable).
- `docs/integration/population_building.md` — this document.

### Modified (small, focused hunks)
- `scripts/application/services/skirmish_content_registry.gd` — added
  `&"building.house": "res://data/buildings/house.tres"` in `BUILDING_FILES`
  between `campfire` and `resource_camp`.
- `data/ages/outpost.tres` — added `&"building.house"` after
  `&"building.campfire"` in `unlocked_buildings`.
- `scripts/presentation/content/structure_model_factory.gd` — one dispatch case
  `&"building.house": return HouseStructureFactory.build()`.
- `scripts/presentation/content/placeholder_model_factory.gd` — added
  `&"building.house"` to `STRUCTURE_KEYS` (after campfire) and
  `&"building.house": "House"` to `DISPLAY_NAMES`.
- `scripts/presentation/content/content_gallery.gd` — added `building.house` to
  `BUILDING_ORDER` and to the 4th building row; comment counts 120 -> 121.
- `scenes/bootstrap/content_gallery.tscn` — subtitle 120 -> 121 models.
- `scripts/presentation/content/building_review.gd` — added `building.house` to
  `BUILDING_KEYS`.
- `scripts/ai/skirmish_ai_controller.gd` — minimal House hook (section 4).
- Stale non-HUD test expectations updated for 36 buildings / 49 structures /
  121 models / 28 buildable / age cumulative counts 12/20/29/32 and the House
  tile at position 2: `tests/unit/test_ages.gd`,
  `tests/unit/test_skirmish_ages.gd`, `tests/unit/test_progression_conditions.gd`,
  `tests/unit/test_building_prerequisites.gd`,
  `tests/unit/test_skirmish_definitions.gd`,
  `tests/unit/test_roster_expansion.gd`, `tests/unit/test_content_models.gd`,
  `tests/unit/test_all_icon_thumbnails.gd` (`BUILDABLE_IDS` + house),
  `tests/integration/test_building_prerequisites_world.gd`,
  `tests/integration/test_town_center_world.gd`.

## 3. HUD / UI status and exact pending snippets

No HUD/menu/theme/HUD-icon scripts were edited (owned by UI-POLISH).

- **Working today without HUD edits:** the build menu resolves tiles from
  `SkirmishWorld.get_buildable_building_ids_for_player()` (live data), so
  **House** appears on build-menu page 1, tile 3, labelled `House` with cost
  `40` and the 3D-rendered cottage thumbnail (`IconThumbnailCache` /
  `BuildingThumbnailCache`), and the selection panel shows the House card.
  The tile hint/tooltip is fed from `BuildingDefinition.role_summary` via
  `SkirmishHud._building_role_summary()` (data-driven; starts with
  "Raises the population cap by 10."). The top-bar population counter already
  shows `Population used / cap` and updates through `population_changed`.
- **Pending (UI-POLISH, off-limits file):** `scripts/presentation/skirmish/skirmish_hud_icons.gd`
  lacks `building.house` in `KNOWN_KEYS` and has no dedicated 2D glyph, so the
  2D fallback icon (headless/instant fallback before the 3D cache is ready) is
  the generic glyph and
  `tests/unit/test_skirmish_hud_icons.gd::test_registry_content_keys_are_known_and_have_distinct_dedicated_icons`
  currently fails on `building.house` (expected, not weakened). Exact snippet:

  ```gdscript
  # 1) KNOWN_KEYS: after &"building.campfire", (around line 63)
  &"building.town_center", &"building.campfire", &"building.house", &"building.resource_camp", ...

  # 2) _draw_building match: add a case after "building.campfire" (around line 465)
  "building.house":
      # Timber-frame cottage: steep red roof, plaster walls, chimney and lit window.
      _rect(img, 10, 23, 28, 20, CREAM)
      _rect(img, 9, 23, 30, 3, WOOD)
      _rect(img, 11, 35, 26, 3, WOOD)
      _poly(img, PackedVector2Array([Vector2(5, 25), Vector2(24, 8), Vector2(43, 25)]), RED)
      _frame(img, 10, 23, 28, 20, DARK, 2)
      _rect(img, 33, 7, 5, 12, STONE)
      _rect(img, 19, 31, 8, 12, WOOD)
      _rect(img, 30, 29, 5, 5, YELLOW)
      _rect(img, 13, 29, 5, 5, YELLOW)
  ```
- **Optional fallback-only (UI-POLISH):** `scripts/presentation/skirmish/skirmish_hud_format.gd`
  `BUILDING_ORDER` / `BUILDING_DISPLAY_NAMES` are only fallbacks when no live
  definition exists; they also omit farm/hunting_lodge/monastery/bazaar/shipyard
  and do not block House. If desired, add `&"building.house"` after campfire
  with `"House"`.

## 4. AI behaviour (`scripts/ai/skirmish_ai_controller.gd`)

Deterministic, server-side, bounded; tiny hunk inserted (re-read immediately
before editing because a balance agent was editing the same file):

- Constants: `HOUSE_BUILDING_ID = &"building.house"`, `MAX_AI_HOUSES = 4`,
  `HOUSE_POPULATION_BUFFER = 4`.
- `_ai_wants_house_now() -> bool`: true only when
  `used + 4 >= cap`, own Houses + sites `_count_own_buildings(&"building.house") < 4`,
  the House is age-unlocked and the data definition has `population_bonus > 0`.
- In `_try_start_construction()`, right after the age-requirement building
  jump-ahead and before the `BUILD_PLAN` loop:
  `if _ai_wants_house_now() and _try_start_building(builder, HOUSE_BUILDING_ID): return`.
  If the House is unaffordable/unplaceable, `_try_start_building` returns false
  and the AI falls through to the regular plan, so it never stalls; houses are
  never banked for and never consume the wave-2/new-building-cycle counters.
- Result: far from cap the AI ignores Houses; within 4 of cap it places a House
  site on its next decision (after its 2 s opening delay), completes it with a
  worker, and stops at 4 Houses (+40 cap).

## 5. Validation (commands and exact results)

All commands run from `/home/a/test/game` with
`GODOT=/home/a/test/Godot_v4.8-stable_linux.x86_64`.

| Check | Command | Result |
|---|---|---|
| Import | `$GODOT --headless --path . --import` | clean run, 0 `SCRIPT ERROR` (log `/tmp/opencode/pop_import2.log`; re-run after concurrent-agent edits settled) |
| Content validator | `$GODOT --headless --path . --script res://tools/run_content_validation.gd` | `RESULT: PASSED (0 error(s), 0 warning(s))` |
| New House tests + stale-count suites | `SUITES="res://tests/unit/test_population_building.gd,res://tests/integration/test_population_building_world.gd,res://tests/unit/test_ages.gd,res://tests/unit/test_skirmish_ages.gd,res://tests/unit/test_progression_conditions.gd,res://tests/unit/test_building_prerequisites.gd,res://tests/unit/test_skirmish_definitions.gd,res://tests/unit/test_roster_expansion.gd,res://tests/unit/test_content_models.gd,res://tests/unit/test_all_icon_thumbnails.gd,res://tests/integration/test_building_prerequisites_world.gd,res://tests/integration/test_town_center_world.gd" $GODOT --headless --path . --script /tmp/opencode/run_suite.gd` | `SUITES: 92 tests, 0 failed` (log `/tmp/opencode/pop_final1.log`) |
| Regression unit batch | `SUITES="test_roster_wave2,test_base_resource_hierarchy,test_content_validator,test_field_state,test_hud_building_tiles,test_nation_definitions,test_ship_expansion,test_skirmish_hud_roster,test_technology_graph_v2,test_skirmish_hud_pass3b,test_building_thumbnail_cache,test_team_colors"` (res:// paths) | `SUITES: 93 tests, 0 failed` (log `/tmp/opencode/pop_final2.log`) |
| AI/world integration batch | `SUITES="res://tests/integration/test_skirmish_world.gd,res://tests/integration/test_integrated_command_menu.gd,res://tests/integration/test_nation_world.gd,res://tests/integration/test_building_progression.gd,res://tests/integration/test_skirmish_field.gd" $GODOT --headless --path . --script /tmp/opencode/run_suite.gd` | `SUITES: 63 tests, 0 failed` (log `/tmp/opencode/pop_final3.log`; includes the full deterministic AI match in `test_skirmish_world.gd`) |
| HUD 2D icon test (off-limits file) | `SUITES="res://tests/unit/test_skirmish_hud_icons.gd"` | 10 pass, 1 expected failure: `building.house must be known` / `must not use the generic fallback glyph` (section 3 snippet pending UI-POLISH; test not weakened) |
| Code hygiene (run last) | `SUITES="res://tests/unit/test_code_hygiene.gd"` | 3/4 pass. `test_script_size_budget` fails on two files owned by the networking agent: `res://scripts/networking/dedicated/dedicated_server_bridge.gd` (1001 lines) and `res://scripts/networking/dedicated/room_registry.gd` (1001 lines), both 1 line over the 1000-line budget and untouched by this task. All House files pass (factory 264 lines, unit test 217, integration test 295; no print/TODO/FIXME/HACK; public functions fully typed). Log `/tmp/opencode/pop_hygiene.log`. |

### 5.1 Caveats

- `tests/integration/test_skirmish_match.gd` (HUD/scene suite, not owned) had
  18 failures at 22:32 caused by concurrent BALANCE/UI-POLISH work (unit costs
  changed, Barracks +5 pop, tile width 76 vs 72 px) — none related to House
  data, registry, model or world behaviour; it also iterates the live build
  menu and did pick up `building.house` tiles. It was not re-run after those
  owners' edits; re-run when their test updates land.

## 6. Rendered evidence (`/tmp/opencode/population/`)

Captured with `DISPLAY=:2`, 1600x900 (plus a 1280x720 resize step) via
`/tmp/opencode/population_shots.gd` on `scenes/match/skirmish_match.tscn`
(Test Valley, seed 4242, AI disabled, scratch settings override
`user://__vis_scratch_pop_houses.cfg`):

| File | Content |
|---|---|
| `house_closeup.png` | Selected completed House at maximum RTS zoom-in next to the Town Center: steep terracotta roof, dormer, smoking chimney, plaster + dark timber frame, blue shutters, porch roof, picket fence, woodpile/stump, barrels, pennant, worker + sheep for scale; HUD selection card "House" with 3D thumbnail and HP 198/198; top bar `Population 3 / 25`. |
| `settlement_with_houses.png` | Town Center + 3 Houses + villagers/units in one RTS frame with a Worker selected: pop counter `Population 7 / 45`, build menu page 1/2 with House tile third showing its 3D cottage thumbnail and 40 wood cost. |
| `hud_build_menu_1600x900.png`, `hud_build_menu_1600x900_crop.png` | Full build menu at 1600x900 (page 1/2) and 2x crop; House tile third, 3D thumbnail, `40` cost, unlocked/normal state. |
| `hud_build_menu_1280x720.png`, `hud_build_menu_1280x720_crop.png` | Same build menu at 1280x720; House tile third, 3D thumbnail, `40` cost. |
| `pop_counter_before_house.png` | 2x crop of the resource bar before construction: `Wood 800 ... Population 3 / 15`. |
| `pop_counter_after_house.png` | 2x crop after real worker construction: `Wood 760 ... Population 3 / 25` (40 wood spent, +10 cap). |
| `hud_pop_after_house.png` | Full 1600x900 frame with `Population 3 / 25` after completion. |
| `house_review_01.png` | Building-review render (`building_review.tscn --building=house`). |

Build-menu log from the harness (`pop` + tile list for both resolutions, 26
lines total): page 1/2, `building.town_center[Town Center|3d129],
building.campfire[Campfire|3d120], building.house[House|3d135],
building.resource_camp[Resource Camp|3d114], building.barracks[Barracks|3d133],
...` (3d widths = live render thumbnail sizes; House 135 px source).

## 7. Remaining work / notes for the lead

- **UI-POLISH:** apply the `skirmish_hud_icons.gd` snippet in section 3 so
  `test_skirmish_hud_icons.gd` goes green (2D fallback glyph for House).
- **Docs (`GAME_DESIGN.md`, lead-owned, not edited):** the file already states
  36 buildings and lists "House (pop cap; Town Center)" in the Outpost tier.
  Suggested detailed row / sentence for the building list:
  `House (building.house) — +10 population cap per completed House (stacks, no`
  `per-type cap); 40 wood, 10 s, 220 HP, 2.2 m footprint, 7 vision; Outpost Age,`
  `requires Town Center; role: "Raises the population cap by 10. Build several`
  `Houses to support a larger army."`
- `docs/BUILDING_ROLES_AND_PREREQUISITES.md` is a stale pre-Town-Center document
  (says 34 buildings, Campfire root); it is owned elsewhere and was not edited.
- `test_skirmish_match.gd` / HUD layout tests remain red from concurrent
  BALANCE/UI-POLISH changes, not from House.
- `test_code_hygiene.gd::test_script_size_budget` remains red because
  `dedicated_server_bridge.gd` and `room_registry.gd` are each 1001 lines
  (networking agent's files, not edited here).
