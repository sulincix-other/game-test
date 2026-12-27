# Settings Screen, Pause Menu & Clean HUD Contract

User request (TR): "oyuna ayarlar ekranı ekle ve kontrol şeması gibi kısımlar menü açılınca gözükecek hale getir. arayüzü olabildiğince temiz tut. ekran görüntüsü alarak puanla ve 10/10 alana kadar devam et."
→ Add a real Settings screen; move the control scheme (and similar reference info) into the menu/overlay that opens on demand; keep the persistent UI as clean as possible; verify by screenshots, score 1–10, iterate until 10/10.

## 1. Settings model — `scripts/infrastructure/game_settings.gd` (`class_name GameSettings extends RefCounted`, static API)

- `const SETTINGS_PATH: String = "user://settings.cfg"`; overridable path params for tests.
- Static settings (validated + clamped on set/load; invalid values fall back to defaults):
  - `window_mode: int` 0 = Windowed (default), 1 = Fullscreen.
  - `vsync_enabled: bool = true`.
  - `camera_pan_speed: float = 1.0` (0.5–2.0).
  - `camera_edge_pan: bool = true` (screen-edge scrolling on/off; keyboard pan still works).
  - `camera_zoom_speed: float = 1.0` (0.5–2.0).
  - `camera_rotate_speed: float = 1.0` (0.5–2.0).
  - `show_controls_in_match: bool = false` (**default OFF** → clean HUD; the control scheme lives in the menu; players may turn the persistent card on).
  - `start_hud_visible: bool = true` (whether a new skirmish starts with HUD visible; H/F10 still toggles at runtime).
- API: `load_settings(path = SETTINGS_PATH)`, `save_settings(path = SETTINGS_PATH)`, `reset_defaults(path = SETTINGS_PATH)` (reset+save+apply), `apply_to_engine()` (DisplayServer window mode + vsync only when `DisplayServer.get_name() != "headless"`; never crashes headless/tests), `set_value(key: StringName, value: Variant) -> bool` (validate+clamp+store), `get_value(key: StringName) -> Variant`, `get_snapshot() -> Dictionary`, `DEFAULT_VALUES` constant. Saving is automatic on change (overlay calls `save_settings()`).
- Camera wiring: `RtsCameraController` respects settings live: effective pan speed = `pan_speed * camera_pan_speed`, edge pan active only if `edge_pan_enabled and camera_edge_pan`, zoom step = `zoom_step * camera_zoom_speed`, rotation speed = `rotation_speed_degrees * camera_rotate_speed` (defaults 1.0/true → existing behavior/tests unchanged); expose `get_effective_pan_speed()`, `get_effective_zoom_step()`, `get_effective_rotation_speed()`, `is_edge_pan_active()` for tests.
- No audio settings (game has no audio); do not add fake controls. No key-rebinding (control scheme is read-only, generated live from InputMap).

## 2. Shared Settings overlay — NEW `scenes/ui/settings_overlay.tscn` + `scripts/presentation/ui/settings_overlay.gd`

- Full-screen presentation component usable from main menu AND in-match: dim backdrop (ColorRect ~0.72), centered slate+brass panel (double border, same design language as skirmish HUD; fits 1600×900 and 1280×720 without clipping/overlap), header "SETTINGS" + close button (✕, top-right), tab bar: **Game** | **Controls**.
- Game tab (grouped, clean, generous spacing, no clutter):
  - DISPLAY: Window mode segmented (Windowed / Fullscreen), VSync toggle.
  - CAMERA: Pan speed slider 0.5–2.0 (value label ×1.00), Edge pan toggle, Zoom speed slider 0.5–2.0, Rotate speed slider 0.5–2.0.
  - INTERFACE: "Show controls card in match" toggle (default off; helper text "Persistent control hints in the top-right of the skirmish HUD"), "Start match with HUD visible" toggle.
  - Footer: "Reset defaults" (secondary) + "Done" (gold primary); hint "Changes are saved automatically."
- Controls tab: full control scheme generated dynamically from InputMap (reads `InputMap.action_get_events`; key/mouse labels like `W`, `↑`, `Left Click`, `Wheel Up`; never hard-coded duplicate strings that drift). Groups (2-column layout at 1600×900; compact, scrollable if needed at 1280×720):
  - CAMERA: Pan up/down/left/right (`camera_pan_up/down/left/right`), Edge pan (note text "Move cursor to screen edge" + "On/Off in Settings"), Drag pan (`camera_drag`), Zoom (`camera_zoom_in/out`), Rotate (`camera_rotate_left/right`), Focus selection (`focus_selection`).
  - SELECTION & ORDERS: Select (`select`), Add/remove unit (`add_to_selection`), Command (`command`), Queue order (`queue_order`), Attack-move (`attack_move`), Stop (`stop`), Cycle stance (`cycle_stance`), Build menu (`toggle_build_menu`), Group 1–5 (`group_1..5`).
  - MATCH & HUD: Cancel / open menu (`cancel_action`, label "Cancel action / Menu"), Hide / show HUD (`toggle_hud`), Restart / new skirmish (`restart_match`). Include a short line "Right-click = context command (move, gather, attack, build, rally)".
- Public API (tests): `open(tab: StringName = &"game")`, `close()`, `is_open()`, `select_tab(tab: StringName)`, `get_active_tab() -> StringName`, `get_controls_groups() -> Array[Dictionary]` (group name + rows `{label, keys: Array[String]}`), `get_control_rows_flat()`, `press_setting(key)`, `set_slider_value(key, value)`, signals `closed()`, `setting_changed(key, value)`. `ui_cancel` (Esc) closes the overlay when open (consume input so parent match doesn't also react). Apply settings immediately on change (`GameSettings.set_value` → `apply_to_engine` + save + emit).
- Mouse filter STOP on overlay root; controls must block world clicks when open.

## 3. Main menu integration — `scenes/menus/main_menu.tscn`, `scripts/presentation/menus/main_menu.gd`

- Clean layout: remove the permanent 3-column controls footer grid from the main menu; persistent UI = crest/title + three mode cards + compact top-right "Settings" button next to Quit + one-line footer hint ("Game settings & full control scheme — open Settings."). Keep all existing mode buttons/paths/behaviors/tests (`%SkirmishButton`, host/join, duel, launch args, etc.).
- Add `Settings` button (`%SettingsButton` or documented path): opens the shared SettingsOverlay above the menu (menu buttons disabled/blocked while open). Public API: `open_settings(tab = &"game")`, `close_settings()`, `is_settings_open()`, `get_settings_overlay()`.
- Update `tests/unit/test_main_menu.gd` + `test_menu_and_duel_hud_visuals.gd` for intentional layout change (keep behavior assertions; add settings open/close test).

## 4. In-match pause menu & clean skirmish HUD — `scripts/presentation/skirmish/*`, `scenes/ui/*.tscn`

- NEW `scenes/ui/pause_menu.tscn` + `scripts/presentation/ui/pause_menu.gd`: overlay with dim backdrop + compact centered slate+brass panel: header "PAUSED" + match subtitle, buttons: **Resume** (gold primary), **Settings**, **Controls**, **Restart Skirmish**, **Main Menu**, footer hint "Esc — resume · H / F10 — toggle HUD". `Settings` opens the shared SettingsOverlay (Game tab) above; `Controls` opens it on the Controls tab; closing settings returns to pause menu; Resume/Esc closes menu(s) and unpauses. API: `open()`, `close()`, `is_open()`, signals `resumed`, `restart_requested`, `main_menu_requested`, `settings_requested(tab)`.
- `SkirmishMatch` integration:
  - `Esc` (`cancel_action`) priority: if build placer is in placement mode → existing cancel behavior (unchanged, tests stay green); else if overlay/menu open → close them; else open pause menu. `ui_cancel` inside overlays consumed there.
  - Pausing: while pause menu or settings overlay is open → simulation paused: world auto-advance stopped (`world.set_auto_process(false)` if available, else `world.set_process(false)`), animation/VFX controllers paused (`set_auto_process(false)`), input orders ignored (commands disabled on input controller + build placer placement blocked/disabled while paused; HUD buttons blocked by overlay mouse filter), HUD refresh may continue (static values); camera settings still work. On resume everything re-enabled and world advances again. No simulation time elapses across pause (test: advance a few frames while paused → entity positions/health/resources unchanged; after resume they change again).
  - Public API for tests: `open_pause_menu()`, `close_pause_menu()`, `is_pause_menu_open()`, `is_menu_paused()`, `is_settings_open()`, `return_to_main_menu()` (scene change only when `tree.current_scene == self`; otherwise emits `main_menu_requested`), signals `pause_menu_toggled(paused: bool)`, `main_menu_requested`. `request_restart()` keeps existing semantics (HUD visible default per `GameSettings.start_hud_visible`); pause overlay closed on restart.
  - Clean HUD defaults: controls card hidden unless `GameSettings.show_controls_in_match`; HUD show at start per `GameSettings.start_hud_visible`; existing `toggle_hud` (H/F10) still works; test-end forces visible unchanged. Settings change updates a live match immediately (controls card visibility, camera multipliers).
  - HUD hint line / controls card: mention "Esc — Menu" (replacing old "Esc / right click — Cancel placement" phrasing carefully, keep cancel info).
- Hero duel: unchanged (no pause in networked duel); main-menu settings still apply to its RTS camera if applicable.

## 5. Tests

- NEW `tests/unit/test_game_settings.gd`: defaults, set/clamp/invalid fallback, snapshot, save→load round-trip with temp path `user://test_settings.cfg` (delete file after), reset defaults, apply headless-safe.
- NEW `tests/unit/test_settings_menu.gd`: overlay opens on Game tab, tabs switch, all settings widgets exist and change GameSettings values + emit `setting_changed` + persist, Reset restores defaults, Controls tab rows cover EVERY required action (input map test list + `cancel_action` etc.) with labels, Esc closes overlay + `closed` signal, overlay blocks clicks (mouse_filter), layout/node existence; 1280×720 and 1600×900 fit checks if feasible.
- NEW `tests/unit/test_pause_menu.gd` (or extend `test_skirmish_match.gd`): Esc opens pause menu when idle, Esc cancels placement first when placing, Resume/Esc closes; Settings/Controls buttons open overlay on correct tab; paused simulation: world time/units/resources unchanged across frames, resume advances again; restart/main-menu signals; controls card hidden by default and visible when `GameSettings.show_controls_in_match` true; start HUD visibility per setting; camera effective speed/zoom/rotate/edge helpers reflect settings.
- Update `test_camera_controller.gd` (effective getters default behavior), `test_main_menu.gd`, `test_skirmish_hud_visibility.gd`, `test_skirmish_match.gd`, `test_menu_and_duel_hud_visuals.gd` as needed (keep semantics).
- Full suite + `--import` green (other agents' transient suites noted only).

## 6. Screenshot scoring loop (mandatory)

- Capture at 1600×900 (and key screens at 1280×720) via scratch harness `/tmp/opencode/capture_scene.gd`-style or dedicated scratch scripts (DISPLAY=:2): main menu (clean), settings overlay Game tab, Controls tab, skirmish initial (clean HUD, no controls card), skirmish pause menu, skirmish settings overlay over paused match, hero duel (regression), 1280×720 menu + controls tab.
- Score each screen 1–10 for cleanliness, hierarchy, alignment/spacing, legibility, consistency; inspect PNGs with read tool; iterate at least 3 rounds fixing layout/spacing/contrast/clipping until every screen reaches 10/10 (no overlaps, no clipped text, balanced whitespace, crisp grouping); record before→after scores + final screenshot paths in report. Do not stop at <10; if a genuine blocker remains, report it explicitly with the score.
- Ownership: settings/pause/menu/HUD agent: `scripts/infrastructure/game_settings.gd`, `scripts/presentation/ui/*` (new), `scenes/ui/{settings_overlay,pause_menu}.tscn` (new), `scripts/presentation/skirmish/*`, `scenes/ui/skirmish_hud.tscn`, `scripts/presentation/camera/rts_camera_controller.gd` (settings hooks only), `scripts/presentation/menus/main_menu.gd`, `scenes/menus/main_menu.tscn`, `scripts/presentation/match/*.gd` only if camera settings hook needed, new/updated tests listed above. Coexists with frontier core (data/core/map — do not touch), models (`scripts/presentation/content/*`), env (`scripts/presentation/environment/*`). Does NOT touch project.godot/docs/gameplay core.
