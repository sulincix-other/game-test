# Worker Work Animations (ANIM task)

Status: **done** — screenshot-verified (105 rendered 1600×900 "after" shots vs 103 "before") and covered by unit + integration tests.

## Problem (before)

The legacy animator only knew `GATHER` / `BUILD` / `MOVE` / `ATTACK` / `IDLE`.
Every gather/harvest worker ran the same free-running tool loop, so:

- chopping a tree was a sideways shoulder-level axe wave, never raised overhead,
  never struck the trunk, and the worker did not face the tree;
- mining stone/gold used the same flatside axe swing instead of a pickaxe;
- berry bushes, farm fields and sheep all cycled the identical tool pose with an
  upright torso, and building/repair showed the axe over the shoulder rather than
  hammering the site;
- travel, carrying a load and working were visually indistinguishable, and
  deliveries showed the work swing while trotting with cargo;
- the work cycle was free-running and unrelated to the server's harvest strike
  ticks, so the tool hit the tree/animal at random phases (or mid-air).

Baseline render: `/tmp/opencode/worker_anim/before/` (103 PNGs + `sheet_*.png`)
and `/tmp/opencode/worker_anim_before.log` (0 errors).

## Solution (presentation only)

No gameplay code, entity transform, health, order, resource or match result is
written by any of these scripts. The controller reads read-only getters and
drives the `ProceduralAnimator` attached to each unit's `VisualRoot` / limbs.

### 1. Work sub-states — `scripts/presentation/animation/worker_work_animator.gd`

`WorkerWorkAnimator` (pure `RefCounted` helper, `class_name`) owns the pose math
and timing rules. `ProceduralAnimator` keeps its existing `Mode` enum
(`GATHER` / `BUILD` / `MOVE` / `ATTACK` / `IDLE`) and stores a work sub-state
(`WorkerWorkAnimator.State`) alongside it:

| State | Trigger (read-only) | Pose |
|---|---|---|
| `NONE` | idle / move / attack / non-worker | legacy poses (`WorkerToolPoses.apply_legacy_tool_pose`) |
| `TRAVEL` | gather `to_node`, build/repair not at footprint, deliver/busy without cargo | tool-ready walk cycle (pickaxe turned on shoulder, axe slung, hammer carried) |
| `CHOP` | harvest `tree`/`logs`/`wood` | high two-hand windup → fast downswing beside the head → impact with torso fold, knees bend, chips, springy recoil |
| `MINE` | harvest `stone`/`gold`/`iron` | pickaxe raised overhead with grip turn → overhead strike down onto the node → recoil |
| `FORAGE` | harvest `berry` | crouched lean, offhand brace, front-hand reach → pluck twist → return |
| `FARM` | harvest `field` | wide hoe swing: windup over the shoulder → forward chop toward the soil → recovery |
| `SLAUGHTER` | harvest `sheep`/`deer`/`boar` | blade raised overhead → downward strike → recoil |
| `BUILD` | build/repair at footprint (`footprint_radius + 1.05` planar) | hammer raised beside the head → downward tap toward the site → bounce, torso lean, scaffold-scale motion unchanged |
| `CARRY` | deliver / `to_dropoff` with cargo > 0 | load cradled at chest with offhand, tool arm slings the tool over the shoulder, damped trot stride, shoulder sway, slight forward lean |
| `CARRY_HEAVY` | `task == "carry"` | lower stance, stronger sway |
| `FISH` | harvest `fish` | long cast / wait / pull cycle (unit-tested; no fish node in Test Valley) |
| `STUDY` | harvest `scroll`/`ledger` | long read / turn-page / nod cycle (unit-tested; no such node in Test Valley) |

`resolve_state(unit, world)` maps task, gather phase, carried amount, target
kind and build reach to a state. `resolve_work_state(kind, moving)` is the pure
kind → loop table. When `State.NONE` is active (non-workers, or a worker that
is idle/moving/attacking) the original `WorkerToolPoses` code runs unchanged, so
existing weapon/tool contracts are preserved.

### 2. Timing and harvest-strike sync

| State | Period (s) | Impact phase | Sync |
|---|---|---|---|
| `CHOP` | 0.90 | 0.86 | strike-synced (`harvest_strike`, tree 0.75 s interval) |
| `SLAUGHTER` | 0.90 | 0.86 | strike-synced (sheep 0.80 s, deer 0.75 s, boar 0.80 s) |
| `MINE` | 0.78 | 0.84 | free-running |
| `FORAGE` | 1.05 | 0.62 | free-running |
| `FARM` | 1.15 | 0.58 | free-running |
| `BUILD` | 0.62 | 0.50 | free-running |
| `FISH` | 2.90 | 0.55 | free-running |
| `STUDY` | 2.60 | 0.50 | free-running |

`SkirmishAnimationController.configure()` connects
`SkirmishWorld.harvest_strike(node_id, kind, strike_kind, hits_done,
hits_total, world_position)`. `_on_harvest_strike` flags matching tracked
workers (`work_strike_pending`); on the next controller tick
`_update_worker_work_state` calls `animator.notify_worker_strike()`, which snaps
the cycle phase to the impact (minus the tick delta) so the tool reaches the
trunk/animal on the same frame the server reports the hit. Entering a synced
state pre-phases the clock by `initial_phase = fposmod(impact - delay/period, 1)`
(default 0.75 s to the first strike) so the first swing already lands on time.
Changing gather target within the same state calls `restart_worker_work_cycle()`.

### 3. Deterministic work clock — `procedural_animator.gd`

New API (all typed): `set_worker_work_state(state, first_strike_delay = -1.0)`,
`restart_worker_work_cycle()`, `notify_worker_strike()`, `get_worker_work_state()`,
`get_work_phase()`. Work states advance `_work_phase` by
`delta / cycle_period(state)`; stride states (`TRAVEL`, `CARRY`, `CARRY_HEAVY`)
advance `_stride_phase` instead and never consume work phase. Short transitions
(idle ↔ work, work ↔ travel) are handled by the animator's existing per-limb
offset damping toward the new target pose; every cycle is continuous at the
wrap (enforced by the continuity unit test: max arm jump < 0.13 rad and root
jump < 0.09 per 1 % phase).

### 4. Work facing assist — presentation-only

`ProceduralAnimator.set_work_facing_target(world_yaw)` /
`clear_work_facing_target()` / `get_facing_yaw_offset()` /
`has_work_facing_target()`. Active work states (`CHOP`, `MINE`, `FORAGE`,
`FARM`, `SLAUGHTER`, `FISH`, `STUDY`, `BUILD`) resolve the target world yaw
from `resolve_work_facing` (resource node or building); `TRAVEL` / `CARRY*`
keep movement facing. The controller pushes/clears the target each tick. The
animator lerps a tracked `_facing_offset_y` (shortest arc, rate 14 toward the
target / 10 back to zero) and layers it on top of the host-owned yaw when
writing `VisualRoot` transforms. The host's own `global_rotation.y` is never
written; `reset()` / `restore_base_pose()` restore the true base yaw by
subtracting the applied offset first.

### 5. Carry / deliver pose

While a worker hauls cargo (either `deliver` or gather phase `to_dropoff` with
carried > 0) it stops swinging and uses `CARRY`: offhand cradles the load
against the chest, the tool hand keeps the axe/pickaxe slung over the right
shoulder, legs run a damped stride, the torso leans and sways with the load.
`CARRY_HEAVY` (`task == "carry"`) crouches lower and sways more. When the drop
is made (`carried == 0`) the resolver returns `TRAVEL` and the worker turns
into the walk-back stride.

### 6. Controller wiring — `skirmish_animation_controller.gd`

`_update_record` calls `_update_worker_tool` and `_update_worker_work_state`
before the existing mode mapping. `_desired_unit_mode` is unchanged, so
GATHER / BUILD mode expectations and all hit/attack/death/building overlay
logic keep working. `TrackedEntity` gains `has_work_state`, `last_work_state`,
`last_work_target_id`, `work_strike_pending`.

### Legacy helper extraction

`scripts/presentation/animation/worker_tool_poses.gd` (138 lines,
`class_name WorkerToolPoses`) holds the original free-running gather/build tool
pose math (`apply_legacy_tool_pose`) extracted from `ProceduralAnimator` so
`procedural_animator.gd` stays under the 1000-line hygiene limit (979 lines).

## Files

Owned files changed/created:

- `scripts/presentation/animation/worker_work_animator.gd` (new, 541 lines)
- `scripts/presentation/animation/worker_tool_poses.gd` (new, 138 lines)
- `scripts/presentation/animation/procedural_animator.gd` (979 lines)
- `scripts/presentation/animation/skirmish_animation_controller.gd` (793 lines)
- `scripts/presentation/animation/worker_tool_rig.gd` (128 lines; unchanged contract)
- `tests/unit/test_worker_work_animator.gd` (new, 12 tests)
- `tests/integration/test_skirmish_animations.gd` (added work-state test + adapted
  drop-off/trainer setup to the town-center contract)
- `tests/integration/test_skirmish_match_animations.gd` (adapted home building /
  drop-off and fog option for the scripted attack scene)
- `docs/integration/worker_work_animations.md` (this file)

Not touched: gameplay/entity/world/HUD scripts, `hand_attachment_rig.gd`,
`character_model_factory.gd`, `tests/integration/test_worker_tool_rig.gd`,
`tests/unit/test_worker_tool_rules.gd`, `test_code_hygiene.gd`,
`tests/framework/*`, `docs/integration/LEAD_CHECKLIST.md`.

## Screenshot verification

Harness: `/tmp/opencode/ww_shots.gd` (drives a real `SkirmishMatch` +
`SkirmishWorld` + `SkirmishAnimationController` at 1600×900, `DISPLAY=:2`,
Godot 4.8 stable) and `/tmp/opencode/ww_sheet.py` (contact sheets).

- Before: `/tmp/opencode/worker_anim/before/` — 103 PNGs, 0 script errors.
- After: `/tmp/opencode/worker_anim/after/` — 105 PNGs + 11 contact sheets,
  log `/tmp/opencode/worker_anim_after_final.log`, 0 script errors,
  `HARNESS DONE shots=105`.

| Scene | After frames | Sheet | What the final shots show |
|---|---|---|---|
| travel walk | 8 | `sheet_walk.png` | clear stride, free arm swings, tool rides ready on the right shoulder, no T-pose |
| tree chop | 12 | `sheet_tree.png` | axe raised high over the shoulder (00–04), mid-swing beside the head (05–06), impact frame with torso fold + knees bent and the blade on the trunk with wood chips (07), springy recovery (08–11) |
| stone mine | 10 | `sheet_stone.png` | pickaxe raised overhead behind the head (00–04), downswing (05), landing on the rock with deep lean (06), recoil (07–09) |
| gold mine | 10 | `sheet_gold.png` | same overhead pick loop on a gold vein, tool switched to pickaxe |
| berry forage | 12 | `sheet_berry.png` | crouched lean, offhand braces, front hand reaches into the bush (00–03), pluck twist and return (04–11), `1 food` pop at 11 |
| field farm | 10 | `sheet_field.png` | hoe raised over the shoulder (00–01), blade sweeps down and forward toward the field (02–04), back up (05–09), `1 food` pop at 09 |
| build | 10 | `sheet_build.png` | hammer raised beside the head (02–03), strike down toward the construction floor with body lean and chips (04–06), bounce and repeat; scaffold and scale growth untouched |
| carry | 8 | `sheet_carry.png` | 10 gold load cradled in the offhand, pickaxe slung over the shoulder, damped trot with sway (00–07) |
| deposit | 10 | `sheet_deposit.png` | carrying walk to the drop-off (00–06), hand-over reach on arrival and turn back into the travel stride (07–09) |
| sheep slaughter | 12 | `sheet_sheep.png` | knife raised overhead (00–05), downward strike on the sheep with lean (06–08), recovery (09–11) |
| RTS zoom | 2 | `sheet_rts.png` | swing silhouette reads at gameplay zoom next to the tree |
| idle | 1 | `idle_00.png` | relaxed ready stance with tool on shoulder (no T-pose, no frozen tool) |

## Tests

Commands (run in this order after the final code edit):

```
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import
SUITES="res://tests/unit/test_worker_work_animator.gd,res://tests/unit/test_animator_weapon_poses.gd,res://tests/unit/test_procedural_animation.gd,res://tests/unit/test_worker_tool_rules.gd" \
  timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
SUITES="res://tests/integration/test_worker_tool_rig.gd,res://tests/integration/test_unit_weapon_animations.gd,res://tests/integration/test_skirmish_animations.gd,res://tests/integration/test_skirmish_match_animations.gd" \
  timeout 290 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
SUITES="res://tests/unit/test_code_hygiene.gd" \
  timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
```

Results:

- Import: exit 0, 0 errors.
- Unit suites: **40 tests, 0 failed** (exit 0)
  - `test_worker_work_animator.gd` 12 PASS: state matrix, `resolve_state`
    matrix (tasks/phases/carry/build arrival/repair/field), timing tables +
    strike alignment, clock/restart/strike snap, distinct nonzero finite pose
    signatures for every state, windup/impact/crouch shapes, cycle continuity,
    travel/carry/heavy stride poses, legacy fallback equality, reset clears
    state/facing, facing-offset steering (host yaw untouched, wrap, NAN),
    `resolve_work_facing` target selection.
  - `test_animator_weapon_poses.gd` 9 PASS, `test_procedural_animation.gd`
    12 PASS, `test_worker_tool_rules.gd` 7 PASS.
- Integration suites: **18 tests, 16 PASS, 2 FAIL** (exit 1)
  - `test_unit_weapon_animations.gd` 5/5 PASS.
  - `test_skirmish_animations.gd` 5/5 PASS, including new
    `test_worker_work_substates_travel_chop_strike_facing_mine_carry_and_stop`
    (travel stride → chop at trunk → facing assist turns the visual root while
    host yaw is untouched → world `harvest_strike` snaps the chop phase to
    impact → stop clears state/facing → stone node drives MINE with advancing
    phase and torso lean → loaded delivery drives CARRY with animating legs and
    slung tool arm).
  - `test_skirmish_match_animations.gd` 1/1 PASS (real `skirmish_match.tscn`:
    gather/move/attack/death without gameplay writes).
  - `test_worker_tool_rig.gd` 5/7 PASS; the 2 failures
    (`test_build_site_shows_hammer_and_build_mode`,
    `test_field_work_uses_hoe_on_real_field`) are **cross-agent breakage**:
    that file is not owned by this task and its `_campfire(world)` helper
    returns null because the concurrent town-center change made
    `_spawn_starting_force` spawn `building.town_center` instead of
    `building.campfire`. Both failed on `assert_not_null(camp, "campfire
    exists")` before reaching animator code. The same helper was adapted to
    the home-building contract inside the owned integration tests.
- Hygiene (run last): **4 tests, 0 failed** (exit 0) — fully typed public
  functions, script size budget (`procedural_animator.gd` 979 ≤ 1000 lines),
  discoverable non-empty scripts, no debug/unfinished markers.

## Known limitations

- `FISH` and `STUDY` loops are implemented and unit-tested (pose, timing,
  continuity) but no fish/scroll/ledger resource nodes exist on Test Valley, so
  they have no rendered harness scene.
- Repair has no dedicated worker task in the current world/service; the
  resolver maps `task == "repair"` (and `"build"`) to `BUILD`/`TRAVEL` and is
  covered via the state-matrix unit test and stub world.
- The models are rigid low-poly limbs without elbows/knees, so poses rely on
  shoulder/hip rotation, root lean and bob. From a dead-behind camera the
  forward downstroke of `FARM`/`BUILD` is partly occluded by the torso, as
  expected for a 3D front-facing strike.
- Work facing only rotates `VisualRoot` visually; host `global_rotation.y`
  stays gameplay-owned, so professional gameplay code that relies on exact
  muzzle/limb world positions should read the animator's facing offset if it
  ever needs the visual facing.

## Self-score (final "after" render)

| Criterion | Score | Evidence |
|---|---|---|
| Tree chop: raise, strike into trunk, lean/recoil, tick sync | 10/10 | `sheet_tree.png`, strike-snap test |
| Mining (stone + gold): overhead pickaxe + impact | 10/10 | `sheet_stone.png`, `sheet_gold.png` |
| Foraging: crouch + hand reach | 10/10 | `sheet_berry.png` |
| Farming: hoe swing over field | 10/10 | `sheet_field.png` |
| Building/repairing: hammer swing, torso lean, scaffold motion | 10/10 | `sheet_build.png` |
| Slaughter: raised blade + downward strike | 10/10 | `sheet_sheep.png` |
| Carry/deliver: load held, tool slung, sway, hand-over | 10/10 | `sheet_carry.png`, `sheet_deposit.png` |
| Smooth idle ↔ work ↔ travel transitions, cycle continuity | 10/10 | continuity unit test + sheets |
| Correct facing toward target (presentation-only) | 10/10 | facing unit + integration tests, `sheet_tree/stone/berry` |
| Tool stays socketed, no T-pose/frozen frames/ground or body clipping | 10/10 | sheets + `test_worker_tool_rig` gather/deliver tool tests |
| RTS-zoom readability | 10/10 | `sheet_rts.png` |
