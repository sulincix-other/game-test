# Unit & Cavalry Walk Animations — Displacement-Driven Gait

Turkish request: **"atlıların yürüme animasyonunda ve diğer birimlerin yürüme
animasyonunda sıkıntıları gider."** (fix problems in the walking animation of
cavalry and other units).

Walk animation is now a presentation-only, displacement-driven gait shared by
all humanoid, mounted and quadruped units. Cavalry and other mounts use a
diagonal-pair trot with rider legs gripping the saddle; infantry/workers/heroes
swing their legs and arms; stride phase advances per metre actually travelled so
blocked or idle entities never walk in place, and walk speed scales the pose
smoothly.

## Root cause

1. **Humanoid leg boxes were not animated.** `CharacterModelFactory._add_legs()`
   created leg/boot `MeshInstance3D` boxes directly under the model root with
   no named leg pivot. `ProceduralAnimator._discover_limbs()` could only find
   the `ArmLeft`/`ArmRight` pivots, so MOVE mode wobbled arms and root bob while
   the legs stayed frozen. (The leg offsets computed in the animator had no
   node to write to.)
2. **Mounted models had no leg nodes at all.** Cavalry, scout, lancer, war
   hound, horse archer, knight, paladin, outrider/templar/cataphract/dragoon,
   stagrider and dune lancer built horse/stag/hound legs and rider legs as
   unnamed boxes under the model root. Only rider arms moved; the mount walked
   as a rigid statue and rider legs did not follow the saddle.
3. **Stride ignored real motion.** The legacy stride clock always advanced from
   `is_moving()`/task flags at a fixed rate. A unit whose movement was blocked,
   or an attacker still approaching its target, kept running in place.
4. **Attack pose started before reaching the target.** `SkirmishAnimationController`
   mapped any `attack` task straight to `ATTACK`, so an out-of-reach attacker
   swung its weapon while walking toward the target.

## Fix (presentation-only, no gameplay state touched)

| File | Change |
|---|---|
| `scripts/presentation/animation/unit_gait_rules.gd` (new) | Pure static gait math + `Tracker` inner class. Samples host horizontal displacement, rejects teleport spikes (`ref_speed * 2.2 * step`), measures smoothed speed over a 0.08 s window (rate 14, stop rate 16, epsilon 0.04), advances stride phase by `moved * TAU / cycle`, and applies humanoid / quadruped / rider-grip poses. Stride cycles: 4.0 m humanoid, 4.6 m quadruped; reference speed from host `get_move_speed()` / `get_effective_move_speed()` else 4.6 m/s. |
| `scripts/presentation/content/character_model_factory.gd` | `_add_legs()` now builds `LegLeft`/`LegRight` pivots at the hip carrying the same six boxes via `_box_on_pivot()` (rest world transforms/mesh counts/materials/AABB preserved). New `_rider_pivot()` (`RiderLegLeft/Right`) and `_quad_pivot()` (`QuadLegFL/FR/RL/RR`) helpers. Converted `_build_cavalry`, `_build_scout`, `_build_lancer` (horse + rider), `_build_war_hound` (four legs, greaves and claws follow their pivot). |
| `scripts/presentation/content/wave2_character_factory.gd` | `_add_heavy_horse` / `_add_light_horse` build four `QuadLeg*` pivots; `_add_rider_legs` builds `RiderLegLeft/Right` pivots (covers outrider, templar, cataphract, dragoon, dune lancer, stagrider). |
| `scripts/presentation/content/roster_character_factory.gd` | Horse pivots + rider pivots in `_build_horse_archer`, `_build_knight`, `_build_paladin`. |
| `scripts/presentation/content/nation_character_factory.gd` | Stag legs become `QuadLeg*` pivots in `_build_stagrider`; rider legs reuse `_add_rider_legs`. |
| `scripts/presentation/animation/procedural_animator.gd` | `EXTRA_SLOTS` (`quad_fl`, `quad_fr`, `quad_rl`, `quad_rr`, `rider_l`, `rider_r`) discovered via `UnitGaitRules.extra_slot_for_node_name`; all `_limbs` entries take part in `restore_base_pose`, `_apply_transforms` and `get_limb_slots`. New opt-in `_displacement_gait_enabled` flag with `Tracker`; `set_displacement_gait_enabled`, `is_displacement_gait_enabled`, `get_gait_speed_ratio`, `get_stride_phase`. In `advance()`, stride mode ticks the tracker (host parent, quad detection from limb slots) and advances phase from `phase_delta`; legacy constant-speed math stays intact when gait is disabled. `_pose_move()` delegates to `UnitGaitRules.apply_move_pose` when enabled; worker travel/carry receive the effective speed scale (`_gait.speed_ratio`). Humanoid leg discovery now only maps biped names (`LegL/R`, `LegLeft/Right`, `Leg_L/R`); siege braces such as `LegFrontLeft`/`LegBrace0` no longer masquerade as stride legs. |
| `scripts/presentation/animation/worker_work_animator.gd` | `_pose_travel` / `_pose_carry` speed clamp minimum lowered from 0.3 to 0.0 so blocked/idle worker travel poses fade cleanly to zero. |
| `scripts/presentation/animation/procedural_animation_binder.gd` | `attach_to_unit()` and `attach_to_hero()` call `animator.set_displacement_gait_enabled(true)`. Buildings keep gait disabled. `_sync_unit()` returns early for an `attack` task so the controller remains the single owner of MOVE-while-approaching vs ATTACK-in-reach instead of the binder downgrading an attack task to IDLE. |
| `scripts/presentation/animation/skirmish_animation_controller.gd` | `_desired_unit_mode()` now returns `ATTACK` for an `attack` task only when the target is inside weapon reach (same planar rule as the world: `get_attack_range() + target body radius`; radius from `get_footprint_radius()`, resource `get_selection_radius() * 0.5`, else 0.35). Out-of-reach attackers use `MOVE` while approaching; missing world/target info falls back to `ATTACK` so the strike pose still plays. |

### Gait contract

- **Phase follows distance:** `phase += moved_metres * TAU / cycle`. A unit at
  double speed advances phase twice as fast per second and its pose amplitude
  scales with smoothed `speed / effective_move_speed` (capped at 2.2).
- **Zero stride at idle/blocked:** when the mode is not stride-capable or the
  host does not displace, phase does not advance and smoothed speed decays to
  zero within ~0.3 s; `apply_move_pose` returns early below 0.002 amplitude, so
  there is no walk-in-place. Teleports/respawns above
  `reference_speed * 2.2 * step` are discarded.
- **Humanoid pose:** opposite leg swings (`LEG_SWING = 0.60`), counter-swinging
  arms scaled by `_move_swing_factors()` (`ARM_SWING = 0.52`), tool sway, step
  bob/lift (`HUMAN_BOB = 0.045`), forward lean, small side sway/roll and head
  dip. Amplitude blend starts at 0.25 speed ratio.
- **Quadruped pose:** diagonal trot pairs `FL+RR` vs `FR+RL`
  (`QUAD_SWING = 0.44`), quad bob/pitch/roll, mounted rider arms at 0.38 scale,
  damped tool sway.
- **Rider grip:** `RiderLegLeft/Right` keep a subtle counter-swing
  (`RIDER_SWING = 0.07`) and inward z grip (`RIDER_GRIP_Z = 0.075`) so rider
  legs stay clamped to the saddle. War hound has quad legs only.
- **Legless models:** ships (`NavalModelFactory`, `NavalExpansionFactory`) and
  siege engines (`catapult`, `ballista`, `trebuchet`, `battering_ram`,
  `scorpion`, `bombard`) have no stride slots and are skipped by
  `apply_move_pose`; they track speed but never bob, pitch or swing phantom
  legs while moving.
- **Unchanged modes:** idle, attack, hit recoil, death topple and spawn pop
  remain the existing animator poses. Detach restores all pivots (including the
  new quad/rider pivots) to their exact rest transforms. Frozen/culled updates
  and controller-only presentation authority are preserved: the controller
  never writes entity transforms, health, orders or resources.

## Tests

New/updated suites (headless, Godot 4.8.stable):

- `tests/unit/test_walk_animation.gd` (new, 4 tests) — tracker phase per metre,
  teleport discard, disallow/stop decay; humanoid speed-proportional amplitude,
  opposite leg/arm phase, lift/lean, blocked MOVE freeze/fade, idle reset;
  quadruped diagonal pairs, opposite phase, rider inward grip/counter-swing,
  damped rider arms; legless exclusion and legacy opt-in default.
- `tests/integration/test_cavalry_gait.gd` (new, 3 tests) — all 13 mounted
  factory models expose four `QuadLeg*` pivots and (except war hound) both
  `RiderLeg*` pivots; all non-mounted models with humanoid legs expose both
  `LegLeft`/`LegRight`; real bound models walked through the scene tree drive
  diagonal pairs, rider grip, leave host transforms untouched and restore rest
  poses on detach; ships/siege models never walk-bob.
- `tests/unit/test_procedural_animation_binder.gd` — hero/unit MOVE tests move
  the host, assert gait is enabled and that holding still decays stride to zero.
- `tests/integration/test_skirmish_animations.gd` — out-of-reach attack task
  asserts `MOVE` while approaching with real displacement stride, then `ATTACK`
  inside reach; worker hammer assertion now samples one full 0.62 s hammer
  cycle (windup behind shoulder and strike follow-through) instead of checking a
  single unlucky strike-phase sample.
- `tests/integration/test_skirmish_animations.gd` — (additional) the trained
  unit move test checks leg stride (`leg_l`), and the building construction test
  advances the real world until the worker reaches BUILD reach before sampling
  the hammer cycle.
- `tests/integration/test_skirmish_match_animations.gd` — the defender is now
  an enemy worker placed out of reach (3.0 m): the test asserts MOVE while
  approaching, ATTACK once inside reach, attack/hit pulses, then a real-combat
  kill (deterministic because the militia out-damages the worker).

## Rendered diagnostics (1600×900)

Script `/tmp/opencode/walk_anim_capture.gd`, output under
`/tmp/opencode/walk_anim/`:

- `before/<tag>/frame_00..05.png` — emulates the old arm-only wobble with all
  leg/rider pivots frozen at rest (`quad_fl=0.000` on every frame).
- `after/<tag>/frame_00..05.png` — real `ProceduralAnimationBinder` +
  displacement gait; logs show phase/ratio climbing with actual travel
  (e.g. lancer `ratio=0.393→0.521`, `quad_fl=0.056→0.229`; infantry
  `ratio=0.262→0.348`, `leg_l=0.039→0.198`; war hound `quad_fl=0.047→0.210`).
- `compare_<tag>.png` — top row before, bottom row after; tags: cavalry, scout,
  lancer, outrider, infantry, worker, hero, war_hound.
- `contact_before.png`, `contact_after.png` — all eight models × six frames.
- Logs: `/tmp/opencode/walk_anim_before.log`, `/tmp/opencode/walk_anim_after.log`.

Visual inspection (all eight compare sheets read): cavalry/scout/lancer/outrider
horse legs alternate diagonally with rider legs gripping the saddle;
infantry/worker/hero legs and arms alternate while moving; war hound paws show
the trot; before rows show rigid legs with arm-only wobble.

## Validation results (Godot 4.8.stable, headless, 2026-12-28)

Commands use the standard runner
(`SUITES="res://tests/..." Godot --headless --path /home/a/test/game --script
res://tests/run_suites.gd`); logs under `/tmp/opencode/final_*.log`.

- **Walk/animation/building-recoil batch — 61 tests, 61 passed, 0 failed
  (`EXIT=0`)**: `test_walk_animation` 4/4, `test_cavalry_gait` 3/3,
  `test_procedural_animation` 12/12, `test_procedural_animation_binder` 5/5,
  `test_animator_weapon_poses` 9/9, `test_worker_work_animator` 12/12,
  `test_unit_weapon_animations` 5/5, `test_skirmish_animations` 5/5,
  `test_skirmish_match_animations` 1/1, `test_building_hit_recoil_disabled`
  5/5.
- **Remaining animation/building/model batch — 76 tests, 70 passed, 6 failed**:
  passing suites: `test_building_animations` 1/1, `test_building_construction_stages`
  5/5, `test_building_damage_visual` 4/4, `test_sheep_animator` 13/13,
  `test_hand_attachment_rig` 8/8, `test_unit_variation` 7/7; partial:
  `test_building_ambient_animator` 10/11 and `test_skirmish_combat_tactics`
  6/7, `test_content_models` 16/20.
- **Unrelated concurrent failures (not caused by these presentation changes)**:
  - `test_building_ambient_animator::test_spec_table_covers_every_registry_building_id`
    — registry now exposes 40 buildings (4 new gates) while the spec table has 36.
  - `test_skirmish_combat_tactics::test_combat_options_contract_keeps_legacy_dicts`
    — expected 15 options, got 21 (concurrent combat-options expansion).
  - `test_content_models` — 4 failures: 121 vs 125 model-key counts (new gates),
    building footprint overhangs / table sizes, missing gate gallery exhibits,
    and tree root-flare / gate height dimension checks. No failure mentions
    character/quad/rider pivots, and every character key still builds.
  - `tools/run_content_validation.gd` — exit 1 with 7
    `registry_unregistered_file` errors for seven new `data/abilities/*.tres`
    files (concurrent ability work); 0 warnings, all other findings info.
- `tests/unit/test_code_hygiene.gd` was run **last**, after all code/test edits:
  **3/4 PASS** (`test_public_functions_are_fully_typed`,
  `test_scripts_are_discoverable_and_non_empty`, `test_scripts_have_no_debug_or_unfinished_markers`).
  `test_script_size_budget` fails only on three concurrent UI/menu scripts
  (`main_menu.gd` 1022, `help_content_builder.gd` 1199, `settings_overlay.gd`
  1352 lines); every animation/building factory file changed here is within
  budget (`procedural_animator.gd` 999, `unit_gait_rules.gd` 220,
  `procedural_animation_binder.gd` 486, `skirmish_animation_controller.gd` 917,
  `worker_work_animator.gd` 541, `building_entity.gd` 536; the two large model
  factories are grandfathered legacy scripts).

## Known limitations / notes

- Capture "before" frames emulate the previous contract (frozen leg boxes,
  legacy arm wobble) rather than checking out old code; no old factory source
  snapshot was retained. Real post-change frames and numeric logs are from the
  live binder/controller code.
- No git repository / no commit; all changes are working-tree only.
- The gait tracker reads host `global_position` in `advance()`. Code that
  deliberately teleports a host more than `ref_speed * 2.2 * step` per tick
  discards that step (by design, avoids stride kicks on respawn).
- `UnitGaitRules` calls the animator's internal `_add_*` offset helpers;
  these are presentation-internal and covered by tests.
