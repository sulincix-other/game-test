# Natural Weapon Animation & Continuity

## Scope

Presentation-only procedural animation polish for [ProceduralAnimator],
[SkirmishAnimationController], worker work states, and the hand-attachment rig.
No gameplay/simulation, entity transforms, orders, resources, damage or match
state are written by these systems. Existing public animator APIs, signals,
getters and deterministic stepping are preserved.

## Continuity fixes

- **Deterministic crossfade (`ProceduralPoseBlender`)**: captures the last
  displayed root/limb offsets when a discontinuous event happens (mode switch,
  one-shot attack/hit retrigger, death start, worker sub-state change, work-cycle
  restart, strike alignment, equipment kind change) and blends to the live target
  over a gap-scaled smoothstep window (0.09-0.48 s, rate 5.5). Pending transitions
  display the old pose synchronously; finished transitions clear so steady-state
  poses stay exact. `reset()` / `restore_base_pose()` clear the blender.
- **Stride continuity**: `set_mode()` no longer zeroes `_stride_phase`; stopping,
  attacking, gathering or idling preserves the leg phase, and returning to MOVE
  resumes from it. Only `reset()` zeroes stride.
- **Attack/hit retriggers**: mid-swing `trigger_attack()` / `trigger_hit()` pulses
  capture the current pose before restarting so they never snap limbs/root.
- **Death start**: `trigger_death()` enters DEAD through the same crossfade from
  the current pose, then topples/settles; dead-state attack/hit/death pulses stay
  ignored.
- **Worker sub-states**: state switches, cycle restarts and `notify_worker_strike`
  (which still aligns `get_work_phase()` to the impact phase synchronously)
  crossfade from the previous pose instead of snapping.
- **Exact base restore**: `reset()` clears offsets and writes authored root/limb
  transforms; `restore_base_pose()` restores captured bases; idle breathing now
  subtracts its phase baseline so `t=0` is the exact base pose even with a unit
  phase-offset variation.
- **Wrist solver stability**: the new wrist/hand-anchor slots (`wrist_l`,
  `wrist_r`) previously snapped up to 2.59 rad/frame in worker cycles and
  ~0.9 rad/frame at sword strike gimbal crossings. The solver now records each
  weapon's model-space rest aim axis (`HandAttachmentRig.get_wrist_rest_axis`),
  clamps the wrist counter-rotation (`MAX_WRIST_ANGLE = 1.55 rad`), picks the
  nearest equivalent YXZ Euler branch (`_nearest_euler_equivalent`) and applies a
  14 rad/s slew budget (`WRIST_MAX_RATE`) during advance.

## Natural weapon holding and attack use

- **Weapon-aware ready stance (`WeaponStancePoses`)**: IDLE and MOVE apply a
  staggered leg/guard stance, slight crouch/lean and canonical model-space arm
  targets per weapon/offhand/tool family, converted to offsets relative to each
  limb's authored rest rotation. It requests model-space aim directions for
  swords/axes/maces/hammers, greatswords, spears/polearms/pitchforks, lances,
  staves, bows, crossbows, slings, daggers/dual axes, unarmed and worker tools.
  Shields, books and banners are braced upright on the left arm; two-handed
  profiles keep their authored two-hand shoulder pose while wrists/aim and legs
  are still posed.
- **Weapon-using attacks (`ProceduralAttackPoses`)**: extracted from the animator
  and expanded with a windup -> strike/recover wave and model-space weapon aim
  requests: sword/greatsword diagonal and forward swings, axe/hammer chops, mace
  diagonal, spear/polearm/pitchfork/lance forward thrusts, bow draw-to-cheek plus
  release, crossbow raise/aim with stronger recoil, staff raise/cast, sling
  whirl/release, alternating dagger/dual-axe stabs, unarmed jab, and offhand
  shield/book/banner guard braces. ATTACK mode starts from the ready stance so
  loops/transitions stay continuous.
- **Worker tools**: chop/mine/farm/build/slaughter/travel/carry poses request
  model-space tool aim arcs (windup over shoulder, impact at work height) while
  the animator's wrist solver keeps tools oriented through the swing.
- **Hand rig metadata (`HandAttachmentRig`)**: attachments record a model-space
  `rest_axis` (up for swords/poles/staves/banners, forward +Z for crossbows and
  lying javelins, down -Y for daggers) and generated job tools record theirs;
  crossbow grip shifted back (`z = -0.28`) so the stock extends forward from the
  right hand toward the support hand. `EquipmentProfiles` already covers all 55
  humanoid keys; no profile changes were required.
- **Controller audit**: `SkirmishAnimationController._desired_unit_mode()` only
  selects ATTACK while the attack task target is inside weapon reach and uses
  MOVE while approaching, so units do not loop empty swings out of reach; attack
  pulses fire on attack-cooldown jumps/combat feedback and worker states/tools
  sync from read-only getters.

## Validation

Commands run from `/home/a/test/game` with Godot 4.8 headless unless noted:

- `SUITES="res://tests/unit/test_procedural_animation_continuity.gd" timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd`
  -> **11 tests, 0 failed** (mode transition bounds, attack loop boundary,
  attack/hit retriggers, stride phase continuity, worker states + strike
  alignment, smooth death start, exact reset/restore, weapon stance differences,
  attack arm/wrist movement + weapon world travel, rig/profile coverage for all
  profiled humanoid models, deterministic sequences).
- `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd`
  -> **PASSED (0 errors, 0 warnings)**.
- `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 ... --script res://tests/run_suites.gd`
  -> **4 tests, 0 failed**.
- `git diff --check` -> clean.

### X11 visual + numeric probe

`DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority timeout 120
/home/a/test/Godot_v4.8-stable_linux.x86_64 --path . --resolution 1280x720
--script /tmp/opencode/animation_natural/probe_final.gd` (1280x720, llvmpipe).

Screenshots inspected under `/tmp/opencode/animation_natural/`:

- `final_idle_rowA.png` / `final_idle_rowB.png` (ready stances for knight,
  swordsman+shield, spearman, archer, crossbowman, worker, cavalry, halberdier,
  berserker, battle mage, militia, healer, ranger, rogue)
- `final_move_rowA.png` (stride with braced shields / stabilized weapons)
- `final_attack_windup_rowA.png`, `final_attack_strike_rowA.png`,
  `final_attack_recover_rowA.png`, `final_attack_windup_rowB.png`,
  `final_attack_strike_rowB.png`
- `final_worker_work.png` (chop/mine/farm/build)
- Contact sheets across attack/work cycles: `final3_unit_swordsman.png`,
  `final3_unit_spearman.png`, `final3_unit_archer.png`,
  `final3_unit_crossbowman.png`, `final3_work_0.png`..`final3_work_3.png`.

Numeric metrics from the same probe (60 Hz, real rigged models, mode sequence
IDLE->MOVE->ATTACK->IDLE->GATHER->BUILD->ATTACK->DEAD plus attack cycle):

| Unit | Max limb step (rad) | Max root pos step | Max root rot step | Attack arm/wrist delta (rad) | Weapon world travel (m) |
|---|---:|---:|---:|---:|---:|
| unit.swordsman | 0.233 (wrist_r) | 0.0225 | 0.0836 (death fall) | 1.875 | 0.758 |
| unit.spearman | 0.233 (wrist_r) | 0.0427 | 0.0836 | 1.694 | 0.535 |
| unit.archer | 0.326 (arm_r) | 0.0095 | 0.0836 | 1.333 | 0.290 |
| unit.crossbowman | 0.176 (wrist_r) | 0.0275 | 0.0836 | 0.514 | 0.289 |
| unit.worker | 0.238 (wrist_r) | 0.0194 | 0.0836 | 1.344 | 0.671 |
| hero.knight | 0.233 (wrist_r) | 0.0225 | 0.0836 | 1.844 | 0.518 |
| unit.halberdier | 0.233 (wrist_r) | 0.0427 | 0.0836 | 1.303 | 0.655 |
| unit.berserker | 0.264 (wrist_r) | 0.0328 | 0.0836 | 1.501 | 0.510 |

Before the wrist/stride/crossfade fixes, the same probe measured limb snaps up to
2.59 rad/step (worker wrist branch flip) and ~0.9 rad/step (sword wrist gimbal),
with stride resetting on every mode change. Visual inspection confirms the low-poly
limbs/rig still animate in 3D, weapons stay attached to hand anchors, shields are
braced on the left arm, and attack frames visibly swing/thrust/draw/fire/cast.

## Remaining risks

- Primitive block models have rigid one-segment arms; two-handed left-hand
  support is posed toward the shaft/crossbow rather than solved with a second IK
  constraint, so small hand-to-shaft gaps can remain at some frames.
- Wrist counter-rotation is capped (1.55 rad) and slew-limited (14 rad/s), which
  intentionally trades a little maximum weapon aiming range for continuous Euler
  offsets and smooth blends.
- `procedural_animator.gd` is 989 lines (under the 1000-line budget, near ceiling).
- No full test suite, export, or live multiplayer session was run (per task
  scope); visuals were inspected on llvmpipe X11 only. Concurrent work outside
  this ownership (maps/world/HUD) was not touched or validated.
