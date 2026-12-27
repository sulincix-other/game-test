# Warhorse mount animation (HERO-CAM)

Date: 2026-12-28 (session 01:20–01:50). Owner: HERO-CAM.
Scope: client-side presentation of the mounted hero. Replaces the previously
static `MountHorse` with a jointed pivot rig and procedural idle / gait /
turn / mount transitions. Gameplay truth (mount toggle, speed multiplier,
cooldowns, death/recall) stays in `HeroSkillService` / `skirmish_world.gd`;
nothing here reads or mutates gameplay state.

## Files

| File | Role |
|---|---|
| `scripts/presentation/heroes/hero_mount_animator.gd` (new, 491 lines) | `class_name HeroMountAnimator extends RefCounted`. Binds named horse pivots, owns a `UnitGaitRules.Tracker`, poses idle / walk / trot / canter / gallop, turn lean and mount/dismount settles. Pure deterministic `advance(delta, host_position, host_yaw, allow_motion, reference_speed)`. |
| `scripts/presentation/heroes/hero_mount_presenter.gd` (modified, 399 lines) | `build_horse_model()` now emits joint pivots (still 51 `PlaceholderPalette` meshes, same silhouette/colours/team tint). One animator per mounted player; `_process` calls `advance(delta)`; `advance(delta)` / `set_auto_process(enabled)` / `get_animator(player_id)` exposed for tests and pause wiring. |
| `tests/unit/test_hero_mount_animator.gd` (new) | 6 headless unit tests for idle, stride/pairs, tiers, turn lean, transitions, dead/NaN/missing-pivot safety. |
| `tests/integration/test_hero_mount_animation.gd` (new) | 3 integration tests in the real `skirmish_match.tscn`: RTS idle + gait + stop, hero-mode gallop + turn lean + return to RTS, dismount/death/recall cleanup. |

## Pivot model

`HeroMountPresenter.build_horse_model()` builds `WarhorseModel -> Body` (all
pivots rest at zero rotation; `Body` position `(0, 0, 0)`):

| Pivot | Rest origin | Children / purpose |
|---|---|---|
| `Body` | `(0, 0, 0)` | Barrel, caparison, barding, saddle, pommel/cantle, bedroll, straps, `NeckHead`, `TailPivot`, `QuadLeg*`, `RiderLegLeft/Right`. Carries bob, pitch, roll/lean, turn lean and breathing scale. |
| `NeckHead` | `(0, 1.42, 0.42)` | Neck, head, muzzle, mane, eyes, nostrils, reins and `EarL` / `EarR`. |
| `EarL` / `EarR` | on the head | Ear prisms; idle twitch and high-speed pin-back. |
| `TailPivot` | `(0, 1.28, -0.72)` | Tail box hanging down/back; idle sway and speed streaming. |
| `QuadLegFL/FR/RL/RR` | shoulder/hip, top of each leg (`x = ∓0.20`, `y = 0.84`, `z = +0.52` front / `-0.52` rear) | Upper leg, lower leg and hoof boxes (3 meshes each), rotated in X around the shoulder/hip. |
| `RiderLegLeft/Right` | hip astride the barrel (`x = ∓0.40`, `y = 1.36`) | Gripping thigh + boot; flex slightly with stride/grip. The rider root above remains lifted by `SEAT_LIFT = 0.85 m` and is not otherwise touched. |

51 meshes total (previous 47 + 4 gripping-leg meshes). The horse is still
parented under the hero `VisualRoot` as `MountHorse`; rider lift/restore,
dedupe, stale-horse cleanup, team recolour and `SYNC_INTERVAL = 0.25 s` poll
are unchanged.

## Gait model (`HeroMountAnimator`)

- Motion sampling: `UnitGaitRules.Tracker.tick(position, step, reference_speed,
  QUAD_STRIDE_CYCLE_METERS, allow_motion)`.
  - Stride phase advances `TAU` per `4.6 m` of actual horizontal displacement.
    Zero displacement adds zero phase (legs stay at rest); a single-tick
    teleport is discarded by the tracker.
  - Speed is smoothed horizontal speed; `reference_speed` is the mounted
    hero's `get_move_speed()` (`base 5.6 × 1.45 mount = 8.12 m/s` for
    Aurelith). `speed_ratio = speed / reference_speed`.
  - Delta is capped at `MAX_DELTA = 0.25 s`; non-finite delta/position/yaw
    are ignored/sanitised and every pivot transform is checked finite after
    each step.
- Gait tiers by `speed_ratio` (plus `speed < 0.12 m/s` or `ratio < 0.03` ->
  idle): `walk < 0.45`, `trot < 0.85`, `canter < 1.18`, `gallop >= 1.18`.
  Normal mounted movement (`ratio ~1.0`) is **canter**; holding sprint
  (`SkirmishHeroRules.HERO_SPRINT_MULTIPLIER = 1.35`) is **gallop**. Walk and
  trot are reached while accelerating from rest, decelerating, or at reduced
  displacement (e.g. 0.5–0.75× input cadence).
- Anchor curves sampled over ratios `[0.0, 0.28, 0.65, 1.0, 1.35]`:
  leg swing `[0, 0.30, 0.48, 0.64, 0.84] rad`, body bob `[0, .018, .032,
  .048, .064] m`, body pitch `[0, .010, .018, .026, .038] rad`, body roll,
  neck bob/stretch, tail stream, rider grip and ear pin-back.
- Legs: diagonal pairs `FL + RR` share a phase and `FR + RL` oppose it
  (`FL = RR = A·sin φ`, `FR = RL = -A·sin φ`). Above ratio ~1.02 the rear
  pair lags up to `0.42 rad` at gallop for a 4-beat feel; front pair stays
  opposed. Body bob is double-beat `0.5 - 0.5·cos 2φ`; neck/head counter-bob
  against the body; tail sways with the stride and streams back with speed.
- Idle: body X-scale breathing (`3.4 s` period, `1.4 %`, ±`0.008 m` bob),
  graze-like neck nod (`4.4 s`, `0.075 rad`) + slow head sway (`0.10 rad`),
  tail sway (`0.30 rad` at `2.4 rad/s`), alternating ear twitch (`5.3 s`
  period, `0.22 s`, `0.26 rad`), occasional shoulder shift (`7.1 s` period)
  and gripping rider-leg flex in phase with the stride.
- Turn lean: yaw rate from host yaw delta per step (clamped ±8 rad/s, snapped
  yaw jumps ignored while slow) maps to body roll `rate × 0.035` clamped
  ±0.16 rad, weighted by movement (`ratio × 2.2` clamped 0..1), smoothed at
  9/s. Turning on the spot does not lean; stopping relaxes lean to zero.
- Mount/dismount: `play_mount_transition()` = 0.25 s rear/hop/land settle
  (first 45 % lift `0.12 m` + rear pitch `0.32 rad` + front tuck `0.62 rad` +
  rear gather `0.26 rad`, then landing dip `0.035 m`); `play_dismount_transition()`
  = 0.20 s gather/dip (`0.045 m`). Envelope `sin(t·π)` blends back to the
  exact rest transforms; idle starts immediately when the envelope ends.
- Stop/death: `allow_motion = false` (or zero displacement) decays tracker
  speed to zero; posture relaxes to idle; when settled all four leg pivots
  are back at rest (`< 0.03 rad` within 1 s).

## Presenter integration

- `_mount_player` creates one `HeroMountAnimator`, binds it to the new horse
  with `hero.get_move_speed()`, starts the mount transition and stores it in
  `_animators[player_id]`.
- `_process(delta)` -> `advance(delta)` advances every mounted animator with
  the hero's live `global_position`, `rotation.y`, `is_alive()` and mounted
  move speed; it also keeps the existing `0.25 s` sync poll.
- Dismount, hero death, hero spawn/recall (`hero_spawned`), stale-horse
  cleanup, `clear_all()` and `detach()` erase the animator; the horse node is
  detached/`queue_free()` as before. Unmounted players never get an animator.
- Missing pivot nodes are skipped safely (a bare `Node3D` binds and advances
  without error); `get_pivot(key)` / `has_pivot(key)` expose nodes for tests.
- No `skirmish_world.gd`, `skirmish_match.gd`, data or animation-controller
  files were modified.

## Validation

Commands (Godot 4.8 stable, `/home/a/test/Godot_v4.8-stable_linux.x86_64`):

- `--headless --import`: exit 0, no parse errors.
- Targeted headless batch via `/tmp/opencode/run_suite.gd`:
  **66 tests, 0 failed**:
  - `tests/unit/test_hero_mount_animator.gd`: **6/6 PASS**
    (`test_idle_animates_tail_head_breath_and_ears_deterministically`,
    `test_stride_follows_displacement_and_diagonal_leg_pairs_oppose`,
    `test_gait_tiers_scale_amplitude_and_gallop_exceeds_walk`,
    `test_turn_lean_banks_into_yaw_changes_only_while_moving`,
    `test_mount_and_dismount_transitions_complete_and_restore_rest`,
    `test_dead_host_nan_and_missing_pivots_are_safe`).
  - `tests/integration/test_hero_mount_animation.gd`: **3/3 PASS**
    (`test_mounted_hero_animates_in_rts_view_and_stops_at_rest`,
    `test_mounted_gallop_and_turn_lean_in_hero_mode_view`,
    `test_dismount_and_death_remove_horse_and_stop_animation`).
  - `tests/integration/test_hero_skills_presentation.gd`: **5/5 PASS**.
  - `tests/integration/test_hero_mode.gd`: **10/10 PASS**.
  - `tests/integration/test_hero_camera.gd`: **8/8 PASS**.
  - `tests/integration/test_hero_team_visuals.gd`: **1/1 PASS**.
  - `tests/unit/test_hero_skill_rules.gd`: **9/9 PASS**.
  - `tests/unit/test_content_validator.gd`: **24/24 PASS**.
- `tests/unit/test_code_hygiene.gd` (run last): **4/4 PASS**
  (`test_public_functions_are_fully_typed`, `test_script_size_budget`,
  `test_scripts_are_discoverable_and_non_empty`,
  `test_scripts_have_no_debug_or_unfinished_markers`).
- `tools/run_content_validation.gd`: **PASSED (0 error(s), 0 warning(s),
  16 info)** — 197 `.tres` files scanned, 8 registries / 153 entries. (An
  intermediate run flagged a concurrent map-agent
  `[map_point_outside_ground] data/maps/test_valley.tres` error; that agent
  fixed the resource and the final run is clean. No data resource was changed
  by this task.)

## Rendered evidence

1600×900, `DISPLAY=:2`, script `/tmp/opencode/hero_mount_anim_shot.gd`,
output `/tmp/opencode/hero_mount_anim/` (log `shot.log`):

| Shot | Content |
|---|---|
| `01_rts_idle_mounted.png` | RTS close-up idle: mounted hero in profile beside the Town Center, tail sway/nod pose, `Dismount 2.0s` / mounted chip not shown in RTS; log `SHOT_IDLE gait=idle tail_z=+0.199 neck_x=0.033`. |
| `02_hero_mode_mounted_idle.png` | Real hero-mode view (un-staged): hero on Warhorse from behind, skill bar `1 Dismount 2.0s`, hero card `Mounted · +45% speed`. |
| `03_trot_contact_sheet.png` | 2×2 1:1 crops (`trot_f0..3.png` are full 1600×900 frames): trot at ~6.0–6.5 m/s (ratio ~0.75), all four frames `gait=trot`, `leg_fl == leg_rr` (diagonal pair), `leg_fl` = -0.33 / +0.43 / +0.37 / -0.35 rad. |
| `04_gallop_contact_sheet.png` | 2×2 1:1 crops (`gallop_f0..3.png` full frames): sprint gallop at ~10.0–10.9 m/s (ratio ~1.29–1.35), all four `gait=gallop`; `leg_fl` = +0.81 / +0.01 / -0.83 / -0.13 rad, rear pair trailing (`leg_rr` != `leg_fl`), `body_y` bobbing +0.063 → +0.003 → +0.066 → +0.005 m. |

Evidence staging (no gameplay state changes): world physics disabled and
presenter auto-process off while stepping `advance(1/60)` deterministically;
RTS camera yaw rotated 180° to the valley side, widened test-only
`focus_bounds`, zoomed to `min_distance = 12 m`, refocused on the hero before
each capture; visual children rotated +90° for side profile; gait frames
ping-pong ≤ 1.2 m on open grass beside the spawn; trot moves on 3 of 4 ticks
(~0.75× speed), gallop sprints every tick. No clipping, limb explosion or
NaN transforms observed; legs pivot cleanly at shoulder/hip, rider stays
seated with lifted offset, banner/saddle/barding intact.

## Known limitations

- Legs are single rigid pivots (upper/lower/hoof rotate together around the
  shoulder/hip); no knee/hock IK, hoof planting or ground-contact solver.
- Gallop is a 4-beat approximation via rear phase lag, not a per-leg
  authored cycle; no walk/trot/canter transition crossfade beyond speed-tier
  anchor interpolation and tracker smoothing.
- The hero's `ProceduralAnimator` still drives the rider's torso/arms root
  (`VisualRoot`); the mount animator only adds gripping-leg flex on the
  saddle. No rider counter-bob on the torso beyond `SEAT_LIFT` staying fixed.
- `skirmish_match.gd` `_set_menu_paused` (not owned by HERO-CAM) calls
  `set_auto_process(not paused)` for VFX/culling nodes but not for
  `_hero_mount_presenter`, so horses keep idling behind an open pause menu.
  One-line follow-up for the lead:
  `if _hero_mount_presenter != null and is_instance_valid(_hero_mount_presenter): _hero_mount_presenter.set_auto_process(not paused)`.
- No hoofbeat audio, dust puffs or shadow-specific gait effects.
- Remote players' horses animate from replicated hero position updates; at
  very low snapshot rates the tracker smooths motion further.
- Read-only concurrent drift noted in the session remains unrelated:
  content validation `test_valley.tres` map error above,
  `test_hero_ranged_attack.gd` (building damage), `test_skirmish_match.gd`
  and 3 `test_skirmish_hud_pass3b.gd` content-drift failures.
