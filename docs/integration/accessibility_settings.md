# Accessibility & Key Rebinding Settings

Scorecard rev 7 item **16 Accessibility & settings** (56 → 75+). All state is
persisted in `user://settings.cfg` (keybinds in `user://keybinds.cfg`), validated
by `GameSettings` / `KeyBindingService`, applied live, and presentation-only:
none of these options alter authoritative gameplay state.

## 1. Persisted keys (`scripts/infrastructure/game_settings.gd`)

`KEYS` / `DEFAULT_VALUES` grew from 15 to **21** keys (six accessibility keys
appended; legacy order preserved). `MATCH_OPTION_KEYS` and
`get_match_options()` are **unchanged**: the four setup-only keys
(`auto_attack_enabled`, `fog_of_war_enabled`, `fog_start_explored`,
`starting_age_id`). Accessibility keys never leak into match options, and the
Settings overlay reset still skips setup-only match rules.

| Key | Type / range | Default | Sanitization |
|---|---|---|---|
| `ui_scale` | float `0.8..1.3`, snapped to `0.05` | `1.0` | clamps then `snappedf(…, 0.05)`; non-finite/wrong type → default |
| `text_size` | enum `0` small, `1` normal, `2` large | `1` | integral number or name (`small`/`normal`/`large`), else default |
| `colorblind_mode` | enum `0` off, `1` deuteranopia, `2` protanopia, `3` tritanopia, `4` high contrast | `0` | integral number or name (`off`/`deuteranopia`/`protanopia`/`tritanopia`/`high_contrast`, dashes/spaces normalized), else default |
| `reduced_motion` | bool | `false` | bool only |
| `hud_toast_seconds` | float `2.0..8.0` | `4.0` | clamps; non-finite/wrong type → default |
| `tooltip_delay_seconds` | float `0.0..2.0` | `0.35` | clamps; non-finite/wrong type → default |

Constants / helpers: `UI_SCALE_MIN/MAX/STEP/DEFAULT`, `TEXT_SIZE_*`,
`TEXT_SIZE_SCALES` (`0.9 / 1.0 / 1.15`), `COLORBLIND_*`,
`TOAST_DURATION_*`, `TOOLTIP_DELAY_*`, `ACCESSIBILITY_KEYS`,
`is_accessibility_key`, `is_ui_scale_key`, `is_choice_key`,
`get_text_size_scale/label/name`, `get_colorblind_label/name`,
`is_reduced_motion`, `get_toast_seconds`, `get_effective_toast_seconds`
(reduced motion caps toasts at 2 s). `is_toggle_key(&"reduced_motion")` is true.
`reset_defaults()` restores every accessibility default and persists.

`apply_to_engine()` additionally:
- sets `get_tree().root.content_scale_factor = ui_scale` (global UI scale, works
  headless and live; 1.0 at defaults);
- sets `ProjectSettings "gui/timers/tooltip_delay_sec" = tooltip_delay_seconds`
  so Godot's engine tooltips (buttons, option buttons, HUD controls, Settings
  rows) honor the configured delay. The HUD's custom resource hover tooltip is
  shown immediately by its own code (not delay-gated); see limitations.

## 2. Key rebinding (`scripts/infrastructure/key_binding_service.gd`)

Static service managing all **39 real InputMap actions** present in
`project.godot` (camera, selection/orders, hero mode/sprint/attack/ranged aim/
four hero skills, sheep carry, combat log, group 1–5, build menu, cancel,
toggle HUD, restart). `toggle_help` does not exist in the InputMap and is not
listed.

- **Defaults** are derived on demand from `ProjectSettings "input/<action>/events"`
  (the shipped InputMap definition), never a hand-maintained copy. Defaults
  intentionally share keys across contexts (e.g. `1` = Group 1 and Hero skill:
  Mount, `Shift` = Add / remove unit and Hero sprint, Left Click = Select and
  Hero attack).
- **Persistence**: separate ConfigFile `user://keybinds.cfg`, section
  `[keybinds]`, one serialized event array per action
  (`{type: "key", code: physical_keycode, shift, ctrl, alt, meta}` or
  `{type: "mouse", button}`). Modifier flags are preserved for shipped defaults
  (e.g. `select_all_army` keeps `Ctrl+A` and `F2`); user rebinds strip
  modifiers and key labels show prefixes such as `Ctrl+A`.
  `set_save_path_override(path)` / `get_save_path()` are the test hooks.
  Missing or corrupt files fall back to defaults and still apply them
  (`load_and_apply` returns `false` for missing/corrupt, `true` only when a file
  loaded OK). Per-action invalid entries fall back to that action's default;
  negative/zero/invalid events are rejected, unknown keys/actions ignored.
  Empty arrays cannot unbind an action — actions are always bound.
- **Bootstrapping**: `GameSettings.ensure_loaded()` calls
  `KeyBindingService.ensure_loaded()`, so existing boot paths (MainMenu,
  SkirmishMatch, tests) load keybinds without edits to unowned files.
- **Physical key matching**: normalized key events use
  `physical_keycode` (layout independent). Godot 4.8 stores project InputMap
  keyboard events on device `16` and mouse events on device `32`; normalized
  events carry those device masks explicitly so `InputMap.event_is_action`
  matches.

API: `load_and_apply(path := "")`, `save(path := "")`, `apply_to_input_map()`,
`get_actions()`, `get_action_label/group`, `get_actions_in_group`,
`has_action(action)`, `get_default_events(action)`, `get_bound_events(action)`,
`get_bound_keys(action) -> Array[String]` (formatted labels),
`get_primary_key_label(action)`, `is_rebound(action)`,
`format_event_label(event)`, `rebind(action, event, allow_swap := false)`,
`reset_action(action)`, `reset_all()`, `ensure_loaded()`.

### Conflict policy

`rebind(action, event, allow_swap = false)` returns
`{ok, reason, …}`:
- `"ok"` / `"unchanged"` (same physical key already on that action);
- `"conflict"` + `conflict_action`, `conflict_label`, `conflict_actions` when
  another action already uses the physical key (or mouse button) and
  `allow_swap` is false — nothing changes;
- `"swapped"` with `allow_swap = true`: the conflicting action receives the
  rebound action's old primary event if that does not collide with a third
  action; otherwise the shared key is removed from the conflicting action only
  if it keeps another binding, else the swap fails with `"swap_blocked"` and
  nothing changes;
- `"invalid_event"` for null/non-key-non-mouse events, Esc and pure modifier
  keys (`Shift`, `Ctrl`, `Alt`, `Meta`) from user rebinds (swaps may hand over
  a default Esc/Shift binding);
- `"unknown_action"`.

Rebinding replaces the action's primary (first) event; extra default events
(e.g. arrow keys on pan) stay. Modifiers are not captured. Rebinding is purely
local presentation/input mapping; no gameplay state changes.

### Controls tab UI (`settings_overlay.gd`, `key_binding_controls.gd`, `key_binding_capture.gd`)

To keep `settings_overlay.gd` under the 999-line hygiene budget (909 lines),
the Controls tab presenter and capture dialog live in two helper scripts:

- `scripts/presentation/ui/key_binding_controls.gd` (`KeyBindingControls`):
  builds the toolbar, four group cards and per-action rows, refreshes live key
  chips / "Custom" tags, exposes `collect_groups()`, `collect_flat_rows()`,
  `get_rebind_button`, `get_reset_all_button`, `reset_keybind`, `reset_all`;
  emits `rebind_requested`, `keybinds_changed`, `status_changed`.
- `scripts/presentation/ui/key_binding_capture.gd` (`KeyBindingCapture`):
  owns the blocking capture layer/dialog, conflict + swap state and key event
  handling (`build`, `dispose`, `start`, `cancel`, `confirm_swap`,
  `handle_key_event`, `cancel_silently`, getters for title/prompt/status/buttons).

`SettingsOverlay` keeps thin forwarding methods for its public test/UI API and
forwards `_input` key presses while capturing.

- Generated live from `KeyBindingService` groups: `CAMERA`, `SELECTION &
  ORDERS`, `HERO & ACTIONS`, `MATCH & HUD` (one row per action + the manual
  "Edge pan" note). Every row shows live key chips from InputMap, a "Custom"
  tag when rebound, and a focusable **Rebind** button.
- Toolbar card (`ControlsToolbar`): hint text, status label
  (`RebindStatusLabel`) and **Reset all bindings** button. Reset defaults in the
  footer only resets `GameSettings` (keybinds are reset from the Controls tab).
- Capture dialog (`RebindCapture` layer built in code): "REBIND <ACTION>",
  "Press a key. Esc cancels.", conflict text naming the owning action, **Swap
  with <action>** (only after a conflict) and **Cancel** (focused). Esc cancels
  the capture without closing the overlay; Esc still closes the overlay when no
  capture is active. Modifier keys / invalid input keep the dialog open with
  feedback. Accepted rebinds and swaps auto-save to `user://keybinds.cfg`.
- Public test/API hooks: `get_rebind_button(action)`,
  `get_reset_all_keybinds_button()`, `get_rebind_status_text()`,
  `is_rebind_capture_active()`, `get_capture_action()`,
  `get_capture_status_text()`, `get_capture_title_text()`,
  `get_capture_prompt_text()`, `get_capture_swap_button()`,
  `get_capture_cancel_button()`, `start_rebind_capture(action)`,
  `cancel_rebind_capture()`, `confirm_rebind_swap()`, `reset_keybind(action)`,
  `reset_all_keybinds()`, signal `keybinds_changed()`.

## 3. UI scale & text size

- **UI scale (`ui_scale`)** uses `Window.content_scale_factor`, so every
  Control surface scales globally and live: menus, Settings overlay, pause
  menu, skirmish HUD, command menu, tooltips/dialogs. With canvas_items stretch
  at 1600×900 and 1280×720 the logical viewport shrinks by the factor; the
  Settings overlay listens to `resized` and clamps its panel inside the logical
  viewport (`_update_responsive_layout`), letting Game/Controls tabs scroll
  vertically instead of clipping.
- **Text size (`text_size`)** scales the shared `WarsOfZurnaTheme` theme in
  place (`WarsOfZurnaTheme.get_theme()` mutates the cached Theme, then emits
  `changed`) so base Label/Button/LineEdit/Tooltip/ProgressBar sizes and all
  type variations (`HeroTitleLabel`, `ScreenTitleLabel`, `KickerLabel`,
  `CardTitleLabel`, `PrimaryButton`, `GhostButton`, `TabButton`, …) rescale
  live in every screen already using the theme. Helpers
  `WarsOfZurnaTheme.scale_font_size(base)` and `scale_size(base)` are used for
  explicit overrides in the Settings overlay (Game rows, helpers, value labels,
  Controls/rebind rows, capture dialog), rebuilt by `_rebuild_for_scale()` when
  `text_size` changes.
- Surfaces without the shared theme (e.g. `match_hud.gd`, dedicated room HUD,
  minimap canvas-drawn text) still scale with `ui_scale` via the window content
  scale but their hard-coded font overrides do not follow `text_size`. See
  limitations.
- Overlay labels/rows at default fit 1600×900 and 1280×720 without scrolling;
  Controls tab scrolls vertically at default (39 rebind rows). At large
  text/ui_scale the Game tab scrolls vertically too; matrices assert no
  horizontal clipping/overlap.

## 4. Colorblind-safe palettes & non-color cues (`scripts/infrastructure/accessibility_palette.gd`)

Mode enum mirrors `GameSettings.colorblind_mode`. `AccessibilityPalette`:
- `get_active_mode()`, `normalize_mode(mode)`, `cues_enabled(mode)`;
- `team_color(team_id, mode)` — per-mode team palettes (team 1 / team 2):
  off = blue/red (existing Wars of Zurna colors), deuteranopia = blue `#0072B2` /
  orange `#E69F00`, protanopia = sky `#56B4E9` / yellow `#F0E442`, tritanopia =
  teal `#009E73` / magenta `#CC79A7`, high contrast = white / amber `#FFC200`;
- `team_shape(team_id)` (`circle`/`triangle`/`square`/`diamond`) and
  `team_glyph(team_id, mode)` (`●`/`▲`/`■`/`◆` when cues enabled);
- `validity_color(valid, mode)`, `validity_pattern(valid, mode)` (`solid`
  valid, `hatched` invalid when cues enabled), `validity_glyph` (`✓`/`✕`);
- `result_color(outcome, mode)` / `result_glyph(outcome, mode)`
  (`win`/`loss`/`draw`, `✓`/`✕`/`=`);
- `toast_color(is_error, mode)`, `toast_glyph(is_error, mode)` (error always
  gets `✕`; normal gets `●` only when cues are enabled).

HUD hooks (`skirmish_hud.gd`, minimal):
- Feedback toast label shows `✕  <message>` for errors always and `●  <message>`
  for normal toasts when a colorblind mode is active; text color uses
  `toast_color` and `get_feedback_text()` keeps the raw message. `get_feedback_cue_glyph()`
  exposes the cue.
- Result overlay title color uses `result_color` (off-mode values equal the
  original win/loss/draw constants so the default look is unchanged); in
  colorblind modes a `ResultCueLabel` glyph (`✓`/`✕`/`=`) is inserted above
  `ResultTitleLabel`. Result title text itself is unchanged.
- Multi-selection chips (`_fill_multi_view`) prefix own-team glyph `●` to
  `state_text`/`text` and include `cue_color` when cues are enabled;
  `get_team_cue(team_id)` returns `{glyph, shape, color}` for HUD consumers.
- Team glyphs currently use Unicode circle/triangle; the palette also exposes
  shape tokens so ring/overlay code can draw matching geometry without relying
  on color. Selection ring/validity overlay call sites live in world/entity
  presentation files owned by other agents; they can adopt `team_color`,
  `team_shape`, `validity_color`, `validity_pattern`, `validity_glyph` without
  API changes here (not edited in this task).

## 5. Reduced motion

- `RtsCameraController.get_effective_smooth_speed()` returns `0.0` when
  `reduced_motion` is true; `_smooth_toward_targets` then snaps focus and zoom
  distance directly to their targets each frame (pan, drag, zoom, focus snap,
  rotation all instant). Turning the setting off restores easing live with no
  rig restart. No API change; existing camera tests run at default `false`.
- Skirmish HUD toasts: `_schedule_feedback_clear` uses
  `GameSettings.get_effective_toast_seconds()` and additionally caps at
  `REDUCED_MOTION_TOAST_SECONDS = 2.0` when reduced motion is on.
  `get_effective_toast_duration_seconds()` exposes the value. The HUD has no
  tweened toast slide/fade or hint transitions (state toggles are already
  instant), so there is nothing further to disable there.
- Settings overlay capture/popup toggles are instant; no animation.
- Hero skill/mount VFX and other presentation animations in files owned by
  other agents are not modified; they can read `GameSettings.is_reduced_motion()`
  for future shortening (noted as limitation).

## 6. Tests

- `tests/unit/test_game_settings.gd` — updated to 21-key contract; new
  `test_accessibility_settings_clamp_sanitize_round_trip_and_reset` covers
  clamp/snap/enum-name/fallback, reduced-motion toast cap, save/load round trip,
  invalid file entries, reset, engine content scale restore, 4-key
  `get_match_options()` unchanged. Result: **9/9 PASS**.
- `tests/unit/test_key_binding_service.gd` — defaults for all 39 actions,
  rebind live InputMap (key + mouse), reserved/invalid rejection, conflict
  detection, swap, `swap_blocked`, per-action/all reset, persistence round trip,
  missing/corrupt/invalid file fallback. Result: **4/4 PASS**.
- `tests/integration/test_key_rebinding_ui.gd` — Rebind buttons/chips/Custom
  tags for every action, capture accepts key and refreshes row/InputMap/save,
  conflict rejected then Swap succeeds and persists, Esc cancels capture
  without closing overlay, cancel button, per-action reset and Reset all
  bindings. Result: **5/5 PASS**.
- `tests/unit/test_accessibility_options.gd` — UI scale + tooltip delay applied
  to engine and clamped, text-size theme scaling in place (and live Control
  update), colorblind palettes distinct + non-color cues, HUD toast/result/team
  cues + toast duration, reduced-motion camera pan/zoom snap and resume.
  Result: **5/5 PASS**.
- `tests/unit/test_settings_menu.gd` — updated groups (4 control groups, 39
  Rebind rows, toolbar, ACCESSIBILITY group rows), new setting live
  apply/emit/persist, reset defaults restores new keys and skips setup-only
  match rules, layout matrix (`1600×900` + `1280×720` × `ui_scale 0.8/1.0/1.3` ×
  `text_size 0/1/2`) asserts panel inside logical viewport, rows/children inside
  panel horizontally, capture dialog fits, plus existing fit/column/control
  tests. Result: **9/9 PASS**.
- Related untouched suites re-run in the final combined batch:
  `test_camera_controller`, `test_skirmish_hud_visibility`, `test_input_map`,
  `test_pause_menu`, `test_starting_age_setting`, `test_main_menu`,
  `test_game_setup_page`, `test_ui_copy_hygiene` — **93/93 tests PASS** across
  all 13 suites (0 failed; command:
  `SUITES="<13 suites>" godot --headless --path . --script res://tests/run_suites.gd`,
  log `/tmp/opencode/a11y_suites_final.log`).
- Import check `godot --headless --path . --import`: exit 0, no script/parse
  errors (`/tmp/opencode/a11y_import2.log`).
- `tests/unit/test_code_hygiene.gd` run **last**: **4/4 PASS** (typed public
  functions, 1000-line budget — `settings_overlay.gd` 909 lines,
  `key_binding_capture.gd` 278, `key_binding_controls.gd` 364,
  `key_binding_service.gd` 542, `accessibility_palette.gd` 220,
  `game_settings.gd` 524 — no debug/unfinished markers, discoverability;
  log `/tmp/opencode/a11y_hygiene.log`).
- Content validator (`tools/run_content_validation.gd`): **FAILED (7 errors, 0
  warnings)** — all 7 are `registry_unregistered_file` for
  `res://data/abilities/*.tres` under ONBOARDING-HELP's `HELP_ABILITY_PATHS`
  registry clash (not touched by this task; data/abilities is not owned here).
  Log `/tmp/opencode/a11y_validator.log`.

## 7. Rendered screenshots

Captured with `DISPLAY=:2` via scratch script `/tmp/opencode/capture_accessibility.gd`
(settings/keybinds redirected to scratch `user://__vis_*` files, no player data
touched) into `/tmp/opencode/accessibility/`:

- `game_tab_1600x900.png`, `game_tab_1280x720.png` — Game tab with new UI scale
  row and ACCESSIBILITY card (Text size, Colorblind palette, Reduced motion,
  Toast duration, Tooltip delay).
- `game_tab_large_1600x900.png`, `game_tab_large_1280x720.png` — Text size
  Large + UI scale 120%: scaled fonts, scrollable right column, no clipping.
- `controls_tab_1600x900.png`, `controls_tab_1280x720.png` — four control
  groups with per-action Rebind buttons + toolbar.
- `controls_capture_1600x900.png`, `controls_capture_1280x720.png` — capture
  modal waiting for a key.
- `controls_conflict_1600x900.png`, `controls_conflict_1280x720.png` — conflict
  on pressing S for Pan up with "Swap with Pan down" + Cancel.
- `hud_colorblind_1600x900.png`, `hud_colorblind_1280x720.png` — deuteranopia
  HUD: blue VICTORY title with `✓` cue label, amber error toast with `✕` cue.

Inspected visually: layouts fit, capture modal readable, large-scale panel
contained with visible scrollbar, HUD cues legible.

## 8. Limitations / follow-ups

- `text_size` follows the shared `WarsOfZurnaTheme`; scenes outside it
  (`match_hud.gd`, dedicated-room HUD, canvas-drawn minimap labels, a handful
  of explicit font overrides in unowned menus) scale with `ui_scale` but not
  with `text_size`.
- HUD custom resource tooltip shows immediately and is not gated by
  `tooltip_delay_seconds`; the setting drives Godot's built-in tooltip delay.
- World-space team/selection-ring/placement-validity rendering lives in
  entity/world presentation code owned by COMBAT/other agents and was not
  edited; `AccessibilityPalette` provides the colors, shapes, hatch-pattern and
  glyph tokens for those call sites.
- Hero skill / VFX reduced-motion shortening and toast slide/fade animations do
  not exist in owned files; only camera smoothing and toast timing change today.
- Key capture in the Settings UI accepts keyboard keys only (mouse-button
  rebinds are supported by `KeyBindingService.rebind` but not captured in the
  dialog). Rebinding replaces the primary binding, keeping extra default events.
- Defaults already share keys between contexts (Group 1 / Hero skill Mount,
  Shift / Hero sprint, Left Click / Hero attack, Right Click / Hero ranged aim);
  a user rebind of any of those keys is checked against all currently bound
  actions and may require Swap.
