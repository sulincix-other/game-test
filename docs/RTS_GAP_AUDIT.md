# Wars of Zurna — RTS Completeness Audit (Gap Report)

> Phase 1 audit (read-only), written 2026-12-27 19:33 by the RTS completeness auditor.
> Scope: find every missing or unwired mechanic an RTS player expects from Wars of Zurna
> (hybrid Hero Action + RTS, forward-built settlements, 2–4 players, 8–15 min matches,
> server authority, data-driven low-poly medieval fantasy), referencing **Battle Realms**
> and **Age of Empires II / IV**. No project code was edited. Companion documents:
> `docs/RTS_GAP_CHECKLIST.md` (actionable P0/P1/P2 tasks) and
> `docs/integration/rts_gap_notes.md` (overlap/sequencing with in-flight agents).

## 1. Audit snapshot (what the repository actually contains at 19:32)

| Metric | Value |
|---|---|
| Scripts / scenes / data resources / test suites / docs | 182 `.gd`, 18 `.tscn`, 176 `.tres`, 141 `test_*.gd`, 75 `.md` |
| Content | 68 units (60 shared + 8 nation), 34 buildings, 20 technologies, 4 ages, 8 abilities, 8 relics, 7 worker specializations, 4 nations, 5 AI profiles, 9 weather + 5 map-event defs, 1 map (`map.test_valley`), 3 hero defs |
| Import check | `--headless --import` exit 0, no parse errors |
| Content validator | `tools/run_content_validation.gd` → **PASSED**, 0 errors, 7 warnings (uncovered folders: `data/abilities`, `ai_profiles`, `events`, `heroes`, `maps`, `relics`, `weather`), 176 `.tres` scanned |
| Full suite (`res://tests/run_tests.gd`) | **138 suites, 946 tests: 917 passed, 29 failed** (exit 1) — all 29 failures cluster in in-flight areas (HUD 3e / progression hosts / building roles + visuals); see §9 |

**Playable today (verified in code/tests):**
- **Skirmish vs AI** (`scenes/match/skirmish_match.tscn`): local 1v1 RTS vs scripted AI on a
  seeded procedural Test Valley — 4-resource economy (wood/stone/gold/food), 10+ gatherable
  node kinds (trees→logs, wood stacks, stone, gold, berries, sheep/deer/boar carcasses, fish),
  farms/fields, 7 worker specializations, Battle Realms-style worker→soldier drill, 34
  buildings with upgrades, 4 ages, 20 techs, 68 units, naval (dock/shipyard/10 ships), priest
  conversion, fog/vision/auto-attack modules built but **not wired**, AI economy/build/train/
  research/age/attack.
- **Dedicated headless server with 1v1 duel rooms** (lobby, ready, rematch, reconnect/AI
  takeover, chat, forfeit; `DedicatedServer`, `ServerBrowser`, `DedicatedDuelClient`). The
  earlier local **hero duel vs AI** (`prototype_match.tscn`) and **listen-server 1v1 hero
  duel** (`network_duel.tscn`) were removed on 2026-12-27; see
  `docs/integration/duel_removal.md`.
- **Menus**: Main Menu, Nation Select (4 nations + Random + 5 AI picks + 3 start-setting
  chips), Settings overlay (window/vsync/camera/HUD/3 match rules), Pause menu, Server Browser.
- **Data/tests-only modules (built, unit-tested, NOT wired into `skirmish_world.gd`)**:
  damage matrix + counters, siege/wall breach, amphibious rules, morale/rout, formations,
  abilities, hero RPG/relics/command aura, weather/seasons/map events/trade/diplomacy,
  threat assessor/counter production/strategic planner/AI profiles, stance controller/rally,
  fog grid/visibility service/auto-attack rules/fog presentation, building prerequisites
  (data landed, world enforcement pending).

> **Critical pattern:** `skirmish_world.gd` has **zero** references to `_tactics_service`,
> `_ability_service`, `_rpg_service`, `_world_sim`, `_visibility_service`, `request_set_stance`,
> `request_formation`, `rally_point`, `prerequisite_buildings`, `can_build_building`,
> `match_options`. Most "expansion" mechanics exist as well-tested islands; the main gap is
> **integration**, not invention.

## 2. Reference research summary (with sources)

### 2.1 Battle Realms (Liquid Entertainment, 2001; Zen Edition)
Sources: <https://en.wikipedia.org/wiki/Battle_Realms>,
official manual <https://cdn.steamstatic.com/steam/apps/1025600/manuals/Battle_Realms_-_Manual.pdf>,
"The Little Things" design article <https://store.steampowered.com/news/posts/?appids=1025600&enddate=1594152359&feed=steam_community_announcements>,
Zen Edition mini-guide <https://battlerealms.github.io/miniguide/>, Steam page <https://store.steampowered.com/app/1025600/Battle_Realms_Zen_Edition/>.

- **Peasants are the only unit produced outright**; they gather, construct, **repair**, put out
  fires and are **trained into soldiers** at military buildings (unit alchemy, multi-building
  paths, queued training). Peasant huts auto-spawn peasants at a rate inversely proportional
  to army size; peasants are the base of every warrior.
- **Living resources**: rice (grows with rain, can be watered), water (drink, rice, training,
  firefighting), horses (wild units captured/tamed; combat mount or pack horse).
- **Gather points / rally points** on every building (right-click ground or another building;
  rally onto a rice field makes new peasants auto-gather).
- **Shift-queued orders** (gather → drop → train in one queue); build ghost preview with
  banner/green-red validity; **right-click-and-hold rotates building facing**; multiple
  peasants speed construction.
- **Yin/Yang** combat-earned points spent on building **Techniques** or empowering **Zen
  Masters** (heroes): heroes (Zen Masters) have Battle Gear abilities, second abilities gated
  by stored Yin/Yang; base **Battle Gear** toggles per unit.
- **Building techniques**, unit upgrades, and siege/anti-building roles.

**Applies to Wars of Zurna:** worker drill and worker specializations (already implemented),
worker repair (missing), building rally points incl. rally-to-resource (missing), Shift-queue
orders (missing), rotated building facing preview (optional polish), combat-earned hero power
(hero XP / relics / abilities — modules exist, unwired), hero abilities/hero layer (missing in
skirmish), technique-style techs (implemented as 20 technologies).
**Out of scope for Wars of Zurna:** auto-spawning peasants (would replace the worker/population
loop), rice/water living-resource system, horses as tameable economy units, firefighting,
Yin/Yang as a second currency, Battle Gear toggles, 30-unit pop cap.

### 2.2 Age of Empires II (Ensemble Studios; DE) — the genre baseline
Sources: official learn-to-play pages
<https://www.ageofempires.com/learn-to-play/getting-started-aoe2/>,
<https://www.ageofempires.com/learn-to-play/military-and-economy-aoe2/>,
<https://www.ageofempires.com/learn-to-play/control-resources-aoe2/>,
<https://www.ageofempires.com/learn-to-play/match-goals-aoe2/>,
<https://www.ageofempires.com/learn-to-play/expanding-your-empire-aoe2/>,
manual PDF <https://ftp.ubi.com/emea/kol/manuals/UK/Age_Of_Empire_Collector/Age_Of_Empire2/Manual_AOE2%20.pdf>,
stance/formation community guide <https://steamcommunity.com/sharedfiles/filedetails/?id=2804870527>.

- **Villagers**: gather wood/food/gold/stone, **construct and repair buildings, ships, siege**,
  garrison in Town Centers/towers/castles; drop-off camps (Lumber Camp, Mining Camp, Mill,
  Town Center); farms after Mill; herdables, berries, hunt (boars fight back, deer flee),
  shore/deep fish, fishing ships.
- **Population** via houses/Town Centers/castles; 4 resources in every cost decision.
- **Four Ages** with tech-tree unlocks (buildings, units, technologies, unique bonuses).
- **Military**: Barracks (infantry), Archery Range (archers), Stable (cavalry), Siege
  Workshop; soft counters (archers vs infantry, spearmen vs cavalry, cavalry vs archers,
  militia vs non-gold units); **minimum range** and auto-backing for some ranged/siege units.
- **Fog of war**: black unexplored terrain; explored terrain dims to a semi-transparent
  "remembered" state that hides enemy units; line-of-sight exploration; scout cavalry and
  **auto-scout**.
- **Unit commands**: stances **Aggressive / Defensive / Stand Ground / No Attack**, formations
  **Line / Box / Staggered / Flank**, **Patrol**, **Attack Move**, **Formations**, garrison.
- **Controls/UX**: grid hotkeys (Q/W/E/A/S/D rows), `.` cycles idle villagers, `H` selects
  Town Center, control groups, reassignable hotkeys, minimap.
- **Techs** at economy buildings (Lumber Camp, Mill, Mining Camp, Town Center) upgrade
  gathering speed/health.

**Applies to Wars of Zurna:** everything in the 4-resource worker loop, ages/techs, drops,
counters, fog of war, stances/formations, attack-move/patrol, control groups, hotkeys, idle
worker finder, repair, counter hints, minimap. **Out of scope:** 200-pop house spam (Wars of Zurna
uses compact population bonuses, target 2–4 players / short matches), civ-specific bonuses
(replaced by 4 fictional nations already implemented), herdable garrison/capture micro,
full hotkey rebinding grid is polish (P2).

### 2.3 Age of Empires IV (Relic; 2021)
Sources: quickstart <https://www.ageofempires.com/news/quickstart-guide-age-of-empires-iv/>,
Sacred Site wiki <https://ageofempires.fandom.com/wiki/Sacred_Site>,
Influence wiki <https://ageofempires.fandom.com/wiki/Influence_(Age_of_Empires_IV)>,
Landmark wiki <https://ageofempires.fandom.com/wiki/Landmark>,
Stealth Forests <https://www.gameskinny.com/tips/age-of-empires-4-stealth-forests-explained/>.

- **Three victory paths**: Landmark Victory (destroy all enemy landmarks/Town Center),
  **Sacred Victory** (capture and hold all Sacred Sites through a countdown; each held site
  gives a gold trickle, capture takes 30 s, contested by any enemy unit, decap to break),
  Wonder Victory (build and defend for a timer).
- **Landmarks** as age-up buildings and win conditions; destroying a landmark under
  construction interrupts the age-up.
- **Influence** areas (buildings buff nearby buildings/farms), **Stealth Forests** (ambush
  cover, only scouts see inside).

**Applies to Wars of Zurna:** **territory control via capturable strategic sites** (score +
income, contest rules, ownership changes) and **timer/score victory** — directly matches
Wars of Zurna's declared pillar "territory control: strategic sites generate score and/or
economic advantages" and the AGENTS §11 victory baseline (conquest score at target or highest
score at time expiry). "Landmark" maps naturally onto Wars of Zurna's settlement heart
(Campfire); destroying it already ends the match. **Out of scope:** Wonder victory,
influence-area bonuses, stealth forests, landmark-choice age-ups (Wars of Zurna uses a single
Campfire host per age).

### 2.4 General RTS design checklists
Sources: <https://gamedesignskills.com/game-design/real-time-strategy/>,
<https://huanmoovo.github.io/ludo-atlas/en/docs/genres/rts/>,
Chalmers thesis on RTS design <https://odr.chalmers.se/server/api/core/bitstreams/55942cd7-3775-4f93-b6e9-d39724cf980f/content>.

- RTS HUD includes minimap, resources, command list, upgrade menu, unit status, **idle-worker
  notifications**, hotkeys; control groups (Ctrl+1..n) are standard.
- Execution layer: box select with double-click type select, control groups, group movement
  with formation slots/facing, **command queue visible and cancellable**, **attack-move**,
  stances/hold formation, pathfinding without deadlocks.
- Information layer: fog of war (unexplored/explored/visible), scouting tools, counter-scouting.
- Automation/QoL: rally points, auto-cast/auto-acquire, idle-worker finder, notifications for
  attacks/idle workers.
- Settings: hotkey customization, camera speed, look/menu customization, game speed.

**Applies to Wars of Zurna:** idle-worker finder, rally points, Shift queue, attack-move,
control groups, stance/formation UI, attack alerts, counter tooltips. **Out of scope:**
flow-field pathfinding rewrite, 100+ unit formation solver, complete hotkey rebinding UI
(P2), game-speed slider (P2).

## 3. Evidence-based coverage matrix

Status legend: **Done** = wired into playable skirmish + tested; **Partial** = significant
behavior present with gaps; **Unwired** = implemented and unit-tested but no call path from
`skirmish_world.gd` / `skirmish_match.gd` / `skirmish_ai_controller.gd` / HUD;
**Missing** = no implementation; **Broken** = present but currently failing; **Deferred** = deliberately out of scope.
Evidence = files/symbols checked during the audit (not documentation claims).

| # | Area / capability | Status | Evidence | Gap / risk |
|---|---|---|---|---|
| 3.1 | Economy: 4 resources, 10+ node kinds, finite/special nodes, farms/fields, trade income, 7 worker specs | **Done / Partial** | `skirmish_world.gd` (`request_train`, `_tick_income`, income accumulators), `skirmish_worker_service.gd` (harvest pre-stages), `map_generator.gd` (berry/sheep/deer/boar/fish), tests `test_food_resource`, `test_field_state` | Field edges: validation tests failing transiently (`test_field_validation_...`); worker idles after field depletion; no auto-reassign on node depletion |
| 3.2 | Worker repair and construction cancel/refund | **Missing** | grep `repair` → 0 hits in skirmish world/worker/AI; no `cancel_construction`/`cancel_train`/`cancel_production` API (only `BuildingEntity.cancel_upgrade`, build-placer ghost cancel) | Damaged buildings cannot be repaired; misclicked placement/production cannot be cancelled; escrowed resources locked until completion |
| 3.3 | Building placement validation + build limits + worker assignment | **Done** | `skirmish_world.gd` placement validators, `skirmish_build_placer.gd`, build-bar tests | Prerequisite enforcement absent (3.4); SFX/ghost validity good |
| 3.4 | Building roles & prerequisites enforcement | **Broken/Unwired (in-flight)** | Data + `BuildingDefinition` fields landed (34 `.tres`, `test_building_prerequisites.gd` exists); `skirmish_world.gd` has no `can_build_building`/`get_missing_prerequisites`; AI has no prerequisite gating; `test_ai_reaches_feudal_deterministically_and_keeps_playing` failing | Players/AI can build anything affordable; contract phase 2 pending; tests `test_wave2_building_definitions_match_contract`, `test_building_definition_field_manifest`, HUD tests red during hand-off |
| 3.5 | Ages, technologies, upgrades, unit unlocks, population | **Done** | `skirmish_world.gd` age/research/upgrade paths, `data/ages/*.tres` (Campfire host), 20 techs remapped per `progression_hosts.md`, `test_skirmish_ages`, `test_skirmish_technology` | AI age/research test failing (same in-flight host mapping); host pause gates added |
| 3.6 | Training, worker drill, nation locks, naval, priest conversion | **Done** | `request_train`, `request_drill`, nation lock reasons, dock/shipyard + 10 ships, `conversion_service.gd` | No production queue cancel; no visible multi-item queue management |
| 3.7 | RTS selection/orders (click, box, shift-add, right-click move/attack, stop, focus) | **Done / Partial** | `skirmish_input_controller.gd`, `skirmish_selection.gd`, actions `select`, `command`, `add_to_selection`, `stop`, `focus_selection` | No attack-move (`attack_move` mapped, unused), no `queue_order` (Shift waypoints), no control groups (`group_1..5` mapped, unused), no idle-worker cycle, no stance/patrol/rally |
| 3.8 | Formations & group movement | **Unwired** | `domain/combat/formation_rules.gd` + tests; `_formation_offsets` only spawn placement; no formation ids in world/input/HUD | Armies clump on move; formations listed in design baseline |
| 3.9 | Stance / rally / patrol | **Missing** | `docs/STANCE_AND_RALLY_CONTRACT.md`; `stance_controller.gd`, `auto_attack_rules.gd` unwired; `cycle_stance` action unused; zero `rally` in world/HUD/input | Cannot set building rally points (incl. rally-to-resource); no defensive/stand-ground/hold behavior |
| 3.10 | Vision / fog of war / auto-attack | **Unwired** | Phase 1 landed: `FogGrid`, `VisibilityService`, `FogOfWarController`, `AutoAttackRules`, `GameSettings.get_match_options()`, minimap fog cache + culling filter API; zero references in world/match/AI; `skirmish_match.gd` only calls `world.configure(_map, nations)`; hidden-target rejection absent | Match silently plays with full visibility and passive units despite "Fog of War"/"Auto-attack" toggles; contract phase 2 pending |
| 3.11 | Combat damage pipeline, counters, armor/damage types | **Unwired / Partial** | `damage_matrix.gd`, `counter_rules.gd`, `combat_tactics.md` hook snippets; `skirmish_world.gd` still resolves legacy flat damage | Declared "counter-based combat" pillar not felt; unit `damage_type`/armor data largely unused in skirmish combat |
| 3.12 | Morale/rout, siege & wall breach, amphibious/ford landing | **Unwired** | `morale_rules.gd`, `siege_rules.gd`, `amphibious_rules.gd` + passing unit tests (`test_wall_*`, `test_ford_*`); no calls from world | Siege units/walls/fortifications behave as generic combat; no breach/landing mechanics |
| 3.13 | Hero layer in skirmish (hero unit, abilities, RPG, relics, command aura) | **Missing / Unwired** | No `HeroEntity`/`hero_entity`/`hero.knight` in skirmish world/match/AI; `ability_service.gd`, `hero_rpg_service.gd`, `hero_ability_tree.gd`, 8 abilities + 3 heroes + 8 relics exist and are tested; RPG wired only in duel `prototype_match.gd`; no cast API/UI | Skirmish lacks the "Hero Action" half of the hybrid pillar; abilities have no player entry point |
| 3.14 | World simulation: weather/seasons, map events, trade network, diplomacy, terrain effects | **Unwired** | `world_sim_service.gd`, `weather_cycle.gd`, `map_event_scheduler.gd`, `trade_network.gd`, `diplomacy_state.gd` + tests; zero wiring in skirmish; `data/weather` (9), `data/events` (5), 1 map def unused beyond Test Valley files | No dynamic world, trade routes/diplomacy unusable in play; content validator doesn't validate those folders |
| 3.15 | AI opponent (economy, build, train, research, age, attack, navy, field, priest) | **Partial** | `skirmish_ai_controller.gd` (legacy deterministic plan); field path present but probe indicated AI rarely/never builds field; `ai_profiles` (5), `strategic_planner.gd`, `threat_assessor.gd`, `counter_production.gd` unwired; no difficulty setting (`difficulty` grep 0 in scripts) | Predictable single-behavior opponent; no counter-composition, threat response, retreat/defend, or difficulty choice; prerequisite gating pending |
| 3.16 | Territory control, capture objectives, score, timer, alternate victory | **Missing** | No territory/capture/score/timer code in skirmish; only win = enemy Campfire destruction in `_on_building_died` → `_end_match`; `timer` hits are unrelated cooldowns | Declared "territory control" pillar absent; AGENTS §11.3 score/time victory baseline missing; matches can stall without timer |
| 3.17 | Match flow: lobby/countdown/pause/result/rematch/resign/restart | **Partial** | Skirmish starts immediately; pause menu + result overlay exist; restart reloads scene; no resign/surrender, countdown, rematch state | Cannot concede; no pre-match countdown; result flow reloads whole scene |
| 3.18 | Multiplayer RTS (authoritative command protocol, rooms, teams) | **Missing / Partial** | Dedicated server implements **1v1 hero duels only** (`DuelRoomSimulation`, `DedicatedServerBridge`, client endpoint; the former listen-server duel was removed 2026-12-27); no skirmish/RTS network protocol, no 2v2/FFA/4-player, no command request IDs/idempotency in skirmish, no rate limits for skirmish, no interest management, no server export preset (`server/export_presets` absent) | Core promise "competitive multiplayer Hybrid RTS" unplayable; `docs/NETWORKING.md` describes duel/RPC scaffolding, not RTS sync. **Largest gap** |
| 3.19 | HUD / command menu / minimap / feedback | **Done / Partial (in-flight)** | Pass 3e paged `SkirmishCommandMenu`, contextual panels, 23 SFX topics, damage/feedback overlays, minimap (fog-ready); `HUD.md`; tests for HUD passes (`test_skirmish_hud*`) | Several HUD tests red during 3e/progression hand-off; no idle-worker button, stance/formation/attack-move buttons, queue display/cancel, build cancel, multi-item production queue, capture/score panel, attack alert ping; `skirmish_command_menu.gd` 972 L near 1000 L limit |
| 3.20 | Menus / settings / onboarding | **Partial** | Main Menu (skirmish, Online Rooms dedicated server browser, settings, quit; local/LAN duel entries removed 2026-12-27), Nation Select (4 nations, 5 AI picks, 3 match-rule chips), Settings overlay (window/vsync/camera/HUD + 3 match rules), Pause menu; controls card + pause controls tab list 25 actions read-only | No audio volume/music/SFX settings, no key rebinding UI (only `rebind` string in `game_settings.gd`), no AI difficulty, no map/seed selection, no tutorial/help beyond control list, no hotkey grid |
| 3.21 | Save/load, replay, spectating | **Missing** | No save/load or replay code; dedicated server spectator/reconnect absent | Acceptable for short competitive matches (save/load **Deferred**); replays/spectators P2 |
| 3.22 | Content pipeline & validation | **Partial** | Validator PASS 0 errors, 176 `.tres`; only 7 folder types get basic/coverage checks and warn: abilities(8), ai_profiles(5), events(5), heroes(3), maps(1), relics(8), weather(9); 1 authored map (`test_valley`) | Invalid ability/relic/weather/event/hero/map data can pass CI; thin map variety |
| 3.23 | Docs, tests, performance evidence | **Partial** | 141 test files, 126+ suites in full run; unwired modules richly unit-tested; `README`, `GAME_DESIGN`, `TECHNICAL_DESIGN`, `TESTING`, `CODEBASE_MAP` still describe the earlier 24-model duel slice; no perf/load/packet-loss/latency benchmarks; no visual/audio regression tests | New contributors/agents get wrong picture from core docs; no measurement that perf targets are met |
| 3.24 | Accessibility / polish | **Missing / Deferred** | No text size/UI scale, colorblind or shape-coding options, subtitles, remappable keys | P2; shape+color already used in some team cues per design |

## 4. The five structural findings

1. **Integration debt dominates.** Eleven systems are built + unit-tested but unreachable in
   play (3.7–3.15). The fastest completeness gain is wiring contracts that already exist
   (`VISION_FOG_AUTO_ATTACK_CONTRACT`, `STANCE_AND_RALLY_CONTRACT`,
   `BUILDING_ROLES_AND_PREREQUISITES_CONTRACT`, integration notes in
   `docs/integration/{combat_tactics,hero_rpg,world_sim,ai_strategy}.md`).
2. **The RTS player has fewer commands than the genre baseline.** Missing attack-move,
   Shift-queued orders, control groups, rally points, stances, patrol, idle-worker cycle,
   repair, cancel/refund. Box-select/right-click/stop exist; that is the minimum, not the
   AoE/BR baseline.
3. **No RTS multiplayer.** Everything playable is local vs AI. The dedicated server solves
   only 1v1 hero duels. Server-authoritative RTS commands, team modes, reconnect and
   interest management remain to be built/validated.
4. **Win condition is a single kill switch.** No territory sites, score, match timer,
   sudden death, or resign; the "territory control" pillar and AGENTS §11.3 are unmet, and
   matches have no time bound.
5. **Data/validator/docs drift.** Wave-2/ages/ship/nation/building-role data landed faster
   than validator coverage and core docs; 5 of the 7 warnings are core gameplay data
   unvalidated. `skirmish_command_menu.gd` is at 972/1000 lines and HUD tests are red now.

## 5. Priority summary (details + acceptance criteria in `docs/RTS_GAP_CHECKLIST.md`)

| Priority | Meaning | Count | Headline items |
|---|---|---|---|
| **P0** | Breaks the promised core loop / authority / data integrity; do before feature polish | **7** | Prereq enforcement; fog/vision/auto-attack wiring; command layer (attack-move, queue, rally); territory/timer/score victory; authoritative RTS multiplayer vertical slice; red/in-flight hand-off stabilization + validator coverage; stale core docs |
| **P1** | Core RTS/Battle Realms gameplay depth expected in the vertical slice | **12** | Combat tactics/counters/siege/amphibious; stance/patrol/formations; hero-in-skirmish + abilities; world sim (weather/events/trade/diplomacy); AI difficulty/planner/threat/counter; worker repair + cancel/refund; idle-worker/attack alerts; match flow (resign/rematch/countdown); multiplayer hardening (reconnect/teams/interest/export); HUD command surfaces; content depth; docs/testing sync |
| **P2** | Polish, options, tooling and nice-to-haves | **9** | Audio options; key rebinding UI + hotkey grid/game speed; onboarding/tutorial; save/load; replay/spectator; map/seed selection + more maps; perf/latency/packet-loss benchmarks; visual/audio regression tests; accessibility + command-menu size control |

## 6. Top gaps (ranked)

1. **RTS multiplayer does not exist** (3.18) — competitive hybrid RTS is the project definition.
2. **Territory/score/timer victory absent** (3.16) — second design pillar + match end rules.
3. **Hero layer missing from skirmish** (3.13) — first design pillar only exists in the duel slice.
4. **Combat tactics/counters unwired** (3.10–3.12) — counter-based combat pillar not felt.
5. **Command-layer basics missing** (3.7–3.9) — attack-move, queued orders, control groups, rally, stance.
6. **Fog/vision/auto-attack and prerequisites exist but are not enforced** (3.4, 3.10) — toggles/contracts lie about live behavior.
7. **AI is one predictable script** (3.15) — no difficulty, counters, threat response, field economy.

## 7. Recommended first three implementation slices (ordered, smallest safe)

1. **Finish the in-flight hand-off** (P0-06, P0-01, P0-02): let building-role/progression/HUD
   3e agents land; re-run full suite; then wire `can_build_building`/prerequisite feedback
   in world, AI, HUD if still open; wire `get_match_options()` → world options, visibility
   tick, hidden-target rejection, fog on culling/minimap, auto-attack acquisition in
   `skirmish_world`/`skirmish_match`; add integration tests.
2. **Command-layer vertical slice** (P0-03, P1-02): world APIs for rally points (incl.
   rally-to-resource), Shift order queue, attack-move, stance set + formation id; input/HUD
   bindings and tests; reuse `stance_controller.gd`, `formation_rules.gd`,
   `auto_attack_rules.gd`, `STANCE_AND_RALLY_CONTRACT.md`.
3. **Combat + victory vertical slice** (P1-01, P0-04): route skirmish damage through
   `damage_matrix`/`counter_rules`, add wall/siege/amphibious hooks from `combat_tactics.md`,
   capture sites with contest/score/time-limit victory + HUD, then connect AI age/prereq and
   later the authoritative RTS command endpoint + 2-player dedicated room (P0-05).

## 8. Risks and assumptions

- **Concurrent edits:** snapshot taken 19:31–19:33 while agents were still writing
  `skirmish_hud.gd`, `skirmish_command_menu.gd`, `skirmish_match.gd`, `building_definition.gd`,
  `data/buildings/*.tres`, `skirmish_content_registry.gd` and building model factories. Red
  tests in those areas are expected to change; re-run before implementing on those files.
- **Not invented:** every Missing item above was confirmed by grep/read of the actual
  scripts; every Unwired item has a module file + tests but no call site in world/match/AI.
- Net new mechanics recommended here stay inside the AGENTS.md pillars and baseline (2–4
  players, one map for the vertical slice, short matches, no campaign, no 1000×1000 world,
  no 12+ players). Items rejected as out-of-scope are listed in `RTS_GAP_CHECKLIST.md`.

## 9. Validation logs collected during this read-only audit

All commands run headless against `/home/a/test/game`; logs are outside the repo in
`/tmp/opencode/` (`audit_import.log`, `audit_validator.log`, `audit_full_suite.log`).

| Check | Command | Result |
|---|---|---|
| Project import/parse | `Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import` | **exit 0**, no parse errors |
| Content validation | `... --headless --path /home/a/test/game --script res://tools/run_content_validation.gd` | **PASS**, 0 errors, 7 coverage warnings (`data/{abilities,ai_profiles,events,heroes,maps,relics,weather}`), 176 `.tres` scanned |
| Full automated suite | `... --headless --path /home/a/test/game --script res://tests/run_tests.gd` | **FAILED**: 138 suites, 946 tests, 917 passed, **29 failed**, 403381 assertions, exit 1, 8 ObjectDB leaks at exit |

### 9.1 The 29 failing tests (transient / in-flight at snapshot time)

They fall into four clusters, all touching files being edited between 19:28–19:31 by other
agents. Treat as evidence for **P0-06** (stabilize hand-off), not as independent proof that
the feature is permanently broken; re-run after agents land.

- **Runtime error shared by 17 tests** (`tests/integration/test_skirmish_match.gd`, all failures;
  plus `test_skirmish_hud_pass3b` integration 3, `test_skirmish_hud_pass3b` unit 1,
  `test_skirmish_hud_roster` 2, `test_skirmish_hud_visibility` 1,
  `test_skirmish_ages` `test_ai_reaches_feudal_deterministically_and_keeps_playing`):
  `SCRIPT ERROR: Invalid call to function 'get' in base 'Resource (AgeDefinition)'. Expected 1 argument(s)`
  at `SkirmishMatch._sync_progression` (`skirmish_match.gd:1110`), plus
  `Node not found: "%SelectionChips"` in `skirmish_hud.tscn` (3e scene changed node) and
  resulting null/array access failures. This single progression-host/HUD-3e mismatch
  cascades into HUD layout, click, selection and build/train integration failures.
- **Building role/visuals wave (6 tests):** `test_building_definition_field_manifest`
  (`test_base_resource_hierarchy`), `test_all_119_keys_build_valid_primitive_only_models`,
  `test_building_models_fit_design_footprints`, `test_gallery_scene_instantiates_with_all_sections_and_models`
  (`test_content_models`), `test_wave2_building_definitions_match_contract` (`test_roster_wave2`),
  `test_resource_node_kinds_display_model_keys_and_radii` (`test_food_resource`).
- **Field validation (1 test):** `test_field_validation_rejects_negative_and_inconsistent_renewal`
  (`test_field_state`).
- **AI feudal progression (counted above):** AI never completed research/Feudal under the new
  building-host mapping (`test_skirmish_ages`).

No test in the unwired-module suites (damage/siege/amphibious/hero RPG/world sim/AI strategy/
visibility/auto-attack/dedicated server) failed, confirming those modules are healthy islands.

### 9.2 What was not run in phase 1

- No two-client/ENet runtime: the multiplayer shell runners
  (`tests/multiplayer/run_duel_network_test.sh` — since deleted 2026-12-27 with the LAN
  duel mode — and `run_dedicated_server_test.sh`) were not executed during this read-only
  audit window; their unit/integration suites passed in the full run. No RTS skirmish
  network test exists to run (P0-05).
- No manual/editor visual session, audio listening or performance profiling (P2-06/P2-07).
- No changes were made to scripts/scenes/data/tests; only the three new docs in this phase.

