# AI Hero Opening Behavior (nation hero)

## Problem

`SkirmishAiController._run_attack_step()` swept every living non-worker unit into
the land fighter list. With nation heroes enabled (`heroes_enabled: true`, as in
the real `SkirmishMatch`), the AI hero joined the starting militia, satisfied
`MIN_ATTACK_ARMY = 2`, and received the first attack order at the first attack
tick (~11 s), marching straight across the map at the player.

## Implemented behavior (intent-only)

Owned change: `scripts/ai/skirmish_ai_controller.gd`. Every action still goes
through the same public `SkirmishWorld.request_move / request_attack /
request_stop` intents as human players; no state is mutated and no privileged
information is used.

- **Hero separated from the army.** `_is_hero_unit`, `_hero_unit_ids()` and
  `_army_fighter_ids()` split the nation hero from regular land fighters.
  `_count_fighters()` and `_can_assault_town_center()` exclude heroes, so a hero
  never substitutes for trained army in saving/training or the Town Center gate.
- **Opening defensive posture.** While not released, `_assign_hero_defense()`
  holds the hero at its defensive post beside the Town Center
  (`HERO_DEFENSE_POST_OFFSET = (-4.4, 0, -3.2)`, the normal hero spawn point),
  falling back to the first constructed military building (barracks, archery
  range, stable, workshop, siege foundry, command post), then any own building,
  then the recorded home position.
- **Home incursion defense.** `_find_hero_defense_target()` reuses the shared
  `ThreatAssessor` (configured with `publish_enabled: false`, deterministic
  hotspots) and keeps only hostile units within `HERO_DEFENSE_THREAT_RADIUS`
  (12 m) of the post or a home building **and** inside `HERO_DEFENSE_LEASH_RADIUS`
  (18 m) of the post. Inside that perimeter the hero attacks the nearest
  visible incursion; outside it the hero is recalled to its post. Opening
  heroes never chase across the map.
- **Release rule (profile/stance independent).**
  `SkirmishAiController.is_hero_release_allowed(elapsed, age_order, escorts,
  home_threatened)` returns true only when ALL hold:
  - `elapsed >= HERO_RELEASE_MIN_SECONDS = 180.0`
  - `age_order >= HERO_RELEASE_MIN_AGE_ORDER = 2` (Feudal or later; ages are
    1 Outpost, 2 Feudal, 3 Castle, 4 Imperial)
  - `escorts >= HERO_RELEASE_MIN_ESCORTS = 3` living non-hero land fighters
  - `home_threatened == false` (no incursion in the home perimeter)

  `_should_commit_hero_to_attack(army_ids)` evaluates this against the live
  world. It applies equally to all five authored AI profiles, including
  `ai_profile.aggressive_rusher`: no lone hero rush at t = 0.
- **Escorted commitment (never alone/ahead).** Once released, the hero joins
  the regular attack group only when `_hero_has_escort()` confirms it is within
  `HERO_ESCORT_JOIN_RADIUS` (10 m) of the army centroid and not more than
  `HERO_AHEAD_MARGIN` (3 m) closer to the target than the army (`_hero_is_ahead_of_army`).
  `_update_hero_behavior()` runs each decision tick: if the hero separates
  beyond `HERO_ESCORT_LEASH_RADIUS` (8 m) or runs ahead, `_order_hero_regroup()`
  sends only the hero toward the army centroid. Attack orders always include
  the escorting army in the same request.
- **Regroup/retreat return.** If the wave drops below escort strength, home is
  threatened, or the hero would otherwise be the last unit (the legacy
  lone-survivor endgame fallback now applies only to non-hero fighters),
  `_should_commit_hero_to_attack()` closes and `_assign_hero_defense()` recalls
  the hero to its defensive post. The hero never receives a lone attack order.

## Tests

New suite: `tests/integration/test_ai_hero_behavior.gd` (8 tests, all pass):

1. `test_release_rule_boundaries_and_all_profiles` — time/age/escort/home-threat
   boundaries and all five profiles (rusher included) at t = 0 / single escort.
2. `test_opening_hero_holds_home_post_and_spares_passive_player` — first 180 s:
   hero <= 6 m from post, no attack task, > 20 m from enemy start, passive
   player starting units/hero/base take zero damage.
3. `test_opening_hero_defends_home_against_early_incursion` — hostile unit
   spawned 6 m from the AI post is engaged and killed, hero stays inside the
   defensive leash, then returns to post.
4. `test_hero_never_forms_a_lone_survivor_attack_wave` — with only the hero
   left (no workers/army), `_run_attack_step()` issues no hero attack.
5. `test_released_hero_commits_with_escort_and_never_alone_or_ahead` — after
   time/age/3 escorts: every hero attack task shares its target with >= 1 army
   unit, separation <= join radius, never ahead of army, hero leaves post with
   the wave.
6. `test_hero_returns_to_defend_when_wave_regroups` — cutting escorts below the
   threshold revokes release and returns the hero to its post.
7. `test_passive_player_opening_safe_then_ai_army_attacks_later` — deterministic
   AI vs passive player: first 180 s hero home/no damage; later a non-hero AI
   army unit attacks the player; any deployed hero still has escorts.
8. `test_ai_hero_opening_simulation_is_deterministic` — two identical 120 s runs
   match hero position/task/target, resources, age, army count, post and player
   health.

## Validation results

Commands ran from `/home/a/test/game` with
`/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path .`:

- **AI/hero suites** (run through the suite runner):
  - `test_ai_hero_behavior.gd`: 8/8 PASS (new)
  - `test_ai_profiles.gd`: 6/6 PASS
  - `test_duel_ai_controller.gd`: 3/3 PASS
  - `test_strategic_planner.gd`: 13/13 PASS
  - `test_threat_assessor.gd`: 11/11 PASS
  - `test_counter_production.gd`: 10/14 PASS — 4 failures are stale unit-cost
    expectations (`militia`/other unit `.tres` costs changed concurrently at
    23:31; `counter_production.gd` was not modified in this pass).
  - `test_skirmish_world.gd`: 16/33 PASS — 17 failures are from concurrent
    unowned data changes (Town Center HP 1600 -> 1800, starting map resource
    layout, building/unit costs, age pacing); the 33-test suite uses
    `heroes_enabled: false`, where the controller's order stream is identical to
    before this pass.
  - `test_auto_attack_world.gd`: 7/8 PASS — failure
    `test_disabled_option_is_legacy_neutral` expects 60 damage, got 48 (unit
    attack data changed concurrently).
- **Balance loop (temp outputs):**
  `tools/run_balance_loop.gd -- --out=/tmp/opencode/ai_hero_balance.json --md=/tmp/opencode/ai_hero_balance.md`
  (heroes are disabled by default in the simulator, so this pass is a no-op
  there)
  - 5 scenarios, 4/5 finished (four_seed7_ffa hit the 1080 s cap), wall 156.2 s.
  - Feudal 14/14, median 2:43 (2:18–3:45) PASS.
  - Castle 12/14, median 7:17 (6:04–9:15), 9/14 by 8:00 PASS.
  - Imperial 9/14, median 10:41 PASS.
  - Match duration median 14:54, mean 15:21; target 8:00–12:00 FAIL (overall
    4/5 targets). Caused by concurrent data edits (age research times now
    45/48/65 s, Town Center HP/costs, unit costs) after the previous balance
    baseline; `scripts/ai/skirmish_ai_controller.gd` produces the same hero-off
    decision stream as before.
  - Unit efficiency: 68 units, composite median 0.3148, 0 outliers above +40%
    or below -40%.
  - Deterministic repeat: `--quick` run
    (`/tmp/opencode/ai_hero_balance_quick.json`) is byte-identical to the
    corresponding full-run scenarios after removing wall-time fields (durations,
    winners, players, final state all identical).
- **Content validator:**
  `tools/run_content_validation.gd` -> FAILED, 1 error / 0 warnings, 193
  resources: `ability.call_retinue` (`data/abilities/call_retinue.tres`) has no
  effect; file was modified concurrently at 23:55 by another owner, not part of
  this pass.
- **Import check:** `godot --headless --path . --import` -> exit 0.
- **Code hygiene (run last):** `test_code_hygiene.gd` -> 3/4 PASS; failure is
  `test_script_size_budget` for the concurrently added/expanded
  `scripts/application/services/hero_skill_service.gd` (1221 lines, budget
  1000), unrelated to this pass. Typed-API, discoverability and debug-marker
  checks all pass.

## Known limitations / next steps

- The legacy deterministic controller still does not consume AI profiles for
  its economy/army decisions (profile modules remain tested separately); the
  hero release rule is deliberately profile-independent and constants are
  documented above so future profile integration can keep the same guard.
- Balance targets need re-baselining after the concurrent data pass settles;
  this pass did not modify `scripts/application/services/skirmish_world.gd`,
  `data/**`, or `docs/BALANCE_REPORT.md` / `docs/balance_loop_latest.*`.
