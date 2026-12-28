# Troop Transport Ship — Implementation

User request (verbatim): "asker taşıma gemisi olsun. kuşatma silahı hariç birim taşısın. kapasitesi 5 ile başlasın yükseltilebilir olsun."
= Add a troop transport ship; carries units except siege weapons; capacity starts at 5 and is upgradeable.

## Status

- **Applied (data/rules/model):** definitions/rules (`TransportRules`), unit + technology data,
  registry, age unlocks, Dock/Shipyard train lists, low-poly transport ship model, HUD glyph, content
  gallery exhibit, pure/contract tests, validator.
- **Applied (world + local UI, follow-up):** `skirmish_world.gd` dynamic per-ship capacity
  (`get_transport_capacity_bonus`, `get_ship_transport_capacity`, `get_ship_max_capacity`,
  `get_ship_free_transport_slots`, `can_embark_unit_on_ship`), siege rejection in
  `request_embark_unit`, owner-scoped researched bonuses applied immediately to existing ships,
  configure/new-match reset; `skirmish_input_controller.gd` + `skirmish_transport_input.gd` local
  right-click boarding/landing; `skirmish_match.gd` + `skirmish_hud_format.gd` selection status
  `Cargo X / Y` (and `Troop transport · Cargo 3 / 8` after upgrades); new integration tests
  `test_transport_ship_world.gd` and `test_transport_ship_ui.gd`.
- **Applied (inspect overlay):** `InspectTransportInfo` + `InspectCharacterGuide` now show the
  unarmed/non-siege transport rows, `Cargo & embark` progression `5 → 8 → 12` and upgrade techs,
  and the `Landing` row; NAVAL-WAVE corrected the empty-transport wording to state that an empty
  transport stays afloat and cannot unload (it does not "land itself").
- **Applied (NAVAL-WAVE UX polish):** mixed ship+land selection can right-click the selected own
  ship to board; blocked dry landings show `No land spot — right-click shore, own Dock or ford
  within 2.6 m` and a specific rejection toast instead of falling through to a land move;
  multi-selection cards show a visible cargo/embark/land status line, and multi-ship landing hover
  validates any loaded selected ship. See `docs/integration/naval_playability.md`.
- Network command schema already has `embark`/`land` (`SkirmishCommandCodec`, executor, room client);
  no wire change is needed for capacity or siege rejection (server validates both). Single-ship
  network HUD cargo/instruction parity is wired (`docs/integration/network_parity.md`); the local
  multi-selection transport status line and blocked-landing hint are not mirrored by the network
  presenter.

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
- Follow-up world/UI tests:
  - `tests/integration/test_transport_ship_world.gd`: **6/6 PASS** (base 5 / legacy 4 + public
    getters; all 7 authored siege weapons + role/tag synthetic rejection with feedback; five
    non-siege land units board to 5 then 6th rejected "full (5 / 5)"; upgrades 5→8→12 immediate on
    existing ship, owner-scoped enemy capacity stays 5, prerequisite + age gating enforced;
    landing preserves damaged health, frees slots, invalid landings/ownership rejected;
    wrong owner / hero meta / naval cargo / non-ship / invalid ids / too-far rejected;
    `configure()` resets cargo + researched bonus back to base 5).
  - `tests/integration/test_transport_ship_ui.gd`: **1/1 PASS** (real `SkirmishMatch` scene:
    `Cargo 0 / 5` status + "Troop transport"; right-click 3 selected land units onto own ship;
    `Cargo 3 / 5`; siege right-click shows `"Siege weapons cannot board transports."`; research
    Reinforced Transports shows `Cargo 3 / 8` immediately; selected ship right-click valid shore
    lands one passenger and status shows `Cargo 2 / 8`).
  - `tests/integration/test_skirmish_combat_tactics.gd::test_amphibious_landing_valid_shore_ford_and_invalid_targets`:
    **PASS** (legacy war_galley capacity 4 / landing signals unchanged).
  - `tests/integration/test_hero_rpg_world.gd::test_initial_progression_pickups_and_legacy_world`:
    **PASS** (configure/world integration unaffected).
  - `tools/run_content_validation.gd`: **PASS — 0 errors, 0 warnings** (16 info).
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

## World patch applied (follow-up)

- `scripts/application/services/skirmish_world.gd`:
  - `SHIP_TRANSPORT_CAPACITY` kept as legacy alias = `TransportRules.LEGACY_SHIP_TRANSPORT_CAPACITY` (4).
  - `get_transport_capacity_bonus(player_id)` sums researched `TechnologyDefinition.transport_capacity_bonus`
    (owner-scoped, hard cap 20).
  - `get_ship_transport_capacity(ship_entity_id)` = authored base (Troop Transport 5, legacy ships 4)
    + owner's researched bonus, clamped to 20; applies immediately to existing ships. Aliases:
    `get_ship_max_capacity`, `get_ship_free_transport_slots`. Invalid/non-ship ids return 0.
  - `can_embark_unit_on_ship(player_id, ship_entity_id, unit_entity_id)` side-effect-free gate for
    own ship, own living non-hero land unit, non-siege, free slot.
  - `request_embark_unit`: rejects heroes and naval cargo with explicit feedback, rejects siege
    weapons with `"Siege weapons cannot board transports."` (role/tags/explicit list via
    `TransportRules.is_siege_weapon`), allows workers/infantry/ranged/cavalry/support, checks dynamic
    capacity (`"That ship is already full (X / Y)."`) and emits `"<ship> embarked (X / Y)."`.
  - `request_ship_landing` semantics unchanged (next passenger, saved health preserved, slot freed).
  - `configure()` clears `_ship_passengers` and resets the technology service tree/player research
    for a fresh match; `start_match()` also clears cargo. Reconfiguring resets capacity bonuses to 0.
- Local UI:
  - `SkirmishInputController.handle_command` delegates transport clicks to
    `SkirmishTransportInput.try_command` (`scripts/presentation/skirmish/skirmish_transport_input.gd`):
    selected own land units + right-click own ship boards eligible units in selection order up to
    free slots; first rejection (siege/full/too far) is reported by authoritative world feedback;
    only own ship(s) selected + right-click valid shore/dock/ford/ground calls
    `validate_ship_landing` then `request_ship_landing` for each selected ship with cargo (one
    passenger per ship per click); invalid/unoccupied clicks fall through to normal movement.
  - `SkirmishMatch._unit_status_text` appends `Cargo X / Y` for any ship with capacity > 0 and
    prefixes `Troop transport · ` when `definition.transport_capacity > 0`; helper
    `SkirmishHudFormat.format_ship_cargo_line(passengers, capacity)`.

## Known limitations / follow-ups

- Inspect overlay is applied (see above); legacy snippets in `transport_ship_world_patch.md` §4 are
  historical and no longer pending.
- Network HUD single-ship cargo/instruction parity is wired (`docs/integration/network_parity.md`);
  the new local multi-selection transport line and blocked-landing hint are not mirrored in the
  network presenter (owned by concurrent NET scope). Server-authoritative embark/land commands use
  the existing codec/executor.
- Local right-click unloads one passenger per selected ship per click (matches existing
  `request_ship_landing` next-passenger semantics); multi-ship selections land only from ships in
  range.
- AI crossing maps train and use the transport (`test_ai_island_crossing.gd`,
  `test_ai_naval_flow.gd`); non-ocean AI maps do not need/use transports. The two transport
  capacity upgrades are still not researched by the deterministic AI policy.
- Balance simulator/stat reports were not regenerated in this pass; focused naval balance evidence
  (BalanceSimulator band + counter formulas/duels) is in `docs/integration/naval_playability.md` and
  `tests/unit/test_naval_balance.gd`; no full water-map AI-vs-AI balance batch was run.
