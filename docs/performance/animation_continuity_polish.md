# Animation Continuity & Natural Posing Polish

Presentation-only pass over the procedural character animation stack. No gameplay,
server, input, HUD, map or network files were changed.

## Summary

- Added a deterministic, gap-scaled smoothstep transition blender
  (`ProceduralPoseBlender`) between the last displayed pose and the live pose.
  It is armed on every discontinuous event: `set_mode`, attack/hit retriggers,
  worker state changes, cycle restarts, strike-sync snaps, equipment kind swaps,
  death start and offhand swaps.
- Extracted weapon-kind attack math into `ProceduralAttackPoses` (keeps
  `procedural_animator.gd` at 989/1000 lines) and retimed windup/strike/recovery
  plus reduced peak limb velocities.
- Added wrist slot discovery (`HandAnchorLeft/Right` -> `wrist_l/wrist_r`) and a
  model-space weapon aim solver in `ProceduralAnimator`. Weapons now point where
  the pose intends (blades/axes/spears/staves/thrusts forward, bows upright,
  crossbows level) instead of inheriting shoulder pitch backward.
- Worker GATHER/BUILD poses (`WorkerWorkAnimator`, `WorkerToolPoses`) now request
  proper tool aim arcs (overhead windup -> forward/down impact) and use gentler
  root crouches so boots stay grounded.
- Facing assist is rate-limited (`FACING_MAX_TURN_RATE = 5 rad/s`) and follows
  shortest angular wrap, removing ~0.6 rad/frame yaw snaps.
- Natural rest/guard posing: reduced extreme arm rotations (skirmisher -140`,
  rogue/berserker wide splay, slinger 72` abduction, nation caster -132`),
  aligned two-handed grips for halberdier, pikeman, champion, runebreaker and
  crossbowman, moved caster orbs to the lowered palm, preserved two-handed
  authored arm poses through the ready-stance helper.
- MultiMesh/UnitModelBatcher compatibility verified: wrist anchors are discovered
  as pivots, so weapon batches follow wrist solves in instanced rendering.

## Continuity metrics

Headless probe: `/tmp/opencode/anim_polish/anim_continuity_probe.gd`
(max per-step limb offset delta, radians; threshold 0.35 rad).

| Scenario | Before 60 Hz | After 60 Hz | After 30 Hz |
|---|---:|---:|---:|
| idle_to_move | 0.0660 | 0.0994 | 0.1745 |
| move_to_attack | 0.4365 | 0.1275 | 0.2365 |
| attack_to_idle | 0.7012 | 0.0566 | 0.1132 |
| attack_cycle_wrap | 0.2279 | 0.1006 | 0.2005 |
| oneshot_attack | 0.4036 | 0.1189 | 0.2346 |
| oneshot_attack_retrigger | 1.6879 | 0.1703 | 0.3384 |
| mode_attack_retrigger | 1.0904 | 0.1031 | 0.2054 |
| hit_recoil | 1.5511 | 0.1515 | 0.2801 |
| hit_retrigger | 0.3884 | 0.1438 | 0.2640 |
| mode_to_gather_work | 2.0597 | 0.1185 | 0.2336 |
| gather_chop_to_build | 0.3099 | 0.1311 | 0.2600 |
| build_to_mine | 0.8522 | 0.1410 | 0.2725 |
| mine_restart_cycle | 0.8378 | 0.1410 | 0.2725 |
| mine_strike_sync | 1.7866 | 0.1185 | 0.2357 |
| worker_to_idle | 1.1387 | 0.1040 | 0.1754 |
| weapon_to_bow_mid_attack | 1.0132 | 0.0845 | 0.1664 |
| weapon_to_spear_mid_attack | 1.6271 | 0.0610 | 0.1198 |
| offhand_shield_switch | 0.6247 | 0.1041 | 0.2059 |
| tool_kind_switch | 1.5892 | 0.0849 | 0.1606 |
| attack_to_death | 2.0024 | 0.1058 | 0.2106 |
| **Overall max** | **2.0597 FAIL** | **0.1703 PASS** | **0.3384 PASS** |

Facing yaw max per-step delta dropped from 0.6434 rad to 0.0833 rad (60 Hz) /
0.1667 rad (30 Hz). API contract checks (`get_mode`, `set_mode`, mode time,
signals, one-shot timers, work phase, strike sync, determinism) pass in both
probes (`CONTRACT ok=true`). Logs: `/tmp/opencode/anim_polish/before/probe_60.log`,
`/tmp/opencode/anim_polish/after/probe_60.log`,
`/tmp/opencode/anim_polish/after/probe_30.log`.

## Visual verification (X11)

Rendered with real `PlaceholderModelFactory` models + `ProceduralAnimator` poses,
lighting and shadows via `/tmp/opencode/anim_polish/render_sheets.gd`.

- Before sheets: `/tmp/opencode/anim_polish/before/*.png`
- Intermediate after sheets: `/tmp/opencode/anim_polish/after2/*.png`
- Final combined sheets: `/tmp/opencode/anim_polish/final_combined/*.png`
  (`core_idle`, `core_move`, `core_attack_wind`, `core_attack_strike`,
  `closeup_idle`, `closeup_attack`, `twohand_idle`, `twohand_attack`,
  `worker_tools_a`, `worker_tools_b`, `heroes_*`, `mounted_*`, `casters_attack`,
  `duelists_idle`, `side_idle`).

Findings:
- Before: attacks swung blades/axes/spears backward (inherited arm pitch),
  spears stayed upright in thrusts, worker tools pointed backward during
  windup, two-handed models held weapons at one side with the offhand far from
  the haft, and crossbow/skirmisher/rogue/berserker arms had extreme rest splay.
- After: sword/axe/mace/staff/spear thrusts arc forward; spears/pikes/halberds
  level into thrusts; bows stay upright while the left arm extends; crossbows
  stay level/aimed; shields/banners stay braced upright; worker chop/pick/hammer/
  hoe strike forward-down and travel/carry hold tools upright/over shoulder;
  skirmisher javelin, rogue/assassin dual daggers and berserker dual axes hold
  natural lowered ready poses; casters hold staffs upright with lowered palm.
- MultiMesh check: `/tmp/opencode/anim_polish/batch_probe.gd` reports merged
  pivots 7 (swordsman, incl. `ArmLeft/HandAnchorLeft`,
  `ArmRight/HandAnchorRight/Sword` domains), `multimesh=true`, animated wrist
  rotations preserved; `visual_anim_probe.gd` reports
  `checked=4 limbs_total=24 pose_changed=true hidden_meta=0 impostor=false
  unit_meshes=8 shot_err=0`.

## Files changed

- `scripts/presentation/animation/procedural_animator.gd`
- `scripts/presentation/animation/procedural_pose_blender.gd` (new)
- `scripts/presentation/animation/procedural_attack_poses.gd` (new)
- `scripts/presentation/animation/procedural_pose_writer.gd`
- `scripts/presentation/animation/worker_work_animator.gd`
- `scripts/presentation/animation/worker_tool_poses.gd`
- `scripts/presentation/animation/weapon_stance_poses.gd` (concurrent ready-stance
  helper integrated; two-handed authored arms preserved)
- `scripts/presentation/content/hand_attachment_rig.gd`
- `scripts/presentation/content/character_core_unit_models.gd`
- `scripts/presentation/content/character_expansion_unit_models.gd`
- `scripts/presentation/content/character_hero_models.gd`
- `scripts/presentation/content/roster_character_infantry_models.gd`
- `scripts/presentation/content/nation_character_factory.gd`

## Validation

- `--check-only` on all changed scripts: OK.
- `tools/run_content_validation.gd`: PASSED (0 errors, 0 warnings).
- `tests/unit/test_code_hygiene.gd`: 4/4 pass (public typing, size budget,
  discoverable scripts, no debug markers).
- `tests/unit/test_procedural_animation_continuity.gd`: 11/11 pass
  (mode transitions, attack wrap/retrigger, worker state/strike, death,
  determinism, base-pose reset, stride continuity, weapon stance differences).
- `git diff --check`: clean.
- `visual_anim_probe.gd` (X11): pass as above (existing unrelated HUD WIP log
  noise in `hud_resource_view.gd` does not fail the probe).

## Known limits / risks

- Primitive rigs have no elbow/knee joints: two-handed grips are approximated by
  straight-arm poses. Offhand-to-haft distance is ~0.07-0.08 m for
  halberdier/pikeman and ~0.09 m for crossbowman, ~0.16-0.19 m for
  champion/runebreaker; visually close but not a rigid IK lock.
- Bow draw right hand approximates the string line rather than touching an exact
  nock point; no skeletal fingers.
- Wave 2 character factories outside ownership still contain a few raised-arm
  authored poses; `_clamp_arm_offsets` caps them at -2.72 rad in motion and the
  ready stance overrides single-hand arms, but their raw rest models were not
  edited.
- Transition crossfades are pose-offset blends; discrete generated-tool mesh
  visibility swaps remain instantaneous (pose continuity smooths the body).
