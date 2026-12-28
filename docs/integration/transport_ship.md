# Troop Transport Ship — Non-World Implementation

User request (verbatim): "asker taşıma gemisi olsun. kuşatma silahı hariç birim taşısın. kapasitesi 5 ile başlasın yükseltilebilir olsun."
= Add a troop transport ship; carries units except siege weapons; capacity starts at 5 and is upgradeable.

## Status

- **Applied now (non-world):** definitions/rules (`TransportRules`), unit + technology data, registry,
  age unlocks, Dock/Shipyard train lists, low-poly transport ship model, HUD glyph, content gallery
  exhibit, pure/contract tests, validator.
- **Pending (HERO-owned files, not edited in this pass):** `skirmish_world.gd` dynamic capacity +
  siege rejection + public capacity APIs, local right-click boarding/landing UI, selection card
  `Cargo X / Y`, inspect overlay rows. Exact old→new snippets are in
  `docs/integration/transport_ship_world_patch.md`; apply after HERO-RPG finishes and add
  `tests/integration/test_transport_ship_world.gd` per the matrix there.
- Network command schema already has `embark`/`land` (`SkirmishCommandCodec`, executor, room client);
  no wire change is needed for capacity or siege rejection (server validates both).

## Data & stats

### Unit `data/units/transport_ship.tres` (`unit.transport_ship`, "Troop Transport")

| Field | Value |
|---|---|
| Role / domain | `naval` / `naval` (water only) |
| Model key | `unit.transport_ship` |
| Health / speed | 240 HP / 4.6 m/s |
| Attack | 0 damage (unarmed), range 4.0, interval 1.5 (technical fields) |
| Vision | 10.0 m |
| Cost | 55 wood, 20 gold |
| Train time / pop | 16 s / 1 population |
| Base transport capacity | **5** (`UnitDefinition.transport_capacity = 5`) |
| Tags | `naval`, `ship`, `transport` |
| Trained at | Dock (10 hulls) and Shipyard (11 hulls), right after `unit.fishing_boat` |
| Unlocks | Feudal Age (`age.feudal.unlocked_units`) |

### Technologies (both hosted by `building.dock`, empty `stat_modifiers`)

| Tech | Tier / Age | Prerequisite | Cost | Research | Capacity bonus |
|---|---|---|---|---|---|
| `tech.reinforced_transports` "Reinforced Transports" | 2 / Feudal | none | 60 wood, 30 gold | 22 s | **+3** (`transport_capacity_bonus = 3`) |
| `tech.armored_transports` "Armored Transports" | 3 / Castle | `tech.reinforced_transports` | 90 wood, 25 stone, 60 gold | 30 s | **+4** (`transport_capacity_bonus = 4`) |

Capacity ladder for a Troop Transport: **5 → 8 → 12** (additive, applied to all owner ships including
ones already afloat once the world patch is applied). Hard cap `TransportRules.MAX_TRANSPORT_CAPACITY = 20`
for both the summed bonus and final capacity. Legacy ships with no authored `transport_capacity` keep
`TransportRules.LEGACY_SHIP_TRANSPORT_CAPACITY = 4` for backward compatibility; the 10 existing ships
keep `transport_capacity = 0` in data and resolve to 4 through the fallback. Non-ships resolve to 0.

## Pure rules — `scripts/domain/combat/transport_rules.gd` (`TransportRules`)

- `is_naval(definition)` — movement_domain `naval` (or role `naval` fallback).
- `is_transport_ship(definition)` — naval + authored capacity > 0 or `transport` tag.
- `is_siege_weapon(definition)` — role `siege`, tags `siege`/`ram`/`bombard`/`artillery`/`sunder`,
  or explicit ids `unit.catapult`, `unit.trebuchet`, `unit.battering_ram`, `unit.ballista`,
  `unit.scorpion`, `unit.bombard`, `unit.fire_thrower` (all 7 authored siege units).
- `can_embark_unit(definition)` — land (non-naval), non-siege, non-hero. Workers, infantry, ranged,
  cavalry and support (incl. priest/monk/healer/banner bearer) may board. Empty/unknown definitions
  return false. Heroes are additionally rejected by the world's existing `is_hero` meta flag; the
  rules also reject `hero` role/tag/`hero_id` defensively.
- `get_authored_capacity`, `get_base_capacity`, `get_capacity(base, bonus)`, `get_ship_capacity(def, bonus)`,
  `get_free_slots`, `can_board`.
- `capacity_bonus_from_technologies(tech_ids, definitions = {})` — sums
  `TechnologyDefinition.transport_capacity_bonus`, dedupes ids, ignores unknown/negative entries, caps
  at 20; resolves authored registry when `definitions` is omitted, or accepts an explicit map /
  direct `TechnologyDefinition` entries for deterministic pure tests.

## Definition schema additions

- `UnitDefinition.transport_capacity: int = 0` (`@export_range(0, 20, 1)`); validated within
  `[0, 20]` and must be 0 for non-naval units; helper `is_transport()`.
- `TechnologyDefinition.transport_capacity_bonus: int = 0` (`@export_range(0, 20, 1)`); validated
  within `[0, 20]`; intentionally separate from `stat_modifiers` so existing technology tree/effect
  aggregation keys stay unchanged. Tech descriptions also state the exact capacity change.

## Model, icon, gallery

- `NavalExpansionFactory._build_transport_ship()` in `scripts/presentation/content/naval_expansion_factory.gd`
  (dispatched from `character_model_factory.gd`): broad high-sided hull (beam ~1.5 m, length ~3.6 m,
  height ~2.8 m with keel below y=0), open plank `TroopDeck` with benches, `CargoBay` crates/barrel,
  folded `BoardingRamps`, rail `ShieldRow`, `HelmCabin`, `TransportBanner`, single mast with wide
  square sail carrying a team-blue/gold chevron emblem + pennant, sweep oars, crew figures. Primitive-only,
  cached palette, team-blue accents, fewer meshes and lower than the Flagship.
- `PlaceholderModelFactory`: `CHARACTER_KEYS` 72 → 73, `DISPLAY_NAMES` 125 → 126 ("Troop Transport"),
  total model keys 125 → 126 (4 heroes + 58 land + 11 ships + 40 buildings + 13 resources).
- `SkirmishHudIcons`: `unit.transport_ship` added to `KNOWN_KEYS` with a dedicated `_draw_naval_unit`
  glyph (wide hull, benches, sail with chevron).
- `ContentGallery`: `SHIP_ORDER` 11 keys; second ship row now 6 models (5 expansion ships + transport);
  subtitle updated to "126 project-owned primitive placeholder models".

## Tests

- New `tests/unit/test_transport_rules.gd` (5 tests): definition validation, capacity base/bonus/cap
  stacking (5 → 8 → 12, cap 20, legacy 4, deterministic bonus summing), embark eligibility over all
  69 authored units + duck-typed fixtures (all 7 siege ids, naval, hero rejected; land allowed),
  authored data/tech/Dock/Shipyard/age/model contract.
- Updated count/wiring tests for the new legitimate totals (69 units, 22 technologies, 126 models):
  `test_ship_expansion.gd` (Dock 10 / Shipyard 11 / 69 units / 11 ships), `test_naval.gd` (Dock trains),
  `test_skirmish_definitions.gd` (69), `test_roster_expansion.gd` (69; cumulative 9/12/5 → 27/22/13 →
  53/32/18 → 61/36/22), `test_ages.gd` (Feudal/Castle unlocks; 22 techs / 69 units / count tables),
  `test_skirmish_technology.gd` (22 techs), `test_technology_tree.gd` (22 techs + `TRANSPORT_TECHS`
  table), `test_technology_graph_v2.gd` (22), `test_progression_conditions.gd` (22 techs / 61 units),
  `test_content_models.gd` (126 keys, 73 characters, 11 ships, 6-row gallery, checked counts),
  `test_skirmish_hud_icons.gd` (NAVAL_KEYS + transport), `tests/integration/test_building_progression.gd`
  (22 techs; Dock hosts 2 transport techs).
- Validator `tools/run_content_validation.gd`: **PASS, 0 errors, 0 warnings** (200 resources,
  unit=69, technology=22).

### Verification snapshot (targeted, headless Godot 4.8)

- `test_transport_rules.gd`: **5/5 PASS**.
- `test_content_models.gd`: **20/20 PASS** (126 keys, ship bounds, distinct silhouettes, gallery fit).
- `test_ship_expansion.gd` changed methods (`test_registry_counts_trainers_and_age_matrix`,
  `test_models_and_gallery_include_five_new_ships`): **PASS**.
- `test_skirmish_definitions.gd::test_registry_loads_all_nineteen_units_with_contract_stats`: **PASS**.
- `test_roster_expansion.gd::test_registry_counts_age_coverage_and_unlocks`: **PASS**.
- `test_ages.gd::test_registry_age_order_coverage_and_helpers`: **PASS** (updated to actual current
  roster totals: 40 buildings, 69 units/8 unique, 22 techs, cumulative buildings 12/22/32/36).
- `test_skirmish_technology.gd::test_world_initial_technology_state_and_available_ids`: **PASS**.
- `test_technology_graph_v2.gd`: **5/5 PASS** (22 techs, validation clean, aggregate effects unchanged).
- `test_qa_content_integrity.gd` targeted (`test_real_data_scan_has_zero_errors`,
  `test_real_data_balance_simulation_is_sane`): **2/2 PASS**.
- `test_all_icon_thumbnails.gd::test_resolve_icon_spec_covers_every_tile_category`: **PASS**.
- `test_code_hygiene.gd` (run last): **4/4 PASS**.
- Observed unrelated/pre-existing failures in touched or adjacent suites (not caused by transport):
  - `test_skirmish_hud_icons.gd::test_registry_content_keys_are_known_and_have_distinct_dedicated_icons`
    fails for the 4 gate keys added by the concurrent wall-continuity work (transport ship key/glyph
    produces no error).
  - `test_naval.gd::test_dock_definition_requires_water_trains_ships_and_drops_food` fails on stale
    Dock stats/cost/time (520 HP/2.8×2.0/120w+30s/20s vs authored 480/3.3×2.2/100w/22s); its Dock
    `trains` assertion (updated for transport) passes.
  - `test_technology_tree.gd::test_authored_definitions_load_and_validate` fails on stale legacy
    tech cost/time tables (existing 20 techs); tree validation test passes.
  - `test_progression_conditions.gd::test_authored_age_and_technology_conditions_stay_compatible`
    fails on pre-existing age 4-key cost vs legacy 3-key expectation; updated unit/tech/building
    totals (61/22/36) pass.
  - `test_skirmish_drill.gd` has pre-existing drill-cost/duration mismatches unrelated to transport.

## Known limitations / follow-ups

- World currently still enforces concatenated old behavior (`SHIP_TRANSPORT_CAPACITY = 4`, no siege
  rejection) until the HERO-owned world patch is applied; data/definitions alone do not alter runtime
  embark yet. Transport ship can already be trained at Dock/Shipyard in Feudal, upgrades can be
  researched at Dock in Feudal/Castle, and it currently uses legacy 4 capacity until the world patch.
- No AI policy trains transport ships or researches the two upgrades yet (optional follow-up so
  existing AI balance/tests stay stable).
- Balance simulator/stat reports were not regenerated; the new unarmed ship is skipped from combat
  medians automatically (damage 0) and validates cleanly.
