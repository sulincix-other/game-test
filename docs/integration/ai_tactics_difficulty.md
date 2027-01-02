# AI tactics, profile/difficulty UX and island crossing

Status: implemented vertical slice for scorecard categories **#16 (AI tactics,
defense & difficulty UX)**, **#15 (AI economy & age progression profile
application)**, **#10 (stances, morale & auto-combat AI awareness)**, **#14
(naval transport/island crossing by AI)**, **#19 (map reachability evidence
for sea/island AI play)** and **#7 (counter-composition production)**.

All AI decisions remain **intent-only**: the controller issues the same public
`SkirmishWorld.request_*` intents as a human player (build, train, move,
attack, embark, ship landing, repair, cancel, advance/research). No resources,
health, positions or outcomes are written directly.

## 1. AI profile catalog & setup UX

| Piece | API / behavior |
|---|---|
| `scripts/ai/ai_profile_catalog.gd` (`AiProfileCatalog`) | Cached, ordered view over the five authored `data/ai_profiles/*.tres`: `get_profiles()`, `get_ids()` (aggressive, turtle, economic, naval, magic), `is_valid_profile_id()`, `normalize()` (empty/unknown -> `ai_profile.aggressive_rusher`), `get_profile()`, `get_label()`, `get_description()`, `get_tags()`, `get_summary_line()`, `reset_cache()`. |
| `scripts/infrastructure/match_setup_state.gd` | `ai_profile_id` static state (default `ai_profile.aggressive_rusher`), `get_ai_profile_id()`, `set_ai_profile_id(id) -> bool` (invalid rejected, keeps selection), `sanitize_ai_profile(value)` (String/StringName trimmed; empty/unknown/non-string -> default). `configure(...)` gained optional trailing `p_ai_profile` (explicit value overrides; empty keeps/sanitizes stored selection). `resolve_and_store()` and `consume()` include `"ai_profile_id"`; `consume()` keeps it readable on restart; `reset()` restores default. |
| `scripts/presentation/menus/game_setup.gd` + `scenes/menus/game_setup.tscn` | New **AI OPPONENT PROFILE** card in the right column: five toggle chips (`AiProfile_<short>` names), selected chip shows the profile's authored description + tags, tooltip has label/description/tags. Public API: `get_ai_profile_button(id)`, `get_ai_profile_buttons()`, `get_ai_profile_ids()`, `get_ai_profile_id()`, `press_ai_profile(id) -> bool`, `get_ai_profile_description_text()`. Selection persists in `MatchSetupState`, emits `option_changed(&"ai_profile_id", id)`, refreshes description and summary (third line `AI Profile: <label>`). Invalid ids return false and emit nothing. |
| `scripts/presentation/menus/match_setup_bar.gd` | Nation select header summary appends `AI: <label>` (compact to keep 1280x720 layout clipping-free); refreshes on demand via existing `refresh_setup_summary()`. |
| `scripts/application/services/skirmish_world.gd` | `configure(..., ai_profile_id: StringName = &"")`: explicit id, else `MatchSetupState.get_ai_profile_id()`. `get_ai_profile_id()`, `set_ai_profile_id(id) -> bool` (rebuilds controllers on change). `_rebuild_ai_controllers()` passes the profile id to `SkirmishAiController.configure(world, player_id, profile_id)`. |

`SkirmishAiController.configure(world, player_id = 2, profile_id = &"")`
resolves an empty profile from `world.get_ai_profile_id()` (or default),
creates `StrategicPlanner` seeded deterministically (`player_id * 7919 +
StrategicPlanner.DEFAULT_SEED`), publishes `EventBus ai_profile_selected`, and
exposes `get_profile()`, `get_profile_id()`, `get_planner()`,
`get_last_plan()`, `get_planned_stance()`, `get_assessed_threat_level()`.

## 2. Tactical brain (StrategicPlanner + ThreatAssessor + CounterProduction)

- **State snapshot** (`_build_planner_state`): own army entries include
  profile-agnostic `ThreatAssessor.estimate_unit_value` value, health ratio and
  live morale/state from `SkirmishCombatResolver` only when
  `world.is_combat_morale_enabled()` (legacy worlds report 100 morale and
  `routed_count = 0`). Enemy units/buildings are restricted to observed
  entities (fog-aware via `world.is_entity_visible_to` when fog is on); the
  observed enemy list feeds `CounterProduction` and the planner.
- **Threat**: shared `ThreatAssessor` evaluates the world each decision
  (`_evaluate_home_threat`); hotspots near the Town Center / own buildings
  drive home defense.
- **Attack waves**: new wave commitment is gated by the planner's
  `attack` decision (profile `attack_timings`, `attack_advantage_threshold`,
  `aggression`, `defense`, home-threat hold and opportunistic rush).
  Ongoing assaults (`_assault_engaged`) keep streaming reinforcements and the
  endgame fallback (no Town Center / no workers / defenseless) bypasses the
  gate. Legacy 5-fighter minimum and TC assault gates are unchanged.
- **Retreat / regroup**: planner `evaluate_retreat` (profile `retreat_loss_ratio`,
  `retreat_health_ratio`, `retreat_morale_threshold`, overwhelmed check) plus
  `AiTacticsRules.should_morale_retreat` (average morale / >=50% routed when
  morale is enabled). Retreat latches `_retreating`, resets the peak-army loss
  baseline, clears `_assault_engaged`, orders fighters (and a committed hero)
  back to the retreat point and pauses site contest. `RETREAT_REGROUP_SECONDS`
  is tracked before the next state is evaluated.
- **Defend home**: planner `defend` stance or assessed threat at/above the
  profile `defend_threat_threshold` pulls fighters to the near-home hotspot
  (`AiTacticsRules.pick_defend_point`, 24 m leash) and issues public
  `request_attack` on the nearest visible intruder inside the home perimeter,
  else moves/regroups at the defend point.
- **Counter-production**: when hostile military is observed,
  `CounterProduction.rank_counters(observed, building_candidates, profile,
  {"has_water": ...})` reorders the trainable pool ahead of the default
  rotation. Existing affordability, core-economy wood hold, age-saving and
  reserve gates still filter every candidate; rotation remains the fallback
  when nothing is observed (legacy opening unchanged).
- **Capture-site contest**: after Feudal (`SITE_CONTEST_MIN_AGE_ORDER = 2`),
  when not retreating and home threat is below profile threshold * 0.9,
  `AiTacticsRules.select_contest_site` picks the highest-priority neutral /
  hostile-owned / enemy-contested site and a nearest-first squad (max 3
  fighters) receives `request_move` to the site. Attack waves take priority
  (contest runs only when no attack was issued this step); paused while
  crossing before friendly troops land on the enemy island.
- **Repair**: `_try_repair_damaged_building` runs on a short retry timer while
  home is quiet (threat < profile defend threshold * 0.75) and no repair crew
  is active. Candidate snapshots (`get_repair_info`, health ratio, cost) are
  triaged by `AiTacticsRules.pick_repair_target` (Town Center 100, key military
  / economy structures 60, others 20; lower health ratio then lower entity id
  tie-break), affordability checked against current resources, and a spare
  Worker (prefers wood gatherer, then Builder, never building/repairing) is
  assigned via `world.request_repair`.
- **Cancel unsafe assets**: visible hostile military within 6.5 m of an
  unfinished non-Town-Center site with health ratio <= 0.75 triggers
  `request_cancel_construction` (full refund); constructed production buildings
  at <= 35% health with hostile military nearby cancel the last queued entry
  via `request_cancel_production(-1)` (refund preserved before loss).
  Pure predicates: `AiTacticsRules.should_cancel_construction` /
  `should_cancel_production`.
- **Combat stances**: `AiTacticsRules.resolve_combat_stance` maps planner
  stances (+ home threat override) to `CombatStance.AGGRESSIVE/DEFEND`.
  Controller calls `_request_combat_stance` which invokes
  `world.request_set_stance(player_id, unit_ids, stance)` only when the world
  exposes it; legacy worlds without the stance API silently no-op.

## 3. Shared pure helpers — `scripts/ai/ai_tactics_rules.gd` (`AiTacticsRules`)

`summarize_army(entries, morale_enabled)`, `should_morale_retreat(profile,
summary, morale_enabled)`, `resolve_combat_stance(planner_stance,
under_home_threat)`, `island_index_at(map_definition, position)`,
`requires_naval_crossing(map_definition, own_position, target_position)`,
`site_contest_priority(site, own_team)`, `select_contest_site(...)`,
`pick_repair_target(candidates, resources, safe)`,
`should_cancel_construction(...)`, `should_cancel_production(...)`,
`pick_defend_point(home, hotspot, max_leash)`, `site_squad_size(count,
max_size)`, `can_afford(cost, resources)`. Deterministic, no scene tree/UI
dependencies.

## 4. Naval / island crossing

- **Detection**: `_requires_naval_crossing()` uses the map's ocean land discs
  (`MapDefinition.has_ocean`) and `AiTacticsRules.requires_naval_crossing`:
  true only when own Town Center and enemy HQ (TC first, else building/unit)
  sit on different islands. Mainland, ponds, lakes and shared-main-island maps
  are never marked, so legacy behavior is untouched.
- **Dock priority**: on crossing maps `_try_start_dock_if_feudal` applies an
  explicit crossing policy: after Feudal unlock the Dock chain (resolving its
  Resource Camp prerequisite) jumps ahead of age-saving and age-required
  structures and holds optional spending until the Dock site exists.
- **Transport override**: `_ensure_crossing_transport` queues one
  `unit.transport_ship` at the constructed Dock even when the profile has
  `max_ships = 0` (explicit crossing override), holding optional spending while
  it is unaffordable. `_try_train_ships` also prioritizes the transport before
  fishing boats/warships; fleet cap uses profile `max_ships` (crossing maps
  keep at least one ship slot) instead of the legacy fixed 4.
- **Crossing state machine** (`_run_naval_crossing_step`, once per decision):
  - `load`: sails the transport to the shore water anchor near the Dock
    (`world.resolve_reachable_destination` land/naval), finds a valid landing
    point (`get_ship_landing_target`/`validate_ship_landing`), moves eligible
    non-worker/non-hero/non-siege land fighters (`TransportRules.can_embark_unit`)
    to it, and calls `request_embark_unit` within the dock interaction radius;
    sails once capacity is full, all eligible fighters boarded, or after the
    load wait timer has at least one passenger.
  - `sail`: orders the ship with `request_move` to a deterministic navigable
    water point next to an enemy-island shore candidate
    (`_build_crossing_candidates`: coast ring facing home, validated land and
    adjacent naval points reachable via `can_naval_reach`). Progress tracking
    re-issues the move when the ship stalls for 7 s and cycles to the next
    landing candidate after 18 s stuck, so a ship cannot remain stuck.
  - `unload`: calls `request_ship_landing` for each passenger at a validated
    landing point; after unloading returns for more home fighters if any
    remain, otherwise `done` until new fighters exist.
- While crossing is required and no friendly land fighter stands on the enemy
  island, `_run_attack_step` skips land attack orders/site contest (ships other
  than transports still fight) so fighters are not sent into an unreachable
  ocean route. Once landed, normal target selection/attack waves resume.
- `_handle_attack_ships` keeps transport ships out of warship attack orders on
  crossing maps. Pure helpers (`requires_naval_crossing`, `island_index_at`)
  are unit-tested; land maps skip all crossing code paths.
- **NAVAL-WAVE fix:** ship attack chase in `_ensure_attack_route` now routes on
  the naval domain for naval units (previously it resolved the target to the
  nearest land point and stranded ships away from enemy ships). Counter duels
  (ram > war galley, turtle > ram, flagship > ram) are covered in
  `tests/integration/test_naval_playability_archetypes.gd`.

## 5. Tests

| Suite | Coverage |
|---|---|
| `tests/unit/test_ai_setup_and_tactics.gd` (6) | Catalog order/labels/descriptions/tags/normalize; morale summary + profile thresholds + morale-disabled legacy; stance mapping; sea vs shared-island vs mainland crossing detection; site contest priority/selection/gating/squad size; repair/cancel triage; defend point; affordability. |
| `tests/unit/test_match_setup_state.gd` (+1 method, 16 total) | AI profile default, setter validation/reject keeps selection, `configure` preserve/explicit sanitize, resolve/consume carry, restart readability, reset, non-string/whitespace/unknown sanitization. |
| `tests/integration/test_ai_setup_ui.gd` (3) | Game Setup 5-chip selector, default, labels/tooltips/description/tags, persistence across reopen, invalid rejection/no emit, summary + nation select mirror, Start carry/consume/restart; 1600x900/1280x720 layout fit; world profile plumbing (MatchSetupState -> controller/planner, explicit world override rebuild, default fallback, aggressive attacks at 60 s vs turtle holding until 420 s, deterministic plan packet). |
| `tests/integration/test_ai_tactics_world.gd` (7) | Counter-production ranking integrated in Barracks training against observed cavalry; capture-site contest after Feudal + progress/owner; morale retreat profile/option aware (turtle 30 vs aggressive 18, legacy morale off = 100) + retreat orders; repair damaged TC via request_repair + heal; unsafe construction cancel signal/refund once; defend-home stance + attack orders vs incursion; deterministic 12 s tactical snapshot equality. |
| `tests/integration/test_ai_island_crossing.gd` (1) | Compact `sea` duel map (`MapGenerator.generate_for_match(317, &"duel", 2, null, &"sea")`): Dock built, transport trained despite `max_ships=0`, fighters embark, ship stays on navigable water, land on enemy island, resume normal attacks (defender damaged or attack order). |
| `tests/integration/test_ai_naval_flow.gd` (2) | Sea crossing on `four`/seed 317 and `six`/seed 4 (same full Dock→transport→embark→land→attack assertions) plus non-ocean AI water flow on `ponds/duel/317` and `marshlands/four/4`: AI Dock, fishing boat, war galley and naval attack on a hostile ship. Fast headless map stub keeps it bounded (~32 s). See `docs/integration/naval_playability.md`. |
| Existing targeted | `test_game_setup_page` 8/8, `test_nation_select` updated summary expectations, `test_ai_profiles` 6/6, `test_ai_hero_behavior`, roster/wave2 AI methods, `test_skirmish_world` AI methods, `test_skirmish_naval` AI dock test. See final report for exact observed results. |

## 6. Runtime performance/difficulty config (`AiRuntimeConfig`)

`res://data/ai_runtime/default.tres` (`class_name AiRuntimeConfig`) is loaded by
`SkirmishWorld.get_ai_runtime_config()` and shared read-only by every
`SkirmishAiController` in the match. Open the `.tres` in the Inspector to tune
all exported fields; a per-world override can also be installed with
`SkirmishWorld.set_ai_runtime_config(config)`. Defaults preserve legacy
behavior except that live decision stages are now capped across multiple AIs
by the central `SkirmishAiManager` (`scripts/ai/ai_manager.gd`).

| Inspector property | Default | Effect |
|---|---:|---|
| `max_ai_stages_per_tick` | 3 | Maximum AI stage/action turns executed across ALL AI nations on one live 30 Hz tick (deterministic round-robin; all timers still advance). |
| `max_ai_stage_cost_per_tick` | 4 | Shared deterministic weighted stage-cost budget per live tick: heavy stages (`plan_state`/`workers`/`place`/`build`/`train`) cost 3, medium (`plan`/`research`/`attack`) cost 2, light (`threat`/`naval`/`upkeep`/`hero`) cost 1. At most one heavy stage can run per tick; a stage that does not fit waits for the next tick. |
| `max_ai_route_lanes` | 1 | How many AI controllers may plan a route on the same tick (independent of stage budget). 1 serializes route planning across rivals. |
| `route_budget_per_tick` | 1 | Route-planning unit orders one AI may issue per tick before queuing overflow. |
| `max_group_chunk` | 4 | Units per AI move chunk (group moves split into deterministic id-ordered chunks; same destination reuses one cached route). |
| `max_ai_units_per_frame` | 128 | Target unit slice size for the sliced threat scan (own and enemy slices); 100–150 keeps a 2,000-unit scan spread across ticks. |
| `decision_interval_seconds` | 1.0 | Seconds between full AI decisions (seeded jitter applied on top). |
| `attack_interval_seconds` | 4.0 | Seconds between attack/defense evaluations. |
| `attack_army_threshold` | 0 | Minimum fighters before a new attack wave commits. 0 = legacy profile/progression-scaled minimum; a positive value raises the floor (e.g. 25–30 for a late timing). |
| `target_workers` | 0 | Desired worker count override. 0 = selected AI profile's `target_workers`. |

`AiSpatialGrid` (`scripts/ai/ai_spatial_grid.gd`) is the reusable incremental
XZ spatial hash (12 m default cells, `upsert`/`erase`/`query_radius`/
`has_within` using squared planar distances) used for allocation-free nearby
queries (e.g. boar-danger checks in `AiEconomyPlanner`). Existing deterministic
routing (`RoutePlanner`/`AiOrderGate`), `ThreatAssessor` grids and
`SkirmishUnitSpacing` separation are preserved; `NavigationAgent3D/RVO` is not
used because the simulation is deterministic and headless/server driven.

Legacy unused helpers removed in Rev 107: `SpatialPartition`,
`PathfindingOptimizer`, `HierarchicalPathfinding`, and their dependent
`KinematicMovementSystem` / `PathfindingCollisionAvoidance` (no live callers).

## 7. Known limitations / next steps

- Stance requests (`request_set_stance`) are wired defensively but
  `SkirmishWorld` does not yet expose that intent; the controller no-ops on
  current worlds until the stance controller is hooked into the world command
  layer (owned by shared world/UI work).
- AI build-order priorities stay the legacy deterministic `BUILD_PLAN` core to
  keep economy/age progression tests stable; profile `build_priorities`
  ranking is computed in the planner packet but not used to reorder
  construction (profile effects currently: attack timings/thresholds,
  retreat/defend thresholds, morale, counter weights/preferences,
  `target_workers` floor and `max_ships`/transport policy).
- Full 654 s balance batch was not rerun (per task rule); targeted AI
  progression tests are the evidence here. Crossing/water-flow tests use
  deposited test resources and forced starting ages (Feudal / Imperial) to
  bound runtime, not a full natural sea-map economy run.
- Sea crossing is covered on `sea` duel/four/six sizes and multiple seeds;
  `island` shares one main island so no crossing is needed and neutral
  satellites are not AI-contested. Focused AI fishing/warship/combat flow is
  covered on `ponds`/`marshlands`; full AI-vs-AI balance across all water
  archetypes remains outside this slice (`docs/integration/naval_playability.md`).
