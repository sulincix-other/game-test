# Building Hit Feedback — No Shake When Damaged

Turkish request: **"binaların saldırı altındaki sallanma efektini kaldır."**
Buildings must not rock/shake/jolt while taking damage. Damage feedback for
buildings is now purely state-based (scorch/crack decor, burning, rubble) plus
the existing death topple; all hit-recoil animation is reserved for units and
heroes.

## Root cause

Every building gets a `ProceduralAnimator` through
`ProceduralAnimationBinder.attach_to_building()` (and every tracked unit via
`SkirmishAnimationController._ensure_tracked()`). The animator's one-shot hit
recoil (`HIT_DURATION = 0.25 s`) was applied to buildings through **three**
paths:

1. **State signal listener** — `ProceduralAnimationBinder._connect_state_signals()`
   connects `UnitState.health_changed`; on any health drop while alive it called
   `animator.trigger_hit()`. This applied to units *and* buildings.
2. **Controller fallback** — `SkirmishAnimationController._update_record()` step
   "2. Hit recoil" checked every tracked entity with `get_health()` (including
   `KIND_BUILDING`) and called `ProceduralAnimationBinder.notify_hit(entity)`
   when the health baseline dropped and no pulse had been counted yet.
3. **Combat feedback bridge** — `CombatAnimationFeedback._on_attack_resolved()`
   calls `ProceduralAnimationBinder.notify_hit(target)` for any target node. It
   is not wired into any match scene by default but used the same helper.

`ProceduralAnimator.trigger_hit()` set `_hit_timer = HIT_DURATION`, incremented
`_hit_pulse_count`, emitted `hit_triggered` and re-applied the pose;
`_apply_pose()` then layered `_add_hit_pose(p)` on the building `VisualRoot`:
root position shift `z -0.11 * amp`, `y +0.02 * amp`, root tilt
`x -0.18 * amp` plus head/arm flinches. Repeated hits every attack interval
restarted the 0.25 s pulse, which read as the whole structure rocking/jolting
under attack.

## Fix (presentation-only, no gameplay state touched)

| File | Change |
|---|---|
| `scripts/presentation/animation/procedural_animator.gd` | New per-animator flag `_hit_recoil_enabled: bool = true` with `set_hit_recoil_enabled(enabled: bool) -> void` and `is_hit_recoil_enabled() -> bool`. `trigger_hit()` early-returns while `_mode == Mode.DEAD` **or** recoil is disabled: no timer, no `hit_triggered`, no `_hit_pulse_count` increment. `set_hit_recoil_enabled(false)` clears `_hit_timer` and re-applies the pose, cancelling any in-flight recoil. `_apply_pose()` additionally guards `_add_hit_pose()` on `_hit_recoil_enabled` even if a timer were non-zero. The flag persists across `reset()` / `configure()` like `set_idle_bob_enabled` / `set_build_root_motion_enabled`. |
| `scripts/presentation/animation/procedural_animation_binder.gd` | `attach_to_building()` calls `animator.set_hit_recoil_enabled(false)` next to the idle-bob and build-root-motion flags. `notify_hit(entity)` returns `false` for any animator with recoil disabled (buildings) before calling `trigger_hit()`. `_connect_state_signals()` `on_health` still updates `META_LAST_HEALTH` but returns before `trigger_hit()` when recoil is disabled; `on_died` still calls `trigger_death()`. |
| `scripts/presentation/animation/skirmish_animation_controller.gd` | Step 2 health-drop fallback now skips `KIND_BUILDING` records (units only). `record.last_health` and `record.seen_hit_count` still update for every tracked entity so no stale pulse accumulates; culled/hidden baseline sync unchanged. |
| `scripts/presentation/animation/combat_animation_feedback.gd` | Doc-only update: building targets are rejected by `notify_hit`, so `hit_pulsed` is never emitted for them. No logic change needed. |

### API contract

- `ProceduralAnimator.is_hit_recoil_enabled()` — default `true` (heroes, units,
  workers, sheep and hand-built test animators keep their hit reaction).
- `ProceduralAnimator.set_hit_recoil_enabled(enabled)` — buildings pass `false`.
  - Disabled: `trigger_hit()` is a full no-op (`get_hit_oneshot_remaining() == 0`,
    `get_hit_pulse_count()` unchanged, `hit_triggered` not emitted), any active
    recoil timer is zeroed and root/limb offsets return to the mode pose.
  - `reset()` keeps the flag; `detach()` restores base transforms as before.
- `ProceduralAnimationBinder.notify_hit(entity)` — returns `false` for missing
  animators, dead animators and recoil-disabled (building) animators; `true`
  only when a unit/hero recoil actually started.
- `CombatAnimationFeedback.hit_pulsed` — never fires for a building target;
  attacker `notify_attack` pulses are unchanged.

## What stays unchanged

- Unit, hero, worker hit recoil (`trigger_hit` / `notify_hit` / `hit_triggered`
  / pose offsets / pulse count) and all unit animation tests.
- Building death: `trigger_death()` topple + settle (`FALL_ANGLE = 1.40`,
  unchanged, even if the killing blow arrives while recoil is disabled).
- Building idle bob and build root motion stay disabled. Construction growth/
  squash and the completion spawn pop were later removed by the construction-
  visual task (see `docs/integration/building_construction_visual.md`):
  buildings keep full scale ONE from 0% and have spawn pop disabled, while
  units/heroes keep pop by default.
- `BuildingDamageVisual`: intact/damaged/critical decor (scorch, cracks,
  debris), burning effect, single rubble spawn on destruction, wall-breach
  refresh. These are pure state decor and never move the building root.
- `BuildingAmbientAnimator` / `BuildingAmbientKit` / `BuildingAmbientSpecs`:
  always-on ambient motion of child nodes (mill sails, banners, pennants,
  torches, smoke, lanterns) on constructed visible buildings; none of it is
  damage-driven.
- `BuildingEntity` has no hit-shake motion of its own. It was not modified by
  the hit-feedback task; the later construction-visual task changed only its
  scale/construction-visual handling (see
  `docs/integration/building_construction_visual.md`).

## Audit for other building under-attack motion

- `scripts/presentation/` searched for `create_tween`/`Tween`/`shake`/`wobble`/
  `tremble`/`notify_hit`/`hit_pulsed`: no building damage-driven transform
  animation exists outside the animator hit recoil fixed above.
- `BattlefieldVfxController._tick_building()` only spawns campfire ember /
  heal-glow particles; contact shadows and atmosphere are static grounding.
- `skirmish_world.gd` touches `get_damage_visual().advance(0.0)` only for wall
  breach state refresh (decor/state, not motion). `skirmish_match.gd` has no
  hit-recoil or tween wiring on buildings (`CombatAnimationFeedback` is not
  instanced by the match). No hunk is required in either shared file.

## Tests

New unit suite `tests/unit/test_building_hit_recoil_disabled.gd` (5 tests):

1. `test_building_animator_disables_hit_recoil_and_ignores_damage` — building
   animator from `attach_to_building` has recoil disabled; direct `trigger_hit`
   and `notify_hit(building)` are rejected (timer 0, pulse count 0, no
   `hit_triggered`); six `apply_damage(5)` health drops keep `VisualRoot`
   position/rotation/scale and all limbs exactly at rest, mode `IDLE`,
   `is_animating() == false`, `META_LAST_HEALTH` still updates to 70; death
   still topples and settles at `FALL_ANGLE`.
2. `test_unit_and_hero_animators_keep_hit_recoil` — unit health drop and hero
   `notify_hit` still start the 0.25 s timer, pulse count increments, and
   mid-recoil root offsets are non-zero (rotation.x < -0.08, position.z < -0.05,
   head.x < -0.15), then decay to zero.
3. `test_set_hit_recoil_enabled_toggle_cancels_inflight_and_persists` — disable
   mid-recoil clears timer and offsets immediately; disabled trigger is no-op;
   `reset()` preserves the disabled flag; re-enabling restores recoil.
4. `test_combat_feedback_never_shakes_building_target` — `attack_resolved` with
   a building target pulses the attacker (`attack_pulsed == 1`) but emits no
   `hit_pulsed`, building hit timer/pulse stay 0 and root stays at rest; a unit
   target still emits `hit_pulsed` and recoils.
5. `test_building_completion_has_no_pop_and_stays_full_scale_with_recoil_disabled`
   (updated by the construction-visual task) — construction site stays full
   scale ONE and level while BUILD, completes to `IDLE` with no pop, manual
   `trigger_spawn_pop()` is a no-op, and damage never recoils.

Updated existing tests:

- `tests/unit/test_procedural_animation_binder.gd`
  (`test_attach_to_building_construction_full_scale_no_pop_and_death`): asserts building
  animator flags, `notify_hit` false, 30 damage → no recoil timer/pulse, root
  level/unrocked/scale unchanged/head limb still, then death still triggers.
- `tests/integration/test_skirmish_animations.gd`
  (`test_attack_pulses_hit_recoil_death_cleanup_and_building_no_recoil`, renamed
  from `..._and_building_recoil`): unit recoil expectations unchanged (still
  pass); building section now applies 4 × 5 real `UnitState.apply_damage` hits
  with `controller.advance` ticks in the live `SkirmishWorld` and asserts
  `VisualRoot` position/rotation/scale never leave rest, `hit_triggered` count
  0, `get_hit_oneshot_remaining() == 0`, `get_hit_pulse_count()` stable,
  `notify_hit == false`, health actually dropped by 20, then death still
  topples.

### Observed results (Godot 4.8.stable, headless, 2026-12-27)

> Follow-up 2026-12-28: after the construction-visual and walk-animation work,
> `test_building_hit_recoil_disabled.gd` is still 5/5 PASS and
> `test_skirmish_animations.gd` is 5/5 PASS (the earlier 4/5 was only the
> worker hammer-phase sample, fixed and documented in
> `docs/integration/unit_walk_animation.md`). See `/tmp/opencode/final_walk.log`.

`SUITES` targeted animation run — 11 suites, **82 tests, 81 passed, 1 failed**:

| Suite | Result |
|---|---|
| `tests/unit/test_building_hit_recoil_disabled.gd` | 5/5 PASS |
| `tests/unit/test_procedural_animation.gd` | 12/12 PASS |
| `tests/unit/test_procedural_animation_binder.gd` | 5/5 PASS |
| `tests/integration/test_building_animations.gd` | 1/1 PASS |
| `tests/unit/test_building_ambient_animator.gd` | 11/11 PASS |
| `tests/unit/test_building_damage_visual.gd` | 4/4 PASS |
| `tests/integration/test_skirmish_animations.gd` | 4/5 PASS (see below) |
| `tests/integration/test_unit_weapon_animations.gd` | 5/5 PASS |
| `tests/unit/test_animator_weapon_poses.gd` | 9/9 PASS |
| `tests/unit/test_worker_work_animator.gd` | 12/12 PASS |
| `tests/unit/test_sheep_animator.gd` | 13/13 PASS |

- Failure: `test_skirmish_animations.gd::test_worker_gather_build_and_building_construction_animation`
  — `"builder hammering pose"` (`arm_r.x < -0.2`) failed. Diagnostic:
  `arm_r=(0.331, 0.049, -0.281) state=9 phase=0.484 tool=hammer mode=3 task=build`.
  `worker_work_animator.gd` was modified earlier the same evening (21:59) by
  another agent; the worker BUILD hammer pose no longer has `arm_r.x < -0.2` at
  that phase. Unrelated to building hit recoil; not modified here.
- `tests/integration/test_skirmish_match_animations.gd` — **0/1 PASS**
  (`test_match_wires_animations_for_gather_move_attack_death_without_gameplay_writes`):
  all earlier animation/recoil assertions pass; the final real-combat kill loop
  fails `"defender dies in combat"`. Diagnostic after the loop: enemy militia
  `hp=5.0 task=idle pos=(0, -0.063, 11.044)`, attacker militia `task=attack
  pos=(0, -0.026, 9.094) dist=1.95`; even with guard raised to 600 world ticks
  the enemy stays at 5 HP. Gameplay-side in-flight regression (world/combat
  pacing), not animation; test left unweakened.
- `tests/integration/test_skirmish_combat_tactics.gd` smoke: **7/7 PASS**.
- `tests/integration/test_skirmish_world.gd` smoke: **33 tests, 16 passed, 17
  failed** — all in-flight world/balance/tech/drill/AI failures from concurrent
  edits (militia damage 13 vs expected 12, resource totals, upgrade costs,
  drill costs, AI build choices, `Out of bounds get index '0'` at
  `test_skirmish_world.gd:1769`), none related to presentation or this change.
- Content validator (`tools/run_content_validation.gd`): **PASSED (0 errors, 0
  warnings)**.
- Import check (`--headless --import`): exit 0.
- `tests/unit/test_code_hygiene.gd` (run last after all code/test edits):
  **4/4 PASS** (typed public functions, script size budget, discoverable and
  non-empty, no debug/unfinished markers); `procedural_animator.gd` stays
  within the 1000-line budget (999 lines) by keeping the new flag/API compact.
- Post-trim re-run of the 7 directly affected suites (new suite + animator,
  binder, skirmish animations, building animations, ambient animator, damage
  visual): **43 tests, 42 passed, 1 failed** (same unrelated worker hammer pose
  failure above).

## Known limitations / notes

- `notify_attack` was intentionally left untouched: `CombatAnimationFeedback`
  would still pulse an attack overlay if a building were passed as the
  *attacker* through `attack_order_accepted` / `attack_resolved`. No match scene
  wires `CombatAnimationFeedback`, tower shots do not emit those signals, and
  the request only concerns damage shake; if building attacks are ever wired to
  that bridge, gate `notify_attack` on role as a follow-up.
- Buildings still receive gameplay feedback (health bars, damage stages, fire,
  rubble, death topple, HUD/audio under-attack cues); only the procedural hit
  recoil pose is disabled.
- Rendered 1600×900 comparison captured on the real skirmish match
  (`/tmp/opencode/building_shake/`, script `/tmp/opencode/building_shake_capture.gd`):
  `01_building_rest.png` (rest), `02_old_recoil_peak_simulated.png` (recoil
  force-enabled via `set_hit_recoil_enabled(true)` to reproduce the removed
  shake: `VisualRoot pos=(0, 0.02, -0.11) rot=(-0.18, 0, 0)`, pulse 1) and
  `03_new_no_recoil_peak.png` (recoil disabled after real damage:
  `pos=(0, 0, 0) rot=(0, 0, 0) scale=(1, 1, 1)`, hit timer 0, pulse delta 0).
  The contract is also verified by exact transform equality assertions on the
  live `BuildingEntity` `VisualRoot` in `test_skirmish_animations.gd` and on
  the unit-level dummies.
