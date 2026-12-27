# Building-hosted progression integration notes (HUD / lead / AI)

Feature documentation: `docs/BUILDING_PROGRESSION.md`.
Contract: `docs/INTEGRATED_MENU_AND_BUILDING_PROGRESSION_CONTRACT.md` section A.

## Already applied (shared files)

- `data/technologies/*.tres` — all 20 `required_building` hosts remapped to the
  contract mapping (6 files changed: `agriculture`, `masonry`,
  `bronze_weapons`, `veteran_arms`, `bodkin_arrow`, `hunting_tactics`; 14 were
  already correct).
- `data/ages/*.tres` — all 4 ages set `host_building_id = &"building.campfire"`.
- `scripts/domain/content/age_definition.gd` — exported
  `host_building_id: StringName = &"building.campfire"`.
- `scripts/application/services/skirmish_world.gd` — Campfire host check in
  `can_advance_age` (before affordability, reason `missing_building`), host
  pause gates in `_tick_research` and new `_tick_age_advance` (single nation
  research-speed scaling), host-aware age feedback
  (`"Requires completed Campfire."`), and the three read-only helpers below.
- `tools/content_validator.gd` — age `host_building_id` known-building check
  (`unknown_host_building`) and optional technology-host unlock-age ordering
  check (`host_building_unlocks_late`); technology `required_building` known
  check already existed (`unknown_required_building`).
- Tests: new `tests/integration/test_building_progression.gd`; updated
  `test_technology_tree`, `test_technology_service`, `test_technology_graph_v2`,
  `test_ages`, `test_skirmish_ages`, `test_skirmish_technology`,
  `test_skirmish_tech_bonuses`, `test_nation_world`, `test_content_validator`.

Not edited in this pass: `scripts/ai/skirmish_ai_controller.gd`,
`scripts/presentation/skirmish/skirmish_hud*.gd`,
`scenes/ui/skirmish_hud.tscn`, `scripts/presentation/skirmish/skirmish_match.gd`,
HUD tests, `tests/**/test_skirmish_match*`.

## HUD wiring notes

Existing HUD research/age signals and calls stay valid; no world method
signatures changed. Use the new helpers for host-scoped panels:

- Research page for an own constructed building
  `definition.building_id`: list only
  `world.get_technologies_for_building(definition.building_id)`. It is already
  sorted by unlocking age order, then tier, then id. Do not show other
  buildings' technologies; unknown/unhosted buildings return an empty list.
- Group active/available research snapshots by host with
  `world.get_technology_host_building_id(tech_id)` (unknown -> `&""`).
- Age page: show age controls only when
  `world.get_age_host_building_id(1) == definition.building_id`. At maximum age
  the helper returns `&""` (show final-age badge, no advance tile). All authored
  advances are hosted by `building.campfire`.
- Active research/age progress stays in the host building's page using
  existing `get_active_research` / `get_research_progress` /
  `get_research_remaining` and `is_advancing_age` / `get_age_advance_progress`
  / `get_age_advance_remaining`. When the host is missing, the world freezes
  the timer (progress stops changing, no loss/refund) and resumes on rebuild.
- Block reasons: `can_research` returns `missing_building` for a missing host
  (feedback `"Required building is missing."`); age block reason is available
  via `get_age_advance_block_reason(1)` and returns `missing_building` with
  feedback `"Requires completed Campfire."` when the own Campfire is missing.
- No global research or age buttons/overlays: only the selected host
  building panel exposes its own progression controls.

## AI implications (lead action needed)

`tests/unit/test_skirmish_ages.gd::test_ai_reaches_feudal_deterministically_and_keeps_playing`
does **not** complete research within its 160s window with the current
unmodified AI controller. It fails only:

- `AI completed at least one research` (`completed_research.size() >= 1`), and
- `world.get_researched_technologies(ENEMY).size() >= 1`.

Feudal is still reached deterministically at 114.1s, and economy/army/determinism
assertions still pass. All other affected suites pass.

### Headless probe (unmodified AI, 600s, test_valley, player Campfire kept alive)

Observed chronological events (seconds):

| Time | Event |
|---|---|
| 0.1 | Campfire constructed; age Outpost |
| 15.4 | Barracks constructed |
| 114.1 | Feudal Age reached |
| 182.4 | Farm constructed |
| 275.2 | **Resource Camp constructed** |
| 296.1 | Research started: `tech.agriculture` |
| 308.1 | Research completed: `tech.agriculture` |
| 351.3 | Healing Shrine constructed |
| 405.6 | Hunting Lodge constructed |
| 512.1 | Research started: `tech.toolmaking` |
| 528.1 | Research completed: `tech.toolmaking` |
| 549.8 | Market constructed |

Within the 160s test window the AI has **not** built `building.resource_camp`
and starts/completes **no** research. Cause: `resource_camp` is second in
`BUILD_PLAN` after Barracks; `_run_economy_step()` returns early while
`_is_saving_for_age()` is true, which starts at `AGE_START_SECONDS = 14.0` for
Feudal (its `required_buildings` list is empty) and lasts until Feudal completes
at 114.1s; afterward wood is spent on units/etc. and Resource Camp only arrives
at 275.2s. `_try_research` itself already filters via
`get_available_research_ids` and needs no host logic change.

### Minimal AI snippet for lead

In `scripts/ai/skirmish_ai_controller.gd`, swap the first two `BUILD_PLAN`
entries (around lines 58-61) so the Resource Camp (tech host for Agriculture)
is built before the Barracks:

```gdscript
const BUILD_PLAN: Array[Dictionary] = [
	{"id": &"building.resource_camp", "count": 1},
	{"id": &"building.barracks", "count": 1},
	{"id": &"building.market", "count": 1},
```

The rest of `BUILD_PLAN` stays unchanged. Verified without editing the AI file
via a headless subclass probe that prioritizes `building.resource_camp` before
the base plan: Resource Camp completed at **13.6s**, Feudal reached at
**80.1s**, `tech.agriculture` started at 91.1s and completed at **103.1s**; at
160s: 6 units, buildings Campfire + Resource Camp + Farm + Hunting Lodge, 5
busy workers — satisfying every assertion in
`test_ai_reaches_feudal_deterministically_and_keeps_playing`. More general
future polish (optional): have `_is_saving_for_age()`/`_try_start_construction()`
consider the cheapest available research host as well as age requirements.

## Commands / results (this pass)

- Content validator:
  `timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd`
  -> `RESULT: PASSED (0 error(s), 7 warning(s))`; 176 `.tres` scanned
  (176 loaded), 6 registry maps / 137 entries; all 7 warnings are pre-existing
  `uncovered_folder` warnings.
- New suite `tests/integration/test_building_progression.gd`: 5/5 PASS.
- Updated progression/world suites: `test_skirmish_technology` (11/11),
  `test_skirmish_tech_bonuses`, `test_technology_tree`,
  `test_technology_service`, `test_technology_graph_v2`,
  `test_tech_tree_data_provider`, `test_ages`, `test_progression_conditions`,
  `test_content_validator`, `test_skirmish_world`, `test_nation_world`,
  `test_resource_variety`, `test_priest_conversion_world`,
  `test_skirmish_naval`, `test_roster_expansion`, `test_roster_wave2`,
  `test_ship_expansion`, `test_strategic_planner`, `test_ai_profiles`,
  `test_code_hygiene` all pass.
- `tests/unit/test_skirmish_ages.gd`: 6/7 PASS; the only failure is
  `test_ai_reaches_feudal_deterministically_and_keeps_playing` on the two
  research assertions described above (AI controller is lead-owned per
  contract).
- Final affected-suite batch: 196 tests, 1 failed (core 131 tests / 1 failed;
  secondary economy/roster/naval/planner batch 65/65 PASS). The single failure
  is the AI research assertion above; no production rules were weakened.
