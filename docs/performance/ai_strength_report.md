# AI Strength Report — Economy, Tech/Age, Army and Anti-Repetition

Date: 2026-12-29
Scope: `scripts/ai/*.gd`, new AI helpers, new pure AI unit tests. No cheats, no direct state mutation; all actions still go through public `SkirmishWorld.request_*` intents.

## 1. Diagnosis (deterministic headless probe)

Probe: real `SkirmishWorld` on generated mainland duel (seed 101, authored `test_valley` scene), `dt = 0.1`, default profile `ai_profile.aggressive_rusher`, snapshots at 60/180/360/600/900 s.
- **AI vs passive player 1**: AI player 2, player 1 human/no controller.
- **AI vs AI**: both slots AI (same profile).
- Before metrics captured at HEAD `a3f9a90` + current WIP worktree (AI scripts untouched before this task).

Concrete loops/deadlocks found before the change:
1. **Outpost economy hard deadlock**: `TARGET_WORKERS=4` and `_try_train_workers_early` returned while `_is_saving_for_age()` was true. Because Feudal has empty `required_buildings`, `_is_saving_for_age()` was true from 14 s, so no worker replacements/extra workers were ever trained. A Builder died to a boar at t=113 s while chopping a wood node near a boar; worker count fell 4→3 and stayed at 3 for the rest of the match.
2. **Worker ping-pong / repeated identical requests**: `_assign_idle_workers` forced an off-role specialist back to *any* supported node even when that slot had no deficit, then `_rebalance_gatherer` moved it back. The Miner alternated stone↔berry/sheep every decision: 752 repeated gather intents (373 stone + 379 food) in 900 s with food stuck at 125 (Feudal needs 250). A second food worker was also stuck in `to_node` forever targeting the same sheep.
3. **Saving gates starved all army/tech**: `_try_train_units` had `if saving_for_age: continue`, so with Feudal always "being saved for", the AI never trained any unit beyond the starting Militia (army stayed 1, value 80). `_try_research` was blocked by `saving_required` or `_can_spend_preserving_age`, and the fallback only allowed a single tech when zero techs were researched. Age never advanced (age 1 for 900 s), no techs, no upgrades, no attacks, no win.
4. **Construction/upgrade memory gaps**: rejected placements were re-probed at the same first-valid cell; failed builds/train/upgrades were retried every decision; builder assignment could reissue `request_assign_build` every decision; houses capped at 4, farms at 1–2 with only one guaranteed field per farm, no production-building scaling.
5. **Attack logic**: when the assault gate opened, `_pick_attack_target` always returned the enemy Town Center first, and `_tc_too_tough` only stopped attacks below 8 fighters; no per-target no-progress cooldown, no failed-wave force escalation, and attack orders were reissued to units already attacking the same target every 4 s.

## 2. Changes

New helpers:
- `scripts/ai/ai2_progression_rules.gd` (`AiProgressionRules`): pure deterministic thresholds for worker goal, army goal, saving-age army floor, attack wave force (scales with age/time/failed waves), house/farm/field/production scaling tables, age-bank fraction and pending-building cost reserves, hoard-spend gate, Miner gold hysteresis, wood/food worker split, placement angle rotation.
- `scripts/ai/ai2_action_memory.gd` (`AiActionMemory`): failure streaks with capped exponential backoff, success-clears-block, rejected-placement expiry, per-attack-target no-progress timer + cooldown, counters/summary.
- `tests/unit/test_ai_strength_rules.gd`: 9 pure tests for backoff/placement/target memory, progression scaling/reserves/split/rotation.

Modified AI modules (controller facade untouched at 992 lines; all AI files ≤1000):
- `ai2_controller_state.gd`: action memory, placement rotation, worker stuck/blocked-node maps, Miner hysteresis, wave failure/cooldown fields, saving-research age marker; optional `building.castle` plan entry.
- `ai2_decision_scheduler.gd`: resets new state; decays attack wave cooldown.
- `ai_economy_planner.gd`: no specialist ping-pong (only return to specialty on real deficit + surplus), Miner gold hysteresis and stone-skip while banking food ages, early specialization = 1 Miner + Farmers (+second Miner from Castle), occupied-node spreading, boar-danger avoidance (8 m), stuck `to_node` detection (6 s) with 45 s node blacklist, gather request memory/backoff, scaled worker-cost coverage, food-heavy split while banking food ages.
- `ai_production_planner.gd`: worker goal from progression rules with queued-worker counting, pending-building reserve checks, saving-age defensive floor instead of blanket block, scaling army goal and hoard spending, queued military counting to avoid queue overfill, pop precheck (stops probing when capped), counter ranking always when enemies observed, per-building/unit rotation + failure backoff.
- `ai_construction_planner.gd`: prioritized required-building bank, dynamic houses (age-scaled, includes queued pop), scaled farms/fields (covers uncovered farm first, then extra fields up to age goal), extra production buildings once core plan exists, idempotent builder assignment, build failure backoff + rejected placement recording + rotation, upgrade backoff. **Upgrade affordability now uses `BuildingUpgradeRules.get_upgrade_cost(source_def, target_def, target_id)` for tower, economy, production and optional castle upgrades** (wall/tower/gate overrides respected). Optional `building.castle` plan entry is guarded by definition existence + unlock; castle upgrades handled through the same upgrade path.
- `ai_placement_planner.gd`: skips rejected cells (placement memory), rotates angle start deterministically on failures.
- `ai2_strategy_director.gd`: research runs every decision; protects pending required building per-resource; while saving an age, free non-age-resource techs allowed and one optional research per age allowed while keeping ≥60% of the age bank; removed first-tech-only saving research quirk; research failure backoff.
- `ai_combat_strategy.gd`: failed-wave tracking + regroup/wave cooldown, scaling minimum wave force, no reissue to units already attacking the same target, target no-progress tracking + cooldown (sets `_tc_too_tough` and cools down Town Center when barely scratched), target selection clears visible defenders → workers → soft/military-production buildings → Town Center only with sufficient force; visibility filter when fog is enabled (`is_entity_visible_to`); defenders/defenseless check made fog-conservative.

## 3. Before/After Metrics

### 3.1 AI vs passive player 1 (player 2 AI, mainland seed 101)

| Scenario | Time | Age | Resources (w/s/g/f) | Workers (idle) | Pop | Buildings (types/sites) | Upgrades | Techs | Army (value) | Composition |
|---|---:|---:|---|---:|---:|---|---:|---:|---|---|
| Before | 60 s | 1 | 75/65/80/70 | 4 (0) | 5/20 | 2 (2/0) | 0 | 0 | 1 (80) | militia×1 |
| Before | 180 s | 1 | 45/155/80/125 | 3 (0) | 4/25 | 3 (3/0) | 0 | 0 | 1 (80) | militia×1 |
| Before | 360 s | 1 | 5/155/80/125 | 3 (0) | 4/27 | 4 (4/1) | 0 | 0 | 1 (80) | militia×1 |
| Before | 600 s | 1 | 55/155/80/125 | 3 (0) | 4/37 | 6 (6/0) | 0 | 0 | 1 (80) | militia×1 |
| Before | 900 s | 1 | 60/155/85/125 | 3 (0) | 4/44 | 9 (9/0) | 0 | 0 | 1 (80) | militia×1 |
| **After** | 60 s | 1 | 55/60/45/95 | 5 (0) | 6/20 | 2 (2/0) | 0 | 0 | 1 (80) | militia×1 |
| **After** | 180 s | 1 | 5/60/75/5 | 5 (0) | 6/25 | 3 (3/0) | 0 | 1 | 1 (80) | militia×1 |
| **After** | 360 s | 2 | 5/30/75/115 | 7 (0) | 12/32 | 4 (4/1) | 0 | 1 | 5 (414) | militia×4, axeman×1 |

Outcome:
- Before: no age advance (Feudal never reached), no techs, no upgrades, no attacks, **no win at 900 s**; gather intents 764 (stone 373 + berry/sheep 379 repeat thrash), trained only 2 workers, built 8 buildings but zero military production.
- After: **Feudal at 181.3 s, first attack at 314 s, passive player eliminated / AI win at 412.4 s**; 7 workers, mixed army (militia + spearman + axeman), 1 upgrade, tech agriculture (+ toolmaking in the companion run), farm + blacksmith under construction at match end, 1 failed build request total (`blocked` once at `blacksmith@34.1,35.0`, recovered via placement rotation/backoff, repeated identical failures = 0).

### 3.2 AI vs AI (both aggressive rusher, mainland seed 101)

| Scenario | Time | Age (P1 / P2) | P2 Workers | P2 Pop | P2 Buildings | P2 Army (value) | P2 Techs |
|---|---:|---|---:|---:|---|---:|---:|
| Before | 60 s | 1 / 1 | 4 | 5/20 | 2 | 1 (80) | 0 |
| Before | 180 s | 2 / 1 | 3 | 4/25 | 3 | 1 (80) | 0 |
| Before | 360 s | 2 / 1 | 3 | 4/27 | 4 | 1 (80) | 0 |
| Before | 600 s | 4 / 1 | 3 | 4/37 | 6 | 1 (80) | 0 |
| **After** | 60 s | 1 / 1 | 5 | 6/20 | 2 | 1 (80) | 0 |
| **After** | 180 s | 2 / 1 | 5 | 6/25 | 3 | 1 (80) | 1 |
| **After** | 360 s | 3 / 2 | 7 | 12/32 | 4 | 5 (402) | 1 |

Outcome:
- Before: P2 stuck in age 1 all game (Feudal/Castle/Imperial never reached), P1 won at 688.1 s; gather intents 579 (552 repeat thrash), trained P2 only 2 workers; P2 attack targets at 626–678 s were single-unit attacks.
- After: P1 age times **Feudal 155.1 s / Castle 305.8 s / Imperial 489.7 s**, P2 **Feudal 181.3 s**; match decided at **540.0 s** (winner P1, elimination), P2 trained 7 workers + 8 militia + 3 spearmen, total requests 107 (29 gather orders vs 579 before), 1 failed request, 0 repeated failures.
- Deterministic repeat (same-process two consecutive 240 s simulations): `DET_IDENTICAL=true`, 0 script errors (`/tmp/opencode/ai_strength/determinism_final.log`).

## Rev 106 AI updates (2026-12-30)

- **Decision cost (no rule/output changes):** hero defense skips hotspots whose centroid is beyond `leash + 2×hotspot radius`; `_should_commit_hero_to_attack` reuses the already-filtered fighter list count; planner `_battle_context` uses packed int cell keys and cached definition values; query cache tracks naval worker boats and `_assign_idle_boats` early-outs when none. 1000v1000 25 s: decision avg 3.477→3.071 ms / p95 7.097→6.028, hero phase sum 264.4→98.1 ms, workers 194.8→173.8 ms, fingerprint `83412487` identical. 8p 120 s: decision p95 2.101→2.037 ms, fingerprint `1083817414` identical (tick avg 7.917→8.683 noise; no gain claimed).
- **Live unit cache follow-up:** `SkirmishWorld.get_units` / `get_alive_entities_by_owner` now use per-owner alive lists maintained on spawn, death/removal and conversion transfer (exact `_unit_entities` order); 1000v1000 25 s AI decision avg 3.071→2.837 ms (hash `83412487` identical); new test `tests/unit/test_live_unit_cache.gd`.
- **Island gold-starved transport guard (`AiNavalCrossing`):** `is_saving_for_transport()` holds optional specialization/worker spending while the first transport is missing/trainable and its wood/gold can still be produced by home-island nodes or passive/trade income; `_ensure_crossing_transport` also holds build/research/train spending in that case. If the missing resource is truly unobtainable (exhausted gold, no income), saving backs off for 15 s and optional spending resumes instead of freezing the AI. No cheated resources or hidden info; all requests still go through public `SkirmishWorld.request_*`. Residual: no legal resource-exchange rule exists, so a zero-gold island AI still cannot pay the transport's gold cost until a legal gold source exists; it no longer deadlocks its whole economy/tech.

## 4. Validation

- `--check-only` on all 10 changed/new AI scripts + new test: **11/11 OK**.
- `SUITES="res://tests/unit/test_ai_strength_rules.gd"`: **9/9 PASS** (0 failed).
- Content validator: `tools/run_content_validation.gd` **PASSED** — 220 `.tres`, 0 errors, 0 warnings, 17 info (`ai_plan_coverage` checked 20 building ids).
- Hygiene: `res://tests/unit/test_code_hygiene.gd` **3/4 PASS** — script size budget PASS (all AI/new files ≤1000; controller 992), discoverable/non-empty PASS, debug/unfinished markers PASS; `test_public_functions_are_fully_typed` **FAIL** due to concurrent, out-of-ownership WIP `res://scripts/presentation/skirmish/skirmish_input_controller.gd:407-410` (`is_command_mode`, `get_command_mode`, `get_command_mode_hint`, `get_command_mode_color` missing return types). No violations in `scripts/ai/*` or the new test.
- `git diff --check -- scripts/ai tests/unit/test_ai_strength_rules.gd`: clean (exit 0).
- Probe logs/JSON: `/tmp/opencode/ai_strength/` (`before_*`, `after_*`, `final_*`, `determinism_final.log`).

## 5. Remaining Limits / Notes

- Determinism note: two early cross-process repeat runs diverged while other agents were concurrently editing map/data files; after edits settled, the final passive repeat matched byte-for-byte (`final_passive.json` = `after_passive_repeat.json`, duration 412.4 s) and the same-process double-run probe is identical. AI ordering is deterministic (sorted/id-based, fixed tables).
- Fog: attack target selection now filters visibility when fog is enabled; there is no dedicated scout march fallback toward hidden enemy bases yet, so fog-enabled matches may idle at home until enemies become visible.
- `building.castle` / `grand_castle` support is optional and guarded (plan entry skipped when definition/unlock absent; upgrade priced via `BuildingUpgradeRules`); AI still does not build walls or pursue wall→tower foundations.
- AI vs AI seed 101: P2 still loses at 540 s (P1 reaches Imperial at 489.7 s); P2 economy is slowed by its generated layout (gold/stone nodes ~30–40 m from base) and it only researched 1 tech before elimination. Further improvements: scouting/expanding toward closer resource clusters, more Castle/Imperial tech prioritization, siege targeting micro, hero release tuning.
- No data/registry/UI/world files were edited by this task (other owners' concurrent WIP: `building_upgrade_rules.gd`, castle data/assets, map/forest edits, input controller WIP caused the hygiene failure above).
