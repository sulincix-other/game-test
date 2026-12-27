# Hero Camera Score — GTA-style elevated rear third-person

Owner: HERO-CAM. Scope: `hero_third_person_controller.gd`, `hero_mode_overlay.gd`,
camera-side culling/LOD. Rendered evidence: `/tmp/opencode/hero_camera/v10_*.png`
(1600x900, DISPLAY=:2, GL Compatibility, RX 7900 XT, captured 2026-12-27 23:17 on the final
camera + overlay build, which now also shows the ranged-aiming HUD line).
Harness: `/tmp/opencode/hero_camera/shots.gd` (`SHOT_PREFIX=v10 SHOT_AI=0`). Ranged-aiming
UI shots (amber reticle, aim chip, reloading status, hit/miss feedback):
`/tmp/opencode/hero_ranged_ui/01..07_*.png` (see `docs/integration/hero_ranged_ui.md`).
Follow-up (23:47): the bottom-centre "Hero Mode" hint chip was removed; current-build
evidence `/tmp/opencode/hero_ranged_ui/08_rts_no_hint_chip.png` (RTS view) and
`09_hero_mode_no_hint_chip.png` (hero-mode HUD), both 1600x900.
Follow-up (23:58): the fallen-hero notice is now the paid Town Center recall text (no countdown); evidence `/tmp/opencode/hero_ranged_ui/10_recall_notice.png`.

## Camera baseline (as shipped)

| Parameter | Value |
|---|---|
| FOV | 68 deg (+4 sprint kick, -10 entering blend) |
| Near / far | 0.08 m / 400 m |
| Pivot height | 1.75 m above hero feet |
| Boom | 7.4 m (wheel 3.6..11.5, step 0.7 m) |
| Shoulder offset | 1.2 m right (scaled 0.62..1.2 with zoom) |
| Default pitch | -0.42 rad (~-24 deg), range -1.05..0.45 rad (~-60..+26 deg) |
| Vertical framing | aim point lifted 3.3 m above the pivot ray (hero lower-center) |
| Mouse look | 0.0022 rad/px, Y x 0.85 |
| Follow | 20 /s pivot smoothing, 9 /s velocity smoothing, 0.30 s look-ahead (max 1.5 m) |
| Enter blend | 0.4 s: +22% boom, -0.1 rad pitch, -10 FOV, cubic ease-out |
| Ground safety | clearance 0.5 m, mid-boom lift up to 2.6 m, floor clamp |
| Collision | physics ray on mask 1, margin 0.3 m, min boom 1.1 m, 28 /s pull-in / 5 /s release |
| Occlusion pitch lift | up to +0.5 rad extra downward pitch to clear compressed booms |
| Foliage cut-out | non-solid tree/rock cylinders hidden only on the lens-hero segment, restored when clear / on exit |
| Map-edge clamp | playable bounds + 0.8 m margin (camera only, never pushes the hero) |

## Category scores (v9 evidence)

Scale: 1–10, weighted by player value; "GTA-style" = raised rear boom with
elevated downward pitch, hero in the lower third, open horizon and forward
look-ahead.

| # | Category | Score | Evidence (v9 shots) |
|---|---|---|---|
| 1 | **GTA-style elevated rear framing / arka üstten görünüm** | **9 / 10** | `v10_03_default`: boom raised to ~2.5 m eye height, ~-24 deg pitch, hero lower-center slightly left of the reticle, pond, trees and wildlife ahead with the sky stacked above. `v10_07_zoom_out` keeps the elevated angle as the boom stretches; `v10_06_zoom_in` tightens without dropping to eye level. Meets the raised rear third-person brief; loses 1 point only because the world rim/backdrop is currently hidden by another agent's map bounds work (black band at horizon). |
| 2 | Framing & subject placement | 9 / 10 | Hero sits in the lower third (`VERTICAL_FRAMING 3.3`), clear screen space ahead; shoulder offset keeps the hero off the reticle axis (`v10_03`, `v10_04`, `v10_05`). |
| 3 | Look-ahead & world visibility | 9 / 10 | `v10_04_walk` / `v10_05_sprint`: pivot leads the hero by up to 1.5 m in the movement direction, sprint adds +4 FOV; forward terrain stays readable; valley, river and distant tree lines remain visible above the shoulder. |
| 4 | Pitch & look range (sky/ground) | 9 / 10 | `v10_08_look_up_extreme`: sky + sun visible without clipping; `v10_09_look_down_extreme`: top-down view of the hero and surrounding ground; wheel zoom never changes pitch. |
| 5 | Motion smoothness & stability | 9 / 10 | Physics-tick interpolation (`_interpolated_hero_position`), exponential pivot/velocity smoothing, teleport snap guard (`MAX_SANE_HERO_SPEED`); blend-in cubic ease (`v10_02_enter_blend`). No visible steps in the 04/05 sequence; 10/10 would need motion-capture frame analysis not available in stills. |
| 6 | Combat readability & crosshair | 9 / 10 | `v10_12_combat_locked`: enemy clearly visible left of the hero, orange locked reticle with corner brackets (shape + colour); `v10_13_combat_attack`: gold hit flash ring; `v10_14_combat_after`: target resolved. Reticle stays on-screen centre while the hero is offset. Holding RMB swaps it to the tighter amber ranged reticle with an aim chip (`/tmp/opencode/hero_ranged_ui/02_aiming_reticle.png`). |
| 7 | Collision & ground safety | 9 / 10 | `v10_10_near_building`: boom pulls in at the Town Center wall (min 1.1 m) without clipping; `v10_11_near_tree`: clearing with the canopy beside the hero; `v10_11b_tree_backed`: tree directly behind the hero is cut out, full 6.8 m boom preserved (camera 4.2 m past the trunk on XZ) instead of jamming at the hero's back; `v10_15_map_edge`, `v10_17_map_edge_side`: camera stays inside the playable rim when the hero is at x = bounds.min. |
| 8 | Transition & feedback | 9 / 10 | `v10_02_enter_blend`: widened boom/tighter FOV mid-blend plus toast; `v10_18_back_to_rts`: RTS view restored with "Returned to RTS view." toast; exit restores cut-out foliage and authored shadow reach. The bottom-centre "T — Hero Mode · <name>" hint chip was removed afterwards on lead request (`v10_01_rts_hint` is historical only): `/tmp/opencode/hero_ranged_ui/08_rts_no_hint_chip.png` (RTS) and `09_hero_mode_no_hint_chip.png` (hero HUD) show the current build with no hint chip. |
| 9 | Occlusion handling / readability under cover | 8 / 10 | Cut-out (not dither fade) is forced by the GL Compatibility renderer; it is binary, so a tree pops out/in at the segment boundary. Occlusion-aware pitch lift clears low solid blockers first; retained 1 point for the pop and for foliage cut-outs only covering tracked kinds (resource trees/rocks, forest decor, broadleaf). |

Weighted verdict: **9.0 / 10** — the GTA-style brief is met; remaining points
are environment-side (void rim from concurrent map-bounds work) and the binary
cut-out limitation.

## Shot index (`/tmp/opencode/hero_camera/`)

| Shot | Content |
|---|---|
| `v10_01_rts_hint.png` | RTS view with the hero-mode hint chip (since removed; see `/tmp/opencode/hero_ranged_ui/08_rts_no_hint_chip.png`) |
| `v10_02_enter_blend.png` | Mid enter-blend with transition toast |
| `v10_03_default.png` | Default hero view (elevated rear, open valley) |
| `v10_04_walk.png` | Walking, look-ahead engaged |
| `v10_05_sprint.png` | Sprint with FOV kick |
| `v10_06_zoom_in.png` / `v10_07_zoom_out.png` | Wheel zoom in / out keeping elevated pitch |
| `v10_08_look_up_extreme.png` | Look-up limit (sky, sun) |
| `v10_09_look_down_extreme.png` | Look-down limit (top-down) |
| `v10_10_near_building.png` | Boom pulled in against a building wall |
| `v10_11_near_tree.png` | Hero beside a tree in a clearing |
| `v10_11b_tree_backed.png` | Tree directly behind hero cut out, full boom |
| `v10_12_combat_locked.png` / `v10_13_combat_attack.png` / `v10_14_combat_after.png` | Target lock, hit flash, post-attack |
| `v10_15_map_edge.png` / `v10_17_map_edge_side.png` | Hero at playable bounds, camera clamped inside |
| `v10_18_back_to_rts.png` | Back in RTS view with toast |

Earlier iterations (v3–v9, `smoke*`, `after1_*`) and the pre-redesign set in
`/tmp/opencode/hero_mode/` are development history, not evidence. v9 was
captured before the ranged-aiming HUD line landed; the framing is identical,
v10 is the final evidence set.

## Environment caveats (not owned by HERO-CAM)

- Concurrent map-bounds/spawn/biome agents currently hide the valley backdrop
  and place the hero spawn beside the Town Center; the black band beyond the
  valley rim appears in both RTS and hero views. Framing shots 03–09 teleport
  the hero to an open interior spot first so camera quality is isolated from
  that transient world state; 01/02/18 are taken at the live spawn.
- Hero health values changed under us (data balance raised Aurelith to 650);
  HUD health assertions in `test_hero_mode.gd` now mirror live hero stats.
- `tests/integration/test_nation_hero_world.gd` (read-only) previously failed
  one targeting test because livestock spawned inside hero reach; after the
  concurrent map-generator refactor it passes again (verified 23:16).
- `tests/integration/test_skirmish_match.gd` and one building-damage test in
  `tests/integration/test_hero_ranged_attack.gd` are failing on concurrent
  HUD/data/combat edits (population caps, build costs, damage-type armour
  matrix); neither touches the hero camera/overlay/controller code.

## Hero features follow-up (2026-12-28, HERO-CAM)

Built on the HERO-SKILLS world contract (`hero_skills.md`) and the paid Town
Center recall (`hero_recall_ui.md`); full details in
`docs/integration/hero_skills_presentation.md`.

- Skill bar: 4 slots above the hero card (`1..4`: Warhorse / Mend Allies /
  Call Retinue / nation skill), key hint + title + state
  (`Ready` / `Ns` / `No targets`), dim when not ready, slot 0 flips to
  `Dismount` while mounted.
- Mounted chip `Mounted · +45% speed` inside the hero card; camera pivot
  rises +0.45 m while mounted.
- Warhorse visual: `MountHorse` (47 primitives) under the hero `VisualRoot`,
  rider lifted +0.85 m, rest transform restored on dismount/death/recall.
- Pooled skill VFX (rings/pulses/streaks, ≤ 0.9 s): green heal, gold Dawn
  Benediction / Iron Oath, amber Sandstorm / Iron Oath damage / Hawkeye Volley,
  gold rally for Call Retinue, mount/dismount ring from `hero_mount_changed`.
- Input map additions: `hero_skill_*` on keys 1–4, `toggle_combat_log` on `L`
  (UI-POLISH request).
- Recall notice + cutout regression fix (origin-inside occluder cylinder) are
  covered by `test_hero_mode.gd` (10 tests) and `test_hero_camera.gd` (8
  tests).
- Evidence: `/tmp/opencode/hero_features/01..04*.png` (1600×900, DISPLAY=:2);
  shots listed in `hero_skills_presentation.md`. No "Hero Mode" hint chip in
  any shot.
- Validation: `test_hero_skills_presentation.gd` 5/5; combined hero/UI/content
  batch 80 tests, 0 failed; `test_code_hygiene.gd` last (all owned scripts
  ≤ 1000 lines); content validation PASSED.
