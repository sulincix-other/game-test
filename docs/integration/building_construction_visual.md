# Building Construction Visual — No Growth/Squash, Stages Only

Turkish request: **"bina inşa edilirkenki büyüme efekti ile inşaat efekti karışıyor ve
sorunlu gözüküyor. büyüme efektini kaldır sadece inşaat efekti kalsın"**
(while a building is under construction the grow/scale-up effect mixes with the
staged construction effect and looks broken; remove the growth effect, keep only
the construction effect).

Buildings now render at **full size from 0% construction progress** and progress
is shown exclusively by the staged `BuildingConstructionVisual` (foundation pad +
scaffold → partial low walls + scaffold → partial shell + top scaffold → finished
model). There is no scale growth during construction and no scale pop on
completion.

## Root cause

Three separate scale effects were layered on `BuildingEntity.VisualRoot`:

1. **Progress squash** — `BuildingEntity._update_construction_visual()` set
   `VisualRoot.scale = get_visual_rest_scale()` =
   `(1, lerp(0.35, 1.0, progress), 1)`; `_content_scale` /
   `_sync_content_counter_scale()` ran every `_process` frame to counter-scale
   the model, foundation and construction visual so the staged geometry would
   not squash with it.
2. **Animator construction scale** — `ProceduralAnimationBinder._sync_building()`
   computed `scale_factor = 0.35 + 0.65 * progress` and pushed it into
   `ProceduralAnimator.set_scale_factor()`, which repeatedly wrote
   `VisualRoot.scale = base * scale_factor` (uniform 3-axis scale) during every
   sync/pose, fighting the counter-scale machinery in `_process` each frame.
3. **Completion pop** — when `is_constructed()` flipped, `_sync_building()`
   called `animator.set_scale_factor(1.0)` and `animator.trigger_spawn_pop()`
   (0.30 s one-shot scale overshoot to `1.14x`), on top of the stage-2 → finished
   model swap.

Together these produced a non-uniform squash, uniform animator scale, per-frame
counter-scale and a completion pop overlapping the staged construction visuals.

## Fix (presentation-only, no gameplay state touched)

| File | Change |
|---|---|
| `scripts/entities/skirmish/building_entity.gd` | `get_visual_base_scale()` and `get_visual_rest_scale()` now always return `Vector3.ONE` (kept for animator/binder API compatibility). `CONSTRUCTION_MIN_SCALE` kept as `1.0`. `_update_construction_visual()` always writes `VisualRoot.scale = Vector3.ONE` and only drives `BuildingConstructionVisual.update_state(progress, constructed)` + aura refresh. Removed `_content_scale`, `_sync_content_counter_scale()`, `_apply_content_scale()` and the `_process()` hook (it existed only for counter-scaling). |
| `scripts/presentation/buildings/building_construction_visual.gd` | Doc-only update; stage thresholds and full-size 1:1 stage geometry unchanged (verified in rendered shots and tests). |
| `scripts/presentation/animation/procedural_animation_binder.gd` | `MIN_CONSTRUCTION_SCALE = 1.0`. `attach_to_building()` now also calls `animator.set_spawn_pop_enabled(false)`. `_sync_building()` keeps animator `scale_factor` neutral at `1.0`, records `META_CONSTRUCTED`, sets `BUILD` while unfinished and `IDLE` once constructed — never scales and never triggers a pop. |
| `scripts/presentation/animation/procedural_animator.gd` | New `_spawn_pop_enabled: bool = true` flag with `set_spawn_pop_enabled(enabled)` / `is_spawn_pop_enabled()`. `trigger_spawn_pop()` is a full no-op while disabled (no timer, no `spawn_pop_triggered`, no pose write); disabling clears any in-flight pop timer. Units/heroes keep the pop by default. |

### API contract

- `BuildingEntity.get_visual_base_scale()` / `get_visual_rest_scale()` —
  always `Vector3.ONE` at every construction progress and after completion.
- `BuildingEntity.get_visual_root().scale` — exactly `Vector3.ONE` from 0% to
  100%; child nodes (`Foundation`, `PrimaryModel`, `ConstructionVisual`) all stay
  at local scale `Vector3.ONE` (no counter-scale needed).
- `ProceduralAnimator.is_spawn_pop_enabled()` — default `true` (units/heroes);
  buildings attach with `false`.
- `ProceduralAnimationBinder.MIN_CONSTRUCTION_SCALE` — neutral `1.0`.
- `BuildingConstructionVisual` — unchanged stages/thresholds:
  `0.00–<0.33` pad_scaffold, `0.33–<0.66` walls_scaffold, `0.66–<1.00`
  shell_scaffold, `1.00` complete (visual hides, finished model shown).
- Upgrade visuals: `BuildingEntity.complete_upgrade()` rebuilds model/foundation/
  construction visual; construction visual stays hidden/complete, scale stays ONE
  (no growth effect in place upgrades).

## What stays unchanged

- Staged construction visuals (`pad_scaffold`, `walls_scaffold`,
  `shell_scaffold`, `complete`) including geometry budgets and fallback model.
- Building damage stages/burning/rubble, death topple, hit-recoil disabled
  contract, ambient animations, auras, selection indicator, grounding/foundation.
- Unit/hero/worker spawn pop (`trigger_spawn_pop` default enabled), stride, hit
  recoil and attack poses.
- Gameplay authority, build times, costs, health and `SkirmishWorld` — no shared
  gameplay/data files modified.

## Tests

Updated/added assertions (all headless, Godot 4.8.stable):

- `tests/integration/test_building_construction_stages.gd` — new
  `test_full_scale_construction_never_grows_and_stages_render_at_full_size`:
  samples progress `0.0, 0.1, 0.4, 0.75, 0.99` asserting exact
  `VisualRoot.scale == Vector3.ONE`, `get_visual_rest_scale() == ONE`,
  `get_visual_base_scale() == ONE`, `cv.scale == ONE`, `foundation.scale == ONE`,
  `model.scale == ONE`, `is_processing() == false`, expected stage index
  (pad→walls→shell), stage world scale 1, model hidden / CV visible; then
  completion at 100% keeps exact ONE, hides CV, shows finished model. Existing
  stage threshold, geometry and upgrade tests updated to full-scale contract.
- `tests/integration/test_building_entity_foundation.gd` —
  `test_construction_keeps_foundation_under_full_scale_visual_root`: 0% / 50% /
  completion root & rest & foundation scale stay ONE, foundation survives.
- `tests/integration/test_building_aura_visual.gd` — under-construction
  VisualRoot scale ONE at 0/40/85%, exact ONE after completion.
- `tests/integration/test_building_animations.gd` — unfinished site root scale
  exactly ONE; ambient animator never scales it.
- `tests/unit/test_procedural_animation_binder.gd` —
  `test_attach_to_building_construction_full_scale_no_pop_and_death` (no shrink
  at 0%, neutral scale at 0.1/0.4/0.75/0.99, `is_spawn_pop_enabled()` false,
  completion emits zero `spawn_pop_triggered`, pop timer 0, no overshoot, manual
  `trigger_spawn_pop()` no-op, damage still no recoil, death topple preserved);
  `test_attach_to_building_never_scales_root_and_neutralizes_legacy_squash`
  (legacy-squashed root normalized to ONE; progress never scales; completion no
  pop; detach restores ONE).
- `tests/unit/test_building_hit_recoil_disabled.gd` —
  `test_building_completion_has_no_pop_and_stays_full_scale_with_recoil_disabled`.
- `tests/integration/test_skirmish_animations.gd` — building section of
  `test_worker_gather_build_and_building_construction_animation` now asserts
  full-scale ONE at every progress tick, observes the `walls_scaffold` stage
  mid-build, no pop on completion, exact ONE afterwards + CV hidden/model
  visible. (Note: this test also contains the pre-existing worker hammer pose
  assertion owned by the walk-animation follow-up; see `unit_walk_animation.md`.)

### Observed results (2026-12-28)

- Targeted building suites (7 suites: `test_procedural_animation`,
  `test_procedural_animation_binder`, `test_building_hit_recoil_disabled`,
  `test_building_construction_stages`, `test_building_entity_foundation`,
  `test_building_animations`, `test_building_aura_visual`): **41 tests, 41
  passed, 0 failed**.
- `test_skirmish_animations.gd` building section compiles and its assertions
  were exercised up to the unrelated worker hammer pose assertion (fixed in the
  walk-animation work; see `unit_walk_animation.md` for final counts).
- Hygiene: `procedural_animator.gd` public one-line helpers were expanded to
  standard multi-line GDScript so the hygiene scanner parses them; file stays
  999 lines (budget 1000). `test_code_hygiene.gd` run last in the full queue.

## Rendered comparison (1600×900)

Script `/tmp/opencode/construction_capture.gd`, output
`/tmp/opencode/construction_visual/after/` (real `SkirmishMatch` →
`SkirmishWorld._spawn_building(..., false)`, `SkirmishAnimationController`
paused and advanced deterministically):

- `barracks_10.png` — 10%: full-size foundation pad + scaffold posts/rails/ladder
  (`stage=pad_scaffold`, root scale `(1,1,1)`, CV scale `(1,1,1)`).
- `barracks_50.png` — 50%: full-size partial walls with door opening under
  scaffold (`stage=walls_scaffold`).
- `barracks_90.png` — 90%: partial shell + top scaffold (`stage=shell_scaffold`).
- `barracks_100_complete.png` — completion: clean swap to the finished barracks,
  no scaffold, no scale overshoot (`pop=0.000`).
- `town_center_10/50/90/100_complete.png` — same stages on the larger town
  center footprint (stage geometry scales 1:1 with the footprint).

State log from the capture (after change): every state printed
`root_scale=(1.0, 1.0, 1.0) rest=(1.0, 1.0, 1.0) cv_scale=(1.0, 1.0, 1.0)
anim_scale_factor=1.000 pop=0.000`.

Pre-change state log from the same script on the old code (recorded before the
fix): `10% root_scale=(0.415, 0.415, 0.415) rest=(1.0, 0.415, 1.0)
cv_scale=(2.41, 2.41, 2.41)`; `50% root=(0.675) cv_scale=1.48`;
`90% root=(0.935) cv_scale=1.07`; `100% root=(1.066) pop=0.250`.

## Known limitations / notes

- The legacy squash/counter-scale code was removed rather than kept inert; any
  external code relying on `BuildingEntity._content_scale` or
  `_sync_content_counter_scale()` must not exist (grep confirmed only internal
  callers). The public `get_visual_base_scale()` / `get_visual_rest_scale()`
  methods and `CONSTRUCTION_MIN_SCALE` / `MIN_CONSTRUCTION_SCALE` constants are
  retained with neutral `1.0` values.
- Rendering a true "before" comparison now requires checking out the prior code;
  only the pre-change state log and the post-change rendered frames are stored.
- Concurrent unrelated failures observed during validation:
  `test_code_hygiene.gd` size-budget violation in
  `scripts/presentation/skirmish/skirmish_input_controller.gd` (1044 lines,
  owned by another agent) and transient parse errors in files being edited by
  other agents (`skirmish_livestock_input.gd`, terrain/mountains, routes); none
  are in files touched here.
