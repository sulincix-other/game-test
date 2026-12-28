# Wars of Zurna — RTS Completeness Checklist (P0 / P1 / P2)

> Companion to `docs/RTS_GAP_AUDIT.md`. Written 2026-12-27 phase 1 (read-only audit).
> Sequencing/overlap with in-flight agents: `docs/integration/rts_gap_notes.md`.
> Status is `[ ]` for every item at audit time. When implementing, check an item only
> after its acceptance criteria and required tests pass (AGENTS.md "no fake completion").
> Keep every change server-authoritative, typed, data-driven, small and documented;
> new scripts ≤ 1000 lines, no `print(`/TODO/FIXME/HACK under `res://scripts|tests`,
> write/edit chunks < 6k chars, hygiene suite last.

## P0 — Core loop, authority and trust baseline (7 items)

- [ ] **P0-01 — Enforce building roles and prerequisites (world + AI + HUD)**
  - **Task:** Finish contract phase 2 (`docs/BUILDING_ROLES_AND_PREREQUISITES_CONTRACT.md`,
    `docs/integration/progression_hosts.md`): add `can_build_building(player_id, building_id)`
    and `get_missing_prerequisites(player_id, building_id)` on `SkirmishWorld`; reject
    `request_place_building` with specific reason before spending; gate AI build plan on
    prerequisites; surface missing-building reasons in HUD command menu tooltips/disabled tiles.
  - **Acceptance criteria:** Affordable but unqualified build request returns
    `{ok:false, reason:&"missing_prerequisite"}` (or contract reason) and spends nothing;
    building with met prerequisites succeeds; HUD shows which building is missing; AI never
    attempts a locked building; no legacy role regressions for all 34 `.tres`.
  - **Required tests:** `tests/unit/test_building_prerequisites.gd` extended with world reject/
    accept; `tests/unit/test_skirmish_world.gd` placement matrix; AI build-order test
    (e.g. `test_ai_reaches_feudal_deterministically_and_keeps_playing`); HUD tile-state test;
    content validator clean.
  - **Files/area:** `scripts/application/services/skirmish_world.gd` (facade; consider
    `skirmish_build_service`/validator helper), `skirmish_content_registry.gd`,
    `scripts/ai/skirmish_ai_controller.gd`, `skirmish_command_menu.gd`, `skirmish_hud.gd`.
  - **Deps/risks:** In-flight agent owns building roles/validator (see notes). Shared-file
    coordination required; do not duplicate prerequisite logic in HUD/AI — call world API.
  - **Status 2026-12-27 19:40 snapshot (open):** data/validator/AI-query path present; at
    snapshot `skirmish_world.gd` still had no `can_build_building`/`get_missing_prerequisites`
    and no `request_place_building` prerequisite rejection (only research-side
    `missing_prerequisite`), so phase 2 is still landing. Re-check world/AI/HUD before ticking.

- [ ] **P0-02 — Wire vision/fog of war and auto-attack (contract phase 2)**
  - **Task:** Pass `GameSettings.get_match_options()` from `skirmish_match.gd` into
    `SkirmishWorld.configure(...)`; store options (legacy-off defaults when absent); tick
    `VisibilityService`/team vision; reject hidden-enemy targets/orders and hidden gathers;
    expose per-team fog grid to `FogOfWarController`, `VisibilityCullingController` filters
    and `SkirmishMinimap` fog texture; run `AutoAttackRules` acquisition for idle soldiers
    when enabled, honoring stances/vision; persist nothing mid-match (options read at start).
  - **Acceptance criteria:** With fog on, unexplored/explored enemy entities are hidden from
    view/minimap and cannot be attacked by direct order; with auto-attack on, an idle
    soldier acquires a visible enemy in vision; both toggles off reproduces current behavior;
    selected enemy under fog cannot leak position; tests deterministic.
  - **Required tests:** `test_visibility_service`, `test_fog_grid`, `test_auto_attack_rules`,
    `test_fog_of_war_presentation` + new integration `test_skirmish_fog_auto_attack.gd`
    (world + match options + hidden-target rejection + auto-acquire); `test_game_settings`.
  - **Files/area:** `skirmish_world.gd`, `skirmish_match.gd`, `visibility_service.gd`,
    `auto_attack_rules.gd`, `scripts/presentation/fog/*`, `skirmish_minimap.gd`,
    `visibility_culling_controller.gd`, `skirmish_input_controller.gd`.
  - **Deps/risks:** Vision/Fog/Auto-attack agent owns phase 1; coordinate world hookup.
    `skirmish_world.gd` > 3500 lines — prefer a small dedicated visibility adapter/service.
  - **Status 2026-12-27 19:40 snapshot (open):** world landed `_visibility_service`,
    `_match_options`/`configure(..., match_options)`, visibility getters and `_tick_auto_attack`;
    at snapshot `skirmish_match.gd` still did not call `GameSettings.get_match_options()` /
    pass options into `SkirmishWorld.configure` (grep 0), and fog/auto-attack hidden-target
    end-to-end integration tests (`test_skirmish_fog_auto_attack.gd`) were not yet present.
    Agent V phase 2 home stretch / Agent B coordination still required.

- [ ] **P0-03 — Core RTS command layer: attack-move, Shift-queued orders, rally points**
  - **Status 2026-12-27 (Batch 1, partial prep only):** pure domain modules landed —
    `scripts/domain/commands/order_queue.gd` (`OrderQueue`) and `order_rules.gd` (`OrderRules`:
    attack-move acquire/leash/resume/arrive, rally position/slots via `FormationRules`,
    arrival) with `tests/unit/test_order_queue.gd` + `test_order_rules.gd` (14 tests passing)
    and wiring sketch `docs/integration/rts_command_layer.md`. **Not done:** world APIs/tick,
    input mapping (`attack_move`/`queue_order`), HUD queue strip/cancel, rally spawn behavior,
    `test_skirmish_command_queue.gd`/`test_skirmish_rally.gd`; item stays open until wired.
  - **Task:** Add world-authoritative APIs + input/HUD wiring for: attack-move (`R` action
    `attack_move`, engage enemies en route to destination), Shift order queue
    (`queue_order`/Shift; per-unit command queue with visible/cancellable entries), and
    building rally points (`set_rally_point`, right-click ground/resource; new units spawn
    and auto-move/auto-gather; rally marker). Support move/attack/attack-move/stop/queue
    commands for groups, with server-side validation and rate limits.
  - **Acceptance criteria:** Attack-move unit engages first valid enemy in aggro radius then
    resumes to destination; Shift-queued move→attack→move executes in order; rally-to-ground
    sends new units to point, rally-to-resource sends new workers to gather; stop clears the
    queue; invalid targets/positions rejected without state change; HUD shows queue and
    allows cancel.
  - **Required tests:** New `test_skirmish_command_queue.gd` + `test_skirmish_rally.gd`;
    input-controller mapping test; existing selection/order suites stay green.
  - **Files/area:** `skirmish_world.gd` (prefer `scripts/application/services/skirmish_order_*.gd`),
    `skirmish_unit_entity.gd`, `skirmish_input_controller.gd`, `skirmish_hud.gd`,
    `skirmish_command_menu.gd`, `data/` only if new animation ids needed.
  - **Deps/risks:** Overlaps `STANCE_AND_RALLY_CONTRACT.md` (P1-02) and Vision auto-attack
    (P0-02); stage contract so queue/rally semantics are shared. No new input action needed
    except verifying mappings (`attack_move`, `queue_order` exist in `project.godot`).

- [ ] **P0-04 — Territory capture, score and timer victory**
  - **Task:** Add data-driven strategic sites (e.g. `CaptureSiteDefinition` + map placement),
    server capture logic (radius, rate, contested reset/hold, owner, income/score), match
    clock and score target/time-limit/sudden-death per AGENTS §11, replicated/read-only HUD
    panel (site ownership, capture progress, timer, score) and result reasons; keep Campfire
    destruction as conquest alternative. Add a minimal territory preset to Test Valley.
  - **Acceptance criteria:** Units inside a neutral site capture it over configured seconds;
    opposing teams contest (no progress or per contract); owned site accrues score/income;
    match ends at score target, at time expiry by higher score, or by Campfire destruction,
    with agreed result/reason; HUD reflects site state and timer; all rules server-side.
  - **Required tests:** New `test_territory_service.gd` (pure rules) + integration
    `test_skirmish_victory.gd` (capture, contest, score win, timeout win, destruction win,
    no double-end); HUD provider test.
  - **Files/area:** new `scripts/domain/territory/*`, `scripts/application/services/territory_service.gd`
    wired into `skirmish_world.gd`, map layout sites (`map_generator.gd`/test_valley),
    result overlay/HUD provider, docs `GAME_DESIGN.md`/`NETWORKING.md`.
  - **Deps/risks:** Needs careful save-free deterministic tick; interacts with P0-05
    replication. Keep site count small; no Influence/stealth/Wonder (not doing).

- [ ] **P0-05 — Authoritative RTS multiplayer vertical slice (2 clients, 1 server)**
  - **Coordination note (19:52):** Delivered via the new map-sizes/players/teams contract
    `docs/MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md` §6 (**Agent N** dedicated
    skirmish rooms; `SkirmishRoomSimulation` + lobby AI/team/map-size/seed + network client
    mirror, sequenced after Agent M phase 1 → Agent W phase 2 → Agent U phase 3). **Do not
    duplicate** in separate `scripts/networking/skirmish/*` files; keep this item open and
    map the acceptance/tests below onto contract §6 output when Agent N lands. Existing
    legacy 1v1 duel rooms must stay on `DuelRoomSimulation`.
  - **Task:** Define and implement a server-authoritative RTS command/event protocol for
    skirmish: client intents (move, attack, attack-move, stop, queue, rally, build, train,
    research, age, upgrade, gather, stance) with monotonically increasing request IDs and
    per-peer rate limits; server validates ownership/phase/range/cost/prereqs and dedupes
    request IDs; reliable events for discrete outcomes + compact snapshots for entities/
    resources/construction/territory; room/session setup for 2 players, snapshot join, leave
    policy, result broadcast. Reuse `DedicatedServerBridge` patterns; add dedicated skirmish
    game mode/room simulation beside duel rooms.
  - **Acceptance criteria:** Two headless/ENet clients join one server and complete a short
    skirmish: each only controls own units; duplicate build/train with same request ID spends
    once; forged owner/resource/outcome payloads rejected; both clients converge on
    resources, entity ownership, health, construction, territory, timer and final result;
    disconnect follows documented policy without crash.
  - **Required tests:** Unit tests for command validator + request dedupe/rate limit; headless
    two-client integration (`tests/multiplayer/` + shell runner) asserting convergence and
    rejection matrix; existing duel networking suites unchanged and green.
  - **Files/area:** new `scripts/networking/skirmish/*` (command DTOs, endpoint, snapshot
    codec, room simulation), `dedicated_server_bridge.gd`, `dedicated_room_client.gd` or
    sibling skirmish client, server main-menu path, `docs/NETWORKING.md` + ADR.
  - **Deps/risks:** Largest item; depends on P0-01/02/03/04 APIs being stable and
    deterministic. Build after those; do not retrofit RPCs on arbitrary nodes. Simplest
    viable: authoritative snapshots + command intents (not lockstep).

- [ ] **P0-06 — Stabilize the in-flight hand-off (green suite, HUD 3e + roles/progression)**
  - **Task:** After in-flight agents finish, re-run import + validator + full suite; resolve
    or hand back the currently red suites (building field manifest, content models/footprints/
    gallery, wave2 contract, field renewal validation, resource node kinds, HUD pass 3b/roster/
    visibility real-click, AI feudal research, progression host paths). Ensure
    `skirmish_command_menu.gd` stays under the 1000-line cap or enters a documented split.
  - **Acceptance criteria:** `--headless --import` exit 0; content validator 0 errors;
    full suite 0 FAIL; hygiene suite green; HUD real-click build/train path passes; AI reaches
    Feudal and keeps playing in test.
  - **Required tests:** Full `res://tests/run_tests.gd`, `tools/run_content_validation.gd`,
    `--headless --import`; targeted re-runs of every previously red suite.
  - **Files/area:** in-flight-owned `skirmish_hud.gd`, `skirmish_command_menu.gd`,
    `skirmish_match.gd`, `skirmish_content_registry.gd`, `building_definition.gd`,
    `data/buildings/*.tres`, building model factories, `skirmish_ai_controller.gd`, tests.
  - **Deps/risks:** Do not edit while agents are active; wait for lead go-ahead / stale mtimes
    per `rts_gap_notes.md`. P0-01/02 wait on this to avoid conflicts.

- [x] **P0-07 — Core documentation truth reset**
  - **Status 2026-12-27 (Batch 1, done):** rewrote `README.md`, `docs/GAME_DESIGN.md`
    (Agent B's building-roles section preserved untouched), `docs/TECHNICAL_DESIGN.md`,
    `docs/TESTING.md`, `docs/ASSET_CREDITS.md`; added in-progress notes to `docs/NETWORKING.md`;
    regenerated `docs/CODEBASE_MAP.md` (snapshot then: 188 scripts / 18 scenes / 176 `.tres`;
    after the later 2026-12-27 duel removal the tree is 212 scripts / 18 scenes / 180 `.tres`),
    header notes structural-only; added ADRs 0003–0006 (0006 = RTS network model, Proposed/in progress);
    checked in `tests/run_suites.gd` (`SUITES=` targeted runner) referenced by TESTING.md.
    `AGENTS.md` unchanged. **Re-sync after in-flight agents land:** flip ADR 0006 to Accepted
    + update NETWORKING/TESTING/CODEBASE_MAP/counts when P0-05 phases land. Latest full run
    (Batch 1, 19:48): 150 suites / 1020 tests / 994 passed / 26 failed — all 26 in in-flight
    agent areas (age/prereq world rejections, HUD/skirmish_match) plus a test-isolation leak
    from `test_integrated_command_menu` into `test_nation_select` (documented in TESTING.md);
    Batch 1 targeted suites 43/43, menu subset 28/28, hygiene 4/4, validator 0 errors.
  - **Task:** Update `README.md`, `docs/GAME_DESIGN.md`, `docs/TECHNICAL_DESIGN.md`,
    `docs/TESTING.md`, `docs/CODEBASE_MAP.md` (currently describe only the earlier 24-model
    duel slice) to match the actual 182-script/176-resource repo: skirmish loop, 68 units,
    34 buildings, 4 ages, 20 techs, navies, nations, dedicated duel server, test counts and
    command runner (`SUITES=` helper), unwired modules marked honestly, plus ADR for the RTS
    network model from P0-05.
  - **Acceptance criteria:** No core doc claims missing features exist or omits major
    implemented systems; codebase map regenerated or rewritten with accurate counts/paths;
    testing doc lists actual full/targeted/validator commands and current suite totals;
    `AGENTS.md` unchanged (project rules).
  - **Required tests:** Docs-only review against tree (`find` counts, script paths); validator
    / suite commands quoted actually work.
  - **Files/area:** `README.md`, `docs/GAME_DESIGN.md`, `docs/TECHNICAL_DESIGN.md`,
    `docs/TESTING.md`, `docs/CODEBASE_MAP.md`, `docs/adr/`.
  - **Deps/risks:** Write near the end of P0 so counts/status are final; coordinate with lead
    so other agents don't overwrite the same docs. Low technical risk.

## P1 — Core RTS / Battle Realms gameplay depth (12 items)

- [ ] **P1-01 — Wire combat tactics: damage matrix, counters, morale, siege/wall breach, amphibious**
  - **Task:** Route skirmish combat damage through `damage_matrix.gd` + `counter_rules.gd`
    (damage types, armor classes, counter multipliers); hook `morale_rules.gd` (rout/recover
    thresholds), `siege_rules.gd` (wall/fortification damage, breach state/path blocking),
    `amphibious_rules.gd` (ford crossings, ship landing target/lanes) using the snippets in
    `docs/integration/combat_tactics.md`. Keep legacy path as data-configured baseline only if
    values match; no duplicated balance constants.
  - **Acceptance criteria:** Spearman vs cavalry, archer vs light infantry, crossbow vs armor,
    siege vs buildings/walls show data-driven multipliers; walls can be attacked/breached and
    stop blocking at breach threshold; amphibious units can land at valid fords; morale rout
    only when rules enable and recovers; 68 unit stats unchanged unless deliberately migrated.
  - **Required tests:** Existing `test_damage_matrix`, `test_counter_rules`, `test_morale_rules`,
    `test_wall_*`, `test_ford_*`, `test_amphibious_rules` + new world integration
    `test_skirmish_combat_tactics.gd` (counter damage, rout, wall breach, landing); regression
    on `test_skirmish_world` combat timing.
  - **Files/area:** `skirmish_world.gd` combat resolution (consider extracting
    `skirmish_combat_resolver.gd`), `combat_service.gd` if shared, unit/building entities,
    `skirmish_ai_controller.gd` counter awareness (P1-05).
  - **Deps/risks:** P0-02 (hidden targets) and P0-03 (attack-move) ideally precede; large data
    migration risk for existing tests expecting legacy damage — compare existing unit stats
    and multipliers, grandfather with data-driven defaults.

- [ ] **P1-02 — Stance, patrol, hold/defend, and formations**
  - **Task:** Implement `docs/STANCE_AND_RALLY_CONTRACT.md`: stances (Aggressive, Defensive,
    Stand Ground, Hold/No Attack) on `Skill`/units via `stance_controller.gd`;
    `cycle_stance` input; patrol command (two-point loop, returns fire); formation ids
    (line, column, wedge, loose spread) assigned to group orders using `formation_rules.gd`
    slots + facing; formation/stance HUD controls and state readout.
  - **Acceptance criteria:** Changing stance changes acquisition/leash/return behavior per
    contract; stand-ground units never chase; patrol loops and engages visible enemies;
    group move spreads units into distinct non-overlapping slots and keeps formation without
    per-frame reshuffle; state survives save-free deterministic tests and is replicated by
    P0-05 protocol design.
  - **Required tests:** `test_stance_controller`, `test_formation_rules`, new
    `test_skirmish_stance_patrol.gd` and `test_skirmish_formations.gd`; input mapping test for
    `cycle_stance`; HUD provider test.
  - **Files/area:** `skirmish_world.gd` + small order/stance service, `skirmish_unit_entity.gd`,
    `skirmish_input_controller.gd`, `skirmish_hud.gd`, `data/` formation/balance config.
  - **Deps/risks:** Shares command queue/rally plumbing with P0-03; `cycle_stance` action exists
    but must be verified in `project.godot` + settings controls list. Avoid coupling HUD
    callbacks to domain rules.

- [ ] **P1-03 — Bring the hero layer into skirmish (hero, abilities, RPG, relics)**
  - **Task:** Spawn one hero per player per `docs/integration/hero_rpg.md` and `AGENTS.md` §1
    (class from nation/hero choice; 3 hero defs exist); attach `HeroRpgService` + abilities
    via `ability_service.gd` (8 ability defs) with server-validated targeting/cooldowns/cost;
    relics effect wiring; hero death/respawn rules; HUD hero panel (portrait, health, XP/level,
    ability buttons, cooldowns); AI hero usage minimal (follows army, casts safely).
  - **Acceptance criteria:** Each player controls one hero in a skirmish; hero can move/attack
    like a unit and cast unlocked abilities via HUD/hotkey with range/cooldown validation;
    invalid/stale cast requests rejected without spending; XP/levels/relic effects apply per
    `hero_rpg_service`; hero death/respawn follows documented policy; duel slice unaffected.
  - **Required tests:** Existing `test_hero_rpg_*`, `test_ability_service`; new
    `test_skirmish_hero.gd` (spawn, cast accept/reject, cooldown, respawn, HUD action);
    AI hero smoke test.
  - **Files/area:** `skirmish_world.gd` (core hero spawn/service hookup), `hero_entity.gd` +
    `hero_rpg_service.gd`/`ability_service.gd` adapters, `skirmish_hud.gd`/new hero panel,
    `data/heroes/*.tres`, `data/abilities/*.tres`, `skirmish_ai_controller.gd`.
  - **Deps/risks:** Needs P0-05 protocol fields reserved for hero commands and P1-01 damage
    pipeline; `data/abilities`/`data/heroes` currently unvalidated (P1-11). Scope to one hero
    + 2–3 abilities in first slice to stay reviewable.

- [ ] **P1-04 — Wire world simulation: weather/seasons, map events, trade and diplomacy**
  - **Task:** Wire `world_sim_service.gd` into skirmish tick per `docs/integration/world_sim.md`:
    season/weather cycles affecting defined modifiers, map event scheduler using `data/events`
    defs, terrain effects; expose trade route / market mechanics from `trade_network.gd` and
    diplomacy state where applicable (2-team/FFA readiness); HUD environment indicator.
  - **Acceptance criteria:** Deterministic seeded run yields same weather/event sequence;
    active weather/season/event modifiers visibly change configured gameplay values; events
    have start/end and feedback; trade/diplomacy rules are either usable via clear world API
    or explicitly disabled behind options; no legacy behavior regression when sim disabled.
  - **Required tests:** Existing `test_world_sim*`, `test_weather_cycle`, `test_map_event_scheduler`,
    `test_trade_network`, `test_diplomacy_state`; new `test_skirmish_world_sim.gd` integration;
    determinism test with fixed seed.
  - **Files/area:** `world_sim_service.gd` + `scripts/domain/world/*`, `skirmish_world.gd`
    tick/effect queries, `data/weather/*.tres`, `data/events/*.tres`, HUD env strip.
  - **Deps/risks:** Keep effects data-driven and light; do not introduce living-resource
    rice/water/horses (Not doing). Validator coverage needed for weather/events (P1-11).

- [ ] **P1-05 — Upgrade AI: difficulty, profiles, threat/counter planning, field economy**
  - **Task:** Introduce AI difficulty selection (Easy/Normal/Hard or profile choice) in
    Nation Select / match start persisted to `MatchSetupState`; wire `AiProfileDefinition`
    (5 exist), `strategic_planner.gd`, `threat_assessor.gd`, `counter_production.gd` into
    `skirmish_ai_controller.gd` per `docs/integration/ai_strategy.md`; respect building
    prerequisites (P0-01), vision/fog if enabled (fair play or documented), field/farm usage
    (fix probe finding that AI never builds Field), defense/retreat reaction, age-up/research.
  - **Acceptance criteria:** Difficulty choice changes documented parameters (not cheats
    unless labeled); AI builds prerequisite chains legally and reaches Feudal+ reliably;
    AI trains counter units based on observed enemy composition; AI fields some workers/troops
    in reaction to nearby threats; AI builds and tends a Field when food economy warrants;
    deterministic under fixed seed; no invalid command spam.
  - **Required tests:** Existing AI strategy unit suites (`test_strategic_planner`,
    `test_threat_assessor`, `test_counter_production`, profile defs); new/extended
    `test_skirmish_ai_*.gd` for difficulty matrix, legal build order, field usage, defense
    reaction; long-run headless determinism test.
  - **Files/area:** `scripts/ai/skirmish_ai_controller.gd` (consider splitting planner bridge
    helper under 1000 L), `scripts/ai/{strategic_planner,threat_assessor,counter_production}.gd`,
    `data/ai_profiles/*.tres`, `match_setup_state.gd`, Nation Select/settings UI.
  - **Deps/risks:** `skirmish_ai_controller.gd` is legacy-large (grandfathered); prefer new
    helper scripts + thin calls. Depends on P0-01 and ideally P1-01 counter data.

- [ ] **P1-06 — Worker repair, construction/production cancel + refund, depletion recovery**
  - **Task:** Add server APIs `request_repair(worker_id, building_id)`, `request_cancel_construction`
    (before completion, refund per policy), `request_cancel_train` (remove last/selected queue
    item, refund per policy) with atomic transactions; worker repair task (resource cost or
    time policy data-driven) and HUD/input hooks; auto-retarget/reassign workers on node
    depletion or destroyed drop-off with clear feedback; document policies in
    `docs/GAME_DESIGN.md` (avoid double refund via request IDs/state flags).
  - **Acceptance criteria:** Damaged own building can be repaired by own worker, deducting
    configured cost once and stopping at full HP; cancelling construction/training refunds
    exactly once and removes entity/queue item; enemy/under-construction/already-full targets
    rejected; depleted node redirects worker to nearest same-kind node or emits idle feedback
    (deterministic); AI can use repair/cancel sensibly.
  - **Required tests:** New `test_skirmish_worker_tasks.gd` (repair, cancel, refund-once,
    rejection matrix) + depletion/retarget test; update `test_skirmish_world` economy
    regressions; HUD tile test.
  - **Files/area:** `skirmish_worker_service.gd`, `skirmish_world.gd` economy/build/train
    transaction methods (small helpers welcome), `skirmish_unit_entity.gd`,
    `building_entity.gd`, `skirmish_input_controller.gd`, `skirmish_hud.gd`.
  - **Deps/risks:** Refund policy must be consistent with P0-05 server request IDs; Battle
    Realms peasant repair reference. Do not allow refund after building took damage unless
    policy says so; keep atomic.

- [ ] **P1-07 — Selection and alerts QoL: control groups, idle-worker cycle, under-attack alerts**
  - **Status 2026-12-27 (Batch 1, optional prep only):** pure helper
    `scripts/domain/commands/control_groups.gd` (`ControlGroups`: assign/add/remove/recall,
    dead-unit prune, double-tap window, JSON-safe encode/decode) + `tests/unit/test_control_groups.gd`
    (4 tests passing). Input controller, selection, minimap alerts, idle-worker cycle and HUD
    wiring are **not** done; item stays open.
  - **Task:** Wire `group_1..5` (Ctrl+digit assign, digit recall with double-tap center),
    idle-worker cycling button/hotkey (`.`) and idle count, double-click type select,
    under-attack/alert pings on minimap + feedback cue (rate-limited), selection pruning on
    death/vision loss.
  - **Acceptance criteria:** Control groups store/recall current selection, drop dead units,
    survive deselect; idle worker button selects/cycles idle own workers; under-attack ping
    fires rate-limited when own units/buildings take damage; double-click selects same-type
    on-screen units; no input leaks into UI clicks (QA regression intact).
  - **Required tests:** Extend `skirmish_input_controller`/selection tests, new
    `test_skirmish_selection_qol.gd`; HUD/minimap provider tests; existing HUD real-click
    tests green.
  - **Files/area:** `skirmish_input_controller.gd`, `skirmish_selection.gd`,
    `skirmish_minimap.gd`, `skirmish_hud.gd`, `project.godot` (verify/group actions).
  - **Deps/risks:** Inputs untouched by P0-03 queue; ensure hotkey assignments do not collide
    with build-menu (`B`) or camera keys. Minimal risk.

- [ ] **P1-08 — Match flow: countdown, resign, rematch, result stats**
  - **Task:** Add pre-match countdown/camera setup state, in-match resign/surrender request
    (server decides result + reason), result overlay stats (time, resources gathered, units
    trained/lost, sites captured), rematch/return-to-lobby without hard scene reload where
    safe (or reset world state cleanly), and graceful pause/leave policy.
  - **Acceptance criteria:** Countdown transitions to InProgress deterministically and blocks
    commands before start; resign ends match only via server with correct winner/reason;
    result stats match authoritative counters; rematch resets entities/resources/sites/AI
    cleanly with no leaked nodes/signals (no error spam); return-to-menu works from result.
  - **Required tests:** New `test_skirmish_match_flow.gd` (phases, resign, rematch reset,
    counters); leak regression; existing pause-menu test.
  - **Files/area:** `skirmish_world.gd` match phase state, `skirmish_match.gd`,
    `skirmish_hud.gd` result overlay, `pause_menu.gd`, `match_flow_service.gd` if reusable.
  - **Deps/risks:** Aligns with P0-04 result reasons and P0-05 disconnect/surrender policy;
    avoid `call_deferred()` blanket fixes for lifecycle ordering.

- [ ] **P1-09 — Multiplayer hardening: teams, reconnect, interest management, export**
  - **Task:** Extend P0-05 RTS rooms to 2v2/FFA up to 4 players (teams, shared vision/alliance
    rules per design), reconnect/resume policy (documented: reconnect window, abandoned
    player/hero/units/AI takeover, no special invulnerability), fog-respecting interest
    management/spatial filtering before replication, per-peer command rate limits + payload
    size validation, backpressure/snapshot budget, dedicated server export preset + launch
    script docs, graceful host shutdown.
  - **Acceptance criteria:** 4 clients can share an RTS room with correct team ownership/vision;
    a client disconnecting mid-match follows the written policy and the match resolves or
    continues without desync/crash; hidden enemy state is never sent to a client outside
    vision; reconnect inside window restores consistent state; command flood is rate-limited
    without spending resources; headless exported server binary starts.
  - **Required tests:** Extend `tests/multiplayer/` runners for 4-player room, disconnect/
    reconnect policy, fog-leak assertion, rate-limit flood, snapshot budget; export build
    smoke test script; existing duel + 2p skirmish suites green.
  - **Files/area:** `scripts/networking/skirmish/*`, `dedicated_server_bridge.gd`,
    `dedicated_room_client.gd`, `server/export_presets/`, `tools/start_dedicated_server.sh`,
    `docs/NETWORKING.md` + ADR.
  - **Deps/risks:** Must follow P0-05 protocol decisions; test under simulated latency/packet
    loss where possible. Do not expose admin actions; no client-trusted outcomes.

- [ ] **P1-10 — HUD command surfaces for wired systems**
  - **Task:** Surface newly wired systems in HUD/command menu with clear disabled reasons:
    attack-move/patrol/stance/formation controls, command queue list + cancel, rally marker,
    repair/cancel-construction/cancel-train actions, hero panel with abilities/cooldowns,
    capture sites + match timer + score, environment/weather strip, production queue view;
    keep icon-first paged layout, no ScrollContainer regressions, and tooltips with costs/locks.
  - **Acceptance criteria:** Every new player command is reachable by mouse (and action) and
    shows why disabled; HUD never mutates domain state directly (emits intent signals);
    panels hide/update correctly for selection changes, match end, and fog; layout tests pass
    at target resolutions; no input leak into world.
  - **Required tests:** HUD pass tests (`test_skirmish_hud*`, command menu tests, paged-grid
    boundary tests) extended per surface; real-mouse click round-trip for at least one new
    surface; provider unit tests.
  - **Files/area:** `skirmish_hud.gd`, `skirmish_command_menu.gd` (near 1000-line cap — split
    into views/builders if needed), `scripts/presentation/ui_providers/*`,
    `scenes/ui/skirmish_hud.tscn`, `docs/HUD.md`.
  - **Deps/risks:** High collision risk with in-flight HUD agent; build only after P0-06 and
    coordinate per `rts_gap_notes.md`. Split new panels into their own scripts rather than
    growing `skirmish_hud.gd`.

- [ ] **P1-11 — Content pipeline and depth: full validator coverage, map/seed selection, reachability & balance**
  - **Task:** Extend `tools/content_validator.gd` to validate the 7 currently uncovered folders
    (`abilities`, `ai_profiles`, `events`, `heroes`, `maps`, `relics`, `weather`): unique ids,
    required fields, valid references, non-negative values, scene/icon/text existence, age
    ordering; add map selection + random seed option in match setup/Nation Select using
    `MatchSetupState.random_seed` + authored maps (at least 2 playable seeds/maps); add a
    data reachability check (every shared unit/building trainable/buildable in some age/nation
    and AI can access) and a balance simulator run report.
  - **Acceptance criteria:** Validator reports 0 warnings for these folders with real checks
    (plus negative-fixture tests that fail on broken ability/relic/weather/event/hero/map
    data); player can choose map/seed; all shared roster items have a reachability path;
    balance simulator runs and report reviewed (no claim of competitive balance without
    playtests).
  - **Required tests:** Extend `test_content_validator.gd` with broken fixtures per folder;
    unreachable-id test; match setup/menu map-seed test; run
    `tools/run_content_validation.gd` and `tools/balance_simulator.gd` headless.
  - **Files/area:** `tools/content_validator.gd`, `scripts/application/services/skirmish_content_registry.gd`,
    `data/{abilities,ai_profiles,events,heroes,maps,relics,weather}/*.tres`,
    `match_setup_state.gd`, Nation Select/menu scenes, `docs/BALANCE_REPORT.md`.
  - **Deps/risks:** P1-03/P1-04 add consumers; validate then. Do not import unlicensed assets;
    map expansion stays modest (small handcrafted/procedural maps, not 1000×1000).

- [ ] **P1-12 — Tests and docs sync for the newly wired P1 systems**
  - **Task:** Add integration tests missing for every wired contract (fog/auto-attack, combat
    tactics, stance/formations, hero, world sim, AI, repair/cancel, match flow, multi-surface
    HUD), update `docs/GAME_DESIGN.md`, `docs/TECHNICAL_DESIGN.md`, `docs/NETWORKING.md`,
    `docs/TESTING.md`, `docs/HUD.md`, `docs/CODEBASE_MAP.md` and write ADRs for
    architecture-significant choices (RTS network model, territory/victory, hero-in-skirmish,
    fog/visibility); keep new scripts ≤ 1000 lines / split legacy giants touched.
  - **Acceptance criteria:** Each P0/P1 feature has automated acceptance coverage in full
    suite and documented manual two-client checklist; docs match behavior/controls/config;
    no `print(`/TODO/FIXME/HACK; no unintentional unrelated file changes.
  - **Required tests:** Full suite + validator + import check; manual/two-client checklist in
    `docs/TESTING.md` executed and reported.
  - **Files/area:** `tests/unit/*`, `tests/integration/*`, `tests/multiplayer/*`, `docs/*.md`,
    `docs/adr/*`, plus file splits driven by size budget.
  - **Deps/risks:** Ongoing per slice, not one big-bang at the end; avoid doc churn while
    other agents edit shared docs.

## P2 — Options, polish, tooling, nice-to-haves (9 items)

- [x] **P2-01 — Audio settings (master/music/SFX volume, mute, persistence)**
  - **Status 2026-12-27 (Batch 1, done):** `GameSettings` now has `master_volume`,
    `music_volume`, `sfx_volume` (ints 0–100 default 100, sanitized/rounded/clamped, persisted;
    14 keys total); new `scripts/infrastructure/audio_settings_applier.gd` creates/routes
    `Master`/`Music`/`SFX` buses on demand, applies 0–100 linear→dB and mutes at 0 in
    `GameSettings.apply_to_engine()` (also headless). `SettingsOverlay` Game tab gained the
    AUDIO card with Master/Music/SFX sliders + `NNN%` labels applied live; Reset Defaults
    restores 100% + buses + file; subtitle updated. Tests: `test_game_settings.gd` 7/7,
    `test_settings_menu.gd` 8/8 (layout fit 1600×900 + 1280×720 included). Screenshots
    `/tmp/opencode/audio_settings/settings_audio_1600x900.png` and `_1280x720.png` captured
    and visually inspected (AUDIO card visible, no clipping/overlap). No audio files were
    added; `AudioCueService` synthesis untouched.
  - **Task:** Add audio bus layout (`Master`/`Music`/`SFX`), persisted `GameSettings` keys +
    Settings overlay sliders/mute, apply on startup/change, keep `AudioCueService` topics
    wired. **Acceptance:** values persist in `user://settings.cfg`, clamp 0–1, bus volumes
    change immediately, reset-to-defaults restores; tests for settings keys + overlay logic.
  - **Files/area:** `project.godot` (audio buses), `game_settings.gd`, `settings_overlay.gd`,
    `audio_cue_service.gd`, `skirmish_match.gd` (`prototype_match.gd` was deleted 2026-12-27;
    see `docs/integration/duel_removal.md`). **Deps/risks:** low.

- [ ] **P2-02 — Key rebinding UI, grid hotkeys, game speed option**
  - **Task:** Replace read-only controls tab with rebind capture for the 26 actions (conflict
    detection, reset defaults, persisted `InputMap` in settings); optional command-card grid
    hotkeys; configurable game speed/simulation rate if safe (server-owned in multiplayer).
  - **Acceptance:** Player can rebind a key and it takes effect immediately/persists; conflict
    detected; defaults restored; hotkey labels reflect bindings; no test relies on physical
    key codes. **Tests:** input-map persistence/conflict unit tests, settings overlay test.
  - **Files/area:** `game_settings.gd`, `settings_overlay.gd`, `skirmish_hud.gd`/menu labels,
    `project.godot` action definitions. **Deps/risks:** medium UI; P0-03/P1-10 add actions first.

- [ ] **P2-03 — Onboarding, help overlay, richer tooltips**
  - **Task:** Add a concise help/codex overlay (controls, economy, ages, counters, objective)
    accessible from pause/menu and first-match hint cards; data-driven tooltips for units/
    buildings/techs/abilities; keep controls card. **Acceptance:** New player can learn win
    condition/basic loop without leaving game; help opens/closes via UI without input leak;
    tooltip strings sourced from definitions. **Tests:** scene structure/signal tests, no
    hard-coded gameplay rules in help duplicates beyond display text.
  - **Files/area:** `scenes/ui/*`, new `scripts/presentation/menus/help_overlay.gd`,
    `skirmish_hud.gd`, `docs/GAME_DESIGN.md`. **Deps/risks:** content depends on P0-04/P1-03.

- [ ] **P2-04 — Save/load for local skirmish (optional)**
  - **Task:** If design wants mid-match saves, serialize authoritative world snapshot/seed +
    command log and restore; not required for competitive multiplayer. **Acceptance:**
    save/restore reproduces resources/entities/queues/ages/sites deterministically in local
    play; invalid/corrupt files rejected safely. **Tests:** round-trip serialization tests,
    corruption fixture. **Files/area:** new persistence service + snapshot DTOs (reuse P0-05
    snapshot codec if possible). **Deps/risks:** Only after P0/P1 stable; competitive online
    save-scumming must remain impossible.

- [ ] **P2-05 — Replay and spectator mode**
  - **Task:** Record command/event stream (seed + commands) and allow spectating an RTS room
    with fog-appropriate visibility delays if designed; minimal replay playback UI.
    **Acceptance:** Recorded match replays deterministically to same result; spectator cannot
    send gameplay commands; disconnects handled. **Tests:** replay determinism test, spectator
    permission test. **Files/area:** networking/application command log, new replay UI.
    **Deps/risks:** After P0-05/P1-09; moderate scope.

- [ ] **P2-06 — Performance, load, latency and packet-loss benchmarks**
  - **Task:** Add repeatable headless benchmark scripts at target max counts (players, units,
    workers, buildings, nodes, projectiles) measuring simulation tick budget, frame time,
    memory and network snapshot bytes under simulated latency/loss; publish baseline in
    `docs/TESTING.md` and profile results. **Acceptance:** Scripts run headless and emit
    parseable metrics; budgets/thresholds documented (not claimed met without measurements);
    bottlenecks tracked as issues. **Tests:** benchmark scripts executable in CI-like command;
    no gameplay regression. **Files/area:** `tests/performance/*`, `tools/*`, docs.
    **Deps/risks:** Needs final entity ranges from P1-03/P1-11; profiling hardware varies.

- [ ] **P2-07 — Automated visual/audio regression checks**
  - **Task:** Add headless-safe structural checks for scenes/models/icons and optional
    screenshot capture harness for key HUD/menu/gallery states; verify audio cues requested
    on events (already topics wired); document manual visual checklist. **Acceptance:**
    Content gallery/icon coverage test catches missing model/icon keys; screenshot harness
    produces artifacts when renderer available; no flaky pixel diffs in headless CI.
    **Tests:** extend `test_content_models`/gallery/icon coverage; harness smoke test.
    **Files/area:** `tests/unit/test_content_models.gd`, `scenes/bootstrap/content_gallery.tscn`,
    new `tools/` capture script, `scenes/ui/skirmish_hud.tscn`. **Deps/risks:** In-flight
    model gallery tests currently red (P0-06); keep tolerant of headless rendering.

- [ ] **P2-08 — Accessibility: scalable UI/text, colorblind shapes, readable cues**
  - **Task:** Add UI scale/text-size option, shape/pattern coding for team/selection/fog
    states beyond color, reduce reliance on color-only validity/health, configurable camera
    feel (Panzer/edge pan already settings) documented. **Acceptance:** Scaling preserves
    panel layout without overlap at supported resolutions; colorblind mode distinguishable
    in HUD/minimap markers; settings persisted. **Tests:** HUD layout tests at scale presets,
    settings persistence; manual visual check. **Files/area:** `game_settings.gd`,
    `settings_overlay.gd`, `skirmish_hud.gd`, minimap, theme resources. **Deps/risks:**
    Coordinate with HUD layout tests; avoid breaking 3e paged menu geometry.

- [ ] **P2-09 — Split remaining legacy-large scripts / command-menu budget**
  - **Task:** Proactively decompose scripts near/over the 1000-line rule signal when touched:
    `skirmish_command_menu.gd` (972 L), `skirmish_world.gd` (3500+), `skirmish_hud.gd`,
    `skirmish_match.gd`, `skirmish_ai_controller.gd`, keeping behavior identical and tests
    green; update `LEGACY_LARGE_SCRIPTS` as splits land. **Acceptance:** New scripts ≤ 1000
    lines; large files reduced with focused modules; no behavior change; hygiene test passes;
    `LEGACY_LARGE_SCRIPTS` truthfully shrinks. **Tests:** full relevant suites + hygiene.
    **Files/area:** those scripts + new extracted helpers, `tests/unit/test_code_hygiene.gd`.
    **Deps/risks:** Do only as part of feature slices or dedicated refactor with lead approval;
    avoid churn while agents are editing.

## Not doing (out of scope for Wars of Zurna, with reasons)

| Item | Reason |
|---|---|
| Campaign / scripted missions | Project scope is short competitive skirmish/multiplayer; no campaign pillar in AGENTS §1–2. |
| 12+ player matches / 1000×1000 streamed world | Explicitly deferred by baseline: 2–4 players prototype, test 6–8 before considering 12+; one compact map first. |
| Battle Realms auto-spawning peasants | Would replace Wars of Zurna's worker/population/training economy loop and break the declared 4-resource design. |
| Battle Realms living resources (rice/water/horses), firefighting | Wars of Zurna uses wood/stone/gold/food with finite nodes/farms/fields/naval; adding a parallel living-resource sim exceeds baseline. |
| Yin/Yang second currency, Battle Gear toggles | Adds a second progression currency and per-unit toggle framework not in Wars of Zurna pillars; hero XP/relics/techs already fill this role. |
| AoE II 200-pop house spam / herdable garrison micro | Wars of Zurna targets compact pop bonuses and 8–15 minute matches; house-spam and herdable micro work against pacing. |
| AoE IV Wonder victory, landmark-choice age-ups, Influence areas, stealth forests | Not in Wars of Zurna design baseline; territory/site control (P0-04) covers the relevant pillar without copying AoE IV subsystems. |
| Garrisoning units in towers/Campfire | No data fields/contract in current building definitions; would be a new subsystem; revisit only as a deliberate design decision. |
| Full deterministic lockstep/rollback netcode | Authoritative server snapshots + validated command intents (P0-05) fit the project's server-authority model and simpler scope. |
| Flow-field pathfinding rewrite / 100+ unit formation solver | Existing nav suffices for 2–4 player vertical slice; optimize only if P2-06 profiling proves need. |
| Civ-specific bonuses / historical civs | Four fictional nations with existing bonuses/locks already fulfill identity; no licensed/historical content needed. |
| Paid/restricted assets or AI-generated assets with unclear terms | Violates AGENTS.md asset/licensing rules (no silent paid/restricted use). |
| Client-side anti-cheat as primary defense | Server validation/rate limits are mandatory primary defense (AGENTS.md §7/§18). |
| Cross-platform console/macOS packaging now | Desktop Windows/Linux primary target; architecture should not block later support but no current deliverable. |

