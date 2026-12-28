# Mobile touch controls (Skirmish vs AI)

Touch-first RTS controls for the local `SkirmishMatch` scene, layered beside the
existing mouse/keyboard input so desktop play, hotkeys, gamepad actions and
tests are unchanged. This is the input half of the Android/mobile target; it
does not replace the Android export preset or real-device testing (see
[Required project settings](#required-project-settings-for-lead)).

## Control mapping

| Gesture | Result | Path |
|---|---|---|
| One-finger tap on world | Select entity / confirm build placement / clear selection | Godot emulated left click -> `SkirmishInputController` (unchanged) |
| One-finger drag on world | Box-select own units | Godot emulated left drag -> `SkirmishInputController` (unchanged) |
| One-finger tap/drag on HUD, minimap, menus | Button press, scroll, minimap pan, text fields | Godot emulated left click -> GUI Controls (unchanged; never hijacked) |
| **Two-finger tap** (< 0.35 s total, each finger < 24 px movement, max 2 fingers) | Context command at the centroid (move, gather, attack, deliver, build/repair, transport, rally, or cancel command/build mode) - identical to right-click | `SkirmishTouchControls` -> `SkirmishInputController.handle_command(centroid, false)` |
| **Long-press** (one finger held >= 0.45 s, < 18 px movement, no second finger) | Same context command at the finger position, fires exactly once | `SkirmishTouchControls` -> `SkirmishInputController.handle_command(position, false)` |
| **Pinch** (two fingers moving apart/together, > 24 px slop) | Camera zoom in/out; per-event steps clamped to +/-2.0 and camera clamps to `min_distance..max_distance` | `TouchGestureRules` -> `RtsCameraController.zoom_by(steps)` |
| **Two-finger drag** (centroid moves, > 24 px slop) | Camera pan following the fingers (content follows fingers, same direction as middle-mouse drag); clamps to `focus_bounds` | `TouchGestureRules` -> `RtsCameraController.pan_by_screen_pixels(delta)` |
| Pinch + drag together | Combined zoom + pan in the same drag events | Both camera calls per action |
| Mouse wheel / middle-drag / WASD / hotkeys / gamepad actions (Q/E camera rotation removed; fixed-yaw camera) | Unchanged | Existing `RtsCameraController` / `SkirmishInputController` |
| Pause menu, Settings, modal Help overlay, hero mode, match over | Touch gestures ignored or cancelled | `SkirmishInputController.are_commands_enabled()` + `_is_touch_world_interactive()` |

A command gesture shows a short gold ripple ring at the command point
(cosmetic `CanvasLayer` 5, below the HUD at 10). The first world touch (or
launch on a mobile platform feature) shows a translucent 3-line gesture hint
(`CanvasLayer` 14, below pause 30 / settings 40 / Help 45) that auto-hides
after 7 s, hides on the first multi-touch gesture, and never intercepts input
(`MOUSE_FILTER_IGNORE`).

## How it works

- **Single-finger path stays emulated mouse.** Godot's
  `input_devices/pointing/emulate_mouse_from_touch` (default `true`) already
  turns touch 0 into left-button press/motion/release, so tap selection,
  box-select, HUD buttons, chat LineEdits and minimap dragging need no touch
  code. `SkirmishTouchControls` adds nothing for one-finger taps or drags.
- **Emulated-mouse suppression.** While a two-finger gesture is active, or
  after a long-press fired and until every finger lifts, the layer consumes
  `InputEventMouseButton` / `InputEventMouseMotion` in `_input` (before GUI and
  `_unhandled_input`). On entering that state it calls
  `SkirmishInputController.cancel_pointer_press()` so the already-started
  emulated left press cannot finish as a click-select, box-select or wall drag.
  On lift, the final emulated left release arrives before the final
  `ScreenTouch` release (verified with Godot 4.8), so it is consumed and
  suppression clears only after all fingers are up.
- **UI ownership.** On the primary touch press the layer checks
  `Viewport.gui_get_hovered_control()` (already updated by the emulated press)
  and whether the point lies in that Control's rect. If so, the whole gesture
  stays GUI-owned (`_passive_indices`) until every finger lifts: a second finger
  cannot hijack a HUD/minimap touch, and touches over HUD never pan/zoom the
  camera or issue world commands. A second finger landing on HUD *after* a
  world touch started stays part of the world gesture (it has no emulated mouse
  of its own).
- **Third finger.** Ignored for centroid, pinch distance and pan; it
  disqualifies the gesture from being a two-finger tap. If it is still down
  when the tracked pair lifts, the layer waits (and keeps suppressing) until it
  lifts.
- **Edge pan.** Touch has no persistent pointer, so the first world touch calls
  `RtsCameraController.set_edge_pan_suppressed(true)`; otherwise a tap near a
  screen edge would make the polled mouse edge-pan drift forever. WASD,
  wheel, middle-drag (with a mouse) and two-finger pan remain available.
- **Interruptions.** `NOTIFICATION_WM_WINDOW_FOCUS_OUT`,
  `NOTIFICATION_APPLICATION_FOCUS_OUT` and `NOTIFICATION_APPLICATION_PAUSED`
  cancel the active gesture and clear suppression. Disabling commands (pause,
  hero mode, match over, Help overlay, text-field focus) cancels on the next
  `_process` frame and ignores new touches; the Help modal is gated by
  `_is_touch_world_interactive()` in `SkirmishMatch`.
- **No gameplay authority changes.** Commands still go through the existing
  `SkirmishInputController` validation/world request path; camera changes are
  presentation-only.

## Files and APIs

| File | Role |
|---|---|
| `scripts/presentation/input/touch_gesture_rules.gd` | Pure `TouchGestureRules` (RefCounted) state machine: thresholds, finger tracking, long-press `tick`, two-finger tap eligibility, multi-drag `pan_delta` / `pinch_ratio` / `zoom_steps`, third-finger ignore, `reset()` cleanup. No scene-tree dependencies. |
| `scripts/presentation/input/skirmish_touch_controls.gd` | `SkirmishTouchControls` (Node): `_input` handling, suppression, GUI ownership, command dispatch, camera calls, ripple + hint overlay, telemetry getters (`get_rules`, `is_suppressing_emulated_mouse`, `get_consumed_emulated_mouse_count`, `get_command_gesture_count`, `get_last_command_source`, `get_last_command_position`, `was_touch_seen`, `is_hint_visible`, `has_passive_gesture`, ...), `configure(input_controller, camera_rig, interactive_check := Callable())`, `cancel_gesture()`, `show_hint()/hide_hint()`, `is_mobile_platform()`. |
| `scripts/presentation/skirmish/skirmish_match.gd` | Minimal hook: creates `SkirmishTouch` child, `configure(_input_controller, _camera_rig, Callable(self, "_is_touch_world_interactive"))`; getter `get_touch_controls()`; `_is_touch_world_interactive()` returns false while paused, match over or HUD Help is open. |
| `scripts/presentation/skirmish/skirmish_input_controller.gd` | New public `cancel_pointer_press()` resets box-select/wall-drag press state without issuing an order. |
| `scripts/presentation/camera/rts_camera_controller.gd` | New `pan_by_screen_pixels(pixel_delta)` (shared math with middle-drag pan; yaw/zoom aware, bounds-clamped), `set_edge_pan_suppressed(bool)` / `is_edge_pan_suppressed()`; `zoom_by(steps)` unchanged and already clamps. |
| `tests/unit/test_touch_gesture_rules.gd` | 9 pure rules tests. |
| `tests/integration/test_touch_controls.gd` | 7 real-`SkirmishMatch` tests with synthetic `InputEventScreenTouch/Drag` through `Input.parse_input_event` (so emulated mouse runs) plus real mouse/action events. |

## Required project settings for lead

Checked against Godot 4.8 defaults and the current `project.godot`:

| Setting | Required value | Current state |
|---|---|---|
| `input_devices/pointing/emulate_mouse_from_touch` | `true` | Not written in `project.godot`; engine default is `true` (verified headless). **Recommend writing it explicitly** so a future settings edit cannot silently disable single-finger tap/box-select/HUD touch. |
| `input_devices/pointing/emulate_touch_from_mouse` | `false` | Not written; default `false` (verified). Keep it false or every mouse event would also create touch gestures. |
| `display/window/handheld/orientation` | `0` (Landscape) or `4` (Sensor Landscape) | Not written; default `0` (verified). Recommend explicit `0` or `4`. |
| `display/window/energy_saving/keep_screen_on` | `true` | Not written; default `true` (verified). |
| `display/window/stretch/mode` / `aspect` | `canvas_items` / `expand` | Already set in `project.godot` with 1600x900 base; touch coordinates arrive in canvas space and HUD/hint scale with it (checked at 1600x900 and 1280x720). |
| Android export preset (`export_presets.cfg`) | Android preset with landscape, touch, arm64-v8a (and optional armeabi-v7a), package id, min/target SDK, keystore | **Missing**: the file currently has only Linux Client, Windows Client and Linux Dedicated Server. Android SDK/JDK/keystore setup and the preset belong to the release/export owner. |
| Touch hint visibility on mobile | Works automatically when `OS.has_feature("mobile")` or `web_android` / `web_ios` is true | No setting needed. |

## Cross-play note (network match)

This layer is attached to local `SkirmishMatch` only. Cross-device online play
uses `NetworkSkirmishMatch` + `NetworkMatchInput`, which were out of scope for
this task and are not hooked yet. To reuse the layer there, the cross-play
owner needs an adapter exposing the three calls the layer uses on
`SkirmishInputController`: an enabled check (`are_commands_enabled`), a pending
pointer-press cancel, and a screen-space `handle_command(screen_position)` that
routes through `NetworkMatchInput`'s right-click/context path and sends the
intent to the server. Camera calls (`RtsCameraController`) already match. No
authoritative gameplay rule changes are needed; the server still validates
every order.

## Validation

Run from the project root with Godot 4.8
(`/home/a/test/Godot_v4.8-stable_linux.x86_64`):

```bash
SUITES="res://tests/unit/test_touch_gesture_rules.gd" \
  timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd

SUITES="res://tests/integration/test_touch_controls.gd" \
  timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

Observed results (2026-12-28, this task):

- `tests/unit/test_touch_gesture_rules.gd`: **9/9 PASS**.
- `tests/unit/test_camera_controller.gd` (existing suite, after camera API
  changes): **15/15 PASS** (run together with the unit rules: 24/24).
- `tests/integration/test_touch_controls.gd`: **7/7 PASS**; covers layer
  auto-attach, non-blocking hint + layer ordering, emulated-mouse project
  settings assumptions, one-finger tap select, one-finger box-select,
  two-finger tap move order at centroid with selection preserved, long-press
  single command + no repeat + swallowed release, pinch in/out saturation at
  `min_distance`/`max_distance`, two-finger pan direction + `focus_bounds`
  clamp, HUD/minimap-owned gesture ignored, world command working after HUD
  gesture, real mouse left/right/wheel and `camera_zoom_out` action unaffected,
  pause and Help overlay blocking, focus-loss and mid-gesture pause cancel.
- `tests/integration/test_context_cursor.gd` (existing real-match mouse/cursor
  suite): **4/4 PASS** (run together with touch integration: 11/11).
- Content validator and code hygiene were run last (see task report / log).

Screenshots (synthetic desktop-window capture with `InputEventScreenTouch`
driven two-finger command, hint forced visible, `/tmp/opencode/mobile_touch/`):

- `touch_hint_ripple_1600x900.png`
- `touch_hint_ripple_1280x720.png`

Shows the 3-line hint below the objective bar / feedback toast, the command
ripple ring at the centroid and the "Moving." feedback from the touch command.
The hint is hidden automatically on the first two-finger gesture (the
screenshot re-shows it after the gesture to document its layout).

## Tested vs untested (honest status)

- **Tested here:** headless unit + integration tests driving Godot's real
  touch-to-mouse emulation via `Input.parse_input_event`, synthetic windowed
  screenshots at 1600x900 and 1280x720, existing mouse/camera regression suites.
- **Not tested here:** real Android device or emulator, real multi-touch
  hardware, Android export/APK install, Web mobile browser, performance on
  mobile GPU, on-device haptics/audio, physical keyboard+mouse on a tablet,
  cross-device network session (network match is not hooked yet).
- **Not implemented:** on-screen zoom +/- buttons or dedicated touch command
  buttons (pinch + existing HUD buttons + long-press/two-finger tap cover them),
  haptic feedback, left-handed layout option, localization of the hint text
  (English like the rest of the HUD), dynamic font-size refresh of the hint if
  the text-size setting changes mid-match (it reads
  `WarsOfZurnaTheme.scale_font_size(16)` when built).

## Limitations and edge cases

- Two-finger gestures that start over HUD/minimap/menus are ignored by design;
  start them on the world.
- A physical mouse click arriving during an active touch multi-gesture or fired
  long-press (until fingers lift) is swallowed together with the emulated mouse
  events.
- Inspect overlay is not modal, so world touch gestures remain active while it
  is open; Help is modal and blocks them.
- After the first world touch, mouse edge-pan is suppressed for the rest of the
  match (keyboard/WASD pan and wheel zoom still work; a pure mouse session is
  untouched because suppression only happens after a world touch event).
- Pinch zoom steps are rate-limited to +/-2 camera steps per drag event;
  reaching min/max zoom from the default distance takes several pinch strokes.
- Hero mode (third-person) disables the touch layer together with world
  commands; exit hero mode via its HUD/keyboard cancel before using gestures.
- `NetworkSkirmishMatch` is not wired (see cross-play note).
