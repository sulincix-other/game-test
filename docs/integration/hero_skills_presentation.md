# Hero skills presentation (HERO-CAM)

Date: 2026-12-28 (session 00:00–00:40). Owner: HERO-CAM.
Scope: client-side presentation of the HERO-SKILLS contract
(`docs/integration/hero_skills.md`): skill input actions, hero-HUD skill bar,
mounted chip, warhorse mount model, pooled skill VFX, and the small additive
input-map change requested by UI-POLISH. Gameplay truth (cooldowns, speed,
heal/damage, retinue, mount state) stays in `HeroSkillService` /
`skirmish_world.gd`; nothing here mutates gameplay state.

## Files

| File | Role |
|---|---|
| `scripts/presentation/heroes/hero_skill_input.gd` (new) | Static helper: slot actions (`1..4`), `get_entries`, `get_ability_ids`, `slot_for_action`, `slot_for_event`, `request_slot` (ground-target skills resolve the camera crosshair hit clamped to `cast_range` + `HeroSkillRules.clamp_position_to_bounds`), `resolve_ground_aim`, `slot_display_name` ("Dismount" while mounted), `failure_message` (toast copy). |
| `scripts/presentation/heroes/hero_skill_bar.gd` (new) | 4-slot hero HUD bar: key hint, title, state (`Ready` / `%.1fs` / `No targets` / `Unavailable` / `Blocked`), dimmed when not ready; signature cache avoids relayout. No ellipsis/trim — titles wrap or widen (UI copy hygiene). |
| `scripts/presentation/heroes/hero_mount_presenter.gd` (new) | Client-side Warhorse model: `MountHorse` node under the hero `VisualRoot` (47 low-poly meshes from `PlaceholderPalette`, modelled on `CharacterModelFactory._build_cavalry`), rider lifted `SEAT_LIFT = 0.85 m`, team recolor via `TeamColorApplier.apply_to_hero`. |
| `scripts/presentation/heroes/hero_skill_vfx.gd` (new) | Pooled one-shot skill VFX: 6 ground rings, 4 glow pulses, 6 volley streaks; deterministic `advance(delta)`, capped at `MAX_EFFECT_DURATION = 0.9 s`. |
| `scripts/presentation/skirmish/hero_third_person_controller.gd` | `get_hero_skill_ability_ids()`, `request_skill_by_slot(slot)` (hero mode only; emits `HeroSkillInput.failure_message` toast on rejection), `1..4` handling in `_unhandled_input`, camera pivot rises `MOUNT_PIVOT_RISE = 0.45` while `is_hero_mounted`. |
| `scripts/presentation/skirmish/hero_mode_overlay.gd` | Builds `SkillBar` (above the hero card) + `MountedChip` inside the card; getters `is_skill_bar_visible`, `get_skill_slot_ability_ids`, `get_skill_slot_key_text`, `get_skill_slot_name`, `get_skill_slot_cooldown_text`, `is_skill_slot_ready`, `is_mounted_chip_visible`, `get_mounted_chip_text`. |
| `scripts/presentation/skirmish/skirmish_match.gd` | Only the hero-FX region: `_hero_mount_presenter`, `_hero_skill_vfx`, creation next to `HeroRangedProjectileFx`, `_configure_hero_skills_fx()` on both refresh/started mirrors, `get_hero_mount_presenter()`, `get_hero_skill_vfx()`, pause `set_auto_process(not paused)` for skill VFX, `_exit_tree` `detach()`. |
| `project.godot` | Input map (additive): `hero_skill_mount/mend/retinue/nation` = keys `1..4` (`physical_keycode` 49–52), `toggle_combat_log` = `L` (`physical_keycode` 76). |
| `tests/integration/test_hero_skills_presentation.gd` (new) | 5 tests (see Validation). |

## Input map

- `hero_skill_mount` (1), `hero_skill_mend` (2), `hero_skill_retinue` (3),
  `hero_skill_nation` (4). Keys `1..4` are only read in hero mode; `group_1..5`
  stay the RTS control-group bindings because hero mode locks RTS input.
- `toggle_combat_log` (+ `L`): added per UI-POLISH lead note so the HUD's
  optional shortcut bridge in `SkirmishHud._handle_shortcut_input` is
  reachable again after the bottom-right HUD buttons were removed
  (`docs/integration/ui_polish.md` §12). Checked against all 38 existing
  actions: no other binding uses `L`. It is not a skill slot
  (`HeroSkillInput.slot_for_action(&"toggle_combat_log") == -1`).

## Hero HUD

- `SkillBar` sits bottom-center directly above the hero card (offsets
  -250..250, -256..-188; hero card moved to -176..-16). Four slots
  `SkillSlot0..3`, min size 136×50, each showing `"<n> <Title>"` and the state
  line. Empty entries hide the bar; fewer than 4 entries leave the remaining
  slots empty/hidden.
- Slot data comes from `world.get_hero_skills(player_id)` each refresh
  (10 Hz overlay timer); the bar never computes cooldowns itself. Slot 0 title
  shows `"Dismount"` while `world.is_hero_mounted(player_id)` is true.
- `MountedChip` inside the hero card (below the health bar):
  `"Mounted · +45% speed"`, formatted from
  `HeroSkillRules.MOUNTED_MOVE_SPEED_MULTIPLIER` (`MOUNTED_CHIP_TEXT_FORMAT`);
  hidden when unmounted. `hero_mount_changed(player_id, mounted)` triggers an
  overlay refresh.
- Run cost: 5 lines per frame only inside `refresh_now`; no per-frame scene
  tree lookups in the bar (signature-cached label updates).

## Controller + skill input

- `request_skill_by_slot(slot)` requires active hero mode + enabled controls;
  fails closed (empty dict) otherwise. Rejections from the world
  (`on_cooldown`, `no_targets`, `out_of_range`, `hero_dead`, ...) emit a
  controller toast — e.g. `"Skill recharging (4.3s)."`,
  `"No valid targets in range."`, `"Target is out of range."` — and leave
  cooldowns/world state untouched.
- `_unhandled_input` maps `InputEventAction`/key presses through
  `HeroSkillInput.slot_for_event` before zoom handling and marks the event
  handled. Echo repeats are ignored.
- Ground-target skills (`target_type == "ground"`) pass the camera crosshair
  ground hit clamped to the entry's `cast_range` and inset map bounds; self/area
  skills send `Vector3.ZERO` target and the camera forward as `aim_direction`.
- Camera pivot height while mounted = `PIVOT_HEIGHT + MOUNT_PIVOT_RISE`
  (1.75 + 0.45 m) so the raised rider stays framed.

## Mount presenter

- Reacts to `hero_mount_changed(player_id, mounted)`, warhorse entries in
  `hero_skill_used`, `hero_spawned` (clears any visual; a recalled hero starts
  unmounted), `hero_died` (clears), plus a 0.25 s `sync_now()` poll of
  `is_hero_mounted` as a safety net (stale horse nodes are replaced, never
  duplicated).
- Mount: adds `MountHorse` (`VisualRoot` child, position zero) and lifts every
  non-marker Node3D child (skip `TeamBaseDisc`, `TeamBanner`, `MountHorse`) by `SEAT_LIFT`
  (Commander model root), recording rest positions in meta `hero_mount_rest`.
  Team tint is applied through `TeamColorApplier.apply_to_hero`.
- Dismount / death / recall / `clear_all()` / `detach()`: restores every lifted
  node's rest position, removes + frees `MountHorse`, clears meta.
- API: `configure(world)`, `sync_now()`, `apply_mount_state(player_id, mounted)`,
  `is_mounted`, `get_horse`, `get_mounted_player_ids`, `get_seat_lift`,
  `get_lifted_node_count`, `clear_all`, `detach`, static `build_horse_model()`.
- Note: the world turns the hero to face camera look while hero mode controls
  are active, so live hero-mode framing normally shows the rider's back (saddle,
  pommel, caparison and rump visible around the rider). The side-profile shot in
  evidence is staged for that frame only by rotating the visual children; game
  state is untouched.

## Skill VFX

- `HeroSkillVfx` binds `hero_skill_used(payload)` and
  `hero_mount_changed(player_id, mounted)`; warhorse payloads are ignored on
  `hero_skill_used` so mount toggles are drawn exactly once (via
  `hero_mount_changed`: gold ring + pulse radius 1.9/0.8 m at the hero,
  `MOUNT_DURATION = 0.5 s`).
- Payload-driven effects (origin / impact_point / radius only — no gameplay
  mutation):
  - `ability.mend_allies`, `ability.iron_oath` heal ring: green.
  - `ability.dawn_benediction`: gold ring + pulse.
  - `ability.sandstorm`: amber ring at `impact_point`.
  - `ability.iron_oath`: gold heal ring + amber damage ring at
    `IRON_OATH_DAMAGE_RADIUS = 5 m`.
  - `ability.hawkeye_volley`: amber ring + pulse at `impact_point` +
    `STREAK_COUNT = 6` falling streaks around it.
  - `ability.call_retinue`: pale gold rally ring at origin.
- Pools are built lazily once (`top_level`, unshaded, no shadows); rings/pulses
  use mix-blend alpha so gold/green hues hold over bright daylight ground,
  streaks stay additive. Effects are a pure function of elapsed time through
  `advance(delta)` (also called from `_process` unless
  `set_auto_process(false)`), hidden when elapsed ≥ duration and capped at
  `MAX_EFFECT_DURATION = 0.9 s`; nothing allocates per frame.
- Getters for tests: `has_active_effects`, `get_active_ring_count`,
  `get_active_pulse_count`, `get_active_streak_count`, `get_spawned_count`,
  `get_last_effect_kind`, plus `reset()` / `detach()`.

## Match wiring (`skirmish_match.gd`, hero-FX region only)

- `_hero_mount_presenter = HeroMountPresenter.new()` and
  `_hero_skill_vfx = HeroSkillVfx.new()` created after `HeroRangedProjectileFx`
  in `_ready`.
- `_configure_hero_skills_fx()` is called right after
  `_configure_hero_ranged_fx()` on both bind paths (refresh + world started) and
  is idempotent per world (`bound_world` meta), so HUD refreshes never reset
  active effects.
- Pause: `_hero_skill_vfx.set_auto_process(not paused)` next to the ranged FX
  toggle; mount presenter polling is cheap and unaffected.
- `_exit_tree`: `detach()` on both nodes.
- Getters: `get_hero_mount_presenter()`, `get_hero_skill_vfx()`.

## Validation

Commands (Godot 4.8 `/home/a/test/Godot_v4.8-stable_linux.x86_64`, headless):

- `--headless --import` -> exit 0, class cache contains `HeroSkillInput`,
  `HeroSkillBar`, `HeroMountPresenter`, `HeroSkillVfx`.
- `SUITES="res://tests/integration/test_hero_skills_presentation.gd" ... --script /tmp/opencode/run_suite.gd`
  -> **5 tests, 0 failed**:
  1. `test_skill_input_actions_slot_mapping_and_ground_aim` (actions exist and
     are bound to 1..4 / L, echo ignored, ground aim inside range + clamped to
     cast range + bounds, self skills send zero target, failure copy).
  2. `test_hero_skill_bar_lists_slots_and_states_without_world_api` (4 slots,
     Ready/countdown/No targets, Dismount flip while mounted, partial + empty
     entries).
  3. `test_hero_mode_skill_bar_mount_request_and_presenter` (real match: skill
     bar only in hero mode, slot titles/keys/states, key 1 via
     `_unhandled_input` mounts, `MountHorse` under `VisualRoot` with >20 meshes,
     rider +0.85 m, single horse, camera pivot +0.45, mounted chip text, second
     press rejected on cooldown with toast, dismount after 2.2 s restores rider
     and hides chip/bar, out-of-range slot + non-hero-mode fail closed).
  4. `test_skill_vfx_pooled_effects_mount_dawn_and_hawkeye_expire` (mount ring
     spawns once, expires; Dawn Benediction fires targetless, ring + pulse
     active, slot shows `30.0s` counting down with `world.advance`; Hawkeye
     payload spawns 6 streaks that land and everything expires ≤ 0.9 s).
  5. `test_mount_presenter_dedupes_restores_and_cleans_up_on_death_and_recall`
     (stale `MountHorse` replaced without double lift, idempotent mount,
     `clear_all`, hero death clears horse, paid recall spawns a fresh unmounted
     hero that can mount again without duplicate horses).
- HUD shortcut bridge tests (UI-POLISH owned, updated minimally per lead note
  because `toggle_combat_log` is now permanently defined): removed
  `InputMap.add_action`/`erase_action` and the "unbound L key does nothing"
  assertion in `tests/unit/test_skirmish_hud_visibility.gd` (replaced by
  project-action + bound-key assertions); removed the add/erase calls in
  `tests/integration/test_skirmish_hud_pass3b.gd`.
  `test_skirmish_hud_visibility.gd` + `test_hero_skills_presentation.gd` in one
  process -> **15 tests, 0 failed**; pass3b
  `test_combat_log_paged_toggle_wheel_and_world_feedback` -> PASS (the file's 3
  other failures are the pre-existing content drift noted in `ui_polish.md`).
- Combined final run at 00:33 (`/tmp/opencode/hero_ranged_ui/skills_final_run.log`):
  `test_hero_skills_presentation` (5), `test_hero_mode` (10),
  `test_hero_camera` (8), `test_hero_team_visuals` (1),
  `test_hero_ranged_rules` (11), `test_hero_skill_rules` (9),
  `test_ui_copy_hygiene` (3), `test_skirmish_hud_visibility` (10),
  `test_content_validator` (24), `test_pause_menu` (5),
  `test_code_hygiene` (4, LAST) -> **90 tests, 89 passed, 1 failed**.
  The single failure is `test_script_size_budget` flagging
  `res://scripts/domain/maps/map_resource_layout.gd` (1002 lines > 1000), a
  concurrent map-agent file outside HERO-CAM ownership (it changed again
  between runs: 1002 -> 1001 -> 1002). No HERO-CAM script is over budget:
  `hero_third_person_controller.gd` 990, `hero_mode_overlay.gd` 933,
  `hero_skill_vfx.gd` 435, `hero_mount_presenter.gd` 316,
  `hero_skill_bar.gd` 224, `hero_skill_input.gd` 184.
  `test_public_functions_are_fully_typed` passes.
- Content validation: `godot --headless --path . --script
  res://tools/run_content_validation.gd` -> `RESULT: PASSED (0 error(s),
  0 warning(s))` (193 `.tres` files scanned).
- UI copy hygiene: `hero_skill_bar.gd` no longer uses
  `OVERRUN_TRIM_ELLIPSIS`; `test_ui_copy_hygiene.gd` passes.

### Rendered evidence (1600x900, `DISPLAY=:2`, `/tmp/opencode/hero_features_shot.gd`)

Output directory `/tmp/opencode/hero_features/`, log `shot.log`:

| Shot | Content |
|---|---|
| `01_hero_mode_skill_bar.png` | Hero mode, unmounted: skill bar `1 Warhorse Ready`, `2 Mend Allies No targets` (dim), `3 Call Retinue Ready`, `4 Dawn Benediction Ready` above the hero card; no mounted chip. Log: `skill_bar=true`, `mounted_chip=false`. |
| `02_mounted_hero.png` | After slot 0: `world_mounted=true`, `presenter_mounted=true`, `horse=true`, `lifted=1`, `child_y=0.85`, chip `Mounted · +45% speed`, slot 0 `Dismount 1.0s`. |
| `02b_mounted_hero_side.png` | Staged side profile of the mounted hero (bay horse head/neck, saddle, lifted rider, banner). |
| `03_dawn_benediction_vfx.png` | Dawn Benediction cast: gold ground ring posed at 0.24 s + pulse, slot 4 `29.9s`, world toast `Dawn Benediction restored 0 health to 0 units.` Log: `rings=1 pulses=1 kind=benediction active=true`. |
| `04_rts_view_after_skills.png` | Back in RTS view: mounted hero visible on the horse in the valley, skill bar and mounted chip hidden (`skill_bar=false chip=false`). |

## Known limitations

- Hero skill bar shows key hints + titles + state text only (no ability icons in
  this surface; HUD nation tab tiles use `icon_key` glyphs from UI-POLISH).
- One local player's skill bar only; remote players' skills show via VFX/mount
  visuals, not on the local bar.
- Ground-target aim uses the camera crosshair ray; there is no dedicated AoE
  reticle yet (Dawn Benediction is self-centred; Hawkeye Volley ground targeting
  is covered by helper/stub tests plus VFX payload tests).
- VFX are primitive pooled rings/pulses/streaks, not authored spell assets.
- No cast bars or wind-up animations (skills resolve instantly in the service).
- `test_hero_ranged_attack.gd` (1 failing building-damage test) and
  `test_skirmish_match.gd` failures remain read-only concurrent-agent drift,
  unrelated to the files above.

## Mount animation follow-up (2026-12-28 01:20–01:50)

The static 47-mesh `MountHorse` is superseded by a 51-mesh jointed rig
(`Body`, `NeckHead` + `EarL/R`, `TailPivot`, `QuadLegFL/FR/RL/RR`,
`RiderLegLeft/Right`) animated by `hero_mount_animator.gd`: breathing/nod/
tail-sway/ear-twitch idle, displacement-driven diagonal-pair walk/trot/canter/
gallop, turn lean and a 0.25 s mount rear/hop/land settle. Presenter file grew
to 399 lines; rider lift, dedupe, team tint, death/recall cleanup and the
`get_horse` / `is_mounted` APIs are unchanged. Details, thresholds, tests and
rendered shots: `docs/integration/hero_mount_animation.md`.
