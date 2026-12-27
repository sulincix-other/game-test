# Hero Camera & Hero-Mode Performance (H​ERO-CAM)

Owner: HERO-CAM. Scope: hero third-person camera redesign (GTA-style elevated
rear framing), hero-mode presentation cost reduction, and their tests/docs.

## Files changed (all owned)

| File | Change |
|---|---|
| `scripts/presentation/skirmish/hero_third_person_controller.gd` | Rewritten camera: raised boom (pivot 1.75 m, shoulder 1.2 m, distance 7.4 m, pitch -0.42 rad default, range -1.05..0.45), FOV 68 (+4 sprint), smooth follow + velocity look-ahead, wheel zoom keeping pitch, enter blend (0.4 s, tighter FOV/distance), ground clamp + mid-boom lift, playable-bounds clamp, physics boom raycast, obstruction-aware pitch lift, non-solid foliage cut-out (hides child `GeometryInstance3D` parts between lens and hero, restores when clear and on exit), throttled occluder scan (0.25 s / 1 m move), aim scan 0.12 s emitting `aim_target_changed`/`attack_performed`. |
| `scripts/presentation/skirmish/hero_mode_overlay.gd` | Signal-driven HUD refresh (controller `hero_mode_changed` / `aim_target_changed` / `attack_performed` / `feedback`, world `hero_spawned` / `hero_died`), 10 Hz health/respawn poll only, cached label text, custom-drawn `CrosshairControl` (idle / target-locked brackets / hit-flash pulse) and `HealthBarControl`. Exact HUD strings preserved. |
| `scripts/presentation/performance/scenery_detail_lod.gd` (new) | Size-based per-part detail LOD for dense placeholder tree models: parts <= 0.82 m get `visibility_range_end` 12–38 m (sqrt curve, snapped 0.5 m). Respects authored ranges, never touches `MultiMeshInstance3D`, restorable. |
| `scripts/presentation/performance/visibility_culling_controller.gd` | View modes `rts`/`hero` auto-detected from the camera (`hero_camera` meta / `HeroCamera` name); hero profile shortens `Sun.directional_shadow_max_distance` to 60 m (restores authored value on RTS/exit), 0.1 s refresh; stamps detail LOD on `Forests/Forest_*/DecoTree_*|Sapling_*` and tracked tree-resource visuals; `set_detail_lod_enabled()` A/B switch. |
| `tests/integration/test_hero_mode.gd` | Health-text assertions now mirror live hero stats (data balance raised hero HP to 650 etc.) instead of hard-coded 240; fog-visibility sync in the attack test. |
| `tests/integration/test_hero_camera.gd` (new) | 8 integration tests covering framing, look-ahead, pitch/zoom, collision + map edge, blend/sprint FOV, aim lock/flash, culling profile + Sun restore + LOD toggle, foliage cut-out restore. |
| `tests/unit/test_scenery_detail_lod.gd` (new) | 4 unit tests for the range curve, stamp/restore, scale, MultiMesh/authored-range safety and prefix filtering. |

No unowned gameplay file was edited. `skirmish_match.gd` already calls
`_visibility_culler.configure(camera, world, _map)` on every hero toggle, so
view-mode detection needs no match change. `Sun` authored shadow distance in
`scenes/match/skirmish_match.tscn` is 95 m (runtime 89.86 m with quality
scaling); hero mode clamps it to 60 m and restores the exact prior value.

## Bottleneck evidence

- Hero mode renders from inside the scene at ~2.5 m height: dense placeholder
  trees are 40–56 separate `MeshInstance3D` parts each (draw calls in both
  colour and shadow passes). A single horizon view submitted 5,000–11,000
  draw calls in the current valley (rts camp ~3,900–6,900).
- The pre-existing culler already frustum-culls entities/forest zones and sets
  MultiMesh ranges. Two hero-specific costs remained: shadow-pass reach (95 m
  authored) covering the whole valley, and sub-0.5 m tree detail parts visible
  from far away in the hero view.
- Earlier attribution audit on the pre-regeneration map (`audit4/audit5`):
  disabling hero shadow + detail LOD raised hero draws from 4.5k–7.1k to 10.7k
  and dropped fps 137 → 78. Those map numbers are superseded by the paired
  A/B below but show the same direction.

## Paired A/B benchmark (current build, same process)

Harness: `/tmp/opencode/hero_camera/bench.gd` + `bench_sampler.gd`
(`BENCH_PROFILE=ab`, `BENCH_FAST` off; rotation set start/left/back/right
around a fixed heading, 5 s per phase, 1600x900 window, VSync disabled,
AI disabled, RX 7900 XT + Ryzen 9 5900X, GL Compatibility, load average
~3–4.5 from concurrent agents). Baseline (`hero_off`) is the same build with
this task's hero profile undone: `set_detail_lod_enabled(false)` +
`set_view_mode(rts)` (restores authored Sun shadow 89.86 m). Camera, culler
entity culling and MultiMesh ranges stay identical, so the delta is exactly
the hero-mode presentation optimizations added here.

| Phase | hero ON fps / draws | hero OFF fps / draws | fps Δ | draws Δ |
|---|---|---|---|---|
| run `ab_1` — start | 129.1 / 5,525 | 110.4 / 7,137 | +16.9% | −22.6% |
| left | 159.6 / 3,875 | 160.8 / 3,710 | −0.7% | +4.4% |
| back | 109.8 / 6,912 | 98.6 / 7,862 | +11.4% | −12.1% |
| right (heaviest) | 72.7 / 11,054 | 63.6 / 14,104 | +14.3% | −21.6% |
| **mean** | **117.8 / 6,842** | **108.4 / 8,203** | **+8.7%** | **−16.6%** |
| run `ab_2` — start | 114.6 / 5,538 | 74.4 / 8,685 | +54.0% | −36.2% |
| left | 139.9 / 3,642 | 153.7 / 2,501 | −9.0% | +45.6% |
| back | 99.2 / 5,203 | 89.0 / 5,755 | +11.5% | −9.6% |
| right (heaviest) | 57.4 / 11,217 | 47.0 / 14,224 | +22.1% | −21.1% |
| **mean** | **102.8 / 6,400** | **91.0 / 7,791** | **+12.9%** | **−17.9%** |

Two-run mean of the 4-phase average: **fps +10.8%**, **draw calls −17.2%**.
Heavy foliage views (`start`, `right`) gain +14% to +54% fps and −21% to
−36% draws. `left` is noise-dominated (forest zones sit behind the camera and
other agents' concurrent environment edits changed content between runs; the
two passes in `ab_2` did not sample identical culling state).

Honest caveats:
- The repo is being edited concurrently by other agents (valley dressing,
  ground, map generator, HUD). Between-run comparisons are not valid; only the
  paired same-process numbers above are reported. Memory/load/other windows on
  `DISPLAY=:2` occasionally throttle to 1 fps; the harness retries phases whose
  `max_ms > 200 ms`. All reported phases have `max_ms <= 35 ms`. Because the
  window could still render slowly while X11 reported `unfocused_frames > 0`
  (without the 1 fps throttle), focus state was not used to filter samples;
  only the paired same-process phase deltas in `bench_ab_1/2.json` are
  claimed, and fps is reported as directional, not a hardware guarantee.
- `hero_on_2` (second ON pass after toggling) drifted in `ab_1/ab_2` and is not
  used as evidence.
- AI-on matches, 4K, and other GPUs were not benchmarked in this pass.
- Absolute fps reflects the current valley which other agents are still
  densifying (rts camp ~106 fps / ~6,000–6,900 draws during these runs).

## Behaviour notes / external observations

- Collision: physics raycast pulls the boom in for walls/buildings; low
  blockers can be cleared by the pitch lift (up to +0.5 rad downward); camera
  position is clamped above analytic terrain (`GROUND_CLEARANCE 0.5`, lift up
  to 2.6 m) and inside `get_playable_bounds()` + 0.8 m margin.
- Foliage: resource trees/rocks and `Forests`/`Dressing/Broadleaf_*` decor are
  tracked as vertical cylinders (merged AABB radius * 0.9 + 0.8 m clearance).
  When one sits between lens and hero (or crowds the lens) its child
  `GeometryInstance3D` parts are hidden and restored when the sightline clears
  or hero mode exits. The Compatibility renderer ignores
  `GeometryInstance3D.transparency`, so cut-out (not dither fade) is used.
  Only child parts are toggled so culler VisualRoot bookkeeping stays valid.
- Existing environment state (not owned): current map/spawn changes by other
  agents leave the valley mesh surrounded by black void outside the playable
  rim and put the hero spawn next to the Town Center. Screenshots therefore
  include that void band; the RTS view shows the same rim. Framing shots
  03–09 are taken after moving the hero to an open interior spot so camera
  quality is isolated from transient spawn clutter.
- `test_nation_hero_world.gd` (read-only, not owned) failed
  `test_hero_attack_targeting_respects_aim_reach_and_damage_pipeline`
  ("Expected 0, got 41. no target in reach yet") while a wild animal spawned
  within hero reach; after the concurrent map-generator refactor (23:15) it
  passes again (verified 23:16, hero mode off, no owned file involved).
- `test_skirmish_match.gd` is currently red (17 of 18 tests) from concurrent
  HUD/command-menu/data/map edits (population caps 10/15 -> 15/20, build costs,
  summary tile width, out-of-bounds build message, removed %WoodIcon nodes,
  campfire spawn). The one test passing the scene wiring check fails only on
  those same values; no error mentions the ranged FX node or meta handling. `test_hero_ranged_attack.gd`'s building test
  is red because `_apply_damage_to_entity` now runs the combat resolver's
  damage-type/armour matrix (18 raw -> 9 vs fortified barracks) while that
  test still expects raw damage. Neither failure touches the hero camera,
  overlay, controller or ranged-UI code paths.
- Live repo was transiently unparseable during the session (`tags` duplicate
  in unit/building definitions at 23:01; `map_generator.gd` constant refactor
  at 23:09-23:15) from other agents' in-flight edits; verification was also
  run in an isolated snapshot copy while the live repo was broken.

## Test commands

```
# parse
timeout 60 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --check-only -s scripts/presentation/skirmish/hero_third_person_controller.gd
# suites (comma separated; hygiene last)
SUITES="res://tests/integration/test_hero_mode.gd,res://tests/integration/test_hero_camera.gd,res://tests/unit/test_scenery_detail_lod.gd" timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
```

## Remaining work

- Hero-mode ranged aiming UI (`docs/integration/hero_ranged_attack.md` §4) is
  tracked as the next task; it will add reticle/cooldown/range hint and a
  pooled projectile FX node, and may add per-frame HUD work that should be
  re-checked with this harness.
- Re-run paired A/B and full shots once other agents stop editing the valley.


## Follow-up: hero ranged aiming UI (`docs/integration/hero_ranged_ui.md`)

After the camera/performance work, the HERO-CAM follow-up wired §4 of
`docs/integration/hero_ranged_attack.md`:

- `hero_third_person_controller.gd`: RMB aim state (`ranged_aim_changed`),
  RMB event consumption, LMB routing to `perform_ranged_attack()` (sends only
  camera-forward aim to `world.request_hero_ranged_attack`), `ranged_shot_fired`
  / `ranged_shot_resolved` signals, failure-reason feedback toasts, service
  `shot_resolved` hookup while in hero mode, melee scan suppressed while aiming.
- `hero_mode_overlay.gd`: amber ranged reticle (`CrosshairControl`), aim chip
  panel `"Aim: RMB · Shoot: LMB"`, range/reload status line
  `"Range %d m · <kind> · Ready|Reloading %.1fs"`, hit (`Hit for N`, gold
  flash) / throttled miss (`Missed.`, muted flash, 0.6 s) feedback, updated
  `CONTROLS_TEXT` (`RMB Aim · LMB Shoot / Strike`).
- `skirmish_match.gd` (minimal disjoint hunks, re-read before editing):
  `_hero_ranged_fx: HeroRangedProjectileFx` member, node creation next to
  `TreeFellingFx`, `_configure_hero_ranged_fx()` called from `_ready` and
  `refresh_hud()` (idempotent per world via a `bound_world` meta so a HUD
  refresh never clears in-flight shots; unbinds with `configure(null)` when
  the world is gone), `set_auto_process(not paused)` in `_set_menu_paused`,
  and `get_hero_ranged_fx()`.
- `tests/integration/test_hero_mode.gd`: 8 tests now (added aim/reticle/chip/
  LMB-routing/cooldown toast test and real-target hit/miss + pooled FX test).
- Rendered evidence: `/tmp/opencode/hero_ranged_ui/01..07_*.png`
  (`/tmp/opencode/hero_ranged_ui_shots.gd`). Final camera shots re-captured
  as `/tmp/opencode/hero_camera/v10_*.png`.
- Note: `test_hero_mode.gd` and `test_hero_camera.gd` had test-helper
  failures when the live map bounds/spawn moved the
  "empty spot" next to the rim (`_find_empty_spot` picked a point 2.5 m from
  the edge, so the camera's map-edge clamp shortened the boom). The helpers
  now search at least 10-12 m inside the rim.
- Follow-up (23:47): the bottom-centre `HeroModeHint` chip ("T — Hero Mode ·
  <name>") was removed from `hero_mode_overlay.gd` on lead request; the
  bottom-centre panel is now `RespawnNotice`, shown only while the hero is
  fallen and awaiting the paid Town Center recall (no automatic respawn
  countdown). Evidence: `/tmp/opencode/hero_ranged_ui/08_rts_no_hint_chip.png`,
  `09_hero_mode_no_hint_chip.png` and `10_recall_notice.png` (1600x900);
  details in `docs/integration/hero_ranged_ui.md`.
