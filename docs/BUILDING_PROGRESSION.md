# Building-Hosted Progression

Wars of Zurna progression is hosted by buildings: technologies are researched in
the building that owns them, and age advances are hosted by the Campfire.
Starting and ticking progression are server-authoritative; if the host building
is missing, under construction, or destroyed, progress is blocked or paused and
resumes from the same point when a completed host stands again.

Contract: `docs/INTEGRATED_MENU_AND_BUILDING_PROGRESSION_CONTRACT.md` section A.
Integration notes for HUD/lead/AI: `docs/integration/progression_hosts.md`.

## 1. Technology hosts

`TechnologyDefinition.required_building` is the host building id. All 20
authored `data/technologies/*.tres` files use the mapping below. Hosts unlock no
later than the technology's unlocking age (validated by the content validator).

| Host building | Technologies | Unlocking ages |
|---|---|---|
| `building.resource_camp` | `tech.agriculture` | Outpost |
| | `tech.toolmaking` | Feudal |
| | `tech.imperial_administration`, `tech.imperial_logistics` | Imperial |
| `building.workshop` | `tech.masonry` | Outpost |
| | `tech.castle_engineering`, `tech.engineering_corps` | Castle |
| `building.blacksmith` | `tech.bronze_weapons` | Outpost |
| | `tech.chain_mail`, `tech.iron_weapons`, `tech.scale_armor` | Feudal |
| `building.barracks` | `tech.conscription` | Feudal |
| | `tech.arms_mastery`, `tech.veteran_arms` | Castle |
| | `tech.imperial_guard` | Imperial |
| `building.archery_range` | `tech.fletching` | Outpost |
| | `tech.bodkin_arrow` | Feudal |
| | `tech.volley_tactics` | Castle |
| `building.stable` | `tech.husbandry` | Outpost |
| `building.hunting_lodge` | `tech.hunting_tactics` | Feudal |

The six remapped files were `agriculture`, `masonry`, `bronze_weapons`,
`veteran_arms`, `bodkin_arrow`, and `hunting_tactics`; the other 14 already
matched the contract mapping.

## 2. Age hosts

`AgeDefinition` now exports:

```gdscript
@export var host_building_id: StringName = &"building.campfire"
```

All four `data/ages/*.tres` files set `host_building_id = &"building.campfire"`.
Advancing to the next age (Feudal, Castle, Imperial) requires the player's own
alive, completed Campfire. Existing age prerequisites (`required_buildings`,
`min_buildings`, `required_techs`) are unchanged and checked separately by
`AgeService`. An empty `host_building_id` means the age advance is unhosted and
ticks normally.

## 3. World rules

All checks use the player's own alive, constructed buildings; another player's
host or an under-construction site does not satisfy a host requirement.

### Research

- `can_research` / `request_research` keep their existing signatures and flow
  through `TechnologyTree`, which already rejects a missing
  `required_building` with `{"ok": false, "reason": &"missing_building"}`.
- Blocked feedback is `"Required building is missing."` (`is_error = true`).
- Starting research requires the host at request time; the cost is spent once
  and refunded if `TechnologyService.start_research` unexpectedly rejects.
- While research is active, `_tick_research(delta)` advances a player only when
  the active technology's host building is completed for that player. Without
  it progress freezes (no cost refund, no progress loss) and resumes when the
  host is rebuilt. Progress scales once by
  `get_nation_research_speed_multiplier(player_id)`.

### Age advance

- `can_advance_age(player_id)` keeps the existing order: valid player id,
  live match, `AgeService.can_start_advance` (max age / already advancing /
  listed `required_buildings`), next-age lookup, then the next age's
  `host_building_id` against the player's completed buildings. Missing host
  returns `{"ok": false, "reason": &"missing_building"}` before affordability.
- `request_advance_age` spends the advance cost atomically only after the host
  check passes; the cost stays spent if the advance later pauses.
- Missing-host feedback names the missing host building, for example
  `"Requires completed Campfire."` (listed `required_buildings` are also
  enumerated).
- `_tick_age_advance(delta)` advances a player only while the next age's host
  building is completed for that player, with the same single nation
  research-speed scaling. Pausing keeps the active advance, progress, and
  remaining time intact; rebuilding the host resumes and completion fires once.

## 4. Read-only helpers (`SkirmishWorld`)

```gdscript
func get_technologies_for_building(building_id: StringName) -> Array[StringName]
func get_technology_host_building_id(tech_id: StringName) -> StringName
func get_age_host_building_id(player_id: int) -> StringName
```

- `get_technologies_for_building`: technologies whose `required_building`
  equals `building_id`, sorted by unlocking age order, then `tier`, then id
  string. Unknown or unhosted buildings (including `building.campfire`) return
  an empty `Array[StringName]`. Example order for `building.resource_camp`:
  `tech.agriculture`, `tech.toolmaking`, `tech.imperial_administration`,
  `tech.imperial_logistics`.
- `get_technology_host_building_id`: `required_building` of a known technology,
  otherwise `&""` (unknown id or empty id).
- `get_age_host_building_id`: host building id required to advance to the
  player's next age (`&"building.campfire"` for all authored advances), and
  `&""` at maximum age.

No existing research/age API signatures or signals changed.

## 5. Content validator

`tools/content_validator.gd` enforces:

- Every technology `required_building` references a known building
  (existing error code `unknown_required_building`).
- Every non-empty age `host_building_id` references a known building
  (error code `unknown_host_building`, message
  `age '<age>' host_building_id requires unknown building '<id>'`).
- Optionally, a technology whose host building is unlocked in an age later
  than the technology's own unlocking age is an error
  (`host_building_unlocks_late`). Only checked when both the technology and
  host appear in age unlock lists.

Current authored content validates with 0 errors (176 resources loaded, 4 ages,
20 technologies; the 7 warnings are pre-existing uncovered-folder warnings).

## 6. Tests

New suite `tests/integration/test_building_progression.gd` (5 tests):

- host mapping for all 20 technologies plus helper sort order and age-host
  helper values through Imperial/max age;
- research rejected (`missing_building`) without a host, foreign host ignored,
  allowed and completed with own host, paused while host destroyed, resumed
  after rebuild, completion exactly once;
- age advance blocked without own completed Campfire (no spend, feedback names
  Campfire), allowed once restored;
- age advance paused while a host is destroyed and resumes after rebuild (using
  a copied age fixture hosted by Barracks so destroying the host via the
  building damage API does not end the match through the Campfire rule);
- nation research-speed multiplier applied once to hosted research/age ticks
  and unable to bypass a missing host.

Updated suites cover the remapped hosts and stop expecting research at start
without the host: `test_technology_tree`, `test_technology_service`,
`test_technology_graph_v2`, `test_ages`, `test_skirmish_ages`,
`test_skirmish_technology`, `test_skirmish_tech_bonuses`, `test_nation_world`,
and `test_content_validator` (new age host reference/unlock-order fixtures).

## 7. Known limitations / follow-ups

- The AI controller and HUD files were intentionally not edited by this pass.
  The AI build order and the minimal snippet for the lead are documented in
  `docs/integration/progression_hosts.md`. With the current unmodified AI,
  `test_ai_reaches_feudal_deterministically_and_keeps_playing` reaches Feudal
  at 114.1s but completes no research within its 160s window because the AI
  builds `building.resource_camp` at 275.2s in the headless probe.
- Destroying a player's own Campfire still ends the match through existing
  victory rules; live-match pause/resume of age progress is therefore tested
  with an alternate non-Campfire host fixture, while missing-Campfire gating
  uses a registry-detachment fixture.
- `AgeService.can_start_advance` remains host-agnostic; host enforcement lives
  in `SkirmishWorld.can_advance_age` and `_tick_age_advance` so block messages
  can name the host and synthetic AgeService fixtures keep working.
