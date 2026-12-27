# Hero ranged aiming UI — HERO-CAM follow-up (§4 wiring)

Status: implemented and tested by HERO-CAM on top of the hero ranged
domain/service/FX slice described in `docs/integration/hero_ranged_attack.md`.
Owned files touched:

| File | Change |
|---|---|
| `scripts/presentation/skirmish/hero_third_person_controller.gd` | RMB `hero_ranged_aim` hold enters/leaves ranged aim (event + physics `Input.is_action_pressed` sync, `ranged_aim_changed(active)`), RMB press/release consumed in `_unhandled_input` so RTS orders never leak; LMB `hero_attack` calls `perform_ranged_attack()` while aiming else `perform_attack()`; `perform_ranged_attack()` sends only `aim = _get_camera_forward()` to `world.request_hero_ranged_attack(player_id, hero.entity_id, aim)`, emits `ranged_shot_fired(result)` + `attack_performed(target_id)` on `ok`, maps failure reasons to `feedback` toasts (`cooldown` -> "Ranged attack recharging (%.1fs).", `ranged_disabled` -> "This hero has no ranged attack.", `invalid_aim` -> "Aim horizontally to shoot.", `invalid_hero` -> `_handle_hero_lost()`), connects the world service's `shot_resolved` while in hero mode and re-emits local shots as `ranged_shot_resolved(shot)`; melee aim scan is skipped while aiming and the melee lock clears. |
| `scripts/presentation/skirmish/hero_mode_overlay.gd` | `CrosshairControl.set_ranged_aim()` (tight amber reticle with 4 diagonal range ticks, distinct from the red melee lock brackets); `set_ranged_aim(active)`, `is_ranged_aim_active()`; aim chip `"Aim: RMB  ·  Shoot: LMB"` under the reticle while aiming (`is_aim_chip_visible()`, `get_aim_chip_text()`); ranged status line under the hero card (`get_ranged_status_text()`): `"Range %d m · <kind> · Ready"` / `"Reloading %.1fs"`, hidden when the hero has no ranged attack or the HUD is hidden; 10 Hz poll in `_refresh` + signal refresh on aim change; `shot_resolved` feedback: hit -> gold flash + `"Hit for %d"` (% applied_damage), miss -> muted flash + `"Missed."` throttled 0.6 s (delta-driven cooldown); ranged launch `attack_performed` no longer pre-flashes (the flash waits for resolution); `CONTROLS_TEXT` now `"WASD Move  ·  Mouse Look  ·  RMB Aim  ·  LMB Shoot / Strike  ·  Shift Sprint  ·  T Back to RTS"`. |
| `scripts/presentation/skirmish/skirmish_match.gd` (minimal disjoint hunks, re-read before editing) | Adds `_hero_ranged_fx: HeroRangedProjectileFx`, instantiates it as `HeroRangedProjectileFx` next to `TreeFellingFx`, `_configure_hero_ranged_fx()` (idempotent per world via `bound_world` meta so `refresh_hud()` never clears in-flight shots; unbinds with `configure(null)` when the world is gone), calls it from `_ready` and `refresh_hud()`, pauses/resumes auto-process in `_set_menu_paused`, and exposes `get_hero_ranged_fx()`. |
| `tests/integration/test_hero_mode.gd` | Updated controls assertions (`RMB Aim`, `LMB Shoot`), ranged status assertions (data-driven from the live hero definition), and two new integration tests: (1) RMB aim state/chip/reticle + LMB event routes to ranged fire, cooldown status + rejection toast, release resets; (2) real `SkirmishUnitEntity` target hit through `world.advance` travel time, applied-damage toast + gold flash, pulled-arrow FX flies and pools, cooldown elapses, miss toast/flash + 0.6 s throttle. |

No world/gameplay file was edited: `request_hero_ranged_attack`,
`get_hero_ranged_service`, `apply_hero_ranged_damage` were already present in
`scripts/application/services/skirmish_world.gd` (§3 of
`hero_ranged_attack.md` had been applied by the lead before this task).
Server authority is unchanged: the controller sends only a horizontal aim
direction; target pick, cooldown, travel time and damage stay in
`HeroRangedAttackService`.

## Behaviour summary

- Hold **RMB** in hero mode: reticle turns amber, aim chip appears, melee scan is suppressed.
- **LMB** while aiming: fires along the camera's horizontal forward (pitch ignored); range = hero ranged range; aim cone from hero data. **LMB** without RMB: melee strike as before.
- HUD status line under the hero card: `Range 17 m · javelin · Ready` (Aurelith Dawnmarshal) -> `Reloading 1.5s` -> `Ready`.
- Hit: gold crosshair flash + `Hit for N` toast on `shot_resolved` (after projectile travel). Miss: muted flash + `Missed.` toast, throttled to once per 0.6 s.
- Pooled `HeroRangedProjectileFx` node (`HeroRangedProjectileFx` child of the match) renders arrow/bolt/dagger/javelin flight, trails and impact flashes from the service signals; paused with the pause menu.

## Known limitations

- Firing is not blocked while sprinting/moving (the hero is turned to the aim yaw by the service; movement continues).
- `match_inactive` has a generic toast; `ranged_disabled` is only reachable on a hero without ranged data (all 7 current heroes have ranged attacks).
- `test_hero_mode` runs with world physics disabled and advances the world manually, so projectile travel uses `world.advance` (deterministic) and the FX is driven with `set_auto_process(false)` + `advance()`.
- Rendered verification screenshots: `/tmp/opencode/hero_ranged_ui/01_idle_status.png`,
  `02_aiming_reticle.png`, `03_aiming_target_ahead.png`, `04_shot_in_flight.png`,
  `05_hit_feedback.png`, `06_miss_feedback.png`, `07_reloaded_ready.png`
  (1600x900, DISPLAY=:2, captured on the live repo 2026-12-27 23:16 via
  `/tmp/opencode/hero_ranged_ui_shots.gd`). Slow rendered frames can expire the
  0.22 s hit flash before a screenshot lands; the flash itself is asserted
  deterministically in `test_hero_mode.gd`.

## Follow-up: bottom-centre "Hero Mode" hint chip removed (23:47)

Lead request: remove the bottom-centre box that says "Hero Mode". Changed only
`scripts/presentation/skirmish/hero_mode_overlay.gd` and `tests/integration/test_hero_mode.gd`:

- Deleted `HINT_TEXT_FORMAT = "T — Hero Mode · %s"`, the RTS-view hint branch in
  `_refresh()`, `_build_hint_chip()`, `_hint_panel`/`_hint_label`,
  `_set_hint_text()`, `_hint_text_cache`, and the public getters
  `is_hero_hint_visible()` / `get_hint_text()`. The `HeroModeHint` node is no
  longer created at all; no script outside the overlay referenced it.
- The respawn countdown (which shared the bottom-centre panel) still works: the
  panel is now `RespawnNotice`/`RespawnLabel` (`_respawn_panel`, `_respawn_label`,
  `_build_respawn_notice()`, `_set_respawn_text()`) and is visible only while the
  hero is dead and respawning (`is_respawn_notice_visible()`,
  `get_respawn_notice_text()`). RTS view with a living hero shows nothing at the
  bottom centre.
- T-key toggle, crosshair, hero card, controls line (`T Back to RTS`), ranged
  status line and aim chip are unchanged.
- Tests: `test_hero_mode.gd` 8/8 PASS — renamed the spawn test to
  `test_match_spawns_nation_heroes_without_hero_mode_hint_chip` (asserts
  `find_child("HeroModeHint") == null`, `RespawnNotice` exists but hidden, no
  visible overlay label contains "Hero Mode" or "T — "), toggle and death tests
  updated for the respawn notice getters plus absence checks.
- Evidence: `/tmp/opencode/hero_ranged_ui/08_rts_no_hint_chip.png` (RTS view,
  bottom centre empty, overlay visible labels `[]`) and
  `09_hero_mode_no_hint_chip.png` (hero card + crosshair + ranged status, no
  hint chip), both 1600x900 via `/tmp/opencode/hero_hint_removed_shot.gd`.
- Not owned, needs owner update: `docs/integration/hero_mode.md` line 30 still
  says `RTS view shows the hint chip "T — Hero Mode · <hero name>" (or the respawn`.

## Follow-up: paid Town Center recall notice on hero death (23:58)

The fallen-hero notice (formerly a free-respawn countdown) now reflects the
paid Town Center recall from COMBAT-TACTICS' world API. Changed
`hero_mode_overlay.gd`, `tests/integration/test_hero_mode.gd` and
`docs/integration/hero_mode.md` (recall wording/10 tests); controller needed
no change (`enter_hero_mode` already refuses a dead hero with the toast
"Your hero is not available right now." and `_handle_hero_lost()` exits hero
mode on `hero_died`).

- Overlay duck-types `has_fallen_hero`, `can_recall_hero`,
  `get_hero_recall_cost` (legacy fallback `get_hero_respawn_remaining > 0`).
  Text variants (hero name from `can_recall_hero().hero_name` →
  `get_player_hero_definition` → last live hero name → "Hero"):
  - recallable / short on resources:
    `"<hero> has fallen — recall at the Town Center (<cost>)"` plus
    `" — need <missing>"` (or `" — not enough resources"` when missing is
    unknown). Cost lists positive amounts only in order gold, food, wood,
    stone, e.g. `(150 gold, 100 food)`.
  - `town_center_required`: `"<hero> has fallen — build a Town Center to recall"`.
  - `hero_alive` / `no_fallen_hero` / `heroes_disabled` / `match_over` /
    `eliminated`: notice hidden. `no_space`: base recall text.
  - No recall API: plain `"<hero> has fallen — recall at the Town Center"`.
- Panel `RespawnNotice` widened (`offset_left -430`, `offset_right 430`,
  `offset_top -50`, `offset_bottom -12`, font 14) for the cost/missing line;
  getters unchanged: `is_respawn_notice_visible()`,
  `get_respawn_notice_text()`.
- Tests: `test_hero_mode.gd` 10/10 PASS against the recall-enabled world
  (`test_hero_death_exits_hero_mode_and_shows_recall_notice` now runs its
  recall-world branch: no auto-respawn after the old 20 s timer, notice
  persists, cost granted, `request_recall_hero` returns `ok`, hero re-spawns
  at the Town Center, notice hides, hero mode + WASD work again). New stub
  tests: `test_recall_notice_text_variants_with_cost_and_town_center_states`
  and `test_recall_notice_degrades_to_plain_text_without_recall_api`.
- Evidence: `/tmp/opencode/hero_ranged_ui/10_recall_notice.png` (1600x900,
  DISPLAY=:2, `/tmp/opencode/hero_recall_shot.gd`): live match, hero killed,
  gate `not_enough_resources` (missing 50 gold), bottom notice reads
  `"Aurelith Dawnmarshal has fallen — recall at the Town Center (150 gold,
  100 food) — need 50 gold"`; after granting the cost, `request_recall_hero`
  returned `ok=true`, the hero respawned and the notice hid. No
  "Hero Mode" chip appears in any shot.

### Note — hero HUD layout after skills presentation (00:40)

`hero_mode_overlay.gd` now also builds the `SkillBar` panel directly above the
hero card (anchors -250..250, offsets -256..-188) and places the hero card at
offsets -176..-16 (previously -256..-16). The `RespawnNotice` panel (RTS-only,
visible while the hero is dead and hero mode is inactive) and the
`MountedChip` (hero card column, below the health bar) do not overlap the
notice: the skill bar is hidden outside hero mode. See
`docs/integration/hero_skills_presentation.md`.

## Ballistics follow-up (2026-12-28)

Reticle/overlay additions (details and rendered shots in
`docs/integration/hero_ballistics.md`):

- `AimMarker` (`HeroAimMarker` Control) is projected to the controller's exact
  world `aim_point`: gold neutral, red-orange target lock, dim blue-grey
  clamped lock bar. Hidden when RMB aim is released, HUD hidden or RTS view
  active.
- `AimReadout` Label shows `"<dist> / <max> m  ·  arc <deg>°"`, or
  `"<Target>  ·  <dist> / <max> m  ·  arc <deg>°"` for target lock, or
  `"Max range <N> m  ·  arc <deg>°"` when clamped. It has a dark outline.
- `AimChip` and `AimReadout` moved to the right of the reticle (chip offset
  58..282 × -14..14; readout 48..448 × 17..39, left aligned) so the centre
  projectile flight path is clear. Chip text and ranged status line remain
  unchanged; existing hit/miss toasts and crosshair flash still apply.
- Controller getters for tests/UI: `get_ranged_aim_info()`,
  `get_ranged_aim_point()`, `get_ranged_aim_distance()`,
  `get_ranged_max_range()`, `get_ranged_target_id()`, `get_ranged_target_name()`,
  `is_ranged_target_in_range()`, `is_ranged_aim_clamped()`,
  `is_ranged_aim_valid()`. Overlay getters:
  `get_ranged_aim_readout_text()`, `is_ranged_aim_marker_visible()`,
  `get_ranged_aim_marker_state()`, `get_ranged_aim_marker_screen_position()`.
- Rendered evidence: `/tmp/opencode/hero_ballistics/01..06` (neutral reticle,
  enemy lock, mid-arc frames/contact sheet, impact at marker, clamped state).
