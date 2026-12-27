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

### 3.3 `scripts/application/services/skirmish_world.gd` — PENDING (world owner)

Anchors as of line numbers in the current file (re-anchor by symbol before applying).

**Patch A — starting settlement (`_spawn_starting_force`, lines 868-877):**

```gdscript
func _spawn_starting_force(player_id: int, base_position: Vector3) -> void:
-	_spawn_building(player_id, &"building.campfire", base_position, true)
+	_spawn_building(player_id, &"building.town_center", base_position, true)
	for index: int in range(STARTING_WORKERS):
		var side: float = 1.0 if index % 2 == 0 else -1.0
-		var worker_pos: Vector3 = base_position + Vector3(2.5, 0.0, 1.7 * side)
+		# 4.8 m Town Center footprint: start workers just outside the plinth.
+		var worker_pos: Vector3 = base_position + Vector3(3.4, 0.0, 1.9 * side)
		_spawn_unit(player_id, &"unit.worker", worker_pos)
	for index: int in range(STARTING_MILITIA):
-		var militia_pos: Vector3 = base_position + Vector3(3.6, 0.0, -1.2 + 1.2 * float(index))
+		var militia_pos: Vector3 = base_position + Vector3(3.8, 0.0, -1.2 + 1.2 * float(index))
		_spawn_unit(player_id, &"unit.militia", militia_pos)
```

**Patch B — victory ownership (`_on_building_died`, lines 4484-4496):**

```gdscript
-	var was_campfire: bool = (
-		building.definition != null and building.definition.building_id == &"building.campfire"
-	)
+	var was_town_center: bool = (
+		building.definition != null and building.definition.building_id == &"building.town_center"
+	)
	var owner_id: int = building.owner_player_id
	building.queue_free()
	_refresh_eliminations_and_victory()
-	# Legacy no-roster 2-player matches keep the original campfire-destruction
+	# Legacy no-roster 2-player matches keep the original town-center-destruction
	# victory rule so existing 2p behavior stays identical. Roster/team worlds
	# use strict last-team-with-entities elimination above.
-	if was_campfire and _roster == null and _is_match_live():
+	if was_town_center and _roster == null and _is_match_live():
		var legacy_winner: int = get_opposing_player_id(owner_id)
		if legacy_winner > 0:
			_end_match(legacy_winner)
```

**Patch C (recommended) — hero spawn clearing a 4.8 m footprint (lines 107-108):**

```gdscript
-## Hero spawn offset behind the player's campfire (clear of workers/militia).
-const HERO_SPAWN_OFFSET: Vector3 = Vector3(-3.0, 0.0, -2.4)
+## Hero spawn offset behind the player's Town Center (clear of plinth/workers/militia).
+const HERO_SPAWN_OFFSET: Vector3 = Vector3(-4.4, 0.0, -3.2)
```

After patches A/B, `test_town_center_world.gd` should pass all 5 tests; before
them its 4 world tests fail on `player Town Center present` (data test passes).
No other `building.campfire` references remain in `skirmish_world.gd` besides
the optional comment on line 107.

## 4. Non-owned tests — breakages and concrete fixes

Owned tests (`test_content_models.gd`, `test_skirmish_definitions.gd`,
`test_ages.gd`, `test_town_center_world.gd`) are already updated. The 61 other
test files that mention `campfire` mostly keep working (campfire still exists
and still renders), but the following groups need edits by their owners.
Line numbers are current as of this pass.

### 4.1 Starting-building lookups (`building.campfire` -> `building.town_center`)

Every helper that finds the player's starting building by
`building_id == &"building.campfire"` returns `null` once Patch A lands.
Replace the id with `&"building.town_center"` (keep the helper name or rename
to `_town_center`) and update any dependent expectations:

- `tests/integration/test_fog_of_war_world.gd:44` (`_camp`), and line 115
  vision `13.0` -> `15.0` (plus optionally assert campfire = 14.0).
- `tests/integration/test_skirmish_animations.gd:61`
- `tests/integration/test_skirmish_match_animations.gd:45`
- `tests/integration/test_visibility_culling_runtime.gd:109`
- `tests/integration/test_harvest_world.gd:55`
- `tests/integration/test_resource_variety.gd:80`
- `tests/integration/test_seeded_maps.gd:216`
- `tests/integration/test_skirmish_field.gd:58`
- `tests/integration/test_worker_tool_rig.gd:119`
- `tests/integration/test_sheep_domestication_world.gd:172`
- `tests/integration/test_rally_point_world.gd:48`
- `tests/integration/test_rally_and_delivery_match.gd:49`
- `tests/integration/test_priest_conversion_world.gd:68,151`
- `tests/integration/test_multiplayer_world.gd:55,816`
- `tests/integration/test_skirmish_hud_contextual.gd:325,434`
- `tests/integration/test_battlefield_vfx.gd:68` (campfire line 386 spawns an
  extra campfire deliberately; keep that one)
- `tests/integration/test_skirmish_match.gd:70`
- `tests/integration/test_building_prerequisites_world.gd:84` (rename helper
  `_campfire` -> `_town_center`; see 4.4 for prerequisite assertions)
- `tests/unit/test_unit_variation.gd:431`
- `tests/unit/test_ship_expansion.gd:352`

Some tests iterate `get_buildings` and pick the first building rather than
filtering by id; those keep working once the starting building is the Town
Center, but review minimap/visual expectations that assumed a 3.2 m campfire
footprint (Town Center is 4.8 m).

### 4.2 HUD / command-menu / icon tests

- `tests/integration/test_skirmish_match.gd`
  - line 70: starting finder -> `building.town_center`.
  - lines 236-237 and 1550-1551: `get_build_button_text(&"building.campfire")`
    expected `"150w"` -> `"50w"`; add Town Center assertions
    (`"Town Center"` and `"350w 120s"`).
  - line 636 comment only (`Destroy the enemy Campfire` -> Town Center).
- `tests/unit/test_skirmish_hud_roster.gd`
  - `PLAYER_BUILDABLE_IDS` (line 10): prepend `&"building.town_center"`
    (23 -> 24 tiles, page 2 tile count 7 -> 8, two page dots stay: 16 + 8).
  - line 197 tooltip `Need 150 wood` -> `Need 50 wood` (campfire cost 50).
  - later prerequisite-gate cases that assume campfire is the root/free tile
    should use Town Center for root and expect Campfire to require it.
- `tests/unit/test_hud_building_tiles.gd` and
  `tests/unit/test_all_icon_thumbnails.gd`: prepend `&"building.town_center"`
  to `BUILDABLE_IDS` (lines 11-18 / 13-20); `rows.size()` 23 -> 24; page-2
  counts and lock/dim expectations shift accordingly. Campfire stays tile 2,
  now 50w and unlocked when Town Center exists.
- `tests/unit/test_skirmish_hud_icons.gd`: add `&"building.town_center"` to
  `BUILDING_KEYS` (line 26) so the new glyph is covered.
- `tests/unit/test_skirmish_hud_pass3b.gd`: `age_host` stub line 25 and line
  272 `&"building.campfire"` -> `&"building.town_center"` (HUD fallback/age
  host is Town Center). Stub selection context at lines 247-249 still models a
  Campfire that trains workers; switch it to Town Center or assert the new
  Campfire card (no tabs, `Heals 3/s` row).
- `tests/unit/test_skirmish_hud_visibility.gd:226-228`: stub context uses
  campfire with `trains: [unit.worker]`; change building id to Town Center (or
  drop `trains` for campfire).
- `tests/unit/test_skirmish_hud_roster.gd` lines 169-211 and
  `tests/unit/test_all_icon_thumbnails.gd` lines 390-407 select/open campfire
  tiles: still valid (campfire tile remains on page 1), only cost text changes.
- `tests/integration/test_qa_hud_real_clicks.gd` lines 74-85 click the campfire
  tile: still valid (50w is affordable at start; tile stays page-1 index 2),
  no change expected after Patch A.
- `tests/integration/test_integrated_command_menu.gd:298-316,519-545` and
  `tests/integration/test_skirmish_hud_pass3b.gd:218-233,316`: these assert
  Campfire owns Train + Age tabs and trains a Worker. Change `_owned_building`
  lookups to `&"building.town_center"` (and helper/messages to Town Center);
  Campfire now has no tabs. If a Campfire tab check is desired, assert
  `menu.get_tab_ids().is_empty()` for campfire.

### 4.3 Unit data / tech / age / model rosters

- `tests/unit/test_building_prerequisites.gd` (pins old root):
  - line 7 `const ROOT = &"building.campfire"` -> `&"building.town_center"`.
  - lines 90/122: `buildings.size()` and `role_summaries.size()` 34 -> 35.
  - lines 137-143: replace campfire root assertions with
    `buildings[&"building.town_center"]` root and assert
    `buildings[&"building.campfire"].prerequisite_buildings == [&"building.town_center"]`;
    the dependent list changes from `[ROOT]` to `[&"building.town_center"]`
    (and only Campfire needs `[ROOT]`).
  - error-message string expectations at lines 183, 193, 214, 271 now say
    `'building.town_center'` instead of `'building.campfire'` (they interpolate
    `ROOT` for some, hard-coded id for line 214 / role-summary duplicate).
- `tests/unit/test_skirmish_tech_bonuses.gd:7,557`: add
  `&"building.town_center"` to the core building lists; line 164 campfire stat
  test remains valid; line 543 (`can_start_advance` with only campfire) still
  returns `missing_building` (it checks Barracks/Blacksmith), optional rename.
- `tests/unit/test_technology_tree.gd:455-510` and
  `tests/unit/test_technology_service.gd:113,212`: prepend
  `"building.town_center"` to the building lists; expectations unchanged
  (techs require Resource Camp/Barracks/etc., not Campfire).
- `tests/unit/test_technology_graph_v2.gd:196`: add
  `"building.town_center": true` to the owned-buildings map (Campfire optional).
- `tests/unit/test_naval.gd:105-108` and
  `tests/unit/test_food_resource.gd:125-136`: Campfire no longer accepts food;
  switch the `accepts_dropoff(&"food")` assertions to
  `building.town_center` and assert Campfire rejects it.
- `tests/unit/test_skirmish_ages.gd` was already updated by the age owner
  (line 192 includes Town Center, outpost size 11).
- `tests/unit/test_building_grounding.gd`: no break (Campfire stays skipped);
  recommended to add `&"building.town_center"` to the supported loop at line 143
  and assert `is_supported(&"building.town_center", tc_def)` is true.
- `tests/unit/test_skirmish_definitions.gd`, `test_ages.gd`,
  `test_content_models.gd` are owned and already updated.
- Tests that only use `building.campfire` as a model/visual sample
  (`test_team_colors`, `test_rubble_visual`, `test_building_damage_visual`,
  `test_skirmish_fortifications`, `test_environment_visuals`,
  `test_building_thumbnail_cache`, `test_skirmish_hud_icons`,
  `test_pause_menu`, `test_strategic_planner`, `test_progression_conditions`)
  keep working; optionally add Town Center coverage.

### 4.4 Fixtures and integration prerequisite / world tests

- `tests/fixtures/building_prerequisite_fixture.gd`:
  - line 9 `PROBE_BUILDING_ID` -> `&"building.town_center"` (Campfire now
    requires Town Center, so placement probes using it would fail the
    prerequisite/missing-prereq path).
  - `SPOT_RING_START = 4.0` -> `6.0` and `SPOT_RING_STEP = 1.8` -> `3.2`
    (Town Center footprint radius 2.4 + source building/half extents + gap;
    the old ring overlaps the 4.8 m Town Center).
  - doc comments mention root Campfire -> root Town Center.
- `tests/integration/test_building_prerequisites_world.gd`:
  - line 84 helper -> `building.town_center` (rename `_campfire`).
  - line 121 free-spot probe -> `&"building.town_center"` with a larger ring
    (same spacing fix as fixture).
  - lines 339-350: expect `get_building_prerequisites(&"building.town_center")`
    empty, `get_building_prerequisites(&"building.campfire") == [&"building.town_center"]`,
    starting Town Center satisfies Campfire/Resource Camp/Barracks.
  - lines 531,545,550: build-offer matrix: Campfire now lists missing
    `[building.town_center]` when unsatisfied; other dependents expect
    `[&"building.town_center"]` satisfied by starter Town Center.
  - line 356: helper now returns Town Center, so destroying it still ends the
    legacy match (update message strings).
- `tests/integration/test_building_entity_foundation.gd`: no break (Campfire
  stays in `NO_FOUNDATION_IDS`); optionally add `building.town_center` to
  `SAMPLE_BUILDING_IDS` to lock its foundation plinth.
- `tests/integration/test_building_construction_stages.gd:260,312`: Campfire
  stays a valid sample; optionally add `building.town_center` to the
  representative list.
- `tests/integration/test_nation_world.gd:337`: shared building list for tech
  hosts works as-is (campfire still exists); add Town Center if testing age host.
- `tests/integration/test_skirmish_world.gd:1918`: build/placement request
  matrix includes `building.campfire`; with Patch A Town Center satisfies it,
  but add `town_center` to the affordability/cap list if the test opens the
  build menu or asserts buildable counts (26 -> 27).
- Any test asserting the HUD objective/result strings updated in
  `skirmish_hud_format.gd` / `skirmish_hud.tscn`: none found by grep at pass
  time, but the new strings are `Destroy the enemy Town Center (red) · protect
  your own`, `The enemy Town Center has fallen. Test Valley is yours.`,
  `Your Town Center has fallen. The enemy holds Test Valley.`,
  `Build a Town Center or Resource Camp.` and `Town Center hosts age advance`.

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

Note: the start-vision/RTS/hero shots were rendered by spawning the Town
Center directly in the harness because `skirmish_world.gd` Patch A was still
pending at capture time; after the patch the real start produces the same
settlement without harness spawning.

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

See the pass report for exact pass/fail counts and the known pending failures
(`test_town_center_world.gd` world tests fail until `skirmish_world.gd`
Patches A/B land; hygiene check is run last so concurrent agent edits do not
pollute the result).
